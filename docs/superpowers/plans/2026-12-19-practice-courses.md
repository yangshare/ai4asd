# 练习三领域课程体系补齐 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让练习首页的认知训练 / 逻辑思维 / 表达性语言三个领域各自展示竞品清单同 ID 同数量的全部课程（36 / 30 / 35 门），每门课程有独立卡片集、课程图标与离线词音，并可完整跑通现有练习链路。

**Architecture:** 新增课程目录资产 `assets/content/courses/`（101 门课程 + 272 个课程专属词条），用 `PracticeCourse` / `CourseCatalog` 模型与 `AssetCourseCatalogRepository` 加载；`resolvePracticeCourse` 把课程适配成现有 `WordCategory`，`resolvePracticeTopic` 统一领域 1/2/3（课程）与领域 6（词库类别）的取数。引擎、回合生成、模板、会话壳、记录层零改动。

**Tech Stack:** Flutter 3.50 / Dart 3.14 / Riverpod 3 / go_router；Python 3.13 + Pillow 12（图卡抓取与 emoji 兜底）；edge-tts 7.3.1 + ffmpeg（词音）；ARASAAC REST API（免费图卡）。

**Spec:** `docs/superpowers/specs/2026-12-19-practice-courses-design.md`

## Global Constraints

- 课程 ID 与数量严格对齐 `docs/竞品分析/业务模块/{01_认知训练,02_逻辑思维,03_表达性语言}/清单.md`：36 / 30 / 35，一个不能少；名称与卡片按图标主题（用户已确认）。
- 不复制竞品课程图标 PNG 与 `素材图集` 任何图片；图卡只用现有 ARASAAC 图卡、新抓 ARASAAC 图卡（CC BY-NC-SA 4.0，署名见 `assets/content/cards/ATTRIBUTION.md`）或自绘 emoji 兜底卡。
- 领域 6 听觉训练保持现有 8 类类别卡；领域 4/5/7 保持空态；领域 → 练法映射不变（1 tapSelect / 2 dragDrop / 3 sayWord / 6 listenTap）。
- 现有 8 类 67 词词库与今日计划 / 进步页 / 词库管理不受影响；课程专属新词不进 `assets/content/words/`。
- 练习全程不写训练记录（`core/record/*` 不参与）。
- 每个任务完成后：`flutter analyze` 无 issue、相关测试通过；Windows 下 Flutter 命令前先 `$env:Path = "E:\flutter\bin;$env:Path"`。
- 提交只包含本任务文件；用户的偏好是改完验证后直接 commit、不推送。
- 代码与文档中文注释；文件命名与现有代码一致。

## Review Focus

- 小词量课程（4 词，如 1027 季节）在 2/3/4 张切换下：候选卡不足时按实际数量显示、不崩、不出现重复卡；
- 停用词把某课程可用词打到 2 以下：首页置灰 + toast、选内容页/会话页提示词不足、深链会话回退选词页；
- 课程目录资产缺失 / 损坏 / 未知 courseId / wordIds 里有未知 id：解析器跳过未知词、未知课程返回 null，页面走现有异常态或回退，不抛异常；
- 深链或刷新进 `/practice/:domain/:topic/session` 无 extra / 配置失效：回退选内容页；非法领域（99 / 4）回退首页；
- 长课程名（如「食物推理(初阶)」）在 320 宽 + 1.5 字号下不溢出、不挡点击；课程网格在 845×480 横屏为 5 列可滚动。

---

### Task 1: 课程目录数据源与 JSON 资产

**Files:**
- Create: `tools/course_catalog_data.py`
- Create: `tools/gen_course_catalog.py`
- Create: `assets/content/courses/index.json`、`1.json`、`2.json`、`3.json`、`words.json`（由脚本生成）
- Modify: `pubspec.yaml`（`assets:` 增加 `- assets/content/courses/`）

**Interfaces:**
- Consumes: 现有 `assets/content/words/*.json`（67 词，只用于校验引用与名称冲突）。
- Produces: `tools/course_catalog_data.py` 导出 `EXISTING`（8 类 wordId 列表）、`NEW_WORDS`（`{set: [(wordId, name), ...]}`）、`CARD_SETS`（`{set_key: [wordId, ...]}`）、`COURSES`（`{domainId: [(courseId, name, set_key, icon_word_id), ...]}`）；生成 JSON 的固定 schema 见规格 §4.1。

- [ ] **Step 1: 编写 `tools/course_catalog_data.py`**

按规格 §6 的卡片集表与三张课程表逐条录入：`EXISTING` 列出现有 67 个 wordId；`NEW_WORDS` 按表录入 272 个新词条（含 `person_mom: 妈妈`、`number_1..10`、`letter_a..h`）；`CARD_SETS` 中复用现有词用 wordId（`drink` 末尾 `food_suannai`、`habit` 末尾 `action_xishou`、`festive` 末尾 `food_baozi`、`nature` 末尾 `plant_yezi`、`build` 末尾 `toy_jimu`），`mixed` 为 `["fruit_pingguo","fruit_xiangjiao","veg_huluobo","veg_xihongshi","animal_gou","animal_mao","vehicle_qiche","vehicle_gongjiao"]`；`COURSES` 按规格 §6.1/§6.2/§6.3 的 101 行逐条录入（courseId、课程名、卡片集键、图标词）。文件顶部加中文注释说明「以图标主题为准」口径。

- [ ] **Step 2: 编写 `tools/gen_course_catalog.py`**

行为：导入数据模块；校验：`COURSES` 各领域数量为 36/30/35、courseId 不重复、同领域课程名不重复；`CARD_SETS` 引用的 wordId 都在 `NEW_WORDS` 或 `EXISTING` 里；每门课程 `wordIds` 去重后 ≥ 2 且 `icon_word_id ∈ wordIds`；`NEW_WORDS` 词名互不重复且不与现有词库词名重复（读取 `assets/content/words/*.json` 校验）。校验失败打印原因并以非零码退出。写出：
- `assets/content/courses/index.json`：`{"domainIds": [1, 2, 3]}`
- `assets/content/courses/<id>.json`：`{"domainId": id, "courses": [{"courseId": ..., "name": ..., "icon": "assets/content/cards/<icon_word_id>.png", "wordIds": [...]}]}`
- `assets/content/courses/words.json`：`{"words": [{"wordId": ..., "name": ..., "image": "assets/content/cards/<wordId>.png", "audio": "assets/audio/words/<wordId>.mp3"}]}`
文件用 `json.dump(..., ensure_ascii=False, indent=2)`。

- [ ] **Step 3: 修改 `pubspec.yaml`**

在 `flutter.assets:` 列表的 `- assets/content/cards/` 附近加一行 `- assets/content/courses/`。

- [ ] **Step 4: 运行生成并核对**

Run: `python tools/gen_course_catalog.py`
Expected: 退出码 0，输出 3 个领域、101 门课程、272 个新词。再用一段 python 核对：
```powershell
python -c "import json; [print(d, len(json.load(open(f'assets/content/courses/{d}.json',encoding='utf-8'))['courses'])) for d in (1,2,3)]; print(len(json.load(open('assets/content/courses/words.json',encoding='utf-8'))['words']))"
```
Expected: `1 36` / `2 30` / `3 35` / `272`。再逐个领域比对 `业务模块/<领域>/清单.md` 的 courseId 集合（正则 `^\|\s*(\d{5})\s*\|`）与 JSON 的 courseId 列表完全相等。

- [ ] **Step 5: Commit**

```powershell
git add tools/course_catalog_data.py tools/gen_course_catalog.py assets/content/courses pubspec.yaml
git commit -m "feat(courses): 新增三领域课程目录与专属词条数据"
```

---

### Task 2: 课程图卡抓取与兜底

**Files:**
- Create: `tools/fetch_course_cards.py`
- Create: `assets/content/cards/<新词 wordId>.png`（272 张，由脚本生成）
- Modify: `assets/content/cards/ATTRIBUTION.md`

**Interfaces:**
- Consumes: `assets/content/courses/words.json`（Task 1 生成）。
- Produces: 每张 `assets/content/cards/<wordId>.png`（500×500 白底 PNG），供 Task 4 资产测试与页面加载。

- [ ] **Step 1: 编写 `tools/fetch_course_cards.py`**

- 读取 `assets/content/courses/words.json`；支持 `--only <wordId>`、`--force`、`--workers N`（默认 6）；已存在非空文件默认跳过（幂等）。
- 选取顺序：`EMOJI_FALLBACK`（wordId → emoji）→ `PINNED`（wordId → ARASAAC id）→ 按 `SEARCH_TERMS`（wordId → `[(lang, term), ...]`，缺省 `[("zh", name)]` + 内置英文词表）依次调用 `https://api.arasaac.org/v1/pictograms/{lang}/search/{quote(term)}`，在返回列表里按关键词打分选第一条：keyword 与 term 完全相等分最高，其次 keyword 含 term 或 term 含 keyword（长度 ≥ 2），都不中则跳过该检索词；下载 `https://static.arasaac.org/pictograms/{id}/{id}_500.png`。所有检索词都无匹配则记失败（stderr 列出 wordId + name，退出码 1），由人工补 `SEARCH_TERMS`/`PINNED`/`EMOJI_FALLBACK` 后重跑。
- 搜索/下载均带 `User-Agent: ai4asd-asset-fetcher/1.0`、超时 15s、最多 3 次重试。
- emoji 兜底：用 `ImageFont.truetype(r"C:\Windows\Fonts\seguiemj.ttf", 380)` + `embedded_color=True` 在白底 500×500 图上居中绘制（`draw.textbbox` 算居中偏移）；字体缺失时报错退出。
- 已知必须预置的映射（写进脚本常量，后续按抽查补全）：`PINNED`：`safety_honglvdeng: 2567`（es semáforo / zh 信号灯）、`safety_anquanchukou: 8687`、`safety_dangxinchudian: 8656`、`safety_jinzhichumo: 11595`、`safety_xiaoxindihua: 9028`、`money_cunqianguan: 4666`、`letter_a..h` 用 `("en", 大写字母)` 检索并选大写 keyword；`SEARCH_TERMS` 至少覆盖：白菜/西兰花/生姜/苦瓜/白萝卜/大蒜/上海青/丝瓜/紫甘蓝/莲藕/长豆角/竹笋/冬瓜/山药/毛豆 用对应英文或 es 词（如 ginger / garlic / radish / green bean / yam / cabbage / cucumber），茶→("en","tea")、粉色→("en","pink")、正方形→("en","square")、星形→("en","star")、摇摇马→("en","rocking horse")、电风扇→("en","fan")、晴天→("en","sunny")、本子→("en","notebook")、伤心→("en","sad")、累→("en","tired")、时钟→("en","clock")、银行卡→("en","credit card")、购物袋→("en","shopping bag")、泥土→("en","soil")、山洞→("en","cave")、消防员→("en","firefighter")、里面→("en","inside")、外面→("en","outside")、左/右/前/后/直走/转弯→en left/right/front/back/straight/turn、春天/夏天/秋天/冬天→zh 春季/夏季/秋季/冬季、沙滩→("zh","海滩")；`EMOJI_FALLBACK` 至少：粽子 🍙、汤圆 🍡、月饼 🥮、年糕 🍘、春卷 🌯、饺子 🥟、灯笼 🏮、红包 🧧、烟花 🎆、鞭炮 🧨、毛豆 🫛、生姜 🫚、莲藕 🪷、竹笋 🎋（按人工抽查结果可调整）。紫甘蓝/苦瓜/丝瓜/福字/春联 等 ARASAAC 无可用图的项用 PIL 自绘简单图形或改用 emoji（函数 `draw_custom(word_id, path)` 内按 wordId 分支实现，如 福字=红底金色「福」字（`C:\Windows\Fonts\msyhbd.ttc`）、春联=红底金色竖排「春」「联」）。
- 可选参数 `--sheet <dir>`：全部生成后输出联系表 PNG（每张 150px、10 列、下方标 wordId），默认输出 `C:\Users\Administrator\AppData\Local\Temp\ai4asd_course_cards_sheet_*.png`，便于人工抽查。

- [ ] **Step 2: 运行抓取并抽查**

Run: `python tools/fetch_course_cards.py --sheet C:\Users\Administrator\AppData\Local\Temp\ai4asd_course_cards`
Expected: 退出码 0；`assets/content/cards/` 新增 272 张 png（每张 > 1KB）。用 Read 查看生成的 contact sheet，逐张核对明显不符（如沙拉代替白菜、开心果代替开心）并按需修改 `SEARCH_TERMS`/`PINNED`/`EMOJI_FALLBACK`，删对应文件后重跑 `--only <wordId>`。至少抽查：veg 全部 34 张、fruit/animal 新增、person 全部、number 全部、letter 全部、safety 全部、festival 全部、tool 全部、festive 全部。

- [ ] **Step 3: 更新 `assets/content/cards/ATTRIBUTION.md`**

在现有 ARASAAC 署名说明后补一段：新增 272 张课程图卡中，静音/符号图按中文/英文/西语关键词取自 ARASAAC（同一 CC BY-NC-SA 4.0 许可，作者 Sergio Palao），其余为系统 Segoe UI Emoji 字体渲染或项目自绘（不含第三方图库素材）。

- [ ] **Step 4: Commit**

```powershell
git add tools/fetch_course_cards.py assets/content/cards assets/content/cards/ATTRIBUTION.md
git commit -m "feat(courses): 补齐全领域 272 张课程图卡与署名"
```

---

### Task 3: 课程词音生成

**Files:**
- Create: `tools/gen_course_audio.py`
- Create: `assets/audio/words/<新词 wordId>.mp3`（272 条，由脚本生成）

**Interfaces:**
- Consumes: `assets/content/courses/words.json`；复用 `tools/gen_tts_audio.py` 的 `VOICE`、`SENTENCE_RATE`、`trim_silence`。
- Produces: 每条 `assets/audio/words/<wordId>.mp3`。

- [ ] **Step 1: 编写 `tools/gen_course_audio.py`**

- `sys.path.insert(0, str(Path(__file__).resolve().parent))` 后 `from gen_tts_audio import VOICE, SENTENCE_RATE, trim_silence, probe_duration`。
- 读取 `assets/content/courses/words.json` 的 `words`；为每条生成 `assets/audio/words/<wordId>.mp3`（文本 = `name`，语速 `SENTENCE_RATE`）；支持 `--force`、`--only <wordId>`；已存在且 > 0 字节默认跳过；合成后立即 `trim_silence`（缺 ffmpeg 时按 gen_tts_audio 的既有降级仅告警）；串行 + `asyncio.sleep(0.3)`；单条失败不中断，最后打印失败清单并以退出码 1 结束；结束打印总数、失败数、时长范围（ffprobe 可用时）。

- [ ] **Step 2: 运行并核对**

Run: `python tools/gen_course_audio.py`
Expected: 退出码 0（272 条生成/补齐，0 失败）。核对文件数：
```powershell
python -c "import json,os; ws=json.load(open('assets/content/courses/words.json',encoding='utf-8'))['words']; missing=[w['wordId'] for w in ws if not os.path.exists(w['audio']) or os.path.getsize(w['audio'])==0]; print('missing', len(missing), missing[:10])"
```
Expected: `missing 0 []`。`person_mom.mp3` 存在非空；`letter_a.mp3` 等可试听时长合理。

- [ ] **Step 3: Commit**

```powershell
git add tools/gen_course_audio.py assets/audio/words
git commit -m "feat(courses): 生成 272 条课程词音"
```

---

### Task 4: 课程模型、仓库、解析适配器与资产测试

**Files:**
- Create: `lib/content/models/practice_course.dart`
- Create: `lib/content/course_catalog_repository.dart`
- Create: `lib/features/practice/practice_courses.dart`
- Modify: `lib/features/practice/practice_domain.dart`
- Create: `test/practice_courses_test.dart`
- Create: `test/practice_course_catalog_test.dart`
- Modify: `test/practice_domain_test.dart`

**Interfaces:**
- Produces:
  - `class PracticeCourse { final String courseId; final int domainId; final String name; final String icon; final List<String> wordIds; PracticeCourse.fromJson(Map<String, dynamic>, {required int domainId}); }`
  - `class CourseCatalog { const CourseCatalog({required Map<int, List<PracticeCourse>> coursesByDomain, required Map<String, Word> words}); List<PracticeCourse> ofDomain(int domainId); PracticeCourse? findCourse(int domainId, String courseId); Word? wordById(String wordId); }`
  - `abstract class CourseCatalogRepository { Future<CourseCatalog> load(); }`、`AssetCourseCatalogRepository`、`courseCatalogRepositoryProvider`（Provider）、`courseCatalogProvider`（FutureProvider<CourseCatalog>）
  - `WordCategory resolvePracticeCourse({required PracticeCourse course, required CourseCatalog catalog, required WordBank bank, required Set<String> disabledIds})`
  - `WordCategory? resolvePracticeTopic({required PracticeDomain domain, required String topicId, required WordBank bank, required CourseCatalog? catalog, required Set<String> disabledIds})`
  - `PracticeDomain.usesCourses`（bool getter：id ∈ {1,2,3}）

- [ ] **Step 1: 写失败测试 `test/practice_courses_test.dart`**

覆盖：`resolvePracticeCourse` 复用现有词 + 课程专属词混合解析且保持顺序、`categoryId == courseId`、`name == course.name`、未知 wordId 跳过、`disabledIds` 标 disabled（可用词过滤生效）；`resolvePracticeTopic` 领域 1/2/3 走课程、领域 6 走词库类别、课程/类别不存在返回 null、`usesCourses=true` 且 catalog 为 null 返回 null；`PracticeDomain.usesCourses` 1/2/3 true、4/5/6/7 false。夹具用内存 `WordBank([WordCategory(categoryId:'food', ...)])` + `CourseCatalog`。

- [ ] **Step 2: 写失败测试 `test/practice_course_catalog_test.dart`**

`TestWidgetsFlutterBinding.ensureInitialized()`；用 `AssetCourseCatalogRepository` 实加载：
- 领域 1/2/3 课程数 36/30/35，courseId 顺序列表与规格 §6 的 101 个 ID 完全相等；
- 同领域课程 name 非空且唯一；每门 wordIds ≥ 2、无重复；`rootBundle.load(course.icon)` 成功；
- 每门课程的 wordIds 都能在 `AssetWordBankRepository` 或 `catalog.words` 解析到 Word（含 image/audio 非空）；所有 word 的 image/audio 与 course.icon 都能 `rootBundle.load` 且 > 0 字节；
- 现有 8 类 67 词词库仍能加载。

- [ ] **Step 3: 运行测试确认失败**

Run: `flutter test test/practice_courses_test.dart test/practice_course_catalog_test.dart`
Expected: 编译失败（找不到 `practice_course.dart` 等）。

- [ ] **Step 4: 实现模型、仓库、适配器与 `usesCourses`**

按 `Interfaces` 签名实现（细节见规格 §4.2/§4.3）：
- `resolvePracticeCourse`：按 `course.wordIds` 顺序 `bank.byId(id) ?? catalog.wordById(id)`，跳过 null；用取到的字段构造 `Word(..., categoryId: course.courseId)`；包成 `WordCategory(categoryId: course.courseId, name: course.name, words: words)`，经 `applyDisabled(WordBank([category]), disabledIds).categories.first` 返回。
- `resolvePracticeTopic`：`domain.usesCourses` 时查 `catalog?.findCourse(domain.id, topicId)` 后走 `resolvePracticeCourse`（catalog 为 null 或课程不存在返回 null）；否则对 `applyDisabled(bank, disabledIds)` 按 `categoryId == topicId` 找类别。
- `AssetCourseCatalogRepository.load()` 读 `index.json` → 各 `<id>.json` → `words.json`（`Word.fromJson(raw, categoryId: 'courses')`）。
- `PracticeDomain` 加 `bool get usesCourses => this == cognitive || this == logic || this == expressive;`。
- 更新 `test/practice_domain_test.dart` 增加 `usesCourses` 断言。

- [ ] **Step 5: 运行测试通过并提交**

Run: `flutter analyze && flutter test test/practice_courses_test.dart test/practice_course_catalog_test.dart test/practice_domain_test.dart`
Expected: analyze No issues；测试全 PASS。

```powershell
git add lib/content/models/practice_course.dart lib/content/course_catalog_repository.dart lib/features/practice/practice_courses.dart lib/features/practice/practice_domain.dart test/practice_courses_test.dart test/practice_course_catalog_test.dart test/practice_domain_test.dart
git commit -m "feat(courses): 新增课程目录模型、仓库与解析适配器"
```

---

### Task 5: 练习首页课程网格

**Files:**
- Modify: `lib/features/practice/practice_home_screen.dart`
- Modify: `test/support/test_data.dart`（新增 `testCourseCatalog` / `FakeCourseCatalogRepository` / `FixedCourseCatalogRepository`）
- Modify: `test/practice_home_test.dart`

**Interfaces:**
- Consumes: Task 4 的 `courseCatalogProvider`、`resolvePracticeCourse`、`PracticeDomain.usesCourses`。
- Produces: 测试夹具 `testCourseCatalog()`（领域 1：`10101 蔬菜`（food_0..3，icon food_0.png）与 `10102 水果`（fruit_0..3，icon fruit_0.png）；领域 2：`20101 衣物`（food_0..5，icon cloth_0.png）；领域 3：`30101 食物`（food_0..5，icon food_0.png）；`words: {}`）与 `FakeCourseCatalogRepository` / `FixedCourseCatalogRepository`。

- [ ] **Step 1: 先改夹具与失败测试**

在 `test/support/test_data.dart` 加上述 `testCourseCatalog` / `FakeCourseCatalogRepository` / `FixedCourseCatalogRepository`（import `practice_course.dart` 与 `course_catalog_repository.dart`）。重写 `test/practice_home_test.dart`：`_pumpHome`/`_pumpFromToday` 增加 `courseCatalogRepositoryProvider.overrideWithValue(...)`（可传参覆盖为 `FixedCourseCatalogRepository`）。断言：
- 默认领域 1 展示 fake 课程卡 `蔬菜`、`水果` 与各自 `4 个词`，CardImage url 为 `assets/content/cards/food_0.png`、`fruit_0.png`；竖排名 `认知训练` 不变；
- 切页签 2 → `衣物`；3 → `食物`（课程卡）；6 → 仍是 8 类类别卡（`食物`/`水果`/`日常用品` 等）；4 → 空态「内容准备中」；
- 停用词：`words.disabled: ['food_0']` → 蔬菜 `3 个词`；全停用 → `0 个词` 且课程图标仍显示（不是占位图标）；`['food_1','food_2','food_3']` → 点 `蔬菜` toast「可用词不足（至少 2 个）」不跳转；
- 点 `蔬菜` → 路由进入 `/practice/1/10101` 选内容页（`select-word-food_0` 可见）；
- 845×480 横屏：用含 12 门假课程的 catalog，断言 5 列（前 5 门同一行、第 6 门下一行）、GridView 可滚动、卡片在视口内、无溢出；
- 320×640 + 1.5 字号、700×420 + 1.5 字号、360×640：不溢出（用长课程名「食物推理(初阶)」夹具之一）；360 宽时 GridView 可滚动；
- 卡片视觉：暖白 `0xFFFFFDF9`、圆角 18、margin 零；名称字号 14 粗体；词数 11 号 `0xFF8D6E63`；CardImage size ∈ [44, 100]；
- 今日页 tooltip「练习」进入练习首页仍通过；
- 课程目录加载失败（`FixedCourseCatalogRepository` 抛异常）→ 领域 1 显示错误文案 + 「重试」；切到领域 6 仍正常显示 8 类类别卡（不阻塞词库路径）。

- [ ] **Step 2: 运行测试确认失败**

Run: `flutter test test/practice_home_test.dart`
Expected: 失败（首页仍展示 8 类类别，无课程卡）。

- [ ] **Step 3: 实现 `practice_home_screen.dart` 课程网格**

- `build`：`final catalogAsync = domain.usesCourses ? ref.watch(courseCatalogProvider) : null;` 与 `wordBankProvider` 合并为 loading / error（错误文案「加载失败：$error」+ 重试按钮 `ref.invalidate(wordBankProvider)` 与（若在 watch）`ref.invalidate(courseCatalogProvider)`）/ data 三态。
- 数据态：`disabled = _disabledIds()`；领域 1/2/3 渲染 `_CourseGrid(courses: catalog.ofDomain(domain.id), catalog: catalog, bank: rawBank, disabledIds: disabled, onCourseTap: _onCourseTap)`；领域 6 仍用 `applyDisabled(rawBank, disabled)` 的 `_CategoryGrid`；空领域 `_EmptyDomain`。
- `_onCourseTap(PracticeCourse course, WordCategory resolved)`：可用词 < `PracticeTemplate.minWords` → `AppToast.show(context, '可用词不足（至少 ${PracticeTemplate.minWords} 个）')`；否则 `context.push('/practice/$_domainId/${course.courseId}')`。
- `_CourseGrid`：`LayoutBuilder` → `columns = width >= 700 ? 5 : (width >= 440 ? 3 : 2)`；`cellW = (width - 12*(columns-1)) / columns`；`coverSize = (cellW * 0.5).clamp(44.0, 100.0)`；`GridView.builder(padding: EdgeInsets.only(bottom: 8), gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: cellW))`；item 解析 `resolvePracticeCourse(course: course, catalog: catalog, bank: bank, disabledIds: disabledIds)`，传 `usableCount: practiceUsableWords(resolved).length` 给 `_CourseCard`。
- `_CourseCard`：结构照规格 §5.2（Card 暖白/置灰、圆角 18、margin 零；`Flexible + FittedBox` 包 `CardImage(url: course.icon, label: course.name, size: coverSize)`，`course.icon.isEmpty` 用 `Icons.image`；名称 14 粗体单行省略；`$usableCount 个词` 11 号 `0xFF8D6E63`；可用词 < 2 文字置灰 `0xFF9E9E9E`、底色 `0xFFEEEEEE`）。
- 保留 `_CategoryGrid` / `_CategoryCard` / `_EmptyDomain` / `_DomainMarker` / `_DomainTabs` 原行为。

- [ ] **Step 4: 运行测试通过并提交**

Run: `flutter analyze && flutter test test/practice_home_test.dart test/practice_domain_test.dart`
Expected: analyze clean；测试全 PASS。

```powershell
git add lib/features/practice/practice_home_screen.dart test/support/test_data.dart test/practice_home_test.dart
git commit -m "feat(courses): 练习首页展示三领域课程网格"
```

---

### Task 6: 选训练内容页与会话页按课程解析

**Files:**
- Modify: `lib/features/practice/practice_select_screen.dart`
- Modify: `lib/features/practice/practice_session_screen.dart`
- Modify: `test/practice_select_test.dart`
- Modify: `test/practice_session_test.dart`
- Modify: `test/practice_feedback_test.dart`

**Interfaces:**
- Consumes: Task 4 的 `resolvePracticeTopic`、`courseCatalogProvider`；Task 5 的 `FakeCourseCatalogRepository` 夹具。
- Produces: 路由 `:categoryId` 对领域 1/2/3 为 courseId（`10101`/`20101`/`30101` 于测试夹具），领域 6 仍为 `food`。

- [ ] **Step 1: 更新测试为课程路由并确认失败**

- `test/practice_select_test.dart`：`_pump` 增加 `courseCatalogRepositoryProvider.overrideWithValue(const FakeCourseCatalogRepository())`；默认 location 改 `/practice/1/10101`；「从首页点类别进入」改为 `/practice` 点 `蔬菜`（进 `/practice/1/10101`）与 `/practice?domain=2` 点 `衣物`（进 `/practice/2/20101`）；异常用例 `/practice/1/unknown` 改为 `/practice/1/19999`，词不足用例 location `/practice/1/10101` 保持 food_1..3 停用；其余断言不变。
- `test/practice_session_test.dart`：`_pumpSession` 增加 catalog override；加 `String _topic(int domainId) => switch (domainId) { 1 => '10101', 2 => '20101', 3 => '30101', 6 => 'food', _ => 'food' };`，`_start` 的 `categoryId` 缺省改为 `_topic(domainId)`；所有 `/practice/<d>/food/session` 与 `/practice/<d>/food`（d=1/2/3）改为 `_topic(d)`（domain 6 保持 food）；`泛化 tapSelect` 顶栏期望改 `蔬菜 · 找一找`；「从今日页进入」点 `蔬菜`；「非法领域」保持 `/practice/99/food/session` 并期望回首页。
- `test/practice_feedback_test.dart`：`_pumpPracticeSession` 增加 catalog override，`domainByTemplate` 映射 domain 1/2/3 时 `categoryId` 与路由改用 `_topic(domainId)`（listenTap 仍 `food`）。
- 新增测试（可在 `practice_session_test.dart`）：领域 3 课程「食物」sayWord 顶栏 `食物 · 认一认`；领域 2 课程「衣物」dragDrop 顶栏 `衣物 · 拖一拖`；`/practice/1/10101/session` 缺 extra 回退 `/practice/1/10101` 选内容页；4 词课程（fake `10101`）切 4 张后下一题 4 张卡互不重复且正确卡唯一；`FixedCourseCatalogRepository` 给课程 `10101` 的 wordIds 含未知 id 与仅 1 个可解析词时，选内容页显示「这个类别暂时没有足够的词」。

Run: `flutter test test/practice_select_test.dart test/practice_session_test.dart test/practice_feedback_test.dart`
Expected: 失败（页面仍从词库找 `10101`，显示词不足/回退）。

- [ ] **Step 2: 实现两页的解析**

`PracticeSelectScreen`：
- `build`：`domain` 校验不变；`final bankAsync = ref.watch(wordBankProvider); final catalogAsync = domain.usesCourses ? ref.watch(courseCatalogProvider) : null;`；loading（任一）→ 转圈；error（任一）→ 现有错误 UI + 重试（invalidates 两者）；data 时取 `rawBank = bankAsync.requireValue`、`catalog = catalogAsync?.value`，调 `resolvePracticeTopic(domain: domain, topicId: widget.categoryId, bank: rawBank, catalog: catalog, disabledIds: _disabledIds())`；后续 `usable` / 初始化 / `_buildContent` 逻辑不变（删除 `_findCategory`）。注意 `_initialized` 逻辑与 `_selected` 清理保持原样。
`PracticeSessionScreen`：
- 同样合并 bank / catalog 加载与错误态；data 态用 `resolvePracticeTopic` 得到 `category`；`usable = practiceUsableWords(category)`；`usableIds` 与 `selectedIds` / `valid` 检查不变；`_startSession(category, domain, start)` 不变（内部 `TrainingConfig.categoryId: category.categoryId`）；删除 `_findCategory`。

- [ ] **Step 3: 运行相关测试通过并全量回归**

Run: `flutter analyze && flutter test test/practice_select_test.dart test/practice_session_test.dart test/practice_feedback_test.dart test/practice_home_test.dart test/practice_rounds_test.dart`
Expected: analyze clean；全 PASS。

Run: `flutter test --reporter compact`
Expected: 全 PASS（无失败）。

- [ ] **Step 4: Commit**

```powershell
git add lib/features/practice/practice_select_screen.dart lib/features/practice/practice_session_screen.dart test/practice_select_test.dart test/practice_session_test.dart test/practice_feedback_test.dart
git commit -m "feat(courses): 选内容与会话按领域课程解析"
```

---

### Task 7: 文档更新、全量验证与 APK 构建

**Files:**
- Modify: `README.md`
- Modify: `assets/content/cards/ATTRIBUTION.md`（若 Task 2 已补齐则仅核对）
- Modify: `docs/superpowers/specs/2026-12-19-practice-courses-design.md`（状态改「已实施」）

**Interfaces:**
- Consumes: 全部前序任务。
- Produces: 最终验证记录与可安装 debug APK。

- [ ] **Step 1: 更新 README**

- 「练习」口径改为：7 个领域页签；领域 1 认知训练 36 门 / 2 逻辑思维 30 门 / 3 表达性语言 35 门课程网格（数据在 `assets/content/courses/`，课程图标为 ARASAAC/emoji 图卡）；领域 6 听觉训练为 8 类词库类别卡；4/5/7 空态。
- 「业务内容接入」补：课程目录由 `tools/course_catalog_data.py` 唯一维护，改完跑 `python tools/gen_course_catalog.py` 重新生成 JSON，再用 `python tools/fetch_course_cards.py` 与 `python tools/gen_course_audio.py` 补资产；课程专属新词只服务练习，不进日常 67 词词库。
- 架构速览 `features/practice/` 描述同步。

- [ ] **Step 2: 规格状态与署名核对**

把规格头部「状态：待评审」改为「状态：已实施（2026-12-19）」。核对 `ATTRIBUTION.md` 含新增课程图卡与 emoji 兜底说明。

- [ ] **Step 3: 全量验证**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
$env:JAVA_HOME = 'E:\jdk17'
$env:ANDROID_HOME = 'E:\android-sdk'
flutter analyze
flutter test --concurrency=1
flutter build apk --debug
```
Expected: analyze `No issues found!`；`flutter test` 全 PASS；APK 构建成功 `build/app/outputs/flutter-apk/app-debug.apk` 存在且时间戳更新（已知中文路径 aapt 告警非致命，忽略）。再核对：
```powershell
python -c "import json,os; ws=json.load(open('assets/content/courses/words.json',encoding='utf-8'))['words']; miss=[w['wordId'] for w in ws if not (os.path.exists(w['image']) and os.path.getsize(w['image'])>0 and os.path.exists(w['audio']) and os.path.getsize(w['audio'])>0)]; print('missing assets', len(miss))"
```
Expected: `missing assets 0`。

- [ ] **Step 4: Commit**

```powershell
git add README.md assets/content/cards/ATTRIBUTION.md docs/superpowers/specs/2026-12-19-practice-courses-design.md
git commit -m "docs(courses): 更新练习课程口径与素材署名"
```
