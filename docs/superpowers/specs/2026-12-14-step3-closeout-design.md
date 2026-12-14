# ai4asd 第 3 步收尾设计：验收 + 清理 + 合并

- 日期：2026-12-14
- 状态：设计已批准，书面规格待审查
- 上游规格：`docs/superpowers/specs/2026-12-13-ai4asd-daily-coach-step3-design.md`
- 前置状态：第 3 步代码与评审修复已全部推送到 `origin/dev`（`718f9a5`）；最近一次全量验证记录为 `flutter test` 294 例全绿、`flutter analyze` 无问题、debug APK 构建成功。

## 1. 背景

第 3 步「看见进步」已完成并推送，但仍有收尾工作：

1. 真机人工验收尚未执行（第 3 步规格 §11 的 6 项 + 评审修复涉及的分享、同日导出、跨午夜刷新等）；
2. 代码评审与历史遗留中有 8 项已知小问题，均不影响当前使用，但应在交付前清理；
3. `dev` 已同步到 `origin/dev`，`main` 仍停留在 PR #1 的合并提交，尚未集成第 3 步。

本设计只覆盖收尾，不引入新功能。

## 2. 目标与成功标准

**目标**：完成 8 项已知小遗留清理，使 `dev` 达到可合并、可交付状态；通过 PR 合入 `main` 后，按清单做真机验收。

**成功标准**

1. 8 项遗留全部处理，行为变化处有测试覆盖；
2. `flutter analyze` 无问题；
3. `flutter test` 全绿（执行前先复核基线，最近记录为 294 例；新增用例后总数增加）；
4. `flutter build apk --debug` 构建成功；
5. PR `dev → main` 已合并；
6. 真机验收清单执行完毕，无未处理阻塞项；发现的问题转为后续修复 PR。

## 3. 非目标

- 二期功能：ASR、`ReportWriter` 接大模型、拍照生成词卡、档位 1/3 词库与自动定档、家长录音；
- release 签名与上架配置（当前 release 使用 debug key，个人自用可接受）；
- 回填 step1/step3 历史计划文档的复选框（新计划在执行时逐项回填，不再新增流程债）；
- 30 天试用本身——本次只交付可试用版本；
- 任何词库、图卡、音频内容改动。

## 4. 逐项改动

### 4.1 词库 `name` 全局唯一断言

**现状**：`cardOrder` / `label` 的判序隐含依赖「词名全局唯一」，但没有测试断言；当前 67 个词名经预检无重复。

**改动**：在 `test/word_bank_assets_test.dart` 新增用例：加载真实词库，统计 `name`，断言无重复；失败时 `reason` 列出重复词名。只加测试，不改生产代码。

### 4.2 听指令 target 边界用例

**现状**：`buildInstructionSpecs(targets: ...)` 通过 `_wordsOfIds` 静默跳过未知 id 与停用词，但没有对应测试。

**改动**：在 `test/instruction_specs_test.dart` 新增两个用例：

1. `targets` 含停用词：构造 `Word(disabled: true)`，断言输出只含合法目标，停用词被跳过；
2. `targets` 只含未知 id：断言返回空列表且不抛异常。

只加测试，不改生产代码。

### 4.3 `anyF` 重命名

**现状**：`lib/core/plan/instruction_rules.dart` 中局部变量 `anyF` 的实际语义是「连续 3 天每天都有至少一个 F」（`days.every(...)`），命名与语义相反。

**改动**：重命名为 `allDaysHaveF`，同步修正必要注释；判定逻辑与返回值不变。现有 `instruction_rules` 测试覆盖回归。

### 4.4 删除 `RoundTemplateArgs.guard` 死字段

**现状**：`RoundTemplateArgs.guard` 由 `TrainingScaffold`、认一认页、听指令页透传，但所有模板从未读取；`tap_select_template.dart` 中只有一句「不要用」的注释。防抖实际由 `RoundEngine.submitAnswer` 内部持锁完成。

**改动**：

- `lib/features/training/engine/round_callbacks.dart`：删除 `guard` 字段、构造参数、`copyWith` 参数与 `AnswerGuard` import；
- `lib/features/training/widgets/training_scaffold.dart`、`lib/features/say/say_screen.dart`、`lib/features/instruction/instruction_screen.dart`：删除 `guard:` 实参、各自的 `_fallbackGuard` 静态字段与不再需要的 `AnswerGuard` import；
- `lib/features/training/engine/round_engine.dart`：删除仅供模板使用的 `guardOrNull` getter；引擎内部的 `_guard` 与 2 秒防抖行为保持不变；
- 三个构造 `RoundTemplateArgs` 的模板测试（`say_word_template_test.dart`、`sequence_tap_template_test.dart`、`tap_select_tap_test.dart`）删除 `guard:` 实参与不再使用的 import。

**不删除** `AnswerGuard` 类本身、`answer_guard_test.dart` 或引擎内防抖逻辑。

### 4.5 去重 `_FakeAudio`

**现状**：`test/instruction_screen_test.dart` 与 `test/say_screen_test.dart` 各有一份完全相同的 `_FakeAudio`（实现 `AudioService`，记录 `questions` / `correct` / `incorrect` / `praise`）。

**改动**：新增 `test/support/fake_audio.dart`，提供公共 `FakeAudio`；两个测试文件删除本地类并改为 import。字段与行为保持不变，断言无需改动。

### 4.6 删除 `AudioAssets.bgm` 死常量

**现状**：`lib/core/audio/audio_assets.dart` 的 `AudioAssets.bgm` 指向不存在的 `assets/audio/bgm.mp3`，且全仓库零引用。

**改动**：删除该常量。`AudioService.playBgm` / `AudioplayersService` 的 BGM 能力保留，不涉及接口变更；`analyze` 负责兜底检查残留引用。

### 4.7 导出入口与聚合解耦

**现状**：进步页导出按钮由 `progressProvider` 的 `data == null` 控制；聚合失败（例如词库加载异常）时按钮被禁用，但导出服务本身只依赖 `RecordStore` / `EvalStore`，原始记录仍可导出。

**改动**（`lib/features/progress/progress_screen.dart`）：

- 导出按钮始终可用，不再依赖 `ProgressData`；
- `_export` 移除基于 `data.hasRecords` / `evalHistory` 的前置判断，空内容由 `ExportService.exportAll()` 抛出的 `ExportException` 判定；
- 异常处理区分两类：
  - `on ExportException`：直接显示其 `message`（空内容时为「还没有可导出的内容」，文案与现状一致）；
  - 其他异常：保持「导出失败：$e」；
- 加载中/聚合失败时点击导出，直接读取两个 store，不影响页面错误态与重试入口。

**测试**：

- 保留「无内容时点击导出只提示不分享」，验证 `ExportException` 路径；
- 新增「聚合失败时导出仍可用」：使用一个 `load()` 抛错的 `WordBankRepository` 让 `progressProvider` 进入错误态，同时保留有记录的 `RecordStore`；断言导出按钮可点、`FileSharer` 被调用一次。

### 4.8 聚合去重复计算

**现状**：`ProgressAggregator.snapshot` 中：

- `weeklySummary` 内部计算一次 `newlyMasteredWords`，`snapshot` 又为 `newlyMasteredWords` 字段计算一次；
- `wordProgress` 为 `words` 字段计算一次，`stuckWords` 内部又计算一次。

当前数据量下无实际影响，但属于重复计算。

**改动**（`lib/core/progress/progress_aggregator.dart`）：

- `snapshot` 内各计算一次 `final newlyMastered = newlyMasteredWords(...)` 与 `final words = wordProgress(...)`；
- `weeklySummary` 增加可选参数 `List<Word>? newlyMasteredOverride`，传入时直接使用，缺省保持原计算；
- `stuckWords` 增加可选参数 `List<WordProgress>? progressOverride`，传入时直接使用，缺省保持原计算；
- `snapshot` 把两份结果分别传入，公共方法签名保持向后兼容；聚合结果与现有行为完全一致。

`masterySeries` 按天推导 30 次状态是曲线语义所需，不在本次去重范围。

## 5. 测试与验证

**执行前基线**：`flutter analyze` + `flutter test`，确认现有用例全绿。

**新增/修改测试**：

| 文件 | 变化 |
|---|---|
| `test/word_bank_assets_test.dart` | 新增词名全局唯一用例 |
| `test/instruction_specs_test.dart` | 新增停用 target、未知 target 两个用例 |
| `test/progress_screen_test.dart` | 保留空内容用例；新增聚合失败仍可导出用例；为 `_pumpProgress` 增加可注入的 `WordBankRepository` 参数 |
| `test/instruction_screen_test.dart`、`test/say_screen_test.dart` | 改用共享 `FakeAudio` |
| `test/say_word_template_test.dart`、`test/sequence_tap_template_test.dart`、`test/tap_select_tap_test.dart` | 移除 `RoundTemplateArgs.guard` 实参 |

**终验命令**：

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

三项全部通过才算完成实现阶段。

## 6. 执行顺序与提交分组

在 `dev` 上按三组提交，每组结束时 `flutter analyze` + 相关测试通过：

1. `test(cleanup): 补齐断言并复用测试假音频` —— §4.1 / §4.2 / §4.5；
2. `refactor(cleanup): 修正命名并删除模板 guard 透传与 bgm 死常量` —— §4.3 / §4.4 / §4.6；
3. `fix(progress): 导出与聚合解耦并去除重复计算` —— §4.7 / §4.8。

随后执行终验，推送 `dev`。

## 7. 合并与真机验收

**合并方式**：仓库无 CI 配置，本机无 GitHub CLI。推送 `dev` 后打开
`https://github.com/yangshare/ai4asd/compare/main...dev?expand=1`，
由用户点击 Create PR 并 Merge（merge commit，沿用 PR #1 风格）。合并前需确认终验三项通过。

**验收时机**：先合并、后验收。合并后切到 `main` 拉取最新代码，重新构建 debug APK 并安装到平板，执行附录 A 清单。发现问题回到 `dev` 修复，再走一次 PR；若属某项清理引入的回归，按提交粒度 revert。

## 8. 风险与回滚

- 三个提交互相独立，均无数据结构、存储格式或内容变更；
- §4.4 / §4.8 为纯重构，§4.7 只改变导出入口可用性；
- 任何回归可按提交单独 `git revert`，不影响其他改动；
- 验收在合并后执行，`main` 在验收期间可能短暂带着未确认问题；发现问题用后续 PR 修复，不回滚已合并的收尾 PR，除非问题由该 PR 直接引入。

## 9. 已定决策

| 决策 | 结论 |
|---|---|
| 清理范围 | 8 项全做（含进步页两项） |
| 执行方案 | 方案 A：一次收尾波次，3 组提交，一个 PR |
| 集成方式 | PR `dev → main`，保留评审记录 |
| 验收时机 | 先合并、后真机验收 |
| PR 创建 | 网页手动创建/合并（本机无 `gh`，不安装新工具） |
| release 签名 | 不在本次范围 |

## 附录 A：真机验收清单

环境：合并后的 `main` 构建的 debug APK，安装到日常使用的平板。

| # | 步骤 | 预期结果 |
|---|---|---|
| 1 | 有记录且有评估历史时点击进步页导出 | 系统分享面板出现；导出的 JSON 可解析，`records` / `evaluations` 数量与实际一致 |
| 2 | 同一天连续导出两次 | 第二次文件名带 `-1` 后缀；两份文件内容都完整 |
| 3 | 构造无可用分享应用的环境（若无法构造，记录「由单测覆盖」） | 显示分享失败提示，不把 `unavailable` 当成功 |
| 4 | 用至少 7 天记录核对进步页 | 本周三个数字、主动说出率曲线、累计掌握曲线、词表状态与「卡住」徽标均正确 |
| 5 | 保存第一次评估后，再完成一次评估 | 首次/本次双系列雷达、两个日期、建议档位正确；模拟 28 天后出现「该复评了」 |
| 6 | 触发复评到期与饱和提示，分别关闭 | 按条件出现；关闭后当天不再出现；不影响任务卡点击 |
| 7 | 构造连续 3 天使用同一强化物 / 连续 3 天跳过提要求 | 两种饱和提示分别出现，优先级为跳过 > 使用 |
| 8 | 设备时间跨过 0 点后回到今日页 | 提示按新一天刷新，日期口径正确 |
| 9 | 引导期在勾选页选「已会」，再在词库管理标记另一个「已会」，完成引导 | 两个词都保持已掌握（并集） |
| 10 | 完成今日三件事各一次 | 打勾与结算页正常；进步页入口与评估入口正常 |

验收结论记录在实现计划对应任务的完成说明中；未通过项列出复现步骤并转入后续修复 PR。

## 附录 B：当前基线

- 分支：`dev` 与 `origin/dev` 同步于 `718f9a5`；`main` 为 `0ebdf19`（PR #1 合并提交）；
- 第 3 步交付与评审修复：`a6e4954..718f9a5`（评审修复为 `e132a54..718f9a5`，共 3 个提交）；
- 最近验证记录：`flutter analyze` 无问题、`flutter test` 294 例全绿、debug APK 构建成功；
- 仓库无 CI 配置；本机无 GitHub CLI；Windows + PowerShell 环境。
