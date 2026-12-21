# 图卡素材署名

本目录下的 67 张象形图来自 ARASAAC（https://arasaac.org）（原 68 张中的 `fruit_tao.png` 已于 2026-12-21 换用 Wikimedia Commons 照片，见下文「课程/词库图卡换用 Wikimedia Commons 素材」）：

- 许可：CC BY-NC-SA 4.0（署名 - 非商业性使用 - 相同方式共享）
- 作者：Sergio Palao
- 版权：Government of Aragón（西班牙阿拉贡政府）

本项目为个人自用（非商业）。若将来商用，需按 CC BY-NC-SA 重新评估授权，
或替换为自绘 / 家长拍照素材（设计规格 §7.2、§15）。

## 课程图卡（2026-12-19 新增）

练习三领域课程共新增 290 张图卡（`assets/content/courses/words.json` 列出）：

- 其中 256 张按中文 / 英文 / 西语关键词或按 ARASAAC pictogram id 置顶取自 ARASAAC（同一 CC BY-NC-SA 4.0 许可，作者 Sergio Palao，版权 Government of Aragón）；
- 其余 34 张 ARASAAC 无合适图的词中，24 张（蔬菜部分、汤圆/粽子/月饼等）由 `tools/fetch_course_cards.py` 使用系统 Segoe UI Emoji 字体渲染，10 张由该脚本用 PIL 自绘（莲藕、苦瓜、丝瓜、紫甘蓝、白萝卜、长豆角、四季豆、河、福字、春联）；均不含第三方图库素材。（2026-12-20 已全部改为模型重绘，见下文「课程图卡重绘」）
- 新增的「居家场所 / 所属权 / 来源 / 职业」新词图卡 18 张（`home_*` 6 + `own_*` 5 + `src_*` 6 + `job_jingche` 1）同样走 `tools/fetch_course_cards.py` 的 ARASAAC 搜索 / 置顶管线（其中 4 张按 ARASAAC pictogram id 置顶）。
- 复用的 `person_mom.png` 为原听指令收件人卡（ARASAAC），课程为其补了词音。

## 领域 2 逻辑思维自生成图（2026-12-19 新增）

以下 33 张由 `tools/gen_logic_images.py` 用 PIL 以既有 ARASAAC 图卡为输入自生成（不含第三方图库素材；所含 ARASAAC 图卡衍生内容沿用 CC BY-NC-SA 4.0 相同方式共享）：

- 剪影图 `sil_*.png` 21 张（动物 13 + 交通工具 8，由对应图卡按 alpha 生成）；
- 是 / 否选项图 `answer_yes.png`、`answer_no.png` 2 张（PIL 绘制）；
- 方位合成场景图 `scene_fangwei_1..10.png` 10 张（PIL 将既有透明底卡图缩放拼贴）。

## 方位「放一放」派生图（2026-12-20 新增）

- `fangwei_bowl_front.png` 碗前沿遮挡层（由既有 ARASAAC 碗图卡 `daily_wan.png` 经 PIL 裁出前沿部分，项目自生成，`tools/gen_logic_images.py` 产出；所含 ARASAAC 图卡衍生内容沿用 CC BY-NC-SA 4.0 相同方式共享）。

## 课程图卡重绘（2026-12-20 新增）

上文「其余 34 张」由 emoji 字体渲染 / PIL 自绘的课程图卡与 ARASAAC 图卡风格不一致，2026-12-20 全部改用本机 LocModel 画图引擎（stable-diffusion.cpp sd-server，flux-2-klein-4b）按英文提示词文生图重绘并替换：

- 词表、提示词与随机种子见 `tools/redraw_course_cards.py`（本机模型生成，不涉及任何第三方图库素材）；出图后白底抠为透明，统一为 500×500 透明 PNG；
- 其中「福字」「春联」两张由模型生成无字红纸底图，汉字用系统楷体（simkai.ttf）叠加；
- 同日（2026-12-20）其中 19 张（白菜、毛豆、冬瓜、饺子、粽子、汤圆、月饼、年糕、春卷、鞭炮、红包、木头、苦瓜、丝瓜、紫甘蓝、莲藕、白萝卜、长豆角、四季豆）因扁平风不够逼真，改用写实绘本风提示词重绘（提示词与种子同步更新在 `tools/redraw_course_cards.py`）；
- 同日再下一轮：其中 14 张（白菜、毛豆、冬瓜、饺子、年糕、春卷、鞭炮、红包、丝瓜、紫甘蓝、莲藕、白萝卜、长豆角、四季豆）用户仍不满意，改用 Wikimedia Commons 开源授权照片替换，见下文「课程图卡换用 Wikimedia Commons 素材」；本脚本现仅覆盖其余 20 张（人物/天气/场所/季节/粽子/汤圆/月饼/灯笼/烟花/木头/苦瓜/河/福字/春联）；
- 原 24 张 emoji 渲染 / 10 张 PIL 自绘文件已被覆盖，不再保留。

## 课程/词库图卡换用 Wikimedia Commons 素材（2026-12-20 新增）

以下 14 张课程图卡（2026-12-20）以及词库图卡 `fruit_tao` 桃（2026-12-21，原 ARASAAC 图卡画得像杏子、容易误导孩子）改用 Wikimedia Commons 开源授权照片，由 `tools/fetch_commons_cards.py` 下载 500px 缩略图后 EXIF 转正、等比缩放（年糕图另裁掉上方多余背景）居中贴到 500×500 白底 PNG：

| wordId | 中文名 | Commons 文件 | 作者 | 许可 | 来源 |
|---|---|---|---|---|---|
| veg_baicai | 白菜 | File:Napa Cabbage.jpg | SarKaLay စာကလေး | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Napa_Cabbage.jpg |
| veg_maodou | 毛豆 | File:Edamame by Augapfel.jpg | Augapfel | CC BY 2.0 | https://commons.wikimedia.org/wiki/File:Edamame_by_Augapfel.jpg |
| veg_donggua | 冬瓜 | File:A winter melon.jpg | GTSPACE | CC0 | https://commons.wikimedia.org/wiki/File:A_winter_melon.jpg |
| festive_jiaozi | 饺子 | File:Mulmandu (boiled dumplings).jpg | 국립국어원 | CC BY-SA 2.0 kr | https://commons.wikimedia.org/wiki/File:Mulmandu_(boiled_dumplings).jpg |
| festive_niangao | 年糕 | File:Fired Nian Gao from Tai Wing Wah.jpg | Peachyeung316 | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Fired_Nian_Gao_from_Tai_Wing_Wah.jpg |
| festive_chunjuan | 春卷 | File:Golden Vegetable Spring Rolls Served with Dipping Sauce.jpg | Srujanabotcha | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Golden_Vegetable_Spring_Rolls_Served_with_Dipping_Sauce.jpg |
| festival_bianpao | 鞭炮 | File:Firecracker String.jpg | Tom Harpel（Seattle, Washington, United States） | CC BY 2.0 | https://commons.wikimedia.org/wiki/File:Firecracker_String.jpg |
| festival_hongbao | 红包 | File:The Lucky Red Envelopes or Packets in Lunar New Year.jpg | AH-LOD | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:The_Lucky_Red_Envelopes_or_Packets_in_Lunar_New_Year.jpg |
| veg_sigua | 丝瓜 | File:Beerakaayalu 1.JPG | Bhaskaranaidu | CC BY-SA 3.0 | https://commons.wikimedia.org/wiki/File:Beerakaayalu_1.JPG |
| veg_ziganlan | 紫甘蓝 | File:Chou cabus rouge 01.jpg | Coyau | CC BY-SA 3.0 | https://commons.wikimedia.org/wiki/File:Chou_cabus_rouge_01.jpg |
| veg_lianou | 莲藕 | File:Lotus root.jpg | FotoosRobin | CC BY-SA 2.0 | https://commons.wikimedia.org/wiki/File:Lotus_root.jpg |
| veg_bailuobo | 白萝卜 | File:Daikon radish - Minowase.jpg | Eric Polk | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Daikon_radish_-_Minowase.jpg |
| veg_changdoujiao | 长豆角 | File:Achinga.jpg | Vis M | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Achinga.jpg |
| veg_sijidou | 四季豆 | File:Macro of Fresh Green Beans Buncis.jpg | Undeka 11 | CC BY-SA 4.0 | https://commons.wikimedia.org/wiki/File:Macro_of_Fresh_Green_Beans_Buncis.jpg |
| fruit_tao | 桃 | File:White-Peaches-Bunch.jpg | Evan-Amos | CC0 | https://commons.wikimedia.org/wiki/File:White-Peaches-Bunch.jpg |

说明：均为 Commons 开源授权（CC0 / CC BY / CC BY-SA），使用时须保留上表署名与来源链接；经缩放/裁切的衍生图沿用原许可（CC BY-SA 相同方式共享）。

