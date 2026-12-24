require "test_helper"

class ProtocolAdapters::Erc4626VaultAdapterTest < ActionDispatch::IntegrationTest
  VAULT  = "0x#{'a1' * 20}"
  ASSET  = "0x#{'b2' * 20}"
  MORPHO = "0x#{'c3' * 20}"
  WBTC   = "0x#{'d4' * 20}"
  BTC_MARKET  = ("\x01" * 32).b
  IDLE_MARKET = ("\x02" * 32).b
  EMPTY_MARKET = ("\x03" * 32).b

  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @contract = Contract.create!(chain: chains(:ethereum), address: VAULT, name: "MetaMorpho", abi: vault_abi)

    @chain_state = {
      [ VAULT, "name" ] => [ "Test USDC Vault" ], [ VAULT, "symbol" ] => [ "tvUSDC" ], [ VAULT, "decimals" ] => [ 18 ],
      [ VAULT, "totalSupply" ] => [ 900 * 10**18 ], [ VAULT, "asset" ] => [ ASSET ], [ VAULT, "totalAssets" ] => [ 1_000 * 10**6 ],
      [ VAULT, "convertToAssets", 10**18 ] => [ 1_111_111 ],
      [ ASSET, "symbol" ] => [ "USDC" ], [ ASSET, "decimals" ] => [ 6 ]
    }
    @morpho_state = {
      [ VAULT, "MORPHO" ] => [ MORPHO ], [ VAULT, "fee" ] => [ 10**17 ], [ VAULT, "timelock" ] => [ 604_800 ],
      [ VAULT, "withdrawQueueLength" ] => [ 3 ],
      [ VAULT, "withdrawQueue", 0 ] => [ IDLE_MARKET ], [ VAULT, "withdrawQueue", 1 ] => [ BTC_MARKET ], [ VAULT, "withdrawQueue", 2 ] => [ EMPTY_MARKET ],
      # 1e6 virtual shares: shares are worth 1/1e6 of an asset unit at the start.
      [ MORPHO, "position", BTC_MARKET, VAULT ] => [ 750 * 10**12, 0, 0 ],
      [ MORPHO, "market", BTC_MARKET ] => [ 2_000 * 10**6, 2_000 * 10**12, 1_800 * 10**6, 0, 0, 0 ],
      [ MORPHO, "idToMarketParams", BTC_MARKET ] => [ ASSET, WBTC, ASSET, ASSET, 86 * 10**16 ],
      [ MORPHO, "position", IDLE_MARKET, VAULT ] => [ 250 * 10**12, 0, 0 ],
      [ MORPHO, "market", IDLE_MARKET ] => [ 250 * 10**6, 250 * 10**12, 0, 0, 0, 0 ],
      [ MORPHO, "idToMarketParams", IDLE_MARKET ] => [ ASSET, "0x#{'0' * 40}", ASSET, ASSET, 0 ],
      [ MORPHO, "position", EMPTY_MARKET, VAULT ] => [ 0, 0, 0 ],
      [ MORPHO, "market", EMPTY_MARKET ] => [ 0, 0, 0, 0, 0, 0 ],
      [ MORPHO, "idToMarketParams", EMPTY_MARKET ] => [ ASSET, WBTC, ASSET, ASSET, 0 ],
      [ WBTC, "symbol" ] => [ "WBTC" ]
    }
  end

  teardown { Rails.cache = @original_cache }

  test "a vault resolves to this adapter, a plain ERC-20 does not" do
    assert_instance_of ProtocolAdapters::Erc4626VaultAdapter, ProtocolAdapters::Base.resolve(@contract)

    Rails.cache.clear
    @contract.abi = vault_abi.reject { |f| f["name"] == "convertToAssets" }
    assert_instance_of ProtocolAdapters::GenericErc20Adapter, ProtocolAdapters::Base.resolve(@contract)
  end

  test "is classified as a vault rather than a plain ERC-20" do
    assert_equal "ERC-4626 Vault", ContractDocument::Classifier.call(@contract).display_name
  end

  test "reads asset, total assets, share price and TVL" do
    data = with_chain(@chain_state) { panel }

    assert_equal "tvUSDC", data[:symbol]
    assert_equal({ address: ASSET, symbol: "USDC", decimals: 6 }, data[:asset])
    assert_in_delta 1_000, data[:total_assets]
    assert_in_delta 1.111111, data[:share_price], 1e-9
    assert_equal 999.0, data[:tvl_usd]
    assert_nil data[:morpho]
  end

  test "lists a Morpho vault's markets, largest first, without the empty ones" do
    data = with_chain(@chain_state.merge(@morpho_state)) { panel }
    btc, idle = data[:morpho][:markets]

    assert_equal 2, data[:morpho][:markets].size
    assert_equal [ 0.1, 604_800 ], data[:morpho].values_at(:fee, :timelock_seconds)
    assert_equal "0x#{'01' * 32}", btc[:id]
    assert_equal [ "WBTC", 0.86, false ], btc.values_at(:collateral_symbol, :lltv, :idle)
    assert_in_delta 750, btc[:supplied], 0.01
    assert_in_delta 0.75, btc[:share], 0.0001
    assert_in_delta 0.9, btc[:utilization], 0.0001
    assert_equal [ true, nil, 0.0 ], idle.values_at(:idle, :collateral_symbol, :utilization)
  end

  test "says so when the vault's assets can't be read" do
    assert_equal "could not read vault assets", with_chain(@chain_state.except([ VAULT, "asset" ])) { panel }[:error]
    Rails.cache.clear
    assert_equal "could not read vault assets", with_chain(@chain_state.except([ ASSET, "decimals" ])) { panel }[:error]
    Rails.cache.clear
    assert_equal "could not read token metadata", with_chain({}) { panel }[:error]
  end

  test "keeps the panel when the price source is down" do
    data = with_chain(@chain_state, prices: ->(**) { raise DefiLlamaClient::Error, "down" }) { panel }
    assert_nil data[:tvl_usd]
    assert_in_delta 1_000, data[:total_assets]
  end

  test "the live panel and the markdown page show the vault" do
    with_chain(@chain_state.merge(@morpho_state)) do
      get "/eth/#{VAULT}/live"
      assert_response :success
      assert_select "dd", text: "1,000 USDC"
      assert_select "dd", text: "1.111111 USDC"
      assert_select "dd", text: "168h"
      assert_select "tbody tr", 2
      assert_select "td", text: "WBTC"
      assert_select "td", text: "Idle"

      get "/cn/eth/#{VAULT}/live"
      assert_match "存款借给了哪些市场", response.body
      refute_match(/translation missing/i, response.body)

      get "/eth/#{VAULT}.md"
      assert_match "**Total assets:** 1,000.0 USDC ($999)", response.body
      assert_match "_Tokenized vault: shares", response.body
      assert_match "**Timelock on changes:** 168h", response.body
      assert_match "**Lent against WBTC:** 750 (75.00% of the vault)", response.body
      assert_match "**Lent against nothing (idle):** 250", response.body
    end
  end

  test "the live panel and the markdown page report a read failure" do
    with_chain({}) do
      get "/eth/#{VAULT}/live"
      assert_select ".alert", /could not read token metadata/
      get "/eth/#{VAULT}.md"
      assert_match "_Could not read vault state: could not read token metadata_", response.body
    end
  end

  test "get_vault returns the vault and rejects other contracts" do
    with_chain(@chain_state.merge(@morpho_state)) do
      result = GetVaultTool.payload(chain: "eth", address: VAULT)
      assert_equal [ "tvUSDC", VAULT, "eth", 999.0 ], result.values_at(:symbol, :address, :chain, :tvl_usd)
      assert_equal 2, result[:morpho][:markets].size

      get api_v1_tool_path(tool_name: "get_vault", chain: "eth", address: VAULT)
      assert_response :success
      assert_equal "tvUSDC", response.parsed_body["symbol"]
    end
    Rails.cache.clear
    with_chain({}) { assert_equal({ error: "could not read token metadata" }, GetVaultTool.payload(chain: "eth", address: VAULT)) }

    Rails.cache.clear
    @contract.update!(abi: vault_abi.first(6))
    assert_equal({ error: "not an ERC-4626 vault" }, GetVaultTool.payload(chain: "eth", address: VAULT))
    assert GetVaultTool.payload(slug: "no-such-slug")[:error].present?
  end

  private

  def panel = ProtocolAdapters::Base.resolve(@contract).panel_data

  def vault_abi
    %w[totalSupply() balanceOf(address) transfer(address,uint256) transferFrom(address,address,uint256) approve(address,uint256)
       allowance(address,address) asset() totalAssets() convertToAssets(uint256) deposit(uint256,address) redeem(uint256,address,address)].map do |signature|
      name, types = signature.delete(")").split("(")
      { "type" => "function", "name" => name, "inputs" => types.to_s.split(",").map { |t| { "type" => t } },
        "outputs" => [ { "type" => "uint256" } ], "stateMutability" => "nonpayable" }
    end
  end

  def no_events
    ContractEvents::RecentFetcher::Result.new(contract: VAULT, chain: "eth", latest_block: 123, from_block: 1, count: 0, events: [])
  end

  # Answers multicalls from { [target, function, *args] => values }.
  def with_chain(state, prices: ->(chain:, addresses:) { addresses.to_h { |a| [ a, { "price" => 0.999 } ] } }, &block)
    multicall = lambda do |chain:, calls:|
      results = calls.map do |c|
        values = state[[ c.target, c.function["name"], *c.args ]]
        ChainReader::Multicall3Client::Result.new(success: !values.nil?, values: values)
      end
      ChainReader::Multicall3Client::Batch.new(block_number: 123, results: results)
    end
    stub_class_method(ChainReader::Multicall3Client, :call, multicall) do
      stub_class_method(DefiLlamaClient, :fetch_prices, prices) do
        stub_class_method(ContractEvents::RecentFetcher, :call, ->(**) { no_events }, &block)
      end
    end
  end
end
