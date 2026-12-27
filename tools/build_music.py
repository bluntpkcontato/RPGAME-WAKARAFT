"""Músicas originais dos lugares que não tinham a sua (mar, mar à noite, brejo, neve e caverna) e da luta com os dragões.

    python tools/build_music.py [nome ...]     # sem nada: refaz tudo

Escreve assets/audio/custom/music/<nome>.ogg em laço perfeito (a cauda do eco volta no começo).
Para trocar por uma gravação, é só pôr outro arquivo e mudar MUSIC_TRACKS em sound_manager.gd.
"""
import os, sys, zlib
from concurrent.futures import ProcessPoolExecutor
import numpy as np
import soundfile as sf
from scipy.signal import butter, lfilter, sosfilt

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio", "custom", "music")
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name):
    n = NOTE[name[0]] + (1 if "#" in name else -1 if "b" in name else 0)
    return n + 12 * (int(name[-1]) + 1)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def filt(x, kind, f):
    return sosfilt(butter(2, f, kind, fs=SR, output="sos"), x)


# --- Instrumentos ------------------------------------------------------------------------
def pluck(rng, m, sec, soft=0.5):
    """Harpa/alaúde: corda dedilhada (Karplus-Strong)."""
    f = hz(m)
    n = int(sec * SR)
    size = SR / f - 0.5
    whole = int(size)
    frac = size - whole
    burst = np.zeros(n)
    kick = rng.uniform(-1, 1, whole)
    k = max(int(1 + soft * 7), 1)
    burst[:whole] = np.convolve(kick, np.ones(k) / k, "same")
    keep = 0.5 ** (1 / (f * (1.1 + 90 / f)))
    den = np.zeros(whole + 3)
    den[0] = 1
    a, b = keep * 0.5, keep * 0.5
    den[whole] -= a * (1 - frac)
    den[whole + 1] -= a * frac + b * (1 - frac)
    den[whole + 2] -= b * frac
    x = lfilter([1.0], den, burst)
    x *= np.minimum((n - np.arange(n)) / (0.08 * SR), 1)
    return x / max(np.abs(x).max(), 1e-6)


def flute(rng, m, sec, breath=0.05):
    """Flauta de madeira: quase seno, sopro e vibrato que entra depois."""
    n = int((sec + 0.18) * SR)
    t = np.arange(n) / SR
    vib = 0.0045 * np.sin(2 * np.pi * 4.9 * t + rng.uniform(0, 6)) * np.clip((t - 0.25) * 2.2, 0, 1)
    slide = -0.012 * np.exp(-t * 26)
    ph = 2 * np.pi * np.cumsum(hz(m) * (1 + vib + slide)) / SR
    x = np.sin(ph) + 0.24 * np.sin(2 * ph) + 0.10 * np.sin(3 * ph) + 0.03 * np.sin(4 * ph)
    air = filt(rng.standard_normal(n), "band", [hz(m) * 0.9, min(hz(m) * 3.2, 15000)])
    env = np.minimum(t / 0.07, 1) * np.clip((sec + 0.18 - t) / 0.18, 0, 1) * (0.86 + 0.14 * np.minimum(t * 2, 1))
    return (x + breath * air * 3) * env / 1.35


def pad(rng, m, sec, bright=900):
    """Cordas suaves: três serras desafinadas, bem filtradas, com entrada e saída longas."""
    fade = min(1.4, sec * 0.4)
    n = int((sec + fade) * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for cents in (-7, 0.5, 6):
        f = hz(m) * 2 ** (cents / 1200)
        for h in range(1, max(2, min(16, int(5000 / f)))):
            x += np.sin(2 * np.pi * f * h * t + rng.uniform(0, 6.28)) / h
    x = filt(x, "low", bright)
    return x * np.minimum(t / fade, 1) * np.clip((sec + fade - t) / fade, 0, 1) / 3.2


def bell(rng, m, sec, dark=0.0):
    """Celesta/kalimba (dark=1 puxa para madeira)."""
    n = int(sec * SR)
    t = np.arange(n) / SR
    f = hz(m)
    parts = [(1, 1, 2.2), (2.0, 0.28, 4.5), (3.98, 0.3, 9), (6.9, 0.1, 18)] if dark < 0.5 else [(1, 1, 5.5), (3.93, 0.32, 17), (9.2, 0.1, 40)]
    x = sum(g * np.sin(2 * np.pi * f * k * t) * np.exp(-t * d) for k, g, d in parts if f * k < 16000)
    return x * np.minimum(t * 600, 1) * np.minimum((sec - t) * 12, 1)


def drum(rng, kind):
    """Tambor de mão, chocalho e bumbo de couro."""
    if kind == "shaker":
        t = np.arange(int(0.11 * SR)) / SR
        return filt(rng.standard_normal(len(t)), "high", 5200) * np.sin(np.pi * t / 0.11) ** 1.5 * 0.4
    a, b, fall, sec = {"low": (118, 62, 9, 0.5), "mid": (235, 165, 17, 0.3), "deep": (82, 41, 5, 0.9)}[kind]
    t = np.arange(int(sec * SR)) / SR
    x = np.sin(2 * np.pi * np.cumsum(b + (a - b) * np.exp(-t * 30)) / SR) * np.exp(-t * fall)
    return x + 0.12 * filt(rng.standard_normal(len(t)), "low", 1800) * np.exp(-t * 45)


def horn(rng, m, sec, push=1.0):
    """Trompas em coro: serras que abrem no ataque e escurecem na sustentação."""
    n = int((sec + 0.12) * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for cents in (-7, 0, 6):
        f = hz(m + cents / 100)
        for k in range(1, 15):
            if f * k < 6000:
                fall = np.exp(-t * 0.55 * k) * 0.55 + 0.45 * np.exp(-0.22 * k)
                x += np.sin(2 * np.pi * f * k * t + rng.uniform(0, 6)) / k ** 1.15 * (fall if k > 2 else 1) * push
    env = np.minimum(t / 0.045, 1) * np.minimum((n - np.arange(n)) / (0.12 * SR), 1)
    return np.tanh(x / max(np.abs(x).max(), 1e-6) * 1.4) * env


def bow(rng, m, sec):
    """Arco curto nas cordas graves: raspado, seco, para o ostinato."""
    n = int((sec + 0.05) * SR)
    t = np.arange(n) / SR
    x = sum(2 * ((hz(m + c / 100) * t + rng.uniform()) % 1) - 1 for c in (-6, 0, 7))
    x = filt(x, "low", 1500) + 0.12 * filt(rng.standard_normal(n), "low", 2600)
    env = np.minimum(t / 0.012, 1) * np.exp(-t * 3.2) * np.minimum((n - np.arange(n)) / (0.04 * SR), 1)
    x *= env
    return x / max(np.abs(x).max(), 1e-6)


VOICE = {"pluck": pluck, "flute": flute, "pad": pad, "bell": bell, "horn": horn, "bow": bow}


class Song:
    def __init__(self, name, beats, bpm):
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.name = name
        self.beat = 60.0 / bpm
        self.n = int(round(beats * self.beat * SR))
        self.dry = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))

    def _put(self, x, at, db, pan, wet):
        i = (np.arange(len(x)) + int(at * SR)) % self.n
        g = 10 ** (db / 20)
        for c, side in enumerate((np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))):
            y = x * g * side
            np.add.at(self.dry[:, c], i, y)
            np.add.at(self.send[:, c], i, y * wet)

    def play(self, voice, note, beat, length, db, pan=0.0, wet=0.4, ring=0.0, loose=0.012, **kw):
        m = midi(note) if isinstance(note, str) else note
        x = VOICE[voice](self.rng, m, length * self.beat + ring, **kw)
        self._put(x, max(beat * self.beat + self.rng.uniform(0, loose), 0), db + self.rng.uniform(-1.3, 0.7), pan, wet)

    def hit(self, kind, beat, db, pan=0.0, wet=0.25):
        self._put(drum(self.rng, kind), beat * self.beat + self.rng.uniform(0, 0.008), db + self.rng.uniform(-1.5, 0.8), pan, wet)

    def save(self, room=2.4, wet_db=-7.0, tone=5200, lufs=-18.0):
        """Eco em círculo: a cauda do fim entra no começo e o laço não tem emenda."""
        m = int(room * 1.6 * SR)
        t = np.arange(m) / SR
        mix = self.dry.copy()
        for c in range(2):
            ir = self.rng.standard_normal(m) * np.exp(-t * 6.9 / room) * np.minimum(t / 0.018, 1)
            ir = filt(filt(ir, "low", tone), "high", 190)
            ir /= np.sqrt(np.sum(ir * ir))
            ring = np.zeros(self.n)
            np.add.at(ring, np.arange(m) % self.n, ir)
            wet = np.fft.irfft(np.fft.rfft(self.send[:, c]) * np.fft.rfft(ring), self.n)
            mix[:, c] += wet * 10 ** (wet_db / 20) * 2
        f = np.fft.rfftfreq(self.n, 1 / SR)
        cut = 1 / np.sqrt(1 + (34 / np.maximum(f, 0.1)) ** 6)
        for c in range(2):
            mix[:, c] = np.fft.irfft(np.fft.rfft(mix[:, c]) * cut, self.n)
        mix *= 10 ** ((lufs - loudness(mix)) / 20)
        mix = np.where(np.abs(mix) > 0.65, np.sign(mix) * (0.65 + 0.24 * np.tanh((np.abs(mix) - 0.65) / 0.24)), mix)
        with sf.SoundFile(os.path.join(OUT, self.name + ".ogg"), "w", SR, 2, format="OGG", subtype="VORBIS") as out:
            for i in range(0, self.n, 65536):
                out.write(mix[i:i + 65536])


def loudness(x):
    """LUFS aproximado (grave descontado, agudo realçado, sem os trechos quase mudos)."""
    y = np.stack([filt(x[:, c], "high", 60) + 0.45 * filt(x[:, c], "high", 1700) for c in range(2)], axis=1)
    w = int(0.4 * SR)
    p = np.array([np.sum(np.mean(y[i:i + w] ** 2, axis=0)) for i in range(0, len(y) - w, w // 2)])
    p = p[p > p.max() * 1e-3]
    p = p[p > p.mean() * 0.1]
    return -0.691 + 10 * np.log10(p.mean())


def chord(names):
    return names.split()


# --- As músicas --------------------------------------------------------------------------
# Mar: balanço de barco em 6/8, ré maior com o dó natural dos marinheiros.
SEA_CHORDS = ["D3 A3 D4 F#4", "D3 A3 D4 F#4", "G2 D3 B3 D4", "D3 A3 D4 F#4", "C3 G3 C4 E4", "G2 D3 B3 D4", "A2 E3 A3 C#4", "A2 E3 A3 D4",
              "B2 F#3 B3 D4", "G2 D3 B3 D4", "D3 A3 D4 F#4", "A2 E3 A3 C#4", "G2 D3 B3 D4", "C3 G3 C4 E4", "D3 A3 D4 F#4", "D3 A3 D4 F#4"]
SEA_TUNE = [  # compasso, tempo (colcheias), nota, duração
    (0, 0, "A4", 2), (0, 2, "D5", 1), (0, 3, "F#5", 2), (0, 5, "E5", 1), (1, 0, "D5", 3), (1, 3, "A4", 3),
    (2, 0, "B4", 2), (2, 2, "D5", 1), (2, 3, "G5", 2), (2, 5, "F#5", 1), (3, 0, "E5", 1), (3, 1, "D5", 5),
    (4, 0, "E5", 2), (4, 2, "G5", 1), (4, 3, "E5", 2), (4, 5, "C5", 1), (5, 0, "D5", 3), (5, 3, "B4", 3),
    (6, 0, "A4", 2), (6, 2, "B4", 1), (6, 3, "C#5", 2), (6, 5, "E5", 1), (7, 0, "D5", 5),
    (8, 0, "F#5", 3), (8, 3, "D5", 2), (8, 5, "F#5", 1), (9, 0, "G5", 2), (9, 2, "F#5", 1), (9, 3, "D5", 3),
    (10, 0, "A5", 3), (10, 3, "F#5", 2), (10, 5, "D5", 1), (11, 0, "E5", 5),
    (12, 0, "G5", 2), (12, 2, "F#5", 1), (12, 3, "E5", 2), (12, 5, "D5", 1), (13, 0, "E5", 2), (13, 2, "D5", 1), (13, 3, "C5", 3),
    (14, 0, "D5", 6), (15, 0, "D5", 3)]


def sea():
    s = Song("sea", 6 * 48, 206)      # tempo = colcheia
    for turn in range(3):
        for bar, names in enumerate(SEA_CHORDS):
            at, c = (turn * 16 + bar) * 6, chord(names)
            for k, i in enumerate([0, 2, 3, 1, 3, 2]):
                s.play("pluck", c[i], at + k, 1, -11 if k in (0, 3) else -15, -0.35, 0.35, ring=1.3)
            for i in (1, 2, 3):
                s.play("pad", c[i], at, 6, -25, 0.25 * (i - 2), 0.6)
            s.play("pluck", midi(c[0]) - (0 if midi(c[0]) < 48 else 12), at, 3, -9, 0.0, 0.15, ring=1.0, soft=1.0)
            if turn > 0:
                s.hit("low", at, -15)
                s.hit("mid", at + 3, -21, 0.2)
                for k in (2, 5):
                    s.hit("shaker", at + k, -25, 0.45)
        for bar, k, note, length in SEA_TUNE:
            if turn == 0 and bar < 8:      # a primeira volta começa só com a harpa
                continue
            at = (turn * 16 + bar) * 6 + k
            if turn == 1 and bar >= 8:
                s.play("bell", note, at, length, -15, 0.3, 0.6, ring=0.9)
            else:
                s.play("flute", note, at, length * 0.96, -14.5, 0.12, 0.55, loose=0.02)
            if turn == 2:
                s.play("bell", midi(note) + 12 if midi(note) < 74 else midi(note), at, length, -24, 0.45, 0.7, ring=0.8)
    s.save(2.2, -8, 6000, -17.0)


def sea_night():
    """A mesma canção como acalanto: sem tambor, devagar, com sininhos de água."""
    s = Song("sea_night", 6 * 32, 122)
    for turn in range(2):
        for bar, names in enumerate(SEA_CHORDS):
            at, c = (turn * 16 + bar) * 6, chord(names)
            for k, i in enumerate([0, 1, 2, 3, 2, 1]):
                s.play("pluck", c[i], at + k, 1, -15 - k * 0.7, -0.3, 0.55, ring=2.0, soft=1.0, loose=0.03)
            for i in (0, 1, 2):
                s.play("pad", c[i], at, 6, -22, 0.3 * (i - 1), 0.7, bright=600)
        for bar, k, note, length in SEA_TUNE:
            if turn == 0:
                s.play("bell", note, (turn * 16 + bar) * 6 + k, length, -18, 0.25, 0.8, ring=1.6, loose=0.04)
            elif length >= 2:
                s.play("flute", midi(note) - 12, (turn * 16 + bar) * 6 + k, length, -16.5, 0.0, 0.8, loose=0.04)
    s.save(3.4, -5, 4200, -19.5)


def swamp():
    """Brejo: mi frígio, madeira pingando, flauta grave e um tambor que tropeça."""
    s = Song("swamp", 4 * 32, 74)
    roots = ["E2", "E2", "F2", "E2", "D2", "D2", "F2", "E2"]
    walk = ["E3", "B3", "G3", "F3", "E3", "D3", "G3", "B3"]
    for bar in range(32):
        at, r = bar * 4, midi(roots[bar % 8])
        s.play("pad", r + 12, at, 4, -17, -0.2, 0.5, bright=330)
        s.play("pad", r + 19, at, 4, -23, 0.3, 0.6, bright=420)
        s.play("pluck", r, at, 2, -10, 0, 0.2, ring=1.5, soft=1.0)
        if bar % 2:
            s.play("pluck", r + 7, at + 2.5, 1, -14, 0.1, 0.25, ring=1.0, soft=1.0)
        for k in range(8):
            if (k * 5 + bar * 3) % 8 < (5 if bar >= 8 else 3):
                s.play("bell", walk[(k * 3 + bar) % 8], at + k * 0.5 + (0.08 if k % 2 else 0), 0.5, -16 if k % 4 == 0 else -20,
                       0.5 if k % 2 else -0.45, 0.45, ring=0.6, dark=1.0)
        if bar >= 8:
            s.hit("deep", at, -14)
            s.hit("low", at + 1.75, -20, -0.2)
            s.hit("mid", at + 3, -23, 0.3)
    for start in (8, 24):
        for k, note, length in [(0, "B3", 3), (3, "C4", 1), (4, "B3", 2), (6, "G3", 2), (8, "A3", 3), (11, "G3", 1), (12, "F3", 4),
                                (16, "E4", 3), (19, "F4", 1), (20, "E4", 2), (22, "C4", 2), (24, "B3", 2), (26, "F3", 2), (28, "E3", 4)]:
            s.play("flute", note, start * 4 + k, length, -14, 0.1, 0.6, breath=0.12, loose=0.03)
    for k, note in enumerate(["E5", "F5", "B4", "E5", "C5", "B4"]):
        s.play("bell", note, 18 * 4 + k * 3.5, 2, -21, 0.6 * (-1) ** k, 0.9, ring=1.5)
    s.save(2.8, -7, 2600, -18.5)


def snow():
    """Neve: celesta esparsa sobre cordas largas, lá menor que abre para dó."""
    s = Song("snow", 4 * 32, 70)
    prog = ["A2 E3 C4 E4", "F2 C3 A3 E4", "C3 G3 C4 E4", "G2 D3 B3 D4", "A2 E3 C4 E4", "D3 A3 D4 F4", "F2 C3 A3 C4", "E3 B3 E4 G4"]
    tune = [(0, "E5", 2), (2, "A5", 1), (3, "B5", 1), (4, "C6", 3), (7, "B5", 1), (8, "G5", 2), (10, "E5", 2), (12, "D5", 4),
            (16, "E5", 2), (18, "C5", 1), (19, "E5", 1), (20, "F5", 3), (23, "A5", 1), (24, "A5", 2), (26, "G5", 1), (27, "F5", 1), (28, "E5", 4)]
    for bar in range(32):
        at, c = bar * 4, chord(prog[bar % 8])
        for i in range(4):
            s.play("pad", c[i], at, 4, -19 if i else -17, 0.35 * (i - 1.5) / 1.5, 0.7, bright=850)
        if bar % 16 >= 4:
            for k in range(4):
                s.play("pluck", midi(c[(k * 2 + bar) % 3 + 1]) + 12, at + k + 0.5, 1, -21, -0.5 + 0.3 * k, 0.8, ring=1.4, soft=0.8)
    for part in range(4):
        for k, note, length in tune:
            if part in (0, 1, 3):
                s.play("bell", note, part * 32 + k, length, -14, 0.2, 0.8, ring=2.0, loose=0.03)
            if part in (2, 3):
                s.play("flute", midi(note) - 12, part * 32 + k, length, -15.5 if part == 2 else -19, -0.15, 0.8, loose=0.04)
    s.save(4.0, -5, 5200, -18.5)


def cave():
    """Caverna: um chão grave, notas soltas de corda que o eco responde e um coração de tambor."""
    s = Song("cave", 4 * 28, 60)
    drones = ["D2", "D2", "Bb1", "C2", "D2", "F2", "A1"]
    for bar in range(28):
        at, r = bar * 4, midi(drones[(bar // 2) % 7])
        s.play("pad", r, at, 4, -13, -0.1, 0.4, bright=240)
        s.play("pad", r + 12, at, 4, -19, 0.2, 0.6, bright=380)
        if bar % 4 == 2:
            s.play("pad", r + 15 if r != midi("Bb1") else r + 16, at, 8, -25, 0.4, 0.8, bright=520)
        if bar % 2 == 0:
            s.hit("deep", at, -15, 0, 0.6)
            s.hit("deep", at + 0.6, -20, 0, 0.6)
    notes = ["D4", "F4", "A3", "E4", "C4", "D4", "Bb3", "A3", "G3", "F4", "E4", "A4"]
    at = 2.0
    for k in range(38):
        note = notes[(k * 5 + k // 7) % 12]
        s.play("pluck" if k % 3 else "bell", note, at, 2, -14 if k % 3 else -19, s.rng.uniform(-0.6, 0.6), 1.0, ring=2.4)
        at += [2.5, 3.5, 1.0, 4.0, 3.0][k % 5]
    s.save(5.0, -3, 2900, -20.0)


def dragon():
    """Luta com os dragões: ré menor, cordas que correm, tambores de guerra e trompas que sobem."""
    s = Song("dragon", 4 * 40, 142)
    prog = ["D2", "D2", "Bb1", "C2", "D2", "F2", "Eb2", "A1"]
    third = {"D2": 3, "Bb1": 4, "C2": 4, "F2": 4, "Eb2": 4, "A1": 4}
    theme = [(0, "D4", 3), (3, "F4", 1), (4, "A4", 3), (7, "G4", 1), (8, "F4", 2), (10, "D4", 2), (12, "E4", 4),
             (16, "D4", 2), (18, "A4", 2), (20, "C5", 3), (23, "Bb4", 1), (24, "G4", 2), (26, "Bb4", 2), (28, "A4", 4)]
    for bar in range(40):
        at, name = bar * 4, prog[bar % 8]
        r = midi(name)
        calm = 16 <= bar < 20      # respiro antes do tema voltar
        steps = [0, 0, 12, 0, 7, 0, third[name] + 12, 0]
        for k, up in enumerate(steps):
            if not calm or k % 4 == 0:
                s.play("bow", r + 12 + up, at + k * 0.5, 0.42, -10 if k in (0, 3, 6) else -15, -0.3 if k % 2 else -0.1, 0.2, loose=0.004)
        s.play("pad", r + 12, at, 4, -19, 0.0, 0.5, bright=520)
        s.play("pad", r + 12 + third[name], at, 4, -23, 0.35, 0.6, bright=700)
        s.play("pad", r + 19, at, 4, -23, -0.35, 0.6, bright=700)
        for k in ((0,) if calm else (0, 1.5, 3)):
            s.hit("deep", at + k, -7 if k == 0 else -11, 0, 0.35)
        if not calm:
            for k in (1, 2, 2.5, 3.5):
                s.hit("low", at + k, -13, 0.25 if k % 1 else -0.25)
            for k in range(8):
                s.hit("shaker", at + k * 0.5, -25 if k % 2 else -22, 0.5)
        if bar % 8 == 7:
            for k in range(8):      # rufo que empurra para a próxima volta
                s.hit("mid", at + 2 + k * 0.25, -20 + k, -0.4 + 0.1 * k)
    for start, voice_db in ((4, -13.0), (12, -12.0), (20, -11.0), (28, -11.0)):
        for k, note, length in theme:
            if start * 4 + k >= 160:
                continue
            s.play("horn", midi(note) - (12 if start == 4 else 0), start * 4 + k, length * 0.94, voice_db, 0.15, 0.55, loose=0.01)
            if start >= 20:
                s.play("horn", midi(note) - 12, start * 4 + k, length * 0.94, voice_db - 5, -0.35, 0.5, loose=0.01)
            if start == 28:
                s.play("bell", midi(note) + 12, start * 4 + k, length, -23, 0.5, 0.7, ring=0.8)
    s.save(2.4, -9, 5600, -16.0)


ALL = {f.__name__: f for f in (sea, sea_night, swamp, snow, cave, dragon)}


def work(name):
    ALL[name]()
    return name


if __name__ == "__main__":
    with ProcessPoolExecutor(3) as pool:
        for done in pool.map(work, sys.argv[1:] or list(ALL)):
            print("ok", done)
