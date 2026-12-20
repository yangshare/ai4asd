# ai4asd

试图用 AI 的方式为自闭症治疗撕开一道口子。

自闭症儿童训练 App（Flutter）——定位为「每日训练助手」：每天告诉家长练什么、让孩子在真实生活里开口、自动记录并展示进步。内容以本地词库（8 类 67 词，服务每日三项与听觉训练）+ 练习课程目录（认知训练 36 / 逻辑思维 30 / 表达性语言 33 门课程，290 个课程专属词条）为入口，全功能离线可用。

## 环境要求

- Flutter stable ≥ 3.50（本机已装：`E:\flutter`，国内镜像已配置用户级环境变量）
- Android SDK（`E:\android-sdk`，含 NDK 28.2）+ JDK 17（`E:\jdk17`）
- 新终端会自动生效 PATH；手工会话需先：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
$env:JAVA_HOME = 'E:\jdk17'
$env:ANDROID_HOME = 'E:\android-sdk'
```

### 中文路径的构建兜底（重要）

项目路径含中文（`E:\开源项目\自闭症\ai4asd`），已做三层处理（见 `android/gradle.properties` 与 `android/build.gradle.kts`）：

1. `android.overridePathCheck=true`：豁免 AGP 非 ASCII 路径检查；
2. `kotlin.incremental=false`：Kotlin 增量缓存 .tab 在中文路径下会损坏，已关闭；
3. **非 :app 子工程构建目录重定向到 `E:\ai4asd-build\`**（CMake JSON 会把构建路径写进模型，中文路径导致 gson 解析失败）；`:app` 保持约定路径 `build/app/`，flutter 工具正常取 APK。

换到 ASCII 路径仓库后，这三条都可以删除。


## 常用命令

```powershell
flutter analyze          # 静态检查（当前 0 issue）
flutter test             # 单元/Widget 测试（判定/防抖/状态机/出题策略/练习/页面流程）
flutter run              # 真机运行（USB 调试）
mumu.bat                 # 一键连接 MuMu 模拟器并启动热重载会话
flutter build apk --debug
```

日常调试推荐双击 `mumu.bat`：窗口保持打开，改完代码按 `r` 热重载（约 1 秒），按 `q` 退出。
`mumu.bat --check` 只检查模拟器连接，不启动应用。

## 架构速览

```
lib/
  app/          路由(go_router) / 主题
  core/         storage(键域) / audio(音频实现) / ui(通用组件)
  content/      词库模型（宽松 fromJson）/ WordBankRepository（assets/content/words/）
                课程目录模型 PracticeCourse/CourseCatalog / CourseCatalogRepository（assets/content/courses/）
  features/
    today/      今日计划：认一认 / 要哪个 / 听指令
    practice/   练习：7 个领域页签；领域 1 认知训练 = 36 门课程网格（找一找），
                领域 2 逻辑思维 = 30 门课程网格（配一配 / 选一选 / 分一分 / 排一排 / 记一记 / 放一放；16 门先进入「请选择训练内容」单选页，14 门点卡直达会话），
                领域 3 表达性语言 = 33 门课程网格（认一认），
                领域 6 听觉训练 = 8 类词库类别卡（听一听）；4/5/7 内容准备中
    training/   训练引擎：RoundEngine 状态机 + 题型模板注册表
                ├─ templates/  sayWord / listenTap / tapSelect / dragDrop / sequenceTap /
                │               logicMatch / logicChoice / logicClassify / logicOrder / logicMemory / logicPlace
                └─ engine/     回合状态机/判定/防抖/出题策略
    settings/   设置页（五开关即改即存）+ 词库管理
    profile/    家长中心（孩子档案 + 家长门禁）
    eval/       认知评估骨架 + 六维雷达图
```

## 业务内容接入（内容来了怎么插）

### 1. 词库（每日三项 + 领域 6 听觉训练）

- 词库在 `assets/content/words/*.json`（8 类 67 词），`index.json` 的 `categoryIds` 决定类别顺序。
- 新增词：在对应类别 JSON 加词条（`wordId` / `name` / `image` / `audio` / `tier`），图卡放 `assets/content/cards/`，词音放 `assets/audio/words/`（命名见 `core/audio/audio_assets.dart`）。
- 每日三项与领域 6 共用同一词库；停用词在 设置 → 词库管理 调整，练习页按停用后的可用词数实时启用/禁用入口（课程里复用到的现有词同样受停用影响）。

### 2. 练习课程目录（领域 1/2/3）

- 课程目录在 `assets/content/courses/`：`index.json`（领域列表）、`1.json`/`2.json`/`3.json`（36/30/33 门课程，字段 `courseId`/`name`/`icon`/`wordIds`；领域 2 课程另有 `template` 且 `wordIds` 为空）、`words.json`（290 个课程专属新词条）、`logic.json`（领域 2 的 30 门课题池，共 308 题，其中 `20119 方位` 为 4 组 × 10 题 `logicPlace` 拖拽落点；每题为 `TrainingRound` 可解析的 JSON；16 门课另带 `contents` 子内容列表 `{id,label,roundKeys}`）。
- 领域 1/2/3 课程表（含领域 2 课程名称 / 图标 / 题型模板）与新词表唯一数据源是 `tools/course_catalog_data.py`（99 门课程表 + 卡片集 + 新词表）；修改后依次运行：
  ```powershell
  python tools/gen_course_catalog.py      # 重新生成 assets/content/courses/index.json、1/2/3.json、words.json
  python tools/fetch_course_cards.py      # 抓取/兜底课程图卡（幂等，--only/--force）
  python tools/gen_course_audio.py        # 生成课程词音（幂等，--only/--force）
  ```
- 领域 2 题目内容数据源是 `tools/logic_course_data.py`（14 门自动题参数 + 16 门手工题表；课程模板取自 `2.json`）；其中 `20119 方位` 由 `(scene, n)` 场景图改为 `logicPlace`（参照物 + 物品 + 两个方位落点区，`layout` ∈ `table_lr/table_ud/bowl_io/house_fb`）。修改后依次运行：
  ```powershell
  python tools/gen_logic_courses.py       # 生成 assets/content/courses/logic.json
  python tools/gen_logic_images.py        # 生成剪影图 / 是·否选项图 / 方位合成场景图 / 碗前沿遮挡层（幂等，--force）
  python tools/gen_logic_audio.py         # 按 logic.json 的 questionAudio / questionString 生成题干语音（幂等，--force / --only）
  ```
- 课程专属新词只服务练习，不写入 `assets/content/words/`，不进入今日计划 / 进步页词表 / 词库管理；课程图标取本课程某张卡片图（ARASAAC 免费图卡、emoji 渲染或项目自绘）。领域 2 有子内容的 16 门课先进入单选「请选择训练内容」页（`logic.json` 的 `contents`，选中项经 `?content=<id>` 传给会话），其余 14 门点卡直达逻辑会话；领域 1/3 仍走选训练内容页。
- 课程解析：`lib/features/practice/practice_courses.dart` 的 `resolvePracticeCourse` / `resolvePracticeTopic` 把领域 1/3 课程适配成 `WordCategory`，复用现有回合生成与引擎；领域 2 由 `CourseCatalog.logicRoundsOf` 取题池、`CourseCatalog.logicContentsOf` 取子内容，`lib/features/practice/practice_logic_rounds.dart` 的 `buildLogicRounds` / `logicTrainingConfig` / `logicRoundsForContent` 组装并过滤逻辑会话。

### 3. 新题型模板

实现 `RoundTemplate`（`lib/features/training/engine/round_callbacks.dart`），在 `template_registry.dart` 注册即可；领域 1/3/6 练习入口只需在 `features/practice/practice_template.dart` 增加枚举项并在 `practice_rounds.dart` 生成对应回合；领域 2 六种逻辑题型定义在 `features/practice/practice_logic_template.dart`（`LogicTemplate`）与 `practice_logic_rounds.dart`。领域→练法的映射在 `features/practice/practice_domain.dart`。

### 4. 音频素材

放入 `assets/audio/`（命名见 `core/audio/audio_assets.dart`）；`main.dart` 已注入 `AudioplayersService`（资源缺失时静默降级，单测使用 `SilentAudioService`）。题面图片放 `assets/content/cards/`，回合数据 `url` 字段填相对路径即可。领域 2 题干语音放 `assets/audio/courses/logic_*.mp3`（由 `tools/gen_logic_audio.py` 生成，`logic.json` 的 `questionAudio` 引用）。

## 素材来源与口径（重要）

- 词库图卡与词音由 `tools/fetch_word_cards.dart` / `tools/gen_tts_audio.py` 生成，全部本地打包、离线可用。
- 课程图卡与词音由 `tools/fetch_course_cards.py` / `tools/gen_course_audio.py` 生成：256 张取自 ARASAAC（CC BY-NC-SA 4.0），24 张为系统 emoji 渲染、10 张为项目自绘；领域 2 的剪影图（`sil_*.png` 21 张）、是 / 否选项图（`answer_yes.png`、`answer_no.png`）、方位合成场景图（`scene_fangwei_1..10.png` 10 张，含左右两张；仍保留，20119 图标用 `scene_fangwei_1`）、碗前沿遮挡层（`fangwei_bowl_front.png` 1 张，由既有碗图卡派生）由 `tools/gen_logic_images.py` 基于既有 ARASAAC 图卡自生成，题干语音由 `tools/gen_logic_audio.py` 生成；署名见 `assets/content/cards/ATTRIBUTION.md`。
- 缺图走占位卡面（`core/ui/placeholder_image.dart`），缺音静默降级，不阻塞训练。
- 旧版 160 课课程墙与远端内容仓库已移除；练习三领域现由课程目录网格驱动（竞品课程 ID/数量对齐，图标与卡片为自有/开源素材）。
