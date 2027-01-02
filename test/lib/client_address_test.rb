require "test_helper"

class ClientAddressTest < ActiveSupport::TestCase
  KAMAL_PROXY = "172.18.0.26" # what Thruster appends in production

  # the request as Puma sees it behind kamal-proxy and Thruster
  def behind_proxies(peer, headers = {})
    request({ "REMOTE_ADDR" => "127.0.0.1", "HTTP_X_FORWARDED_FOR" => "#{peer}, #{KAMAL_PROXY}" }.merge(headers))
  end

  def request(env) = ActionDispatch::Request.new(Rack::MockRequest.env_for("/", env))

  FORGED = { "HTTP_CF_CONNECTING_IP" => "203.0.113.7", "HTTP_CF_IPCOUNTRY" => "CA" }.freeze

  test "from a Cloudflare address the CF headers are believed" do
    r = behind_proxies("172.70.1.1", FORGED)
    assert_equal "203.0.113.7", ClientAddress.ip(r)
    assert_equal "CA", ClientAddress.country(r)
  end

  test "from any other address the CF headers are ignored" do
    r = behind_proxies("198.51.100.9", FORGED)
    assert_equal "198.51.100.9", ClientAddress.ip(r)
    assert_nil ClientAddress.country(r)
  end

  test "only the address next to our proxies counts, not ones further left" do
    r = behind_proxies("172.70.1.1, 198.51.100.9", FORGED)
    assert_equal "198.51.100.9", ClientAddress.ip(r)
  end

  test "a Forwarded or Client-Ip header changes nothing" do
    r = behind_proxies("198.51.100.9", FORGED.merge("HTTP_FORWARDED" => "for=172.70.1.1", "HTTP_CLIENT_IP" => "172.70.1.1"))
    assert_equal "198.51.100.9", ClientAddress.ip(r)
  end

  test "IPv6" do
    assert_equal "2001:db8::7", ClientAddress.ip(behind_proxies("2606:4700:10::1", "HTTP_CF_CONNECTING_IP" => "2001:db8::7"))
    assert_equal "2001:db8::9", ClientAddress.ip(behind_proxies("2001:db8::9", FORGED))
    assert ClientAddress.cloudflare?("::ffff:172.70.1.1")
    assert_not ClientAddress.cloudflare?("172.64.0.0/13")
    assert_not ClientAddress.cloudflare?("nonsense")
  end

  test "development and tests, with no proxy: the local address, CF headers ignored" do
    r = request(FORGED.merge("REMOTE_ADDR" => "127.0.0.1"))
    assert_equal "127.0.0.1", ClientAddress.ip(r)
    assert_nil ClientAddress.country(r)
  end

  # Docker's userland proxy hides an IPv6 client behind the bridge gateway: never Cloudflare, so nothing is believed
  test "a connection seen only as a private address is not Cloudflare" do
    assert_equal "172.18.0.1", ClientAddress.ip(behind_proxies("172.18.0.1", FORGED))
  end
end
