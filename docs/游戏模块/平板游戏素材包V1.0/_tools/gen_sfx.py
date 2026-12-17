# -*- coding: utf-8 -*-
"""音效合成：common/sfx 全套 + 奖励曲10s + 等待轮短歌5s + g5动物叫声占位 + 音符泡泡x5
规格：wav 44.1kHz 16bit 单声道，峰值-3dB，单个音效<=1s，全套响度归一
"""
import os, wave
import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
SFX = os.path.join(HERE, "..", "assets", "common", "sfx")
G5A = os.path.join(HERE, "..", "assets", "g5", "animals")
rng = np.random.default_rng(42)

def env_decay(n, tau):
    return np.exp(-np.arange(n) / (SR * tau))

def attack_env(n, a_ms):
    e = np.ones(n)
    a = max(1, int(SR * a_ms / 1000))
    e[:a] = np.linspace(0, 1, a)
    return e

def bell(freq, dur, tau=0.25, h2=0.4, h3=0.15):
    n = int(SR * dur)
    t = np.arange(n) / SR
    s = (np.sin(2 * np.pi * freq * t) + h2 * np.sin(2 * np.pi * freq * 2 * t)
         + h3 * np.sin(2 * np.pi * freq * 3 * t)) * env_decay(n, tau)
    return s * attack_env(n, 4)

def sine(freq, dur):
    n = int(SR * dur)
    return np.sin(2 * np.pi * freq * np.arange(n) / SR)

def noise(dur):
    return rng.standard_normal(int(SR * dur))

def lowpass(x, alpha):
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc)
        y[i] = acc
    return y

def glide(f0, f1, dur, curve=1.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = f0 + (f1 - f0) * (t / dur) ** curve
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph)

def norm(x, peak=0.708):   # -3dB
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak

def rms_norm(x, target=0.16):
    r = np.sqrt(np.mean(x ** 2)) or 1.0
    return x * min(target / r, 4.0)

def save(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = norm(x)
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(os.path.basename(path), "%.2fs" % (len(x) / SR))

def silence(sec):
    return np.zeros(int(SR * sec))

def cat(*parts):
    return np.concatenate(parts)

# ---------- 通用音效 ----------
def sfx_click():
    n = int(SR * 0.09)
    x = sine(950, 0.09) * env_decay(n, 0.02) + lowpass(noise(0.09), 0.4) * env_decay(n, 0.008) * 0.4
    save(os.path.join(SFX, "sfx_click.wav"), x)

def sfx_correct():
    x = cat(bell(523.25, 0.22), bell(659.26, 0.22), bell(783.99, 0.42, tau=0.3))
    save(os.path.join(SFX, "sfx_correct.wav"), x)

def pop_core(dur=0.22, f0=700, f1=140):
    n = int(SR * dur)
    x = glide(f0, f1, dur, 0.6) * env_decay(n, 0.05)
    x[: int(SR * 0.012)] += noise(0.012) * 0.8
    return x

def sfx_bubble_pop():
    save(os.path.join(SFX, "sfx_bubble_pop.wav"), pop_core())

def sfx_bubble_notes():
    notes = [261.63, 329.63, 392.0, 523.25, 659.26]
    for k, f in enumerate(notes):
        x = cat(pop_core(0.16, 800, 200) * 0.7, bell(f, 0.38, tau=0.16))
        save(os.path.join(G5A, "sounds", "sfx_bubble_note_%02d.wav" % (k + 1)), x)
        save(os.path.join(SFX, "sfx_bubble_note_%02d.wav" % (k + 1)), x)

def sfx_ding():
    save(os.path.join(SFX, "sfx_ding.wav"), bell(1567.98, 0.55, tau=0.2))

def sfx_cut():
    n = int(SR * 0.22)
    x = sine(130, 0.22) * env_decay(n, 0.06) + lowpass(noise(0.22), 0.25) * env_decay(n, 0.015) * 0.8
    save(os.path.join(SFX, "sfx_cut.wav"), x)

def sfx_boil():
    x = silence(0.05)
    for t0, f0, dur in ((0.05, 380, 0.14), (0.28, 300, 0.16), (0.52, 340, 0.15), (0.72, 260, 0.16)):
        pad = silence(t0 - len(x) / SR) if t0 > len(x) / SR else silence(0)
        g = glide(f0, f0 * 0.55, dur) * env_decay(int(SR * dur), 0.05)
        x = cat(x, pad, g)
    x = cat(x, silence(max(0, 0.92 - len(x) / SR)))
    save(os.path.join(SFX, "sfx_boil.wav"), x)

def sfx_blow():
    dur = 0.65
    n = int(SR * dur)
    t = np.arange(n) / SR
    e = np.sin(np.pi * t / dur) ** 1.5
    x = lowpass(noise(dur), 0.18) * e
    save(os.path.join(SFX, "sfx_blow.wav"), x)

def sfx_chomp():
    a = lowpass(noise(0.05), 0.35) * env_decay(int(SR * 0.05), 0.01) * 0.9
    b = glide(320, 110, 0.22, 0.7) * env_decay(int(SR * 0.22), 0.07)
    save(os.path.join(SFX, "sfx_chomp.wav"), cat(a, b))

def sfx_purr():
    dur = 1.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    env = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 24 * t))
    x = lowpass(noise(dur), 0.06) * env
    x = lowpass(x, 0.25)
    save(os.path.join(SFX, "sfx_purr.wav"), x)

def sfx_heart():
    x = cat(glide(760, 1180, 0.14) * env_decay(int(SR * 0.14), 0.05),
            bell(1567.98, 0.3, tau=0.12) * 0.5)
    save(os.path.join(SFX, "sfx_heart.wav"), x)

def clap_one(dur=0.09):
    n = int(SR * dur)
    return lowpass(noise(dur), 0.55) * env_decay(n, 0.012)

def sfx_clap():
    x = cat(clap_one(), silence(0.16), clap_one(), silence(0.16), clap_one(dur=0.12))
    save(os.path.join(SFX, "sfx_clap.wav"), x)

def sfx_yawn():
    dur = 0.85
    x = glide(520, 190, dur, 1.6)
    n = int(SR * dur)
    t = np.arange(n) / SR
    vib = 0.1 * np.sin(2 * np.pi * 5.5 * t)
    x = x * (1 + vib) * attack_env(n, 120) * env_decay(n, 0.4)
    x += lowpass(noise(dur), 0.15) * env_decay(n, 0.25) * 0.35
    save(os.path.join(SFX, "sfx_yawn.wav"), x)

def sfx_firework():
    buf = silence(0.98)
    up = lowpass(noise(0.3), 0.2) * np.linspace(0.1, 1.0, int(SR * 0.3)) ** 2
    buf[: len(up)] += up
    rng2 = np.random.default_rng(7)
    for k in range(9):
        t0 = 0.35 + k * 0.05 + rng2.random() * 0.025
        f = 1500 + rng2.random() * 1800
        p = bell(f, 0.08, tau=0.03) * 0.5
        i0 = int(t0 * SR)
        buf[i0: i0 + len(p)] += p
    save(os.path.join(SFX, "sfx_firework.wav"), buf)

def sfx_reward_jingle():
    # 10秒奖励曲：C大调五声音阶钟琴短句，结尾有明确终止和弦
    C, D, E, G, A = 523.25, 587.33, 659.26, 783.99, 880.0
    hi = {c: f * 2 for c, f in dict(C=C, D=D, E=E, G=G, A=A).items()}
    melody = [(C, .5), (E, .5), (G, .5), (E, .5), (G, 1.0), (A, .5), (G, .5), (E, .5), (D, .5), (C, 1.0),
              (E, .5), (G, .5), (hi["C"], .5), (G, .5), (hi["C"], 1.0), (G, .5), (E, .5), (D, .5), (E, .5), (C, .75)]
    x = silence(0.01)
    for f, dur in melody:
        dur *= 0.7   # 压缩至总长<=10s（表4：Reward固定10秒）
        x = cat(x, bell(f, dur, tau=max(0.12, dur * 0.4)) , silence(0.01))
    # 终止和弦 C-E-G-C(高)
    chord = sum(bell(f, 1.2, tau=0.5) * w for f, w in ((C, 1.0), (E, 0.7), (G, 0.7), (hi["C"], 0.5)))
    x = cat(x, chord)
    x = cat(x, silence(max(0.0, 10.0 - len(x) / SR)))
    save(os.path.join(SFX, "sfx_reward_jingle.wav"), x)

def sfx_g3_song():
    # 等待轮短歌约5秒（可哼唱占位）：柔和"啦啦"正弦旋律+颤音
    notes = [(392, .5), (440, .5), (523.25, .5), (440, .5), (392, .75), (330, .25),
             (392, .5), (440, .5), (523.25, .75), (523.25, .25)]
    x = silence(0.02)
    for f, dur in notes:
        n = int(SR * dur)
        t = np.arange(n) / SR
        seg = np.sin(2 * np.pi * f * t) * (1 + 0.06 * np.sin(2 * np.pi * 5.5 * t))
        seg = seg * attack_env(n, 40) * env_decay(n, dur * 0.9)
        x = cat(x, seg, silence(0.03))
    x = cat(x, silence(max(0.0, 5.0 - len(x) / SR)))
    save(os.path.join(SFX, "sfx_g3_song.wav"), x)
    save(os.path.join(HERE, "..", "assets", "common", "voice", "voice_g3_song.wav"), x)

# ---------- g5 动物叫声占位（卡通合成，建议后续替换真人/素材库） ----------
def harm_glide(f0, f1, dur, curve=1.0, harmonics=((1, 1.0),)):
    """带泛音的滑音：泛音抬高到 500-2000Hz，小喇叭上也能听清。"""
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = f0 + (f1 - f0) * (t / dur) ** curve
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.zeros(n)
    for k, amp in harmonics:
        x = x + amp * np.sin(k * ph)
    return x

def animal_cat():
    # “喵”：高滑音本身能量在 500-2000Hz，补一点二次泛音更亮。
    dur = 0.75
    n = int(SR * dur)
    x = harm_glide(760, 440, dur, 1.2, ((1, 1.0), (2, 0.3)))
    x = x + 0.5 * harm_glide(1300, 900, dur, 1.2)
    e = attack_env(n, 80) * env_decay(n, 0.38)
    x = x * e + lowpass(noise(dur), 0.25) * e * 0.12
    save(os.path.join(G5A, "sounds", "sfx_animal_cat.wav"), x)

def animal_dog():
    # “汪汪”：两声短促吠叫，基频 320-560Hz 叠加 2/3 次泛音，
    # 避免原 110-220Hz 低频在小喇叭上几乎听不见。
    x = silence(0.02)
    for t0 in (0.0, 0.24):
        dur = 0.17
        n = int(SR * dur)
        b = harm_glide(560, 320, dur, 0.7, ((1, 1.0), (2, 0.55), (3, 0.25)))
        b = b * attack_env(n, 8) * env_decay(n, 0.07)
        b = b + lowpass(noise(dur), 0.35) * attack_env(n, 4) * env_decay(n, 0.035) * 0.5
        x = cat(x, silence(max(0.0, t0 - len(x) / SR)), b)
    save(os.path.join(G5A, "sounds", "sfx_animal_dog.wav"), x)

def animal_duck():
    # “嘎嘎嘎”：三声方波化下滑音，基频 286-440Hz，泛音更亮。
    x = silence(0.02)
    for t0 in (0.0, 0.18, 0.36):
        dur = 0.14
        n = int(SR * dur)
        t = np.arange(n) / SR
        f = 440 * (1 - 0.35 * t / dur)
        ph = 2 * np.pi * np.cumsum(f) / SR
        q = np.sign(np.sin(ph)) * 0.6 + 0.4 * np.sin(2 * ph)
        q = q * attack_env(n, 8) * env_decay(n, 0.06)
        q = q + lowpass(noise(dur), 0.45) * env_decay(n, 0.03) * 0.35
        x = cat(x, silence(max(0.0, t0 - len(x) / SR)), q)
    save(os.path.join(G5A, "sounds", "sfx_animal_duck.wav"), x)

def animal_sheep():
    # “咩”：基频抬到约 480Hz 并加 2/3 次泛音（原 430Hz 方波能量多压在 200-500Hz）。
    dur = 0.85
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 480 + 30 * np.sin(2 * np.pi * 2.5 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    trem = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 7.0 * t))
    x = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)) * trem
    x = lowpass(x, 0.45) * attack_env(n, 60) * env_decay(n, 0.42)
    save(os.path.join(G5A, "sounds", "sfx_animal_sheep.wav"), x)

if __name__ == "__main__":
    sfx_click(); sfx_correct(); sfx_bubble_pop(); sfx_bubble_notes(); sfx_ding()
    sfx_cut(); sfx_boil(); sfx_blow(); sfx_chomp(); sfx_purr(); sfx_heart()
    sfx_clap(); sfx_yawn(); sfx_firework()
    sfx_reward_jingle(); sfx_g3_song()
    animal_cat(); animal_dog(); animal_duck(); animal_sheep()
    print("sfx done")
