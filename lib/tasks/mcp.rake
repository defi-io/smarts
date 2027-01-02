# frozen_string_literal: true

namespace :mcp do
  desc "MCP and REST usage from mcp_calls, internal traffic left out: DAYS=7"
  task stats: :environment do
    stats = McpStats.call(days: Integer(ENV.fetch("DAYS", "7")))
    section = lambda do |title, rows|
      puts "\n#{title}"
      puts "  (none)" if rows.empty?
      rows.each { |name, count| puts format("  %-60s %6d", name.to_s.presence || "(none)", count) }
    end

    puts "MCP stats, last #{stats.days} days, own traffic left out (caller = monthly keyed IP hash)"
    puts "  requests: #{stats.requests}"
    puts "  distinct callers: #{stats.callers}"
    puts "  callers that called a tool: #{stats.tool_callers}"

    puts "\nTools (calls / errors)"
    puts "  (none)" if stats.tools.empty?
    stats.tools.each { |tool, calls, errors| puts format("  %-60s %6d / %d", tool, calls, errors) }

    section.call("Channels (callers)", stats.channels)
    section.call("Clients, from initialize (callers)", stats.clients.first(20))
    section.call("User-Agents (callers)", stats.user_agents.first(20).map { |ua, count| [ ua.to_s.slice(0, 60), count ] })
    section.call("?via= tags (callers)", stats.via)
    section.call("initialize per day, UTC", stats.daily_initializes)
  end
end
