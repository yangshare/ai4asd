# -*- coding: utf-8 -*-
"""用本机 LocModel（127.0.0.1:8790，A1111 风格 API）以参考照片生成灰灰中性坐姿定稿与表情候选。
用法：
  python tools/huihui_rig/gen_base.py base 0.6 11 22
  python tools/huihui_rig/gen_base.py face happy 0.85 202
  python tools/huihui_rig/gen_base.py face sleepy 0.85 202
输出到 tools/huihui_rig/raw/（base_d<denoise>_s<seed>.png / face_<kind>_d<denoise>_s<seed>.png）。
选定后另存为 raw/base.png、raw/face_happy.png、raw/face_sleepy.png。
"""
import base64, json, os, sys, time, urllib.request
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "raw")
os.makedirs(RAW, exist_ok=True)
API = os.environ.get("LOCMODEL_IMG2IMG_URL", "http://127.0.0.1:8790/sdapi/v1/img2img")
REF_CAT = os.path.join(RAW, "ref_cat.png")

BASE_PROMPT = (
    "full body portrait of a cute fluffy blue-grey British Shorthair kitten sitting "
    "facing the camera, round face, small rounded ears, dense soft grey-blue fur, "
    "large round bright blue eyes, small dark grey nose, both front legs straight down "
    "with front paws resting on the ground in front, hind paws visible at both sides, "
    "tail sticking out to the right side, photorealistic, pure solid white background, "
    "even soft lighting, centered, full body in frame, no text")
BASE_NEG = (
    "text, letters, watermark, signature, cropped, cut off ears, cut off paws, side view, "
    "raised paws, paws up, begging, paws in the air, extra limbs, extra tail, "
    "background tiles, floor tiles, floor, shadow, furniture, people, hands, "
    "multiple cats, blurry, low quality")

FACE_PROMPTS = {
    "happy": (
        "same grey British Shorthair kitten, exact same pose, framing and pure white "
        "background, both eyes closed in happy upward curved arcs like ^ ^, mouth slightly "
        "open in a joyful smile, cheerful expression, photorealistic, no text"),
    "sleepy": (
        "same grey British Shorthair kitten, exact same pose, framing and pure white "
        "background, both eyes gently closed in sleepy relaxed lines, no visible eyeballs, "
        "calm drowsy expression, mouth closed, sleepy, photorealistic, no text"),
}
FACE_NEG = (
    "open eyes, eyeballs, wide open mouth, tongue, angry, sad, text, letters, watermark, "
    "signature, cropped, raised paw, extra limbs, background tiles, floor, shadow, "
    "multiple cats")


def to_white_b64(path, size=1024):
    """等比缩放并居中贴到纯白方形画布（不拉伸），返回 base64 PNG。"""
    im = Image.open(path).convert("RGBA")
    bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
    bg.alpha_composite(im)
    bg = bg.convert("RGB")
    scale = min(size / bg.width, size / bg.height)
    new_size = (max(1, round(bg.width * scale)), max(1, round(bg.height * scale)))
    bg = bg.resize(new_size, Image.LANCZOS)
    canvas = Image.new("RGB", (size, size), (255, 255, 255))
    canvas.paste(bg, ((size - new_size[0]) // 2, (size - new_size[1]) // 2))
    tmp = os.path.join(RAW, "_init_white.png")
    canvas.save(tmp)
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


def parse_denoise(raw):
    value = float(raw)
    if not 0.0 < value <= 1.0:
        raise SystemExit(
            "denoise 必须在 (0, 1] 内，收到 %s（用法: gen_base.py base <denoise> <seed>...）" % raw)
    return value


def main():
    mode = sys.argv[1]
    if mode == "base":
        denoise = parse_denoise(sys.argv[2]) if len(sys.argv) > 2 else 0.6
        seeds = [int(s) for s in sys.argv[3:]] or [11]
        if not os.path.exists(REF_CAT):
            raise SystemExit("missing reference photo: %s" % REF_CAT)
        for seed in seeds:
            call(REF_CAT, BASE_PROMPT, BASE_NEG, denoise, seed,
                 os.path.join(RAW, "base_d%.2f_s%d.png" % (denoise, seed)))
    elif mode == "face":
        kind = sys.argv[2]
        denoise = parse_denoise(sys.argv[3]) if len(sys.argv) > 3 else 0.85
        base = os.path.join(RAW, "base.png")
        seeds = [int(s) for s in sys.argv[4:]] or [11]
        if not os.path.exists(base):
            raise SystemExit("missing raw/base.png; select a base candidate first")
        for seed in seeds:
            call(base, FACE_PROMPTS[kind], FACE_NEG, denoise, seed,
                 os.path.join(RAW, "face_%s_d%.2f_s%d.png" % (kind, denoise, seed)))
    else:
        raise SystemExit("unknown mode: %s" % mode)


if __name__ == "__main__":
    main()
