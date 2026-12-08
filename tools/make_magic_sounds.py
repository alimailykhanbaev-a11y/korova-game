# Звон суперредких вещей (тихий, по кругу). Запуск: ~/.vmontage/venv/bin/python tools/make_magic_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save = ns["save"]
rng = np.random.default_rng(77)
SR = 44100
L = int(8.0 * SR)
y = np.zeros(L)
t = np.arange(L) / SR
# колокольчики: пентатоника высоко, у каждого чуть «стеклянные» обертоны; хвосты заворачиваются в начало — петля без щелчка
notes = [1318.5, 1568.0, 1760.0, 2093.0, 2349.3, 2637.0]
for k in range(9):
    s = k * 8.0 / 9 + rng.uniform(-0.25, 0.25)
    f = rng.choice(notes)
    amp = rng.uniform(0.35, 1.0)
    n = int(2.6 * SR)
    tt = np.arange(n) / SR
    env = (1 - np.exp(-tt * 300)) * np.exp(-tt * 2.6)
    bell = np.sin(2 * np.pi * f * tt) + 0.35 * np.sin(2 * np.pi * f * 2.76 * tt) * np.exp(-tt * 3) + 0.18 * np.sin(2 * np.pi * f * 5.4 * tt) * np.exp(-tt * 6)
    i = (int(s * SR) + np.arange(n)) % L
    np.add.at(y, i, bell * env * amp)
# еле слышный переливающийся фон
pad = sum(np.sin(2 * np.pi * f * t + p) for f, p in [(880.0, 0), (1320.0, 1.3), (1760.0, 2.1)]) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 8.0)) * 0.05
y += pad
save("magic_chime", y)
