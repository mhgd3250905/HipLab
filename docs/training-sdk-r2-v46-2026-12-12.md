# 2026-12-12 HipLab 训练 SDK 升级

## 源码与目录

HipLab 从 `main@1103b3e` 升级，原 SDK 为 `3a4318a9ed6a03e98374a3b39554646814989e48`，四个 SDK 包及三个 override 固定至 `6c668594ad82ff585eff705628cdc956dbf290ba`。`pubspec.lock` 的四个 `ref` 和 `resolved-ref` 一致，第三方依赖、应用版本号和平台标识沿用原值。[SDK 动作目录 #43](https://github.com/mhgd3250905/ugk-3d-pose-sdk/pull/43) · [SDK 数据正确性 #44](https://github.com/mhgd3250905/ugk-3d-pose-sdk/pull/44) · [SDK 单练节拍 #45](https://github.com/mhgd3250905/ugk-3d-pose-sdk/pull/45) · [SDK 系统控制 #46](https://github.com/mhgd3250905/ugk-3d-pose-sdk/pull/46)

随包 r2-v46 含 588 条动作和 587 个可训练定义。HipLab 继续展示 288 个动作，Coach 候选 248 个，Thomas 测评保留展示。289 张封面、289 张缩略图、249 张原有站姿图均验证字节与来源。站姿图继续使用原始渲染索引。锁文件登记新目录和语义目录的 SHA-256。288 个开放动作的中英文名称均可从 App 或 SDK 随包语音读取，长语音和视频仍按需下载。[素材锁](../pose-hub.lock.json)

## 训练行为与兼容

- 单练在 HipLab 的准备流程中使用 SDK 的节拍与目录换边指导。全部 288 个开放动作对照 SDK 单练入口，核对默认剂量、组和侧别、计数、阶段时间及总时长。准备的基础值为 15 秒。较长的语音可增加准备时间，实际总时长会比无语音估算长。自定义组保留用户的剂量、换边语义和动作过渡。疼痛替换保留原计划剂量。
- 疼痛降量按完整节拍缩短工作段。连续计次段重新计算累计序号、组总次数和末次提示，保留引导组结束标记。Android 与 iOS 的 Dart 平台通道测试检查动作名、封面、进度与媒体按键，并确认疼痛弹窗期间播放切换和前后跳转无效。
- 复现过旧版通过 stable 下载动作后，已保存训练组在新包内置目录下丢失该条目的问题。升级识别旧版已保存的动作引用，保留剂量和训练组，历史记录格式保持不变，动作库和 Coach 沿用各自原有范围。验证旧目录缓存、新缓存损坏、无网启动、更新失败回退、重试和下载后的激活。
- 训练开启语音或提示音时，SDK 使用 Android 媒体通知和 iOS Now Playing。HipLab 原有 Android 前台媒体服务及 iOS 后台音频配置满足接入。iOS 引导训练可能暂停其他应用的音频。[Android 媒体会话通知](https://developer.android.com/develop/ui/compose/notifications/notification-permission#media-sessions) · [Apple 后台音频](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/MediaPlaybackGuide/Contents/Resources/en.lproj/ConfiguringAudioSettings/ConfiguringAudioSettings.html)

## 复现与独立审查

| 检查项 | 升级中复现的现象 | 修正及复验 |
| --- | --- | --- |
| [单动作入口](../test/hip/hip_single_practice_parity_test.dart) | 宿主缺少目录的换边顺序和换边时间 | 按单练动作 ID 传入指导，替换后不套用原动作的指导。逐个比较 288 个动作的计划和阶段。独立审查提出增加带语音的播放器验证后，补测英文长引导、准备延长和 10 秒换边 |
| [疼痛降量](../test/hip/hip_beat_start_safety_test.dart) | 连续两段缩短后计数偏移为 0、0 | 按完整节拍缩短后交给 SDK 重算。示例偏移为 0、2，同组总计 3 次。双侧、多组及末次提示均有断言 |
| [旧训练组](../test/hip/hip_saved_scope_upgrade_test.dart) | 已经保存的在线动作在读档时被移除 | 只恢复旧版可在线加入且仍可训练的普通组动作。验证 7 次 × 2 组、20 秒间隔、热更新和再次保存。明确禁练、未知、历史排除与测评动作不开放 |
| [编辑中禁练](../lib/hip/ui/library/group_editor_page.dart) | 审查提出在剂量面板打开时更新目录的风险。测试将 h-boat-pose 设为不可训练后调整秒数，复现空值异常 | 编辑面板保留打开时的侧别，确认前重新检查可用性。失效行支持左滑移除，其他可用动作仍能训练 |
| [隐藏与禁练](../test/hip/hip_saved_scope_upgrade_test.dart) | 复审指出仅标记 retired 的动作仍允许已保存计划使用。回归测试复现错误移除 | 依靠 availableForApp 和 availableForTraining 判定旧组兼容性。仅隐藏的动作保留原组次数与组数，不出现在新建组选择器中 |
| [系统控制](../test/hip/hip_system_training_controls_test.dart) | 需要确认系统按键不会绕过 App 的不适处理 | 复用 SDK 的播放会话和弹窗保护。通过 Android、iOS 两个平台通道注入恢复、切换播放、上一项和下一项，检查保持暂停、当前动作不变，选择处理方式后记录疼痛事件，退出时结束会话 |
| [历史 Coach 夹具](../tools/tests/test_coach_dose_projection.py) | 主线可复现两项工具测试失败，三个双侧动作仍使用两侧总次数 | 用既有同步工具对齐 n-chair-wiper、n-squat-shift、n-windshield 的每侧次数为 3、4、4。运行时 Coach 仍用公共目录 |

SDK 上游统计的 334 处时长和 53 处节拍修复覆盖公共目录。本轮对照范围为 HipLab 开放的 288 个动作。应用自编课程及本地训练组继续遵循自身的剂量与紧侧加组规则。音频测试覆盖脚本、资源读取与播放器事件，语音听感需要真机确认。

## 验证与真机待验

复验使用 Flutter 3.44.7、Dart 3.12.2 和 pub.dev 的锁定依赖。静态分析无问题。Flutter 全量首轮与修正后专项复验合计 733 项通过、69 项条件跳过。Python 25 项全部通过，独立只读终审通过。分轮结果见[验证台账](verification.md#2026-12-12-训练-sdk-与-r2-v46)。

```sh
flutter pub get --offline --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded
python tools/pose_hub_sync.py --lock pose-hub.lock.json --app-pack --check
python tools/media/build_home_poster_bounds.py --check
python tools/media/build_library_poster_bounds.py --check
python -m unittest discover -s tools/tests
```

另从 `1103b3e` 提取原版目录和语义文件，在 SDK 内存缓存中写入有效 r2-v44。离线加载选择随包 r2-v46，旧缓存仍可通过校验。用旧版开放规则计算的 248 个增量动作与升级兼容集合逐个相同。用户存储格式与 stable 渠道保持原值，未改远程资源、SDK 仓库或商店版本。

### 设备验收清单

- Android 真机检查通知栏动作名、封面和进度，验证暂停、继续、前后跳转、耳机按键、音频中断和退出后的通知清理。
- iOS 真机检查锁屏与控制中心、后台语音和音乐恢复，验证耳机按键和通话中断时的行为。
- 两端以旧版数据覆盖升级后实测自定义组、历史、疼痛处理中锁屏控制、快慢节拍与英语语音。软件测试覆盖宿主及平台代理，原生系统界面和耳机实物留待设备验收。
