#!/usr/bin/env python3
"""swars_objects_scan.py – Schritt 1 der Objekt-Pipeline: alle Gebäudeformen der 37 Original-SW-Karten einlesen,
Doppelte zusammenlegen, jede eindeutige Form ausrichten und als eigene glb ins Spiel kopieren.

Quelle (nur lesen): swars-reverse/assets/models/swars_maps/MAPnnn/buildings/*.glb (tools/swars_mad_to_glb.py,
142 SW-Einheiten = 1 m, Z gespiegelt) und die Lagepläne MAPnnn.json (Typ, Zahl der Aufstellungen).

Zusammenlegen in drei Stufen (alle Zahlen landen in scan.json -> "stats"):
  1. exakt:    Positionen (1/284 m), UVs (1/2048) und Indizes gleich, bezogen auf die Grundflächenmitte
  2. Topologie: gleiche Materialklassen, UVs und Indizes - die Karten enthalten dieselbe Form oft GEDREHT
               (die Drehung steckt in den Punkten) oder leicht verschoben
  3. gleich aussehend: innerhalb einer Topologie per Drehung um Y (2D-Procrustes, Punktreihenfolge ist gleich)
               deckungsgleich bis max(10 cm, 2 % der Größe) -> EIN Katalogobjekt
Formen gleicher Topologie, die sich stärker unterscheiden (andere Höhe, andere Breite), sind eigene Objekte mit
gemeinsamer "family".

Ausrichtung jedes Objekts (in die kopierte glb eingebacken, das Spiel braucht keine Verschiebung mehr):
  - Drehung um Y, bei der die Grundfläche am kleinsten ist (Häuser stehen achsparallel); gerundet auf 0°, wenn
    das weniger als 0,5° ausmacht
  - Vorderseite +Z (Godot: Vector3.MODEL_FRONT): Bildschirm (Billboard) zeigt nach +Z, sonst liegt die lange
    Seite auf X und die Seite mit mehr Leuchtreklame/Fenstern zeigt nach +Z
  - Ursprung = Mitte der Grundfläche, y = 0 am tiefsten Punkt. Hing die Form im Original höher als 0,5 m über
    ihrem SW-Gebäudepunkt (Hochstraßen, Röhren, Billboards), steht die Höhe als "elevation" im Katalog.

Kollision: Oberfläche in ein Voxelraster (0,25 m .. Größe/48), von außen fluten (unten zu, damit bodenlose Häuser
voll werden, Durchfahrten und Brücken bleiben offen), gefüllte Voxel gierig zu höchstens 16 Quadern zusammenfassen.

Aufruf:  python tools/swars_objects_scan.py            (etwa 3 min)
Ausgabe: assets/swars_objects/models/<id>.glb, assets/swars_objects/scan.json
"""

from __future__ import annotations

import collections
import hashlib
import json
import math
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from swars_objects_glb import GlbWriter, Prim, bake_edges, read_glb  # noqa: E402

GAME = Path(__file__).resolve().parent.parent
SRC = GAME.parent / "swars-reverse"
MAPS = SRC / "assets" / "models" / "swars_maps"
MAT = SRC / "assets" / "materials"
OUT = GAME / "assets" / "swars_objects"

TOL_ABS, TOL_REL = 0.10, 0.02
MAX_BOXES = 16
FLOAT_MIN = 0.5
ATLAS_W, ATLAS_H = 1024, 512


# ---------------------------------------------------------------------------------------------
# Einlesen
# ---------------------------------------------------------------------------------------------

def load_sources():
    """Alle glb mit Karte, Typ und Zahl der Aufstellungen."""
    out = []
    for mdir in sorted(MAPS.glob("MAP*")):
        js = mdir / f"{mdir.name}.json"
        if not js.exists():
            continue
        meta = json.loads(js.read_text(encoding="utf-8"))
        for m in meta.get("models", []):
            f = mdir / m["file"]
            if f.exists():
                out.append({"map": mdir.name, "file": f, "type": m["type"], "instances": m.get("instances", 1),
                            "model_index": m["index"]})
    return out


def flat(parts):
    """Alle Prims eines Modells mit Teilnummer."""
    return [(pi, p) for pi, pt in enumerate(parts) for p in pt.prims]


def all_pos(parts):
    ps = [p.pos for _pi, p in flat(parts)]
    return np.concatenate(ps) if ps else np.zeros((1, 3))


def topo_key(parts) -> str:
    h = hashlib.sha1()
    for pt in parts:
        h.update(b"part")
        for p in sorted(pt.prims, key=lambda q: q.cls):
            h.update(p.cls.encode())
            h.update(np.round(p.uv * 2048).astype(np.int64).tobytes())
            h.update(p.idx.astype(np.int64).tobytes())
    return h.hexdigest()


def exact_key(parts) -> str:
    pos = all_pos(parts)
    lo, hi = pos.min(0), pos.max(0)
    c = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
    h = hashlib.sha1()
    for pt in parts:
        h.update(b"part")
        for p in sorted(pt.prims, key=lambda q: q.cls):
            h.update(p.cls.encode())
            h.update(np.round((p.pos - c) * 284).astype(np.int64).tobytes())
            h.update(np.round(p.uv * 2048).astype(np.int64).tobytes())
            h.update(p.idx.astype(np.int64).tobytes())
    return h.hexdigest()


def ordered_pos(parts):
    """Positionen in der Reihenfolge des Topologie-Schlüssels (Prims je Teil nach Klasse sortiert)."""
    ps = []
    for pt in parts:
        for p in sorted(pt.prims, key=lambda q: q.cls):
            ps.append(p.pos)
    return np.concatenate(ps) if ps else np.zeros((1, 3))


def rot_match(a, b):
    """Beste Drehung um Y, die a (zentriert) auf b (zentriert) legt -> (Winkel, größte Abweichung in m)."""
    ax, az = a[:, 0], a[:, 2]
    bx, bz = b[:, 0], b[:, 2]
    s1 = float((ax * bx + az * bz).sum())
    s2 = float((az * bx - ax * bz).sum())
    th = math.atan2(s2, s1)
    c, s = math.cos(th), math.sin(th)
    rx = c * ax + s * az
    rz = -s * ax + c * az
    err = float(np.sqrt((rx - bx) ** 2 + (rz - bz) ** 2 + (a[:, 1] - b[:, 1]) ** 2).max())
    return th, err


# ---------------------------------------------------------------------------------------------
# Ausrichten
# ---------------------------------------------------------------------------------------------

def rot_y(v, th):
    """Dreht Punkte/Normalen um Y (rechte Hand, +th = gegen den Uhrzeigersinn von oben)."""
    c, s = math.cos(th), math.sin(th)
    out = v.copy()
    out[:, 0] = c * v[:, 0] + s * v[:, 2]
    out[:, 2] = -s * v[:, 0] + c * v[:, 2]
    return out


def footprint_area(pos, th):
    r = rot_y(pos, th)
    return float(np.ptp(r[:, 0]) * np.ptp(r[:, 2]))


def best_angle(pos):
    """Winkel (0..90°) mit der kleinsten achsparallelen Grundfläche."""
    xz = pos[:, [0, 2]]
    # konvexe Hülle wäre genauer; die Punkte der SW-Modelle sind wenige, darum reicht die Suche
    best = (footprint_area(pos, 0.0), 0.0)
    for deg in np.arange(0.5, 90.0, 0.5):
        a = footprint_area(pos, math.radians(deg))
        if a < best[0] - 1e-6:
            best = (a, math.radians(deg))
    th = best[1]
    for step in (0.1, 0.02):
        for d in np.arange(-5, 6) * step:
            t = th + math.radians(d)
            a = footprint_area(pos, t)
            if a < best[0] - 1e-6:
                best = (a, t)
        th = best[1]
    a0 = footprint_area(pos, 0.0)
    # achsparallel lassen, wenn es kaum etwas bringt (0,5 % Fläche) - dann bleiben die Originalkanten exakt
    if a0 <= best[0] * 1.005 or not np.isfinite(best[0]) or xz.shape[0] < 3:
        return 0.0
    return best[1]


def tri_areas_normals(p: Prim):
    v = p.pos[p.idx]
    cr = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    area = np.linalg.norm(cr, axis=1) * 0.5
    n = cr / np.maximum(np.linalg.norm(cr, axis=1, keepdims=True), 1e-12)
    return area, n


# ---------------------------------------------------------------------------------------------
# Materialstatistik (Atlas + Material-ID-Karte aus swars-reverse)
# ---------------------------------------------------------------------------------------------

class Materials:
    def __init__(self):
        mm = json.loads((MAT / "material_map.json").read_text(encoding="utf-8"))
        self.names = {int(v): k for k, v in mm["id_map"]["ids"].items()}
        self.names[0] = "flat"
        self.ids = np.array(Image.open(MAT / "material_ids.png"))[:, :, 0]
        self.atlas = np.array(Image.open(MAT / "palettes" / "atlas_pal0.png").convert("RGBA")).astype(np.float32)

    def sample(self, prims, parts_weight=None):
        """Flächenanteile je Material (Pixelmaske), mittlere Farbe je Material, Gesamtfarbe."""
        bary = np.array([[1, 1, 1], [4, 1, 1], [1, 4, 1], [1, 1, 4], [2, 2, 1], [2, 1, 2], [1, 2, 2],
                         [6, 1, 1], [1, 6, 1], [1, 1, 6]], dtype=np.float64)
        bary /= bary.sum(1, keepdims=True)
        area_by = collections.Counter()
        col_by = collections.defaultdict(lambda: np.zeros(3))
        cls_area = collections.Counter()
        for p in prims:
            area, _n = tri_areas_normals(p)
            uv = p.uv[p.idx]  # (T,3,2)
            pts = np.einsum("sk,tkd->tsd", bary, uv)  # (T,S,2)
            px = np.clip((pts[..., 0] * ATLAS_W).astype(int), 0, ATLAS_W - 1)
            py = np.clip((pts[..., 1] * ATLAS_H).astype(int), 0, ATLAS_H - 1)
            ids = self.ids[py, px]
            cols = self.atlas[py, px, :3]
            w = np.repeat(area[:, None] / len(bary), len(bary), axis=1)
            cls_area[p.cls] += float(area.sum())
            if p.cls == "screen":
                area_by["screen"] += float(area.sum())
                continue
            for mid in np.unique(ids):
                m = ids == mid
                name = self.names.get(int(mid), "flat")
                a = float(w[m].sum())
                area_by[name] += a
                col_by[name] += (cols[m] * w[m][:, None]).sum(0)
        total = sum(area_by.values()) or 1.0
        mats = {k: round(v / total, 4) for k, v in sorted(area_by.items(), key=lambda kv: -kv[1]) if v / total >= 0.005}
        colours = {k: [int(round(c)) for c in (col_by[k] / max(area_by[k], 1e-9))] for k in mats if k in col_by}
        allcol = sum((col_by[k] for k in col_by), np.zeros(3)) / max(sum(area_by[k] for k in col_by), 1e-9)
        return mats, colours, [int(round(c)) for c in allcol], {k: round(v, 2) for k, v in cls_area.items()}


# ---------------------------------------------------------------------------------------------
# Kollision: Voxel -> Quader
# ---------------------------------------------------------------------------------------------

def voxel_boxes(prims, lo, hi):
    size = hi - lo
    vs = max(0.25, float(size.max()) / 48.0)
    for _attempt in range(6):
        boxes = _boxes_at(prims, lo, hi, vs)
        if len(boxes) <= MAX_BOXES:
            break
        vs *= 1.4
    boxes.sort(key=lambda b: -b[3] * b[4] * b[5])
    return boxes[:MAX_BOXES], vs


def _boxes_at(prims, lo, hi, vs):
    dims = np.maximum(np.ceil((hi - lo) / vs).astype(int), 1)
    # Rand: 1 Voxel an den Seiten und oben, unten keiner (Boden ist zu)
    grid = np.zeros((dims[0] + 2, dims[1] + 1, dims[2] + 2), dtype=bool)
    step = vs * 0.45
    for p in prims:
        v = p.pos[p.idx]
        for tri in v:
            a, b, c = tri
            lab = np.linalg.norm(b - a)
            lac = np.linalg.norm(c - a)
            n1 = max(1, int(math.ceil(lab / step)))
            n2 = max(1, int(math.ceil(lac / step)))
            n = max(n1, n2)
            i, j = np.meshgrid(np.arange(n + 1), np.arange(n + 1), indexing="ij")
            m = (i + j) <= n
            u = i[m] / n
            w = j[m] / n
            pts = a + np.outer(u, b - a) + np.outer(w, c - a)
            q = np.floor((pts - lo) / vs).astype(int)
            q[:, 0] = np.clip(q[:, 0], 0, dims[0] - 1) + 1
            q[:, 1] = np.clip(q[:, 1], 0, dims[1] - 1)
            q[:, 2] = np.clip(q[:, 2], 0, dims[2] - 1) + 1
            grid[q[:, 0], q[:, 1], q[:, 2]] = True
    # von außen fluten
    ext = np.zeros_like(grid)
    ext[0, :, :] = ext[-1, :, :] = True
    ext[:, -1, :] = True
    ext[:, :, 0] = ext[:, :, -1] = True
    ext &= ~grid
    while True:
        d = ext.copy()
        d[1:, :, :] |= ext[:-1, :, :]
        d[:-1, :, :] |= ext[1:, :, :]
        d[:, 1:, :] |= ext[:, :-1, :]
        d[:, :-1, :] |= ext[:, 1:, :]
        d[:, :, 1:] |= ext[:, :, :-1]
        d[:, :, :-1] |= ext[:, :, 1:]
        d &= ~grid
        if (d == ext).all():
            break
        ext = d
    solid = ~ext
    solid = solid[1:-1, :-1, 1:-1]
    best = None
    for order in ("yxz", "xzy", "zxy"):
        b = _greedy(solid.copy(), order)
        if best is None or len(b) < len(best):
            best = b
    out = []
    for (x0, y0, z0, x1, y1, z1) in best:
        bmin = lo + np.array([x0, y0, z0]) * vs
        bmax = lo + np.array([x1, y1, z1]) * vs
        bmin = np.maximum(bmin, lo)
        bmax = np.minimum(bmax, hi)
        sz = np.maximum(bmax - bmin, 0.05)
        cen = (bmin + bmax) / 2
        out.append([float(cen[0]), float(cen[1]), float(cen[2]), float(sz[0]), float(sz[1]), float(sz[2])])
    return out


def _greedy(solid, order):
    boxes = []
    X, Y, Z = solid.shape
    axes = {"x": 0, "y": 1, "z": 2}
    ax = [axes[c] for c in order]
    while solid.any():
        idx = np.argwhere(solid)
        # Startpunkt: unten, dann vorne links
        k = np.lexsort((idx[:, 0], idx[:, 2], idx[:, 1]))[0]
        s = idx[k]
        lo = s.copy()
        hi = s + 1
        for a in ax:
            while hi[a] < solid.shape[a]:
                sl = [slice(lo[0], hi[0]), slice(lo[1], hi[1]), slice(lo[2], hi[2])]
                sl[a] = slice(hi[a], hi[a] + 1)
                if solid[tuple(sl)].all():
                    hi[a] += 1
                else:
                    break
        solid[lo[0]:hi[0], lo[1]:hi[1], lo[2]:hi[2]] = False
        boxes.append((int(lo[0]), int(lo[1]), int(lo[2]), int(hi[0]), int(hi[1]), int(hi[2])))
        if len(boxes) > 400:
            break
    return boxes


# ---------------------------------------------------------------------------------------------
# Hauptablauf
# ---------------------------------------------------------------------------------------------

def main():
    t0 = time.time()
    OUT.mkdir(parents=True, exist_ok=True)
    gd = OUT / ".gdignore"
    if not gd.exists():
        gd.write_text("")
    (OUT / "models").mkdir(exist_ok=True)
    mats = Materials()

    sources = load_sources()
    print(f"{len(sources)} glb-Dateien")
    loaded = []
    for s in sources:
        _g, parts, extras = read_glb(s["file"])
        s["parts"] = parts
        s["topo"] = topo_key(parts)
        s["exact"] = exact_key(parts)
        op = ordered_pos(parts)
        s["cpos"] = op - op.mean(0)
        pos = all_pos(parts)
        s["lo"], s["hi"] = pos.min(0), pos.max(0)
        loaded.append(s)
    print(f"eingelesen in {time.time() - t0:.1f} s")

    by_topo = collections.defaultdict(list)
    for s in loaded:
        by_topo[s["topo"]].append(s)
    clusters = []
    for key, lst in by_topo.items():
        reps = []
        for s in lst:
            size = float(np.ptp(s["cpos"], axis=0).max())
            tol = max(TOL_ABS, TOL_REL * size)
            hit = None
            for r in reps:
                if len(r["members"][0]["cpos"]) != len(s["cpos"]):
                    continue
                _th, err = rot_match(s["cpos"], r["members"][0]["cpos"])
                if err < tol:
                    hit = r
                    break
            if hit is None:
                reps.append({"topo": key, "members": [s]})
            else:
                hit["members"].append(s)
        clusters.extend(reps)
    # stabile Reihenfolge: erste Quelldatei (Karte, Modellnummer)
    for c in clusters:
        c["members"].sort(key=lambda s: (s["map"], s["model_index"]))
    clusters.sort(key=lambda c: (c["members"][0]["map"], c["members"][0]["model_index"]))
    fam_ids = {}
    for c in clusters:
        fam_ids.setdefault(c["topo"], len(fam_ids) + 1)

    exact_n = len({s["exact"] for s in loaded})
    rigid = 0
    for key, lst in by_topo.items():
        reps = []
        for s in lst:
            if not any(len(r) == len(s["cpos"]) and rot_match(s["cpos"], r)[1] < 0.02 for r in reps):
                reps.append(s["cpos"])
        rigid += len(reps)

    objects = []
    for n, c in enumerate(clusters, 1):
        oid = f"swo_{n:04d}"
        # Vertreter: der am meisten achsparallele (kleinste Grundfläche so wie er liegt), dann meiste Aufstellungen
        rep = min(c["members"], key=lambda s: (round(float((s["hi"][0] - s["lo"][0]) * (s["hi"][2] - s["lo"][2])), 2),
                                                -s["instances"]))
        parts = rep["parts"]
        pos = all_pos(parts)
        th = best_angle(pos)
        prims_all = [p for _pi, p in flat(parts)]
        # Ausrichten: Drehung, dann Vorderseite
        rp = rot_y(pos, th)
        ext = np.ptp(rp, axis=0)
        extra = 0.0
        screen = [p for p in prims_all if p.cls == "screen"]
        front_reason = "none"
        if screen:
            nsum = np.zeros(3)
            for p in screen:
                a, nn = tri_areas_normals(p)
                nsum += (rot_y(nn, th) * a[:, None]).sum(0)
            ang = math.atan2(nsum[0], nsum[2])  # Winkel der Bildschirmnormalen gegen +Z
            q = round(ang / (math.pi / 2)) * (math.pi / 2)
            extra = -q  # rot_y(v, -a) legt die Richtung mit atan2(x, z) = a auf +Z
            front_reason = "screen"
        else:
            if ext[2] > ext[0] * 1.15:
                extra = math.pi / 2
            # hellere Seite nach vorn: Leuchtflächen auf senkrechten Flächen
            lit = np.zeros(3)
            for p in prims_all:
                a, nn = tri_areas_normals(p)
                w = a if p.cls in ("unlit", "unlit_cutout", "blink") else a * 0.0
                lit += (rot_y(rot_y(nn, th), extra) * w[:, None]).sum(0)
            if lit[2] < -0.5:
                extra += math.pi
                front_reason = "lit"
            elif lit[2] > 0.5:
                front_reason = "lit"
            else:
                front_reason = "long_side"
        total_th = th + extra
        new_prims = []
        for pi, p in flat(parts):
            new_prims.append((pi, Prim(p.cls, rot_y(p.pos, total_th), rot_y(p.nrm, total_th), p.uv, p.idx)))
        rpos = np.concatenate([p.pos for _pi, p in new_prims])
        lo, hi = rpos.min(0), rpos.max(0)
        # Höhe: SW-Gebäudepunkt ist y = 0 der Quelle. Schwebende Formen behalten ihren Abstand.
        # Ursprung immer am tiefsten Punkt (das Objekt steht bei y = 0 auf dem Boden). Wie hoch die Form im Original
        # über dem SW-Gebäudepunkt hing (Hochstraßen, Röhren, Billboards an Wänden), steht in "elevation".
        elevation = float(lo[1])
        shift = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
        for _pi, p in new_prims:
            p.pos = p.pos - shift
        lo, hi = lo - shift, hi - shift
        pr_only = [p for _pi, p in new_prims]
        tris = int(sum(len(p.idx) for p in pr_only))
        verts = int(sum(len(p.pos) for p in pr_only))
        mat_share, mat_cols, avg_col, cls_area = mats.sample(pr_only)
        boxes, vs = voxel_boxes(pr_only, lo, hi)
        # glb schreiben: ein Knoten je SW-Objekt wie im Original, ohne Textur und ohne -col; Ecken je Dreieck
        # getrennt, dazu die Kanteninformation für den Shader (Fasen, Kantenabrieb, Schmutz in Kehlen)
        baked = bake_edges(pr_only, seed=n)
        edged = [(pi, Prim(p.cls, bp, bn, bu, bi, bc)) for (pi, p), (bp, bn, bu, bi, bc) in zip(new_prims, baked)]
        w = GlbWriter()
        kids = []
        for pi, pt in enumerate(parts):
            prs = [p for i, p in edged if i == pi]
            mi = w.mesh(pt.name.replace("-col", ""), prs)
            if mi is not None:
                kids.append(w.node(pt.name.replace("-col", ""), mesh=mi, extras=pt.extras))
        root = w.node(oid, children=kids, extras={"swars_object": oid, "source": rep["file"].name})
        (OUT / "models" / f"{oid}.glb").write_bytes(w.to_bytes(oid, [root], "swars_objects_scan.py"))

        # Bildschirmfläche in Schirmkoordinaten wie im Shader (swo_screen_uv): für die Werbung auf Billboards
        screen_rect = None
        sps = []
        for p in pr_only:
            if p.cls != "screen":
                continue
            an = np.abs(p.nrm)
            sx = np.where(an[:, 0] > an[:, 2], -p.pos[:, 2] * np.sign(p.nrm[:, 0]), p.pos[:, 0] * np.sign(p.nrm[:, 2]))
            sps.append(np.stack([sx, p.pos[:, 1]], axis=1))
        if sps:
            sp = np.concatenate(sps)
            smin, smax = sp.min(0), sp.max(0)
            screen_rect = [round(float(smin[0]), 3), round(float(smin[1]), 3),
                           round(float(smax[0] - smin[0]), 3), round(float(smax[1] - smin[1]), 3)]
        types = collections.Counter()
        for s in c["members"]:
            types[s["type"]] += s["instances"]
        objects.append({
            "id": oid,
            "family": f"fam_{fam_ids[c['topo']]:03d}",
            "type": types.most_common(1)[0][0],
            "types": dict(types),
            "source": str(rep["file"].relative_to(MAPS)).replace("\\", "/"),
            "sources": [str(s["file"].relative_to(MAPS)).replace("\\", "/") for s in c["members"]],
            "maps": sorted({s["map"] for s in c["members"]}),
            "placements": int(sum(s["instances"] for s in c["members"])),
            "rotation_deg": round(math.degrees(total_th), 2),
            "front": front_reason,
            "floating": bool(elevation > FLOAT_MIN),
            "elevation": round(elevation, 3),
            "size": [round(float(x), 3) for x in (hi - lo)],
            "bounds": [[round(float(x), 3) for x in lo], [round(float(x), 3) for x in hi]],
            "triangles": tris,
            "vertices": verts,
            "parts": len(parts),
            "classes": cls_area,
            "materials": mat_share,
            "material_colours": mat_cols,
            "colour": avg_col,
            "collision": [[round(v, 3) for v in b] for b in boxes],
            "collision_voxel": round(vs, 3),
            "screen_rect": screen_rect,
        })
        if n % 200 == 0:
            print(f"  {n}/{len(clusters)}  {time.time() - t0:.1f} s")

    stats = {
        "files": len(loaded),
        "unique_exact": exact_n,
        "unique_rotation": rigid,
        "unique_visual": len(clusters),
        "families": len(by_topo),
        "by_type_files": dict(collections.Counter(s["type"] for s in loaded)),
        "by_type_unique": dict(collections.Counter(o["type"] for o in objects)),
        "triangles_unique": int(sum(o["triangles"] for o in objects)),
        "tolerance": {"abs_m": TOL_ABS, "rel": TOL_REL},
    }
    (OUT / "scan.json").write_text(json.dumps({"stats": stats, "objects": objects}, indent=1), encoding="utf-8")
    print(json.dumps(stats, indent=1))
    print(f"fertig in {time.time() - t0:.1f} s")


if __name__ == "__main__":
    main()
