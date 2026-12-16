#!/usr/bin/env python3
"""swars_objects_atlas.py – Texturen für die aufgewerteten SW-Objekte (assets/swars_objects/atlas/).

Alle Objekte zeigen in denselben Original-Atlas (6 Texturseiten, 1024 x 512, 32-px-Felder). Daraus entstehen:
  swmap_atlas.png     Original (Palette PAL0) - für den "Vorher"-Look und als Farbquelle
  swo_atlas_2x.png    2x vergrößert mit EPX/Scale2x: Treppen an schrägen Kanten und Rundungen werden glatt,
                      harte Kanten bleiben hart (kein Weichzeichnen wie bei bilinear/Lanczos). Der Shader liest ihn
                      linear gefiltert - aus 8-px-Klötzen wird eine weiche, aber scharfe Zeichnung.
  material_ids.png    Kopie aus swars-reverse: R = Materialnummer je Pixel (material_map.json), G = Wärme
  swo_windows.png     Fenster und Leuchtschriften als Einzelteile (deckungsgleich mit dem Atlas, Nearest lesen):
                        R = Zufallswert des Teils (0 = kein Teil)
                        G, B = Versatz zur Teilmitte in Atlaspixeln, 128 + 4 * dx / dy (Viertelpixel)
                        A = Art: 255 leuchtendes Fenster, 170 dunkles Fenster, 85 Leuchtschrift/Lampe
                      Der Shader rechnet damit je Fenster die Mitte im Objektraum aus und würfelt daraus, welches
                      Fenster nachts brennt - jedes Fenster für sich, obwohl alle Wände dasselbe Feld benutzen.
                      Große Glasflächen werden in Scheiben zu höchstens 8 x 8 Pixeln geteilt.
  swo_winsize.png     zum selben Teil: R, G = halbe Breite/Höhe in Achtelpixeln, B = Pixelzahl, A = 255
                      (für die Zimmer hinter den Scheiben, Interior Mapping im Shader)

Aufruf:  python tools/swars_objects_atlas.py      (etwa 2 s)
"""

from __future__ import annotations

import json
import random
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

GAME = Path(__file__).resolve().parent.parent
SRC = GAME.parent / "swars-reverse" / "assets" / "materials"
OUT = GAME / "assets" / "swars_objects" / "atlas"
CELL = 32
PANE = 8


def epx(img: np.ndarray) -> np.ndarray:
    """Scale2x (EPX): verdoppelt Pixelgrafik, rundet Diagonalen, ohne neue Farben zu erfinden."""
    p = img.astype(np.int32)
    h, w, _ = p.shape
    pad = np.pad(p, ((1, 1), (1, 1), (0, 0)), mode="edge")
    P = pad[1:-1, 1:-1]
    A = pad[:-2, 1:-1]
    D = pad[2:, 1:-1]
    C = pad[1:-1, :-2]
    B = pad[1:-1, 2:]

    def eq(x, y):
        return (x == y).all(-1)

    # nicht über Feldgrenzen (32 px) hinweg glätten - dort stoßen fremde Texturen aneinander
    yy, xx = np.mgrid[0:h, 0:w]
    top = (yy % CELL) == 0
    bot = (yy % CELL) == CELL - 1
    left = (xx % CELL) == 0
    right = (xx % CELL) == CELL - 1
    o = np.zeros((h * 2, w * 2, p.shape[2]), np.int32)
    c1 = eq(C, A) & ~eq(C, D) & ~eq(A, B) & ~top & ~left
    c2 = eq(A, B) & ~eq(A, C) & ~eq(B, D) & ~top & ~right
    c3 = eq(D, C) & ~eq(D, B) & ~eq(C, A) & ~bot & ~left
    c4 = eq(B, D) & ~eq(B, A) & ~eq(D, C) & ~bot & ~right
    o[0::2, 0::2] = np.where(c1[..., None], A, P)
    o[0::2, 1::2] = np.where(c2[..., None], B, P)
    o[1::2, 0::2] = np.where(c3[..., None], C, P)
    o[1::2, 1::2] = np.where(c4[..., None], D, P)
    return o.astype(np.uint8)


def components(mask: np.ndarray):
    """4er-Zusammenhangskomponenten innerhalb einer Maske -> Liste von (ys, xs)."""
    h, w = mask.shape
    seen = np.zeros_like(mask)
    out = []
    for y0, x0 in zip(*np.nonzero(mask)):
        if seen[y0, x0]:
            continue
        stack = [(y0, x0)]
        seen[y0, x0] = True
        ys, xs = [], []
        while stack:
            y, x = stack.pop()
            ys.append(y)
            xs.append(x)
            for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        out.append((np.array(ys), np.array(xs)))
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    atlas = np.array(Image.open(SRC / "palettes" / "atlas_pal0.png").convert("RGBA"))
    Image.fromarray(atlas).save(OUT / "swmap_atlas.png", optimize=True)
    Image.fromarray(epx(atlas)).save(OUT / "swo_atlas_2x.png", optimize=True)
    shutil.copyfile(SRC / "material_ids.png", OUT / "material_ids.png")
    mm = json.loads((SRC / "material_map.json").read_text(encoding="utf-8"))
    ids_of = mm["id_map"]["ids"]
    ids = np.array(Image.open(SRC / "material_ids.png"))[:, :, 0]
    h, w = ids.shape
    out = np.zeros((h, w, 4), np.uint8)
    out[:, :, 1] = 128
    out[:, :, 2] = 128
    size = np.zeros((h, w, 4), np.uint8)
    rng = random.Random(1996)
    kinds = [(ids_of["window_lit"], 255), (ids_of["window"], 170), (ids_of["sign_lit"], 85), (ids_of["lamp"], 85)]
    count = {170: 0, 255: 0, 85: 0}
    lum = (atlas[:, :, :3].astype(np.float32) * [0.299, 0.587, 0.114]).sum(-1)
    frames = 0
    for cy in range(0, h, CELL):
        for cx in range(0, w, CELL):
            cell = ids[cy:cy + CELL, cx:cx + CELL]
            for mid, kind in kinds:
                mask = cell == mid
                if not mask.any():
                    continue
                if kind != 85:
                    # gemalte Scheiben sind heller als ihre Sprossen: nur die hellen Pixel sind Glas, die dunklen
                    # bleiben Rahmen (Art 0) - so bekommt jedes gemalte Fenster sein eigenes Licht
                    lc = lum[cy:cy + CELL, cx:cx + CELL][mask]
                    p10, p90 = np.percentile(lc, 10), np.percentile(lc, 90)
                    if p90 - p10 >= 25:
                        pane = mask & (lum[cy:cy + CELL, cx:cx + CELL] > (p10 + p90) / 2)
                        frames += int(mask.sum() - pane.sum())
                        mask = pane
                for ys, xs in components(mask):
                    if kind != 85 and len(ys) < 2:
                        continue
                    y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
                    # große Fensterflächen in Scheiben teilen (Leuchtschriften bleiben ein Stück)
                    if kind != 85 and (y1 - y0 >= 12 or x1 - x0 >= 12):
                        ny = max(1, round((y1 - y0 + 1) / PANE))
                        nx = max(1, round((x1 - x0 + 1) / PANE))
                        sy = (y1 - y0 + 1) / ny
                        sx = (x1 - x0 + 1) / nx
                        ty = np.minimum(((ys - y0) / sy).astype(int), ny - 1)
                        tx = np.minimum(((xs - x0) / sx).astype(int), nx - 1)
                        groups = {}
                        for i, key in enumerate(zip(ty, tx)):
                            groups.setdefault(key, []).append(i)
                        pieces = [(ys[g], xs[g], y0 + (k[0] + 0.5) * sy - 0.5, x0 + (k[1] + 0.5) * sx - 0.5,
                                   sy / 2.0, sx / 2.0)
                                  for k, g in ((k, np.array(v)) for k, v in groups.items())]
                    else:
                        pieces = [(ys, xs, (y0 + y1) / 2.0, (x0 + x1) / 2.0, (y1 - y0 + 1) / 2.0,
                                   (x1 - x0 + 1) / 2.0)]
                    for pys, pxs, my, mx, hy, hx in pieces:
                        r = rng.randint(1, 255)
                        gy = pys + cy
                        gx = pxs + cx
                        out[gy, gx, 0] = r
                        out[gy, gx, 1] = np.clip(np.round(128 + 4 * (mx - pxs)), 0, 255).astype(np.uint8)
                        out[gy, gx, 2] = np.clip(np.round(128 + 4 * (my - pys)), 0, 255).astype(np.uint8)
                        out[gy, gx, 3] = kind
                        size[gy, gx, 0] = min(255, int(round(hx * 8)))
                        size[gy, gx, 1] = min(255, int(round(hy * 8)))
                        size[gy, gx, 2] = min(255, len(pys))
                        size[gy, gx, 3] = 255
                        count[kind] += 1
    Image.fromarray(out).save(OUT / "swo_windows.png", optimize=True)
    Image.fromarray(size).save(OUT / "swo_winsize.png", optimize=True)
    print("Teile: leuchtende Fenster %d, dunkle Fenster %d, Leuchtschrift/Lampe %d, Rahmenpixel %d"
          % (count[255], count[170], count[85], frames))
    for f in sorted(OUT.glob("*.png")):
        print(f"  {f.name}: {f.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
