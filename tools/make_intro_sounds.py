# Звуки заставки: мычание, храп, грустный тромбон. Запуск: ~/.vmontage/venv/bin/python tools/make_intro_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save = ns["save"]; band = ns["band"]
SR = 44100
rng = np.random.default_rng(11)

def lowpass(x, hi):
    return band(x, 0, hi, 0.25)

# --- храп: вдох с дребезгом и выдох свистом, два цикла
n = int(4.4 * SR); t = np.arange(n) / SR
y = np.zeros(n)
for s in [0.1, 2.3]:
    m = (t >= s) & (t < s + 1.0)
    u = (t - s)[m]
    flutter = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 26 * u))      # дребезг мягкого нёба
    nz = band(rng.standard_normal(m.sum()), 90, 700, 0.3)
    saw = np.sin(2 * np.pi * 62 * u) + 0.5 * np.sin(2 * np.pi * 124 * u)
    e = np.sin(np.pi * u / 1.0) ** 1.4
    y[m] += (nz * 1.5 + saw * 0.5) * flutter * e
    m2 = (t >= s + 1.0) & (t < s + 1.8)
    u2 = (t - s - 1.0)[m2]
    y[m2] += band(rng.standard_normal(m2.sum()), 300, 1400, 0.3) * 0.5 * np.sin(np.pi * u2 / 0.8) ** 2
save("snore", y)

# --- грустный тромбон: 4 нисходящих ноты, последняя долгая с вибрато
notes = [(233.1, 0.45), (220.0, 0.45), (207.7, 0.45), (196.0, 2.0)]
parts = []
for i, (f, d) in enumerate(notes):
    n = int(d * SR); t = np.arange(n) / SR
    last = i == 3
    vib = (0.5 * np.clip((t - 0.3) / 0.5, 0, 1) * np.sin(2 * np.pi * 5.5 * t)) if last else 0.0
    f_t = f * (1 + 0.012 * vib * 8) * (1 - (0.06 * np.clip((t - 1.0) / 1.0, 0, 1) if last else 0))   # в конце «сползает»
    f_t = f_t * (1 + 0.03 * np.exp(-t * 12))
    ph = 2 * np.pi * np.cumsum(f_t) / SR
    w = sum(np.sin(ph * k) * (1.0 / k ** 1.1) for k in range(1, 14))
    w = lowpass(w, 1800 if not last else 1500)
    a = np.clip(t / 0.05, 0, 1) * np.clip((d - t) / (0.25 if last else 0.06), 0, 1)
    parts.append(w * a * (0.85 + 0.15 * np.sin(2 * np.pi * 5.5 * t) if last else 1.0))
    parts.append(np.zeros(int(0.07 * SR)))
save("sad_trombone", np.concatenate(parts))
