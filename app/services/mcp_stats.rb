# frozen_string_literal: true

# Usage summary from mcp_calls for `bin/rails mcp:stats`. As in defiagent's
# funnel, a caller with any internal (own) call in the window is left out
# entirely. A caller is a monthly keyed IP hash, so a window that crosses a
# month boundary can count one caller twice.
class McpStats
  UNKNOWN_TOOL = "(unknown tool)"

  Result = Struct.new(:days, :requests, :callers, :tool_callers, :channels, :tools, :clients, :user_agents,
                      :daily_initializes, :via, keyword_init: true)

  def self.call(days: 7, now: Time.current)
    new(days: days, now: now).call
  end

  def initialize(days:, now:)
    @days = days
    @now = now
    @since = now - days.days
  end

  def call
    window = McpCall.where(created_at: @since..@now)
    scope = window.where.not(caller: window.where(own: true).select(:caller))
    tool_calls = scope.where(rpc_method: "tools/call")

    Result.new(
      days: @days,
      requests: scope.count,
      callers: scope.distinct.count(:caller),
      tool_callers: tool_calls.distinct.count(:caller),
      channels: ranked(scope.group(:channel).distinct.count(:caller)),
      tools: tool_rows(tool_calls),
      clients: ranked(scope.where.not(client: nil).group(:client).distinct.count(:caller)),
      user_agents: ranked(scope.group(:ua).distinct.count(:caller)),
      daily_initializes: daily_initializes(scope),
      via: ranked(scope.where.not(via: nil).group(:via).distinct.count(:caller))
    )
  end

  private

  # most first, ties by name
  def ranked(counts)
    counts.sort_by { |name, count| [ -count, name.to_s ] }
  end

  # [ tool, calls, errors ]; made-up names (directory probes) share one row
  def tool_rows(tool_calls)
    known = Api::V1::ToolsController::TOOL_MAP.keys + %w[list_article_drafts publish_article validate_article_draft]
    rows = Hash.new { |hash, tool| hash[tool] = [ 0, 0 ] }
    tool_calls.group(:tool, :tool_error).count.each do |(tool, failed), count|
      row = rows[known.include?(tool) ? tool : UNKNOWN_TOOL]
      row[0] += count
      row[1] += count if failed
    end
    rows.map { |tool, (calls, errors)| [ tool, calls, errors ] }.sort_by { |tool, calls, _| [ -calls, tool ] }
  end

  # every UTC day of the window, including days with none
  def daily_initializes(scope)
    counts = scope.where(rpc_method: "initialize").group(Arel.sql("DATE(created_at)")).count
    (@since.utc.to_date..@now.utc.to_date).map { |day| [ day, counts.fetch(day, 0) ] }
  end
end
