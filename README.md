# ai4asd

试图用 AI 的方式为自闭症治疗撕开一道口子。

自闭症儿童训练 App（Flutter）——定位为「每日训练助手」：每天告诉家长练什么、让孩子在真实生活里开口、自动记录并展示进步。内容以本地词库（8 类 67 词）为唯一入口，全功能离线可用。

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
flutter test             # 单元/Widget 测试（判定/防抖/状态机/出题策略/补练/页面流程）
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
  features/
    today/      今日计划：认一认 / 要哪个 / 听指令
    practice/   练习：7 个领域页签（4 个有内容）× 4 种练法（找一找/拖一拖/认一认/听一听）
    training/   训练引擎：RoundEngine 状态机 + 题型模板注册表
                ├─ templates/  sayWord / listenTap / tapSelect / dragDrop / sequenceTap
                └─ engine/     回合状态机/判定/防抖/出题策略
    settings/   设置页（五开关即改即存）+ 词库管理
    profile/    家长中心（孩子档案 + 家长门禁）
    eval/       认知评估骨架 + 六维雷达图
```

## 业务内容接入（内容来了怎么插）

### 1. 词库（唯一内容源）

- 词库在 `assets/content/words/*.json`（8 类 67 词），`index.json` 的 `categoryIds` 决定类别顺序。
- 新增词：在对应类别 JSON 加词条（`wordId` / `name` / `image` / `audio` / `tier`），图卡放 `assets/content/cards/`，词音放 `assets/audio/words/`（命名见 `core/audio/audio_assets.dart`）。
- 每日三项与练习共用同一词库；停用词在 设置 → 词库管理 调整，练习页按停用后的可用词数实时启用/禁用入口。

### 2. 新题型模板

实现 `RoundTemplate`（`lib/features/training/engine/round_callbacks.dart`），在 `template_registry.dart` 注册即可；练习入口只需在 `features/practice/practice_template.dart` 增加枚举项并在 `practice_rounds.dart` 生成对应回合；领域→练法的映射在 `features/practice/practice_domain.dart`。

### 3. 音频素材

放入 `assets/audio/`（命名见 `core/audio/audio_assets.dart`）；`main.dart` 已注入 `AudioplayersService`（资源缺失时静默降级，单测使用 `SilentAudioService`）。题面图片放 `assets/content/cards/`，回合数据 `url` 字段填相对路径即可。

## 素材来源与口径（重要）

- 词库图卡与词音由 `tools/fetch_word_cards.dart` / `tools/gen_tts_audio.py` 生成，全部本地打包、离线可用。
- 缺图走占位卡面（`core/ui/placeholder_image.dart`），缺音静默降级，不阻塞训练。
- 旧版 160 课课程墙、课程目录与远端内容仓库已移除；内容演进以词库为唯一入口。
