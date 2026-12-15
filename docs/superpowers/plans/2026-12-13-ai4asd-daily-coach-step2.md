# ai4asd 每日训练助手 · 第 2 步（补齐三件事）实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

> **进度口径**：本文件的复选框于 2026-12-15 按 git log 与代码实际状态回填；
> 未勾项为尚未执行的人工验收。以 git log 与代码为准。

**目标：** 把第 1 步的最小闭环补齐为三件事：听指令（屏幕一步，连续 3 天全对自动升两步）、词库从 8 词扩到 67 词（含停用/已会管理）、音频从全静默换成预生成的神经语音 + 合成音效；同时修掉阻塞听指令的双重防抖 bug 与认一认连点多落记录的隐患。

**架构：** 引擎状态机不改。听指令复用 `tapSelect` 模板（一步）并新增 `sequenceTap` 模板（两步）；出题、升级、P/E/F 推导全部收敛为 `core/plan` 下的纯函数，页面只做组装与落盘。词库停用是 `Word` 上的纯函数覆盖，在 `TodayController` 加载词库时统一应用。音频为一次性工具生成、产物入库，运行时由 `AudioplayersService` 全离线播放。

**技术栈：** Flutter 3.50.2 / Dart 3.14.2、Riverpod 3、go_router 18、audioplayers 6.8.1；Python 3 + edge-tts 7.3.1（仅生成时联网）；TDD；每任务一 commit。

**规格：** `docs/superpowers/specs/2026-12-13-ai4asd-daily-coach-step2-design.md`（本计划只覆盖其 §14 第 2 步）

---

## 范围边界（先读，防止做多）

本计划**只做第 2 步**。以下内容明确**不在本计划内**：

| 不做 | 原因 |
|---|---|
| 进步页 / 词表视图 / 周报 / 评估复评 | 规格第 3 步 |
| 家长录音、运行时系统 TTS、ASR | 二期 |
| 听指令线下实物模式、多收件人（爸爸/老师） | 二期 |
| 档位 1/3 独立内容、拍照生成词卡 | 非本期 |
| 记录导出、云同步、账号、多孩子 | 非目标 |
| 掌声音效（`zhangsheng`） | 规格 §5.2 明确不做，`AudioAssets.applause` 保持空串静默 |

**两处依赖网络的检查点：** 任务 3（抓 68 张 ARASAAC 图卡）与任务 6（edge-tts 生成约 207 个音频文件）必须联网执行。若环境断网，停下并向用户报告，**不要**用占位文件或跳过提交把任务标成完成。图卡还需逐张人工核对（规格 §4.3）。

**一处规格细化（已论证）：** 规格 §8.3 说 `SessionAssembler` 不改，但 `_applyCardCount` 会对候选卡做随机洗牌，破坏「卡片顺序按日期+目标词确定性」的要求。本计划不改组装器，而是把展示顺序写进回合 `extra.cardOrder`（label 列表），模板按它渲染——判定逻辑与组装器均不动。

**音频资源体积：** 67 词音 + 67×2 指令音 + 问句 + 5 表扬 + 3 音效，约 2~4MB，入库。

---

## 文件结构（先锁定分解决策）

### 新增

| 文件 | 职责 |
|---|---|
| `lib/core/plan/instruction_specs.dart` | `InstructionSpec` + `buildInstructionSpecs(...)`：选目标、挑干扰、卡序、题干与音频路径，按天确定性 |
| `lib/core/plan/instruction_rules.dart` | `nextInstructionSteps(...)` 升级/回退纯函数 |
| `lib/features/instruction/instruction_screen.dart` | 听指令任务页（组题、P/E/F 记录、续做、跳过、完成） |
| `lib/features/training/templates/sequence_tap/sequence_tap_template.dart` | 两步顺序点选模板（物品 → 妈妈） |
| `lib/features/training/widgets/card_order.dart` | 按 `round.extra.cardOrder` 还原候选卡展示顺序 |
| `lib/features/settings/word_bank_screen.dart` | 词库管理页（停用 / 已会开关） |
| `tools/gen_tts_audio.py` | edge-tts 批量生成词音 / 问句 / 指令音 / 表扬语 |
| `tools/gen_sfx.py` | 标准库合成正确 / 错误 / 点击音效 |
| `assets/content/words/daily.json` 等 6 个类别文件 | 日常用品 / 动物 / 身体部位 / 衣物 / 交通工具 / 动作词 |
| `assets/content/cards/*.png` 新增 59 张 + `person_mom.png` | ARASAAC 图卡 |
| `assets/audio/**` | 词音、指令音、问句、表扬、音效 |
| `test/word_overrides_test.dart` | `applyDisabled` 纯函数 |
| `test/word_bank_assets_test.dart` | 67 词图卡 / 音频可加载 |
| `test/word_bank_screen_test.dart` | 词库管理页开关持久化 |
| `test/tap_select_tap_test.dart` | 真点卡片回归（防抖 bug） |
| `test/instruction_specs_test.dart` | 出题、干扰项、确定性 |
| `test/instruction_rules_test.dart` | 升级 / 回退规则 |
| `test/instruction_screen_test.dart` | P/E/F、续做、跳过、两步、音频调用 |

### 修改

| 文件 | 变化 |
|---|---|
| `lib/content/models/word.dart` | `Word.copyWith` + `applyDisabled(WordBank, Set<String>)` |
| `lib/core/storage/storage_keys.dart` | `words.disabled`、`settings.instructionSteps`、`today.instruction*` 共 5 个键 |
| `lib/features/today/today_controller.dart` | 加载时应用停用、听指令游标/完成/跳过、重置清理、步骤持久化、计划生成抽成 `_generatePlan` |
| `lib/features/today/today_state.dart` | `instruction: TaskProgress`、`progressOf`、`completedCount` / `isComplete` 按计划任务统计、指令 getter |
| `lib/core/plan/plan_models.dart` | `PlanTask.steps`（默认 1，JSON 向后兼容） |
| `lib/core/plan/scheduler.dart` | 产出听指令任务；接入 `nextInstructionSteps` |
| `lib/core/audio/audio_assets.dart` | 路径统一为 `assets/audio/...`；问句/词音/指令音 helper；音效换 `.wav`；掌声空串 |
| `lib/main.dart` | `SilentAudioService` → `AudioplayersService` |
| `pubspec.yaml` | `assets/audio/` 及三个子目录 |
| `lib/features/training/templates/tap_select/tap_select_template.dart` | 删除预取防抖；按 `cardOrder` 渲染 |
| `lib/features/training/templates/listen_tap/listen_tap_template.dart` | 删除预取防抖 |
| `lib/features/training/engine/template_registry.dart` | 注册 `sequenceTap` |
| `lib/features/say/say_screen.dart` | 记录钩子改为「引擎接受后落盘」 |
| `lib/features/today/today_screen.dart` | 第三张任务卡 + 宽窄布局（按计划任务渲染） |
| `lib/features/today/onboarding_view.dart` | 按类别分组 + 这类都会 / 清空本类 |
| `lib/features/settings/settings_screen.dart` | 「词库管理」入口 |
| `lib/app/router.dart` | `/today/instruction`、`/settings/words` |
| `tools/fetch_word_cards.dart` | 改为读词库批量抓、`--only`、默认跳过已存在 |
| `test/support/test_data.dart` | 假词库扩为 8 类 20 词 |
| `test/word_bank_test.dart` | 真实资产预期改为 8 类 67 词 |
| `test/today_controller_test.dart` | 三件事口径、听指令进度、重置清理、停用词 |
| `test/today_screen_test.dart` | 三张卡、窄屏、重置、勾选页分组 |
| `test/today_flow_test.dart` | 三件事全流程（含听指令） |
| `test/say_screen_test.dart` | 连点只落一条、给提示播词音 |
| `test/plan_engine_test.dart` | instruction 任务、steps、空词库 |
| `test/widget_test.dart` | 不需要改（只测引导页） |

---

## 任务 1：`applyDisabled` 词库停用纯函数

**文件：**
- 修改：`lib/content/models/word.dart`
- 测试：`test/word_overrides_test.dart`

- [x] **步骤 1：编写失败的测试 `test/word_overrides_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';

import 'support/test_data.dart';

void main() {
  test('applyDisabled 标记停用并过滤 ofTier', () {
    final bank = testWordBank();
    final next = applyDisabled(bank, {'food_0', 'FOOD_1', ' not_a_word ', ''});

    expect(next.byId('food_0')!.disabled, isTrue);
    expect(next.byId('food_1')!.disabled, isTrue, reason: '大小写与空白容错');
    expect(next.byId('food_2')!.disabled, isFalse);
    expect(next.words.length, bank.words.length);
    expect(next.ofTier(2).map((w) => w.wordId), isNot(contains('food_0')));
    expect(bank.byId('food_0')!.disabled, isFalse, reason: '原词库不被修改');
  });

  test('applyDisabled 幂等：重复应用结果一致', () {
    final once = applyDisabled(testWordBank(), {'food_0'});
    final twice = applyDisabled(once, {'food_0'});

    expect(twice.byId('food_0')!.disabled, isTrue);
    expect(twice.ofTier(2).length, once.ofTier(2).length);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/word_overrides_test.dart -v`
预期：FAIL，报错 `The function 'applyDisabled' isn't defined`。

- [x] **步骤 3：在 `lib/content/models/word.dart` 的 `Word` 类末尾加 `copyWith`**

```dart
  /// 复制并覆盖停用标记（applyDisabled 用）。
  Word copyWith({bool? disabled}) => Word(
        wordId: wordId,
        name: name,
        categoryId: categoryId,
        aliases: aliases,
        image: image,
        audio: audio,
        tier: tier,
        disabled: disabled ?? this.disabled,
      );
```

- [x] **步骤 4：在 `lib/content/models/word.dart` 文件末尾追加 `applyDisabled`**

```dart
/// 应用「停用」覆盖（规格 §4.4）：返回按 [disabledIds] 重新标记 disabled 的
/// 新词库；id 去空白、忽略大小写与未知 id，原词库不变。
WordBank applyDisabled(WordBank bank, Set<String> disabledIds) {
  final normalized = {
    for (final id in disabledIds)
      if (id.trim().isNotEmpty) id.trim().toLowerCase(),
  };
  return WordBank([
    for (final category in bank.categories)
      WordCategory(
        categoryId: category.categoryId,
        name: category.name,
        words: [
          for (final word in category.words)
            word.copyWith(
              disabled: normalized.contains(word.wordId.toLowerCase()),
            ),
        ],
      ),
  ]);
}
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/word_overrides_test.dart -v`
预期：PASS（2 个用例）。

- [x] **步骤 6：Commit**

```bash
git add lib/content/models/word.dart test/word_overrides_test.dart
git commit -m "feat(content): 词库停用覆盖纯函数" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 2：词库扩到 8 类 67 词

**文件：**
- 修改：`assets/content/words/index.json`
- 修改：`assets/content/words/food.json`（追加 6 词）
- 修改：`assets/content/words/fruit.json`（追加 4 词）
- 创建：`assets/content/words/daily.json`、`animal.json`、`body.json`、`cloth.json`、`vehicle.json`、`action.json`
- 修改：`test/support/test_data.dart`（假词库扩为 8 类 20 词）
- 测试：`test/word_bank_test.dart`、`test/today_controller_test.dart`（词数预期）

- [x] **步骤 1：修改 `test/word_bank_test.dart` 的真实资产用例**

把文件末尾的 `test('真实 assets：加载 8 个词、2 个类别', ...)` 整个替换为：

```dart
  test('真实 assets：加载 8 个类别、67 个词', () async {
    final bank = await const AssetWordBankRepository().load();
    expect(bank.categories.length, 8);
    expect(bank.words.length, 67);
    expect(
      bank.categories.map((c) => c.categoryId).toSet(),
      {'food', 'fruit', 'daily', 'animal', 'body', 'cloth', 'vehicle', 'action'},
    );
    expect(bank.words.every((w) => w.tier == 2), isTrue);
    expect(bank.words.every((w) => w.image != null), isTrue);
    expect(bank.words.map((w) => w.wordId).toSet().length, 67);
    // 每类的 wordId 都以类别 id 为前缀。
    for (final category in bank.categories) {
      for (final word in category.words) {
        expect(word.wordId.startsWith('${category.categoryId}_'), isTrue,
            reason: word.wordId);
      }
    }
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/word_bank_test.dart -v`
预期：FAIL，真实资产仍是 2 类 8 词（`Expected: <8> Actual: <2>`）。

- [x] **步骤 3：把 `assets/content/words/index.json` 改为**

```json
{
  "categoryIds": ["food", "fruit", "daily", "animal", "body", "cloth", "vehicle", "action"]
}
```

- [x] **步骤 4：在 `assets/content/words/food.json` 的 `words` 数组末尾追加 6 个词条**

```json
    {
      "wordId": "food_jidan",
      "name": "鸡蛋",
      "aliases": [],
      "image": "assets/content/cards/food_jidan.png",
      "audio": "assets/audio/words/food_jidan.mp3",
      "tier": 2
    },
    {
      "wordId": "food_mianbao",
      "name": "面包",
      "aliases": [],
      "image": "assets/content/cards/food_mianbao.png",
      "audio": "assets/audio/words/food_mianbao.mp3",
      "tier": 2
    },
    {
      "wordId": "food_baozi",
      "name": "包子",
      "aliases": [],
      "image": "assets/content/cards/food_baozi.png",
      "audio": "assets/audio/words/food_baozi.mp3",
      "tier": 2
    },
    {
      "wordId": "food_zhou",
      "name": "粥",
      "aliases": [],
      "image": "assets/content/cards/food_zhou.png",
      "audio": "assets/audio/words/food_zhou.mp3",
      "tier": 2
    },
    {
      "wordId": "food_tangguo",
      "name": "糖果",
      "aliases": [],
      "image": "assets/content/cards/food_tangguo.png",
      "audio": "assets/audio/words/food_tangguo.mp3",
      "tier": 2
    },
    {
      "wordId": "food_xiangchang",
      "name": "香肠",
      "aliases": [],
      "image": "assets/content/cards/food_xiangchang.png",
      "audio": "assets/audio/words/food_xiangchang.mp3",
      "tier": 2
    }
```

- [x] **步骤 5：在 `assets/content/words/fruit.json` 的 `words` 数组末尾追加 4 个词条**

```json
    {
      "wordId": "fruit_xigua",
      "name": "西瓜",
      "aliases": [],
      "image": "assets/content/cards/fruit_xigua.png",
      "audio": "assets/audio/words/fruit_xigua.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_caomei",
      "name": "草莓",
      "aliases": [],
      "image": "assets/content/cards/fruit_caomei.png",
      "audio": "assets/audio/words/fruit_caomei.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_li",
      "name": "梨",
      "aliases": [],
      "image": "assets/content/cards/fruit_li.png",
      "audio": "assets/audio/words/fruit_li.mp3",
      "tier": 2
    },
    {
      "wordId": "fruit_tao",
      "name": "桃",
      "aliases": [],
      "image": "assets/content/cards/fruit_tao.png",
      "audio": "assets/audio/words/fruit_tao.mp3",
      "tier": 2
    }
```

- [x] **步骤 6：创建 `assets/content/words/daily.json`**

```json
{
  "categoryId": "daily",
  "name": "日常用品",
  "words": [
    {"wordId": "daily_beizi", "name": "杯子", "aliases": [], "image": "assets/content/cards/daily_beizi.png", "audio": "assets/audio/words/daily_beizi.mp3", "tier": 2},
    {"wordId": "daily_shaozi", "name": "勺子", "aliases": [], "image": "assets/content/cards/daily_shaozi.png", "audio": "assets/audio/words/daily_shaozi.mp3", "tier": 2},
    {"wordId": "daily_wan", "name": "碗", "aliases": [], "image": "assets/content/cards/daily_wan.png", "audio": "assets/audio/words/daily_wan.mp3", "tier": 2},
    {"wordId": "daily_maojin", "name": "毛巾", "aliases": [], "image": "assets/content/cards/daily_maojin.png", "audio": "assets/audio/words/daily_maojin.mp3", "tier": 2},
    {"wordId": "daily_yashua", "name": "牙刷", "aliases": [], "image": "assets/content/cards/daily_yashua.png", "audio": "assets/audio/words/daily_yashua.mp3", "tier": 2},
    {"wordId": "daily_shuzi", "name": "梳子", "aliases": [], "image": "assets/content/cards/daily_shuzi.png", "audio": "assets/audio/words/daily_shuzi.mp3", "tier": 2},
    {"wordId": "daily_xiangzao", "name": "香皂", "aliases": [], "image": "assets/content/cards/daily_xiangzao.png", "audio": "assets/audio/words/daily_xiangzao.mp3", "tier": 2},
    {"wordId": "daily_zhijin", "name": "纸巾", "aliases": [], "image": "assets/content/cards/daily_zhijin.png", "audio": "assets/audio/words/daily_zhijin.mp3", "tier": 2},
    {"wordId": "daily_qiu", "name": "球", "aliases": [], "image": "assets/content/cards/daily_qiu.png", "audio": "assets/audio/words/daily_qiu.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 7：创建 `assets/content/words/animal.json`**

```json
{
  "categoryId": "animal",
  "name": "动物",
  "words": [
    {"wordId": "animal_mao", "name": "猫", "aliases": [], "image": "assets/content/cards/animal_mao.png", "audio": "assets/audio/words/animal_mao.mp3", "tier": 2},
    {"wordId": "animal_gou", "name": "狗", "aliases": [], "image": "assets/content/cards/animal_gou.png", "audio": "assets/audio/words/animal_gou.mp3", "tier": 2},
    {"wordId": "animal_yu", "name": "鱼", "aliases": [], "image": "assets/content/cards/animal_yu.png", "audio": "assets/audio/words/animal_yu.mp3", "tier": 2},
    {"wordId": "animal_niao", "name": "鸟", "aliases": [], "image": "assets/content/cards/animal_niao.png", "audio": "assets/audio/words/animal_niao.mp3", "tier": 2},
    {"wordId": "animal_tuzi", "name": "兔子", "aliases": [], "image": "assets/content/cards/animal_tuzi.png", "audio": "assets/audio/words/animal_tuzi.mp3", "tier": 2},
    {"wordId": "animal_zhu", "name": "猪", "aliases": [], "image": "assets/content/cards/animal_zhu.png", "audio": "assets/audio/words/animal_zhu.mp3", "tier": 2},
    {"wordId": "animal_niu", "name": "牛", "aliases": [], "image": "assets/content/cards/animal_niu.png", "audio": "assets/audio/words/animal_niu.mp3", "tier": 2},
    {"wordId": "animal_yazi", "name": "鸭子", "aliases": [], "image": "assets/content/cards/animal_yazi.png", "audio": "assets/audio/words/animal_yazi.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 8：创建 `assets/content/words/body.json`**

```json
{
  "categoryId": "body",
  "name": "身体部位",
  "words": [
    {"wordId": "body_shou", "name": "手", "aliases": [], "image": "assets/content/cards/body_shou.png", "audio": "assets/audio/words/body_shou.mp3", "tier": 2},
    {"wordId": "body_jiao", "name": "脚", "aliases": [], "image": "assets/content/cards/body_jiao.png", "audio": "assets/audio/words/body_jiao.mp3", "tier": 2},
    {"wordId": "body_yanjing", "name": "眼睛", "aliases": [], "image": "assets/content/cards/body_yanjing.png", "audio": "assets/audio/words/body_yanjing.mp3", "tier": 2},
    {"wordId": "body_erduo", "name": "耳朵", "aliases": [], "image": "assets/content/cards/body_erduo.png", "audio": "assets/audio/words/body_erduo.mp3", "tier": 2},
    {"wordId": "body_bizi", "name": "鼻子", "aliases": [], "image": "assets/content/cards/body_bizi.png", "audio": "assets/audio/words/body_bizi.mp3", "tier": 2},
    {"wordId": "body_zuiba", "name": "嘴巴", "aliases": [], "image": "assets/content/cards/body_zuiba.png", "audio": "assets/audio/words/body_zuiba.mp3", "tier": 2},
    {"wordId": "body_toufa", "name": "头发", "aliases": [], "image": "assets/content/cards/body_toufa.png", "audio": "assets/audio/words/body_toufa.mp3", "tier": 2},
    {"wordId": "body_duzi", "name": "肚子", "aliases": [], "image": "assets/content/cards/body_duzi.png", "audio": "assets/audio/words/body_duzi.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 9：创建 `assets/content/words/cloth.json`**

```json
{
  "categoryId": "cloth",
  "name": "衣物",
  "words": [
    {"wordId": "cloth_yifu", "name": "衣服", "aliases": [], "image": "assets/content/cards/cloth_yifu.png", "audio": "assets/audio/words/cloth_yifu.mp3", "tier": 2},
    {"wordId": "cloth_kuzi", "name": "裤子", "aliases": [], "image": "assets/content/cards/cloth_kuzi.png", "audio": "assets/audio/words/cloth_kuzi.mp3", "tier": 2},
    {"wordId": "cloth_xie", "name": "鞋", "aliases": [], "image": "assets/content/cards/cloth_xie.png", "audio": "assets/audio/words/cloth_xie.mp3", "tier": 2},
    {"wordId": "cloth_wazi", "name": "袜子", "aliases": [], "image": "assets/content/cards/cloth_wazi.png", "audio": "assets/audio/words/cloth_wazi.mp3", "tier": 2},
    {"wordId": "cloth_maozi", "name": "帽子", "aliases": [], "image": "assets/content/cards/cloth_maozi.png", "audio": "assets/audio/words/cloth_maozi.mp3", "tier": 2},
    {"wordId": "cloth_waitao", "name": "外套", "aliases": [], "image": "assets/content/cards/cloth_waitao.png", "audio": "assets/audio/words/cloth_waitao.mp3", "tier": 2},
    {"wordId": "cloth_shoutao", "name": "手套", "aliases": [], "image": "assets/content/cards/cloth_shoutao.png", "audio": "assets/audio/words/cloth_shoutao.mp3", "tier": 2},
    {"wordId": "cloth_weijin", "name": "围巾", "aliases": [], "image": "assets/content/cards/cloth_weijin.png", "audio": "assets/audio/words/cloth_weijin.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 10：创建 `assets/content/words/vehicle.json`**

```json
{
  "categoryId": "vehicle",
  "name": "交通工具",
  "words": [
    {"wordId": "vehicle_qiche", "name": "汽车", "aliases": [], "image": "assets/content/cards/vehicle_qiche.png", "audio": "assets/audio/words/vehicle_qiche.mp3", "tier": 2},
    {"wordId": "vehicle_gongjiao", "name": "公交车", "aliases": [], "image": "assets/content/cards/vehicle_gongjiao.png", "audio": "assets/audio/words/vehicle_gongjiao.mp3", "tier": 2},
    {"wordId": "vehicle_zixingche", "name": "自行车", "aliases": [], "image": "assets/content/cards/vehicle_zixingche.png", "audio": "assets/audio/words/vehicle_zixingche.mp3", "tier": 2},
    {"wordId": "vehicle_huoche", "name": "火车", "aliases": [], "image": "assets/content/cards/vehicle_huoche.png", "audio": "assets/audio/words/vehicle_huoche.mp3", "tier": 2},
    {"wordId": "vehicle_feiji", "name": "飞机", "aliases": [], "image": "assets/content/cards/vehicle_feiji.png", "audio": "assets/audio/words/vehicle_feiji.mp3", "tier": 2},
    {"wordId": "vehicle_chuan", "name": "船", "aliases": [], "image": "assets/content/cards/vehicle_chuan.png", "audio": "assets/audio/words/vehicle_chuan.mp3", "tier": 2},
    {"wordId": "vehicle_motuoche", "name": "摩托车", "aliases": [], "image": "assets/content/cards/vehicle_motuoche.png", "audio": "assets/audio/words/vehicle_motuoche.mp3", "tier": 2},
    {"wordId": "vehicle_xiaofangche", "name": "消防车", "aliases": [], "image": "assets/content/cards/vehicle_xiaofangche.png", "audio": "assets/audio/words/vehicle_xiaofangche.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 11：创建 `assets/content/words/action.json`**

```json
{
  "categoryId": "action",
  "name": "动作词",
  "words": [
    {"wordId": "action_chi", "name": "吃", "aliases": [], "image": "assets/content/cards/action_chi.png", "audio": "assets/audio/words/action_chi.mp3", "tier": 2},
    {"wordId": "action_he", "name": "喝", "aliases": [], "image": "assets/content/cards/action_he.png", "audio": "assets/audio/words/action_he.mp3", "tier": 2},
    {"wordId": "action_zou", "name": "走", "aliases": [], "image": "assets/content/cards/action_zou.png", "audio": "assets/audio/words/action_zou.mp3", "tier": 2},
    {"wordId": "action_pao", "name": "跑", "aliases": [], "image": "assets/content/cards/action_pao.png", "audio": "assets/audio/words/action_pao.mp3", "tier": 2},
    {"wordId": "action_zuo", "name": "坐", "aliases": [], "image": "assets/content/cards/action_zuo.png", "audio": "assets/audio/words/action_zuo.mp3", "tier": 2},
    {"wordId": "action_shui", "name": "睡", "aliases": [], "image": "assets/content/cards/action_shui.png", "audio": "assets/audio/words/action_shui.mp3", "tier": 2},
    {"wordId": "action_xishou", "name": "洗手", "aliases": [], "image": "assets/content/cards/action_xishou.png", "audio": "assets/audio/words/action_xishou.mp3", "tier": 2},
    {"wordId": "action_bao", "name": "抱", "aliases": [], "image": "assets/content/cards/action_bao.png", "audio": "assets/audio/words/action_bao.mp3", "tier": 2}
  ]
}
```

- [x] **步骤 12：运行测试验证通过**

运行：`flutter test test/word_bank_test.dart -v`
预期：PASS（2 个用例，真实资产读出 8 类 67 词）。

- [x] **步骤 13：改写 `test/support/test_data.dart` 的 `testWordBank()`**

把原 `testWordBank()` 整体替换为（8 类 20 词，结构与真实 assets 同形）：

```dart
/// 固定 8 类 20 词，与真实 assets 同形（覆盖听指令的跨类别干扰项）。
WordBank testWordBank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'food_$i',
            name: ['饼干', '酸奶', '面条', '米饭'][i],
            categoryId: 'food',
            image: 'assets/content/cards/food_$i.png',
            audio: 'assets/audio/words/food_$i.mp3',
          ),
      ]),
      WordCategory(categoryId: 'fruit', name: '水果', words: [
        for (var i = 0; i < 4; i++)
          Word(
            wordId: 'fruit_$i',
            name: ['苹果', '香蕉', '橘子', '葡萄'][i],
            categoryId: 'fruit',
            image: 'assets/content/cards/fruit_$i.png',
            audio: 'assets/audio/words/fruit_$i.mp3',
          ),
      ]),
      WordCategory(categoryId: 'daily', name: '日常用品', words: [
        Word(
          wordId: 'daily_0',
          name: '杯子',
          categoryId: 'daily',
          image: 'assets/content/cards/daily_0.png',
          audio: 'assets/audio/words/daily_0.mp3',
        ),
        Word(
          wordId: 'daily_1',
          name: '勺子',
          categoryId: 'daily',
          image: 'assets/content/cards/daily_1.png',
          audio: 'assets/audio/words/daily_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'animal', name: '动物', words: [
        Word(
          wordId: 'animal_0',
          name: '猫',
          categoryId: 'animal',
          image: 'assets/content/cards/animal_0.png',
          audio: 'assets/audio/words/animal_0.mp3',
        ),
        Word(
          wordId: 'animal_1',
          name: '狗',
          categoryId: 'animal',
          image: 'assets/content/cards/animal_1.png',
          audio: 'assets/audio/words/animal_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'body', name: '身体部位', words: [
        Word(
          wordId: 'body_0',
          name: '手',
          categoryId: 'body',
          image: 'assets/content/cards/body_0.png',
          audio: 'assets/audio/words/body_0.mp3',
        ),
        Word(
          wordId: 'body_1',
          name: '脚',
          categoryId: 'body',
          image: 'assets/content/cards/body_1.png',
          audio: 'assets/audio/words/body_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'cloth', name: '衣物', words: [
        Word(
          wordId: 'cloth_0',
          name: '衣服',
          categoryId: 'cloth',
          image: 'assets/content/cards/cloth_0.png',
          audio: 'assets/audio/words/cloth_0.mp3',
        ),
        Word(
          wordId: 'cloth_1',
          name: '鞋',
          categoryId: 'cloth',
          image: 'assets/content/cards/cloth_1.png',
          audio: 'assets/audio/words/cloth_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'vehicle', name: '交通工具', words: [
        Word(
          wordId: 'vehicle_0',
          name: '汽车',
          categoryId: 'vehicle',
          image: 'assets/content/cards/vehicle_0.png',
          audio: 'assets/audio/words/vehicle_0.mp3',
        ),
        Word(
          wordId: 'vehicle_1',
          name: '火车',
          categoryId: 'vehicle',
          image: 'assets/content/cards/vehicle_1.png',
          audio: 'assets/audio/words/vehicle_1.mp3',
        ),
      ]),
      WordCategory(categoryId: 'action', name: '动作词', words: [
        Word(
          wordId: 'action_0',
          name: '吃',
          categoryId: 'action',
          image: 'assets/content/cards/action_0.png',
          audio: 'assets/audio/words/action_0.mp3',
        ),
        Word(
          wordId: 'action_1',
          name: '喝',
          categoryId: 'action',
          image: 'assets/content/cards/action_1.png',
          audio: 'assets/audio/words/action_1.mp3',
        ),
      ]),
    ]);
```

- [x] **步骤 14：把 `test/today_controller_test.dart` 首个用例的词数预期改为 20**

把：

```dart
    expect(state.bank.words.length, 8);
```

改为：

```dart
    expect(state.bank.words.length, 20);
```

- [x] **步骤 15：运行全量测试，确认没有其他依赖 8 词的断裂**

运行：`flutter test`
预期：全部 PASS。若有失败，逐一检查是否硬编码了词数/类别数（搜索 `8`、`bank.words.length`），按「8 类 20 词」修正。

- [x] **步骤 16：Commit**

```bash
git add assets/content/words test/support/test_data.dart test/word_bank_test.dart test/today_controller_test.dart
git commit -m "feat(content): 词库扩容到 8 类 67 词" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 3：ARASAAC 图卡批量抓取与核对（需联网）

**文件：**
- 修改：`tools/fetch_word_cards.dart`（整体重写）
- 创建：`assets/content/cards/` 下 59 张新词图卡 + `person_mom.png`
- 测试：`test/word_bank_assets_test.dart`

- [x] **步骤 1：编写失败测试 `test/word_bank_assets_test.dart`**

```dart
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/word_bank_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('每个词都有图卡，且可加载', () async {
    final bank = await const AssetWordBankRepository().load();
    for (final word in bank.words) {
      final data = await rootBundle.load(word.image!);
      expect(data.lengthInBytes, greaterThan(0), reason: word.wordId);
    }
    final mom = await rootBundle.load('assets/content/cards/person_mom.png');
    expect(mom.lengthInBytes, greaterThan(0));
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/word_bank_assets_test.dart -v`
预期：FAIL，`Unable to load asset: assets/content/cards/food_jidan.png`（新词图卡尚不存在）。

- [x] **步骤 3：整体重写 `tools/fetch_word_cards.dart`**

```dart
import 'dart:convert';
import 'dart:io';

/// 全词库 ARASAAC 图卡抓取（规格 §4.3）。
///
/// 用法（项目根目录）：
///   dart run tools/fetch_word_cards.dart
///   dart run tools/fetch_word_cards.dart --only food_binggan
/// 输出：assets/content/cards/<wordId>.png
///
/// 口径：
/// - 从 assets/content/words/ 的索引与类别文件读取全部词，按词名检索；
/// - 默认跳过已存在文件（幂等）；--only 只处理一个词；
/// - 中文检索不理想时改 [terms] 覆盖表，删掉对应 png 后重跑；
/// - 首条结果仍不可用时，到 arasaac.org 找到合适 pictogram，把 id 写进
///   [pinnedPictograms] 后重跑；
/// - 抓完逐张人工核对（图与词义一致），不符的按上面两条修正。
/// ARASAAC 署名见 assets/content/cards/ATTRIBUTION.md。
const Map<String, String> terms = {
  // 「橘子」在 ARASAAC 中文关键词库里无结果，改用同义的「柑橘」。
  'fruit_juzi': '柑橘',
  'fruit_tao': '桃子',
  'food_zhou': '粥 稀饭',
  'daily_qiu': '球 皮球',
};

/// 中文检索首条结果不可用时的固定条目（均已人工抽查确认）。
const Map<String, int> pinnedPictograms = {
  // 中文「米饭」首条 id 2259 是「番茄酱米饭」；白米饭 id 39387 无 zh 关键词。
  'food_mifan': 39387,
  // 中文「面条」首条 id 8584 是示意图；id 25486 是干净的盘中面条。
  'food_miantiao': 25486,
};

/// 词库之外需要抓取的卡（两步指令的收件人卡）。
const Map<String, String> extraCards = {
  'person_mom': '妈妈',
};

Future<void> main(List<String> args) async {
  final only = _argValue(args, '--only');
  final words = <String, String>{..._loadWords(), ...extraCards};
  final client = HttpClient();
  final outDir = Directory('assets/content/cards')..createSync(recursive: true);
  var failures = 0;
  try {
    for (final entry in words.entries) {
      if (only != null && only != entry.key) continue;
      final file =
          File('${outDir.path}${Platform.pathSeparator}${entry.key}.png');
      if (file.existsSync()) continue;
      final term = terms[entry.key] ?? entry.value;
      try {
        final id = pinnedPictograms[entry.key] ?? await _search(client, term);
        if (id == null) {
          stderr.writeln('未找到「$term」（${entry.key}），跳过');
          failures++;
          continue;
        }
        final bytes = await _download(client, id);
        await file.writeAsBytes(bytes);
        stdout.writeln('已下载 ${file.path} ←「$term」pictogram $id');
      } catch (e) {
        stderr.writeln('失败 ${entry.key}：$e');
        failures++;
      }
    }
  } finally {
    client.close(force: true);
  }
  if (failures > 0) {
    stderr.writeln('共 $failures 个失败，修正 terms / pinnedPictograms 后重跑。');
    exitCode = 1;
  }
}

/// 读取 assets/content/words/ 的索引与全部类别文件，返回 wordId → 词名。
Map<String, String> _loadWords() {
  final wordsDir = Directory('assets/content/words');
  final index = jsonDecode(
    File('${wordsDir.path}${Platform.pathSeparator}index.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  final ids = (index['categoryIds'] as List<dynamic>? ?? const [])
      .map((e) => e.toString())
      .toList();
  final result = <String, String>{};
  for (final id in ids) {
    final raw = jsonDecode(
      File('${wordsDir.path}${Platform.pathSeparator}$id.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final w in (raw['words'] as List<dynamic>? ?? const [])) {
      if (w is! Map) continue;
      final wordId = w['wordId']?.toString() ?? '';
      final name = w['name']?.toString() ?? '';
      if (wordId.isNotEmpty && name.isNotEmpty) result[wordId] = name;
    }
  }
  return result;
}

String? _argValue(List<String> args, String name) {
  final i = args.indexOf(name);
  if (i < 0 || i + 1 >= args.length) return null;
  return args[i + 1];
}

Future<int?> _search(HttpClient client, String term) async {
  final uri = Uri.parse(
    'https://api.arasaac.org/v1/pictograms/zh/search/${Uri.encodeComponent(term)}',
  );
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.userAgentHeader, 'ai4asd-asset-fetcher/1.0');
  final response = await request.close();
  final body = await response.transform(utf8.decoder).join();
  if (response.statusCode != 200) {
    stderr.writeln('搜索失败 ${response.statusCode}：$term');
    return null;
  }
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.isEmpty) return null;
  final first = decoded.first;
  if (first is! Map) return null;
  final rawId = first['_id'];
  return rawId is num ? rawId.toInt() : int.tryParse('$rawId');
}

Future<List<int>> _download(HttpClient client, int id) async {
  final uri = Uri.parse('https://static.arasaac.org/pictograms/$id/${id}_500.png');
  final request = await client.getUrl(uri);
  request.headers.set(HttpHeaders.userAgentHeader, 'ai4asd-asset-fetcher/1.0');
  final response = await request.close();
  if (response.statusCode != 200) {
    throw HttpException('图片下载失败：$uri（${response.statusCode}）');
  }
  return response.fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
}
```

- [x] **步骤 4：运行工具抓取缺失图卡**

运行：`dart run tools/fetch_word_cards.dart`
预期：输出约 60 行「已下载 ...」；`assets/content/cards/` 下补满 67 词 png + `person_mom.png`（原 8 张被跳过）。

若个别词输出「未找到」：先改 `terms` 覆盖表（如「梨」→「梨子」、「船」→「小船」、「抱」→「拥抱」），删掉该词 png 后 `dart run tools/fetch_word_cards.dart --only <wordId>` 重试；仍无合适图，按规格 §4.3 换词（改词库 JSON 后重跑本工具）。

- [x] **步骤 5：人工逐张核对（按类别分批）**

用 Read 工具逐张打开新图卡（建议按类别分批：food 6 张 → fruit 4 张 → daily 9 张 → animal 8 张 → body 8 张 → cloth 8 张 → vehicle 8 张 → action 8 张 → person_mom），确认图与词义一致（如「球」不是地球仪、「抱」不是拥抱姿势示意图以外的抽象图）。

核对记录写进提交说明即可。不符的图：调整 `terms` / `pinnedPictograms`，删除该 png，`--only` 重跑并复查。**验收要求 68 张图全部存在且语义正确。**

- [x] **步骤 6：运行测试验证通过**

运行：`flutter test test/word_bank_assets_test.dart -v`
预期：PASS。

- [x] **步骤 7：Commit**

```bash
git add tools/fetch_word_cards.dart assets/content/cards test/word_bank_assets_test.dart
git commit -m "chore(assets): ARASAAC 67 词图卡与妈妈卡" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 4：词库管理页（停用 / 已会）

**文件：**
- 修改：`lib/core/storage/storage_keys.dart`
- 修改：`lib/features/today/today_controller.dart`（加载时应用停用）
- 创建：`lib/features/settings/word_bank_screen.dart`
- 修改：`lib/features/settings/settings_screen.dart`（入口）
- 修改：`lib/app/router.dart`
- 测试：`test/word_bank_screen_test.dart`、`test/today_controller_test.dart`

- [x] **步骤 1：编写失败测试 `test/word_bank_screen_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/core/storage/storage_keys.dart';
import 'package:ai4asd/features/settings/word_bank_screen.dart';

import 'support/test_data.dart';

void main() {
  testWidgets('词库管理：停用与已会开关写入 prefs，且可撤销', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PrefsService(await SharedPreferences.getInstance());
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      wordBankRepositoryProvider
          .overrideWithValue(const FakeWordBankRepository()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: WordBankScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('改动在下次生成计划时生效（明天）。今天已生成的计划不变。'),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('disabled_food_0')));
    await tester.pump();
    expect(prefs.getStringList(StorageKeys.wordsDisabled), contains('food_0'));

    await tester.tap(find.byKey(const ValueKey('mastered_food_0')));
    await tester.pump();
    expect(
      prefs.getStringList(StorageKeys.seedMasteredWords),
      contains('food_0'),
    );

    await tester.tap(find.byKey(const ValueKey('disabled_food_0')));
    await tester.pump();
    expect(prefs.getStringList(StorageKeys.wordsDisabled), isEmpty);
  });
}
```

- [x] **步骤 2：在 `test/today_controller_test.dart` 末尾追加停用词用例**

```dart
  test('停用词不进入今日计划，词库状态可见', () async {
    final container = await makeContainer(prefsValues: {
      StorageKeys.wordsDisabled: ['food_0'],
    });
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding({});

    final state = container.read(todayProvider).value!;
    expect(state.bank.byId('food_0')!.disabled, isTrue);
    expect(state.plan!.taskOf(TaskType.say)!.items, isNot(contains('food_0')));
  });
```

- [x] **步骤 3：运行测试验证失败**

运行：`flutter test test/word_bank_screen_test.dart test/today_controller_test.dart -v`
预期：FAIL，`word_bank_screen.dart not found` / `wordsDisabled isn't defined`。

- [x] **步骤 4：在 `lib/core/storage/storage_keys.dart` 的 `words.*` 区加键**

```dart
  static const wordsDisabled = 'words.disabled';
```

- [x] **步骤 5：修改 `lib/features/today/today_controller.dart` 的 `_load` 应用停用**

把 `_load` 签名与开头：

```dart
  Future<TodayState> _load(WordBank bank) async {
    final prefs = ref.read(sharedPrefsProvider);
```

改为：

```dart
  Future<TodayState> _load(WordBank rawBank) async {
    final prefs = ref.read(sharedPrefsProvider);
    // 停用覆盖统一在此应用：排课、认一认、听指令、勾选页看到同一状态。
    final bank = applyDisabled(
      rawBank,
      prefs.getStringList(StorageKeys.wordsDisabled).toSet(),
    );
```

（`word.dart` 已在文件顶部 import，无需新增。）

- [x] **步骤 6：创建 `lib/features/settings/word_bank_screen.dart`**

```dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/word_bank_repository.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';

/// 词库管理（规格 §4.4）：按类别列出全部词，每词「停用」与「已会」两个开关。
/// 改动只写 prefs，在下次生成计划时生效（页面顶部明示）。
class WordBankScreen extends ConsumerStatefulWidget {
  const WordBankScreen({super.key});

  @override
  ConsumerState<WordBankScreen> createState() => _WordBankScreenState();
}

class _WordBankScreenState extends ConsumerState<WordBankScreen> {
  Set<String> _disabled = {};
  Set<String> _mastered = {};

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPrefsProvider);
    _disabled = prefs.getStringList(StorageKeys.wordsDisabled).toSet();
    _mastered = prefs.getStringList(StorageKeys.seedMasteredWords).toSet();
  }

  Future<void> _saveDisabled() => ref
      .read(sharedPrefsProvider)
      .setStringList(StorageKeys.wordsDisabled, _disabled.toList());

  Future<void> _saveMastered() => ref
      .read(sharedPrefsProvider)
      .setStringList(StorageKeys.seedMasteredWords, _mastered.toList());

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(wordBankProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('词库管理')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (bank) => ListView(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '改动在下次生成计划时生效（明天）。今天已生成的计划不变。',
                style: TextStyle(fontSize: 14, color: Color(0xFF8D6E63)),
              ),
            ),
            for (final category in bank.categories) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(
                  category.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              for (final word in category.words)
                ListTile(
                  dense: true,
                  title: Text(word.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('停用', style: TextStyle(fontSize: 12)),
                      Switch(
                        key: ValueKey('disabled_${word.wordId}'),
                        value: _disabled.contains(word.wordId),
                        onChanged: (value) {
                          setState(() {
                            if (value) {
                              _disabled.add(word.wordId);
                            } else {
                              _disabled.remove(word.wordId);
                            }
                          });
                          _saveDisabled();
                        },
                      ),
                      const SizedBox(width: 4),
                      const Text('已会', style: TextStyle(fontSize: 12)),
                      Switch(
                        key: ValueKey('mastered_${word.wordId}'),
                        value: _mastered.contains(word.wordId),
                        onChanged: (value) {
                          setState(() {
                            if (value) {
                              _mastered.add(word.wordId);
                            } else {
                              _mastered.remove(word.wordId);
                            }
                          });
                          _saveMastered();
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
```

- [x] **步骤 7：在 `lib/features/settings/settings_screen.dart` 加「词库管理」入口**

顶部加 import：

```dart
import 'package:go_router/go_router.dart';
```

在 `ListView` 的 `const Divider()`（第二个，ARASAAC 署名之前）后插入：

```dart
          ListTile(
            leading: const Icon(Icons.spellcheck, color: Color(0xFF8D6E63)),
            title: const Text('词库管理'),
            subtitle: const Text(
              '停用不相关的词 / 标记已会',
              style: TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/words'),
          ),
          const Divider(),
```

- [x] **步骤 8：在 `lib/app/router.dart` 注册路由**

顶部加 import：

```dart
import '../features/settings/word_bank_screen.dart';
```

在 `/settings` 路由后加：

```dart
    GoRoute(
      path: '/settings/words',
      builder: (ctx, state) => const WordBankScreen(),
    ),
```

- [x] **步骤 9：运行测试验证通过**

运行：`flutter test test/word_bank_screen_test.dart test/today_controller_test.dart -v`
预期：PASS。再运行 `flutter analyze`，预期无问题。

- [x] **步骤 10：Commit**

```bash
git add lib/core/storage/storage_keys.dart lib/features/today/today_controller.dart lib/features/settings/word_bank_screen.dart lib/features/settings/settings_screen.dart lib/app/router.dart test/word_bank_screen_test.dart test/today_controller_test.dart
git commit -m "feat(settings): 词库管理页与停用生效" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 5：首次勾选页按类别分组

**文件：**
- 修改：`lib/features/today/onboarding_view.dart`
- 测试：`test/today_screen_test.dart`

- [x] **步骤 1：在 `test/today_screen_test.dart` 末尾追加失败用例**

顶部 import 区加：

```dart
import 'package:ai4asd/core/storage/storage_keys.dart';
```

`main()` 内追加：

```dart
  testWidgets('勾选页按类别分组：这类都会 / 清空本类', (tester) async {
    final container = await _pumpToday(tester);

    expect(find.text('食物'), findsOneWidget);
    expect(find.text('水果'), findsOneWidget);
    expect(find.text('这类都会'), findsNWidgets(8));
    expect(find.text('清空本类'), findsNWidgets(8));

    // 第 1 个「这类都会」= 食物类 4 词；随后清空本类应把它移除。
    await tester.tap(find.text('这类都会').first);
    await tester.pump();
    await tester.tap(find.text('清空本类').first);
    await tester.pump();
    await tester.tap(find.text('这类都会').first);
    await tester.pump();
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final seeded = container
        .read(sharedPrefsProvider)
        .getStringList(StorageKeys.seedMasteredWords);
    expect(seeded.toSet(), {
      for (final w in testWordBank().ofCategory('food')) w.wordId,
    });
  });
```

（`testWordBank` 已由 `support/test_data.dart` 导入；`sharedPrefsProvider` 已导入。）

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/today_screen_test.dart -v`
预期：FAIL，`Expected: exactly 8 widgets with text "这类都会"`（现在没有分组与快捷按钮）。

- [x] **步骤 3：修改 `lib/features/today/onboarding_view.dart` 的 chips 区**

把 `Expanded` 里的 `SingleChildScrollView` 整块：

```dart
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final word in today.bank.words)
                    FilterChip(
                      label: Text(word.name),
                      selected: _selected.contains(word.wordId),
                      onSelected: (value) {
                        setState(() {
                          if (value) {
                            _selected.add(word.wordId);
                          } else {
                            _selected.remove(word.wordId);
                          }
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
```

替换为：

```dart
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final category in today.bank.categories) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Row(
                        children: [
                          Text(
                            category.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.addAll(
                                category.words.map((w) => w.wordId),
                              );
                            }),
                            child: const Text('这类都会'),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.removeAll(
                                category.words.map((w) => w.wordId),
                              );
                            }),
                            child: const Text('清空本类'),
                          ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final word in category.words)
                          FilterChip(
                            label: Text(word.name),
                            selected: _selected.contains(word.wordId),
                            onSelected: (value) {
                              setState(() {
                                if (value) {
                                  _selected.add(word.wordId);
                                } else {
                                  _selected.remove(word.wordId);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
```

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/today_screen_test.dart -v`
预期：PASS（原有用例 + 新增分组用例）。

- [x] **步骤 5：Commit**

```bash
git add lib/features/today/onboarding_view.dart test/today_screen_test.dart
git commit -m "feat(today): 勾选页按类别分组" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 6：音频生成工具、资源与运行时切换（生成需联网）

**文件：**
- 创建：`tools/gen_tts_audio.py`
- 创建：`tools/gen_sfx.py`
- 创建：`assets/audio/**`（运行工具生成）
- 修改：`pubspec.yaml`
- 修改：`lib/core/audio/audio_assets.dart`
- 修改：`lib/main.dart`
- 测试：`test/word_bank_assets_test.dart`

- [x] **步骤 1：在 `test/word_bank_assets_test.dart` 追加失败用例**

顶部 import 加：

```dart
import 'package:ai4asd/core/audio/audio_assets.dart';
```

`main()` 内追加：

```dart
  test('每个音频可加载，路径与 AudioAssets 一致', () async {
    final bank = await const AssetWordBankRepository().load();
    for (final word in bank.words) {
      expect(AudioAssets.word(word.wordId), word.audio);
      final data = await rootBundle.load(word.audio!);
      expect(data.lengthInBytes, greaterThan(0), reason: word.wordId);
      for (final steps in [1, 2]) {
        final path = AudioAssets.instruction(word.wordId, steps);
        expect(
          (await rootBundle.load(path)).lengthInBytes,
          greaterThan(0),
          reason: path,
        );
      }
    }
    expect(
      (await rootBundle.load(AudioAssets.questionWhatIsThis)).lengthInBytes,
      greaterThan(0),
    );
    for (final path in AudioAssets.praise) {
      expect(
        (await rootBundle.load(path)).lengthInBytes,
        greaterThan(0),
        reason: path,
      );
    }
    for (final path in [
      AudioAssets.correct,
      AudioAssets.incorrect,
      AudioAssets.click,
    ]) {
      expect(
        (await rootBundle.load(path)).lengthInBytes,
        greaterThan(0),
        reason: path,
      );
    }
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/word_bank_assets_test.dart -v`
预期：FAIL，`AudioAssets.word isn't defined`（helper 尚未添加）。

- [x] **步骤 3：创建 `tools/gen_tts_audio.py`**

```python
#!/usr/bin/env python3
"""edge-tts 批量生成音频（规格 §5.1）。

用法（项目根目录）：
    python tools/gen_tts_audio.py            # 只补缺失文件（幂等）
    python tools/gen_tts_audio.py --force    # 全量重生成

依赖：pip install edge-tts==7.3.1（Python >= 3.7）
生成时需联网；产物入库，App 端全离线。
"""
import argparse
import asyncio
import json
import sys
from pathlib import Path

import edge_tts

ROOT = Path(__file__).resolve().parent.parent
WORDS_DIR = ROOT / "assets" / "content" / "words"
AUDIO_DIR = ROOT / "assets" / "audio"

VOICE = "zh-CN-XiaoxiaoNeural"  # 晓晓：温暖自然，全项目主音色
SENTENCE_RATE = "-10%"          # 词音 / 问句 / 指令音：放慢一档
PRAISE_RATE = "+0%"
PRAISE = ["真棒！", "太厉害了！", "好棒呀！", "真聪明！", "说得真好！"]


def load_words():
    """读取词库索引与全部类别文件，返回词条列表。"""
    index = json.loads((WORDS_DIR / "index.json").read_text(encoding="utf-8"))
    words = []
    for category_id in index["categoryIds"]:
        data = json.loads(
            (WORDS_DIR / f"{category_id}.json").read_text(encoding="utf-8")
        )
        words.extend(data["words"])
    return words


def jobs():
    """返回 [(输出路径, 文本, 语速)]；词音只读词名，不读别名。"""
    result = []
    for word in load_words():
        word_id, name = word["wordId"], word["name"]
        result.append((AUDIO_DIR / "words" / f"{word_id}.mp3", name, SENTENCE_RATE))
        result.append(
            (
                AUDIO_DIR / "instructions" / f"{word_id}_1.mp3",
                f"把{name}给妈妈",
                SENTENCE_RATE,
            )
        )
        result.append(
            (
                AUDIO_DIR / "instructions" / f"{word_id}_2.mp3",
                f"先拿{name}，再给妈妈",
                SENTENCE_RATE,
            )
        )
    result.append(
        (AUDIO_DIR / "questions" / "what_is_this.mp3", "这是什么？", SENTENCE_RATE)
    )
    for i, text in enumerate(PRAISE, start=1):
        result.append((AUDIO_DIR / f"praise_{i}.mp3", text, PRAISE_RATE))
    return result


async def synth(path: Path, text: str, rate: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    tts = edge_tts.Communicate(text, voice=VOICE, rate=rate)
    await tts.save(str(path))


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true", help="全量重生成")
    args = parser.parse_args()

    failures = []
    for path, text, rate in jobs():
        if path.exists() and not args.force:
            continue
        try:
            await synth(path, text, rate)
            print(f"已生成 {path.relative_to(ROOT)} ←「{text}」")
            # 串行 + 小间隔，避免被服务端限流（文档 §5.4）。
            await asyncio.sleep(0.3)
        except Exception as exc:  # noqa: BLE001 - 单个失败不中断
            failures.append((path, str(exc)))
            print(f"失败 {path.relative_to(ROOT)}：{exc}", file=sys.stderr)

    if failures:
        print(f"\n共 {len(failures)} 个失败，重跑补齐：", file=sys.stderr)
        for path, err in failures:
            print(f"  {path.name}: {err}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
```

- [x] **步骤 4：创建 `tools/gen_sfx.py`**

```python
#!/usr/bin/env python3
"""用标准库合成音效 WAV（规格 §5.2）。不引入第三方素材，规避授权问题。

用法：python tools/gen_sfx.py
输出：assets/audio/correct.wav / incorrect.wav / click.wav
（44.1kHz、16bit、单声道）
"""
import math
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio"
RATE = 44100


def tone(freq, ms, volume=0.5, decay=True):
    """单音：正弦波 + 线性衰减包络，返回 16bit PCM 小端字节。"""
    frames = bytearray()
    n = int(RATE * ms / 1000)
    for i in range(n):
        t = i / RATE
        env = 1.0 - i / n if decay else 1.0
        sample = int(32767 * volume * env * math.sin(2 * math.pi * freq * t))
        frames += sample.to_bytes(2, "little", signed=True)
    return bytes(frames)


def write_wav(path, *segments):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(segments))


def main():
    # 上扬双音（答对）；柔和低音（答错，不刺耳、不惩罚）；轻点（点按）。
    write_wav(OUT_DIR / "correct.wav", tone(660, 120, 0.5), tone(880, 120, 0.5))
    write_wav(OUT_DIR / "incorrect.wav", tone(220, 200, 0.35))
    write_wav(OUT_DIR / "click.wav", tone(1200, 40, 0.4))
    print(f"已生成音效：{OUT_DIR}")


if __name__ == "__main__":
    main()
```

- [x] **步骤 5：修改 `pubspec.yaml` 的 assets 段**

```yaml
  assets:
    - assets/content/catalog.json
    - assets/content/courses/
    - assets/content/icons/
    - assets/content/words/
    - assets/content/cards/
    - assets/audio/
    - assets/audio/words/
    - assets/audio/instructions/
    - assets/audio/questions/
```

- [x] **步骤 6：生成全部音频（联网）**

运行：

```bash
pip install edge-tts==7.3.1
python tools/gen_tts_audio.py
python tools/gen_sfx.py
```

预期：约 207 个 mp3（67 词音 + 134 条指令音 + 1 问句 + 5 表扬）+ 3 个 wav；失败清单为空、退出码 0。若列出失败文件，重跑 `python tools/gen_tts_audio.py` 补齐。抽查若干文件非空且时长合理（词音 0.5~1.5 秒、指令音 1.5~3 秒）。

- [x] **步骤 7：改写 `lib/core/audio/audio_assets.dart` 的 `AudioAssets` 类**

```dart
/// 音频资源路径常量（assets/audio/ 下）。
///
/// 路径统一带 `assets/` 前缀（与词库 JSON 的 audio 字段一致）；
/// `AudioplayersService` 播放时会去掉前缀转成 assets 根相对 key。
/// 资源缺失时实现静默降级（no-op），不打断训练。
class AudioAssets {
  AudioAssets._();

  static const bgm = 'assets/audio/bgm.mp3';

  static const click = 'assets/audio/click.wav';
  static const correct = 'assets/audio/correct.wav';
  static const incorrect = 'assets/audio/incorrect.wav';

  /// 掌声一期不做（规格 §5.2）：空串 → 播放器静默降级。
  static const applause = '';

  /// 认一认 / 听指令的通用问句音「这是什么？」。
  static const questionWhatIsThis = 'assets/audio/questions/what_is_this.mp3';

  /// 词音（认一认「给提示」的示范音）。
  static String word(String wordId) => 'assets/audio/words/$wordId.mp3';

  /// 听指令题音：steps=1「把X给妈妈」/ steps=2「先拿X，再给妈妈」。
  static String instruction(String wordId, int steps) =>
      'assets/audio/instructions/${wordId}_$steps.mp3';

  /// praiseAudios 表扬语音池（随机抽一条，避免每次相同）。
  static const List<String> praise = [
    'assets/audio/praise_1.mp3',
    'assets/audio/praise_2.mp3',
    'assets/audio/praise_3.mp3',
    'assets/audio/praise_4.mp3',
    'assets/audio/praise_5.mp3',
  ];
}
```

（`audioServiceProvider` 定义保持不变，位于文件末尾。）

- [x] **步骤 8：修改 `lib/main.dart` 切换到 `AudioplayersService`**

把：

```dart
// 切换音频实现时取消下面注释：
// import 'core/audio/audioplayers_service.dart';
import 'core/audio/silent_audio_service.dart';
```

改为：

```dart
import 'core/audio/audioplayers_service.dart';
```

把：

```dart
  // 音频实现：素材未到位用静默实现（所有 play* 调用 no-op 不打断训练）；
  // assets/audio/ 素材补齐后切换为 AudioplayersService()，业务代码零改动。
  final AudioService audio = SilentAudioService();
  // final AudioService audio = AudioplayersService();
```

改为：

```dart
  // 音频实现：素材已入库（第 2 步），运行时由 audioplayers 全离线播放；
  // 资源缺失时 AudioplayersService 内部静默降级，业务代码零改动。
  final AudioService audio = AudioplayersService();
```

- [x] **步骤 9：在 `lib/features/say/say_screen.dart` 用新常量替换字面路径**

把：

```dart
        'questionAudio': 'assets/audio/questions/what_is_this.mp3',
```

改为：

```dart
        'questionAudio': AudioAssets.questionWhatIsThis,
```

- [x] **步骤 10：运行测试验证通过**

运行：`flutter test test/word_bank_assets_test.dart -v`
预期：PASS。再运行 `flutter test`，预期全绿（测试环境仍用静默 audio override，不受 main 切换影响）。

- [x] **步骤 11：人工试听抽查（5 分钟）**

在真机或桌面端跑 `flutter run`，进入认一认点「给提示」应听到词音；完成一次判定应听到正确音 + 表扬音。抽查 3 个字的本音与 1 条两步指令音是否自然、无错读（多音字问题按 `docs/TTS语音接口说明.md` §5.1 的同字数替换法在 `gen_tts_audio.py` 里加 `PRON_WORDS` 覆盖后重生成）。

- [x] **步骤 12：Commit**

```bash
git add tools/gen_tts_audio.py tools/gen_sfx.py assets/audio pubspec.yaml lib/core/audio/audio_assets.dart lib/main.dart lib/features/say/say_screen.dart test/word_bank_assets_test.dart
git commit -m "feat(audio): edge-tts 音频包与音效，切换 AudioplayersService" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 7：删除模板预取防抖（修复「点了没反应」）

**文件：**
- 修改：`lib/features/training/templates/tap_select/tap_select_template.dart`
- 修改：`lib/features/training/templates/listen_tap/listen_tap_template.dart`
- 测试：`test/tap_select_tap_test.dart`

- [x] **步骤 1：编写失败测试 `test/tap_select_tap_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/content_repository.dart';
import 'package:ai4asd/content/models/training_mode.dart';
import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';
import 'package:ai4asd/features/training/engine/session_assembler.dart';
import 'package:ai4asd/features/training/templates/tap_select/tap_select_template.dart';

Future<ProviderContainer> _makeContainer() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  return ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    audioServiceProvider.overrideWithValue(SilentAudioService()),
  ]);
}

CourseRoundSet _pool() => CourseRoundSet(
      courseId: 't',
      categoryId: 't',
      roundPool: [
        for (var i = 0; i < 2; i++)
          TrainingRound.fromJson({
            'templateKey': 'tapSelect',
            'contentKey': 'c',
            'questionString': '哪个是词$i？',
            'questionCards': [
              {'label': '词$i', 'isCorrect': true},
              {'label': '干扰$i'},
            ],
            'answerString': '词$i',
          }),
      ],
    );

/// 直接渲染 tapSelect 模板，跟随引擎状态重建。
class _Host extends ConsumerWidget {
  const _Host();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(roundEngineProvider);
    final engine = ref.read(roundEngineProvider.notifier);
    final round = state.currentRound;
    if (round == null) return const SizedBox.shrink();
    return TapSelectTemplate().build(
      context,
      RoundTemplateArgs(
        round: round,
        engine: engine,
        guard: engine.guardOrNull ?? AnswerGuard(),
        toast: (_) {},
      ),
    );
  }
}

void main() {
  testWidgets('真点卡片：引擎接受并推进（修复模板与引擎双重防抖）', (tester) async {
    final container = await _makeContainer();
    addTearDown(container.dispose);

    final engine = container.read(roundEngineProvider.notifier);
    engine.start(
      pool: _pool(),
      config: const TrainingConfig(
        courseId: 't',
        categoryId: 't',
        mode: TrainingMode.teachEasy,
        selectedContents: ['c'],
        cardCount: 2,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: (_) {},
    );

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: _Host())),
    ));

    await tester.tap(find.text('词0'));
    await tester.pump();

    // 修复前：模板先取锁、引擎再取锁被拒 → answerLocked 恒为 false、回合不动。
    expect(container.read(roundEngineProvider).answerLocked, isTrue);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(container.read(roundEngineProvider).roundIndex, 1);
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/tap_select_tap_test.dart -v`
预期：FAIL，`Expected: <true> Actual: <false>`（answerLocked 为 false，回合未接受提交）。

- [x] **步骤 3：修改 `lib/features/training/templates/tap_select/tap_select_template.dart`**

把 `_onTap`：

```dart
  void _onTap(CardInfo card) {
    final args = widget.args;
    // 2 秒防抖锁：窗口内点击 → toast（对应 enableAnswer + lastClickTime）。
    if (!args.guard.tryAcquire()) {
      args.toast('不要点太快哦，请稍等2秒！');
      return;
    }
    args.engine.submitAnswer(TapAnswer(card));
  }
```

改为：

```dart
  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（引擎 submitAnswer 内部持锁 + toast）。
    // 模板再预取一次 args.guard 会导致同一时间戳的第二次 tryAcquire 必败，
    // 真实点击被静默拒绝（「点了没反应」）。
    widget.args.engine.submitAnswer(TapAnswer(card));
  }
```

- [x] **步骤 4：修改 `lib/features/training/templates/listen_tap/listen_tap_template.dart`**

把 `_onTap`：

```dart
  void _onTap(CardInfo card) {
    final args = widget.args;
    if (!args.guard.tryAcquire()) {
      args.toast('不要点太快哦，请稍等2秒！');
      return;
    }
    args.engine.submitAnswer(TapAnswer(card));
  }
```

改为：

```dart
  void _onTap(CardInfo card) {
    // 防抖唯一由引擎负责（同 tapSelect：模板预取会与引擎二次取锁互斥）。
    widget.args.engine.submitAnswer(TapAnswer(card));
  }
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/tap_select_tap_test.dart -v`
预期：PASS。再运行 `flutter test`，预期全绿。

- [x] **步骤 6：Commit**

```bash
git add lib/features/training/templates/tap_select/tap_select_template.dart lib/features/training/templates/listen_tap/listen_tap_template.dart test/tap_select_tap_test.dart
git commit -m "fix(training): 删除模板预取防抖，点卡片不再被静默拒绝" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 8：认一认改为「引擎接受后落盘」

**文件：**
- 修改：`lib/features/say/say_screen.dart`
- 测试：`test/say_screen_test.dart`

- [x] **步骤 1：在 `test/say_screen_test.dart` 追加失败用例与假音频**

顶部 import 区加：

```dart
import 'package:ai4asd/core/audio/audio_service.dart';
```

把 `_pumpSay` 的签名与 audio override 改为：

```dart
Future<ProviderContainer> _pumpSay(
  WidgetTester tester, {
  required InMemoryRecordStore store,
  SpeechJudge? judge,
  AudioService? audio,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
    speechJudgeProvider.overrideWithValue(judge ?? const ManualSpeechJudge()),
  ]);
```

（其余主体不变。）

在文件末尾追加：

```dart
/// 记录音频调用的假实现（断言题干音 / 词音 / 正误音）。
class _FakeAudio implements AudioService {
  final List<List<String?>> questions = [];
  int correct = 0;
  int incorrect = 0;
  int praise = 0;

  @override
  Future<void> playQuestion(List<String?> assetPaths) async =>
      questions.add(assetPaths);
  @override
  Future<void> playCorrect(String? assetPath) async => correct++;
  @override
  Future<void> playIncorrect(String? assetPath) async => incorrect++;
  @override
  Future<void> playPraise(List<String?> assetPaths) async => praise++;
  @override
  Future<void> playBgm(String? assetPath) async {}
  @override
  Future<void> stopBgm() async {}
  @override
  Future<void> stopQuestion() async {}
  @override
  Future<void> playApplause(String? assetPath) async {}
  @override
  Future<void> playClick(String? assetPath) async {}
  @override
  Future<void> pauseAll() async {}
  @override
  Future<void> resumeAll() async {}
  @override
  Future<void> disposeAll() async {}
}
```

在 `main()` 内追加两条用例：

```dart
  testWidgets('正确反馈窗口内连点第二次：不落第二条记录', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpSay(tester, store: store);

    await tester.tap(find.text('说对了'));
    await tester.pump();
    // 300ms 去抖已过、900ms 锁定未结束：这一下会被引擎锁定拒绝，不得落盘。
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('说对了'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
    expect(container.read(todayProvider).value!.say.cursor, 1);
  });

  testWidgets('给提示播当前词的词音', (tester) async {
    final audio = _FakeAudio();
    await _pumpSay(tester, store: InMemoryRecordStore(), audio: audio);

    await tester.tap(find.text('给提示'));
    await tester.pump();

    expect(audio.questions, isNotEmpty);
    expect(audio.questions.last.first, startsWith('assets/audio/words/'));
  });
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/say_screen_test.dart -v`
预期：新增「连点」用例 FAIL（修复前会落第二条记录）；「给提示」用例此时应 PASS（该行为已存在，作为回归保护）。

- [x] **步骤 3：修改 `lib/features/say/say_screen.dart` 的记录钩子**

把 `_record` 整块：

```dart
  void _record(PromptLevel level) {
    final round = ref.read(roundEngineProvider).currentRound;
    if (round == null) return;
    final wordId = round.extra['wordId']?.toString() ?? '';
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.say.name,
          targetId: wordId,
          promptLevel: level,
          attempts: 1,
          durationMs: now.difference(_shownAt).inMilliseconds,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceSay());
  }
```

替换为：

```dart
  /// 落盘一条认一认记录（wordId / 耗时在提交前捕获，F 会推进回合）。
  void _record(PromptLevel level, String wordId, int durationMs) {
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.say.name,
          targetId: wordId,
          promptLevel: level,
          attempts: 1,
          durationMs: durationMs,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceSay());
  }

  /// 提交家长判定：**引擎接受后**才落盘。
  ///
  /// 提交前先读引擎状态：非作答阶段 / 已锁定（含 F 之外的 900ms 正确反馈窗口）
  /// 一律不落盘；提交后 state 没变化（防抖锁拒绝）也不落盘。
  void _submitPrompt(PromptLevel level) {
    final before = ref.read(roundEngineProvider);
    final wordId = before.currentRound?.extra['wordId']?.toString() ?? '';
    final durationMs = DateTime.now().difference(_shownAt).inMilliseconds;
    if (before.phase != RoundPhase.roundActive || before.answerLocked) {
      // 仍转交引擎（它自己会拒绝），只是不产生记录。
      _engine.submitAnswer(PromptAnswer(level));
      return;
    }
    _engine.submitAnswer(PromptAnswer(level));
    final after = ref.read(roundEngineProvider);
    final accepted = after.answerLocked ||
        after.roundIndex != before.roundIndex ||
        after.phase != before.phase;
    if (accepted) _record(level, wordId, durationMs);
  }
```

- [x] **步骤 4：把 `build` 里模板参数改为传入 `_submitPrompt`**

把：

```dart
            engine: _RecordingEngine(_engine, _record),
```

改为：

```dart
            engine: _RecordingEngine(_engine, _submitPrompt),
```

- [x] **步骤 5：把 `_tryAutoJudge` 末尾的两行改为一次提交**

把：

```dart
    _record(level);
    _engine.submitAnswer(PromptAnswer(level));
```

改为：

```dart
    _submitPrompt(level);
```

- [x] **步骤 6：替换文件末尾的 `_RecordingEngine` 类**

把原类（含其上方的一大段「顺序安全依赖一条不变量……」文档注释）整体替换为：

```dart
/// 记录钩子：把模板提交的家长判定转成 `_submitPrompt`（引擎接受后才落盘）。
/// 引擎不感知记录层，其余载荷原样透传。
class _RecordingEngine implements RoundEngineApi {
  _RecordingEngine(this._inner, this._submitPrompt);

  final RoundEngineApi _inner;
  final void Function(PromptLevel level) _submitPrompt;

  @override
  void submitAnswer(AnswerPayload payload) {
    if (payload is PromptAnswer) {
      _submitPrompt(payload.level);
      return;
    }
    _inner.submitAnswer(payload);
  }

  @override
  void requestHint() => _inner.requestHint();
}
```

- [x] **步骤 7：运行测试验证通过**

运行：`flutter test test/say_screen_test.dart -v`
预期：PASS（原有 5 条 + 新增 2 条）。再运行 `flutter test`，预期全绿——特别是 `today_flow_test`（认一认全流程与重置重做不叠加）与 `say_word_template_test`。

- [x] **步骤 8：Commit**

```bash
git add lib/features/say/say_screen.dart test/say_screen_test.dart
git commit -m "fix(say): 认一认改为引擎接受后落盘，连点不重复记录" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 9：听指令出题纯函数 `buildInstructionSpecs`

**文件：**
- 创建：`lib/core/plan/instruction_specs.dart`
- 测试：`test/instruction_specs_test.dart`

- [x] **步骤 1：编写失败的测试 `test/instruction_specs_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/plan/instruction_specs.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';

Word _w(String id, String category) => Word(
      wordId: id,
      name: id,
      categoryId: category,
      image: 'assets/content/cards/$id.png',
    );

WordBank _bank() => WordBank([
      WordCategory(categoryId: 'food', name: '食物', words: [
        _w('food_0', 'food'),
        _w('food_1', 'food'),
        _w('food_2', 'food'),
      ]),
      WordCategory(categoryId: 'fruit', name: '水果', words: [
        _w('fruit_0', 'fruit'),
        _w('fruit_1', 'fruit'),
        _w('fruit_2', 'fruit'),
      ]),
      WordCategory(categoryId: 'daily', name: '日常用品', words: [
        _w('daily_0', 'daily'),
        _w('daily_1', 'daily'),
      ]),
    ]);

Map<String, WordStatus> _mastered(WordBank bank) => {
      for (final w in bank.words) w.wordId: WordStatus.mastered,
    };

void main() {
  test('词池为空（全未学）→ 无题目', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: {for (final w in bank.words) w.wordId: WordStatus.unlearned},
      sayWordIds: const [],
    );
    expect(specs, isEmpty);
  });

  test('选 5 条目标、不重复', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
    );
    expect(specs.length, 5);
    expect(specs.map((s) => s.word.wordId).toSet().length, 5);
  });

  test('优先不在认一认列表里的词', () {
    final bank = _bank();
    const say = ['food_0', 'food_1', 'food_2', 'fruit_0', 'fruit_1'];
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: say,
    );
    final ids = specs.map((s) => s.word.wordId).toList();
    // 非认一认词共 3 个（fruit_2 / daily_0 / daily_1），必须先被选中。
    expect(ids.take(3).toSet(), {'fruit_2', 'daily_0', 'daily_1'});
  });

  test('干扰项不与目标重复、优先异类、全部带图卡', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
    );
    for (final spec in specs) {
      expect(spec.cards.length, 3);
      expect(
        spec.cards.where((w) => w.wordId == spec.word.wordId).length,
        1,
        reason: '正确卡恰好一张',
      );
      expect(spec.cards.map((w) => w.wordId).toSet().length, 3);
      for (final d in spec.cards.where((w) => w.wordId != spec.word.wordId)) {
        expect(d.image, isNotNull);
        expect(d.categoryId, isNot(spec.word.categoryId),
            reason: '异类候选充足时必须优先异类');
      }
    }
  });

  test('同日确定性：两次调用结果一致', () {
    final bank = _bank();
    List<String> snapshot() => buildInstructionSpecs(
          day: '2026-12-12',
          steps: 1,
          bank: bank,
          wordStatus: _mastered(bank),
          sayWordIds: const [],
        )
            .map((s) =>
                '${s.word.wordId}|${s.cards.map((w) => w.wordId).join(",")}')
            .toList();

    expect(snapshot(), snapshot());
  });

  test('指定 targets 时按给定顺序出题（页面按计划出题）', () {
    final bank = _bank();
    final specs = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['daily_1', 'food_2'],
    );
    expect(specs.map((s) => s.word.wordId), ['daily_1', 'food_2']);
  });

  test('一步：题干与音频', () {
    final bank = _bank();
    final spec = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 1,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['food_0'],
    ).single;
    expect(spec.question, '把food_0给妈妈');
    expect(spec.audio, 'assets/audio/instructions/food_0_1.mp3');
  });

  test('两步：题干与音频换成 _2 版本', () {
    final bank = _bank();
    final spec = buildInstructionSpecs(
      day: '2026-12-12',
      steps: 2,
      bank: bank,
      wordStatus: _mastered(bank),
      sayWordIds: const [],
      targets: const ['food_0'],
    ).single;
    expect(spec.question, '先拿food_0，再给妈妈');
    expect(spec.audio, 'assets/audio/instructions/food_0_2.mp3');
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/instruction_specs_test.dart -v`
预期：FAIL，`instruction_specs.dart not found`。

- [x] **步骤 3：创建 `lib/core/plan/instruction_specs.dart`**

```dart
import 'dart:math' as math;

import '../../content/models/word.dart';
import '../audio/audio_assets.dart';
import '../record/mastery_evaluator.dart';

/// 一条听指令题目（规格 §6.1/§6.2）：目标词、候选卡（含正确项）、
/// 步数、给家长看的题干与题干音。
class InstructionSpec {
  const InstructionSpec({
    required this.word,
    required this.cards,
    required this.steps,
    required this.question,
    required this.audio,
  });

  /// 目标词。
  final Word word;

  /// 展示顺序的候选卡：正确词 + 干扰词（最多 2 个）。
  final List<Word> cards;

  /// 1 一步 / 2 两步。
  final int steps;

  /// 给家长看的题干文本。
  final String question;

  /// 进回合自动播的指令音。
  final String audio;
}

/// 听指令出题（纯函数，规格 §6.1）。
///
/// [targets] 为空：按当日规则选目标——优先「不在认一认列表里」的已掌握词，
/// 再用学习中词补，最后允许与认一认重叠；每组内部按「日期 + wordId」定序，
/// 同日重进不变化。
/// [targets] 非空：按给定目标顺序出题（页面按已存计划出题用，续做不漂移）。
///
/// 干扰项取自听指令词池（已掌握 + 学习中、未停用、带图卡），优先不同类别；
/// 卡片顺序与干扰项都由「日期 + 目标词 id」确定性生成。
List<InstructionSpec> buildInstructionSpecs({
  required String day,
  required int steps,
  required WordBank bank,
  required Map<String, WordStatus> wordStatus,
  required List<String> sayWordIds,
  List<String>? targets,
  int count = 5,
}) {
  final pool = bank.words
      .where((w) =>
          !w.disabled &&
          (wordStatus[w.wordId] == WordStatus.mastered ||
              wordStatus[w.wordId] == WordStatus.learning))
      .toList();
  if (pool.isEmpty) return const [];

  final targetWords = targets != null
      ? _wordsOfIds(bank, targets)
      : _pickTargets(
          day: day,
          pool: pool,
          wordStatus: wordStatus,
          sayWordIds: sayWordIds,
          count: count,
        );

  return [
    for (final word in targetWords)
      _specFor(day: day, word: word, steps: steps, pool: pool),
  ];
}

List<Word> _wordsOfIds(WordBank bank, List<String> ids) {
  final result = <Word>[];
  for (final id in ids) {
    final word = bank.byId(id);
    if (word != null && !word.disabled) result.add(word);
  }
  return result;
}

/// 选目标：已掌握（非认一认）→ 学习中（非认一认）→ 已掌握 → 学习中。
List<Word> _pickTargets({
  required String day,
  required List<Word> pool,
  required Map<String, WordStatus> wordStatus,
  required List<String> sayWordIds,
  required int count,
}) {
  final saySet = sayWordIds.toSet();
  final mastered = pool
      .where((w) => wordStatus[w.wordId] == WordStatus.mastered)
      .toList();
  final learning = pool
      .where((w) => wordStatus[w.wordId] == WordStatus.learning)
      .toList();

  final ordered = <Word>[];
  final used = <String>{};

  void take(List<Word> source, bool Function(Word) where) {
    final candidates = source
        .where((w) => !used.contains(w.wordId) && where(w))
        .toList()
      ..sort((a, b) => _seed('$day:${a.wordId}')
          .compareTo(_seed('$day:${b.wordId}')));
    for (final w in candidates) {
      if (ordered.length >= count) break;
      ordered.add(w);
      used.add(w.wordId);
    }
  }

  take(mastered, (w) => !saySet.contains(w.wordId));
  take(learning, (w) => !saySet.contains(w.wordId));
  take(mastered, (_) => true);
  take(learning, (_) => true);
  return ordered;
}

InstructionSpec _specFor({
  required String day,
  required Word word,
  required int steps,
  required List<Word> pool,
}) {
  final distractors = _pickDistractors(
    pool,
    word,
    math.Random(_seed('$day:${word.wordId}:cards')),
  );
  final cards = [word, ...distractors]
    ..shuffle(math.Random(_seed('$day:${word.wordId}:order')));
  return InstructionSpec(
    word: word,
    cards: cards,
    steps: steps,
    question: steps == 2 ? '先拿${word.name}，再给妈妈' : '把${word.name}给妈妈',
    audio: AudioAssets.instruction(word.wordId, steps),
  );
}

/// 干扰项：优先异类、其次同类，最多 2 个；只取带图卡的词。
List<Word> _pickDistractors(List<Word> pool, Word target, math.Random random) {
  final candidates = pool
      .where((w) =>
          w.wordId != target.wordId &&
          w.image != null &&
          w.image!.isNotEmpty)
      .toList()
    ..shuffle(random);
  final different =
      candidates.where((w) => w.categoryId != target.categoryId);
  final same = candidates.where((w) => w.categoryId == target.categoryId);
  return [...different, ...same].take(2).toList();
}

/// FNV-1a 32 位：跨进程稳定的确定性种子
///（`String.hashCode` 不承诺跨运行一致，不能用）。
int _seed(String text) {
  var hash = 0x811C9DC5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}
```

- [x] **步骤 4：运行测试验证通过**

运行：`flutter test test/instruction_specs_test.dart -v`
预期：PASS（8 个用例）。

- [x] **步骤 5：Commit**

```bash
git add lib/core/plan/instruction_specs.dart test/instruction_specs_test.dart
git commit -m "feat(plan): 听指令出题纯函数" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 10：排课产出听指令任务与 `PlanTask.steps`

**文件：**
- 修改：`lib/core/plan/plan_models.dart`
- 修改：`lib/core/plan/scheduler.dart`
- 测试：`test/plan_engine_test.dart`、`test/today_controller_test.dart`、`test/word_overrides_test.dart`

- [x] **步骤 1：在 `test/plan_engine_test.dart` 更新 `plan()` 辅助函数并追加失败用例**

把 `plan(...)` 辅助函数改为（新增 `instructionSteps` 参数）：

```dart
DailyPlan plan({
  required WordBank b,
  Map<String, WordStatus>? status,
  List<PracticeEvent> recent = const [],
  List<DayCompletion> completions = const [],
  int dayIndex = 1,
  int instructionSteps = 1,
}) =>
    planFor(
      day: '2026-12-12',
      dayIndex: dayIndex,
      child: ChildState(
        tier: 2,
        wordStatus: status ?? statuses(b, WordStatus.unlearned),
      ),
      recent: recent,
      bank: b,
      recentCompletions: completions,
      instructionSteps: instructionSteps,
      rng: math.Random(42),
    );
```

把 `test('每天必有 mand 任务，且只有一个', ...)` 改为：

```dart
  test('每天必有 mand，且都是三件事', () {
    final p = plan(b: bank());
    expect(p.tasks.length, 3);
    expect(p.taskOf(TaskType.mand), isNotNull);
    expect(p.tasks.where((t) => t.type == TaskType.mand).length, 1);
    expect(p.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(p.taskOf(TaskType.mand)!.reinforcers.length, 3);
  });
```

把 `test('空词库 → 不抛错，仍产出 mand，say 为空', ...)` 整个替换为：

```dart
  test('词库非空必产出 instruction；未学词池为空 → 空 items', () {
    final b = bank();
    final p = plan(b: b);
    final task = p.taskOf(TaskType.instruction);
    expect(task, isNotNull);
    expect(task!.steps, 1);
    expect(task.items, isEmpty, reason: '全未学 → 听指令词池为空');
  });

  test('已掌握词进入听指令：5 个目标不重复、来自词池', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered));
    final items = p.taskOf(TaskType.instruction)!.items;
    expect(items.length, 5);
    expect(items.toSet().length, 5);
    expect(items.every((id) => b.byId(id) != null), isTrue);
  });

  test('instructionSteps 透传到 PlanTask.steps', () {
    final b = bank();
    final p = plan(b: b, status: statuses(b, WordStatus.mastered), instructionSteps: 2);
    expect(p.taskOf(TaskType.instruction)!.steps, 2);
  });

  test('空词库 → 不抛错，三件事都在，say / instruction 为空', () {
    final b = WordBank(const []);
    final p = plan(b: b);
    expect(p.tasks.length, 3);
    expect(p.taskOf(TaskType.mand), isNotNull);
    expect(p.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(p.taskOf(TaskType.mand)!.reinforcers.length, 3);
    expect(p.taskOf(TaskType.say), isNotNull);
    expect(p.taskOf(TaskType.say)!.items, isEmpty);
    expect(p.taskOf(TaskType.instruction), isNotNull);
    expect(p.taskOf(TaskType.instruction)!.items, isEmpty);
  });
```

- [x] **步骤 2：在 `test/word_overrides_test.dart` 追加停用词的排课用例**

```dart
  test('停用词不进入排课（say 与 instruction）', () {
    final bank = applyDisabled(testWordBank(), {'food_0'});
    final status = {
      for (final w in bank.words) w.wordId: WordStatus.mastered,
    };
    final plan = planFor(
      day: '2026-12-12',
      dayIndex: 1,
      child: ChildState(tier: 2, wordStatus: status),
      recent: const [],
      bank: bank,
      recentCompletions: const [],
    );
    expect(plan.taskOf(TaskType.say)!.items, isNot(contains('food_0')));
    expect(plan.taskOf(TaskType.instruction)!.items, isNot(contains('food_0')));
  });
```

顶部 import 区补：

```dart
import 'package:ai4asd/core/plan/plan_models.dart';
import 'package:ai4asd/core/plan/scheduler.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
```

- [x] **步骤 3：把 `test/today_controller_test.dart` 的「完成引导」用例改为三件事**

把：

```dart
    expect(state.plan!.tasks.length, 2);
    expect(state.plan!.taskOf(TaskType.say)!.items.length, greaterThanOrEqualTo(1));
    expect(state.plan!.taskOf(TaskType.mand)!.roundTarget, 8);
```

改为：

```dart
    expect(state.plan!.tasks.length, 3);
    expect(state.plan!.taskOf(TaskType.say)!.items.length, greaterThanOrEqualTo(1));
    expect(state.plan!.taskOf(TaskType.mand)!.roundTarget, 8);
    expect(state.plan!.taskOf(TaskType.instruction), isNotNull);
```

- [x] **步骤 4：运行测试验证失败**

运行：`flutter test test/plan_engine_test.dart test/word_overrides_test.dart test/today_controller_test.dart -v`
预期：FAIL，`PlanTask.steps` 不存在 / `instructionSteps` 参数不存在 / instruction 任务为 null。

- [x] **步骤 5：修改 `lib/core/plan/plan_models.dart` 的 `PlanTask`**

构造加字段：

```dart
  const PlanTask({
    required this.type,
    this.items = const [],
    this.targetMinutes = 5,
    this.roundTarget = 0,
    this.reinforcers = const [],
    this.steps = 1,
  });
```

字段区（`reinforcers` 之后）加：

```dart
  /// instruction：指令步数（1 一步 / 2 两步）；其余任务恒为 1。
  final int steps;
```

`fromJson` 加：

```dart
        steps: (json['steps'] as num?)?.toInt() ?? 1,
```

`toJson` 加：

```dart
        'steps': steps,
```

- [x] **步骤 6：修改 `lib/core/plan/scheduler.dart`**

顶部加 import：

```dart
import 'instruction_specs.dart';
```

把 `planFor` 的签名改为（新增 `instructionSteps`）：

```dart
DailyPlan planFor({
  required String day,
  required int dayIndex,
  required ChildState child,
  required List<PracticeEvent> recent,
  required WordBank bank,
  required List<DayCompletion> recentCompletions,
  int instructionSteps = 1,
  math.Random? rng,
}) {
```

把空词库分支的 `return DailyPlan(...)` 改为（补第三件空任务）：

```dart
  if (pool.isEmpty) {
    // 规格 §8 规则 1：mand 雷打不动，词库为空也必须产出当日计划。
    // say / instruction 保留空任务以维持今日页固定渲染三张卡的结构。
    return DailyPlan(
      day: day,
      dayIndex: dayIndex,
      tasks: [
        const PlanTask(type: TaskType.say),
        PlanTask(
          type: TaskType.mand,
          targetMinutes: 5,
          roundTarget: 8,
          reinforcers: _pickReinforcers(child.reinforcers, dayIndex),
        ),
        PlanTask(type: TaskType.instruction, steps: instructionSteps),
      ],
    );
  }
```

把主分支末尾的 `return DailyPlan(...)` 改为（在 `final ordered = _interleaveByCategory(picked);` 之后先算出题，再补第三件）：

```dart
  final ordered = _interleaveByCategory(picked);
  final reinforcers = _pickReinforcers(child.reinforcers, dayIndex);

  // 听指令：目标取「已掌握 + 学习中」词池，与认一认的选词规则相互独立；
  // 当日步数取传入值（默认 1）。
  final instructionSpecs = buildInstructionSpecs(
    day: day,
    steps: instructionSteps,
    bank: bank,
    wordStatus: child.wordStatus,
    sayWordIds: ordered.map((w) => w.wordId).toList(),
  );

  return DailyPlan(
    day: day,
    dayIndex: dayIndex,
    tasks: [
      PlanTask(
        type: TaskType.say,
        items: ordered.map((w) => w.wordId).toList(),
        targetMinutes: 5,
      ),
      PlanTask(
        type: TaskType.mand,
        targetMinutes: 5,
        roundTarget: 8,
        reinforcers: reinforcers,
      ),
      PlanTask(
        type: TaskType.instruction,
        items: instructionSpecs.map((s) => s.word.wordId).toList(),
        targetMinutes: 5,
        steps: instructionSteps,
      ),
    ],
  );
```

同时把 `planFor` 上方文档注释里的「一期只生成 say + mand 两件事；instruction 在二期加入时扩充分支即可。」改为：

```dart
/// 产出当日三件事：say（认一认）+ mand（要哪个）+ instruction（听指令）。
```

- [x] **步骤 7：运行测试验证通过**

运行：`flutter test test/plan_engine_test.dart test/word_overrides_test.dart test/today_controller_test.dart -v`
预期：PASS。

- [x] **步骤 8：运行全量测试，处理连带预期**

运行：`flutter test`
预期：全绿。`today_controller_test` 的重置用例里，`readCompletions(...)['2026-12-12']!.total` 预期要从 `2` 改为 `3`（计划任务数变了），`done` 仍为 `2`（完成判定下一任务才改）。若其他用例因计划变三件事失败，按同样口径修正；本任务不解完成判定。

- [x] **步骤 9：Commit**

```bash
git add lib/core/plan/plan_models.dart lib/core/plan/scheduler.dart test/plan_engine_test.dart test/word_overrides_test.dart test/today_controller_test.dart
git commit -m "feat(plan): 排课产出听指令任务与 steps 字段" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 11：听指令一步（状态、持久化、页面、今日卡）

本任务是「听指令一步」的完整交付物：数据层（`TodayState` / `TodayController`）+ 页面（`/today/instruction`）+ 今日页第三张卡 + 全流程测试更新。

**文件：**
- 修改：`lib/core/storage/storage_keys.dart`
- 修改：`lib/features/today/today_state.dart`
- 修改：`lib/features/today/today_controller.dart`
- 创建：`lib/features/training/widgets/card_order.dart`
- 修改：`lib/features/training/templates/tap_select/tap_select_template.dart`（按 `cardOrder` 渲染）
- 创建：`lib/features/instruction/instruction_screen.dart`
- 修改：`lib/app/router.dart`
- 修改：`lib/features/today/today_screen.dart`
- 测试：`test/instruction_screen_test.dart`、`test/today_controller_test.dart`、`test/today_screen_test.dart`、`test/today_flow_test.dart`

- [x] **步骤 1：编写失败测试 `test/instruction_screen_test.dart`**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ai4asd/content/word_bank_repository.dart';
import 'package:ai4asd/core/audio/audio_assets.dart';
import 'package:ai4asd/core/audio/audio_service.dart';
import 'package:ai4asd/core/audio/silent_audio_service.dart';
import 'package:ai4asd/core/clock.dart';
import 'package:ai4asd/core/record/record_store.dart';
import 'package:ai4asd/core/storage/prefs_service.dart';
import 'package:ai4asd/features/instruction/instruction_screen.dart';
import 'package:ai4asd/features/today/today_controller.dart';
import 'package:ai4asd/features/training/engine/round_engine.dart';

import 'support/test_data.dart';

/// 记录音频调用的假实现（断言指令音 / 正误音 / 表扬）。
class _FakeAudio implements AudioService {
  final List<List<String?>> questions = [];
  int correct = 0;
  int incorrect = 0;
  int praise = 0;

  @override
  Future<void> playQuestion(List<String?> assetPaths) async =>
      questions.add(assetPaths);
  @override
  Future<void> playCorrect(String? assetPath) async => correct++;
  @override
  Future<void> playIncorrect(String? assetPath) async => incorrect++;
  @override
  Future<void> playPraise(List<String?> assetPaths) async => praise++;
  @override
  Future<void> playBgm(String? assetPath) async {}
  @override
  Future<void> stopBgm() async {}
  @override
  Future<void> stopQuestion() async {}
  @override
  Future<void> playApplause(String? assetPath) async {}
  @override
  Future<void> playClick(String? assetPath) async {}
  @override
  Future<void> pauseAll() async {}
  @override
  Future<void> resumeAll() async {}
  @override
  Future<void> disposeAll() async {}
}

Future<ProviderContainer> _pumpInstruction(
  WidgetTester tester, {
  required InMemoryRecordStore store,
  AudioService? audio,
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = PrefsService(await SharedPreferences.getInstance());
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    recordStoreProvider.overrideWithValue(store),
    wordBankRepositoryProvider.overrideWithValue(const FakeWordBankRepository()),
    audioServiceProvider.overrideWithValue(audio ?? SilentAudioService()),
    nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
  ]);
  addTearDown(container.dispose);

  // 全部勾为已会：听指令词池非空（20 词 → 5 条目标）。
  await container.read(todayProvider.future);
  await container.read(todayProvider.notifier).completeOnboarding(
        {for (final w in testWordBank().words) w.wordId},
      );

  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: InstructionScreen()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return container;
}

String _targetName(ProviderContainer container, int index) {
  final today = container.read(todayProvider).value!;
  final id = today.instructionItemIds[index];
  return today.bank.byId(id)!.name;
}

void main() {
  testWidgets('一次点对 → P；进回合播指令音', (tester) async {
    final store = InMemoryRecordStore();
    final audio = _FakeAudio();
    final container = await _pumpInstruction(tester, store: store, audio: audio);

    expect(find.text('第 1/5 条'), findsOneWidget);
    expect(audio.questions, isNotEmpty);
    expect(
      audio.questions.last.single,
      AudioAssets.instruction(
        container.read(todayProvider).value!.instructionItemIds.first,
        1,
      ),
    );

    await tester.tap(find.text(_targetName(container, 0)));
    await tester.pump();
    expect(audio.correct, 1);
    expect(audio.praise, 1);
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
    final event = store.events.single;
    expect(event.taskType, 'instruction');
    expect(event.promptLevel.code, 'P');
    expect(event.attempts, 1);
    expect(container.read(todayProvider).value!.instruction.cursor, 1);
  });

  testWidgets('点错后点对 → E，attempts=2', (tester) async {
    final store = InMemoryRecordStore();
    final audio = _FakeAudio();
    final container =
        await _pumpInstruction(tester, store: store, audio: audio);

    final round = container.read(roundEngineProvider).currentRound!;
    final wrong = round.questionCards.firstWhere((c) => !c.isCorrect).label;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;

    await tester.tap(find.text(wrong));
    await tester.pump();
    expect(audio.incorrect, 1);
    expect(store.events, isEmpty, reason: '点错不落记录');
    // 答错反馈 700ms + 2 秒防抖窗口。
    await tester.pump(const Duration(milliseconds: 2200));

    await tester.tap(find.text(right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
    expect(store.events.single.attempts, 2);
  });

  testWidgets('给提示后点对 → E', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('给提示'));
    await tester.pump();
    await tester.tap(find.text(_targetName(container, 0)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
  });

  testWidgets('「没说」→ F 并跳下一条', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('没说'));
    await tester.pump();

    expect(store.events.single.promptLevel.code, 'F');
    expect(store.events.single.skipped, isTrue);
    expect(container.read(todayProvider).value!.instruction.cursor, 1);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('第 2/5 条'), findsOneWidget);
  });

  testWidgets('正确反馈窗口内再点一次：不落第二条记录', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text(_targetName(container, 0)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(_targetName(container, 0)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.length, 1);
  });

  testWidgets('中途退出再进从下一条续做', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text(_targetName(container, i)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
    }
    expect(container.read(todayProvider).value!.instruction.cursor, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: InstructionScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('第 3/5 条'), findsOneWidget);
  });

  testWidgets('今天跳过：记 skipped，不写记录，任务算结束', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    await tester.tap(find.text('今天跳过'));
    await tester.pump();

    expect(find.text('今天先跳过，明天再试'), findsOneWidget);
    final state = container.read(todayProvider).value!;
    expect(state.instruction.skipped, isTrue);
    expect(state.instruction.finished, isTrue);
    expect(store.events, isEmpty);
  });

  testWidgets('全部 5 条走完 → 完成页', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(tester, store: store);

    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text(_targetName(container, i)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
    }

    expect(find.text('听指令完成！'), findsOneWidget);
    expect(store.events.length, 5);
    expect(container.read(todayProvider).value!.instruction.done, isTrue);
  });
}
```

- [x] **步骤 2：在 `test/today_controller_test.dart` 追加听指令进度用例，并把重置用例改成三件事**

在 `main()` 内追加：

```dart
  test('听指令：逐条推进，走完即完成；跳过也算结束', () async {
    final container = await makeContainer();
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding(
          {for (final w in testWordBank().words) w.wordId},
        );

    final total = container.read(todayProvider).value!.instructionItemCount;
    expect(total, 5);
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceInstruction();
    }
    var state = container.read(todayProvider).value!;
    expect(state.instruction.cursor, total);
    expect(state.instruction.done, isTrue);

    final container2 = await makeContainer();
    await container2.read(todayProvider.future);
    await container2.read(todayProvider.notifier).completeOnboarding(
          {for (final w in testWordBank().words) w.wordId},
        );
    await container2.read(todayProvider.notifier).skipInstruction();
    state = container2.read(todayProvider).value!;
    expect(state.instruction.skipped, isTrue);
    expect(state.instruction.finished, isTrue);
  });
```

在「重置今日计划」用例里，把：

```dart
    // 做完两件事：认一认走满 + 要哪个 8 轮。
    for (var i = 0; i < state.sayWordCount; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final log = <MandRoundLog>[];
    for (var i = 0; i < state.mandRoundTarget; i++) {
      log.add(MandRoundLog(level: PromptLevel.p, ts: '2026-12-12T11:00:0$i.000'));
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const []);
    }
    expect(container.read(todayProvider).value!.isComplete, isTrue);
    expect(readCompletions(container)['2026-12-12']!.done, 2);
```

改为：

```dart
    // 做完三件事：认一认走满 + 要哪个 8 轮 + 听指令完成。
    for (var i = 0; i < state.sayWordCount; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    final log = <MandRoundLog>[];
    for (var i = 0; i < state.mandRoundTarget; i++) {
      log.add(MandRoundLog(level: PromptLevel.p, ts: '2026-12-12T11:00:0$i.000'));
      await container
          .read(todayProvider.notifier)
          .recordMandRound(List.of(log), const []);
    }
    await container.read(todayProvider.notifier).completeInstruction();
    expect(container.read(todayProvider).value!.isComplete, isTrue);
    expect(readCompletions(container)['2026-12-12']!.done, 3);
```

把：

```dart
    expect(state.mand.skipped, isFalse);
    expect(state.mandLog, isEmpty);
    expect(state.mandReinforcers, isEmpty);
    expect(state.isComplete, isFalse, reason: '两件事重新可做');
```

改为：

```dart
    expect(state.mand.skipped, isFalse);
    expect(state.mandLog, isEmpty);
    expect(state.mandReinforcers, isEmpty);
    expect(state.instruction.done, isFalse);
    expect(state.instruction.skipped, isFalse);
    expect(state.instruction.cursor, 0);
    expect(state.isComplete, isFalse, reason: '三件事重新可做');
```

（`readCompletions(container)['2026-12-12']!.total` 已在任务 10 改为 `3`，本任务无需再动；这里只保留 `done` 为 0 的断言。）

- [x] **步骤 3：运行测试验证失败**

运行：`flutter test test/instruction_screen_test.dart test/today_controller_test.dart -v`
预期：FAIL，`instruction_screen.dart not found` / `advanceInstruction isn't defined` / `TodayState.instruction` 不存在。

- [x] **步骤 4：在 `lib/core/storage/storage_keys.dart` 加键**

在 `settings.tier` 区后加：

```dart
  // ---- settings.instructionSteps ----
  /// 听指令当前步数（1 一步 / 2 两步），只在生成新计划时改写。
  static const settingsInstructionSteps = 'settings.instructionSteps';
```

在 `today.*` 区末尾加：

```dart
  static const todayInstructionCursor = 'today.instructionCursor';
  static const todayInstructionDone = 'today.instructionDone';
  static const todayInstructionSkipped = 'today.instructionSkipped';
```

- [x] **步骤 5：修改 `lib/features/today/today_state.dart`**

构造加参数（`say` 之后）：

```dart
    this.instruction = const TaskProgress(),
```

字段区加：

```dart
  final TaskProgress instruction;
```

getter 区加：

```dart
  /// 听指令的目标词 id（来自当日计划，顺序即出题顺序）。
  List<String> get instructionItemIds =>
      plan?.taskOf(TaskType.instruction)?.items ?? const <String>[];

  int get instructionItemCount => instructionItemIds.length;

  /// 听指令步数（1 一步 / 2 两步）。
  int get instructionSteps => plan?.taskOf(TaskType.instruction)?.steps ?? 1;

  /// 某个计划任务的进度。
  TaskProgress progressOf(TaskType type) => switch (type) {
        TaskType.say => say,
        TaskType.mand => mand,
        TaskType.instruction => instruction,
      };
```

把：

```dart
  /// 已完成/已跳过的任务数（跳过不计失败）。
  int get completedCount =>
      (say.finished ? 1 : 0) + (mand.finished ? 1 : 0);

  int get plannedCount => plan?.tasks.length ?? 0;

  /// 今日是否收工（所有任务完成或跳过）。
  bool get isComplete =>
      plan != null && say.finished && mand.finished;
```

改为：

```dart
  /// 已完成/已跳过的任务数（跳过不计失败；按计划任务逐一统计，
  /// 旧版两件事计划不会把不存在的 instruction 算进来）。
  int get completedCount =>
      plan?.tasks.where((t) => progressOf(t.type).finished).length ?? 0;

  int get plannedCount => plan?.tasks.length ?? 0;

  /// 今日是否收工（计划内所有任务结束——完成或跳过）。
  bool get isComplete =>
      plan != null && plan!.tasks.every((t) => progressOf(t.type).finished);
```

`copyWith` 加 `TaskProgress? instruction` 参数与：

```dart
        instruction: instruction ?? this.instruction,
```

- [x] **步骤 6：修改 `lib/features/today/today_controller.dart`**

顶部 import 区补 `PracticeEvent`（`_generatePlan` 签名要用）：

```dart
import '../../core/record/practice_event.dart';
```

在 `_load` 里把计划生成改为走新的 `_generatePlan`（同时补 instruction 进度）：

```dart
    var plan = _readSavedPlan(prefs, day);
    if (plan == null) {
      plan = await _generatePlan(
        day: day,
        dayIndex: dayIndex,
        bank: bank,
        statuses: statuses,
        recent: events,
        reinforcers: reinforcers,
      );
      await _resetTodayKeys(prefs, plan);
      await _writeCompletion(prefs, plan, 0);
    }
```

把 `_load` 末尾的 `return TodayState(...)` 里，`mand:` 之后加：

```dart
      instruction: TaskProgress(
        done: prefs.getBool(StorageKeys.todayInstructionDone),
        skipped: prefs.getBool(StorageKeys.todayInstructionSkipped),
        cursor: prefs.getInt(StorageKeys.todayInstructionCursor),
      ),
```

`completeOnboarding` 里把 `final plan = planFor(...)` 整段改为：

```dart
    final plan = await _generatePlan(
      day: s.day,
      dayIndex: 1,
      bank: s.bank,
      statuses: statuses,
      recent: s.recentEvents,
      reinforcers: s.reinforcers,
    );
```

在 `resetToday` 之前（`setMandReinforcers` 之后）加三个方法：

```dart
  /// 听指令判定一次：游标 +1；走完自动置完成。
  Future<void> advanceInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final total = s.instructionItemCount;
    final cursor = math.min(s.instruction.cursor + 1, total);
    final instruction = s.instruction.copyWith(
      cursor: cursor,
      done: s.instruction.done || cursor >= total,
    );
    final next = s.copyWith(instruction: instruction);
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setInt(StorageKeys.todayInstructionCursor, cursor);
    if (instruction.done) {
      await prefs.setBool(StorageKeys.todayInstructionDone, true);
    }
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  Future<void> completeInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null || s.instruction.done) return;
    final next = s.copyWith(
      instruction: s.instruction.copyWith(done: true),
    );
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayInstructionDone, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }

  /// 跳过顺延：当天不做听指令，不计失败（算今日任务结束）。
  Future<void> skipInstruction() async {
    final s = state.value;
    if (s == null || s.plan == null) return;
    final next = s.copyWith(
      instruction: s.instruction.copyWith(skipped: true),
    );
    state = AsyncData(next);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(StorageKeys.todayInstructionSkipped, true);
    await _writeCompletion(prefs, s.plan!, next.completedCount);
  }
```

把 `_clearTodayProgress` 改为（补听指令三个键）：

```dart
  /// 清空今日进度键（两条重置路径共用：跨天重排与手动重置）。
  Future<void> _clearTodayProgress(PrefsService prefs) async {
    await prefs.setInt(StorageKeys.todaySayCursor, 0);
    await prefs.setBool(StorageKeys.todaySayDone, false);
    await prefs.setBool(StorageKeys.todayMandDone, false);
    await prefs.setBool(StorageKeys.todayMandSkipped, false);
    await prefs.setString(StorageKeys.todayMandLog, '[]');
    await prefs.setStringList(StorageKeys.todayMandReinforcers, const []);
    await prefs.setInt(StorageKeys.todayInstructionCursor, 0);
    await prefs.setBool(StorageKeys.todayInstructionDone, false);
    await prefs.setBool(StorageKeys.todayInstructionSkipped, false);
  }
```

在「---- 持久化辅助 ----」区加 `_generatePlan`：

```dart
  /// 生成当日计划（引导完成与跨天重排共用）。
  ///
  /// 听指令步数：读 prefs 当前值传给排课，并把排课结果的 steps 写回
  /// （升级/回退只在生成计划时发生，当天已存的计划不重排）。
  Future<DailyPlan> _generatePlan({
    required String day,
    required int dayIndex,
    required WordBank bank,
    required Map<String, WordStatus> statuses,
    required List<PracticeEvent> recent,
    required List<Reinforcer> reinforcers,
  }) async {
    final prefs = ref.read(sharedPrefsProvider);
    final currentSteps =
        prefs.getInt(StorageKeys.settingsInstructionSteps, fallback: 1);
    final plan = planFor(
      day: day,
      dayIndex: dayIndex,
      child: ChildState(
        tier: prefs.getInt(StorageKeys.settingsTier, fallback: 2),
        wordStatus: statuses,
        reinforcers: reinforcers,
      ),
      recent: recent,
      bank: bank,
      recentCompletions: _readCompletions(prefs),
      instructionSteps: currentSteps,
    );
    await prefs.setInt(
      StorageKeys.settingsInstructionSteps,
      plan.taskOf(TaskType.instruction)?.steps ?? currentSteps,
    );
    return plan;
  }
```

- [x] **步骤 7：创建 `lib/features/training/widgets/card_order.dart`**

```dart
import '../../../content/models/card_info.dart';
import '../../../content/models/training_round.dart';

/// 按 `round.extra['cardOrder']`（label 列表）还原候选卡展示顺序。
///
/// `SessionAssembler` 在按 cardCount 采样后会对候选卡洗牌；听指令要求
/// 「卡片顺序按日期 + 目标词确定性」，因此出题方把展示顺序写进 cardOrder，
/// 由模板还原。未提供 cardOrder 的回合（自由练习）保持原顺序。
List<CardInfo> orderedCards(TrainingRound round) {
  final raw = round.extra['cardOrder'];
  if (raw is! List || raw.isEmpty) return round.questionCards;
  final order = raw.map((e) => e.toString()).toList();
  final cards = [...round.questionCards];
  int rank(CardInfo card) {
    final index = order.indexOf(card.label);
    return index < 0 ? order.length : index;
  }

  cards.sort((a, b) => rank(a).compareTo(rank(b)));
  return cards;
}
```

- [x] **步骤 8：修改 `lib/features/training/templates/tap_select/tap_select_template.dart` 渲染顺序**

顶部加 import：

```dart
import '../../widgets/card_order.dart';
```

把：

```dart
              for (final card in round.questionCards)
                _AnswerCard(
```

改为：

```dart
              for (final card in orderedCards(round))
                _AnswerCard(
```

- [x] **步骤 9：创建 `lib/features/instruction/instruction_screen.dart`**

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../content/models/training_mode.dart';
import '../../content/models/training_round.dart';
import '../../core/audio/audio_assets.dart';
import '../../core/plan/instruction_specs.dart';
import '../../core/plan/plan_models.dart';
import '../../core/record/practice_event.dart';
import '../../core/record/record_store.dart';
import '../../core/speech/prompt_level.dart';
import '../today/today_controller.dart';
import '../today/today_state.dart';
import '../training/engine/answer_guard.dart';
import '../training/engine/answer_payload.dart';
import '../training/engine/judging.dart';
import '../training/engine/round_callbacks.dart';
import '../training/engine/round_engine.dart';
import '../training/engine/round_engine_state.dart';
import '../training/engine/session_assembler.dart';
import '../training/templates/tap_select/tap_select_template.dart';

/// 听指令任务页（规格 §6）：屏幕一步（两步在序列模板任务接入），
/// 家长条判 P/E/F，游标续做，整任务可跳过。
class InstructionScreen extends ConsumerStatefulWidget {
  const InstructionScreen({super.key});

  @override
  ConsumerState<InstructionScreen> createState() => _InstructionScreenState();
}

class _InstructionScreenState extends ConsumerState<InstructionScreen> {
  static final AnswerGuard _fallbackGuard = AnswerGuard();

  bool _started = false;
  bool _alreadyDone = false;
  bool _completedMarked = false;
  bool _skipped = false;
  String _day = '';
  int _startCursor = 0;
  int _total = 0;
  DateTime _shownAt = DateTime.now();
  int _lastRoundIndex = -1;

  /// 引擎通知器缓存：dispose 时不能再用 ref（Riverpod 在组件卸载后禁用 ref），
  /// 因此 initState 取好后由 [dispose] 直接停引擎。
  late final RoundEngine _sessionEngine;

  RoundEngine get _engine => _sessionEngine;

  @override
  void initState() {
    super.initState();
    _sessionEngine = ref.read(roundEngineProvider.notifier);
  }

  @override
  void dispose() {
    // 非按钮退出（系统返回/手势/路由替换）不会经过 _exit：这里兜底停引擎，
    // 否则旧的 feedback/light 计时器会在下次进入的新会话中推进回合。
    _sessionEngine.exitSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(todayProvider);
    final engineState = ref.watch(roundEngineProvider);

    ref.listen<int>(
      roundEngineProvider.select((s) => s.roundIndex),
      (previous, next) {
        if (next != _lastRoundIndex) {
          _lastRoundIndex = next;
          _shownAt = DateTime.now();
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _exit),
        title: const Text('听指令'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Text(
                _progressText(engineState),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (today) {
          if (!_started && !_alreadyDone) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _startOnce(today);
            });
          }
          if (_skipped) {
            return _InstructionFinishedView(
              total: _total == 0 ? today.instructionItemCount : _total,
              skipped: true,
              onBack: _exit,
            );
          }
          if (_alreadyDone ||
              (_started &&
                  engineState.phase == RoundPhase.sessionFinished)) {
            _markCompleteOnce();
            return _InstructionFinishedView(
              total: _total == 0 ? today.instructionItemCount : _total,
              skipped: false,
              onBack: _exit,
            );
          }
          if (!_started) {
            return const Center(child: CircularProgressIndicator());
          }
          final round = engineState.currentRound;
          if (round == null) {
            return const Center(child: Text('回合数据缺失'));
          }
          final args = RoundTemplateArgs(
            round: round,
            engine: _RecordingEngine(_engine, _submitAnswer),
            guard: _engine.guardOrNull ?? _fallbackGuard,
            toast: _toast,
            hintVisible: engineState.hintVisible,
          );
          final done = _startCursor + engineState.roundIndex;
          return Column(
            children: [
              LinearProgressIndicator(
                value: _total == 0 ? 0 : done / _total,
                minHeight: 6,
              ),
              Expanded(
                child: IgnorePointer(
                  ignoring: engineState.phase != RoundPhase.roundActive ||
                      engineState.answerLocked,
                  child: const TapSelectTemplate().build(context, args),
                ),
              ),
              _ParentBar(
                onHint: _requestHint,
                onNoAnswer: () =>
                    _submitAnswer(const PromptAnswer(PromptLevel.f)),
                onSkip: _skipTask,
              ),
            ],
          );
        },
      ),
    );
  }

  String _progressText(RoundEngineState state) {
    if (!_started || _total == 0) return '';
    final index = (_startCursor + state.roundIndex + 1).clamp(1, _total);
    return '第 $index/$_total 条';
  }

  void _startOnce(TodayState today) {
    if (!mounted || _started || _alreadyDone) return;
    if (today.plan == null) {
      Navigator.of(context).maybePop();
      return;
    }
    _started = true;
    _day = today.day;
    _total = today.instructionItemCount;
    _startCursor = today.instruction.cursor.clamp(0, _total);
    if (today.instruction.finished || _startCursor >= _total) {
      setState(() {
        _started = false;
        _alreadyDone = true;
        _skipped = today.instruction.skipped;
      });
      if (!today.instruction.finished) {
        unawaited(ref.read(todayProvider.notifier).completeInstruction());
      }
      return;
    }

    final remaining = today.instructionItemIds.sublist(_startCursor);
    final specs = buildInstructionSpecs(
      day: _day,
      steps: today.instructionSteps,
      bank: today.bank,
      wordStatus: today.wordStatus,
      sayWordIds: today.sayWords.map((w) => w.wordId).toList(),
      targets: remaining,
    );
    final rounds = [for (final spec in specs) _roundOf(spec)];
    if (rounds.isEmpty) {
      // 目标词在词库中找不到（词库被替换等）：视为完成，避免卡死。
      setState(() {
        _started = false;
        _alreadyDone = true;
      });
      unawaited(ref.read(todayProvider.notifier).completeInstruction());
      return;
    }
    _engine.start(
      pool: CourseRoundSet(
        courseId: 'today-instruction',
        categoryId: 'today',
        roundPool: rounds,
      ),
      config: const TrainingConfig(
        courseId: 'today-instruction',
        categoryId: 'today',
        mode: TrainingMode.teachEasy,
        selectedContents: ['instruction'],
        // 4 = 两步指令的 3 物品卡 + 妈妈卡（教学模式会按 cardCount 采样并
        // 洗牌，展示顺序由回合 extra.cardOrder 还原）。
        cardCount: 4,
      ),
      settingSaved: true,
      lightFeedback: true,
      toast: _toast,
    );
    _shownAt = DateTime.now();
    _lastRoundIndex = 0;
  }

  TrainingRound _roundOf(InstructionSpec spec) {
    final cards = <Map<String, dynamic>>[
      for (final word in spec.cards)
        {
          'label': word.name,
          'url': word.image,
          'isCorrect': word.wordId == spec.word.wordId,
        },
    ];
    return TrainingRound.fromJson({
      'templateKey': 'tapSelect',
      'contentKey': 'instruction',
      'questionString': spec.question,
      'questionAudio': spec.audio,
      'answerString': spec.word.name,
      'questionCards': cards,
      'cardOrder': [for (final card in cards) card['label']],
      'wordId': spec.word.wordId,
    });
  }

  /// 提交一次作答：**引擎接受后**才落盘（规格 §6.4）。
  ///
  /// - 提交前捕获 wordId / 点错次数 / 耗时（F 会推进回合，提交后取不到）；
  /// - P/E 判定取提交前的 wrongAttemptsInRound 与 hintVisible；
  /// - 被防抖或锁定拒绝的提交不产生记录。
  void _submitAnswer(AnswerPayload payload) {
    final before = ref.read(roundEngineProvider);
    final wordId = before.currentRound?.extra['wordId']?.toString() ?? '';
    final attempts = before.wrongAttemptsInRound + 1;
    final durationMs = DateTime.now().difference(_shownAt).inMilliseconds;
    if (before.phase != RoundPhase.roundActive || before.answerLocked) {
      _engine.submitAnswer(payload);
      return;
    }
    _engine.submitAnswer(payload);
    final after = ref.read(roundEngineProvider);
    final accepted = after.answerLocked ||
        after.roundIndex != before.roundIndex ||
        after.phase != before.phase;
    if (!accepted) return;
    if (payload is PromptAnswer) {
      // 家长条：F（没说）直接落盘并跳过；P/E 防御性保留。
      _record(payload.level, wordId, attempts, durationMs);
      return;
    }
    // 选择题作答：只有判对才落盘；点错不落，attempts 已按提交前次数算好。
    if (after.lastVerdict != VerdictKind.correct) return;
    final level = before.wrongAttemptsInRound > 0 || before.hintVisible
        ? PromptLevel.e
        : PromptLevel.p;
    _record(level, wordId, attempts, durationMs);
  }

  void _record(PromptLevel level, String wordId, int attempts, int durationMs) {
    final now = DateTime.now();
    unawaited(ref.read(recordStoreProvider).append(PracticeEvent(
          ts: now.toIso8601String(),
          day: _day,
          taskType: TaskType.instruction.name,
          targetId: wordId,
          promptLevel: level,
          attempts: attempts,
          durationMs: durationMs,
          skipped: level == PromptLevel.f,
        )));
    unawaited(ref.read(todayProvider.notifier).advanceInstruction());
  }

  /// 「给提示」：引擎高亮正确卡 + 重播指令音。
  void _requestHint() {
    if (ref.read(roundEngineProvider).answerLocked) return;
    _engine.requestHint();
    final round = ref.read(roundEngineProvider).currentRound;
    if (round != null && round.questionAudios.isNotEmpty) {
      unawaited(
        ref.read(audioServiceProvider).playQuestion(round.questionAudios),
      );
    }
  }

  void _skipTask() {
    if (_skipped) return;
    setState(() => _skipped = true);
    _engine.exitSession();
    unawaited(ref.read(todayProvider.notifier).skipInstruction());
  }

  void _markCompleteOnce() {
    if (_completedMarked) return;
    _completedMarked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(todayProvider.notifier).completeInstruction());
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _exit() {
    _engine.exitSession();
    Navigator.of(context).maybePop();
  }
}

/// 作答钩子：模板提交统一走 `_submitAnswer`（引擎接受后落盘）。
class _RecordingEngine implements RoundEngineApi {
  _RecordingEngine(this._inner, this._submit);

  final RoundEngineApi _inner;
  final void Function(AnswerPayload payload) _submit;

  @override
  void submitAnswer(AnswerPayload payload) => _submit(payload);

  @override
  void requestHint() => _inner.requestHint();
}

/// 家长条：给提示 / 没说（记 F）/ 今天跳过（整任务）。
class _ParentBar extends StatelessWidget {
  const _ParentBar({
    required this.onHint,
    required this.onNoAnswer,
    required this.onSkip,
  });

  final VoidCallback onHint;
  final VoidCallback onNoAnswer;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: onHint,
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('给提示'),
          ),
          FilledButton(
            onPressed: onNoAnswer,
            child: const Text('没说'),
          ),
          TextButton(
            onPressed: onSkip,
            child: const Text('今天跳过'),
          ),
        ],
      ),
    );
  }
}

class _InstructionFinishedView extends StatelessWidget {
  const _InstructionFinishedView({
    required this.total,
    required this.skipped,
    required this.onBack,
  });

  final int total;
  final bool skipped;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            skipped ? Icons.skip_next : Icons.star,
            size: 90,
            color: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 16),
          Text(
            skipped ? '今天先跳过，明天再试' : '听指令完成！',
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (!skipped) Text('今天听了 $total 个指令。'),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onBack,
            child: const Text('返回今日计划'),
          ),
        ],
      ),
    );
  }
}
```

- [x] **步骤 10：在 `lib/app/router.dart` 注册路由**

顶部加 import：

```dart
import '../features/instruction/instruction_screen.dart';
```

在 `/today/mand` 后加：

```dart
    GoRoute(
      path: '/today/instruction',
      builder: (ctx, state) => const InstructionScreen(),
    ),
```

- [x] **步骤 11：修改 `lib/features/today/today_screen.dart` 的 `_TodayBody`**

顶部加 import：

```dart
import '../../core/plan/plan_models.dart';
```

把 `_TodayBody.build` 整体替换为：

```dart
  @override
  Widget build(BuildContext context) {
    final plan = today.plan!;
    final sayCursor = today.say.cursor;
    final mandRounds = today.mandLog.length;

    final cards = <Widget>[
      _TaskCard(
        index: 1,
        title: '认一认',
        subtitle: '${today.sayWordCount} 个词 · 约 5 分钟',
        status: today.say.done
            ? '已完成'
            : sayCursor > 0
            ? '进行中 $sayCursor/${today.sayWordCount}'
            : '未开始',
        finished: today.say.finished,
        onTap: () => context.push('/today/say'),
      ),
      _TaskCard(
        index: 2,
        title: '要哪个',
        subtitle: '${today.mandRoundTarget} 轮 · 约 5 分钟',
        status: today.mand.done
            ? '已完成'
            : today.mand.skipped
            ? '已跳过'
            : mandRounds > 0
            ? '进行中 $mandRounds/${today.mandRoundTarget}'
            : '未开始',
        finished: today.mand.finished,
        onTap: () => context.push('/today/mand'),
      ),
      // 旧版当天计划（2 件事）保持原样：计划里没有 instruction 就不显示。
      if (plan.taskOf(TaskType.instruction) != null)
        _TaskCard(
          index: 3,
          title: '听指令',
          subtitle: '${today.instructionItemCount} 个指令 · 约 5 分钟',
          status: today.instruction.done
              ? '已完成'
              : today.instruction.skipped
              ? '已跳过'
              : today.instruction.cursor > 0
              ? '进行中 ${today.instruction.cursor}/${today.instructionItemCount}'
              : '未开始',
          finished: today.instruction.finished,
          onTap: () => context.push('/today/instruction'),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '第 ${today.dayIndex} 天 · 今日${plan.tasks.length}件事',
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            '约 ${plan.totalMinutes} 分钟 · 做完就收工',
            style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 宽窗口三张卡横排；窄窗口（手机竖屏）纵向排列可滚动。
                if (constraints.maxWidth >= 700) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 20),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  );
                }
                return ListView(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      SizedBox(height: 220, child: cards[i]),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
```

- [x] **步骤 12：更新 `test/today_screen_test.dart`**

「首次使用显示引导，勾选后进入今日计划」里加：

```dart
    expect(find.text('听指令'), findsOneWidget);
```

把「两件事完成 → 今日完成页」整个用例替换为：

```dart
  testWidgets('三件事完成 → 今日完成页', (tester) async {
    final container = await _pumpToday(tester);
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    final total = container.read(todayProvider).value!.sayWordCount;
    for (var i = 0; i < total; i++) {
      await container.read(todayProvider.notifier).advanceSay();
    }
    await container.read(todayProvider.notifier).completeMand();
    await container.read(todayProvider.notifier).completeInstruction();
    await tester.pumpAndSettle();

    expect(find.text('今天完成啦！'), findsOneWidget);
    expect(find.text('明天见。'), findsOneWidget);
    expect(find.text('再来一轮'), findsNothing);
  });
```

「窄屏 360x640」里加：

```dart
    expect(find.text('听指令'), findsOneWidget);
```

「完成页 ⋮ → 确认重置…」与「重置确认框点取消…」两个用例中，在 `completeMand()` 之后加一行：

```dart
    await container.read(todayProvider.notifier).completeInstruction();
```

在同一文件 `main()` 内追加新用例：

```dart
  testWidgets('听指令卡片显示进行中 N/M', (tester) async {
    final container = await _pumpToday(tester);
    // 只勾食物类 4 词 → 听指令词池 4 个 → 5 条上限取 4。
    await tester.tap(find.text('这类都会').first);
    await tester.pump();
    await tester.tap(find.text('开始今天的训练'));
    await tester.pumpAndSettle();

    await container.read(todayProvider.notifier).advanceInstruction();
    await tester.pumpAndSettle();

    expect(find.textContaining('进行中 1/'), findsOneWidget);
  });
```

- [x] **步骤 13：更新 `test/today_flow_test.dart`**

第一个用例「今日计划 → 认一认 → 要哪个 → 结算页」改名并在要哪个之后加听指令：

```dart
  testWidgets('今日计划 → 认一认 → 要哪个 → 听指令 → 结算页', (tester) async {
```

在两个 `expect(find.text('要哪个'), findsOneWidget);` 的断言处（首次进入今日页 + 重置后回到今日页，共两处）补：

```dart
    expect(find.text('听指令'), findsOneWidget);
```

在要哪个块结束后加：

```dart
    // 听指令：未勾选已会词 → 词池为空，进入即完成。
    await tester.tap(find.text('听指令'));
    await tester.pumpAndSettle();
    expect(find.text('听指令完成！'), findsOneWidget);
    await tester.tap(find.text('返回今日计划'));
    await tester.pumpAndSettle();
```

第三个用例「完成 → 重置今日计划 → 再完成一遍，记录不叠加」里，在两个 `runMand()` 定义之后加：

```dart
    Future<void> runInstruction() async {
      await tester.tap(find.text('听指令'));
      await tester.pumpAndSettle();
      expect(find.text('听指令完成！'), findsOneWidget);
      await tester.tap(find.text('返回今日计划'));
      await tester.pumpAndSettle();
    }
```

并在两处 `await runMand();` 之后各补一行 `await runInstruction();`；第二遍完成后的记录总数断言保持 16（听指令空任务不写记录）。

- [x] **步骤 14：运行测试验证通过**

运行：`flutter test test/instruction_screen_test.dart test/today_controller_test.dart test/today_screen_test.dart test/today_flow_test.dart -v`
预期：PASS。

再运行全量：

运行：`flutter test`
预期：全绿。若 `say_screen_test` 有失败，检查是否与「0.5 秒连点」（任务 8）的预期冲突。

- [x] **步骤 15：Commit**

```bash
git add lib/core/storage/storage_keys.dart lib/features/today lib/features/instruction lib/features/training/widgets/card_order.dart lib/features/training/templates/tap_select/tap_select_template.dart lib/app/router.dart test/instruction_screen_test.dart test/today_controller_test.dart test/today_screen_test.dart test/today_flow_test.dart
git commit -m "feat(instruction): 听指令一步（页面、进度、排课接入）" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 12：两步顺序点选模板 `sequenceTap`

**文件：**
- 创建：`lib/features/training/templates/sequence_tap/sequence_tap_template.dart`
- 修改：`lib/features/training/engine/template_registry.dart`
- 测试：`test/sequence_tap_template_test.dart`

- [x] **步骤 1：编写失败的测试 `test/sequence_tap_template_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/training_round.dart';
import 'package:ai4asd/features/training/engine/answer_guard.dart';
import 'package:ai4asd/features/training/engine/answer_payload.dart';
import 'package:ai4asd/features/training/engine/round_callbacks.dart';
import 'package:ai4asd/features/training/templates/sequence_tap/sequence_tap_template.dart';

class _FakeEngine implements RoundEngineApi {
  final List<AnswerPayload> submitted = [];

  @override
  void submitAnswer(AnswerPayload payload) => submitted.add(payload);

  @override
  void requestHint() {}
}

TrainingRound _round() => TrainingRound.fromJson(const {
      'templateKey': 'sequenceTap',
      'contentKey': 'instruction',
      'questionString': '先拿球，再给妈妈',
      'answerType': 'sequence',
      'answerSequence': ['球', '妈妈'],
      'questionCards': [
        {'label': '球', 'isCorrect': true},
        {'label': '苹果'},
        {'label': '杯子'},
        {'label': '妈妈'},
      ],
      'cardOrder': ['球', '苹果', '杯子', '妈妈'],
    });

Future<void> _pump(
  WidgetTester tester,
  _FakeEngine engine, {
  bool hintVisible = false,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => const SequenceTapTemplate().build(
          context,
          RoundTemplateArgs(
            round: _round(),
            engine: engine,
            guard: AnswerGuard(),
            toast: (_) {},
            hintVisible: hintVisible,
          ),
        ),
      ),
    ),
  ));
}

void main() {
  testWidgets('点物品再点妈妈：提交 [物品, 妈妈]，选择清空', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('球'));
    await tester.pump();
    expect(find.text('拿起来了'), findsOneWidget);
    expect(engine.submitted, isEmpty);

    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['球', '妈妈']);
    expect(find.text('拿起来了'), findsNothing);
  });

  testWidgets('先点妈妈：提交单元素序列（引擎判错）', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['妈妈']);
  });

  testWidgets('选错物品再点妈妈：提交错误序列', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    await tester.tap(find.text('苹果'));
    await tester.pump();
    await tester.tap(find.text('妈妈'));
    await tester.pump();

    final answer = engine.submitted.single as SequenceAnswer;
    expect(answer.orderedLabels, ['苹果', '妈妈']);
  });

  testWidgets('hintVisible 高亮正确物品卡', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine, hintVisible: true);

    expect(find.byIcon(Icons.touch_app), findsOneWidget);
  });

  testWidgets('卡片按 cardOrder 顺序展示', (tester) async {
    final engine = _FakeEngine();
    await _pump(tester, engine);

    final ballX = tester.getTopLeft(find.text('球')).dx;
    final appleX = tester.getTopLeft(find.text('苹果')).dx;
    final cupX = tester.getTopLeft(find.text('杯子')).dx;
    expect(ballX, lessThan(appleX));
    expect(appleX, lessThan(cupX));
  });
}
```

- [x] **步骤 2：运行测试验证失败**

运行：`flutter test test/sequence_tap_template_test.dart -v`
预期：FAIL，`sequence_tap_template.dart not found`。

- [x] **步骤 3：创建 `lib/features/training/templates/sequence_tap/sequence_tap_template.dart`**

```dart
import 'package:material_ui/material_ui.dart';

import '../../../../content/models/card_info.dart';
import '../../../../core/ui/placeholder_image.dart';
import '../../engine/answer_payload.dart';
import '../../engine/round_callbacks.dart';
import '../../widgets/card_order.dart';

/// 模板：两步顺序点选（规格 §6.3）——先点物品卡，再点「妈妈」卡。
///
/// 回合约定：
/// - 候选卡 = 3 张物品卡 + 1 张妈妈卡（label 见 round.extra['momLabel']，
///   默认「妈妈」）；展示顺序按 round.extra['cardOrder'] 还原；
/// - 预期序列在 round.extra['answerSequence']（[物品名, '妈妈']），
///   引擎按 answerType=sequence 逐位比对；
/// - 先点物品卡选中（显示「拿起来了」），再点妈妈卡提交；
///   未选物品就点妈妈 / 选了错物品 → 引擎判错，本模板清空选择，
///   等引擎 700ms 解锁后重来；
/// - hintVisible=true（autoHint / 家长「给提示」）时高亮正确物品卡。
class SequenceTapTemplate extends RoundTemplate {
  const SequenceTapTemplate();

  @override
  String get id => 'sequenceTap';

  @override
  Widget build(BuildContext context, RoundTemplateArgs args) =>
      _SequenceTapView(args: args);
}

class _SequenceTapView extends StatefulWidget {
  const _SequenceTapView({required this.args});

  final RoundTemplateArgs args;

  @override
  State<_SequenceTapView> createState() => _SequenceTapViewState();
}

class _SequenceTapViewState extends State<_SequenceTapView> {
  CardInfo? _picked;

  String get _momLabel =>
      widget.args.round.extra['momLabel']?.toString() ?? '妈妈';

  @override
  void didUpdateWidget(covariant _SequenceTapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 回合切换（含「没说」跳过的 F）：清掉上一回合的选择，防止串回合。
    if (!identical(oldWidget.args.round, widget.args.round)) {
      _picked = null;
    }
  }

  void _onCardTap(CardInfo card) {
    final engine = widget.args.engine;
    if (card.label == _momLabel) {
      // 未选物品就点妈妈 → 单元素序列，交引擎判错。
      final picked = _picked;
      final cards = widget.args.round.questionCards;
      engine.submitAnswer(SequenceAnswer(
        orderedIndexes: [
          if (picked != null) cards.indexOf(picked),
          cards.indexOf(card),
        ],
        orderedLabels: [
          if (picked != null) picked.label,
          _momLabel,
        ],
      ));
      setState(() => _picked = null);
      return;
    }
    setState(() => _picked = card);
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final cards = orderedCards(args.round);
    final itemCards = cards.where((c) => c.label != _momLabel).toList();
    CardInfo? found;
    for (final card in cards) {
      if (card.label == _momLabel) {
        found = card;
        break;
      }
    }
    final mom = found;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Wrap(
            spacing: 20,
            runSpacing: 20,
            alignment: WrapAlignment.center,
            children: [
              for (final card in itemCards)
                _ItemCard(
                  card: card,
                  selected: _picked?.label == card.label,
                  highlighted: args.hintVisible && card.isCorrect,
                  onTap: () => _onCardTap(card),
                ),
              if (mom != null)
                _ItemCard(
                  card: mom,
                  selected: false,
                  highlighted: false,
                  onTap: () => _onCardTap(mom),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.card,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final CardInfo card;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final emphasized = selected || highlighted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 200,
        height: 220,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: emphasized
                ? const Color(0xFFFF9800)
                : const Color(0xFFE0E0E0),
            width: emphasized ? 4 : 2,
          ),
          boxShadow: const [
            BoxShadow(
                color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4)),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CardImage(url: card.url, label: card.label, size: 140),
            const SizedBox(height: 8),
            Text(
              card.label,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            if (selected)
              const Text(
                '拿起来了',
                style: TextStyle(fontSize: 14, color: Color(0xFFE65100)),
              )
            else if (highlighted)
              const Icon(Icons.touch_app, size: 20, color: Color(0xFFE65100)),
          ],
        ),
      ),
    );
  }
}
```

- [x] **步骤 4：在 `lib/features/training/engine/template_registry.dart` 注册**

顶部加 import：

```dart
import '../templates/sequence_tap/sequence_tap_template.dart';
```

`withDefaults()` 中加：

```dart
    r.register(const SequenceTapTemplate());
```

- [x] **步骤 5：运行测试验证通过**

运行：`flutter test test/sequence_tap_template_test.dart -v`
预期：PASS（5 个用例）。再运行 `flutter test`，预期全绿。

- [x] **步骤 6：Commit**

```bash
git add lib/features/training/templates/sequence_tap lib/features/training/engine/template_registry.dart test/sequence_tap_template_test.dart
git commit -m "feat(training): 两步顺序点选模板 sequenceTap" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 13：升级 / 回退规则与两步指令接入

**文件：**
- 创建：`lib/core/plan/instruction_rules.dart`
- 修改：`lib/core/plan/scheduler.dart`（接入 `nextInstructionSteps`）
- 修改：`lib/features/instruction/instruction_screen.dart`（两步回合与模板分派）
- 测试：`test/instruction_rules_test.dart`、`test/plan_engine_test.dart`、`test/today_controller_test.dart`、`test/instruction_screen_test.dart`

- [x] **步骤 1：编写失败的测试 `test/instruction_rules_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/core/plan/instruction_rules.dart';
import 'package:ai4asd/core/record/practice_event.dart';
import 'package:ai4asd/core/speech/prompt_level.dart';

PracticeEvent _event(String day, PromptLevel level) => PracticeEvent(
      ts: '${day}T10:00:00.000',
      day: day,
      taskType: 'instruction',
      targetId: 'food_0',
      promptLevel: level,
    );

List<PracticeEvent> _threeDays(PromptLevel level) => [
      for (final day in ['2026-12-09', '2026-12-10', '2026-12-11'])
        _event(day, level),
    ];

void main() {
  test('空历史保持 1', () {
    expect(
      nextInstructionSteps(current: 1, recent: const [], day: '2026-12-12'),
      1,
    );
  });

  test('连续 3 天全 P → 升两步', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p),
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('E 中断升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p)
          ..add(_event('2026-12-11', PromptLevel.e)),
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('F 中断升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: _threeDays(PromptLevel.p)
          ..add(_event('2026-12-10', PromptLevel.f)),
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('断档（中间缺一天）不升级', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: [
          _event('2026-12-09', PromptLevel.p),
          _event('2026-12-11', PromptLevel.p),
        ],
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('当天记录不影响升级判定（只看昨天往前 3 天）', () {
    expect(
      nextInstructionSteps(
        current: 1,
        recent: [
          ..._threeDays(PromptLevel.p),
          _event('2026-12-12', PromptLevel.f),
        ],
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('两步后连续 3 天每天有 F → 回退一步', () {
    expect(
      nextInstructionSteps(
        current: 2,
        recent: [
          _event('2026-12-09', PromptLevel.p),
          _event('2026-12-09', PromptLevel.f),
          _event('2026-12-10', PromptLevel.p),
          _event('2026-12-10', PromptLevel.f),
          _event('2026-12-11', PromptLevel.f),
        ],
        day: '2026-12-12',
      ),
      1,
    );
  });

  test('两步且无 F 时不被降级', () {
    expect(
      nextInstructionSteps(
        current: 2,
        recent: _threeDays(PromptLevel.p),
        day: '2026-12-12',
      ),
      2,
    );
  });

  test('只有 say 记录不触发变化', () {
    final events = [
      for (final day in ['2026-12-09', '2026-12-10', '2026-12-11'])
        PracticeEvent(
          ts: '${day}T10:00:00.000',
          day: day,
          taskType: 'say',
          targetId: 'food_0',
          promptLevel: PromptLevel.p,
        ),
    ];
    expect(
      nextInstructionSteps(current: 1, recent: events, day: '2026-12-12'),
      1,
    );
  });
}
```

- [x] **步骤 2：在 `test/plan_engine_test.dart` 追加升级用例**

```dart
  test('连续 3 天全 P → 生成计划时升为两步', () {
    final b = bank();
    final p = plan(
      b: b,
      status: statuses(b, WordStatus.mastered),
      instructionSteps: 1,
      recent: [
        for (final d in ['2026-12-09', '2026-12-10', '2026-12-11'])
          PracticeEvent(
            ts: '${d}T10:00:00.000',
            day: d,
            taskType: 'instruction',
            targetId: 'food_0',
            promptLevel: PromptLevel.p,
          ),
      ],
    );
    expect(p.taskOf(TaskType.instruction)!.steps, 2);
  });
```

- [x] **步骤 3：在 `test/today_controller_test.dart` 追加步数持久化用例**

```dart
  test('生成计划时计算并持久化听指令步数', () async {
    final store = InMemoryRecordStore();
    for (final day in ['2026-12-09', '2026-12-10', '2026-12-11']) {
      await store.append(PracticeEvent(
        ts: '${day}T10:00:00.000',
        day: day,
        taskType: 'instruction',
        targetId: 'food_0',
        promptLevel: PromptLevel.p,
      ));
    }
    final container = await makeContainer(store: store);
    await container.read(todayProvider.future);
    await container.read(todayProvider.notifier).completeOnboarding(
          {for (final w in testWordBank().words) w.wordId},
        );

    final plan = container.read(todayProvider).value!.plan!;
    expect(plan.taskOf(TaskType.instruction)!.steps, 2);
    expect(
      container
          .read(sharedPrefsProvider)
          .getInt(StorageKeys.settingsInstructionSteps),
      2,
    );
  });
```

- [x] **步骤 4：在 `test/instruction_screen_test.dart` 追加两步用例**

顶部 import 区加：

```dart
import 'package:ai4asd/core/storage/storage_keys.dart';
```

`main()` 内追加：

```dart
  testWidgets('两步：点物品再点妈妈 → P', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(
      tester,
      store: store,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );

    final round = container.read(roundEngineProvider).currentRound!;
    expect(round.templateKey, 'sequenceTap');
    final targetId =
        container.read(todayProvider).value!.instructionItemIds.first;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;

    await tester.tap(find.text(right));
    await tester.pump();
    expect(find.text('拿起来了'), findsOneWidget);

    await tester.tap(find.text('妈妈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'P');
    expect(store.events.single.targetId, targetId);
    expect(store.events.single.attempts, 1);
  });

  testWidgets('两步：先点妈妈判错，再按序点对 → E', (tester) async {
    final store = InMemoryRecordStore();
    final container = await _pumpInstruction(
      tester,
      store: store,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );

    await tester.tap(find.text('妈妈'));
    await tester.pump();
    expect(store.events, isEmpty, reason: '顺序错不落记录');
    await tester.pump(const Duration(milliseconds: 2200));

    final round = container.read(roundEngineProvider).currentRound!;
    final right = round.questionCards.firstWhere((c) => c.isCorrect).label;
    await tester.tap(find.text(right));
    await tester.pump();
    await tester.tap(find.text('妈妈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));

    expect(store.events.single.promptLevel.code, 'E');
    expect(store.events.single.attempts, 2);
  });

  testWidgets('两步：进回合播 _2 指令音', (tester) async {
    final audio = _FakeAudio();
    final container = await _pumpInstruction(
      tester,
      store: InMemoryRecordStore(),
      audio: audio,
      prefsValues: {StorageKeys.settingsInstructionSteps: 2},
    );
    final targetId =
        container.read(todayProvider).value!.instructionItemIds.first;
    expect(audio.questions.last.single, AudioAssets.instruction(targetId, 2));
  });
```

- [x] **步骤 5：运行测试验证失败**

运行：`flutter test test/instruction_rules_test.dart test/plan_engine_test.dart test/today_controller_test.dart test/instruction_screen_test.dart -v`
预期：FAIL，`instruction_rules.dart not found`；plan_engine 的升级用例仍得 steps=1；instruction_screen 的两步用例拿到的 templateKey 是 `tapSelect`。

- [x] **步骤 6：创建 `lib/core/plan/instruction_rules.dart`**

```dart
import '../record/practice_event.dart';
import '../speech/prompt_level.dart';
import 'day_utils.dart';
import 'plan_models.dart';

/// 听指令升级/回退（规格 §6.5）：纯函数、无 IO。
///
/// - 升级：current == 1，且从昨天往前连续 3 个自然日每天都有听指令记录、
///   且每天全部为 P → 返回 2；
/// - 回退：current == 2，且同样连续 3 个自然日每天都有记录、且每天至少
///   出现 1 个 F → 返回 1；
/// - 其余情况（无记录、断档、混入 E/F 等）返回 [current]。
int nextInstructionSteps({
  required int current,
  required List<PracticeEvent> recent,
  required String day,
}) {
  final days = [
    shiftDay(day, -1),
    shiftDay(day, -2),
    shiftDay(day, -3),
  ];
  final byDay = <String, List<PracticeEvent>>{};
  for (final event in recent) {
    if (event.taskType != TaskType.instruction.name) continue;
    byDay.putIfAbsent(event.day, () => []).add(event);
  }
  // 断档（任一天没有听指令记录）不触发变化。
  if (days.any((d) => (byDay[d] ?? const []).isEmpty)) return current;

  if (current == 1) {
    final allP = days.every(
      (d) => byDay[d]!.every((e) => e.promptLevel == PromptLevel.p),
    );
    return allP ? 2 : 1;
  }
  if (current == 2) {
    final anyF = days.every(
      (d) => byDay[d]!.any((e) => e.promptLevel == PromptLevel.f),
    );
    return anyF ? 1 : 2;
  }
  return current;
}
```

- [x] **步骤 7：修改 `lib/core/plan/scheduler.dart` 接入规则**

顶部加 import：

```dart
import 'instruction_rules.dart';
```

把任务 10 写入的：

```dart
  // 听指令：目标取「已掌握 + 学习中」词池，与认一认的选词规则相互独立；
  // 当日步数取传入值（默认 1）。
  final instructionSpecs = buildInstructionSpecs(
    day: day,
    steps: instructionSteps,
```

改为：

```dart
  // 听指令：目标取「已掌握 + 学习中」词池，与认一认的选词规则相互独立；
  // 步数按升级/回退规则从当前值推导（只在生成计划时计算，当天计划不重排）。
  final steps = nextInstructionSteps(
    current: instructionSteps,
    recent: recent,
    day: day,
  );
  final instructionSpecs = buildInstructionSpecs(
    day: day,
    steps: steps,
```

并把该分支里 instruction 任务的 `steps: instructionSteps,` 改为 `steps: steps,`。
（空词库分支保持 `steps: instructionSteps`：没有词池时按当前设置产出空任务。）

- [x] **步骤 8：修改 `lib/features/instruction/instruction_screen.dart` 支持两步**

顶部加 import：

```dart
import '../training/templates/sequence_tap/sequence_tap_template.dart';
```

在类内加常量（放在 `_fallbackGuard` 旁）：

```dart
  /// 两步指令的收件人卡标签。
  static const String _momLabel = '妈妈';
```

把 build 里的：

```dart
              Expanded(
                child: IgnorePointer(
                  ignoring: engineState.phase != RoundPhase.roundActive ||
                      engineState.answerLocked,
                  child: const TapSelectTemplate().build(context, args),
                ),
              ),
```

改为：

```dart
              Expanded(
                child: IgnorePointer(
                  ignoring: engineState.phase != RoundPhase.roundActive ||
                      engineState.answerLocked,
                  child: (round.templateKey == 'sequenceTap'
                          ? const SequenceTapTemplate()
                          : const TapSelectTemplate())
                      .build(context, args),
                ),
              ),
```

把 `_roundOf` 替换为：

```dart
  TrainingRound _roundOf(InstructionSpec spec) {
    final cards = <Map<String, dynamic>>[
      for (final word in spec.cards)
        {
          'label': word.name,
          'url': word.image,
          'isCorrect': word.wordId == spec.word.wordId,
        },
      // 两步指令：末尾追加固定「妈妈」卡（收件人）。
      if (spec.steps >= 2)
        {
          'label': _momLabel,
          'url': 'assets/content/cards/person_mom.png',
        },
    ];
    return TrainingRound.fromJson({
      'templateKey': spec.steps >= 2 ? 'sequenceTap' : 'tapSelect',
      'contentKey': 'instruction',
      'questionString': spec.question,
      'questionAudio': spec.audio,
      'answerString': spec.word.name,
      'answerType': spec.steps >= 2 ? 'sequence' : 'stringEqual',
      if (spec.steps >= 2) 'answerSequence': [spec.word.name, _momLabel],
      'questionCards': cards,
      'cardOrder': [for (final card in cards) card['label']],
      'wordId': spec.word.wordId,
    });
  }
```

- [x] **步骤 9：运行测试验证通过**

运行：`flutter test test/instruction_rules_test.dart test/plan_engine_test.dart test/today_controller_test.dart test/instruction_screen_test.dart test/sequence_tap_template_test.dart -v`
预期：PASS。

- [x] **步骤 10：运行全量测试与分析**

运行：`flutter test`
预期：全绿（第 1 步的 115 例 + 本期新增约 35 例）。

运行：`flutter analyze`
预期：无问题。

- [x] **步骤 11：Commit**

```bash
git add lib/core/plan/instruction_rules.dart lib/core/plan/scheduler.dart lib/features/instruction/instruction_screen.dart test/instruction_rules_test.dart test/plan_engine_test.dart test/today_controller_test.dart test/instruction_screen_test.dart
git commit -m "feat(instruction): 升级回退规则与两步指令接入" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

## 任务 14：全量验收与真机手测

**文件：** 无代码改动（只验证；发现问题回到对应任务修复后重跑）。

- [x] **步骤 1：静态分析与全量测试**

```bash
flutter analyze
flutter test
```

预期：`flutter analyze` 输出 `No issues found!`；`flutter test` 全部通过（0 失败）。

- [x] **步骤 2：debug APK 构建**

```bash
flutter build apk --debug
```

预期：`√ Built build\app\outputs\flutter-apk\app-debug.apk`。中文路径下 aapt 可能打印 `Illegal byte sequence` 警告，属已知非致命现象（与第 1 步一致），只要构建产物生成即通过。

- [x] **步骤 3：真机手测清单（家长视角逐条过）**

安装 `build/app/outputs/flutter-apk/app-debug.apk`，按顺序验证：

1. 首启勾选页：8 个类别分组显示；「这类都会」一次勾满该类；开始后生成「今日 3 件事」。
2. 认一认：点「给提示」能听到词音；判定后能听到正确音 + 表扬音；中途返回再进从下一词续做。
3. 听指令：进入第一条自动播「把 X 给妈妈」；点对卡片进下一条；「给提示」重播指令音并高亮正确卡；「没说」记 F 进下一条；「今天跳过」后今日页显示「已跳过」。
4. 要哪个：与第 1 步一致（强化物 5 秒等待 + 8 轮）。
5. 三件事走完 → 结算页；⋮ →「重置今日计划」→ 今日页三条进度清零、记录清空；重做一遍记录不叠加。
6. 设置 → 词库管理：停用一个词 → 页面提示「明天生效」；次日（或开发期手工清 `today.plan` 后重进）确认该词不再出现在认一认/听指令。
7. 词库管理：勾「已会」→ 次日该词按已掌握参与排课（复习）。
8. 断网启动：App 全功能可用（音频为本地 assets）。

- [x] **步骤 4：验收未过时的处理** <!-- 条件不成立：验收通过，无需处理 -->

任何一条不过：回到对应任务定位（图卡 → 任务 3；音频 → 任务 6；落盘/防抖 → 任务 7/8；出题/排课 → 任务 9/10/13；页面与进度 → 任务 11/12/13），补测试后重跑步骤 1~3。**不要跳过失败项直接宣称完成。**

- [x] **步骤 5：收尾提交（如有修复）** <!-- 条件不成立：无修复，无需提交 -->

```bash
git add -A
git commit -m "fix(step2): 验收问题修复" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

（若步骤 1~3 全过、无需修复，本步骤不执行；工作区应为 clean。）

---

## 交付自检（执行完本计划后逐条核对）

| 规格要求 | 对应任务 |
|---|---|
| §3 双重防抖修复 + 真点卡片回归 | 任务 7 |
| §3 认一认「引擎接受后落盘」+ 连点回归 | 任务 8 |
| §4.1/§4.2 8 类 67 词与文件结构 | 任务 2 |
| §4.3 图卡（含 person_mom）与抓取工具 | 任务 3 |
| §4.4 `words.disabled` + `applyDisabled` + 词库管理页 + 次日生效 | 任务 1、4 |
| §4.5 勾选页按类别分组 | 任务 5 |
| §5.1 edge-tts 生成工具与全部音频 | 任务 6 |
| §5.2 合成音效（无掌声） | 任务 6 |
| §5.3 pubspec / main / AudioAssets | 任务 6 |
| §6.1 出题纯函数（词池、5 条、干扰项、确定性） | 任务 9 |
| §6.2 一步回合字段（tapSelect 复用） | 任务 11 |
| §6.3 sequenceTap 两步模板 | 任务 12 |
| §6.4 P/E/F 推导与「引擎接受后落盘」 | 任务 11 |
| §6.5 `nextInstructionSteps` + prefs 持久化 + 只在生成计划时计算 | 任务 13 |
| §6.6 页面、家长条、续做、跳过、dispose、lightFeedback | 任务 11 |
| §7.1 排课三件事 + `PlanTask.steps` + 空词库空任务 | 任务 10 |
| §7.2 TodayState/Controller、完成判定、键、重置清理、旧版计划兼容 | 任务 11 |
| §7.3 今日页第三张卡与宽窄布局 | 任务 11 |
| §7.4 两条新路由 | 任务 4、11 |
| §8 新增/修改文件清单 | 全部任务 |
| §9 错误与边界（空词池、资源缺失、跳过、次日生效） | 任务 4、6、11、13 |
| §10 测试策略 | 任务 1~13 |
| §11 验收（analyze / test / apk / 真机） | 任务 14 |

