#!/usr/bin/env python3
"""swars_objects_physics.py – Physik-Hinweise der Original-Objekte: assets/swars_objects/physics_hints.json.

Das Spiel entscheidet zur Laufzeit selbst, was ein Objekt kann (scripts/data/swars_object_physics.gd: begehbar,
lose, fest, wie es kaputtgeht). Drei Dinge weiß es aber nur aus den Original-Karten, darum rechnet sie dieses
Werkzeug EINMAL vor:

  walk_share     Anteil der Grundfläche, den das Original als begehbar markiert hat (SW-Laufflächen, "walk
                 faces" der Karte) – Fläche der Inseln je Aufstellung / Grundfläche. Ab 0,3 ist eine "structure"
                 eine Plattform, Treppe, Rampe (dieselbe Rechnung wie die Voruntersuchung a4/a5.py).
  placed_height  wie hoch die Unterkante im Original über dem Gelände hing: Median über alle Aufstellungen von
  placed_n       (position_m.y + elevation - Gelände), auf 0,05 m gerundet, 0 unter 0,2 m; dazu die Zahl der
                 Aufstellungen. Hochstraßen, Röhren, Gleise hingen in der Luft – der Editor kann das vorschlagen.
  walk           die Original-Laufflächen des VERTRETERS (scan.json "source") im Objektraum (Dreiecksliste
                 x,y,z,..., 3 Nachkommastellen). Damit werden Treppen zu Rampen: Die Stufen sind 0,42 m hoch (zu
                 hoch für Recast), das Original legt eine schräge Lauffläche darüber. Nur, wenn mindestens 95 %
                 der Punkte in den Katalogmaßen (+0,35 m) liegen – sonst stimmt die Umrechnung für diese Form nicht,
                 und das Spiel nimmt die nach oben zeigenden Dreiecke des Modells.

Umrechnung Karte -> Objektraum genau wie tools/swars_objects_scan.py: v_lokal = rot_y(v_welt - position_m,
rotation_deg) - shift, shift = ((lo.x + hi.x) / 2, lo.y, (lo.z + hi.z) / 2) der gedrehten Punkte der Quell-glb.
Die Gebäude-glb der Karten liegen ungedreht um den SW-Gebäudepunkt (bbox_min_m = position_m + Modell-bbox).

Fehlt die Datei, läuft das Spiel trotzdem: walk_share 0 (nur die Namensregeln), placed_height = Katalog-
"elevation", Decks aus dem Modell. Zur Laufzeit wird hier nichts gerechnet – das Spiel liest nur die JSON.

Quellen (nur lesen): assets/swars_objects/catalog.json, scan.json, swars-reverse MAPnnn.json (buildings,
walk_faces.islands, heightmap) und die Gebäude-glb der Vertreter.

Aufruf:  python tools/swars_objects_physics.py     (etwa 1 min)
Ausgabe: assets/swars_objects/physics_hints.json
"""

from __future__ import annotations

import base64
import collections
import json
import math
import statistics
import sys
import time
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from swars_objects_glb import read_glb  # noqa: E402
from swars_objects_scan import MAPS, OUT, all_pos, rot_y  # noqa: E402

VALID_SHARE = 0.95     # so viele Laufflächen-Punkte müssen in den Katalogmaßen liegen
VALID_GROW = 0.35      # Maße dafür um so viel vergrößert (Geländer, gerundete Ecken, angehobene Punkte)
HEIGHT_STEP = 0.05     # placed_height gerundet
HEIGHT_MIN = 0.2       # darunter gilt die Form als "auf dem Boden"
GROUND_TOL = 0.3       # Orientierungsprobe: Gebäudepunkt so nah am Gelände = steht auf dem Boden


# ---------------------------------------------------------------------------------------------
# Gelände der Karte
# ---------------------------------------------------------------------------------------------

class Heightmap:
    """Höhenfeld einer Karte (swars_mad_to_glb.py): Werte in Zellen (Höhe / cell_m), Zeile = Form-z, Spalte =
    Form-x, Mitte center_m. transposed = die Gegenannahme (Zeile = x) für die Orientierungsprobe."""

    def __init__(self, hm: dict):
        self.w = int(hm["width"])
        self.d = int(hm["depth"])
        self.cell = float(hm["cell_m"])
        self.cx = float(hm["center_m"][0])
        self.cz = float(hm["center_m"][2])
        self.data = np.frombuffer(base64.b64decode(hm["data"]), dtype="<f4").reshape(self.d, self.w)

    def at(self, x: float, z: float, transposed: bool = False) -> float:
        fi = (x - self.cx) / self.cell + (self.w - 1) / 2.0
        fj = (z - self.cz) / self.cell + (self.d - 1) / 2.0
        if transposed:
            fi, fj = fj, fi
        i0 = int(np.clip(math.floor(fi), 0, self.w - 2))
        j0 = int(np.clip(math.floor(fj), 0, self.d - 2))
        u = min(1.0, max(0.0, fi - i0))
        v = min(1.0, max(0.0, fj - j0))
        a = self.data
        h = (a[j0, i0] * (1 - u) * (1 - v) + a[j0, i0 + 1] * u * (1 - v)
             + a[j0 + 1, i0] * (1 - u) * v + a[j0 + 1, i0 + 1] * u * v)
        return float(h) * self.cell


def island_area(isl: dict) -> float:
    """Waagerecht projizierte Fläche einer Lauf-Insel (m²)."""
    v = np.asarray(isl["vertices"], dtype=np.float64)
    total = 0.0
    for t in isl["triangles"]:
        a, b, c = v[t[0]], v[t[1]], v[t[2]]
        total += abs(float(np.cross(b - a, c - a)[1])) / 2.0
    return total


def median_height(values: list[float]) -> float:
    if not values:
        return 0.0
    m = statistics.median(values)
    if abs(m) < HEIGHT_MIN:
        return 0.0
    return round(round(m / HEIGHT_STEP) * HEIGHT_STEP, 2)


# ---------------------------------------------------------------------------------------------
# Hauptlauf
# ---------------------------------------------------------------------------------------------

def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")   # Umlaute in der Windows-Konsole
    t0 = time.time()
    catalog = json.loads((OUT / "catalog.json").read_text(encoding="utf-8"))["objects"]
    scan = {o["id"]: o for o in json.loads((OUT / "scan.json").read_text(encoding="utf-8"))["objects"]}
    by_id = {o["id"]: o for o in catalog}
    src2id = {}
    for oid, o in scan.items():
        for s in o["sources"]:
            src2id[s] = oid

    maps = []
    for mf in sorted(MAPS.glob("MAP*/MAP*.json")):
        d = json.loads(mf.read_text(encoding="utf-8"))
        maps.append(d)
    print(f"{len(maps)} Karten gelesen ({time.time() - t0:.1f} s)")

    # Orientierungsprobe des Höhenfelds: Gebäudepunkte, die auf dem Boden stehen, müssen mit der Geländehöhe
    # übereinstimmen. Beide Annahmen zählen; die bessere rechnet placed_height.
    hits = {False: 0, True: 0}
    probes = 0
    for d in maps:
        if not d.get("heightmap"):
            continue
        hm = Heightmap(d["heightmap"])
        d["_hm"] = hm
        for b in d["buildings"]:
            x, y, z = b["position_m"]
            probes += 1
            for tr in (False, True):
                if abs(y - hm.at(x, z, tr)) < GROUND_TOL:
                    hits[tr] += 1
    transposed = hits[True] > hits[False] * 1.1
    print(f"Höhenfeld-Orientierung: Zeile = z (a4.py-Annahme) {hits[False]}/{probes} Gebäudepunkte am Boden, "
          f"Zeile = x {hits[True]}/{probes} -> benutzt: {'Zeile = x' if transposed else 'Zeile = z'}")

    per = collections.defaultdict(lambda: {"bld": 0, "area": 0.0, "heights": []})
    rep_islands = {}   # id -> (Gebäude, [Inseln]) des Vertreters
    for d in maps:
        name = d["map"]
        hm = d.get("_hm")
        islands = collections.defaultdict(list)
        for isl in d.get("walk_faces", {}).get("islands", []):
            islands[isl["object"]].append(isl)
        for b in d["buildings"]:
            key = f"{name}/{b['model']}"
            oid = src2id.get(key)
            if oid is None:
                continue
            p = per[oid]
            p["bld"] += 1
            x, y, z = b["position_m"]
            ground = hm.at(x, z, transposed) if hm is not None else 0.0
            p["heights"].append(y + float(by_id[oid].get("elevation", 0.0)) - ground)
            mine = [isl for ob in b.get("objects", []) for isl in islands.get(ob, [])]
            for isl in mine:
                p["area"] += island_area(isl)
            # Vertreter: eine Aufstellung der Quell-glb aus scan.json, bevorzugt eine mit Laufflächen
            if key == scan[oid]["source"] and mine and oid not in rep_islands:
                rep_islands[oid] = (b, mine)

    objects = {}
    walk_ok = 0
    walk_bad = []
    walk_tris = 0
    for o in catalog:
        oid = o["id"]
        p = per.get(oid, {"bld": 0, "area": 0.0, "heights": []})
        sx, _sy, sz = o["size"]
        share = (p["area"] / max(1, p["bld"])) / max(0.01, sx * sz)
        rec = {"walk_share": round(share, 4), "placed_height": median_height(p["heights"]),
               "placed_n": int(p["bld"])}
        if oid in rep_islands:
            b, mine = rep_islands[oid]
            s = scan[oid]
            th = math.radians(float(s["rotation_deg"]))
            _g, parts, _extras = read_glb(MAPS / s["source"])
            rp = rot_y(all_pos(parts), th)
            lo, hi = rp.min(0), rp.max(0)
            shift = np.array([(lo[0] + hi[0]) / 2.0, lo[1], (lo[2] + hi[2]) / 2.0])
            origin = np.asarray(b["position_m"], dtype=np.float64)
            soup = []
            for isl in mine:
                v = rot_y(np.asarray(isl["vertices"], dtype=np.float64) - origin, th) - shift
                for t in isl["triangles"]:
                    soup.extend(v[list(t)])
            soup = np.asarray(soup)
            blo = np.asarray(s["bounds"][0]) - VALID_GROW
            bhi = np.asarray(s["bounds"][1]) + VALID_GROW
            inside = float(np.all((soup >= blo) & (soup <= bhi), axis=1).mean()) if len(soup) else 0.0
            if len(soup) >= 3 and inside >= VALID_SHARE:
                rec["walk"] = [round(float(c), 3) for c in soup.reshape(-1)]
                walk_ok += 1
                walk_tris += len(soup) // 3
            else:
                walk_bad.append((oid, round(inside, 2)))
        objects[oid] = rec

    mapped = sum(1 for oid in objects if per.get(oid, {}).get("bld", 0) > 0)
    print(f"{len(objects)} Objekte, {mapped} in Karten gefunden; Laufflächen: {len(rep_islands)} Vertreter mit "
          f"Inseln, {walk_ok} gültig ({walk_tris} Dreiecke), {len(walk_bad)} verworfen")
    for oid, share in walk_bad:
        print(f"  verworfen {oid} ({by_id[oid]['category']}, {by_id[oid]['name_en']}): {share:.0%} in den Maßen")
    cats = collections.defaultdict(list)
    for o in catalog:
        if objects[o["id"]]["placed_n"] > 0:
            cats[o["category"]].append(statistics.median(per[o["id"]]["heights"]))
    print("placed_height je Kategorie (Median der Mediane, m):")
    for c in sorted(cats, key=lambda k: -len(cats[k])):
        print(f"  {c:16s} {statistics.median(cats[c]):6.2f}  ({len(cats[c])} Objekte)")
    for oid in ("swo_0003", "swo_0033"):
        w = objects.get(oid, {}).get("walk")
        if w:
            ys = w[1::3]
            print(f"  Probe {oid}: Lauffläche y {min(ys):.2f}..{max(ys):.2f}, walk_share "
                  f"{objects[oid]['walk_share']:.2f}")
        else:
            print(f"  Probe {oid}: keine gültige Lauffläche")

    out = OUT / "physics_hints.json"
    lines = ['{"version": 1, "generator": "swars_objects_physics.py", "note": "walk_share = Laufflaeche/Grundflaeche '
             'im Original; placed_height = Unterkante ueber Gelaende (Median, m); walk = Original-Laufflaechen im '
             'Objektraum (x,y,z je Ecke, 3 Ecken je Dreieck)",', ' "objects": {']
    ids = sorted(objects)
    for i, oid in enumerate(ids):
        sep = "," if i < len(ids) - 1 else ""
        lines.append(f'  "{oid}": {json.dumps(objects[oid], separators=(",", ":"))}{sep}')
    lines.append(" }")
    lines.append("}")
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{out} geschrieben: {out.stat().st_size / 1024 / 1024:.2f} MB in {time.time() - t0:.1f} s")


if __name__ == "__main__":
    main()
