# Baut aus einem Figurenbild auf WEISSEM Grund ein LED-Plakat: Figur freistellen (nur der mit dem Rand
# verbundene Weissbereich -> keine Loecher in hellen Hautstellen), Randsaum entfaerben, auf einen dunklen
# Grund setzen: Synthwave-Sonne hinter dem Kopf, unscharfe Stadtlichter, leichter Schein um die Silhouette.
# Aufruf: python make_keyed_poster.py <quelle> <ziel.webp> [sonne_x sonne_y sonne_r]   (relativ, r zur Hoehe)
import sys
import numpy as np
import cv2
from PIL import Image

SRC = sys.argv[1]
OUT = sys.argv[2]
cx, cy, r = [float(x) for x in sys.argv[3:6]] if len(sys.argv) >= 6 else (0.44, 0.21, 0.19)

img = np.asarray(Image.open(SRC).convert('RGB')).astype(np.float64) / 255.0
H, W = img.shape[:2]
mn = img.min(-1)
mx = img.max(-1)

# 1) Hintergrund = fast weiss UND mit dem Bildrand verbunden
white = ((mn > 0.86) & (mx - mn < 0.10)).astype(np.uint8)
n, labels = cv2.connectedComponents(white, connectivity=4)
border = set(np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))) - {0}
bg = np.isin(labels, list(border))
# Eingeschlossene Weissflaechen (zwischen Quasten und Hals, Arm und Koerper): gross UND rein weiss -> auch Grund.
# Hautglanz ist klein und leicht getoent, der bleibt.
pure = (mn > 0.92) & (mx - mn < 0.07)
areas = np.bincount(labels.ravel())
for lab in range(1, n):
    if lab in border or areas[lab] < 40:
        continue
    region = labels == lab
    if pure[region].mean() > 0.8:
        bg |= region
# Saum: der Grund waechst bis zu 4 px in hellgraue, ungesaettigte Randpixel hinein (JPEG-Ringe an Haarkanten)
soft = (mn > 0.70) & (mx - mn < 0.12)
for _ in range(4):
    grown = cv2.dilate(bg.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    bg = bg | (grown & soft)
bg = cv2.morphologyEx(bg.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)).astype(bool)
fg = (~bg).astype(np.float64)
alpha = cv2.GaussianBlur(fg, (0, 0), 1.2)
alpha = np.clip((alpha - 0.15) / 0.7, 0, 1)
# Mischpixel am Rand (dunkles Haar ueber Weiss): Deckkraft aus der Helligkeit schaetzen. Die reine
# Vordergrundfarbe liefert das dunkelste mn in der Naehe (7x7); ein halb weisses Randpixel bekommt so ~0,5
# statt 1 – sonst bleibt ein heller Saum um die Silhouette.
ring = cv2.dilate(bg.astype(np.uint8), np.ones((7, 7), np.uint8)).astype(bool) & ~bg
inner = cv2.erode(mn.astype(np.float32), np.ones((7, 7), np.uint8)).astype(np.float64)
matte = np.clip((1.0 - mn) / np.maximum(1.0 - inner, 0.05), 0, 1)
alpha = np.where(ring, np.minimum(alpha, matte), alpha)
a3 = alpha[..., None]
# Weissen Saum entfernen: c = a*f + (1-a)*weiss  ->  f = (c - (1-a)) / a
figure = np.clip((img - (1 - a3)) / np.maximum(a3, 0.05), 0, 1)
figure = np.where(a3 > 0.02, figure, 0)


def lin(c):
    return np.where(c < 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c < 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# 2) Hintergrund, alles LINEAR
yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
u = xx / W
v = yy / H
bgl = np.zeros((H, W, 3)) + np.array([0.0015, 0.0008, 0.003])
bgl += np.array([0.002, 0.0003, 0.004]) * (1 - v)[..., None] ** 3         # oben ein Hauch Violett
# Synthwave-Sonne hinter dem Kopf: oben Orange-Rot, unten Magenta, in der unteren Haelfte waagerechte
# Schlitze, die nach unten breiter werden
d = np.sqrt(((u - cx) * W / H) ** 2 + (v - cy) ** 2) / r
disc = smooth(1.01, 0.97, d)
k = np.clip((v - (cy - r)) / (2 * r), 0, 1)                               # 0 oben ... 1 unten in der Scheibe
sun_col = (np.array([1.0, 0.22, 0.05])[None, None, :] * (1 - k)[..., None]
           + np.array([0.85, 0.02, 0.35])[None, None, :] * k[..., None])
slot_zone = np.clip((k - 0.5) / 0.5, 0, 1)
phase = np.mod((v - cy) * 85.0, 1.0)                                       # ~85 Schlitze je Bildhoehe
slots = np.where((slot_zone > 0) & (phase < 0.15 + 0.45 * slot_zone), 0.0, 1.0)
bgl += sun_col * 0.55 * (disc * slots)[..., None]
bgl += np.array([0.07, 0.003, 0.025]) * np.exp(-((d - 1.0).clip(0) ** 2) * 14.0)[..., None] * (1 - disc)[..., None]
# unscharfe Stadtlichter (Bokeh) in Rot, Magenta, Cyan – leise, eher unten und an den Seiten
rng = np.random.default_rng(1536)
lights = np.zeros((H, W, 3))
palette = [np.array([1.0, 0.05, 0.2]), np.array([0.9, 0.1, 0.8]), np.array([0.1, 0.7, 1.0]), np.array([1.0, 0.45, 0.1])]
scale = H / 1536.0
for _ in range(70):
    px, py = rng.uniform(0, W), rng.uniform(0.35, 1.0) * H
    rad = rng.uniform(8, 34) * scale
    col = palette[rng.integers(0, len(palette))] * rng.uniform(0.02, 0.09)
    dd = np.sqrt((xx - px) ** 2 + (yy - py) ** 2) / rad
    lights += col * smooth(1.0, 0.75, dd)[..., None]
lights = cv2.GaussianBlur(lights, (0, 0), 2.0)
bgl += lights * (1 - disc)[..., None]
# senkrechte Neonstreifen weit hinten (Hochhauskanten), sehr schwach
for x0, col in [(0.08, (0.9, 0.05, 0.4)), (0.93, (0.1, 0.6, 1.0)), (0.97, (1.0, 0.1, 0.3))]:
    band = np.exp(-((u - x0) * W / 3.0) ** 2) * smooth(0.25, 0.9, v)
    bgl += np.array(col) * 0.10 * band[..., None]
# Vignette
vig = 1 - 0.55 * smooth(0.45, 0.95, np.sqrt(((u - 0.5) * 1.1) ** 2 + ((v - 0.45) * 0.9) ** 2))
bgl *= vig[..., None]
# 3) leichter roter Schein um die Silhouette (nur ausserhalb der Figur zu sehen)
halo = cv2.GaussianBlur(fg, (0, 0), 14 * scale) * (1 - cv2.GaussianBlur(fg, (0, 0), 2))
bgl += np.array([0.30, 0.008, 0.07]) * (halo * 0.18)[..., None]

# 4) Zusammensetzen in linear
out_lin = lin(figure) * a3 + bgl * (1 - a3)
out = srgb(out_lin)
im = Image.fromarray(np.round(out * 255).astype(np.uint8))
im.save(OUT, 'WEBP', lossless=True, quality=100, method=6)
print('saved', OUT, im.size, 'bg share %.1f %%' % (100 * bg.mean()))
