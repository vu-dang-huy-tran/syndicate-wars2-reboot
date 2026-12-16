#!/usr/bin/env python3
"""swars_primveh_to_glb.py – Syndicate-Wars-Fahrzeuge (PRIMVEH.OBJ) als Godot-taugliche .glb-Modelle.

Liest PRIMVEH.OBJ (Geometrie), TEX00..TEX05.DAT (256x256-Texturseiten, 8 Bit) und PAL.PAL
(VGA-Palette, 6 Bit) und schreibt je Objekt eine glTF-2.0-Binärdatei, die Godot 4 direkt als
Szene importiert. Nur Python-Standardbibliothek.

Aufruf (aus dem Projektordner):
    python tools/swars_primveh_to_glb.py
    python tools/swars_primveh_to_glb.py --data "D:/SW/data" --only 8,14 --smooth-angle 0
    python tools/swars_primveh_to_glb.py --dump            # nur Tabellen ausgeben

Ausgabe (Standard: assets/models/swars_vehicles/):
    NN_name.glb          ein Modell je Objekt, Meter, Y oben, Vorwärts = -Z, Ursprung = SW-Drehpunkt
                         (Unterkante y = 0); Texturatlas per relativer URI (eine gemeinsame Textur)
    swv_atlas.png        Texturseiten 0-5 (4x2 à 256 px) + 256 Palettenfelder für einfarbige Flächen
    *.import             Godot-Importeinstellungen: Atlas verlustfrei + Mipmaps + kein Alpha-Rand-Fix,
                         Modelle ohne automatische LODs (bestehende Dateien: nur diese Schlüssel gesetzt)
    manifest.json        Index, Name, Kategorie, Rolle, Maße, Flächen je Materialklasse, Varianten, Türme
    overview.tscn        alle Modelle im Raster mit Namen und 1,8-m-Figur zum Durchblättern im Editor

Dateiformat (Marco Castrucci 2006, primveh_format.txt; Feldnamen nach dem swars-Fanport):
    Header 18 B: 2 x u16 unbekannt, Anzahl Punkte, Dreiecke, Vierecke, Objekte, Viereck-UVs,
                 Dreieck-UVs, u16 Füllung
    Punkt 10 B:  u16 PointOffset, s16 X, s16 Y (oben), s16 Z, u16 Flags
    Dreieck 32 B / Viereck 40 B: u16 PointNo[3|4], u16 Texture (UV-Index), u8 GFlags, u8 Flags
                 (Zeichenmodus), u16 ExCol (Palettenfarbe), u16 Object, Rest Laufzeitfelder
    Objekt 36 B: u16 StartFace, NumbFaces, NextObject, StartFace4, NumbFaces4, 7 x u16,
                 u16 StartPoint, EndPoint (exklusiv), 4 x u16
    UV 18 B / 16 B: u8 (u,v) x 4|3 in Texeln der Seite, u8 Page, u8 Flags, Füllung

Befunde, die nicht in der Beschreibung stehen (gemessen an der Original-Datei):
    - Vierecke laufen 0-1-3-2 um (UV-Skizze der Beschreibung); Zerlegung (0,1,2) + (1,3,2).
    - Rohkoordinaten rechtshändig gelesen zeigt die Dateireihenfolge nach innen (SW rechnet linkshändig).
      Eine Achse spiegeln und die Reihenfolge behalten -> gegen den Uhrzeigersinn nach außen, Schrift lesbar.
      Die Front liegt bei SW-Z < 0 (Führerhaus des BULLFROG-LKW, Scheinwerfer) -> gespiegelt wird X.
    - Türme sitzen p_mgun->Y aus veh_add höher: (Y >> 8) * 6 SW-Einheiten (#19 auf #18 gemessen: 240).
    - Objektindex = VehicleObjectModel des Spiels (swars src/vehicle.h); 19/27/30 sind die Türme,
      die veh_add an 18/26/29 hängt.
"""

from __future__ import annotations

import argparse
import json
import math
import struct
import sys
import zlib
from pathlib import Path

# ---------------------------------------------------------------------------------------------
# Einstellungen
# ---------------------------------------------------------------------------------------------

## SW-Einheiten je Meter. 142 -> Polizeiwagen (#08, 653 Einheiten) = 4,60 m wie vehicle_builder "police".
UNITS_PER_METRE = 142.0
## Grenzwinkel fürs Glätten der Normalen (Grad); 0 = alles flach.
SMOOTH_ANGLE = 40.0

PAGE_SIZE = 256
ATLAS_W, ATLAS_H = 1024, 512
## Palettenfelder (für einfarbige Flächen) im Atlas: 16 x 16 Felder à 16 px ab dieser Ecke.
SWATCH_X, SWATCH_Y, SWATCH_SIZE = 512, 256, 16

## Zeichenmodus (Face.Flags) -> (texturiert?, Materialklasse). Bullfrog-Renderer:
##   0/1 Flachfarbe, 2 Textur ohne Licht, 3 Textur+Farbschlüssel ohne Licht, 4 Gouraud-Farbe,
##   5 Textur+Gouraud, 6 Textur+Gouraud+Farbschlüssel (Index 0 durchsichtig), 25 leuchtend (Raketenflamme)
DRAW_MODES = {
    0: (False, "body"),
    1: (False, "body"),
    2: (True, "unlit"),
    3: (True, "cutout"),
    4: (False, "body"),
    5: (True, "body"),
    6: (True, "cutout"),
    25: (True, "glow"),
}
GFLAG_DOUBLE_SIDED = 0x01
GFLAG_ENV_MAP = 0x80  # im Spiel mit Umgebungsspiegelung -> "shiny"

## Materialklassen -> glTF-Material. Reihenfolge = Reihenfolge der Primitives.
MATERIALS = {
    "body": {"metallic": 0.0, "roughness": 0.7},
    "shiny": {"metallic": 0.3, "roughness": 0.3},
    "unlit": {"metallic": 0.0, "roughness": 1.0, "unlit": True},
    "cutout": {"metallic": 0.0, "roughness": 0.7, "alpha": "MASK"},
    "glow": {"metallic": 0.0, "roughness": 1.0, "emissive": True},  # Abgasflammen, Texel sind deckend
}

## Objektindex -> (Name, Kategorie, Rolle, Anmerkung). Namen nach VehicleObjectModel (swars src/vehicle.h)
## und Sichtprüfung, Kategorien nach syndicate.lubiki.pl/swars/html/swars_vehicles.php.
## Rollen: vehicle = eigenständiges Fahrzeug (Unterkante y = 0), turret = Aufbau (siehe TURRETS),
## part = Mecha-Einzelteil (Drehpunkt in der Mitte), projectile = Rakete.
VEHICLES = {
    0: ("civil_car_black", "civilian", "vehicle", ""),
    1: ("delorean_grey", "civilian", "vehicle", ""),
    2: ("hoverbike_brown", "bikes", "vehicle", "vorderer Kufenteil ist im Original freischwebend"),
    3: ("zealot_transport_red", "transport", "vehicle", "VehOM_ZEALOT_POINTY_RED"),
    4: ("iml_train_engine", "train", "vehicle", ""),
    5: ("iml_train_carriage", "train", "vehicle", "kein eigener VehicleObjectModel-Eintrag"),
    6: ("hover_apc_small", "armored", "vehicle", ""),
    7: ("hover_apc_large", "armored", "vehicle", ""),
    8: ("police_car", "emergency", "vehicle", ""),
    9: ("police_van", "emergency", "vehicle", "VehOM_POLICE_TRUCK"),
    10: ("utility_small_yellow", "public", "vehicle", ""),
    11: ("truck_bullfrog", "transport", "vehicle", ""),
    12: ("fire_truck", "emergency", "vehicle", ""),
    13: ("ambulance", "emergency", "vehicle", ""),
    14: ("taxi_yellow", "public", "vehicle", ""),
    15: ("merchant_boat", "boats", "vehicle", ""),
    16: ("rocket_boat", "boats", "vehicle", ""),
    17: ("yacht_white", "boats", "vehicle", ""),
    18: ("missile_tank", "armored", "vehicle", ""),
    19: ("missile_tank_turret", "armored", "turret", ""),
    20: ("rocket_small", "misc", "projectile", "Spitze bei -Z, Flamme (Modus 25) bei +Z"),
    21: ("civil_car_red", "civilian", "vehicle", "wie #0, aber eigene Punkte (bis 13 cm größer)"),
    22: ("delorean_yellow", "civilian", "vehicle", ""),
    23: ("space_shuttle", "shuttle", "vehicle", ""),
    24: ("taxi_red", "public", "vehicle", ""),
    25: ("missile_large", "misc", "projectile", "Spitze bei -Z, Flamme (Modus 25) bei +Z"),
    26: ("mecha_torso", "mechas", "part", "Modell 26 'replaced tank': Rumpf des Mecha"),
    27: ("mecha_turret", "mechas", "turret", "offener Kragen ohne Deckel; Sitz auf #26 unklar"),
    28: ("hoverbike_brown_accel", "bikes", "vehicle", ""),
    29: ("claw_mech_legs", "mechas", "vehicle", "VehOM_CLAWTANK: nur die vier Beine"),
    30: ("claw_mech_body", "mechas", "turret", "Aufbau mit Klauen und Raketenrohren"),
    31: ("truck_manga", "transport", "vehicle", "VehOM_BRANDED_TRUCK_MG: 2000 AD / MANGA"),
    32: ("mecha_leg_rear_right", "mechas", "part", "Bein wie bei #29, Mecha-Lila"),
    33: ("mecha_leg_rear_left", "mechas", "part", "Bein wie bei #29, Mecha-Lila"),
    34: ("mecha_leg_front_right", "mechas", "part", "Bein wie bei #29, Mecha-Lila"),
    35: ("mecha_leg_front_left", "mechas", "part", "Bein wie bei #29, Mecha-Lila"),
    36: ("mecha_arm_left", "mechas", "part", "Rolle vermutet; X-Spiegelbild von #37"),
    37: ("mecha_arm_right", "mechas", "part", "Rolle vermutet; X-Spiegelbild von #36"),
    38: ("mecha_cannon_a", "mechas", "part", "Rolle vermutet; X-Spiegelbild von #39"),
    39: ("mecha_cannon_b", "mechas", "part", "Rolle vermutet; X-Spiegelbild von #38"),
}
## Turm -> (Fahrzeug, Sitzhöhe in SW-Einheiten) aus veh_add: p_mgun->Y 0x2800 bzw. 0x1E00, (Y >> 8) * 6.
TURRETS = {19: (18, 240), 27: (26, 180), 30: (29, 180)}
## Gleiche Punkte, nur andere Texturen/Flags.
VARIANT_OF = {22: 1, 24: 14, 28: 2, 31: 11}

DEFAULT_DATA = Path.home() / "Downloads" / "bullfrog_utils_swars_vehicles_reader (1)" / "data"
PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = PROJECT_ROOT / "assets" / "models" / "swars_vehicles"

# ---------------------------------------------------------------------------------------------
# Einlesen
# ---------------------------------------------------------------------------------------------


class Face:
    """Ein Dreieck oder Viereck (Punktreihenfolge wie in der Datei)."""

    __slots__ = ("points", "tex", "gflags", "mode", "excol", "obj")

    def __init__(self, points, tex, gflags, mode, excol, obj):
        self.points = points
        self.tex = tex
        self.gflags = gflags
        self.mode = mode
        self.excol = excol
        self.obj = obj


class PrimVeh:
    def __init__(self, data: bytes):
        if len(data) < 18:
            raise ValueError("PRIMVEH.OBJ zu kurz")
        h = struct.unpack_from("<9H", data, 0)
        self.header = h
        (self.n_points, self.n_faces3, self.n_faces4, self.n_objects, self.n_tex4, self.n_tex3) = h[2:8]
        expected = (18 + self.n_points * 10 + self.n_faces3 * 32 + self.n_faces4 * 40
                    + self.n_objects * 36 + self.n_tex4 * 18 + self.n_tex3 * 16)
        if expected != len(data):
            raise ValueError(f"Dateigröße {len(data)} passt nicht zum Header (erwartet {expected})")
        off = 18
        # Punkte: PointOffset, X, Y, Z, Flags
        self.points = [struct.unpack_from("<HhhhH", data, off + i * 10) for i in range(self.n_points)]
        off += self.n_points * 10
        self.faces3 = []
        for i in range(self.n_faces3):
            p0, p1, p2, tex, gfl, mode, excol, obj = struct.unpack_from("<4HBBHH", data, off + i * 32)
            self.faces3.append(Face((p0, p1, p2), tex, gfl, mode, excol, obj))
        off += self.n_faces3 * 32
        self.faces4 = []
        for i in range(self.n_faces4):
            p0, p1, p2, p3, tex, gfl, mode, excol, obj = struct.unpack_from("<5HBBHH", data, off + i * 40)
            self.faces4.append(Face((p0, p1, p2, p3), tex, gfl, mode, excol, obj))
        off += self.n_faces4 * 40
        # Objekte: StartFace, NumbFaces, NextObject, StartFace4, NumbFaces4, 7x?, StartPoint, EndPoint, 4x?
        self.objects = [struct.unpack_from("<18H", data, off + i * 36) for i in range(self.n_objects)]
        off += self.n_objects * 36
        # UVs: (u,v) je Ecke, Page, Flags
        self.tex4 = []
        for i in range(self.n_tex4):
            r = struct.unpack_from("<10B", data, off + i * 18)
            self.tex4.append(((r[0], r[1]), (r[2], r[3]), (r[4], r[5]), (r[6], r[7]), r[8]))
        off += self.n_tex4 * 18
        self.tex3 = []
        for i in range(self.n_tex3):
            r = struct.unpack_from("<8B", data, off + i * 16)
            self.tex3.append(((r[0], r[1]), (r[2], r[3]), (r[4], r[5]), r[6]))
        off += self.n_tex3 * 16
        assert off == len(data)

    def object_faces(self, index: int):
        o = self.objects[index]
        start3, num3, start4, num4 = o[0], o[1], o[3], o[4]
        if start3 + num3 > self.n_faces3 or start4 + num4 > self.n_faces4:
            raise ValueError(f"Objekt {index}: Flächenbereich außerhalb der Tabellen")
        return self.faces3[start3:start3 + num3], self.faces4[start4:start4 + num4]

    def object_point_range(self, index: int):
        o = self.objects[index]
        return o[12], o[13]

    def face_uv(self, face: Face):
        """UV-Ecken (Texel der Seite) und Seitennummer; None, wenn der UV-Index ungültig ist."""
        if len(face.points) == 3:
            if face.tex >= self.n_tex3:
                return None
            t = self.tex3[face.tex]
            return list(t[:3]), t[3]
        if face.tex >= self.n_tex4:
            return None
        t = self.tex4[face.tex]
        return list(t[:4]), t[4]


def find_file(folder: Path, name: str) -> Path:
    """Dateinamen ohne Rücksicht auf Groß-/Kleinschreibung finden (DOS-Daten)."""
    direct = folder / name
    if direct.exists():
        return direct
    for p in folder.iterdir():
        if p.name.lower() == name.lower():
            return p
    raise FileNotFoundError(f"{name} nicht gefunden in {folder}")


def write_if_changed(path: Path, data: bytes) -> bool:
    """Nur schreiben, wenn sich der Inhalt ändert - sonst importiert ein offener Godot-Editor neu."""
    if path.exists() and path.read_bytes() == data:
        return False
    path.write_bytes(data)
    return True


def load_palette(path: Path):
    raw = path.read_bytes()
    if len(raw) < 768:
        raise ValueError("PAL.PAL zu kurz")
    # 6-Bit-VGA -> 8 Bit (63 -> 255)
    return [tuple(((raw[i * 3 + c] & 63) << 2) | ((raw[i * 3 + c] & 63) >> 4) for c in range(3))
            for i in range(256)]


def build_atlas(data_dir: Path, palette):
    """RGBA-Atlas: Seite p bei (p%4, p//4) * 256, Palettenfelder bei SWATCH_X/Y. Index 0 = Alpha 0."""
    px = bytearray(ATLAS_W * ATLAS_H * 4)
    pages = []
    for page in range(8):
        try:
            path = find_file(data_dir, f"TEX{page:02d}.DAT")
        except FileNotFoundError:
            continue
        raw = path.read_bytes()
        if len(raw) < PAGE_SIZE * PAGE_SIZE:
            raise ValueError(f"{path.name} zu kurz")
        ox, oy = (page % 4) * PAGE_SIZE, (page // 4) * PAGE_SIZE
        if (ox, oy) == (SWATCH_X, SWATCH_Y):
            raise ValueError(f"Texturseite {page} überdeckt die Palettenfelder")
        for y in range(PAGE_SIZE):
            row = (oy + y) * ATLAS_W + ox
            src = raw[y * PAGE_SIZE:(y + 1) * PAGE_SIZE]
            for x, idx in enumerate(src):
                r, g, b = palette[idx]
                o = (row + x) * 4
                px[o:o + 4] = bytes((r, g, b, 0 if idx == 0 else 255))
        pages.append(page)
    for idx in range(256):
        r, g, b = palette[idx]
        sx = SWATCH_X + (idx % 16) * SWATCH_SIZE
        sy = SWATCH_Y + (idx // 16) * SWATCH_SIZE
        cell = bytes((r, g, b, 255)) * SWATCH_SIZE
        for y in range(SWATCH_SIZE):
            o = ((sy + y) * ATLAS_W + sx) * 4
            px[o:o + SWATCH_SIZE * 4] = cell
    return bytes(px), pages


def encode_png(width: int, height: int, rgba: bytes) -> bytes:
    def chunk(tag: bytes, payload: bytes) -> bytes:
        return (struct.pack(">I", len(payload)) + tag + payload
                + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF))

    stride = width * 4
    raw = b"".join(b"\x00" + rgba[y * stride:(y + 1) * stride] for y in range(height))
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b""))


# ---------------------------------------------------------------------------------------------
# Geometrie
# ---------------------------------------------------------------------------------------------


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _norm(a):
    length = math.sqrt(_dot(a, a))
    if length < 1e-12:
        return None
    return (a[0] / length, a[1] / length, a[2] / length)


def newell(poly):
    """Flächennormale (Länge = doppelte Fläche) eines Polygons, Umlauf gegen den Uhrzeigersinn."""
    nx = ny = nz = 0.0
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        nx += (a[1] - b[1]) * (a[2] + b[2])
        ny += (a[2] - b[2]) * (a[0] + b[0])
        nz += (a[0] - b[0]) * (a[1] + b[1])
    return (nx, ny, nz)


class Transform:
    """SW (linkshändig, Einheiten) -> Godot (rechtshändig, Meter)."""

    def __init__(self, units_per_metre: float, mirror: str, offset=(0.0, 0.0)):
        self.s = 1.0 / units_per_metre
        self.fx = -1.0 if mirror == "x" else 1.0
        self.fz = -1.0 if mirror == "z" else 1.0
        self.offset = offset  # SW-Einheiten, nur X/Z (--center)
        # Gespiegelt (det < 0) -> Dateireihenfolge ist in Godot gegen den Uhrzeigersinn = Vorderseite.
        self.keep_order = self.fx * self.fz < 0

    def point(self, p):
        x, y, z = p
        return ((x - self.offset[0]) * self.fx * self.s, y * self.s, (z - self.offset[1]) * self.fz * self.s)


def triangulate(n: int):
    """Dreiecke in Dateireihenfolge: Viereck 0-1-3-2 -> (0,1,2) + (1,3,2)."""
    return [(0, 1, 2)] if n == 3 else [(0, 1, 2), (1, 3, 2)]


def perimeter(n: int):
    return [0, 1, 2] if n == 3 else [0, 1, 3, 2]


def build_model(pv: PrimVeh, index: int, xf: Transform, smooth_angle: float, warnings: list):
    faces3, faces4 = pv.object_faces(index)
    start_pt, end_pt = pv.object_point_range(index)
    faces = faces3 + faces4

    # Flächen aufbereiten: Ecken (Position, UV), Klasse, Normale
    prepared = []
    for f in faces:
        n = len(f.points)
        for p in f.points:
            if p >= pv.n_points:
                raise ValueError(f"Objekt {index}: Punktindex {p} außerhalb der Tabelle")
            if not (start_pt <= p < end_pt):
                warnings.append(f"Objekt {index}: Punkt {p} außerhalb des Objektbereichs {start_pt}..{end_pt}")
        textured, cls = DRAW_MODES.get(f.mode, (None, "body"))
        if textured is None:
            textured = f.tex != 0
            warnings.append(f"Objekt {index}: unbekannter Zeichenmodus {f.mode}")
        if cls == "body" and f.gflags & GFLAG_ENV_MAP:
            cls = "shiny"
        if textured:
            uvinfo = pv.face_uv(f)
            if uvinfo is None:
                warnings.append(f"Objekt {index}: UV-Index {f.tex} ungültig")
                uvs = [(SWATCH_X + 0.5, SWATCH_Y + 0.5)] * n
            else:
                corners, page = uvinfo
                ox, oy = (page % 4) * PAGE_SIZE, (page // 4) * PAGE_SIZE
                if page > 7:
                    warnings.append(f"Objekt {index}: Texturseite {page} ungültig")
                uvs = [(ox + u + 0.5, oy + v + 0.5) for (u, v) in corners]
        else:
            c = f.excol & 0xFF
            sx = SWATCH_X + (c % 16) * SWATCH_SIZE + SWATCH_SIZE * 0.5
            sy = SWATCH_Y + (c // 16) * SWATCH_SIZE + SWATCH_SIZE * 0.5
            uvs = [(sx, sy)] * n
        uvs = [(u / ATLAS_W, v / ATLAS_H) for (u, v) in uvs]
        keys = [(pv.points[p][1], pv.points[p][2], pv.points[p][3]) for p in f.points]
        pos = [xf.point(k) for k in keys]
        order = perimeter(n) if xf.keep_order else list(reversed(perimeter(n)))
        normal_raw = newell([pos[i] for i in order])
        prepared.append({
            "n": n, "keys": keys, "pos": pos, "uvs": uvs, "cls": cls,
            "double": bool(f.gflags & GFLAG_DOUBLE_SIDED), "nraw": normal_raw,
            "nunit": _norm(normal_raw), "mode": f.mode, "gflags": f.gflags,
        })

    # Glätten: Nachbarflächen am selben Ort mit kleinem Knickwinkel mitteln (flächengewichtet)
    cos_limit = math.cos(math.radians(smooth_angle)) if smooth_angle > 0 else 2.0
    by_key = {}
    for fi, pf in enumerate(prepared):
        if pf["nunit"] is None:
            continue
        for k in set(pf["keys"]):
            by_key.setdefault(k, []).append(fi)

    prims = {}  # cls -> {"verts": {key: idx}, "pos": [], "nrm": [], "uv": [], "idx": []}

    def emit(cls, corners):
        prim = prims.setdefault(cls, {"verts": {}, "pos": [], "nrm": [], "uv": [], "idx": []})
        out = []
        for pos, nrm, uv in corners:
            key = (tuple(round(c, 6) for c in pos), tuple(round(c, 4) for c in nrm),
                   (round(uv[0], 7), round(uv[1], 7)))
            vi = prim["verts"].get(key)
            if vi is None:
                vi = len(prim["pos"])
                prim["verts"][key] = vi
                prim["pos"].append(pos)
                prim["nrm"].append(nrm)
                prim["uv"].append(uv)
            out.append(vi)
        prim["idx"].extend(out)

    degenerate = 0
    for fi, pf in enumerate(prepared):
        n_face = pf["nunit"]
        if n_face is None:
            # Fläche ohne Fläche (doppelte Punkte, z. B. #13 Dreiecke 163/167) - nichts zu zeichnen
            degenerate += 1
            continue
        corner_normals = []
        for k in pf["keys"]:
            acc = (0.0, 0.0, 0.0)
            if smooth_angle > 0:
                for gi in by_key.get(k, ()):
                    g = prepared[gi]
                    if _dot(g["nunit"], n_face) >= cos_limit:
                        acc = _add(acc, g["nraw"])
            corner_normals.append(_norm(acc) or n_face)
        for tri in triangulate(pf["n"]):
            t = tri if xf.keep_order else (tri[2], tri[1], tri[0])
            a, b, c = (pf["pos"][i] for i in t)
            if _norm(newell([a, b, c])) is None:
                degenerate += 1
                continue
            emit(pf["cls"], [(pf["pos"][i], corner_normals[i], pf["uvs"][i]) for i in t])
            if pf["double"]:
                back = (t[2], t[1], t[0])
                emit(pf["cls"], [(pf["pos"][i], tuple(-c for c in corner_normals[i]), pf["uvs"][i])
                                 for i in back])

    stats = {
        "faces3": len(faces3), "faces4": len(faces4), "degenerate": degenerate,
        "double_sided_faces": sum(1 for pf in prepared if pf["double"]),
        "faces_by_class": {}, "draw_modes": {},
    }
    for pf in prepared:
        stats["faces_by_class"][pf["cls"]] = stats["faces_by_class"].get(pf["cls"], 0) + 1
        mk = f"{pf['gflags']:#04x}/{pf['mode']}"
        stats["draw_modes"][mk] = stats["draw_modes"].get(mk, 0) + 1
    return prims, stats


# ---------------------------------------------------------------------------------------------
# glTF / GLB
# ---------------------------------------------------------------------------------------------

GL_FLOAT, GL_UNSIGNED_SHORT, GL_UNSIGNED_INT = 5126, 5123, 5125
GL_ARRAY_BUFFER, GL_ELEMENT_ARRAY_BUFFER = 34962, 34963
GL_NEAREST, GL_LINEAR = 9728, 9729
GL_NEAREST_MIPMAP_LINEAR, GL_LINEAR_MIPMAP_LINEAR = 9986, 9987
GL_CLAMP_TO_EDGE = 33071


def write_glb(path: Path, node_name: str, prims: dict, atlas_uri: str, tex_filter: str, extras: dict):
    bin_data = bytearray()
    buffer_views, accessors = [], []

    def add_view(payload: bytes, target: int) -> int:
        while len(bin_data) % 4:
            bin_data.append(0)
        buffer_views.append({"buffer": 0, "byteOffset": len(bin_data), "byteLength": len(payload),
                             "target": target})
        bin_data.extend(payload)
        return len(buffer_views) - 1

    def add_accessor(view: int, comp: int, count: int, typ: str, vmin=None, vmax=None) -> int:
        acc = {"bufferView": view, "componentType": comp, "count": count, "type": typ}
        if vmin is not None:
            acc["min"], acc["max"] = vmin, vmax
        accessors.append(acc)
        return len(accessors) - 1

    classes = [c for c in MATERIALS if c in prims and prims[c]["idx"]]
    materials, primitives = [], []
    for cls in classes:
        prim = prims[cls]
        pos, nrm, uv, idx = prim["pos"], prim["nrm"], prim["uv"], prim["idx"]
        count = len(pos)
        pmin = [min(p[i] for p in pos) for i in range(3)]
        pmax = [max(p[i] for p in pos) for i in range(3)]
        a_pos = add_accessor(add_view(struct.pack(f"<{count * 3}f", *[c for p in pos for c in p]),
                                      GL_ARRAY_BUFFER), GL_FLOAT, count, "VEC3", pmin, pmax)
        a_nrm = add_accessor(add_view(struct.pack(f"<{count * 3}f", *[c for n in nrm for c in n]),
                                      GL_ARRAY_BUFFER), GL_FLOAT, count, "VEC3")
        a_uv = add_accessor(add_view(struct.pack(f"<{count * 2}f", *[c for t in uv for c in t]),
                                     GL_ARRAY_BUFFER), GL_FLOAT, count, "VEC2")
        if count < 65536:
            ib, comp = struct.pack(f"<{len(idx)}H", *idx), GL_UNSIGNED_SHORT
        else:
            ib, comp = struct.pack(f"<{len(idx)}I", *idx), GL_UNSIGNED_INT
        a_idx = add_accessor(add_view(ib, GL_ELEMENT_ARRAY_BUFFER), comp, len(idx), "SCALAR")

        spec = MATERIALS[cls]
        mat = {
            "name": f"swv_{cls}",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": spec["metallic"],
                "roughnessFactor": spec["roughness"],
            },
            "doubleSided": False,
        }
        if spec.get("alpha") == "MASK":
            mat["alphaMode"], mat["alphaCutoff"] = "MASK", 0.5
        elif spec.get("alpha") == "BLEND":
            mat["alphaMode"] = "BLEND"
        if spec.get("emissive"):
            mat["emissiveTexture"] = {"index": 0}
            mat["emissiveFactor"] = [1.0, 1.0, 1.0]
        if spec.get("unlit"):
            mat["extensions"] = {"KHR_materials_unlit": {}}
        materials.append(mat)
        primitives.append({"attributes": {"POSITION": a_pos, "NORMAL": a_nrm, "TEXCOORD_0": a_uv},
                           "indices": a_idx, "material": len(materials) - 1, "mode": 4})

    if tex_filter == "nearest":
        sampler = {"magFilter": GL_NEAREST, "minFilter": GL_NEAREST_MIPMAP_LINEAR}
    else:
        sampler = {"magFilter": GL_LINEAR, "minFilter": GL_LINEAR_MIPMAP_LINEAR}
    sampler.update({"wrapS": GL_CLAMP_TO_EDGE, "wrapT": GL_CLAMP_TO_EDGE})

    gltf = {
        "asset": {"version": "2.0", "generator": "swars_primveh_to_glb.py"},
        "scene": 0,
        "scenes": [{"name": node_name, "nodes": [0]}],
        "nodes": [{"name": node_name, "mesh": 0, "extras": extras}],
        "meshes": [{"name": node_name, "primitives": primitives}],
        "materials": materials,
        "textures": [{"sampler": 0, "source": 0}],
        "samplers": [sampler],
        "images": [{"uri": atlas_uri, "mimeType": "image/png", "name": "swv_atlas"}],
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": 0}],
    }
    if any(MATERIALS[c].get("unlit") for c in classes):
        gltf["extensionsUsed"] = ["KHR_materials_unlit"]
    while len(bin_data) % 4:
        bin_data.append(0)
    gltf["buffers"][0]["byteLength"] = len(bin_data)

    js = json.dumps(gltf, separators=(",", ":"), ensure_ascii=True).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bin_data)
    glb = (struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(js), b"JSON") + js
           + struct.pack("<I4s", len(bin_data), b"BIN\x00") + bytes(bin_data))
    write_if_changed(path, glb)
    return total


# ---------------------------------------------------------------------------------------------
# Godot-Beigaben
# ---------------------------------------------------------------------------------------------

## Godot-Importeinstellungen, die das Skript setzt. Fehlende Schlüssel füllt Godot mit Standardwerten.
## Atlas: verlustfrei (keine VRAM-Kompression auf Pixeltexturen), Mipmaps, Farben transparenter Texel
## unverändert lassen (sonst färbt Godot die schwarzen Index-0-Texel um).
ATLAS_IMPORT = ("texture", "CompressedTexture2D", {
    "compress/mode": "0",
    "mipmaps/generate": "true",
    "process/fix_alpha_border": "false",
    "detect_3d/compress_to": "0",
})
## Modelle: keine automatischen LODs - bei 20-240 Dreiecken sparen sie nichts, verschlucken aber
## Leuchtstreifen und Schilder (gemessen: Lichtleiste #09 16 -> 2 Dreiecke).
SCENE_IMPORT = ("scene", "PackedScene", {
    "meshes/generate_lods": "false",
})


def ensure_import(path: Path, spec) -> bool:
    """Legt eine .import-Datei an oder setzt in einer bestehenden nur die eigenen [params]-Schlüssel
    (uid, [remap] und [deps] von Godot bleiben). Gibt True zurück, wenn geschrieben wurde."""
    importer, typ, params = spec
    if not path.exists():
        lines = ["[remap]", "", f'importer="{importer}"', f'type="{typ}"', "", "[params]", ""]
        lines += [f"{k}={v}" for k, v in params.items()]
        path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
        return True
    old = path.read_text(encoding="utf-8")
    lines = old.splitlines()
    try:
        start = lines.index("[params]") + 1
    except ValueError:
        lines += ["", "[params]", ""]
        start = len(lines)
    end = next((j for j in range(start, len(lines)) if lines[j].startswith("[")), len(lines))
    todo = dict(params)
    for j in range(start, end):
        key = lines[j].split("=", 1)[0]
        if key in todo:
            lines[j] = f"{key}={todo.pop(key)}"
    insert_at = end
    while insert_at > start and not lines[insert_at - 1].strip():
        insert_at -= 1
    lines[insert_at:insert_at] = [f"{k}={v}" for k, v in todo.items()]
    new = "\n".join(lines) + "\n"
    if new != old:
        path.write_text(new, encoding="utf-8", newline="\n")
        return True
    return False


def remove_stale(out: Path, keep: set) -> list:
    """Entfernt früher erzeugte Modelle (NN_name.glb + .import), die es unter diesem Namen nicht mehr gibt."""
    removed = []
    for f in sorted(out.glob("[0-9][0-9]_*.glb")):
        if f.name not in keep:
            for g in (f, f.with_name(f.name + ".import")):
                if g.exists():
                    g.unlink()
            removed.append(f.name)
    return removed


def res_path(path: Path) -> str:
    """res://-Pfad, falls die Datei in einem Godot-Projekt liegt, sonst nur der Dateiname."""
    for parent in path.resolve().parents:
        if (parent / "project.godot").exists():
            return "res://" + path.resolve().relative_to(parent).as_posix()
    return path.name


def write_overview(path: Path, entries: list):
    """Raster aller Modelle mit Beschriftung und 1,8-m-Kapsel (nur zum Anschauen im Editor)."""
    lines_ext, lines_nodes = [], []
    x = z = 0.0
    row_depth = 0.0
    per_row = 8
    for n, e in enumerate(entries):
        if n and n % per_row == 0:
            x = 0.0
            z += row_depth + 6.0
            row_depth = 0.0
        size = e["size_m"]
        lo = e["min_m"]
        # Modell so setzen, dass seine Grundfläche bei (x .. x+Breite, z .. z+Länge) auf y = 0 liegt
        px = x - lo[0]
        py = -lo[1]
        pz = z - lo[2]
        rid = f"{n + 1}_m"
        lines_ext.append(f'[ext_resource type="PackedScene" path="{res_path(e["path"])}" id="{rid}"]')
        name = e["file_stem"]
        lines_nodes.append(f'[node name="{name}" parent="." instance=ExtResource("{rid}")]')
        lines_nodes.append(f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {px:.3f}, {py:.3f}, {pz:.3f})")
        lines_nodes.append("")
        label = f"{e['index']:02d} {e['name']}\\n{size[2]:.2f} x {size[0]:.2f} x {size[1]:.2f} m"
        lines_nodes.append(f'[node name="Label_{e["index"]:02d}" type="Label3D" parent="."]')
        lines_nodes.append(f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, "
                           f"{x + size[0] * 0.5:.3f}, {size[1] + 0.8:.3f}, {z + size[2] * 0.5:.3f})")
        lines_nodes.append("billboard = 1")
        lines_nodes.append("pixel_size = 0.008")
        lines_nodes.append("font_size = 48")
        lines_nodes.append("outline_size = 12")
        lines_nodes.append(f'text = "{label}"')
        lines_nodes.append("")
        x += size[0] + 3.0
        row_depth = max(row_depth, size[2])

    out = [f"[gd_scene load_steps={len(entries) + 2} format=3]", ""]
    out += lines_ext
    out += ["", '[sub_resource type="CapsuleMesh" id="human"]', "radius = 0.3", "height = 1.8", ""]
    out += ['[node name="SwarsVehicles" type="Node3D"]', ""]
    out += ['[node name="Human_1_8m" type="MeshInstance3D" parent="."]',
            "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -2, 0.9, 0)",
            'mesh = SubResource("human")', ""]
    out += lines_nodes
    write_if_changed(path, "\n".join(out).encode("utf-8"))


# ---------------------------------------------------------------------------------------------
# Hauptprogramm
# ---------------------------------------------------------------------------------------------


def dump(pv: PrimVeh):
    print(f"Header: {pv.header}")
    print(f"Punkte {pv.n_points}, Dreiecke {pv.n_faces3}, Vierecke {pv.n_faces4}, Objekte {pv.n_objects}, "
          f"Viereck-UVs {pv.n_tex4}, Dreieck-UVs {pv.n_tex3}")
    print(" nr  1.Dreieck Anz  1.Viereck Anz  1.Punkt Ende   X-Bereich      Y-Bereich      Z-Bereich    Name")
    for i, o in enumerate(pv.objects):
        pts = pv.points[o[12]:o[13]] or [(0, 0, 0, 0, 0)]
        rng = [(min(p[k] for p in pts), max(p[k] for p in pts)) for k in (1, 2, 3)]
        name = VEHICLES.get(i, (f"object_{i:02d}",))[0]
        print(f" {i:3d}  {o[0]:5d} {o[1]:4d}  {o[3]:6d} {o[4]:4d}  {o[12]:6d} {o[13]:5d}  "
              + "  ".join(f"[{a:5d},{b:5d}]" for a, b in rng) + f"  {name}")


def main(argv=None):
    ap = argparse.ArgumentParser(description="Syndicate-Wars-Fahrzeuge (PRIMVEH.OBJ) -> Godot .glb")
    ap.add_argument("--data", type=Path, default=DEFAULT_DATA,
                    help="Ordner mit PRIMVEH.OBJ, TEX00..05.DAT, PAL.PAL (Standard: %(default)s)")
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT, help="Zielordner (Standard: %(default)s)")
    ap.add_argument("--units-per-metre", type=float, default=UNITS_PER_METRE,
                    help="SW-Einheiten je Meter (Standard %(default)s: Polizeiwagen 4,60 m)")
    ap.add_argument("--smooth-angle", type=float, default=SMOOTH_ANGLE,
                    help="Grenzwinkel für geglättete Normalen in Grad, 0 = flach (Standard %(default)s)")
    ap.add_argument("--filter", choices=("nearest", "linear"), default="nearest",
                    help="Texturfilter im glTF-Sampler (Standard %(default)s = Pixellook)")
    ap.add_argument("--mirror", choices=("x", "z"), default="x",
                    help="gespiegelte Achse beim Wechsel links- -> rechtshändig; x = Front nach -Z, "
                         "z = Front nach +Z (Standard %(default)s)")
    ap.add_argument("--center", action="store_true",
                    help="X/Z auf die Mitte der Hüllbox legen statt SW-Drehpunkt")
    ap.add_argument("--only", type=str, default="", help="nur diese Objektindizes, z. B. 8,14")
    ap.add_argument("--no-overview", action="store_true", help="keine overview.tscn schreiben")
    ap.add_argument("--dump", action="store_true", help="nur Tabellen ausgeben, nichts schreiben")
    args = ap.parse_args(argv)

    data_dir: Path = args.data
    if not data_dir.is_dir():
        ap.error(f"Datenordner nicht gefunden: {data_dir}")
    pv = PrimVeh(find_file(data_dir, "PRIMVEH.OBJ").read_bytes())
    if args.dump:
        dump(pv)
        return 0

    wanted = list(range(pv.n_objects))
    if args.only:
        wanted = sorted({int(s) for s in args.only.split(",") if s.strip()})
        bad = [i for i in wanted if not (0 <= i < pv.n_objects)]
        if bad:
            ap.error(f"Objektindex außerhalb 0..{pv.n_objects - 1}: {bad}")

    out: Path = args.out
    out.mkdir(parents=True, exist_ok=True)
    palette = load_palette(find_file(data_dir, "PAL.PAL"))
    atlas, pages = build_atlas(data_dir, palette)
    atlas_path = out / "swv_atlas.png"
    # .import vor der Datei selbst schreiben: ein offener Editor, der die neue Datei bemerkt, findet
    # dann schon die richtigen Einstellungen
    if ensure_import(out / "swv_atlas.png.import", ATLAS_IMPORT):
        print("  swv_atlas.png.import gesetzt (verlustfrei, Mipmaps)")
    write_if_changed(atlas_path, encode_png(ATLAS_W, ATLAS_H, atlas))

    warnings: list = []
    manifest = []
    total_tris = total_verts = total_bytes = 0
    used_pages = set()
    for i in wanted:
        name, category, role, note = VEHICLES.get(i, (f"object_{i:02d}", "misc", "vehicle", ""))
        start_pt, end_pt = pv.object_point_range(i)
        f3, f4 = pv.object_faces(i)
        keys = [(pv.points[p][1], pv.points[p][2], pv.points[p][3]) for f in f3 + f4 for p in f.points]
        if not keys:
            warnings.append(f"Objekt {i}: keine Flächen, übersprungen")
            continue
        for f in f3 + f4:
            textured = DRAW_MODES.get(f.mode, (f.tex != 0,))[0]
            if textured:
                uvinfo = pv.face_uv(f)
                if uvinfo:
                    used_pages.add(uvinfo[1])
        offset = (0.0, 0.0)
        if args.center:
            offset = ((min(k[0] for k in keys) + max(k[0] for k in keys)) * 0.5,
                      (min(k[2] for k in keys) + max(k[2] for k in keys)) * 0.5)
        xf = Transform(args.units_per_metre, args.mirror, offset)
        prims, stats = build_model(pv, i, xf, args.smooth_angle, warnings)
        allpos = [p for pr in prims.values() for p in pr["pos"]]
        mn = [min(p[k] for p in allpos) for k in range(3)]
        mx = [max(p[k] for p in allpos) for k in range(3)]
        size = [mx[k] - mn[k] for k in range(3)]
        tris = sum(len(pr["idx"]) // 3 for pr in prims.values())
        verts = sum(len(pr["pos"]) for pr in prims.values())
        stem = f"{i:02d}_{name}"
        glb_path = out / f"{stem}.glb"
        extras = {
            "swars_index": i, "name": name, "category": category, "role": role,
            "size_m": [round(v, 3) for v in size],
        }
        if i in TURRETS:
            extras["turret_of"] = TURRETS[i][0]
            extras["turret_offset_m"] = round(TURRETS[i][1] / args.units_per_metre, 3)
        if i in VARIANT_OF:
            extras["variant_of"] = VARIANT_OF[i]
        ensure_import(glb_path.with_name(glb_path.name + ".import"), SCENE_IMPORT)
        nbytes = write_glb(glb_path, name, prims, atlas_path.name, args.filter, extras)
        total_tris += tris
        total_verts += verts
        total_bytes += nbytes
        entry = {
            "index": i, "name": name, "file": glb_path.name, "category": category, "role": role,
            "size_m": [round(v, 3) for v in size], "min_m": [round(v, 3) for v in mn],
            "max_m": [round(v, 3) for v in mx], "triangles": tris, "vertices": verts,
            "sw_points": [start_pt, end_pt], **stats,
        }
        for key in ("turret_of", "turret_offset_m", "variant_of"):
            if key in extras:
                entry[key] = extras[key]
        if note:
            entry["note"] = note
        manifest.append(entry)
        print(f"  {stem:28s} {tris:4d} Dreiecke {verts:4d} Punkte  "
              f"L {size[2]:5.2f} x B {size[0]:5.2f} x H {size[1]:5.2f} m  {nbytes / 1024:5.1f} KB")

    missing = sorted(p for p in used_pages if p not in pages)
    if missing:
        warnings.append(f"benutzte Texturseiten fehlen im Datenordner: {missing}")

    manifest_path = out / "manifest.json"
    if args.only and manifest_path.exists():
        # Teillauf: übrige Einträge aus dem bestehenden Manifest übernehmen
        done = {e["index"] for e in manifest}
        try:
            previous = json.loads(manifest_path.read_text(encoding="utf-8")).get("objects", [])
        except (ValueError, OSError):
            previous = []
        manifest = sorted([e for e in previous if e.get("index") not in done] + manifest,
                          key=lambda e: e["index"])
    elif not args.only:
        removed = remove_stale(out, {e["file"] for e in manifest})
        if removed:
            print("  alte Modelldateien entfernt:", ", ".join(removed))

    meta = {
        "source": str(data_dir), "units_per_metre": args.units_per_metre, "mirror": args.mirror,
        "smooth_angle": args.smooth_angle, "filter": args.filter, "centered": args.center,
        "atlas": {"file": atlas_path.name, "size": [ATLAS_W, ATLAS_H], "pages": pages,
                  "palette_swatches": [SWATCH_X, SWATCH_Y, SWATCH_SIZE]},
        "axes": "Meter, +Y oben, Vorwaerts = -Z, Ursprung = SW-Drehpunkt (Unterkante y = 0)",
        "objects": manifest,
    }
    write_if_changed(manifest_path, json.dumps(meta, indent=1, ensure_ascii=False).encode("utf-8"))
    if not args.no_overview and not args.only:
        for e in manifest:
            e["path"] = out / e["file"]
            e["file_stem"] = Path(e["file"]).stem
        write_overview(out / "overview.tscn", manifest)
        for e in manifest:
            del e["path"], e["file_stem"]

    print(f"{len(wanted)} Modelle, {total_tris} Dreiecke, {total_verts} Punkte, "
          f"{total_bytes / 1024:.0f} KB -> {out}")
    for w in warnings:
        print("WARNUNG:", w, file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
