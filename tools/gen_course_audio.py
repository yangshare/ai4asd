#!/usr/bin/env python3
"""edge-tts 批量生成课程词音（规格 2026-12-19-practice-courses-design §7）。

用法（项目根目录）：
    python tools/gen_course_audio.py            # 只补缺失文件（幂等；0 字节视为缺失）
    python tools/gen_course_audio.py --force    # 全量重生成
    python tools/gen_course_audio.py --only person_mom

复用 tools/gen_tts_audio.py 的音色 / 语速 / 静音裁剪；只生成词音，不生成指令音。
产物：assets/audio/words/<wordId>.mp3（文本 = words.json 的 name）。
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
WORDS_JSON = ROOT / "assets" / "content" / "courses" / "words.json"
OUT_DIR = ROOT / "assets" / "audio" / "words"


def jobs():
    words = json.loads(WORDS_JSON.read_text(encoding="utf-8"))["words"]
    return [(OUT_DIR / f"{w['wordId']}.mp3", w["name"]) for w in words]


async def synth(path: Path, text: str) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    tts = edge_tts.Communicate(text, voice=VOICE, rate=SENTENCE_RATE)
    await tts.save(str(path))
    return trim_silence(path)


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true", help="全量重生成")
    parser.add_argument("--only", default="", help="只处理一个 wordId")
    args = parser.parse_args()

    generated = 0
    skipped = 0
    failures = []
    for path, text in jobs():
        if args.only and path.stem != args.only:
            continue
        if path.exists() and path.stat().st_size > 0 and not args.force:
            skipped += 1
            continue
        try:
            trimmed = await synth(path, text)
            generated += 1
            suffix = "" if trimmed else "（未裁剪）"
            print(f"已生成 {path.relative_to(ROOT)} ←「{text}」{suffix}")
            await asyncio.sleep(0.25)
        except Exception as exc:  # noqa: BLE001 - 单个失败不中断
            failures.append((path.name, str(exc)))
            print(f"失败 {path.relative_to(ROOT)}：{exc}", file=sys.stderr)

    all_paths = [p for p, _t in jobs() if p.exists() and p.stat().st_size > 0]
    durations = [d for d in (probe_duration(p) for p in all_paths) if d is not None]
    print(
        f"已生成 {generated} 个；跳过 {skipped} 个；现有非空 {len(all_paths)} 个；"
        f"失败 {len(failures)} 个"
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
