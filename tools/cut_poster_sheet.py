# Schneidet den Plakatbogen (7 Plakate auf grauem Grund) in Einzelbilder. Grau = neutral und mittelhell;
# ein Plakat ist eine zusammenhaengende Flaeche, die davon abweicht.
import os
import numpy as np
import cv2
from PIL import Image

SRC = os.path.expanduser('~/Downloads/Gemini_Generated_Image_ga0pk1ga0pk1ga0p.jfif')
OUT = os.path.dirname(os.path.abspath(__file__))
img = np.asarray(Image.open(SRC).convert('RGB')).astype(np.int32)
H, W = img.shape[:2]
# Grundfarbe aus den Ecken
corners = np.concatenate([img[:20, :20].reshape(-1, 3), img[:20, -20:].reshape(-1, 3), img[-20:, :20].reshape(-1, 3), img[-20:, -20:].reshape(-1, 3)])
bg = np.median(corners, 0)
diff = np.abs(img - bg).max(-1)
mask = (diff > 18).astype(np.uint8)
mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
n, labels, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
boxes = []
for i in range(1, n):
    x, y, w, h, area = stats[i]
    if w > 80 and h > 120 and area > 0.5 * w * h:
        boxes.append((x, y, w, h))
boxes.sort(key=lambda b: (round(b[1] / 150), b[0]))
print('background', bg, 'found', len(boxes))
for x, y, w, h in boxes:
    print(x, y, w, h, 'aspect %.3f' % (w / h))
    # 2 px nach innen: der helle Rand des Kartons soll nicht mit
    crop = Image.fromarray(img[y + 2:y + h - 2, x + 2:x + w - 2].astype(np.uint8))
    crop.save(os.path.join(OUT, 'sheet_%d_%d.png' % (x, y)))
