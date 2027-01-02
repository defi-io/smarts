# Hyperliquid's USDC bridge on Arbitrum: who can pay out or lock it

Releasing USDC from Hyperliquid's Arbitrum bridge takes signatures from 3 of 4 hot-wallet addresses and then a 200-second wait. Any 2 of 6 lockers can pause it. Unlocking takes signatures from 3 of the 4 cold-wallet addresses. None of those 8 signing addresses has changed since December 2023.

Data runs to November 23, 2026: transfers up to 00:00 UTC, contract readings at 01:41 UTC. "Now" and "the last 30 days" refer to that point.

Users move USDC through Bridge2 (`0x2df1…3df7`), deployed on December 1, 2023. I read its source code, permission records and 30 days of transfers.

## One withdrawal, two transactions

At 09:37:04 UTC on October 26, 2026, Bridge2 received a request to pay 9,999,999 USDC to `0xb83d…6e36`. Address `0xef23…37fc`, not the recipient, sent it with 4 signatures, which the contract checked against its registered validators. 204 seconds later `0xda68…d79b` sent a second transaction and the USDC moved.

Users sign a withdrawal only on Hyperliquid's own chain. Validators do the rest:

1. **Request.** Anyone can call `batchedRequestWithdrawals` with validator signatures. Signer weight must exceed two thirds of the total. There are now 4 validator addresses with weight 1 each, so at least 3 must sign.
2. **Finalize.** The request waits out a dispute period, currently 200 seconds, with enough blocks to match (350 milliseconds each). Then only a registered finalizer can release the USDC.

In 30 days there were 64,495 requests worth about $1.323 billion, and 64,487 were finalized. The few left over were requested in the last two minutes before the cutoff.

In a random sample of 500, release took 201 seconds at the shortest, 211 at the median and 293 at the longest, with 494 within 230 seconds. All sampled request and finalize transactions came from the 4 validator addresses. There were also 71 "withdrawal failed" records (already requested, already finalized or not enough blocks). All 71 match withdrawals that also appear in a finalize record.

The largest withdrawal was 9,999,999 USDC, and 10 were that amount or 9,999,998. The contract has no per-withdrawal cap. Hyperliquid's documentation says withdrawals carry a 1 USDC fee, which would fit "10,000,000 minus 1," but the chain cannot tell.

## Four hot keys, four cold keys

Bridge2 has no admin address and no upgrade entry point. Every function that changes the rules requires validator signatures.

| Role | Addresses and threshold | What it can do |
|---|---|---|
| Hot wallets | 4 addresses, 3 signatures | Approve withdrawals, propose a new validator set, add lockers and finalizers |
| Cold wallets | 4 other addresses, 3 signatures | Unlock, remove lockers and finalizers, change the dispute period or lock threshold, invalidate a pending withdrawal |
| Lockers | 6 addresses, 2 votes | Pause withdrawal requests, releases and validator changes |
| Finalizers | The same 6 addresses | Release USDC after the dispute period, and confirm a validator-set update |

The hot addresses are `0xef23…37fc`, `0xda68…d79b`, `0x58e1…132e` and `0x2632…1504`; the cold ones include `0xe346…c6e7`. None of the 8 has contract code, and the chain does not show who holds the keys.

The 6 lockers are the 4 hot addresses, the single hot key used at deployment (`0x45c3…b10a`) and `0xf9d2…48c5`, added on January 23, 2024. A lock vote emits no event until 2 votes trigger `Paused`.

The dispute period was 600 seconds at deployment and was cut to 200 seconds 1 minute 48 seconds later, signed by the only cold key at the time. The contract sets no minimum. No withdrawal has ever been invalidated, and the lock threshold has stayed at 2.

Working from the code, one worst case is a single person holding 3 hot keys. They could sign any withdrawal and release it after 200 seconds. The defense is that window: if 2 of the 3 lockers they do not hold vote in time, the bridge stops, and only cold wallets can reopen it.

## Locked 4 times, each time reopened by cold wallets

| Locked (UTC) | Unlocked (UTC) | Duration |
|---|---|---|
| October 7, 2024, 01:56:22 | 05:52:15 | 3 hours 56 minutes |
| October 7, 2024, 19 seconds after 06:30:33 | 06:34:26 | 3 minutes 34 seconds |
| November 12, 2025, 16:08:42 | 16:37:07 | 28 minutes 25 seconds |
| November 12, 2025, one block after 16:52:45 | 16:59:15 | 6 minutes 30 seconds |

The second and fourth locks followed validator set change requests, submitted at 06:30:33 and 16:52:45. The deciding vote came from `0x2632…1504` three times and `0xef23…37fc` once, both hot addresses.

Unlocking requires `emergencyUnlock`, with enough cold signatures and a new validator set installed at once, with no dispute period. All 4 unlocks carried 4 cold signatures. The first two were submitted by the deployer `0x1d4c…1fbc`, and the last two by the cold-wallet address `0xe346…c6e7`. Each "new" set held the same 4 hot and 4 cold addresses, with the epoch number raised by 1. Hot wallets propose a new set with 3 signatures; a finalizer confirms it after the 200-second dispute period. While the bridge is locked, 3 cold signatures can replace the set immediately. The epoch has gone from 0 to 7 (skipping 2), but the 8 addresses have been the same since epoch 1 on December 1, 2023.

The contract records no reason for a lock. There were market reports on November 12, 2025 that Hyperliquid had paused Arbitrum withdrawals. The chain confirms only the times above.

## The balance fell from $5.638 billion to under $100 million

| Reading | USDC held (millions) |
|---|---|
| January 1, 2025 | 2,032 |
| October 1, 2025 (highest I read) | 5,638 |
| June 1, 2026 | 3,418 |
| July 1, 2026 | 312 |
| November 23, 2026, 00:00 UTC | 98.56 |

In June 2026 the contract released 78,364 withdrawals totaling $3.948 billion. Of that, 58.3% went to one ordinary address, `0x4859…0f1b`, in 330 transfers. It later spread the USDC across a group of addresses, and the chain does not show whose it is.

Hyperliquid announced in December 2025 that USDC would move to native issuance through Circle's cross-chain protocol, with the Arbitrum bridge eventually deprecated. Its developer documentation already calls this the legacy bridge.

It was still in use from October 24 to November 23:

- Deposits: 45,716 transfers, about $1.023 billion, from 21,144 addresses, median about $182. The 97 transfers of $1 million or more made up 31.1% of the value.
- Withdrawals: 64,487 releases, about $1.323 billion, across 37,593 Hyperliquid accounts, median about $152. The 171 of $1 million or more made up 41.8% of the value.

About $300 million more left than came in. The balance went from $398 million on October 24 to $98.56 million, down 75%, which matches the transfers.

## What this means if you use it

A deposit is a plain USDC transfer to the contract, which validators credit on Hyperliquid. Locking the bridge stops withdrawals but does not stop people sending money in. The contract defines a `Deposit` event but the code never emits it.

- **If a withdrawal has not arrived after 5 minutes,** read `paused()`. The longest in my sample took 293 seconds. If true, the bridge is locked until cold wallets unlock it. If false, look for a `RequestedWithdrawal` event for your address.
- **Do not send funds while it is locked, and do not send less than 5 USDC.** Hyperliquid's documentation says legacy bridge deposits under 5 USDC are not credited. There were 227 such transfers in 30 days, 112.75 USDC in total.
- **Check `epoch()`, `hotValidatorSetHash()`, `disputePeriodSeconds()` and `lockerThreshold()` from time to time.** They read 7, `0x1503…fb7f`, 200 and 2. A new hash means the addresses, the weights, or the other integer in the encoding changed. A shorter dispute period gives lockers less time to react.

## Data notes

- Source code: exact match on Sourcify (solc 0.8.9); differs from Hyperliquid's public Bridge2.sol only in comments. Not indexed by smarts.md when checked; readings came from Arbitrum public nodes.
- Current values: block 526670616 (2026-11-23 01:41 UTC). The contract held 84.08 million USDC, about 3.0% of the 2.760 billion native USDC on Arbitrum.
- Hot addresses: decoded from transaction `0x3c607eb5722d60a3fd007167d0f9cb00db020ad17af95d3cf41fc196de575a23` and matched to the onchain hash. Cold addresses come from the 4 unlock transactions.
- Withdrawals: 2026-10-24 00:00 to 2026-11-23 00:00 UTC (blocks 517682964 to 526649901).
- Deposits: native USDC (`0xaf88…5831`) transfers into Bridge2, including permit-based ones. They are not confirmed credits on Hyperliquid.
- Locks and permissions: 39 events since deployment.
- Historical balances: archive nodes.
- Opening example: request `0x11bf47b9bb7268ed549c43aa68563af23cdb975c29bff48e84345eaac62b8878` (block 518402993), release `0xd3083fd1fd0cbcbae165d05293d33876a6013a5127478091306b99cc2c16522c` (block 518403707).
