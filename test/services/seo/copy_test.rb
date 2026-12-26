require "test_helper"
require "ostruct"

class Seo::CopyTest < ActiveSupport::TestCase
  test "homepage copy includes curated item labels when present" do
    description = Seo::Copy.homepage(featured_items: [
      { symbol: "USDC" },
      { name: "Uniswap V3" }
    ])

    assert_match "USDC", description
    assert_match "Uniswap V3", description
    assert_match "AI agent", description
  end

  test "contract copy switches between classification-aware and generic text" do
    classification = OpenStruct.new(display_name: "ERC-20 Token")

    with_classification = Seo::Copy.contract(
      contract_name: "USD Coin",
      chain_name: "Ethereum",
      classification: classification,
      address: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48"
    )
    generic = Seo::Copy.contract(
      contract_name: "Thing",
      chain_name: "Ethereum",
      classification: nil,
      address: "0xabc"
    )

    assert_match "USD Coin (ERC-20 Token) contract address on Ethereum: 0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.", with_classification
    assert_match "Thing contract address on Ethereum: 0xabc.", generic
  end

  test "contract title leads with the contract-address keyword and shortens the address" do
    assert_equal "USDC Contract Address on Ethereum (0xa0b8…eb48)",
      Seo::Copy.contract_title(contract_name: "USDC", chain_name: "Ethereum", address: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48")
    assert_equal "Thing Contract Address on Base", Seo::Copy.contract_title(contract_name: "Thing", chain_name: "Base")
  end
end
