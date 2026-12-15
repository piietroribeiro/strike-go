"""Valida os mapas de assets/maps/*.json e gera uma previa PNG de cada um.

Uso: python tools/maps/check_maps.py [pasta_previas]

Confere: linhas do mesmo tamanho, borda fechada, sites/spawns presentes, todos os pontos taticos
em chao livre e alcancaveis a partir do spawn dos atacantes (e o spawn da policia tambem).
Na previa: verde = posicoes de defesa (HOLDS), azul = recuo (FALLBACK), amarelo = reuniao (STAGING),
laranja = controle (CONTROL), magenta = entradas dos sites, branco = luzes.
"""
import json
import os
import sys
from collections import deque

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
MAPS = os.path.join(HERE, "..", "..", "assets", "maps")
SOLID = set("#ckrv/")
TALL = set("#kr/")
COLORS = {"#": (70, 74, 88), "c": (150, 105, 60), "k": (60, 120, 150), "r": (150, 150, 170), "v": (120, 60, 60), "/": (100, 104, 120),
          "A": (200, 150, 80), "B": (90, 150, 200), "T": (200, 110, 80), "D": (80, 110, 200), ".": (26, 28, 34)}
S = 16


def points(d):
    """(nome, [x, y]) de todos os pontos taticos."""
    out = []

    def walk(name, v):
        if isinstance(v, list) and len(v) == 2 and all(isinstance(e, (int, float)) for e in v):
            out.append((name, v))
        elif isinstance(v, list):
            for i, e in enumerate(v):
                walk("%s[%d]" % (name, i), e)
        elif isinstance(v, dict):
            for k, e in v.items():
                walk("%s.%s" % (name, k), e)

    for key in ["site_entrances", "staging", "control", "aggro", "fallback", "off_angles", "holds", "mid_ct"]:
        walk(key, d[key])
    # o segundo ponto dos pares [posicao, olhar] e so a direcao do olhar: pode cair em parede
    pairs = ("control", "aggro", "fallback", "off_angles", "holds")
    return [(n, v) for n, v in out if not (n.startswith(pairs) and n.endswith("[1]")) and not n.endswith(".look")]


def check(path, out_dir):
    d = json.load(open(path, encoding="utf8"))
    rows = d["layout"]
    h, w = len(rows), len(rows[0])
    errs = []
    for y, r in enumerate(rows):
        if len(r) != w:
            errs.append("linha %d tem %d colunas (esperado %d)" % (y, len(r), w))
    if errs:
        return errs

    def at(x, y):
        x, y = int(x), int(y)
        if x < 0 or y < 0 or x >= w or y >= h:
            return "#"
        return rows[y][x]

    for x in range(w):
        if rows[0][x] != "#" or rows[h - 1][x] != "#":
            errs.append("borda aberta na coluna %d" % x)
    for y in range(h):
        if rows[y][0] != "#" or rows[y][w - 1] != "#":
            errs.append("borda aberta na linha %d" % y)
    for y in range(h):
        for x in range(w):
            if rows[y][x] != "/":
                continue
            n, e, s_, w_ = at(x, y - 1) in TALL, at(x + 1, y) in TALL, at(x, y + 1) in TALL, at(x - 1, y) in TALL
            if (n + e + s_ + w_) != 2 or (n and s_) or (e and w_):
                errs.append("diagonal em (%d,%d) precisa de 2 vizinhos solidos em L (tem N%d L%d S%d O%d)" % (x, y, n, e, s_, w_))
    for ch in "ABTD":
        if not any(ch in r for r in rows):
            errs.append("falta '%s'" % ch)
    # alcance a partir do spawn T (4-vizinhos)
    start = next((x, y) for y in range(h) for x in range(w) if rows[y][x] == "T")
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and at(*n) not in SOLID:
                seen.add(n)
                q.append(n)
    for y in range(h):
        for x in range(w):
            if rows[y][x] in "ABD" and (x, y) not in seen:
                errs.append("tile %s em (%d,%d) inalcancavel" % (rows[y][x], x, y))
                break
    for name, (px, py) in points(d):
        # coordenada .5 cai entre dois tiles: aceita se algum dos vizinhos for livre e alcancavel
        cands = {(int(px + ox), int(py + oy)) for ox in (0, 0.49) for oy in (0, 0.49)}
        if not any(c in seen for c in cands):
            errs.append("ponto %s %s em tile solido/inalcancavel ('%s')" % (name, [px, py], at(px, py)))
    for lamp in d.get("lamps", []):
        lx, ly = lamp[0]
        if not (0 <= lx < w and 0 <= ly < h):
            errs.append("luz fora do mapa %s" % lamp[0])

    img = Image.new("RGB", (w * S, h * S))
    dr = ImageDraw.Draw(img)
    for y in range(h):
        for x in range(w):
            dr.rectangle([x * S, y * S, x * S + S - 1, y * S + S - 1], fill=COLORS.get(rows[y][x], (255, 0, 255)))

    def dot(p, col, r=4):
        cx, cy = (p[0] + 0.5) * S, (p[1] + 0.5) * S
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)

    def line(a, b, col):
        dr.line([((a[0] + 0.5) * S, (a[1] + 0.5) * S), ((b[0] + 0.5) * S, (b[1] + 0.5) * S)], fill=col, width=1)

    for area, lst in d["holds"].items():
        for pos, look in lst:
            line(pos, look, (40, 160, 60))
            dot(pos, (60, 230, 90))
    for area, lst in d["off_angles"].items():
        for pos, look in lst:
            line(pos, look, (30, 120, 50))
            dot(pos, (40, 170, 70), 3)
    for s, (pos, look) in d["fallback"].items():
        line(pos, look, (60, 90, 200))
        dot(pos, (90, 130, 255), 5)
    for s, accs in d["staging"].items():
        for acc, st in accs.items():
            prev = st["at"]
            for e in st["entry"]:
                line(prev, e, (200, 180, 40))
                prev = e
            dot(st["at"], (255, 220, 60), 5)
    for pos, look in d["control"]:
        line(pos, look, (200, 120, 40))
        dot(pos, (255, 150, 50))
    for s, lst in d["site_entrances"].items():
        for p in lst:
            dot(p, (230, 60, 230), 3)
    for lamp in d.get("lamps", []):
        dot(lamp[0], (255, 255, 255), 2)
    os.makedirs(out_dir, exist_ok=True)
    img.save(os.path.join(out_dir, d["id"] + ".png"))
    return errs


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "previews")
    ok = True
    for f in sorted(os.listdir(MAPS)):
        if f.endswith(".json"):
            errs = check(os.path.join(MAPS, f), out_dir)
            print("%-14s %s" % (f, "ok" if not errs else ""))
            for e in errs:
                print("    -", e)
            ok = ok and not errs
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
