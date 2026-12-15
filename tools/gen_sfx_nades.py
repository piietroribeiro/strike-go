"""Sintetiza os sons das granadas (originais). Uso: python tools/gen_sfx_nades.py"""
import os
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
rng = np.random.default_rng(3)


def lowpass(x, a):
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def save(name, x):
    x = x / max(np.abs(x).max(), 1e-9) * 0.9
    data = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def t(sec):
    return np.arange(int(SR * sec)) / SR


# arremesso: sopro curto que sobe
tt = t(0.28)
n = rng.standard_normal(tt.size)
env = np.sin(np.pi * tt / tt[-1]) ** 2
save("nade_throw", lowpass(n, 0.18) * env + 0.0)

# flash: estalo seco + zumbido agudo que some
tt = t(1.6)
n = rng.standard_normal(tt.size)
crack = n * np.exp(-tt * 45)
ring = np.sin(2 * np.pi * 3100 * tt) * np.exp(-tt * 2.2) * 0.25
thump = np.sin(2 * np.pi * 70 * tt) * np.exp(-tt * 18) * 0.8
save("flash_bang", crack + ring + thump)

# fumaca: chiado que abre e vai sumindo
tt = t(2.2)
n = rng.standard_normal(tt.size)
env = np.minimum(tt / 0.08, 1.0) * np.exp(-tt * 1.1)
hiss = n - lowpass(n, 0.25)
save("smoke_hiss", hiss * env)

# fogo: whoosh + crepitar
tt = t(1.4)
n = rng.standard_normal(tt.size)
whoosh = lowpass(n, 0.06) * np.minimum(tt / 0.15, 1.0) * np.exp(-tt * 1.6) * 3.0
crackle = np.zeros(tt.size)
for _ in range(60):
    p = rng.integers(0, tt.size - 400)
    crackle[p:p + 400] += rng.standard_normal(400) * np.exp(-np.arange(400) / 60) * rng.uniform(0.2, 0.8)
save("fire_ignite", whoosh + crackle * np.exp(-tt * 1.2))

# quique da granada no chao
tt = t(0.12)
save("nade_bounce", np.sin(2 * np.pi * 900 * tt) * np.exp(-tt * 60) + rng.standard_normal(tt.size) * np.exp(-tt * 90) * 0.4)
print("ok")
