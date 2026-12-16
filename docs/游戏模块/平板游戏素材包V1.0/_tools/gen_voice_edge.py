# -*- coding: utf-8 -*-
"""edge-tts语音（占位）生成：voices.json -> mp3 -> ffmpeg解码 -> 归一化/去静音 -> assets最终wav
音色：zh-CN-XiaoxiaoNeural 晓晓（与ai4asd视频项目一致），正常语速（+0%）
规格：wav 44.1kHz/16bit/单声道，峰值-3dB。支持断点续跑（已有mp3跳过）。
改语速后需加 --force 重生成（否则会复用旧语速的 tts_edge_raw 缓存）。
"""
import asyncio, json, os, subprocess, sys, wave
import numpy as np
import edge_tts

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "tts_edge_raw")
ASSETS = os.path.join(HERE, "..", "assets")
VOICE = "zh-CN-XiaoxiaoNeural"
RATE = "+0%"

def dest_dir(name):
    return os.path.join(ASSETS, "g5", "songs") if name.startswith("star_l") else os.path.join(ASSETS, "common", "voice")

async def synth_mp3(text, out_mp3, rate=RATE):
    c = edge_tts.Communicate(text, voice=VOICE, rate=rate)
    await c.save(out_mp3)

def mp3_to_wav_norm(mp3, wav_out):
    tmp = wav_out + ".tmp.wav"
    subprocess.run(["ffmpeg", "-y", "-v", "quiet", "-i", mp3,
                    "-ar", "44100", "-ac", "1", "-sample_fmt", "s16", tmp], check=True)
    with wave.open(tmp, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32767.0
    os.remove(tmp)
    th = 0.008
    idx = np.where(np.abs(x) > th)[0]
    if len(idx) == 0:
        raise RuntimeError("silent audio: " + mp3)
    pad = int(0.06 * 44100)
    x = x[max(0, idx[0] - pad): min(len(x), idx[-1] + pad)]
    x = x / np.max(np.abs(x)) * 0.708
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(wav_out, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(data.tobytes())

async def main(only=None, force=False):
    os.makedirs(RAW, exist_ok=True)
    cfg = json.load(open(os.path.join(HERE, "voices.json"), encoding="utf-8"))
    items = [it for it in cfg["items"] if not only or it["out"] in only]
    total = len(items)
    for i, it in enumerate(items, 1):
        mp3 = os.path.join(RAW, it["out"].replace(".wav", ".mp3"))
        wav_out = os.path.join(dest_dir(it["out"]), it["out"])
        try:
            if force or not os.path.exists(mp3) or os.path.getsize(mp3) < 500:
                await synth_mp3(it["text"], mp3)
                await asyncio.sleep(0.4)   # 防限流
            mp3_to_wav_norm(mp3, wav_out)
            print("%d/%d %s" % (i, total, it["out"]), flush=True)
        except Exception as e:
            print("%d/%d FAIL %s: %s" % (i, total, it["out"], e), flush=True)

if __name__ == "__main__":
    argv = sys.argv[1:]
    force = "--force" in argv
    only = [a for a in argv if a != "--force"] or None
    asyncio.run(main(only, force=force))
    print("EDGE TTS DONE")
