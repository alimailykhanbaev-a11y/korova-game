# Звуки Царства льда. Запуск: ~/.vmontage/venv/bin/python tools/make_ice_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(__file__), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save, band = ns["save"], ns["band"]
rng = np.random.default_rng(21)
def noise(n): return rng.standard_normal(n)
def ping(n, f, d, amp=1.0, bend=0.0):
    t = np.arange(n) / 44100
    return amp * np.sin(2 * np.pi * (f * t + bend * f * (1 - np.exp(-t * 30)) / 30)) * np.exp(-t * d)
def at(y, s, x):
    i = int(s * 44100); m = max(0, min(len(x), len(y) - i)); y[i:i + m] += x[:m]
# шаги по льду: сухой щелчок
for k in range(1, 5):
    n = int(.18 * 44100); t = np.arange(n) / 44100
    y = band(noise(n), 1500, 7000) * np.exp(-t * 60) + .5 * ping(n, 1700 + 250 * k, 70) + .3 * ping(n, 3100 + 170 * k, 90)
    save(f"step_ice{k}", y)
# треск льда под ногами
for k in range(1, 4):
    y = np.zeros(int(1.1 * 44100))
    for i in range(14):
        n = int(.12 * 44100); t = np.arange(n) / 44100
        at(y, rng.beta(1.2, 2.5) * .8, band(noise(n), 900, 9000) * np.exp(-t * rng.uniform(60, 160)) * rng.uniform(.2, 1))
    for i in range(3):      # протяжный звон озёрного льда
        at(y, rng.uniform(0, .35), ping(int(.6 * 44100), rng.uniform(420, 900), 8, .35, 1.6))
    save(f"ice_crack{k}", y)
# лёд провалился, всплеск
n = int(1.8 * 44100); t = np.arange(n) / 44100
y = band(noise(n), 300, 8000) * np.exp(-t * 14) * 1.2 + band(noise(n), 250, 2600) * (1 - np.exp(-t * 18)) * np.exp(-t * 2.6) * .9
for i in range(16):
    at(y, rng.uniform(.25, 1.3), ping(int(.14 * 44100), rng.uniform(350, 1100), 32, .22, -.6))
save("ice_splash", y)
# сосулька разбилась
for k in range(1, 4):
    y = np.zeros(int(1.0 * 44100)); n = int(.4 * 44100); t = np.arange(n) / 44100
    at(y, 0, band(noise(n), 800, 10000) * np.exp(-t * 26))
    for i in range(22):
        at(y, min(.9, rng.exponential(.12)), ping(int(.35 * 44100), rng.uniform(1800, 6800), rng.uniform(14, 40), rng.uniform(.08, .4)))
    save(f"icicle{k}", y)
# ледоруб скребёт по льду
n = int(1.2 * 44100); t = np.arange(n) / 44100
y = band(noise(n), 1800, 9500) * (.6 + .4 * np.abs(np.sin(2 * np.pi * 23 * t + 3 * np.sin(2 * np.pi * 3 * t)))) * np.minimum(1, np.minimum(t * 30, (1.2 - t) * 30))
save("ice_scrape", y)
