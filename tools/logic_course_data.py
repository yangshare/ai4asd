"""领域 2 逻辑思维课程数据源（规格 2026-12-19-practice-logic-courses-design §6）。

- ``AUTO_COURSES``：14 门自动生成课（courseId → 模板、生成器名与参数）。
  ``tools/gen_logic_courses.py`` 按固定随机种子调用生成器出题。
- ``HAND_COURSES``：16 门手工课（Task 14 填充），结构::

      HAND_COURSES = {
          "20107": {
              "template": "logicChoice",
              "rounds": [
                  {
                      "questionString": "...",
                      "promptStyle": "single",        # 可选
                      "promptCards": [...],           # 可选
                      "questionCards": [...],         # 必填，恰 1 张 isCorrect
                      "destCards": [...],             # 可选
                      "answerSequence": [...],        # logicOrder 必填
                      "showMs": 2000,                 # logicMemory 可选
                  },
                  ...
              ],
          },
          ...
      }

  ``gen_logic_courses.py`` 统一补齐 ``templateKey`` / ``contentKey`` /
  ``questionAudio`` / 缺省 ``answerType`` 后与自动课合并写入 logic.json。

词表来源：``assets/content/words/*.json``（跳过 index.json）+
``assets/content/courses/words.json``。
"""
import hashlib
import json
from pathlib import Path

from course_catalog_data import CARD_SETS

ROOT = Path(__file__).resolve().parent.parent
WORDS_DIR = ROOT / "assets" / "content" / "words"
COURSES_WORDS = ROOT / "assets" / "content" / "courses" / "words.json"

SILHOUETTE_PREFIX = "assets/content/cards/sil_"

ANSWER_YES = {"label": "是的", "url": "assets/content/cards/answer_yes.png"}
ANSWER_NO = {"label": "不是", "url": "assets/content/cards/answer_no.png"}

# 卡片集中文名（筐名 / 找不一类题干用）。
SET_LABELS = {
    "food": "食物",
    "fruit": "水果",
    "animal": "动物",
    "body": "身体部位",
    "cloth": "衣物",
    "vehicle": "交通工具",
    "action": "动作",
    "daily": "生活用品",
    "veg": "蔬菜",
    "person": "人物",
    "drink": "饮料",
    "toy": "玩具",
    "color": "颜色",
    "shape": "形状",
    "furniture": "家具",
    "playground": "游乐场",
    "appliance": "家用电器",
    "place": "场所",
    "habit": "习惯",
    "weather": "天气",
    "plant": "植物",
    "stationery": "文具",
    "number": "数字",
    "emotion": "表情与感觉",
    "season": "季节",
    "time": "时间",
    "instrument": "乐器",
    "festive": "节日",
    "money": "货币",
    "nature": "自然",
    "build": "建筑",
    "safety": "安全标识",
    "direction": "方向",
    "job": "职业",
    "space": "空间",
    "letter": "字母",
    "scenery": "自然场所",
    "tool": "常见物品",
    "festival": "节庆",
    "home": "居家场所",
    "own": "所属物品",
    "src": "事物来源",
    "mixed": "混合",
}

_words_cache = None


def load_words():
    """读取并缓存词表：wordId → {"label": 名称, "url": "assets/content/cards/<wordId>.png"}。"""
    global _words_cache
    if _words_cache is not None:
        return _words_cache
    words = {}
    for path in sorted(WORDS_DIR.glob("*.json")):
        if path.name == "index.json":
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        for item in data.get("words", []):
            word_id = item["wordId"]
            words[word_id] = {
                "label": item["name"],
                "url": item.get("image") or f"assets/content/cards/{word_id}.png",
            }
    data = json.loads(COURSES_WORDS.read_text(encoding="utf-8"))
    for item in data.get("words", []):
        word_id = item["wordId"]
        words[word_id] = {
            "label": item["name"],
            "url": item.get("image") or f"assets/content/cards/{word_id}.png",
        }
    _words_cache = words
    return words


def word(word_id):
    """普通词卡（新 dict，调用方可自由加字段）。"""
    entry = load_words().get(word_id)
    if entry is None:
        raise KeyError(f"词表缺少 wordId：{word_id}")
    return {"label": entry["label"], "url": entry["url"]}


def sil(word_id):
    """剪影卡：label 仍为原词名，url 指向 sil_<wordId>.png。"""
    entry = load_words().get(word_id)
    if entry is None:
        raise KeyError(f"词表缺少 wordId：{word_id}")
    return {"label": entry["label"], "url": f"{SILHOUETTE_PREFIX}{word_id}.png"}


def scene(n):
    """方位合成场景图卡。"""
    return {
        "label": "情景",
        "url": f"assets/content/cards/scene_fangwei_{n}.png",
    }


def audio_path(text):
    """题干语音路径：sha1(text utf-8) 前 10 位十六进制。"""
    digest = hashlib.sha1(text.encode("utf-8")).hexdigest()[:10]
    return f"assets/audio/courses/logic_{digest}.mp3"


# 20108 找规律：模式 → (题干序列符号, 正确下一项符号)。
PATTERN_SPECS = {
    "ABAB": ("ABAB", "A"),
    "AABB": ("AABB", "A"),
    "ABCABC": ("ABCAB", "C"),
}

# 14 门自动生成课（Task 13）；其余 16 门手工课由 Task 14 填入 HAND_COURSES。
AUTO_COURSES = {
    # 相同配对：词池按 9 个集合轮流取词，选项 4 = 同词卡 + 3 张不同图卡。
    "20101": {
        "template": "logicMatch",
        "generator": "match_same",
        "params": {
            "sets": [
                "animal", "fruit", "vehicle", "toy", "cloth",
                "daily", "food", "appliance", "furniture",
            ],
        },
    },
    # 相似配对：按 10 个集合轮转，正确 = 同集下一词，干扰 3 张取自其他集。
    "20102": {
        "template": "logicMatch",
        "generator": "match_category",
        "params": {
            "sets": [
                "fruit", "animal", "vehicle", "toy", "cloth",
                "food", "stationery", "instrument", "appliance", "plant",
            ],
        },
    },
    # 影子配对：剪影池 = 动物 13 + 交通工具 8 = 21 词。
    "20103": {
        "template": "logicMatch",
        "generator": "match_shadow",
        "params": {"sets": ["animal", "vehicle"]},
    },
    # 分类：10 组 2 筐对，每筐 2–3 物品（4–6 物品/题）。
    "20104": {
        "template": "logicClassify",
        "generator": "classify",
        "params": {
            "rounds": [
                {"bins": ["fruit", "veg"], "counts": [2, 2]},
                {"bins": ["animal", "vehicle"], "counts": [3, 2]},
                {"bins": ["food", "toy"], "counts": [2, 3]},
                {"bins": ["cloth", "stationery"], "counts": [3, 3]},
                {"bins": ["appliance", "furniture"], "counts": [2, 2]},
                {"bins": ["plant", "instrument"], "counts": [2, 3]},
                {"bins": ["drink", "daily"], "counts": [3, 2]},
                {"bins": ["nature", "build"], "counts": [3, 3]},
                {"bins": ["weather", "season"], "counts": [2, 2]},
                {"bins": ["job", "place"], "counts": [2, 3]},
            ],
        },
    },
    # 肯定与否定：前 5 题「是」，后 5 题「不是」。
    "20105": {
        "template": "logicChoice",
        "generator": "choice_yes_no",
        "params": {
            "yes_words": [
                "fruit_pingguo", "animal_mao", "vehicle_qiche",
                "food_mianbao", "cloth_maozi",
            ],
            "no_pairs": [
                ("toy_jimu", "stationery_qianbi"),
                ("daily_beizi", "drink_niunai"),
                ("animal_gou", "fruit_xiangjiao"),
                ("plant_shu", "veg_huluobo"),
                ("instrument_gu", "appliance_dianshi"),
            ],
        },
    },
    # 排序：数字序列 7 条 + 时间 + 季节 + 时间词。
    "20106": {
        "template": "logicOrder",
        "generator": "order",
        "params": {
            "sequences": [
                ["number_1", "number_2", "number_3", "number_4"],
                ["number_2", "number_3", "number_4", "number_5"],
                ["number_3", "number_4", "number_5", "number_6"],
                ["number_4", "number_5", "number_6", "number_7"],
                ["number_5", "number_6", "number_7", "number_8"],
                ["number_6", "number_7", "number_8", "number_9"],
                ["number_7", "number_8", "number_9", "number_10"],
                ["time_zaoshang", "time_zhongwu", "time_xiawu", "time_wanshang"],
                ["season_chuntian", "season_xiatian", "season_qiutian", "season_dongtian"],
                ["time_zuotian", "time_jintian", "time_mingtian"],
            ],
        },
    },
    # 找规律：ABAB / AABB / ABCABC 轮转，集合轮转。
    "20108": {
        "template": "logicChoice",
        "generator": "pattern",
        "params": {
            "sets": ["shape", "color", "fruit", "animal", "vehicle"],
            "modes": [
                "ABAB", "AABB", "ABCABC",
                "ABAB", "AABB", "ABCABC",
                "ABAB", "AABB", "ABCABC",
                "ABAB",
            ],
        },
    },
    # 找不同：选项 4 = 3 张同词卡 + 1 张异词卡（异词卡 isCorrect）。
    "20116": {
        "template": "logicChoice",
        "generator": "odd_one_out",
        "params": {
            "sets": [
                "color", "animal", "fruit", "vehicle", "toy",
                "cloth", "food", "daily", "appliance", "stationery",
            ],
        },
    },
    # 找不一类：选项 4 = 该集 3 词 + 1 张他集词（他集词 isCorrect）。
    "20117": {
        "template": "logicChoice",
        "generator": "odd_category",
        "params": {
            "sets": [
                "fruit", "animal", "vehicle", "toy", "veg",
                "cloth", "food", "instrument", "stationery", "appliance",
            ],
        },
    },
    # 什么不见了：3 张同集卡展示 2000ms，藏 1 张。
    "20118": {
        "template": "logicMemory",
        "generator": "memory",
        "params": {
            "sets": [
                "fruit", "animal", "toy", "stationery", "vehicle",
                "cloth", "food", "daily", "plant", "instrument",
            ],
            "show_ms": 2000,
        },
    },
    # 高阶分类：3 筐 6–8 物品。
    "20121": {
        "template": "logicClassify",
        "generator": "classify",
        "params": {
            "rounds": [
                {"bins": ["fruit", "veg", "animal"], "counts": [2, 2, 2]},
                {"bins": ["food", "toy", "cloth"], "counts": [2, 2, 2]},
                {"bins": ["appliance", "furniture", "stationery"], "counts": [3, 2, 2]},
                {"bins": ["vehicle", "instrument", "plant"], "counts": [2, 3, 2]},
                {"bins": ["fruit", "veg", "drink"], "counts": [3, 3, 2]},
                {"bins": ["animal", "vehicle", "toy"], "counts": [2, 2, 2]},
                {"bins": ["cloth", "food", "furniture"], "counts": [3, 2, 2]},
                {"bins": ["stationery", "instrument", "appliance"], "counts": [2, 2, 3]},
                {"bins": ["drink", "daily", "plant"], "counts": [2, 3, 2]},
                {"bins": ["nature", "build", "season"], "counts": [3, 3, 2]},
            ],
        },
    },
    # 分类对应(初阶)：2 筐 4 物品。
    "20122": {
        "template": "logicClassify",
        "generator": "classify",
        "params": {
            "rounds": [
                {"bins": ["animal", "food"], "counts": [2, 2]},
                {"bins": ["fruit", "toy"], "counts": [2, 2]},
                {"bins": ["vehicle", "cloth"], "counts": [2, 2]},
                {"bins": ["plant", "stationery"], "counts": [2, 2]},
                {"bins": ["appliance", "weather"], "counts": [2, 2]},
                {"bins": ["daily", "instrument"], "counts": [2, 2]},
                {"bins": ["place", "job"], "counts": [2, 2]},
                {"bins": ["build", "nature"], "counts": [2, 2]},
                {"bins": ["fruit", "veg"], "counts": [2, 2]},
                {"bins": ["animal", "vehicle"], "counts": [2, 2]},
            ],
        },
    },
    # 分类对应(中阶)：3 筐 6 物品。
    "20123": {
        "template": "logicClassify",
        "generator": "classify",
        "params": {
            "rounds": [
                {"bins": ["fruit", "veg", "animal"], "counts": [2, 2, 2]},
                {"bins": ["food", "toy", "cloth"], "counts": [2, 2, 2]},
                {"bins": ["appliance", "furniture", "stationery"], "counts": [2, 2, 2]},
                {"bins": ["vehicle", "instrument", "plant"], "counts": [2, 2, 2]},
                {"bins": ["fruit", "veg", "drink"], "counts": [2, 2, 2]},
                {"bins": ["animal", "vehicle", "toy"], "counts": [2, 2, 2]},
                {"bins": ["cloth", "food", "furniture"], "counts": [2, 2, 2]},
                {"bins": ["stationery", "instrument", "appliance"], "counts": [2, 2, 2]},
                {"bins": ["drink", "daily", "plant"], "counts": [2, 2, 2]},
                {"bins": ["nature", "build", "weather"], "counts": [2, 2, 2]},
            ],
        },
    },
    # 分类对应(高阶)：3 筐 8 物品。
    "20124": {
        "template": "logicClassify",
        "generator": "classify",
        "params": {
            "rounds": [
                {"bins": ["fruit", "veg", "animal"], "counts": [3, 3, 2]},
                {"bins": ["food", "toy", "cloth"], "counts": [2, 3, 3]},
                {"bins": ["appliance", "furniture", "stationery"], "counts": [3, 2, 3]},
                {"bins": ["vehicle", "instrument", "plant"], "counts": [3, 3, 2]},
                {"bins": ["fruit", "veg", "drink"], "counts": [2, 3, 3]},
                {"bins": ["animal", "vehicle", "toy"], "counts": [3, 2, 3]},
                {"bins": ["cloth", "food", "furniture"], "counts": [3, 3, 2]},
                {"bins": ["stationery", "instrument", "appliance"], "counts": [2, 3, 3]},
                {"bins": ["drink", "daily", "plant"], "counts": [3, 2, 3]},
                {"bins": ["nature", "build", "weather"], "counts": [3, 3, 2]},
            ],
        },
    },
}

# 16 门手工课题表（Task 14 填充；结构见文件头说明）。
HAND_COURSES = {}
