"""Copia as imagens dos mapas renderizadas pelo jogo (--mapthumbs) para assets/ui/maps/<id>.jpg.

Uso: Godot --path . -- --mapthumbs   (gera em user://mapthumbs)
     python tools/maps/import_thumbs.py
"""
import glob
import os

from PIL import Image

SRC = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "Strike Go", "mapthumbs")
DST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "maps")

os.makedirs(DST, exist_ok=True)
for f in sorted(glob.glob(os.path.join(SRC, "*.png"))):
    im = Image.open(f).convert("RGB")
    if im.width > 800:
        im = im.resize((800, round(im.height * 800 / im.width)), Image.LANCZOS)
    out = os.path.join(DST, os.path.basename(f)[:-4] + ".jpg")
    im.save(out, quality=86, optimize=True)
    print(out, im.size, os.path.getsize(out) // 1024, "KB")
