# frozen_string_literal: true

require "ipaddr"

# The visitor's address and country. CF-Connecting-IP and CF-IPCountry are believed only when the connection to our
# origin came from Cloudflare: the origin also answers direct connections, and there any client can write them.
#
# The connecting address: kamal-proxy (TLS on, forward_headers off) drops the client's X-Forwarded-For and writes the
# address it accepted the connection from; Thruster then appends kamal-proxy's own private address. So it is the
# right-most public address in X-Forwarded-For + REMOTE_ADDR. Turning forward_headers on, or putting another proxy
# in front of kamal-proxy, means revisiting this.
module ClientAddress
  # https://www.cloudflare.com/ips-v4 and https://www.cloudflare.com/ips-v6, fetched 2027-01-01
  CLOUDFLARE_RANGES = %w[
    173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 141.101.64.0/18 108.162.192.0/18
    190.93.240.0/20 188.114.96.0/20 197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13
    104.24.0.0/14 172.64.0.0/13 131.0.72.0/22
    2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32 2405:8100::/32 2a06:98c0::/29 2c0f:f248::/32
  ].map { IPAddr.new(_1) }.freeze

  class << self
    # the visitor: CF-Connecting-IP when Cloudflare connected to us, otherwise the connecting address itself
    def ip(request)
      peer = peer_ip(request)
      (cloudflare?(peer) && request.get_header("HTTP_CF_CONNECTING_IP").presence) || peer
    end

    # CF-IPCountry, or nil when the request did not come through Cloudflare
    def country(request)
      request.get_header("HTTP_CF_IPCOUNTRY") if cloudflare?(peer_ip(request))
    end

    # the address that connected to our origin; with no public address at all (development, tests), the first one
    def peer_ip(request)
      hops = [ request.get_header("HTTP_X_FORWARDED_FOR"), request.get_header("REMOTE_ADDR") ]
        .join(",").split(",").map(&:strip).reject(&:empty?)
      hops.reverse_each.find { !internal?(_1) } || hops.first.to_s
    end

    def cloudflare?(address)
      ip = parse(address)
      !ip.nil? && CLOUDFLARE_RANGES.any? { _1.include?(ip) }
    end

    private

    def internal?(address)
      ip = parse(address)
      !ip.nil? && (ip.private? || ip.loopback? || ip.link_local?)
    end

    # one address, not a range; ::ffff:a.b.c.d counts as a.b.c.d
    def parse(address)
      IPAddr.new(address.to_s).native unless address.to_s.include?("/")
    rescue IPAddr::Error
      nil
    end
  end
end
