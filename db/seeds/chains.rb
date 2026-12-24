# Canonical chain registry — single source of truth.
#
# Add a new chain here, then run `bin/rails db:seed` (dev) or trigger
# `Chains::Seeder.call` (deploy hook / runner / spec setup). The seeder is
# idempotent: re-runs upsert by `slug`, never duplicates.
#
# Do NOT write per-chain data migrations. The previous pattern
# (db/migrate/*_add_<chain>_chain.rb) is deprecated; new chains belong here.

Object.send(:remove_const, :CHAIN_SEEDS) if Object.const_defined?(:CHAIN_SEEDS)
Object.send(:remove_const, :CHAIN_PRESENTATION) if Object.const_defined?(:CHAIN_PRESENTATION)

CHAIN_SEEDS = [
  {
    name: "Ethereum", slug: "eth", chain_id: 1,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://ethereum-rpc.publicnode.com"
  },
  {
    name: "Base", slug: "base", chain_id: 8453,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://base-rpc.publicnode.com"
  },
  {
    name: "Arbitrum One", slug: "arbitrum", chain_id: 42161,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://arb1.arbitrum.io/rpc"
  },
  {
    name: "Optimism", slug: "optimism", chain_id: 10,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://optimism-rpc.publicnode.com"
  },
  {
    name: "BNB Smart Chain", slug: "bnb", chain_id: 56,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://bsc-rpc.publicnode.com"
  },
  {
    name: "Polygon PoS", slug: "polygon", chain_id: 137,
    explorer_api_url: "https://api.etherscan.io/v2/api",
    rpc_url: "https://polygon-bor-rpc.publicnode.com"
  },
  {
    name: "Robinhood Chain", slug: "robinhood", chain_id: 4663,
    # Etherscan V2 now lists chain 4663, but its new index still marks WETH's
    # verified implementation as unverified. Keep Blockscout for source/ABI
    # until Etherscan's proxy coverage is complete.
    explorer_api_url: "https://robinhoodchain.blockscout.com/api",
    rpc_url: "https://rpc.mainnet.chain.robinhood.com"
  },
  {
    name: "Arc", slug: "arc", chain_id: 5042,
    # ArcScan and Etherscan V2 added chain 5042 on 2026-09-16, but their source
    # index is not ready for Smarts yet: none of our six curated contracts can
    # be fetched end-to-end (USDC's proxy is verified, but its implementation
    # is not). Keep source/ABI on Sourcify while exposing ArcScan to users.
    explorer_api_url: "https://sourcify.dev/server",
    rpc_url: "https://rpc.mainnet.arc.io"
  }
].freeze

CHAIN_PRESENTATION = {
  "eth" => {
    summary: "Blue-chip Ethereum contracts for stablecoins, DeFi, and core protocol plumbing."
  },
  "base" => {
    summary: "Base-native stablecoin, DEX, and lending contracts built on the OP Stack."
  },
  "arbitrum" => {
    summary: "Native stablecoin and lending contracts on Arbitrum One."
  },
  "optimism" => {
    summary: "Optimism-native stablecoins, governance tokens, and lending markets."
  },
  "bnb" => {
    summary: "The biggest BNB Chain primitives: stablecoins, wrapped gas, and PancakeSwap."
  },
  "polygon" => {
    summary: "Polygon's canonical stablecoins, wrapped gas token, and Polymarket infrastructure."
  },
  "arc" => {
    summary: "Circle's Arc L1: native USDC gas, EURC and USYC, and the StableFX settlement escrow.",
    docs_url: "https://docs.arc.io/arc/references/contract-addresses",
    explorer_url: "https://arc.etherscan.io",
    verify_url: "https://arc.etherscan.io/verifyContract"
  }
}.freeze

CHAIN_SEEDS.each do |attrs|
  attrs.merge!(CHAIN_PRESENTATION.fetch(attrs[:slug], {}))
end
