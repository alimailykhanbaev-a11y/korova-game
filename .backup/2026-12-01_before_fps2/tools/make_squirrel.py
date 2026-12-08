# Лепит белку (scripts/squirrel.gd) из плавно слитых форм → assets/squirrel.bin
# Запуск: ~/.vmontage/venv/bin/python tools/make_squirrel.py
import numpy as np, os
rng = np.random.default_rng(4)
G = rng.random((64, 64, 64)).astype(np.float32)
def noise(p):
    i = np.floor(p).astype(int); f = p - i; f = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * G[(i[..., 0] + dx) % 64, (i[..., 1] + dy) % 64, (i[..., 2] + dz) % 64]
    return out - 0.5
A = lambda *v: np.array(v, float)
def ell(p, c, r):
    q = (p - c) / r; k0 = np.linalg.norm(q, axis=-1); k1 = np.linalg.norm(q / r, axis=-1) + 1e-9
    return k0 * (k0 - 1) / k1
def cone(p, a, b, ra, rb):
    ba = b - a; t = np.clip(((p - a) @ ba) / (ba @ ba), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ba, axis=-1) - (ra + (rb - ra) * t)
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)

FUR = A(.80, .38, .15); DARK = A(.50, .20, .08); CREAM = A(.95, .85, .70); PAW = A(.42, .19, .10)
H = A(.46, .33, .0)
yaw = .62; pit = .10
Ry = np.array([[np.cos(yaw), 0, -np.sin(yaw)], [0, 1, 0], [np.sin(yaw), 0, np.cos(yaw)]])
Rz = np.array([[np.cos(pit), -np.sin(pit), 0], [np.sin(pit), np.cos(pit), 0], [0, 0, 1]])
R = Ry @ Rz            # голова: повёрнута к зрителю и чуть вверх
HS = 1.2             # крупнее голова — чуть мультяшнее
def hd(v): return H + R @ (np.array(v, float) * HS)

tail_pts = np.array([[-.50, .06, 0], [-.70, .05, 0], [-.92, .14, 0], [-1.08, .36, 0], [-1.10, .64, 0], [-.98, .88, 0], [-.78, .99, .02], [-.58, .95, .03]])
tail_r = np.array([.10, .15, .22, .275, .29, .25, .17, .04])
def spline(P, n):
    out = []
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    for i in range(1, len(Q) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = Q[i - 1:i + 3]
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(P[-1]); return np.array(out)
TP = spline(tail_pts, 8); TR = np.interp(np.linspace(0, 7, len(TP)), range(8), tail_r)
def tail(p):
    best = np.full(p.shape[:-1], 9.); sv = np.zeros_like(best); ang = np.zeros_like(best)
    for i in range(len(TP) - 1):
        a, b = TP[i], TP[i + 1]; ba = b - a
        t = np.clip(((p - a) @ ba) / (ba @ ba), 0, 1)
        q = p - a - t[..., None] * ba; d = np.linalg.norm(q, axis=-1) - (TR[i] + (TR[i + 1] - TR[i]) * t)
        m = d < best
        nb = np.cross(ba / np.linalg.norm(ba), A(0, 0, 1))
        an = np.arctan2(q[..., 2], q @ nb)
        best = np.where(m, d, best); sv = np.where(m, i + t, sv); ang = np.where(m, an, ang)
    # пряди вдоль хвоста
    s = sv / (len(TP) - 1)
    c, si = np.cos(ang), np.sin(ang)
    st = noise(np.stack([c * 5 + 20, si * 5 + 20, s * 11 + 5], -1)) + .6 * noise(np.stack([c * 13 + 20, si * 13 + 20, s * 26 + 9], -1))
    return best - st * .055 * np.clip(s * 4, 0, 1), s, st

def parts(p):
    out = []   # (расстояние, цвет, k слияния)
    def add(d, c, k): out.append((d, c, k))
    # туловище
    add(cone(p, A(.16, .12, 0), A(-.12, .06, 0), .205, .225), FUR, .05)
    add(cone(p, A(-.12, .06, 0), A(-.36, .01, 0), .225, .26), FUR, .08)
    add(cone(p, A(.20, .15, 0), H + A(-.04, -.03, 0), .16, .135), FUR, .08)
    # голова
    n0 = len(out)
    hp = (p - H) @ R / HS
    add(ell(hp, A(0, 0, 0), A(.205, .18, .172)), FUR, .07)
    add(cone(hp, A(.08, -.03, 0), A(.265, -.075, 0), .130, .062), FUR, .05)
    for z in (-1, 1):
        add(ell(hp, A(.075, -.075, .075 * z), A(.12, .085, .085)), FUR, .05)
        add(ell(hp, A(.235, -.095, .028 * z), A(.055, .040, .040)), CREAM, .025)
        add(ell(hp, A(.10, .075, .115 * z), A(.075, .04, .05)), FUR, .04)       # надбровье
        e = hp - A(-.085, .20, .105 * z)
        add(ell(e @ np.array([[.97, .22, 0], [-.22, .97, 0], [0, 0, 1]]), A(0, 0, 0), A(.055, .105, .034)), FUR, .03)
        for dx in (-.02, 0., .02):
            add(cone(hp, A(-.10 + dx * .5, .26, .108 * z), A(-.15 + dx * 1.6, .40 - abs(dx), .125 * z), .022, .003), DARK, .02)
    add(cone(hp, A(.10, -.12, 0), A(.22, -.145, 0), .085, .035), CREAM, .03)      # нижняя челюсть
    out[n0:] = [(d * HS, c, k) for d, c, k in out[n0:]]
    # задние лапы
    for z, hip, knee, heel, toe in ((1, A(-.40, -.06, .15), A(-.50, -.22, .20), A(-.74, -.40, .19), A(-1.0, -.40, .18)),
                                    (-1, A(-.36, -.06, -.15), A(-.36, -.30, -.20), A(-.58, -.46, -.19), A(-.80, -.52, -.18))):
        add(ell(p, hip, A(.215, .185, .115)), FUR, .06)
        add(cone(p, hip + A(-.02, -.06, .03 * z), knee, .13, .085), FUR, .05)
        add(cone(p, knee, heel, .080, .048), FUR, .04)
        add(cone(p, heel, toe, .046, .036), PAW, .03)
        for j in (-1.5, -.5, .5, 1.5):
            add(cone(p, toe, toe + A(-.085, -.012, j * .026), .022, .012), PAW, .012)
    # передние тянутся к ореху
    for z, sh, el, wr in ((1, A(.17, .06, .13), A(.45, -.07, .24), A(.82, .11, .155)), (-1, A(.17, .08, -.13), A(.44, .0, -.24), A(.74, .20, -.14))):
        add(ell(p, sh, A(.14, .13, .09)), FUR, .06)
        add(cone(p, sh, el, .085, .060), FUR, .05)
        dr = (wr - el) / np.linalg.norm(wr - el)
        add(cone(p, el, wr, .060, .038), FUR, .04)
        add(ell(p, wr + dr * .03, A(.055, .034, .046)), PAW, .025)
        for j in (-1.5, -.5, .5, 1.5):
            b = wr + dr * .055 + A(0, 0, j * .020)
            m = b + dr * .055 + A(0, .012, j * .010)
            add(cone(p, b, m, .017, .014), PAW, .010)
            add(cone(p, m, m + dr * .04 + A(0, -.018, 0), .014, .006), PAW, .008)
    return out

def field(p, color=False):
    d = np.full(p.shape[:-1], 9.); W = 0; C = 0
    for di, c, k in parts(p):
        d = smin(d, di, k)
        if color:
            w = np.exp(-np.clip(di, -.02, 1) * 55)[..., None]; W = W + w; C = C + w * c
    fur = noise(p * A(16, 34, 34) + 11) + .5 * noise(p * A(34, 70, 70) + 3)
    hp = (p - H) @ R / HS
    face = np.clip(np.linalg.norm(hp - A(.22, -.06, 0), axis=-1) / .22, .15, 1)
    d = d - fur * .013 * face
    td, s, st = tail(p)
    out = smin(d, td, .05)
    if not color: return out
    C = C / W
    # светлое брюшко, грудь, горло
    def mix(C, col, m): return C * (1 - m[..., None]) + col * m[..., None]
    sst = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
    trunk = sst(-.50, -.25, p[..., 0]) * sst(.42, .25, p[..., 0])
    n2 = noise(p * 14 + 7)
    C = mix(C, CREAM, trunk * sst(.02, -.07, p[..., 1] - .12 * p[..., 0] + n2 * .05) * (np.abs(p[..., 2]) < .21))
    C = mix(C, CREAM, sst(.015, -.05, hp[..., 1] + .045 + n2 * .03) * sst(-.04, .07, hp[..., 0]) * (np.linalg.norm(hp, axis=-1) < .40))
    for el, wr in ((A(.45, -.07, .24), A(.82, .11, .155)), (A(.44, 0., -.24), A(.74, .20, -.14))):     # лапы рыжие, к пальцам темнее
        ad = cone(p, el, wr + (wr - el) * .06, .075, .050)
        C = mix(C, FUR, sst(.02, .0, ad) * sst(1.1, .9, np.linalg.norm(p - el, axis=-1) / np.linalg.norm(wr - el)))
    C = mix(C, DARK, .45 * sst(.10, .24, p[..., 1] - .15 * p[..., 0] + n2 * .05) * (p[..., 0] < .3) * (p[..., 0] > -.6))
    C = mix(C, A(.80, .50, .38), .8 * sst(.03, .0, np.minimum(np.linalg.norm((hp - A(-.055, .20, .13)) / A(1, 1.7, 1), axis=-1), np.linalg.norm((hp - A(-.055, .20, -.13)) / A(1, 1.7, 1), axis=-1)) - .03))
    tm = sst(.03, -.03, td - d)
    TC = FUR + (DARK - FUR) * .55 * sst(.4, -.4, st)[..., None]
    TC = mix(TC, A(.90, .58, .32), .35 * sst(.15, .6, st)); TC = mix(TC, A(.93, .74, .52), .6 * sst(.82, 1., s))
    C = C * (1 - tm[..., None]) + TC * tm[..., None]
    C = C * (1 + .28 * fur * (1 - tm))[..., None]
    return np.clip(C, 0, 1)

# поверхностные сети
h = .0165; lo = A(-1.55, -.66, -.46); hi = A(1.12, 1.28, .46)
n = np.ceil((hi - lo) / h).astype(int)
xs = [lo[i] + h * np.arange(n[i]) for i in range(3)]
F = np.empty(n)
for i in range(n[0]):
    P = np.stack(np.meshgrid([xs[0][i]], xs[1], xs[2], indexing='ij'), -1)
    F[i] = field(P)[0]
S = F < 0
cor = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
sl = lambda o: tuple(slice(o[k], n[k] - 1 + o[k]) for k in range(3))
cnt = sum(S[sl(o)].astype(int) for o in cor)
act = (cnt > 0) & (cnt < 8)
ids = -np.ones(act.shape, int); ids[act] = np.arange(act.sum())
acc = np.zeros(act.shape + (3,)); num = np.zeros(act.shape)
for o in cor:
    for k in range(3):
        if o[k]: continue
        o2 = list(o); o2[k] = 1
        a, b = F[sl(o)], F[sl(tuple(o2))]
        x = (a < 0) != (b < 0); t = np.where(x, a / np.where(x, a - b, 1), 0)
        pt = np.zeros(act.shape + (3,)); pt[:] = o; pt[..., k] += t
        acc += pt * x[..., None]; num += x
base = np.stack(np.meshgrid(*[np.arange(m) for m in act.shape], indexing='ij'), -1)
V = lo + h * (base[act] + acc[act] / num[act][:, None])
tris = []
for k in range(3):
    u, v = (k + 1) % 3, (k + 2) % 3
    a = np.take(S, range(n[k] - 1), axis=k); b = np.take(S, range(1, n[k]), axis=k)
    for flip, m in ((0, a & ~b), (1, ~a & b)):
        I = np.argwhere(m)
        I = I[(I[:, u] > 0) & (I[:, v] > 0) & (I[:, u] < n[u] - 1) & (I[:, v] < n[v] - 1)]
        def g(du, dv):
            J = I.copy(); J[:, u] += du; J[:, v] += dv; return ids[J[:, 0], J[:, 1], J[:, 2]]
        q = [g(-1, -1), g(0, -1), g(0, 0), g(-1, 0)]
        if flip: q = q[::-1]
        # у Godot лицевая сторона по часовой стрелке
        tris += [np.stack([q[0], q[2], q[1]], -1), np.stack([q[0], q[3], q[2]], -1)]
T = np.vstack(tris)
e = .012
N = np.stack([field(V + np.eye(3)[k] * e) - field(V - np.eye(3)[k] * e) for k in range(3)], -1)
N /= np.linalg.norm(N, axis=1)[:, None]
C = field(V, True)
Vs, Ns, Cs, Ts = [V], [N], [C], [T]; off = len(V)
def ball(c, r, col, rot=None, m=20):
    global off
    th = np.linspace(0, np.pi, m // 2 + 1); ph = np.linspace(0, 2 * np.pi, m, endpoint=False)
    d = np.array([[np.sin(t) * np.cos(f), np.cos(t), np.sin(t) * np.sin(f)] for t in th for f in ph])
    pos = d * r; nn = d / r; nn /= np.linalg.norm(nn, axis=1)[:, None]
    if rot is not None: pos = pos @ rot.T; nn = nn @ rot.T
    t = []
    for i in range(m // 2):
        for j in range(m):
            a, b = i * m + j, i * m + (j + 1) % m
            t += [[a, a + m, b], [b, a + m, b + m]]
    Vs.append(pos + c); Ns.append(nn); Cs.append(np.tile(col, (len(d), 1))); Ts.append(np.array(t) + off); off += len(d)
for z in (-1, 1):
    ball(hd((.112, .035, .138 * z)), A(.068, .072, .050), A(.05, .03, .03), R)
    ball(hd((.137, .062, .170 * z)), A(.016, .017, .010), A(1, 1, 1), R, 10)
    ball(hd((.262, -.142, .011 * z)), A(.008, .024, .010), A(.97, .93, .80), R, 10)     # резцы
ball(hd((.322, -.070, 0)), A(.026, .024, .032), A(.20, .08, .08), R)
# усы
for z in (-1, 1):
    for k in range(4):
        a = hd((.265, -.085 - k * .006, .055 * z)); b = hd((.22 - k * .03, -.04 - k * .05, (.30 - k * .015) * z))
        ax = (b - a) / np.linalg.norm(b - a); e1 = np.cross(ax, A(0, 1, 0)); e1 /= np.linalg.norm(e1); e2 = np.cross(ax, e1)
        rows = [a + np.cos(f) * .003 * e1 + np.sin(f) * .003 * e2 for f in (0, 2.09, 4.19)] + [b]
        Vs.append(np.array(rows)); Ns.append(np.array([e1, e2, -e1, ax])); Cs.append(np.tile(A(.2, .12, .1), (4, 1)))
        Ts.append(np.array([[0, 1, 3], [1, 2, 3], [2, 0, 3], [1, 0, 3], [2, 1, 3], [0, 2, 3]]) + off); off += 4
V, N, C, T = map(np.vstack, (Vs, Ns, Cs, Ts))
p = os.path.join(os.path.dirname(__file__), '..', 'assets', 'squirrel.bin')
with open(p, 'wb') as f:
    np.array([len(V), len(T)], '<u4').tofile(f)
    for a in (V, N, C): a.astype('<f4').tofile(f)
    T.astype('<u4').tofile(f)
print(len(V), 'вершин', len(T), 'треугольников')
