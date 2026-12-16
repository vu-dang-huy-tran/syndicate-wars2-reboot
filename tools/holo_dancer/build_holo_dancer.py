# build_holo_dancer.py – baut die HOLO-TÄNZERIN als glb (Blender 5.2 + MPFB, headless).
#
# Nutzer 2026-10-14: „das Hologramm im Vergnügungsviertel ist noch echt hässlich, das muss sexy sein“ und „auch in den
# Strip-Clubs sind die Holobilder noch echt hässlich, das soll 3D-Holo und sexy sein“. Die alte Figur war die
# Kugel-und-Röhren-Puppe aus humanoid_builder – unter dem additiven Holo-Material schienen alle Gelenkkugeln durch.
# Diese hier ist EIN durchgehendes, gehäutetes Netz (MPFB-Frau, Skelett "game_engine"), dazu Haare, Augen, Absätze.
#
# Zwei Flächen (Materialplätze): 0 "body" (Haut, Kleidung, Augen, Absätze), 1 "hair".
# KLEIDUNG IST KEINE GEOMETRIE, sondern ein Feld in der Punktfarbe (COLOR_0), aus dem der Holo-Shader
# (shaders/holo_dancer.gdshader) Stoff, Haut und Säume zeichnet:
#   r = 0,5 + Abstand zur Stoffkante (m) * 5   (> 0,5 Stoff, < 0,5 Haut; die Kante liegt bei 0,5)
#   g = Kleidungsstück: 0 Body, 0,33 Handschuhe, 0,66 Strümpfe, 1 Schuhe/Halsband
# Weil der Abstand linear über die Flächen interpoliert wird, laufen die Kanten glatt quer durch die Dreiecke – mit
# Materialplätzen je Fläche waren sie treppig (erste Fassung).
#
# Ruhepose = Stand auf hohen Absätzen (Füße gestreckt, Zehen zurück), Arme in MPFB-A-Pose. Die Bewegung macht das
# Spiel (scripts/effects/holo_dancer.gd baut den Tanz selbst), hier entsteht nur das Modell.
#
# Aufruf (MPFB liegt abgeschottet im Intro-Projekt, das nur gelesen wird):
#   BLENDER_USER_RESOURCES=<swars-intro-blender>/blender_user blender -b -P build_holo_dancer.py -- <out_dir> [preview]
# Ausgabe: <out_dir>/holo_dancer.glb (+ holo_dancer.blend, Vorschaubilder mit "preview").

import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix

INTRO = os.environ.get("SW2_INTRO", os.path.abspath(os.path.join(os.path.dirname(__file__), "../../../swars-intro-blender")))
sys.path.insert(0, os.path.join(INTRO, "work", "rnd_body_mpfb"))
import body_mpfb as B   # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else os.path.join(os.path.dirname(__file__), "out")
PREVIEW = "preview" in ARGS
os.makedirs(OUT, exist_ok=True)

HEIGHT = 1.72          # Körpergröße barfuß (m); das Spiel skaliert auf seine Figurenhöhe
HEEL_DEG = 38.0        # Fußstreckung für die Absätze
SOLE = 0.012           # Sohle unter den Zehenballen

BODY = {
    "macro": {"gender": 0.0, "age_years": 24, "muscle": 0.42, "weight": 0.36, "height": 0.72,
              "proportions": 1.0, "cupsize": 0.82, "firmness": 0.9},
    "targets": {
        "measure-waist-circ-decr": 0.75,
        "measure-hips-circ-incr": 0.3,
        "buttocks-volume-incr": 0.35,
        "stomach-pregnant-decr": 0.6,
        "upperlegs-height-incr": 0.4,
        "lowerlegs-height-incr": 0.3,
        "measure-neck-height-incr": 0.35,
        "measure-neck-circ-decr": 0.35,
        "lr-upperarm-fat-decr": 0.4,
        "lr-lowerarm-fat-decr": 0.3,
        "breast-trans-up": 0.35,
        "measure-shoulder-dist-decr": 0.25,
        "nipple-point-decr": 1.0,
        "nipple-size-decr": 1.0,
    },
    "height_m": HEIGHT,
}

BODY_MAT, HAIR_MAT = 0, 1
MAT_NAMES = ["body", "hair"]
MAT_COLORS = [(0.9, 0.55, 0.7, 1), (0.3, 0.8, 1.0, 1)]
G_SUIT, G_GLOVE, G_STOCKING, G_SHOE = 0.0, 0.33, 0.66, 1.0
FIELD_SCALE = 5.0      # r = 0,5 + Abstand * FIELD_SCALE  (±10 cm Spanne)
DEG = 0.0021           # Meter je Grad am Rumpf (Umfang ~0,75 m)

ARM_BONES = ("upperarm", "lowerarm", "hand", "index", "middle", "pinky", "ring", "thumb")
LEG_BONES = ("thigh", "calf", "foot", "ball")


def log(*a):
    print("[holo_dancer]", *a)
    sys.stdout.flush()


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def activate(ob):
    B._activate(ob)


# ---------------------------------------------------------------------------
# Körper
# ---------------------------------------------------------------------------
def build_body():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    B.ensure_mpfb()
    body = B.make_human("holo", BODY)
    rig = B.add_rig(body, "game_engine")
    eyes = B.eye_metrics(body)
    B.strip_helpers(body)
    return body, rig, eyes


def weights_of(body):
    names = {g.index: g.name for g in body.vertex_groups}
    out = []
    for v in body.data.vertices:
        out.append({names[g.group]: g.weight for g in v.groups if g.weight > 0.0})
    return out


def wsum(w, prefixes):
    return sum(x for n, x in w.items() if n.startswith(prefixes))


def landmarks(body, wts, rig):
    vs = body.data.vertices
    crotch = min((v.co.z for v in vs if abs(v.co.x) < 0.015 and -0.06 < v.co.y < 0.09 and 0.6 < v.co.z < 1.0),
                 default=0.86)
    apex = None
    for v in vs:
        if 0.05 < abs(v.co.x) < 0.14 and 1.12 < v.co.z < 1.42 and wsum(wts[v.index], ARM_BONES) < 0.3:
            if apex is None or v.co.y < apex.y:
                apex = v.co.copy()
    bones = rig.data.bones
    lm = {"crotch": crotch, "apex": apex.z, "apex_x": abs(apex.x),
          "shoulder": bones["upperarm_l"].head_local.copy(), "elbow": bones["lowerarm_l"].head_local.copy()}
    log("Landmarken", {k: (round(x, 3) if isinstance(x, float) else tuple(round(c, 3) for c in x)) for k, x in lm.items()})
    return lm


# ---------------------------------------------------------------------------
# Absätze: Füße strecken, Zehen zurück, als Ruhepose übernehmen, Figur anheben
# ---------------------------------------------------------------------------
def rotate_bone_world(rig, name, angle_deg):
    pb = rig.pose.bones[name]
    head = pb.head.copy()
    rot = Matrix.Rotation(math.radians(angle_deg), 4, 'X')
    pb.matrix = Matrix.Translation(head) @ rot @ Matrix.Translation(-head) @ pb.matrix
    bpy.context.view_layer.update()


def heel_pose(body, rig):
    activate(rig)
    bpy.ops.object.mode_set(mode='POSE')
    for side in ("l", "r"):
        rotate_bone_world(rig, "foot_" + side, HEEL_DEG)
        rotate_bone_world(rig, "ball_" + side, -HEEL_DEG)
    bpy.ops.object.mode_set(mode='OBJECT')
    # Netz in der Pose festschreiben, Pose zur Ruhepose machen, Modifier wieder anlegen
    activate(body)
    mod = next(m for m in body.modifiers if m.type == 'ARMATURE')
    bpy.ops.object.modifier_apply(modifier=mod.name)
    activate(rig)
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    new = body.modifiers.new("Armature", 'ARMATURE')
    new.object = rig
    # Anheben: tiefster Punkt (Zehenballen) auf Sohlenhöhe
    lift = SOLE - min(v.co.z for v in body.data.vertices)
    for v in body.data.vertices:
        v.co.z += lift
    activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in rig.data.edit_bones:
        if eb.name != "Root":
            eb.head.z += lift
            eb.tail.z += lift
    bpy.ops.object.mode_set(mode='OBJECT')
    log("Absatzpose: angehoben um %.3f m" % lift)
    return lift


# ---------------------------------------------------------------------------
# Kleidung als Abstandsfeld
# ---------------------------------------------------------------------------
def line_dist(z, a, slope, ax):
    """Senkrechter Abstand (m) über der Linie z = a + slope * ax (normiert auf die Neigung)."""
    return (z - (a + slope * ax)) / math.sqrt(1.0 + slope * slope)


def band(z, lo, hi):
    """Abstand innerhalb eines waagerechten Bandes lo..hi (positiv drinnen)."""
    return min(z - lo, hi - z)


def tri_dist(px, pz, a, b, c):
    """Ungefaehrer Abstand (m) im Dreieck a-b-c der x/z-Ebene, positiv innen (kleinster Kantenabstand)."""
    best = 1e9
    pts = (a, b, c)
    area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    sign = 1.0 if area > 0.0 else -1.0
    for i in range(3):
        p0, p1 = pts[i], pts[(i + 1) % 3]
        ex, ez = p1[0] - p0[0], p1[1] - p0[1]
        length = math.hypot(ex, ez) or 1e-9
        d = sign * (ex * (pz - p0[1]) - ez * (px - p0[0])) / length
        best = min(best, d)
    return best


def seg_dist(px, pz, a, b):
    """Abstand zur Strecke a-b in der x/z-Ebene."""
    ax_, az_ = b[0] - a[0], b[1] - a[1]
    t = ((px - a[0]) * ax_ + (pz - a[1]) * az_) / max(ax_ * ax_ + az_ * az_, 1e-9)
    t = max(0.0, min(1.0, t))
    return math.hypot(px - (a[0] + ax_ * t), pz - (a[1] + az_ * t))


class Ctx:
    """Gemeinsame Groessen eines Punkts fuer alle Outfits (Ruhepose, Barfuss-Hoehen)."""
    def __init__(self, p, w, lm, lift):
        self.x, self.y, self.z = p.x, p.y, p.z - lift
        self.ax = abs(self.x)
        self.crotch, self.apex, self.apex_x = lm["crotch"], lm["apex"], lm["apex_x"]
        self.arm = wsum(w, ARM_BONES)
        self.leg = wsum(w, LEG_BONES)
        self.ang = math.degrees(math.atan2(self.y, max(self.ax, 1e-4)))   # -90 vorn, 0 Seite, +90 hinten
        self.front = smoothstep(25.0, -25.0, self.ang)
        sh = lm["shoulder"].copy()
        el = lm["elbow"].copy()
        if self.x < 0.0:
            sh.x, el.x = -sh.x, -el.x
        self.sh, self.el = sh, el
        self.arm_down = (el - sh).normalized()

    def along_arm(self, frac_above_elbow):
        """Abstand entlang des Arms ab einem Punkt frac (Anteil des Oberarms) ueber dem Ellbogen, positiv zur Hand."""
        start = self.el + (self.sh - self.el) * frac_above_elbow
        return (Vector((self.x, self.y, self.z)) - start).dot(self.arm_down)

    def torso(self, d):
        """Rumpf-Abstand d gilt nicht am Arm."""
        return lerp(d, -0.1, smoothstep(0.35, 0.6, self.arm))


def _best(*offers):
    best = (-0.1, G_SUIT)
    for d, g in offers:
        if d > best[0]:
            best = (d, g)
    return best


def outfit_monokini(c):
    """0: Neckholder-Body mit tiefem Ausschnitt, rueckenfrei, hoher Beinausschnitt, ovale Taillen-Ausschnitte,
    Opernhandschuhe, Netz-Overknees, Halsband."""
    offers = [(lerp(-0.1, c.along_arm(0.28), smoothstep(0.25, 0.6, c.arm)), G_GLOVE),
              (0.60 - c.z, G_STOCKING),
              (band(c.z, 1.497, 1.527), G_SHOE)]
    if c.arm < 0.6:
        d_leg = lerp(line_dist(c.z, c.crotch + 0.03, 0.85, c.ax), line_dist(c.z, c.crotch, 1.15, c.ax), c.front)
        bust_top = c.apex + 0.075
        d_plunge = min(-line_dist(c.z, c.apex - 0.07, 2.6, c.ax), bust_top - c.z)
        side_top = lerp(c.crotch + 0.27, bust_top - 0.04, smoothstep(40.0, -10.0, c.ang))
        d_top = lerp(side_top - c.z, d_plunge, smoothstep(-15.0, -55.0, c.ang))
        d_body = min(d_leg, d_top)
        zc = c.crotch + 0.205 + (c.ang + 40.0) * 0.0009
        e = math.sqrt(((c.ang + 40.0) / 21.0) ** 2 + ((c.z - zc) / 0.036) ** 2)
        d_body = min(d_body, (e - 1.0) * 0.036)
        offers.append((c.torso(d_body), G_SUIT))
        z0 = bust_top - 0.03
        t = max(0.0, min(1.0, (c.z - z0) / (1.50 - z0)))
        line = lerp(c.apex_x - 0.005, 0.034, t)
        width = lerp(0.022, 0.011, t)
        offers.append((min(width - abs(c.ax - line), c.z - z0 + 0.01, 1.505 - c.z, -0.005 - c.y), G_SUIT))
    return _best(*offers)


def outfit_bikini(c):
    """1: Triangel-Bikini mit Neckholder-Baendern, String-Hoeschen (hinten Tanga), Lack-Overknee-Stiefel, Armreifen."""
    bangle = min(c.along_arm(-0.55), 0.03 - c.along_arm(-0.55))
    offers = [(0.56 - c.z, G_SHOE),
              (lerp(-0.1, bangle, smoothstep(0.25, 0.6, c.arm)), G_SHOE)]
    if c.arm < 0.6:
        cups = -1.0
        for s in (1.0, -1.0):
            if c.x * s <= 0.0:
                continue
            top = (c.apex_x * 0.78, c.apex + 0.085)
            outer = (c.apex_x + 0.075, c.apex - 0.055)
            inner = (0.022, c.apex - 0.055)
            cups = max(cups, tri_dist(c.ax, c.z, top, outer, inner))
        cups = min(cups, (c.front - 0.5) * 0.08)
        under = band(c.z, c.apex - 0.068, c.apex - 0.055)
        halter = min(0.0055 - seg_dist(c.ax, c.z, (c.apex_x * 0.78, c.apex + 0.08), (0.03, 1.50)), (c.front - 0.5) * 0.08)
        tie = band(c.z, 1.496, 1.507)
        w_front = lerp(0.02, 0.135, smoothstep(c.crotch - 0.01, c.crotch + 0.11, c.z))
        w_back = lerp(0.008, 0.10, smoothstep(c.crotch + 0.02, c.crotch + 0.11, c.z) ** 2)
        brief = min(c.crotch + 0.105 - c.z, lerp(w_back, w_front, c.front) - c.ax, c.z - (c.crotch - 0.03))
        strings = min(band(c.z, c.crotch + 0.095, c.crotch + 0.107), c.ax - 0.09)
        offers += [(c.torso(cups), G_SUIT), (c.torso(under), G_SUIT), (c.torso(halter), G_SUIT), (tie, G_SUIT),
                   (c.torso(brief), G_SUIT), (c.torso(strings), G_SUIT)]
    return _best(*offers)


def outfit_lingerie(c):
    """2: Balconette-BH mit Traegern, Hoeschen, Strapsguertel mit vier Strapsen, Netzstruempfe mit Spitzenrand."""
    offers = [(0.585 - c.z, G_STOCKING), (band(c.z, 0.585, 0.62), G_SHOE)]
    if c.arm < 0.6:
        cup_top = c.apex + 0.04 - 6.0 * (c.ax - c.apex_x) ** 2
        cups = min(cup_top - c.z, c.z - (c.apex - 0.075), (c.apex_x + 0.075) - c.ax, (c.front - 0.5) * 0.08)
        under = band(c.z, c.apex - 0.078, c.apex - 0.06)
        strap_f = min(0.009 - abs(c.ax - (c.apex_x + 0.004)), c.z - c.apex, 1.45 - c.z)
        strap_b = min(0.009 - abs(c.ax - 0.1), c.z - (c.apex - 0.07), 1.45 - c.z, (0.5 - c.front) * 0.08)
        d_leg = lerp(line_dist(c.z, c.crotch + 0.02, 0.6, c.ax), line_dist(c.z, c.crotch, 0.95, c.ax), c.front)
        panty = min(d_leg, c.crotch + 0.12 - c.z)
        belt = band(c.z, c.crotch + 0.17, c.crotch + 0.215)
        garters = -1.0
        for gx, front in ((0.105, True), (0.095, False)):
            ok = (c.front - 0.5) if front else (0.5 - c.front)
            garters = max(garters, min(0.0065 - abs(c.ax - gx), c.z - 0.6, c.crotch + 0.175 - c.z, ok * 0.08))
        offers += [(c.torso(cups), G_SUIT), (c.torso(under), G_SUIT), (c.torso(strap_f), G_SUIT),
                   (c.torso(strap_b), G_SUIT), (c.torso(panty), G_SUIT), (c.torso(belt), G_SHOE),
                   (garters, G_SHOE)]
    return _best(*offers)


def outfit_catsuit(c):
    """3: Lack-Catsuit bis zum Stehkragen, tiefer V-Ausschnitt bis zum Nabel, Rauten-Ausschnitt im Ruecken, Hueft-Ovale;
    Arme mit Handschuh durchgehend, Stiefel an den Fuessen."""
    navel = c.crotch + 0.24
    plunge_w = lerp(0.0, 0.055, smoothstep(navel, 1.47, c.z))
    d_plunge = min(plunge_w - c.ax, c.z - navel, (c.front - 0.5) * 0.1)
    dz = (c.z - (c.crotch + 0.37)) / 0.13
    dx = c.ax / 0.075
    d_back = min((1.0 - (abs(dx) + abs(dz))) * 0.05, (0.5 - c.front) * 0.1)
    zc = c.crotch + 0.12
    e = math.sqrt(((c.ang + 5.0) / 22.0) ** 2 + ((c.z - zc) / 0.045) ** 2)
    d_hip = (1.0 - e) * 0.04
    suit = min(1.525 - c.z, -d_plunge, -d_back, -d_hip) if c.arm < 0.5 else 1.525 - c.z
    garment = G_GLOVE if c.arm >= 0.5 else (G_SHOE if c.z < 0.13 else G_SUIT)
    return _best((suit, garment))


OUTFITS = [outfit_monokini, outfit_bikini, outfit_lingerie, outfit_catsuit]


def zone_colors(body, lm, lift, n_body, outfit):
    me = body.data
    wts = weights_of(body)
    attr = me.color_attributes.get("Zone") or me.color_attributes.new("Zone", 'FLOAT_COLOR', 'POINT')
    values = []
    for v in me.vertices[:n_body]:
        d, g = outfit(Ctx(v.co, wts[v.index], lm, lift))
        values.append((d, g))
    for i, (d, g) in enumerate(values):
        attr.data[i].color = (max(0.0, min(1.0, 0.5 + d * FIELD_SCALE)), g, 0.0, 1.0)
    me.color_attributes.active_color = attr
    # Unter dem Stoff glätten: Schritt und Brustwarzen zeichnen sich nicht ab
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    smooth = [bm.verts[i] for i, (d, g) in enumerate(values) if d > 0.004
              and ((abs(bm.verts[i].co.x) < 0.07 and bm.verts[i].co.z - lift < lm["crotch"] + 0.09 and bm.verts[i].co.y < 0.03)
                   or (abs(abs(bm.verts[i].co.x) - lm["apex_x"]) < 0.035 and abs(bm.verts[i].co.z - lift - lm["apex"]) < 0.035))]
    for _ in range(6):
        bmesh.ops.smooth_vert(bm, verts=smooth, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    cloth = sum(1 for d, _g in values if d > 0.0)
    log("Zonenfeld:", cloth, "von", len(values), "Punkten Stoff, geglättet", len(smooth))


def set_part_colors(body, first, colors):
    attr = body.data.color_attributes["Zone"]
    for i, c in enumerate(colors):
        attr.data[first + i].color = c


# ---------------------------------------------------------------------------
# Zusatzteile (werden in den Körper eingefügt; Gewichte je Knochen)
# ---------------------------------------------------------------------------
class Part:
    def __init__(self, color):
        self.verts = []      # Vector
        self.faces = []      # (indices, material, uv)
        self.weights = []    # dict knochen -> gewicht
        self.color = color   # Zonenfarbe aller Punkte

    def v(self, p, w):
        self.verts.append(Vector(p))
        self.weights.append(w)
        return len(self.verts) - 1

    def f(self, idx, mat, uv=None):
        self.faces.append((tuple(idx), mat, uv))


def merge_part(body, part):
    me = body.data
    first = len(me.vertices)
    bm = bmesh.new()
    bm.from_mesh(me)
    deform = bm.verts.layers.deform.verify()
    uv_layer = bm.loops.layers.uv.active
    groups = {g.name: g.index for g in body.vertex_groups}
    new = []
    for p, w in zip(part.verts, part.weights):
        bv = bm.verts.new(p)
        for n, x in w.items():
            if n not in groups:
                groups[n] = body.vertex_groups.new(name=n).index
            bv[deform][groups[n]] = x
        new.append(bv)
    for idx, mat, uv in part.faces:
        try:
            f = bm.faces.new([new[i] for i in idx])
        except ValueError:
            continue
        f.material_index = mat
        f.smooth = True
        if uv is not None and uv_layer is not None:
            for loop, coord in zip(f.loops, uv):
                loop[uv_layer].uv = coord
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    set_part_colors(body, first, [part.color] * len(part.verts))


def eyes_part(eyes):
    part = Part((0.0, G_SUIT, 1.0, 1.0))     # b = 1: Auge (der Shader zeichnet Iris-Glanz)
    for side, (center, radius) in eyes.items():
        rings, segs = 10, 16
        idx = []
        for r in range(rings + 1):
            th = math.pi * r / rings
            row = []
            for s in range(segs):
                ph = 2.0 * math.pi * s / segs
                p = center + Vector((math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), math.cos(th))) * radius * 0.97
                row.append(part.v(p, {"head": 1.0}))
            idx.append(row)
        for r in range(rings):
            for s in range(segs):
                a, b = idx[r][s], idx[r][(s + 1) % segs]
                c, d = idx[r + 1][(s + 1) % segs], idx[r + 1][s]
                part.f((a, d, c, b), BODY_MAT)
    return part


def heels_part(body):
    """Absatz-Stift unter jeder Ferse: von der Fersenunterseite senkrecht auf den Boden, spitz zulaufend."""
    part = Part((1.0, G_SHOE, 0.0, 1.0))
    me = body.data
    groups = {g.index: g.name for g in body.vertex_groups}
    for side, sx in (("l", 1.0), ("r", -1.0)):
        foot = [v.co for v in me.vertices
                if any(groups[g.group] == "foot_" + side and g.weight > 0.6 for g in v.groups) and v.co.x * sx > 0.0]
        back_y = max(c.y for c in foot)
        heel = [c for c in foot if c.y > back_y - 0.03]
        hz = min(c.z for c in heel)
        hx = sum(c.x for c in heel) / len(heel)
        hy = back_y - 0.022
        top_w, top_d, tip = 0.017, 0.02, 0.006
        rings = []
        for z, hw, hd, dy in ((hz + 0.006, top_w, top_d, 0.0), (hz * 0.55, top_w * 0.55, top_d * 0.5, -0.004),
                              (0.0, tip, tip, -0.006)):
            ring = [part.v((hx + ax * hw, hy + dy + ay * hd, z), {"foot_" + side: 1.0})
                    for ax, ay in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(4):
                j = (i + 1) % 4
                part.f((a[i], a[j], b[j], b[i]), BODY_MAT)
        part.f(tuple(reversed(rings[-1])), BODY_MAT)
        log("Absatz", side, "Ferse %.3f m über Boden" % hz)
    return part


def hair_part(body, eyes, lift, style="long"):
    """Haare in drei Schnitten, alle mit derselben Kappe (Kopfflaechen ueber dem Haaransatz, nach aussen versetzt):
    long      Vorhang ueber den Ruecken bis knapp ueber die Taille, Straehnenenden ungleich lang
    ponytail  hoher Pferdeschwanz: Roehre vom Hinterkopf bis zwischen die Schulterblaetter, Haargummi
    bob       kinnlanger Bob rundum (auch seitlich ums Gesicht), Spitzen nach innen, Pony ueber der Stirn
    UV: u = Winkel um den Kopf (0..1), v = Laenge (1 oben)."""
    random.seed(7)
    part = Part((0.0, 0.0, 0.0, 1.0))
    me = body.data
    wts = weights_of(body)
    eye_z = sum(c.z for c, _r in eyes.values()) / max(len(eyes), 1)
    head_pts = [v for v in me.vertices if wts[v.index].get("head", 0.0) > 0.5]
    cy = sum(v.co.y for v in head_pts) / len(head_pts)
    top = max(v.co.z for v in head_pts)
    cz = eye_z + 0.01
    z_end = 1.13 + lift

    def hairline(p):
        ang = math.degrees(math.atan2(p.y - cy, abs(p.x)))   # -90 Gesicht, +90 Hinterkopf
        front = eye_z + (0.05 if style == "bob" else 0.062)
        side = eye_z + 0.012
        back = eye_z - 0.075
        if ang < -40.0:
            return lerp(side, front, smoothstep(-40.0, -65.0, ang))
        return lerp(side, back, smoothstep(-20.0, 60.0, ang))

    def hair_uv(p):
        u = 0.5 + math.atan2(p.x, p.y - cy) / (2.0 * math.pi)
        return (u, (p.z - z_end) / (top - z_end))

    def weights_at(z):
        w_head = smoothstep(cz - 0.1, cz + 0.02, z)
        rest = 1.0 - w_head
        w_neck = rest * smoothstep(1.36 + lift, 1.47 + lift, z)
        w_sp = rest - w_neck
        w = {"head": w_head}
        if w_neck > 1e-3:
            w["neck_01"] = w_neck
        if w_sp > 1e-3:
            w["spine_03"] = w_sp
        return w

    # Kappe
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    cap_faces = [f for f in bm.faces
                 if all(wts[v.index].get("head", 0.0) > 0.4 for v in f.verts if v.index < len(wts))
                 and f.calc_center_median().z > hairline(f.calc_center_median())]
    vmap = {}
    for f in cap_faces:
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = part.v(v.co + v.normal * 0.011, dict(wts[v.index]))
        idx = [vmap[v.index] for v in f.verts]
        part.f(idx, HAIR_MAT, [hair_uv(part.verts[i]) for i in idx])
    bm.free()

    body_pts = [(v.co.x, v.co.y, v.co.z) for v in me.vertices
                if wsum(wts[v.index], ARM_BONES) < 0.3 and v.co.z > 1.0 + lift]

    def surface_y(x, z):
        best = -1.0
        for (px, py, pz) in body_pts:
            if abs(px - x) < 0.03 and abs(pz - z) < 0.025 and py > best:
                best = py
        return best

    def sheet(cols, rows, th_range, z_of, xy_of, wts_of):
        grid = []
        for r in range(rows + 1):
            t = r / rows
            row = []
            for c in range(cols + 1):
                sc = c / cols
                th = math.radians(lerp(th_range[0], th_range[1], sc))
                z = z_of(t, c)
                x, y = xy_of(th, z, t, r, c)
                row.append(part.v((x, y, z), wts_of(z)))
            grid.append(row)
        for r in range(rows):
            for c in range(cols):
                uv = ((c / cols, 1 - r / rows), (c / cols, 1 - (r + 1) / rows),
                      ((c + 1) / cols, 1 - (r + 1) / rows), ((c + 1) / cols, 1 - r / rows))
                part.f((grid[r][c], grid[r + 1][c], grid[r + 1][c + 1], grid[r][c + 1]), HAIR_MAT, uv)

    head_rx, head_ry = 0.086, 0.106

    if style == "long":
        z_top = top - 0.01
        z_mid = cz - 0.25
        ends = [z_end + random.uniform(-0.06, 0.07) for _ in range(37)]

        def z_long(t, c):
            return lerp(z_top, z_mid, t / 0.35) if t < 0.35 else lerp(z_mid, ends[c], (t - 0.35) / 0.65)

        def xy_long(th, z, t, r, c):
            k = smoothstep(cz + 0.02, cz - 0.11, z)
            dome = math.sqrt(max(0.0, 1.0 - ((z - cz) / (top - cz + 0.012)) ** 2)) if z > cz else 1.0
            hx = math.sin(th) * head_rx * dome
            hy = cy + math.cos(th) * head_ry * dome
            width = lerp(0.105, 0.135, smoothstep(cz - 0.1, cz - 0.3, z))
            x = lerp(hx, math.sin(th) * width, k)
            y = lerp(hy, cy + 0.07 + math.cos(th) * 0.035 - (1.0 - math.cos(th)) * 0.02, k)
            if k > 0.0:
                sy = surface_y(x, z)
                if sy > -0.5:
                    y = max(y, sy + 0.018 + 0.01 * k)
            y += 0.004 * math.sin(c * 2.1 + r * 0.35) * k
            x += 0.003 * math.sin(r * 0.9 + c) * k
            return x, y

        sheet(36, 30, (-112.0, 112.0), z_long, xy_long, weights_at)

    elif style == "bob":
        z_top = top - 0.01
        chin = cz - 0.115
        ends = [chin + random.uniform(-0.012, 0.012) for _ in range(41)]

        def z_bob(t, c):
            return lerp(z_top, ends[c], t)

        def xy_bob(th, z, t, r, c):
            dome = math.sqrt(max(0.0, 1.0 - ((z - cz) / (top - cz + 0.012)) ** 2)) if z > cz else 1.0
            # unten weiter als der Kopf, an den Spitzen nach innen geschwungen
            flare = 1.0 + 0.32 * smoothstep(cz + 0.02, cz - 0.07, z) - 0.12 * smoothstep(chin + 0.03, chin, z)
            rx, ry = head_rx * 1.08 * flare, head_ry * 1.06 * flare
            return math.sin(th) * rx * max(dome, 0.35 if z > cz else 1.0), cy + math.cos(th) * ry * max(dome, 0.35 if z > cz else 1.0)

        # 0 = hinten; bis 150 Grad nach vorn, das Gesicht (vorne +-30 Grad) bleibt frei
        sheet(40, 18, (-150.0, 150.0), z_bob, xy_bob, lambda z: {"head": 1.0})
        # Pony: gebogene Flaeche vor der Stirn vom Haaransatz bis knapp ueber die Brauen
        forehead = [v.co for v in head_pts if abs(v.co.x) < 0.03 and eye_z + 0.03 < v.co.z < eye_z + 0.07]
        fy = min(c_.y for c_ in forehead) - 0.012 if forehead else cy - head_ry - 0.012

        def z_fringe(t, c):
            return lerp(eye_z + 0.075, eye_z + 0.022 + 0.006 * math.sin(c * 1.7), t)

        def xy_fringe(th, z, t, r, c):
            x = math.sin(th) * 0.07
            return x, fy + 0.035 * (x / 0.07) ** 2

        sheet(16, 6, (-80.0, 80.0), z_fringe, xy_fringe, lambda z: {"head": 1.0})

    elif style == "ponytail":
        # Ansatz hoch am Hinterkopf, Roehre faellt in einem Bogen auf den Ruecken
        p0 = Vector((0.0, cy + head_ry * 0.92, top - 0.05))
        path = [p0, p0 + Vector((0.0, 0.05, 0.01)), Vector((0.0, cy + 0.17, cz - 0.02)),
                Vector((0.0, cy + 0.15, cz - 0.2)), Vector((0.0, cy + 0.13, cz - 0.38))]
        rings, sides = 22, 14
        pts = []
        for i in range(rings + 1):
            t = i / rings
            f = t * (len(path) - 1)
            k = min(int(f), len(path) - 2)
            u = f - k
            # Catmull-Rom durch die Stuetzpunkte
            p_a = path[max(k - 1, 0)]
            p_b, p_c = path[k], path[k + 1]
            p_d = path[min(k + 2, len(path) - 1)]
            u2, u3 = u * u, u * u * u
            pt = 0.5 * ((2.0 * p_b) + (-p_a + p_c) * u + (2.0 * p_a - 5.0 * p_b + 4.0 * p_c - p_d) * u2
                        + (-p_a + 3.0 * p_b - 3.0 * p_c + p_d) * u3)
            if t > 0.3:
                sy = surface_y(0.0, pt.z)
                if sy > -0.5:
                    pt.y = max(pt.y, sy + 0.045)
            pts.append(pt)
        ring_idx = []
        for i, pt in enumerate(pts):
            t = i / rings
            nxt = pts[min(i + 1, rings)] - pts[max(i - 1, 0)]
            tangent = nxt.normalized()
            side_v = Vector((1.0, 0.0, 0.0))
            up_v = tangent.cross(side_v).normalized()
            radius = lerp(0.03, 0.045, smoothstep(0.0, 0.25, t)) * lerp(1.0, 0.25, smoothstep(0.55, 1.0, t))
            ring = []
            for j in range(sides):
                a = 2.0 * math.pi * j / sides
                off = side_v * math.cos(a) * radius + up_v * math.sin(a) * radius * 0.8
                ring.append(part.v(pt + off, weights_at(pt.z)))
            ring_idx.append(ring)
        for i in range(rings):
            for j in range(sides):
                k2 = (j + 1) % sides
                uv = ((j / sides, 1 - i / rings), (j / sides, 1 - (i + 1) / rings),
                      ((j + 1) / sides, 1 - (i + 1) / rings), ((j + 1) / sides, 1 - i / rings))
                part.f((ring_idx[i][j], ring_idx[i + 1][j], ring_idx[i + 1][k2], ring_idx[i][k2]), HAIR_MAT, uv)
        part.f(tuple(reversed(ring_idx[-1])), HAIR_MAT, [(0.5, 0.0)] * sides)
    log("Haare", style, ": Kappe", len(cap_faces), "Flaechen,", len(part.verts), "Punkte")
    return part


# ---------------------------------------------------------------------------
def preview_materials(body):
    """Nur für die Blender-Vorschau: Punktfarbe sichtbar machen (Stoff dunkel, Saum gelb, Haut hell)."""
    scene = bpy.context.scene
    scene.display.shading.color_type = 'VERTEX'


def save_preview(name, objs, views=(("front", 0.0), ("side", 90.0), ("back", 180.0))):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.render.resolution_x = 700
    scene.render.resolution_y = 1000
    zmax = max((o.matrix_world @ Vector(c)).z for o in objs if o.type == 'MESH' for c in o.bound_box)
    cam_data = bpy.data.cameras.new("pv")
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = zmax * 1.08
    cam = bpy.data.objects.new("pv", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for label, deg in views:
        a = math.radians(deg)
        cam.location = (math.sin(a) * 6.0, -math.cos(a) * 6.0, zmax / 2.0)
        cam.rotation_euler = (math.radians(90), 0.0, a)
        scene.render.filepath = os.path.join(OUT, "%s_%s.png" % (name, label))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def export(bodies, rig):
    for ob in bpy.context.view_layer.objects:
        ob.select_set(ob in bodies or ob == rig)
    bpy.context.view_layer.objects.active = rig
    path = os.path.join(OUT, "holo_dancer.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_skins=True,
                              export_animations=False, export_morph=False, export_apply=False,
                              export_yup=True, export_texcoords=True, export_normals=True,
                              export_materials='EXPORT', export_def_bones=False,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    log("glb", path, "%.1f KB" % (os.path.getsize(path) / 1024.0))


# Varianten: (Outfit, Frisur). Alle teilen Skelett und Skin; das Spiel waehlt je Figur eine (holo_dancer.gd).
# Netze heissen "look_<n>" – das Spiel sortiert nach Namen.
LOOKS = [(0, "long"), (1, "ponytail"), (2, "long"), (3, "bob")]


def main():
    body, rig, eyes = build_body()
    wts = weights_of(body)
    lm = landmarks(body, wts, rig)
    lift = heel_pose(body, rig)
    eyes = {k: (c + Vector((0.0, 0.0, lift)), r) for k, (c, r) in eyes.items()}
    me = body.data
    while len(me.materials) < len(MAT_NAMES):
        mat = bpy.data.materials.new(MAT_NAMES[len(me.materials)])
        mat.diffuse_color = MAT_COLORS[len(me.materials)]
        me.materials.append(mat)
    for poly in me.polygons:
        poly.material_index = BODY_MAT
    n_body = len(me.vertices)
    looks = []
    for n, (outfit, hair) in enumerate(LOOKS):
        ob = body.copy()
        ob.data = body.data.copy()
        ob.name = "look_%d" % n
        ob.data.name = "look_%d" % n
        bpy.context.scene.collection.objects.link(ob)
        zone_colors(ob, lm, lift, n_body, OUTFITS[outfit])
        merge_part(ob, hair_part(ob, eyes, lift, hair))
        merge_part(ob, eyes_part(eyes))
        merge_part(ob, heels_part(ob))
        log("Look", n, OUTFITS[outfit].__name__, hair, ":", len(ob.data.vertices), "Punkte",
            sum(len(p.vertices) - 2 for p in ob.data.polygons), "Dreiecke")
        looks.append(ob)
    bpy.data.objects.remove(body)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "holo_dancer.blend"))
    export(looks, rig)
    if PREVIEW:
        preview_materials(looks[0])
        for i, ob in enumerate(looks):
            for other in looks:
                other.hide_render = other is not ob
            save_preview("look%d" % i, [ob])


main()
