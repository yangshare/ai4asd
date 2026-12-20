#!/usr/bin/env python3
"""由 tools/logic_course_data.py 生成领域 2 逻辑思维题池 logic.json。

用法（项目根目录）：
    python tools/gen_logic_courses.py

输出：
    assets/content/courses/logic.json

自动生成课按课程固定随机种子（random.Random(int(courseId))）出题，
重复运行输出字节一致。校验失败以退出码 1 结束。
"""
import json
import random
import sys
from pathlib import Path

from logic_course_data import (
    ANSWER_NO,
    ANSWER_YES,
    AUTO_COURSES,
    CARD_SETS,
    CONTENT_SPECS,
    HAND_COURSES,
    PATTERN_SPECS,
    PLACE_RELATIONS,
    QUESTION_LABEL_COURSES,
    SET_LABELS,
    audio_path,
    load_words,
    place_speech_name,
    scene,
    sil,
    word,
)
from course_catalog_data import LOGIC_TEMPLATE_IDS

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "assets" / "content" / "courses" / "logic.json"
COURSE_CATALOG_PATH = ROOT / "assets" / "content" / "courses" / "2.json"
EXPECTED_DOMAIN2_COURSES = 30

ROUNDS_PER_COURSE = 10
# 20116 找不同：同题必有 3 张相同 label 的卡，豁免选项 label 唯一性。
DUPLICATE_LABEL_OPTION_COURSES = {"20116"}


def _opt(card, is_correct=False):
    out = dict(card)
    if is_correct:
        out["isCorrect"] = True
    return out


def _round(
    template,
    question_string,
    *,
    prompt_style=None,
    prompt_cards=None,
    question_cards=None,
    dest_cards=None,
    answer_type="stringEqual",
    extra=None,
):
    r = {
        "templateKey": template,
        "contentKey": "",
        "questionString": question_string,
        "questionAudio": "",
    }
    if prompt_style is not None:
        r["promptStyle"] = prompt_style
    if prompt_cards is not None:
        r["promptCards"] = prompt_cards
    if question_cards is not None:
        r["questionCards"] = question_cards
    if dest_cards is not None:
        r["destCards"] = dest_cards
    r["answerType"] = answer_type
    if extra:
        r.update(extra)
    return r


def _unique_names(ids):
    """剔除同名（理论上词名全局唯一，兜底保证同题选项 label 互异）。"""
    seen = set()
    out = []
    for wid in ids:
        label = load_words()[wid]["label"]
        if label in seen:
            continue
        seen.add(label)
        out.append(wid)
    return out


def load_course_templates():
    """读取 2.json：courseId → 课程模板 id。"""
    data = json.loads(COURSE_CATALOG_PATH.read_text(encoding="utf-8"))
    return {course["courseId"]: course["template"] for course in data.get("courses", [])}


def _prompt_card(entry):
    """手工题 prompt 条目：wordId 字符串，或 ("scene", n) 方位合成场景图。"""
    if isinstance(entry, str):
        return word(entry)
    if isinstance(entry, (tuple, list)) and len(entry) == 2 and entry[0] == "scene":
        return scene(entry[1])
    raise ValueError(f"未知 prompt 条目：{entry!r}")


def convert_place_rounds(info):
    """把 logicPlace 方位题表转成 round map（参照物/物品/两个落点区）。"""
    rounds = []
    for spec in info:
        reference = word(spec["reference"])
        item = word(spec["item"])
        zones = PLACE_RELATIONS[spec["layout"]]
        answer = dict(zones)[spec["zone"]]
        spoken = place_speech_name(item["label"])
        rounds.append(
            _round(
                "logicPlace",
                f"把{spoken}放到{reference['label']}{answer}",
                prompt_cards=[reference],
                question_cards=[item],
                dest_cards=[{"label": label, "zone": key} for key, label in zones],
                answer_type="stringEqual",
                extra={"answerString": answer, "layout": spec["layout"]},
            )
        )
    return rounds


def convert_hand_rounds(info, template):
    """把 HAND_COURSES 的 wordId 题表转成 round map（CardInfo）。"""
    if template == "logicPlace":
        return convert_place_rounds(info)
    rounds = []
    for spec in info:
        options = []
        for wid, is_correct in spec["options"]:
            card = word(wid)
            if is_correct:
                card["isCorrect"] = True
            options.append(card)
        prompt_ids = spec.get("prompt")
        prompt_cards = (
            [_prompt_card(entry) for entry in prompt_ids] if prompt_ids else None
        )
        rounds.append(
            _round(
                template,
                spec["question"],
                prompt_style=spec.get("promptStyle"),
                prompt_cards=prompt_cards,
                question_cards=options,
            )
        )
    return rounds


def _set_ids(key):
    ids = CARD_SETS[key]
    if ids and not all(wid in load_words() for wid in ids):
        missing = [wid for wid in ids if wid not in load_words()]
        raise KeyError(f"CARD_SETS[{key}] 含词表缺失词：{missing}")
    return list(ids)


# ---------- 生成器（返回回合列表，逐条确定性） ----------


def gen_match_same(params, rng):
    sets = params["sets"]
    all_ids = _unique_names([wid for key in sets for wid in CARD_SETS[key]])
    used_per_set = {key: 0 for key in sets}
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        set_key = sets[i % len(sets)]
        ids = _set_ids(set_key)
        idx = used_per_set[set_key] % len(ids)
        used_per_set[set_key] += 1
        prompt_id = ids[idx]
        prompt_label = load_words()[prompt_id]["label"]
        distractor_pool = [
            wid for wid in all_ids
            if wid != prompt_id and load_words()[wid]["label"] != prompt_label
        ]
        distractors = rng.sample(distractor_pool, 3)
        options = [_opt(word(prompt_id), True)] + [_opt(word(wid)) for wid in distractors]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicMatch",
                "哪一张和它一样？",
                prompt_cards=[word(prompt_id)],
                question_cards=options,
            )
        )
    return rounds


def gen_match_category(params, rng):
    sets = params["sets"]
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        set_key = sets[i % len(sets)]
        ids = _set_ids(set_key)
        idx = i % len(ids)
        prompt_id = ids[idx]
        correct_id = ids[(idx + 1) % len(ids)]
        other_ids = _unique_names(
            [
                wid
                for other_set in sets
                if other_set != set_key
                for wid in CARD_SETS[other_set]
            ]
        )
        correct_label = load_words()[correct_id]["label"]
        pool = [wid for wid in other_ids if load_words()[wid]["label"] != correct_label]
        distractors = rng.sample(pool, 3)
        options = [_opt(word(correct_id), True)] + [_opt(word(wid)) for wid in distractors]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicMatch",
                "哪一张和它是一类？",
                prompt_cards=[word(prompt_id)],
                question_cards=options,
            )
        )
    return rounds


def gen_match_shadow(params, rng):
    sets = params["sets"]
    pool = _unique_names([wid for key in sets for wid in CARD_SETS[key]])
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        set_key = sets[i % len(sets)]
        ids = _set_ids(set_key)
        prompt_id = ids[(i // len(sets)) % len(ids)]
        prompt_label = load_words()[prompt_id]["label"]
        others = [
            wid for wid in pool
            if wid != prompt_id and load_words()[wid]["label"] != prompt_label
        ]
        distractors = rng.sample(others, 3)
        options = [_opt(sil(prompt_id), True)] + [_opt(sil(wid)) for wid in distractors]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicMatch",
                "哪一张是它的影子？",
                prompt_cards=[word(prompt_id)],
                question_cards=options,
            )
        )
    return rounds


def gen_classify(params, rng):
    specs = params["rounds"]
    rounds = []
    for spec in specs:
        bins = spec["bins"]
        counts = spec["counts"]
        dest_cards = []
        items = []
        for key, count in zip(bins, counts):
            ids = _unique_names(_set_ids(key))
            picked = rng.sample(ids, count)
            bin_label = SET_LABELS[key]
            dest_cards.append(
                {
                    "label": bin_label,
                    "url": word(ids[0])["url"],
                }
            )
            for wid in picked:
                card = word(wid)
                card["bin"] = bin_label
                items.append(card)
        rng.shuffle(items)
        rounds.append(
            _round(
                "logicClassify",
                "把卡片分一分",
                question_cards=items,
                dest_cards=dest_cards,
            )
        )
    return rounds


def gen_choice_yes_no(params, rng):
    rounds = []
    for wid in params["yes_words"]:
        card = word(wid)
        options = [_opt(ANSWER_YES, True), _opt(ANSWER_NO)]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicChoice",
                f"这是{card['label']}吗？",
                prompt_style="single",
                prompt_cards=[card],
                question_cards=options,
            )
        )
    for shown_id, asked_id in params["no_pairs"]:
        shown = word(shown_id)
        asked = word(asked_id)
        options = [_opt(ANSWER_YES), _opt(ANSWER_NO, True)]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicChoice",
                f"这是{asked['label']}吗？",
                prompt_style="single",
                prompt_cards=[shown],
                question_cards=options,
            )
        )
    return rounds


def gen_order(params, rng):
    rounds = []
    for seq in params["sequences"]:
        labels = [word(wid)["label"] for wid in seq]
        cards = [word(wid) for wid in seq]
        rng.shuffle(cards)
        rounds.append(
            _round(
                "logicOrder",
                "按顺序排一排",
                question_cards=cards,
                answer_type="sequence",
                extra={"answerSequence": labels},
            )
        )
    return rounds


def gen_pattern(params, rng):
    sets = params["sets"]
    modes = params["modes"]
    rounds = []
    for i, mode in enumerate(modes):
        set_key = sets[i % len(sets)]
        seq_symbols, next_symbol = PATTERN_SPECS[mode]
        needed = len(set(seq_symbols))
        ids = _unique_names(_set_ids(set_key))
        chosen = rng.sample(ids, needed)
        sym_to_card = {
            chr(ord("A") + idx): word(wid) for idx, wid in enumerate(chosen)
        }
        prompt_cards = [dict(sym_to_card[sym]) for sym in seq_symbols]
        correct_card = sym_to_card[next_symbol]
        correct_label = correct_card["label"]
        distractor_pool = [
            wid for wid in ids
            if load_words()[wid]["label"] != correct_label
        ]
        distractors = rng.sample(distractor_pool, 2)
        options = [_opt(correct_card, True)] + [_opt(word(wid)) for wid in distractors]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicChoice",
                "接下来是什么？",
                prompt_style="pattern",
                prompt_cards=prompt_cards,
                question_cards=options,
            )
        )
    return rounds


def gen_odd_one_out(params, rng):
    sets = params["sets"]
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        base_set = sets[i % len(sets)]
        diff_set = sets[(i + 1) % len(sets)]
        base_id = rng.choice(_unique_names(_set_ids(base_set)))
        diff_id = rng.choice(_unique_names(_set_ids(diff_set)))
        base_card = word(base_id)
        diff_card = word(diff_id)
        options = [_opt(base_card), _opt(base_card), _opt(base_card), _opt(diff_card, True)]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicChoice",
                "哪一个不一样？",
                question_cards=options,
            )
        )
    return rounds


def gen_odd_category(params, rng):
    sets = params["sets"]
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        set_key = sets[i % len(sets)]
        other_key = sets[(i + 1) % len(sets)]
        target_ids = rng.sample(_unique_names(_set_ids(set_key)), 3)
        outsider_id = rng.choice(_unique_names(_set_ids(other_key)))
        options = [_opt(word(wid)) for wid in target_ids] + [
            _opt(word(outsider_id), True)
        ]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicChoice",
                f"哪个不是{SET_LABELS[set_key]}？",
                question_cards=options,
            )
        )
    return rounds


def gen_memory(params, rng):
    sets = params["sets"]
    show_ms = params.get("show_ms", 2000)
    rounds = []
    for i in range(ROUNDS_PER_COURSE):
        set_key = sets[i % len(sets)]
        ids = rng.sample(_unique_names(_set_ids(set_key)), 3)
        prompt_cards = [word(wid) for wid in ids]
        hidden_index = rng.randrange(3)
        options = [
            _opt(word(wid), idx == hidden_index) for idx, wid in enumerate(ids)
        ]
        rng.shuffle(options)
        rounds.append(
            _round(
                "logicMemory",
                "什么不见了？",
                prompt_cards=prompt_cards,
                question_cards=options,
                extra={"showMs": show_ms},
            )
        )
    return rounds


GENERATORS = {
    "match_same": gen_match_same,
    "match_category": gen_match_category,
    "match_shadow": gen_match_shadow,
    "classify": gen_classify,
    "choice_yes_no": gen_choice_yes_no,
    "order": gen_order,
    "pattern": gen_pattern,
    "odd_one_out": gen_odd_one_out,
    "odd_category": gen_odd_category,
    "memory": gen_memory,
}


def finalize_rounds(course_id, template, rounds):
    out = []
    for i, raw in enumerate(rounds):
        r = dict(raw)
        r["templateKey"] = template
        r["contentKey"] = f"{course_id}-{i + 1:02d}"
        question = r.get("questionString", "")
        r["questionAudio"] = audio_path(question)
        if "answerType" not in r:
            r["answerType"] = "sequence" if template == "logicOrder" else "stringEqual"
        out.append(r)
    return out


# ---------- 校验 ----------


def check(condition, message, errors):
    if not condition:
        errors.append(message)


def validate_course(course_id, template, rounds, errors, *, exact_count):
    check(
        template in LOGIC_TEMPLATE_IDS,
        f"{course_id} 未知题型模板 {template}",
        errors,
    )
    if exact_count:
        check(
            len(rounds) == ROUNDS_PER_COURSE,
            f"{course_id} 题数应为 {ROUNDS_PER_COURSE}，实际 {len(rounds)}",
            errors,
        )
    else:
        if template == "logicPlace":
            check(
                len(rounds) == 40,
                f"{course_id} logicPlace 题数应为 40，实际 {len(rounds)}",
                errors,
            )
        else:
            check(
                6 <= len(rounds) <= ROUNDS_PER_COURSE,
                f"{course_id} 手工课题数应为 6–{ROUNDS_PER_COURSE}，实际 {len(rounds)}",
                errors,
            )
    seen_keys = set()
    seen_questions = set()
    for i, r in enumerate(rounds):
        ck = r.get("contentKey", "")
        check(
            ck == f"{course_id}-{i + 1:02d}",
            f"{course_id} 第 {i + 1} 题 contentKey 应为 {course_id}-{i + 1:02d}，实际 {ck!r}",
            errors,
        )
        check(ck not in seen_keys, f"{course_id} 重复 contentKey {ck}", errors)
        seen_keys.add(ck)
        if r.get("templateKey") != template:
            errors.append(f"{ck} templateKey 应为 {template}，实际 {r.get('templateKey')!r}")

        question = r.get("questionString", "")
        check(isinstance(question, str) and question != "", f"{ck} 缺 questionString", errors)
        expected_audio = audio_path(question) if isinstance(question, str) else ""
        check(
            r.get("questionAudio") == expected_audio,
            f"{ck} questionAudio 不符：{r.get('questionAudio')!r} != {expected_audio!r}",
            errors,
        )

        if template == "logicPlace":
            check(r.get("answerType") == "stringEqual", f"{ck} logicPlace answerType 应为 stringEqual", errors)
            prompt_cards = r.get("promptCards", [])
            question_cards = r.get("questionCards", [])
            dest_cards = r.get("destCards", [])
            check(len(prompt_cards) == 1, f"{ck} logicPlace 应有 1 张 promptCards，实际 {len(prompt_cards)}", errors)
            check(len(question_cards) == 1, f"{ck} logicPlace 应有 1 张 questionCards，实际 {len(question_cards)}", errors)
            check(len(dest_cards) == 2, f"{ck} logicPlace 应有 2 张 destCards，实际 {len(dest_cards)}", errors)
            dest_labels = [c.get("label") for c in dest_cards]
            dest_zones = [c.get("zone") for c in dest_cards]
            check(len(dest_labels) == len(set(dest_labels)), f"{ck} 落点 label 重复：{dest_labels}", errors)
            check(len(dest_zones) == len(set(dest_zones)), f"{ck} 落点 zone 重复：{dest_zones}", errors)
            layout = r.get("layout")
            check(layout in PLACE_RELATIONS, f"{ck} logicPlace 未知 layout：{layout!r}", errors)
            if layout in PLACE_RELATIONS:
                zone_labels = dict(PLACE_RELATIONS[layout])
                check(
                    set(dest_zones) == set(zone_labels),
                    f"{ck} 落点 zone 集合应为 {list(zone_labels)}，实际 {dest_zones}",
                    errors,
                )
                for card in dest_cards:
                    zone = card.get("zone")
                    check(
                        zone_labels.get(zone) == card.get("label"),
                        f"{ck} 落点 {zone!r} 的 label 应为 {zone_labels.get(zone)!r}，实际 {card.get('label')!r}",
                        errors,
                    )
            answer = r.get("answerString")
            check(answer in dest_labels, f"{ck} answerString {answer!r} 不在落点 label 中", errors)
            if len(prompt_cards) == 1 and len(question_cards) == 1:
                ref_label = prompt_cards[0].get("label")
                item_label = question_cards[0].get("label")
                expected_question = f"把{place_speech_name(item_label)}放到{ref_label}{answer}"
                check(
                    question == expected_question,
                    f"{ck} questionString 应为 {expected_question!r}，实际 {question!r}",
                    errors,
                )
            check(question not in seen_questions, f"{ck} 题干重复：{question!r}", errors)
            seen_questions.add(question)
            continue

        if template == "logicOrder":
            check(r.get("answerType") == "sequence", f"{ck} logicOrder answerType 应为 sequence", errors)
            seq = r.get("answerSequence")
            cards = r.get("questionCards", [])
            check(isinstance(seq, list) and len(seq) >= 2, f"{ck} answerSequence 缺或过短", errors)
            labels = [c.get("label") for c in cards]
            check(
                len(labels) >= 2 and len(labels) == len(set(labels)),
                f"{ck} questionCards label 重复或不足",
                errors,
            )
            if isinstance(seq, list):
                check(
                    set(seq) == set(labels) and len(seq) == len(labels),
                    f"{ck} answerSequence 与 questionCards label 集合不相等",
                    errors,
                )
            continue

        if template == "logicClassify":
            check(r.get("answerType") == "stringEqual", f"{ck} logicClassify answerType 应为 stringEqual", errors)
            dest_cards = r.get("destCards", [])
            cards = r.get("questionCards", [])
            bins = [b.get("label") for b in dest_cards]
            check(2 <= len(dest_cards) <= 3, f"{ck} 筐数应为 2–3，实际 {len(dest_cards)}", errors)
            check(len(bins) == len(set(bins)), f"{ck} 筐 label 重复：{bins}", errors)
            check(len(cards) >= 4, f"{ck} 物品卡应 ≥4，实际 {len(cards)}", errors)
            item_labels = [c.get("label") for c in cards]
            check(
                len(item_labels) == len(set(item_labels)),
                f"{ck} 物品卡 label 重复",
                errors,
            )
            used_bins = set()
            for item in cards:
                bin_label = item.get("bin")
                check(bin_label in bins, f"{ck} 物品 {item.get('label')} 的 bin 不在筐 label 中：{bin_label!r}", errors)
                used_bins.add(bin_label)
            for bin_label in bins:
                check(bin_label in used_bins, f"{ck} 筐 {bin_label} 没有物品", errors)
            continue

        # logicMatch / logicChoice / logicMemory
        check(r.get("answerType") == "stringEqual", f"{ck} {template} answerType 应为 stringEqual", errors)
        cards = r.get("questionCards", [])
        check(2 <= len(cards) <= 4, f"{ck} 选项卡数应为 2–4，实际 {len(cards)}", errors)
        labels = [c.get("label") for c in cards]
        correct = [c for c in cards if c.get("isCorrect") is True]
        check(len(correct) == 1, f"{ck} 应恰 1 张 isCorrect，实际 {len(correct)}", errors)

        if course_id in DUPLICATE_LABEL_OPTION_COURSES:
            if len(cards) == 4 and len(correct) == 1:
                correct_label = correct[0].get("label")
                others = [c.get("label") for c in cards if c is not correct[0]]
                check(
                    len(set(others)) == 1 and others[0] != correct_label,
                    f"{ck} 找不同应为 3 张同 label + 1 张不同 label：{labels}",
                    errors,
                )
        else:
            check(
                len(labels) == len(set(labels)),
                f"{ck} 选项 label 重复：{labels}",
                errors,
            )

        if template == "logicMatch":
            check(
                len(r.get("promptCards", [])) == 1,
                f"{ck} logicMatch 应有 1 张提示卡",
                errors,
            )
        if template == "logicMemory":
            prompt_cards = r.get("promptCards", [])
            prompt_labels = [c.get("label") for c in prompt_cards]
            check(len(prompt_cards) == 3, f"{ck} logicMemory 应有 3 张 promptCards", errors)
            check(
                len(prompt_labels) == len(set(prompt_labels)),
                f"{ck} logicMemory promptCards label 重复",
                errors,
            )
            if len(correct) == 1:
                check(
                    correct[0].get("label") in prompt_labels,
                    f"{ck} 被藏卡 {correct[0].get('label')} 不在 promptCards 中",
                    errors,
                )


def build_contents(course_id, rounds, errors):
    """生成并校验某门课的子内容列表；不在 16 门名单返回 None。"""
    if course_id in QUESTION_LABEL_COURSES:
        specs = [
            (f"c{i + 1}", r.get("questionString", ""), [i + 1])
            for i, r in enumerate(rounds)
        ]
    elif course_id in CONTENT_SPECS:
        specs = CONTENT_SPECS[course_id]
    else:
        return None
    contents = []
    seen_ids = set()
    seen_labels = set()
    seen_rounds = {}
    for suffix, label, numbers in specs:
        cid = f"{course_id}-{suffix}"
        check(cid not in seen_ids, f"{course_id} 子内容 id 重复：{cid}", errors)
        seen_ids.add(cid)
        check(isinstance(label, str) and label != "", f"{cid} 缺 label", errors)
        check(label not in seen_labels, f"{course_id} 子内容 label 重复：{label}", errors)
        seen_labels.add(label)
        round_keys = []
        for n in numbers:
            check(1 <= n <= len(rounds), f"{cid} 回合序号越界：{n}", errors)
            if not (1 <= n <= len(rounds)):
                continue
            key = f"{course_id}-{n:02d}"
            check(key not in seen_rounds, f"{course_id} 回合 {key} 被多个子内容引用", errors)
            seen_rounds[key] = cid
            round_keys.append(key)
        check(bool(round_keys), f"{cid} roundKeys 为空", errors)
        contents.append({"id": cid, "label": label, "roundKeys": round_keys})
    all_keys = {f"{course_id}-{i + 1:02d}" for i in range(len(rounds))}
    missing = sorted(all_keys - set(seen_rounds))
    check(not missing, f"{course_id} 子内容未覆盖回合：{missing}", errors)
    return contents


def main():
    errors = []
    overlap = set(AUTO_COURSES) & set(HAND_COURSES)
    check(not overlap, f"AUTO_COURSES 与 HAND_COURSES 重复 courseId：{sorted(overlap)}", errors)
    check(
        len(AUTO_COURSES) == 14,
        f"AUTO_COURSES 应为 14 门，实际 {len(AUTO_COURSES)}",
        errors,
    )
    check(
        len(HAND_COURSES) == 16,
        f"HAND_COURSES 应为 16 门，实际 {len(HAND_COURSES)}",
        errors,
    )
    content_override = set(CONTENT_SPECS) & QUESTION_LABEL_COURSES
    check(
        not content_override,
        f"CONTENT_SPECS 与 QUESTION_LABEL_COURSES 重复：{sorted(content_override)}",
        errors,
    )
    check(
        len(set(CONTENT_SPECS) | QUESTION_LABEL_COURSES) == 16,
        "有子内容的逻辑课应为 16 门，实际 "
        f"{len(set(CONTENT_SPECS) | QUESTION_LABEL_COURSES)}",
        errors,
    )
    try:
        catalog_templates = load_course_templates()
    except Exception as exc:  # noqa: BLE001 - 汇总为校验失败
        catalog_templates = {}
        errors.append(f"读取 2.json 失败：{exc!r}")
    check(
        len(catalog_templates) == EXPECTED_DOMAIN2_COURSES,
        f"2.json 应有 {EXPECTED_DOMAIN2_COURSES} 门课程，实际 {len(catalog_templates)}",
        errors,
    )

    courses_payload = []
    for course_id in sorted(set(AUTO_COURSES) | set(HAND_COURSES)):
        catalog_template = catalog_templates.get(course_id)
        check(
            catalog_template is not None,
            f"{course_id} 不在 2.json 课程表中",
            errors,
        )
        if course_id in AUTO_COURSES:
            info = AUTO_COURSES[course_id]
            template = info["template"]
            gen_name = info["generator"]
            if gen_name not in GENERATORS:
                errors.append(f"{course_id} 未知生成器 {gen_name}")
                continue
            rng = random.Random(int(course_id))
            try:
                raw_rounds = GENERATORS[gen_name](info.get("params", {}), rng)
            except Exception as exc:  # noqa: BLE001 - 汇总为校验失败
                errors.append(f"{course_id} 生成失败：{exc!r}")
                continue
        else:
            info = HAND_COURSES[course_id]
            template = catalog_template
            if template is None:
                continue
            try:
                raw_rounds = convert_hand_rounds(info, template)
            except Exception as exc:  # noqa: BLE001 - 汇总为校验失败
                errors.append(f"{course_id} 手工题转换失败：{exc!r}")
                continue

        if catalog_template is not None:
            check(
                template == catalog_template,
                f"{course_id} 模板与 2.json 不一致：{template!r} != {catalog_template!r}",
                errors,
            )
        rounds = finalize_rounds(course_id, template, raw_rounds)
        validate_course(
            course_id,
            template,
            rounds,
            errors,
            exact_count=course_id in AUTO_COURSES,
        )
        contents = build_contents(course_id, rounds, errors)
        entry = {"courseId": course_id}
        if contents is not None:
            entry["contents"] = contents
        entry["rounds"] = rounds
        courses_payload.append(entry)

    missing_courses = sorted(set(catalog_templates) - set(HAND_COURSES) - set(AUTO_COURSES))
    check(
        not missing_courses,
        f"2.json 课程缺题池：{missing_courses}",
        errors,
    )

    if errors:
        print("校验失败：", file=sys.stderr)
        for message in errors:
            print(f"  - {message}", file=sys.stderr)
        sys.exit(1)

    payload = {"courses": courses_payload}
    OUT_PATH.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    total_rounds = sum(len(c["rounds"]) for c in courses_payload)
    total_contents = sum(len(c.get("contents", [])) for c in courses_payload)
    print(
        f"已生成：{len(courses_payload)} 门逻辑课程，{total_rounds} 道题，"
        f"{total_contents} 个子内容 → {OUT_PATH}"
    )


if __name__ == "__main__":
    main()
