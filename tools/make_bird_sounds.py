# Птица-крикун: странный крик, чириканье, хлопок. Запуск: ~/.vmontage/venv/bin/python tools/make_bird_sounds.py
import os, numpy as np
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "make_sounds.py")).read()
ns = {"__file__": os.path.abspath(__file__)}
exec(src[:src.index("def noise(n)")], ns)
save, band = ns["save"], ns["band"]
rng = np.random.default_rng(31)
SR = 44100

def tone(f, amp, harm=(1, 0.5, 0.3, 0.15)):
    ph = 2 * np.pi * np.cumsum(f) / SR
    return sum(a * np.sin(ph * (k + 1)) for k, a in enumerate(harm)) * amp

# крик: «ИИИ-ау-ИИК» — визг резиновой игрушки, хриплый провал вниз и снова писк, с булькающим вибрато
n = int(1.5 * SR)
t = np.arange(n) / SR
f = np.interp(t, [0, 0.08, 0.35, 0.55, 0.8, 1.0, 1.15, 1.5], [900, 2400, 2100, 520, 700, 2900, 3200, 1500])
f *= 1 + 0.08 * np.sin(2 * np.pi * 23 * t) + 0.03 * np.sin(2 * np.pi * 71 * t)
amp = np.interp(t, [0, 0.03, 0.4, 0.5, 0.62, 0.95, 1.05, 1.3, 1.5], [0, 1, 0.9, 0.5, 0.9, 0.6, 1, 0.7, 0])
y = tone(f, amp, (1, 0.7, 0.45, 0.3, 0.2, 0.1))
rasp = band(rng.standard_normal(n), 300, 3000) * np.interp(t, [0, 0.45, 0.6, 0.8, 0.9, 1.5], [0, 0, 0.8, 0.5, 0, 0])
y = y + rasp * 0.6 * np.abs(np.sin(2 * np.pi * 45 * t))
# эхо, чтобы звучало «на всю гору»
e = np.zeros(n + int(0.9 * SR))
for k, (d, g) in enumerate([(0, 1), (0.22, 0.35), (0.45, 0.18), (0.75, 0.08)]):
    i = int(d * SR)
    e[i:i + n] += y * g
save("bird_cry", e)

# чириканье: два коротких «чирик»
parts = []
for k in range(3):
    m = int(0.09 * SR)
    tt = np.arange(m) / SR
    ff = np.interp(tt, [0, 0.09], [4200, 2900]) * (1 + 0.05 * np.sin(2 * np.pi * 90 * tt))
    parts.append(tone(ff, np.sin(np.pi * tt / 0.09) ** 2, (1, 0.25)))
    parts.append(np.zeros(int(0.05 * SR)))
save("bird_chirp", np.concatenate(parts + [np.zeros(int(0.2 * SR))]))

# хлопок с перьями: «пуф» и шелест
n = int(1.2 * SR)
t = np.arange(n) / SR
puff = band(rng.standard_normal(n), 80, 1500) * np.exp(-t * 14)
thump = np.sin(2 * np.pi * np.cumsum(np.interp(t, [0, 0.2], [160, 50])) / SR) * np.exp(-t * 18)
rustle = band(rng.standard_normal(n), 2500, 9000) * np.exp(-((t - 0.35) / 0.3) ** 2) * 0.25
squeak = tone(np.interp(t, [0, 0.12], [3000, 1800]), np.exp(-t * 30) * 0.4, (1, 0.3))
save("bird_pop", puff + thump * 1.3 + rustle + squeak)

# взмахи крыльев (улетает)
n = int(1.6 * SR)
t = np.arange(n) / SR
flap = band(rng.standard_normal(n), 200, 2500) * (np.abs(np.sin(2 * np.pi * 7 * t)) ** 6) * np.exp(-t * 1.6)
save("bird_flap", flap)
