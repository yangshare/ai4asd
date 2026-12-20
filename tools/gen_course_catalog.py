#!/usr/bin/env python3
"""由 tools/course_catalog_data.py 生成课程目录 JSON（规格 2026-12-19-practice-courses-design §4.1）。

用法（项目根目录）：
    python tools/gen_course_catalog.py

输出：
    assets/content/courses/index.json
    assets/content/courses/{1,2,3}.json
    assets/content/courses/words.json
"""
import json
import sys
from pathlib import Path

from course_catalog_data import (
    CARD_SETS,
    CONFUSABLE_PAIRS,
    COURSES,
    EXISTING,
    LOGIC_TEMPLATE_IDS,
    NEW_WORDS,
)

ROOT = Path(__file__).resolve().parent.parent
WORDS_DIR = ROOT / "assets" / "content" / "words"
CARDS_DIR = ROOT / "assets" / "content" / "cards"
OUT_DIR = ROOT / "assets" / "content" / "courses"

EXPECTED_COUNTS = {1: 36, 2: 30, 3: 33}
EXPECTED_NEW_WORDS = 290


def load_existing_names():
    """现有词库 wordId -> 词名。"""
    index = json.loads((WORDS_DIR / "index.json").read_text(encoding="utf-8"))
    names = {}
    for category_id in index["categoryIds"]:
        data = json.loads(
            (WORDS_DIR / f"{category_id}.json").read_text(encoding="utf-8")
        )
        for word in data["words"]:
            names[word["wordId"]] = word["name"]
    return names


def check(condition, message, errors):
    if not condition:
        errors.append(message)


def main():
    errors = []
    existing_names = load_existing_names()
    existing_ids = set(existing_names)
    for key, ids in EXISTING.items():
        for word_id in ids:
            check(word_id in existing_ids, f"EXISTING[{key}] 含未知词 {word_id}", errors)

    # 新词：全局唯一 id / 名称，且不与现有词库重名
    new_id_to_name = {}
    seen_names = {}
    for set_key, entries in NEW_WORDS.items():
        for word_id, name in entries:
            check(word_id not in new_id_to_name, f"新词 wordId 重复：{word_id}", errors)
            check(name not in seen_names, f"新词名重复：{name}（{seen_names.get(name)} / {word_id}）", errors)
            check(name not in existing_names.values(), f"新词名与现有词库冲突：{name}（{word_id}）", errors)
            new_id_to_name[word_id] = name
            seen_names[name] = word_id
    check(
        len(new_id_to_name) == EXPECTED_NEW_WORDS,
        f"新词数量应为 {EXPECTED_NEW_WORDS}，实际 {len(new_id_to_name)}",
        errors,
    )

    # 易混词对：双方都必须是课程专属新词（现有词库词需手改词库 JSON）
    confusables = {}
    for first, second in CONFUSABLE_PAIRS:
        for word_id in (first, second):
            check(
                word_id in new_id_to_name,
                f"CONFUSABLE_PAIRS 引用未知非课程新词：{word_id}",
                errors,
            )
        check(first != second, f"CONFUSABLE_PAIRS 不能自配对：{first}", errors)
        if first in new_id_to_name and second in new_id_to_name and first != second:
            confusables.setdefault(first, []).append(second)
            confusables.setdefault(second, []).append(first)

    # 卡片集引用有效
    all_word_ids = existing_ids | set(new_id_to_name)
    for set_key, ids in CARD_SETS.items():
        check(len(ids) == len(set(ids)), f"CARD_SETS[{set_key}] 有重复 wordId", errors)
        for word_id in ids:
            check(word_id in all_word_ids, f"CARD_SETS[{set_key}] 引用未知词 {word_id}", errors)

    # 课程：数量 / 唯一性 / 卡片集 / 图标词
    course_files = {}
    all_course_ids = set()
    for domain_id, rows in COURSES.items():
        check(
            len(rows) == EXPECTED_COUNTS[domain_id],
            f"领域 {domain_id} 课程数应为 {EXPECTED_COUNTS[domain_id]}，实际 {len(rows)}",
            errors,
        )
        names_in_domain = set()
        courses = []
        for course_id, name, set_key, icon_word in rows:
            check(course_id not in all_course_ids, f"courseId 重复：{course_id}", errors)
            all_course_ids.add(course_id)
            check(name not in names_in_domain, f"领域 {domain_id} 课程名重复：{name}", errors)
            names_in_domain.add(name)
            if domain_id == 2:
                template = set_key
                check(
                    template in LOGIC_TEMPLATE_IDS,
                    f"课程 {course_id} 引用未知题型模板 {template}",
                    errors,
                )
                check(
                    icon_word in all_word_ids
                    or (CARDS_DIR / f"{icon_word}.png").exists(),
                    f"课程 {course_id} 的图标词 {icon_word} 不在词表且无图卡",
                    errors,
                )
                courses.append({
                    "courseId": course_id,
                    "name": name,
                    "icon": f"assets/content/cards/{icon_word}.png",
                    "template": template,
                    "wordIds": [],
                })
                continue
            check(set_key in CARD_SETS, f"课程 {course_id} 引用未知卡片集 {set_key}", errors)
            word_ids = CARD_SETS.get(set_key, [])
            check(len(word_ids) >= 2, f"课程 {course_id} 卡片不足 2 张", errors)
            check(
                icon_word in word_ids,
                f"课程 {course_id} 的图标词 {icon_word} 不在卡片集 {set_key} 中",
                errors,
            )
            courses.append({
                "courseId": course_id,
                "name": name,
                "icon": f"assets/content/cards/{icon_word}.png",
                "wordIds": list(word_ids),
            })
        course_files[domain_id] = {"domainId": domain_id, "courses": courses}

    if errors:
        print("校验失败：", file=sys.stderr)
        for message in errors:
            print(f"  - {message}", file=sys.stderr)
        sys.exit(1)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    _write(OUT_DIR / "index.json", {"domainIds": sorted(COURSES)})
    for domain_id, payload in course_files.items():
        _write(OUT_DIR / f"{domain_id}.json", payload)
    _write(OUT_DIR / "words.json", {
        "words": [
            {
                "wordId": word_id,
                "name": name,
                "image": f"assets/content/cards/{word_id}.png",
                "audio": f"assets/audio/words/{word_id}.mp3",
                **(
                    {"confusables": confusables[word_id]}
                    if word_id in confusables
                    else {}
                ),
            }
            for word_id, name in new_id_to_name.items()
        ]
    })
    total = sum(len(rows) for rows in COURSES.values())
    print(f"已生成：{len(COURSES)} 个领域，{total} 门课程，{len(new_id_to_name)} 个新词")


def _write(path, payload):
    path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
