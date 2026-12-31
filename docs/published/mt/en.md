# Who can mint USDC on Ethereum? 21 addresses, 4 in steady use

As of November 8, 2026, 21 addresses held the right to mint USDC on Ethereum, and only 4 of them were working on a continuing basis. Those 4 could still mint a combined 1.513 billion USDC without going back to the address that grants their limits. Over roughly the same 8 months in which those limits were reset about 4 times a day on average, the USDC supply on Ethereum fell by 6.7 billion.

The USDC contract keeps track of which addresses may mint and how much each one can still create. I pulled the minting-rights records of the Ethereum USDC contract for the most recent period of a little over 8 months, then checked the state of those addresses one by one as of November 8.

## How a USDC mint is authorized

Minting works as a chain of permissions:

1. An address called the Master Minter (`0xe982…de17`) decides who can mint.
2. The Master Minter calls `configureMinter` to give a minter address an allowance, which is a cap on what it can mint.
3. The minter address calls `mint`. Each mint is deducted from its allowance.
4. When the allowance is used up, the Master Minter tops it up.

It resembles a credit card. The card issuer gives you a credit limit, and once you have spent it you need new credit. The difference here is that every grant is publicly recorded on chain.

The contract only checks whether there is allowance left. Whether the newly minted tokens are backed by dollar reserves, and where those reserves are held, cannot be seen on chain. For that you have to read Circle's reserve reports.

## 21 licenses, 4 in steady use

As of November 8, `isMinter` returned true for 21 addresses. Most of them were minters in name only:

- 16 addresses had an allowance of 0. They were registered in batches of 4, on March 11, March 27, May 14 and September 2. They hold a license with nothing to spend.
- 1 address was given a small allowance 3 times between late September and early November, at most about 4.18 million. It is also at 0 now.
- 4 addresses were in continuing use.

I label those four A, B, C and D. The labels are only numbering, and I make no judgment about which organizations the addresses belong to.

Over the period of a little over 8 months, the Master Minter adjusted allowances 1,060 times. Of those, 1,041 went to these 4 addresses, which is 98% of the total and an average of about 4 per day. The other 17 addresses account for 19 adjustments between them.

| Minter | Address | Allowance adjustments | Remaining allowance, Nov 8 (USDC) |
|---|---|---|---|
| A | `0xfd78…d002` | 435 | 507 million |
| B | `0xc492…e907` | 239 | 103 million |
| C | `0x5b61…47d7` | 203 | 821 million |
| D | `0x2222…c205` | 164 | 82 million |
| Other 17 | | 19 in total | 0 |

## 1.513 billion still available to mint

You can read each address's remaining limit with `minterAllowance`. On November 8 the 4 active addresses held 1.513 billion USDC of unused allowance. Address C alone had 821 million, and the highest allowance it was set to during this period was close to 2 billion.

This number matters because it is the ceiling on what could be minted at any time without involving the Master Minter.

It also works as a risk control. If the private key of one minter address were stolen, the attacker could mint at most the allowance that address had left, and could not issue without limit. Splitting the authority into two layers, a Master Minter plus allowances, is meant to hold the worst case for a minter key to a specific number.

## Frequent top-ups while supply on Ethereum fell

Allowances were being refilled about 4 times a day, yet the total amount of USDC on Ethereum went down.

| Date (2026) | USDC supply on Ethereum |
|---|---|
| March 1 | 52.9 billion |
| April 1 | 54.5 billion (the high point of the period) |
| November 8 | 46.2 billion |

From March 1 to November 8, about 8 months, supply dropped by 6.7 billion, or 12.7%.

The reason is that tokens are burned as well as minted. When users redeem USDC for dollars, the corresponding USDC is destroyed. Moving USDC to another chain through Circle's cross-chain protocol also burns it on Ethereum and mints it again on the destination chain. The contract itself does not distinguish between these two cases. So these figures show that the amount on Ethereum is shrinking. They do not by themselves show that USDC as a whole is shrinking.

## What a holder can take from this

When looking at a stablecoin, I would look at how minting rights are arranged as well as at the total supply. Who can mint, how much they can mint and how their limits are refilled say more about how a stablecoin is controlled than the circulating amount does.

Remaining allowance is a ready-made risk indicator. It shows how many new coins the existing minters could create before the Master Minter has to act again.

You can also check all of this yourself. `isMinter(address)` tells you whether an address has minting rights, and `minterAllowance(address)` tells you how much it has left. Both are public, read-only functions on the USDC contract.

In short, USDC minting on Ethereum runs through one Master Minter and 4 working addresses, with limits topped up as they are used, much like a credit line.

## Data notes

- Contract: USDC on Ethereum, `0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48`.
- Allowance events: the smarts.md index of governance events for this contract. 1,060 `MinterConfigured` events, covering February 26, 2026 to November 7, 2026.
- Minting rights and remaining allowances: read on November 8, 2026 by calling `isMinter` and `minterAllowance` through an Ethereum node, for 21 addresses.
- Supply: `totalSupply` read at blocks near 00:00 UTC on the 1st of each month, plus the November 8 reading. Ethereum mainnet only.
- Addresses A, B, C and D are labels for this article and are not attributed to any organization.
