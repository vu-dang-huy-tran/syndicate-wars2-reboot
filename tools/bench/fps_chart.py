"""fps_chart.py – FPS je Messstand (Basis, Welle 1, …) als Bild für den Nutzer (PIL, kein matplotlib vorhanden).
Liest bench/results.jsonl (eine Zeile je Lauf: {"tag", "results": {"STRASSE": {...}, "GEFECHT": {...}}}).
Je Szene ein Feld (kleine Vielfache, gemeinsame Skala), je Stand ein Balken = Mittel der Läufe, Punkte = Einzelläufe,
Zahl darüber, Abweichung zur Basis darunter. Basis grau, Vergleichsstände blau.
Aufruf: python fps_chart.py <results.jsonl> <out.png> [tag1 tag2 …]  (Reihenfolge der Stände; Standard: Reihenfolge im Log)"""
import json, sys
from PIL import Image, ImageDraw, ImageFont

SRC, OUT = sys.argv[1], sys.argv[2]
order = sys.argv[3:]
LABEL = {"basis": "Basis", "welle7opt": "7 optim."}

runs = {}
paired = {}   # Stand -> Basis-Läufe aus derselben Messreihe (abwechselnd gemessen: Basis direkt davor)
last_basis = None
for line in open(SRC, encoding="utf-8"):
    line = line.strip()
    if not line:
        continue
    r = json.loads(line)
    runs.setdefault(r["tag"], []).append(r["results"])
    if r["tag"] == "basis":
        last_basis = r["results"]
    elif last_basis:
        paired.setdefault(r["tag"], []).append(last_basis)
tags = order or list(runs.keys())
tags = [t for t in tags if t in runs]

SCENES = [("STRASSE", "Straße – Trupp läuft, Kamera folgt"), ("GEFECHT", "Gefecht – Dauerfeuer am Safehouse")]
W, H = 1600, 900
S = 2   # Überabtastung für glatte Kanten
img = Image.new("RGB", (W * S, H * S), "#fcfcfb")
d = ImageDraw.Draw(img)
F = lambda size, bold=False: ImageFont.truetype("C:/Windows/Fonts/%s" % ("seguisb.ttf" if bold else "segoeui.ttf"), size * S)
INK, INK2, MUTED, GRID = "#0b0b0b", "#52514e", "#8a8984", "#e6e5e0"
BASE, STAND = "#a3a29c", "#2a78d6"

d.text((60 * S, 36 * S), "FPS – ec01, gleiche Messfahrt je Stand", font=F(34, True), fill=INK)
import os
SUB = os.environ.get("CHART_SUB", "Balken = Mittel der Läufe, Punkte = Einzelläufe. Höher ist besser.")
d.text((60 * S, 84 * S), SUB, font=F(20), fill=INK2)

vmax = 0
for t in tags:
    for r in runs[t]:
        for key, _ in SCENES:
            vmax = max(vmax, r[key]["fps"])
top = (int(vmax / 20) + 1) * 20

panel_w = (W - 120 - 60) / len(SCENES)
y0, y1 = 170, H - 130
for p, (key, title) in enumerate(SCENES):
    x0 = 60 + p * (panel_w + 60)
    x1 = x0 + panel_w
    d.text((x0 * S, (y0 - 40) * S), title, font=F(24, True), fill=INK)
    for v in range(0, top + 1, 20):
        y = y1 - (y1 - y0 - 30) * v / top
        d.line([(x0 * S, y * S), (x1 * S, y * S)], fill=GRID, width=S)
        d.text(((x0 - 8) * S, y * S), str(v), font=F(16), fill=MUTED, anchor="rm")
    base = None
    if "basis" in runs:
        base = sum(r[key]["fps"] for r in runs["basis"]) / len(runs["basis"])
    n = len(tags)
    slot = panel_w / max(n, 1)
    bw = min(110, slot * 0.55)
    for i, t in enumerate(tags):
        vals = [r[key]["fps"] for r in runs[t]]
        mean = sum(vals) / len(vals)
        cx = x0 + slot * (i + 0.5)
        yt = y1 - (y1 - y0 - 30) * mean / top
        col = BASE if t == "basis" else STAND
        d.rounded_rectangle([((cx - bw / 2) * S, yt * S), ((cx + bw / 2) * S, y1 * S)], radius=4 * S, fill=col)
        d.rectangle([((cx - bw / 2) * S, (y1 - 4) * S), ((cx + bw / 2) * S, y1 * S)], fill=col)
        for v in vals:
            yv = y1 - (y1 - y0 - 30) * v / top
            d.ellipse([((cx - 6) * S, (yv - 6) * S), ((cx + 6) * S, (yv + 6) * S)], fill="#fcfcfb", outline=INK, width=2 * S)
        ytop = min([yt] + [y1 - (y1 - y0 - 30) * v / top for v in vals])
        d.text((cx * S, (ytop - 14) * S), "%.1f" % mean, font=F(22, True), fill=INK, anchor="mb")
        d.text((cx * S, (y1 + 26) * S), LABEL.get(t, t.replace("welle", "Welle ")), font=F(18), fill=INK2, anchor="mt")
        if base and t != "basis":
            ref = paired.get(t)
            ref_mean = sum(q[key]["fps"] for q in ref) / len(ref) if ref else base
            delta = (mean / ref_mean - 1) * 100
            d.text((cx * S, (y1 + 52) * S), "%+.1f %%" % delta, font=F(18, True), fill=INK, anchor="mt")
    d.line([(x0 * S, y1 * S), (x1 * S, y1 * S)], fill=INK2, width=S)

img = img.resize((W, H), Image.LANCZOS)
img.save(OUT)
print("gespeichert", OUT, "Stände", tags)
