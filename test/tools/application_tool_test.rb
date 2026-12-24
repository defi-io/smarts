require "test_helper"

class ApplicationToolTest < ActiveSupport::TestCase
  setup do
    @contract = contracts(:uni_token)
  end

  test "resolve_contract finds an indexed contract on a supported chain" do
    assert_equal [ chains(:ethereum), @contract ], ApplicationTool.resolve_contract(chain: "eth", address: @contract.address)
  end

  test "resolve_contract rejects a retired chain even though its row still exists" do
    linea = Chain.create!(name: "Linea", slug: "linea", chain_id: 59144, explorer_api_url: "https://api.etherscan.io/v2/api")
    contract = Contract.create!(chain: linea, address: "0x" + "1" * 40, name: "FakeToken")

    assert_equal({ error: "unknown chain: linea" }, ApplicationTool.resolve_contract(chain: "linea", address: contract.address))
  end

  test "resolve_token accepts addresses and same-chain curated slugs" do
    assert_equal [ "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", nil ], ApplicationTool.resolve_token("eth", "0xA0b86991c6218b36c1d19d4a2e9eB0cE3606eB48")
    assert_equal [ "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", nil ], ApplicationTool.resolve_token("eth", "usdc-eth")
    assert_equal "usdc-eth is on eth, not base", ApplicationTool.resolve_token("base", "usdc-eth").last[:error]
    assert_match(/0x address or a curated slug/, ApplicationTool.resolve_token("eth", "USDC").last[:error])
  end

  test "text_response flags error payloads as MCP isError" do
    failed = ApplicationTool.text_response({ error: "unknown slug: nope-eth" }).to_h
    ok = ApplicationTool.text_response({ chain: "eth", error: nil }).to_h

    assert_equal true, failed[:isError]
    assert_equal false, ok[:isError]
    assert_equal({ "error" => "unknown slug: nope-eth" }, JSON.parse(failed[:content].first[:text]))
  end
end
