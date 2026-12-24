# frozen_string_literal: true

class GetVaultTool < ApplicationTool
  tool_name "get_vault"
  description "Get live state of an ERC-4626 vault (sUSDS, sUSDe, Morpho vaults, …): underlying asset, total assets, share price in the asset, and TVL. For Morpho V1 vaults also the fee, timelock, and every Morpho Blue market the deposits are lent to, with collateral, LLTV, amount, share of the vault and utilization. For who controls the vault use get_admin_risk. Accepts slug or chain+address."

  input_schema(
    properties: {
      slug:    { type: "string", description: "Curated slug like 'susds-eth'. Alternative to chain+address." },
      chain:   { type: "string", description: "Chain slug: eth, base, arbitrum, optimism, bnb, polygon, robinhood, arc. Required unless `slug` is given." },
      address: { type: "string", description: "Vault address (0x-prefixed). Required unless `slug` is given." }
    }
  )

  class << self
    def payload(chain: nil, address: nil, slug: nil)
      resolved = resolve_contract(chain: chain, address: address, slug: slug)
      return resolved if resolved.is_a?(Hash)

      _chain_record, contract = resolved
      adapter = ProtocolAdapters::Base.resolve(contract)
      return { error: "not an ERC-4626 vault" } unless adapter.is_a?(ProtocolAdapters::Erc4626VaultAdapter)

      data = adapter.panel_data
      return { error: data[:error] } if data[:error]

      data.slice(:symbol, :name, :asset, :total_assets, :share_price, :asset_price_usd, :tvl_usd, :morpho).merge(
        chain: contract.chain.slug,
        address: contract.address,
        block_number: data[:block_number],
        fetched_at: data[:fetched_at]&.utc&.iso8601
      )
    end
  end
end
