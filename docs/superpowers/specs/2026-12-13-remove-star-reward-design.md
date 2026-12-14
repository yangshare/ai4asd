# 移除星星奖励浮层（今日计划轻反馈）

日期：2026-12-13
状态：待实现（覆盖 2026-12-12-ai4asd-daily-coach-design.md §5.4 的「每 5~6 回合奖励动画」）

## 意图与原因

家长实测反馈：今日计划答对后每第 6 回合弹出的 ⭐⭐⭐「真棒！」白卡，会突然盖住题图、打断节奏，对自闭症儿童是困扰；答对时语音表扬（正确音 + 随机表扬语）已经足够。因此移除该视觉奖励。

答题对错的瞬时图标（绿色 ✓ / 红色 ✗）是直接的因果反馈、不是额外庆祝，用户明确选择保留。

## 目标

- 今日计划内的屏幕任务（认一认 / 听指令，`lightFeedback` 模式）答对后：只播声音（正确音 + 随机表扬语音 + 掌声位），反馈窗结束直接进入下一题，**全程无任何弹层或奖励动画**。
- 自由练习（`/library`）行为不变：答对后仍弹「继续学习 / 更换内容」鼓励页。

## 非目标

- 不动 `_VerdictFlash`（✓/✗ 瞬时反馈）。
- 不动会话结束页（奖杯 +「小朋友，非常棒！」）与结束流程。
- 不新增家长设置开关（直接删除；日后若有「个别孩子喜欢星星」的需求再加）。
- 不用别的庆祝动画替代（用户口径是"有语音表扬就够了"）。

## 约束

- 「轻反馈模式 vs 自由练习」的区分必须保留：`RoundEngine.start(lightFeedback:)` 参数与私有 `_lightFeedback` 仍决定「答对后自动下一题」还是「弹鼓励页」。
- 代码/注释里引用「规格 §5.4 星星奖励」的表述一并清理，以本设计为准。

## 方案

考虑过三条路：

| 方案 | 内容 | 结论 |
|---|---|---|
| **A（选定）** | 直接删除奖励回合分支与浮层组件，轻反馈路径统一为「声音 → 900ms → 下一题」 | 干净彻底，符合"没必要"的判断 |
| B | 保留每 6 回合一次的奖励，但改成极轻动画（如卡片轻微缩放） | 否：视觉庆祝本身被判定为多余，等于没删 |
| C | 家长设置开关控制奖励动画（默认关） | 否：多一个开关不如直接删，当前无此需求证据 |

选 A 的代价：日后想恢复"每 6 回合一次庆祝"需要重新写代码（可接受）。

## 改动点（builder 参考）

1. `lib/features/training/engine/round_engine.dart`
   - 删除 `lightRewardEvery`、`_isRewardRound`、`_lightTimer`、`lightFeedbackWindow`。
   - `submitAnswer` 答对分支：去掉奖励回合特例，`_lightFeedback == true` 时一律 `answerLocked=false` + `_advanceFromActive()`。
   - skipped 分支、`continueToNext`、`_cleanup` 去掉 `_lightTimer` 的取消/置空。
2. `lib/features/training/engine/round_engine_state.dart`：删除 `lightFeedback` 字段与 `copyWith` 参数（删除后无其它读取方）。
3. `lib/features/training/widgets/light_feedback_overlay.dart`：删除整个文件。
4. `lib/features/training/widgets/training_scaffold.dart`：hintRound 分支去掉 `lightFeedback` 判断，只保留 `HintRoundOverlay`；删 import。
5. `lib/features/say/say_screen.dart`：Stack 内去掉 `LightFeedbackOverlay` 分支与 import。
6. `test/round_engine_test.dart`：把「lightFeedback=true：普通回合立即下一题，第 6 回合奖励动画后自动继续」改为「轻反馈全程自动推进，含末回合；不进 hintRound」。
7. 旧设计文档 §5.4 的相关表述由本设计覆盖（本文件状态行已注明）。

## 验收标准

- 认一认 / 听指令：答对后只有声音，900ms 后进入下一题；末回合直接进结算，期间不出现任何 `hintRound`。
- 自由练习：答对后仍弹「继续学习 / 更换内容」页。
- `flutter analyze` 与 `flutter test` 全绿。

## 留给 builder 的

- 测试粒度与新的用例命名（按现有 round_engine_test 风格）。
- 是否顺带清理注释里其他 §5.4 引用（允许，只要不改变行为）。
</content>
</Write>
