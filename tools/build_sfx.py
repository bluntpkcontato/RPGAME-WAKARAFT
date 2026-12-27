"""Monta os efeitos sonoros do jogo (mecânicas; as músicas não passam por aqui).

Cada som é feito de camadas: gravações CC0 + reforços sintetizados (grave, sopro, brilho).
Sai mono, com o silêncio do começo cortado (o som bate junto com o golpe) e no volume da
sua família. Escreve assets/audio/sfx/<chave>_<n>.ogg e scripts/game/sfx_library.gd.

    python tools/build_sfx.py [prefixo ...]     # sem nada: refaz tudo

Fontes: ../SONUDESIGENR/PACOTES_CC0 (créditos em CREDITOS.md de lá) e assets/audio/packs.
"""
import glob, os, re, sys, zlib
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, resample_poly

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
CC0 = os.environ.get("SFX_SRC", os.path.join(os.path.dirname(GAME), "SONUDESIGENR", "PACOTES_CC0"))
PACKS = os.path.join(GAME, "assets", "audio", "packs")
OUT = os.path.join(GAME, "assets", "audio", "sfx")
rng = np.random.default_rng(1)
used = set()


# --- Ferramentas -------------------------------------------------------------------------
def filt(x, kind, hz):
    return sosfilt(butter(2, min(hz, SR * 0.45), kind, fs=SR, output="sos"), x)


def trim(x, db=-38.0):
    peak = np.abs(x).max()
    if peak < 1e-5:
        return x[:1]
    loud = np.flatnonzero(np.abs(x) > peak * 10 ** (db / 20))
    return x[max(loud[0] - 40, 0): loud[-1] + int(0.03 * SR)]


_cache = {}


def load(path):
    if path not in _cache:
        x, sr = sf.read(path, always_2d=True, dtype="float64")
        x = x.mean(axis=1)
        if sr != SR:
            g = np.gcd(sr, SR)
            x = resample_poly(x, SR // g, sr // g)
        x = trim(x)
        _cache[path] = x / max(np.abs(x).max(), 1e-6)
    used.add(path)
    return _cache[path]


def find(pattern):
    found = []
    for part in pattern.split("|"):
        base = PACKS if part.startswith("@") else CC0
        found += sorted(f for f in glob.glob(os.path.join(base, part.lstrip("@")))
                        if f.lower().endswith((".wav", ".ogg", ".flac", ".mp3")))
    if not found:
        raise SystemExit("sem arquivo: " + pattern)
    return found


def pitch(x, semis):
    if abs(semis) < 0.01:
        return x
    r = 2 ** (semis / 12)
    return np.interp(np.arange(0, len(x) - 1, r), np.arange(len(x)), x)


def tt(sec):
    return np.arange(int(sec * SR)) / SR


# --- Sintetizados -------------------------------------------------------------------------
def sub(sec=0.35, a=120, b=42, hard=1.6):          # o "808": grave que cai
    t = tt(sec)
    f = b + (a - b) * np.exp(-t * 26)
    return np.tanh(hard * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 4.2 / sec)) * np.minimum(t * 700, 1)


def click(sec=0.03, hz=3500):
    t = tt(sec)
    return filt(rng.standard_normal(len(t)), "high", hz) * np.exp(-t * 160)


def air(sec=0.3, a=500, b=2600, top=0.4):          # sopro que sobe e desce
    t = tt(sec)
    n = rng.standard_normal(len(t))
    u = t / sec
    shape = np.where(u < top, (u / top) ** 2, ((1 - u) / (1 - top)) ** 1.6)
    out, step = np.zeros(len(t)), 256
    low = band = 0.0
    f = a + (b - a) * shape
    for i in range(len(t)):
        k = 2 * np.sin(np.pi * min(f[i], 9000) / SR)
        low += k * band
        band += k * (n[i] - low - 0.7 * band)
        out[i] = band
    return out / max(np.abs(out).max(), 1e-6) * shape


def shimmer(sec=0.9, base=1800, n=9, fall=5.0, spread=0.12):   # brilho de sininhos
    t = tt(sec)
    out = np.zeros(len(t))
    for i in range(n):
        f = base * (1 + 0.41 * i) * rng.uniform(0.97, 1.03)
        at = rng.uniform(0, spread)
        u = np.maximum(t - at, 0)
        out += (t >= at) * np.sin(2 * np.pi * f * u) * np.exp(-u * fall * (1 + 0.25 * i)) / (1 + 0.5 * i)
    return out


def crackle(sec=0.6, per=60, hz=2200, fall=3.0):
    t = tt(sec)
    out = np.zeros(len(t))
    for at in rng.uniform(0, sec * 0.95, int(per * sec)):
        i = int(at * SR)
        m = min(rng.integers(60, 500), len(t) - i)
        out[i:i + m] += rng.standard_normal(m) * np.exp(-np.arange(m) / (m * 0.2)) * rng.uniform(0.2, 1)
    return filt(out, "high", hz) * np.exp(-t * fall)


def buzz(sec=0.35, hz=95, fall=6.0):                 # arco elétrico
    t = tt(sec)
    w = np.cumsum(hz * (1 + 0.25 * np.sign(np.sin(2 * np.pi * 31 * t))) + rng.normal(0, 60, len(t)))
    s = np.sign(np.sin(2 * np.pi * w / SR)) * rng.uniform(0.3, 1, len(t))
    return filt(s, "high", 1100) * np.exp(-t * fall)


def rumble(sec=0.9, hz=160, fall=3.5):
    t = tt(sec)
    return filt(filt(rng.standard_normal(len(t)), "low", hz), "low", hz * 1.5) * np.exp(-t * fall) * np.minimum(t * 60, 1)


def tone(notes, step=0.09, sec=0.7, fall=6.0, soft=True):      # acorde/arpejo de sino de madeira
    out = np.zeros(int((step * len(notes) + sec) * SR))
    for i, m in enumerate(notes):
        f = 440 * 2 ** ((m - 69) / 12)
        t = tt(sec)
        s = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2.01 * f * t) * np.exp(-t * 7) \
            + 0.18 * np.sin(2 * np.pi * 3.98 * f * t) * np.exp(-t * 14)
        s *= np.exp(-t * fall) * np.minimum(t * (180 if soft else 900), 1)
        a = int(i * step * SR)
        out[a:a + len(s)] += s
    return out


def twang(sec=0.22, hz=170):
    t = tt(sec)
    return np.sin(2 * np.pi * np.cumsum(hz * (1 + 0.5 * np.exp(-t * 40))) / SR) * np.exp(-t * 22) \
        + 0.4 * filt(rng.standard_normal(len(t)), "high", 1800) * np.exp(-t * 60)


# água e bichos do mar
def bubbles(sec=0.6, per=40, lo=350, hi=1500, fall=3.0):      # bolhas: cada uma é um pio curto que sobe
    t = tt(sec)
    out = np.zeros(len(t))
    for at in rng.uniform(0, sec * 0.85, max(int(per * sec), 1)):
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        u = tt(min(0.09, sec - at))
        i = int(at * SR)
        x = np.sin(2 * np.pi * (f * u + f * 2.2 * u * u)) * np.exp(-u * (20 + f * 0.035)) * np.minimum(u * 900, 1)
        x = x[:len(t) - i]
        out[i:i + len(x)] += x * rng.uniform(0.15, 1) * (500 / f) ** 0.4
    return out * np.exp(-t * fall)


def surf(sec=1.2, lo=250, hi=3200, top=0.12, fall=3.5):       # água branca: sobe rápido e desmancha
    t = tt(sec)
    x = filt(filt(rng.standard_normal(len(t)), "high", lo), "low", hi)
    grain = 1 + 0.5 * filt(rng.standard_normal(len(t)), "low", 28) * 25
    return x * np.clip(grain, 0.2, 2.5) * np.minimum(t / top, 1) ** 1.5 * np.exp(-np.maximum(t - top, 0) * fall)


def gullcry(times=1, base=880, sec=0.36, gap=0.3):            # "quiá": sobe de estalo, segura e cai, voz rachada
    out = np.zeros(int((gap * times + sec + 0.1) * SR))
    at = 0.0
    for k in range(times):
        d = sec * rng.uniform(0.85, 1.15) * (1.25 if k == 0 and times > 1 else 1)
        t = tt(d)
        u = t / d
        f = base * rng.uniform(0.96, 1.05) * (0.78 + 0.62 * np.minimum(u / 0.16, 1) ** 0.7 - 0.52 * np.maximum(u - 0.3, 0) ** 1.2)
        f *= 1 + 0.012 * np.sin(2 * np.pi * 38 * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        x = sum(np.sin(h * ph) * np.exp(-((h * f - 2500) / 1500) ** 2) for h in range(1, 8)) + 0.25 * np.sin(ph)
        x *= 1 + 0.35 * filt(rng.standard_normal(len(t)), "low", 90) * 12
        x += 0.10 * filt(rng.standard_normal(len(t)), "high", 1800)
        x *= np.minimum(t / 0.018, 1) * np.clip((1 - u) / 0.4, 0, 1) ** 0.8 * (1 - 0.06 * k)
        i = int(at * SR)
        out[i:i + len(x)] += x[:len(out) - i]
        at += gap * rng.uniform(0.9, 1.08)
    return out


def whistle(sec=0.7, lo=3600, hi=8200, turns=1.5):            # assobio de golfinho: um seno que desenha curvas
    t = tt(sec)
    u = t / sec
    shape = 0.5 - 0.5 * np.cos(2 * np.pi * turns * u + rng.uniform(-0.5, 0.5))
    f = (lo + (hi - lo) * shape * (0.75 + 0.25 * u)) * rng.uniform(0.88, 1.12)      # tom varia aqui: reamostrar sujaria o agudo
    ph = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(ph) + 0.10 * np.sin(2 * ph)) * np.sin(np.pi * u) ** 0.5


def clicks(sec=0.5, slow=35, fast=170, hz=4200):              # trem de estalos que acelera (golfinho)
    t = tt(sec)
    rate = slow + (fast - slow) * (t / sec) ** 1.6
    beat = np.diff(np.floor(np.cumsum(rate) / SR), prepend=0) > 0
    u = tt(0.006)
    tick = np.sin(2 * np.pi * hz * u) * np.exp(-u * 900)
    return np.convolve(beat.astype(float), tick)[:len(t)] * np.sin(np.pi * t / sec) ** 0.4


def moan(sec=2.6, notes=(210, 340, 260), rough=0.0):          # canto de baleia: gemido longo que escorrega
    t = tt(sec)
    f = np.interp(t / sec, np.linspace(0, 1, len(notes)), notes) * rng.uniform(0.88, 1.12) * (1 + 0.01 * np.sin(2 * np.pi * 3.2 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.22 * np.sin(3 * ph) + 0.1 * np.sin(5 * ph)) * np.sin(np.pi * t / sec) ** 0.8


SYNTH = {k: v for k, v in globals().items() if k in
         "sub click air shimmer crackle buzz rumble tone twang bubbles surf gullcry whistle clicks moan".split()}


# --- Mistura -------------------------------------------------------------------------------
def loudness(x):
    """RMS da janela de 80 ms mais forte, já descontando o grave que o ouvido quase não ouve."""
    y = filt(x, "high", 150)
    w = int(0.08 * SR)
    p = np.convolve(y * y, np.ones(w) / w, "same") if len(y) > w else np.array([np.mean(y * y)])
    return 10 * np.log10(max(p.max(), 1e-12))


def L(src, g=0.0, p=0.0, j=1.0, at=0.0, lp=0, hp=0, cut=0.0, att=0.0, rev=False, **kw):
    return dict(src=src, g=g, p=p, j=j, at=at, lp=lp, hp=hp, cut=cut, att=att, rev=rev, kw=kw)


def render(key, spec):
    global rng
    n, level, layers = spec[0], spec[1], spec[2:]
    for v in range(n):
        rng = np.random.default_rng(zlib.crc32(("%s%d" % (key, v)).encode()))
        parts = []
        for layer in layers:
            if layer["src"] in SYNTH:
                x = SYNTH[layer["src"]](**layer["kw"])
                x = x / max(np.abs(x).max(), 1e-6)
            else:
                files = find(layer["src"])
                x = load(files[v % len(files)])
            x = pitch(x, layer["p"] + rng.uniform(-layer["j"], layer["j"]))
            if layer["rev"]:
                x = x[::-1]
            if layer["hp"]:
                x = filt(x, "high", layer["hp"])
            if layer["lp"]:
                x = filt(x, "low", layer["lp"])
            if layer["cut"]:
                x = x[: int(layer["cut"] * SR)].copy()
                m = max(int(len(x) * 0.35), 1)
                x[-m:] *= np.linspace(1, 0, m) ** 1.5
            if layer["att"]:
                m = min(int(layer["att"] * SR), len(x))
                x = x.copy()
                x[:m] *= np.linspace(0, 1, m)
            x = x / max(np.abs(x).max(), 1e-6) * 10 ** (layer["g"] / 20)
            parts.append((int(layer["at"] * SR), x))
        mix = np.zeros(max(a + len(x) for a, x in parts))
        for a, x in parts:
            mix[a:a + len(x)] += x
        # sem reforço grave, o que sobra lá embaixo é ronco de microfone
        deep = any(layer["src"] in ("sub", "rumble") for layer in layers) or key.startswith(("mob_", "voice_"))
        mix = trim(filt(mix, "high", 32 if deep else 170), -46)
        mix = mix * 10 ** ((level - loudness(mix)) / 20)
        # grave no máximo 3 dB acima do corpo do som: pesa sem embolar nem estourar
        low = filt(mix, "low", 150)
        w = int(0.08 * SR)
        power = np.convolve(low * low, np.ones(w) / w, "same").max() if len(low) > w else np.mean(low * low)
        over = 10 * np.log10(max(power, 1e-12)) - (level + 3)
        if over > 0:
            mix = mix - low * (1 - 10 ** (-over / 20))
        mix = np.where(np.abs(mix) > 0.6, np.sign(mix) * (0.6 + 0.34 * np.tanh((np.abs(mix) - 0.6) / 0.34)), mix)
        m = min(int(0.02 * SR), len(mix))
        mix[-m:] *= np.linspace(1, 0, m)
        sf.write(os.path.join(OUT, "%s_%d.ogg" % (key, v + 1)), mix, SR, format="OGG", subtype="VORBIS")


from sfx_recipes import RECIPES  # noqa: E402


def work(job):
    render(*job)
    return set(used)


def main():
    only = sys.argv[1:]
    os.makedirs(OUT, exist_ok=True)
    recipes = RECIPES(L)
    jobs = []
    for key, spec in recipes.items():
        if only and not any(key.startswith(o) for o in only):
            continue
        for old in glob.glob(os.path.join(OUT, key + "_*.ogg")):
            if re.fullmatch(re.escape(key) + r"_\d+\.ogg", os.path.basename(old)):
                os.remove(old)
        jobs.append((key, spec))
    with ProcessPoolExecutor(6) as pool:
        for files in pool.map(work, jobs):
            used.update(files)
    with open(os.path.join(GAME, "scripts", "game", "sfx_library.gd"), "w", encoding="utf-8", newline="\n") as f:
        f.write("extends RefCounted\n## Gerado por tools/build_sfx.py: quantas versões cada som tem em assets/audio/sfx.\n\nconst TAKES := {\n")
        for key in sorted(recipes):
            f.write('\t"%s": %d,\n' % (key, recipes[key][0]))
        f.write("}\n")
    if os.environ.get("SFX_USED"):
        open(os.environ["SFX_USED"], "w", encoding="utf-8").write("\n".join(sorted(used)))
    print(len(recipes), "sons,", sum(r[0] for r in recipes.values()), "arquivos")


if __name__ == "__main__":
    main()
