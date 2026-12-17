# ai4asd 游戏 Demo 讲解设计规格

- 日期：2026-12-16
- 状态：已评审（2026-12-16 用户确认）
- 上游：`docs/superpowers/specs/2026-12-15-game-module-design.md`（游戏模块设计规格）
- 范围：五个游戏的 Demo 阶段在现有动画之外增加「按当前关卡/玩法变体」的语音讲解；讲解语音素材生成、配置字段、Demo 时序调整及少量 Demo 画面补齐。
- 用户确认：讲解粒度选「按当前关卡/玩法一段」（方案 1）；g1 L1 原来 `demo=false`，本次补讲解并打开 Demo。

## 1. 背景与目标

用户反馈：每种游戏不光要有 Demo 动画，还得配上讲解，否则孩子不太懂怎么玩。

现状调查（2026-12-16）：

- 五游戏已有五阶段生命周期 Welcome →（Demo）→ Trial → Reward → Bye，Demo 左上角有「跳过」按钮。
- Demo 语音覆盖不全：g1 只播任务音（`askVoice` + 物品 `voice`，且 800ms 时后者 interrupt 打断前者）；g2 只播当前指令语音 + 幽灵手指；**g3、g4、g5 的 Demo 完全没有语音**。
- Demo 固定在开始后 5 秒自动结束，会截断较长的讲解语音。
- 孩子不识字（此前 G2 已按用户要求移除指令文字与逐字高亮），讲解必须走语音，不依赖屏幕文字。
- 现有语音均为 edge-tts（zh-CN-XiaoxiaoNeural，+0%）生成的占位 wav，位于 `assets/games/common/voice/`（39 个 wav，含单独的 `voice_g3_song.wav`；`voices.json` 44 条 = 38 条表 23 语音 + 6 句儿歌），可批量补录。
- 各游戏的玩法随关卡变化：g2 L1–L5 是五种不同指令，g3 L3 起有等待轮，g4 有 L1 单击/L2·L4 完整输入/L3 听选，g5 分 A/B 两种模式，g1 L4 有数字倒计时等待、L5 混入「不要」卡，一段通用讲解讲不清。

目标：

1. 每个游戏的每个关卡（相同玩法的关卡共用）在 Demo 阶段都有一段 5–8 秒的语音讲解，说明这一关孩子要做什么。
2. 讲解语音与 Demo 动画顺序衔接：先播讲解，讲解播完再播该关原有 Demo 动画/任务音；动画播完进入 Trial。不再用固定 5 秒截断。
3. 讲解文案、语音映射全部走配置（`levels[].demoVoice`），受现有 `GameSettings.demoVoiceEnabled`（默认 true）控制；语音缺失/关闭时自动退回「只播动画」，不阻塞、不崩溃。
4. 讲解覆盖的关卡特征在 Demo 画面里有对应呈现（见 §6.4）。

## 2. 非目标

- 不新增屏幕字幕/讲解文字（训练不依赖识字；g1 现有 `我想要X` 文字保持不变）。
- 不做家长设置面板 UI（复用既有 `demoVoiceEnabled` 开关默认 true）；不做单关讲解回放按钮。
- 不修改 Trial/Reward/Bye 的行为、事件记录与关卡推进（Demo 仍不写事件、不改进度）。
- 不修改现有任务语音（`askVoice`/`want`/`askVoices`/`endVoice` 等）的文案与播放逻辑；不更换 TTS 音色与语速。
- 不改素材包原文档 `docs/游戏模块/**` 中的交付配置副本（应用内 `assets/games/config/gN.json` 为准，沿用既有约定）。
- 不做 Demo 连续播放/循环。

## 3. 方案选择

### 3.1 讲解粒度（用户已选）

1. **按当前关卡/玩法变体一段（选定）**：每个关卡或玩法变体一段 5–8 秒讲解，跟当前 Demo 动画配合；相同玩法的关卡共用同一段语音文件。共 16 条唯一语音（覆盖全部 22 个关卡条目）。
2. 每游戏一段通用讲解（5 条）：被否——同一游戏不同关卡听到同一段，特殊玩法讲不到。
3. 首次进入游戏播总览讲解：被否——需记录「是否已听过」，后续关卡新规则容易漏讲。

### 3.2 讲解与动画的衔接方式

选定：顺序式——**讲解语音播完 → 播该关原有 Demo 动画（含演示用任务语音/音效）→ 进入 Trial**。

- 语音只有一条 voice 通道，同时播会互相打断；g2 已有约定「指令语音播完后再出幽灵手指，避免语音和示范同时抢注意力」。顺序式沿用该原则，孩子先听懂规则，再看一遍示范。
- 现有各游戏 Demo 动画的相对时序保持不变（g4 略微压缩），只是整体移到讲解结束之后开始。
- 拒绝并行式（讲解与动画同时开始）：会与 g1 任务音/g2 指令音/g5 动物叫声抢语音通道，且画面与语音同时变化容易分散注意。
- 总时长 = 讲解（约 4–8 秒）+ 动画（约 2–5 秒），约 7–12 秒；Demo 左上角「跳过」按钮保留，随时可进 Trial。

### 3.3 语音来源

沿用现有 edge-tts 占位管道（`docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json` + `gen_voice_edge.py`，晓晓，+0% 语速）新增 16 条 wav；正式版仍可按素材接入说明由家长真人替换同名文件。`voices.json` 头部的 `voice`/`rate` 元数据是旧版脚本遗留（脚本实际固定晓晓 +0%），本次顺手更正为 `zh-CN-XiaoxiaoNeural` / `0`。讲解文案中的角色名按当前工作区改名口径「年糕」；如角色名再变，需同步修改 `voices.json` 文案并重生成这 16 条。

## 4. 讲解文案与关卡映射（16 条）

所有文件放 `assets/games/common/voice/`（`voice_` 前缀按现有 AssetResolver 规则解析）。文案为儿童口语、短句，避免抽象词；每条 20–37 字，目标时长 ≤ 8 秒（预合成实测最长 7.8 秒）。

| 文件 | 使用关卡 | 讲解文本 |
| --- | --- | --- |
| `voice_g1_demo_pick.wav` | g1 L1（新开 Demo） | 年糕问你想要什么。点一张你喜欢的卡片，听年糕说一说。 |
| `voice_g1_demo_say.wav` | g1 L2、L3 | 点一张你喜欢的卡片，听年糕说一遍，然后你大声跟着说。 |
| `voice_g1_demo_wait.wav` | g1 L4 | 点一张你喜欢的卡片，等数字数完，听年糕说，再大声跟着说。 |
| `voice_g1_demo_no.wav` | g1 L5 | 点一张你喜欢的卡片，大声说我想要。不想选，就点不要卡片。 |
| `voice_g2_demo_tap.wav` | g2 L1 | 听清年糕说的话，用手指点一点它说的东西。 |
| `voice_g2_demo_putin.wav` | g2 L2 | 听清年糕说的话，把东西拖进篮子，或者拖给年糕。 |
| `voice_g2_demo_color.wav` | g2 L3 | 听清年糕说的话，找出它说的颜色和东西，点一下。 |
| `voice_g2_demo_seq.wav` | g2 L4 | 听清年糕先说什么、再说什么，按顺序拖进篮子。 |
| `voice_g2_demo_category.wav` | g2 L5 | 听清年糕说的话，把吃的东西或者玩的东西拖给年糕。 |
| `voice_g3_demo_turn.wav` | g3 L1、L2 | 轮流戳泡泡。轮到你的时候点一下泡泡，轮到别人就等一等。 |
| `voice_g3_demo_wait.wav` | g3 L3、L4 | 轮流戳泡泡。先听年糕唱完歌，轮到你的时候，再点一下泡泡。 |
| `voice_g4_demo_click.wav` | g4 L1 | 选食物、切一切、煮一煮、吹一吹、喂年糕，每一步点一下。 |
| `voice_g4_demo_full.wav` | g4 L2、L4 | 选食物，沿虚线划一划切开，把锅拖到灶上煮一煮，按住吹一吹，喂给年糕。 |
| `voice_g4_demo_choose.wav` | g4 L3 | 选好食物点一下。再划一划切开，把锅拖到灶上煮，按住吹一吹，喂给年糕。 |
| `voice_g5_demo_animals.wav` | g5 L1、L2（A 模式） | 点一只小动物，听它叫一叫。等爸爸妈妈点一下答对了，它就跳舞啦。 |
| `voice_g5_demo_song.wav` | g5 L3、L4、L5（B 模式） | 听年糕唱儿歌。唱到停一停，等爸爸妈妈点一下答对了，歌就接着唱。 |

说明：

- g1 L4 文案提到数字，Demo 讲解/提问期显示等待画面（深色蒙版 + 居中大数字 `wait`，与 Trial S2W 共用）；g1 L5 文案提到不要卡片，Demo 选项区补「不要」卡（见 §6.4）。
- g4 L3 当前步骤 1 无指令语音（规格 §2.3 历史决策：文字「选〔食物名〕」+ 目标卡高亮），文案用「选出要的食物」不写「听清」。
- g5 A/B 模式里家长确认按钮的文案为「答对了」；文案对孩子说「等爸爸妈妈点一下答对了」。
- 生成后逐条实测时长写入实现记录；任一条超过 8.0 秒须精简文案后重生成（`verify_assets.py` 同步校验）。

## 5. 配置设计

### 5.1 关卡字段 `demoVoice`

五个关卡的配置模型各新增字段：

| 类 | 新字段 | 解析 | 默认 |
| --- | --- | --- | --- |
| `G1Level` | `final String demoVoice` | `r.optionalString('demoVoice', '')` | `''` |
| `G2LevelConfig` | `final String demoVoice` | 同上 | `''` |
| `G3LevelConfig` | `final String demoVoice` | 同上 | `''` |
| `G4LevelConfig` | `final String demoVoice` | 同上 | `''` |
| `G5LevelConfig` | `final String demoVoice` | 同上 | `''` |

- 构造参数用可选命名 `this.demoVoice = ''`，不破坏既有测试/代码里的 const 构造。
- 缺失/类型不符不写 issues 日志（`optionalString` 语义，向后兼容旧配置）；空串视为无讲解（只播动画）。
- 各 `fallback()` 内置默认关卡补上与交付配置一致的 `demoVoice`（g1 fallback L1 同步 `demo: true`）。

### 5.2 应用内配置 `assets/games/config/gN.json`

- 每条 `levels[]` 增 `"demoVoice": "<§4 对应文件>"` 映射见 §4 表。
- `g1.json` 的 L1：`"demo": false` → `"demo": true`，并加 `"demoVoice": "voice_g1_demo_pick.wav"`。
- 同步更新规格 `docs/superpowers/specs/2026-12-15-game-module-design.md`：
  - §4.3 配置补充字段表：五份配置增加 `levels[].demoVoice` 说明；g1 增加 L1 `demo: true` 说明；
  - §5.5 Demo 脚本：更新为「先播本关讲解语音 `demoVoice`（受 `demoVoiceEnabled` 控制），播完再播本关原有演示动画；动画播完进 Trial；不再固定 5 秒；跳过按钮保留；讲解缺失/关闭时直接播动画」以及各游戏的顺序时序。
- 不改 `docs/游戏模块/平板游戏素材包V1.0/assets/config/` 交付副本（原样只读）。

## 6. Demo 运行时设计

### 6.1 公共讲解播放

新增 `lib/features/games/core/lifecycle/demo_narration.dart`：

```dart
/// 播放 Demo 讲解语音；[voiceRef] 为空或 [GameSettings.demoVoiceEnabled] 为 false
/// 时立即回调 [onDone]；语音播完（含缺失资源立即完成）后回调 [onDone]。
/// 回调前用 [isCurrent] 过滤取消/销毁后的过期完成。
void playDemoNarration({
  required GameAudio audio,
  required GameSettings settings,
  required String voiceRef,
  required bool Function() isCurrent,
  required VoidCallback onDone,
});
```

- 实现：`voiceRef.isEmpty || !settings.demoVoiceEnabled` → 直接 `onDone()`；否则 `audio.playVoice(voiceRef, queue: false, interrupt: true).then((_) { if (isCurrent()) onDone(); })`。
- 五控制器统一用各自新增/已有的 `_demoGeneration` 作为 `isCurrent` 依据：`startDemo` 里 `cancelDemo(); _demoActive = true; final gen = ++_demoGeneration; ...`；`cancelDemo` 里 `_demoGeneration++`（g2 已有），因此跳过/退出/重入后迟到的语音完成回调一律丢弃。
- **语音通道完成语义**：`playVoice(interrupt: true)` 会调用 `_resetVoiceChannel()` 并完成当前语音的 Future。讲解语音播放期间控制器不发起任何新的 `playVoice`；动画/任务语音只在讲解 Future 的 `.then` 里、确认 `isCurrent()` 后才开始，此时讲解 Future 已完成，不存在「新语音打断旧讲解导致误触发」的窗口。`cancelDemo` 必须先递增 `_demoGeneration` 再调用 `audio.stopVoice()`，使 `stopVoice` 触发的讲解 Future 完成被 `isCurrent()` 过滤。不另设讲解兜底计时：资源缺失时立即完成正是期望行为（直接进入动画），挂起风险与现有各游戏任务语音一致，且跳过按钮始终可用。
- 语音资源缺失时 `AudioplayersGameAudio` 会完成 Future（并记 `manifest_missing.log`），讲解直接让位给动画，不阻塞。
- `demoVoiceEnabled=false` 时，不仅不播讲解，也沿用各游戏既有逻辑不播演示用任务语音（g1 `askVoice`/物品音、g2 指令音、g5 动物叫声），动画按固定时序立即开始。

### 6.2 各游戏 Demo 时序（相对「讲解播完 / 动画开始」时刻，单位 ms）

| 游戏 | 动画脚本（按时间） | 动画结束 | 说明 |
| --- | --- | --- | --- |
| g1 | 播 `askVoice` → 播完播物品 `voice` 并显示「我想要{label}」 → 播完停 800 | 约 +3200 | 语音关闭：+800 显示文字，+3000 结束 |
| g2 | 播指令 `prompt.voiceRef` → 播完显示幽灵手指：拖拽 1800（或点选 1200）→ 停 600；L4 顺序题：第一件 1800 + 间隔 200 + 第二件 1800 → 停 600 | 拖 2400 / 点 1800 / 顺序题 4400 | 语音关闭：+800 显示幽灵手指，后续相同；无可用题：+2000 结束 |
| g3 | +1000 幽灵手指；+1800 泡泡爆裂；+3000 结束 | +3000 | 无额外语音 |
| g4 | 五枚流程图标每 600 依次点亮（+600/+1200/+1800/+2400）；+3000 第一张食物卡脉冲；+4000 结束 | +4000 | 比原 800/4000/5000 略压缩以控制总时长 |
| g5 A | 播第一只启用动物叫声（受 `animalSoundsEnabled`）；+500 切换 call 帧；+1100 切回；+2400 结束 | +2400 | 语音关闭不播叫声 |
| g5 B | 提示图脉冲（`_demoHintPulse` 保持 true）+ 「答对了」按钮脉冲（新增：`_demoPraisePulse=true`，B 模式也显示）；+2400 结束 | +2400 | 无额外语音 |

- 结束时统一走 `cancelDemo()`（清状态、取消定时器、`stopVoice()`）再 `onDone()`，且只在仍处于当前代际时执行一次。
- 讲解期间 Demo 场景照常可见（各关初始静态画面）；动画状态（g1 文字、g2 幽灵手指、g3 幽灵/爆裂、g4 图标点亮/食物脉冲、g5 call 帧/提示脉冲）在讲解播完后才开始。
- 进入 Trial 后行为完全不变；Demo 全程不写事件、不改进度。

### 6.3 各控制器改动点

- `g1_controller.dart`：新增 `_demoGeneration`、`_demoOptions`、`demoOptions` getter；`startDemo` 选演示物品与选项（L5 选 2 张随机物品卡 + 不要卡，其余关卡全部物品卡）；讲解 → 上述动画脚本（语音依次 await 完成，完成后按代际推进）。
- `g2_controller.dart`：新增 `_demoGhostStep` 与 getter；讲解 → 指令语音 → 幽灵手指；L4 顺序题在第一段拖拽后 `_demoGhostStep=1; _demoGhostToken++` 触发第二段拖拽；`_demoGeneration` 已有。
- `g3_controller.dart`：新增 `_demoGeneration`；讲解 → 原有幽灵/爆裂时序（结束 5s→3s）。
- `g4_controller.dart`：新增 `_demoGeneration`；讲解 → 压缩后的流程图点亮/食物脉冲时序。
- `g5_controller.dart`：新增 `_demoGeneration`；讲解 → 模式动画（A 叫声在讲解后播；B 同时脉冲提示图与「答对了」）。

### 6.4 Demo 画面小补齐

| 游戏/关卡 | 补齐内容 | 原因 |
| --- | --- | --- |
| g1 L4 | Demo 讲解/提问期显示等待画面：深色蒙版 + 屏幕正中暖黄大数字 `wait`（与 Trial S2W 共用 `_waitCountdown`/`_waitOverlay`；无沙漏）；出现示范文字「我想要〔label〕」后隐藏等待画面，露出卡片与文字 | 讲解提到「等数字数完」 |
| g1 L5 | Demo 选项区显示 `level.choices - 1`（交付配置为 2）张随机物品卡 + `noCard`（「不要」卡），与 Trial `_buildOptions` 一致 | 讲解提到「不要卡片」 |
| g2 L4 | 幽灵手指依次把两件目标物品拖进篮子（各 1.8s，间隔 0.2s），目标卡脉冲跟随当前步 | 讲解提到「按顺序拖进篮子」 |
| g5 B | Demo 显示并脉冲右下角「答对了」按钮（演示态不可点） | 讲解提到「爸爸妈妈点一下答对了」 |

其余 Demo 画面保持现有实现。

## 7. 语音素材与工具链

1. `docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json` 追加 §4 的 16 条（`out` + `text`），并把头部陈旧的 `voice`/`rate` 元数据改为 `zh-CN-XiaoxiaoNeural` / `0`（脚本不读这两个字段，仅避免文档误导）。
2. 运行 `gen_voice_edge.py`（只传 16 个新文件名，不 `--force`，不动既有语音）→ 生成到素材包 `assets/common/voice/`（44.1kHz/16bit/单声道、峰值 -3dB）。
3. 复制 16 个 wav 到应用 `assets/games/common/voice/`（pubspec 已登记该目录，无需改）。
4. `_tools/verify_assets.py`：`voice_expect` 列表追加 16 个名字（38 → 54 条；沿用 `maxsec=8.0` 的时长上限检查）。
5. 运行 `verify_assets.py` 全过（核验项 167 → 183）；运行 `gen_manifest.py` 重新生成 `assets_manifest.csv`（素材包 assets 文件 205 → 221）；同步更新 `素材接入说明.md` / `素材清单核对表.md` 的语音数量与占位说明（新增「Demo 讲解语音 16 条」行；应用 `assets/games` 文件数 154 → 170，`common/voice` 39 → 55）。
6. 素材包日期/版本说明沿用既有文件，不新增脚本。

## 8. 测试计划

- **配置**（`game_config_test.dart`）：五份交付配置每关 `demoVoice` 非空且映射到 §4 文件；g1 L1 `demo == true`；缺 `demoVoice` 时默认 `''` 不报错；fallback 关卡带 `demoVoice`。
- **素材**（`games_assets_test.dart`）：`assets/games` 文件数 154 → 170；16 条讲解 wav 均存在且与素材包副本一致；配置引用自动扫描覆盖 `demoVoice`。
- **公共行为（各游戏控制器测试，g1–g5）**：
  - `demoVoiceEnabled` 默认开：`startDemo` 先播 `demoVoice`，讲解未播完前动画不开始（g1 无 label/物品音、g2 不播指令音不出幽灵、g3 不现幽灵/爆裂、g4 图标不前进、g5 不播叫声）；播完后按 §6.2 推进并在动画结束后 `onDone` 恰一次。
  - `demoVoiceEnabled=false`：不播任何 Demo 语音，动画立即按时序播放并结束。
  - `level.demoVoice == ''`：跳过讲解直接动画。
  - 讲解期间 `cancelDemo()`：语音后续完成不触发动画/`onDone`；动画期间取消不触发 `onDone`；`dispose` 同理。
  - 讲解资源缺失（播放立即完成/失败）时动画照常进行。
  - g1 L4 等待画面数字（讲解/提问期可见、示范文字出现后隐藏）、g1 L5 选项含不要卡（可见性/数量）；g2 L4 两步幽灵（step 0→1、token 递增、总时长 4400）；g5 B `demoPraisePulse` 与屏幕显示「答对了」。
  - 现有 Demo 测试按新时序与「先完成讲解语音再完成任务语音」更新。
- **Shell/生命周期**：`game_shell_test` / `game_lifecycle_test` 中若假设 g1 L1 无 Demo，更新为 L1 有 Demo；`hasDemo` 仍取当前关卡 `demo` 字段；Demo 跳过按钮行为不变。
- **Widget 测试**：`g1_screen_test`、`g2_screen_test` 等 Demo 用例适配讲解语音先完成；补充 §6.4 画面断言。
- **质量门禁**：`flutter analyze` 无问题；`flutter test --concurrency=1` 全绿；`verify_assets.py` 全过；debug APK 可构建。

## 9. 验收标准

1. 五个游戏每个关卡（含 g1 L1）进入后：Welcome 问候语播完 → 播本关讲解语音 → 讲解播完播该关 Demo 动画/任务音 → 动画播完自动进 Trial；讲解不被截断。
2. 同一游戏不同玩法的关卡听到不同讲解（§4 映射）；讲解内容与画面一致（§6.4 补齐项可见）。
3. 点「跳过」随时立即进入 Trial，并停止当前讲解/动画；Demo 不写事件不改进度。
4. `demoVoiceEnabled=false` 或讲解语音缺失时退回仅动画，流程不卡死、不崩溃。
5. 16 条新语音在素材包与应用 assets 一致，`verify_assets.py` 全过。
6. `flutter analyze` clean、`flutter test --concurrency=1` 全绿、debug APK 构建成功。

## 10. 风险与取舍

- **Demo 总时长变长**（讲解 + 动画约 7–12 秒，加 Welcome/Bye）：用简短文案（≤8 秒）控制；「跳过」按钮常显；g4 动画节奏从 800ms/5s 压到 600ms/4s。
- **TTS 占位音色**：与现有 38 条语音一致，正式版可家长真人替换同名文件；讲解文件同样列入占位清单。
- **角色名**：文案按当前改名口径「年糕」；若角色名再变需改 `voices.json` 并重生成 16 条 wav（TTS 可重复生成，成本低）。
- **并发顺序**：讲解语音与 g1 物品音/g2 指令音/g5 动物叫声串行，避免 voice 通道互打断；代价是总时长略增。
