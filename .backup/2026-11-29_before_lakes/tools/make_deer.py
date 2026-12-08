# Лепит оленя (scripts/werdeer.gd) из плавно слитых форм → assets/deer.bin
# Запуск: ~/.vmontage/venv/bin/python tools/make_deer.py, потом Godot --headless --path . -s tools/bake_deer.gd
# Смотрит вдоль +z, метры. Кости в исходной позе без поворотов — только места.
import numpy as np, os
A = lambda *v: np.array(v, float)
def ell(p, c, r):
    q = (p - c) / r; k0 = np.linalg.norm(q, axis=-1); k1 = np.linalg.norm(q / r, axis=-1) + 1e-9
    return k0 * (k0 - 1) / k1
def cone(p, a, b, ra, rb):
    ba = b - a; t = np.clip(((p - a) @ ba) / (ba @ ba), 0, 1); t = t * t * (3 - 2 * t) * .4 + t * .6
    return np.linalg.norm(p - a - t[..., None] * ba, axis=-1) - (ra + (rb - ra) * t)
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)
def sst(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(C, col, m): return C * (1 - m[..., None]) + col * m[..., None]
def rotx(a): c, s = np.cos(a), np.sin(a); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
def roty(a): c, s = np.cos(a), np.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def rotz(a): c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])

# ---- кости: имя, родитель, место ----
BONES = [('Hips', '', A(0, .80, -.24)), ('Chest', 'Hips', A(0, .81, .08)), ('Neck', 'Chest', A(0, .90, .26)), ('Head', 'Neck', A(0, 1.20, .40)),
         ('Jaw', 'Head', A(0, 1.205, .52)), ('Tail', 'Hips', A(0, .89, -.46))]
for n, s in (('L', 1), ('R', -1)):
    BONES += [('Ear.' + n, 'Head', A(.135 * s, 1.43, .40)), ('Antler.' + n, 'Head', A(.075 * s, 1.50, .43)),
              ('FUp.' + n, 'Chest', A(.115 * s, .70, .21)), ('FLo.' + n, 'FUp.' + n, A(.115 * s, .375, .215)), ('FHoof.' + n, 'FLo.' + n, A(.115 * s, .075, .215)),
              ('BUp.' + n, 'Hips', A(.12 * s, .74, -.25)), ('BLo.' + n, 'BUp.' + n, A(.13 * s, .50, -.185)), ('BHock.' + n, 'BLo.' + n, A(.125 * s, .315, -.325)), ('BHoof.' + n, 'BHock.' + n, A(.125 * s, .075, -.285))]
BI = {b[0]: i for i, b in enumerate(BONES)}
BP = {b[0]: b[2] for b in BONES}

FUR = A(.80, .50, .27); BACK = A(.62, .35, .17); CREAM = A(.98, .92, .80); HOOF = A(.20, .14, .12); PINK = A(.95, .66, .60); SOCK = A(.50, .30, .17); NOSE = A(.13, .09, .09)
HC = A(0, 1.33, .47)            # середина головы

def ear_local(p, s):
    q = (p - A(.135 * s, 1.425, .40)) * A(s, 1, 1)
    R = rotz(-1.0) @ roty(.35)          # ось уха в сторону-вверх
    return q @ R                       # y — вдоль уха

def parts(p):
    out = []
    def add(d, c, k, b): out.append((d, c, k, b))
    # туловище — упитанное
    add(ell(p, A(0, .79, .16), A(.205, .205, .23)), FUR, .05, 'Chest')
    add(ell(p, A(0, .765, -.06), A(.205, .20, .26)), FUR, .10, 'Chest')
    add(ell(p, A(0, .80, -.26), A(.195, .20, .22)), FUR, .10, 'Hips')
    add(ell(p, A(0, .76, .31), A(.13, .15, .10)), FUR, .08, 'Chest')          # грудка
    # шея
    add(cone(p, A(0, .86, .24), A(0, 1.05, .345), .155, .115), FUR, .12, 'Neck')
    add(cone(p, A(0, 1.05, .345), A(0, 1.23, .425), .115, .112), FUR, .06, 'Neck')
    # голова: круглый лоб, короткая мордочка, щёчки
    add(ell(p, HC, A(.185, .180, .180)), FUR, .07, 'Head')
    add(cone(p, A(0, 1.295, .56), A(0, 1.272, .705), .125, .078), FUR, .07, 'Head')
    add(ell(p, A(0, 1.278, .715), A(.074, .058, .052)), FUR, .04, 'Head')
    for s in (1, -1):
        add(ell(p, A(.092 * s, 1.275, .525), A(.092, .085, .098)), FUR, .05, 'Head')
        e = ear_local(p, s)
        d = ell(e, A(0, .135, 0), A(.084, .165, .038))
        cup = ell(e, A(0, .135, .040), A(.056, .122, .030))
        d = -smin(-d, cup, .02)
        add(d, FUR, .035, 'Ear.L' if s > 0 else 'Ear.R')
        add(ell(p, A(.075 * s, 1.49, .43), A(.04, .035, .04)), FUR, .03, 'Head')
        n = '.L' if s > 0 else '.R'
        # передние ноги
        a, b, c = BP['FUp' + n], BP['FLo' + n], BP['FHoof' + n]
        add(ell(p, a + A(-.01 * s, .03, .0), A(.085, .155, .105)), FUR, .07, 'FUp' + n)
        add(cone(p, a + A(0, -.06, 0), b, .082, .050), FUR, .06, 'FUp' + n)
        add(cone(p, b + A(0, .0, .004), c + A(0, .05, 0), .052, .042), FUR, .03, 'FLo' + n)
        add(cone(p, c + A(0, .035, 0), c + A(0, -.045, .022), .046, .058), FUR, .02, 'FHoof' + n)
        # задние
        a, b, h, c = BP['BUp' + n], BP['BLo' + n], BP['BHock' + n], BP['BHoof' + n]
        add(ell(p, a + A(-.015 * s, .0, .015), A(.098, .17, .145)), FUR, .07, 'BUp' + n)
        add(cone(p, a + A(0, -.08, .02), b + A(0, -.01, .0), .105, .075), FUR, .06, 'BUp' + n)
        add(cone(p, b, h, .076, .050), FUR, .05, 'BLo' + n)
        add(cone(p, h, c + A(0, .05, 0), .050, .042), FUR, .035, 'BHock' + n)
        add(cone(p, c + A(0, .035, 0), c + A(0, -.045, .022), .046, .058), FUR, .02, 'BHoof' + n)
    # хвостик-пушок
    add(ell((p - A(0, .915, -.475)) @ rotx(.5), A(0, 0, 0), A(.060, .085, .060)), FUR, .04, 'Tail')
    return out

def field(p, color=False):
    d = np.full(p.shape[:-1], 9.); P = parts(p)
    for di, c, k, b in P: d = smin(d, di, k)
    # копыто снизу плоское
    d = -smin(-d, p[..., 1] - .018, .012)
    if not color: return d
    W = np.zeros(p.shape[:-1] + (len(BONES),))
    for di, c, k, b in P:
        W[..., BI[b]] = np.maximum(W[..., BI[b]], np.exp(-np.clip(di, -.03, 2) / .022))
    return d, W

def paint(p, N):
    x = np.abs(p[..., 0]); y = p[..., 1]; z = p[..., 2]
    C = np.tile(FUR, p.shape[:-1] + (1,)); kind = np.zeros(p.shape[:-1])
    ny = N[..., 1]
    body = sst(.60, .52, z) * sst(1.10, .95, y) * sst(.45, .6, y)
    C = mix(C, BACK, .75 * sst(.86, .99, y - .10 * np.abs(z)) * sst(1.12, 1.0, y) * sst(.34, .2, z))
    C = mix(C, BACK, .6 * sst(.055, .02, x) * sst(.15, -.45, ny * 0 + N[..., 2]) * (y > .95))      # тёмная полоска по шее сзади
    # животик, грудка, горло
    C = mix(C, CREAM, sst(.70, .61, y - .25 * (.2 - x)) * sst(.47, .57, y) * sst(.44, .30, np.abs(z + .02)) * sst(-.05, -.5, ny))
    bib = np.linalg.norm((p - A(0, .88, .40)) / A(.12, .26, .14), axis=-1)
    C = mix(C, CREAM, sst(1.02, .86, bib) * sst(-.1, .25, N[..., 2]))
    # мордочка и щёчки
    C = mix(C, CREAM, sst(1.35, 1.1, np.linalg.norm((p - A(0, 1.235, .68)) / A(.105, .062, .12), axis=-1)))
    C = mix(C, CREAM, .95 * sst(1.15, .80, np.linalg.norm((p - A(0, 1.17, .50)) / A(.13, .07, .15), axis=-1)))
    for e in (A(.118, 1.445, .60),):
        q = np.stack([x, y, z], -1)
        C = mix(C, CREAM, .85 * sst(1.15, .7, np.linalg.norm((q - e) / A(.052, .030, .055), axis=-1)))      # светлые бровки
    q = np.stack([x, y, z], -1)
    C = mix(C, BACK, .55 * sst(1.1, .5, np.linalg.norm((p - A(0, 1.52, .50)) / A(.08, .07, .10), axis=-1)))
    C = mix(C, A(.95, .55, .42), .38 * sst(1.1, .2, np.linalg.norm((q - A(.160, 1.275, .575)) / A(.055, .042, .055), axis=-1)))      # румянец
    # ушки внутри розовые
    for s in (1, -1):
        e = ear_local(p, s)
        n_l = (N * A(s, 1, 1)) @ (rotz(-1.0) @ roty(.35))
        m = sst(1.0, .78, np.sqrt((e[..., 0] / .060) ** 2 + ((e[..., 1] - .135) / .130) ** 2)) * sst(-.005, .01, e[..., 2] + .012) * sst(.0, .3, n_l[..., 2]) * (e[..., 1] > .01)
        C = mix(C, PINK, m)
        C = mix(C, BACK, .8 * sst(.23, .29, e[..., 1]) * (np.abs(e[..., 2]) < .06) * (np.abs(e[..., 0]) < .1))
    # носочки и копыта
    leg = sst(.24, .13, y)
    C = mix(C, SOCK, .7 * leg)
    hoof = sst(.088, .080, y)
    C = mix(C, HOOF, hoof); kind = np.maximum(kind, hoof)
    # хвост снизу белый
    t = np.linalg.norm((p - A(0, .915, -.475)) / A(.085, .12, .085), axis=-1)
    C = mix(C, CREAM, sst(1.1, .9, t) * sst(.15, -.35, ny))
    C = mix(C, CREAM, sst(1.0, .75, np.linalg.norm((p - A(0, .78, -.47)) / A(.11, .13, .09), axis=-1)))     # «зеркальце»
    return np.clip(C, 0, 1), kind

# ---- поверхностные сети ----
def mesh_of(fn, lo, hi, h):
    n = np.ceil((hi - lo) / h).astype(int)
    xs = [lo[i] + h * np.arange(n[i]) for i in range(3)]
    F = np.empty(n)
    for i in range(n[0]):
        F[i] = fn(np.stack(np.meshgrid([xs[0][i]], xs[1], xs[2], indexing='ij'), -1))[0]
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
            tris += [np.stack([q[0], q[2], q[1]], -1), np.stack([q[0], q[3], q[2]], -1)]
    T = np.vstack(tris)
    for _ in range(2):           # притянуть точно к поверхности
        e = .004
        N = np.stack([fn(V + np.eye(3)[k] * e) - fn(V - np.eye(3)[k] * e) for k in range(3)], -1)
        N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9
        V = V - N * np.clip(fn(V), -h * .4, h * .4)[:, None]
    return V, N, T

# куски: V N C(rgb+kind) W T UV
SURF = {0: [], 1: []}
def put(surf, V, N, C, kind, W, T, UV=None):
    if np.isscalar(kind): kind = np.full(len(V), float(kind))
    if isinstance(W, str): w = np.zeros((len(V), len(BONES))); w[:, BI[W]] = 1; W = w
    C = np.broadcast_to(C, (len(V), 3))
    SURF[surf].append((V, N, np.column_stack([C, kind]), W, T, np.zeros((len(V), 2)) if UV is None else UV))

V, N, T = mesh_of(lambda p: field(p), A(-.55, -.02, -.66), A(.55, 1.72, .86), .0140)
_, W = field(V, True)
C, kind = paint(V, N)
# рот: верх мордочки снизу тёмный (видно, когда челюсть открыта)
mouth = sst(1.0, .8, np.linalg.norm((V - A(0, 1.212, .655)) / A(.066, .032, .085), axis=-1)) * sst(-.5, -.8, N[:, 1])
C = mix(C, A(.22, .05, .06), mouth * 0)
put(0, V, N, C, kind, W, T)

# нижняя челюсть — отдельно
def jaw(p):
    d = cone(p, A(0, 1.222, .55), A(0, 1.238, .685), .058, .042)
    return smin(d, ell(p, A(0, 1.238, .695), A(.050, .034, .045)), .03)
jv, jn, jt = mesh_of(jaw, A(-.12, 1.1, .42), A(.12, 1.32, .80), .0135)
jc = np.tile(CREAM, (len(jv), 1)); jc = mix(jc, A(.45, .10, .11), sst(.45, .75, jn[:, 1]))
put(0, jv, jn, jc, 3 * (jn[:, 1] > .6), 'Jaw', jt)
# нёбо (темнота во рту) и зубы ночью — растут из-под губы (kind 4 прячется днём)
def ball(c, r, rot=None, m=20):
    th = np.linspace(0, np.pi, m // 2 + 1); ph = np.linspace(0, 2 * np.pi, m, endpoint=False)
    d = np.array([[np.sin(t) * np.cos(f), np.cos(t), np.sin(t) * np.sin(f)] for t in th for f in ph])
    pos = d * r; nn = d / r; nn /= np.linalg.norm(nn, axis=1)[:, None]
    if rot is not None: pos = pos @ rot.T; nn = nn @ rot.T
    t = []
    for i in range(m // 2):
        for j in range(m):
            a, b = i * m + j, i * m + (j + 1) % m
            t += [[a, a + m, b], [b, a + m, b + m]]
    return pos + c, nn, np.array(t), d
def add_ball(surf, c, r, col, kind, bone, rot=None, m=20):
    v, n, t, d = ball(c, r, rot, m); put(surf, v, n, col, kind, bone, t)
v, n, t, d = ball(A(0, 1.234, .625), A(.052, .020, .085)); put(0, v, n, A(.16, .03, .04), 3, 'Head', t)
# нос
v, n, t, d = ball(A(0, 1.318, .752), A(.046, .033, .028), rotx(-.45), 24)
put(0, v, n, NOSE, 1, 'Head', t)
for s in (1, -1):
    add_ball(0, A(.020 * s, 1.312, .7735), A(.009, .007, .005), A(.04, .02, .02), 1, 'Head', None, 10)
# зубы: kind 4, ось роста вверх к корню — спрятаны внутрь, пока день
for s in (1, -1):
    for x, z, L, r in ((.014, .728, .012, .007), (.034, .716, .026, .009), (.046, .690, .012, .007)):
        rows = []; nn = []
        top = A(x * s, 1.232, z)
        for k in range(6):
            f = k / 5; rr = r * (1 - f) ** .7
            for j in range(8):
                an = j * np.pi / 4; rows.append(top + A(np.cos(an) * rr, -f * (L + .02), np.sin(an) * rr)); nn.append(A(np.cos(an), -.25, np.sin(an)) / 1.03)
        t = []
        for k in range(5):
            for j in range(8):
                a, b = k * 8 + j, k * 8 + (j + 1) % 8
                t += [[a, a + 8, b], [b, a + 8, b + 8]]
        put(0, np.array(rows), np.array(nn), A(.90, .84, .68), 4, 'Head', np.array(t))
# глаза: большие; в UV — куда смотрит (x наружу, y вверх), рисует шейдер
EYE_C, EYE_R = A(.1335, 1.368, .563), A(.058, .078, .058)
for s, b in ((1, 'Head'), (-1, 'Head')):
    R = roty(.80 * s)            # локальная z глаза — наружу-вперёд
    th = np.linspace(0, np.pi, 17); ph = np.linspace(0, 2 * np.pi, 32, endpoint=False)
    d = np.array([[np.sin(t) * np.cos(f), np.sin(t) * np.sin(f), np.cos(t)] for t in th for f in ph])
    pos = d * A(EYE_R[0], EYE_R[1], .046); nn = d / A(EYE_R[0], EYE_R[1], .046); nn /= np.linalg.norm(nn, axis=1)[:, None]
    t = []
    for i in range(16):
        for j in range(32):
            a, c2 = i * 32 + j, i * 32 + (j + 1) % 32
            t += [[a, c2, a + 32], [c2, c2 + 32, a + 32]]
    UV = np.stack([d[:, 0] * s, d[:, 1]], -1) * np.where(d[:, 2:3] < 0, 2.0 - np.hypot(d[:, 0], d[:, 1])[:, None], 1)
    put(1, pos @ R.T + EYE_C * A(s, 1, 1), nn @ R.T, A(0, 0, 0), 0 if s > 0 else 1, 'Head', np.array(t)[:, ::1], UV)

# рога: гладкие трубки по кривой
def spline(P, n):
    out = []; P = np.array(P, float); Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    for i in range(1, len(Q) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = Q[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(P[-1]); return np.array(out)
def tube(P, r0, r1, s, bone, seg=10, round_tip=True):
    C0 = spline(P, 7) * A(s, 1, 1); m = len(C0); f = np.linspace(0, 1, m)
    r = r0 + (r1 - r0) * f ** .9; r = r * np.sqrt(np.clip((1.0 - f) * 9 + .02, 0, 1))
    tg = np.gradient(C0, axis=0); tg /= np.linalg.norm(tg, axis=1)[:, None]
    ref = A(.3, .2, 1.) ; V = []; N = []
    for i in range(m):
        e1 = np.cross(tg[i], ref); e1 /= np.linalg.norm(e1); e2 = np.cross(tg[i], e1)
        for j in range(seg):
            an = 2 * np.pi * j / seg; nn = np.cos(an) * e1 + np.sin(an) * e2
            V.append(C0[i] + nn * r[i] * (1 + .06 * np.sin(an * 3 + i * .5))); N.append(nn * (1 - .75 * f[i] ** 6) + tg[i] * .9 * f[i] ** 6)
    t = []
    for i in range(m - 1):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            t += [[a, b, a + seg], [b, b + seg, a + seg]]
    V.append(C0[-1] + tg[-1] * r1 * .6); N.append(tg[-1])       # закруглённый кончик
    for j in range(seg): t.append([(m - 1) * seg + j, (m - 1) * seg + (j + 1) % seg, m * seg])
    V = np.array(V); t = np.array(t)
    # лицевая сторона по часовой (Godot)
    a, b, c = V[t[len(t) // 2]]; 
    if np.dot(np.cross(b - a, c - a), np.array(N)[t[len(t) // 2][0]]) > 0: t = t[:, [0, 2, 1]]
    tip = np.append(np.repeat(f, seg), 1.)
    col = mix(np.tile(A(.48, .33, .20), (len(V), 1)), A(.88, .76, .56), sst(.45, 1., tip))
    put(0, V, np.array(N), col, 2, bone, t)
for s, bone in ((1, 'Antler.L'), (-1, 'Antler.R')):
    tube([(.072, 1.47, .43), (.10, 1.58, .40), (.19, 1.72, .33), (.32, 1.86, .28), (.40, 2.02, .29), (.39, 2.17, .35), (.33, 2.28, .42)], .033, .012, s, bone, 12)
    tube([(.105, 1.585, .40), (.125, 1.63, .48), (.135, 1.70, .57), (.125, 1.79, .61)], .022, .008, s, bone)
    tube([(.22, 1.755, .315), (.23, 1.84, .37), (.22, 1.94, .42), (.19, 2.04, .43)], .022, .007, s, bone)
    tube([(.355, 1.92, .28), (.45, 1.98, .25), (.53, 2.08, .26), (.56, 2.19, .30)], .020, .006, s, bone)
    tube([(.40, 2.06, .30), (.36, 2.14, .25), (.35, 2.23, .22)], .016, .006, s, bone)

# проверить обход треугольников у шаров: лицевая сторона по часовой
def fix(V, N, T):
    a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
    s = np.einsum('ij,ij->i', np.cross(b - a, c - a), N[T[:, 0]] + N[T[:, 1]] + N[T[:, 2]])
    T = T.copy(); T[s > 0] = T[s > 0][:, [0, 2, 1]]; return T

p = os.path.join(os.path.dirname(__file__), '..', 'assets', 'deer.bin')
with open(p, 'wb') as f:
    import json
    js = json.dumps([[b[0], BI.get(b[1], -1)] + [float(x) for x in b[2]] for b in BONES]).encode()
    np.array([len(js)], '<u4').tofile(f); f.write(js)
    for si in (0, 1):
        Vs, Ns, Cs, Ws, Ts, Us = [], [], [], [], [], []; off = 0
        for (V, N, C, W, T, U) in SURF[si]:
            Vs.append(V); Ns.append(N); Cs.append(C); Ws.append(W); Us.append(U); Ts.append(fix(V, N, T) + off); off += len(V)
        V, N, C, W, T, U = map(np.vstack, (Vs, Ns, Cs, Ws, Ts, Us))
        ix = np.argsort(-W, axis=1)[:, :4]; w = np.take_along_axis(W, ix, 1); w = w / w.sum(1, keepdims=True)
        np.array([len(V), len(T)], '<u4').tofile(f)
        for a in (V, N, C, U, w): a.astype('<f4').tofile(f)
        ix.astype('<i4').tofile(f); T.astype('<i4').tofile(f)
        print('поверхность', si, len(V), 'вершин', len(T), 'треугольников')
