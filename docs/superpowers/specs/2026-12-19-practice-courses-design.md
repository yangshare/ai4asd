# ai4asd 练习三领域课程体系补齐设计规格

- 日期：2026-12-19
- 状态：已实施（2026-12-19）
- 关联：`docs/superpowers/specs/2026-12-19-practice-module-design.md`（练习模块现行规格，本规格只改其 §4/§5 的数据来源与首页网格）
- 用户口径（2026-12-19 已确认）：**以课程图标主题为准** —— 课程 ID 与数量严格对齐 `docs/竞品分析/业务模块/` 的 36 / 30 / 35 门（一个不能少），课程名称和内部卡片按图标展示的真实主题命名与配卡；课程图标和图卡使用现有 ARASAAC 图卡或免费开源素材，不复制竞品图标 PNG。

## 1. 背景与目标

**现状**：练习首页 7 个领域页签中，1 认知训练 / 2 逻辑思维 / 3 表达性语言 / 6 听觉训练都展示同一套 8 类词库类别卡（食物 / 水果 / 日常用品 / 动物 / 身体部位 / 衣物 / 交通工具 / 动作词）；1/2/3 领域分别跑 tapSelect / dragDrop / sayWord。

**竞品对照**：`docs/竞品分析/业务模块/` 的 01_认知训练 有 36 门课程（10101~10136）、02_逻辑思维 有 30 门（20101~21201）、03_表达性语言 有 35 门（30101~30135），共 101 门，每门有独立课程图标。清单.md 的名称多来自字符串池邻近配对，大量为「—」且与图标内容明显冲突（如 10101 写「形状空间」而图标是胡萝卜、实锤词表是 34 个蔬菜；10110 写「10以内加法」而图标是粉色 T 恤）。因此本规格以**图标主题**作为课程名称与卡片的真实口径，课程 ID 与数量严格对齐清单。

**目标**：

- 领域 1/2/3 的练习首页改为展示各自完整的课程网格（36 / 30 / 35 门，一个不少），课程卡有图标、名称、可用词数；
- 每门课程有独立卡片集（至少 4 张，蔬菜 34 张按实锤词表），卡片图片与词音全部本地离线可用；
- 点课程进入现有「请选择训练内容」→ 会话 → 结算链路，模式 / 示范卡 / 卡片数 / 无记录约定全部不变；
- 领域 6 听觉训练保持现有 8 类词库类别卡不变；领域 4/5/7 保持空态。

**成功标准**：

- 领域 1 页有 10101~10136 全部 36 门课程；领域 2 有 30 门；领域 3 有 35 门；数量与 ID 与 `业务模块/*/清单.md` 完全一致；
- 每门课程可点进选内容页并完整跑通 10 题（或拖拽组）会话；
- 每门课程图标、每张卡片的图片与词音都是本地资源且可加载；
- 不写训练记录；`flutter analyze` clean、全部测试通过、debug APK 可构建。

## 2. 范围

### 2.1 本期交付

1. 课程目录数据：`assets/content/courses/index.json`、`1.json`、`2.json`、`3.json`、`words.json`（101 门课程 + 约 272 个新词条）；
2. 课程图卡（ARASAAC 免费图卡，缺图/难检索项用自绘 emoji 卡兜底）与词音（edge-tts 晓晓，-10%，静音裁剪）；
3. 模型与仓库：`PracticeCourse` / `CourseCatalog` / `AssetCourseCatalogRepository` / `courseCatalogProvider`；
4. 练习首页：领域 1/2/3 改用可滚动课程网格（宽屏 5 列，窄屏 3/2 列）；领域 6 保留 8 类类别网格；
5. 选训练内容页 / 会话页：按 `domainId + topicId` 解析课程（1/2/3）或词库类别（6），复用 `buildPracticeRounds` 与引擎；
6. 生成工具：`tools/course_catalog_data.py`、`tools/gen_course_catalog.py`、`tools/fetch_course_cards.py`、`tools/gen_course_audio.py`；
7. 测试更新与新增（课程目录完整性与资产可加载、首页课程网格、选内容/会话按课程跑通）。

### 2.2 本期不做

- 社交语言 / 数学思维 / 精细动作 三个空领域的内容；
- 词库管理页管理课程专属新词（仅现有 8 类 67 词仍由词库管理开关控制；复用到的现有词停用后课程里同步生效）；
- 新题型 / 新交互（领域 → 练法映射不变：1 tapSelect、2 dragDrop、3 sayWord、6 listenTap）；
- 课程专属新词进入今日计划 / 进步页词表 / 每日三项；
- 课程收藏、学习进度、跨会话记忆（同现行练习规格 §2.2）；
- 复制竞品课程图标 PNG 或竞品训练素材（142 张素材图集为 UI 零件，不使用）。

## 3. 备选方案与取舍

| 方案 | 做法 | 取舍 |
|---|---|---|
| A（选定）课程 = 独立卡片集 | 新建课程目录资产（101 门课程 + 专属词条字典），领域 1/2/3 首页展示课程网格；课程解析成现有 `WordCategory` 复用到现有链路 | 改动集中在数据层 + 首页 + 两个页面取数；引擎 / 回合生成 / 模板 / 记录零改动；新词不污染 67 词日常词库 |
| B 课程 = 现有 8 类词库换皮 | 每门课程映射到 8 类之一，只换图标名 | 101 门课内容高度重复（同「食物」出现十几门），不满足「课程里面的卡片也要搞定」 |
| C 课程 = 新增独立题型系统 | 每门课自定义玩法 | 违背现行规格「领域 = 练法」与用户截图口径，工作量与风险失控 |

**选定 A**：课程是「有独立卡片集的练习主题」，通过 `WordCategory` 适配器接入现有 `buildPracticeRounds` / `RoundEngine` / 模板 / `PracticeScaffold`。

## 4. 数据设计

### 4.1 资产文件

`assets/content/courses/index.json`：

```json
{"domainIds": [1, 2, 3]}
```

`assets/content/courses/<domainId>.json`：

```json
{
  "domainId": 1,
  "courses": [
    {
      "courseId": "10101",
      "name": "蔬菜",
      "icon": "assets/content/cards/veg_huluobo.png",
      "wordIds": ["veg_baicai", "veg_huanggua", "..."]
    }
  ]
}
```

- `courseId` 严格取自清单；`name` 按图标主题；`icon` 取本课程某张卡片图（不复制竞品图标文件，不另存图标副本）；`wordIds` 按显示顺序。
- `assets/content/courses/words.json`：课程专属新词条字典（现有 67 词不重复登记，课程用现有 `wordId` 引用）：

```json
{
  "words": [
    {
      "wordId": "veg_baicai",
      "name": "白菜",
      "image": "assets/content/cards/veg_baicai.png",
      "audio": "assets/audio/words/veg_baicai.mp3"
    }
  ]
}
```

- 新图卡仍放 `assets/content/cards/<wordId>.png`（pubspec 已声明该目录），新词音放 `assets/audio/words/<wordId>.mp3`（已声明）；pubspec 新增 `assets/content/courses/`。
- 可选 `confusables: [wordId]`：同音 / 近音易混词，由 `tools/course_catalog_data.py` 的 `CONFUSABLE_PAIRS` 双向生成（如 `shape_xinxing` 心形 ↔ `shape_xingxing` 星形）；练习 tapSelect / listenTap 候选中与目标词互斥。
- 课程专属新词 `tier` 默认 2、`aliases` 为空、不参与词库管理 / 今日计划。

### 4.2 模型与仓库

`lib/content/models/practice_course.dart`：

- `PracticeCourse`：`courseId`、`domainId`、`name`、`icon`、`wordIds`，宽松 `fromJson(json, domainId: ...)`。
- `CourseCatalog`：`Map<int, List<PracticeCourse>> coursesByDomain`、`Map<String, Word> words`；`ofDomain(int)`、`findCourse(int domainId, String courseId)`、`wordById(String)`（先查 `words`，调用方再回退 `WordBank`）。

`lib/content/course_catalog_repository.dart`（仿 `word_bank_repository.dart`）：

```dart
abstract class CourseCatalogRepository {
  Future<CourseCatalog> load();
}
class AssetCourseCatalogRepository implements CourseCatalogRepository { ... }
final courseCatalogRepositoryProvider = Provider<CourseCatalogRepository>(
  (ref) => const AssetCourseCatalogRepository());
final courseCatalogProvider = FutureProvider<CourseCatalog>(
  (ref) => ref.watch(courseCatalogRepositoryProvider).load());
```

### 4.3 课程解析适配器

`lib/features/practice/practice_courses.dart`：

```dart
/// 课程 + 词库 + 课程专属词 → WordCategory（categoryId = courseId，name = 课程名）。
/// 找不到的 wordId 跳过；停用覆盖复用 applyDisabled 归一化规则。
WordCategory resolvePracticeCourse({
  required PracticeCourse course,
  required CourseCatalog catalog,
  required WordBank bank,
  required Set<String> disabledIds,
});

/// 统一解析当前练习主题（领域 1/2/3 走课程；领域 6 走词库类别）。
/// 非法/不存在返回 null。
WordCategory? resolvePracticeTopic({
  required PracticeDomain domain,
  required String topicId,
  required WordBank bank,
  required CourseCatalog? catalog,
  required Set<String> disabledIds,
});
```

- 词条查找优先级：现有 `bank.byId(wordId)` → 课程字典 `catalog.wordById(wordId)`；取到的 `Word` 重新挂 `categoryId = course.courseId`，经 `applyDisabled(WordBank([cat]), disabledIds)` 得到最终类别。
- 停用词规则不变：可用词 < 2 的课程卡置灰 + 点击 toast「可用词不足（至少 2 个）」；选内容 / 会话页异常态文案不变。

## 5. 页面与导航

### 5.1 路由

路由不变：`/practice`、`/practice/:domainId/:topicId`、`/practice/:domainId/:topicId/session`。领域 1/2/3 的 `:topicId` 是 `courseId`（如 `10101`），领域 6 的 `:topicId` 仍是 `categoryId`（如 `food`）。`PracticeStartConfig.categoryId` 字段名保留，值写课程 ID。

### 5.2 练习首页

- `PracticeDomain` 增加 `bool get usesCourses`：id ∈ {1, 2, 3} 为 true。
- 数据加载：
  - 始终 `ref.watch(wordBankProvider)`；
  - 当前领域 `usesCourses` 时追加 `ref.watch(courseCatalogProvider)`；
  - 任一 loading → 转圈；任一 error → 错误文案 + 重试（`ref.invalidate` 两个 provider）。
- 领域 1/2/3：`_CourseGrid` 展示 `catalog.ofDomain(domain.id)` 全部课程：
  - 列数：可用宽度 `w ≥ 700` → 5 列；`w ≥ 440` → 3 列；否则 2 列；
  - `mainAxisExtent = cellW`（正方形卡）；`crossAxisSpacing = mainAxisSpacing = 12`；始终可纵向滚动（`GridView.builder` 默认物理），`padding: EdgeInsets.only(bottom: 8)`；
  - 卡片：暖白底 `0xFFFFFDF9`、圆角 18、无外边距；`CardImage(course.icon, label: course.name, size: coverSize)`，`coverSize = (cellW * 0.5).clamp(44, 100)`；名称 14 粗体单行省略；`N 个词` 11 号 `0xFF8D6E63`；高度不足用现有 `Flexible + FittedBox` 兜底，320 宽 + 1.5 字号不溢出；
  - 可用词数 = `practiceUsableWords(resolvePracticeCourse(...)).length`；0 词显示占位图标 + `0 个词`，< 2 置灰、点击 toast；
  - 点击可用课程 → `context.push('/practice/$domainId/${course.courseId}')`。
  - 845×480 横屏：5 列，首屏可见 2 行（10 门）+ 第 3 行部分露出，可滚动。
- 领域 6：沿用现有 `_CategoryGrid`（4 列 × 2 行一屏不滚动等全部行为不变）。
- 领域 4/5/7：沿用空态「内容准备中」。
- `_DomainMarker`、底部 7 页签不变。

### 5.3 选训练内容页 / 会话页

- 两页按 `resolvePracticeTopic` 取当前主题：
  - 领域 1/2/3 需同时等词库与课程目录加载；领域 6 只等词库；
  - 课程不存在或可用词 < 2 → 现有异常态（「这个类别暂时没有足够的词」+ 返回）；
  - 非法/空领域 → 现有回退 `/practice`。
- 选内容页词卡、模式、全选/取消全选/开始校验、`PracticeStartConfig` 构造全部不变；词卡来自课程解析后的可用词。
- 会话页 `buildPracticeRounds(category: 主题, template: domain.template!, ...)`、`TrainingConfig.categoryId = 主题.categoryId`；顶栏左区显示 `课程名 · 练法名`；其余（示范卡、2/3/4 张、结算三按钮、无记录）不变。

## 6. 课程目录（101 门）

卡片集代号（括号内为卡片数；「+」表示复用现有词）：

| 代号 | 名称 | 词条 |
|---|---|---|
| food | 食物（现有 10） | 饼干 酸奶 面条 米饭 鸡蛋 面包 包子 汤 糖果 香肠 |
| fruit | 水果（9） | 现有 8 + 柠檬 |
| animal | 动物（13） | 现有 8 + 长颈鹿 大象 猴子 狮子 熊猫 |
| body | 身体部位（现有 8） | 鼻子 肚子 耳朵 脚 手 头发 眼睛 嘴巴 |
| cloth | 衣物（现有 8） | 裤子 帽子 手套 外套 袜子 围巾 鞋 衣服 |
| vehicle | 交通工具（现有 8） | 船 飞机 公交车 火车 摩托车 汽车 消防车 自行车 |
| action | 动作（现有 8） | 吃 喝 走 跑 坐 睡 洗手 抱 |
| daily | 日常用品（现有 9） | 杯子 勺子 碗 毛巾 牙刷 梳子 香皂 纸巾 球 |
| veg | 蔬菜（34，实锤词表） | 白菜 黄瓜 南瓜 辣椒 土豆 毛豆 生姜 苦瓜 白萝卜 胡萝卜 西兰花 西红柿 茄子 玉米 大蒜 上海青 卷心菜 丝瓜 洋葱 蘑菇 西葫芦 紫甘蓝 菠菜 莲藕 豌豆 花菜 大葱 芹菜 长豆角 四季豆 竹笋 红薯 冬瓜 山药 |
| person | 人物（9） | 爸爸 妈妈 爷爷 奶奶 哥哥 姐姐 弟弟 妹妹 宝宝 |
| drink | 饮品（8） | 牛奶 果汁 水 茶 咖啡 汽水 可乐 + 酸奶 |
| toy | 玩具（8） | 积木 娃娃 机器人 拼图 小熊 风筝 气球 陀螺 |
| color | 颜色（9） | 红色 黄色 蓝色 绿色 橙色 紫色 黑色 白色 粉色 |
| shape | 形状（8） | 圆形 正方形 三角形 星形 长方形 椭圆形 心形 菱形 |
| furniture | 家具（8） | 沙发 床 桌子 椅子 衣柜 书架 台灯 镜子 |
| playground | 游乐场（8） | 滑梯 秋千 跷跷板 旋转木马 摩天轮 蹦床 沙坑 摇摇马 |
| appliance | 家用电器（8） | 电视 冰箱 洗衣机 空调 电风扇 微波炉 电脑 相机 |
| place | 场所（8） | 商店 超市 医院 学校 公园 银行 餐厅 图书馆 |
| habit | 生活习惯（9） | 刷牙 洗脸 洗澡 梳头 穿衣 吃饭 睡觉 上厕所 + 洗手（action_xishou） |
| weather | 天气（8） | 晴天 多云 下雨 下雪 刮风 打雷 彩虹 阴天 |
| plant | 植物·花朵（8） | 树 花 草 叶子 仙人掌 竹子 向日葵 玫瑰 |
| stationery | 文具（8） | 铅笔 钢笔 橡皮 尺子 书包 本子 剪刀 彩笔 |
| number | 数字（10） | 一 二 三 四 五 六 七 八 九 十 |
| emotion | 表情（8） | 开心 伤心 生气 害怕 惊讶 累 害羞 平静 |
| season | 季节（4） | 春天 夏天 秋天 冬天 |
| time | 时间（8） | 早上 中午 下午 晚上 今天 明天 昨天 时钟 |
| instrument | 乐器（8） | 鼓 钢琴 吉他 小提琴 喇叭 笛子 铃铛 木琴 |
| festive | 传统美食（8） | 饺子 馒头 粽子 汤圆 月饼 年糕 春卷 + 包子（food_baozi） |
| money | 钱币（8） | 钱 钱包 硬币 纸币 银行卡 购物袋 手机 存钱罐 |
| nature | 自然物（8） | 木头 石头 树枝 沙子 泥土 贝壳 松果 + 树叶（plant_yezi） |
| build | 搭建（8） | 房子 城堡 桥 塔 帐篷 山洞 墙 + 积木（toy_jimu） |
| safety | 安全标识（8） | 红绿灯 斑马线 禁止吸烟 安全出口 小心地滑 当心触电 禁止触摸 警告标志 |
| direction | 方向（8） | 左 右 上 下 前 后 直走 转弯 |
| job | 职业（8） | 医生 护士 警察 消防员 老师 厨师 司机 农民 |
| space | 空间方位（8） | 上面 下面 里面 外面 前面 后面 旁边 中间 |
| letter | 字母（8） | A B C D E F G H |
| scenery | 自然风景（8） | 山 河 海 湖 森林 瀑布 沙滩 天空 |
| tool | 工具（6） | 手电筒 钥匙 锁 雨伞 电池 锤子 |
| festival | 节日装饰（6） | 灯笼 烟花 鞭炮 春联 红包 福字 |

新词总量 272（34 蔬菜 + 1 水果 + 5 动物 + 9 人物 + 7 饮品 + 8 玩具 + 9 颜色 + 8 形状 + 8 家具 + 8 游乐场 + 8 家电 + 8 场所 + 8 生活习惯 + 8 天气 + 8 植物 + 8 文具 + 10 数字 + 8 表情 + 4 季节 + 8 时间 + 8 乐器 + 7 传统美食 + 8 钱币 + 7 自然物 + 7 搭建 + 8 安全标识 + 8 方向 + 8 职业 + 8 空间方位 + 8 字母 + 8 自然风景 + 6 工具 + 6 节日装饰）。新词 `wordId` 命名：`<set>_<拼音 slug>`（数字 `number_1..10`、字母 `letter_a..h`、妈妈复用已有图卡 id `person_mom`）。

### 6.1 领域 1 认知训练（tapSelect，36 门）

| courseId | 课程名 | 卡片集 | 图标词 |
|---|---|---|---|
| 10101 | 蔬菜 | veg | veg_huluobo |
| 10102 | 水果 | fruit | fruit_ningmeng |
| 10103 | 动物 | animal | animal_changjinglu |
| 10104 | 交通工具 | vehicle | vehicle_qiche |
| 10105 | 食物 | food | food_mianbao |
| 10106 | 交通标志 | safety | safety_honglvdeng |
| 10107 | 身体部位 | body | body_shou |
| 10108 | 人物 | person | person_baobao |
| 10109 | 动作 | action | action_pao |
| 10110 | 衣物 | cloth | cloth_yifu |
| 10111 | 帽子与配饰 | cloth | cloth_maozi |
| 10112 | 饮品 | drink | drink_guozhi |
| 10113 | 玩具 | toy | toy_jimu |
| 10114 | 颜色 | color | color_hongse |
| 10115 | 形状 | shape | shape_zhengfangxing |
| 10116 | 家具 | furniture | furniture_shafa |
| 10117 | 游乐场 | playground | playground_motianlun |
| 10118 | 家用电器 | appliance | appliance_xiangji |
| 10119 | 场所 | place | place_shangdian |
| 10120 | 生活习惯 | habit | habit_xizao |
| 10121 | 天气 | weather | weather_duoyun |
| 10122 | 植物 | plant | plant_cao |
| 10123 | 家人 | person | person_nainai |
| 10124 | 文具 | stationery | stationery_qianbi |
| 10125 | 数字 | number | number_3 |
| 10126 | 表情 | emotion | emotion_kaixin |
| 10127 | 季节 | season | season_chuntian |
| 10128 | 时间 | time | time_shizhong |
| 10129 | 乐器 | instrument | instrument_gu |
| 10130 | 花朵 | plant | plant_meigui |
| 10131 | 传统美食 | festive | festive_zongzi |
| 10132 | 钱币 | money | money_qianbao |
| 10133 | 自然物 | nature | nature_mutou |
| 10134 | 搭建 | build | toy_jimu |
| 10135 | 安全标识 | safety | safety_jinggao |
| 10136 | 方向 | direction | direction_zhuanwan |

### 6.2 领域 2 逻辑思维（dragDrop，30 门）

| courseId | 课程名 | 卡片集 | 图标词 |
|---|---|---|---|
| 20101 | 冬季衣物 | cloth | cloth_shoutao |
| 20102 | 衣物 | cloth | cloth_wazi |
| 20103 | 动物配对 | animal | animal_gou |
| 20104 | 食物分类 | food | food_mifan |
| 20201 | 情绪表达 | emotion | emotion_shengqi |
| 20301 | 植物观察 | plant | plant_shu |
| 20401 | 树木 | plant | plant_zhuzi |
| 20501 | 玩具 | toy | toy_fengzheng |
| 20601 | 天气 | weather | weather_xiayu |
| 20602 | 动物 | animal | animal_xiongmao |
| 20603 | 宠物 | animal | animal_gou |
| 20604 | 传统美食 | festive | festive_jiaozi |
| 20605 | 日常用品 | daily | daily_beizi |
| 20606 | 水果 | fruit | fruit_xiangjiao |
| 20607 | 职业 | job | job_xiaofangyuan |
| 20701 | 颜色 | color | color_lanse |
| 20702 | 蔬菜 | veg | veg_baicai |
| 20801 | 小动物 | animal | animal_tuzi |
| 20901 | 空间方位 | space | space_shangmian |
| 21001 | 食物推理(初阶) | food | food_jidan |
| 21002 | 分类推理(中阶) | daily | daily_qiu |
| 21003 | 顺序推理(高阶) | time | time_zaoshang |
| 21004 | 图形推理(初阶) | shape | shape_sanjiaoxing |
| 21005 | 图形推理(中阶) | shape | shape_yuanxing |
| 21006 | 职业推理(高阶) | job | job_jingcha |
| 21007 | 数据观察(初阶) | number | number_1 |
| 21008 | 绘画推理(中阶) | stationery | stationery_qianbi |
| 21009 | 生活推理(高阶) | build | build_fangzi |
| 21101 | 安全规则 | safety | safety_jinggao |
| 21201 | 分类配对 | mixed（苹果 香蕉 胡萝卜 西红柿 狗 猫 汽车 公交车） | fruit_pingguo |

### 6.3 领域 3 表达性语言（sayWord，35 门）

| courseId | 课程名 | 卡片集 | 图标词 |
|---|---|---|---|
| 30101 | 蔬菜 | veg | veg_nangua |
| 30102 | 水果 | fruit | fruit_juzi |
| 30103 | 动物 | animal | animal_houzi |
| 30104 | 交通工具 | vehicle | vehicle_gongjiao |
| 30105 | 日常用品 | daily | daily_xiangzao |
| 30106 | 工具 | tool | tool_shoudiantong |
| 30107 | 动作 | action | action_bao |
| 30108 | 日常物品 | daily | daily_shaozi |
| 30109 | 卫生习惯 | habit | action_xishou |
| 30110 | 衣物 | cloth | cloth_yifu |
| 30111 | 食物 | food | food_xiangchang |
| 30112 | 饮品 | drink | drink_guozhi |
| 30113 | 玩具 | toy | toy_jiqiren |
| 30114 | 颜色 | color | color_lvse |
| 30115 | 形状 | shape | shape_sanjiaoxing |
| 30116 | 认识动物 | animal | animal_daxiang |
| 30117 | 游乐场 | playground | playground_motianlun |
| 30118 | 家用电器 | appliance | appliance_xiyiji |
| 30119 | 节日装饰 | festival | festival_denglong |
| 30120 | 动作词 | action | action_pao |
| 30121 | 天气 | weather | weather_qingtian |
| 30122 | 植物 | plant | plant_zhuzi |
| 30123 | 自然风景 | scenery | scenery_pubu |
| 30124 | 文具 | stationery | stationery_jiandao |
| 30125 | 字母 | letter | letter_e |
| 30126 | 表情与感觉 | emotion | emotion_kaixin |
| 30127 | 季节 | season | season_chuntian |
| 30128 | 时间 | time | time_shizhong |
| 30129 | 乐器 | instrument | instrument_jita |
| 30130 | 花朵 | plant | plant_xiangrikui |
| 30131 | 传统美食 | festive | festive_yuebing |
| 30132 | 钱币 | money | money_qianbao |
| 30133 | 清洁用品 | daily | daily_xiangzao |
| 30134 | 搭建 | build | toy_jimu |
| 30135 | 安全标识 | safety | safety_honglvdeng |

## 7. 资产生成工具

- `tools/course_catalog_data.py`：唯一数据源（卡片集与词表、搜索词覆盖表、emoji 兜底表、101 门课程表）。
- `tools/gen_course_catalog.py`：由数据源生成 `assets/content/courses/{index.json,1.json,2.json,3.json,words.json}`（图标字段按课程图标词解析成卡片路径）。
- `tools/fetch_course_cards.py`：读取 `assets/content/courses/words.json`，按词名查 ARASAAC 中文搜索并**按关键词精确匹配/置顶表选取**，下载 500px PNG 到 `assets/content/cards/<wordId>.png`；中文无结果时用英文/西语检索词覆盖表；仍无合适结果或明确列入 emoji 表的词（如 粽子、汤圆、月饼 等）用系统 Segoe UI Emoji 字体自绘 500×500 白底 PNG 兜底；幂等（已存在跳过），支持 `--only <wordId>`、`--force`。
- `tools/gen_course_audio.py`：读取 `assets/content/courses/words.json`（含复用了现有图卡 `person_mom.png` 的 `person_mom` 词条），用 edge-tts 晓晓 `-10%` 生成并裁剪静音到 `assets/audio/words/<wordId>.mp3`；只生成词音（不生成指令音）；幂等、`--force`、逐条失败不中断。
- 生成后把全部新卡拼成若干 contact sheet 人工抽查，不符项调搜索词 / 置顶 id / emoji 兜底后重跑。
- 署名：新增图卡同属 ARASAAC（CC BY-NC-SA 4.0），更新 `assets/content/cards/ATTRIBUTION.md` 说明含课程新卡；emoji 卡源自系统字体渲染，不含第三方图库素材。

## 8. 依赖与文件清单

### 8.1 新增

- `assets/content/courses/index.json`、`1.json`、`2.json`、`3.json`、`words.json`
- `assets/content/cards/<新词>.png`（约 270 张）、`assets/audio/words/<新词>.mp3`（约 272 条，含 `person_mom.mp3`）
- `lib/content/models/practice_course.dart`
- `lib/content/course_catalog_repository.dart`
- `lib/features/practice/practice_courses.dart`
- `tools/course_catalog_data.py`、`tools/gen_course_catalog.py`、`tools/fetch_course_cards.py`、`tools/gen_course_audio.py`
- `test/practice_course_catalog_test.dart`、`test/practice_courses_test.dart`

### 8.2 修改

- `pubspec.yaml`：assets 增加 `assets/content/courses/`
- `lib/features/practice/practice_domain.dart`：`usesCourses`
- `lib/features/practice/practice_home_screen.dart`：课程目录加载、`_CourseGrid` / `_CourseCard`
- `lib/features/practice/practice_select_screen.dart`、`practice_session_screen.dart`：`resolvePracticeTopic`
- `assets/content/cards/ATTRIBUTION.md`、`README.md`（练习模块口径与内容来源）
- 测试：`test/practice_home_test.dart`、`test/practice_select_test.dart`、`test/practice_session_test.dart`、`test/practice_feedback_test.dart`、`test/support/test_data.dart`（新增 `FakeCourseCatalogRepository`）

## 9. 测试计划

- `test/practice_course_catalog_test.dart`（资产实加载）：
  - 领域 1/2/3 课程数 36/30/35，courseId 集合与清单逐一相等；
  - 每门课程 name 非空且同领域内唯一；wordIds ≥ 2（且非空/无重复）；图标路径存在；
  - 每个 wordId 能解析到现有词库或课程专属词；每词 image/audio 非空且 `rootBundle.load` 成功；
  - 现有 8 类 67 词词库与领域 6 仍正常加载。
- `test/practice_courses_test.dart`：
  - `resolvePracticeCourse`：复用现有词 + 新词混合解析、顺序保持、categoryId/name 正确、停用词过滤、未知 id 跳过、<2 可用词计数；
  - `resolvePracticeTopic`：1/2/3 走课程、6 走词库类别、不存在返回 null。
- `test/practice_home_test.dart`（更新）：
  - 默认领域 1 展示 fake 课程网格（课程名 / 词数 / 图标）；切 2/3 各自课程；切 6 仍是 8 类类别卡；4/5/7 空态；
  - 课程停用词：词数减少、图标不依赖封面（用课程 icon）、0 词占位、<2 toast 不跳转；
  - 点课程 → 选内容页（路由带 courseId）；
  - 845×480 横屏 5 列可滚动 + 无溢出；320×640 / 700×420 字体 1.5 不溢出；卡片视觉规格（暖白、圆角 18、无外边距）。
- `test/practice_select_test.dart` / `practice_session_test.dart`（更新，fake 课程 `10101` 复用 food_0..3）：
  - 课程路由进入选内容 / 会话；顶栏显示课程名；三档模式、示范卡、卡片数切换、结算、无记录保护全部保持通过；
  - 领域 3 sayWord 课程与领域 2 dragDrop 课程各跑通一例。
- 回归：`flutter analyze` 0 issue、全量 `flutter test` 通过、`flutter build apk --debug` 成功。

## 10. 验收标准

1. 领域 1/2/3 首页分别展示 36/30/35 门课程（ID 与 `业务模块` 清单一致），课程卡有图标、名称、可用词数，可滚动；
2. 随机抽查各领域课程可进入选内容页，词卡来自该课程卡片集，开始后跑通会话；
3. 每门课程至少 4 张卡（蔬菜 34 张），全部卡片图片与词音离线存在且可加载；
4. 领域 6 仍展示 8 类类别卡；领域 4/5/7 仍空态；
5. 练习全程不写训练记录；现有 67 词日常闭环不受影响；
6. `flutter analyze` clean、`flutter test` 全绿、debug APK 可构建。

## 11. 风险与取舍

| 风险 | 应对 |
|---|---|
| ARASAAC 对部分中文词无结果或首条不符 | 关键词精确匹配 + 英文/西语检索覆盖表 + 置顶 id + Segoe UI Emoji 自绘图卡兜底；生成后 contact sheet 抽查 |
| 新词量大导致包体增大 | 每张 ARASAAC 500px PNG 约 10-40KB、每词音约 10-20KB，总计约 10MB，可接受 |
| 101 门课程中部分主题与图标只是近似对应 | 已与用户确认以图标主题为准；课程名与卡片集必须自洽 |
| 卡片数 4 的课程在 tapSelect 下「2/3/4 张」切换 | `applyCardCount` 卡数不足时按实际数量展示（现有行为），无需特殊处理 |
| 现有练习测试大量依赖 8 类类别 | 首页改 fake 课程目录、领域 6 保留类别测试；选内容/会话改课程路由，行为断言保持 |
