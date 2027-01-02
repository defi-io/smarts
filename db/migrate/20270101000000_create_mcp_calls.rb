# frozen_string_literal: true

# One row per MCP JSON-RPC message or REST tool call. Same table name and
# field meanings as defiagent's mcp_calls, so the two sites can be compared.
# Tool arguments and raw IPs are not stored.
class CreateMcpCalls < ActiveRecord::Migration[8.1]
  def change
    create_table :mcp_calls do |t|
      t.datetime :created_at, null: false
      t.string :channel, null: false # mcp | rest
      t.string :caller, null: false # keyed hash of the IP, changes every month (McpCall.ip_hash)
      t.string :rpc_method, null: false
      t.string :tool
      t.boolean :tool_error, null: false, default: false
      t.string :error
      t.integer :status, null: false
      t.string :client # clientInfo.name, on initialize only
      t.string :client_version
      t.string :ua
      t.string :country
      t.string :via # ?via= channel tag; the caller still counts
      t.string :src # ?src= tag of our own clients
      t.boolean :own, null: false, default: false # internal traffic, left out of mcp:stats
      t.integer :duration_ms
      t.index :created_at
      t.index [ :caller, :created_at ]
    end
  end
end
