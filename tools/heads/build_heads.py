# build_heads.py – ECHTE KÖPFE der Spielfiguren (Blender 5.2, headless).
#
# Nutzer 2026-10-26: „okay nimm den kopf für männer aus dem intro, und den kopf für frauen von der tänzerin“ (vorher mehrfach:
# die Gesichter sehen aus „wie bei Lego“). Ausgabe zwei glb-Dateien, jede mit denselben Netznamen:
#   assets/models/heads/head_male.glb    head, hair_short, hair_slick, hair_mane, glasses
#   assets/models/heads/head_female.glb  head, hair_bob, hair_cap, glasses
#
# QUELLEN (nur gelesen):
#   Mann:  swars-intro-godot/chars/buerger/buerger.glb – Blender Studio „Human Base Meshes“ (CC0). Genommen wird NUR die Form
#          (X_body_LOD1 über dem Kragen, Augäpfel, Brauen-/Wimpernkarten als Maske). Keine Textur des Bürgers (die gebackenen
#          Texturen enthalten Scan-Detail unter CC BY 3.0 – darum bleiben sie hier ganz draußen).
#   Frau:  assets/holo_dancer/holo_dancer.glb, Netz look_0 (MPFB-Frau, CC0), Haut ohne Haarfläche, Augenkugeln.
#
# KOPF-NETZ "head": Kopf + Halsstummel + Augäpfel in EINER Fläche, Punktfarbe RGBA (linear):
#   R = Umgebungsverdeckung (Cycles gebacken), G = Brauen und Wimpernkranz (0..1), B = Lippen (0..1),
#   A = Auge: 0 Haut, 0,5 Lederhaut … 0,8 Iris … 1 Pupille.
# Was daraus wird, rechnet shaders/head_skin.gdshader (Hautfarbe je Figur als Instanz-Uniform).
# HAARSCHALEN: radial um die Schädelmitte aus Strahlen gegen den Kopf gebaut (eng am Schädel, Ansatz läuft auf der Haut aus,
#   Bob/Mähne fallen unter Ohrhöhe senkrecht). Brillen ("glasses"): Leuchtband vor den Augen, über den Nasenrücken gespannt.
#
# KOORDINATEN: Spielmaße einer 1,8-m-Figur, Ursprung = Kopfmitte (humanoid_builder.HEAD_Y), in Blender Blick +Y, oben +Z;
# der Export (+Y oben) macht daraus Godot: Blick -Z. Augenhöhe Mann +0,012, Frau +0,011 über der Kopfmitte; Halsmitte auf der
# Mittelachse (Rumpf); der Hals reicht bis NECK_BOTTOM in den Rumpf.
#
# Aufruf:
#   blender --background --factory-startup --python tools/heads/build_heads.py -- <buerger.glb> <holo_dancer.glb> <out> [preview]
import bpy, bmesh, sys, os, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

argv = sys.argv[sys.argv.index("--") + 1:]
BUERGER, DANCER, OUT = argv[0], argv[1], argv[2]
os.makedirs(OUT, exist_ok=True)

EYE_M = 0.012              # Augenhöhe über der Kopfmitte (Mann)
EYE_F = 0.01125            # Frau (alter Kopf: 0,012 × 0,9375)
NECK_BOTTOM_M = -0.172
NECK_BOTTOM_F = -0.166
NECK_FORWARD_M = 0.015     # Kopf so weit vor die Rumpfmitte (Mann)
FEMALE_SIZE = 0.93         # Kinn bis Scheitel: Frau / Mann
TARGET_TRIS = 4800         # Kopf ohne Augen, Detailstufe 0 (Godot baut die übrigen Stufen)


def log(*a):
    print("[heads]", *a)
    sys.stdout.flush()


def sstep(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def hash1(n):
    return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1.0


def curve(points, x):
    """Stückweise linear über (x, y)-Punkte (aufsteigend), außerhalb geklemmt."""
    if x <= points[0][0]:
        return points[0][1]
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        if x <= x1:
            t = (x - x0) / max(x1 - x0, 1e-6)
            t = t * t * (3.0 - 2.0 * t)   # weich in die Stützpunkte (kein Knick im Haaransatz)
            return y0 + (y1 - y0) * t
    return points[-1][1]


def import_glb(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)


def world_bm(o):
    """Netz eines Objekts in Weltkoordinaten der Quelle, ohne Modifikatoren (Skelett) und Formschlüssel."""
    for m in o.modifiers:
        m.show_viewport = False
    if o.data.shape_keys:
        for kb in o.data.shape_keys.key_blocks:
            kb.value = 0.0
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_object(o, dg)
    bm.transform(o.matrix_world)
    return bm


def fit_sphere(pts):
    c = sum(pts, Vector()) / len(pts)
    r = sum((p - c).length for p in pts) / len(pts)
    return c, r


def boundary_loops(bm):
    left = {e for e in bm.edges if e.is_boundary}
    loops = []
    while left:
        e0 = left.pop()
        chain = [e0]
        stack = [e0]
        while stack:
            e = stack.pop()
            for v in e.verts:
                for e2 in v.link_edges:
                    if e2 in left:
                        left.discard(e2)
                        chain.append(e2)
                        stack.append(e2)
        loops.append(chain)
    return loops


def loop_verts(lp):
    return list({v for e in lp for v in e.verts})


# ---------------------------------------------------------------------------------------------------------------
#  Kopf aus einem Körpernetz (beide Quellen)
# ---------------------------------------------------------------------------------------------------------------
def bounds(tag, bm):
    vs = [v.co for v in bm.verts]
    log("BOUNDS %s v=%d x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f" % (tag, len(vs), min(p.x for p in vs), max(p.x for p in vs),
        min(p.y for p in vs), max(p.y for p in vs), min(p.z for p in vs), max(p.z for p in vs)))


def clean_head(bm, cut, eyes, neck_bottom, stub=((0.9, 0.0), (0.72, 0.0))):
    """bm schon im Spielrahmen. Unter cut abschneiden, Innenflächen (Mund, Rachen) weg, Löcher außer den Lidöffnungen
    schließen, Hals bis neck_bottom verlängern. Liefert (bm, Mundnaht-Punkte, Lidrand-Punkte je Auge)."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.00002)   # glTF trennt an UV-Nähten
    kill = [f for f in bm.faces if min(v.co.z for v in f.verts) < cut]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.normal_update()
    bounds("cut", bm)
    # Innenflächen: von keiner Richtung aus sichtbar (jeder Strahl trifft innerhalb 0,4 m wieder das Netz)
    bvh = BVHTree.FromBMesh(bm)
    dirs = []
    for k in range(26):
        z = 1.0 - 2.0 * (k + 0.5) / 26.0
        r = math.sqrt(1.0 - z * z)
        a = k * 2.39996
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    hidden = []
    for f in bm.faces:
        c = f.calc_center_median()
        if any((c - e[0]).length < e[1] * 1.6 for e in eyes):
            continue   # Augenhöhle bleibt (hinter dem Augapfel, sonst offene Ränder am Lid)
        n = f.normal
        seen = False
        for d in dirs:
            if d.dot(n) < 0.05:
                continue
            if bvh.ray_cast(c + d * 0.0006, d, 0.4)[0] is None:
                seen = True
                break
        if not seen:
            hidden.append(f)
    bmesh.ops.delete(bm, geom=hidden, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    # kleine lose Reste (Zähne, Zunge, Tränenkarunkel), nur die größte zusammenhängende Haut bleibt
    bm.verts.ensure_lookup_table()
    seen_v = set()
    parts = []
    for v0 in bm.verts:
        if v0 in seen_v:
            continue
        comp = []
        stack = [v0]
        seen_v.add(v0)
        while stack:
            v = stack.pop()
            comp.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in seen_v:
                    seen_v.add(o)
                    stack.append(o)
        parts.append(comp)
    parts.sort(key=len, reverse=True)
    for comp in parts[1:]:
        bmesh.ops.delete(bm, geom=comp, context='VERTS')
    log("INTERIOR removed", len(hidden), "loose parts", len(parts) - 1)
    bounds("interior", bm)

    loops = boundary_loops(bm)
    neck = min(loops, key=lambda c: min(v.co.z for e in c for v in e.verts))
    seam = []
    lids = []
    fill = []
    eye_z = sum(e[0].z for e in eyes) / len(eyes)
    for lp in loops:
        if lp is neck:
            continue
        vs = loop_verts(lp)
        c = sum((v.co for v in vs), Vector()) / len(vs)
        if any(abs(c.x - e[0].x) < 0.02 and abs(c.z - e[0].z) < 0.02 for e in eyes) and c.y > 0.03:
            lids.append([v.co.copy() for v in vs])
            continue   # Lidöffnung: der Augapfel kommt hinein
        if abs(c.x) < 0.012 and -0.11 < c.z - eye_z < -0.05 and c.y > 0.04 and len(vs) > 8:
            seam = [v.co.copy() for v in vs]   # Mundspalt
        fill.append(lp)
    for lp in fill:
        bmesh.ops.holes_fill(bm, edges=lp, sides=0)
    log("LOOPS", len(loops), "lids", len(lids), "seam pts", len(seam), "filled", len(fill))

    # Hals nach unten verlängern (zwei Ringe, eingezogen und leicht nach vorn), damit er im Rumpf steckt.
    # Nahprüfung 26.10.: mit 0,97/0,92 lag der Stummel seitlich/hinten AUSSERHALB des Körperhalses (Kopfhals z bis +0,087,
    # Körperhals bis +0,063) – der Umriss zeichnete eine V-Linie um den Halsansatz. Jetzt stärker eingezogen 0,9/0,72, ohne
    # Vorschub (12 mm nach vorn ließen den Boden vorn in der Kehlgrube herausschauen). Frau: der Körperhals endet bei 1,536 m
    # mit fast derselben Breite wie der Kopfhals (0,045) – sein gezackter Rand schaute als Wellenlinie heraus. Seit dem Neubau
    # der Frauenkörper legt build_bodies deren Hals als Zylinder genau auf DIESEN Schnittring (100 %, 1,49–1,536 m); der Stummel
    # ist derselbe Ring zu 104 % / 90 % – beide kreuzen sich in EINER Höhe (~1,52 m) als glatter Ring statt in Zacken. Liegen die
    # Flächen nur ±3 mm auseinander, wackelt die Schnittlinie mit der Dreiecksteilung (gemessen) – darum klare Abstände.
    # (stub je Geschlecht)
    neck_edges = neck
    for step, (shrink, fwd) in enumerate(stub):
        ret = bmesh.ops.extrude_edge_only(bm, edges=neck_edges)
        newv = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
        nv = len(newv)
        cx = sum(v.co.x for v in newv) / nv
        cy = sum(v.co.y for v in newv) / nv
        for v in newv:
            top = v.co.z
            v.co.z = top + (neck_bottom - top) * 0.5 if step == 0 else neck_bottom
            v.co.x = cx + (v.co.x - cx) * shrink
            v.co.y = cy + (v.co.y - cy) * shrink + fwd
        neck_edges = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMEdge) and all(v in newv for v in g.verts)]
    bmesh.ops.holes_fill(bm, edges=neck_edges, sides=0)   # Boden zu (Schnitt durch den Hals beim Kopftreffer, Schatten)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm, seam, lids


def bm_to_object(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def activate(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def decimate(ob, target):
    """Collapse, symmetrisch. OHNE Gewichtsgruppe: Mit Gewichten (0 = gesperrt) erreichte Blender das Ziel nicht und zog den
    Rest des Kopfes zu Fetzen zusammen (Hinterkopf weg) – gemessen 2026-10-26. Das Gesicht behält ohne Gewichte von selbst
    knapp die Hälfte der Dreiecke (feiner modelliert)."""
    me = ob.data
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    if tris <= target:
        return
    mod = ob.modifiers.new("dec", 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = target / tris
    mod.use_symmetry = True
    mod.symmetry_axis = 'X'
    activate(ob)
    bpy.ops.object.modifier_apply(modifier="dec")
    log("DECIMATE", ob.name, tris, "->", sum(len(p.vertices) - 2 for p in ob.data.polygons))


def make_eye(name, center, radius, gaze):
    """Augapfel mit Polringen um die Blickachse (Pupille, Iris, Lederhaut fein am Pol). Punktfarbe A = Auge."""
    bm = bmesh.new()
    rings = [(0.0, 1.0), (7.0, 1.0), (12.0, 0.9), (18.0, 0.84), (24.0, 0.8), (29.0, 0.66), (34.0, 0.5), (48.0, 0.5),
             (68.0, 0.5), (95.0, 0.5), (130.0, 0.5), (180.0, 0.5)]
    segs = 16
    rot = Vector((0, 0, 1)).rotation_difference(gaze.normalized()).to_matrix()
    grid = []
    for ang, val in rings:
        a = math.radians(ang)
        row = []
        n = 1 if ang in (0.0, 180.0) else segs
        for s in range(n):
            ph = 2.0 * math.pi * s / segs
            p = Vector((math.sin(a) * math.cos(ph), math.sin(a) * math.sin(ph), math.cos(a))) * radius
            # Hornhaut wölbt sich über der Iris leicht vor
            if ang < 30.0:
                p *= 1.0 + 0.06 * (1.0 - ang / 30.0)
            row.append((bm.verts.new(center + rot @ p), val))
        grid.append(row)
    for i in range(len(grid) - 1):
        a_row, b_row = grid[i], grid[i + 1]
        for s in range(segs):
            if len(a_row) == 1:
                bm.faces.new((a_row[0][0], b_row[(s + 1) % segs][0], b_row[s][0]))
            elif len(b_row) == 1:
                bm.faces.new((a_row[s][0], a_row[(s + 1) % segs][0], b_row[0][0]))
            else:
                bm.faces.new((a_row[s][0], a_row[(s + 1) % segs][0], b_row[(s + 1) % segs][0], b_row[s][0]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    vals = {}
    for row in grid:
        for v, val in row:
            vals[v] = val
    bm.verts.index_update()
    eye_vals = [vals[v] for v in bm.verts]
    ob = bm_to_object(bm, name)
    bm.free()
    return ob, eye_vals


def head_masks(ob, eyes, seam, lids, brow_fn, female):
    """Brauen/Wimpern (G) und Lippen (B) je Punkt des fertigen Kopfnetzes."""
    me = ob.data
    # Wimpernkranz: Punkte des Lids, die vorn oben dicht am Augapfel liegen (Lidrand)
    # Mundnaht: Ecken und Mittellinie
    if seam:
        half = max(abs(p.x) for p in seam)
        seam_y = max(p.y for p in seam)
    else:
        half, seam_y = 0.025, 0.09
    sz = sorted(seam, key=lambda p: p.x)

    def seam_z(x):
        best = None
        for p in sz:
            d = abs(p.x - x)
            if best is None or d < best[0]:
                best = (d, p.z)
        return best[1] if best else -0.07

    g = []
    b = []
    for v in me.vertices:
        p = v.co
        brow = brow_fn(p)
        lash = 0.0
        for c, r, gaze in eyes:
            q = p - c
            if q.length < 1e-6:
                continue
            front = q.normalized().dot(gaze.normalized())
            if front < 0.25 or p.z < c.z - 0.0005:
                continue
            gap = q.length - r
            lash = max(lash, sstep(0.0042, 0.0012, gap) * sstep(0.25, 0.5, front) * (0.9 if female else 0.75))
        g.append(max(brow, lash))
        lip = 0.0
        if seam and p.y > seam_y - 0.02:
            u = min(abs(p.x) / max(half, 0.005), 1.0)
            dz = p.z - seam_z(p.x)
            up_h = (0.0072 if not female else 0.0085) * (1.0 - u * u) ** 0.55
            lo_h = (0.0092 if not female else 0.0105) * (1.0 - u * u) ** 0.7
            if dz >= 0.0:
                lip = sstep(up_h + 0.0012, up_h - 0.0012, dz)
            else:
                lip = sstep(lo_h + 0.0015, lo_h - 0.0015, -dz)
            lip *= sstep(1.08, 0.86, abs(p.x) / max(half, 0.005))
        b.append(lip)
    return g, b


def bake_ao(ob, samples=64, dist=0.05):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = samples
    sc.cycles.device = 'CPU'
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = dist
    mat = bpy.data.materials.new("bake")
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    tmp = ob.data.color_attributes.new("AO", 'FLOAT_COLOR', 'POINT')
    ob.data.color_attributes.active_color = tmp
    activate(ob)
    bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
    vals = [tmp.data[i].color[0] for i in range(len(ob.data.vertices))]
    ob.data.color_attributes.remove(tmp)
    ob.data.materials.clear()
    return vals


def finish_head(head_ob, eye_obs, masks_g, masks_b, eye_vals):
    """Augen anhängen, AO backen, Punktfarbe schreiben. Liefert das fertige Objekt "head"."""
    n_head = len(head_ob.data.vertices)
    activate(head_ob)
    for ob in eye_obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = head_ob
    bpy.ops.object.join()
    ob = head_ob
    ao = bake_ao(ob)
    col = ob.data.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ev = [0.0] * n_head
    for vals in eye_vals:
        ev += vals
    for i in range(len(ob.data.vertices)):
        g = masks_g[i] if i < n_head else 0.0
        b = masks_b[i] if i < n_head else 0.0
        col.data[i].color = (ao[i], g, b, ev[i])
    ob.data.color_attributes.active_color = col
    log("AO min %.3f mean %.3f" % (min(ao[:n_head]), sum(ao[:n_head]) / n_head))
    return ob


def measure(ob, eye_z, tag):
    vs = [v.co for v in ob.data.vertices]
    crown = max(p.z for p in vs)
    lips = max(p.y for p in vs if abs(p.x) < 0.012 and abs(p.z - (eye_z - 0.075)) < 0.006)
    chin = min(p.z for p in vs if abs(p.x) < 0.012 and p.y > lips - 0.026 and eye_z - 0.17 < p.z < eye_z - 0.05)
    log("FACEDENSITY %s front tris %d of %d" % (tag, sum(1 for f in ob.data.polygons if f.center.y > 0.02),
        len(ob.data.polygons)))
    log("MEASURE %s crown %.4f chin %.4f eye %.4f height %.4f" % (tag, crown, chin, eye_z, crown - chin))
    for dz in (0.09, 0.06, 0.04, 0.02, 0.0, -0.03, -0.06, -0.09):
        z = eye_z + dz
        s = [p for p in vs if abs(p.z - z) < 0.003]
        if s:
            log("  XSEC eye%+.2f z=%.3f halfw=%.3f front=%.3f back=%.3f" % (dz, z, max(abs(p.x) for p in s),
                max(p.y for p in s), min(p.y for p in s)))
    ear = [p for p in vs if abs(p.x) > 0.072 and -0.04 < p.z - eye_z < 0.05]
    if ear:
        log("  EAR x>%.3f y %.3f..%.3f z(eye) %+.3f..%+.3f" % (min(abs(p.x) for p in ear), min(p.y for p in ear),
            max(p.y for p in ear), min(p.z for p in ear) - eye_z, max(p.z for p in ear) - eye_z))
    return crown, chin


# ---------------------------------------------------------------------------------------------------------------
#  Haarschalen, Brille (Strahlen gegen den Kopf)
# ---------------------------------------------------------------------------------------------------------------
class Prober:
    def __init__(self, ob, center):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        self.bvh = BVHTree.FromBMesh(bm)
        bm.free()
        self.c = center

    def radial(self, d, origin=None):
        o = self.c if origin is None else origin
        hit = self.bvh.ray_cast(o + d * 0.5, -d, 0.6)
        if hit[0] is None:
            return None
        return (hit[0] - o).dot(d)


def sph(phi, theta):
    return Vector((math.sin(theta) * math.sin(phi), math.sin(theta) * math.cos(phi), math.cos(theta)))


def shell(name, pr, eye_z, cols, rows, end_fn, thick_fn, drop=None):
    """Haarschale als Gitter: Spalte je Winkel phi (0 = vorn), oben ein Pol. end_fn(phi_deg) = Höhe (über Augenhöhe), bis zu
    der die Schale reicht (Haaransatz bzw. Haarende). thick_fn(phi_deg, t) = Abstand über der Haut (t 0 Pol .. 1 Rand).
    drop = {"from": Polwinkel in Grad, ab dem das Haar senkrecht fällt, "rows", "gap", "flare", "shag", "roll"}."""
    c = pr.c
    rows_top = rows
    grid = []   # [Spalte][Zeile] -> Punkt
    for j in range(cols):
        phi_deg = -180.0 + 360.0 * j / cols
        phi = math.radians(phi_deg)
        z_end = eye_z + end_fn(abs(phi_deg))
        # Polwinkel, bei dem die Hautoberfläche die Höhe z_end erreicht
        lo, hi = 0.0, math.radians(175.0)
        for _ in range(28):
            mid = 0.5 * (lo + hi)
            d = sph(phi, mid)
            r = pr.radial(d) or 0.05
            if c.z + r * d.z > z_end:
                lo = mid
            else:
                hi = mid
        th_end = lo
        th_top = th_end
        if drop is not None:
            th_top = min(th_end, math.radians(drop["from"]))
        col = []
        for i in range(1, rows_top + 1):
            t = i / rows_top
            th = th_top * t
            d = sph(phi, th)
            r = pr.radial(d) or 0.05
            col.append([c + d * r, d, t, r])
        if drop is not None:
            p_top = col[-1][0]
            z0 = p_top.z
            hdir = Vector((math.sin(phi), math.cos(phi), 0.0))
            shag = drop.get("shag", 0.0) * (hash1(j * 1.7) - 0.5)
            z1 = min(z0 - 0.0006 * drop["rows"], z_end + shag)
            horiz = (p_top - Vector((c.x, c.y, p_top.z))).dot(hdir)
            for k in range(1, drop["rows"] + 1):
                z = lerp(z0, z1, k / drop["rows"])
                o = Vector((c.x, c.y, z))
                rr = pr.radial(hdir, o)
                hull = (rr + drop["gap"]) if rr is not None else 0.0
                horiz = max(horiz, hull)
                col.append([o + hdir * horiz, hdir, 1.0 + k / drop["rows"], None])
        grid.append(col)
    # Abstände: über der Haut um die Dicke nach außen (Ränder laufen aus, Fallteil über die Rundung)
    n_rows = len(grid[0])
    pts = [[None] * n_rows for _ in range(cols)]
    for j in range(cols):
        phi_deg = -180.0 + 360.0 * j / cols
        for i, (p, d, t, r) in enumerate(grid[j]):
            if t <= 1.0:
                th = thick_fn(abs(phi_deg), t)
                pts[j][i] = p + d * th
            else:
                fl = drop.get("flare", 0.0) * (t - 1.0) ** 2
                th = thick_fn(abs(phi_deg), 1.0)
                pts[j][i] = p + d * (th + fl)
    # Fallteil: oberste Fallreihe an die letzte Schalenreihe anschließen (beide liegen schon außen), glätten über phi
    for _ in range(2):
        new = [[None] * n_rows for _ in range(cols)]
        for j in range(cols):
            for i in range(n_rows):
                a = pts[(j - 1) % cols][i]
                b = pts[j][i]
                cc = pts[(j + 1) % cols][i]
                new[j][i] = b * 0.5 + (a + cc) * 0.25
        pts = new
    bm = bmesh.new()
    # Pol: Mitte der ersten Reihe, knapp darüber (die Dicke hängt vom Winkel ab – ein eigener Wert gäbe eine Delle)
    ring0 = [pts[j][0] for j in range(cols)]
    top = sum(ring0, Vector()) / cols
    top.z = max(p.z for p in ring0) + 0.0012
    pole = bm.verts.new(top)
    vv = [[bm.verts.new(p) for p in col] for col in pts]
    for j in range(cols):
        j2 = (j + 1) % cols
        bm.faces.new((pole, vv[j][0], vv[j2][0]))
        for i in range(n_rows - 1):
            bm.faces.new((vv[j][i], vv[j][i + 1], vv[j2][i + 1], vv[j2][i]))
    if drop is not None and drop.get("roll", 0.0) > 0.0:
        # eingerollter Rand: eine Reihe zurück zur Haut (kein offener Spalt unter Pony und Saum)
        roll = []
        for j in range(cols):
            p = vv[j][-1].co
            q = Vector((c.x, c.y, p.z))
            back = (q - p)
            back.z = 0.0
            if back.length > 1e-6:
                back.normalize()
            roll.append(bm.verts.new(p + back * drop["roll"] + Vector((0, 0, 0.002))))
        for j in range(cols):
            j2 = (j + 1) % cols
            bm.faces.new((vv[j][-1], roll[j], roll[j2], vv[j2][-1]))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Außen = weg von der Schädelmitte
    for f in bm.faces:
        if f.normal.dot(f.calc_center_median() - c) < 0.0:
            f.normal_flip()
    ob = bm_to_object(bm, name)
    bm.free()
    log("SHELL", name, "tris", len(ob.data.polygons))
    return ob


def glasses(pr, eye_z, name="glasses"):
    """Leuchtbrille: Band von Augenhöhe -0,013 bis +0,017, über den Nasenrücken gespannt, 4 mm vor dem Gesicht."""
    c0 = pr.c
    zs = [eye_z - 0.013, eye_z + 0.002, eye_z + 0.017]
    cols = 29
    span = 72.0
    phis = [math.radians(-span + 2.0 * span * j / (cols - 1)) for j in range(cols)]
    raw = []
    for phi in phis:
        h = Vector((math.sin(phi), math.cos(phi), 0.0))
        best = 0.0
        for z in zs + [eye_z + 0.008, eye_z - 0.006]:
            r = pr.radial(h, Vector((c0.x, c0.y, z)))
            if r is not None:
                best = max(best, r)
        raw.append(best)
    # über den Nasenrücken spannen: Maximum über ±14°, dann glätten
    win = 4
    mx = []
    for j, phi in enumerate(phis):
        near = sstep(math.radians(34.0), math.radians(18.0), abs(phi))   # nur über dem Nasenrücken spannen
        m = max(raw[max(0, j - win):j + win + 1])
        mx.append(lerp(raw[j], m, near))
    sm = mx[:]
    for _ in range(3):
        sm = [sm[j] if j in (0, cols - 1) else 0.25 * sm[j - 1] + 0.5 * sm[j] + 0.25 * sm[j + 1] for j in range(cols)]
    bm = bmesh.new()
    vv = []
    for j, phi in enumerate(phis):
        h = Vector((math.sin(phi), math.cos(phi), 0.0))
        col = []
        for k, z in enumerate(zs):
            bulge = 0.0012 * (1.0 - abs(k - 1))
            col.append(bm.verts.new(Vector((c0.x, c0.y, z)) + h * (sm[j] + 0.0042 + bulge)))
        vv.append(col)
    for j in range(cols - 1):
        for k in range(len(zs) - 1):
            bm.faces.new((vv[j][k], vv[j][k + 1], vv[j + 1][k + 1], vv[j + 1][k]))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.normal.dot(f.calc_center_median() - c0) < 0.0:
            f.normal_flip()
    ob = bm_to_object(bm, name)
    bm.free()
    log("GLASSES tris", len(ob.data.polygons), "front r %.3f" % sm[cols // 2])
    return ob


def shell_report(ob, eye_z):
    vs = [v.co for v in ob.data.vertices]
    for y in (0.06, 0.04, 0.0, -0.03, -0.06):
        s = [p for p in vs if abs(p.z - y) < 0.006]
        if s:
            log("  %s y=%.2f halfw=%.3f back=%.3f front=%.3f" % (ob.name, y, max(abs(p.x) for p in s), -min(p.y for p in s),
                max(p.y for p in s)))


def export(objs, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
        if o.data.color_attributes:
            # aktiv UND Standard für die Ausgabe (nach dem Entfernen der AO-Hilfsfarbe zeigte der Standard ins Leere – der
            # Export ließ COLOR_0 dann stillschweigend weg)
            o.data.color_attributes.active_color = o.data.color_attributes[0]
            o.data.color_attributes.active_color_index = 0
            o.data.color_attributes.render_color_index = 0
            log("EXPORT colors", o.name, [a.name for a in o.data.color_attributes])
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_materials='NONE',
                              export_yup=True, export_apply=True, export_normals=True, export_texcoords=False,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_animations=False,
                              export_skins=False, export_morph=False)
    log("EXPORTED", path, os.path.getsize(path))


# ===============================================================================================================
#  MANN (Bürger)
# ===============================================================================================================
import_glb(BUERGER)
O = bpy.data.objects
eyes_src = []
for side in "LR":
    bm = world_bm(O["X_eye_%s_sclera_LOD1" % side])
    sc_c, sc_r = fit_sphere([v.co.copy() for v in bm.verts])
    bm.free()
    bm = world_bm(O["X_eye_%s_iris" % side])
    ir_c = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    bm.free()
    eyes_src.append((sc_c, sc_r, ir_c))
eye_z_src = sum(e[0].z for e in eyes_src) / 2.0
# Halsmitte auf Kragenhöhe = Mittelachse
bm = world_bm(O["X_body_LOD1"])
neck_pts = [v.co for v in bm.verts if abs(v.co.z - 1.527) < 0.005 and abs(v.co.x) < 0.03]
neck_y = (min(p.y for p in neck_pts) + max(p.y for p in neck_pts)) * 0.5
# Kopf 1,5 cm vor die Rumpfmitte: sonst säße der Hinterkopf 2,5 cm weiter hinten als der alte Kopf und stieße hinten durch
# den Polizeihelm (der Helm bleibt, wie er ist – Nutzer 2026-10-26 „helme sind okay“)
ORIGIN = Vector((0.0, neck_y + NECK_FORWARD_M, eye_z_src - EYE_M))
TO_GAME = Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Translation(-ORIGIN)
log("MALE origin", tuple(round(c, 4) for c in ORIGIN))
bm.transform(TO_GAME)
eyes = []
for sc_c, sc_r, ir_c in eyes_src:
    c = TO_GAME @ sc_c
    eyes.append((c, sc_r, (TO_GAME @ ir_c) - c))
cut = 1.537 - ORIGIN.z
bm, seam, lids = clean_head(bm, cut, eyes, NECK_BOTTOM_M, ((1.04, 0.0), (0.9, 0.0)))   # wie die Frau (Naht)
head_m = bm_to_object(bm, "head")
bm.free()
decimate(head_m, TARGET_TRIS)
# Brauen aus den Brauenkarten des Bürgers (Abstand zur Karte)
bmb = world_bm(O["X_brows"])
bmb.transform(TO_GAME)
brow_pts = [v.co.copy() for v in bmb.verts]
bmb.free()
kdb = KDTree(len(brow_pts))
for i, p in enumerate(brow_pts):
    kdb.insert(p, i)
kdb.balance()


def brow_m(p):
    d = kdb.find(p)[2]
    return sstep(0.0036, 0.0011, d) * 0.85


g, b = head_masks(head_m, eyes, seam, lids, brow_m, False)
eye_obs = []
eye_vals = []
for k, (c, r, gaze) in enumerate(eyes):
    ob, vals = make_eye("eye%d" % k, c, r * 0.985, gaze)
    eye_obs.append(ob)
    eye_vals.append(vals)
crown_m, chin_m = measure(head_m, EYE_M, "male")
pr_m = Prober(head_m, Vector((0.0, -0.012, EYE_M + 0.012)))
head_m = finish_head(head_m, eye_obs, g, b, eye_vals)
H_MALE = crown_m - chin_m

# Haaransatz (Höhe über Augenhöhe je Winkel |phi| in Grad, 0 = vorn); Ohr bei ~85..115°
MALE_SHORT = [(0, 0.073), (22, 0.07), (38, 0.058), (52, 0.046), (60, 0.03), (63, -0.021), (73, -0.021), (77, 0.026),
              (112, 0.026), (124, -0.03), (150, -0.07), (180, -0.083)]
hair_short = shell("hair_short", pr_m, EYE_M, 96, 14, lambda a: curve(MALE_SHORT, a),
                   lambda a, t: lerp(lerp(0.0085, 0.0055, sstep(0.3, 0.9, t)), 0.0007, sstep(0.78, 1.0, t)))
hair_slick = shell("hair_slick", pr_m, EYE_M, 96, 14, lambda a: curve(MALE_SHORT, a) + 0.004,
                   lambda a, t: lerp(lerp(0.0062, 0.0038, sstep(0.3, 0.9, t)), 0.0006, sstep(0.8, 1.0, t)))
MALE_MANE = [(0, 0.03), (30, 0.027), (44, 0.0), (56, -0.055), (90, -0.07), (180, -0.095)]
hair_mane = shell("hair_mane", pr_m, EYE_M, 96, 13, lambda a: curve(MALE_MANE, a),
                  lambda a, t: lerp(0.008, lerp(0.014, 0.011, sstep(0.3, 1.0, t)), sstep(25.0, 60.0, a)),
                  {"from": 80.0, "rows": 7, "gap": 0.003, "flare": 0.0, "shag": 0.03, "roll": 0.006})
glasses_m = glasses(pr_m, EYE_M)
for o in (hair_short, hair_mane):
    shell_report(o, EYE_M)
export([head_m, hair_short, hair_slick, hair_mane, glasses_m], os.path.join(OUT, "head_male.glb"))
tris = sum(len(p.vertices) - 2 for p in head_m.data.polygons)
log("MALE head tris", tris, "verts", len(head_m.data.vertices))

# ===============================================================================================================
#  FRAU (Holo-Tänzerin, MPFB)
# ===============================================================================================================
import_glb(DANCER)
O = bpy.data.objects
src = O["look_0"]
mat_names = [m.name if m else "" for m in src.data.materials]
bm = world_bm(src)
hair_idx = [i for i, n in enumerate(mat_names) if n.startswith("hair")]
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in hair_idx], context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.00002)
# Augenkugeln = kleine lose Teile im Kopf
seen_v = set()
eyes_src = []
for v0 in list(bm.verts):
    if v0 in seen_v:
        continue
    comp = []
    stack = [v0]
    seen_v.add(v0)
    while stack:
        v = stack.pop()
        comp.append(v)
        for e in v.link_edges:
            o = e.other_vert(v)
            if o not in seen_v:
                seen_v.add(o)
                stack.append(o)
    pts = [v.co for v in comp]
    ext = max((max(p[k] for p in pts) - min(p[k] for p in pts)) for k in range(3))
    if ext < 0.04 and min(p.z for p in pts) > 1.4:
        eyes_src.append(fit_sphere([p.copy() for p in pts]))
        bmesh.ops.delete(bm, geom=comp, context='VERTS')
log("FEMALE eyes", [(tuple(round(x, 4) for x in c), round(r, 4)) for c, r in eyes_src])
eye_z_src = sum(c.z for c, r in eyes_src) / len(eyes_src)
crown_src = max(v.co.z for v in bm.verts)
lips_src = min(v.co.y for v in bm.verts if abs(v.co.x) < 0.012 and abs(v.co.z - (eye_z_src - 0.07)) < 0.006)
chin_src = min(v.co.z for v in bm.verts if abs(v.co.x) < 0.012 and v.co.y < lips_src + 0.026
               and eye_z_src - 0.16 < v.co.z < eye_z_src - 0.05)
k = FEMALE_SIZE * H_MALE / (crown_src - chin_src)
neck_pts = [v.co for v in bm.verts if abs(v.co.z - (chin_src - 0.012)) < 0.005 and abs(v.co.x) < 0.07]
neck_y = (min(p.y for p in neck_pts) + max(p.y for p in neck_pts)) * 0.5
log("FEMALE src crown %.4f chin %.4f eye %.4f neck_y %.4f scale %.4f" % (crown_src, chin_src, eye_z_src, neck_y, k))
ORIGIN = Vector((0.0, neck_y, eye_z_src))
TO_GAME = Matrix.Translation(Vector((0.0, 0.0, EYE_F))) @ Matrix.Scale(k, 4) @ Matrix.Rotation(math.pi, 4, 'Z') @ \
    Matrix.Translation(-ORIGIN)
bm.transform(TO_GAME)
eyes = []
for c, r in eyes_src:
    eyes.append((TO_GAME @ c, r * k, Vector((0.0, 1.0, 0.0))))
cut_src = chin_src - 0.035
cut = (TO_GAME @ Vector((0, 0, cut_src))).z
bm, seam, lids = clean_head(bm, cut, eyes, NECK_BOTTOM_F, ((1.04, 0.0), (0.9, 0.0)))
head_f = bm_to_object(bm, "head")
bm.free()
decimate(head_f, TARGET_TRIS)


def brow_f(p):
    """Gemalte Frauenbraue: Bogen über dem Auge, innen kräftig, außen fein auslaufend."""
    best = 0.0
    for c, r, _g in eyes:
        if (p.x > 0.0) != (c.x > 0.0) or p.y < c.y - 0.02:
            continue
        ax = abs(p.x)
        x0 = abs(c.x) - 0.0165
        t = (ax - x0) / 0.042
        if t < -0.12 or t > 1.12:
            continue
        tc = max(0.0, min(1.0, t))
        zc = c.z + 0.0150 + 0.0068 * math.sin(math.pi * min(tc / 0.68, 1.0) * 0.5) - 0.0052 * sstep(0.68, 1.0, tc)
        half = lerp(0.0021, 0.0007, tc)
        w = sstep(half + 0.0011, half - 0.0004, abs(p.z - zc)) * sstep(-0.12, 0.02, t) * sstep(1.12, 0.94, t)
        best = max(best, w * 0.92)
    return best


g, b = head_masks(head_f, eyes, seam, lids, brow_f, True)
eye_obs = []
eye_vals = []
for i, (c, r, gaze) in enumerate(eyes):
    ob, vals = make_eye("eye%d" % i, c, r * 0.97, gaze)
    eye_obs.append(ob)
    eye_vals.append(vals)
crown_f, chin_f = measure(head_f, EYE_F, "female")
pr_f = Prober(head_f, Vector((0.0, -0.011, EYE_F + 0.011)))
head_f = finish_head(head_f, eye_obs, g, b, eye_vals)

FEMALE_CAP = [(0, 0.068), (25, 0.065), (45, 0.05), (60, 0.03), (70, 0.004), (78, 0.022), (112, 0.022), (125, -0.035),
              (150, -0.068), (180, -0.078)]
hair_cap = shell("hair_cap", pr_f, EYE_F, 96, 14, lambda a: curve(FEMALE_CAP, a),
                 lambda a, t: lerp(lerp(0.0075, 0.0045, sstep(0.3, 0.9, t)), 0.0007, sstep(0.8, 1.0, t)))
FEMALE_BOB = [(0, 0.023), (30, 0.022), (40, 0.016), (50, -0.06), (90, -0.08), (180, -0.088)]
hair_bob = shell("hair_bob", pr_f, EYE_F, 96, 13, lambda a: curve(FEMALE_BOB, a),
                 lambda a, t: lerp(0.005, lerp(0.0105, 0.0085, sstep(0.3, 1.0, t)), sstep(25.0, 55.0, a)),
                 {"from": 82.0, "rows": 7, "gap": 0.002, "flare": -0.006, "shag": 0.006, "roll": 0.004})
glasses_f = glasses(pr_f, EYE_F)
for o in (hair_bob, hair_cap):
    shell_report(o, EYE_F)
export([head_f, hair_bob, hair_cap, glasses_f], os.path.join(OUT, "head_female.glb"))
tris = sum(len(p.vertices) - 2 for p in head_f.data.polygons)
log("FEMALE head tris", tris, "verts", len(head_f.data.vertices))
log("DONE")
