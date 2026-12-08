# Лепит йети (снежного человека) из плавно слитых форм → assets/yeti.bin
# Запуск: ~/.vmontage/venv/bin/python tools/make_yeti.py, потом Godot --headless --path . -s tools/bake_yeti.gd
# Смотрит вдоль +z, метры, рост ~2.4 м (сутулый). Кости в исходной позе без поворотов — только места.
# Вид (CUSTOM0.w): 0 мех, 1 кожа, 2 коготь/клык, 3 рот. Мех рисуют yeti_fur + yeti_shell (слои ворса).
import numpy as np, os
rng = np.random.default_rng(7)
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

# ---- кости ----
BONES = [('Hips', '', A(0, 1.05, -.05)), ('Spine', 'Hips', A(0, 1.30, .02)), ('Chest', 'Spine', A(0, 1.62, .06)),
         ('Neck', 'Chest', A(0, 1.92, .16)), ('Head', 'Neck', A(0, 2.02, .34)), ('Jaw', 'Head', A(0, 1.93, .46))]
for n, s in (('L', 1), ('R', -1)):
    BONES += [('UpperArm.' + n, 'Chest', A(.58 * s, 1.88, .02)), ('ForeArm.' + n, 'UpperArm.' + n, A(.75 * s, 1.30, .05)), ('Hand.' + n, 'ForeArm.' + n, A(.79 * s, .74, .17)),
              ('Thigh.' + n, 'Hips', A(.25 * s, 1.02, -.06)), ('Shin.' + n, 'Thigh.' + n, A(.30 * s, .58, .08)), ('Foot.' + n, 'Shin.' + n, A(.30 * s, .14, -.02))]
# пальцы: пятипалая кисть, у каждого пальца 2 кости (основание и кончик) — чтобы хватать
# кисть висит ладонью внутрь (к телу), пальцы вниз и чуть согнуты
FINGERS = {}   # имя → (костяшка, сустав, кончик, радиус)
for n, s in (('L', 1), ('R', -1)):
    c = BONES[[b[0] for b in BONES].index('Hand.' + n)][2]
    for nm, zo, l1, l2, r in (('Index', .062, .070, .060, .0190), ('Middle', .021, .078, .066, .0200), ('Ring', -.021, .072, .060, .0190), ('Pinky', -.060, .058, .050, .0170)):
        K = c + A(-.004 * s, -.200 + .015 * (nm == 'Pinky'), zo)
        M = K + l1 * np.array([-.20 * s, -1, .02 * np.sign(zo)]) / 1.02
        T = M + l2 * np.array([-.45 * s, -1, 0]) / 1.10
        FINGERS[nm + '.' + n] = (K, M, T, r)
    K = c + A(-.030 * s, -.105, .070)
    d1 = np.array([-.35 * s, -.80, .45]); d2 = np.array([-.50 * s, -.78, .30])
    M = K + .056 * d1 / np.linalg.norm(d1)
    T = M + .050 * d2 / np.linalg.norm(d2)
    FINGERS['Thumb.' + n] = (K, M, T, .022)
    for nm in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
        K, M, T, r = FINGERS[nm + '.' + n]
        BONES += [(nm + '1.' + n, 'Hand.' + n, K), (nm + '2.' + n, nm + '1.' + n, M)]
BI = {b[0]: i for i, b in enumerate(BONES)}
BP = {b[0]: b[2] for b in BONES}

FUR = A(.80, .83, .87); FUR_D = A(.45, .51, .62); DIRT = A(.62, .60, .58)
SKIN = A(.27, .30, .38); LIP = A(.15, .15, .20); CLAW = A(.10, .09, .10); FANG = A(.90, .86, .72); MOUTH = A(.10, .04, .06)
EYE_C = A(.080, 2.052, .590); EYE_R = .029
MOUTH_Y = 1.903                 # линия рта: выше — голова, ниже — отдельная челюсть
INNER = A(.30, .10, .13); GUM = A(.42, .16, .19); TONGUE = A(.55, .24, .28)

# пряди: длинные свисающие клоки (центр, полуоси, наклон, кость)
LOCKS = []
def lock_ring(c, rx, rz, n, ln, w, bone, a0=0, a1=2 * np.pi, tilt=.25):
    for a in np.linspace(a0, a1, n, endpoint=False) + rng.uniform(-.12, .12, n):
        L = ln * rng.uniform(.75, 1.25)
        p = c + A(np.sin(a) * rx, -L * .55, np.cos(a) * rz)
        LOCKS.append((p, A(w, L, w * .8), np.sin(a) * tilt, np.cos(a) * tilt, bone))
lock_ring(A(0, .98, -.04), .38, .33, 16, .24, .07, 'Hips')                 # «юбка» на бёдрах
lock_ring(A(0, 1.40, .04), .45, .40, 9, .18, .07, 'Spine', -1.8, 1.8)   # живот спереди
lock_ring(A(0, 1.86, .34), .14, .08, 7, .20, .05, 'Head', -1.2, 1.2, .1)  # борода под подбородком
for s, n in ((1, 'L'), (-1, 'R')):
    for t in np.linspace(.1, .9, 6):                                     # плечо и локоть — длинные клоки вниз-назад
        a, b = BP['UpperArm.' + n], BP['ForeArm.' + n]
        p = a + (b - a) * t + A(.10 * s, -.08, -.10)
        LOCKS.append((p, A(.07, .17 * rng.uniform(.8, 1.2), .06), .15 * s, -.3, 'UpperArm.' + n))
    for t in np.linspace(.05, .50, 5):                                   # предплечье — бахрома снизу-сзади (до кисти не свисает)
        a, b = BP['ForeArm.' + n], BP['Hand.' + n]
        p = a + (b - a) * t + A(.07 * s, -.10, -.11)
        LOCKS.append((p, A(.06, .16 * rng.uniform(.8, 1.2), .05), .1 * s, -.35, 'ForeArm.' + n))
    for t in np.linspace(.15, .85, 5):                                   # икры
        a, b = BP['Shin.' + n], BP['Foot.' + n]
        p = a + (b - a) * t + A(.06 * s, -.05, -.10)
        LOCKS.append((p, A(.065, .14 * rng.uniform(.8, 1.2), .055), .1 * s, -.25, 'Shin.' + n))
    LOCKS.append((A(.44 * s, 1.92, .0), A(.14, .10, .16), 0, 0, 'Chest'))      # горб над плечом

def lockd(p, c, r, ax, az):
    q = p - c
    q = q @ np.array([[1, 0, 0], [0, np.cos(az), -np.sin(az)], [0, np.sin(az), np.cos(az)]]).T
    q = q @ np.array([[np.cos(ax), -np.sin(ax), 0], [np.sin(ax), np.cos(ax), 0], [0, 0, 1]]).T
    return ell(q, A(0, 0, 0), r)

def parts(p):
    out = []
    def add(d, k, b): out.append((d, k, b))
    # туловище: таз, живот, мощная грудь, горб
    add(ell(p, A(0, 1.06, -.06), A(.40, .32, .32)), .10, 'Hips')
    add(ell(p, A(0, 1.30, .04), A(.45, .36, .38)), .16, 'Spine')
    add(ell(p, A(0, 1.64, .08), A(.56, .40, .42)), .16, 'Chest')
    add(ell(p, A(0, 1.88, -.06), A(.48, .24, .34)), .16, 'Chest')          # горб на загривке
    for s in (1, -1):
        add(ell(p, A(.30 * s, 1.66, .34), A(.24, .20, .14)), .10, 'Chest')   # грудные мышцы
    # шея и голова (маленькая и низко — грозно)
    add(cone(p, A(0, 1.86, .12), A(0, 1.98, .30), .26, .21), .12, 'Neck')
    add(ell(p, A(0, 2.06, .30), A(.235, .25, .24)), .08, 'Head')
    add(ell(p, A(0, 2.21, .26), A(.15, .12, .20)), .08, 'Head')            # гребень на макушке
    add(ell(p, A(0, 2.15, .50), A(.16, .07, .10)), .06, 'Head')            # покатый лоб
    for s in (1, -1):
        # брови: тяжёлые дуги, к переносице ниже — хмурится
        add(cone(p, A(.025 * s, 2.088, .632), A(.155 * s, 2.128, .570), .040, .034), .03, 'Head')
        add(ell(p, A(.125 * s, 2.005, .555), A(.07, .05, .07)), .04, 'Head')     # скулы
        add(ell(p, A(.035 * s, 1.990, .662), A(.032, .028, .030)), .02, 'Head')  # крылья носа
    add(ell(p, A(0, 2.083, .638), A(.040, .030, .035)), .025, 'Head')     # бугор над переносицей
    add(cone(p, A(0, 2.07, .640), A(0, 2.015, .672), .028, .040), .03, 'Head')   # спинка носа
    add(ell(p, A(0, 2.000, .668), A(.060, .036, .034)), .025, 'Head')     # широкий приплюснутый нос
    add(ell(p, A(0, 1.950, .575), A(.140, .110, .105)), .06, 'Head')      # морда вперёд
    add(ell(p, A(0, 1.925, .640), A(.105, .035, .045)), .03, 'Head')      # верхняя губа
    for s, n in ((1, '.L'), (-1, '.R')):
        a, b, c = BP['UpperArm' + n], BP['ForeArm' + n], BP['Hand' + n]
        add(ell(p, a + A(-.02 * s, .0, 0), A(.22, .22, .22)), .10, 'UpperArm' + n)    # дельта
        add(cone(p, a, b, .19, .15), .06, 'UpperArm' + n)
        add(cone(p, b, c, .16, .11), .05, 'ForeArm' + n)
        add(ell(p, b + (c - b) * .3 + A(.02 * s, 0, .01), A(.15, .20, .14)), .06, 'ForeArm' + n)   # мощное предплечье
        # кисть: широкая ладонь (ладонью к телу), пять толстых пальцев с суставами
        add(ell(p, c + A(.002 * s, -.105, .004), A(.048, .118, .088)), .04, 'Hand' + n)
        add(ell(p, c + A(.012 * s, -.150, .004), A(.040, .060, .082)), .03, 'Hand' + n)     # тыльная сторона у костяшек
        add(ell(p, c + A(-.020 * s, -.080, .060), A(.038, .055, .040)), .03, 'Hand' + n)    # подушка большого пальца
        for nm in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
            K, M, T, r = FINGERS[nm + n]
            add(cone(p, K + (K - M) * .25, M, r, r * .92), .010, nm + '1' + n)
            add(ell(p, M, A(r, r, r) * 1.0), .004, nm + '1' + n)                           # сустав
            add(cone(p, M, T, r * .9, r * .76), .004, nm + '2' + n)
            add(ell(p, T, A(r, r, r) * .78), .004, nm + '2' + n)                           # подушечка
        # ноги: короткие, толстые
        a, b, c = BP['Thigh' + n], BP['Shin' + n], BP['Foot' + n]
        add(cone(p, a, b, .25, .17), .08, 'Thigh' + n)
        add(cone(p, b, c + A(0, .04, 0), .17, .12), .06, 'Shin' + n)
        add(ell(p, b + (c - b) * .3 + A(0, 0, -.06), A(.15, .18, .14)), .05, 'Shin' + n)   # икра
        add(ell(p, c + A(0, -.06, .13), A(.15, .08, .27)), .06, 'Foot' + n)
        for dx in (-.08, -.027, .027, .08):
            add(ell(p, c + A(dx * s, -.075, .38), A(.04, .04, .05)), .02, 'Foot' + n)
    for c, r, ax, az, b in LOCKS:
        add(lockd(p, c, r, ax, az), .07, b)
    return out

def skin_mask(p):
    """1 — голая кожа (лицо, ладони, ступни). Край на лице неровный — шерсть заходит клоками."""
    x = np.abs(p[..., 0]); y = p[..., 1]; z = p[..., 2]
    jag = noise(p * A(30, 9, 30)) * .14
    face = sst(1.0, .86, np.linalg.norm((p - A(0, 1.955, .60)) / A(.150, .185, .15), axis=-1) + jag) * sst(.48, .56, z)
    face = np.maximum(face, sst(1.0, .80, np.linalg.norm((p - A(0, 2.10, .62)) / A(.175, .045, .08), axis=-1) + jag * .6) * sst(.54, .58, z))   # голые брови
    for s in (1, -1):                                                  # вокруг глаз — кожа
        face = np.maximum(face, sst(1.0, .75, np.linalg.norm((p - A(.10 * s, 2.05, .585)) / A(.078, .048, .07), axis=-1)) * sst(.50, .55, z))
    hand = np.zeros(p.shape[:-1])
    for s_ in (1, -1):                                                 # кожа только на самой кисти, не на клоках шерсти рядом
        hc = A(.775 * s_, .58, .15)
        hand = np.maximum(hand, sst(.68, .62, y) * sst(1.0, .9, np.linalg.norm((p - hc) / A(.13, .30, .20), axis=-1)))
    foot = sst(.115, .085, y)
    return np.clip(face + hand + foot, 0, 1)


def mouth_cut(p):
    """Объём, который занимает нижняя челюсть: из головы он вырезан."""
    return np.maximum(ell(p, A(0, 1.845, .63), A(.128, .080, .15)), p[..., 1] - MOUTH_Y)

def lids(p):
    """Веки: верхнее хмурое (к переносице ниже), нижнее — валик."""
    d = np.full(p.shape[:-1], 9.)
    x = np.abs(p[..., 0])
    for s in (1, -1):
        E = EYE_C * A(s, 1, 1)
        edge = E[1] + .004 + .32 * (x - .080)
        up = np.maximum(ell(p, E, A(EYE_R + .007, EYE_R + .006, EYE_R + .006)), edge - p[..., 1])
        lo = np.maximum(ell(p, E + A(0, -.002, 0), A(EYE_R + .005, EYE_R + .005, EYE_R + .004)), p[..., 1] - (E[1] - .019))
        d = np.minimum(d, np.minimum(up, lo))
    return d

def field(p, color=False):
    d = np.full(p.shape[:-1], 9.); P = parts(p)
    for di, k, b in P: d = smin(d, di, k)
    # глазницы — глубокие, под бровью; в них веки
    for s in (1, -1):
        d = -smin(-d, ell(p, EYE_C * A(s, 1, 1) + A(0, .002, .014), A(.046, .036, .042)), .012)
    d = smin(d, lids(p), .006)
    # ноздри — две глубокие дырки
    for s in (1, -1):
        d = -smin(-d, ell(p, A(.027 * s, 1.983, .694), A(.015, .010, .022)), .006)
    # место под челюсть
    d = -smin(-d, mouth_cut(p), .008)
    # клочья шерсти: вытянутые вниз неровности, на коже их нет
    fur = 1 - skin_mask(p)
    clump = noise(p * A(9, 3.0, 9)) * .9 + noise(p * A(20, 6, 20)) * .35        # мягкие пряди-волны, без «листиков»
    near_face = sst(1.6, 1.0, np.linalg.norm((p - A(0, 2.0, .58)) / A(.22, .24, .20), axis=-1))
    d = d - fur * (1 - near_face) * np.clip(clump, -.3, .45) * .035
    d = -smin(-d, p[..., 1] - .005, .01)            # ступни снизу плоские
    if not color: return d
    W = np.zeros(p.shape[:-1] + (len(BONES),))
    for di, k, b in P:
        W[..., BI[b]] = np.maximum(W[..., BI[b]], np.exp(-np.clip(di, -.03, 2) / (.03 if k >= .03 else .006)))
    return d, W

# нижняя челюсть: отдельная сеть на кости Jaw, сверху ковш рта с языком
def jaw_field(p):
    d = smin(ell(p, A(0, 1.866, .590), A(.124, .050, .092)), ell(p, A(0, 1.828, .605), A(.080, .038, .058)), .04)
    d = smin(d, ell(p, A(0, 1.875, .500), A(.115, .045, .09)), .04)          # к шарниру
    d = np.maximum(d, p[..., 1] - MOUTH_Y)                                    # верх ровно по линии рта
    d = -smin(-d, ell(p, A(0, 1.912, .585), A(.092, .030, .072)), .012)      # ковш
    d = smin(d, ell(p, A(0, 1.880, .575), A(.060, .014, .062)), .012)        # язык
    return d

def jaw_paint(p, N):
    x = np.abs(p[..., 0]); y = p[..., 1]
    C = np.tile(SKIN, p.shape[:-1] + (1,)) * (1 + noise(p * 90)[..., None] * .12)
    inner = sst(.92, .80, np.linalg.norm((p - A(0, 1.905, .585)) / A(.10, .04, .08), axis=-1))
    C = mix(C, LIP, sst(.30, .7, N[..., 1]) * sst(1.88, 1.895, y) * (1 - inner))         # губа сверху темнее
    C = mix(C, INNER, inner)
    C = mix(C, TONGUE, sst(1.0, .8, np.linalg.norm((p - A(0, 1.884, .575)) / A(.064, .02, .066), axis=-1)) * sst(.0, .5, N[..., 1]))
    kind = np.ones(p.shape[:-1])
    fur = sst(1.835, 1.80, y) * sst(.6, .54, p[..., 2] + .0 * x)          # под челюстью — борода
    C = mix(C, FUR_D * 1.1, fur); kind = kind * (1 - fur)
    return np.clip(C, 0, 1), kind

def paint(p, N):
    x = np.abs(p[..., 0]); y = p[..., 1]; z = p[..., 2]; ny = N[..., 1]
    C = np.tile(FUR, p.shape[:-1] + (1,)); kind = np.zeros(p.shape[:-1])
    n1 = noise(p * A(14, 4, 14)); n2 = noise(p * 3.0)
    C = C * (1 + n1[..., None] * .18 + n2[..., None] * .10)              # пряди светлее/темнее
    C = mix(C, FUR_D, np.clip(.55 * sst(-.1, -.7, ny) + .25 * sst(1.0, .2, y), 0, 1))   # снизу и к ногам темнее
    C = mix(C, DIRT, .45 * sst(.55, .1, y))                                # грязь на голенях
    C = mix(C, FUR_D, .35 * sst(.25, .45, x) * sst(.25, -.3, N[..., 0] * np.sign(p[..., 0])) * sst(.5, 1.6, y))   # подмышки, внутренняя сторона
    sk = skin_mask(p)
    S = np.tile(SKIN, p.shape[:-1] + (1,)) * (1 + noise(p * 90)[..., None] * .12 + noise(p * 12)[..., None] * .05)
    q = np.stack([x, y, z], -1)
    def line(m, w): return sst(w, w * .25, m)
    crease = np.zeros(p.shape[:-1])
    # морщины: складки между бровей, поперёк переносицы, носогубные, под глазами
    crease = np.maximum(crease, .55 * line(np.abs(x - .016), .011) * sst(2.045, 2.07, y) * sst(2.11, 2.085, y))
    t = np.clip((y - 1.985) / (1.885 - 1.985), 0, 1)
    nl = np.abs(x - (.058 + t * .055 + .02 * np.sin(t * np.pi)))
    crease = np.maximum(crease, .6 * line(nl, .013) * sst(1.995, 1.975, y) * sst(1.90, 1.92, y))
    for yy in (2.020, 2.008):
        crease = np.maximum(crease, .35 * line(np.abs(y - yy + 1.2 * (x - .085) ** 2), .008) * sst(.15, .12, x) * sst(.04, .055, x))
    # рот: тёмная линия между губой и челюстью, уголки опущены
    cav = sst(.006, .001, np.abs(mouth_cut(p))) * sst(.46, .50, z)
    pal = cav * sst(-.2, -.6, ny)
    S = mix(S, SKIN * .45, crease * .85)
    S = mix(S, INNER, cav)
    S = mix(S, GUM, pal)
    S = mix(S, LIP, .6 * sst(MOUTH_Y + .022, MOUTH_Y + .006, y) * sst(.11, .08, x) * sst(-.3, .2, N[..., 2] + 0 * y))
    for s in (1, -1):                                                   # тени в глазницах
        e = sst(1.35, .55, np.linalg.norm((p - EYE_C * A(s, 1, 1)) / A(.065, .045, .05), axis=-1))
        S = mix(S, SKIN * .25, e * .9)
        nn = sst(1.2, .5, np.linalg.norm((p - A(.031 * s, 1.984, .690)) / A(.016, .012, .02), axis=-1))
        S = mix(S, A(.04, .03, .05), nn)
    S = mix(S, SKIN * 1.25, .35 * sst(.2, .8, N[..., 1]) * sst(2.07, 2.1, y))       # верх бровей светлее
    C = mix(C, S, sk); kind = np.maximum(kind, sk)
    return np.clip(C, 0, 1), kind

# ---- поверхностная сеть (как в make_deer.py) ----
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

SURF = {0: [], 1: []}
def put(surf, V, N, C, kind, W, T, UV=None):
    if np.isscalar(kind): kind = np.full(len(V), float(kind))
    if isinstance(W, str): w = np.zeros((len(V), len(BONES))); w[:, BI[W]] = 1; W = w
    C = np.broadcast_to(C, (len(V), 3))
    SURF[surf].append((V, N, np.column_stack([C, kind]), W, T, np.zeros((len(V), 2)) if UV is None else UV))

# лицо лепится мелкой сеткой в коробке FB; грубое тело там чуть утоплено и прячется под ним
FB0, FB1 = A(-.215, 1.775, .40), A(.215, 2.245, .76)
# мелкой сеткой: лицо и обе кисти; грубое тело внутри этих коробок чуть утоплено и прячется под ними
BOXES = [('лицо', FB0, FB1, .0052)]
for s_ in (1, -1):
    x0, x1 = sorted((.60 * s_, .97 * s_))
    BOXES.append(('кисть', A(x0, .33, -.03), A(x1, .82, .34), .0048))
def in_box(p, B0, B1, m=.035):
    w = np.ones(p.shape[:-1])
    for k in range(3):
        w = w * sst(B0[k] + .004, B0[k] + m, p[..., k]) * sst(B1[k] - .004, B1[k] - m, p[..., k])
    return w
def sunk(p): return sum(in_box(p, B0, B1) for _, B0, B1, _h in BOXES)
V, N, T = mesh_of(lambda p: field(p) + .014 * sunk(p), A(-1.05, -.02, -.62), A(1.05, 2.42, .86), .0165)
_, W = field(V, True)
C, kind = paint(V, N)
put(0, V, N, C, kind, W, T)
print('тело', len(V), 'вершин', len(T), 'треугольников')
for nm, B0, B1, h in BOXES:
    V, N, T = mesh_of(lambda p: field(p), B0, B1, h)
    _, W = field(V, True)
    C, kind = paint(V, N)
    put(0, V, N, C, kind, W, T)
    print(nm, len(V), 'вершин', len(T), 'треугольников')
V, N, T = mesh_of(jaw_field, A(-.16, 1.76, .38), A(.16, 1.93, .72), .0045)
C, kind = jaw_paint(V, N)
put(0, V, N, C, kind, 'Jaw', T)
print('челюсть', len(V), 'вершин', len(T), 'треугольников')


# конус-шип: клык или коготь (основание a, кончик b), чуть изогнут
def spike(a, b, r, bend, col, bone, seg=14, m=10, flat=1.0, col0=None):
    """Клык/коготь/зуб: изогнутый конус, сечение можно сплющить (flat), цвет от корня (col0) к кончику (col)."""
    a = np.array(a, float); b = np.array(b, float); ax = b - a; L = np.linalg.norm(ax); t0 = ax / L
    e1 = np.cross(t0, A(.31, .17, .93)); e1 /= np.linalg.norm(e1); e2 = np.cross(t0, e1)
    if abs(t0[1]) > .5:                      # для зубов: плоская сторона смотрит вперёд
        e1 = np.cross(t0, A(0, 0, 1)); e1 /= np.linalg.norm(e1); e2 = np.cross(t0, e1)
    col0 = col if col0 is None else col0
    Vv, Nn, Cc = [], [], []
    prev = a
    for i in range(m):
        f = i / (m - 1); c = a + ax * f + bend * (f * f) * L
        tg = c - prev if i else ax; tg = tg / (np.linalg.norm(tg) + 1e-9); prev = c
        rr = r * (1 - f ** 1.6) ** .7 + .0006
        for j in range(seg):
            an = 2 * np.pi * j / seg
            nn = np.cos(an) * e1 + np.sin(an) * e2 * flat
            Vv.append(c + (np.cos(an) * e1 + np.sin(an) * e2 * flat) * rr)
            Nn.append(np.cos(an) * e1 / 1 + np.sin(an) * e2 / max(flat, .3) + tg * .25)
            Cc.append(col0 + (col - col0) * min(1, f * 1.6))
    Vv.append(b + bend * L); Nn.append(t0); Cc.append(col)
    t = []
    for i in range(m - 1):
        for j in range(seg):
            p0, p1 = i * seg + j, i * seg + (j + 1) % seg
            t += [[p0, p1, p0 + seg], [p1, p1 + seg, p0 + seg]]
    for j in range(seg): t.append([(m - 1) * seg + j, (m - 1) * seg + (j + 1) % seg, m * seg])
    Nn = np.array(Nn); Nn /= np.linalg.norm(Nn, axis=1)[:, None]
    put(0, np.array(Vv), Nn, np.array(Cc), 2, bone, np.array(t))

ROOT = A(.62, .55, .38)
# зубы сверху (на голове): резцы и клыки, висят из-под губы
for x in (.012, .034):
    for s in (1, -1):
        z = .628 - 2.4 * x * x
        spike((x * s, MOUTH_Y + .010, z + .010), (x * s, MOUTH_Y - .016, z + .014), .0085, A(0, 0, 0), FANG, 'Head', 10, 6, .55, ROOT)
for s in (1, -1):
    spike((.056 * s, MOUTH_Y + .014, .622), (.053 * s, MOUTH_Y - .036, .632), .012, A(0, 0, .03), FANG, 'Head', 12, 8, .8, ROOT)
# зубы снизу (на челюсти): резцы и два бивня, бивни поверх верхней губы
for x in (.014, .036):
    for s in (1, -1):
        z = .640 - 2.4 * x * x
        spike((x * s, MOUTH_Y - .014, z), (x * s, MOUTH_Y + .006, z - .001), .0072, A(0, 0, 0), FANG, 'Jaw', 10, 6, .55, ROOT)
for s, n in ((1, '.L'), (-1, '.R')):
    # нижние клыки торчат вверх поверх губы
    spike((.064 * s, 1.874, .652), (.066 * s, 1.962, .690), .019, A(.10 * s, 0, .12), FANG, 'Jaw', 16, 12, .85, ROOT)
    for nm in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
        K, M, T, r = FINGERS[nm + n]
        dv = (T - M) / np.linalg.norm(T - M)
        out = A(s, 0, 0) if nm != 'Thumb' else A(.3 * s, 0, .9)       # коготь растёт с тыльной стороны
        spike(T - dv * r * 1.1 + out * r * .35, T + dv * .036 + out * .002, r * .72, -out * .25 + dv * 0, CLAW, nm + '2' + n, 10, 7, .75, A(.20, .18, .19))
    c = BP['Foot' + n]
    for dx in (-.08, -.027, .027, .08):
        t0 = c + A(dx * s, -.075, .41)
        spike(t0, t0 + A(0, -.03, .07), .02, A(0, -.2, 0), CLAW, 'Foot' + n, 10, 7)

# глаза: маленькие, глубоко сидят; в UV — куда смотрит (x наружу, y вверх), рисует yeti_eye
for s in (1, -1):
    R = roty(.45 * s)
    th = np.linspace(0, np.pi, 13); ph = np.linspace(0, 2 * np.pi, 24, endpoint=False)
    d = np.array([[np.sin(t) * np.cos(f), np.sin(t) * np.sin(f), np.cos(t)] for t in th for f in ph])
    rr = A(EYE_R, EYE_R, EYE_R)
    pos = d * rr; nn = d / rr; nn /= np.linalg.norm(nn, axis=1)[:, None]
    t = []
    for i in range(12):
        for j in range(24):
            a, c2 = i * 24 + j, i * 24 + (j + 1) % 24
            t += [[a, c2, a + 24], [c2, c2 + 24, a + 24]]
    UV = np.stack([d[:, 0] * s, d[:, 1]], -1) * np.where(d[:, 2:3] < 0, 2.0 - np.hypot(d[:, 0], d[:, 1])[:, None], 1)
    put(1, pos @ R.T + EYE_C * A(s, 1, 1), nn @ R.T, A(0, 0, 0), 0 if s > 0 else 1, 'Head', np.array(t), UV)

def fix(V, N, T):
    a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
    s = np.einsum('ij,ij->i', np.cross(b - a, c - a), N[T[:, 0]] + N[T[:, 1]] + N[T[:, 2]])
    T = T.copy(); T[s > 0] = T[s > 0][:, [0, 2, 1]]; return T

p = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'yeti.bin')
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
