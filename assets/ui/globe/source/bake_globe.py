# bake_globe.py – backt die Karte der Holo-Weltkugel des Ladeschirms (scripts/ui/loading/loading_globe.gdshader).
#
# EINE Textur, drei Kanäle, equirektangulär (u = (lon + 180) / 360, v = (90 - lat) / 180 – dieselbe Zählung wie
# world_cities.gd):
#   R  Küstenlinie, ~1,3 Texel breit, kantengeglättet (Natural Earth 1:110m, ne_110m_land.geojson)
#   G  Landmaske, kantengeglättet (dieselben Polygone gefüllt)
#   B  Stadtlichter (NASA Black Marble, earth_night_3600.jpg): nur das GELBE Licht, die blaue Landtönung des Fotos fällt
#      weg – sonst läge auf jedem Kontinent ein Grauschleier statt einzelner Lichtpunkte.
# Warum gebacken statt zur Laufzeit: Ein Shader kann keine Polygone füllen, und 127 Polygone je Bild in GDScript zu
# rastern hieße eine Sekunde Ladezeit vor dem Ladeschirm. Die Glühkante der Küsten holt sich der Shader aus den
# Mipmaps (höhere Stufe = weicher) – deshalb hier nur die scharfe Linie.
#
# Aufruf (Projektwurzel): python assets/ui/globe/source/bake_globe.py
# Liegt mit den Quellen in source/ (.gdignore): Godot importiert hier nichts, nur globe_holo.png eine Ebene höher.
# Die Fotos (earth_night_3600.jpg = Quelle der Stadtlichter, earth_day_5400.jpg = ungenutzt) liegen deshalb auch hier:
# im Spiel braucht sie niemand, importiert wären es 12 MB Texturen im Export.

import json
import os

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "globe_holo.png")
NIGHT = os.path.join(HERE, "earth_night_3600.jpg")
LAND = os.path.join(HERE, "ne_110m_land.geojson")

W, H = 2048, 1024
SS = 4                     # Überabtastung beim Rastern (8192 x 4096), danach Kastenfilter = Kantenglättung
COAST_WIDTH = 5            # in Überabtast-Pixeln: 5 / 4 ≈ 1,25 Texel


def to_px(lon, lat):
    return ((lon + 180.0) / 360.0 * W * SS, (90.0 - lat) / 180.0 * H * SS)


def is_cut(a, b):
    # Schnittkanten der Polygone sind keine Küste: Datumsgrenze (±180°) und der Südrand der Antarktis (−90°)
    if abs(a[0]) > 179.99 and abs(b[0]) > 179.99:
        return True
    return a[1] < -89.9 and b[1] < -89.9


def main():
    data = json.load(open(LAND, encoding="utf-8"))
    land = Image.new("L", (W * SS, H * SS), 0)
    coast = Image.new("L", (W * SS, H * SS), 0)
    dl = ImageDraw.Draw(land)
    dc = ImageDraw.Draw(coast)
    for feature in data["features"]:
        geom = feature["geometry"]
        polys = [geom["coordinates"]] if geom["type"] == "Polygon" else geom["coordinates"]
        for rings in polys:
            for i, ring in enumerate(rings):
                pts = [to_px(p[0], p[1]) for p in ring]
                dl.polygon(pts, fill=255 if i == 0 else 0)
                for a, b in zip(ring, ring[1:]):
                    if not is_cut(a, b):
                        dc.line([to_px(*a), to_px(*b)], fill=255, width=COAST_WIDTH)
    land = land.resize((W, H), Image.BOX)
    coast = coast.resize((W, H), Image.BOX)

    night = np.asarray(Image.open(NIGHT).convert("RGB").resize((W, H), Image.LANCZOS)).astype(np.float32) / 255.0
    warm = np.minimum(night[..., 0], night[..., 1]) - night[..., 2] * 0.35
    lights = np.clip((warm - 0.04) / 0.62, 0.0, 1.0) ** 1.15

    rgb = np.stack([
        np.asarray(coast, dtype=np.float32) / 255.0,
        np.asarray(land, dtype=np.float32) / 255.0,
        lights,
    ], axis=-1)
    Image.fromarray((np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(OUT, optimize=True)
    land_share = float(np.mean(np.asarray(land) > 127))
    lit_on_land = float(np.mean(lights[np.asarray(land) > 127] > 0.1))
    lit_on_sea = float(np.mean(lights[np.asarray(land) <= 127] > 0.1))
    print("geschrieben", os.path.normpath(OUT), "Land %.3f, Licht>0,1 an Land %.4f, auf See %.4f"
          % (land_share, lit_on_land, lit_on_sea))


if __name__ == "__main__":
    main()
