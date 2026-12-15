"""Texturas dos mapas novos (Deposito, Metro, Vila), originais e sem emenda.

Uso: python tools/gen_textures_maps.py   (grava em assets/textures/)
Mesmo mapeamento das texturas de gen_textures.py: chao 512 px = 4 m, parede 512x256 = 4 m x altura toda.
"""
import numpy as np

from gen_textures import N, fbm, noise, cracks, normal_map, save, rgb, xx, yy


def voronoi(cells, seed, size=N):
    """Distancia ao centro mais proximo e a borda (periodico). Retorna (d1, d2 - d1, id)."""
    r = np.random.default_rng(seed)
    pts = r.uniform(0, 1, (cells, 2))
    best = np.full((size, size), 9.0)
    second = np.full((size, size), 9.0)
    ident = np.zeros((size, size), int)
    y, x = np.mgrid[0:size, 0:size] / size
    for i, (px, py) in enumerate(pts):
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                d = np.sqrt((x - px - ox) ** 2 + (y - py - oy) ** 2)
                closer = d < best
                second = np.where(closer, best, np.minimum(second, d))
                ident = np.where(closer, i, ident)
                best = np.where(closer, d, best)
    return best, second - best, ident


# ------------------------------------------------------------------ patio de carga: concreto gasto, manchas de oleo, faixas
def yard():
    h = fbm(N, 80, 6, 300) * 0.6 + noise(N, 1.5, 301) * 0.4
    g = 0.4 + (fbm(N, 160, 4, 302) - 0.5) * 0.2 + (h - 0.5) * 0.12
    gx = np.minimum((xx * 2) % 1, 1 - (xx * 2) % 1)
    seam = np.clip(1 - gx * N / 2 / 2.0, 0, 1)
    g -= seam * 0.14
    h -= seam * 0.4
    c = cracks(N, 16, 303)
    g -= c * 0.14
    h -= c * 0.35
    oil = np.clip((fbm(N, 120, 5, 304) - 0.6) * 4.0, 0, 1)
    g -= oil * 0.16
    # restos de faixa amarela pintada
    wear = fbm(N, 25, 5, 305)
    stripe = np.clip(1 - np.abs(yy - 0.78) * N / 10.0, 0, 1) * (wear > 0.45)
    col = rgb(g, (1.04, 1.0, 0.94))
    col = col * (1 - stripe[..., None] * 0.9) + stripe[..., None] * np.array([0.78, 0.6, 0.12]) * (0.7 + wear[..., None] * 0.3)
    save("yard_albedo", col)
    save("yard_normal", normal_map(h, 3.2))
    save("yard_rough", np.clip(0.92 - oil * 0.35, 0, 1), "L")


# ------------------------------------------------------------------ chapa metalica ondulada com ferrugem (parede)
def metal_wall():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    ridge = np.sin(u * 2 * np.pi * 24) * 0.5 + 0.5  # 24 ondas em 4 m
    panel = np.minimum((u * 2) % 1, 1 - (u * 2) % 1) * W / 2
    seam = np.clip(1 - panel / 2.0, 0, 1)
    rust = np.clip((fbm(N, 50, 6, 310)[:H, :] - 0.5) * 3.0 + v * 0.6 - 0.2, 0, 1)
    streak = np.clip(noise(N, 2.5, 311)[:H, :] * np.repeat(noise(N, 5, 312)[:1, :], H, 0) * 2.4 - 0.55, 0, 1)
    paint = np.array([0.32, 0.42, 0.5])
    rustc = np.array([0.45, 0.24, 0.12])
    g = 0.75 + ridge[..., None] * 0.3
    col = (paint * (1 - rust[..., None]) + rustc * rust[..., None]) * g
    col *= (1 - streak[..., None] * 0.35)
    col *= (1 - seam[..., None] * 0.4)
    # faixa escura no pe da parede
    col *= (1 - np.clip((v - 0.85) * 5, 0, 1)[..., None] * 0.35)
    h = ridge * 0.8 - seam * 0.6 + rust * 0.1
    save("metal_wall_albedo", col)
    save("metal_wall_normal", normal_map(h, 5.0))


# ------------------------------------------------------------------ azulejo de metro (parede): tijolinhos brancos + faixa colorida
def tile_wall():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    rows = 26  # altura 2,6 m / 10 cm
    cols = 26  # 4 m / ~15 cm
    ry = v * rows
    off = (np.floor(ry) % 2) * 0.5
    rx = u * cols + off
    fu, fv = rx % 1, ry % 1
    grout = np.clip(1 - np.minimum(np.minimum(fu, 1 - fu) * W / cols, np.minimum(fv, 1 - fv) * H / rows) / 1.4, 0, 1)
    tid = (np.floor(rx) * 7 + np.floor(ry) * 13) % 17 / 17.0
    base = 0.86 + (tid - 0.5) * 0.06
    col = np.dstack([base, base * 0.99, base * 0.96])
    band = ((v > 0.42) & (v < 0.5))
    col[band] = np.array([0.12, 0.5, 0.52]) * (0.9 + tid[band][..., None] * 0.2)
    lower = v > 0.82
    col[lower] = np.array([0.2, 0.22, 0.25]) * (0.9 + tid[lower][..., None] * 0.2)
    grime = np.clip((v - 0.5) * 1.6, 0, 1) * fbm(N, 60, 5, 320)[:H, :]
    col *= (1 - grime[..., None] * 0.35)
    col = col * (1 - grout[..., None]) + np.array([0.35, 0.35, 0.33]) * grout[..., None]
    h = (1 - grout) * 0.6 + tid * 0.05
    save("tile_wall_albedo", col)
    save("tile_wall_normal", normal_map(h, 4.0))


# ------------------------------------------------------------------ piso ceramico do metro (quadrados de 40 cm)
def tile_floor():
    cells = 10  # 4 m / 40 cm
    fu, fv = (xx * cells) % 1, (yy * cells) % 1
    grout = np.clip(1 - np.minimum(np.minimum(fu, 1 - fu), np.minimum(fv, 1 - fv)) * N / cells / 1.5, 0, 1)
    tid = ((np.floor(xx * cells) * 5 + np.floor(yy * cells) * 11) % 13) / 13.0
    speck = np.clip((noise(N, 1.0, 330) - 0.7) * 5, 0, 1)
    g = 0.5 + (tid - 0.5) * 0.06 - speck * 0.08 + (fbm(N, 100, 4, 331) - 0.5) * 0.08
    # pisos levemente diferentes (dois tons, como granito de estacao)
    two = ((np.floor(xx * cells) + np.floor(yy * cells)) % 2) * 0.04
    col = rgb(g - two, (1.0, 1.0, 1.02))
    dirt = np.clip((fbm(N, 140, 4, 332) - 0.55) * 2.5, 0, 1)
    col *= (1 - dirt[..., None] * 0.25)
    col = col * (1 - grout[..., None]) + 0.22 * grout[..., None]
    h = (1 - grout) * 0.5
    save("tile_floor_albedo", col)
    save("tile_floor_normal", normal_map(h, 3.0))
    save("tile_floor_rough", np.clip(0.4 + dirt * 0.4 + grout * 0.5, 0, 1), "L")


# ------------------------------------------------------------------ areia/terra batida com pedrinhas
def sand():
    ripple = np.sin((xx * 3 + yy * 7 + fbm(N, 80, 4, 340) * 1.5) * 2 * np.pi * 3) * 0.5 + 0.5
    grain = noise(N, 0.8, 341)
    h = ripple * 0.25 + fbm(N, 70, 6, 342) * 0.5 + grain * 0.25
    _, edge, ident = voronoi(90, 343)
    pebble = np.clip(1 - edge * 0, 0, 1)
    rng = np.random.default_rng(344)
    keep = rng.uniform(0, 1, 90) < 0.35
    d1, _, _ = voronoi(90, 343)
    peb = np.clip(1 - d1 * 90, 0, 1) * keep[ident]
    g = 0.62 + (h - 0.5) * 0.18 - peb * 0.12
    col = rgb(g, (1.0, 0.86, 0.66))
    col = col * (1 - peb[..., None] * 0.3) + peb[..., None] * np.array([0.42, 0.38, 0.34])
    save("sand_albedo", col)
    save("sand_normal", normal_map(h + peb * 0.8, 3.0))
    save("sand_rough", np.clip(0.95 - peb * 0.2 + pebble * 0, 0, 1), "L")


# ------------------------------------------------------------------ parede de adobe rebocada (tijolos aparecendo onde o reboco caiu)
def adobe():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    plaster = fbm(N, 90, 6, 350)[:H, :]
    fall = np.clip((fbm(N, 60, 5, 351)[:H, :] - 0.62) * 6, 0, 1)
    ry = v * 10
    rx = u * 10 + (np.floor(ry) % 2) * 0.5
    fu, fv = rx % 1, ry % 1
    mortar = np.clip(1 - np.minimum(np.minimum(fu, 1 - fu) * W / 10, np.minimum(fv, 1 - fv) * H / 10) / 2.0, 0, 1)
    bid = ((np.floor(rx) * 7 + np.floor(ry) * 3) % 11) / 11.0
    pl = np.array([0.86, 0.74, 0.58]) * (0.85 + plaster[..., None] * 0.25)
    br = np.array([0.62, 0.42, 0.3]) * (0.8 + bid[..., None] * 0.3)
    br = br * (1 - mortar[..., None] * 0.4)
    col = pl * (1 - fall[..., None]) + br * fall[..., None]
    c = cracks(N, 8, 352)[:H, :]
    col *= (1 - c[..., None] * 0.35)
    base = np.clip((v - 0.8) * 4, 0, 1) * (0.5 + plaster * 0.5)
    col *= (1 - base[..., None] * 0.3)
    h = plaster * 0.5 - fall * 0.4 - mortar * fall * 0.5 - c * 0.3
    save("adobe_albedo", col)
    save("adobe_normal", normal_map(h, 3.5))


def adobe_top():
    h = fbm(N, 40, 5, 360)
    g = 0.7 + (h - 0.5) * 0.2
    save("adobe_top_albedo", rgb(g, (0.92, 0.8, 0.64)))
    save("adobe_top_normal", normal_map(h, 3.0))


# ------------------------------------------------------------------ praca de pedras irregulares (bombsite da Vila, 1 repeticao = 2 m)
def stone_plaza():
    d1, edge, ident = voronoi(26, 370)
    joint = np.clip(1 - edge * N / 5.0, 0, 1)
    sid = (ident * 37 % 19) / 19.0
    tex = fbm(N, 30, 5, 371)
    g = 0.55 + (sid - 0.5) * 0.18 + (tex - 0.5) * 0.12
    col = rgb(g, (1.0, 0.92, 0.8))
    col = col * (1 - joint[..., None] * 0.6)
    h = (1 - joint) * 0.6 + tex * 0.2 - d1 * 0.4
    save("stone_plaza_albedo", col)
    save("stone_plaza_normal", normal_map(h, 3.0))
    save("stone_plaza_rough", np.clip(0.8 + joint * 0.2, 0, 1), "L")


# ------------------------------------------------------------------ reboco caiado (Medina): branco gasto, barra azul no pe, manchas
def plaster():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    base = fbm(N, 70, 6, 380)[:H, :]
    chip = np.clip((fbm(N, 40, 5, 381)[:H, :] - 0.66) * 7, 0, 1)
    white = np.array([0.9, 0.87, 0.8]) * (0.9 + base[..., None] * 0.15)
    stone = np.array([0.66, 0.58, 0.48]) * (0.85 + base[..., None] * 0.2)
    col = white * (1 - chip[..., None]) + stone * chip[..., None]
    # barra azul pintada no pe da parede, gasta
    bar = np.clip((v - 0.78) * 40, 0, 1) * (fbm(N, 25, 5, 382)[:H, :] > 0.35)
    col = col * (1 - bar[..., None]) + np.array([0.16, 0.36, 0.55]) * (0.85 + base[..., None] * 0.2) * bar[..., None]
    dirt = np.clip((v - 0.6) * 1.6, 0, 1) * fbm(N, 50, 4, 383)[:H, :]
    streak = np.clip(noise(N, 2.5, 384)[:H, :] * np.repeat(noise(N, 5, 385)[:1, :], H, 0) * 2.2 - 0.55, 0, 1) * np.clip(1 - v * 1.4, 0, 1)
    col *= (1 - dirt[..., None] * 0.3 - streak[..., None] * 0.2)
    c = cracks(N, 6, 386)[:H, :]
    col *= (1 - c[..., None] * 0.3)
    h = base * 0.4 - chip * 0.5 - c * 0.3
    save("plaster_albedo", col)
    save("plaster_normal", normal_map(h, 3.0))


# ------------------------------------------------------------------ blocos de arenito (Vila): fiadas de pedra com juntas largas
def sandstone():
    W, H = N, N // 2
    y, x = np.mgrid[0:H, 0:W]
    u, v = x / W, y / H
    rows = 6
    ry = v * rows
    rx = u * 5 + (np.floor(ry) % 2) * 0.5 + (np.floor(ry) * 0.37 % 0.3)
    fu, fv = rx % 1, ry % 1
    joint = np.clip(1 - np.minimum(np.minimum(fu, 1 - fu) * W / 5, np.minimum(fv, 1 - fv) * H / rows) / 3.0, 0, 1)
    bid = ((np.floor(rx) * 7 + np.floor(ry) * 13) % 17) / 17.0
    tex = fbm(N, 40, 6, 390)[:H, :]
    edge = np.clip(1 - np.minimum(np.minimum(fu, 1 - fu) * W / 5, np.minimum(fv, 1 - fv) * H / rows) / 10.0, 0, 1)
    g = 0.78 + (bid - 0.5) * 0.14 + (tex - 0.5) * 0.18 - edge * 0.08
    col = np.dstack([g * 0.98, g * 0.82, g * 0.6])
    col = col * (1 - joint[..., None] * 0.45)
    erosion = np.clip((fbm(N, 30, 5, 391)[:H, :] - 0.6) * 4, 0, 1)
    col *= (1 - erosion[..., None] * 0.15)
    base = np.clip((v - 0.8) * 4, 0, 1)
    col *= (1 - base[..., None] * 0.25)
    h = (1 - joint) * 0.6 - edge * 0.3 + tex * 0.2 - erosion * 0.2
    save("sandstone_albedo", col)
    save("sandstone_normal", normal_map(h, 4.0))


# ------------------------------------------------------------------ calcamento de pedras (ruas da Medina), 1 repeticao = 4 m
def cobble():
    rows = 22
    ry = yy * rows
    rnd = np.random.default_rng(395).uniform(0, 1, 64)
    shift = rnd[(np.floor(ry).astype(int)) % 64]
    cols = 16
    rx = xx * cols + shift
    fu, fv = rx % 1, ry % 1
    sid = ((np.floor(rx) * 7 + np.floor(ry) * 13) % 19) / 19.0
    du = np.minimum(fu, 1 - fu) * N / cols
    dv = np.minimum(fv, 1 - fv) * N / rows
    joint = np.clip(1 - np.minimum(du, dv) / 2.2, 0, 1)
    dome = np.clip(np.minimum(du, dv) / 6.0, 0, 1)
    tex = fbm(N, 50, 5, 396)
    g = 0.46 + (sid - 0.5) * 0.18 + (tex - 0.5) * 0.12 + dome * 0.08
    col = rgb(g, (1.0, 0.95, 0.86))
    sand = np.clip((fbm(N, 120, 4, 397) - 0.5) * 2.5, 0, 1)
    col = col * (1 - joint[..., None] * 0.6)
    col = col * (1 - sand[..., None] * 0.35) + np.array([0.66, 0.57, 0.43]) * sand[..., None] * 0.35
    h = dome * 0.7 + tex * 0.15 - joint * 0.5
    save("cobble_albedo", col)
    save("cobble_normal", normal_map(h, 4.0))
    save("cobble_rough", np.clip(0.75 + joint * 0.2, 0, 1), "L")


# ------------------------------------------------------------------ telhas de barro (telhados da Medina), 1 repeticao = 4 m
def roof_tiles():
    rows, cols = 16, 20
    ry = yy * rows
    rx = xx * cols + (np.floor(ry) % 2) * 0.5
    fu, fv = rx % 1, ry % 1
    wave = np.sin(fu * np.pi)  # telha curva
    overlap = np.clip(1 - fv * 5, 0, 1)  # sombra da fileira de cima
    tid = ((np.floor(rx) * 5 + np.floor(ry) * 7) % 11) / 11.0
    col = np.dstack([0.62 + tid * 0.1, 0.3 + tid * 0.06, 0.18 + tid * 0.03]) * (0.65 + wave[..., None] * 0.4)
    col *= (1 - overlap[..., None] * 0.45)
    moss = np.clip((fbm(N, 80, 5, 400) - 0.62) * 4, 0, 1)
    col = col * (1 - moss[..., None] * 0.5) + np.array([0.35, 0.33, 0.25]) * moss[..., None] * 0.5
    h = wave * 0.6 - overlap * 0.6
    save("roof_tiles_albedo", col)
    save("roof_tiles_normal", normal_map(h, 4.0))


# ------------------------------------------------------------------ laje com piche e remendos (telhados da Vila), 1 repeticao = 4 m
def roof_flat():
    h = fbm(N, 60, 6, 410)
    g = 0.62 + (h - 0.5) * 0.15
    col = rgb(g, (1.0, 0.9, 0.74))
    patch = np.clip((fbm(N, 140, 4, 411) - 0.58) * 5, 0, 1)
    col = col * (1 - patch[..., None] * 0.55)
    c = cracks(N, 12, 412)
    tar = np.maximum(c, np.roll(c, 1, 0))
    col *= (1 - tar[..., None] * 0.6)
    gx = np.minimum((xx * 2) % 1, 1 - (xx * 2) % 1)
    seam = np.clip(1 - gx * N / 2 / 1.5, 0, 1)
    col *= (1 - seam[..., None] * 0.2)
    save("roof_flat_albedo", col)
    save("roof_flat_normal", normal_map(h * 0.5 - tar * 0.4 - seam * 0.3, 3.0))


if __name__ == "__main__":
    import sys
    only = sys.argv[1:]
    for f in (yard, metal_wall, tile_wall, tile_floor, sand, adobe, adobe_top, stone_plaza, plaster, sandstone, cobble, roof_tiles, roof_flat):
        if only and f.__name__ not in only:
            continue
        f()
        print("ok", f.__name__)
