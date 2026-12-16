# -*- coding: utf-8 -*-
"""用本机 LocModel（127.0.0.1:8790，A1111 风格 API）生成灰灰中性定稿与表情候选。
用法：
  python tools/huihui_rig/gen_base.py base 33 44
  python tools/huihui_rig/gen_base.py face happy 11
  python tools/huihui_rig/gen_base.py face sleepy 11
输出到 tools/huihui_rig/raw/。
"""
import base64, json, os, sys, time, urllib.request
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.path.join(HERE, "raw")
os.makedirs(RAW, exist_ok=True)
API = "http://127.0.0.1:8790/sdapi/v1/img2img"
IDLE_REF = os.path.join(
    ROOT, "docs", "游戏模块", "平板游戏素材包V1.0", "assets", "common", "huihui",
    "huihui_idle", "huihui_idle_0002.png")

BASE_PROMPT = (
    "cute fluffy cream-orange kitten mascot, full body standing facing forward, "
    "both front paws hanging straight down at its sides, arms straight down, "
    "tail curled up on the left side, big round dark eyes, gentle smile, "
    "soft 3D plush toy, pure white background, centered, no text")
BASE_NEG = (
    "text, letters, watermark, signature, cropped, side view, raised paw, paw on belly, "
    "bent arm, hand on chest, extra limbs, background scenery, shadow, multiple objects")
FACE_PROMPTS = {
    "happy": (
        "same cute fluffy cream-orange plush kitten, exact same pose and framing, "
        "both eyes squeezed shut in happy upward curved arcs like ^ ^, "
        "mouth wide open in a big joyful laughing smile, happy expression, "
        "soft 3D plush toy, pure white background, no text"),
    "sleepy": (
        "same cute fluffy cream-orange plush kitten, exact same pose and framing, "
        "eyes fully closed in sleepy downward curved lines, no visible eyeballs, "
        "relaxed sleepy face, small closed yawn mouth, drowsy, "
        "soft 3D plush toy, pure white background, no text"),
}
FACE_NEG = (
    "open eyes, eyeballs, closed mouth, big smile, tongue, sad, text, letters, "
    "watermark, signature, cropped, raised paw, extra limbs, background scenery, shadow")


def to_white_b64(path, size=1024):
    im = Image.open(path).convert("RGBA")
    bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
    bg.alpha_composite(im)
    bg = bg.convert("RGB").resize((size, size), Image.LANCZOS)
    tmp = os.path.join(RAW, "_init_white.png")
    bg.save(tmp)
    return base64.b64encode(open(tmp, "rb").read()).decode("ascii")


def call(init_path, prompt, neg, denoise, seed, out_path):
    init = to_white_b64(init_path)
    payload = {
        "init_images": [init], "prompt": prompt, "negative_prompt": neg,
        "width": 1024, "height": 1024, "steps": 8, "cfg_scale": 1.0,
        "denoising_strength": denoise, "batch_size": 1,
        "sampler_name": "euler", "scheduler": "flux", "seed": seed,
    }
    req = urllib.request.Request(
        API, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=600) as r:
        data = json.loads(r.read().decode("utf-8"))
    open(out_path, "wb").write(base64.b64decode(data["images"][0]))
    print("%.1fs -> %s" % (time.time() - t0, out_path))


def main():
    mode = sys.argv[1]
    if mode == "base":
        seeds = [int(s) for s in sys.argv[2:]] or [33]
        for seed in seeds:
            call(IDLE_REF, BASE_PROMPT, BASE_NEG, 0.9, seed,
                 os.path.join(RAW, "base_seed%d.png" % seed))
    elif mode == "face":
        kind = sys.argv[2]
        base = os.path.join(RAW, "base.png")
        seeds = [int(s) for s in sys.argv[3:]] or [11]
        for seed in seeds:
            call(base, FACE_PROMPTS[kind], FACE_NEG, 0.85, seed,
                 os.path.join(RAW, "face_%s_d85_s%d.png" % (kind, seed)))
    else:
        raise SystemExit("unknown mode: %s" % mode)


if __name__ == "__main__":
    main()
