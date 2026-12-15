"""Gera os efeitos sonoros do jogo por sintese (WAV 22 kHz mono 16-bit).
Uso: python tools/gen_sfx.py  (a partir da pasta do projeto)"""
import math, os, random, struct, wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sfx")
os.makedirs(OUT, exist_ok=True)
rnd = random.Random(7)


def save(name, samples):
    peak = max(1e-6, max(abs(s) for s in samples))
    gain = 0.9 / peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * gain)) * 32767)) for s in samples))


def n(sec):
    return int(SR * sec)


def lowpass(x, a):
    y, out = 0.0, []
    for s in x:
        y += a * (s - y); out.append(y)
    return out


def highpass(x, a):
    y, prev, out = 0.0, 0.0, []
    for s in x:
        y = a * (y + s - prev); prev = s; out.append(y)
    return out


def noise(sec):
    return [rnd.uniform(-1, 1) for _ in range(n(sec))]


def env_exp(length, k):
    return [math.exp(-k * i / SR) for i in range(length)]


def mix(*tracks):
    L = max(len(t) for t in tracks)
    return [sum(t[i] if i < len(t) else 0 for t in tracks) for i in range(L)]


def sine(freq, sec, k=0.0, f_end=None):
    out, ph = [], 0.0
    L = n(sec)
    for i in range(L):
        f = freq if f_end is None else freq + (f_end - freq) * i / L
        ph += 2 * math.pi * f / SR
        out.append(math.sin(ph) * math.exp(-k * i / SR))
    return out


def shot(name, sec, cut, k, thump_f, thump_k, crack=0.0):
    nz = lowpass(noise(sec), cut)
    e = env_exp(len(nz), k)
    body = [a * b for a, b in zip(nz, e)]
    th = sine(thump_f, sec, thump_k, thump_f * 0.5)
    parts = [body, [s * 0.8 for s in th]]
    if crack:
        c = highpass(noise(0.03), 0.6)
        parts.append([s * crack * math.exp(-120 * i / SR) for i, s in enumerate(c)])
    save(name, mix(*parts))


shot("shot_pistol", 0.22, 0.45, 26, 150, 30, 0.6)
shot("shot_smg", 0.14, 0.55, 40, 180, 45, 0.5)
shot("shot_rifle", 0.26, 0.4, 20, 120, 22, 0.9)
shot("shot_shotgun", 0.45, 0.25, 11, 80, 12, 0.7)
shot("shot_sniper", 0.8, 0.3, 7, 70, 8, 1.4)


def click(sec=0.03, cut=0.7):
    c = lowpass(noise(sec), cut)
    return [s * math.exp(-180 * i / SR) for i, s in enumerate(c)]


def at(track, offset_sec, total):
    out = [0.0] * n(total)
    o = n(offset_sec)
    for i, s in enumerate(track):
        if o + i < len(out):
            out[o + i] += s
    return out


save("reload", mix(at(click(), 0.0, 0.6), at(click(0.04, 0.5), 0.25, 0.6), at(sine(900, 0.05, 60), 0.45, 0.6), at(click(0.05, 0.35), 0.46, 0.6)))
save("empty", mix(at(click(0.02, 0.9), 0.0, 0.1)))
save("hit", [s * 0.7 for s in mix(sine(2200, 0.06, 70), sine(3100, 0.04, 90))])
save("hurt", mix(sine(110, 0.2, 18, 60), [s * 0.4 for s in lowpass(noise(0.12), 0.2)]))
save("kill", mix(sine(880, 0.12, 14), at(sine(1320, 0.22, 10), 0.08, 0.32)))
save("headshot", mix(sine(1046, 0.1, 15), at(sine(1568, 0.25, 9), 0.07, 0.35)))
save("bomb_beep", sine(1900, 0.09, 25))
save("plant", mix(*[at(sine(1500 + i * 150, 0.07, 30), i * 0.12, 0.7) for i in range(5)]))
save("defuse", mix(*[at(sine(2100 - i * 200, 0.06, 30), i * 0.1, 0.6) for i in range(5)]))
expl_n = lowpass(noise(2.2), 0.08)
save("explosion", mix([s * math.exp(-2.2 * i / SR) for i, s in enumerate(expl_n)], sine(55, 1.6, 2.5, 30)))
save("round_win", mix(*[at(sine(f, 0.35, 5), i * 0.13, 1.0) for i, f in enumerate([523, 659, 784, 1046])]))
save("round_lose", mix(*[at(sine(f, 0.4, 5), i * 0.16, 1.1) for i, f in enumerate([523, 440, 349, 262])]))
save("ui_click", sine(1200, 0.05, 60))
save("buy", mix(sine(1400, 0.08, 30), at(sine(2100, 0.12, 25), 0.06, 0.2)))
save("round_start", mix(*[at(sine(f, 0.18, 10), i * 0.1, 0.6) for i, f in enumerate([660, 660, 990])]))
save("step", [s * 0.5 for s in lowpass(click(0.04, 0.2), 0.3)])
save("pickup", mix(sine(700, 0.08, 30), at(sine(1050, 0.1, 25), 0.06, 0.2)))
print("ok")
