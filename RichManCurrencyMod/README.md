# 大富翁4Fun Lite (`com.softstar.RichmanLite` v10.8) 悬浮助手插件（货币修改 + 一键全解锁）

纯 Objective-C Runtime + UIKit 实现，**零 CydiaSubstrate / Substitute / ElleKit 依赖**，支持 Rootless / Rootful 越狱安装以及 TrollStore 巨魔 / 自签 IPA 直接注入。

## 一、逆向定位的核心符号与偏移 (`RichManLite` arm64 v10.8 / 10.8.1)

| 功能 / 模块 | 类与方法 | 虚拟地址 (arm64) | 持久化 / 刷新机制 |
| :--- | :--- | :--- | :--- |
| **大富翁币（金币）** | `GameData +ownedCoin` / `+setOwnedCoin:` | `0x100009e08` / `0x100009e14` | `NSUserDefaults -setEInt:forKey:@"ownedCoin"` + `InAppStoreView.labelCoin` |
| **元宝（代用券）** | `GameData +ownedToken` / `+setOwnedToken:` | `0x100009df0` / `0x100009dfc` | `NSUserDefaults -setEInt:forKey:@"ownedToken"` + `InAppStoreView.labelToken` / `ConsumeCardStoreView +updateTokens` |
| **局内现金 / 存款 / 点券** | `Char -money` / `-bank` / `-cardPoint` 及 setter / `add*` | `0x10001dd9c` / `0x10001ddac` / `0x10001ddbc` | `ViewPlay -updateCharNumberInfoImage` 实时刷新，过滤 `![ch isAI]` 仅作用于真人玩家 |
| **全地图解锁** | `GameData +ownedMap:` / `+loadOwnedMaps` | `0x100009e20` / `0x10000a390` | 遍历 `getMapsForSale` / `getMapsForPlay` / `getMapsForTokenSale`，写 `ownedMap<id> = 1` |
| **全人物解锁（含隐藏）** | `GameData +ownedChar:` / `+loadOwnedChars` | `0x100009f74` / `0x10000a608` | 遍历 `getCharsForSale` / `getCharsForPlay` / `getCharsForPlayHide` 等，写 `ownedChar<id> = 1` |
| **全皮肤/套装解锁** | `GameData +ownedSuit:` / `+loadOwnedSuits` | `0x100009f00` / `0x10000b02c` | 按 `%c-%@` (`'A'.. + charId`) 写 `ownedSuit<A..G>-<charId> = 1` |
| **全载具 / 卡片 / 道具** | `GameData +ownedVehicle:` / `+ownedCCard:` / `+ownedTool:` | `0x10000a0ac` / `0x10000a010` / `0x10000a148` | 写 `ownedVehicle<id>` / `ownedCard<id>` / `ownedTool-<DO/DE>` = `1` |
| **反盗版 / 重签绕过** | `iGameRichAppDelegate -checkIsPiracy` / `-doPiracyAct`、`SecHelper -dbgCheck` / `-fileCheck1..9` | `0x100075d8c` / `0x100075d54` / `0x1000ca3b0` | Swizzle 置空 / 返回 `NO`，防止自签注入触发退出 |

## 二、悬浮球功能一览

- 启动后在屏幕边缘自动挂载可拖动 **吸边悬浮球（「助手」）**，松手自动贴边半透明，不遮挡操作，横竖屏自适应。
- **货币修改**：大富翁币、元宝、局内现金、银行存款、局内点券精确修改、快捷加币、「货币一键全满」及「消费不减锁定」。
- **一键全解锁**：
  - 点击 **「一键解锁全部人物 / 皮肤 / 地图 / 载具 / 卡片 / 道具」** 立即写入游戏原生加密存档、重载 `GameData` 内存字典并实时刷新 `ViewSelect` / `ViewPlay` / `InAppStoreView` 界面。
  - 同时附带 **「常驻全解锁 Hook」** 开关，开启后防止云端同步回写导致重新上锁。

## 三、IPA 注入与越狱安装

- **免越狱 / TrollStore / 轻松签 / Sideloadly**：直接选择 `dist/RichManCurrencyMod/RichManCurrencyMod_arm64.dylib` 注入到 `大富翁4FunLite_10.8_decrypted.ipa`（或重命名为 `RichManCurrencyMod.dylib` 放入 `RichManLite.app/Frameworks/` 并用 `insert_dylib` 写入加载命令）。
- **Rootless 无根越狱**：安装 `dist/RichManCurrencyMod/RichManCurrencyMod_1.1.0_rootless.deb`。
- **Rootful 有根越狱**：安装 `dist/RichManCurrencyMod/RichManCurrencyMod_1.1.0_rootful.deb`。
