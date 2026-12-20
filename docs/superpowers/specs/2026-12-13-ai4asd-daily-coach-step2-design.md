# ai4asd 每日训练助手 · 第 2 步设计（补齐三件事）

- 日期：2026-12-13
- 状态：设计已评审通过，待写实现计划
- 上游规格：`2026-12-12-ai4asd-daily-coach-design.md`（本文件只覆盖其 §14 第 2 步）
- 音频接口参考：`docs/TTS语音接口说明.md`（edge-tts）

---

## 1. 一句话

把第 1 步的最小闭环补齐：**听指令成为第三件事**、**词库从 8 词扩到 67 词**、**音频从全静默换成预生成的神经语音**，并修复一个阻塞听指令的既有防抖 bug。

## 2. 背景与现状

**第 1 步已完成（2026-12-13 核实）**：今日计划 + 认一认 + 要哪个 + 记录落盘 + 打卡闭环可用；115 个测试全绿、`flutter analyze` 无问题、debug APK 构建成功。

**第 2 步前的差距**：

- 听指令只有 `TaskType.instruction` 枚举占位，排课不产出、没有页面；
- 词库只有食物、水果 2 类 8 词；
- `assets/audio/` 目录不存在，`main.dart` 用 `SilentAudioService` 静默降级；`audioplayers` 依赖与 `AudioplayersService` 已就绪但未启用。

**本轮澄清的四个决策**：

| # | 决策 | 取舍 |
|---|---|---|
| 1 | 音频用 **edge-tts 预生成音频包**（音色 `zh-CN-XiaoxiaoNeural`），产物入库 | 运行时零插件、零权限、零网络；生成时需要联网（一次性）。家长录音留二期 |
| 2 | 听指令 = **屏幕一步 + 连续 3 天全对自动升两步** | 不做线下实物模式（留后续） |
| 3 | 词表 = 本文件 §4.1 的 **67 词候选**，用户审后可增删 | 图卡 ARASAAC 批量抓 + 逐张人工核对 |
| 4 | 实现路线 = **页面层叠加**（引擎状态机不改） | 与规格 §11.1 的分层一致；不重构已测代码 |

## 3. 发现并要修的既有 bug：双重防抖

**现象**：`tapSelect` / `listenTap` 模板在提交前调用 `args.guard.tryAcquire()`，而引擎 `submitAnswer` 内部对**同一个** `AnswerGuard` 再次 `tryAcquire()`——2 秒窗口内第二次必被拒。

**探针实测**（一次性测试，已删除）：点卡片后引擎 `lastVerdict` 保持 `null`、弹出「不要点太快哦，请稍等2秒！」——**自由练习的这两类题型点了没反应**。现有测试都直接调 `engine.submitAnswer`，没有走「真点卡片」的路径，所以没兜住。

**修复**：删除两个模板内的 `guard.tryAcquire()` 预取，防抖唯一由引擎负责（toast 文案不变）。补一条 widget 回归测试：真点卡片 → 引擎推进（修复前必须失败）。听指令一步复用 `tapSelect`，必须先修。

**同类隐患（顺手修）**：认一认的 `_RecordingEngine` 是「先落盘、再提交」。在正确反馈的 900ms 锁定窗口内（300ms 去抖之后）连点第二次，会多落一条记录并让游标错位，而引擎会因 `answerLocked` 拒绝该次提交。修复：提交前先读引擎状态，`phase != roundActive || answerLocked` 时不落盘；补一条「0.5 秒内连点只落一条」的回归测试。

## 4. 词库与内容

### 4.1 词表（8 类 67 词）

| 类别（id） | 词（wordId） |
|---|---|
| 食物 `food`（10） | 饼干 `food_binggan`、酸奶 `food_suannai`、面条 `food_miantiao`、米饭 `food_mifan`、鸡蛋 `food_jidan`、面包 `food_mianbao`、包子 `food_baozi`、粥 `food_zhou`、糖果 `food_tangguo`、香肠 `food_xiangchang` |
| 水果 `fruit`（8） | 苹果 `fruit_pingguo`、香蕉 `fruit_xiangjiao`、橘子 `fruit_juzi`、葡萄 `fruit_putao`、西瓜 `fruit_xigua`、草莓 `fruit_caomei`、梨 `fruit_li`、桃 `fruit_tao` |
| 日常用品 `daily`（9） | 杯子 `daily_beizi`、勺子 `daily_shaozi`、碗 `daily_wan`、毛巾 `daily_maojin`、牙刷 `daily_yashua`、梳子 `daily_shuzi`、香皂 `daily_xiangzao`、纸巾 `daily_zhijin`、球 `daily_qiu` |
| 动物 `animal`（8） | 猫 `animal_mao`、狗 `animal_gou`、鱼 `animal_yu`、鸟 `animal_niao`、兔子 `animal_tuzi`、猪 `animal_zhu`、牛 `animal_niu`、鸭子 `animal_yazi` |
| 身体部位 `body`（8） | 手 `body_shou`、脚 `body_jiao`、眼睛 `body_yanjing`、耳朵 `body_erduo`、鼻子 `body_bizi`、嘴巴 `body_zuiba`、头发 `body_toufa`、肚子 `body_duzi` |
| 衣物 `cloth`（8） | 衣服 `cloth_yifu`、裤子 `cloth_kuzi`、鞋 `cloth_xie`、袜子 `cloth_wazi`、帽子 `cloth_maozi`、外套 `cloth_waitao`、手套 `cloth_shoutao`、围巾 `cloth_weijin` |
| 交通工具 `vehicle`（8） | 汽车 `vehicle_qiche`、公交车 `vehicle_gongjiao`、自行车 `vehicle_zixingche`、火车 `vehicle_huoche`、飞机 `vehicle_feiji`、船 `vehicle_chuan`、摩托车 `vehicle_motuoche`、消防车 `vehicle_xiaofangche` |
| 动作词 `action`（8） | 吃 `action_chi`、喝 `action_he`、走 `action_zou`、跑 `action_pao`、坐 `action_zuo`、睡 `action_shui`、洗手 `action_xishou`、抱 `action_bao` |

说明：

- 保留现有 8 词及其别名；新词 `aliases` 为空数组（别名只服务二期 ASR，不阻塞本期）。
- **球**归入日常用品，因为听指令例句（「把球给妈妈」）需要一个孩子家里真有的抓取对象。
- 用户审表时可替换任意词；替换后重跑 §4.3 图卡工具与 §5.1 音频工具即可。

### 4.2 文件结构

- `assets/content/words/index.json` 的 `categoryIds` 扩为 8 个：`food, fruit, daily, animal, body, cloth, vehicle, action`。
- 每类一个文件，结构与现有 `food.json` 一致：`categoryId / name / words[]`，词字段不变（`wordId / name / aliases / image / audio / tier`，`tier` 全部为 2）。
- `image` 指向 `assets/content/cards/<wordId>.png`，`audio` 指向 `assets/audio/words/<wordId>.mp3`。

### 4.3 图卡

- 扩展 `tools/fetch_word_cards.dart`：从 `assets/content/words/` 的索引与类别文件读取全部词，按词名调 ARASAAC 中文检索抓图，保存为 `assets/content/cards/<wordId>.png`；支持 `--only <wordId>`、默认跳过已存在文件。
- 为检索歧义词维护 `terms` 覆盖表（如「桃」→「桃子」、「粥」→「粥 稀饭」、「球」→「球 皮球」），抓图后逐张人工核对，图文不符就换检索词或换词。
- 无对应图的词直接替换（验收要求每个词都有图卡），不保留占位图。
- 新增 `assets/content/cards/person_mom.png`（ARASAAC「妈妈」），供两步指令的收件人卡使用。
- 许可仍为 CC BY-NC-SA，`ATTRIBUTION.md` 已覆盖，无需改动。

### 4.4 用户词库状态（停用 / 已会）

词库扩到 67 词后，必有孩子生活里不存在的东西（比如没养狗），没有停用入口会把它们强行排进每日计划。规格 §12 承诺过「家长可在设置里临时停用某个词」，第 1 步词库太小没做 UI，本期补上。

- 新增 prefs 键：`words.disabled`（StringList，停用词 id）；`words.seedMastered`（已有，首次勾选的已会词）。
- 纯函数 `applyDisabled(WordBank, Set<String>)`：返回把对应词的 `disabled` 置 true 的新词库；`TodayController` 加载词库后应用，排课、认一认、勾选页统一看到同一状态。
- 设置页新增「词库管理」入口（`/settings/words`）：按类别列出全部词，每词两个开关——「停用」（不进排课）与「已会」（加入/移出已会初值）。
- **生效时机**：词库管理的改动在**下次生成计划时生效**（即次日）；当天已生成的计划不变，页面明确提示。不提供当天重排（避免误删当天记录）。若要在当天生效，需等到次日或开发期手工清理。

### 4.5 首次勾选页

- 现有平铺 8 个 chips 改为**按类别分组**：每个类别一个标题行 + 「这类都会」/「清空本类」快捷操作 + 该类 chips。
- 只影响 UI 组织方式；提交逻辑不变（仍写入 `words.seedMastered` 并生成首日计划）。

## 5. 音频

### 5.1 生成工具 `tools/gen_tts_audio.py`

- 依赖：Python 3 + `edge-tts==7.3.1`；音色 `zh-CN-XiaoxiaoNeural`（晓晓）；生成时需联网，产物入库，App 端全离线。
- 输入：读取 `assets/content/words/` 索引与全部类别文件；输出：

| 资源 | 路径 | 文本 | 语速 |
|---|---|---|---|
| 词音 | `assets/audio/words/<wordId>.mp3` | `<词名>` | `-10%` |
| 问句 | `assets/audio/questions/what_is_this.mp3` | 这是什么？ | `-10%` |
| 一步指令 | `assets/audio/instructions/<wordId>_1.mp3` | 把`<词名>`给妈妈 | `-10%` |
| 两步指令 | `assets/audio/instructions/<wordId>_2.mp3` | 先拿`<词名>`，再给妈妈 | `-10%` |
| 表扬语 ×5 | `assets/audio/praise_1.mp3` … `praise_5.mp3` | 真棒！/ 太厉害了！/ 好棒呀！/ 真聪明！/ 说得真好！ | `+0%` |

> 2026-12-20 更正：表扬语按题型分池。`praise_1`–`praise_4` 为通用池 `AudioAssets.praise`（非开口题型：点选 / 拖拽 / 放一放 / 逻辑题等）；`praise_5`「说得真好！」只在开口题 `sayWord` 的表扬池 `AudioAssets.praiseSpeak` 中，避免「放一放」等无需开口的题目听到「说得真好」。

- 默认只生成缺失文件（幂等）；`--force` 全量重生成；单个文件失败不中断，结束时列出失败清单并以非零码退出，重跑补齐。
- 文本口径：词音只读词名，不读别名；句子标点保留（自然停顿）。

### 5.2 音效 `tools/gen_sfx.py`

用 Python 标准库 `wave` 合成 WAV（44.1kHz、16bit、单声道），不引入第三方素材，规避授权问题：

| 文件 | 内容 |
|---|---|
| `assets/audio/correct.wav` | 上扬双音（660Hz → 880Hz，各约 120ms，带衰减） |
| `assets/audio/incorrect.wav` | 柔和低音（220Hz，约 200ms，带衰减；不刺耳、不惩罚） |
| `assets/audio/click.wav` | 轻点（1200Hz，约 40ms） |

掌声（`zhangsheng`）不做，`AudioAssets.applause` 保持为空/静默。

### 5.3 运行时切换

- `pubspec.yaml` 的 assets 增加 `assets/audio/`。
- `main.dart` 把 `SilentAudioService()` 换成 `AudioplayersService()`（依赖与实现已就绪）。
- `AudioAssets` 补常量与 helper：`questionWhatIsThis`、`word(String wordId)`、`instruction(String wordId, int steps)`；`praise` 列表改指向实际生成的 5 个文件。
- 资源缺失时 `AudioplayersService` 已静默降级，行为不变。

### 5.4 体积估算

67 词音 + 67×2 条指令音 + 问句 + 5 条表扬 + 3 个音效，MP3/WAV 合计约 2~3MB，入库。

## 6. 听指令

### 6.1 出题

- **词池**：`已掌握 + 学习中` 的词；未学词不进听指令。
- **每日 5 条**。选择顺序：优先「不在今日认一认列表里」的已掌握词 → 不足用学习中补 → 再不足允许与认一认重叠。
- **每题 3 张卡**：1 张正确 + 2 张干扰；干扰项从词池选、优先不同类别、全部带图卡。
- 干扰项与卡片顺序按「日期 + 目标词 id」确定性生成（同一天重进页面不变化），实现为纯函数 `buildInstructionSpecs(...)`，可独立单测。

### 6.2 一步形态

复用 `tapSelect` 模板，回合字段：

- `templateKey: 'tapSelect'`、`contentKey: 'instruction'`
- `questionString`: 把`<词名>`给妈妈（给家长看的文本）
- `questionAudio`: `assets/audio/instructions/<wordId>_1.mp3`（进回合自动播）
- `questionCards`: 正确卡 `isCorrect: true` + 2 张干扰
- `extra.wordId`: 目标词

交互沿用引擎既有行为：点错 700ms 后可重试；错满 2 次或 8 秒无应答自动高亮正确卡；点对进入轻反馈（900ms 自动下一题）。

### 6.3 两步形态（升级后）

新增模板 `sequenceTap`（`lib/features/training/templates/sequence_tap/`）：

- 显示：3 张物品卡 + 1 张固定「妈妈」卡（`person_mom.png`，label `妈妈`）。
- 交互：先点物品卡（显示「拿起来了」选中边框）→ 再点妈妈卡 → 提交 `SequenceAnswer([物品名, '妈妈'])`；预期序列放在 `round.extra['answerSequence']`。
- 顺序错或点错任意卡 → 引擎判错，模板清空本地选择、700ms 后重来；错满 2 次或 8 秒无应答 → 引擎高亮正确物品卡（既有 autoHint 机制），模板同步高亮物品卡。
- 点对 → 进入轻反馈。
- 回合其余字段同一步（`questionString`：先拿`<词名>`，再给妈妈；`questionAudio`：`<wordId>_2.mp3`）。

### 6.4 P/E/F 推导（页面层）

判定不靠引擎新逻辑，页面用纯函数 `judgeRound` 预算 + 引擎状态推导：

- **P**：本轮**无点错且从未出现提示**时点对；
- **E**：出现过点错或提示（8 秒超时高亮 / 家长点「给提示」）后点对；
- **F**：家长点「没说」→ 提交 `PromptAnswer(F)` 跳过该条并记录（`skipped: true`）。

**落盘时机（重要）**：先提交给引擎，**被接受后**才落盘——提交后 `answerLocked == true`，或回合已推进/会话结束，才算接受；被防抖或锁定拒绝的提交不产生记录。P/E 判定取**提交前**的 `wrongAttemptsInRound` 与 `hintVisible`。

记录字段：`taskType: 'instruction'`、`targetId: wordId`、`attempts: 点错次数 + 1`、`durationMs: 本回合耗时`。**不影响掌握判定**（`MasteryEvaluator` 只统计 `say`，已有测试保证）。

### 6.5 升级 / 回退

纯函数 `nextInstructionSteps({required int current, required List<PracticeEvent> recent, required String day})`：

- **升级**：`current == 1`，且从昨天往前**连续 3 个自然日**每天都有听指令记录、且每天全部为 P → 返回 2；
- **回退**：`current == 2`，且从昨天往前连续 3 个自然日每天都有听指令记录、且每天至少出现 1 个 F → 返回 1；
- 其余情况返回 `current`（无记录、断档均不触发变化）。

持久化：prefs `settings.instructionSteps`（默认 1）。只在**生成新计划**时计算并写入；当天计划携带 `steps` 不变，次日生效。

### 6.6 页面与续做

- 路由 `/today/instruction`；页面结构参照认一认（进度条 + 题干区 + 模板区 + 家长条 + 完成页）。
- 家长条三个按钮：「给提示」（`requestHint()` + 重播指令音）、「没说」（记 F 并跳过）、「今天跳过」（整任务跳过，见 §7）。
- 游标 `today.instructionCursor` 每条判定后落盘；中途退出再进从下一条续做（同认一认模式）。
- 生命周期：`dispose` 时停引擎（防计时器在后台推进）；完成页「听指令完成！」+ 返回今日计划。
- 轻反馈：`lightFeedback: true`（无每回合弹窗；5 条指令不会触发 6 回合奖星，符合「到点即止」）。

## 7. 排课与今日页

### 7.1 排课

- `planFor` 输出三件事：认一认（规则不变）+ 要哪个（规则不变）+ **听指令**（`items` 5 个词、`steps` 1|2、`targetMinutes` 5）。
- `PlanTask` 增 `steps` 字段（默认 1，JSON 向后兼容）。
- 空词库：听指令给空任务，页面视为已完成（与认一认 0 词同法）；不改变「词库为空仍产出 mand」的既有兜底。
- 听指令**不计入**认一认的 70/30 选词与已掌握复习规则（词池独立计算）。
- 「连续 3 天未完成 → 减 1 词」的 `DayCompletion` 口径不变：完成 ≥2 件即算当天完成（规格 §8 规则 5）。

### 7.2 状态与持久化

- `TodayState` 增 `instruction: TaskProgress`；`isComplete` 改为「计划内所有任务都结束（完成或跳过）」；`completedCount` 按计划任务类型逐一统计。
- 新增存储键：`today.instructionCursor`、`today.instructionDone`、`today.instructionSkipped`、`settings.instructionSteps`、`words.disabled`。
- 「重置今日计划」的清理键集合同步补上听指令三个键。
- 升级当天的边界：若当天已有旧版（2 件事）计划，保持原样，「听指令」次日出现。

### 7.3 今日页

- 第三张任务卡：「听指令 · 5 个指令 · 约 5 分钟」，状态显示 `已完成 / 已跳过 / 进行中 N/5 / 未开始`，点击进入 `/today/instruction`。
- 页头「今日 N 件事」由现有 `plan.tasks.length` 自动生效。
- 布局：宽度 ≥700 时三张卡横排；窄窗口（手机竖屏）改为纵向排列可滚动，避免挤爆。

### 7.4 路由

| 路径 | 变化 |
|---|---|
| `/today/instruction` | 新增：听指令任务页 |
| `/settings/words` | 新增：词库管理页 |

## 8. 架构与文件清单

### 8.1 新增

| 文件 | 职责 |
|---|---|
| `lib/core/plan/instruction_rules.dart` | `nextInstructionSteps(...)` 升级/回退纯函数 |
| `lib/core/plan/instruction_specs.dart` | `buildInstructionSpecs(...)`：目标 + 干扰项 + 步骤 + 音频路径，按天确定性 |
| `lib/features/instruction/instruction_screen.dart` | 听指令任务页（组题、记录、续做、跳过、完成） |
| `lib/features/training/templates/sequence_tap/sequence_tap_template.dart` | 两步顺序点选模板 |
| `lib/features/settings/word_bank_screen.dart` | 词库管理页（停用 / 已会） |
| `tools/gen_tts_audio.py` | edge-tts 批量生成词音 / 问句 / 指令音 / 表扬语 |
| `tools/gen_sfx.py` | 标准库合成正确 / 错误 / 点击音效 |
| `assets/content/words/` 新增 6 个类别文件 | `daily / animal / body / cloth / vehicle / action` |
| `assets/content/cards/*.png` 新增约 59 张 + `person_mom.png` | ARASAAC 图卡 |
| `assets/audio/**` | 生成的词音、指令音、问句、表扬、音效 |
| `test/instruction_rules_test.dart` | 升级 / 回退规则 |
| `test/instruction_specs_test.dart` | 出题、干扰项、确定性 |
| `test/instruction_screen_test.dart` | P/E/F、续做、跳过、两步 |
| `test/sequence_tap_template_test.dart` | 两步模板交互 |
| `test/tap_select_tap_test.dart` | 真点卡片回归（防抖 bug） |
| `test/word_bank_assets_test.dart` | 67 词与全部图卡 / 音频可加载 |
| `test/word_overrides_test.dart` | `applyDisabled` |

### 8.2 修改

| 文件 | 变化 |
|---|---|
| `pubspec.yaml` | 增加 `assets/audio/` |
| `lib/main.dart` | `SilentAudioService` → `AudioplayersService` |
| `lib/core/audio/audio_assets.dart` | 问句 / 词音 / 指令音常量与 helper；praise 指向实际文件 |
| `lib/content/models/word.dart` | `applyDisabled(WordBank, Set<String>)` |
| `lib/core/plan/plan_models.dart` | `PlanTask.steps`（默认 1） |
| `lib/core/plan/scheduler.dart` | 产出听指令任务；读取 `nextInstructionSteps` 结果 |
| `lib/core/storage/storage_keys.dart` | 新增 5 个键 |
| `lib/features/today/today_state.dart` | 听指令进度、完成判定、count 统计 |
| `lib/features/today/today_controller.dart` | 加载词库覆盖、听指令游标 / 完成 / 跳过、重置清理、步骤持久化 |
| `lib/features/today/today_screen.dart` | 第三张任务卡 + 宽窄布局 |
| `lib/features/today/onboarding_view.dart` | 按类别分组 + 快捷勾选 |
| `lib/features/settings/settings_screen.dart` | 「词库管理」入口 |
| `lib/features/say/say_screen.dart` | 记录钩子改为「引擎接受后落盘」（§3 同类隐患） |
| `lib/features/training/templates/tap_select/tap_select_template.dart` | 删除预取防抖 |
| `lib/features/training/templates/listen_tap/listen_tap_template.dart` | 删除预取防抖 |
| `lib/features/training/engine/template_registry.dart` | 注册 `sequenceTap` |
| `lib/app/router.dart` | 新增两条路由 |
| `test/support/test_data.dart` | 假词库扩为 8 类；假记录仓库支持听指令 |
| 既有测试 | `plan_engine_test`、`today_controller_test`、`today_flow_test`、`today_screen_test`、`widget_test` 按「三件事」更新预期 |

### 8.3 不改

`RoundEngine` 状态机与判定逻辑、`SessionAssembler`、`AnswerGuard`、`ContentRepository`、`PrefsService`、家长门禁、`/library` 自由练习（除 §3 的模板防抖修复）。

## 9. 错误处理与边界

| 情况 | 行为 |
|---|---|
| 词池为空（无已掌握 / 学习中词） | 听指令空任务，页面直接完成 |
| 音频文件缺失 | `AudioplayersService` 静默降级，不阻塞流程 |
| 图卡缺失 | `CardImage` 回落占位色块（既有） |
| edge-tts 生成失败（网络等） | 跳过该文件并列出，重跑补齐；App 不受影响 |
| 两步指令点错 / 顺序错 | 序列清空重来；错满 2 次高亮正确卡 |
| 家长误点「没说」 | 记 F 后进入下一条；误操作可用「重置今日计划」清当日记录 |
| 家长想当天不做听指令 | 「今天跳过」按钮，记 `instructionSkipped`，不计失败，三件事仍可结算 |
| 词库管理改动 | 次日生效，页面明示；当天计划不变 |
| 旧版当天计划（2 件事） | 保持原样，次日变三件事 |

## 10. 测试策略

| 对象 | 用例 |
|---|---|
| `nextInstructionSteps` | 连续 3 天全 P → 升两步；E / F 中断升级；两步后连续 3 天有 F → 回退；断档不升级；空历史保持 1；current=2 且无 F 时不被降级 |
| `buildInstructionSpecs` | 5 条；目标来自词池且不重复；干扰项不与目标重复、优先异类；同日确定性；优先非认一认词 |
| `planFor` | 词库非空必产出 instruction；`steps` 随规则；空词库仍产出 say+mand+instruction 空任务；已有规则不回归 |
| `applyDisabled` | 停用词不进 `ofTier` / 排课；大小写与未知 id 容错 |
| 词库 / 资产 | 8 类 67 词；每词图卡与音频 asset 均可 `rootBundle` 加载；图卡文件齐全 |
| `InstructionScreen` | 一次点对 → P；点错后点对 → E；提示后点对 → E；「没说」→ F；续做；「今天跳过」；两步顺序对 / 错 |
| `SequenceTapTemplate` | 点物品 → 点妈妈提交一次 `SequenceAnswer`；顺序错时清空；提示高亮物品卡 |
| 防抖回归 | 真点 `tapSelect` 卡片 → 引擎推进（修复前失败）；认一认 0.5 秒内连点只落一条 |
| 音频 | 假 `AudioService`：进回合播指令音；认一认「给提示」播词音；对 / 错 / 表扬被调用 |
| 全流程 | 三件事走完 → 结算页；中途退出再进可续做；重置后重做记录不叠加 |

## 11. 落地顺序与验收

**分四段，每段可独立验收**：

1. **词库扩容**：8 个词库文件 + 67 词图卡（含 mom）+ 词库管理页 + 勾选页分组 + `applyDisabled`；
2. **音频**：edge-tts 生成工具与全部音频资源 + 音效 + `AudioplayersService` 切换 + `AudioAssets`；
3. **听指令一步**：防抖修复（含认一认落盘顺序）+ 听指令页 + `buildInstructionSpecs` + 排课 + 今日页第三张卡 + 续做 / 跳过；
4. **听指令两步**：`sequenceTap` 模板 + `nextInstructionSteps` 升级 / 回退。

**本期验收**：

- `flutter analyze` 无问题、`flutter test` 全绿（新增约 30~40 例）、`flutter build apk --debug` 成功；
- 真机手测：三件事当天走通；词音 / 指令音 / 表扬音出声；认一认与听指令中途退出可续做；「重置今日计划」清空当天三条记录。
- 两步指令的升级规则与界面由单测 / widget 测试覆盖，真机不要求等 3 天验证。

## 12. 风险与对策

| 风险 | 处置 |
|---|---|
| ARASAAC 图与词义不符 | 抓图后逐张人工核对；不符换检索词或换词 |
| edge-tts 服务失效 / 网络不可用 | 产物入库，生成是一次性离线行为；工具层可换其他 TTS，不影响 App |
| 67 词勾选负担 | 分类分组 + 快捷勾选 + 词库管理页可后调 |
| 干扰项太难或太易 | 默认优先异类；规则集中在纯函数，后续调参只改一处 |
| 两步指令对孩子负荷过大 | 回退规则 + 「今天跳过」 + 三件事完成口径不因它卡死 |
| 认一认落盘顺序修改引入回归 | 补双击回归测试，并跑现有认一认全流程测试 |

## 13. 明确不做

- 进步页 / 词表视图 / 周报 / 评估复评（第 3 步）；
- 家长录音、运行时系统 TTS、ASR（二期）；
- 档位 1 / 3 的独立内容、拍照生成词卡；
- 听指令线下实物模式、多收件人（爸爸 / 老师）；
- 记录导出、云同步、账号、多孩子；
- 音频生成纳入 CI（工具本地运行，产物入库）。
