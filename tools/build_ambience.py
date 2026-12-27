"""Sons de fundo de cada lugar, em laço perfeito e estéreo (sem gravação: tudo sintetizado).

    python tools/build_ambience.py [nome ...]     # sem nada: refaz tudo

Escreve assets/audio/ambience/<nome>.ogg. Quem toca é scripts/game/soundscape.gd.
O laço fecha porque o ruído é filtrado em círculo (FFT) e toda onda lenta dá voltas inteiras.
"""
import os, sys, zlib
import numpy as np
import soundfile as sf

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio", "ambience")


class Bed:
    def __init__(self, name, sec):
        self.n = int(sec * SR)
        self.sec = sec
        self.t = np.arange(self.n) / SR
        self.rng = np.random.default_rng(zlib.crc32(name.encode()))
        self.out = np.zeros((self.n, 2))

    def noise(self, lo, hi, tilt=0.0):
        """Ruído entre lo e hi (Hz), com bordas suaves; tilt em dB por oitava."""
        spec = np.fft.rfft(self.rng.standard_normal(self.n))
        f = np.maximum(np.fft.rfftfreq(self.n, 1 / SR), 1.0)
        gain = 1 / np.sqrt(1 + (lo / f) ** 6) / np.sqrt(1 + (f / hi) ** 6) * (f / 1000.0) ** (tilt / 6.02)
        x = np.fft.irfft(spec * gain, self.n)
        return x / np.sqrt(np.mean(x * x))

    def slow(self, turns, depth):
        """Vai e vem lento que fecha com o laço."""
        y = sum(np.sin(2 * np.pi * (k * self.t / self.sec + self.rng.random())) for k in turns) / len(turns)
        return 10 ** (depth * y / 20)

    def add(self, x, db, pan=0.0):
        g = 10 ** (db / 20)
        self.out[:, 0] += x * g * np.cos((pan + 1) * np.pi / 4)
        self.out[:, 1] += x * g * np.sin((pan + 1) * np.pi / 4)

    def wide(self, lo, hi, db, tilt=0.0, env=1.0):
        for pan in (-0.85, 0.85):
            self.add(self.noise(lo, hi, tilt) * env, db, pan)

    def drop(self, x, at, db, pan):
        """Som curto em um instante; o que passa do fim volta no começo."""
        i = (np.arange(len(x)) + int(at * SR)) % self.n
        g = 10 ** (db / 20)
        np.add.at(self.out[:, 0], i, x * g * np.cos((pan + 1) * np.pi / 4))
        np.add.at(self.out[:, 1], i, x * g * np.sin((pan + 1) * np.pi / 4))

    def save(self, name, level):
        x = self.out - self.out.mean(axis=0)
        x *= 10 ** (level / 20) / np.sqrt(np.mean(x * x))
        peak = np.abs(x).max()
        if peak > 0.89:
            x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + 0.29 * np.tanh((np.abs(x) - 0.6) / 0.29)), x)
        path = os.path.join(OUT, name + ".ogg")
        with sf.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS") as f:
            for i in range(0, len(x), 65536):
                f.write(x[i:i + 65536])


def wave_env(b, at, rise, fall):
    """Onda que cresce, quebra e escorre."""
    d = (b.t - at) % b.sec
    u = np.where(d < rise, (d / rise) ** 2.2, np.exp(-(d - rise) / fall))
    return u * np.minimum((b.sec - d) / 1.5, 1.0)


def sea_shore():
    """Praia: ondas que vêm, quebram e puxam a areia de volta."""
    b = Bed("sea_shore", 48)
    b.wide(45, 260, -21, -3, b.slow([3, 5], 3))
    b.wide(300, 2200, -27, -4, b.slow([2, 7], 3))
    at = 0.0
    for i, gap in enumerate([7.4, 6.2, 8.1, 6.6, 7.2, 5.9, 6.6]):
        big = [0, -3, 1, -4, -1, -3, 0][i]
        pan = b.rng.uniform(-0.45, 0.45)
        rise = b.rng.uniform(2.3, 3.1)
        b.add(b.noise(60, 420, -3) * wave_env(b, at, rise, 1.1), -14 + big, pan * 0.5)            # o corpo da onda
        b.add(b.noise(350, 2600, -4) * wave_env(b, at + 0.35, rise, 1.3), -14 + big, pan)         # a quebra
        b.add(b.noise(2200, 9000, -4) * wave_env(b, at + 0.9, rise, 1.9), -22 + big, -pan)        # a espuma
        b.add(b.noise(3500, 11000, -3) * wave_env(b, at + 2.4, 1.6, 1.4), -30 + big, pan * 0.7)   # a água voltando
        at += gap
    b.save("sea_shore", -24)


def sea_open():
    """Mar aberto: marulho largo, vento e água batendo de leve no corpo."""
    b = Bed("sea_open", 40)
    b.wide(35, 200, -15, -3, b.slow([4, 6, 7], 6))
    b.wide(220, 1100, -23, -4, b.slow([5, 8, 11], 6))
    b.wide(900, 4200, -34, -5, b.slow([3, 7], 5))
    for i in range(26):
        lap_, t = _lap(b.rng)
        b.drop(lap_, b.rng.uniform(0, b.sec), b.rng.uniform(-27, -20), b.rng.uniform(-0.9, 0.9))
    b.save("sea_open", -26)


def _lap(rng):
    """Marola: ruído curto cujo brilho sobe e desce, com uma ou duas bolhas."""
    sec = rng.uniform(0.35, 0.8)
    t = np.arange(int(sec * SR)) / SR
    x = np.cumsum(rng.standard_normal(len(t)))
    x = np.diff(x, prepend=0) * 0.35 + (x - np.convolve(x, np.ones(90) / 90, "same")) * 0.12
    x *= np.sin(np.pi * t / sec) ** 2
    for _ in range(rng.integers(1, 3)):
        at, f = rng.uniform(0.1, sec * 0.7), rng.uniform(420, 950)
        u = np.maximum(t - at, 0)
        x += 0.35 * (t > at) * np.sin(2 * np.pi * (f * u + f * 1.6 * u * u)) * np.exp(-u * 34)
    return x / max(np.abs(x).max(), 1e-6), t


def swamp():
    """Brejo: ar parado, insetos em ondas, sapos que respondem e bolhas de lama."""
    b = Bed("swamp", 44)
    b.wide(60, 380, -24, -4, b.slow([2, 3], 3))
    for f, pan, turns, rate in [(4300, -0.7, [3, 5], 21), (5100, 0.6, [2, 7], 27), (3650, 0.1, [4, 6], 17)]:
        beat = round(rate * b.sec) / b.sec
        pulse = np.clip(np.sin(2 * np.pi * beat * b.t), 0, 1) ** 2
        b.add(np.sin(2 * np.pi * round(f * b.sec) / b.sec * b.t) * pulse * b.slow(turns, 9), -35, pan)
    for i in range(13):      # sapos: pulsos roucos
        base, at, pan = b.rng.uniform(95, 210), b.rng.uniform(0, b.sec), b.rng.uniform(-0.9, 0.9)
        for k in range(b.rng.integers(1, 4)):
            t = np.arange(int(0.26 * SR)) / SR
            x = sum(np.sin(2 * np.pi * base * h * t) / h * np.exp(-((base * h - 620) / 520) ** 2) for h in range(1, 14))
            x *= np.clip(np.sin(2 * np.pi * 31 * t), 0, 1) * np.sin(np.pi * t / 0.26)
            b.drop(x / max(np.abs(x).max(), 1e-6), at + 0.42 * k, b.rng.uniform(-30, -23), pan)
    for i in range(16):
        t = np.arange(int(0.12 * SR)) / SR
        f = b.rng.uniform(180, 420)
        b.drop(np.sin(2 * np.pi * (f * t + f * 3.0 * t * t)) * np.exp(-t * 32) * np.minimum(t * 400, 1), b.rng.uniform(0, b.sec),
               b.rng.uniform(-30, -23), b.rng.uniform(-0.8, 0.8))
    b.save("swamp", -30)


def wind_snow():
    """Neve: vento que assobia baixinho em rajadas."""
    b = Bed("wind_snow", 46)
    b.wide(70, 420, -18, -4, b.slow([2, 3, 5], 6))
    b.wide(500, 1500, -27, -3, b.slow([3, 4, 7], 9))
    for f, turns, pan in [(610, [2, 5], -0.5), (830, [3, 4], 0.5), (1130, [2, 7], 0.0)]:
        b.add(b.noise(f * 0.955, f * 1.045) * b.slow(turns, 13), -35, pan)
    b.wide(3500, 9000, -40, 0, b.slow([5, 6], 8))
    b.save("wind_snow", -29)


def cave():
    """Caverna: ronco fundo do vazio e gotas com eco."""
    b = Bed("cave", 42)
    b.wide(38, 150, -17, -2, b.slow([1, 2, 3], 4))
    b.wide(180, 520, -32, -5, b.slow([2, 5], 7))
    for i in range(17):
        at, f, pan = b.rng.uniform(0, b.sec), b.rng.uniform(850, 2100), b.rng.uniform(-0.8, 0.8)
        t = np.arange(int(0.16 * SR)) / SR
        x = np.sin(2 * np.pi * (f * t + f * 1.1 * t * t)) * np.exp(-t * 38) * np.minimum(t * 900, 1)
        loud = b.rng.uniform(-32, -24)
        for k in range(6):
            b.drop(x, at + 0.21 * k + 0.013 * k * k, loud - 5.5 * k, pan * (-0.7) ** k)
    b.save("cave", -32)


def night():
    """Noite no campo: grilos calmos e uma brisa."""
    b = Bed("night", 36)
    b.wide(120, 700, -30, -4, b.slow([2, 3], 5))
    for f, every, pan, db in [(4150, 0.75, -0.6, -33), (4480, 0.9, 0.7, -35), (3900, 1.2, 0.1, -37)]:
        t = np.arange(int(0.19 * SR)) / SR
        chirp = np.sin(2 * np.pi * f * t) * np.clip(np.sin(2 * np.pi * 16 * t), 0, 1) ** 1.5 * np.minimum((0.19 - t) * 30, 1)
        for k in range(int(b.sec / every)):
            if (k // 6) % 4 != 3:
                b.drop(chirp, k * every + b.rng.uniform(0, 0.03), db + b.rng.uniform(-2, 1), pan)
    b.save("night", -36)


ALL = {f.__name__: f for f in (sea_shore, sea_open, swamp, wind_snow, cave, night)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for key in sys.argv[1:] or ALL:
        ALL[key]()
        print("ok", key)
