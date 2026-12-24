# frozen_string_literal: true

module ProtocolAdapters
  # ERC-4626 vaults: a share token over one underlying asset. Everything the
  # ERC-20 panel shows still applies; this adds the asset, total assets and the
  # share price. For Morpho Vaults (V1, "MetaMorpho") it also lists the Morpho
  # Blue markets the deposits are lent to.
  class Erc4626VaultAdapter < GenericErc20Adapter
    fn = ->(name, inputs, outputs) { { "name" => name, "inputs" => inputs.map { |t| { "type" => t } }, "outputs" => outputs.map { |t| { "type" => t } } } }

    ASSET             = fn.call("asset", [], %w[address])
    TOTAL_ASSETS      = fn.call("totalAssets", [], %w[uint256])
    CONVERT_TO_ASSETS = fn.call("convertToAssets", %w[uint256], %w[uint256])
    REQUIRED_SELECTORS = [ ASSET, TOTAL_ASSETS, CONVERT_TO_ASSETS, fn.call("deposit", %w[uint256 address], []), fn.call("redeem", %w[uint256 address address], []) ]
                         .map { |f| ChainReader::Base.selector(ChainReader::Base.function_signature(f)).downcase }.freeze

    MORPHO         = fn.call("MORPHO", [], %w[address])
    FEE            = fn.call("fee", [], %w[uint96])
    TIMELOCK       = fn.call("timelock", [], %w[uint256])
    QUEUE_LENGTH   = fn.call("withdrawQueueLength", [], %w[uint256])
    QUEUE          = fn.call("withdrawQueue", %w[uint256], %w[bytes32])
    POSITION       = fn.call("position", %w[bytes32 address], %w[uint256 uint128 uint128])
    MARKET         = fn.call("market", %w[bytes32], %w[uint128 uint128 uint128 uint128 uint128 uint128])
    MARKET_PARAMS  = fn.call("idToMarketParams", %w[bytes32], %w[address address address address uint256])
    MAX_MARKETS    = 30 # the vault contract's own queue limit
    ZERO_ADDRESS   = "0x#{'0' * 40}"

    def self.type_tag
      "erc4626_vault"
    end

    def self.matches?(contract)
      selectors = contract_selectors(contract)
      (ERC20_REQUIRED_SELECTORS + REQUIRED_SELECTORS).all? { |s| selectors.include?(s) }
    end

    def protocol_name
      "ERC-4626 Vault"
    end

    def description
      "Tokenized vault: shares represent a claim on one underlying asset."
    end

    private

    def cache_key
      "protocol_panel:erc4626_vault:v1:#{chain.slug}:#{contract.address}"
    end

    def read_panel_data
      data = super
      return data if data[:error]

      vault = read_vault(data[:decimals].to_i)
      return { error: "could not read vault assets" } unless vault

      asset_price = fetch_asset_price(vault[:asset][:address])
      total = vault[:total_assets]
      data.merge(vault).merge(
        asset_price_usd: asset_price,
        tvl_usd: asset_price && (total * asset_price).round(2),
        morpho: read_morpho(vault[:asset], total)
      )
    end

    def read_vault(share_decimals)
      head = read(contract.address, [ ASSET ], [ TOTAL_ASSETS ], [ CONVERT_TO_ASSETS, [ 10**share_decimals ] ])
      asset, total_assets, per_share = head.map { |v| v&.first }
      return unless asset && total_assets

      symbol, decimals = read(asset, [ ERC20_SYMBOL ], [ ERC20_DECIMALS ]).map { |v| v&.first }
      return unless decimals

      {
        asset: { address: asset.downcase, symbol: symbol, decimals: decimals },
        total_assets: total_assets.to_f / 10**decimals,
        share_price: per_share && per_share.to_f / 10**decimals
      }
    end

    # nil when this isn't a MetaMorpho vault or its markets can't be read.
    def read_morpho(asset, total_assets)
      morpho, fee, timelock, length = read(contract.address, [ MORPHO ], [ FEE ], [ TIMELOCK ], [ QUEUE_LENGTH ]).map { |v| v&.first }
      return unless morpho && length

      ids = read(contract.address, *Array.new([ length, MAX_MARKETS ].min) { |i| [ QUEUE, [ i ] ] }).filter_map { |v| v&.first }
      rows = read(morpho, *ids.flat_map { |id| [ [ POSITION, [ id, contract.address ] ], [ MARKET, [ id ] ], [ MARKET_PARAMS, [ id ] ] ] }).each_slice(3)
      markets = ids.zip(rows).filter_map { |id, (position, market, params)| market_row(id, position, market, params, asset[:decimals], total_assets) }

      { fee: fee && fee / 1e18, timelock_seconds: timelock, markets: with_collateral_symbols(markets).sort_by { |m| -m[:supplied] } }
    end

    def market_row(id, position, market, params, decimals, total_assets)
      return unless position && market && params

      # Morpho Blue's own share math, including its virtual shares and assets.
      supplied = position[0] * (market[0] + 1) / (market[1] + 1_000_000)
      return if supplied.zero?

      supplied = supplied.to_f / 10**decimals
      {
        id: "0x#{id.unpack1('H*')}",
        collateral: params[1].downcase,
        lltv: params[4] / 1e18,
        supplied: supplied,
        share: total_assets.positive? ? supplied / total_assets : nil,
        utilization: market[0].positive? ? market[2].to_f / market[0] : 0.0
      }
    end

    # Idle markets have no collateral token.
    def with_collateral_symbols(markets)
      tokens = markets.map { |m| m[:collateral] }.uniq - [ ZERO_ADDRESS ]
      calls = tokens.map { |t| ChainReader::Multicall3Client::Call.new(target: t, function: ERC20_SYMBOL) }
      results = calls.any? ? ChainReader::Multicall3Client.call(chain: chain, calls: calls).results : []
      symbols = tokens.zip(results.map { |r| r.success ? r.values.first : nil }).to_h
      markets.map { |m| m.merge(collateral_symbol: symbols[m[:collateral]], idle: m[:collateral] == ZERO_ADDRESS) }
    end

    def fetch_asset_price(address)
      DefiLlamaClient.fetch_prices(chain: chain, addresses: [ address ]).dig(address, "price")
    rescue DefiLlamaClient::Error => e
      Rails.logger.warn("[Erc4626VaultAdapter] price fetch failed: #{e.message}")
      nil
    end

    # Each request is [function, args]; returns decoded values, nil per failure.
    def read(target, *requests)
      return [] if requests.empty?

      calls = requests.map { |function, args| ChainReader::Multicall3Client::Call.new(target: target, function: function, args: args) }
      ChainReader::Multicall3Client.call(chain: chain, calls: calls).results.map { |r| r.success ? r.values : nil }
    rescue StandardError => e
      Rails.logger.warn("[Erc4626VaultAdapter] read failed: #{e.class}: #{e.message}")
      requests.map { nil }
    end
  end
end
