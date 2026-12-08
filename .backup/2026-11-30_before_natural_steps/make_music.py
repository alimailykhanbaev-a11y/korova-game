# Музыка (флейта, щипковые струны) и шаги по земле и камню.
# Запуск: ~/.vmontage/venv/bin/python tools/make_music.py [steps|day|night]   (без слов — всё)
import sys
import numpy as np
from make_sounds import SR, save, band, noise, env, reverb, note_hz

r = np.random.default_rng(21)


def add(y, at, s, g=1.0):
    i = int(round(at * SR))
    s = s[:max(0, len(y) - i)]
    y[i:i + len(s)] += s * g


# ---------------- шаги ----------------
def step_earth(seed):
    """Мягкая земля: глухой упругий «туп» — пятка, потом носок. Без шуршания."""
    q = np.random.default_rng(seed)
    n = int(0.26 * SR)
    y = np.zeros(n)
    for at, g, f0 in [(0.0, 1.0, q.uniform(250, 280)), (q.uniform(0.055, 0.07), 0.5, q.uniform(300, 340))]:
        m = n - int(at * SR)
        t = np.arange(m) / SR
        f = f0 * (0.5 + 0.5 * np.exp(-t / 0.022))        # тон быстро падает — мягкий упругий шлепок
        body = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(m, 0.004, 0.026) * 0.8
        soil = band(noise(m), 180, 900, 0.2) * env(m, 0.005, 0.03) * 3.2
        add(y, at, body + soil, g)
    return band(y, 70, 1600, 0.2)


def step_stone(seed):
    """Камень: сухой звонкий «цок» подошвы, короткий отзвук и чуть крошки."""
    q = np.random.default_rng(seed)
    n = int(0.3 * SR)
    y = np.zeros(n)
    for at, g in [(0.0, 1.0), (q.uniform(0.05, 0.065), 0.45)]:
        m = int(0.12 * SR)
        t = np.arange(m) / SR
        s = np.zeros(m)
        for f, d, a in [(q.uniform(430, 500), 0.016, 1.0), (q.uniform(1150, 1300), 0.010, 0.7),
                        (q.uniform(2300, 2700), 0.006, 0.35)]:
            s += np.sin(2 * np.pi * f * t) * np.exp(-t / d) * a
        s += band(noise(m), 1200, 6000) * np.exp(-t / 0.005) * 0.6
        add(y, at, s * np.minimum(1, t / 0.0006), g)
    for _ in range(7):                                    # крошка
        m = int(0.005 * SR)
        add(y, q.uniform(0.05, 0.14), band(noise(m), 2500, 7000) * np.hanning(m), q.uniform(0.04, 0.12))
    dry = y.copy()
    for d, g in [(0.019, 0.22), (0.037, 0.13), (0.061, 0.07)]:   # отзвук от скал
        add(y, d, band(dry, 200, 2500), g)
    y *= np.minimum(1, (n - np.arange(n)) / (0.03 * SR))
    return y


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


if __name__ == "__main__":
    what = sys.argv[1:] or ["steps", "day", "night"]
    if "steps" in what:
        for i in range(4):
            save(f"step_grass{i + 1}", step_earth(500 + i))
            save(f"step_stone{i + 1}", step_stone(600 + i))
    if "day" in what:
        save("music_day", song([(None, CA[:4], ""), (A, CA, ""), (A2, CA, ""), (B_, CB, ""), (None, CA, "bells"),
                                (C_, CC, "soft"), (B_, CB, ""), (A2, CA, ""), (None, CA[:4], "bells")], 106, 0.06, "day"), 4)
    if "night" in what:
        save("music_night", song([(None, CN1[:4], ""), (N1, CN1, "soft"), (N2, CN2, "soft"), (None, CN1, ""),
                                  (N1, CN1, "soft"), (None, CN2[:4], "")], 76, 0.0, "night"), 4)
    print("готово")
