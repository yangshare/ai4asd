# -*- coding: utf-8 -*-
"""g5 动物叫声：下载 BigSoundBank CC0 真实动物录音，裁切为游戏用 WAV。

规格：wav 44.1kHz 16bit 单声道，峰值 -3dB，单个 <=1.2s（与 gen_sfx.py 一致）。
来源：BigSoundBank.com（CC0 公共领域，无需署名），各条目的原页面与作者见 SOURCES。
用法：python build_animal_sounds.py
"""
import os, tempfile, urllib.request, wave
import numpy as np

SR = 44100
PEAK = 0.708  # -3 dB
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "g5", "animals", "sounds")

# 输出文件名 -> 来源（BigSoundBank 编号/页面/作者）、裁切区间与淡入淡出
SOURCES = {
    "sfx_animal_cat.wav": {
        # 完整一声「喵～」：起始柔和渐强、中段持续、尾部自然衰减（1.10s）；
        # 原 0494 Little Meow 仅 0.48s 且音调尖短，用户反馈太短促已替换。
        "id": "1900",
        "page": "https://bigsoundbank.com/meow-cat-12-s1900.html",
        "title": "Meow cat #12",
        "author": "Joseph SARDIN",
        "start": 0.45, "end": 1.55, "fade_in_ms": 5, "fade_out_ms": 30,
    },
    "sfx_animal_dog.wav": {
        "id": "0682",
        "page": "https://bigsoundbank.com/barking-of-a-spitz-s0682.html",
        "title": "Barking of a Spitz",
        "author": "Joseph SARDIN",
        "start": 0.68, "end": 1.14, "fade_in_ms": 5, "fade_out_ms": 25,
    },
    "sfx_animal_duck.wav": {
        "id": "0276",
        "page": "https://bigsoundbank.com/ducks-s0276.html",
        "title": "Ducks",
        "author": "Denis Chardonnet",
        "start": 0.28, "end": 1.18, "fade_in_ms": 10, "fade_out_ms": 25,
    },
    "sfx_animal_sheep.wav": {
        "id": "2345",
        "page": "https://bigsoundbank.com/sheep-3-s2345.html",
        "title": "Sheep #3",
        "author": "Joseph SARDIN",
        "start": 0.03, "end": 0.84, "fade_in_ms": 10, "fade_out_ms": 30,
    },
}
URL = "https://bigsoundbank.com/UPLOAD/bwf-en/%s.wav"


def read_wav(path):
    """读 16/24bit PCM WAV，返回 (采样率, 单声道 float32 数组 -1..1)。"""
    with wave.open(path) as w:
        sr, ch, width, n = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
        raw = w.readframes(n)
    if width == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    elif width == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        v = b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16)
        v = np.where(v >= 0x800000, v - 0x1000000, v)
        x = v.astype(np.float32) / 8388608.0
    else:
        raise ValueError("unsupported sample width: %d" % width)
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return sr, x


def resample(x, sr):
    if sr == SR:
        return x
    n = int(round(len(x) * SR / sr))
    src = np.arange(len(x), dtype=np.float64) / sr
    dst = np.arange(n, dtype=np.float64) / SR
    return np.interp(dst, src, x).astype(np.float32)


def save(path, x):
    x = x / (np.max(np.abs(x)) or 1.0) * PEAK
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(os.path.basename(path), "%.2fs" % (len(x) / SR))


def main():
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="animal_sounds_") as tmp:
        for name, s in SOURCES.items():
            src_path = os.path.join(tmp, s["id"] + ".wav")
            req = urllib.request.Request(URL % s["id"], headers={"User-Agent": "ai4asd-asset-tool/1.0"})
            with urllib.request.urlopen(req, timeout=60) as r, open(src_path, "wb") as f:
                f.write(r.read())
            sr, x = read_wav(src_path)
            x = resample(x, sr)
            x = x[int(s["start"] * SR): int(s["end"] * SR)].copy()
            fi = max(1, int(SR * s["fade_in_ms"] / 1000))
            fo = max(1, int(SR * s["fade_out_ms"] / 1000))
            x[:fi] *= np.linspace(0.0, 1.0, fi)
            x[-fo:] *= np.linspace(1.0, 0.0, fo)
            save(os.path.join(OUT, name), x)
    print("animal sounds done")


if __name__ == "__main__":
    main()
