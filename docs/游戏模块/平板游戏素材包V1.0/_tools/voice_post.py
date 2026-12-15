# -*- coding: utf-8 -*-
"""TTS后处理：tts_raw/*.wav -> 峰值-3dB、去首尾静音、写入assets最终目录（44.1k/16bit/mono）"""
import json, os, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "tts_raw")
ASSETS = os.path.join(HERE, "..", "assets")

DEST = {}  # 文件名 -> 目标子目录
for f in os.listdir(RAW):
    if f.startswith("star_l"):
        DEST[f] = os.path.join(ASSETS, "g5", "songs")
    else:
        DEST[f] = os.path.join(ASSETS, "common", "voice")

def process(path_in, path_out):
    with wave.open(path_in, "rb") as w:
        assert w.getframerate() == 44100 and w.getsampwidth() == 2 and w.getnchannels() == 1, \
            "format mismatch: %s %d/%d/%d" % (path_in, w.getframerate(), w.getsampwidth(), w.getnchannels())
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32767.0
    # 去首尾静音（阈值0.8%），保留60ms呼吸垫
    th = 0.008
    idx = np.where(np.abs(x) > th)[0]
    if len(idx) == 0:
        raise RuntimeError("silent audio: " + path_in)
    pad = int(0.06 * 44100)
    a = max(0, idx[0] - pad)
    b = min(len(x), idx[-1] + pad)
    x = x[a:b]
    # 峰值-3dB
    x = x / np.max(np.abs(x)) * 0.708
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path_out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(data.tobytes())

count = 0
for f in sorted(os.listdir(RAW)):
    if not f.endswith(".wav"):
        continue
    dest_dir = DEST[f]
    os.makedirs(dest_dir, exist_ok=True)
    process(os.path.join(RAW, f), os.path.join(dest_dir, f))
    count += 1
print("processed", count, "voice files")
