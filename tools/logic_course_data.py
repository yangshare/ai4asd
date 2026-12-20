"""领域 2 逻辑思维课程数据源（规格 2026-12-19-practice-logic-courses-design §6）。

- ``AUTO_COURSES``：14 门自动生成课（courseId → 模板、生成器名与参数）。
  ``tools/gen_logic_courses.py`` 按固定随机种子调用生成器出题。
- ``HAND_COURSES``：16 门手工课（Task 14），结构::

      HAND_COURSES = {
          "20107": [
              {
                  "question": "左的反义词是什么？",
                  "prompt": ["direction_zuo"],          # 可选，wordId 列表（或 ("scene", n)）
                  "promptStyle": "single",              # 可选
                  "options": [("direction_you", True), ("direction_shang", False), ...],
              },
              ...
          ],
          ...
      }

  课程模板从 ``assets/content/courses/2.json`` 按 courseId 读取。
  ``gen_logic_courses.py`` 把 ``prompt`` / ``options`` 转成 CardInfo map，
  补齐 ``templateKey`` / ``contentKey`` / ``questionAudio`` / 缺省 ``answerType``
  后与自动课合并写入 logic.json。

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


# 20108 找规律：模式 → (题干序列符号, 正确下一项符号)。8 种与竞品选择页同名。
PATTERN_SPECS = {
    "ABAB": ("ABAB", "A"),
    "ABCABC": ("ABCAB", "C"),
    "AABAAB": ("AABAA", "B"),
    "ABBABB": ("ABBAB", "B"),
    "ABCDABCD": ("ABCDABC", "D"),
    "ABCCABCC": ("ABCCABC", "C"),
    "AABCAABC": ("AABCAAB", "C"),
    "AABBAABB": ("AABBAA", "B"),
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
    # 找规律：8 种模式各出 1 题（ABAB/ABCABC 各 2 题），集合轮转。
    "20108": {
        "template": "logicChoice",
        "generator": "pattern",
        "params": {
            "sets": ["shape", "color", "fruit", "animal", "vehicle"],
            "modes": [
                "ABAB", "ABCABC", "AABAAB", "ABBABB", "ABCDABCD",
                "ABCCABCC", "AABCAABC", "AABBAABB", "ABAB", "ABCABC",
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

# 16 门手工课题表（结构见文件头说明）；课程模板从 2.json 按 courseId 读取。
HAND_COURSES = {
    # 20107 反义词（logicChoice，8 题）：prompt = 题干词卡，选项 4 取 direction/space/time。
    "20107": [
        {
            "question": "左的反义词是什么？",
            "prompt": ["direction_zuo"],
            "options": [
                ("direction_you", True),
                ("direction_shang", False),
                ("direction_qian", False),
                ("direction_hou", False),
            ],
        },
        {
            "question": "上的反义词是什么？",
            "prompt": ["direction_shang"],
            "options": [
                ("direction_zuo", False),
                ("direction_xia", True),
                ("direction_you", False),
                ("direction_qian", False),
            ],
        },
        {
            "question": "前的反义词是什么？",
            "prompt": ["direction_qian"],
            "options": [
                ("direction_shang", False),
                ("direction_xia", False),
                ("direction_hou", True),
                ("direction_zuo", False),
            ],
        },
        {
            "question": "上面的反义词是什么？",
            "prompt": ["space_shangmian"],
            "options": [
                ("space_limian", False),
                ("space_waimian", False),
                ("space_qianmian", False),
                ("space_xiamian", True),
            ],
        },
        {
            "question": "里面的反义词是什么？",
            "prompt": ["space_limian"],
            "options": [
                ("space_shangmian", False),
                ("space_waimian", True),
                ("space_xiamian", False),
                ("space_pangbian", False),
            ],
        },
        {
            "question": "前面的反义词是什么？",
            "prompt": ["space_qianmian"],
            "options": [
                ("space_houmian", True),
                ("space_limian", False),
                ("space_waimian", False),
                ("space_zhongjian", False),
            ],
        },
        {
            "question": "早上的反义词是什么？",
            "prompt": ["time_zaoshang"],
            "options": [
                ("time_zhongwu", False),
                ("time_xiawu", False),
                ("time_wanshang", True),
                ("time_jintian", False),
            ],
        },
        {
            "question": "昨天的反义词是什么？",
            "prompt": ["time_zuotian"],
            "options": [
                ("time_jintian", False),
                ("time_zaoshang", False),
                ("time_wanshang", False),
                ("time_mingtian", True),
            ],
        },
    ],
    # 20109 怎么办（logicChoice，10 题）：无 prompt，情景句 + 4 张动作/物品卡。
    "20109": [
        {
            "question": "下雨了，出门要带什么？",
            "options": [
                ("tool_yusan", True),
                ("cloth_maozi", False),
                ("cloth_shoutao", False),
                ("daily_shaozi", False),
            ],
        },
        {
            "question": "天黑了看不见，要打开什么？",
            "options": [
                ("appliance_dianfengshan", False),
                ("tool_shoudiantong", True),
                ("appliance_bingxiang", False),
                ("appliance_weibolu", False),
            ],
        },
        {
            "question": "手脏了，应该怎么做？",
            "options": [
                ("action_pao", False),
                ("action_zuo", False),
                ("action_xishou", True),
                ("action_shui", False),
            ],
        },
        {
            "question": "天气冷了，应该怎么做？",
            "options": [
                ("habit_chifan", False),
                ("habit_shuijiao", False),
                ("habit_shangcesuo", False),
                ("habit_chuanyi", True),
            ],
        },
        {
            "question": "肚子饿了，应该怎么做？",
            "options": [
                ("habit_chifan", True),
                ("habit_shuaya", False),
                ("habit_chuanyi", False),
                ("habit_shangcesuo", False),
            ],
        },
        {
            "question": "口渴了，应该怎么做？",
            "options": [
                ("action_chi", False),
                ("action_he", True),
                ("action_shui", False),
                ("habit_shuaya", False),
            ],
        },
        {
            "question": "困了，应该怎么做？",
            "options": [
                ("action_chi", False),
                ("action_pao", False),
                ("action_xishou", False),
                ("habit_shuijiao", True),
            ],
        },
        {
            "question": "头发乱了，应该怎么做？",
            "options": [
                ("habit_xilian", False),
                ("habit_shuaya", False),
                ("habit_shutou", True),
                ("habit_xizao", False),
            ],
        },
        {
            "question": "脸脏了，应该怎么做？",
            "options": [
                ("habit_xilian", True),
                ("habit_shutou", False),
                ("habit_shuaya", False),
                ("habit_xizao", False),
            ],
        },
        {
            "question": "牙齿脏了，应该怎么做？",
            "options": [
                ("habit_xilian", False),
                ("habit_shutou", False),
                ("habit_xizao", False),
                ("habit_shuaya", True),
            ],
        },
    ],
    # 20110 吃什么（logicChoice，6 题）：动物吃什么 + 4 张食物卡。
    "20110": [
        {
            "question": "熊猫爱吃什么？",
            "options": [
                ("plant_zhuzi", True),
                ("veg_huluobo", False),
                ("fruit_xiangjiao", False),
                ("animal_yu", False),
            ],
        },
        {
            "question": "兔子爱吃什么？",
            "options": [
                ("animal_yu", False),
                ("veg_huluobo", True),
                ("food_xiangchang", False),
                ("toy_jimu", False),
            ],
        },
        {
            "question": "猴子爱吃什么？",
            "options": [
                ("plant_zhuzi", False),
                ("animal_yu", False),
                ("fruit_xiangjiao", True),
                ("plant_cao", False),
            ],
        },
        {
            "question": "猫爱吃什么？",
            "options": [
                ("fruit_pingguo", False),
                ("fruit_juzi", False),
                ("fruit_xiangjiao", False),
                ("animal_yu", True),
            ],
        },
        {
            "question": "牛爱吃什么？",
            "options": [
                ("veg_huluobo", False),
                ("plant_cao", True),
                ("fruit_xiangjiao", False),
                ("food_mianbao", False),
            ],
        },
        {
            "question": "鸭子爱吃什么？",
            "options": [
                ("plant_cao", False),
                ("fruit_xiangjiao", False),
                ("veg_huluobo", False),
                ("animal_yu", True),
            ],
        },
    ],
    # 20111 住哪里（logicChoice，6 题）：动物住在哪里 + 4 张场所/植物卡。
    "20111": [
        {
            "question": "小鸟住在哪里？",
            "options": [
                ("plant_shu", True),
                ("plant_hua", False),
                ("scenery_he", False),
                ("build_fangzi", False),
            ],
        },
        {
            "question": "小鱼住在哪里？",
            "options": [
                ("plant_shu", False),
                ("scenery_he", True),
                ("scenery_senlin", False),
                ("build_fangzi", False),
            ],
        },
        {
            "question": "蜜蜂住在哪里？",
            "options": [
                ("plant_shu", False),
                ("scenery_he", False),
                ("plant_hua", True),
                ("build_fangzi", False),
            ],
        },
        {
            "question": "熊猫住在哪里？",
            "options": [
                ("plant_hua", False),
                ("scenery_he", False),
                ("build_fangzi", False),
                ("scenery_senlin", True),
            ],
        },
        {
            "question": "小狗住在哪里？",
            "options": [
                ("build_fangzi", True),
                ("plant_shu", False),
                ("scenery_he", False),
                ("plant_hua", False),
            ],
        },
        {
            "question": "牛住在哪里？",
            "options": [
                ("build_fangzi", False),
                ("plant_cao", True),
                ("plant_shu", False),
                ("scenery_he", False),
            ],
        },
    ],
    # 20112 物品功能配对（logicMatch，8 题）：prompt = 物品卡，题「它是做什么用的？」
    "20112": [
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_yashua"],
            "options": [
                ("habit_shuaya", True),
                ("habit_xilian", False),
                ("habit_shutou", False),
                ("habit_xizao", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_shuzi"],
            "options": [
                ("habit_shuaya", False),
                ("habit_shutou", True),
                ("habit_xilian", False),
                ("habit_chifan", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_maojin"],
            "options": [
                ("habit_shutou", False),
                ("habit_shuaya", False),
                ("habit_xilian", True),
                ("habit_xizao", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_xiangzao"],
            "options": [
                ("habit_shuaya", False),
                ("habit_xilian", False),
                ("habit_shutou", False),
                ("habit_xizao", True),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_shaozi"],
            "options": [
                ("habit_chifan", True),
                ("action_he", False),
                ("habit_shuijiao", False),
                ("habit_chuanyi", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["daily_beizi"],
            "options": [
                ("habit_chifan", False),
                ("action_he", True),
                ("action_chi", False),
                ("habit_shuaya", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["tool_yusan"],
            "options": [
                ("weather_xiaxue", False),
                ("weather_guafeng", False),
                ("weather_xiayu", True),
                ("weather_qingtian", False),
            ],
        },
        {
            "question": "它是做什么用的？",
            "prompt": ["tool_yaoshi"],
            "options": [
                ("tool_chuizi", False),
                ("tool_shoudiantong", False),
                ("tool_dianchi", False),
                ("tool_suo", True),
            ],
        },
    ],
    # 20113 物品所属权（logicMatch，8 题）：prompt = 物品卡，题「这是谁的？」
    "20113": [
        {
            "question": "这是谁的？",
            "prompt": ["own_naiping"],
            "options": [
                ("person_baba", False),
                ("person_baobao", True),
                ("person_mom", False),
                ("person_nainai", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["own_lingdai"],
            "options": [
                ("person_baba", True),
                ("person_gege", False),
                ("person_yeye", False),
                ("person_didi", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["own_kouhong"],
            "options": [
                ("person_jiejie", False),
                ("person_meimei", False),
                ("person_mom", True),
                ("person_nainai", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["own_guazhang"],
            "options": [
                ("person_yeye", True),
                ("person_baobao", False),
                ("person_gege", False),
                ("person_meimei", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["own_yanjing"],
            "options": [
                ("person_nainai", True),
                ("person_baobao", False),
                ("person_didi", False),
                ("person_meimei", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["stationery_shubao"],
            "options": [
                ("person_baobao", False),
                ("person_didi", False),
                ("person_gege", False),
                ("person_jiejie", True),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["toy_wawa"],
            "options": [
                ("person_meimei", True),
                ("person_jiejie", False),
                ("person_didi", False),
                ("person_baobao", False),
            ],
        },
        {
            "question": "这是谁的？",
            "prompt": ["toy_jiqiren"],
            "options": [
                ("person_didi", False),
                ("person_gege", True),
                ("person_baba", False),
                ("person_meimei", False),
            ],
        },
    ],
    # 20114 事物的来源（logicMatch，7 题）：prompt = 成品卡，题「它来自哪里？」
    "20114": [
        {
            "question": "它来自哪里？",
            "prompt": ["drink_niunai"],
            "options": [
                ("animal_niu", True),
                ("src_ji", False),
                ("src_yang", False),
                ("src_mifeng", False),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["food_jidan"],
            "options": [
                ("src_yang", False),
                ("src_ji", True),
                ("src_mifeng", False),
                ("animal_niu", False),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["src_yangmao"],
            "options": [
                ("src_ji", False),
                ("animal_niu", False),
                ("src_yang", True),
                ("src_mifeng", False),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["food_mianbao"],
            "options": [
                ("src_shuidao", False),
                ("fruit_juzi", False),
                ("animal_niu", False),
                ("src_xiaomai", True),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["food_mifan"],
            "options": [
                ("src_shuidao", True),
                ("src_xiaomai", False),
                ("fruit_juzi", False),
                ("src_ji", False),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["drink_guozhi"],
            "options": [
                ("src_shuidao", False),
                ("fruit_juzi", True),
                ("src_xiaomai", False),
                ("veg_huluobo", False),
            ],
        },
        {
            "question": "它来自哪里？",
            "prompt": ["cloth_weijin"],
            "options": [
                ("animal_niu", False),
                ("src_ji", False),
                ("src_shuidao", False),
                ("src_yangmao", True),
            ],
        },
    ],
    # 20115 职业相关联（logicMatch，7 题）：prompt = 职业卡，题「哪个和它有关系？」
    "20115": [
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_yisheng"],
            "options": [
                ("place_yiyuan", True),
                ("place_xuexiao", False),
                ("place_shangdian", False),
                ("place_gongyuan", False),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_laoshi"],
            "options": [
                ("place_yiyuan", False),
                ("place_xuexiao", True),
                ("place_canting", False),
                ("place_chaoshi", False),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_xiaofangyuan"],
            "options": [
                ("vehicle_gongjiao", False),
                ("vehicle_qiche", False),
                ("vehicle_xiaofangche", True),
                ("vehicle_zixingche", False),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_chushi"],
            "options": [
                ("place_yiyuan", False),
                ("place_xuexiao", False),
                ("place_tushuguan", False),
                ("place_canting", True),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_siji"],
            "options": [
                ("place_yiyuan", False),
                ("vehicle_gongjiao", True),
                ("place_xuexiao", False),
                ("place_canting", False),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_jingcha"],
            "options": [
                ("place_tushuguan", False),
                ("vehicle_feiji", False),
                ("tool_chuizi", False),
                ("job_jingche", True),
            ],
        },
        {
            "question": "哪个和它有关系？",
            "prompt": ["job_nongmin"],
            "options": [
                ("stationery_qianbi", False),
                ("veg_huluobo", True),
                ("appliance_dianshi", False),
                ("toy_jimu", False),
            ],
        },
    ],
    # 20119 方位（logicChoice，8 题）：prompt = 合成场景图（scene 1..8），题「它在哪里？」
    # 方位（logicChoice，8 题）：按竞品选择页重组为 前后/左右/上下/里外 4 组 × 2 题。
    # 左右组用新场景 9（猫在狗左边）/10（猫在狗右边），答案卡用 direction_zuo/direction_you。
    "20119": [
        {
            "question": "它在哪里？",
            "prompt": [("scene", 5)],
            "promptStyle": "single",
            "options": [
                ("space_houmian", False),
                ("space_qianmian", True),
                ("space_shangmian", False),
                ("space_xiamian", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 6)],
            "promptStyle": "single",
            "options": [
                ("space_qianmian", False),
                ("space_houmian", True),
                ("space_shangmian", False),
                ("space_xiamian", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 9)],
            "promptStyle": "single",
            "options": [
                ("direction_you", False),
                ("direction_zuo", True),
                ("direction_shang", False),
                ("direction_xia", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 10)],
            "promptStyle": "single",
            "options": [
                ("direction_zuo", False),
                ("direction_you", True),
                ("direction_shang", False),
                ("direction_xia", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 1)],
            "promptStyle": "single",
            "options": [
                ("space_xiamian", False),
                ("space_shangmian", True),
                ("space_limian", False),
                ("space_waimian", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 2)],
            "promptStyle": "single",
            "options": [
                ("space_shangmian", False),
                ("space_xiamian", True),
                ("space_limian", False),
                ("space_waimian", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 3)],
            "promptStyle": "single",
            "options": [
                ("space_waimian", False),
                ("space_limian", True),
                ("space_shangmian", False),
                ("space_xiamian", False),
            ],
        },
        {
            "question": "它在哪里？",
            "prompt": [("scene", 4)],
            "promptStyle": "single",
            "options": [
                ("space_limian", False),
                ("space_waimian", True),
                ("space_shangmian", False),
                ("space_xiamian", False),
            ],
        },
    ],
    # 20120 哪里错了（logicChoice，8 题）：prompt = 用错的物品卡，正确项依次见 spec §6.1。
    "20120": [
        {
            "question": "用梳子刷牙，应该用什么？",
            "prompt": ["daily_shuzi"],
            "options": [
                ("daily_yashua", True),
                ("daily_maojin", False),
                ("daily_shaozi", False),
                ("daily_beizi", False),
            ],
        },
        {
            "question": "用牙刷梳头，应该用什么？",
            "prompt": ["daily_yashua"],
            "options": [
                ("daily_shuzi", True),
                ("daily_maojin", False),
                ("daily_shaozi", False),
                ("daily_beizi", False),
            ],
        },
        {
            "question": "用纸巾洗脸，应该用什么？",
            "prompt": ["daily_zhijin"],
            "options": [
                ("daily_shuzi", False),
                ("daily_maojin", True),
                ("daily_yashua", False),
                ("daily_beizi", False),
            ],
        },
        {
            "question": "用铅笔吃饭，应该用什么？",
            "prompt": ["stationery_qianbi"],
            "options": [
                ("daily_shuzi", False),
                ("daily_yashua", False),
                ("daily_shaozi", True),
                ("daily_beizi", False),
            ],
        },
        {
            "question": "用勺子写字，应该用什么？",
            "prompt": ["daily_shaozi"],
            "options": [
                ("stationery_chizi", False),
                ("stationery_qianbi", True),
                ("stationery_xiangpi", False),
                ("stationery_jiandao", False),
            ],
        },
        {
            "question": "用铅笔洗澡，应该用什么？",
            "prompt": ["stationery_qianbi"],
            "options": [
                ("daily_shuzi", False),
                ("daily_xiangzao", True),
                ("daily_yashua", False),
                ("daily_beizi", False),
            ],
        },
        {
            "question": "用袜子戴在头上，应该用什么？",
            "prompt": ["cloth_wazi"],
            "options": [
                ("cloth_shoutao", False),
                ("cloth_xie", False),
                ("cloth_maozi", True),
                ("cloth_kuzi", False),
            ],
        },
        {
            "question": "用碗喝水，应该用什么？",
            "prompt": ["daily_wan"],
            "options": [
                ("daily_shaozi", False),
                ("daily_yashua", False),
                ("daily_shuzi", False),
                ("daily_beizi", True),
            ],
        },
    ],
    # 20125 逻辑推理(初阶)（logicChoice，10 题）：1 步情景题。
    "20125": [
        {
            "question": "小明有苹果和香蕉，他吃了苹果，还剩什么？",
            "options": [
                ("fruit_pingguo", False),
                ("fruit_xiangjiao", True),
                ("fruit_juzi", False),
            ],
        },
        {
            "question": "盘子里有3个苹果，吃掉1个，还剩几个？",
            "options": [
                ("number_1", False),
                ("number_2", True),
                ("number_3", False),
            ],
        },
        {
            "question": "小红有2支铅笔，又买了1支，现在有几支？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "盘子里有4个包子，小明吃了1个，还剩几个？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "哥哥和妹妹一起吃饭，哥哥吃完了，谁还没吃完？",
            "options": [
                ("person_gege", False),
                ("person_meimei", True),
                ("person_mom", False),
            ],
        },
        {
            "question": "小猫有1条鱼，妈妈又给它1条，小鱼现在有几条？",
            "options": [
                ("number_1", False),
                ("number_3", False),
                ("number_2", True),
            ],
        },
        {
            "question": "书架上有5本书，小明拿走2本，还剩几本？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "妈妈买了3个橘子，又买了1个，一共有几个？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "篮子里有3根香蕉，小猴子吃了1根，还剩几根？",
            "options": [
                ("number_1", False),
                ("number_2", True),
                ("number_3", False),
            ],
        },
        {
            "question": "树上有3只小鸟，又飞来1只，一共有几只？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
    ],
    # 20126 逻辑推理(中阶)（logicChoice，10 题）：2 步比较 / 简单加减。
    "20126": [
        {
            "question": "哥哥比姐姐高，姐姐比弟弟高，谁最高？",
            "options": [
                ("person_jiejie", False),
                ("person_gege", True),
                ("person_didi", False),
            ],
        },
        {
            "question": "3加2等于几？",
            "options": [
                ("number_4", False),
                ("number_5", True),
                ("number_6", False),
            ],
        },
        {
            "question": "小明有5块糖，吃了2块，还剩几块？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "妈妈买了4个苹果，又买了2个，一共有几个？",
            "options": [
                ("number_4", False),
                ("number_5", False),
                ("number_6", True),
            ],
        },
        {
            "question": "大象比熊猫重，熊猫比兔子重，谁最重？",
            "options": [
                ("animal_daxiang", True),
                ("animal_xiongmao", False),
                ("animal_tuzi", False),
            ],
        },
        {
            "question": "姐姐比妹妹高，妈妈比姐姐高，谁最高？",
            "options": [
                ("person_jiejie", False),
                ("person_meimei", False),
                ("person_mom", True),
            ],
        },
        {
            "question": "7减3等于几？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "小红有2支铅笔，妈妈又给她3支，现在有几支？",
            "options": [
                ("number_4", False),
                ("number_5", True),
                ("number_6", False),
            ],
        },
        {
            "question": "长颈鹿比小兔高，小兔比小猫高，谁最矮？",
            "options": [
                ("animal_changjinglu", False),
                ("animal_tuzi", False),
                ("animal_mao", True),
            ],
        },
        {
            "question": "小明有6个气球，飞走了2个，又飞走了1个，还剩几个？",
            "options": [
                ("number_3", True),
                ("number_4", False),
                ("number_5", False),
            ],
        },
    ],
    # 20127 逻辑推理(高阶)（logicChoice，10 题）：3 步 / 混合加减。
    "20127": [
        {
            "question": "大象比长颈鹿重，长颈鹿比熊猫重，谁最轻？",
            "options": [
                ("animal_daxiang", False),
                ("animal_changjinglu", False),
                ("animal_xiongmao", True),
            ],
        },
        {
            "question": "小明有5块糖，吃了2块，又买了1块，现在有几块？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "妈妈买了3个苹果，爸爸买了2个苹果，小明吃了1个，还剩几个？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "哥哥比姐姐高，姐姐比弟弟高，弟弟比妹妹高，谁最矮？",
            "options": [
                ("person_gege", False),
                ("person_didi", False),
                ("person_meimei", True),
            ],
        },
        {
            "question": "公交车上有4个人，到站上来3个人，又下去2个人，现在车上有几个人？",
            "options": [
                ("number_4", False),
                ("number_5", True),
                ("number_6", False),
            ],
        },
        {
            "question": "小华有2本书，小红给小华2本，小华又借出去1本，小华现在有几本？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "小猫钓了4条鱼，又钓了2条，中午吃了3条，还剩几条？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "狮子比熊猫重，熊猫比长颈鹿重，长颈鹿比兔子重，谁最轻？",
            "options": [
                ("animal_shizi", False),
                ("animal_xiongmao", False),
                ("animal_changjinglu", False),
                ("animal_tuzi", True),
            ],
        },
        {
            "question": "5加4再减3等于几？",
            "options": [
                ("number_5", False),
                ("number_6", True),
                ("number_7", False),
            ],
        },
        {
            "question": "小明有7个积木，送给弟弟2个，爸爸又买了3个，现在有几个？",
            "options": [
                ("number_7", False),
                ("number_8", True),
                ("number_9", False),
            ],
        },
    ],
    # 20128 形状空间(初阶)（logicChoice，10 题）：形状基础认识。
    "20128": [
        {
            "question": "哪个形状有3个角？",
            "options": [
                ("shape_zhengfangxing", False),
                ("shape_sanjiaoxing", True),
                ("shape_yuanxing", False),
                ("shape_changfangxing", False),
            ],
        },
        {
            "question": "什么东西是圆圆的？",
            "options": [
                ("daily_qiu", True),
                ("stationery_benzi", False),
                ("stationery_chizi", False),
                ("toy_jimu", False),
            ],
        },
        {
            "question": "哪个形状是圆圆的？",
            "options": [
                ("shape_sanjiaoxing", False),
                ("shape_zhengfangxing", False),
                ("shape_yuanxing", True),
                ("shape_lingxing", False),
            ],
        },
        {
            "question": "哪个形状有4条边一样长？",
            "options": [
                ("shape_changfangxing", False),
                ("shape_sanjiaoxing", False),
                ("shape_tuoyuanxing", False),
                ("shape_zhengfangxing", True),
            ],
        },
        {
            "question": "哪个形状没有角？",
            "options": [
                ("shape_yuanxing", True),
                ("shape_sanjiaoxing", False),
                ("shape_zhengfangxing", False),
                ("shape_changfangxing", False),
            ],
        },
        {
            "question": "五角星是什么形状？",
            "options": [
                ("shape_yuanxing", False),
                ("shape_xingxing", True),
                ("shape_sanjiaoxing", False),
                ("shape_zhengfangxing", False),
            ],
        },
        {
            "question": "哪个形状像爱心？",
            "options": [
                ("shape_xinxing", True),
                ("shape_xingxing", False),
                ("shape_yuanxing", False),
                ("shape_sanjiaoxing", False),
            ],
        },
        {
            "question": "哪个形状是扁扁的、长长的？",
            "options": [
                ("shape_zhengfangxing", False),
                ("shape_yuanxing", False),
                ("shape_changfangxing", True),
                ("shape_sanjiaoxing", False),
            ],
        },
        {
            "question": "哪个形状像鸡蛋？",
            "options": [
                ("shape_yuanxing", False),
                ("shape_tuoyuanxing", True),
                ("shape_lingxing", False),
                ("shape_sanjiaoxing", False),
            ],
        },
        {
            "question": "哪个形状像风筝？",
            "options": [
                ("shape_zhengfangxing", False),
                ("shape_yuanxing", False),
                ("shape_xinxing", False),
                ("shape_lingxing", True),
            ],
        },
    ],
    # 20129 形状空间(中阶)（logicChoice，10 题）：边角计数与简单组合。
    "20129": [
        {
            "question": "正方形有几条边？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "两个三角形一共有几个角？",
            "options": [
                ("number_5", False),
                ("number_6", True),
                ("number_7", False),
            ],
        },
        {
            "question": "一个三角形有几个角？",
            "options": [
                ("number_2", False),
                ("number_3", True),
                ("number_4", False),
            ],
        },
        {
            "question": "长方形有几条边？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "两个正方形一共有几条边？",
            "options": [
                ("number_6", False),
                ("number_7", False),
                ("number_8", True),
            ],
        },
        {
            "question": "一个长方形和一个三角形一共有几个角？",
            "options": [
                ("number_6", False),
                ("number_7", True),
                ("number_8", False),
            ],
        },
        {
            "question": "五角星有几个角？",
            "options": [
                ("number_4", False),
                ("number_5", True),
                ("number_6", False),
            ],
        },
        {
            "question": "一个三角形和一个正方形一共有几条边？",
            "options": [
                ("number_6", False),
                ("number_7", True),
                ("number_8", False),
            ],
        },
        {
            "question": "三个三角形一共有几个角？",
            "options": [
                ("number_8", False),
                ("number_9", True),
                ("number_10", False),
            ],
        },
        {
            "question": "哪个形状有3条边？",
            "options": [
                ("shape_zhengfangxing", False),
                ("shape_sanjiaoxing", True),
                ("shape_changfangxing", False),
                ("shape_lingxing", False),
            ],
        },
    ],
    # 20130 形状空间(高阶)（logicChoice，10 题）：形状拼合 / 观察推理。
    "20130": [
        {
            "question": "用两个相同的三角形可以拼成什么形状？",
            "options": [
                ("shape_zhengfangxing", True),
                ("shape_yuanxing", False),
                ("shape_xinxing", False),
                ("shape_xingxing", False),
            ],
        },
        {
            "question": "用4个正方形可以拼成什么？",
            "options": [
                ("shape_yuanxing", False),
                ("shape_zhengfangxing", True),
                ("shape_xinxing", False),
                ("shape_lingxing", False),
            ],
        },
        {
            "question": "用两个一样的正方形可以拼成什么形状？",
            "options": [
                ("shape_changfangxing", True),
                ("shape_sanjiaoxing", False),
                ("shape_yuanxing", False),
                ("shape_xinxing", False),
            ],
        },
        {
            "question": "用正方形和三角形可以拼成什么？",
            "options": [
                ("build_qiao", False),
                ("build_fangzi", True),
                ("build_ta", False),
                ("build_zhangpeng", False),
            ],
        },
        {
            "question": "一个三角形剪掉一个角，还剩几个角？",
            "options": [
                ("number_3", False),
                ("number_4", True),
                ("number_5", False),
            ],
        },
        {
            "question": "用2个三角形可以拼成1个正方形，用4个这样的三角形可以拼成几个正方形？",
            "options": [
                ("number_1", False),
                ("number_2", True),
                ("number_3", False),
            ],
        },
        {
            "question": "搭一座桥要2个三角形积木，搭3座桥要几个三角形积木？",
            "options": [
                ("number_4", False),
                ("number_5", False),
                ("number_6", True),
            ],
        },
        {
            "question": "房子的屋顶通常是什么形状？",
            "options": [
                ("shape_yuanxing", False),
                ("shape_sanjiaoxing", True),
                ("shape_zhengfangxing", False),
                ("shape_xinxing", False),
            ],
        },
        {
            "question": "一个正方形和两个三角形一共有几个角？",
            "options": [
                ("number_8", False),
                ("number_9", False),
                ("number_10", True),
            ],
        },
        {
            "question": "易拉罐的上面和下面是什么形状？",
            "options": [
                ("shape_sanjiaoxing", False),
                ("shape_zhengfangxing", False),
                ("shape_yuanxing", True),
                ("shape_xingxing", False),
            ],
        },
    ],
}

# 16 门「先选训练内容」课程（竞品实测名单）的子内容表：
# courseId → [(suffix, label, [1-based 回合序号, ...]), ...]。
CONTENT_SPECS = {
    "20106": [
        ("c1", "一~四", [1]),
        ("c2", "二~五", [2]),
        ("c3", "三~六", [3]),
        ("c4", "四~七", [4]),
        ("c5", "五~八", [5]),
        ("c6", "六~九", [6]),
        ("c7", "七~十", [7]),
        ("c8", "早上到晚上", [8]),
        ("c9", "春夏秋冬", [9]),
        ("c10", "昨天今天明天", [10]),
    ],
    "20107": [
        ("c1", "左和右", [1]),
        ("c2", "上和下", [2]),
        ("c3", "前和后", [3]),
        ("c4", "上面和下面", [4]),
        ("c5", "里面和外面", [5]),
        ("c6", "前面和后面", [6]),
        ("c7", "早上和晚上", [7]),
        ("c8", "昨天和明天", [8]),
    ],
    "20108": [
        ("c1", "ABAB", [1, 9]),
        ("c2", "ABCABC", [2, 10]),
        ("c3", "AABAAB", [3]),
        ("c4", "ABBABB", [4]),
        ("c5", "ABCDABCD", [5]),
        ("c6", "ABCCABCC", [6]),
        ("c7", "AABCAABC", [7]),
        ("c8", "AABBAABB", [8]),
    ],
    "20114": [
        ("c1", "牛奶", [1]),
        ("c2", "鸡蛋", [2]),
        ("c3", "羊毛", [3]),
        ("c4", "面包", [4]),
        ("c5", "米饭", [5]),
        ("c6", "果汁", [6]),
        ("c7", "围巾", [7]),
    ],
    "20119": [
        ("c1", "前后", [1, 2]),
        ("c2", "左右", [3, 4]),
        ("c3", "上下", [5, 6]),
        ("c4", "里外", [7, 8]),
    ],
    "20121": [
        ("c1", "水果、蔬菜、动物", [1]),
        ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]),
        ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]),
        ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]),
        ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]),
        ("c10", "自然、建筑、季节", [10]),
    ],
    "20122": [
        ("c1", "动物、食物", [1]),
        ("c2", "水果、玩具", [2]),
        ("c3", "交通工具、衣物", [3]),
        ("c4", "植物、文具", [4]),
        ("c5", "家用电器、天气", [5]),
        ("c6", "生活用品、乐器", [6]),
        ("c7", "场所、职业", [7]),
        ("c8", "建筑、自然", [8]),
        ("c9", "水果、蔬菜", [9]),
        ("c10", "动物、交通工具", [10]),
    ],
    "20123": [
        ("c1", "水果、蔬菜、动物", [1]),
        ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]),
        ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]),
        ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]),
        ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]),
        ("c10", "自然、建筑、天气", [10]),
    ],
    "20124": [
        ("c1", "水果、蔬菜、动物", [1]),
        ("c2", "食物、玩具、衣物", [2]),
        ("c3", "家用电器、家具、文具", [3]),
        ("c4", "交通工具、乐器、植物", [4]),
        ("c5", "水果、蔬菜、饮料", [5]),
        ("c6", "动物、交通工具、玩具", [6]),
        ("c7", "衣物、食物、家具", [7]),
        ("c8", "文具、乐器、家用电器", [8]),
        ("c9", "饮料、生活用品、植物", [9]),
        ("c10", "自然、建筑、天气", [10]),
    ],
}

# 子内容 label 直接取各回合 questionString（每回合 1 项，10 项）。
QUESTION_LABEL_COURSES = {
    "20120",
    "20125",
    "20126",
    "20127",
    "20128",
    "20129",
    "20130",
}
