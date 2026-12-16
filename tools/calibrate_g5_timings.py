#!/usr/bin/env python3
"""离线校准 g5.json 每句 charTimingsMs，并写入顶层 gapPositions。

用法（仓库根目录）：
    python tools/calibrate_g5_timings.py
"""
import json
import math
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "assets" / "games" / "config" / "g5.json"
ASSETS_ROOT = ROOT / "assets" / "games"
GAP_POSITIONS = {"1": [4], "2": [2, 4], "3": [2, 4, 5]}
FRAME_MS = 20


def read_wav(path: Path) -> tuple[list[float], int]:
    with wave.open(str(path), "rb") as w:
        sr = w.getframerate()
        channels = w.getnchannels()
        width = w.getsampwidth()
        frames = w.getnframes()
        raw = w.readframes(frames)
    if width != 2:
        raise ValueError(f"仅支持 16bit wav: {path}")
    samples = struct.unpack(f"<{frames * channels}h", raw)
    if channels > 1:
        mono = [
            sum(samples[i : i + channels]) / channels
            for i in range(0, len(samples), channels)
        ]
    else:
        mono = list(samples)
    return mono, sr


def speech_span(samples: list[float], sr: int, total_ms: int) -> tuple[int, int]:
    hop = max(1, int(sr * FRAME_MS / 1000))
    rms: list[float] = []
    for i in range(0, len(samples) - hop + 1, hop):
        chunk = samples[i : i + hop]
        rms.append(math.sqrt(sum(x * x for x in chunk) / len(chunk)))
    if not rms:
        return 0, total_ms
    smooth = []
    for i in range(len(rms)):
        window = rms[max(0, i - 1) : min(len(rms), i + 2)]
        smooth.append(sum(window) / len(window))
    peak = max(smooth)
    if peak <= 0:
        return 0, total_ms
    threshold = peak * 0.10
    active = [i for i, v in enumerate(smooth) if v > threshold]
    if not active:
        return 0, total_ms
    start_ms = active[0] * FRAME_MS
    end_ms = min(total_ms, (active[-1] + 1) * FRAME_MS)
    return start_ms, end_ms


def char_timings_ms(path: Path, text: str) -> list[int]:
    samples, sr = read_wav(path)
    total_ms = max(1, round(len(samples) * 1000 / sr))
    n = len(text)
    if n == 0:
        return [0, total_ms]
    start_ms, end_ms = speech_span(samples, sr, total_ms)
    if end_ms - start_ms < n * 40:
        start_ms, end_ms = 0, total_ms
    usable_end = min(end_ms, total_ms - 1)
    times = [0]
    for i in range(1, n):
        t = round(start_ms + (usable_end - start_ms) * i / n)
        t = max(t, times[-1] + 1)
        t = min(t, total_ms - (n - i + 1))
        if t <= times[-1]:
            # 音频过短，退化均匀分布
            return [0] + [round(total_ms * i / n) for i in range(1, n + 1)]
        times.append(t)
    times.append(total_ms)
    return times


def main() -> None:
    data = json.loads(CONFIG.read_text(encoding="utf-8"))
    data["gapPositions"] = GAP_POSITIONS
    for song in data.get("songs", []):
        for line in song.get("lines", []):
            audio = ASSETS_ROOT / line["audio"]
            if not audio.exists():
                raise FileNotFoundError(audio)
            line["charTimingsMs"] = char_timings_ms(audio, line["text"])
    CONFIG.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    for song in data.get("songs", []):
        for line in song.get("lines", []):
            print(line["audio"], line["text"], line["charTimingsMs"])


if __name__ == "__main__":
    main()
