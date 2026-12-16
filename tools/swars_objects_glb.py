#!/usr/bin/env python3
"""swars_objects_glb.py – kleiner glTF-2.0-Leser/-Schreiber für die SW-Gebäudemodelle (nur numpy).

Die Modelle kommen aus swars-reverse (tools/swars_mad_to_glb.py): ein Wurzelknoten, darunter ein Knoten je
SW-Objekt (obj_<n>-col), je Knoten ein Mesh mit einem Primitive je Materialklasse (glTF-Material swmap_<klasse>),
Attribute POSITION/NORMAL/TEXCOORD_0, Indizes u16/u32, keine Knotentransformationen außer Verschiebungen.
Benutzt von swars_objects_scan.py.
"""

from __future__ import annotations

import json
import math
import struct
from pathlib import Path

import numpy as np

GL_FLOAT, GL_UNSIGNED_SHORT, GL_UNSIGNED_INT = 5126, 5123, 5125
GL_ARRAY_BUFFER, GL_ELEMENT_ARRAY_BUFFER = 34962, 34963
_DTYPES = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
_NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Prim:
    """Ein Primitive: Materialklasse (ohne swmap_), Positionen, Normalen, UVs, Dreiecksindizes, optional
    Kanteninformation je Ecke (custom, N x 4, siehe bake_edges)."""

    __slots__ = ("cls", "pos", "nrm", "uv", "idx", "custom")

    def __init__(self, cls, pos, nrm, uv, idx, custom=None):
        self.cls = cls
        self.pos = pos
        self.nrm = nrm
        self.uv = uv
        self.idx = idx
        self.custom = custom


class Part:
    """Ein Kindknoten (SW-Objekt) mit seinen Primitives, Positionen schon um die Knotenverschiebung versetzt."""

    __slots__ = ("name", "prims", "extras")

    def __init__(self, name, prims, extras):
        self.name = name
        self.prims = prims
        self.extras = extras


def read_glb(path: Path):
    """-> (gltf-JSON, Liste der Parts, extras des Wurzelknotens)."""
    data = Path(path).read_bytes()
    magic, _ver, _total = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError(f"{path}: keine glb-Datei")
    jlen, _jt = struct.unpack_from("<I4s", data, 12)
    gltf = json.loads(data[20:20 + jlen].decode("utf-8"))
    off = 20 + jlen
    blen, _bt = struct.unpack_from("<I4s", data, off)
    binary = memoryview(data)[off + 8: off + 8 + blen]

    def accessor(i):
        acc = gltf["accessors"][i]
        view = gltf["bufferViews"][acc["bufferView"]]
        dt = _DTYPES[acc["componentType"]]
        n = _NCOMP[acc["type"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        arr = np.frombuffer(binary, dtype=dt, count=acc["count"] * n, offset=start)
        return arr.reshape(acc["count"], n) if n > 1 else arr.copy()

    materials = gltf.get("materials", [])
    nodes = gltf["nodes"]
    root_i = gltf["scenes"][gltf.get("scene", 0)]["nodes"][0]
    root = nodes[root_i]
    parts = []

    def walk(ni, offset):
        nd = nodes[ni]
        t = np.array(nd.get("translation", [0.0, 0.0, 0.0]), dtype=np.float64)
        if "rotation" in nd or "scale" in nd or "matrix" in nd:
            raise ValueError(f"{path}: Knoten {nd.get('name')} hat Drehung/Skalierung - nicht erwartet")
        o = offset + t
        if "mesh" in nd:
            prims = []
            for p in gltf["meshes"][nd["mesh"]]["primitives"]:
                a = p["attributes"]
                mat = materials[p["material"]]["name"] if "material" in p else "swmap_body"
                cls = mat[6:] if mat.startswith("swmap_") else mat
                pos = accessor(a["POSITION"]).astype(np.float64) + o
                nrm = accessor(a["NORMAL"]).astype(np.float64) if "NORMAL" in a else np.zeros_like(pos)
                uv = accessor(a["TEXCOORD_0"]).astype(np.float64) if "TEXCOORD_0" in a else np.zeros((len(pos), 2))
                idx = accessor(p["indices"]).astype(np.int64).reshape(-1, 3)
                prims.append(Prim(cls, pos, nrm, uv, idx))
            parts.append(Part(nd.get("name", f"node{ni}"), prims, nd.get("extras", {})))
        for c in nd.get("children", []):
            walk(c, o)

    walk(root_i, np.zeros(3))
    return gltf, parts, root.get("extras", {})


# ---------------------------------------------------------------------------------------------
# Schreiben (ohne Textur: das Spiel ersetzt die Materialien ohnehin; Materialnamen bleiben swmap_<klasse>)
# ---------------------------------------------------------------------------------------------

MATERIAL_DEFAULTS = {
    "terrain": {"roughness": 0.9}, "body": {"roughness": 0.8}, "shiny": {"metallic": 0.3, "roughness": 0.3},
    "cutout": {"roughness": 0.8, "alpha": "MASK"}, "unlit": {"unlit": True},
    "unlit_cutout": {"unlit": True, "alpha": "MASK"}, "blink": {"unlit": True}, "screen": {"unlit": True},
    "glass": {"roughness": 0.2, "alpha": "BLEND", "opacity": 0.5},
}


class GlbWriter:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accessors, self.meshes, self.nodes, self.materials = [], [], [], [], []
        self.mat_index = {}
        self.unlit_used = False

    def _view(self, payload: bytes, target=None) -> int:
        while len(self.bin) % 4:
            self.bin.append(0)
        v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(payload)}
        if target:
            v["target"] = target
        self.views.append(v)
        self.bin.extend(payload)
        return len(self.views) - 1

    def _accessor(self, view, comp, count, typ, vmin=None, vmax=None) -> int:
        a = {"bufferView": view, "componentType": comp, "count": int(count), "type": typ}
        if vmin is not None:
            a["min"], a["max"] = [float(x) for x in vmin], [float(x) for x in vmax]
        self.accessors.append(a)
        return len(self.accessors) - 1

    def material(self, cls: str) -> int:
        if cls in self.mat_index:
            return self.mat_index[cls]
        spec = MATERIAL_DEFAULTS.get(cls, {"roughness": 0.8})
        m = {"name": f"swmap_{cls}",
             "pbrMetallicRoughness": {"metallicFactor": spec.get("metallic", 0.0),
                                      "roughnessFactor": spec.get("roughness", 1.0)},
             "doubleSided": False}
        if "opacity" in spec:
            m["pbrMetallicRoughness"]["baseColorFactor"] = [1.0, 1.0, 1.0, spec["opacity"]]
        if spec.get("alpha") == "MASK":
            m["alphaMode"], m["alphaCutoff"] = "MASK", 0.5
        elif spec.get("alpha") == "BLEND":
            m["alphaMode"] = "BLEND"
        if spec.get("unlit"):
            m["extensions"] = {"KHR_materials_unlit": {}}
            self.unlit_used = True
        self.materials.append(m)
        self.mat_index[cls] = len(self.materials) - 1
        return self.mat_index[cls]

    def mesh(self, name: str, prims) -> int | None:
        out = []
        for p in prims:
            if len(p.idx) == 0:
                continue
            pos = np.ascontiguousarray(p.pos, dtype=np.float32)
            nrm = np.ascontiguousarray(p.nrm, dtype=np.float32)
            uv = np.ascontiguousarray(p.uv, dtype=np.float32)
            n = len(pos)
            a_pos = self._accessor(self._view(pos.tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC3",
                                   pos.min(axis=0), pos.max(axis=0))
            a_nrm = self._accessor(self._view(nrm.tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC3")
            a_uv = self._accessor(self._view(uv.tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC2")
            attrs = {"POSITION": a_pos, "NORMAL": a_nrm, "TEXCOORD_0": a_uv}
            if p.custom is not None:
                # Godot legt TEXCOORD_2 + TEXCOORD_3 zusammen als CUSTOM0 (RGBA float) an (gemessen, Godot 4.7)
                c = np.ascontiguousarray(p.custom, dtype=np.float32)
                zero = np.zeros((n, 2), np.float32)
                attrs["TEXCOORD_1"] = self._accessor(self._view(zero.tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC2")
                attrs["TEXCOORD_2"] = self._accessor(
                    self._view(np.ascontiguousarray(c[:, :2]).tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC2")
                attrs["TEXCOORD_3"] = self._accessor(
                    self._view(np.ascontiguousarray(c[:, 2:]).tobytes(), GL_ARRAY_BUFFER), GL_FLOAT, n, "VEC2")
            idx = p.idx.reshape(-1)
            if n < 65536:
                ib, comp = idx.astype(np.uint16).tobytes(), GL_UNSIGNED_SHORT
            else:
                ib, comp = idx.astype(np.uint32).tobytes(), GL_UNSIGNED_INT
            a_idx = self._accessor(self._view(ib, GL_ELEMENT_ARRAY_BUFFER), comp, len(idx), "SCALAR")
            out.append({"attributes": attrs, "indices": a_idx, "material": self.material(p.cls), "mode": 4})
        if not out:
            return None
        self.meshes.append({"name": name, "primitives": out})
        return len(self.meshes) - 1

    def node(self, name, mesh=None, children=None, extras=None) -> int:
        nd = {"name": name}
        if mesh is not None:
            nd["mesh"] = mesh
        if children:
            nd["children"] = children
        if extras:
            nd["extras"] = extras
        self.nodes.append(nd)
        return len(self.nodes) - 1

    def to_bytes(self, scene_name: str, roots, generator: str) -> bytes:
        gltf = {"asset": {"version": "2.0", "generator": generator},
                "scene": 0, "scenes": [{"name": scene_name, "nodes": roots}],
                "nodes": self.nodes, "accessors": self.accessors, "bufferViews": self.views,
                "buffers": [{"byteLength": 0}]}
        if self.meshes:
            gltf["meshes"] = self.meshes
            gltf["materials"] = self.materials
        if self.unlit_used:
            gltf["extensionsUsed"] = ["KHR_materials_unlit"]
        while len(self.bin) % 4:
            self.bin.append(0)
        gltf["buffers"][0]["byteLength"] = len(self.bin)
        js = json.dumps(gltf, separators=(",", ":"), ensure_ascii=True).encode("utf-8")
        js += b" " * ((4 - len(js) % 4) % 4)
        total = 12 + 8 + len(js) + 8 + len(self.bin)
        return (struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(js), b"JSON") + js
                + struct.pack("<I4s", len(self.bin), b"BIN\x00") + bytes(self.bin))


# ---------------------------------------------------------------------------------------------
# Kanteninformation für den Shader (TEXCOORD_2/3 -> Godot CUSTOM0)
# ---------------------------------------------------------------------------------------------

NO_EDGE = 1000.0
FEATURE_COS = math.cos(math.radians(25.0))


ROOF_EDGE = 2000.0


def bake_edges(prims, seed: int = 0):
    """Je Prim neue Arrays (Ecken nicht mehr geteilt): [(pos, nrm, uv, idx, custom)], custom = (N, 4).

    custom.xyz = Abstand in Metern zu den drei Dreieckskanten, wenn die Kante eine Formkante ist (Knick > 25°):
    positiv = außen (konvex, oder offene Kante), negativ = innen (Kehle); keine Formkante = 1000. Der Abstand ist
    linear über dem Dreieck, darum liefert die Interpolation im Shader den genauen Abstand zur Kante.
    Außenkanten von Dachflächen hoher Gebäude (Objekt >= 10 m, Fläche waagerecht, oberste 20 %) tragen
    2000 + Abstand: dort darf der Shader nachts ein Neonband ziehen.
    custom.w = 1 + Zufall je ebener Fläche (0..0,98) - 0 hieße "keine Daten".
    """
    ys = np.concatenate([p.pos[:, 1] for p in prims]) if prims else np.zeros(1)
    lo_y, hi_y = float(ys.min()), float(ys.max())
    roof_ok = hi_y - lo_y >= 10.0
    roof_y = lo_y + 0.8 * (hi_y - lo_y)
    tris = []   # (prim_i, p0, p1, p2, normale, 2*fläche)
    for pi, p in enumerate(prims):
        v = p.pos[p.idx]
        cr = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
        ln = np.linalg.norm(cr, axis=1, keepdims=True)
        n = cr / np.maximum(ln, 1e-12)
        for ti in range(len(p.idx)):
            tris.append((pi, v[ti, 0], v[ti, 1], v[ti, 2], n[ti], float(ln[ti, 0])))

    def key(a):
        return (int(round(a[0] * 1000)), int(round(a[1] * 1000)), int(round(a[2] * 1000)))

    tri_keys = []
    edges = {}
    for gi, t in enumerate(tris):
        ks = [key(t[1]), key(t[2]), key(t[3])]
        tri_keys.append(ks)
        for e in range(3):
            a, b = ks[(e + 1) % 3], ks[(e + 2) % 3]
            edges.setdefault((min(a, b), max(a, b)), []).append(gi)
    parent = list(range(len(tris)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    kind = {}   # (gi, e) -> +1 außen, -1 innen, 0 keine Formkante
    for gi, t in enumerate(tris):
        ks = tri_keys[gi]
        ca = (t[1] + t[2] + t[3]) / 3.0
        for e in range(3):
            a, b = ks[(e + 1) % 3], ks[(e + 2) % 3]
            others = [o for o in edges[(min(a, b), max(a, b))] if o != gi]
            if not others:
                kind[(gi, e)] = 1
                continue
            # Nachbarn: glatte Fortsetzung (fast gleiche Normale) -> keine Formkante. Rückseiten doppelseitiger
            # Flächen (Gegennormale an derselben Kante) zählen nicht als Nachbar; bleibt nur die Rückseite übrig,
            # ist es der Rand einer dünnen Platte (außen).
            smooth = [o for o in others if float(np.dot(t[4], tris[o][4])) >= FEATURE_COS]
            if smooth:
                kind[(gi, e)] = 0
                for o in smooth:
                    if tris[o][0] == t[0]:
                        ra, rb = find(gi), find(o)
                        if ra != rb:
                            parent[ra] = rb
                continue
            real = [o for o in others if float(np.dot(t[4], tris[o][4])) > -0.985]
            if not real:
                kind[(gi, e)] = 1
                continue
            o = max(real, key=lambda k: float(np.dot(t[4], tris[k][4])))
            cb = (tris[o][1] + tris[o][2] + tris[o][3]) / 3.0
            kind[(gi, e)] = 1 if float(np.dot(t[4], cb - ca)) < 0.0 else -1
    rng = np.random.default_rng(seed)
    group_rand = {}
    out = []
    gi = 0
    for p in prims:
        T = len(p.idx)
        pos = p.pos[p.idx].reshape(-1, 3)
        nrm = p.nrm[p.idx].reshape(-1, 3)
        uv = p.uv[p.idx].reshape(-1, 2)
        custom = np.zeros((T * 3, 4))
        for ti in range(T):
            t = tris[gi]
            pts = (t[1], t[2], t[3])
            roof = roof_ok and t[4][1] > 0.9 and min(t[1][1], t[2][1], t[3][1]) >= roof_y
            for e in range(3):
                k = kind[(gi, e)]
                if k == 0:
                    custom[ti * 3:ti * 3 + 3, e] = NO_EDGE
                    continue
                ea, eb = pts[(e + 1) % 3], pts[(e + 2) % 3]
                le = float(np.linalg.norm(eb - ea))
                h = t[5] / le if le > 1e-9 else 0.0
                custom[ti * 3 + e, e] = h * k   # Ecke gegenüber der Kante, die beiden anderen liegen auf ihr (0)
                if roof and k > 0:
                    custom[ti * 3:ti * 3 + 3, e] += ROOF_EDGE
            r = find(gi)
            if r not in group_rand:
                group_rand[r] = float(rng.random())
            custom[ti * 3:ti * 3 + 3, 3] = 1.0 + group_rand[r] * 0.98
            gi += 1
        idx = np.arange(T * 3, dtype=np.int64).reshape(-1, 3)
        out.append((pos, nrm, uv, idx, custom))
    return out
