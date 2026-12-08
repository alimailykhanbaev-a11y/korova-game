# Звуки лобби: шаги по дереву, дверь, огонь. Запуск: ~/.vmontage/venv/bin/python tools/make_lobby_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save, band = ns["save"], ns["band"]
rng = np.random.default_rng(31)
SR = 44100
def noise(n): return rng.standard_normal(n)
def ping(n, f, d, amp=1.0):
    t = np.arange(n) / SR
    return amp * np.sin(2 * np.pi * f * t) * np.exp(-t * d)
def at(y, s, x):
    i = int(s * SR); m = max(0, min(len(x), len(y) - i)); y[i:i + m] += x[:m]
# шаг по доскам: глухой стук и лёгкий скрип
for k in range(1, 5):
    n = int(.26 * SR); t = np.arange(n) / SR
    y = ping(n, 95 + 9 * k, 30, 1.0) + ping(n, 210 + 23 * k, 38, .5) + band(noise(n), 150, 1400) * np.exp(-t * 55) * .6
    save(f"step_wood{k}", y)
# дверь: засов и протяжный скрип
y = np.zeros(int(1.5 * SR))
n = int(.15 * SR); t = np.arange(n) / SR
at(y, 0, (ping(n, 160, 30) + band(noise(n), 400, 3000) * np.exp(-t * 60)) * .9)
n = int(1.1 * SR); t = np.arange(n) / SR
f = 190 + 120 * np.sin(t * 2.3) + 25 * np.sin(t * 19)
ph = np.cumsum(f) / SR
gate = np.clip(np.sin(2 * np.pi * np.cumsum(18 + 14 * t) / SR) * 2, 0, 1)
saw = (ph % 1) - .5
at(y, .18, band(saw * gate, 200, 2600) * np.sin(np.pi * t / 1.1) ** .7 * .45)
save("door_open", y)
# огонь в камине, по кругу: тихий низкий гул и редкие сухие щелчки дров (без шипения)
L = int(20 * SR); X = int(1.0 * SR); N = L + X
t = np.arange(N) / SR
slow = np.interp(t, np.linspace(0, 21, 90), rng.uniform(.55, 1, 90))      # пламя дышит неровно
brown = np.cumsum(noise(N)); brown -= np.convolve(brown, np.ones(2205) / 2205, "same")
brown = band(brown, 35, 240, .25); brown /= np.abs(brown).max()
y = brown * .20 * slow
def crack(f, d, amp):
    n = int(.09 * SR); tt = np.arange(n) / SR
    # удар (1–2 мс) и короткий деревянный отзвук
    hit = noise(n) * np.exp(-tt * 1800)
    body = np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * np.exp(-tt * d) + .5 * np.sin(2 * np.pi * f * 1.73 * tt) * np.exp(-tt * d * 1.6)
    return amp * (hit * .55 + body * .6)
s0 = .2
while s0 < 20.6:
    # щелчки идут пучками: пауза, потом несколько подряд
    for k in range(rng.integers(1, 6)):
        small = rng.random() < .8
        amp = rng.uniform(.02, .10) if small else rng.uniform(.10, .22)
        at(y, s0, crack(rng.uniform(1300, 3200) if small else rng.uniform(420, 1200), rng.uniform(160, 420) if small else rng.uniform(70, 130), amp))
        s0 += rng.exponential(.07)
    s0 += rng.exponential(.55)
w = np.linspace(0, 1, X)
y[:X] = y[:X] * np.sqrt(w) + y[L:] * np.sqrt(1 - w)
y = band(y[:L], 35, 6500)
save("fire_loop", y)
