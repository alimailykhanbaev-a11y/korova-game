# Музыка (флейта, щипковые струны). Шаги по земле и камню — записи Kenney (CC0), не генерируются.
# Запуск: ~/.vmontage/venv/bin/python tools/make_music.py [day|night|calm]   (без слов — day и night)
import sys
import numpy as np
from make_sounds import SR, save, band, noise, env, reverb, note_hz

r = np.random.default_rng(21)


def add(y, at, s, g=1.0):
    i = int(round(at * SR))
    s = s[:max(0, len(y) - i)]
    y[i:i + len(s)] += s * g


# ---------------- инструменты ----------------
def flute(m, sec, vel=1.0, prev=None):
    """Флейта: мягкая атака с придыханием, вибрато нарастает, от соседней ноты чуть подъезжает."""
    rel = 0.09
    n = int((sec + rel) * SR)
    t = np.arange(n) / SR
    cents = -22 * np.exp(-t / 0.03)
    if prev is not None:
        cents = (prev - m) * 100 * np.exp(-t / 0.014)
    vib = np.clip((t - 0.22) / 0.35, 0, 1)
    cents = cents + 13 * vib * np.sin(2 * np.pi * 5.1 * t + r.uniform(0, 6))
    ph = 2 * np.pi * np.cumsum(note_hz(m) * 2 ** (cents / 1200)) / SR
    a = np.minimum(1, t / (0.03 if prev is not None else 0.05)) ** 1.3
    a *= np.minimum(1, np.maximum(0, (sec + rel - t) / rel)) ** 1.5
    a *= 0.82 + 0.18 * np.exp(-t / 0.25) + 0.05 * vib * np.sin(2 * np.pi * 5.1 * t)
    tone = (np.sin(ph) + 0.30 * vel * np.sin(2 * ph + 0.4) + 0.12 * vel * np.sin(3 * ph + 1.1)
            + 0.04 * np.sin(4 * ph))
    br = band(noise(n), note_hz(m) * 0.9, note_hz(m) * 4.0, 0.2)
    br /= np.abs(br).max() + 1e-9
    return (tone * 0.5 + br * (0.035 + 0.12 * np.exp(-t / 0.03))) * a * vel


def string(m, sec=1.2, soft=0.5):
    """Щипок струны (Карплюс — Стронг): тёплый, как укулеле или пиццикато."""
    N = SR / note_hz(m)
    P = int(N)
    x = band(r.standard_normal(P), 0, 900 + 5000 * (1 - soft), 0.3)
    x /= np.abs(x).max()
    n = int(sec * SR)
    rows = [x]
    k = 0.998 ** (1 + soft)
    while len(rows) * P < n:                              # период за периодом — быстро
        p = rows[-1]
        rows.append(k * (0.5 * p + 0.25 * np.roll(p, 1) + 0.25 * np.roll(p, -1)))
    y = np.concatenate(rows)
    # точная высота: период целый, поэтому чуть растягиваем
    pos = np.arange(int(n * 0.98)) * (P / N)
    y = np.interp(pos, np.arange(len(y)), y)
    t = np.arange(len(y)) / SR
    return y * np.exp(-t / (0.16 + 0.2 * (1 - soft))) * np.minimum(1, t / 0.002) * np.minimum(1, (len(y) - np.arange(len(y))) / 900)


def bell(m, sec=1.4):
    t = np.arange(int(sec * SR)) / SR
    f = note_hz(m)
    return (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 3.0 * t) * np.exp(-t / 0.08)) * np.exp(-t / 0.3) * np.minimum(1, t / 0.003)


CH = {"D": [50, 62, 66, 69], "G": [43, 59, 62, 67], "A": [45, 61, 64, 69], "Bm": [47, 59, 62, 66],
      "Em": [40, 59, 64, 67], "C": [48, 60, 64, 67], "Am": [45, 60, 64, 69]}

R = None
A = [[(74, 1), (78, .5), (81, .5), (83, .5), (81, .5), (78, 1)],
     [(79, .75), (81, .25), (83, 1), (79, 1), (R, 1)],
     [(78, 1), (74, .5), (78, .5), (81, 1), (78, .5), (76, .5)],
     [(76, 1.5), (73, .5), (76, 1), (R, 1)],
     [(74, 1), (78, .5), (81, .5), (83, .5), (81, .5), (86, 1)],
     [(83, .5), (81, .5), (79, .5), (83, .5), (81, 1), (79, 1)],
     [(78, .5), (76, .5), (73, .5), (76, .5), (79, .5), (78, .5), (76, 1)],
     [(74, 2), (R, 2)]]
A2 = A[:1] + [[(79, .5), (81, .5), (83, .5), (81, .5), (79, 1), (R, 1)]] + A[2:6] + [
     [(81, .5), (79, .5), (78, .5), (76, .5), (73, .5), (76, .5), (78, .25), (79, .25), (76, .5)],
     [(74, 1), (81, .5), (78, .5), (74, 1), (R, 1)]]
B_ = [[(83, 1.5), (81, .5), (78, 1), (74, 1)],
      [(79, 1), (78, .5), (76, .5), (74, 1), (R, 1)],
      [(78, .5), (R, .5), (78, .5), (R, .5), (81, 1), (78, 1)],
      [(76, 2), (R, .5), (76, .5), (78, .5), (79, .5)],
      [(83, 1.5), (81, .5), (78, 1), (81, 1)],
      [(83, .5), (86, .5), (83, .5), (81, .5), (79, 1), (R, 1)],
      [(81, .5), (79, .5), (78, .5), (76, .5), (73, 1), (76, 1)],
      [(74, 1), (78, .5), (76, .5), (74, 1), (R, 1)]]
C_ = [[(71, 2), (74, 1), (79, 1)], [(78, 3), (R, 1)], [(76, 1.5), (74, .5), (71, 1), (76, 1)], [(73, 3), (R, 1)],
      [(71, 1), (74, 1), (79, 1), (83, 1)], [(81, 2), (78, 1), (R, 1)],
      [(76, 1), (78, .5), (79, .5), (76, 1), (73, 1)], [(74, 3), (R, 1)]]
CA = "D G D A D G A D".split()
CB = "Bm G D A Bm G A D".split()
CC = "G D Em A G D A D".split()
# ночь: неспешно, в ми миноре, низкая флейта
N1 = [[(64, 2), (67, 1), (71, 1)], [(72, 1.5), (71, .5), (67, 2)], [(69, 1), (67, 1), (62, 2)], [(66, 3), (R, 1)],
      [(64, 2), (67, 1), (71, 1)], [(76, 2), (74, 1), (72, 1)], [(71, 1.5), (69, .5), (66, 2)], [(64, 3), (R, 1)]]
N2 = [[(72, 2), (76, 2)], [(74, 3), (R, 1)], [(71, 1), (69, 1), (67, 2)], [(69, 3), (R, 1)],
      [(72, 1), (71, 1), (69, 1), (67, 1)], [(71, 2), (67, 2)], [(66, 2), (69, 2)], [(64, 3), (R, 1)]]
CN1 = "Em C G D Em C D Em".split()
CN2 = "C G Em Am C G D Em".split()


def song(parts, bpm, swing, style):
    beat = 60 / bpm
    bars = sum(len(c) for _, c, _ in parts)
    L = int(bars * 4 * beat * SR)
    ln = [np.zeros(L + 4 * SR) for _ in range(4)]         # флейта, струны, бас, колокольчики

    def when(b):                                          # лёгкий свинг: вторая восьмушка чуть позже
        fr = b % 1
        return (int(b) + (fr + swing * np.sin(np.pi * fr))) * beat

    bar0 = 0
    for mel, chords, kind in parts:
        for i, name in enumerate(chords):
            c = CH[name]
            b0 = bar0 + i * 4
            if style == "day":
                add(ln[2], when(b0), string(c[0], 1.4, 0.75), 0.9)
                add(ln[2], when(b0 + 2), string(c[0] + 7 if name != "A" else c[0] - 5, 1.2, 0.75), 0.7)
                for b in (1, 1.5, 2.5, 3) if kind != "soft" else (1, 3):
                    for k, m in enumerate(c[1:]):         # короткий перебор-бряк
                        add(ln[1], when(b0 + b) + k * 0.011 + r.uniform(0, 0.004), string(m, 0.9, 0.5), r.uniform(0.2, 0.28))
                if kind == "bells":                       # проигрыш без флейты
                    for b, k in [(0, 1), (.5, 2), (1, 3), (2, 2), (2.5, 3), (3, 1)]:
                        if r.random() < 0.85:
                            add(ln[3], when(b0 + b), bell(c[k] + 12), r.uniform(0.16, 0.24))
            else:
                add(ln[2], when(b0), string(c[0], 2.0, 0.8), 0.8)
                for b, k in [(0, 1), (1, 2), (2, 3), (3, 2)]:
                    add(ln[1], when(b0 + b) + r.uniform(0, 0.012), string(c[k], 1.8, 0.65), r.uniform(0.24, 0.32))
            if mel is None:
                continue
            assert abs(sum(d for _, d in mel[i]) - 4) < 1e-6, (i, mel[i])
            b, prev = b0, None
            for m, d in mel[i]:
                if m is not None:
                    t0, t1 = when(b), when(b + d)
                    hold = (t1 - t0) * (0.97 if d != 1 or style == "night" else 0.8)
                    v = (0.72 if kind == "soft" else 0.85) + (0.1 if b % 2 == 0 else 0) + r.uniform(-0.04, 0.04)
                    add(ln[0], t0 + r.uniform(0, 0.008), flute(m, hold, v, prev), 0.34)
                    prev = m if d <= 0.5 else None
                else:
                    prev = None
                b += d
        bar0 += len(chords) * 4

    def fold(x):                                          # хвост — в начало петли
        y = x[:L].copy()
        y[:len(x) - L] += x[L:]
        return y
    ln = [fold(x) for x in ln]
    wet = reverb(band(ln[0] * 1.0 + ln[1] * 0.7 + ln[2] * 0.25 + ln[3], 120, 5200), 1.8 if style == "day" else 2.8, 1.0, circular=True)
    pans = [0.5, 0.36, 0.5, 0.66]
    dry = np.zeros((L, 2))
    for x, p in zip(ln, pans):
        dry[:, 0] += x * np.cos(p * np.pi / 2) * 1.41
        dry[:, 1] += x * np.sin(p * np.pi / 2) * 1.41
    y = dry + wet * (0.16 if style == "day" else 0.26)
    return np.stack([band(y[:, k], 45, 8000) for k in range(2)], 1)


def calm(total=205.0, bpm=64):
    """Спокойный трек без петли: тёплый пэд, редкие флейта и колокольчики, длинный реверб."""
    rc = np.random.default_rng(5)
    L = int((total + 6) * SR)
    pad_l = np.zeros(L)
    lead = np.zeros(L)
    prog = [[50, 57, 61, 66], [47, 54, 62, 66], [43, 50, 59, 66], [45, 52, 57, 64], [40, 52, 59, 66], [42, 52, 57, 64],
            [43, 50, 57, 62], [50, 57, 62, 69]]
    penta = [62, 64, 66, 69, 71, 74, 78]                  # D, E, F#, A, B (пентатоника, без ярких ходов)
    t0, k = 0.0, int(rc.integers(0, 3))
    while t0 < total:
        dur = rc.uniform(9.0, 13.0)
        ch = prog[k % len(prog)]
        k += int(rc.choice([1, 1, 2, 3]))
        n = int((dur + 6) * SR)
        t = np.arange(n) / SR
        a = np.minimum(1, t / 4.0) ** 2 * np.minimum(1, np.maximum(0, (dur + 6 - t) / 5.0)) ** 2
        x = np.zeros(n)
        for m in ch:
            for det in (-5, 0, 6):                         # три слегка расстроенных голоса
                f = note_hz(m) * 2 ** (det / 1200)
                ph = r.uniform(0, 6)
                x += (np.sin(2 * np.pi * f * t + ph) + 0.25 * np.sin(4 * np.pi * f * t + ph)
                      + 0.08 * np.sin(6 * np.pi * f * t)) * (1.3 if m < 48 else 0.8)
        x *= a * (0.85 + 0.15 * np.sin(2 * np.pi * rc.uniform(0.05, 0.12) * t + rc.uniform(0, 6)))
        add(pad_l, t0, x, 0.05)
        t0 += dur
    # редкие ноты флейты и колокольчики: большие паузы
    t = rc.uniform(12, 20)
    prev = int(rc.integers(0, len(penta)))
    while t < total - 8:
        for _ in range(int(rc.choice([1, 1, 2, 3]))):
            prev = int(np.clip(prev + rc.choice([-2, -1, 1, 2]), 0, len(penta) - 1))
            m = penta[prev]
            d = rc.uniform(2.2, 4.0)
            if rc.random() < 0.7:
                add(lead, t, flute(m - 12 if m > 72 else m, d, rc.uniform(0.5, 0.7)), 0.30)
            else:
                add(lead, t, bell(m + 12, 3.0), 0.12)
            t += d + rc.uniform(0.3, 1.5)
        t += rc.uniform(9, 22)
    dry = pad_l + lead * 0.8
    wet = reverb(band(pad_l * 0.5 + lead, 120, 5000), 4.0, 1.0)
    fade = np.minimum(1, np.arange(L) / (SR * 5.0)) * np.minimum(1, np.maximum(0, (L - np.arange(L)) / (SR * 6.0)))
    y = np.zeros((L, 2))
    for c in range(2):
        y[:, c] = (dry * (0.9 + 0.2 * c) + wet[:L, c] * 0.55) * fade
    return np.stack([band(y[:, c], 40, 6500) for c in range(2)], 1)


# ---------------- заставка: тема «как рассказ» (три куска под сцены) ----------------
# (мелодия, аккорды по тактам, темп, свинг-громкость флейты, длина хвоста)
def intro_piece(name):
    sc = {
        # вечер: тёплая, спокойная (3 такта ≈ 9 с)
        "evening": ([[(74, 1.5), (78, .5), (81, 1), (78, 1)], [(79, 1.5), (78, .5), (76, 1), (74, 1)], [(73, 1), (76, 1), (74, 2)]],
                    "D G A".split(), 80, 0.8, "flute"),
        # ночь: та же тема медленно, колокольчики, затихает (колыбельная)
        "night": ([[(74, 1.5), (73, .5), (71, 1), (69, 1)], [(69, 2), (66, 2)]],
                  "Bm G".split(), 54, 0.5, "bells"),
        # утро: светлая, живее, выше; кончается на повисшей ноте
        "morning": ([[(78, .5), (81, .5), (83, 1), (81, 1), (78, 1)], [(79, .5), (83, .5), (86, 1), (83, 1), (79, 1)],
                     [(81, .5), (83, .5), (81, 1), (78, 1), (74, 1)], [(76, .5), (79, .5), (83, 1), (81, 2)],
                     [(78, .5), (81, .5), (86, 1), (83, 1), (81, 1)], [(86, 4)]],
                    "D G D A D G".split(), 104, 0.9, "flute"),
    }[name]
    mel, chords, bpm, vel, lead = sc
    beat = 60 / bpm
    L = int((len(chords) * 4 * beat + 5) * SR)
    ln = [np.zeros(L + 3 * SR) for _ in range(4)]
    rr = np.random.default_rng(9)
    for i, ch in enumerate(chords):
        c = CH[ch]
        b0 = i * 4
        if name == "night":
            add(ln[2], b0 * beat, string(c[0], 2.5, 0.8), 0.5)
            for b, k in [(0, 1), (1, 2), (2, 3), (3, 2)]:
                add(ln[3], (b0 + b) * beat + 0.3, bell(c[k] + 12, 2.0), 0.12)
        else:
            add(ln[2], b0 * beat, string(c[0], 1.6, 0.75), 0.8)
            add(ln[2], (b0 + 2) * beat, string(c[0] + 7, 1.2, 0.75), 0.55)
            for b in (1, 1.5, 2.5, 3) if name == "morning" else (1, 2, 3):
                for k, m in enumerate(c[1:]):
                    add(ln[1], (b0 + b) * beat + k * 0.012 + rr.uniform(0, 0.004), string(m, 1.0, 0.5), rr.uniform(0.18, 0.26))
        b, prev = b0, None
        for m, d in mel[i]:
            if m is not None:
                if lead == "bells":
                    add(ln[3], b * beat, bell(m + 12, 2.5), 0.28)
                    add(ln[0], b * beat, flute(m, d * beat * 0.95, 0.6, prev), 0.18)
                else:
                    add(ln[0], b * beat + rr.uniform(0, 0.008), flute(m, d * beat * (0.97 if d != 1 else 0.82), vel * rr.uniform(0.9, 1.0), prev), 0.34)
                prev = m if d <= 0.5 else None
            b += d
    wet = reverb(band(ln[0] + ln[1] * 0.7 + ln[2] * 0.25 + ln[3], 120, 5200), 2.6, 1.0, circular=True)
    pans = [0.5, 0.36, 0.5, 0.66]
    dry = np.zeros((L, 2))
    for x, p in zip(ln, pans):
        dry[:, 0] += x[:L] * np.cos(p * np.pi / 2) * 1.41
        dry[:, 1] += x[:L] * np.sin(p * np.pi / 2) * 1.41
    y = dry + wet[:L] * 0.25
    return np.stack([band(y[:, k], 45, 8000) for k in range(2)], 1)


if __name__ == "__main__":
    what = sys.argv[1:] or ["day", "night"]
    if "intro" in what:
        for nm, i in [("evening", 1), ("night", 2), ("morning", 3)]:
            save(f"music_intro{i}", intro_piece(nm), 4)
    if "day" in what:
        save("music_day", song([(None, CA[:4], ""), (A, CA, ""), (A2, CA, ""), (B_, CB, ""), (None, CA, "bells"),
                                (C_, CC, "soft"), (B_, CB, ""), (A2, CA, ""), (None, CA[:4], "bells")], 106, 0.06, "day"), 4)
    if "night" in what:
        save("music_night", song([(None, CN1[:4], ""), (N1, CN1, "soft"), (N2, CN2, "soft"), (None, CN1, ""),
                                  (N1, CN1, "soft"), (None, CN2[:4], "")], 76, 0.0, "night"), 4)
    if "calm" in what:
        save("music_calm", calm(), 4)
    print("готово")
