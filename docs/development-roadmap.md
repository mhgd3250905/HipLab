# 开发事项

## 已收束

- Android **1.2.0+77 / 2077** 于 2026-11-18 获用户真机验收。导航与页面转场、会员离线报价、训练反馈和展示素材持久化随 PR #40 合入 main。后续开发从当前主线开始。[PR #40](https://github.com/mhgd3250905/HipLab/pull/40) · [验证台账](verification.md#2026-11-18-android-2077-展示素材候选)
- Android +76 的包体和软件证据、+71 的真机基线与模拟器对照保存在对应日期记录。[+76 验证](verification.md#2026-11-18-android-sdk-100-候选) · [+71 验证](verification.md#2026-11-16-android-sdk-基准-71)

## 继续跟踪

- HipLab 隐私政策网址整改的 Play 提交 #6 已回读为已发布。Android 应用内网址已随拍首报数发布源更新。[提交记录](version-ledger.md#2026-11-29-play-隐私政策网址整改)

- Android **1.2.2+80 / 2080** 的拍首报数已通过核心真机快测。等用户通知后，将 `feat/rep-start-count` 的四个 SDK 包升锁到修正准备倒数的新提交并重打 APK。耳机听感由用户自行验收。[验证台账](verification.md#2026-12-01-android-2080-拍首报数候选)

- Android **1.2.1+79 / 2079** 的 REDMI 核心验收通过。SDK 正式标签 `ugk_trainer-v1.0.3` 已随 PR #43 合入 main，后续 r2-v40 版本沿用该 SDK。[验证台账](verification.md#2026-11-24-android-2079-sdk-103-dev-候选)

- Android **1.2.1+78 / 2078** 的 SDK 1.0.2 升级候选已完成软件和真机检查，等待 Draft PR 审阅与用户验收。[验证台账](verification.md#2026-11-22-android-2078-sdk-升级候选)

- Android Play Alpha **1.2.2 (81)** 已送审，跟踪提交 #8 的审核结果。现有 Alpha 测试者已可使用 80。[Play 提交 #8](https://play.google.com/console/u/0/developers/4872134440776463225/app/4976120800604322549/publishing/submission-activity/8/details) · [版本台账](version-ledger.md#2026-12-01-android-81-alpha-拍首报数)
- iOS App Store **1.2.2 (80)** 与 HipLab Premium 订阅组等待审核，过审后由开哥手动发布。Apple 警告 **90725** 所列 2027 年 4 月起的新版 SDK 要求待后续构建处理（Mac 回报）。[版本台账](version-ledger.md#2026-12-01-r2-v40-发版)
- iOS 透明示范视频候选截至 2026-11-19 仍在 Draft PR #38。Build 70 的原机结果和 Build 71 的软件验证按各自构建记录。[iOS 候选](https://github.com/mhgd3250905/HipLab/pull/38)
- 购买、恢复购买和会员 AI 的端到端验收按平台追踪。iOS AI 首次拒绝、同意、撤回和重新同意以对应真机结果为准。[Android 会员接入](android-membership-2026-11-11.md) · [AI 同意验证](verification.md#2026-11-12-首次-ai-数据共享同意-68-候选)

逐阶段事项、旧验收边界和此前发现保留在[开发事项历史](https://github.com/mhgd3250905/HipLab/blob/ba0d0c16ae56d7b679572be3a380969f0679b2dd/docs/development-roadmap.md)和[验证台账](verification.md)。
