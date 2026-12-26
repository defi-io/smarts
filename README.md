# smarts.md

Live docs for every verified smart contract. Point your AI agent at one URL and ask about any contract on Ethereum, Base, Arbitrum, Optimism, BNB, Polygon, Robinhood Chain, or Arc.

- Web: <https://smarts.md>
- MCP endpoint: `https://smarts.md/mcp` (Streamable HTTP, MCP spec 2025-03-26)
- MCP docs: <https://smarts.md/connect>
- Discovery: <https://smarts.md/.well-known/mcp.json>

## Add to your AI agent

```bash
# Claude Code
claude mcp add --transport http smarts https://smarts.md/mcp
```

Cursor / Windsurf / Cline / Claude Desktop: see <https://smarts.md/connect> for the per-client config snippet.

## Tools

| tool | what |
|---|---|
| `find_uniswap_v3_pools` | Every Uniswap V3 pool for a token pair (one per fee tier): address, liquidity, tick, spot price. |
| `get_contract_info` | Metadata about a verified contract: name, classification, adapter, function counts. |
| `get_contract_source` | Fetch the verified Solidity source: file index, single-file content, or substring grep across files. |
| `get_admin_risk` | Current admin / risk profile for a verified contract: detected controls, current values, and warnings. |
| `get_aave_v3_market` | Live Aave V3 market: per-asset supply/borrow APY, supplied and borrowed in USD, utilization, LTV, caps, frozen/paused. |
| `get_erc20_info` | Live token state: formatted supply, price, market cap, issuer, admin controls (paused/owner/minter/…). |
| `get_polymarket_market` | Polymarket market state by slug or condition ID: outcomes, prices when present, resolution payouts, and CTF position IDs. |
| `get_polymarket_position` | Wallet balances for explicit Polymarket markets by condition ID or slug, including redeemable resolved outcomes. |
| `get_polymarket_resolution` | Resolution audit for a Polymarket market: CTF payout vector from chain, Gamma closed/open status, outcome IDs, and consistency flags. |
| `get_protocol_tvl` | DefiLlama protocol TVL: total, 1d/7d change, borrowed, per-chain breakdown. |
| `get_recent_events` | Most recent events emitted by a contract, decoded against its ABI. Filter by event name; unknown topics return raw. |
| `get_stablecoin_supply` | DefiLlama stablecoin supply: circulating, 1d/7d change, peg, price, per-chain breakdown. |
| `get_uniswap_v3_pool` | Live pool state: token pair, fee, both-direction price, liquidity, tick, TVL. |
| `get_vault` | ERC-4626 vault: underlying asset, total assets, share price, TVL, and the markets a Morpho vault lends to. |
| `get_yield_pools` | DefiLlama yield pools on supported chains, filtered by project / chain / token, with base and reward APY. |
| `inspect_address` | Classifies any address as EOA / contract / EIP-7702 wallet, plus balance, nonce, and reverse ENS. |
| `quote_uniswap_v3_swap` | Uniswap V3 swap quote per fee tier: amount out, execution vs spot price, price impact, gas estimate. |
| `read_contract_state` | Read any view/pure function by name, with positional args. Returns decoded output. |

## Curated shortcuts

Use slugs anywhere a tool accepts `slug`; Smarts resolves them to chain + address.

- Stablecoins: `usdc-eth`, `usdt-eth`, `dai-eth`, `usde-eth`, `susde-eth`, `pyusd-eth`, `usdc-base`, `usdc-arbitrum`, `usdc-optimism`, `usdc-polygon`
- Governance tokens: `uni-eth`, `aave-eth`, `comp-eth`, `mkr-eth`, `sky-eth`, `ldo-eth`, `arb-arbitrum`, `op-optimism`, `aero-base`
- Protocol contracts: `univ3-factory-eth`, `univ3-swaprouter-eth`, `aavev3-pool-eth`, `aavev3-pool-base`, `aavev3-pool-arbitrum`
- Pools: `univ3-usdc-weth-eth`, `univ3-usdt-weth-eth`, `univ3-wbtc-weth-eth`, `univ3-dai-usdc-eth`

## Ask your AI

- "Is `usdc-eth` paused right now?"
- "TVL of `univ3-usdc-weth-eth`?"
- "Who is `0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045`?"
- "Total supply of `usdc-arbitrum`."

## Stack

Rails 8 + Postgres 17 + Hotwire + Tailwind, deployed via Kamal 2 to Hetzner. No TypeScript, no Node services. MCP server via the official `mcp` Ruby SDK.

## License

MIT — see [LICENSE](LICENSE).
