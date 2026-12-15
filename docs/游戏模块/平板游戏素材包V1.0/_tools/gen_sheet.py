# -*- coding: utf-8 -*-
"""灰灰角色定稿页：正面/背面/表情/配色，供开发与后续美术扩展参考"""
import os
from PIL import Image, ImageDraw, ImageFont
from gen_huihui import draw_frame

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "common", "huihui", "huihui_model_sheet.png")

W, H = 2000, 1500
bg = (250, 248, 245, 255)
im = Image.new("RGBA", (W, H), bg)
d = ImageDraw.Draw(im)
font = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 44)
font_s = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 30)

d.text((60, 40), "灰灰 · 角色定稿页  （原创灰猫 · 平板游戏吉祥物）", fill=(85, 85, 92, 255), font=font)

def paste(frame, x, y, label, size=380):
    img = draw_frame(frame).resize((size, size), Image.LANCZOS)
    im.alpha_composite(img, (x, y))
    d.text((x + size // 2 - len(label) * 15, y + size + 8), label, fill=(85, 85, 92, 255), font=font_s)

# 三视图（前/后）
paste(dict(), 80, 140, "正面")
paste(dict(pose="back"), 480, 140, "背面")
paste(dict(tilt=7, armR=110), 880, 140, "四分之三侧（头部倾斜示意）")

# 表情定稿
paste(dict(), 80, 700, "普通待机", size=340)
paste(dict(eyes="happy", mouth=0.7, armL=150, armR=150), 440, 700, "开心（正确/强化）", size=340)
paste(dict(eyes="half", mouth=0.0, head_dy=10), 800, 700, "认真（演示/出题）", size=340)
paste(dict(eyes="closed", head_dy=24, tilt=-6, squash=0.94), 1160, 700, "困倦（再见/上限）", size=340)

# 配色
cols = [("主毛色", (168, 172, 180)), ("深灰条纹", (137, 141, 150)), ("肚皮/口鼻", (249, 242, 231)),
        ("耳内/鼻", (245, 184, 196)), ("描边", (85, 85, 92)), ("眼", (58, 58, 64))]
d.text((1600, 140), "统一配色", fill=(85, 85, 92, 255), font=font)
for k, (name, c) in enumerate(cols):
    y = 220 + k * 110
    d.rounded_rectangle([1600, y, 1720, y + 80], radius=16, fill=c + (255,), outline=(85, 85, 92, 255), width=3)
    d.text((1740, y + 18), "#%02X%02X%02X %s" % (c[0], c[1], c[2], name), fill=(85, 85, 92, 255), font=font_s)

d.text((60, 1300), "规格：PNG序列帧 960x960(@2x) 12fps 透明背景；动画八套帧数见表9；全部动作由同一参数化模型生成，线型与配色一致。",
       fill=(120, 120, 128, 255), font=font_s)
im.convert("RGB").save(OUT, quality=95)
print("sheet saved")
