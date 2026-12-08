# Генератор звуков игры (копыта, шаги, природа, музыка).
# Запуск: ~/.vmontage/venv/bin/python tools/make_sounds.py  (нужны numpy и ~/.vmontage/ffmpeg)
import os, subprocess, numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
FF = os.path.expanduser("~/.vmontage/ffmpeg")
rng = np.random.default_rng(7)


def save(name, y, q=5):
    y = np.asarray(y, dtype=np.float64)
    if y.ndim == 1:
        y = y[:, None]
    y = y / max(1e-9, np.abs(y).max()) * 0.9
    raw = (y * 32000).astype("<i2").tobytes()
    p = subprocess.run([FF, "-hide_banner", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR),
                        "-ac", str(y.shape[1]), "-i", "-", "-c:a", "libvorbis", "-q:a", str(q),
                        os.path.join(OUT, name + ".ogg")], input=raw)
    assert p.returncode == 0, name


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def band(x, lo, hi, soft=0.15):
    """Полосовой фильтр через FFT (циклический — для петель это и нужно)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.ones_like(f)
    if lo > 0:
        m *= 1 / (1 + np.exp(-(np.log(f + 1) - np.log(lo)) / soft))
    if hi < SR / 2:
        m *= 1 / (1 + np.exp((np.log(f + 1) - np.log(hi)) / soft))
    return np.fft.irfft(X * m, len(x))


def noise(n):
    return rng.standard_normal(n)


def env(n, a, d):
    """Атака a и затухание d (секунды)."""
    t = np.arange(n) / SR
    return np.minimum(1, t / max(a, 1e-4)) * np.exp(-np.maximum(0, t - a) / d)


def reverb(x, sec=2.5, wet=0.35, circular=False, stereo=True):
    n = int(sec * SR)
    outs = []
    for ch in range(2 if stereo else 1):
        ir = noise(n) * np.exp(-np.arange(n) / SR * 6.9 / sec)
        ir = band(ir, 200, 6000) * 0.02
        if circular:
            L = len(x)
            X = np.fft.rfft(x)
            I = np.fft.rfft(np.pad(ir, (0, max(0, L - n)))[:L])
            w = np.fft.irfft(X * I, L)
        else:
            L = len(x) + n
            w = np.fft.irfft(np.fft.rfft(x, L) * np.fft.rfft(ir, L), L)
            x2 = np.pad(x, (0, n))
            outs.append(x2 * (1 - wet) + w / np.abs(w).max() * np.abs(x).max() * wet)
            continue
        outs.append(x * (1 - wet) + w / np.abs(w).max() * np.abs(x).max() * wet)
    return np.stack(outs, 1) if stereo else outs[0]


# ---------------- копыта ----------------
def hoof(seed):
    r = np.random.default_rng(seed)
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for hit, gain in [(0.0, 1.0), (r.uniform(0.018, 0.03), r.uniform(0.35, 0.55))]:
        k = int(hit * SR)
        tt = t[: n - k]
        s = np.zeros(n - k)
        # твёрдое копыто: короткий «ток» с резонансами
        for f, d, g in [(r.uniform(850, 1050), 0.022, 1.0), (r.uniform(1700, 2000), 0.014, 0.6),
                        (r.uniform(2700, 3200), 0.009, 0.35)]:
            s += np.sin(2 * np.pi * f * tt + r.uniform(0, 6)) * np.exp(-tt / d) * g
        s += np.sin(2 * np.pi * r.uniform(95, 130) * tt) * np.exp(-tt / 0.045) * 1.1   # удар о землю
        nz = band(noise(n - k), 2000, 9000) * np.exp(-tt / 0.006) * 0.5                   # щелчок
        y[k:] += (s + nz) * gain
    # немного земли/камешков после
    y += band(noise(n), 1500, 6000) * env(n, 0.01, 0.04) * 0.08
    return y


# ---------------- шаги героя ----------------
def step_grass(seed):
    r = np.random.default_rng(seed)
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    rust = band(noise(n), 900, 6000) * env(n, 0.015, 0.06)
    for _ in range(14):  # травинки шуршат
        k = int(r.uniform(0, 0.1) * SR)
        m = int(0.004 * SR)
        rust[k:k + m] += band(noise(m), 2000, 7000)[:len(rust[k:k + m])] * r.uniform(0.3, 0.8)
    thump = np.sin(2 * np.pi * r.uniform(70, 95) * t) * env(n, 0.004, 0.05) * 1.4
    return rust * 0.6 + thump


def step_snow(seed):
    r = np.random.default_rng(seed)
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    # хруст: много мелких сломов снежинок
    for _ in range(90):
        k = int(abs(r.normal(0.06, 0.04)) * SR)
        m = int(r.uniform(0.001, 0.004) * SR)
        if k + m < n:
            y[k:k + m] += noise(m) * r.uniform(0.2, 1.0) * np.hanning(m)
    y = band(y, 900, 7000) * env(n, 0.02, 0.09) * 1.5
    y += band(noise(n), 300, 1500) * env(n, 0.02, 0.06) * 0.25
    y += np.sin(2 * np.pi * r.uniform(60, 80) * t) * env(n, 0.006, 0.06) * 0.8
    return y


# ---------------- природа ----------------
def periodic_lfo(L, cycles_list, r):
    """Плавная случайная кривая, которая идеально закольцована."""
    t = np.arange(L) / L
    v = np.zeros(L)
    for c in cycles_list:
        v += np.sin(2 * np.pi * c * t + r.uniform(0, 6)) / c ** 0.5
    return (v - v.min()) / (v.max() - v.min())


def wind_loop(sec=48):
    L = int(sec * SR)
    r = np.random.default_rng(3)
    out = []
    for ch in range(2):
        gust = periodic_lfo(L, [1, 2, 3, 5, 7, 11], r)
        low = band(noise(L), 60, 420) * (0.35 + 0.65 * gust)
        whistle = band(noise(L), 500, 1300, 0.08) * (gust ** 2.2) * 0.45
        out.append(low + whistle)
    return np.stack(out, 1)


def crickets_loop(sec=24):
    L = int(sec * SR)
    y = np.zeros((L, 2))
    r = np.random.default_rng(11)
    for c in range(5):
        f = r.uniform(3900, 5200)
        rate = r.uniform(0.45, 0.9)          # раз в сколько секунд стрекочет
        pulses = r.integers(3, 6)
        gain = r.uniform(0.25, 1.0)
        pan = r.uniform(0.15, 0.85)
        tpos = r.uniform(0, rate)
        m = int(0.014 * SR)
        tt = np.arange(m) / SR
        p = np.sin(2 * np.pi * f * tt) * np.hanning(m)
        while tpos < sec:
            if r.random() < 0.85:
                for k in range(pulses):
                    i = int((tpos + k * 0.04) * SR) % L
                    idx = (np.arange(m) + i) % L
                    y[idx, 0] += p * gain * (1 - pan)
                    y[idx, 1] += p * gain * pan
            tpos += rate * r.uniform(0.9, 1.1)
    return y


def bird(seed):
    r = np.random.default_rng(seed)
    parts = []
    kind = seed % 3
    for _ in range(r.integers(3, 8)):
        d = r.uniform(0.05, 0.14) if kind != 2 else r.uniform(0.12, 0.25)
        n = int(d * SR)
        t = np.arange(n) / SR
        f0 = r.uniform(2600, 4200)
        f1 = f0 * r.uniform(0.6, 1.5)
        f = np.linspace(f0, f1, n) + np.sin(2 * np.pi * r.uniform(20, 60) * t) * r.uniform(0, 300)
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.sin(ph) * np.sin(np.pi * np.arange(n) / n) ** 1.5
        parts.append(s)
        parts.append(np.zeros(int(r.uniform(0.03, 0.12) * SR)))
    return np.concatenate(parts)


def owl():
    out = []
    for d, f in [(0.35, 390), (0.15, 0), (0.22, 400), (0.12, 0), (0.7, 385)]:
        n = int(d * SR)
        t = np.arange(n) / SR
        if f == 0:
            out.append(np.zeros(n))
            continue
        ff = f * (1 + 0.01 * np.sin(2 * np.pi * 5 * t)) * np.linspace(1.03, 0.97, n)
        ph = 2 * np.pi * np.cumsum(ff) / SR
        a = np.sin(np.pi * np.arange(n) / n) ** 0.8
        out.append((np.sin(ph) + 0.12 * np.sin(2 * ph) + band(noise(n), 300, 900) * 0.05) * a)
    return reverb(np.concatenate(out), 2.0, 0.45)


# ---------------- музыка ----------------
def note_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def pad(freq, n, bright=0.3):
    t = np.arange(n) / SR
    y = np.zeros(n)
    for det in (-0.25, 0.0, 0.3):
        f = freq * 2 ** (det / 12 / 4)
        for h, g in [(1, 1.0), (2, bright), (3, bright * 0.4)]:
            y += np.sin(2 * np.pi * f * h * t + rng.uniform(0, 6)) * g
    a = int(min(1.5, n / SR / 3) * SR)
    e = np.ones(n)
    e[:a] = np.linspace(0, 1, a) ** 2
    e[-a:] = np.linspace(1, 0, a) ** 2
    return y * e


def pluck(freq, sec=2.5):
    n = int(sec * SR)
    t = np.arange(n) / SR
    y = (np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(4 * np.pi * freq * t) * np.exp(-t * 3)
         + 0.1 * np.sin(6 * np.pi * freq * t) * np.exp(-t * 6))
    return y * env(n, 0.006, 0.7)


def music(chords, scale, bpm, bars, seed, mel_density, mel_oct, pad_gain, bright):
    r = np.random.default_rng(seed)
    beat = 60 / bpm
    bar = beat * 4
    L = int(bar * bars * SR)
    y = np.zeros(L + 6 * SR)
    for b in range(bars):
        ch = chords[b % len(chords)]
        k = int(b * bar * SR)
        n = int(bar * SR * 1.25)
        for m in ch:
            y[k:k + n] += pad(note_hz(m), n, bright) * pad_gain
        y[k:k + n] += pad(note_hz(ch[0] - 12), n, 0.1) * pad_gain * 0.8
        # мелодия: редкие ноты из лада, иногда тишина
        for s in range(8):
            if r.random() < mel_density:
                m = scale[r.integers(len(scale))] + mel_oct
                i = int((b * bar + s * beat / 2 + r.uniform(0, 0.02)) * SR)
                p = pluck(note_hz(m), 3.0)
                y[i:i + len(p)] += p * r.uniform(0.25, 0.45)
    # замыкаем петлю: хвост переносим в начало
    tail = y[L:]
    y = y[:L]
    y[:len(tail)] += tail
    y = band(y, 50, 7000)
    return reverb(y, 3.5, 0.45, circular=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for i in range(4):
        save(f"hoof{i + 1}", hoof(100 + i))
        save(f"step_grass{i + 1}", step_grass(200 + i))
        save(f"step_snow{i + 1}", step_snow(300 + i))
    save("wind_loop", wind_loop(), 4)
    save("crickets_loop", crickets_loop(), 4)
    for i in range(5):
        save(f"bird{i + 1}", reverb(bird(400 + i), 1.2, 0.25))
    save("owl", owl())
    # день: светлый мажор (до мажор, пентатоника), ночь: тихий минор
    save("music_day", music([[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]],
                            [60, 62, 64, 67, 69, 72], 66, 16, 1, 0.32, 12, 0.10, 0.3), 4)
    save("music_night", music([[57, 60, 64], [53, 57, 60], [50, 53, 57], [52, 56, 59]],
                              [57, 60, 62, 64, 67], 52, 12, 2, 0.16, 12, 0.12, 0.12), 4)
    print("готово")
