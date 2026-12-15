"""Ferramenta de desenho dos mapas: comeca tudo solido e "escava" ruas, pracas e becos.

- rect / poly / lane escavam chao (lane = rua com largura ao longo de uma linha, aceita diagonal)
- fill poe parede de volta; keep marca parede que nao pode ser chanfrada
- zone pinta site/spawn so no chao; put poe cobertura (c, v, k, r)
- finish: fecha a borda, chanfra os cantos (paredes "/" em diagonal) e devolve as linhas do layout

Coordenadas em tiles: o tile (x, y) ocupa o quadrado [x, x+1] x [y, y+1]; y cresce para baixo (sul).
"""
import math

FLOORISH = set(".ABTDcv")
TALL = set("#%/kr")


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [["#"] * w for _ in range(h)]

    def _set(self, x, y, ch):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = ch

    def rect(self, x0, y0, x1, y1, ch="."):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self._set(x, y, ch)

    def fill(self, x0, y0, x1, y1):
        self.rect(x0, y0, x1, y1, "#")

    def keep(self, x0, y0, x1=None, y1=None):
        self.rect(x0, y0, x0 if x1 is None else x1, y0 if y1 is None else y1, "%")

    def poly(self, pts, ch="."):
        """Escava os tiles com centro dentro do poligono."""
        n = len(pts)
        for y in range(self.h):
            for x in range(self.w):
                px, py = x + 0.5, y + 0.5
                inside = False
                j = n - 1
                for i in range(n):
                    xi, yi = pts[i]
                    xj, yj = pts[j]
                    if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                        inside = not inside
                    j = i
                if inside:
                    self._set(x, y, ch)

    def lane(self, pts, width, ch="."):
        """Rua de largura `width` (em tiles) passando pelos pontos (centro dos tiles)."""
        r = width / 2.0
        for y in range(self.h):
            for x in range(self.w):
                px, py = x + 0.5, y + 0.5
                for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                    ax, ay, bx, by = ax + 0.5, ay + 0.5, bx + 0.5, by + 0.5
                    dx, dy = bx - ax, by - ay
                    L = dx * dx + dy * dy
                    t = 0 if L == 0 else max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
                    if math.hypot(px - (ax + t * dx), py - (ay + t * dy)) <= r:
                        self._set(x, y, ch)
                        break

    def zone(self, x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 <= x < self.w and 0 <= y < self.h and self.g[y][x] == ".":
                    self.g[y][x] = ch

    def put(self, pts, ch="c"):
        for x, y in pts:
            if self.g[y][x] not in FLOORISH:
                print("  aviso: cobertura em (%d,%d) cai em '%s' (ignorada)" % (x, y, self.g[y][x]))
                continue
            self.g[y][x] = ch

    def at(self, x, y):
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return "#"
        return self.g[y][x]

    def finish(self, chamfer=True):
        for x in range(self.w):
            self.g[0][x] = self.g[0][x] if self.g[0][x] == "%" else "#"
            self.g[self.h - 1][x] = "#" if self.g[self.h - 1][x] != "%" else "%"
        for y in range(self.h):
            for x in (0, self.w - 1):
                if self.g[y][x] != "%":
                    self.g[y][x] = "#"
        if chamfer:
            snap = [r[:] for r in self.g]

            def tall(x, y):
                if x < 0 or y < 0 or x >= self.w or y >= self.h:
                    return True
                return snap[y][x] in TALL

            out = []
            for y in range(1, self.h - 1):
                for x in range(1, self.w - 1):
                    if snap[y][x] != "#":
                        continue
                    n, e, s, w = tall(x, y - 1), tall(x + 1, y), tall(x, y + 1), tall(x - 1, y)
                    if n + e + s + w != 2 or (n and s) or (e and w):
                        continue
                    # diagonal entre os dois lados abertos tem que ser chao
                    dx = 1 if not e else -1
                    dy = 1 if not s else -1
                    if tall(x + dx, y + dy):
                        continue
                    out.append((x, y))
            for x, y in out:
                self.g[y][x] = "/"
        return ["".join(r).replace("%", "#") for r in self.g]


def preview(rows, path, marks=None, S=18):
    """PNG com grade e numeros de coluna/linha a cada 5 tiles (para escolher os pontos)."""
    from PIL import Image, ImageDraw
    cols = {"#": (60, 62, 72), "/": (95, 98, 112), "c": (160, 110, 60), "k": (60, 120, 150), "r": (150, 150, 170),
            "v": (130, 60, 60), "A": (200, 150, 80), "B": (90, 150, 200), "T": (200, 110, 80), "D": (80, 110, 200),
            ".": (26, 28, 34)}
    h, w = len(rows), len(rows[0])
    pad = 22
    img = Image.new("RGB", (w * S + pad, h * S + pad), (0, 0, 0))
    d = ImageDraw.Draw(img)
    for y in range(h):
        for x in range(w):
            ch = rows[y][x]
            x0, y0 = pad + x * S, pad + y * S
            if ch == "/":
                d.rectangle([x0, y0, x0 + S - 1, y0 + S - 1], fill=cols["."])
                nb = lambda cx, cy: (rows[cy][cx] if 0 <= cx < w and 0 <= cy < h else "#") in "#kr/"
                n, e, s, ww = nb(x, y - 1), nb(x + 1, y), nb(x, y + 1), nb(x - 1, y)
                c = [(x0, y0), (x0 + S, y0), (x0 + S, y0 + S), (x0, y0 + S)]
                corner = 0 if n and ww else 1 if n and e else 2 if s and e else 3
                d.polygon([c[i] for i in range(4) if i != (corner + 2) % 4], fill=cols["/"])
            else:
                d.rectangle([x0, y0, x0 + S - 1, y0 + S - 1], fill=cols.get(ch, (255, 0, 255)))
    for x in range(0, w, 5):
        d.line([(pad + x * S, pad), (pad + x * S, pad + h * S)], fill=(70, 70, 40))
        d.text((pad + x * S + 2, 4), str(x), fill=(230, 230, 120))
    for y in range(0, h, 5):
        d.line([(pad, pad + y * S), (pad + w * S, pad + y * S)], fill=(70, 70, 40))
        d.text((2, pad + y * S + 2), str(y), fill=(230, 230, 120))
    for (px, py, col) in (marks or []):
        cx, cy = pad + (px + 0.5) * S, pad + (py + 0.5) * S
        d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=col)
    img.save(path)
