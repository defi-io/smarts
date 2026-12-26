# frozen_string_literal: true

module Seo
  class Copy
    # Experiment (2026-12-25): only these pages get Chinese titles and descriptions
    # on /cn and /tw; every other contract page keeps the English ones as the control.
    LOCALIZED_SLUGS = %w[
      usdc-eth wbnb-bnb usdt-eth busd-eth busd-bnb
      usdc-base usdc-arbitrum usdc-optimism usdc-polygon usdc-arc
      usdt-bnb usdt-arbitrum usdt-optimism usdt-polygon
      dai-eth uni-eth aave-eth link-eth weth-eth wbtc-eth
    ].freeze

    class << self
      def homepage(featured_items: [])
        labels = Array(featured_items).filter_map do |item|
          item[:symbol].presence || item[:name].presence
        end.first(4)

        list = labels.present? ? labels.to_sentence : "blue-chip contracts"

        "Live docs for every smart contract. Start with #{list} across Ethereum, Base, Arbitrum, Optimism, BNB Smart Chain, Polygon, Robinhood Chain, and Arc, or connect your AI agent to query verified on-chain state."
      end

      # Title for a contract page. People search "<token> contract address <chain>"
      # or paste the address itself, so both go in the title; the layout adds " | smarts.md".
      def contract_title(contract_name:, chain_name:, address: nil, slug: nil)
        short = short_address(address)
        if localized?(slug)
          return I18n.t("contracts.seo.title", name: contract_name, chain: chain_name, address: short)
        end

        base = "#{contract_name} Contract Address on #{chain_name}"
        short ? "#{base} (#{short})" : base
      end

      # `address` is the full 0x address: pasted-address queries match it in the snippet.
      def contract(contract_name:, chain_name:, classification: nil, address: nil, slug: nil)
        if localized?(slug)
          return I18n.t("contracts.seo.description", name: contract_name, chain: chain_name, address: address)
        end

        suffix = address.present? ? ": #{address}" : ""
        kind = classification&.display_name.present? ? " (#{classification.display_name})" : ""
        "#{contract_name}#{kind} contract address on #{chain_name}#{suffix}. Verified source and ABI, admin controls, live on-chain state and recent events, read straight from the chain."
      end

      def localized?(slug)
        I18n.locale != :en && LOCALIZED_SLUGS.include?(slug)
      end

      private

      def short_address(address)
        return nil unless address.to_s.match?(/\A0x\h{40}\z/)

        "#{address[0, 6]}…#{address[-4, 4]}"
      end
    end
  end
end
