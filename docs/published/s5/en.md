# Can USDT, USDC or DAI freeze your money? What the code allows

Of six major dollar stablecoins on Ethereum, four can freeze an individual address: USDT, USDC, PYUSD and USD1. USDS and DAI have no freeze function and no pause function. The four freezable coins made up 93% of the combined Ethereum supply of the six.

What happens after a freeze differs from coin to coin. On USDC the money stays where it is and cannot move. The USDT, PYUSD and USD1 contracts also have functions that can destroy, wipe or move a frozen balance.

All of this is as of 2026-11-08. I read the contract source and on-chain state of each coin. What follows describes what the contracts are able to do. It does not assess how any issuer has actually used these powers.

## Five switches

Many people treat stablecoins as dollars on a blockchain, with little difference between one and another. By price that holds, since they all trade around 1 dollar. The contracts differ a lot.

I split control over a stablecoin into five switches:

- **Upgradeable:** whether the contract logic can be replaced as a whole.
- **Minting:** who has the right to create new coins.
- **Global pause:** whether everyone's transfers can be stopped at once.
- **Address freeze:** whether a single address can be locked.
- **Clearing a frozen balance:** whether the money in a frozen address can then be disposed of.

| Coin | Upgradeable | Minting | Global pause | Address freeze | Clear frozen balance |
|---|---|---|---|---|---|
| USDT | Migration | Issuer | Yes | Yes | Yes |
| USDC | Yes | Issuer | Yes | Yes | No |
| PYUSD | Yes | Issuer | Yes | Yes | Yes |
| USD1 | Yes | Issuer | Yes | Yes | Yes |
| USDS | Yes | Authorized contracts | No | No | No |
| DAI | No | Authorized contracts | No | No | No |

"Migration" means the USDT contract is not a proxy, but the issuer can point it at a replacement contract.

USDT, USDC, PYUSD and USD1 are issued by companies and backed by dollar reserves, and nearly all of their switches are on. The one exception in the table is USDC, which can lock a frozen balance but has no function to clear it.

Two details in the table need explaining.

The USDT contract is not a proxy. However, its owner can call `deprecate`, which forwards all calls to a new contract. The effect is that the whole token can be migrated, so the table marks it as "Migration".

For USDS and DAI, the right to mint does not sit with a company. It sits with a set of authorized protocol contracts, called `wards` in the code, and a governance process decides who can be added.

## How much of the supply can be frozen

These are the figures for Ethereum only, taken from each contract's `totalSupply` on 2026-11-08. Other chains are not included.

| Coins | Supply on Ethereum | Can freeze an address |
|---|---|---|
| USDT | 84.3 billion | Yes |
| USDC | 46.2 billion | Yes |
| PYUSD and USD1 combined | less than 3 billion | Yes |
| USDS and DAI combined | about 10.1 billion | No |

The four that can freeze account for 93% of the six coins' combined supply.

So the great majority of dollar stablecoins circulating on-chain, measured here across these six on Ethereum, are dollars that can be frozen. That is not a defect. It is the cost of issuing in a compliant way: an issuer that has to cooperate with law enforcement and sanctions requirements has to keep this key.

## One word, three outcomes

The fifth switch is the easiest to overlook. It decides what happens to the money once an address is frozen.

**USDC: locked in place.** The balance is still there, but it cannot be sent out, and the address cannot receive either.

**USDT: can be destroyed.** The owner can call `destroyBlackFunds`, which destroys the balance of the blacklisted address and reduces total supply at the same time. There is also an asymmetry: USDT's transfer check only blocks the sender, so a frozen address can still receive USDT.

**PYUSD: can be wiped.** The contract has `wipeFrozenAddress`, which resets a frozen address's balance to zero and reduces total supply by the same amount. The effect is the same as USDT's destroy function.

**USD1: can be moved.** `drain` can transfer the entire balance of a frozen account to the owner, and `reallocate` can move the funds to a designated replacement address.

That means "my money was frozen" describes very different situations depending on the coin. On USDC, the money is still there waiting for a decision to unfreeze it. On the other three, it may no longer be in that address.

USDS and DAI are outside this comparison because their contracts have no freeze function.

Issuers of tokenized stocks can block an address as well. asset.org has read the terms and contracts of five of them and compares [what each can do](https://asset.org/guides/tokenized-stock-freeze).

## Five questions to ask about any stablecoin

The table works as a checklist if you accept payment in stablecoins, manage funds with them, or are sizing up a newly issued one.

1. **Can it be upgraded?** If it can, the rules you read today may be replaced tomorrow.
2. **Who can mint?** An issuing company, or a set of authorized contracts.
3. **Can it be paused with one action?** During a pause, nobody's coins can move.
4. **Can a single address be frozen?**
5. **What happens to the money after a freeze?** It may stay locked, be destroyed, or be moved elsewhere.

Most people ask the first four. I find the fifth separates these coins the most, because it decides whether, when something goes wrong, you are facing a wait or a loss.

All of these questions can be answered from the contract source and on-chain state.

---

## Data notes

- **Date:** contract code, permissions and supply were read on 2026-11-08.
- **Chain:** Ethereum mainnet only.
- **Contracts:** USDT `0xdac1…1ec7`, USDC `0xa0b8…eb48`, PYUSD `0x6c3e…a0e8`, USD1 `0x8d0d…8b0d`, USDS `0xdc03…384f`, DAI `0x6b17…1d0f`.
- **Switches:** based on each contract's verified source code and smarts.md permission detection. For USDT's freeze and destroy logic see `addBlackList` and `destroyBlackFunds`; for PYUSD see `wipeFrozenAddress`; for USD1 see `drain` and `reallocate`.
- **Supply:** each contract's `totalSupply` on Ethereum mainnet on 2026-11-08, excluding other chains.
- **Scope:** this article describes what the contracts are able to do. It does not assess how any issuer actually uses these powers.
