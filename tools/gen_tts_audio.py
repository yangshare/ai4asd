#!/usr/bin/env python3
"""edge-tts 批量生成音频（规格 §5.1）。

用法（项目根目录）：
    python tools/gen_tts_audio.py            # 只补缺失文件（幂等）
    python tools/gen_tts_audio.py --force    # 全量重生成

依赖：pip install edge-tts==7.3.1（Python >= 3.7）
生成时需联网；产物入库，App 端全离线。
"""
import argparse
import asyncio
import json
import sys
from pathlib import Path

import edge_tts

ROOT = Path(__file__).resolve().parent.parent
WORDS_DIR = ROOT / "assets" / "content" / "words"
AUDIO_DIR = ROOT / "assets" / "audio"

VOICE = "zh-CN-XiaoxiaoNeural"  # 晓晓：温暖自然，全项目主音色
SENTENCE_RATE = "-10%"          # 词音 / 问句 / 指令音：放慢一档
PRAISE_RATE = "+0%"
PRAISE = ["真棒！", "太厉害了！", "好棒呀！", "真聪明！", "说得真好！"]


def load_words():
    """读取词库索引与全部类别文件，返回词条列表。"""
    index = json.loads((WORDS_DIR / "index.json").read_text(encoding="utf-8"))
    words = []
    for category_id in index["categoryIds"]:
        data = json.loads(
            (WORDS_DIR / f"{category_id}.json").read_text(encoding="utf-8")
        )
        words.extend(data["words"])
    return words


def jobs():
    """返回 [(输出路径, 文本, 语速)]；词音只读词名，不读别名。"""
    result = []
    for word in load_words():
        word_id, name = word["wordId"], word["name"]
        result.append((AUDIO_DIR / "words" / f"{word_id}.mp3", name, SENTENCE_RATE))
        result.append(
            (
                AUDIO_DIR / "instructions" / f"{word_id}_1.mp3",
                f"把{name}给妈妈",
                SENTENCE_RATE,
            )
        )
        result.append(
            (
                AUDIO_DIR / "instructions" / f"{word_id}_2.mp3",
                f"先拿{name}，再给妈妈",
                SENTENCE_RATE,
            )
        )
    result.append(
        (AUDIO_DIR / "questions" / "what_is_this.mp3", "这是什么？", SENTENCE_RATE)
    )
    for i, text in enumerate(PRAISE, start=1):
        result.append((AUDIO_DIR / f"praise_{i}.mp3", text, PRAISE_RATE))
    return result


async def synth(path: Path, text: str, rate: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    tts = edge_tts.Communicate(text, voice=VOICE, rate=rate)
    await tts.save(str(path))


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true", help="全量重生成")
    args = parser.parse_args()

    failures = []
    for path, text, rate in jobs():
        if path.exists() and not args.force:
            continue
        try:
            await synth(path, text, rate)
            print(f"已生成 {path.relative_to(ROOT)} ←「{text}」")
            # 串行 + 小间隔，避免被服务端限流（文档 §5.4）。
            await asyncio.sleep(0.3)
        except Exception as exc:  # noqa: BLE001 - 单个失败不中断
            failures.append((path, str(exc)))
            print(f"失败 {path.relative_to(ROOT)}：{exc}", file=sys.stderr)

    if failures:
        print(f"\n共 {len(failures)} 个失败，重跑补齐：", file=sys.stderr)
        for path, err in failures:
            print(f"  {path.name}: {err}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    asyncio.run(main())
