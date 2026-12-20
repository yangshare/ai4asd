# 图卡素材署名

本目录下的 68 张象形图来自 ARASAAC（https://arasaac.org）：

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
- 原 24 张 emoji 渲染 / 10 张 PIL 自绘文件已被覆盖，不再保留。

