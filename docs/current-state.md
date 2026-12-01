# 当前状态

Git、真机和商店渠道按各条目对应的证据日期登记。

| 对象 | 版本与状态 | 依据 |
| --- | --- | --- |
| 开发主线 | **1.2.2+80**。随包展示素材 r2-v40 已合入 main，四个 SDK 依赖固定到 ugk_trainer-v1.0.3（`5570c93b`） | [构建源](https://github.com/mhgd3250905/HipLab/commit/16e17bfe307ca296e9c7763575bf52e7ef23933e) · [版本台账](version-ledger.md#2026-12-01-android-80-alpha) |
| Android 自用真机 | **1.2.1+79 / 2079**。2026-11-24 在 REDMI Turbo 5 Max 同签覆盖安装，冷启动更新、示范播放和 20 秒训练口令通过 | [包身份](version-ledger.md#2026-11-24-android-2079-sdk-103-dev-候选) · [验证](verification.md#2026-11-24-android-2079-sdk-103-dev-候选) |
| Android dev 候选 | **1.2.1+79 / 2079**，PR #43 源码使用 `ugk_trainer-v1.0.3` → `5570c93b`。现有 APK 随包 r2-v24，REDMI 验收时从 dev 更新到 r2-v25 | [包身份](version-ledger.md#2026-11-24-android-2079-sdk-103-dev-候选) · [验证](verification.md#2026-11-24-android-2079-sdk-103-dev-候选) |
| Android Play 封闭测试 Alpha | **1.2.2 (80)** 于 2026-12-01 09:13 提交，状态为审核中，沿用原 Google 群组和 178 个国家/地区。已发布版本为 **1.1.3 (70)** | [提交 #7](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/publishing/submission-activity/7/details) |
| Android Play 内部测试 | 2026-11-12 台账记载 **1.1.2+67 / 67** 对 wrist-test 发布 | [内部测试记录](version-ledger.md#2026-11-12-会员阶段收束-67) |
| Android Play 正式版权限 | Play Console 显示需继续进行封闭测试。2026-12-01 的送审走 Alpha | [渠道记录](version-ledger.md#2026-11-15-至-17-商店渠道回执) · [本次 Alpha 回执](version-ledger.md#2026-12-01-android-80-alpha) |
| iOS TestFlight 内部测试 | 2026-11-12 回读 **1.1.2 (68)** 在内部组可用 | [内部测试记录](version-ledger.md#2026-11-12-首次-ai-数据共享同意-68-候选) |
| iOS App Store 审核 | iOS PR #38 以 **1.1.0 (61)** 的送审源码为基线，审核结果以 App Store Connect 为准 | [PR #38](https://github.com/mhgd3250905/HipLab/pull/38) |
| iOS 开发候选 | 截至 2026-11-19，独立 PR #38 仍为 Draft，源码 d281695，版本 **1.1.3 (71)**，SDK 固定 63e2481 | [PR #38](https://github.com/mhgd3250905/HipLab/pull/38) |

主线随包展示素材为 r2-v40，包含 248 个训练动作及 Thomas 自测演示的封面、缩略图与站位图。展示资源可离线查看，训练视频和语音按需获取。[本次验证](verification.md#2026-12-01-android-80-alpha)

商店条目记录最后有据可查的状态。后续事项见[开发事项](development-roadmap.md)，旧阶段状态见[历史快照](https://github.com/mhgd3250905/HipLab/blob/ba0d0c16ae56d7b679572be3a380969f0679b2dd/docs/current-state.md)。
