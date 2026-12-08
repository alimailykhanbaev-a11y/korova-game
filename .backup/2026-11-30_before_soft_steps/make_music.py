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
def modes(x, q, cnt, lo, hi, tau_lo, tau_hi, tilt):
    """Возбудить шумом много случайных коротких резонансов: материал без слышимой «ноты»."""
    n = len(x)
    t = np.arange(n) / SR
    ir = np.zeros(n)
    for k in range(cnt):
        f = lo * (hi / lo) ** ((k + q.uniform(0, 1)) / cnt)
        ir += np.sin(2 * np.pi * f * t + q.uniform(0, 6)) * np.exp(-t / q.uniform(tau_lo, tau_hi) * (f / lo) ** 0.25) * (lo / f) ** tilt * q.uniform(0.6, 1)
    y = np.fft.irfft(np.fft.rfft(x, 2 * n) * np.fft.rfft(ir, 2 * n), 2 * n)[:n]
    return y / (np.abs(y).max() + 1e-9)


def grains(q, n, t0, t1, cnt, lo, hi, peak):
    """Россыпь мелких столкновений (песчинки, камешки): громкость случайная, редкие — громкие."""
    y = np.zeros(n)
    for _ in range(cnt):
        at = t0 + (t1 - t0) * q.beta(1.6, 2.6)
        f = np.exp(q.uniform(np.log(lo), np.log(hi)))
        m = int(q.uniform(0.002, 0.007) * SR)
        tt = np.arange(m) / SR
        g = q.standard_normal(m) * np.exp(-tt * f / 4.5)
        g = g * np.sin(2 * np.pi * f * tt + q.uniform(0, 6)) * np.minimum(1, tt / 0.0002)
        add(y, at, g, min(1.0, 0.12 * q.pareto(1.6) + 0.05))
    y = band(y, lo * 0.8, hi, 0.12)                       # без шипения сверху
    return y * peak / (np.sqrt(np.mean(y * y)) + 1e-9)


def nb(q, n, lo, hi, soft=0.3):
    x = band(q.standard_normal(n), lo, hi, soft)
    return x / np.sqrt(np.mean(x * x))


def bump(n, at, a, d):
    t = np.arange(n) / SR - at
    return np.where(t < 0, 0, np.minimum(1, np.maximum(t, 0) / a) * np.exp(-np.maximum(0, t - a) / d))


def step_earth(seed):
    """Утоптанная земля: удар пятки, перекат с хрустом песка и крошки, лёгкий носок."""
    q = np.random.default_rng(seed)
    n = int(0.36 * SR)
    toe = q.uniform(0.075, 0.105)
    hit = nb(q, n, 60, 2500) * (bump(n, 0.004, 0.002, 0.007) + q.uniform(0.3, 0.5) * bump(n, toe, 0.004, 0.010))
    y = modes(hit, q, 26, 75, 900, 0.010, 0.022, 0.55) * 0.75                                  # вес: без ноты
    y += nb(q, n, 350, 3200) * (bump(n, 0.004, 0.003, 0.016) * 0.17 + bump(n, toe, 0.010, 0.022) * 0.08)   # почва
    roll = bump(n, 0.012, 0.035, 0.035) * (0.6 + 0.4 * np.abs(nb(q, n, 2, 70)))
    y += nb(q, n, 900, 6500) * roll * 0.045                                                     # трение подошвы
    y += grains(q, n, 0.004, toe + 0.07, 170, 600, 4200, 0.60 * np.sqrt(np.mean(y * y)))
    return y * np.minimum(1, (n - np.arange(n)) / (0.06 * SR))


def step_stone(seed):
    """Камень: твёрдый стук подошвы, короткое шарканье, несколько песчинок."""
    q = np.random.default_rng(seed)
    n = int(0.34 * SR)
    toe = q.uniform(0.065, 0.09)
    hit = nb(q, n, 100, 9000) * (bump(n, 0.003, 0.0006, 0.0028) + q.uniform(0.3, 0.5) * bump(n, toe, 0.001, 0.004))
    y = modes(hit, q, 40, 190, 4200, 0.004, 0.010, 0.5) * 0.85
    y += modes(hit, q, 10, 80, 220, 0.010, 0.018, 0.3) * 0.25                                   # вес
    y += nb(q, n, 1200, 7500) * bump(n, toe - 0.02, 0.02, 0.022) * (0.6 + 0.4 * np.abs(nb(q, n, 2, 90))) * 0.03
    y += grains(q, n, 0.004, toe + 0.06, 45, 1500, 5500, 0.22 * np.sqrt(np.mean(y * y)))
    ir = nb(q, n, 300, 4000) * np.exp(-np.arange(n) / SR / 0.035) * 0.004                       # воздух вокруг
    y += np.fft.irfft(np.fft.rfft(y, 2 * n) * np.fft.rfft(ir, 2 * n), 2 * n)[:n]
    return y * np.minimum(1, (n - np.arange(n)) / (0.06 * SR))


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
        # все варианты — одной громкости, чтобы ни один шаг не выскакивал
        for nm, fn, sd in [("step_grass", step_earth, 500), ("step_stone", step_stone, 600)]:
            for i in range(8):
                y = fn(sd + i)
                y = y / np.sort(np.abs(y))[-max(1, len(y) // 400)]
                save(f"{nm}{i + 1}", np.tanh(y * 1.1))
    if "day" in what:
        save("music_day", song([(None, CA[:4], ""), (A, CA, ""), (A2, CA, ""), (B_, CB, ""), (None, CA, "bells"),
                                (C_, CC, "soft"), (B_, CB, ""), (A2, CA, ""), (None, CA[:4], "bells")], 106, 0.06, "day"), 4)
    if "night" in what:
        save("music_night", song([(None, CN1[:4], ""), (N1, CN1, "soft"), (N2, CN2, "soft"), (None, CN1, ""),
                                  (N1, CN1, "soft"), (None, CN2[:4], "")], 76, 0.0, "night"), 4)
    print("готово")
