#!/usr/bin/env python3
"""edge-tts 批量生成逻辑思维题干语音（规格 2026-12-19-practice-logic-courses-design §6.4）。

用法（项目根目录）：
    python tools/gen_logic_audio.py                    # 只补缺失文件（幂等；0 字节视为缺失）
    python tools/gen_logic_audio.py --force            # 全量重生成
    python tools/gen_logic_audio.py --only <hash>      # 只处理 logic_<hash>.mp3

复用 tools/gen_tts_audio.py 的音色 / 语速 / 静音裁剪。
输入：assets/content/courses/logic.json 的 courses[].rounds[] 中的
      questionAudio（输出路径）与 questionString（文本）；按路径去重。
产物：assets/audio/courses/logic_<hash10>.mp3。
"""
import argparse
import asyncio
import json
import sys
from pathlib import Path

import edge_tts

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_tts_audio import SENTENCE_RATE, VOICE, probe_duration, trim_silence  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
LOGIC_JSON = ROOT / "assets" / "content" / "courses" / "logic.json"
OUT_DIR = ROOT / "assets" / "audio" / "courses"
AUDIO_PREFIX = "assets/audio/courses/"


def jobs():
    """返回 [(输出路径, 题干文本)]；跳过空路径及不在 courses 目录下的条目。"""
    data = json.loads(LOGIC_JSON.read_text(encoding="utf-8"))
    seen = {}
    for course in data["courses"]:
        for round_ in course["rounds"]:
            audio = round_.get("questionAudio")
            text = round_.get("questionString")
            if not audio or not text or not audio.startswith(AUDIO_PREFIX):
                continue
            if audio in seen:
                continue
            seen[audio] = text
    return [(ROOT / audio, text) for audio, text in seen.items()]


async def synth(path: Path, text: str) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    tts = edge_tts.Communicate(text, voice=VOICE, rate=SENTENCE_RATE)
    await tts.save(str(path))
    return trim_silence(path)


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true", help="全量重生成")
    parser.add_argument(
        "--only",
        default="",
        help="只处理一个题干（logic_<hash>.mp3 的 <hash>，也接受完整 stem）",
    )
    args = parser.parse_args()

    all_jobs = jobs()
    stem_filter = args.only
    if stem_filter and not stem_filter.startswith("logic_"):
        stem_filter = f"logic_{stem_filter}"

    generated = 0
    skipped = 0
    failures = []
    for path, text in all_jobs:
        if args.only and path.stem != stem_filter:
            continue
        if path.exists() and path.stat().st_size > 0 and not args.force:
            skipped += 1
            continue
        try:
            trimmed = await synth(path, text)
            generated += 1
            suffix = "" if trimmed else "（未裁剪）"
            print(f"已生成 {path.relative_to(ROOT)} ←「{text}」{suffix}")
            # 串行 + 小间隔，避免被服务端限流。
            await asyncio.sleep(0.25)
        except Exception as exc:  # noqa: BLE001 - 单个失败不中断
            failures.append((path.name, str(exc)))
            print(f"失败 {path.relative_to(ROOT)}：{exc}", file=sys.stderr)

    existing = [p for p, _t in all_jobs if p.exists() and p.stat().st_size > 0]
    durations = [d for d in (probe_duration(p) for p in existing) if d is not None]
    print(
        f"已生成 {generated} 个；跳过 {skipped} 个；"
        f"现有非空 {len(existing)} 个；失败 {len(failures)} 个"
    )
    if durations:
        print(f"时长范围：{min(durations):.2f}s ~ {max(durations):.2f}s")
    if failures:
        print("失败清单：", file=sys.stderr)
        for name, err in failures:
            print(f"  {name}: {err}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
