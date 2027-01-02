# USDS and DAI have no freeze function. Who controls them?

As of November 16, 2026, 12:40 UTC (Ethereum block 26427653), neither the DAI nor the USDS token contract had any freeze, pause or blacklist logic. Control sits elsewhere, in three places:

- **Token code.** DAI's token contract cannot be upgraded. USDS can, and the governance executor is one of two addresses on the list that controls upgrades.
- **Rule changes.** They go through a SKY token vote, and newly scheduled changes then wait 48 hours. One emergency exception can halt a swap module immediately.
- **Reserves.** A wallet behind the main USDC swap route held 2.685 billion USDC. USDC itself has a blacklist, and adding an address to it takes no SKY vote.

The two tokens had a combined supply of about 9.65 billion on Ethereum. I had noted the missing freeze and pause functions in an earlier comparison of six dollar stablecoins. That covers only the token contracts, so I checked the layers behind them with on-chain readings.

## Two token contracts: DAI is fixed, USDS is upgradeable

Both contracts use a list called `wards`. An address on the list can mint tokens and can add or remove other addresses.

DAI was deployed on November 13, 2019, with no proxy, so it cannot be upgraded. Across its full authorization history, one address remains on the list: DaiJoin. This is a converter that mints DAI when someone hands over a balance from Sky's core ledger, called the Vat. DaiJoin's source has no call that adds an address to the list, so governance cannot change the DAI token contract either. My earlier comparison's line that governance decides who joins `wards` holds only for USDS; DAI's list has just DaiJoin.

USDS was deployed on September 2, 2024, as an upgradeable proxy. Two addresses are on its list: the converter UsdsJoin and PauseProxy, the contract that executes governance decisions. The same list controls upgrades. PauseProxy can therefore mint USDS, change the list, or replace the token logic. "No freeze function" describes the current version of the code.

The record so far: the USDS implementation had stayed at `0x1923…4102` since deployment, and the list had no additions or removals between March 1, 2026 and the reading date.

DAI's supply still depends on governance. Both converters mint against Vat balances, and PauseProxy is on the Vat's list. It can call `suck` to create new balances on the ledger.

## How a change gets made

Sky is the former MakerDAO. PauseProxy takes instructions only from a delay contract (DSPause), which takes them only from the voting contract (Chief).

1. SKY holders lock tokens in Chief and vote for a proposal contract.
2. A proposal with more votes than the current leader can be promoted to `hat` by anyone. Chief grants authority when `live` is 1 (it was 1 at this reading) and the caller is the `hat`.
3. The `hat` calls `plot` on the delay contract to register the code and the earliest execution time, which must be at least the current time plus `delay`.
4. Once that time arrives, anyone can call `exec`, and PauseProxy runs the change. The contract checks the code hash first, so the code that runs is the code that was visible during the wait.

`delay` read 172,800 seconds, or 48 hours. The delay contract's owner is the zero address and its `authority` is Chief, so scheduling has to go through a vote.

The `hat` at the reading was `0xabc7…1136`, with 7.028 billion SKY behind it, 30.0% of the total supply of 23.452 billion. Another proposal with more votes could replace it.

The exception is a contract called LitePsmMom, attached to the swap module LitePSM. Its source comments say it exists to bypass the governance delay. Through it, the `hat` can immediately halt swaps between USDC and DAI. This contract can only halt them; it cannot move funds.

## 17 executions since March

From March 1 to November 16, 2026, the delay contract recorded 16 schedulings, 17 executions and no cancellations. The extra execution, on March 2, had been scheduled before the window opened. Chief changed its `hat` 16 times, matching the 16 schedulings, or about once every two weeks.

One of those executions lengthened the delay itself. The proposal was scheduled on May 8 at 21:11 UTC and executed on May 11 at 14:01:23 UTC, raising `delay` from 86,400 seconds (24 hours) to 172,800 (48 hours). The 5 proposals scheduled before it had an earliest execution time 24 hours out. The 11 scheduled afterwards had 48 hours, and they actually waited 48.0 to 75.5 hours, with a median of about 67 hours.

I only checked the delay change and did not decode the other executions. None of the 17 changed the USDS token's list or implementation.

## The reserve side: USDC has a blacklist

LitePSM is the most direct route between these tokens and dollars. Anyone can swap 1 USDC for 1 DAI or the reverse, and the fee read 0 in both directions. A separate contract converts DAI and USDS at 1:1.

The USDC taken in sits in a "pocket" address, `0x3730…7341`. It held 2.685 billion USDC, equal to 27.8% of the combined supply (5.221 billion USDS plus 4.432 billion DAI, 9.653 billion in total).

| 2026 | Governance executions in month | USDC in pocket on the 1st (billion) |
|---|---|---|
| March | 3 | 3.673 |
| April | 2 | 4.686 |
| May | 1 | 3.261 |
| June | 2 | 4.068 |
| July | 2 | 3.931 |
| August | 2 | 3.843 |
| September | 2 | 3.606 |
| October | 2 | 4.025 |
| November | 1 (through the 16th) | 3.675 |

On November 16 the balance was 2.685 billion. Across the month-start readings, its share of combined supply ranged from 26.7% to 36.9%. Between November 1 and November 16, USDS supply fell by 1.173 billion and the pocket's USDC fell by 990 million.

The pocket is an ordinary address with no code. It had sent one transaction and had given LitePSM a nearly unlimited allowance to move its USDC. When someone swaps back to USDC, LitePSM pulls it from the pocket.

USDC's `transferFrom` checks whether the sending address is blacklisted. The pocket was not (`isBlacklisted` returned false). If it were added, LitePSM's transfers would fail and the 2.685 billion USDC could not be swapped out. The USDC contract's blacklister role makes that entry, with no SKY vote and no 48-hour wait. This describes what the contract allows. I make no judgment about how likely it is.

## Three readings to check

- **USDS code:** `getImplementation()` returned `0x1923…4102`. A different value would mean the token logic has been replaced.
- **Rule changes:** watch `hat()` on Chief and `delay()` on the delay contract. The 48-hour reading applies to new `plot` calls; plotted changes keep their original time. A shorter delay would leave less time to react. LitePsmMom can halt swaps immediately.
- **USDC exit:** on the USDC contract, read `balanceOf` and `isBlacklisted` for the pocket address. This matters most for large holdings that rely on swapping back at 1:1 at any time.

## Data notes

- State readings: Ethereum block 26427653 (November 16, 2026, 12:40 UTC). The addresses of the system contracts and of the LitePSM pocket come from Sky's registry, Chainlog (entry point `0xdA0Ab1e0017DEbCd72Be8599041a2aa3bA7e740F`). The implementation comes from `getImplementation()`, the `hat` from `hat()`. Source checked on smarts.md.
- Governance: `plot`, `exec`, `drop` and `setDelay` logs from DSPause and `Lift` events from Chief, blocks 24558868 to 26427653 (March 1 to November 16, 2026).
- Token permissions: USDS `Rely`, `Deny` and `Upgraded` events from block 20000000; DAI `rely` and `deny` logs from block 8900000, covering deployment onward.
- Monthly balances: `balanceOf` at the first block after 00:00 UTC on the 1st of each month.
- The 27.8% denominator is `totalSupply` of USDS plus DAI on Ethereum, including 792 million pre-minted DAI still held in LitePSM. Only the USDC in the LitePSM pocket is counted, not assets Sky holds through other modules.
- USDS: `0xdc035d45d973e3ec169d2276ddab16f1e407384f`
- DAI: `0x6b175474e89094c44da98b954eedeac495271d0f`
- DSPause: `0xbe286431454714f511008713973d3b053a2d38f3`
- Chief: `0x929d9a1435662357f54adcf64dcee4d6b867a6f9`
- LitePSM pocket: `0x37305b1cd40574e4c5ce33f8e8306be057fd7341`
- This article describes only what the contracts can do and what is already recorded on-chain. It makes no judgment about how any party will use these powers. All times are UTC.
