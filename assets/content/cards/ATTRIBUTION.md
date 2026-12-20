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
- 其余 34 张 ARASAAC 无合适图的词中，24 张（蔬菜部分、汤圆/粽子/月饼等）由 `tools/fetch_course_cards.py` 使用系统 Segoe UI Emoji 字体渲染，10 张由该脚本用 PIL 自绘（莲藕、苦瓜、丝瓜、紫甘蓝、白萝卜、长豆角、四季豆、河、福字、春联）；均不含第三方图库素材。
- 新增的「居家场所 / 所属权 / 来源 / 职业」新词图卡 18 张（`home_*` 6 + `own_*` 5 + `src_*` 6 + `job_jingche` 1）同样走 `tools/fetch_course_cards.py` 的 ARASAAC 搜索 / 置顶管线（其中 4 张按 ARASAAC pictogram id 置顶）。
- 复用的 `person_mom.png` 为原听指令收件人卡（ARASAAC），课程为其补了词音。

## 领域 2 逻辑思维自生成图（2026-12-19 新增）

以下 33 张由 `tools/gen_logic_images.py` 用 PIL 以既有 ARASAAC 图卡为输入自生成（不含第三方图库素材；所含 ARASAAC 图卡衍生内容沿用 CC BY-NC-SA 4.0 相同方式共享）：

- 剪影图 `sil_*.png` 21 张（动物 13 + 交通工具 8，由对应图卡按 alpha 生成）；
- 是 / 否选项图 `answer_yes.png`、`answer_no.png` 2 张（PIL 绘制）；
- 方位合成场景图 `scene_fangwei_1..10.png` 10 张（PIL 将既有透明底卡图缩放拼贴）。

## 方位「放一放」派生图（2026-12-20 新增）

- `fangwei_bowl_front.png` 碗前沿遮挡层（由既有 ARASAAC 碗图卡 `daily_wan.png` 经 PIL 裁出前沿部分，项目自生成，`tools/gen_logic_images.py` 产出；所含 ARASAAC 图卡衍生内容沿用 CC BY-NC-SA 4.0 相同方式共享）。

