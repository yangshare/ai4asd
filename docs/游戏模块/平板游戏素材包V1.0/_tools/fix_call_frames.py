# -*- coding: utf-8 -*-
"""动物叫声帧：在常态帧(800x800透明PNG)上程序化叠加张嘴

锚点改为按常态帧实测五官位置手工标定（800x800 设计坐标），
保证张开嘴落在动物真正的嘴巴位置（鼻下/喙内），不再压住鼻子或落到脖子/胸口上。
"""
import os
from PIL import Image, ImageDraw

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "g5", "animals")
MOUTH = (110, 66, 78, 255)
TONGUE = (240, 130, 145, 255)

# cx/cy：张嘴椭圆中心；rx/ry：内圈半径；outline：与各动物常态帧描边一致的描边色。
# 坐标来自常态帧五官实测：
#   cat   粉鼻 y312-330，原嘴巴 y335-357       -> 张嘴中心 (372, 362)
#   dog   深色鼻 y276-333，原嘴巴 y345-360     -> 张嘴中心 (399, 361)
#   duck  橙喙 y240-309，原喙内嘴线 y274-290   -> 张嘴中心 (399, 291)
#   sheep 鼻/嘴 y309-360，脸下缘 y380-396      -> 张嘴中心 (401, 357)
SPECS = {
    "cat": dict(cx=372, cy=362, rx=26, ry=26, outline=(51, 36, 41, 255)),
    "dog": dict(cx=399, cy=361, rx=29, ry=25, outline=(56, 48, 66, 255)),
    "duck": dict(cx=399, cy=291, rx=30, ry=16, outline=(55, 57, 67, 255)),
    "sheep": dict(cx=401, cy=357, rx=26, ry=20, outline=(22, 14, 38, 255)),
}


def open_mouth(d, cx, cy, rx, ry, outline):
    d.ellipse([cx - rx - 6, cy - ry - 6, cx + rx + 6, cy + ry + 6], fill=outline)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=MOUTH)
    d.ellipse([cx - rx * 0.62, cy + ry * 0.12, cx + rx * 0.62, cy + ry * 0.72], fill=TONGUE)


def process(animal):
    spec = SPECS[animal]
    src = os.path.join(BASE, "g5_animal_%s_normal@2x.png" % animal)
    im = Image.open(src).convert("RGBA")
    S = im.width / 800  # 坐标均按800设计
    open_mouth(
        ImageDraw.Draw(im),
        spec["cx"] * S,
        spec["cy"] * S,
        spec["rx"] * S,
        spec["ry"] * S,
        spec["outline"],
    )
    dst = os.path.join(BASE, "g5_animal_%s_call@2x.png" % animal)
    im.save(dst)
    print("saved", os.path.basename(dst), "mouth=", [spec["cx"], spec["cy"]])


def main():
    for animal in ("cat", "dog", "duck", "sheep"):
        process(animal)


if __name__ == "__main__":
    main()
