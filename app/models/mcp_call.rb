# frozen_string_literal: true

# One MCP JSON-RPC message (McpCallRecorder) or REST tool call
# (Api::V1::ToolsController). Tool arguments and raw IPs are never stored.
class McpCall < ApplicationRecord
  KEEP = 180.days

  class << self
    def purge_old!
      where(created_at: ...KEEP.ago).delete_all
    end

    # The columns that come from the HTTP request itself. A caller is internal
    # (own) when it carries a ?src= tag or its IP is listed in MCP_OWN_IPS.
    def request_attributes(request, now: Time.current)
      ip = client_ip(request)
      src = tag_param(request, "src")
      caller = ip_hash(ip, at: now)
      {
        created_at: now,
        caller: caller,
        ua: clean(request.user_agent, 200),
        country: clean(request.get_header("HTTP_CF_IPCOUNTRY"), 2),
        via: tag_param(request, "via"),
        src: src,
        own: src.present? || own_ips.any? { ip_hash(_1, at: now) == caller }
      }
    end

    # Behind Cloudflare the visitor is in CF-Connecting-IP; otherwise Rack reads
    # X-Forwarded-For (set by the proxy) and then REMOTE_ADDR.
    def client_ip(request)
      normalize_ip(request.get_header("HTTP_CF_CONNECTING_IP").presence || request.ip)
    end

    # Keyed hash that changes every month: enough to count distinct callers,
    # not a stored address.
    def ip_hash(ip, at: Time.current)
      @ip_key ||= Rails.application.key_generator.generate_key("smarts mcp ip hash", 32)
      OpenSSL::HMAC.hexdigest("SHA256", @ip_key, "#{at.utc.strftime('%Y-%m')}|#{ip}")[0, 16]
    end

    # Error messages can echo input or upstream URLs (an RPC URL carries its
    # API key), so URLs and addresses are masked before storing.
    def error_text(message)
      clean(message.to_s.scrub.gsub(%r{https?://\S+}, "<url>").gsub(/0x\h{40,}/, "0x…"), 255)
    end

    # A client-supplied string made safe to insert, cut to +limit+ characters.
    def clean(value, limit)
      value.to_s.dup.force_encoding(Encoding::UTF_8).scrub.delete("\u0000").slice(0, limit).presence
    end

    private

    def own_ips
      ENV.fetch("MCP_OWN_IPS", "").split(/[\s,]+/).compact_blank.map { normalize_ip(_1) }
    end

    # one spelling per address (IPv6 has several)
    def normalize_ip(ip)
      IPAddr.new(ip.to_s.strip).to_s
    rescue IPAddr::Error
      ip.to_s.strip
    end

    def tag_param(request, name)
      tag = request.GET[name].to_s
      tag.downcase if tag.match?(/\A[a-z0-9_-]{1,32}\z/i)
    rescue StandardError
      nil
    end
  end
end
