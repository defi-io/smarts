require "test_helper"

class Marketing::LiveBoardTest < ActiveSupport::TestCase
  setup do
    Chains::Seeder.call
    @usdc = Contract.find_by!(catalog_slug: "usdc-eth")
    @usdc.update!(abi: [ { "type" => "function", "name" => "totalSupply" } ])
  end

  test "builds a tile from the contract's own adapter and skips contracts not indexed yet" do
    with_panel(market_cap_usd: 46e9, price_usd: 0.9998, symbol: "USDC") do
      tiles = Marketing::LiveBoard.call
      assert_equal [ "usdc-eth" ], tiles.map(&:slug)
      assert_equal [ :market_cap, 46e9, 0.9998 ], [ tiles.first.metric, tiles.first.value, tiles.first.detail ]
    end
  end

  test "leaves out a contract whose panel reports an error or has no price" do
    with_panel(error: "rpc down") { assert_empty Marketing::LiveBoard.call }
    with_panel(symbol: "USDC", market_cap_usd: nil) { assert_empty Marketing::LiveBoard.call }
  end

  test "leaves out a contract whose adapter raises" do
    stub_class_method(ProtocolAdapters::Base, :resolve, ->(_contract) { raise "boom" }) do
      assert_empty Marketing::LiveBoard.call
    end
  end

  private

  def with_panel(data, &block)
    adapter = ProtocolAdapters::GenericErc20Adapter.new(@usdc)
    adapter.define_singleton_method(:panel_data) { data }
    stub_class_method(ProtocolAdapters::Base, :resolve, ->(_contract) { adapter }, &block)
  end
end
