# -*- coding: utf-8 -*-
"""全量素材核验：文件数量、命名、尺寸、音频格式 对照 开发指导文档 表22/表23"""
import json, os, wave
from PIL import Image

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
ok, fail = [], []

def chk(name, cond, detail=""):
    (ok if cond else fail).append("%s %s" % (name, detail))

def img(rel, w, h):
    p = os.path.join(BASE, rel)
    if not os.path.exists(p):
        chk(rel, False, "缺失"); return
    with Image.open(p) as im:
        chk(rel, im.size == (w, h), "%s 期望%dx%d" % (str(im.size), w, h))

def wav(rel, maxsec=None, minsec=None):
    p = os.path.join(BASE, rel)
    if not os.path.exists(p):
        chk(rel, False, "缺失"); return
    with wave.open(p) as w:
        sec = w.getnframes() / w.getframerate()
        good = w.getframerate() == 44100 and w.getsampwidth() == 2 and w.getnchannels() == 1
        if maxsec: good = good and sec <= maxsec + 0.05
        if minsec: good = good and sec >= minsec - 0.05
        chk(rel, good, "%.1fs %dHz" % (sec, w.getframerate()))

# 灰灰序列帧（表9帧数 + 960x960 + 命名0001起）
for anim, n in [("huihui_idle", 2), ("huihui_walk", 8), ("huihui_happy", 8), ("huihui_encourage", 6),
                ("huihui_clap", 6), ("huihui_eat", 10), ("huihui_sleepy", 8), ("huihui_dance", 12)]:
    d = os.path.join(BASE, "common", "huihui", anim)
    fs = sorted(os.listdir(d)) if os.path.isdir(d) else []
    chk(anim + " 帧数", len(fs) == n, "%d 期望%d" % (len(fs), n))
    for i, f in enumerate(fs):
        if f != "%s_%04d.png" % (anim, i + 1):
            chk(anim + " 命名", False, f); break
    else:
        chk(anim + " 命名", True)
    if fs:
        with Image.open(os.path.join(d, fs[0])) as im:
            chk(anim + " 尺寸", im.size == (960, 960) and im.mode == "RGBA", str(im.size) + " " + im.mode)
chk("角色定稿页", os.path.exists(os.path.join(BASE, "common", "huihui", "huihui_model_sheet.png")))

# 通用UI（表22）
img("common/ui/ui_btn_main_normal@2x.png", 960, 320)
img("common/ui/ui_btn_main_pressed@2x.png", 960, 320)
img("common/ui/ui_card_frame@2x.png", 1120, 1120)
img("common/ui/ui_hourglass@2x.png", 480, 720)
img("g3/bubbles/g3_bubble_full@2x.png", 640, 640)
img("g3/bubbles/g3_bubble_pop@2x.png", 640, 640)
img("g3/avatars/g3_avatar_frame@2x.png", 480, 480)
for k in ("select", "cut", "cook", "blow", "feed"):
    img("common/ui/ui_flow_%s@2x.png" % k, 240, 240)
img("g2/containers/g2_container_basket@2x.png", 960, 840)
img("g4/tools/g4_tool_pot@2x.png", 960, 840)
img("g4/tools/g4_tool_stove@2x.png", 960, 840)
img("common/ui/ui_progress_track@2x.png", 960, 96)
img("common/ui/ui_progress_fill@2x.png", 960, 96)
img("common/ui/ui_progress_ring_track@2x.png", 480, 480)
img("common/ui/ui_progress_ring_fill@2x.png", 480, 480)
img("common/ui/ui_confetti@2x.png", 1024, 1024)
for g in ("g1", "g2", "g3", "g4", "g5"):
    img("common/ui/ui_home_icon_%s@2x.png" % g, 480, 480)
for n in ("g1_pick", "g1_say", "g1_wait", "g1_no",
          "g2_tap", "g2_putin", "g2_color", "g2_seq", "g2_category",
          "g3_turn", "g3_wait", "g3_three",
          "g4_click", "g4_full", "g4_listen", "g4_flow",
          "g5_animals", "g5_song"):
    img("common/ui/ui_mode_%s@2x.png" % n, 640, 640)

# g1-g5 图片
for n in ("g1_item_bubble", "g1_item_yogurt", "g1_item_cookie"):
    img("g1/items/%s_normal@2x.png" % n, 720, 720)
img("g1/items/g1_item_no_normal@2x.png", 720, 720)
for n in ("mama", "baba", "nainai"):
    img("g1/givers/g1_giver_%s_normal@2x.png" % n, 720, 720)
    img("g3/avatars/g3_avatar_%s_normal@2x.png" % n, 720, 720)
for n in ("apple_red", "apple_green", "banana_yellow", "car_blue", "ball_red", "block_colorful"):
    img("g2/items/g2_item_%s_normal@2x.png" % n, 720, 720)
for n in ("fish", "carrot", "strawberry", "corn"):
    img("g4/foods/g4_food_%s_normal@2x.png" % n, 720, 720)
    img("g4/foods/g4_food_%s_cut@2x.png" % n, 720, 720)
for n in ("cat", "dog", "duck", "sheep"):
    img("g5/animals/g5_animal_%s_normal@2x.png" % n, 800, 800)
    img("g5/animals/g5_animal_%s_call@2x.png" % n, 800, 800)
for n in ("star", "sun", "eye"):
    img("g5/hints/g5_hint_%s@2x.png" % n, 512, 512)
for b in ("g1/bg/g1_bg_home.jpg", "g2/bg/g2_bg_room.jpg", "g4/bg/g4_bg_kitchen.jpg", "g5/bg/g5_bg_stage.jpg"):
    p = os.path.join(BASE, b)
    if os.path.exists(p):
        with Image.open(p) as im:
            chk(b, im.size == (1920, 1200), str(im.size))
    else:
        chk(b, False, "缺失")

# 音频
sfx_list = ["sfx_click", "sfx_correct", "sfx_bubble_pop", "sfx_ding", "sfx_cut", "sfx_boil", "sfx_blow",
            "sfx_chomp", "sfx_purr", "sfx_heart", "sfx_clap", "sfx_yawn", "sfx_firework"]
for s in sfx_list:
    wav("common/sfx/%s.wav" % s, maxsec=1.0)
for k in range(1, 6):
    wav("common/sfx/sfx_bubble_note_%02d.wav" % k, maxsec=1.0)
    wav("g5/animals/sounds/sfx_bubble_note_%02d.wav" % k, maxsec=1.0)
wav("common/sfx/sfx_reward_jingle.wav", maxsec=10.2, minsec=9.5)
wav("common/voice/voice_g3_song.wav", maxsec=5.5, minsec=4.5)
for a in ("cat", "dog", "duck", "sheep"):
    wav("g5/animals/sounds/sfx_animal_%s.wav" % a, maxsec=1.2)

voice_expect = """voice_com_hello voice_com_bye voice_com_praise_01 voice_com_praise_02 voice_com_praise_03
voice_g1_ask_01 voice_g1_want_bubble voice_g1_want_yogurt voice_g1_want_cookie voice_g1_praise_01
voice_g1_give_mama voice_g1_give_baba voice_g1_give_nainai voice_g1_wait_01 voice_g1_no_01
voice_g2_ask_tap_apple voice_g2_ask_tap_banana voice_g2_ask_tap_car voice_g2_ask_tap_ball voice_g2_ask_tap_block
voice_g2_ask_putin_apple voice_g2_ask_putin_ball voice_g2_ask_give_car voice_g2_ask_give_block
voice_g2_ask_color_red_apple voice_g2_ask_color_green_apple voice_g2_ask_color_yellow_banana voice_g2_ask_color_blue_car
voice_g2_ask_seq_apple_banana voice_g2_ask_seq_car_ball voice_g2_ask_cat_eat voice_g2_ask_cat_toy voice_g2_retry_01
voice_g3_turn_mama voice_g3_turn_baba voice_g3_turn_nainai voice_g4_end_01 voice_g5_yes_01
voice_g1_demo_pick voice_g1_demo_say voice_g1_demo_wait voice_g1_demo_no
voice_g2_demo_tap voice_g2_demo_putin voice_g2_demo_color voice_g2_demo_seq voice_g2_demo_category
voice_g3_demo_turn voice_g3_demo_wait voice_g4_demo_click voice_g4_demo_full voice_g4_demo_choose
voice_g5_demo_animals voice_g5_demo_song
voice_mode_pick voice_mode_say voice_mode_wait voice_mode_no
voice_mode_tap voice_mode_putin voice_mode_color voice_mode_seq voice_mode_category
voice_mode_turn voice_mode_three voice_mode_full voice_mode_listen voice_mode_flow
voice_mode_animals voice_mode_song""".split()
for v in voice_expect:
    wav("common/voice/%s.wav" % v, maxsec=8.0)
for k in range(1, 7):
    wav("g5/songs/star_l%02d.wav" % k, maxsec=8.0)

# config JSON 可解析
for g in ("g1", "g2", "g3", "g4", "g5"):
    p = os.path.join(BASE, "config", "%s.json" % g)
    try:
        json.load(open(p, encoding="utf-8"))
        chk("config/%s.json" % g, True)
    except Exception as e:
        chk("config/%s.json" % g, False, str(e))

print("PASS: %d 项" % len(ok))
if fail:
    print("FAIL: %d 项" % len(fail))
    for f in fail:
        print("  ✗", f)
else:
    print("全部通过 ✓")
