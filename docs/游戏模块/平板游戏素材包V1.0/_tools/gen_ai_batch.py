# -*- coding: utf-8 -*-
"""AI生图批量脚本：g1物品/g2物品/g4食物/g5动物(含叫声帧)/5张场景背景
本地引擎 http://127.0.0.1:8790 (A1111风格API)，原图存 ai_raw/，后处理见 postprocess_ai.py
"""
import base64, json, os, sys, time, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "ai_raw")
os.makedirs(RAW, exist_ok=True)
URL = "http://127.0.0.1:8790/sdapi/v1/"

STYLE = ("flat vector cartoon style for a children's game asset, thick clean dark outlines, "
         "soft pastel colors, kawaii, centered single object, isolated on pure white background, "
         "no text, no watermark")
NEG = ("text, letters, words, watermark, signature, photo, realistic, shadows, gradient background, "
       "blurry, cropped, multiple objects, border, frame")
NEG_BY_NAME = {
    # 单块积木：排除"积木"误画成带圆顶/把手/按钮的方块
    "g2_item_block_colorful": NEG + ", dome, knob, handle, cap, bottle, button",
}

# name -> (prompt, width, height, seed)
JOBS_T2I = {
    # g1 强化物占位图（家长后续可换实拍照片）
    "g1_item_bubble":   ("cute pink and yellow bottle of bubble solution with a bubble wand stick, " + STYLE, 1024, 1024, 101),
    "g1_item_yogurt":   ("cute strawberry yogurt cup with foil lid, " + STYLE, 1024, 1024, 102),
    "g1_item_cookie":   ("stack of three chocolate chip cookies, " + STYLE, 1024, 1024, 103),
    # g2 物品池（含颜色变体，供L3颜色指令）
    "g2_item_apple_red":    ("cute red apple with a green leaf and small stem, " + STYLE, 1024, 1024, 201),
    "g2_item_apple_green":  ("cute green apple with a green leaf and small stem, " + STYLE, 1024, 1024, 202),
    "g2_item_banana_yellow":("cute yellow banana, whole, " + STYLE, 1024, 1024, 203),
    "g2_item_car_blue":     ("cute small blue toy car, side view, " + STYLE, 1024, 1024, 204),
    "g2_item_ball_red":     ("cute red ball with a white stripe, beach ball style, " + STYLE, 1024, 1024, 205),
    "g2_item_block_colorful":("cute colorful toy building blocks, one single wooden cube block, isometric view, "
                              "each face painted a different bright pastel color (red, blue, yellow), "
                              "smooth rounded edges, clean simple design, " + STYLE, 1024, 1024, 305),
    # g4 食物
    "g4_food_fish":      ("cute light orange fish, whole fresh fish, " + STYLE, 1024, 1024, 301),
    "g4_food_carrot":    ("cute orange carrot with green leaves, " + STYLE, 1024, 1024, 302),
    "g4_food_strawberry":("cute red strawberry with green leaf top, " + STYLE, 1024, 1024, 303),
    "g4_food_corn":      ("cute yellow corn cob with green husk leaves, " + STYLE, 1024, 1024, 304),
    # g5 动物（猫排第一，橘猫以区别于灰灰）
    "g5_animal_cat":   ("cute orange tabby kitten sitting and facing forward, " + STYLE, 1024, 1024, 401),
    "g5_animal_dog":   ("cute beige puppy sitting and facing forward, " + STYLE, 1024, 1024, 402),
    "g5_animal_duck":  ("cute yellow duckling standing and facing forward, " + STYLE, 1024, 1024, 403),
    "g5_animal_sheep": ("cute fluffy white lamb standing and facing forward, " + STYLE, 1024, 1024, 404),
    # 场景背景（1倍JPG用，16:10）
    "g1_bg_home":   ("cozy warm children's bedroom corner interior, soft pastel colors, flat vector cartoon kids app background, large empty soft floor area in the middle, gentle warm lighting, no characters, no text, no watermark", 1920, 1200, 501),
    "g2_bg_room":   ("bright playroom with a low wooden table and wooden floor, pastel colors, flat vector cartoon kids app background, large empty area, no characters, no text, no watermark", 1920, 1200, 502),
    "g3_bg_sky":    ("sunny blue sky with fluffy white clouds and green grassy hills, cheerful pastel, flat vector cartoon kids app background, large open sky area, no characters, no text, no watermark", 1920, 1200, 503),
    "g4_bg_kitchen":("cute pastel kitchen interior with counter and stove, flat vector cartoon kids app background, large empty counter area in the center, no characters, no text, no watermark", 1920, 1200, 504),
    "g5_bg_stage":  ("cute little concert stage with soft curtains, string lights and confetti, pastel colors, flat vector cartoon kids app background, empty stage floor in the center, no characters, no text, no watermark", 1920, 1200, 505),
}

# img2img：动物叫声帧（同一角色张嘴叫）
JOBS_I2I = {
    "g5_animal_cat_call":   ("same cute orange tabby kitten, same pose, mouth wide open calling out, singing, " + STYLE, 0.42),
    "g5_animal_dog_call":   ("same cute beige puppy, same pose, mouth wide open barking, singing, " + STYLE, 0.42),
    "g5_animal_duck_call":  ("same cute yellow duckling, same pose, beak wide open quacking, singing, " + STYLE, 0.45),
    "g5_animal_sheep_call": ("same cute fluffy white lamb, same pose, mouth wide open bleating, singing, " + STYLE, 0.42),
}


def api(endpoint, payload, timeout=600):
    req = urllib.request.Request(URL + endpoint, data=json.dumps(payload).encode("utf-8"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))


def main():
    todo = sys.argv[1:] if len(sys.argv) > 1 else None
    log = []
    for name, (prompt, w, h, seed) in JOBS_T2I.items():
        if todo and name not in todo:
            continue
        out = os.path.join(RAW, name + ".png")
        if os.path.exists(out):
            print("skip", name); continue
        t0 = time.time()
        try:
            d = api("txt2img", {"prompt": prompt, "negative_prompt": NEG_BY_NAME.get(name, NEG),
                                "width": w, "height": h,
                                "steps": 8, "cfg_scale": 1.0, "seed": seed, "batch_size": 1,
                                "sampler_name": "euler", "scheduler": "flux"})
            open(out, "wb").write(base64.b64decode(d["images"][0]))
            log.append("%s ok %.1fs" % (name, time.time() - t0))
        except Exception as e:
            log.append("%s FAIL %s" % (name, e))
        print(log[-1], flush=True)

    for name, (prompt, den) in JOBS_I2I.items():
        if todo and name not in todo:
            continue
        src = os.path.join(RAW, name.replace("_call", "") + ".png")
        out = os.path.join(RAW, name + ".png")
        if os.path.exists(out):
            print("skip", name); continue
        t0 = time.time()
        try:
            init = base64.b64encode(open(src, "rb").read()).decode("ascii")
            d = api("img2img", {"init_images": [init], "prompt": prompt, "negative_prompt": NEG,
                                "width": 1024, "height": 1024, "steps": 8, "cfg_scale": 1.0,
                                "denoising_strength": den, "batch_size": 1,
                                "sampler_name": "euler", "scheduler": "flux"})
            open(out, "wb").write(base64.b64decode(d["images"][0]))
            log.append("%s ok %.1fs" % (name, time.time() - t0))
        except Exception as e:
            log.append("%s FAIL %s" % (name, e))
        print(log[-1], flush=True)

    open(os.path.join(HERE, "ai_batch_log.txt"), "w", encoding="utf-8").write("\n".join(log))
    print("ALL DONE")


if __name__ == "__main__":
    main()
