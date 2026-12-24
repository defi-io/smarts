# frozen_string_literal: true

module Marketing
  # The homepage's live figures: a handful of curated contracts, each read
  # through the same protocol adapter as its own page. A contract that isn't
  # indexed yet, or whose read fails, is left out rather than shown empty.
  class LiveBoard
    SLUGS = %w[usdc-eth usdt-eth aavev3-pool-eth univ3-usdc-weth-eth].freeze
    CACHE_TTL = 60.seconds

    Tile = Struct.new(:slug, :title, :metric, :value, :detail, keyword_init: true)

    def self.call
      cached = Rails.cache.read("marketing:live_board")
      return cached if cached

      tiles = SLUGS.filter_map { |slug| tile(slug) }
      Rails.cache.write("marketing:live_board", tiles, expires_in: CACHE_TTL) if tiles.any?
      tiles
    end

    def self.tile(slug)
      chain_slug, address = ContractSlugResolver.resolve(slug)
      contract = Contract.joins(:chain).find_by(chains: { slug: chain_slug }, address: address)
      adapter = ProtocolAdapters::Base.resolve(contract) if contract&.abi.present?
      data = adapter&.panel_data
      return if data.nil? || data[:error]

      case adapter
      when ProtocolAdapters::GenericErc20Adapter
        return unless data[:market_cap_usd]

        Tile.new(slug: slug, title: data[:symbol], metric: :market_cap, value: data[:market_cap_usd].to_f, detail: data[:price_usd]&.to_f)
      when ProtocolAdapters::AaveV3PoolAdapter
        Tile.new(slug: slug, title: "Aave V3", metric: :supplied, value: data[:total_supplied_usd].to_f, detail: data[:total_borrowed_usd].to_f)
      when ProtocolAdapters::UniswapV3Adapter
        return unless data[:price_0_per_1]

        Tile.new(slug: slug, title: "#{data[:token1][:symbol]} / #{data[:token0][:symbol]}", metric: :spot_price, value: data[:price_0_per_1].to_f, detail: data[:tvl_usd]&.to_f)
      end
    rescue StandardError => e
      Rails.logger.warn("[Marketing::LiveBoard] #{slug} failed: #{e.class}: #{e.message}")
      nil
    end
    private_class_method :tile
  end
end
