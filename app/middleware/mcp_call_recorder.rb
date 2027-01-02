# frozen_string_literal: true

# Records every POST to /mcp in mcp_calls, one row per JSON-RPC message.
# Recording never changes or breaks the response: every failure is logged
# and swallowed.
class McpCallRecorder
  MAX_BODY_BYTES = 5.megabytes

  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless env["REQUEST_METHOD"] == "POST"

    messages = read_messages(env) # before the transport consumes the body
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = @app.call(env)
    record(env, messages, response, ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round)
    response
  end

  private

  def read_messages(env)
    input = env["rack.input"]
    return [] unless input.respond_to?(:rewind)

    begin
      body = input.read(MAX_BODY_BYTES)
    ensure
      input.rewind
    end
    Array.wrap(JSON.parse(body.to_s)).grep(Hash)
  rescue StandardError => e
    Rails.logger.warn("[McpCallRecorder] unreadable body: #{e.class}")
    []
  end

  def record(env, messages, response, duration_ms)
    status, _headers, body = response
    base = McpCall.request_attributes(Rack::Request.new(env)).merge(channel: "mcp", status: status, duration_ms: duration_ms)
    errors = errors_by_id(status, body)

    rows = (messages.presence || [ {} ]).map do |message|
      params = message["params"].is_a?(Hash) ? message["params"] : {}
      method = McpCall.clean(message["method"], 64)
      info = method == "initialize" && params["clientInfo"].is_a?(Hash) ? params["clientInfo"] : {}
      # an error with a null id is about the whole request (bad Host, batch body ...)
      error = (errors[message["id"]] if message.key?("id")) || errors[nil]
      base.merge(
        rpc_method: method || "(none)",
        tool: (McpCall.clean(params["name"], 64) if method == "tools/call"),
        tool_error: !error.nil?,
        error: (McpCall.error_text(error) if error),
        client: McpCall.clean(info["name"], 100),
        client_version: McpCall.clean(info["version"], 50)
      )
    end
    McpCall.insert_all!(rows)
  rescue StandardError => e
    Rails.logger.warn("[McpCallRecorder] not recorded: #{e.class}: #{e.message.to_s.slice(0, 200)}")
  end

  # { JSON-RPC id => message } for JSON-RPC errors and tool results marked
  # isError. Only an in-memory body is read; a streamed one is left alone.
  def errors_by_id(status, body)
    errors = {}
    if body.is_a?(Array) && body.all?(String)
      text = body.join
      texts = text.lstrip.start_with?("{", "[") ? [ text ] : text.lines.filter_map { _1.delete_prefix("data:").strip if _1.start_with?("data:") }
      texts.flat_map { Array.wrap(parse_json(_1)) }.grep(Hash).each do |reply|
        if reply["error"]
          errors[reply["id"]] = rpc_error_message(reply["error"])
        elsif reply["result"].is_a?(Hash) && reply["result"]["isError"]
          errors[reply["id"]] = tool_error_message(reply["result"])
        end
      end
    end
    errors[nil] ||= "HTTP #{status}" if status >= 400
    errors
  end

  def rpc_error_message(error)
    return error.to_s unless error.is_a?(Hash)

    [ error["message"], (error["data"] if error["data"].is_a?(String)) ].compact.join(": ")
  end

  def tool_error_message(result)
    text = Array(result["content"]).grep(Hash).filter_map { _1["text"] }.first.to_s
    payload = parse_json(text)
    (payload.is_a?(Hash) && payload["error"].presence || text).to_s
  end

  def parse_json(text)
    JSON.parse(text)
  rescue JSON::ParserError
    nil
  end
end
