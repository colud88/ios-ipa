# PriceAlerts · 行情提醒

非托管、不接触私钥的加密行情工具（iOS / SwiftUI，可直接编译上架）。

## 页面清单

| # | 页面 | 说明 |
| --- | --- | --- |
| 1 | 引导页 | 3 页介绍，可跳过；只显示一次 |
| 2 | 登录 / 注册 | 邮箱 + 密码，支持「跳过，先逛逛」游客模式 |
| 3 | 行情 | 市值前 100，搜索、下拉刷新、星标加自选、错误提示 |
| 4 | 币种详情 | 价格、24h 涨跌、7/30/90 天折线图、提醒的增删开关 |
| 5 | 搜索 | 统一搜币种 / 已保存地址 / 提醒，含快捷入口 |
| 6 | 热门趋势 | CoinGecko trending，可跳详情 |
| 7 | 市场概览 | 总市值、24h 成交额与变化、BTC/ETH 占比、涨幅榜/跌幅榜 |
| 8 | 自选 | 自选币种列表 + 提醒列表，支持删除 |
| 9 | 价格提醒 | 全部提醒、启停、删除，底部弹出「新建提醒」表单 |
| 10 | 地址列表 | 多链地址录入、余额、行内刷新、进入详情 |
| 11 | 地址详情 | 二维码、复制地址、余额与更新时间、区块浏览器跳转 |
| 12 | 我的 | 账号信息 / 游客状态、数据统计、各页入口、退出登录 |
| 13 | 设置 | 计价货币、刷新间隔、通知入口、关于、隐私政策 |
| 14 | 通知设置 | 权限状态、请求权限、跳系统设置 |
| 15 | 关于与合规 | 版本、数据来源、合规声明、联系方式 |
| 16 | 隐私政策 | 收集范围与用户选择 |

底部 Tab：行情 / 搜索 / 自选 / 我的。

## 能力

- 本地持久化：自选、提醒、地址、设置为 JSON（Application Support）
- 行情缓存：先读缓存秒开，再刷新（Caches）
- 会话：登录 token 存 Keychain
- 通知：本地通知，到价触发一次；权限状态可查
- 网络：全部 HTTPS、只读；ETH 多节点回退、SOL 双节点回退、BTC 走 mempool.space
- 隐私清单：`PrivacyInfo.xcprivacy`（UserDefaults / 文件时间戳）

## 结构

```
PriceAlerts/
├─ project.yml                     XcodeGen 工程
├─ Sources/
│  ├─ PriceAlertsApp.swift         引导 → 登录 → 主界面
│  ├─ AppConfig.swift              后端地址、隐私政策/支持链接
│  ├─ Models.swift                 Coin / Fiat / Chain / 提醒 / 地址 / 格式化
│  ├─ Auth/
│  │  ├─ AuthService.swift         register / login / me
│  │  └─ AuthStore.swift           会话状态 + Keychain
│  ├─ Services/
│  │  ├─ CoinGecko.swift           行情、图表、trending、global
│  │  ├─ AddressLookup.swift       ETH / BTC / SOL 余额
│  │  ├─ Store.swift               状态、持久化、提醒判定、定时刷新
│  │  └─ LocalNotify.swift         本地通知
│  └─ Views/                       各页面（见上表）
│     └─ Settings/                 通知设置 / 关于 / 隐私政策
└─ Resources/
   ├─ PrivacyInfo.xcprivacy
   └─ Assets.xcassets
```

## 数据源与网络

| 用途 | 接口 |
| --- | --- |
| 行情 / 趋势（默认） | Binance 公共行情 `data-api.binance.vision`、`api.binance.com`（国内可达性最好，无需 key） |
| 备用行情 | CoinGecko `/api/v3`、CoinCap `/api/v2` |
| K 线 | Binance `/api/v3/klines`，失败回退 CoinGecko |
| 汇率 | `open.er-api.com`（USD → CNY/HKD/EUR/JPY，缓存 1 小时） |
| BTC 余额 | `mempool.space` |
| ETH 余额 | `eth.llamarpc.com` / `cloudflare-eth.com` |
| SOL 余额 | `api.mainnet-beta.solana.com` |

设置 → **数据源**：自动 / Binance / CoinGecko / CoinCap，自动模式按 Binance → CoinGecko → CoinCap 依次回退。

设置 → **网络诊断**：逐个测 Binance、CoinGecko、CoinCap、汇率、mempool、ETH RPC、SOL RPC，直接看出哪条不通（被墙的通常是 CoinGecko）。

行情列表的「前 N 名」按 24h 成交额排序（Binance 不提供市值），市场概览里的占比也按成交额计算，只有在能用市值来源时才显示总市值。

## 登录后端

`AppConfig.apiBase` 默认指向 `https://test.forgetcx.eu.cc`，接口在 `/api/auth.php`。

在服务器上放：

```
站点根目录/
└─ api/
   ├─ auth.php        ← 用 server/api/auth.php
   └─ data/           ← 需要可写，建议加 .htaccess 禁止直接访问
```

接口约定（详见 `server/api/auth.php` 顶部注释）：

```
POST /api/auth.php?action=register   {"email","password","nickname"}
POST /api/auth.php?action=login      {"email","password"}
POST /api/auth.php?action=me         Authorization: Bearer <token>
→ {"ok":true,"token":"...","user":{"id","email","nickname","createdAt"}}
```

不配后端也能用：登录页提示演示模式，「跳过，先逛逛」进游客模式，所有本地功能照常。

## 编译

```bash
brew install xcodegen
cd PriceAlerts && xcodegen generate
open PriceAlerts.xcodeproj
```

CI：`.github/workflows/ios.yml`（macos-14，xcodegen + xcodebuild，`CODE_SIGNING_ALLOWED=NO`）。

## 上架前

- [ ] `project.yml` 改 Bundle ID
- [ ] 换正式 AppIcon（当前是程序生成的占位图）
- [ ] `AppConfig` 里的隐私政策 / 用户协议 / 支持邮箱换成真实地址
- [ ] 确认游客模式可用（审核员不一定愿意注册）
- [ ] App Store Connect 填加密出口合规（仅系统 TLS 可勾豁免）
- [ ] 隐私清单按实际 API 复核
