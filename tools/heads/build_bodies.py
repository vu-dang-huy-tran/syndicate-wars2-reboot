# build_bodies.py – ECHTE KÖRPER der Spielfiguren (Blender 5.2, headless), Gegenstück zu build_heads.py.
#
# Nutzer 2026-10-26: „okay nur der kopf aleine sieht schelcht aus, der kröper muss eigentlich übernommen werden, grad die figuren die
# leicht bekleidet sind“. Die Körper der Spielfiguren waren Lofts mit Zylinder-Armen und Gelenkkugeln.
#
# QUELLEN (nur gelesen):
#   Frau: assets/holo_dancer/holo_dancer.glb, Netz look_0 (MPFB-Frau, CC0), wie der Frauenkopf.
#   Mann: MPFB 2 (Blender-Erweiterung, Assets CC0), Mann mit Skelett "game_engine" – dieselbe Netz-Familie wie die Tänzerin. Die
#         Körper der Intro-Figuren (Human Base Meshes) sind unter der Kleidung weggeschnitten (gemessen: kein Rumpf, keine Ober-
#         schenkel, keine Oberarme) und taugen darum nur für den Kopf.
#
# VERFAHREN
#   1. Ruhegeometrie + Skin-Gewichte + Gelenke (Knochenköpfe) der Quelle, um 180° gedreht (Blick +Y = Spiel -Z).
#   2. Umzielen per Linear-Blend-Skinning: jeder Knochen bekommt eine Abbildung Quellknochen -> Spielglied (humanoid_builder:
#      Hüfte 0,92, Knie 0,50, Knöchel 0,06, Schulter 1,45 / ±0,182 bzw. ±0,152, Ellbogen und Handgelenk an den hängenden Armen,
#      5° nach außen wie shoulder.rotation.z). Die Arme kommen dabei aus der A-Haltung nach unten, die Proportionen auf die Gelenke
#      des Spiels – Waffenhaltung, Sitze, Kollision bleiben.
#   3. Rumpf auf die Querschnitte des Spiels (humanoid_builder.TORSO_MALE/FEMALE) eingepasst (Mäntel, Westen, Röcke, Gürtel bauen
#      darauf auf), der Hals auf den Halsstummel des echten Kopfes (assets/models/heads/head_*.glb). Mann seit 2026-11-13 dazu
#      unter Kopf und Arme gerückt, zum Hals hin verjüngt, Varianten vorn gedeckelt (siehe BRUSTKORB DER MÄNNER vor fit_torso).
#   4. Zerlegt in starre Teile je Gelenk des Rigs: Rumpf (Oberkörper-Drehpunkt), Oberschenkel (Hüfte), Unterschenkel (Knie),
#      Oberarm (Schulter), Unterarm mit Hand (Ellbogen; für Techniker-Handschuhe auch ohne Hand). Das Kind-Teil reicht über das
#      Gelenk ins Eltern-Teil hinein, dort 2 mm nach innen gerückt (in Ruhe unsichtbar, beim Beugen füllt es den Spalt). Die
#      Schnittränder sind geschlossen. Jedes Teil steht in den Koordinaten seines Drehpunkts.
#   5. Punktfarbe = Kleidungszonen (shaders/body_skin.gdshader): R = Höhe/2 in Ruhe, G = Arm-Anteil, B = Bein-Anteil,
#      A = Lage entlang des Glieds /1,5 (Arm: 0 Schulter … 1 Handgelenk … Hand bis 1,3; Bein: 0 Hüfte … 1 Knöchel).
#
# Aufruf:
#   blender --background --factory-startup --python tools/heads/build_bodies.py -- <holo_dancer.glb> <heads_dir> <out_dir>
# Ausgabe: <out>/body_male.glb, <out>/body_female.glb mit den Netzen torso, thigh_l/_r, shin_l/_r, uarm_l/_r, farm_l/_r,
# farm_bare_l/_r (ohne Hand, nur Mann).
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix
import addon_utils

argv = sys.argv[sys.argv.index("--") + 1:]
DANCER, HEADS, OUT = argv[0], argv[1], argv[2]
ONLY = argv[3] if len(argv) > 3 else ""   # "female" / "male": nur dieses Geschlecht bauen (das andere glb bleibt unberührt)
RING_HEADS = argv[4] if len(argv) > 4 else HEADS   # Köpfe, aus deren Stummel der Halsring gelesen wird (head_ring)
STUB_BOTTOM = {True: (1.504, 0.9), False: (1.498, 0.9)}   # build_heads: Boden des Halsstummels (Höhe, Einzug des Schnittrings)
NECK_RING = None  # (Mitte x, Mitte z, Radien je Winkel) des Kopf-Halsrings, setzt build() für build_piece (Frauen und Männer)
os.makedirs(OUT, exist_ok=True)

# Spielmaße (humanoid_builder.gd)
HIP_Y, THIGH, SHIN = 0.92, 0.42, 0.44
SHOULDER_Y, UPPER_ARM, FOREARM = 1.45, 0.28, 0.27
HEAD_Y, NECK_Y = 1.67, 1.53
ARM_TILT = 0.05
TORSO = {
    False: [[0.84, 0.165, 0.105, 0.0], [0.96, 0.175, 0.112, 0.0], [1.08, 0.152, 0.1, 0.0], [1.2, 0.168, 0.11, -0.005],
            [1.32, 0.188, 0.12, -0.01], [1.42, 0.195, 0.105, 0.0], [1.49, 0.13, 0.078, 0.0], [1.53, 0.055, 0.05, 0.0]],
    True: [[0.84, 0.162, 0.105, 0.0], [0.95, 0.18, 0.116, 0.01], [1.08, 0.118, 0.082, 0.0], [1.19, 0.132, 0.09, -0.005],
           [1.28, 0.148, 0.122, -0.025], [1.37, 0.152, 0.095, -0.005], [1.44, 0.162, 0.08, 0.0], [1.49, 0.1, 0.064, 0.0],
           [1.52, 0.048, 0.045, 0.0]],
}
HIP_X = {False: 0.095, True: 0.085}
SHOULDER_X = {False: 0.182, True: 0.152}
NECK_CUT = 1.536        # Rumpf endet hier (der Halsstummel des Kopfes reicht bis 1,498 hinein)
ANKLE_CUT = 0.078       # Unterschenkel enden im Schuh (Schuhhöhe 0,105)
OVERLAP_SHARE = 0.12    # Kind-Teil reicht so weit ins Eltern-Teil (Gewichtsanteil)
INSET = 0.003           # … und liegt dort so weit innen
DECIMATE = 0.55


def log(*a):
    print("[bodies]", *a)
    sys.stdout.flush()


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def to_game(p):
    """Blender (Blick +Y nach der Drehung) -> Spiel (x, y hoch, z nach hinten)."""
    return Vector((p.x, p.z, -p.y))


def to_blender(g):
    return Vector((g.x, -g.z, g.y))


GROUP_OF = {}
for side in "lr":
    GROUP_OF["upperarm_" + side] = "uarm_" + side
    GROUP_OF["lowerarm_" + side] = "farm_" + side
    GROUP_OF["hand_" + side] = "farm_" + side
    for f in ("index", "middle", "ring", "pinky", "thumb"):
        for k in "123":
            GROUP_OF["%s_0%s_%s" % (f, k, side)] = "farm_" + side
    GROUP_OF["thigh_" + side] = "thigh_" + side
    GROUP_OF["calf_" + side] = "shin_" + side
    GROUP_OF["foot_" + side] = "shin_" + side
    GROUP_OF["ball_" + side] = "shin_" + side
HAND_BONES = set(b for b in GROUP_OF if b.startswith(("hand_", "index", "middle", "ring", "pinky", "thumb")))
PARENT = {"uarm_l": "torso", "uarm_r": "torso", "farm_l": "uarm_l", "farm_r": "uarm_r", "thigh_l": "torso", "thigh_r": "torso",
          "shin_l": "thigh_l", "shin_r": "thigh_r"}


def group(bone):
    return GROUP_OF.get(bone, "torso")


# ---------------------------------------------------------------------------------------------------------------
#  Quellen
# ---------------------------------------------------------------------------------------------------------------
def source_from(obj, arm, keep_vertex):
    """Ruhegeometrie (Formschlüssel ausgewertet, ohne Skelett/Maske) -> (verts[Vector], faces[[i]], weights[{bone: w}],
    joints{bone: (head, tail)}), alles um 180° um Z gedreht."""
    for m in obj.modifiers:
        m.show_viewport = False
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    rot = Matrix.Rotation(math.pi, 4, 'Z') @ obj.matrix_world
    names = {g.index: g.name for g in obj.vertex_groups}
    bones = set(b.name for b in arm.data.bones)
    keep = [keep_vertex(obj, v) for v in obj.data.vertices]
    index = {}
    verts, weights = [], []
    at = {}   # glTF trennt Punkte an UV-Nähten – gleiche Lage = EIN Punkt (sonst klaffen die Nähte als Löcher)
    for v in me.vertices:
        if not keep[v.index]:
            continue
        key = (round(v.co.x, 5), round(v.co.y, 5), round(v.co.z, 5))
        if key in at:
            index[v.index] = at[key]
            continue
        at[key] = len(verts)
        index[v.index] = len(verts)
        verts.append(rot @ v.co)
        w = {}
        for g in obj.data.vertices[v.index].groups:
            n = names[g.group]
            if n in bones and g.weight > 0.0:
                w[n] = w.get(n, 0.0) + g.weight
        tot = sum(w.values())
        weights.append({k: x / tot for k, x in w.items()} if tot > 0 else {"pelvis": 1.0})
    faces = []
    for p in me.polygons:
        if all(i in index for i in p.vertices):
            f = [index[i] for i in p.vertices]
            if len(set(f)) == len(f):
                faces.append(f)
    ev.to_mesh_clear()
    arot = Matrix.Rotation(math.pi, 4, 'Z') @ arm.matrix_world
    joints = {b.name: (arot @ b.head_local, arot @ b.tail_local) for b in arm.data.bones}
    log("SOURCE", obj.name, "verts", len(verts), "faces", len(faces))
    return verts, faces, weights, joints


def dancer_source():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=DANCER)
    obj = bpy.data.objects["look_0"]
    arm = obj.parent
    mats = [m.name if m else "" for m in obj.data.materials]
    hair = set(i for i, n in enumerate(mats) if n.startswith("hair"))
    bad = set()
    for p in obj.data.polygons:
        if p.material_index in hair:
            bad.update(p.vertices)
    # Nur der Körper selbst: die größte zusammenhängende Fläche. Augenkugeln, Absatzstifte und der Haar-VORHANG der Tänzerin
    # (Material "body", hing als Platte über den Rücken) sind eigene lose Teile.
    me = obj.data
    parent = list(range(len(me.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    # glTF trennt die Punkte an UV-Nähten: gleiche Lage = verbunden
    at = {}
    for v in me.vertices:
        key = (round(v.co.x, 5), round(v.co.y, 5), round(v.co.z, 5))
        if key in at:
            a, b = find(v.index), find(at[key])
            if a != b:
                parent[a] = b
        else:
            at[key] = v.index
    size = {}
    for v in me.vertices:
        if v.index not in bad:
            r = find(v.index)
            size[r] = size.get(r, 0) + 1
    main = max(size.items(), key=lambda kv: kv[1])[0]
    log("DANCER parts", len(size), "main", size[main])
    return source_from(obj, arm, lambda o, v: v.index not in bad and find(v.index) == main)


MALE_BASE = {"gender": 1.0, "age": 0.5, "muscle": 0.72, "weight": 0.55, "height": 0.6, "proportions": 0.65}
FEMALE_BASE = {"gender": 0.0, "age": 0.45, "muscle": 0.45, "weight": 0.5, "height": 0.73, "proportions": 0.75, "cupsize": 0.45,
               "firmness": 0.55}
## KÖRPERVARIANTEN (Nutzer 2026-10-26: „nun alle zivilisten mehr varieiren, farben und formen“): Variante 0 ist der bisherige Körper
## (Mann: MPFB-Grundmann, Frau: Holo-Tänzerin), dazu je vier MPFB-Körper. Alle mit denselben Gelenken und Schnitten; die Rumpf-
## Einpassung nimmt die Faktoren der Variante 0 (die Unterschiede zwischen schlank und kräftig bleiben erhalten).
MALE_VARIANTS = [MALE_BASE,
                 dict(MALE_BASE, muscle=0.5, weight=0.22, _girth=0.95, _shift=0.026),   # 1 schlank (_shift: siehe MALE_SHIFT)
                 dict(MALE_BASE, muscle=0.35, weight=1.0, _girth=1.1),       # 2 kräftig/dick
                 dict(MALE_BASE, muscle=1.0, weight=0.62, _girth=1.04),      # 3 muskulös
                 dict(MALE_BASE, age=0.86, muscle=0.35, weight=0.78, _girth=1.04)]   # 4 älter
FEMALE_VARIANTS = ["dancer",
                   dict(FEMALE_BASE, muscle=0.4, weight=0.22, cupsize=0.15, firmness=0.6, _girth=0.96),   # 1 schlank, klein
                   dict(FEMALE_BASE),                                                                    # 2 normal
                   dict(FEMALE_BASE, muscle=0.35, weight=1.0, cupsize=0.8, firmness=0.4, _girth=1.09),    # 3 kräftig/dick
                   dict(FEMALE_BASE, age=0.86, weight=0.7, cupsize=0.55, firmness=0.25, _girth=1.03)]     # 4 älter


def mpfb_source(macros):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.user_default.mpfb", default_set=True, persistent=False)
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    d = TargetService.get_default_macro_info_dict()
    d.update({k: v for k, v in macros.items() if not k.startswith("_")})
    d["race"] = {"asian": 0.33, "caucasian": 0.34, "african": 0.33}
    body = HumanService.create_human(macro_detail_dict=d)
    arm = HumanService.add_builtin_rig(body, "game_engine")
    gi = body.vertex_groups["body"].index
    return source_from(body, arm, lambda o, v: any(g.group == gi and g.weight > 0.5 for g in v.groups))


def male_source():
    return mpfb_source(MALE_BASE)


# ---------------------------------------------------------------------------------------------------------------
#  Umzielen
# ---------------------------------------------------------------------------------------------------------------
def limb_matrix(src_a, src_b, tgt_a, tgt_b, cross, along=None):
    d_s = (src_b - src_a)
    d_t = (tgt_b - tgt_a)
    ls, lt = d_s.length, d_t.length
    d_s.normalize()
    d_t.normalize()
    k = (lt / ls) if along is None else along
    # Skalierung entlang d_s um k, quer um cross
    outer = Matrix(((d_s.x * d_s.x, d_s.x * d_s.y, d_s.x * d_s.z), (d_s.y * d_s.x, d_s.y * d_s.y, d_s.y * d_s.z),
                    (d_s.z * d_s.x, d_s.z * d_s.y, d_s.z * d_s.z)))
    S = Matrix.Identity(3) * cross + outer * (k - cross)
    R = d_s.rotation_difference(d_t).to_matrix()
    M3 = R @ S
    M = M3.to_4x4()
    M.translation = tgt_a - M3 @ src_a
    return M


def calm_back(verts, weights, joints):
    """Oberarm-Gewichte reichen bei beiden Quellen weit über Schulterblatt und Brust. Beim Umzielen (Arme aus der A-Haltung
    ~45° nach unten) zogen sie die Rückenhaut als Platte nach hinten. Medial der Schulter gehen sie weich an den Rumpf
    (spine_03) – die Teile-Zuordnung folgt denselben Gewichten."""
    sx = abs(joints["upperarm_l"][0].x)
    arm_bones = set(b for b in GROUP_OF if GROUP_OF[b].startswith(("uarm", "farm")))
    for p, w in zip(verts, weights):
        f = sstep(sx - 0.012, sx - 0.05, abs(p.x))
        if f <= 0.0:
            continue
        moved = 0.0
        for b in list(w.keys()):
            if b in arm_bones:
                x = w[b] * f
                w[b] -= x
                moved += x
        if moved > 0.0:
            w["spine_03"] = w.get("spine_03", 0.0) + moved


FINGERS = ("index", "middle", "ring", "pinky")
## HANDHALTUNG (Nutzer 2026-10-26: „waffen liegen seltsam in den händen der figuren“ – die Quellhände waren flach und gespreizt):
## Beugung je Fingerglied (Grundglied, Mittelglied, Endglied) in Grad; Daumen eigene Werte. "relaxed" = leere Hand, locker
## gebeugt; "grip" = Faust um einen Griff (die Waffe sitzt mit ihrem Ursprung = Griff im Tunnel der Faust).
CURL = {"relaxed": ((18.0, 28.0, 18.0), (6.0, 12.0, 8.0)), "grip": ((82.0, 98.0, 58.0), (28.0, 42.0, 36.0))}
ADDUCT = {"relaxed": 22.0, "grip": 38.0}   # Daumen an die Hand heran (Grad)


def finger_curls(joints, side, mode):
    """Je Fingerknochen eine Matrix im Quellraum: die Glieder um ihre Gelenke zur Handfläche gebeugt (Kette Grund-, Mittel-,
    Endglied). Handflächenseite = die Seite, auf der der Daumen steht."""
    J = lambda n: joints[n][0]
    fing, thumb = CURL[mode]
    lateral = (J("index_01_" + side) - J("pinky_01_" + side)).normalized()
    fdir = (J("middle_02_" + side) - J("middle_01_" + side)).normalized()
    kc = sum((J("%s_01_%s" % (f, side)) for f in FINGERS), Vector()) / 4.0
    palm = lateral.cross(fdir).normalized()
    if palm.dot(J("thumb_02_" + side) - kc) < 0.0:
        palm = -palm
    out = {}

    def chain(names, angles, axis):
        acc = Matrix.Identity(4)
        for name, ang in zip(names, angles):
            piv = acc @ J(name)
            R = Matrix.Translation(piv) @ Matrix.Rotation(math.radians(ang), 4, axis) @ Matrix.Translation(-piv)
            acc = R @ acc
            out[name] = acc.copy()
    for f in FINGERS:
        names = ["%s_0%d_%s" % (f, k, side) for k in (1, 2, 3)]
        d = (joints[names[0]][1] - joints[names[0]][0]).normalized()
        chain(names, fing, d.cross(palm).normalized())
    names = ["thumb_0%d_%s" % (k, side) for k in (1, 2, 3)]
    td = (joints[names[0]][1] - joints[names[0]][0]).normalized()
    # Daumen erst an die Hand heranziehen (Richtung Finger; die Quelle spreizt ihn weit ab), dann zur Handfläche beugen
    add = math.radians(ADDUCT[mode])
    piv = J(names[0])
    pre = Matrix.Translation(piv) @ Matrix.Rotation(add, 4, td.cross(fdir).normalized()) @ Matrix.Translation(-piv)
    td2 = (pre.to_3x3() @ td).normalized()
    acc = pre
    for name, ang in zip(names, thumb):
        pv = acc @ J(name)
        R = Matrix.Translation(pv) @ Matrix.Rotation(math.radians(ang), 4, td2.cross(palm).normalized()) @ Matrix.Translation(-pv)
        acc = R @ acc
        out[name] = acc.copy()
    return out, palm, kc


def retarget(verts, weights, joints, female, girth=1.0):
    """LBS mit Abbildungen je Knochen. Liefert die Punkte mit lockeren Händen, die Punkte mit Griff-Fäusten (Blender-Rahmen,
    Spielmaße), die Spiel-Gelenke und je Seite den Griffpunkt in der Faust (Blender-Rahmen)."""
    calm_back(verts, weights, joints)
    J = lambda n: joints[n][0]
    hip_s = (J("thigh_l") + J("thigh_r")) * 0.5
    sh_s = (J("upperarm_l") + J("upperarm_r")) * 0.5
    ank_s = (J("foot_l") + J("foot_r")) * 0.5
    cross = (HIP_Y - 0.06) / (hip_s.z - ank_s.z)
    cv = (SHOULDER_Y - HIP_Y) / (sh_s.z - hip_s.z)
    cw = SHOULDER_X[female] / abs(J("upperarm_l").x)
    # Umfang der Variante (schlank/kräftig): Rumpf und Glieder quer, die Gelenke bleiben
    cross *= girth
    cw *= girth
    log("SCALE cross %.3f torso v %.3f w %.3f girth %.2f" % (cross, cv, cw, girth))
    hip_t = to_blender(Vector((0.0, HIP_Y, 0.0)))
    T = Matrix.Diagonal((cw, cw, cv, 1.0)) @ Matrix.Translation(-hip_s)
    T = Matrix.Translation(hip_t) @ T
    mats = {}
    tj = {}
    hand_m = {}
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        hx = HIP_X[female] * sgn
        hip = to_blender(Vector((hx, HIP_Y, 0.0)))
        knee = to_blender(Vector((hx, HIP_Y - THIGH, 0.0)))
        ank = to_blender(Vector((hx, HIP_Y - THIGH - SHIN, 0.0)))
        sh = to_blender(Vector((SHOULDER_X[female] * sgn, SHOULDER_Y, 0.0)))
        down = to_blender(Vector((math.sin(ARM_TILT) * sgn, -math.cos(ARM_TILT), 0.0)))
        el = sh + down * UPPER_ARM
        wr = el + down * FOREARM
        tj[side] = {"hip": hip, "knee": knee, "ankle": ank, "shoulder": sh, "elbow": el, "wrist": wr}
        mats["thigh_" + side] = limb_matrix(J("thigh_" + side), J("calf_" + side), hip, knee, cross)
        mats["calf_" + side] = limb_matrix(J("calf_" + side), J("foot_" + side), knee, ank, cross)
        mats["foot_" + side] = limb_matrix(J("calf_" + side), J("foot_" + side), knee, ank, cross, cross)
        # Fuß: wie der Unterschenkel gedreht, nicht gestreckt, am Knöchel verankert
        mf = mats["foot_" + side].copy()
        mf.translation = Vector((0, 0, 0))
        mf.translation = ank - mf.to_3x3() @ J("foot_" + side)
        mats["foot_" + side] = mf
        mats["ball_" + side] = mf
        mats["upperarm_" + side] = limb_matrix(J("upperarm_" + side), J("lowerarm_" + side), sh, el, cross)
        mats["lowerarm_" + side] = limb_matrix(J("lowerarm_" + side), J("hand_" + side), el, wr, cross)
        mh = mats["lowerarm_" + side].copy()
        m3 = mh.to_3x3()
        # Hand: Drehung des Unterarms, nur quer skaliert, am Handgelenk verankert
        d_s = (J("hand_" + side) - J("lowerarm_" + side)).normalized()
        R = d_s.rotation_difference((wr - el).normalized()).to_matrix()
        mh = (R @ (Matrix.Identity(3) * cross)).to_4x4()
        mh.translation = wr - (R @ (Matrix.Identity(3) * cross)) @ J("hand_" + side)
        for b in HAND_BONES:
            if b.endswith("_" + side):
                mats[b] = mh
        hand_m[side] = mh
    P = np.array([[p.x, p.y, p.z, 1.0] for p in verts])
    results = {}
    grip_at = {}
    for mode in ("relaxed", "grip"):
        mm = dict(mats)
        for side in "lr":
            curls, palm, kc = finger_curls(joints, side, mode)
            for b, C in curls.items():
                mm[b] = hand_m[side] @ C
            if mode == "grip":
                # Griffpunkt: Mitte zwischen Handfläche (zwischen Handwurzel und Knöcheln, etwas zur Handflächenseite) und den
                # gebeugten Mittelgliedern – dort läuft der Griff durch die Faust
                pp = J("hand_" + side).lerp(kc, 0.72) + palm * 0.012
                c2 = curls["middle_02_" + side] @ J("middle_02_" + side)
                c3 = curls["middle_03_" + side] @ J("middle_03_" + side)
                grip_at[side] = hand_m[side] @ pp.lerp((c2 + c3) * 0.5, 0.5)
        out = np.zeros((len(verts), 3))
        cache = {}
        for i, w in enumerate(weights):
            acc = np.zeros(3)
            for b, x in w.items():
                M = mm.get(b, T)
                key = id(M)
                if key not in cache:
                    cache[key] = np.array(M)
                acc += x * (cache[key] @ P[i])[:3]
            out[i] = acc
        results[mode] = [Vector(o) for o in out]
    return results["relaxed"], results["grip"], tj, grip_at


# ---------------------------------------------------------------------------------------------------------------
#  Einpassen: Rumpf auf die Spiel-Querschnitte, Hals auf den Kopf
# ---------------------------------------------------------------------------------------------------------------
def head_neck(female):
    path = os.path.join(HEADS, "head_female.glb" if female else "head_male.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    o = bpy.data.objects["head"]
    pts = []
    for v in o.data.vertices:
        g = Vector((v.co.x, v.co.z + HEAD_Y, -v.co.y))   # glTF-Import: Blender (x, -z, y) <- Godot (x, y, z)
        if abs(g.y - 1.528) < 0.006:
            pts.append(g)
    hw = max(abs(p.x) for p in pts)
    zf, zb = min(p.z for p in pts), max(p.z for p in pts)
    log("HEAD NECK y=1.528 halfw %.4f z %.4f..%.4f" % (hw, zf, zb))
    return hw, (zf + zb) * 0.5, (zb - zf) * 0.5


def head_ring(female):
    """Schnittring des echten Kopfhalses: der Boden des Halsstummels (build_heads: Schnittring, um seine Mitte auf
    STUB_BOTTOM[female][1] eingezogen, flach auf STUB_BOTTOM[female][0]) – zurückgerechnet auf 100 %. Mitte (x, z) und Radius als Funktion des
    Winkels (36 Stützstellen, periodisch interpoliert)."""
    path = os.path.join(RING_HEADS, "head_female.glb" if female else "head_male.glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    o = bpy.data.objects["head"]
    pts = [Vector((v.co.x, v.co.z + HEAD_Y, -v.co.y)) for v in o.data.vertices]
    y0, shrink = STUB_BOTTOM[female]
    ring = [p for p in pts if abs(p.y - y0) < 0.0015]
    cx = sum(p.x for p in ring) / len(ring)
    cz = sum(p.z for p in ring) / len(ring)
    polar = sorted((math.atan2(p.z - cz, p.x - cx), math.hypot(p.x - cx, p.z - cz) / shrink) for p in ring)
    prof = [ring_radius_raw(polar, -math.pi + i * math.tau / 36.0) for i in range(36)]
    log("HEAD RING y=%.3f n %d centre %.4f/%.4f r %.4f..%.4f" % (y0, len(ring), cx, cz, min(prof), max(prof)))
    return cx, cz, prof


def ring_radius_raw(polar, a):
    """Radius bei Winkel a aus nach Winkel sortierten (Winkel, Radius)-Paaren, periodisch linear interpoliert."""
    n = len(polar)
    for i in range(n):
        a0, r0 = polar[i - 1]
        a1, r1 = polar[i]
        if i == 0:
            a0 -= math.tau
        if a0 <= a <= a1:
            return r0 + (r1 - r0) * ((a - a0) / max(a1 - a0, 1e-9))
    a0, r0 = polar[-1]
    a1, r1 = polar[0][0] + math.tau, polar[0][1]
    return r0 + (r1 - r0) * ((a - a0) / max(a1 - a0, 1e-9))


def ring_radius(prof, a):
    t = (a + math.pi) / math.tau * 36.0
    i = int(math.floor(t)) % 36
    f = t - math.floor(t)
    return prof[i] * (1.0 - f) + prof[(i + 1) % 36] * f


## BRUSTKORB DER MÄNNER (Nutzer 2026-11-13: „checke warum manche männliche figuren ihren brustkorb so überstreckt haben“ – dann
## „Ja, korrigieren“). Gemessen: der Männerrumpf der Quelle stand rund 3 cm VOR den Rumpfringen des Spiels (Mitte bei 1,30 m
## -0,036 statt -0,01), also vor den Armen (Schultergelenk z = 0) und vor dem Kopf (Halsachse +0,018): Brust 5 cm vor der
## Nasenspitze, Hinterkopf 5 cm hinter dem Rücken, unter dem Kinn eine Stufe (vorn bei 1,45 m -0,103, bei 1,50 m -0,039). fit_torso
## skalierte nur um die GEMESSENE Mitte und rückte den Rumpf nie auf die Ringmitte. Kräftig, muskulös und älter trugen dazu ihre
## Mehrtiefe ganz vorn (bis 8,5 cm vor der Nase). Drei Schritte, NUR für den Mann, alle mit dem Rumpfanteil der Punkte gewichtet
## (Arme, Schultergelenke, Beine bleiben an ihren Gelenken) und VOR dem Zerlegen (die Nähte der Teile sind dieselben Punkte):
##   a) SCHEREN: der Rumpf rückt nach hinten, weich aus der Hüfte heraus (MALE_SHIFT_Y: darunter nichts – Gesäß und Oberschenkel-
##      Naht bleiben –, darüber die vollen MALE_SHIFT) und läuft am Hals mit der Hals-Einpassung (wn) auf den Kopfstummel aus.
##   b) VERJÜNGEN: die Vorderseite zieht sich ab MALE_TAPER_Y[0] zur Ringmitte hin ein (oben um MALE_TAPER) – der Übergang
##      Brust -> Hals beginnt bei ~1,27 m statt bei 1,43 m.
##   c) DECKELN: die Varianten dürfen vorn höchstens MALE_CAP_CHEST (Brust) … MALE_CAP_BELLY (Bauch, unter MALE_CAP_Y[0]) vor der
##      neuen Vorderkante der Variante 0 stehen; was darüber hinausgeht, wird zur Ringmitte gestaucht (höchstens auf MALE_CAP_MIN).
##      Nach hinten und in der Breite bleibt jede Variante, wie sie ist (kräftig bleibt dick, älter behält den runden Rücken).
MALE_SHIFT = 0.030            # m nach hinten (+z) auf Brusthöhe; je Variante überschreibbar mit "_shift" (schlank 0,026: seine
                              # Mantelringe schrumpfen mit dem Rumpf auf 0,91 – bei 0,030 stach das Schulterblatt hinten durch)
MALE_SHIFT_Y = (0.98, 1.23)   # Höhe: ab hier beginnt die Scherung, ab hier voll
MALE_TAPER = 0.20             # Anteil, um den die Vorderseite oben eingezogen wird
MALE_TAPER_Y = (1.27, 1.46)
MALE_CAP_CHEST = 0.010        # m, so weit darf eine Variante an der Brust vor Variante 0 stehen
MALE_CAP_BELLY = 0.035        # … und am Bauch
MALE_CAP_Y = (1.00, 1.16)     # Höhe: darunter Bauch-Maß, darüber Brust-Maß
MALE_CAP_MIN = 0.75           # nie stärker stauchen als auf diesen Anteil
FRONT_Y0, FRONT_STEP, FRONT_N = 0.98, 0.01, 56   # Höhenraster des Vorderkanten-Profils (0,98 … 1,53 m)


def front_profile(rows):
    """Vorderkante (kleinstes z) des Rumpfs je Höhe aus rows [x, y, z, Rumpfanteil, …], nur die Körpermitte (|x| < 0,15),
    Lücken aus den Nachbarn, einmal geglättet."""
    prof = [None] * FRONT_N
    for r in rows:
        if r[3] <= 0.5 or abs(r[0]) >= 0.15:
            continue
        k0 = (r[1] - FRONT_Y0) / FRONT_STEP
        for k in (int(math.floor(k0)), int(math.floor(k0)) + 1):
            if 0 <= k < FRONT_N and abs(r[1] - (FRONT_Y0 + k * FRONT_STEP)) < 0.012:
                if prof[k] is None or r[2] < prof[k]:
                    prof[k] = r[2]
    last = next((p for p in prof if p is not None), 0.0)
    for k in range(FRONT_N):
        if prof[k] is None:
            prof[k] = last
        last = prof[k]
    return smooth(prof)


def smooth(a):
    return [(a[max(k - 1, 0)] + 2.0 * a[k] + a[min(k + 1, len(a) - 1)]) * 0.25 for k in range(len(a))]


def at_height(a, y):
    """Wert einer Reihe im Höhenraster FRONT_* bei y (linear)."""
    t = max(0.0, min(FRONT_N - 1.0, (y - FRONT_Y0) / FRONT_STEP))
    k = min(int(t), FRONT_N - 2)
    return a[k] + (a[k + 1] - a[k]) * (t - k)


def fit_torso(verts, weights, female, neck, base_fac=None, base_front=None, shift=MALE_SHIFT):
    """xz-Skalierung je Höhe (nur Rumpfgewicht) auf TORSO; oben auf den Halsstummel des Kopfes. base_fac: Faktoren der
    Variante 0 übernehmen (nur die Mitte cz misst jede Variante selbst). Mann: dazu Scheren/Verjüngen/Deckeln (siehe
    BRUSTKORB DER MÄNNER), base_front = Vorderkanten-Profil der Variante 0. Liefert (Punkte, Faktoren, Vorderkanten-Profil)."""
    rings = TORSO[female]
    tw = [sum(x for b, x in w.items() if group(b) == "torso") for w in weights]
    g = [to_game(p) for p in verts]
    fac = []
    for r in rings[:-1]:
        y = r[0]
        sl = [q for q, t in zip(g, tw) if t > 0.5 and abs(q.y - y) < 0.012 and abs(q.x) < r[1] * 1.4]
        if len(sl) < 6 or y < 1.0:   # unter 1,0 gehören die Hüften den Oberschenkeln – dort nichts einpassen
            fac.append((y, 1.0, 1.0, 0.0, 0.0))
            continue
        hw = max(abs(q.x) for q in sl)
        z0, z1 = min(q.z for q in sl), max(q.z for q in sl)
        hd = (z1 - z0) * 0.5
        cz = (z0 + z1) * 0.5
        fx = max(0.88, min(1.12, r[1] / hw))
        fz = max(0.88, min(1.12, r[2] / hd))
        if base_fac is not None:
            for b in base_fac:
                if abs(b[0] - y) < 1e-6:
                    fx, fz = b[1], b[2]
        fac.append((y, fx, fz, cz, r[3]))
        log("  RING y=%.2f real halfw %.3f halfd %.3f cz %.3f -> fx %.2f fz %.2f" % (y, hw, hd, cz, fx, fz))
    nhw, ncz, nhd = neck

    def interp(y):
        if y <= fac[0][0]:
            return fac[0][1:]
        for a, b in zip(fac, fac[1:]):
            if y <= b[0]:
                t = (y - a[0]) / (b[0] - a[0])
                return tuple(a[k] + (b[k] - a[k]) * t for k in range(1, 5))
        return fac[-1][1:]

    # Hals: Ring bei 1,50..1,53 des Körpers messen
    nsl = [q for q, t in zip(g, tw) if abs(q.y - 1.525) < 0.008 and abs(q.x) < 0.09]
    bhw = max(abs(q.x) for q in nsl)
    bz0, bz1 = min(q.z for q in nsl), max(q.z for q in nsl)
    bcz, bhd = (bz0 + bz1) * 0.5, (bz1 - bz0) * 0.5
    log("BODY NECK halfw %.4f halfd %.4f cz %.4f" % (bhw, bhd, bcz))
    out = []
    rows = []   # Mann: [x, y, z, Rumpfanteil, wn, Hals-Ziel zc, Ringmitte off] – der Hals wird erst nach dem Deckeln eingemischt
    for q, t, p in zip(g, tw, verts):
        y = q.y
        fx, fz, cz, off = interp(min(y, rings[-2][0]))
        wfit = t * (1.0 - sstep(1.36, 1.44, y)) * sstep(0.95, 1.05, y)
        x = q.x * (1.0 + (fx - 1.0) * wfit)
        z = cz + (q.z - cz) * (1.0 + (fz - 1.0) * wfit)
        # Hals auf den Kopf: Mitte und Maße des Halsstummels (knapp innen, der Stummel des Kopfes deckt die Naht)
        wn = sstep(1.43, 1.515, y) * t
        if female:
            if wn > 0.0:
                x = x * (1.0 - wn) + (x / bhw * nhw * 0.985) * wn
                zc = (z - bcz) / bhd * nhd * 0.985 + ncz
                z = z * (1.0 - wn) + zc * wn
            out.append(to_blender(Vector((x, y, z))))
            continue
        zc = z
        if wn > 0.0:
            x = x * (1.0 - wn) + (x / bhw * nhw * 0.985) * wn
            zc = (z - bcz) / bhd * nhd * 0.985 + ncz   # Hals-Ziel aus der UNGESCHERTEN Lage: der Hals landet wie bisher am Kopf
        # a) Scheren: Rumpf unter Kopf und Arme rücken
        z += shift * sstep(MALE_SHIFT_Y[0], MALE_SHIFT_Y[1], y) * t
        # b) Verjüngen: Vorderseite (vor der Ringmitte) zum Hals hin einziehen
        if z < off:
            z = off + (z - off) * (1.0 - MALE_TAPER * sstep(MALE_TAPER_Y[0], MALE_TAPER_Y[1], y) * t)
        rows.append([x, y, z, t, wn, zc, off])
    if female:
        return out, fac, None
    front = front_profile(rows)
    if base_front is not None:
        # c) Deckeln: Vorderkante der Variante höchstens CAP vor der Vorderkante der Variante 0
        squeeze = []
        for k in range(FRONT_N):
            y = FRONT_Y0 + k * FRONT_STEP
            off = interp(min(y, rings[-2][0]))[3]
            cap = MALE_CAP_BELLY + (MALE_CAP_CHEST - MALE_CAP_BELLY) * sstep(MALE_CAP_Y[0], MALE_CAP_Y[1], y)
            allowed = base_front[k] - cap
            f = 1.0
            if front[k] < allowed and front[k] < off - 0.02:
                f = max(MALE_CAP_MIN, (off - allowed) / (off - front[k]))
            squeeze.append(f)
        squeeze = smooth(smooth(squeeze))
        kmin = min(range(FRONT_N), key=lambda k: squeeze[k])
        log("  CAP staucht bis %.2f (bei y=%.2f), Mittel 1,20-1,40 m %.2f" % (
            squeeze[kmin], FRONT_Y0 + kmin * FRONT_STEP, sum(squeeze[22:43]) / 21.0))
        for r in rows:
            if r[2] < r[6]:
                f = at_height(squeeze, r[1])
                r[2] = r[6] + (r[2] - r[6]) * (1.0 + (f - 1.0) * r[3] * sstep(0.98, 1.04, r[1]))
        capped = front_profile(rows)
    else:
        capped = front
    log("  FRONT " + " ".join("%.2f:%+.3f" % (FRONT_Y0 + k * FRONT_STEP, capped[k]) for k in range(2, FRONT_N, 5)))
    for x, y, z, t, wn, zc, off in rows:
        if wn > 0.0:
            z = z * (1.0 - wn) + zc * wn
        out.append(to_blender(Vector((x, y, z))))
    return out, fac, front


# ---------------------------------------------------------------------------------------------------------------
#  Zerlegen
# ---------------------------------------------------------------------------------------------------------------
def shares(w):
    s = {}
    for b, x in w.items():
        gname = group(b)
        s[gname] = s.get(gname, 0.0) + x
    return s


def build_piece(name, verts, faces, weights, piece, tj, female, bare_hand=False):
    sh = [shares(w) for w in weights]
    hand = [sum(x for b, x in w.items() if b in HAND_BONES) for w in weights]
    g = [to_game(p) for p in verts]
    chosen = []
    overlap_v = set()
    core_v = set()
    for f in faces:
        fs = {}
        for i in f:
            for k, x in sh[i].items():
                fs[k] = fs.get(k, 0.0) + x
        owner = max(fs.items(), key=lambda kv: kv[1])[0]
        ys = [g[i].y for i in f]
        if piece == "torso" and min(ys) > NECK_CUT:
            continue
        if piece.startswith("shin") and max(ys) < ANKLE_CUT:
            continue
        if bare_hand and max(hand[i] for i in f) > 0.5:
            continue
        # Gewichte allein reichen nicht: Die Oberarm-Gewichte ziehen sich über Rücken und Brust, die der Oberschenkel über
        # das Gesäß – solche Lappen schwenkten beim Zielen/Sitzen als Platten vom Rumpf weg. Ober Arm und Oberschenkel bekommen
        # darum nur, was seitlich der Schulter bzw. unter dem Gesäßansatz liegt; der Rest gehört dem Rumpf.
        cen = sum((g[i] for i in f), Vector()) / len(f)
        geo_core, geo_overlap = True, True
        if owner.startswith("uarm") or piece.startswith("uarm"):
            lat = abs(cen.x) - SHOULDER_X[female]
            # an der Schulter streng (Schulterblatt/Brust bleiben am Rumpf), darunter hängt der Arm selbst – dort zählen die
            # Gewichte, nur klar Innenliegendes (Flanke) bleibt am Rumpf
            high = cen.y > SHOULDER_Y - 0.1
            geo_core = lat > -0.01 if high else lat > -0.035
            geo_overlap = lat > -0.028 if high else lat > -0.05
        if owner.startswith("thigh") or piece.startswith("thigh"):
            geo_core, geo_overlap = cen.y < HIP_Y - 0.045, cen.y < HIP_Y - 0.005
        if owner != "torso" and owner == piece and not geo_core and PARENT.get(piece) == "torso":
            owner = "torso"
        if owner != piece and piece == "torso" and PARENT.get(owner) == "torso" and not geo_core:
            owner = "torso"
        if owner == piece:
            chosen.append(f)
            core_v.update(f)
        elif piece != "torso" and geo_overlap and PARENT.get(piece) == owner and min(sh[i].get(piece, 0.0) for i in f) >= OVERLAP_SHARE:
            chosen.append(f)
            overlap_v.update(f)
    bm = bmesh.new()
    vmap = {}
    for f in chosen:
        for i in f:
            if i not in vmap:
                vmap[i] = bm.verts.new(verts[i])
    for f in chosen:
        try:
            bm.faces.new([vmap[i] for i in f])
        except ValueError:
            pass
    bm.verts.index_update()
    bm.normal_update()
    # Überlappung nach innen: alles, was nicht klar diesem Teil gehört, rückt unter die Haut des Eltern-Teils (gleiche Geometrie,
    # weil vor dem Zerlegen dezimiert wurde) – in Ruhe unsichtbar, beim Beugen füllt es den Spalt
    if piece != "torso":
        for i, bv in vmap.items():
            k = 0.0
            if i in overlap_v:
                k = 0.5 if i in core_v else 1.0   # Saumlinie halb, reine Überlappung ganz unter die Haut
            bv.co -= bv.normal * INSET * k
    # Schnitt am Hals / Knöchel glatt: Punkte über NECK_CUT bzw. unter ANKLE_CUT auf die Schnitthöhe
    for i, bv in vmap.items():
        q = to_game(bv.co)
        if piece == "torso" and q.y > NECK_CUT:
            q.y = NECK_CUT
            bv.co = to_blender(q)
        if piece.startswith("shin") and q.y < ANKLE_CUT:
            q.y = ANKLE_CUT
            bv.co = to_blender(q)
    # Halsrand glatt und eingezogen (Nutzer 2026-10-26: „Ja, den Halsrand der Frauenkörper glätten und neu bauen.“): Die Dezimierung
    # ließ den Hals oben als Zackenrand enden, fast so breit wie der Kopfhals – im Spiel eine Wellenlinie am Halsansatz. Der Hals
    # über 1,478 m wird radial auf den Halsring des Kopfes gelegt (NECK_RING: Schnittring des echten Kopfes, Radius je Richtung um
    # seine Mitte), als Zylinder zu 100 % bis zum Rand 1,536 m. Der Halsstummel des Kopfes ist derselbe Ring (104 % oben, 90 % am
    # Boden, build_heads) – beide Flächen sind maßstäbliche Kopien EINES Rings und kreuzen sich als glatter Ring (~1,52 m), der
    # Rand steckt im Kopfhals.
    # Schulter/Trapez (weiter außen) bleiben unberührt.
    if piece == "torso" and NECK_RING is not None:
        rcx, rcz, prof = NECK_RING
        n_moved = 0
        for i, bv in vmap.items():
            q = to_game(bv.co)
            if q.y < 1.478:
                continue
            dx, dz = q.x - rcx, q.z - rcz
            r = math.hypot(dx, dz)
            if r < 1e-6:
                continue
            rr = ring_radius(prof, math.atan2(dz, dx))
            rn = r / rr
            # radiale Grenze: auf dem Rand selbst (Schnitthöhe; kräftige/alte Varianten bis ~1,35 × Ring) jeder Punkt, darunter
            # nur der Hals – das Trapez liegt bei 1,51–1,53 m schon bei ~1,5 × Ring und bleibt
            lim = 1.7 if q.y >= NECK_CUT - 0.0005 else 1.2 + 0.15 * sstep(1.515, 1.53, q.y)
            # schon ab 1,478 m: der Nacken des Körpers ist flacher als der Kopfring – sonst stach der Stummelboden (1,504 m) hinten
            # heraus und zog seitlich eine Zackenlinie über den Halsansatz
            w = sstep(1.478, 1.50, q.y) * (1.0 - sstep(lim, lim + 0.25, rn))
            if w <= 0.0:
                continue
            k = 1.0
            tx, tz = rcx + dx / r * rr * k, rcz + dz / r * rr * k
            q.x = q.x + (tx - q.x) * w
            q.z = q.z + (tz - q.z) * w
            bv.co = to_blender(q)
            n_moved += 1
        log("  NECK RIM %s smoothed %d verts (ring centre %.4f/%.4f)" % (name, n_moved, rcx, rcz))
    # Punktfarbe (Zonen) aus der Ruhelage
    side = piece[-1] if piece[-2:] in ("_l", "_r") else None
    zones = {}
    for i, bv in vmap.items():
        q = to_game(verts[i])
        s = sh[i]
        arm = s.get("uarm_l", 0) + s.get("uarm_r", 0) + s.get("farm_l", 0) + s.get("farm_r", 0)
        leg = s.get("thigh_l", 0) + s.get("thigh_r", 0) + s.get("shin_l", 0) + s.get("shin_r", 0)
        t = 0.0
        sd = "l" if q.x < 0.0 else "r"
        if arm >= leg and arm > 0.02:
            a, b = to_game(tj[sd]["shoulder"]), to_game(tj[sd]["wrist"])
            t = (q - a).dot((b - a).normalized()) / (b - a).length
            t = max(t, 0.0)
        elif leg > 0.02:
            a, b = to_game(tj[sd]["hip"]), to_game(tj[sd]["ankle"])
            t = max((q - a).dot((b - a).normalized()) / (b - a).length, 0.0)
        zones[bv] = (max(0.0, min(1.0, q.y / 2.0)), min(arm, 1.0), min(leg, 1.0), max(0.0, min(1.0, t / 1.5)))
    # Ränder schließen: jedes Loch einzeln umlaufen (über die Flächenfolge um den Eckpunkt). Ein einfaches Einsammeln
    # zusammenhängender Randkanten verband bei der Frau Armlöcher, Hals und Beine an Berührpunkten zu EINEM Rand – dessen
    # Füllung legte Platten quer über den Rücken.
    loops = []
    seen_l = set()
    for e0 in [e for e in bm.edges if e.is_boundary]:
        l0 = e0.link_loops[0]
        if l0 in seen_l:
            continue
        chain = []
        l = l0
        for _guard in range(4000):
            seen_l.add(l)
            chain.append(l.edge)
            cur = l.link_loop_next
            steps = 0
            while not cur.edge.is_boundary and steps < 64:
                cur = cur.link_loop_radial_next.link_loop_next
                steps += 1
            l = cur
            if l is l0 or l in seen_l:
                break
        loops.append(chain)
    for lp in loops:
        vs = list({v for e in lp for v in e.verts})
        ext = max(max(v.co[k] for v in vs) - min(v.co[k] for v in vs) for k in range(3))
        log("  LOOP %s verts %d extent %.3f" % (name, len(vs), ext))
        res = bmesh.ops.holes_fill(bm, edges=lp, sides=0)
        for f in res.get("faces", []):
            # Deckel so drehen, dass er zum Nachbarn passt (Kante in Gegenrichtung). recalc_face_normals drehte bei den offenen,
            # nicht mannigfaltigen Teilen ganze Inseln um (dunkle Platten auf dem Rücken, in Godot wären es Löcher).
            for l in f.loops:
                other = [ol for ol in l.edge.link_loops if ol.face is not f]
                if other:
                    if other[0].vert is l.vert:
                        f.normal_flip()
                    break
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.verts.index_update()
    zl = [zones.get(v, (0.5, 0.0, 0.0, 0.0)) for v in bm.verts]
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i, z in enumerate(zl):
        col.data[i].color = z
    return ob


def decimate(ob, ratio):
    if ratio >= 1.0:
        return
    mod = ob.modifiers.new("dec", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = ratio
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="dec")


def localize(ob, piece, tj):
    """Teil in die Koordinaten seines Drehpunkts (Spiel), zurück in den Blender-Rahmen für den Export."""
    if piece == "torso":
        return
    side = piece[-1]
    sgn = -1.0 if side == "l" else 1.0
    j = tj[side]
    origin = {"thigh": j["hip"], "shin": j["knee"], "uarm": j["shoulder"], "farm": j["elbow"]}[piece.split("_")[0]]
    og = to_game(origin)
    rot = Matrix.Identity(3)
    if piece.startswith(("uarm", "farm")):
        rot = Matrix.Rotation(-ARM_TILT * sgn, 3, 'Z')   # inverse von shoulder.rotation.z = side * 0.05 (Spielachsen)
    for v in ob.data.vertices:
        q = rot @ (to_game(v.co) - og)
        v.co = to_blender(q)


def export(objs, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
        ca = o.data.color_attributes
        ca.active_color_index = 0
        ca.render_color_index = 0
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_materials='NONE',
                              export_yup=True, export_apply=True, export_normals=True, export_texcoords=False,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_animations=False,
                              export_skins=False, export_morph=False)
    log("EXPORTED", path, os.path.getsize(path))


def decimate_whole(verts, faces, weights, ratio, deltas=None):
    """Den ganzen Körper EINMAL dezimieren (Kopf und Füße vorher weg), dann erst zerlegen: so sind die Überlappungen der Teile
    dieselbe Fläche (je Teil dezimiert stachen die Kanten der Kind-Teile durch). Gewichte reisen als Punktgruppen mit."""
    keep = [f for f in faces if min(to_game(verts[i]).y for i in f) < NECK_CUT + 0.02
            and max(to_game(verts[i]).y for i in f) > ANKLE_CUT - 0.02]
    used = sorted({i for f in keep for i in f})
    remap = {o: n for n, o in enumerate(used)}
    me = bpy.data.meshes.new("full")
    me.from_pydata([verts[i] for i in used], [], [[remap[i] for i in f] for f in keep])
    ob = bpy.data.objects.new("full", me)
    bpy.context.scene.collection.objects.link(ob)
    groups = {}
    for n, o in enumerate(used):
        for b, x in weights[o].items():
            if b not in groups:
                groups[b] = ob.vertex_groups.new(name=b)
            groups[b].add([n], x, 'REPLACE')
    # Versatz lockere Hand -> Faust reist als drei Punktgruppen mit (0,5 = kein Versatz, ±0,25 m), die Dezimierung mittelt sie
    if deltas is not None:
        dg = [ob.vertex_groups.new(name="_d%s" % c) for c in "xyz"]
        for n, o in enumerate(used):
            for k in range(3):
                dg[k].add([n], max(0.0, min(1.0, 0.5 + deltas[o][k] * 2.0)), 'REPLACE')
    before = len(me.polygons)
    mod = ob.modifiers.new("dec", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = ratio
    mod.use_symmetry = True
    mod.symmetry_axis = 'X'
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="dec")
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    nv = [v.co.copy() for v in me.vertices]
    nw = []
    nd = []
    for v in me.vertices:
        w = {names[g.group]: g.weight for g in v.groups if g.weight > 0.0 and not names[g.group].startswith("_d")}
        tot = sum(w.values())
        nw.append({k: x / tot for k, x in w.items()} if tot > 0 else {"pelvis": 1.0})
        d = Vector()
        for g in v.groups:
            nm = names[g.group]
            if nm.startswith("_d"):
                d["xyz".index(nm[2])] = (g.weight - 0.5) / 2.0
        nd.append(d)
    nf = [list(p.vertices) for p in me.polygons]
    log("DECIMATE whole", before, "->", len(nf))
    bpy.data.objects.remove(ob)
    return nv, nf, nw, nd


def build(female):
    global NECK_RING
    neck = head_neck(female)
    NECK_RING = head_ring(female)   # seit der Naht-Prüfung auch Männer (Kragenstufe bei kräftigen Varianten)
    specs = FEMALE_VARIANTS if female else MALE_VARIANTS
    data = []
    base_fac = None
    base_front = None   # Mann: Vorderkanten-Profil der Variante 0, Maß für das Deckeln der Varianten (fit_torso)
    for vi, spec in enumerate(specs):
        verts, faces, weights, joints = dancer_source() if spec == "dancer" else mpfb_source(spec)
        girth = spec.get("_girth", 1.0) if isinstance(spec, dict) else 1.0
        new, gripped, tj, grip_at = retarget(verts, weights, joints, female, girth)
        deltas = [g - n for g, n in zip(gripped, new)]
        shift = spec.get("_shift", MALE_SHIFT) if isinstance(spec, dict) else MALE_SHIFT
        new, fac, front = fit_torso(new, weights, female, neck, base_fac, base_front, shift)
        if vi == 0:
            base_fac = fac
            base_front = front
        data.append((new, faces, weights, tj, deltas, grip_at))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = []
    for vi, (new, faces, weights, tj, deltas, grip_at) in enumerate(data):
        new, faces, weights, nd = decimate_whole(new, faces, weights, DECIMATE, deltas)
        gripped = [p + d for p, d in zip(new, nd)]
        prefix = "" if vi == 0 else "v%d_" % vi
        pieces = ["torso", "thigh_l", "thigh_r", "shin_l", "shin_r", "uarm_l", "uarm_r", "farm_l", "farm_r"]
        made = []
        for piece in pieces:
            made.append((build_piece(prefix + piece, new, faces, weights, piece, tj, female), piece))
        for side in "lr":
            made.append((build_piece(prefix + "farm_grip_" + side, gripped, faces, weights, "farm_" + side, tj, female),
                         "farm_" + side))
            # Griffpunkt im Raum des Ellbogens (wie localize)
            sgn = -1.0 if side == "l" else 1.0
            q = Matrix.Rotation(-ARM_TILT * sgn, 3, 'Z') @ (to_game(grip_at[side]) - to_game(tj[side]["elbow"]))
            log("GRIP %s v%d %s elbow-local (%.4f, %.4f, %.4f)" % ("f" if female else "m", vi, side, q.x, q.y, q.z))
        if not female:
            for side in "lr":
                made.append((build_piece(prefix + "farm_bare_" + side, new, faces, weights, "farm_" + side, tj, female, True),
                             "farm_" + side))
        total = 0
        for ob, piece in made:
            localize(ob, piece, tj)
            total += len(ob.data.polygons) if "farm_bare" not in ob.name and "farm_grip" not in ob.name else 0
        log("VARIANT %d tris %d" % (vi, total))
        objs += [o for o, _p in made]
    export(objs, os.path.join(OUT, "body_female.glb" if female else "body_male.glb"))


if ONLY != "female":
    build(False)
if ONLY != "male":
    build(True)
log("DONE")
