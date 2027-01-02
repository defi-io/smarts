require "test_helper"

class McpCallsTest < ActionDispatch::IntegrationTest
  CLOUDFLARE = { "X-Forwarded-For" => "172.70.1.1" }.freeze # the address kamal-proxy saw: a Cloudflare edge node
  HEADERS = { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }.freeze

  test "initialize keeps clientInfo and request facts, never the raw IP" do
    mcp({ jsonrpc: "2.0", id: 1, method: "initialize",
          params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "cursor", version: "1.2" } } },
        headers: CLOUDFLARE.merge("CF-Connecting-IP" => "203.0.113.7", "CF-IPCountry" => "CA", "User-Agent" => "Cursor/1.2"), query: "?via=X")

    assert_response :success
    call = McpCall.sole
    assert_equal [ "mcp", "initialize", "cursor", "1.2", "Cursor/1.2", "CA", "x" ],
                 [ call.channel, call.rpc_method, call.client, call.client_version, call.ua, call.country, call.via ]
    assert_equal McpCall.ip_hash("203.0.113.7"), call.caller
    assert_not call.own
    assert_not call.tool_error
    assert_operator call.duration_ms, :>=, 0
    assert_not_includes call.attributes.values.join(" "), "203.0.113.7"
  end

  test "a failing tool call is marked with its message, without the arguments" do
    mcp({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "get_erc20_info", arguments: { slug: "nope-eth" } } })

    assert_equal "unknown slug: nope-eth", JSON.parse(response.parsed_body.dig("result", "content", 0, "text"))["error"]
    call = McpCall.sole
    assert_equal [ "get_erc20_info", true, "unknown slug: nope-eth" ], [ call.tool, call.tool_error, call.error ]
    assert_nil McpCall.column_names.find { _1.include?("argument") }
  end

  test "an unknown tool is an error" do
    mcp({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "made_up", arguments: {} } })

    call = McpCall.sole
    assert call.tool_error
    assert_match(/made_up/, call.error)
  end

  test "each message of a batch gets its own row" do
    mcp([ { jsonrpc: "2.0", id: 1, method: "tools/list" }, { jsonrpc: "2.0", method: "notifications/initialized" } ])

    assert_equal %w[notifications/initialized tools/list], McpCall.pluck(:rpc_method).sort
    assert_equal [ true, true ], McpCall.pluck(:tool_error), "the transport rejects batch bodies"
    assert_equal [ response.status ], McpCall.distinct.pluck(:status)
  end

  test "an unparsable body still counts once" do
    post "/mcp", params: "{oops", headers: HEADERS

    assert_equal [ "(none)", true ], McpCall.pluck(:rpc_method, :tool_error).sole
  end

  test "a failed write never changes the response" do
    stub_class_method(McpCall, :insert_all!, ->(*) { raise ActiveRecord::StatementInvalid, "db down" }) do
      mcp({ jsonrpc: "2.0", id: 1, method: "tools/list" })
    end

    assert_response :success
    assert response.parsed_body.dig("result", "tools").any?
    assert_equal 0, McpCall.count
  end

  test "own: ?src= tag or an IP listed in MCP_OWN_IPS" do
    with_env("MCP_OWN_IPS" => "198.51.100.1, 2001:DB8:0:0::1") do
      [ "198.51.100.1", "2001:db8::1", "198.51.100.2" ].each do |ip|
        mcp({ jsonrpc: "2.0", id: 1, method: "tools/list" }, headers: CLOUDFLARE.merge("CF-Connecting-IP" => ip))
      end
      mcp({ jsonrpc: "2.0", id: 1, method: "tools/list" }, headers: CLOUDFLARE.merge("CF-Connecting-IP" => "198.51.100.3"), query: "?src=grokbot")
    end

    assert_equal [ true, true, false, true ], McpCall.order(:id).pluck(:own)
  end

  test "the caller IP is CF-Connecting-IP behind Cloudflare, else X-Forwarded-For, then REMOTE_ADDR" do
    list = { jsonrpc: "2.0", id: 1, method: "tools/list" }
    mcp(list, headers: CLOUDFLARE.merge("CF-Connecting-IP" => "203.0.113.1"))
    mcp(list, headers: { "X-Forwarded-For" => "203.0.113.2, 10.0.0.1" })
    mcp(list, headers: { "REMOTE_ADDR" => "203.0.113.3" })

    assert_equal %w[203.0.113.1 203.0.113.2 203.0.113.3].map { McpCall.ip_hash(_1) }, McpCall.order(:id).pluck(:caller)
  end

  test "a direct caller cannot pose as another IP, a country or one of our own" do
    with_env("MCP_OWN_IPS" => "198.51.100.1") do
      mcp({ jsonrpc: "2.0", id: 1, method: "tools/list" },
          headers: { "X-Forwarded-For" => "198.51.100.9", "CF-Connecting-IP" => "198.51.100.1", "CF-IPCountry" => "CA" })
    end

    call = McpCall.sole
    assert_equal McpCall.ip_hash("198.51.100.9"), call.caller
    assert_nil call.country
    assert_not call.own
  end

  test "REST calls are recorded, successes and failures" do
    get "/api/v1/get_erc20_info?slug=nope-eth&via=tg", headers: CLOUDFLARE.merge("CF-Connecting-IP" => "203.0.113.9")
    assert_response :unprocessable_entity
    get "/api/v1/made_up"
    assert_response :not_found
    stub_class_method(GetErc20InfoTool, :payload, ->(**) { { symbol: "USDC" } }) do
      get "/api/v1/get_erc20_info?slug=usdc-eth"
    end
    assert_response :success

    rows = McpCall.order(:id).pluck(:channel, :rpc_method, :tool, :tool_error, :status, :error)
    assert_equal [ "rest", "tools/call", "get_erc20_info", true, 422, "unknown slug: nope-eth" ], rows[0]
    assert_equal [ "rest", "tools/call", "made_up", true, 404, "unknown tool: made_up" ], rows[1]
    assert_equal [ "rest", "tools/call", "get_erc20_info", false, 200, nil ], rows[2]
    assert_equal "tg", McpCall.order(:id).first.via
  end

  test "a failed write never changes the REST response" do
    stub_class_method(McpCall, :create!, ->(*) { raise ActiveRecord::StatementInvalid, "db down" }) do
      get "/api/v1/made_up"
    end

    assert_response :not_found
  end

  private

  def mcp(payload, headers: {}, query: "")
    post "/mcp#{query}", params: payload.to_json, headers: HEADERS.merge(headers)
  end

  def with_env(values)
    original = values.keys.index_with { ENV[_1] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    original.each { |key, value| ENV[key] = value }
  end
end
