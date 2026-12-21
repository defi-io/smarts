---
date: 2026-06-05
source: https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (get_contract_info / get_erc20_info / read_contract_state / get_contract_source / get_admin_risk)
contract: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93 (LMTS)
verified_block: 46919650
tags: [erc20, lmts, limitless, base, smart-contract, smarts]
status: published
---

# 读懂 LMTS 合约：一个极简固定供应 ERC-20

合约：`0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`
链：Base mainnet
名称：Limitless Official Token
符号：LMTS
规模：**9 个 view / 4 个 write / 3 个 events**

多数人看代币，第一眼会看价格、FDV、持有人数和叙事。

但如果只看合约本身，LMTS 的结论很清楚：这不是一个可运营的复杂金融系统，也不是预测市场的撮合、结算或预言机核心合约。它是一个**极简固定供应 ERC-20**，在 OpenZeppelin `ERC20 + ERC20Permit` 之上只加了一个构造函数，用来一次性铸出 10 亿枚代币。

这篇只分析代币合约，不评价价格，不判断项目基本面，也不把官网或白皮书里的经济模型当成链上事实。

---

## 先给结论

LMTS 合约最重要的特征不是“功能多”，而是“功能少”。

如果只记住 5 件事：

1. **供应固定**：`totalSupply()` 当前为 `1,000,000,000 LMTS`，也就是 `1e9 ether`。
2. **只在构造函数铸币**：源码里唯一的 `_mint` 调用发生在 constructor；部署完成后，constructor 不再存在于 runtime code。
3. **没有管理入口**：ABI 中没有 `owner()`、`transferOwnership()`、`mint()`、`pause()`、`blacklist()`、`upgradeTo()` 这类函数。
4. **支持 Permit**：用户可以用 EIP-2612 签名授权 allowance，但这不是签名转账，也不是 USDC 那种 `transferWithAuthorization`。
5. **风险转移到代码之外**：合约层没有明显 admin backdoor，但初始分配、锁仓、金库、多签、做市池和代币经济承诺都不在这份代币代码里。

换句话说，LMTS 不是 USDC 那种“带发行和风控的美元操作系统”，也不是 Polymarket 那种“多合约撮合与结算架构”。它更像一个叶子资产：转账、授权、查余额，外加签名授权。

---

## 一句话定位

LMTS 是 Base 上一份**固定供应、无 owner、无升级、无税费、无暂停、无黑名单**的 ERC-20 Permit 代币合约；它本身不承载预测市场的业务逻辑，业务风险主要在代币合约之外。

---

## 合约快照

| 字段 | 当前值 |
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

BaseScan 同时显示该地址为 Limitless 的 LMTS Token，并给出项目链接、总供应、持有人和市场信息。市场数据会实时变化，本文不使用它做估值判断。

---

## 核心源码

整个自定义合约只有 677 字节：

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

这段源码说明三件事：

1. LMTS 没有自己实现转账逻辑，转账、授权、余额和总量都来自 OpenZeppelin `ERC20`。
2. LMTS 没有自己实现签名算法，`permit` 来自 OpenZeppelin `ERC20Permit`。
3. LMTS 唯一的业务逻辑是“部署时按数组铸币，并校验最终总供应必须等于 10 亿枚”。

BaseScan 页面显示的是 similar match source code，并提示 constructor 部分可能不同。这个提示很重要：runtime code 能证明部署后的函数边界，但初始分配需要看构造参数和部署时的 `Transfer(address(0), wallet, amount)` 日志，而不是只看这 677 字节源码。

---

## Read Functions

### 1. ERC-20 基础读取

```
name()
symbol()
decimals()
totalSupply()
balanceOf(address)
allowance(owner, spender)
```

这部分是普通 ERC-20 余额表。

当前读取结果：

| Function | Value |
|---|---|
| `name()` | `Limitless Official Token` |
| `symbol()` | `LMTS` |
| `decimals()` | `18` |
| `totalSupply()` | `1000000000000000000000000000` |

`totalSupply()` 换算成人类可读格式就是 `1,000,000,000 LMTS`。

### 2. Permit / EIP-712 读取

```
nonces(address)
DOMAIN_SEPARATOR()
eip712Domain()
```

这组函数来自 `ERC20Permit` 和 `EIP712`。

`eip712Domain()` 当前读取到的核心字段是：

| Field | Value |
|---|---|
| name | `Limitless Official Token` |
| version | `1` |
| chainId | `8453` |
| verifyingContract | `0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |

这意味着签名不是跨链通用授权。签名域绑定了 Base 的 chain id 和这份合约地址，防止同一份 permit 在其它链或其它 token 合约上被直接重放。

---

## Write Functions

### 1. 标准 ERC-20 写函数

```
transfer(to, value)
approve(spender, value)
transferFrom(from, to, value)
```

这三个函数完全走 OpenZeppelin ERC-20 语义。

没有交易税，没有买卖限制，没有黑名单判断，没有按地址设置的限额，也没有路由器白名单。`transfer` 和 `transferFrom` 的主要约束是余额、allowance 和不能向零地址转账。

这点和很多“可调税费”或“可冻结地址”的代币不同。LMTS 合约没有把这些运营能力写进 token runtime code。

### 2. Permit 授权

```
permit(owner, spender, value, deadline, v, r, s)
```

`permit` 允许 token owner 离线签名，spender 或第三方把签名提交到链上，从而设置 allowance。它解决的是“授权也要先发一笔 `approve` 交易”的体验问题。

但要精确区分：

- `permit` 只设置 allowance，不直接转走资产。
- 真正移动资产仍然需要 spender 调用 `transferFrom`。
- `nonces(owner)` 提供防重放保护。
- OpenZeppelin 这版 `ERC20Permit` 使用 ECDSA 签名恢复，不等同于 USDC 那种带 `bytes signature` / `SignatureChecker` / ERC-1271 兼容路径的支付授权系统。

所以 LMTS 的签名能力是标准 ERC-20 Permit，不是完整的签名支付系统。

---

## 供应为什么是固定的

LMTS 的固定供应不是靠“团队承诺”，而是由 runtime code 的函数边界决定。

源码中的供应路径只有一条：

```solidity
for (uint256 i = 0; i < wallets.length; i++) {
    _mint(wallets[i], amounts[i]);
}
require(totalSupply() == TOTALSUPPLY, "supply_mismatch");
```

这段逻辑只在 constructor 中执行。

部署后有几个直接后果：

1. constructor 不再能被调用。
2. `_mint` 是 internal 函数，外部用户和管理员都不能直接调用。
3. 合约没有 public/external `mint`。
4. 合约没有 public/external `burn`。
5. OpenZeppelin ERC-20 的普通转账不能把接收方设为零地址。

因此，在这份合约的公开 ABI 内，供应不会因为后续管理动作而扩大或缩小。把 token 转到 `0xdead` 之类地址只会改变可流通余额分布，不会减少 `totalSupply()`。

---

## Admin & Risk

Smarts 的 admin risk 读取结果是：

> No admin risk controls detected from the verified ABI.

这句话应该精确理解为：在这份 token 合约的 ABI 和源码中，没有检测到常见的管理控制面。

具体不存在的能力包括：

| 能力 | 是否存在 |
|---|---|
| Owner / role 管理 | 否 |
| 部署后 mint | 否 |
| 部署后 burn | 否 |
| Pause / unpause | 否 |
| Blacklist / freeze | 否 |
| Upgrade proxy | 否 |
| Tax / fee config | 否 |
| Rescue / sweep token | 否 |
| Snapshot / vote delegation | 否 |

最近 governance timeline 返回 0 条事件。原因也很直接：这份 token 合约没有角色变更、暂停、升级这类事件可发。

但“没有 admin risk controls”不等于“没有项目风险”。它只说明 token 合约本身没有这些后门或运营阀门。真正需要继续分析的是持币地址背后的金库、多签、锁仓、交易池和协议合约。

---

## 近期事件说明了什么

最近事件主要是 `Transfer`，这是符合预期的 ERC-20 行为。没有看到 `OwnershipTransferred`、`Paused`、`RoleGranted`、`Upgraded` 这类治理或权限事件。

这能支持一个有限结论：LMTS token runtime code 的链上活动主要是余额转移和授权，不是管理参数变更。

但不能从最近 20 条 `Transfer` 里直接推断所有经济行为。活跃地址可能是钱包、路由器、做市池、中心化交易所热钱包或其它合约。要判断它们的真实角色，需要继续分析对应地址。

---

## 和 USDC / Polymarket 架构的差异

对照 `docs/published/pm/` 那篇 Polymarket 架构文，LMTS 的文章反而应该更短，因为它不是一套协议架构。

Polymarket 的核心复杂度在：

- 链下订单簿 + 链上结算；
- CTF outcome shares；
- UMA 预言机；
- pUSD / USDC.e / WCOL 多层抵押路径；
- 多份 exchange、adapter、oracle 合约之间的职责拆分。

USDC 的核心复杂度在：

- owner / masterMinter / pauser / blacklister 多角色；
- mint / burn 发行体系；
- pause / blacklist 风控体系；
- 多种签名支付入口。

LMTS 不属于这两类。它没有协议状态机，也没有发行运营面。它只把一个固定供应 token 放到 Base 上，然后把后续使用场景留给外部系统。

这也是它的主要分析价值：**如果要审 LMTS，代币合约本身不是最复杂的地方；代币之外的分配和使用系统才是重点。**

---

## 后续应该监控什么

### 1. 初始分配地址

constructor 接收 `wallets[]` 和 `amounts[]`。这意味着 10 亿枚 LMTS 是在部署时一次性分配到一组地址。

需要继续追踪：

- 哪些地址拿到了初始份额；
- 这些地址是 EOA、多签、锁仓合约，还是交易池；
- 初始地址是否持续向交易所、做市池或新金库转账；
- 是否存在单一地址集中控制大量供应。

这部分不在 token runtime code 中，必须从部署交易、初始 `Transfer` 事件和持仓快照里读。

### 2. 流动性池和路由器授权

LMTS 本身没有税费逻辑，市场交易行为通常发生在 DEX 池、路由器和聚合器中。

需要看：

- 主要 LMTS 交易池是哪几个；
- 池子配对资产是什么；
- LP token 是否锁定或由谁持有；
- 大额 allowance 授权集中在哪些 spender；
- 路由器或做市合约是否可升级、可暂停或可提走资产。

### 3. 金库、多签和锁仓合约

如果团队、生态、激励或投资人份额放在独立合约里，LMTS token 代码无法说明它们的释放规则。

真正的风险问题会变成：

- 锁仓合约是否 verified；
- cliff / vesting 参数是否可改；
- 多签签名门槛是多少；
- 是否存在管理员提前释放或迁移资产的入口；
- 金库是否还持有其它关键资产。

### 4. 官方迁移和假币风险

LMTS 是普通 ERC-20，任何人都可以部署同名同符号代币。用户侧最重要的识别条件仍然是链和合约地址：

`Base: 0x9eadbe35f3ee3bf3e28180070c429298a1b02f93`

如果未来出现迁移、跨链版本或包装版本，需要逐个验证对应合约，而不能只看名字和符号。

---

## 结论

LMTS 合约的设计取向很明确：把 token runtime code 压到最小，只保留 ERC-20 和 ERC-20 Permit。

从合约安全视角看，这是一个低复杂度、低管理面的 token：没有 owner，没有升级，没有暂停，没有黑名单，没有部署后铸币入口，也没有税费参数。

从资产风险视角看，真正的问题不在 `LMTS.sol` 这 677 字节里，而在它周围的系统：初始分配、金库、多签、锁仓、做市池、交易场所和项目方承诺。审这个 token，第一步是确认合约没有隐藏控制面；第二步才是去审那些持有和使用 LMTS 的外部地址。

---

## 参考

| 内容 | 来源 |
|---|---|
| 合约信息、ERC-20 状态、源码、admin risk、近期事件 | `https://smarts.md/base/0x9eadbe35f3ee3bf3e28180070c429298a1b02f93` |
| Token 页面、BaseScan source display、项目链接、市场页元数据 | `https://basescan.org/token/0x9EadbE35F3Ee3bF3e28180070C429298a1b02F93` |
| OpenZeppelin ERC-20 / ERC20Permit 依赖 | `@openzeppelin/contracts@5.4.0` |
