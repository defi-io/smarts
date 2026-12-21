---
date: 2026-06-05
source: https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (get_contract_info / get_erc20_info / read_contract_state / get_contract_source / get_admin_risk)
contract: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (LMTS)
verified_block: 46919650
tags: [erc20, lmts, limitless, base, smart-contract, smarts]
status: published
---

# 讀懂 LMTS 合約：一個極簡固定供應 ERC-20

合約：`0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`
鏈：Base mainnet
名稱：Limitless Official Token
符號：LMTS
規模：**9 個 view / 4 個 write / 3 個 events**

多數人看代幣，第一眼會看價格、FDV、持有人數和敘事。

但如果只看合約本身，LMTS 的結論很清楚：這不是一個可營運的複雜金融系統，也不是預測市場的撮合、結算或預言機核心合約。它是一個**極簡固定供應 ERC-20**，在 OpenZeppelin `ERC20 + ERC20Permit` 之上只加了一個建構函式，用來一次性鑄出 10 億枚代幣。

這篇只分析代幣合約，不評價價格，不判斷項目基本面，也不把官網或白皮書裡的經濟模型當成鏈上事實。

---

## 先給結論

LMTS 合約最重要的特徵不是「功能多」，而是「功能少」。

如果只記住 5 件事：

1. **供應固定**：`totalSupply()` 目前為 `1,000,000,000 LMTS`，也就是 `1e9 ether`。
2. **只在建構函式鑄幣**：原始碼裡唯一的 `_mint` 呼叫發生在 constructor；部署完成後，constructor 不再存在於 runtime code。
3. **沒有管理入口**：ABI 中沒有 `owner()`、`transferOwnership()`、`mint()`、`pause()`、`blacklist()`、`upgradeTo()` 這類函式。
4. **支援 Permit**：使用者可以用 EIP-2612 簽名授權 allowance，但這不是簽名轉帳，也不是 USDC 那種 `transferWithAuthorization`。
5. **風險轉移到程式碼之外**：合約層沒有明顯 admin backdoor，但初始分配、鎖倉、金庫、多簽、做市池和代幣經濟承諾都不在這份代幣程式碼裡。

換句話說，LMTS 不是 USDC 那種「帶發行和風控的美元作業系統」，也不是 Polymarket 那種「多合約撮合與結算架構」。它更像一個葉子資產：轉帳、授權、查餘額，外加簽名授權。

---

## 一句話定位

LMTS 是 Base 上一份**固定供應、無 owner、無升級、無稅費、無暫停、無黑名單**的 ERC-20 Permit 代幣合約；它本身不承載預測市場的業務邏輯，業務風險主要在代幣合約之外。

---

## 合約快照

| 欄位 | 目前值 |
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

BaseScan 同時顯示該地址為 Limitless 的 LMTS Token，並給出項目連結、總供應、持有人和市場資訊。市場資料會即時變化，本文不使用它做估值判斷。

---

## 核心原始碼

整個自訂合約只有 677 bytes：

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

這段原始碼說明三件事：

1. LMTS 沒有自己實作轉帳邏輯，轉帳、授權、餘額和總量都來自 OpenZeppelin `ERC20`。
2. LMTS 沒有自己實作簽名演算法，`permit` 來自 OpenZeppelin `ERC20Permit`。
3. LMTS 唯一的業務邏輯是「部署時按陣列鑄幣，並校驗最終總供應必須等於 10 億枚」。

BaseScan 頁面顯示的是 similar match source code，並提示 constructor 部分可能不同。這個提示很重要：runtime code 能證明部署後的函式邊界，但初始分配需要看建構參數和部署時的 `Transfer(address(0), wallet, amount)` 日誌，而不是只看這 677 bytes 原始碼。

---

## Read Functions

### 1. ERC-20 基礎讀取

```
name()
symbol()
decimals()
totalSupply()
balanceOf(address)
allowance(owner, spender)
```

這部分是普通 ERC-20 餘額表。

目前讀取結果：

| Function | Value |
|---|---|
| `name()` | `Limitless Official Token` |
| `symbol()` | `LMTS` |
| `decimals()` | `18` |
| `totalSupply()` | `1000000000000000000000000000` |

`totalSupply()` 換算成人類可讀格式就是 `1,000,000,000 LMTS`。

### 2. Permit / EIP-712 讀取

```
nonces(address)
DOMAIN_SEPARATOR()
eip712Domain()
```

這組函式來自 `ERC20Permit` 和 `EIP712`。

`eip712Domain()` 目前讀到的核心欄位是：

| Field | Value |
|---|---|
| name | `Limitless Official Token` |
| version | `1` |
| chainId | `8453` |
| verifyingContract | `0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |

這表示簽名不是跨鏈通用授權。簽名域綁定了 Base 的 chain id 和這份合約地址，防止同一份 permit 在其它鏈或其它 token 合約上被直接重放。

---

## Write Functions

### 1. 標準 ERC-20 寫函式

```
transfer(to, value)
approve(spender, value)
transferFrom(from, to, value)
```

這三個函式完全走 OpenZeppelin ERC-20 語義。

沒有交易稅，沒有買賣限制，沒有黑名單判斷，沒有按地址設定的限額，也沒有路由器白名單。`transfer` 和 `transferFrom` 的主要約束是餘額、allowance 和不能向零地址轉帳。

這點和很多「可調稅費」或「可凍結地址」的代幣不同。LMTS 合約沒有把這些營運能力寫進 token runtime code。

### 2. Permit 授權

```
permit(owner, spender, value, deadline, v, r, s)
```

`permit` 允許 token owner 離線簽名，spender 或第三方把簽名提交到鏈上，從而設定 allowance。它解決的是「授權也要先發一筆 `approve` 交易」的體驗問題。

但要精確區分：

- `permit` 只設定 allowance，不直接轉走資產。
- 真正移動資產仍然需要 spender 呼叫 `transferFrom`。
- `nonces(owner)` 提供防重放保護。
- OpenZeppelin 這版 `ERC20Permit` 使用 ECDSA 簽名恢復，不等同於 USDC 那種帶 `bytes signature` / `SignatureChecker` / ERC-1271 相容路徑的支付授權系統。

所以 LMTS 的簽名能力是標準 ERC-20 Permit，不是完整的簽名支付系統。

---

## 供應為什麼是固定的

LMTS 的固定供應不是靠「團隊承諾」，而是由 runtime code 的函式邊界決定。

原始碼中的供應路徑只有一條：

```solidity
for (uint256 i = 0; i < wallets.length; i++) {
    _mint(wallets[i], amounts[i]);
}
require(totalSupply() == TOTALSUPPLY, "supply_mismatch");
```

這段邏輯只在 constructor 中執行。

部署後有幾個直接後果：

1. constructor 不再能被呼叫。
2. `_mint` 是 internal 函式，外部使用者和管理員都不能直接呼叫。
3. 合約沒有 public/external `mint`。
4. 合約沒有 public/external `burn`。
5. OpenZeppelin ERC-20 的普通轉帳不能把接收方設為零地址。

因此，在這份合約的公開 ABI 內，供應不會因為後續管理動作而擴大或縮小。把 token 轉到 `0xdead` 之類地址只會改變可流通餘額分布，不會減少 `totalSupply()`。

---

## Admin & Risk

Smarts 的 admin risk 讀取結果是：

> No admin risk controls detected from the verified ABI.

這句話應該精確理解為：在這份 token 合約的 ABI 和原始碼中，沒有偵測到常見的管理控制面。

具體不存在的能力包括：

| 能力 | 是否存在 |
|---|---|
| Owner / role 管理 | 否 |
| 部署後 mint | 否 |
| 部署後 burn | 否 |
| Pause / unpause | 否 |
| Blacklist / freeze | 否 |
| Upgrade proxy | 否 |
| Tax / fee config | 否 |
| Rescue / sweep token | 否 |
| Snapshot / vote delegation | 否 |

最近 governance timeline 返回 0 條事件。原因也很直接：這份 token 合約沒有角色變更、暫停、升級這類事件可發。

但「沒有 admin risk controls」不等於「沒有項目風險」。它只說明 token 合約本身沒有這些後門或營運閥門。真正需要繼續分析的是持幣地址背後的金庫、多簽、鎖倉、交易池和協議合約。

---

## 近期事件說明了什麼

最近事件主要是 `Transfer`，這是符合預期的 ERC-20 行為。沒有看到 `OwnershipTransferred`、`Paused`、`RoleGranted`、`Upgraded` 這類治理或權限事件。

這能支持一個有限結論：LMTS token runtime code 的鏈上活動主要是餘額轉移和授權，不是管理參數變更。

但不能從最近 20 條 `Transfer` 裡直接推斷所有經濟行為。活躍地址可能是錢包、路由器、做市池、中心化交易所熱錢包或其它合約。要判斷它們的真實角色，需要繼續分析對應地址。

---

## 和 USDC / Polymarket 架構的差異

對照 `docs/published/pm/` 那篇 Polymarket 架構文，LMTS 的文章反而應該更短，因為它不是一套協議架構。

Polymarket 的核心複雜度在：

- 鏈下訂單簿 + 鏈上結算；
- CTF outcome shares；
- UMA 預言機；
- pUSD / USDC.e / WCOL 多層抵押路徑；
- 多份 exchange、adapter、oracle 合約之間的職責拆分。

USDC 的核心複雜度在：

- owner / masterMinter / pauser / blacklister 多角色；
- mint / burn 發行體系；
- pause / blacklist 風控體系；
- 多種簽名支付入口。

LMTS 不屬於這兩類。它沒有協議狀態機，也沒有發行營運面。它只把一個固定供應 token 放到 Base 上，然後把後續使用場景留給外部系統。

這也是它的主要分析價值：**如果要審 LMTS，代幣合約本身不是最複雜的地方；代幣之外的分配和使用系統才是重點。**

---

## 後續應該監控什麼

### 1. 初始分配地址

constructor 接收 `wallets[]` 和 `amounts[]`。這表示 10 億枚 LMTS 是在部署時一次性分配到一組地址。

需要繼續追蹤：

- 哪些地址拿到了初始份額；
- 這些地址是 EOA、多簽、鎖倉合約，還是交易池；
- 初始地址是否持續向交易所、做市池或新金庫轉帳；
- 是否存在單一地址集中控制大量供應。

這部分不在 token runtime code 中，必須從部署交易、初始 `Transfer` 事件和持倉快照裡讀。

### 2. 流動性池和路由器授權

LMTS 本身沒有稅費邏輯，市場交易行為通常發生在 DEX 池、路由器和聚合器中。

需要看：

- 主要 LMTS 交易池是哪幾個；
- 池子配對資產是什麼；
- LP token 是否鎖定或由誰持有；
- 大額 allowance 授權集中在哪些 spender；
- 路由器或做市合約是否可升級、可暫停或可提走資產。

### 3. 金庫、多簽和鎖倉合約

如果團隊、生態、激勵或投資人份額放在獨立合約裡，LMTS token 程式碼無法說明它們的釋放規則。

真正的風險問題會變成：

- 鎖倉合約是否 verified；
- cliff / vesting 參數是否可改；
- 多簽簽名門檻是多少；
- 是否存在管理員提前釋放或遷移資產的入口；
- 金庫是否還持有其它關鍵資產。

### 4. 官方遷移和假幣風險

LMTS 是普通 ERC-20，任何人都可以部署同名同符號代幣。使用者側最重要的識別條件仍然是鏈和合約地址：

`Base: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`

如果未來出現遷移、跨鏈版本或包裝版本，需要逐個驗證對應合約，而不能只看名字和符號。

---

## 結論

LMTS 合約的設計取向很明確：把 token runtime code 壓到最小，只保留 ERC-20 和 ERC-20 Permit。

從合約安全視角看，這是一個低複雜度、低管理面的 token：沒有 owner，沒有升級，沒有暫停，沒有黑名單，沒有部署後鑄幣入口，也沒有稅費參數。

從資產風險視角看，真正的問題不在 `LMTS.sol` 這 677 bytes 裡，而在它周圍的系統：初始分配、金庫、多簽、鎖倉、做市池、交易場所和項目方承諾。審這個 token，第一步是確認合約沒有隱藏控制面；第二步才是去審那些持有和使用 LMTS 的外部地址。

---

## 參考

| 內容 | 來源 |
|---|---|
| 合約資訊、ERC-20 狀態、原始碼、admin risk、近期事件 | `https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |
| Token 頁面、BaseScan source display、項目連結、市場頁元資料 | `https://basescan.org/token/0x9EadbE35F3Ee3bF3e28180070C429298a1b02F93` |
| OpenZeppelin ERC-20 / ERC20Permit 依賴 | `@openzeppelin/contracts@5.4.0` |
