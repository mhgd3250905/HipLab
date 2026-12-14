# 当前状态

## 2026-12-14 Android 2091 测试包

源码 1.2.3+91，SDK 锁定 ugk_trainer-v1.0.7（6c668594），r2-v46 stable。仅交付正式签名 arm64 APK 2091，未上架。详见[版本台账](version-ledger.md)。

## 2026-12-12 训练 SDK 与 r2-v46

HipLab 源码固定 SDK `6c668594`，内置 r2-v46，stable 渠道。目录 588 条、587 个可训练，HipLab 动作库展示 288 个，Coach 248 个。训练时序、疼痛反馈的系统按键防护和已保存计划的兼容性见[升级报告](training-sdk-r2-v46-2026-12-12.md)。真机通知栏、锁屏与耳机待验。下方 90 号条目是现有商店构建的历史记录。

## 2026-12-07 Android 正式版 90

Android 主线 **1.2.2+90** 已推送。正式 AAB 从 `7e01f30` 构建，固定 SDK `3a4318a9`，内置 r2-v44，使用 stable 更新渠道。Google Play 正式轨道提交 #12 为**审核中**，替换已取消的 #11（89）。正式轨道的 178 个国家和地区与 Flare 逐项相同，过审后自动全面发布。[Play 提交 #12](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/publishing/submission-activity/12/details) · [版本台账](version-ledger.md#2026-12-07-android-90-正式版送审)

同源码另出 Android arm64 语音测试包 **2090**。ADB 未识别到真机，覆盖安装和真机听验仍待完成。[验证台账](verification.md#2026-12-07-android-90-正式版与-2090-测试包)

## 2026-12-03 拍首报数 Android 2088 候选

Android arm64 dev 包 **1.2.2+88 / 2088** 已在真机覆盖安装。首拍报「一」，末拍保留数字，准备快进从「开始」直接进入首拍。语音时序自动化验证通过，真机听感待验收。[版本台账](version-ledger.md#2026-12-03-android-2088-拍首报数候选)

## 2026-12-03 拍首报数 Android 2087 候选

SDK 的拍首修正已接入 `codex/catalog-update-sdk`，Android arm64 dev 包 **1.2.2+87 / 2087** 已同签覆盖 2085 并回读版本。语音调度的自动化测试通过，真机听感待验收。[版本台账](version-ledger.md#2026-12-03-android-2087-拍首报数候选) · [验证台账](verification.md#2026-12-03-android-2087-拍首报数候选)

## 2026-12-03 动作库更新 SDK 候选

HipLab 主线已接收 PR #45，对应合并点 `59cd7c3`。后续 SDK 共用候选在 `codex/catalog-update-sdk`，已构建 Android arm64 dev 包 **1.2.2+86 / 2086**。动作库更新、重试、免重启搜索及冷启动缓存已通过软件验证。真机验收待完成。[版本台账](version-ledger.md#2026-12-03-android-2086-动作库-sdk-候选) · [验证台账](verification.md#2026-12-03-android-2086-动作库-sdk-候选)

以下为 12 月 2 日的历史快照，最新 Android 正式轨道和构建以本页顶部为准。

| 对象 | 版本与状态 | 依据 |
| --- | --- | --- |
| 开发主线 | **1.2.2+84**。Android 拍首模式准备及换边倒数已接入 SDK 修正，四包固定到 `a954381`。主线合并点 `751f613`，Android 版本标签 `v1.2.2+84` | [版本台账](version-ledger.md#2026-12-02-android-84-alpha-倒数同步) · [验证台账](verification.md#2026-12-02-android-84-alpha-倒数同步) |
| Android 自用真机 | **1.2.2+80 / 2080**。`feat/rep-start-count` 的 dev 签名 APK 于 12 月 1 日在 REDMI Turbo 5 Max 同签覆盖安装并获用户真机确认 | [版本台账](version-ledger.md#2026-12-01-android-2080-拍首报数候选) · [验证台账](verification.md#2026-12-01-android-2080-拍首报数候选) |
| Android Play 封闭测试 Alpha | **1.2.2 (84)** 于 12 月 2 日 14:29 提交，回读为**审核中**。沿用原 Google 群组与 178 个国家和地区。#8 的 **1.2.2 (81)** 已向原测试者发布 | [Play 提交 #9](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/publishing/submission-activity/9/details) · [版本台账](version-ledger.md#2026-12-02-android-84-alpha-倒数同步) |
| Android Play 内部测试 | 12 月 2 日回读 **1.1.2 (68)** 已面向内部测试人员发布 | [Play 内测回执](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/tracks/4701079694408471816/releases/4/details) |
| Android Play 正式版权限 | 2026-11-16 申请未通过，需继续封闭测试。12 月 1 日的送审走 Alpha | [版本台账](version-ledger.md#2026-12-01-r2-v40-发版) |
| Google Play 隐私政策整改 | 11 月 29 日仅送审隐私政策网址。12 月 1 日回读提交 #6 为**已发布** | [渠道记录](version-ledger.md#2026-11-29-play-隐私政策网址整改) |
| iOS TestFlight 内部测试 | 2026-11-12 回读 **1.1.2 (68)** 在内部组可用 | [内部测试记录](version-ledger.md#2026-11-12-首次-ai-数据共享同意-68-候选) |
| iOS App Store 审核 | 12 月 1 日 Mac 回报 **1.2.2 (80)** 于 10:22 提交并等待审核，过审后由开哥手动发布 | [版本台账](version-ledger.md#2026-12-01-r2-v40-发版) |
| iOS 开发候选 | 12 月 2 日回读 PR #38 仍为 Draft，源码 `d281695`，版本 **1.1.3 (71)**，SDK 固定 `63e2481` | [PR #38](https://github.com/mhgd3250905/HipLab/pull/38) |

主线随包目录为 r2-v40，含 300 条公共动作元数据。HipLab 开放 248 个训练动作，另带 Thomas 自测演示的展示图。展示资源可离线查看，训练视频和语音按需获取。[本次验证](verification.md#2026-12-02-android-84-alpha-倒数同步)

商店条目记录最后有据可查的状态。后续事项见[开发事项](development-roadmap.md)，旧阶段状态见[历史快照](https://github.com/mhgd3250905/HipLab/blob/ba0d0c16ae56d7b679572be3a380969f0679b2dd/docs/current-state.md)。
