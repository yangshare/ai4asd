# TTS 语音合成接口说明

> 本项目（早期密集训练实战图解 68 集短视频）全部配音所用引擎的接口整理，供其他应用直接调用。

## 1. 引擎概述

| 项目 | 说明 |
|---|---|
| 库 | **edge-tts** `7.3.1`（Python） |
| 后端 | 微软 Edge 浏览器在线朗读服务（Azure Speech 同源神经音色） |
| 费用 | **免费，无需 API Key**，不注册即可用 |
| 网络 | **需联网**（访问 `speech.platform.bing.com`）；如有代理可传 `proxy` 参数 |
| 输出 | MP3 音频 + 可选的**词级时间戳**（WordBoundary），可用于字幕/动画对时 |
| 依赖 | Python ≥ 3.7，`aiohttp>=3.8` |
| 局限 | 单次请求文本按 **4096 字节**自动分段（库内部处理，超长文本无需自己切）；属非官方接口，微软侧调整极少数情况下可能失效 |

本项目安装方式：便携离线装在 `_制作工具/pylibs/`，运行时 `PYTHONPATH` 指向该目录。其他应用推荐直接 pip 安装：

```bash
pip install edge-tts==7.3.1
```

## 2. 方式一：命令行（最快上手）

安装后自带 `edge-tts` 命令（pylibs 里是 `pylibs/bin/edge-tts.exe`）：

```bash
# 合成语音
edge-tts --voice zh-CN-XiaoxiaoNeural --text "你好，世界" --write-media out.mp3

# 同时输出词级时间戳（WebVTT 格式）
edge-tts --voice zh-CN-XiaoxiaoNeural --text "你好，世界" \
         --write-media out.mp3 --write-subtitles out.vtt

# 列出全部可用音色（几百个，含多语言）
edge-tts --list-voices

# 边合成边播放（需要本地音频播放器）
edge-playback --voice zh-CN-XiaoxiaoNeural --text "你好，世界"
```

## 3. 方式二：Python API（推荐，功能完整）

### 3.1 最简合成（一句话出 MP3）

```python
import asyncio
import edge_tts

async def main():
    tts = edge_tts.Communicate(
        "ABA，应用行为分析。",
        voice="zh-CN-XiaoxiaoNeural",   # 项目主音色「晓晓」
        rate="+0%",                      # 语速，如 "+10%" 加速 / "-10%" 减速
    )
    await tts.save("out.mp3")            # 一行保存

asyncio.run(main())
```

### 3.2 流式合成 + 词级时间戳（本项目 tts.py 的核心用法）

时间戳是做字幕、动画对时的依据：

```python
import asyncio
import edge_tts

async def synth(text, voice, out_mp3, rate="+0%"):
    """返回词级时间戳列表 [(词文本, 开始秒, 结束秒), ...]，音频块追加写入 mp3"""
    words = []
    c = edge_tts.Communicate(text, voice, rate=rate, boundary="WordBoundary")
    async for chunk in c.stream():
        if chunk["type"] == "audio":
            with open(out_mp3, "ab") as f:      # 注意：追加写("ab")，先清空旧文件
                f.write(chunk["data"])
        elif chunk["type"] in ("WordBoundary", "SentenceBoundary"):
            # offset/duration 单位是 100 纳秒，除以 1e7 得秒
            words.append((chunk["text"],
                          chunk["offset"] / 1e7,
                          (chunk["offset"] + chunk["duration"]) / 1e7))
    return words

words = asyncio.run(synth("一个行为发生之后紧接着发生了什么，决定了这个行为以后是变多还是变少。",
                          "zh-CN-XiaoxiaoNeural", "out.mp3"))
print(words[:3])
# [('一个', 0.01, 0.15), ('行为', 0.16, 0.35), ...]
```

> `boundary="WordBoundary"` 是关键：库默认是 `SentenceBoundary`（只给句级边界），要词级时间戳必须显式传 `WordBoundary`。

### 3.3 `Communicate` 完整参数

```python
edge_tts.Communicate(
    text,                            # str，必填；超长自动按 4096 字节分段
    voice="zh-CN-XiaoxiaoNeural",    # 音色短名，见 §4
    *,
    rate="+0%",                      # 语速："+"加速/"-"减速，整数百分比，必须带 % 
    volume="+0%",                    # 音量，格式同上
    pitch="+0Hz",                    # 音调，单位 Hz，如 "-20Hz"
    boundary="SentenceBoundary",     # "WordBoundary"=词级时间戳 / "SentenceBoundary"=句级
    connector=None,                  # 自定义 aiohttp.BaseConnector（连接池复用）
    proxy=None,                      # 代理，如 "http://127.0.0.1:7890"
    connect_timeout=10,              # 连接超时（秒）
    receive_timeout=60,              # 接收超时（秒）
)
```

`stream()` 产出的 chunk 结构：

| chunk["type"] | 内容 |
|---|---|
| `"audio"` | `chunk["data"]` = MP3 音频字节块（多块，顺序追加即完整音频） |
| `"WordBoundary"` | `chunk["text"]`（词）、`chunk["offset"]`（起始，100ns）、`chunk["duration"]`（时长，100ns） |
| `"SentenceBoundary"` | 同上，粒度为句 |
| `"audio-metadata"` | 音频元信息（WordBoundary 模式下库自动开启） |

## 4. 音色（中文）

本项目试音对比后**选定 `zh-CN-XiaoxiaoNeural`（晓晓·温暖自然）为全系列 68 集配音音色**。其余实测可用：

| voice 参数 | 音色 | 特点 |
|---|---|---|
| `zh-CN-XiaoxiaoNeural` | 女 · 晓晓 | **项目主用**，温暖自然 |
| `zh-CN-XiaoyiNeural` | 女 · 晓伊 | 清亮活泼 |
| `zh-CN-YunxiNeural` | 男 · 云希 | 阳光亲切 |
| `zh-CN-YunjianNeural` | 男 · 云健 | 沉稳浑厚 |
| `zh-CN-YunyangNeural` | 男 · 云扬 | 专业播音腔 |

更多音色（粤语、东北话、陕西话、童声及各外语）用 `edge-tts --list-voices` 查看，命名规则 `xx-XX-<名字>Neural`。

## 5. 项目实战经验（可直接复用）

### 5.1 发音修正：同字数替换

多音字读错时，把合成文本**替换成同字数的无歧义字**，发音正确且时间戳逐字对齐不受影响（字幕仍显示原文）：

```python
PRON_WORDS = {
    "分类": "纷类",   # 晓晓会把「分」读成 fèn（"分内"的"分"），用「纷」锁定 fēn
}

def fix_pron(text):
    # 全大写缩写拆开读字母：ABA → "A B A"（否则会读成单词/含糊带过）
    import re
    text = re.sub(r"(?<![A-Za-z])([A-Z]{2,})(?![A-Za-z])",
                  lambda m: " ".join(m.group(1)), text)
    for a, b in PRON_WORDS.items():
        text = text.replace(a, b)
    return text
```

注意：Python 的 `\b` 在中文语境把汉字当单词字符，正则断言要用 ASCII 前后瞻（如上）。

### 5.2 词时间戳 → 字幕条

本项目做法（`_制作工具/tts.py` 的 `build_cues`）：按标点把文本切成子句，把词时间戳按顺序归入所属子句，取该组词的 `首词start ~ 末词end` 作为一条字幕时间；超 24 字的子句在词边界对半再切。兜底方案是按字符占比比例分配。

### 5.3 探测实际音频时长

时间戳与真实时长可能有出入（库的时间戳起点略有偏移），成片对时以 ffprobe 实测为准：

```python
import subprocess
def probe_duration(path):
    r = subprocess.run(["ffprobe", "-v", "quiet", "-show_entries", "format=duration",
                        "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True)
    return float(r.stdout.strip())
```

### 5.4 其他注意

- 追加写 MP3 前先删除旧文件（`Path.unlink(missing_ok=True)`），否则流式块会接在旧音频后面。
- 合成文本里的标点会自然产生停顿；按标点切句做字幕效果最好。
- 高并发批量合成时建议串行或小并发（每段一次独立的 HTTP 请求），过快可能被服务端限流。
- 需要绝对稳定/商业用途时，可平滑换成 Azure Speech 官方 SDK（音色同名，接口概念一致，但需 Key、按量计费）。

## 6. 本项目封装脚本

`_制作工具/tts.py` 是面向本项目「分镜脚本」的批量封装（按 seg 模块逐分镜配音、汇总 `timing.json`、生成全片 `字幕.srt`），其依赖的底层接口即上文 §3.2。若其他应用只是"文本 → MP3(+时间戳)"，用 §3.1 / §3.2 的最小示例即可，无需引入该脚本。
