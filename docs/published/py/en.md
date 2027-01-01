# Can PYUSD be frozen or wiped? What the Ethereum contract shows

Yes. The PayPal USD (PYUSD) contract on Ethereum lets one role freeze an address and then erase its entire balance. From deployment on November 8, 2022 through November 16, 2026, I count 333 freezes, 1 unfreeze and 2 wipes. As of November 16, 2026, the keys to freeze, wipe and pause all sat at one address with no contract code.

Wipes have been rare: 2 in total, about 4,052 PYUSD. Freezes have rarely been reversed: of 326 addresses ever frozen, 1 has been released. All times below are UTC.

## What happens to a frozen address

On September 14, 2026 at 15:15:47, the 2,201.96 PYUSD held by `0xea7c…f3fc` became 0. Nobody transferred it. The contract's admin address called `wipeFrozenAddress`, the balance was cancelled, and total supply fell by 2,201.96 PYUSD. The address had been frozen on January 23, so the money sat locked for almost 8 months first.

The source code (`PaxosTokenV2`) has three main functions for controlling an address, with batch versions of freeze and unfreeze:

- `freeze`: the address cannot send, and nobody can send to it (such transfers fail). It also cannot approve others to spend its tokens, and minting and ordinary burning skip it.
- `unfreeze`: lifts the freeze.
- `wipeFrozenAddress`: sets a frozen address's balance to zero and reduces total supply by the same amount.

A wipe takes no amount parameter. It always takes the whole balance. It checks only that the caller has the asset protection role and that the target is already frozen. There is no waiting period and no second-address confirmation. The September 14 transaction emitted three logs: `FrozenAddressWiped`, `SupplyDecreased` and a `Transfer` to the zero address. None carries a reason, and they do not show what later happened to the corresponding dollars.

## Who holds the keys

I read each role with `hasRole` on November 16:

| Role | What it controls | Holder |
|---|---|---|
| `DEFAULT_ADMIN_ROLE` (`owner`) | Appoints and removes other roles, changes the contract that manages minting | `0x3af3…024b` |
| `PAUSE_ROLE` | Stops all PYUSD transfers at once | `0x3af3…024b` |
| `ASSET_PROTECTION_ROLE` | Freeze, unfreeze, wipe | `0x3af3…024b` |

In the `SupplyControl` contract, which manages minting, the same address also holds the management role that adds or removes minters and adjusts their limits.

Because the address has no contract code, the chain shows no rule about how many people must sign, and it does not reveal how the key is kept. The chain does show that this address itself sent both the September 14 wipe and a June 11 transaction that froze 21 addresses.

It was different before. Until August 7, 2025, the three roles sat on a contract at `0x0644…5d33`, whose `threshold()` reads 3. That kind of reading usually means 3 signatures are required. The roles moved to the current address one by one on August 7 and 8. As of November 16, 2026, that address had sent 547 transactions.

Upgrade rights belong to another address, `0xc94b…851c`, also without contract code. PYUSD has been upgraded 7 times since deployment, most recently on February 9, 2026. The only waiting period I found in the token source is 3 hours for changing the top admin. Freeze, wipe and pause take effect immediately.

## 333 freezes, 1 unfreeze

| | March 1 to November 16, 2026 | November 8, 2022 to November 16, 2026 |
|---|---|---|
| Freezes | 91 | 333 (326 addresses) |
| Unfreezes | 0 | 1 |
| Wipes | 1 | 2 |

In the recent window, the 91 freezes came on 17 days, in 32 transactions. The largest batch was the 21 addresses on June 11. Of the 91 frozen addresses, 65 held 0 PYUSD when frozen (7 of those had already been frozen in September 2025, so this was a repeat). The other 26 held 30,208 PYUSD in total, the largest 13,864 PYUSD. Freezing an empty address still has an effect, because it can no longer receive PYUSD.

One of the empty ones is `0x5227…2f8c`, frozen on October 29 at 22:30:47. It is the address I mentioned when writing about USDT freezes, frozen by USDT and then USDC that same night.

Over the full history, the first freeze was on February 3, 2023, and the busiest day was January 3, 2024, with 151 addresses. The single unfreeze was on March 23, 2023. The two wipes were 1,850 PYUSD on November 14, 2025 (one day after the freeze) and 2,201.96 PYUSD on September 14, 2026, for 4,051.96 PYUSD combined.

As of November 16, 325 addresses were still frozen. Of these, 36 had a balance, about 259,000 PYUSD in total, or 0.017% of PYUSD supply on Ethereum.

For comparison, I earlier counted 130 destructions of frozen USDT funds, about $72.63 million, from March to November 8. PYUSD's wipe function has been used far less, for far smaller amounts.

## Supply on Ethereum fell 47%

| PYUSD on Ethereum | Amount |
|---|---|
| Supply on March 1, 2026 | 2.920 billion |
| Supply on November 16, 2026 | 1.549 billion |
| Change | down 1.372 billion (47%) |
| Minted in between | 8.344 billion (10,998 mints) |
| Burned in between | 9.716 billion (6,402 burns) |

Wipes are a tiny part of this; most of the movement is ordinary minting and burning. Of the 9 calendar months in the window, July, August and October saw net increases and the other 6 saw net decreases. April fell the most, by 454 million. The largest single burn was 301 million on April 20.

Flows were concentrated. 73% of newly minted tokens went to `0x264b…97b5`, and 85% of burned tokens came from `0xf845…abb7`, which is itself on the minter list.

On November 16, `SupplyControl` listed 5 "supply controllers", each with a rate limit:

- The largest has a cap of 1 billion, refills fully in 1 hour, and can only mint to itself.
- The 5 caps add up to 2.44 billion, more than the current supply.
- 2 controllers are contracts allowed to mint to any address and to burn from any unfrozen address without that owner's approval. In the 8 months, 5,525 addresses received newly minted tokens and 2,011 addresses had tokens burned. I did not read those two contracts' own rules.

This covers only Ethereum mainnet. DefiLlama puts PYUSD across all chains at about 2.50 billion, with Ethereum at roughly 60%. Figures above are rounded separately, so sums can differ in the last digit. These logs cannot separate how much of the 1.372 billion was redeemed for dollars and how much moved to other chains.

## What this means if you use PYUSD

1. Before receiving or sending, you can check `isFrozen(address)`, a free query. Transfers to a frozen address fail, and a frozen address can neither send nor receive.
2. Plan as if a freeze is unlikely to be reversed. Freezes apply per address, so in the worst case a large balance kept at a single address is all caught by one freeze. Issuers of tokenized stocks can block an address as well: asset.org has read the terms and contracts of five of them and compares [what each can do](https://asset.org/guides/tokenized-stock-freeze).
3. From time to time, read `owner()`, `supplyControl()` and the implementation address. A change in any of them means the keys or rules changed. Also check whether `owner` has contract code; in August 2025 it changed from a contract to an ordinary address.

## Data notes

- Freezes, unfreezes and wipes: `FreezeAddress`, `UnfreezeAddress` and `FrozenAddressWiped` logs from the PYUSD contract (`0x6c3e…a0e8`), plus `AddressFrozen` and `AddressUnfrozen` from earlier versions, read through an Ethereum node, covering November 8, 2022 to November 16, 2026.
- Supply: `SupplyIncreased` and `SupplyDecreased` logs, March 1 to November 16, 2026 (blocks 24558868 to 26427638). Opening and closing `totalSupply` reconcile with the log sums.
- Balances and freeze status: `balanceOf` and `isFrozen` for each frozen address, at the freeze block and at block 26427638.
- Roles and limits: read on November 16, 2026 with `hasRole`, `owner` and `getSupplyControllerConfig`, checked against smarts.md permission detection and verified source. "No contract code" means `eth_getCode` returned empty.
- All-chain total: DefiLlama, read November 16, 2026. The USDT comparison comes from my earlier article on USDT freezes.
- This article describes contract powers and on-chain records only. It does not identify any address owner or judge the issuer's actions. All times are UTC.
