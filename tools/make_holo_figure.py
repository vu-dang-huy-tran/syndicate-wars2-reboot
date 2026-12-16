# Freigestellte Figur mit ALPHA-Kanal für holo_figure.gdshader (Hologramm auf dem Startplatz / vor Clubs).
# Dieselbe Freistellung wie make_keyed_poster.py (Randflutung, eingeschlossene Weißinseln, Saum-Matting), aber statt
# eines neuen Hintergrunds bleibt der Grund durchsichtig (RGBA). Der Weiß-Key im Shader wird damit überflüssig –
# er fräße sonst weiße Fächerstreben und Blüten aus der Figur.
# Aufruf: python make_holo_figure.py <quelle> <ziel.webp>
import sys
import numpy as np
import cv2
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
img = np.asarray(Image.open(SRC).convert('RGB')).astype(np.float64) / 255.0
H, W = img.shape[:2]
mn = img.min(-1)
mx = img.max(-1)
white = ((mn > 0.86) & (mx - mn < 0.10)).astype(np.uint8)
n, labels = cv2.connectedComponents(white, connectivity=4)
border = set(np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))) - {0}
bg = np.isin(labels, list(border))
pure = (mn > 0.92) & (mx - mn < 0.07)
areas = np.bincount(labels.ravel())
for lab in range(1, n):
    if lab in border or areas[lab] < 40:
        continue
    region = labels == lab
    if pure[region].mean() > 0.8:
        bg |= region
soft = (mn > 0.70) & (mx - mn < 0.12)
for _ in range(4):
    grown = cv2.dilate(bg.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool)
    bg = bg | (grown & soft)
bg = cv2.morphologyEx(bg.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)).astype(bool)
fg = (~bg).astype(np.float64)
alpha = cv2.GaussianBlur(fg, (0, 0), 1.2)
alpha = np.clip((alpha - 0.15) / 0.7, 0, 1)
ring = cv2.dilate(bg.astype(np.uint8), np.ones((7, 7), np.uint8)).astype(bool) & ~bg
inner = cv2.erode(mn.astype(np.float32), np.ones((7, 7), np.uint8)).astype(np.float64)
matte = np.clip((1.0 - mn) / np.maximum(1.0 - inner, 0.05), 0, 1)
alpha = np.where(ring, np.minimum(alpha, matte), alpha)
a3 = alpha[..., None]
figure = np.clip((img - (1 - a3)) / np.maximum(a3, 0.05), 0, 1)
figure = np.where(a3 > 0.02, figure, 0)
rgba = np.concatenate([figure, alpha[..., None]], -1)
Image.fromarray(np.round(rgba * 255).astype(np.uint8), 'RGBA').save(OUT, 'WEBP', lossless=True, quality=100, method=6)
print('saved', OUT, (W, H), 'transparent %.1f %%' % (100 * (alpha < 0.05).mean()))
