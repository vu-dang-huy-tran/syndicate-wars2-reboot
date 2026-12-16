extends SceneTree
## glass_g1_test.gd – Kurztest Paket G1 „durchsichtige Scheiben + Kabine“ (glass_plan §7.2), OHNE Fenster.
## Prüft am echten vehicle_builder.gd:
##   - Glas-Dreiecke je Modell = Sollzahl aus dem Plan (§1), Sitze, seat_scale, roof_y, Flächen von BodyGlass,
##   - build(): Knoten Body/BodyGlass/Cabin, Sichtweite und visibility_parent, Ergebnis cabin/seats/seat_scale,
##   - Determinismus: jeder Typ zieht aus ctx.rng genau so viel wie der alte Bauer (Kopie in GLASS_OLD_BUILDER) und
##     wie ein einzelnes ctx.pick(),
##   - Aufräumen: alles frei, release() – danach darf Godot beim Beenden keine Leaks melden (Log nach „leaked“ /
##     „still in use“ durchsuchen).
##   - seit 2026-10-21 (Paket V1, scale_plan §5 Test 2, round_plan Test 2): runde Form geladen (CAR_ROUND), Modellmaßstab
##     je Modell (CAR_SCALE), TYPES-Maße gegen die Messung (höchstens 1 cm aufgerundet), Sitze = CABIN_SEATS × k,
##     Ergebnis/Meta „scale“ an build(). Die Glas-Sollzahlen gelten für die runde Form (TARGET_ROUND) bzw. das Original.
## Aufruf (über den Sperr-Läufer, nie zwei Godot gleichzeitig):
##   GLASS_OLD_BUILDER=<absoluter Pfad alter vehicle_builder.gd> python -I <scratchpad>/godot_run.py --timeout 300 -- \
##       --headless --path . --script res://tools/glass_tests/glass_g1_test.gd
## Ergebnis: Zeilen „G1 FAIL …“ bei Fehlern, am Ende „G1 DONE fails=N“.

const Config = preload("res://scripts/config.gd")
const VB = preload("res://scripts/vehicles/vehicle_builder.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")

## Sollzahlen (glass_plan §1): Glas-Dreiecke nach dem Auffächern, ohne Dach – an der kantigen Original-Form
const TARGET := {8: 16, 0: 24, 21: 24, 14: 12, 24: 12, 1: 8, 22: 8, 2: 10, 28: 10, 13: 16, 11: 6, 31: 6, 9: 13,
	10: 0, 12: 0, 3: 0}
## ... an der abgerundeten Form (round_plan „Glas-Verträglichkeit“; #22, #24, #31 aus dem ersten Lauf am 21.10.). Der
## Modellmaßstab ändert die Zahlen nicht (Gürtel und Toleranzen skalieren mit). Bikes und Zelot bleiben original.
const TARGET_ROUND := {8: 49, 0: 84, 21: 85, 14: 18, 24: 18, 1: 13, 22: 16, 2: 10, 28: 10, 13: 25, 11: 6, 31: 6, 9: 92,
	10: 0, 12: 0, 3: 0}
## Erwarteter Modellmaßstab (scale_plan Variante A) bei Config.CAR_SCALE; sonst überall 1,0
const SCALE := {8: 1.30, 0: 1.22, 21: 1.17, 14: 1.22, 24: 1.22, 2: 1.30, 28: 1.30}
## Modelle mit runder Form (manifest_round.json); Bikes #02/#28 und Zelot #03 bleiben original
const ROUNDED := [0, 1, 8, 9, 10, 11, 12, 13, 14, 21, 22, 24, 31]
const SEAT_COUNT := {8: 4, 0: 4, 21: 4, 14: 4, 24: 4, 1: 2, 22: 2, 2: 2, 28: 2, 13: 4, 11: 2, 31: 2, 9: 2}

var _fails := 0
var _frames := 0


func _initialize() -> void:
	_run()


func _fail(msg: String) -> void:
	_fails += 1
	print("G1 FAIL ", msg)


func _run() -> void:
	# --- 1. Teilung je Modell ---------------------------------------------------------------------------------
	for model: int in TARGET:
		var info: Dictionary = VB.model_shape(model)
		if info.is_empty():
			_fail("model %d not loadable" % model)
			continue
		var rounded := bool(info.get("round", false))
		var want_round := Config.CAR_ROUND and model in ROUNDED
		if rounded != want_round:
			_fail("model %d round=%s, expected %s" % [model, rounded, want_round])
		var k := float(info.get("scale", -1.0))
		var want_k := float(SCALE.get(model, 1.0)) if Config.CAR_SCALE else 1.0
		if absf(k - want_k) > 1e-6 or absf(VB.model_scale(model) - want_k) > 1e-6:
			_fail("model %d scale %.3f / model_scale %.3f, expected %.3f" % [model, k, VB.model_scale(model), want_k])
		var target: Dictionary = TARGET_ROUND if rounded else TARGET
		var tris := int(info.get("glass_tris", 0))
		var line := "G1 MODEL %2d k=%.2f round=%s size=%s glass=%2d (soll %2d) roof=%d" % [model, k, rounded,
			(info["size"] as Vector3).snapped(Vector3.ONE * 0.001), tris, target[model], int(info.get("roof_tris", 0))]
		if tris != int(target[model]):
			_fail("model %d glass tris %d != %d" % [model, tris, target[model]])
		if int(target[model]) == 0:
			if info.has("glass_mesh") or info.has("cabin_mesh"):
				_fail("model %d should stay opaque" % model)
			print(line + " opak")
			continue
		var seats: Array = info.get("seats", [])
		var gm: ArrayMesh = info.get("glass_mesh")
		var classes: PackedInt32Array = info.get("glass_classes", PackedInt32Array())
		var cabin: ArrayMesh = info.get("cabin_mesh")
		if seats.size() != int(SEAT_COUNT.get(model, -1)):
			_fail("model %d seats %d != %d" % [model, seats.size(), SEAT_COUNT.get(model, -1)])
		var table: Array = (VB.CABIN_SEATS.get(model, {}) as Dictionary).get("seats", [])
		for si in mini(seats.size(), table.size()):
			if not (seats[si] as Vector3).is_equal_approx((table[si] as Vector3) * k):
				_fail("model %d seat %d at %s != table x k %s" % [model, si, seats[si], (table[si] as Vector3) * k])
		var want_ss := float((VB.CABIN_SEATS.get(model, {}) as Dictionary).get("scale", 1.0)) * k / float(SCALE.get(model, 1.0))
		if absf(float(info.get("seat_scale", -1.0)) - want_ss) > 1e-4:
			_fail("model %d seat_scale %.3f != %.3f" % [model, float(info.get("seat_scale", -1.0)), want_ss])
		if not info.has("roof_y") or not info.has("glass_box") or not info.has("seat_scale"):
			_fail("model %d roof_y/glass_box/seat_scale missing" % model)
		if gm == null or cabin == null or gm.get_surface_count() != classes.size() or classes[classes.size() - 1] != -1:
			_fail("model %d glass_mesh/classes/cabin broken" % model)
			continue
		if cabin.get_surface_count() != 1:
			_fail("model %d cabin surfaces %d != 1" % [model, cabin.get_surface_count()])
		var orig: Mesh = info["mesh"]
		var orig_tris := orig.get_faces().size() / 3
		var new_tris := gm.get_faces().size() / 3
		var cab_tris := cabin.get_faces().size() / 3
		var roof_y := float(info["roof_y"])
		var gb: AABB = info["glass_box"]
		var formula := clampf((roof_y - (seats[0] as Vector3).y - 0.04) / 0.88, 0.6, 1.0)
		print(line + " seats=%d scale=%.2f (formel %.2f) roof_y=%.2f box_y=%.2f..%.2f box_z=%.2f..%.2f tris %d->%d cabin=%d classes=%s"
			% [seats.size(), float(info["seat_scale"]), formula, roof_y, gb.position.y, gb.end.y, gb.position.z, gb.end.z,
			orig_tris, new_tris, cab_tris, classes])
		if new_tris < orig_tris:
			_fail("model %d lost triangles %d -> %d" % [model, orig_tris, new_tris])
		if cab_tris != orig_tris + 12 * (seats.size() + 1):
			_fail("model %d cabin tris %d != %d" % [model, cab_tris, orig_tris + 12 * (seats.size() + 1)])

	# --- 1b. TYPES-Maße gegen die Messung: größtes Modell je Typ, höchstens 1 cm aufgerundet --------------------------
	for type_name: String in VB.TYPES:
		var spec: Dictionary = VB.TYPES[type_name]
		var big := Vector3.ZERO
		for m: int in spec["models"]:
			var sh: Dictionary = VB.model_shape(m)
			if not sh.is_empty():
				big = big.max(sh["size"])
		var typed := Vector3(float(spec["width"]), float(spec["height"]), float(spec["length"]))
		var diff := typed - big
		print("G1 TYPE %-9s TYPES w=%.2f h=%.2f l=%.2f  gemessen w=%.3f h=%.3f l=%.3f  type_scale=%.2f" % [type_name, typed.x,
			typed.y, typed.z, big.x, big.y, big.z, VB.type_scale(type_name)])
		if diff.x < -0.0005 or diff.y < -0.0005 or diff.z < -0.0005 or diff.x > 0.011 or diff.y > 0.011 or diff.z > 0.011:
			_fail("TYPES %s %s vs measured %s (diff %s)" % [type_name, typed, big, diff])

	# --- 2. build(): Knoten, Sichtweite, Ergebnis; Determinismus gegen den alten Bauer -----------------------------
	var lib_rng := RandomNumberGenerator.new()
	lib_rng.seed = 7
	var mats := MaterialLibrary.new(lib_rng)
	var rng := RandomNumberGenerator.new()
	var builder := VB.new(BuildContext.new(rng, mats, null))
	var old_path := OS.get_environment("GLASS_OLD_BUILDER").strip_edges()
	var old_script: Variant = load(old_path) if old_path != "" else null
	var old_rng := RandomNumberGenerator.new()
	var old_builder: Variant = null
	if old_script is GDScript:
		old_builder = (old_script as GDScript).new(BuildContext.new(old_rng, mats, null))
	else:
		print("G1 NOTE old builder not loaded (%s) – nur Vergleich mit einem pick()" % old_path)
	var roots: Array[Node] = []
	for type_name: String in VB.TYPES:
		for seed_value: int in [11, 4242, 987654]:
			rng.seed = seed_value
			var built: Dictionary = builder.build(type_name)
			var after := rng.state
			var ref := RandomNumberGenerator.new()
			ref.seed = seed_value
			ref.randi()   # = ein ctx.pick(models)
			if after != ref.state:
				_fail("%s seed %d: rng state %d != one pick %d" % [type_name, seed_value, after, ref.state])
			if old_builder != null:
				old_rng.seed = seed_value
				var old_built: Dictionary = old_builder.build(type_name)
				if old_rng.state != after:
					_fail("%s seed %d: rng state new %d != old %d" % [type_name, seed_value, after, old_rng.state])
				if int(old_built["model"]) != int(built["model"]):
					_fail("%s seed %d: model new %d != old %d" % [type_name, seed_value, built["model"], old_built["model"]])
				roots.append(old_built["node"])
			roots.append(built["node"])
			_check_built(type_name, built)
	print("G1 BUILD types=%d cars=%d old=%s" % [VB.TYPES.size(), roots.size(), old_builder != null])

	# --- 3. Aufräumen wie im Spiel (combat._exit_tree): Knoten frei, Vorräte leeren -----------------------------
	for node in roots:
		node.free()
	roots.clear()
	builder = null
	if old_builder != null:
		old_builder.release()   # statisch, über die Instanz gerufen: eigener Vorrat des alten Skripts
		old_builder = null
	VB.release()
	MeshFactory.release()
	print("G1 RELEASED")


func _check_built(type_name: String, built: Dictionary) -> void:
	var root: Node3D = built["node"]
	var model := int(built["model"])
	var body := root.get_node_or_null("Body") as MeshInstance3D
	var glass := root.get_node_or_null("BodyGlass") as MeshInstance3D
	var cabin := root.get_node_or_null("Cabin") as MeshInstance3D
	var want := int(TARGET.get(model, 0)) > 0 or int(TARGET_ROUND.get(model, 0)) > 0
	for key in ["cabin", "seats", "seat_scale", "scale", "round"]:
		if not built.has(key):
			_fail("%s: result without %s" % [type_name, key])
	if absf(float(built.get("scale", -1.0)) - VB.model_scale(model)) > 1e-6 			or absf(float(root.get_meta(VB.SCALE_META, -1.0)) - VB.model_scale(model)) > 1e-6:
		_fail("%s model %d: result/meta scale %s / %s" % [type_name, model, built.get("scale"), root.get_meta(VB.SCALE_META, null)])
	if body == null:
		_fail("%s: no Body" % type_name)
		return
	if not want:
		if glass != null or cabin != null or built["cabin"] != null or not (built["seats"] as Array).is_empty():
			_fail("%s model %d: glass parts on an opaque model" % [type_name, model])
		if body.visibility_range_begin != 0.0:
			_fail("%s model %d: Body range changed on an opaque model" % [type_name, model])
		return
	if glass == null or cabin == null or built["cabin"] != cabin:
		_fail("%s model %d: BodyGlass/Cabin missing" % [type_name, model])
		return
	if (built["seats"] as Array).size() != int(SEAT_COUNT[model]):
		_fail("%s model %d: result seats %d" % [type_name, model, (built["seats"] as Array).size()])
	if body.visibility_range_begin != VB.CABIN_RANGE or body.visibility_range_begin_margin != VB.CABIN_RANGE_MARGIN:
		_fail("%s: Body range %s" % [type_name, body.visibility_range_begin])
	if glass.visibility_parent != NodePath("../Body") or cabin.visibility_parent != NodePath("../Body"):
		_fail("%s: visibility_parent %s / %s" % [type_name, glass.visibility_parent, cabin.visibility_parent])
	if glass.position != body.position or glass.mesh == body.mesh:
		_fail("%s: BodyGlass position/mesh" % type_name)
	if cabin.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or cabin.material_override != null:
		_fail("%s: Cabin shadow/override" % type_name)
	var n := glass.mesh.get_surface_count()
	for i in n:
		if glass.get_surface_override_material(i) == null:
			_fail("%s: BodyGlass surface %d without material" % [type_name, i])
	var last := glass.get_surface_override_material(n - 1) as ShaderMaterial
	if last == null or last.shader != VB.CLEAR_GLASS_SHADER:
		_fail("%s: last BodyGlass surface is not clear glass" % type_name)
	var cab_mat := cabin.get_surface_override_material(0) as ShaderMaterial
	if cab_mat == null or cab_mat.shader != VB.CABIN_SHADER:
		_fail("%s: Cabin material" % type_name)
	# Kinder-Reihenfolge: Body, BodyGlass, Cabin vorn (vor _quiet_parts und vor allen Spielteilen)
	if root.get_child(0) != body or root.get_child(1) != glass or root.get_child(2) != cabin:
		_fail("%s: child order" % type_name)
	if bool(VB.TYPES[type_name].get("flyer", false)) and glass.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		_fail("%s: flyer BodyGlass casts shadow" % type_name)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		print("G1 DONE fails=%d" % _fails)
		quit()
	return false
