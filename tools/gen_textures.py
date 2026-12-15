"""Gera as texturas do mapa (originais, sem assets de terceiros).

Todas repetem sem emenda (ruido periodico feito no dominio da frequencia) e saem com
albedo + normal map (+ rugosidade no chao, para poças refletirem as luzes neon).

Uso:  python tools/gen_textures.py   (grava em assets/textures/)
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
N = 512
rng = np.random.default_rng(7)


# ------------------------------------------------------------------ ruido periodico
def noise(size, scale, seed=None):
    """Ruido suave que repete nas bordas. scale = tamanho tipico do detalhe em pixels."""
    r = np.random.default_rng(seed) if seed is not None else rng
    w = r.standard_normal((size, size))
    f = np.fft.fftfreq(size)
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx ** 2 + fy ** 2)
    filt = np.exp(-(k * scale) ** 2 * 4.0)
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * filt))
    out -= out.min()
    return out / max(out.max(), 1e-9)


def fbm(size, base=64, octaves=5, seed=None):
    acc = np.zeros((size, size))
    amp, tot, sc = 1.0, 0.0, base
    for i in range(octaves):
        acc += noise(size, sc, None if seed is None else seed + i) * amp
        tot += amp
        amp *= 0.5
        sc /= 2.0
    return acc / tot


def normal_map(h, strength=4.0):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(name, arr, mode="RGB"):
    os.makedirs(OUT, exist_ok=True)
    a = np.clip(arr, 0, 1) * 255 if arr.dtype != np.uint8 else arr
    Image.fromarray(a.astype(np.uint8), mode).save(os.path.join(OUT, name + ".png"), optimize=True)


def rgb(gray, tint):
    return np.dstack([gray * tint[0], gray * tint[1], gray * tint[2]])


def cracks(size, count, seed):
    """Rachaduras finas por passeio aleatorio (com wrap nas bordas)."""
    r = np.random.default_rng(seed)
    m = np.zeros((size, size))
    for _ in range(count):
        x, y = r.uniform(0, size, 2)
        ang = r.uniform(0, 2 * np.pi)
        for _ in range(int(r.uniform(40, 140))):
            ang += r.normal(0, 0.35)
            x = (x + np.cos(ang) * 1.5) % size
            y = (y + np.sin(ang) * 1.5) % size
            m[int(y), int(x)] = 1.0
    # engrossa um pouco
    m = np.maximum(m, 0.5 * (np.roll(m, 1, 0) + np.roll(m, 1, 1)))
    return m


yy, xx = np.mgrid[0:N, 0:N] / N


# ------------------------------------------------------------------ chao de concreto (1 repeticao = 4 m, placas de 2 m)
def concrete_floor():
    h = fbm(N, 90, 6, 10) * 0.6 + noise(N, 1.2, 11) * 0.4
    g = 0.42 + (fbm(N, 140, 4, 20) - 0.5) * 0.18 + (h - 0.5) * 0.12
    # juntas entre placas (a cada meia textura)
    gx = np.minimum(np.abs((xx * 2) % 1 - 0), np.abs((xx * 2) % 1 - 1))
    gy = np.minimum(np.abs((yy * 2) % 1 - 0), np.abs((yy * 2) % 1 - 1))
    seam = np.clip(1 - np.minimum(gx, gy) * N / 2 / 2.5, 0, 1)
    g -= seam * 0.16
    h -= seam * 0.5
    c = cracks(N, 10, 12)
    g -= c * 0.12
    h -= c * 0.3
    # manchas de oleo e sujeira
    stains = np.clip((fbm(N, 200, 4, 30) - 0.62) * 3.0, 0, 1)
    g -= stains * 0.07
    # pocas: escuras e lisas (refletem as lampadas)
    puddle = np.clip((noise(N, 120, 40) - 0.8) * 8.0, 0, 1)
    g = g * (1 - puddle * 0.18)
    h = h * (1 - puddle) + puddle * 0.3
    save("floor_concrete_albedo", rgb(g, (1.0, 1.0, 1.04)))
    save("floor_concrete_normal", normal_map(h, 3.0))
    rough = 0.9 - puddle * 0.3 - stains * 0.1
    save("floor_concrete_rough", np.clip(rough, 0, 1), "L")


# ------------------------------------------------------------------ chapa xadrez dos bombsites (1 repeticao = 2 m)
def diamond_plate():
    cells = 16
    u = (xx * cells) % 1.0
    v = (yy * cells) % 1.0
    row = np.floor(yy * cells).astype(int) % 2
    # losangos alternando a orientacao por linha
    du = u - 0.5
    dv = v - 0.5
    d1 = np.abs(du + dv) * 1.0 + np.abs(du - dv) * 3.2
    d2 = np.abs(du - dv) * 1.0 + np.abs(du + dv) * 3.2
    d = np.where(row == 0, d1, d2)
    bump = np.clip(1.0 - d / 0.9, 0, 1) ** 0.6
    wear = fbm(N, 80, 5, 50)
    scratches = noise(N, 1.0, 51) * 0.5 + 0.5 * np.clip(np.sin((xx * 3 + yy * 40 + wear * 2) * 30), 0, 1) * 0.15
    g = 0.5 + bump * 0.14 + (wear - 0.5) * 0.25 - scratches * 0.06
    dirt = np.clip((fbm(N, 100, 4, 52) - 0.55) * 3, 0, 1)
    g -= dirt * 0.18
    # borda da chapa (parafusos nos cantos a cada 1 m)
    e = np.minimum(np.minimum(xx % 0.5, 0.5 - xx % 0.5), np.minimum(yy % 0.5, 0.5 - yy % 0.5))
    edge = np.clip(1 - e * N / 3.0, 0, 1)
    g -= edge * 0.15
    bolts = np.zeros((N, N))
    for bx in (0.04, 0.46, 0.54, 0.96):
        for by in (0.04, 0.46, 0.54, 0.96):
            dd = np.sqrt((xx - bx) ** 2 + (yy - by) ** 2) * N
            bolts = np.maximum(bolts, np.clip(1 - dd / 5.0, 0, 1))
    g += bolts * 0.15
    h = bump * 0.8 + bolts * 0.6 - edge * 0.4 + wear * 0.1
    save("site_plate_albedo", rgb(g, (1.0, 1.02, 1.06)))
    save("site_plate_normal", normal_map(h, 5.0))
    save("site_plate_rough", np.clip(0.45 + dirt * 0.4 + (1 - bump) * 0.1, 0, 1), "L")


# ------------------------------------------------------------------ asfalto dos spawns (1 repeticao = 4 m)
def asphalt():
    agg = noise(N, 1.0, 60)
    agg2 = noise(N, 2.5, 61)
    g = 0.2 + (agg - 0.5) * 0.12 + (agg2 - 0.5) * 0.08 + (fbm(N, 120, 4, 62) - 0.5) * 0.1
    c = cracks(N, 14, 63)
    g -= c * 0.08
    patch = np.clip((fbm(N, 150, 3, 64) - 0.62) * 5, 0, 1)
    g -= patch * 0.05
    h = agg * 0.5 + agg2 * 0.4 - c * 0.5
    save("asphalt_albedo", rgb(g, (1.0, 1.0, 1.05)))
    save("asphalt_normal", normal_map(h, 3.5))
    save("asphalt_rough", np.clip(0.92 - patch * 0.3, 0, 1), "L")


# ------------------------------------------------------------------ parede: paineis de concreto (u = 4 m, v = altura toda)
def wall_panels():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u = x / W
    v = y / H  # 0 = topo, 1 = base
    base = fbm(N, 70, 5, 70)[:H, :]
    g = 0.46 + (base - 0.5) * 0.16
    # juntas verticais a cada 1 m e uma horizontal
    pj = np.minimum((u * 4) % 1, 1 - (u * 4) % 1) * W / 4
    seam_v = np.clip(1 - pj / 2.0, 0, 1)
    seam_h = np.clip(1 - np.abs(v - 0.45) * H / 2.0, 0, 1)
    seam = np.maximum(seam_v, seam_h)
    g -= seam * 0.2
    # furos de amarracao (tie holes) tipicos de concreto aparente
    holes = np.zeros((H, W))
    for i in range(4):
        for hv in (0.22, 0.7):
            for hu in (0.25, 0.75):
                cu = (i + hu) / 4
                d = np.sqrt(((u - cu) * W) ** 2 + ((v - hv) * H) ** 2)
                holes = np.maximum(holes, np.clip(1 - d / 4.0, 0, 1))
    g -= holes * 0.22
    # sujeira subindo do chao e escorrido de agua de cima
    grime = np.clip((v - 0.55) * 2.2, 0, 1) * (0.6 + base * 0.4)
    streak = np.clip(noise(N, 3, 71)[:H, :] * np.repeat(noise(N, 6, 72)[:1, :], H, 0) * 2.2 - 0.5, 0, 1)
    streak *= np.clip(1 - v * 1.5, 0, 1)
    g -= grime * 0.18 + streak * 0.12
    h = base * 0.4 - seam * 0.6 - holes * 0.7
    save("wall_albedo", rgb(g, (0.96, 0.99, 1.06)))
    save("wall_normal", normal_map(h, 4.0))


# ------------------------------------------------------------------ topo da parede: grade metalica (1 repeticao = 2 m)
def wall_top():
    cells = 12
    u = (xx * cells) % 1
    v = (yy * cells) % 1
    bar = np.maximum(np.clip(1 - np.abs(u - 0.5) * 10, 0, 1), np.clip(1 - np.abs(v - 0.5) * 10, 0, 1))
    rust = fbm(N, 60, 5, 80)
    g = 0.08 + bar * 0.16 + (rust - 0.5) * 0.05
    col = np.dstack([g * 1.0, g * 1.02, g * 1.1])
    save("wall_top_albedo", col)
    save("wall_top_normal", normal_map(bar * 0.8, 6.0))


# ------------------------------------------------------------------ faixa de perigo (amarelo/preto gasto), u ao longo da faixa
def hazard():
    W, H = 256, 64
    y, x = np.mgrid[0:H, 0:W]
    stripe = ((x + y) // 32) % 2
    wear = fbm(256, 30, 5, 90)[:H, :]
    paint = np.where(wear > 0.32, 1.0, 0.0)
    yel = np.dstack([np.full((H, W), 0.95), np.full((H, W), 0.72), np.full((H, W), 0.12)])
    blk = np.dstack([np.full((H, W), 0.08)] * 3)
    under = np.dstack([np.full((H, W), 0.38)] * 3)
    col = np.where(stripe[..., None] == 0, yel, blk)
    col = col * paint[..., None] + under * (1 - paint[..., None])
    col *= (0.85 + wear[..., None] * 0.2)
    save("hazard_albedo", col)


# ------------------------------------------------------------------ linha pintada (branca gasta) dos spawns
def paint_line():
    W, H = 256, 32
    wear = fbm(256, 20, 5, 95)[:H, :]
    a = np.clip((wear - 0.25) * 4, 0, 1)
    col = np.dstack([np.full((H, W), 0.92)] * 3)
    rgba = np.dstack([col, a])
    save("paint_line", rgba, "RGBA")


if __name__ == "__main__":
    concrete_floor()
    diamond_plate()
    asphalt()
    wall_panels()
    wall_top()
    hazard()
    paint_line()
    print("texturas em", os.path.abspath(OUT))
