# 开发事项

## 2026-12-12 训练 SDK 真机验收

用已有训练组和历史数据核验覆盖升级。两端分别检查后台进度、声音中断、耳机操作、疼痛弹窗期间的锁定与退出清理。工程证据与验收清单见[升级报告](training-sdk-r2-v46-2026-12-12.md)。

## 2026-12-07 正式版 90

计时动作剂量编辑、SDK `3a4318a9` 与内置 r2-v44 已合入 main。Play 正式版 90 已送审，等待审核。语音测试包 2090 的真机覆盖安装和听验待完成。[版本台账](version-ledger.md#2026-12-07-android-90-正式版送审) · [验证台账](verification.md#2026-12-07-android-90-正式版与-2090-测试包)

## 已收束

- 拍首报数与 Android 隐私政策链接已合入 **1.2.2+81**。用户已确认自用包 **2080** 真机验收，Play 隐私政策提交 #6 已发布。[发布台账](version-ledger.md#2026-12-01-android-81-alpha-拍首报数) · [隐私政策记录](version-ledger.md#2026-11-29-play-隐私政策网址整改)
- 2077、2078、2079 对应的 PR #40、#41、#43 均已合入。过往版本的构建与验收按各阶段保留。[历史验证](verification.md#2026-11-24-android-2079-sdk-103-dev-候选)

## 继续跟踪

- Android dev 包 **2088** 已同签覆盖 2087。待听验正常准备、快进后的首拍数字、末次提示与末位数字的间隔。[验证台账](verification.md#2026-12-03-android-2088-拍首报数候选)

- Android dev 包 **2087** 已同签覆盖 2085。待在手机上听验倒数、首拍启动词、快节奏和末拍提示。[验证台账](verification.md#2026-12-03-android-2087-拍首报数候选)

- Android dev 包 **2086** 已接入共享 SDK 更新，待真机验证下载完成后立即搜索、断网重试和冷启动复用缓存。[验证台账](verification.md#2026-12-03-android-2086-动作库-sdk-候选)

- Android **1.2.2 (84)** 已接入准备及换边倒数同步修正。出包时 ADB 无已连接真机，计数动作的画面与口播同步待真机验收。[验证台账](verification.md#2026-12-02-android-84-alpha-倒数同步)
- Android Play Alpha **1.2.2 (84)** 的提交 #9 回读为审核中。原 Alpha 测试者当前可用 #8 的 81。[Play 提交 #9](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/publishing/submission-activity/9/details) · [版本台账](version-ledger.md#2026-12-02-android-84-alpha-倒数同步)
- 12 月 1 日 Mac 回报 iOS App Store **1.2.2 (80)** 与 HipLab Premium 订阅组等待审核，过审后由开哥手动发布。Apple 警告 **90725** 所列 2027 年 4 月起的新版 SDK 要求待后续构建处理（Mac 回报）。[版本台账](version-ledger.md#2026-12-01-r2-v40-发版)
- iOS 透明示范视频候选于 12 月 2 日回读仍在 Draft PR #38。Build 70 的原机结果和 Build 71 的软件验证按各自构建记录。[iOS 候选](https://github.com/mhgd3250905/HipLab/pull/38)
- 购买、恢复购买和会员 AI 的端到端验收按平台追踪。iOS AI 首次拒绝、同意、撤回和重新同意以对应真机结果为准。[Android 会员接入](android-membership-2026-11-11.md) · [AI 同意验证](verification.md#2026-11-12-首次-ai-数据共享同意-68-候选)

逐阶段事项、旧验收边界和此前发现保留在[开发事项历史](https://github.com/mhgd3250905/HipLab/blob/ba0d0c16ae56d7b679572be3a380969f0679b2dd/docs/development-roadmap.md)和[验证台账](verification.md)。
