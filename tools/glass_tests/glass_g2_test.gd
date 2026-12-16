extends SceneTree
## glass_g2_test.gd – Kurztest der INSASSEN (car_occupants.gd), seit 2026-10-21 als echte, bewegliche Figuren-Rigs (Nutzer: „nicht
## einbacken, weil die köpfe sich im auto auch drehen und arme mit waffen aus dem auto gestreckt werden“). Ohne Spielszene:
##   1. humanoid_builder: build() nach der Teilung (roll_outfit + _build_body) würfelt und baut GENAU wie vorher (alle Rollen,
##      Mann/Frau, Techniker, mit/ohne Viertel-Neon) gegen die alte Kopie (GLASS_OLD_HUMANOID); build_from_look(rig["look"]) baut
##      dieselbe Figur ohne den Würfel zu bewegen; roll_look == Look von build_seeded; expect_look ersetzt nur das Ergebnis
##      (gleicher Würfelstand danach).
##   2. Sitzhaltung: Unterschenkel aus, Kopf ~0,75 über der Hüfte, Arm aus dem Fenster zeigt in die verlangte Richtung.
##   3. car_occupants an echten Wagen aus dem vehicle_builder mit Stellvertretern für Car/Agent: Verteilung der gedachten
##      Mitfahrer (Saat), gleiche Saat = gleiche Besetzung, Agenten auf [0, 1, 3, 2] und FEST (steigt einer aus, rückt keiner nach),
##      Klon = fremder Look, Bulli 2 Plätze, abgestellt leer, Rig = Look der Figur, Hüftgelenk auf dem Sitz, kein Schatten,
##      visibility_parent an Body, aim_arm (Waffe draußen, Mündung vor der Scheibe), seat_rig, window_viewers, Vorrat (gleicher
##      Look = dasselbe Rig), strip; kein Zug aus fremden Würfeln.
##   4. Kosten: Bau je Rig, Bewegung je Insasse und Bild (Skript), Knoten/Meshes je Rig.
## Aufruf (über den Sperr-Läufer):
##   GLASS_OLD_HUMANOID=<absoluter Pfad alter humanoid_builder.gd> python -I <scratchpad>/godot_run.py --timeout 600 -- \
##       --headless --path . --script res://tools/glass_tests/glass_g2_test.gd
## Ergebnis: „G2 FAIL …“ bei Fehlern, am Ende „G2 DONE fails=N“.

const Config = preload("res://scripts/config.gd")
const VB = preload("res://scripts/vehicles/vehicle_builder.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const CarOccupants = preload("res://scripts/vehicles/car_occupants.gd")

const ROLES := [Config.ROLE_CIVILIAN, Config.ROLE_PUNK, Config.ROLE_DOCTOR, Config.ROLE_POLICE, Config.ROLE_AGENT,
	Config.ROLE_SOLDIER, Config.ROLE_ZEALOT, Config.ROLE_PRIEST, Config.ROLE_RIVAL_AGENT, Config.ROLE_HOSTESS,
	HumanoidBuilder.LOOK_TECHNICIAN]
const SEEDS_PER := 8

var _fails := 0
var _frames := 0


## Stellvertreter für traffic.Car (nur die Felder, die car_occupants liest)
class FakeCar:
	var node: Node3D
	var type_name := "sedan"
	var occupants: Array = []
	var driver = null
	var parked := false
	var park_on_arrive := false
	var at_curb := false
	var flyer := false


## Stellvertreter für eine Figur (Agent/Passant)
class FakePerson:
	var rig := {}
	var is_dead := false
	var mods := {}
	var clone_role := ""
	var role := ""
	var in_vehicle = null
	var weapon_name := ""


func _initialize() -> void:
	pass   # erst im ersten Bild: dann hängt root im Baum (globale Lagen, _enter_tree der Knoten)


func _fail(msg: String) -> void:
	_fails += 1
	print("G2 FAIL ", msg)


func _run() -> void:
	CarOccupants.builds_per_frame = 999   # im Test läuft alles in einem Bild
	var lib_rng := RandomNumberGenerator.new()
	lib_rng.seed = 7
	var mats := MaterialLibrary.new(lib_rng)
	_check_humanoids(mats)
	_check_pose(mats)
	_check_occupants(mats)
	CarOccupants.release()
	VB.release()
	MeshFactory.release()
	print("G2 RELEASED")


# --- 1. humanoid_builder: gleiche Würfe, build_from_look, roll_look, expect_look --------------------------------------------

func _check_humanoids(mats: MaterialLibrary) -> void:
	var rng := RandomNumberGenerator.new()
	var ctx := BuildContext.new(rng, mats, null)
	var builder := HumanoidBuilder.new(ctx)
	var old_path := OS.get_environment("GLASS_OLD_HUMANOID").strip_edges()
	var old_script: Variant = load(old_path) if old_path != "" else null
	var old_rng := RandomNumberGenerator.new()
	var old_ctx := BuildContext.new(old_rng, mats, null)
	var old_builder: Variant = (old_script as GDScript).new(old_ctx) if old_script is GDScript else null
	if old_builder == null:
		print("G2 NOTE old humanoid builder not loaded (%s) – comparison skipped" % old_path)
	var district := {"neon": [Color(1.0, 0.2, 0.6), Color(0.2, 1.0, 0.9), Color(1.0, 0.7, 0.1)]}
	var holder := Node3D.new()
	root.add_child(holder)
	var compared := 0
	var same := 0
	var twins := 0
	for role: String in ROLES:
		for female: bool in [false, true]:
			for k in SEEDS_PER:
				var seed_value := 1000 + k * 7919 + ROLES.find(role) * 104729 + (1 if female else 0)
				var use_district := k % 3 == 1
				var a := Node3D.new()
				holder.add_child(a)
				rng.seed = seed_value
				ctx.district = district if use_district else {}
				var rig_new: Dictionary = builder.build(a, 1.75, role, female)
				var state_new := rng.state
				var fp_new := _fingerprint(a)
				if old_builder != null:
					var b := Node3D.new()
					holder.add_child(b)
					old_rng.seed = seed_value
					old_ctx.district = district if use_district else {}
					var rig_old: Dictionary = old_builder.build(b, 1.75, role, female)
					compared += 1
					if old_rng.state != state_new:
						_fail("%s f=%s seed %d: rng state new %d != old %d" % [role, female, seed_value, state_new, old_rng.state])
					elif fp_new != _fingerprint(b):
						_fail("%s f=%s seed %d: figure differs" % [role, female, seed_value])
					elif absf(float(rig_old["phase"]) - float(rig_new["phase"])) > 1e-6:
						_fail("%s f=%s seed %d: phase differs" % [role, female, seed_value])
					else:
						same += 1
					b.free()
				# Zwilling aus dem Look: dieselbe Figur, der Würfel bleibt stehen
				var c := Node3D.new()
				holder.add_child(c)
				var before := rng.state
				builder.build_from_look(c, rig_new["look"])
				if rng.state != before:
					_fail("build_from_look moved the rng (%s)" % role)
				elif _fingerprint(c) != fp_new:
					_fail("twin differs from the figure (%s f=%s seed %d)" % [role, female, seed_value])
				else:
					twins += 1
				c.free()
				a.free()
	print("G2 HUMANOID compared=%d identical=%d twins_identical=%d of %d" % [compared, same, twins, ROLES.size() * 2 * SEEDS_PER])
	# build_seeded -> rig["look"] == roll_look (gleiche Kennung), Stadtwürfel unberührt
	var looks := 0
	for role: String in ROLES:
		for k in SEEDS_PER:
			var seed_text := "occ|test|%s|%d" % [role, k]
			rng.seed = 99
			rng.randi()
			var before := rng.state
			var c := Node3D.new()
			holder.add_child(c)
			var body: Dictionary = builder.build_seeded(c, role, seed_text)
			if rng.state != before:
				_fail("build_seeded moved the city rng (%s)" % role)
			var built_look: Dictionary = (body["rig"] as Dictionary).get("look", {})
			var rolled := HumanoidBuilder.roll_look(role, seed_text)
			if not _same_look(built_look, rolled):
				_fail("roll_look != built look: %s %s" % [role, seed_text])
			else:
				looks += 1
			c.free()
	print("G2 ROLL_LOOK identical=%d of %d" % [looks, ROLES.size() * SEEDS_PER])
	# expect_look: der nächste Polizist trägt den abgelegten Look, der Würfel steht danach wie ohne
	var want := HumanoidBuilder.roll_look(Config.ROLE_POLICE, "expect|1")
	rng.seed = 555
	var d1 := Node3D.new()
	holder.add_child(d1)
	var plain: Dictionary = builder.build(d1, 1.8, Config.ROLE_POLICE, false)
	var state_plain := rng.state
	rng.seed = 555
	HumanoidBuilder.expect_look(want)
	var d2 := Node3D.new()
	holder.add_child(d2)
	var coupled: Dictionary = builder.build(d2, 1.8, Config.ROLE_POLICE, false)
	if rng.state != state_plain:
		_fail("expect_look changed the rng sequence")
	var got_look: Dictionary = coupled["look"]
	if (got_look["skin"] as Color) != (want["skin"] as Color) or (plain["look"]["skin"] as Color) == (want["skin"] as Color):
		_fail("expect_look not applied (skin %s want %s plain %s)" % [got_look["skin"], want["skin"], plain["look"]["skin"]])
	var d3 := Node3D.new()
	holder.add_child(d3)
	var next: Dictionary = builder.build(d3, 1.8, Config.ROLE_POLICE, false)
	if (next["look"]["skin"] as Color) == (want["skin"] as Color):
		_fail("expect_look used twice")
	HumanoidBuilder.clear_expected()
	print("G2 EXPECT_LOOK ok=%s" % [(got_look["skin"] as Color) == (want["skin"] as Color)])
	holder.free()


## Fingerabdruck einer gebauten Figur: je Mesh-Knoten (Baumreihenfolge) Mesh-Hülle, Lage, Maßstab, Farben der Materialien
func _fingerprint(node: Node) -> String:
	var parts := PackedStringArray()
	_collect(node, parts, Transform3D.IDENTITY)
	return "|".join(parts)


func _collect(node: Node, parts: PackedStringArray, xf: Transform3D) -> void:
	var here := xf
	if node is Node3D and node.get_parent() != null:
		here = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var text := "%s %s %s" % [mi.mesh.get_aabb() if mi.mesh != null else AABB(), here.origin.snapped(Vector3.ONE * 0.0001), mi.visible]
		var n := mi.mesh.get_surface_count() if mi.mesh != null else 0
		for i in maxi(n, 1):
			var mat: Material = mi.material_override
			if mat == null and i < n:
				mat = mi.get_surface_override_material(i)
				if mat == null:
					mat = mi.mesh.surface_get_material(i)
			text += " /" + _mat_text(mat)
		parts.append(text)
	for child in node.get_children():
		_collect(child, parts, here)


## Farben und Zahlen eines Materials (keine Texturen: deren Kennung ist je Bau neu)
func _mat_text(mat: Material) -> String:
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		return "S %s %s %.3f %.3f %.3f %s" % [m.albedo_color, m.emission, m.emission_energy_multiplier, m.roughness, m.metallic,
			m.cull_mode]
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		var out := "H %s" % [sm.shader.resource_path if sm.shader != null else ""]
		if sm.shader != null:
			for u: Dictionary in sm.shader.get_shader_uniform_list():
				var v: Variant = sm.get_shader_parameter(u["name"])
				if v is Color or v is float or v is int or v is Vector2 or v is Vector3 or v is Vector4 or v is bool:
					out += " %s=%s" % [u["name"], v]
		return out
	return "-" if mat == null else mat.get_class()


func _same_look(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		print("G2 NOTE look sizes %d vs %d: %s / %s" % [a.size(), b.size(), a.keys(), b.keys()])
		return false
	for key in a:
		if not b.has(key) or typeof(a[key]) != typeof(b[key]) or a[key] != b[key]:
			print("G2 NOTE look key %s: %s vs %s" % [key, a.get(key), b.get(key)])
			return false
	return true


# --- 2. Sitzhaltung und Arm ----------------------------------------------------------------------------------------------

func _check_pose(mats: MaterialLibrary) -> void:
	var ctx := BuildContext.new(RandomNumberGenerator.new(), mats, null)
	var builder := HumanoidBuilder.new(ctx)
	var holder := Node3D.new()
	root.add_child(holder)
	var lines := PackedStringArray()
	for role: String in ROLES:
		var look := HumanoidBuilder.roll_look(role, "pose|" + role)
		var body := Node3D.new()
		holder.add_child(body)
		var rig: Dictionary = builder.build_from_look(body, look)
		var s := float(look["height"]) / 1.8
		HumanoidBuilder.pose_seated(rig, s)
		for knee: Node3D in rig["knees"]:
			if knee.visible:
				_fail("%s: lower leg visible while seated" % role)
		var hip_y := HumanoidBuilder.HIP_Y * s
		var head_y := ((rig["head"] as Node3D).global_transform * (Vector3(0.0, HumanoidBuilder.HEAD_Y - HumanoidBuilder.NECK_Y, 0.0)
			* s)).y - hip_y
		var hand := (rig["elbows"][1] as Node3D).global_transform * (Vector3(0.0, -0.34, 0.0) * s)
		lines.append("%s head=%.2f hand=(%.2f,%.2f,%.2f)" % [role, head_y / s, hand.x, hand.y - hip_y, hand.z])
		if absf(head_y / s - 0.75) > 0.06:
			_fail("%s: head %.2f above the hip (want ~0.75)" % [role, head_y / s])
		if hand.z > -0.15 or hand.y - hip_y < -0.05 or hand.y - hip_y > 0.3:
			_fail("%s: hand not on the knee %s" % [role, hand])
		# Arm aus dem Fenster: rechts, leicht nach vorn und unten
		var want := Vector3(1.0, -0.2, -0.3).normalized()
		var upper := rig["upper"] as Node3D
		HumanoidBuilder.pose_arm_toward(rig, 1, upper.basis.inverse() * want, 1.0)
		var elbow := rig["elbows"][1] as Node3D
		var fore := -(elbow.global_transform.basis.y.normalized())
		var shoulder := (rig["arms"][1] as Node3D).global_transform.basis
		var gun_up := -(elbow.global_transform.basis.z.normalized())
		if fore.dot(want) < 0.995 or (-shoulder.y.normalized()).dot(want) < 0.995:
			_fail("%s: arm points %s, want %s" % [role, fore, want])
		if gun_up.y < 0.5:
			_fail("%s: weapon not upright (%s)" % [role, gun_up])
		HumanoidBuilder.pose_arm_toward(rig, 1, Vector3.ZERO, 0.0)
		var back := (rig["elbows"][1] as Node3D).global_transform * (Vector3(0.0, -0.34, 0.0) * s)
		if back.distance_to(hand) > 0.002:
			_fail("%s: arm not back on the knee (%.3f m)" % [role, back.distance_to(hand)])
		body.free()
	print("G2 POSE %s" % " | ".join(lines))
	holder.free()


# --- 3. car_occupants an echten Wagen ------------------------------------------------------------------------------------

func _check_occupants(mats: MaterialLibrary) -> void:
	var rng := RandomNumberGenerator.new()
	var ctx := BuildContext.new(rng, mats, null)
	var vb := VB.new(ctx)
	var humanoids := HumanoidBuilder.new(ctx)
	var occ: Node = CarOccupants.new()
	root.add_child(occ)   # ohne setup: kein Verkehr, keine Polizei – nur die Besetzungsregeln
	occ.set("_mats", mats)
	occ.set("_humanoids", HumanoidBuilder.new(BuildContext.new(RandomNumberGenerator.new(), mats, null)))
	var world := Node3D.new()
	root.add_child(world)
	var fixed := RandomNumberGenerator.new()
	fixed.seed = 4711
	fixed.randi()
	var fixed_state := fixed.state

	# a) Fließender Verkehr: Verteilung über 300 Limousinen (nur gezählt: passenger_count), gleiche Saat = gleiche Besetzung
	var counts := [0, 0, 0, 0, 0]
	var n_cars := 300
	var probe: Dictionary = vb.build("sedan")
	var probe_node: Node3D = probe["node"]
	world.add_child(probe_node)
	var probe_car := FakeCar.new()
	probe_car.node = probe_node
	for i in n_cars:
		probe_node.name = "Car_sedan_%d" % i
		counts[clampi(CarOccupants.passenger_count(probe_car), 0, 4)] += 1
	print("G2 SEDAN share 0..4 = %s (Soll ~ %s)" % [counts, CarOccupants.SHARE["sedan"]])
	if counts[0] < n_cars * 0.2 or counts[0] > n_cars * 0.4 or counts[1] < n_cars * 0.3 or counts[1] > n_cars * 0.5:
		_fail("sedan share off: %s" % [counts])
	# echte Rigs für eine Limousine mit 2 Mitfahrern, zweimal mit gleichem Namen -> gleiche Plätze, gleiche Looks
	var two := ""
	for i in n_cars:
		probe_node.name = "Car_sedan_%d" % i
		if CarOccupants.passenger_count(probe_car) == 2:
			two = probe_node.name
			break
	probe_node.free()
	var sample: FakeCar = null
	var sig_a := ""
	var world2 := Node3D.new()   # zweiter Wagen gleichen Namens unter eigenem Elternknoten (Godot benennt Geschwister sonst um)
	root.add_child(world2)
	for round_i in 2:
		rng.seed = 5
		var built: Dictionary = vb.build("sedan")
		var car := FakeCar.new()
		car.node = built["node"]
		car.node.name = two
		(world if round_i == 0 else world2).add_child(car.node)
		_upd(occ, car)
		var shown := _shown(car.node)
		var sig := "%s %s" % [shown, _roles(car.node)]
		if round_i == 0:
			sig_a = sig
			sample = car
			if shown.size() != 2:
				_fail("seeded sedan %s shows %s (want 2 occupants)" % [two, shown])
		else:
			if sig != sig_a:
				_fail("same seed, different occupants: %s vs %s" % [sig, sig_a])
			_strip_and_free(occ, car)
	world2.free()
	print("G2 SEDAN %s occupants %s" % [two, sig_a])

	# b) Rig: Look des Platzes, Hüftgelenk auf dem Sitz, kein Schatten, visibility_parent an Body
	if sample != null:
		var seats: Array = (sample.node.get_node("Cabin") as Node3D).get_meta(CarOccupants.SEATS_META)
		for seat in _shown(sample.node):
			var rig_root := CarOccupants.seat_rig(sample.node, seat)
			if rig_root == null:
				_fail("seat_rig(%d) null" % seat)
				continue
			var occ_obj = (occ.get("_occ_of") as Dictionary).get(rig_root.get_instance_id())
			var hip := (occ_obj.rig["legs"][0] as Node3D).global_position
			var at: Vector3 = sample.node.global_transform * (seats[seat] as Vector3)
			if absf(hip.y - at.y) > 0.005 or absf(hip.z - at.z) > 0.01:
				_fail("seat %d: hip %s, seat %s" % [seat, hip, at])
			var meshes: Array = occ_obj.meshes
			for mi: MeshInstance3D in meshes:
				if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					_fail("rig mesh casts shadows")
					break
				if mi.visibility_parent.is_empty() or mi.get_node_or_null(mi.visibility_parent) != sample.node.get_node("Body"):
					_fail("rig mesh visibility_parent %s" % mi.visibility_parent)
					break

	# c) Agenten: 4 im Wagen -> Plätze 0, 1, 3, 2; steigt Agent 0 aus, bleiben die anderen sitzen; Klon trägt fremden Look
	rng.seed = 21
	var built4: Dictionary = vb.build("sedan")
	var car4 := FakeCar.new()
	car4.node = built4["node"]
	car4.node.name = "Car_sedan_agents"
	world.add_child(car4.node)
	var agents: Array = []
	for i in 4:
		var body := Node3D.new()
		world.add_child(body)
		var p := FakePerson.new()
		p.role = Config.ROLE_AGENT
		p.rig = humanoids.build(body, 1.8, Config.ROLE_AGENT, false)
		p.rig = {"look": p.rig["look"]}
		agents.append(p)
		body.free()
	car4.occupants = agents.duplicate()
	_upd(occ, car4)
	if _shown(car4.node) != [0, 1, 2, 3]:
		_fail("4 agents shown on %s" % [_shown(car4.node)])
	var seat_of := {}
	for seat in 4:
		var r := CarOccupants.seat_rig(car4.node, seat)
		var o = (occ.get("_occ_of") as Dictionary).get(r.get_instance_id()) if r != null else null
		if o == null or not is_same(o.person, agents[[0, 1, 3, 2].find(seat)]):
			_fail("agent seat %d holds the wrong agent" % seat)
		if o != null:
			seat_of[seat] = o
	car4.occupants = [agents[1], agents[2], agents[3]]   # Agent 0 steigt aus
	_upd(occ, car4)
	if _shown(car4.node) != [1, 2, 3]:
		_fail("after agent 0 left: %s (want [1, 2, 3])" % [_shown(car4.node)])
	elif CarOccupants.seat_rig(car4.node, 1) == null or not is_same((occ.get("_occ_of") as Dictionary).get(
			CarOccupants.seat_rig(car4.node, 1).get_instance_id()), seat_of.get(1)):
		_fail("agent 1 changed rig/seat after agent 0 left")
	car4.occupants = [agents[1], agents[2], agents[3], agents[0]]   # wieder ein: auf seinen alten Platz
	_upd(occ, car4)
	if _shown(car4.node) != [0, 1, 2, 3]:
		_fail("agent 0 back: %s" % [_shown(car4.node)])
	# Klon: Agent 1 trägt einen Punk-Körper (Rig-Look kopiert)
	var punk_body := Node3D.new()
	world.add_child(punk_body)
	var punk_rig: Dictionary = humanoids.build(punk_body, 1.75, Config.ROLE_PUNK, false)
	punk_body.free()
	(agents[1] as FakePerson).rig = {"look": (punk_rig["look"] as Dictionary).duplicate(true)}
	(agents[1] as FakePerson).clone_role = Config.ROLE_PUNK
	_upd(occ, car4)
	var clone_root := CarOccupants.seat_rig(car4.node, 1)
	var clone_occ = (occ.get("_occ_of") as Dictionary).get(clone_root.get_instance_id()) if clone_root != null else null
	if clone_occ == null or String(clone_occ.look.get("role")) != Config.ROLE_PUNK:
		_fail("clone look not punk")

	# d) aim_arm: Platz 0 (links) streckt den Arm mit der Uzi aus dem Fenster nach links vorn
	var target: Vector3 = car4.node.global_transform * Vector3(-12.0, 0.5, -6.0)
	var o0 = (occ.get("_occ_of") as Dictionary).get(CarOccupants.seat_rig(car4.node, 0).get_instance_id())
	var shoulder0: Vector3 = (o0.rig["arms"][0] as Node3D).global_position
	var mount := CarOccupants.muzzle_point(car4.node, 0)
	CarOccupants.aim_arm(car4.node, 0, target, true)
	occ.call("_pose_aim", o0, 1.0)   # ganz ausfahren (im Test läuft keine Zeit)
	var muzzle := CarOccupants.muzzle_point(car4.node, 0)
	var local_m: Vector3 = car4.node.global_transform.affine_inverse() * muzzle
	var half_w := float(VB.TYPES["sedan"]["width"]) * 0.5
	var to_t := (target - shoulder0).normalized()
	var to_m := (muzzle - shoulder0).normalized()
	print("G2 AIM mount=%s muzzle_local=%s half_width=%.2f gun=%s dir_dot=%.3f" % [car4.node.global_transform.affine_inverse() * mount,
		local_m, half_w, o0.gun_id, to_t.dot(to_m)])
	if o0.gun == null or not o0.gun.visible or o0.gun_id != "uzi":
		_fail("no visible uzi in the hand")
	if local_m.x > -half_w + 0.2:
		_fail("muzzle not outside the left window (local %s)" % local_m)
	if to_t.dot(to_m) < 0.97:
		_fail("arm does not point at the target (dot %.3f)" % to_t.dot(to_m))
	var viewers := CarOccupants.window_viewers()
	var mine := 0
	for v: Dictionary in viewers:
		if v["root"] == car4.node:
			mine += 1
			if not (v["head"] is Node3D) or v["faction"] == "":
				_fail("viewer entry incomplete %s" % v)
	if mine != 4:
		_fail("window_viewers for the agent car: %d (want 4)" % mine)
	CarOccupants.aim_arm(car4.node, 0, target, false)
	occ.call("_pose_aim", o0, 1.0)
	if o0.gun.visible or o0.arm_i != -1:
		_fail("arm/gun not back after aim off")

	# e) Bulli: nur zwei Kabinenplätze; Streife ohne PoliceCrews: 1, abgestellt 0
	for spec: Array in [["van", 2, 0], ["police", 1, 0]]:
		rng.seed = 33
		var vb_built: Dictionary = vb.build(String(spec[0]))
		var v := FakeCar.new()
		v.type_name = String(spec[0])
		v.node = vb_built["node"]
		v.node.name = "Car_%s_x" % spec[0]
		world.add_child(v.node)
		_upd(occ, v)
		var moving := _shown(v.node).size()
		var police_role := _roles(v.node)
		v.parked = true
		_upd(occ, v)
		var parked := _shown(v.node).size()
		print("G2 %s crew moving=%d parked=%d seats=%d roles=%s" % [spec[0], moving, parked,
			((v.node.get_node("Cabin") as Node3D).get_meta(CarOccupants.SEATS_META) as Array).size(), police_role])
		if moving != int(spec[1]) or parked != int(spec[2]):
			_fail("%s crew moving %d parked %d" % [spec[0], moving, parked])
		_strip_and_free(occ, v)

	# f) Vorrat: Wagen weg aus der Reichweite -> Rigs in den Vorrat; derselbe Look kommt wieder -> dasselbe Rig, nichts gebaut
	var st_built := int((occ.get("stats") as Dictionary)["built"])
	var first_root := CarOccupants.seat_rig(car4.node, 2)
	var occ_state: Dictionary = occ.get("_state")
	occ.call("_empty_state", occ_state[car4.node.get_instance_id()])
	if not _shown(car4.node).is_empty():
		_fail("rigs left after _empty_state")
	_upd(occ, car4)
	var again_root := CarOccupants.seat_rig(car4.node, 2)
	print("G2 POOL built_before=%d built_after=%d same_rig=%s stats=%s" % [st_built, int((occ.get("stats") as Dictionary)["built"]),
		again_root == first_root, occ.get("stats")])
	if int((occ.get("stats") as Dictionary)["built"]) != st_built or again_root != first_root:
		_fail("pool did not reuse the rigs")

	# g) Kosten: Bau je Rig, Bewegung je Insasse (Skript), Meshes je Rig
	var o_any = (occ.get("_occ_of") as Dictionary).values()[0]
	var anim: Array = occ.get("_animated")
	anim.clear()
	for o in (occ.get("_occ_of") as Dictionary).values():
		anim.append(o)
	var t0 := Time.get_ticks_usec()
	for k in 200:
		occ.call("_animate", 1.0 / 60.0)
	var per_occ := float(Time.get_ticks_usec() - t0) / 200.0 / maxf(anim.size(), 1.0)
	var st: Dictionary = occ.get("stats")
	var visible_meshes := 0
	for mi: MeshInstance3D in o_any.meshes:
		if mi.is_visible_in_tree():
			visible_meshes += 1
	print("G2 COST build_ms_per_rig=%.2f anim_us_per_occupant=%.1f rigs=%d meshes_per_rig=%d visible=%d" % [
		float(st["build_us"]) / maxf(float(st["built"]), 1.0) / 1000.0, per_occ, anim.size(), o_any.meshes.size(), visible_meshes])
	anim.clear()

	# h) strip: Rigs weg, Kabine aus, danach keine neuen
	CarOccupants.strip(car4.node)
	if not _shown(car4.node).is_empty() or (car4.node.get_node("Cabin") as Node3D).visible:
		_fail("strip left rigs/cabin")
	_upd(occ, car4)
	if not _shown(car4.node).is_empty():
		_fail("rigs after strip")

	if fixed.state != fixed_state:
		_fail("foreign rng moved")
	print("G2 OCC stats %s inst=%s" % [occ.get("stats"), CarOccupants.instance() == occ])
	if sample != null:
		_strip_and_free(occ, sample)
	occ.free()
	world.free()


## Einmal besetzen, ohne Bildbudget (im Test läuft alles in einem Bild – der Bau neuer Rigs würde sonst aufs nächste warten)
func _upd(occ: Node, car) -> void:
	CarOccupants._built_frame = -999
	occ.call("_update", car, false)


func _strip_and_free(_occ: Node, car) -> void:
	CarOccupants.strip(car.node)
	car.node.free()


## Plätze mit Rig (sortiert)
func _shown(node: Node3D) -> Array:
	var out: Array = []
	for child in node.get_children():
		if String(child.name).begins_with(CarOccupants.OCC_PREFIX) and (child as Node3D).visible and not child.is_queued_for_deletion():
			out.append(String(child.name).trim_prefix(CarOccupants.OCC_PREFIX).to_int())
	out.sort()
	return out


## Rollen der Insassen (Platzreihenfolge)
func _roles(node: Node3D) -> String:
	var occ := CarOccupants.instance()
	var out := PackedStringArray()
	for seat in _shown(node):
		var r := CarOccupants.seat_rig(node, seat)
		var o = (occ.get("_occ_of") as Dictionary).get(r.get_instance_id()) if r != null and occ != null else null
		out.append("%d:%s" % [seat, String(o.look.get("role", "?")) if o != null else "?"])
	return " ".join(out)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_run()
	if _frames == 6:
		print("G2 DONE fails=%d" % _fails)
		quit()
	return false
