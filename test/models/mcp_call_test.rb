require "test_helper"
require "fugit"

class McpCallTest < ActiveSupport::TestCase
  test "the IP hash is stable within a month and changes with the month" do
    first = McpCall.ip_hash("203.0.113.1", at: Time.utc(2027, 1, 1))

    assert_equal first, McpCall.ip_hash("203.0.113.1", at: Time.utc(2027, 1, 31))
    assert_not_equal first, McpCall.ip_hash("203.0.113.1", at: Time.utc(2027, 2, 1))
    assert_match(/\A\h{16}\z/, first)
  end

  test "error text masks URLs and addresses and is cut to 255" do
    text = McpCall.error_text("failed https://rpc.example/v2/KEY for 0x#{'a' * 40} #{'x' * 400}")

    assert_equal 255, text.length
    assert_not_includes text, "KEY"
    assert_not_includes text, "a" * 40
  end

  test "purge_old! deletes rows older than 180 days" do
    old = create_call(created_at: 181.days.ago)
    kept = create_call(created_at: 179.days.ago)

    McpCall.purge_old!

    assert_equal [ kept.id ], McpCall.pluck(:id)
    assert_not McpCall.exists?(old.id)
  end

  test "the recurring task that purges is valid" do
    task = YAML.load_file(Rails.root.join("config/recurring.yml")).fetch("production").fetch("purge_old_mcp_calls")

    assert_equal "McpCall.purge_old!", task["command"]
    assert_kind_of Fugit::Cron, Fugit.parse(task["schedule"])
  end

  test "stats leave out own callers and count tools, clients and initializes" do
    now = Time.utc(2027, 1, 10, 12)
    create_call(created_at: now - 1.day, caller: "a", rpc_method: "initialize", client: "cursor", ua: "Cursor/1")
    create_call(created_at: now - 1.day, caller: "a", rpc_method: "tools/call", tool: "get_vault", ua: "Cursor/1")
    create_call(created_at: now - 1.day, caller: "a", rpc_method: "tools/call", tool: "get_vault", tool_error: true, ua: "Cursor/1")
    create_call(created_at: now - 2.days, caller: "b", rpc_method: "tools/call", tool: "made_up", tool_error: true, channel: "rest")
    # one own call takes the whole caller out
    create_call(created_at: now - 1.day, caller: "me", rpc_method: "initialize", own: true)
    create_call(created_at: now - 1.day, caller: "me", rpc_method: "tools/call", tool: "get_vault")
    create_call(created_at: now - 30.days, caller: "old", rpc_method: "initialize")

    stats = McpStats.call(days: 7, now: now)

    assert_equal [ 4, 2, 2 ], [ stats.requests, stats.callers, stats.tool_callers ]
    assert_equal [ [ "get_vault", 2, 1 ], [ McpStats::UNKNOWN_TOOL, 1, 1 ] ], stats.tools
    assert_equal [ [ "cursor", 1 ] ], stats.clients
    assert_includes stats.user_agents, [ "Cursor/1", 1 ]
    assert_equal 1, stats.daily_initializes.to_h[Date.new(2027, 1, 9)]
    assert_equal 1, stats.daily_initializes.sum(&:last)
    assert_equal 8, stats.daily_initializes.size
  end

  private

  def create_call(**attributes)
    McpCall.create!({ channel: "mcp", caller: "c", rpc_method: "tools/list", status: 200 }.merge(attributes))
  end
end
