#!/usr/bin/env python3
"""edge-tts 批量生成音频（规格 §5.1）。

用法（项目根目录）：
    python tools/gen_tts_audio.py              # 只补缺失文件（幂等；0 字节视为缺失）
    python tools/gen_tts_audio.py --force      # 全量重生成
    python tools/gen_tts_audio.py --trim-only  # 不联网：原地裁剪现有文件的首尾静音

依赖：
  - pip install edge-tts==7.3.1（Python >= 3.7）
  - ffmpeg / ffprobe（PATH 上，用于静音裁剪与时长复核；缺失时生成/补齐照常，
    仅跳过裁剪并在 stderr 告警）

生成时需联网；产物入库，App 端全离线。

静音裁剪（审查修复）：edge-tts 会把短文本补齐到约 1.87s 的最短时长，
词音 / 表扬音尾部可留 1.2~1.4s 空响（用户可见的空等）。裁剪链
「裁开头 → 反向 → 再裁开头 → 反向」等价于只裁首尾静音、不碰句中停顿
（比 stop_periods=-1 更保守：后者会把超过 stop_duration 的句中停顿也削短）。
"""
import argparse
import asyncio
import json
import shutil
import subprocess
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

FFMPEG = shutil.which("ffmpeg")
FFPROBE = shutil.which("ffprobe")

TRIM_FILTER = (
    "silenceremove=start_periods=1:start_duration=0.1:"
    "start_threshold=-45dB:start_silence=0.15,"
    "areverse,"
    "silenceremove=start_periods=1:start_duration=0.1:"
    "start_threshold=-45dB:start_silence=0.25,"
    "areverse"
)
TRIM_BITRATE = "64k"      # 裁剪必须重编码；比源 48k 略高，降低二次编码损失
MIN_TRIM_SECONDS = 0.3    # 裁穿护栏：裁剪结果短于此值则保留原文件
MIN_TRIM_GAIN = 0.05      # 已无可裁静音（结果没短这么多）则不重编码

# 时长口径（简报步骤 6 / 审查裁定）：词音、表扬 0.5~1.5s；指令音 1.5~3.0s。
RANGES = {
    "words": (0.5, 1.5),
    "praise": (0.5, 1.5),
    "instructions": (1.5, 3.0),
}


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


def probe_duration(path: Path):
    """ffprobe 实测时长（秒）；无 ffprobe 或探测失败返回 None。"""
    if FFPROBE is None:
        return None
    try:
        out = subprocess.run(
            [FFPROBE, "-v", "quiet", "-show_entries", "format=duration",
             "-of", "csv=p=0", str(path)],
            capture_output=True, text=True, encoding="utf-8",
            errors="replace", check=True,
        ).stdout.strip()
        return float(out)
    except Exception:  # noqa: BLE001 - 探测失败不致命
        return None


def audio_category(path: Path) -> str:
    """按输出位置归类，用于时长口径汇总。"""
    rel = path.relative_to(AUDIO_DIR)
    if rel.parent.name in ("words", "instructions", "questions"):
        return rel.parent.name
    if path.name.startswith("praise_"):
        return "praise"
    return "other"


def trim_silence(path: Path) -> bool:
    """原地裁剪首尾静音（临时文件 + replace 原子替换）。

    返回 True=已裁剪；False=未裁剪（无 ffmpeg/ffprobe、裁剪失败、
    裁剪结果短于 MIN_TRIM_SECONDS、或本来就没有可裁的静音）。
    """
    if FFMPEG is None or FFPROBE is None:
        return False
    original = probe_duration(path)
    tmp = path.parent / f".{path.name}.trim.tmp.mp3"
    try:
        subprocess.run(
            [FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
             "-i", str(path), "-af", TRIM_FILTER,
             "-c:a", "libmp3lame", "-b:a", TRIM_BITRATE,
             "-ar", "24000", "-ac", "1",
             str(tmp)],
            check=True, capture_output=True, text=True,
            encoding="utf-8", errors="replace",
        )
        trimmed = probe_duration(tmp)
        # 护栏：裁剪结果过短（近乎全是静音）就不替换，避免裁穿。
        if trimmed is None or trimmed < MIN_TRIM_SECONDS:
            return False
        # 已无可裁静音（如二次运行）：不重编码，避免二次编码损耗。
        if original is not None and trimmed >= original - MIN_TRIM_GAIN:
            return False
        tmp.replace(path)
        return True
    except Exception as exc:  # noqa: BLE001 - 单个失败不中断
        print(f"裁剪失败 {path.name}：{exc}", file=sys.stderr)
        return False
    finally:
        tmp.unlink(missing_ok=True)


def report_durations():
    """逐文件 ffprobe 复核时长，按类别汇总 min/max 与超口径清单。"""
    buckets = {}
    for path, _text, _rate in jobs():
        if path.exists():
            buckets.setdefault(audio_category(path), []).append(path)

    print("\n时长汇总（ffprobe 实测；口径：词音/表扬 0.5~1.5s，指令音 1.5~3.0s）：")
    for name in ("words", "instructions", "praise", "questions"):
        paths = buckets.get(name)
        if not paths:
            continue
        measured = [(p, probe_duration(p)) for p in paths]
        known = [d for _p, d in measured if d is not None]
        if not known:
            print(f"  {name}: n={len(paths)}（时长探测失败，未复核）")
            continue
        line = f"  {name}: n={len(paths)} min={min(known):.2f}s max={max(known):.2f}s"
        low, high = RANGES.get(name, (None, None))
        if low is None:
            print(f"{line}（无口径，仅记录）")
            continue
        out = [(p, d) for p, d in measured if d is not None and not (low <= d <= high)]
        print(f"{line} 超出 {low}~{high}s：{len(out)} 个")
        for p, d in out:
            flag = "低于下限" if d < low else "高于上限"
            print(f"    {p.relative_to(AUDIO_DIR)} {d:.2f}s（{flag}）")
        if name == "words" and any(d < low for _p, d in out):
            print("    （低于下限的多为单字词：语音本身即短，按裁定不补静音，如实报告）")
        for p, d in measured:
            if d is None:
                print(f"    时长探测失败：{p.relative_to(AUDIO_DIR)}")


def run_trim_only():
    """--trim-only：不联网，对 jobs() 里现存文件原地裁剪首尾静音。"""
    all_jobs = jobs()
    if FFMPEG is None or FFPROBE is None:
        print(
            f"未裁剪文件数：{len(all_jobs)}（PATH 上缺少 ffmpeg/ffprobe，"
            "文件仍合法可播放）。",
            file=sys.stderr,
        )
        report_durations()
        return

    trimmed, untrimmed = [], []
    for path, _text, _rate in all_jobs:
        if not path.exists() or path.stat().st_size == 0:
            untrimmed.append((path, "缺失或空文件"))
        elif trim_silence(path):
            trimmed.append(path)
        else:
            untrimmed.append((path, "护栏跳过或裁剪失败"))

    print(f"\n--trim-only：裁剪 {len(trimmed)} 个 / 共 {len(all_jobs)} 个；"
          f"未裁剪 {len(untrimmed)} 个。")
    for path, reason in untrimmed:
        print(f"  未裁剪（{reason}）：{path.relative_to(ROOT)}")
    report_durations()


async def synth(path: Path, text: str, rate: str) -> bool:
    """合成一个文件并立即裁剪静音；返回是否裁剪成功。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    tts = edge_tts.Communicate(text, voice=VOICE, rate=rate)
    await tts.save(str(path))
    # 保存后立即裁剪（审查修复：edge-tts 会给短文本补一段长尾部静音）。
    return trim_silence(path)


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true", help="全量重生成")
    parser.add_argument(
        "--trim-only", action="store_true",
        help="不联网：只对现有文件原地裁剪首尾静音，并复核时长",
    )
    args = parser.parse_args()

    if FFMPEG is None or FFPROBE is None:
        print(
            "警告：PATH 上未找到 ffmpeg/ffprobe，本次跳过静音裁剪与时长复核"
            "（生成/补齐照常进行，文件仍合法）。",
            file=sys.stderr,
        )

    if args.trim_only:
        run_trim_only()
        return

    failures = []
    generated = 0
    skipped = 0
    for path, text, rate in jobs():
        # 0 字节视为缺失（审查修复）：网络失败留下的空文件不能被幂等跳过。
        if path.exists() and path.stat().st_size > 0 and not args.force:
            skipped += 1
            continue
        try:
            trimmed = await synth(path, text, rate)
            generated += 1
            suffix = "" if trimmed else "（未裁剪）"
            print(f"已生成 {path.relative_to(ROOT)} ←「{text}」{suffix}")
            # 串行 + 小间隔，避免被服务端限流（文档 §5.4）。
            await asyncio.sleep(0.3)
        except Exception as exc:  # noqa: BLE001 - 单个失败不中断
            failures.append((path, str(exc)))
            print(f"失败 {path.relative_to(ROOT)}：{exc}", file=sys.stderr)

    print(f"\n已生成 {generated} 个；跳过已存在且非空的文件 {skipped} 个"
          f"（--force 可全量重生成）。")
    if FFMPEG is None or FFPROBE is None:
        print(f"未裁剪文件数：本次生成 {generated} 个（缺少 ffmpeg/ffprobe）。",
              file=sys.stderr)

    if failures:
        print(f"\n共 {len(failures)} 个失败，重跑补齐：", file=sys.stderr)
        for path, err in failures:
            print(f"  {path.name}: {err}", file=sys.stderr)
        sys.exit(1)
    report_durations()


if __name__ == "__main__":
    asyncio.run(main())
