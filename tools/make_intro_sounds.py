# Звуки заставки: мягкий «мультяшный» храп и грустный тромбон с сурдиной (вау-вау).
# Запуск: ~/.vmontage/venv/bin/python tools/make_intro_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save = ns["save"]; band = ns["band"]
SR = 44100
rng = np.random.default_rng(21)


def smooth(x, n):
    k = np.hanning(n); k /= k.sum()
    return np.convolve(x, k, mode="same")


# --- храп: вдох «хрр» (хриплый, тон растёт) и выдох «пфшш» (тихий, мягкий свист), два цикла
def snore_cycle():
    n_in, n_out, gap = int(0.95 * SR), int(0.9 * SR), int(0.55 * SR)
    # вдох: пульсирующий низкий тон (щёлкающее нёбо) через форманту «а-о»
    t = np.arange(n_in) / SR
    f0 = 48 + 34 * (t / 0.95) ** 1.3 + rng.normal(0, 1.5, n_in).cumsum() * 0.02
    ph = 2 * np.pi * np.cumsum(f0) / SR
    pulse = np.clip(np.sin(ph), 0, None) ** 3                 # короткие толчки, как «р-р-р»
    pulse += 0.35 * rng.standard_normal(n_in) * smooth(np.abs(np.sin(ph * 0.5)), 200)
    v = band(pulse, 140, 1100, 0.3)
    v = v + 0.5 * band(pulse, 350, 700, 0.2)
    env = np.sin(np.pi * np.clip(t / 0.95, 0, 1)) ** 1.2 * (0.55 + 0.45 * t / 0.95)
    inh = v * env
    # выдох: мягкий воздух, чуть свистит
    t2 = np.arange(n_out) / SR
    air = band(rng.standard_normal(n_out), 300, 1600, 0.3)
    whistle = np.sin(2 * np.pi * (520 - 90 * t2) * t2) * 0.06
    e2 = np.sin(np.pi * np.clip(t2 / 0.9, 0, 1)) ** 2
    exh = (air * 0.45 + whistle) * e2
    return np.concatenate([inh / (np.abs(inh).max() + 1e-9), exh / (np.abs(air).max() + 1e-9) * 0.55, np.zeros(gap)])


y = np.concatenate([snore_cycle(), snore_cycle() * 0.9])
y = band(y, 60, 2600, 0.25)
save("snore", y)


# --- тромбон с сурдиной: 4 ноты вниз, «вау» — форманта (wah) уходит вверх на каждой ноте, последняя долгая и «сползает»
def note(f, d, wah=0.28, slide=0.0, vib=0.0, breath=0.012):
    n = int(d * SR); t = np.arange(n) / SR
    scoop = -0.35 * np.exp(-t * 18) / 12                       # заход снизу
    sl = slide * np.clip((t - d * 0.55) / (d * 0.45), 0, 1) ** 2 / 12
    v = vib * np.clip((t - 0.35) / 0.6, 0, 1) * np.sin(2 * np.pi * 5.2 * t) * 0.012
    ft = f * 2 ** (scoop - sl) * (1 + v)
    ph = 2 * np.pi * np.cumsum(ft) / SR
    # центр форманты: «в-а-у»: быстро вверх за wah сек, потом лениво вниз
    fc = 380 + 900 * np.clip(t / wah, 0, 1) ** 0.8 * (1 - 0.35 * np.clip((t - wah) / max(d - wah, 0.1), 0, 1))
    out = np.zeros(n)
    for k in range(1, 22):
        a = (1.0 / k) * (0.22 + np.exp(-((k * ft - fc) / 380.0) ** 2) * 1.6)
        a = a * (k * ft < 3200)
        out += a * np.sin(ph * k)
    out += breath * band(rng.standard_normal(n), 400, 2500, 0.3) * np.exp(-t * 6)
    att = np.clip(t / 0.045, 0, 1) ** 1.5
    rel = np.clip((d - t) / (0.07 if d < 1 else 0.35), 0, 1)
    sus = 1.0 - 0.18 * np.clip((t - wah) / max(d, 0.1), 0, 1)
    return out * att * rel * sus


tb = np.concatenate([
    note(311.1, 0.50), np.zeros(int(0.03 * SR)),
    note(293.7, 0.50), np.zeros(int(0.03 * SR)),
    note(277.2, 0.50), np.zeros(int(0.03 * SR)),
    note(261.6, 2.3, wah=0.5, slide=1.6, vib=1.0),
])
tb = band(tb, 70, 4200, 0.3)
save("sad_trombone", tb)
