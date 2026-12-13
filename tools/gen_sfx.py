#!/usr/bin/env python3
"""用标准库合成音效 WAV（规格 §5.2）。不引入第三方素材，规避授权问题。

用法：python tools/gen_sfx.py
输出：assets/audio/correct.wav / incorrect.wav / click.wav
（44.1kHz、16bit、单声道）
"""
import math
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio"
RATE = 44100


def tone(freq, ms, volume=0.5, decay=True):
    """单音：正弦波 + 线性衰减包络，返回 16bit PCM 小端字节。"""
    frames = bytearray()
    n = int(RATE * ms / 1000)
    for i in range(n):
        t = i / RATE
        env = 1.0 - i / n if decay else 1.0
        sample = int(32767 * volume * env * math.sin(2 * math.pi * freq * t))
        frames += sample.to_bytes(2, "little", signed=True)
    return bytes(frames)


def write_wav(path, *segments):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(segments))


def main():
    # 上扬双音（答对）；柔和低音（答错，不刺耳、不惩罚）；轻点（点按）。
    write_wav(OUT_DIR / "correct.wav", tone(660, 120, 0.5), tone(880, 120, 0.5))
    write_wav(OUT_DIR / "incorrect.wav", tone(220, 200, 0.35))
    write_wav(OUT_DIR / "click.wav", tone(1200, 40, 0.4))
    print(f"已生成音效：{OUT_DIR}")


if __name__ == "__main__":
    main()
