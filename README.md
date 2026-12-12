# ai4asd

试图用 AI 的方式为自闭症治疗撕开一道口子。

自闭症儿童训练 App（Flutter 脚手架）——基于对原版 AideKids APK 的逆向情报（`docs/竞品分析/设计文档`）重建技术框架，业务内容（题库/音频/图片）按内容包架构随时可插。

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
flutter test             # 单元/Widget 测试（102 个：判定/防抖/状态机/出题策略/页面流程）
flutter run              # 真机运行（USB 调试）
mumu.bat                 # 一键连接 MuMu 模拟器并启动热重载会话
flutter build apk --debug
```

日常调试推荐双击 `mumu.bat`：窗口保持打开，改完代码按 `r` 热重载（约 1 秒），按 `q` 退出。
`mumu.bat --check` 只检查模拟器连接，不启动应用。

## 架构速览

```
lib/
  app/          路由(go_router) / 主题 / 16:9 舞台适配（1280×720 横屏）
  core/         storage(键域) / audio(音频三实现) / net(dio) / ui(通用组件)
  content/      数据模型(宽松 fromJson) / ContentRepository 接口
                ├─ mock/    assets 打包 JSON（样例课 10101 蔬菜）
                └─ remote/  getroundres 风格 API（唯一抓包适配点）
  features/
    home/       主界面：7 分类页 + 课程图标墙 + 收藏
    training/   训练引擎：RoundEngine 状态机 + 题型模板注册表
                ├─ templates/  tapSelect（点选）/ dragDrop（拖拽）/ listenTap（听音点图）
                └─ engine/     回合状态机/判定/防抖/出题策略
    settings/   设置页（五开关即改即存）
    profile/    家长中心（孩子档案 + 家长门禁）
    eval/       认知评估骨架 + 六维雷达图
```

## 业务内容接入（内容来了怎么插）

### 1. 新课程（题库）

- 本地 mock：在 `assets/content/courses/<courseId>.json` 添加词表/模板声明（参考 `10101.json`），注册表由 `dart run tools/gen_catalog.dart` 重新生成。
- 远端服务端：实现 `getroundres` 风格 API，`lib/main.dart` 切换 `ContentRepoChoice.remote(baseUrl:...)` 一行生效。响应结构定稿只改 `RemoteContentRepository.adaptRoundResponse()` 一处。

### 2. 新题型模板

实现 `RoundTemplate`（`lib/features/training/engine/round_callbacks.dart`），在 `template_registry.dart` 注册即可——已预留扩展位：遮罩找不同/篮子/方向/数字/序列/拼图/汉字描红/填色/迷宫。

### 3. 音频素材

放入 `assets/audio/`（命名见 `core/audio/audio_assets.dart`），`main.dart` 把 `SilentAudioService` 换成 `AudioplayersService()` 一行生效。题面图片放 `assets/content/cards/`，回合数据 `url` 字段填相对路径即可。

## 素材来源与口径（重要）

- 160 个课程图标复用自原版 APK 导出（`docs/竞品分析/业务模块`）。
- **分类页号 ≠ 课号前缀**：第 5 页「数学思维」课号是 7xxxx、第 7 页「精细动作」是 5xxxx——代码一律读 catalog.json 显式 kindId/categoryId，禁止前缀推断。
- 142 张 UUID 命名 UI 素材暂未入库（语义不明，需先人工标注）。
- 原版 getroundres 顶层结构未还原（需抓包），数据模型已用宽松解析 + 未知字段保留兜底。

详细计划与风险清单见 `.claude/plans/proud-singing-rain.md`（或会话记录）。
