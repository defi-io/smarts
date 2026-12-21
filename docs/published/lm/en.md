---
date: 2026-06-05
source: https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (get_contract_info / get_erc20_info / read_contract_state / get_contract_source / get_admin_risk)
contract: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (LMTS)
verified_block: 46919650
tags: [erc20, lmts, limitless, base, smart-contract, smarts]
status: published
---

# Reading the LMTS Contract: A Minimal Fixed-Supply ERC-20 on Base

Contract: `0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`
Chain: Base mainnet
Name: Limitless Official Token
Symbol: LMTS
Surface area: **9 view / 4 write / 3 events**

Most token analysis starts with price, FDV, holders, and narrative.

If we only read the contract, LMTS is much simpler: it is not the matching, settlement, oracle, or core protocol contract of a prediction market. It is a **minimal fixed-supply ERC-20** built on OpenZeppelin `ERC20 + ERC20Permit`, with one custom constructor that mints one billion tokens at deployment.

This article analyzes the token contract only. It does not evaluate price, project fundamentals, or off-chain tokenomics claims.

---

## Bottom Line

The defining property of LMTS is not how much it can do. It is how little it can do.

Five facts matter most:

1. **Fixed supply**: `totalSupply()` is `1,000,000,000 LMTS`, equal to `1e9 ether`.
2. **Constructor-only minting**: the only `_mint` call is inside the constructor. After deployment, the constructor is not part of runtime code.
3. **No admin entry point**: the ABI has no `owner()`, `transferOwnership()`, `mint()`, `pause()`, `blacklist()`, or `upgradeTo()`.
4. **Permit support**: users can sign EIP-2612 allowance approvals, but this is not signed transfer authorization.
5. **Risk moves outside the token code**: there is no obvious admin backdoor in the token runtime, but initial allocation, vesting, treasury custody, liquidity, and market structure are external to this contract.

LMTS is not like USDC, which is an operational dollar system with issuance and risk controls. It is also not like Polymarket's multi-contract matching and settlement architecture. It is a leaf asset: transfer, approve, read balances, and approve by signature.

---

## One-Sentence Positioning

LMTS is a **fixed-supply, ownerless, non-upgradeable, no-tax, no-pause, no-blacklist** ERC-20 Permit token on Base. The token contract itself does not carry prediction-market business logic.

---

## Contract Snapshot

| Field | Current value |
|---|---|
| Chain | Base mainnet |
| Address | `0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |
| Contract name | `LMTS` |
| Token name | `Limitless Official Token` |
| Symbol | `LMTS` |
| Decimals | `18` |
| Total supply | `1,000,000,000 LMTS` |
| Raw total supply | `1000000000000000000000000000` |
| Compiler | `v0.8.28+commit.7893614a` |
| Dependencies | OpenZeppelin Contracts `5.4.0` |
| Classification | ERC-20 Token |
| Read / write / events | `9 / 4 / 3` |
| Live read block | `~46,919,650` |

BaseScan identifies the address as the Limitless LMTS token and shows project links, total supply, holders, and market metadata. Market data changes continuously, so it is not used here for valuation.

---

## Core Source

The entire custom contract is 677 bytes:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";

contract LMTS is ERC20, ERC20Permit {
    uint256 constant TOTALSUPPLY = 1e9 ether;

    constructor(
        string memory name_,
        string memory symbol_,
        address[] memory wallets,
        uint256[] memory amounts
    ) ERC20Permit(name_) ERC20(name_, symbol_) {
        require(wallets.length == amounts.length, "array_length");
        for (uint256 i = 0; i < wallets.length; i++) {
            _mint(wallets[i], amounts[i]);
        }
        require(totalSupply() == TOTALSUPPLY, "supply_mismatch");
    }
}
```

This source establishes three things:

1. LMTS does not implement custom transfer logic. Transfers, approvals, balances, and supply accounting come from OpenZeppelin `ERC20`.
2. LMTS does not implement its own signature scheme. `permit` comes from OpenZeppelin `ERC20Permit`.
3. The only custom business logic is deployment-time minting to arrays of wallets, followed by a hard check that final supply equals one billion tokens.

BaseScan displays this as similar match source code and warns that constructor code may differ. That distinction matters: runtime code proves the post-deployment function boundary, but initial allocation must be reconstructed from constructor arguments and deployment-time `Transfer(address(0), wallet, amount)` logs.

---

## Read Functions

### 1. ERC-20 reads

```
name()
symbol()
decimals()
totalSupply()
balanceOf(address)
allowance(owner, spender)
```

Current live values:

| Function | Value |
|---|---|
| `name()` | `Limitless Official Token` |
| `symbol()` | `LMTS` |
| `decimals()` | `18` |
| `totalSupply()` | `1000000000000000000000000000` |

The human-readable supply is `1,000,000,000 LMTS`.

### 2. Permit / EIP-712 reads

```
nonces(address)
DOMAIN_SEPARATOR()
eip712Domain()
```

The current `eip712Domain()` fields include:

| Field | Value |
|---|---|
| name | `Limitless Official Token` |
| version | `1` |
| chainId | `8453` |
| verifyingContract | `0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |

The signature domain binds approvals to Base and to this specific contract address. A permit for LMTS on Base should not replay directly on another chain or token contract.

---

## Write Functions

### 1. Standard ERC-20 writes

```
transfer(to, value)
approve(spender, value)
transferFrom(from, to, value)
```

These follow OpenZeppelin ERC-20 semantics.

There is no transfer tax, buy/sell limit, blacklist check, per-address limit, or router whitelist in the token code. The practical checks are balance, allowance, and the usual zero-address restrictions.

### 2. Permit approval

```
permit(owner, spender, value, deadline, v, r, s)
```

`permit` lets the owner sign an allowance approval off-chain. The spender or another relayer can submit that signature on-chain.

Precision matters:

- `permit` sets allowance. It does not move funds by itself.
- Asset movement still requires `transferFrom`.
- `nonces(owner)` provides replay protection.
- This OpenZeppelin `ERC20Permit` path uses ECDSA recovery. It is not the same as USDC's broader signed-transfer system with `transferWithAuthorization`, `bytes signature`, `SignatureChecker`, and ERC-1271 support.

LMTS has standard ERC-20 Permit, not a full signed payment system.

---

## Why Supply Is Fixed

The supply path is only:

```solidity
for (uint256 i = 0; i < wallets.length; i++) {
    _mint(wallets[i], amounts[i]);
}
require(totalSupply() == TOTALSUPPLY, "supply_mismatch");
```

That code runs only in the constructor.

After deployment:

1. The constructor cannot be called again.
2. `_mint` is internal and has no public wrapper.
3. There is no public or external `mint`.
4. There is no public or external `burn`.
5. OpenZeppelin ERC-20 transfers reject the zero address as receiver.

Within the public ABI of this contract, supply cannot be expanded or reduced by later admin action. Sending tokens to a dead address can reduce practical circulation, but it does not reduce `totalSupply()`.

---

## Admin & Risk

Smarts reports:

> No admin risk controls detected from the verified ABI.

That should be read narrowly: the token ABI and source do not expose common admin controls.

| Capability | Present |
|---|---|
| Owner / role management | No |
| Post-deploy mint | No |
| Post-deploy burn | No |
| Pause / unpause | No |
| Blacklist / freeze | No |
| Upgrade proxy | No |
| Tax / fee config | No |
| Rescue / sweep token | No |
| Snapshot / vote delegation | No |

The governance timeline also returns zero privileged events. That is expected: this token has no ownership, role-change, pause, or upgrade events to emit.

But no detected admin controls does not mean no project risk. It means the token contract itself lacks those levers. Treasury contracts, multisigs, vesting contracts, market makers, and liquidity pools need their own review.

---

## Recent Events

Recent events are ordinary `Transfer` events. There are no `OwnershipTransferred`, `Paused`, `RoleGranted`, or `Upgraded` events.

That supports a limited conclusion: activity through the LMTS runtime is primarily balance movement and allowance use, not admin parameter changes.

It does not identify the economic role of active addresses. Those may be wallets, routers, liquidity pools, exchange wallets, or other contracts. Each needs separate analysis.

---

## Contrast With USDC and Polymarket

Compared with the Polymarket architecture article in `docs/published/pm/`, an LMTS contract analysis should be shorter because LMTS is not a protocol architecture.

Polymarket's complexity sits in:

- off-chain order book plus on-chain settlement;
- CTF outcome shares;
- UMA oracle integration;
- pUSD / USDC.e / WCOL collateral paths;
- exchange, adapter, and oracle contracts with separate responsibilities.

USDC's complexity sits in:

- owner / masterMinter / pauser / blacklister roles;
- mint and burn operations;
- pause and blacklist controls;
- multiple signed-payment entry points.

LMTS has none of that inside the token runtime. Its analysis value is the opposite: **if you are reviewing LMTS, the token contract itself is not the hard part. The hard part is everything that holds and uses it.**

---

## What To Monitor Next

### 1. Initial allocation

The constructor accepts `wallets[]` and `amounts[]`, so all one billion LMTS were allocated at deployment.

The next questions are:

- Which addresses received the initial supply?
- Are they EOAs, multisigs, vesting contracts, treasuries, or liquidity pools?
- Do those addresses keep moving tokens to exchanges, pools, or new vaults?
- Is supply concentrated under one operational key?

This cannot be answered from the 677-byte runtime source alone. It requires deployment transaction data, initial mint logs, and holder snapshots.

### 2. Liquidity pools and approvals

The token has no tax logic, so trading behavior usually lives in DEX pools, routers, and aggregators.

Monitor:

- the main LMTS trading pools;
- paired assets;
- LP token custody;
- large allowances to routers or market contracts;
- whether external router, market, or treasury contracts are upgradeable or pausable.

### 3. Treasuries, multisigs, and vesting

If team, ecosystem, incentive, or investor allocations sit in separate contracts, the token code does not describe their release rules.

Key questions:

- Are the vesting contracts verified?
- Can cliff or vesting terms be changed?
- What is the multisig threshold?
- Can an admin release or migrate assets early?
- Do treasury contracts hold other critical assets?

### 4. Migration and fake-token risk

LMTS is a normal ERC-20. Anyone can deploy another token with the same name and symbol.

The reliable identifier is the chain plus contract address:

`Base: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`

Any future migration, wrapped version, or cross-chain version should be analyzed as a separate contract.

---

## Conclusion

LMTS keeps token runtime logic deliberately small: ERC-20 plus ERC-20 Permit.

From a contract-control perspective, it has a low-complexity surface: no owner, no upgrade, no pause, no blacklist, no post-deploy mint, and no fee configuration.

From an asset-risk perspective, the important work begins outside `LMTS.sol`: initial allocation, treasuries, multisigs, vesting, liquidity pools, venues, and project commitments. The first step is confirming that the token itself has no hidden control surface; the second step is reviewing the external addresses that hold and use it.

---

## References

| Item | Source |
|---|---|
| Contract info, ERC-20 state, source, admin risk, recent events | `https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |
| Token page, BaseScan source display, project links, market page metadata | `https://basescan.org/token/0x9EadbE35F3Ee3bF3e28180070C429298a1b02F93` |
| OpenZeppelin ERC-20 / ERC20Permit dependencies | `@openzeppelin/contracts@5.4.0` |
