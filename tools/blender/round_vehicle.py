# round_vehicle.py - Blender 5.2 headless: ein SW-Fahrzeug (.glb aus tools/swars_primveh_to_glb.py) "ein bisschen
# abrunden" (Nutzer 2026-10-21: "die autos sind noch echt kantig, bischen abrunden"). Fase mit 2 Segmenten an den
# harten Kanten, UV der neuen Fasenflaechen in der Kachel der Nachbarflaeche, Huellbox wie im Original, gewichtete
# Normalen. Export als .glb OHNE Bilder - tools/swars_round_vehicles.py traegt danach Materialien und Atlas aus dem
# Original nach. Endfassung F aus der Probe (round_plan): 0.12 2 35 0.5 130 0.3 1.
#
# Aufruf: blender --background --factory-startup --python round_vehicle.py -- \
#             <src.glb> <out.glb> <width_m> <segments> <angle_deg> [profile] [blade_deg] [frac] [keep_box]
# Am Ende eine Zeile "ROUND_STAT {json}" (Dreiecke, Kanten, Streckung) fuer das Werkzeug.
#
# Schritte (round_plan "Exakte Parameter"):
#   1. Schweissen (remove_doubles 1e-4) ausser Ausschnitt-Flaechen (Feuerwehrleiter bleibt eigene Insel)
#   2. Kanten: genau 2 Flaechen, keine Ausschnitte, Knick > angle und <= blade, beide Ecken mannigfaltig und nicht am
#      Rand (sonst schoss die Fase am Leuchtbalken-Gehaeuse des Bulli 20 cm ueber das Dach)
#   3. Gewicht je Kante min(1, frac * Ausdehnung / width); Ausdehnung = kleinere der zwei ebenen Regionen, gemessen als
#      groesster Abstand ihrer Ecken zur Kante; unter 3 cm keine Fase (kleine Kaesten, duenne Flossen)
#   4. BEVEL (WEIGHT, OFFSET, Klemme, loop slide, MITER_SHARP); neue Flaechen erst mit Dummy-Material
#   5. UV der neuen Flaechen: affine Abbildung der ueber KANTEN angrenzenden Originalflaeche mit der aehnlichsten
#      Normale, in deren UV-Huelle geklemmt (0,5 Texel nach innen, Atlas 1024 x 512), Material der Quelle
#   6. Huellbox halten (Nutzer: nie verkleinern): je Achse linear auf die Original-Huellbox zurueckstrecken
#   7. Normalen: alles glatt, hart nur nicht gefaste Original-Original-Kanten > 40 Grad und offene Raender, dann
#      WEIGHTED_NORMAL (FACE_AREA, 50, 0.01, keep_sharp)
import bpy, bmesh, sys, math, json

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]
WIDTH = float(argv[2])
SEGS = int(argv[3])
ANGLE = math.radians(float(argv[4]))
PROFILE = float(argv[5]) if len(argv) > 5 else 0.5
# Klingen und Spitzen (Knick ueber BLADE) bleiben: Fasen dort schnitten duenne Flossen ab, das Modell schrumpfte
BLADE = math.radians(float(argv[6]) if len(argv) > 6 else 130.0)
# Fasenbreite je Kante hoechstens FRAC x Ausdehnung der kleineren angrenzenden ebenen Region
FRAC = float(argv[7]) if len(argv) > 7 else 0.3
KEEP_BOX = (argv[8] if len(argv) > 8 else "1") == "1"
MIN_EXTENT = 0.03
TX, TY = 1.0 / 1024.0, 1.0 / 512.0   # Texel des gemeinsamen Atlas swv_atlas.png

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath=SRC)
objs = [o for o in bpy.data.objects if o.type == "MESH"]
assert len(objs) == 1, objs
ob = objs[0]
me = ob.data
mat_names = [m.name if m else "" for m in me.materials]

bm = bmesh.new()
bm.from_mesh(me)
tris_before = sum(len(f.verts) - 2 for f in bm.faces)
cutout_idx = [i for i, n in enumerate(mat_names) if n.endswith("cutout")]
# 1. Schweissen (die .glb hat getrennte Ecken je Normale/UV)
weld = set()
for f in bm.faces:
    if f.material_index not in cutout_idx:
        weld.update(f.verts)
bmesh.ops.remove_doubles(bm, verts=list(weld), dist=1e-4)
bm.faces.ensure_lookup_table()
uv = bm.loops.layers.uv.active

# Affine UV-Abbildung je Originalflaeche (Lage in der Flaechenebene -> UV), aus ihrem groessten Dreieck
oid = bm.faces.layers.int.new("oid")
maps = {}
for i, f in enumerate(bm.faces):
    f[oid] = i
    ls = list(f.loops)
    best = None
    for k in range(1, len(ls) - 1):
        a, b, c = ls[0], ls[k], ls[k + 1]
        area = (b.vert.co - a.vert.co).cross(c.vert.co - a.vert.co).length
        if best is None or area > best[0]:
            best = (area, a, b, c)
    _, a, b, c = best
    p0, p1, p2 = a.vert.co.copy(), b.vert.co.copy(), c.vert.co.copy()
    u0, u1, u2 = a[uv].uv.copy(), b[uv].uv.copy(), c[uv].uv.copy()
    us = [l[uv].uv for l in f.loops]
    box = (min(u.x for u in us), min(u.y for u in us), max(u.x for u in us), max(u.y for u in us))
    maps[i] = (p0, p1 - p0, p2 - p0, u0, u1 - u0, u2 - u0, f.normal.copy(), f.material_index, box)


def map_uv(m, p):
    p0, e1, e2, u0, d1, d2, _, _, _ = m
    q = p - p0
    # q in die Ebene projizieren und in (e1, e2) zerlegen (kleinste Quadrate)
    a11, a12, a22 = e1.dot(e1), e1.dot(e2), e2.dot(e2)
    b1, b2 = q.dot(e1), q.dot(e2)
    det = a11 * a22 - a12 * a12
    if abs(det) < 1e-12:
        return u0.copy()
    s = (b1 * a22 - b2 * a12) / det
    t = (a11 * b2 - a12 * b1) / det
    return u0 + d1 * s + d2 * t


# Ebene Regionen (koplanar < 1 Grad) fuer die Ausdehnung je Kante
region = {}
rid = 0
for f in bm.faces:
    if f in region:
        continue
    stack = [f]
    region[f] = rid
    while stack:
        g = stack.pop()
        for e in g.edges:
            if len(e.link_faces) != 2:
                continue
            for h in e.link_faces:
                if (h not in region and h.material_index not in cutout_idx and g.material_index not in cutout_idx
                        and e.calc_face_angle(0.0) < math.radians(1.0)):
                    region[h] = rid
                    stack.append(h)
    rid += 1
reg_verts = {}
for f, r in region.items():
    reg_verts.setdefault(r, set()).update(f.verts)


def extent(r, e):
    a, b = e.verts[0].co, e.verts[1].co
    d = (b - a).normalized()
    best = 0.0
    for v in reg_verts[r]:
        q = v.co - a
        best = max(best, (q - d * q.dot(d)).length)
    return best


# 2./3. Kanten waehlen und gewichten
skipped_nm = 0
bbox0 = [min(v.co[i] for v in bm.verts) for i in range(3)] + [max(v.co[i] for v in bm.verts) for i in range(3)]
bw = bm.edges.layers.float.get("bevel_weight_edge") or bm.edges.layers.float.new("bevel_weight_edge")
edges = []
for e in bm.edges:
    e[bw] = 0.0
    if len(e.link_faces) != 2:
        continue
    fa, fb = e.link_faces
    if fa.material_index in cutout_idx or fb.material_index in cutout_idx:
        continue
    ang = e.calc_face_angle(0.0)
    if ang <= ANGLE or ang > BLADE:
        continue
    if not all(v.is_manifold and not v.is_boundary for v in e.verts):
        skipped_nm += 1
        continue
    ext = min(extent(region[fa], e), extent(region[fb], e))
    if ext < MIN_EXTENT:
        continue
    e[bw] = min(1.0, FRAC * ext / WIDTH) if WIDTH > 0 else 0.0
    edges.append(e)
bm.to_mesh(me)
bm.free()

# 4. Fase
dummy = len(me.materials)
me.materials.append(bpy.data.materials.new("bevel_new"))
bpy.context.view_layer.objects.active = ob
mod = ob.modifiers.new("bev", "BEVEL")
mod.width = WIDTH
mod.segments = SEGS
mod.limit_method = "WEIGHT"
mod.offset_type = "OFFSET"
mod.profile = PROFILE
mod.use_clamp_overlap = True
mod.loop_slide = True
mod.material = dummy
mod.harden_normals = False
mod.miter_outer = "MITER_SHARP"
mod.affect = "EDGES"
bpy.ops.object.modifier_apply(modifier="bev")
bm = bmesh.new()
bm.from_mesh(me)
bm.faces.ensure_lookup_table()
uv = bm.loops.layers.uv.active
oid = bm.faces.layers.int.get("oid")
new_faces = [f for f in bm.faces if f.material_index == dummy]
new_set = set(new_faces)
bm.normal_update()

# 5. UV der Fasenflaechen: Kandidaten nur ueber KANTEN (ueber Ecken gewann an Ecken mit vielen kleinen Flaechen eine
# fremde Flaeche - gelbe Linien am Coupe), dann in die UV-Huelle der Quelle klemmen (nie eine fremde Kachel)
fixed = 0
for f in new_faces:
    cands = set()
    ring = {f}
    seen = {f}
    for _ in range(4):
        nxt = set()
        for g in ring:
            for e in g.edges:
                for h in e.link_faces:
                    if h in seen:
                        continue
                    if h in new_set:
                        nxt.add(h)
                        seen.add(h)
                    else:
                        cands.add(h[oid])
        if cands:
            break
        ring = nxt
    if not cands:
        continue
    best = max(cands, key=lambda i: maps[i][6].dot(f.normal))
    m = maps[best]
    f.material_index = m[7]
    bx = m[8]
    for l in f.loops:
        u = map_uv(m, l.vert.co)
        u.x = min(max(u.x, bx[0] + 0.5 * TX), bx[2] - 0.5 * TX) if bx[2] - bx[0] > TX else u.x
        u.y = min(max(u.y, bx[1] + 0.5 * TY), bx[3] - 0.5 * TY) if bx[3] - bx[1] > TY else u.y
        l[uv].uv = u
    fixed += 1

# 7a. Glatt schattieren; hart nur zwischen zwei nicht gefasten Originalflaechen ueber dem Winkel und an offenen Raendern
for f in bm.faces:
    f.smooth = True
sharp = 0
for e in bm.edges:
    if len(e.link_faces) != 2:
        e.smooth = False
        continue
    fa, fb = e.link_faces
    if fa not in new_set and fb not in new_set and e.calc_face_angle(0.0) > max(ANGLE, math.radians(40.0)):
        e.smooth = False
        sharp += 1

# 6. Huellbox halten: TYPES-Masse, Strahl-Anbaupunkte und Guertellinie bleiben gueltig
bbox1 = [min(v.co[i] for v in bm.verts) for i in range(3)] + [max(v.co[i] for v in bm.verts) for i in range(3)]
stretch = [1.0, 1.0, 1.0]
if KEEP_BOX:
    for i in range(3):
        n0, n1, o0, o1 = bbox1[i], bbox1[i + 3], bbox0[i], bbox0[i + 3]
        if n1 - n0 > 1e-6:
            stretch[i] = (o1 - o0) / (n1 - n0)
    for v in bm.verts:
        for i in range(3):
            v.co[i] = bbox0[i] + (v.co[i] - bbox1[i]) * stretch[i]
tris_after = sum(len(f.verts) - 2 for f in bm.faces)
bm.to_mesh(me)
bm.free()
me.materials.pop(index=dummy)
me.update()

# 7b. Gewichtete Normalen: grosse Flaechen bleiben eben, die Fase verlaeuft weich zwischen ihren Seiten
mod = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
mod.mode = "FACE_AREA"
mod.weight = 50
mod.keep_sharp = True
mod.thresh = 0.01

bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True,
                          export_image_format="NONE", export_normals=True, export_texcoords=True,
                          export_materials="EXPORT", export_yup=True)
print("ROUND_STAT " + json.dumps({
    "src": SRC.replace("\\", "/").split("/")[-1], "w": WIDTH, "segs": SEGS, "angle": math.degrees(ANGLE),
    "profile": PROFILE, "blade": math.degrees(BLADE), "frac": FRAC, "keep_box": KEEP_BOX,
    "tris_before": tris_before, "tris_after": tris_after, "bevel_edges": len(edges), "new_faces": len(new_faces),
    "uv_fixed": fixed, "sharp_left": sharp, "skipped_nonmanifold": skipped_nm,
    "stretch": [round(x, 4) for x in stretch], "materials": mat_names}))
