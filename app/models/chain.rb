class Chain < ApplicationRecord
  has_many :contracts, -> { order(Arel.sql("catalog_order ASC NULLS LAST"), :name) }, dependent: :destroy

  validates :name, :slug, :chain_id, :explorer_api_url, presence: true
  validates :slug, uniqueness: true
  validates :chain_id, uniqueness: true

  # User-facing display order for chain selectors and labels. Seeded records
  # also persist this value in display_order so database reads can keep the same
  # order without depending on an in-memory catalog.
  DISPLAY_ORDER = %w[eth base bnb arbitrum optimism polygon robinhood arc].freeze

  # Chains Smarts used to list (source/ABI only, or testnets). Their URLs
  # redirect to /chains. Their rows stay in the database, so every lookup by
  # slug goes through `supported`; to bring one back, move its slug to
  # DISPLAY_ORDER and add it to db/seeds/chains.rb.
  # Names people search and paste (bscscan, "bsc/0x..", "ethereum/0x..") that are not
  # our slugs. /bsc/<address> 301s to /bnb/<address> instead of a 404.
  SLUG_ALIASES = {
    "bsc" => "bnb", "binance" => "bnb", "bnb-chain" => "bnb", "bnbchain" => "bnb", "bsc-mainnet" => "bnb",
    "ethereum" => "eth", "mainnet" => "eth", "ether" => "eth",
    "arb" => "arbitrum", "arbitrum-one" => "arbitrum",
    "op" => "optimism", "optimism-mainnet" => "optimism",
    "matic" => "polygon", "pol" => "polygon", "polygon-pos" => "polygon"
  }.freeze

  RETIRED_SLUGS = %w[
    sepolia hoodi polygon-amoy arbitrum-sepolia linea-sepolia blast-sepolia celo-sepolia fraxtal-hoodi
    moonbeam moonriver moonbase opbnb opbnb-testnet xdc xdc-apothem unichain-sepolia world-sepolia berachain-bepolia
    monad monad-testnet hyperevm hyperevm-testnet katana bokuto sei sei-testnet stable stable-testnet plasma plasma-testnet
    megaeth megaeth-testnet arc-testnet
    linea unichain berachain blast sonic mantle gnosis celo fraxtal taiko world abstract
  ].freeze

  scope :supported, -> { where(slug: DISPLAY_ORDER) }
  scope :for_display, -> { supported.order(Arel.sql("display_order ASC NULLS LAST"), :name) }

  # Hash of { slug => name } in display order. Replaces the old
  # MarketingController::CHAIN_LABELS hardcoded constant — single source of
  # truth is now Chain rows (seeded from db/seeds/chains.rb).
  def self.labels
    for_display.pluck(:slug, :name).to_h
  end

  # Gas-token symbol for each chain's native currency (shown in balance displays).
  NATIVE_SYMBOLS = {
    "eth"       => "ETH",
    "base"      => "ETH",
    "arbitrum"  => "ETH",
    "optimism"  => "ETH",
    "bnb"       => "BNB",
    "polygon"   => "POL",
    "robinhood" => "ETH",
    # Arc is the one chain here whose gas token is not a volatile L1 coin:
    # fees are paid in native USDC. See the seed note on its 18/6 decimals.
    "arc"       => "USDC"
  }.freeze

  def etherscan_url
    explorer_api_url
  end

  # Picks the source/ABI client for this chain. Blockscout instances serve the
  # same Etherscan-style endpoints under /api and Sourcify has a host of its
  # own, so the seeded API URL identifies either — the same inference
  # EtherscanClient already uses to decide whether to send `chainid`.
  def explorer_client
    url = explorer_api_url.to_s

    if url.include?("blockscout")
      BlockscoutClient.new(self)
    elsif url.include?("sourcify")
      # Sourcify and the chain's Etherscan V2 index each verify a different
      # subset of contracts (Arc, 2026-11: USDC and Multicall3 only on ArcScan,
      # USYC and Permit2 only on Sourcify), so ask both.
      FallbackExplorerClient.new(self, SourcifyClient.new(self),
                                 EtherscanClient.new(self, api_url: EtherscanClient::V2_API_URL))
    else
      EtherscanClient.new(self)
    end
  end

  def native_symbol
    NATIVE_SYMBOLS[slug] || "ETH"
  end

  def summary
    self[:summary].presence || default_summary
  end

  def path(locale: I18n.locale)
    route_locale = Article.route_locale_for(locale.to_s)
    route_locale.present? ? "/#{route_locale}/chains/#{slug}" : "/chains/#{slug}"
  end

  private

  def default_summary
    "#{name} contracts with live state, activity, and admin coverage."
  end
end
