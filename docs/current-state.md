# 当前状态

Git、真机和商店渠道按各条目对应的证据日期登记。

| 对象 | 版本与状态 | 依据 |
| --- | --- | --- |
| 开发主线 | **1.2.1+79**。PR #43 已合入 main，集成点和标签 `v1.2.1+79` 均指向 `6922421c`。四个 SDK 依赖使用 `ugk_trainer-v1.0.3`，解析为 `5570c93b` | [PR #43](https://github.com/mhgd3250905/HipLab/pull/43) · [版本台账](version-ledger.md#2026-11-24-android-2079-sdk-103-dev-候选) |
| Android 自用真机 | **1.2.1+79 / 2079**。2026-11-24 在 REDMI Turbo 5 Max 同签覆盖安装，冷启动更新、示范播放和 20 秒训练口令通过 | [包身份](version-ledger.md#2026-11-24-android-2079-sdk-103-dev-候选) · [验证](verification.md#2026-11-24-android-2079-sdk-103-dev-候选) |
| Android dev 候选 | **1.2.1+79 / 2079**，PR #43 源码使用 `ugk_trainer-v1.0.3` → `5570c93b`。现有 APK 随包 r2-v24，REDMI 验收时从 dev 更新到 r2-v25 | [包身份](version-ledger.md#2026-11-24-android-2079-sdk-103-dev-候选) · [验证](verification.md#2026-11-24-android-2079-sdk-103-dev-候选) |
| Android Play 封闭测试 Alpha | PR #37 的目标为 **1.1.3+70 / 70**。渠道状态以 Play Console 为准 | [渠道记录](version-ledger.md#2026-11-15-至-17-商店渠道回执) |
| Android Play 内部测试 | 2026-11-12 台账记载 **1.1.2+67 / 67** 对 wrist-test 发布 | [内部测试记录](version-ledger.md#2026-11-12-会员阶段收束-67) |
| Android Play 正式版权限 | 2026-11-15 10:54 回执为申请已收件、审核中 | [渠道记录](version-ledger.md#2026-11-15-至-17-商店渠道回执) |
| iOS TestFlight 内部测试 | 2026-11-25 回读 **1.2.1 (79)** 在 `Internal Testing` 组正在测试，构建类型为 `APP_STORE_ELIGIBLE` | [内部测试记录](version-ledger.md#2026-11-25-ios-build-79) |
| iOS App Store 审核 | 2026-11-25 回读 **1.1.0 (61)** 已过审，等待开发者手动发布。**1.2.1** 尚无商店版本或送审记录 | [版本台账](version-ledger.md#2026-11-25-ios-build-79) |
| iOS 开发候选 | `codex/ios-sdk-1.0.3` 的 **1.2.1 (79)**，归档源 `dfae02b`，SDK 1.0.3 固定 `5570c93b`。签名包已验，经 Transporter 交付 App Store Connect | [验证台账](verification.md#2026-11-25-ios-build-79) · [版本台账](version-ledger.md#2026-11-25-ios-build-79) |

主线随包展示素材为 r2-v24。SDK 检测到新目录后会先持久化并校验展示文件，再切换当前目录。主动打开动作后才准备训练视频和语音。[Android 2079 验证台账](verification.md#2026-11-24-android-2079-sdk-103-dev-候选)

商店条目记录最后有据可查的状态。后续事项见[开发事项](development-roadmap.md)，旧阶段状态见[历史快照](https://github.com/mhgd3250905/HipLab/blob/ba0d0c16ae56d7b679572be3a380969f0679b2dd/docs/current-state.md)。
