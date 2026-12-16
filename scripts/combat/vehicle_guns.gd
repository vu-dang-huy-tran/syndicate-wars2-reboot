extends RefCounted
## vehicle_guns.gd – FENSTERWAFFEN DER POLIZEIFAHRZEUGE (Bauplan fw_plan.md W1 mit §8, Paket V4 „fahrzeug-gesamtbau-2“).
## Nutzer 2026-10-21: „sind 4 polizisten im flugauto, gucken auch 4 waffen aus jedem fenster. sie können nur schießen wenn die
## sicht frei ist“ – „van sitzen vlt 8 aber nur zwei haben vorne fenster zum schießen“ – „standard waffen von polizei nur noch uzi“
## – „nicht einbacken, weil die köpfe sich im auto auch drehen und arme mit waffen aus dem auto gestreckt werden“.
##
## WAS: je Fahrzeug ein Rack mit einer Halterung je Fensterplatz (MOUNTS: Streife/Flugstreife 4, Bulli NUR die zwei vorderen
## Kabinenfenster). Sichtbar ist je Beamtem drinnen genau ein Lauf an SEINEM Fenster (Plätze 0 … n−1, wie car_occupants sie
## belegt: 0 vorn links, 1 vorn rechts, 2 hinten rechts, 3 hinten links). Ausgefahren nur im Gefecht und HOLD Sekunden danach.
## HALTEN: Die Waffe hält der sitzende Insasse selbst – CarOccupants.aim_arm(root, Platz, Punkt, true) streckt seinen echten Arm
## mit der Uzi aus dem Fenster und dreht den Kopf (Vertrag V2, nur dynamisch angesprochen). Hier wird nur die Richtung geführt
## (Bogen ARC um die Fensternormale, TURN_RATE), die Mündung kommt dann aus CarOccupants.muzzle_point. Gibt es für einen Platz
## (noch) kein Rig – car_occupants fehlt, Wagen außerhalb der Kabinen-Sichtweite –, zeigt ein gebackener Ersatzlauf (Uzi mit
## Ärmel und Handschuh, EIN MeshInstance3D) dieselbe Richtung.
## SICHT JE MÜNDUNG (Pflicht, Nutzer: „nur schießen wenn die sicht frei ist“): clear_line prüft erst den EIGENEN Rumpf analytisch
## (CORE, Fahrzeuge haben keinen Physikkörper), dann EINEN Strahl gegen die Welt (Maske vom Aufrufer, eigene Kollisionskörper
## ausgenommen). Je Rack alle LOS_TICK (versetzt nach instance_id), sofort bei Zielwechsel, stadtweit höchstens RAYS_PER_FRAME
## Strahlen je Bild; ein Ergebnis älter als LOS_TTL gilt als gesperrt. Außerhalb des Bogens: gesperrt ohne Strahl.
## WER SCHIESST: shooters(cap) = sichtbar ∧ im Bogen ∧ Sicht frei ∧ ausgerichtet, nach Winkel sortiert, höchstens cap
## (police_crews.shooters_inside). Der Takt bleibt je FAHRZEUG (Schaden je Sekunde wie vorher), die Mündung wandert reihum.
## SICHTKEGEL DER INSASSEN (Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): crew_sees fragt vision.gd
## (window_viewers_of / window_in_cone / window_frame_ok, Paket V6, dynamisch) – Zielsuche aus dem Fahrzeug nur im Kegel eines
## Insassen am Fenster; Plätze ohne Rig über CarOccupants.virtual_eyes (gleicher Blick, unabhängig von der Kamera); -1 = keine
## Insassendaten (alter Weg: rundum).
## KOSTEN: kein Würfel (kein _ctx.rng, kein randf), Wackeln nach Zeit und Platz. Ein Ersatz-Mesh je Waffenart (gebacken), Knoten
## nur bei Bedarf und dann nur umgeschaltet. Eingefahrene Racks ohne Ziel kosten einen Vergleich.
## DEBUG: SW2_GUN_DEBUG=1 zeichnet je Sichtprüfung die Linien (grün frei, rot Welt, gelb eigener Rumpf, grau außerhalb des Bogens)
## und druckt „GUN_DEBUG …“ bei jeder Änderung.
## release() aus police_drones._exit_tree und npc_combat._exit_tree (statische Vorräte, sonst Leck-Meldungen).

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")

const OCCUPANTS_PATH := "res://scripts/vehicles/car_occupants.gd"
## Fensterwaffe ALLER Polizeifahrzeuge (Nutzer: „standard waffen von polizei nur noch uzi“)
const WEAPON := "uzi"

## Modellmaßstab der Typen (scale_plan: Streife/Flugstreife #08 × 1,30, Bulli #09 × 1,0) – aus vehicle_builder.TYPES, damit
## Halterungen und Rumpf mitwachsen, wenn sich dort etwas ändert (Original #08: 4,60 m, #09: 4,81 m).
const K_POLICE: float = VehicleBuilder.TYPES["police"]["length"] / 4.60
const K_VAN: float = VehicleBuilder.TYPES["van"]["length"] / 4.81

## Halterung = Griff der Waffe (Ursprung des Waffenmodells) im Fahrzeugraum (Streife/Bulli: car.node, Flugstreife: „Hull“;
## Grundfläche mittig, Unterkante y = 0, Nase −Z, rechts +X), out = Fensternormale. Reihenfolge = Sitzplätze. Streife: Sitze
## (±0,34; 0,04; −0,15/1,00) × k (vehicle_builder.CABIN_SEATS), Griff knapp vor der Seitenscheibe – der Arm des Sitzenden reicht
## von der Schulter (~±0,64) hinaus. Bulli: nur die zwei Kabinenfenster (Sitz ±0,48; 0,92; −1,55), die übrigen sechs Plätze im
## Kasten haben kein Fenster (Nutzer: „nur zwei haben vorne fenster zum schießen“).
const MOUNTS := {
	"car": [
		{"pos": Vector3(-0.78, 0.48, -0.15) * K_POLICE, "out": Vector3.LEFT},    # 0 vorn links
		{"pos": Vector3(0.78, 0.48, -0.15) * K_POLICE, "out": Vector3.RIGHT},    # 1 vorn rechts
		{"pos": Vector3(0.73, 0.46, 1.00) * K_POLICE, "out": Vector3.RIGHT},     # 2 hinten rechts
		{"pos": Vector3(-0.73, 0.46, 1.00) * K_POLICE, "out": Vector3.LEFT},     # 3 hinten links
	],
	"van": [
		{"pos": Vector3(-0.97, 1.50, -1.55) * K_VAN, "out": Vector3.LEFT},       # 0 Kabine links
		{"pos": Vector3(0.97, 1.50, -1.55) * K_VAN, "out": Vector3.RIGHT},       # 1 Kabine rechts
	],
}
## Schwenkbereich je Art: halber Winkel um die Fensternormale (Grad), Neigung min/max (Grad). Flugstreife: aus 5,8 m steil nach
## unten.
const ARC := {
	"car": Vector3(75.0, -50.0, 55.0),
	"flyer": Vector3(75.0, -80.0, 40.0),
	"van": Vector3(70.0, -45.0, 55.0),
}
## Eigener Rumpf für die Sichtprüfung (analytisch, Fahrzeugraum wie MOUNTS). Streife: Haube + Unterteil, Bulli: Kasten + Kabine.
const CORE := {
	"car": [AABB(Vector3(-0.62, 0.40, -1.00) * K_POLICE, Vector3(1.24, 0.38, 2.45) * K_POLICE),
		AABB(Vector3(-0.90, 0.02, -1.40) * K_POLICE, Vector3(1.80, 0.38, 3.00) * K_POLICE)],
	"van": [AABB(Vector3(-1.30, 0.15, -0.70) * K_VAN, Vector3(2.60, 2.10, 3.08) * K_VAN),
		AABB(Vector3(-1.00, 0.30, -2.25) * K_VAN, Vector3(2.00, 1.65, 1.55) * K_VAN)],
}

const GUN_SCALE := 1.0
const HOLD := 4.0                  # ohne Ziel noch so lange draußen (Hauptsitzung §8.2)
const EXTEND_TIME := 0.3           # Aus- bzw. Einfahren
const TURN_RATE := 7.0             # rad/s
const AIM_TOLERANCE := 0.21        # rad (12°): ausgerichtet
const LOS_TICK := 0.25
const LOS_TTL := 0.6
const RAYS_PER_FRAME := 16         # stadtweit
const LOS_MARGIN := 0.3            # Strahl endet so weit vor dem Ziel (es soll ihn nicht selbst sperren)
const REST_YAW := 25.0             # Ruhelage: so weit zur Nase gedreht (Grad) ...
const REST_PITCH := -12.0          # ... und so weit gesenkt
const RIG_CHECK := 0.5             # so oft wird nach dem Rig des Platzes gefragt
const AIM_REACH := 6.0             # Zielpunkt fürs Rig: so weit entlang der geführten Richtung (mindestens)
## aim_arm nur bei Änderung: Richtung um mehr als ARM_RESEND_ANGLE (rad) gedreht oder ARM_RESEND_TIME vergangen (car_occupants
## führt den Arm selbst zu Ende – je Bild aufrufen wäre erlaubt, kostet bei 4 Läufen × 60 Bildern aber unnötig Aufrufe)
const ARM_RESEND_ANGLE := 0.03
const ARM_RESEND_TIME := 0.2
const MUZZLE_TRUST := 2.5          # Rig-Mündung weiter als das von der Halterung: nicht glauben (Ersatzmündung)
const SHOW_ALWAYS := false         # true: Läufe immer draußen (Frage §7.1 – Nutzer: nur im Gefecht)
const VIEW_RANGE := 90.0           # Ersatzlauf: Sichtweite (visibility_range_end)
const SLEEVE_COLOR := Color(0.27, 0.08, 0.45)   # Polizeimantel (humanoid_builder)
const GLOVE_COLOR := Color(0.05, 0.05, 0.06)
const DEBUG_LINE_LEN := 30.0

## Sichtprüfung: 0 frei, 1 eigener Rumpf, 2 Welt (bzw. außerhalb des Bogens/unbekannt)
enum { LOS_FREE, LOS_OWN, LOS_WORLD }

static var _shared: Shared = null


## Gemeinsamer Zustand (statische Felder sind aus inneren Klassen nicht erreichbar – darum ein Objekt).
class Shared:
	var stats := {"racks": 0, "rays": 0, "rays_max_frame": 0, "free": 0, "blocked_own": 0, "blocked_world": 0,
		"out_of_arc": 0, "throttled": 0, "rig_calls": 0, "rig_seats": 0, "fallback_guns": 0, "start_inside": 0}
	var meshes := {}             # Waffe -> ArrayMesh (Ersatzlauf mit Ärmel)
	var occ: Script = null
	var occ_state := 0           # 0 ungeprüft, 1 car_occupants mit Vertrag, 2 ohne
	var occ_has := {}
	var vis_has := {}
	var debug := OS.get_environment("SW2_GUN_DEBUG") == "1"
	var ray_frame := -1
	var rays_frame := 0
	var query := PhysicsRayQueryParameters3D.new()
	var debug_mat: StandardMaterial3D = null

	func occupants() -> Script:
		if occ_state == 0:
			occ_state = 2
			if ResourceLoader.exists(OCCUPANTS_PATH):
				var script: Variant = load(OCCUPANTS_PATH)
				if script is Script:
					for method: Dictionary in (script as Script).get_script_method_list():
						occ_has[String(method.get("name", ""))] = true
					if occ_has.has("seat_rig") and occ_has.has("aim_arm"):
						occ = script
						occ_state = 1
		return occ if occ_state == 1 else null

	## CarOccupants.<method>(args) – null, wenn es den Vertrag (noch) nicht gibt
	func occ_call(method: String, args: Array) -> Variant:
		var script := occupants()
		if script == null or not occ_has.has(method):
			return null
		stats["rig_calls"] = int(stats["rig_calls"]) + 1
		return script.callv(method, args)

	func vision_has(method: String) -> bool:
		if not vis_has.has(method):
			var found := false
			for entry: Dictionary in (Vision as Script).get_script_method_list():
				if String(entry.get("name", "")) == method:
					found = true
					break
			vis_has[method] = found
		return bool(vis_has[method])

	## Strahl-Budget dieses Bildes (stadtweit RAYS_PER_FRAME)
	func take_ray() -> bool:
		var frame := Engine.get_process_frames()
		if frame != ray_frame:
			ray_frame = frame
			rays_frame = 0
		if rays_frame >= RAYS_PER_FRAME:
			stats["throttled"] = int(stats["throttled"]) + 1
			return false
		rays_frame += 1
		stats["rays"] = int(stats["rays"]) + 1
		stats["rays_max_frame"] = maxi(int(stats["rays_max_frame"]), rays_frame)
		return true

	## 0 frei, 1 eigener Rumpf (boxes im Raum von inv), 2 Welt. Beginnt die Strecke IN einem Rumpfteil (Hand noch drinnen),
	## zählt dieses Teil nicht – die Strecke darf aber kein anderes queren.
	func clear_line(space: PhysicsDirectSpaceState3D, from_w: Vector3, to_w: Vector3, inv: Transform3D, boxes: Array,
			mask: int, exclude: Array[RID]) -> int:
		var a := inv * from_w
		var b := inv * to_w
		for box: AABB in boxes:
			if box.has_point(a):
				stats["start_inside"] = int(stats["start_inside"]) + 1
				continue
			if box.intersects_segment(a, b) != null:
				return LOS_OWN
		if space == null:
			return LOS_FREE
		query.from = from_w
		query.to = to_w
		query.collision_mask = mask
		query.exclude = exclude
		query.collide_with_areas = false
		query.hit_from_inside = false
		return LOS_FREE if space.intersect_ray(query).is_empty() else LOS_WORLD

	## Ersatzlauf: Waffenmodell + Ärmel + Handschuh als EIN Mesh (je Material eine Fläche), Ursprung = Griff, Lauf −Z.
	func fallback_mesh(weapon: String, materials) -> ArrayMesh:
		if meshes.has(weapon):
			return meshes[weapon]
		if materials == null:
			return null
		var root: Node3D = WeaponModel.build(weapon, materials)
		var tools := {}
		var order: Array = []
		_collect(root, Transform3D.IDENTITY, tools, order)
		var sleeve: Material = materials.make(SLEEVE_COLOR, 0.85)
		var glove: Material = materials.make(GLOVE_COLOR, 0.6)
		_add_part(MeshFactory.box(Vector3(0.10, 0.10, 0.34)), sleeve, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.05, 0.22)),
			tools, order)
		_add_part(MeshFactory.box(Vector3(0.08, 0.09, 0.09)), glove, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.05, 0.03)),
			tools, order)
		var arr := ArrayMesh.new()
		for mat: Material in order:
			var st: SurfaceTool = tools[mat]
			st.commit(arr)
			arr.surface_set_material(arr.get_surface_count() - 1, mat)
		root.free()
		meshes[weapon] = arr
		return arr

	func _collect(node: Node, xf: Transform3D, tools: Dictionary, order: Array) -> void:
		var here := xf
		if node is Node3D:
			here = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var part := node as MeshInstance3D
			if part.mesh != null and part.mesh.get_surface_count() > 0:
				var mat: Material = part.material_override
				if mat == null:
					mat = part.mesh.surface_get_material(0)
				if mat != null:
					_add_part(part.mesh, mat, here, tools, order)
		for child in node.get_children():
			_collect(child, here, tools, order)

	func _add_part(mesh: Mesh, mat: Material, xf: Transform3D, tools: Dictionary, order: Array) -> void:
		var st: SurfaceTool = tools.get(mat)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
			order.append(mat)
		st.append_from(mesh, 0, xf)

	func line_material() -> StandardMaterial3D:
		if debug_mat == null:
			debug_mat = StandardMaterial3D.new()
			debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			debug_mat.vertex_color_use_as_albedo = true
			debug_mat.no_depth_test = true
		return debug_mat


## Ein Fensterplatz
class Seat:
	var index := 0
	var on := false               # ein Beamter sitzt hier (set_crew)
	var shown := false            # Arm/Lauf gerade draußen (aim_arm on bzw. Ersatzlauf sichtbar)
	var out_t := 0.0              # 0 eingefahren .. 1 draußen
	var dir := Vector3.FORWARD    # geführte Richtung (Fahrzeugraum)
	var to_target := Vector3.FORWARD
	var rel := PI                 # |Winkel| zur Fensternormale (Sortierung)
	var in_arc := false
	var aligned := false
	var los := LOS_WORLD
	var los_at := -INF
	var rig: Node3D = null
	var rig_t := 0.0
	var rig_on := false
	var arm_ready := false          # Arm des Insassen ganz draußen (CarOccupants.arm_state.ready) – erst dann feuern
	var sent_dir := Vector3.ZERO  # zuletzt an aim_arm gegebene Richtung (Fahrzeugraum) ...
	var sent_t := -INF            # ... und wann
	var gun: MeshInstance3D = null
	var debug_state := -1


## Läufe eines Fahrzeugs
class Rack:
	var sh: Shared
	var root: Node3D               # car.node / Drone.node – für CarOccupants (Vertrag)
	var parent: Node3D             # Halterungen hängen hier (car.node bzw. „Hull“)
	var kind := "car"              # Halterungen: "car" | "van"; Bogen: "car" | "flyer" | "van"
	var materials = null
	var mounts: Array = []         # [{pos, out, yaw, rest}]
	var boxes: Array = []
	var arc_yaw := 0.0
	var arc_pitch := Vector2.ZERO
	var seats: Array[Seat] = []
	var crew := 0
	var hold := 0.0
	var active := false
	var los_t := 0.0
	var last_key := 0
	var exclude: Array[RID] = []
	var debug_node: MeshInstance3D = null
	var debug_mesh: ImmediateMesh = null
	var now := 0.0

	func _init(shared: Shared, vehicle_root: Node3D, mount_parent: Node3D, type_kind: String, mats) -> void:
		sh = shared
		root = vehicle_root
		parent = mount_parent
		kind = type_kind
		materials = mats
		var mount_kind := "van" if kind == "van" else "car"
		boxes = CORE[mount_kind]
		var a: Vector3 = ARC.get(kind, ARC["car"])
		arc_yaw = deg_to_rad(a.x)
		arc_pitch = Vector2(deg_to_rad(a.y), deg_to_rad(a.z))
		var i := 0
		for m: Dictionary in MOUNTS[mount_kind]:
			var out: Vector3 = m["out"]
			var yaw := atan2(-out.x, -out.z)
			var toward_nose := signf(out.x) * deg_to_rad(REST_YAW) if absf(out.x) > 0.5 else 0.0   # links: Gier kleiner, rechts: größer
			mounts.append({"pos": m["pos"], "out": out, "yaw": yaw, "rest_yaw": yaw + toward_nose})
			var s := Seat.new()
			s.index = i
			s.dir = _dir(yaw + toward_nose, deg_to_rad(REST_PITCH))
			seats.append(s)
			i += 1
		# eigene Kollisionskörper ausnehmen (Fahrzeuge haben heute keine – falls doch, nie gegen sich selbst)
		_gather_rids(root)
		# Sichtprüfung versetzt starten (kein Würfel: nach instance_id)
		los_t = float(get_instance_id() % 8) * LOS_TICK / 8.0
		sh.stats["racks"] = int(sh.stats["racks"]) + 1

	func _gather_rids(node: Node) -> void:
		if node == null:
			return
		if node is CollisionObject3D:
			exclude.append((node as CollisionObject3D).get_rid())
		for child in node.get_children():
			_gather_rids(child)

	## Waagerechter Gierwinkel (Nase −Z = 0, links +) und Neigung -> Richtung im Fahrzeugraum
	static func _dir(yaw: float, pitch: float) -> Vector3:
		return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))

	## So viele Beamte sitzen drin: Plätze 0 … n−1 (Bulli höchstens die zwei Kabinenplätze)
	func set_crew(n: int) -> void:
		crew = clampi(n, 0, seats.size())
		for s: Seat in seats:
			s.on = s.index < crew

	func valid() -> bool:
		return parent != null and is_instance_valid(parent) and parent.is_inside_tree() \
			and root != null and is_instance_valid(root)

	## Je Bild (nur wache, bewaffnete Fahrzeuge). aim = Zielpunkt (Welt), has_target = im Gefecht mit Ziel, target_key = Kennung
	## des Ziels (Wechsel -> sofort neu prüfen), mask = Welt-Maske für die Sichtstrahlen.
	func update(aim: Vector3, has_target: bool, target_key: int, time_now: float, delta: float,
			space: PhysicsDirectSpaceState3D, mask: int) -> void:
		now = time_now
		if not valid():
			return
		if has_target:
			hold = HOLD
		else:
			hold = maxf(hold - delta, 0.0)
		var extend := crew > 0 and (has_target or hold > 0.0 or SHOW_ALWAYS)
		if not extend and not active:
			return
		var xf := parent.global_transform
		var inv := xf.affine_inverse()
		var la := inv * aim if has_target else Vector3.ZERO
		var any := false
		var wobble := sin(now * 1.1) * 0.04
		for s: Seat in seats:
			var want_out := s.on and extend
			s.out_t = move_toward(s.out_t, 1.0 if want_out else 0.0, delta / EXTEND_TIME)
			if s.out_t <= 0.0 and not want_out:
				if s.shown:
					_retract(s)
				s.in_arc = false
				s.aligned = false
				continue
			any = true
			var m: Dictionary = mounts[s.index]
			var pivot: Vector3 = m["pos"]
			var want := _dir(float(m["rest_yaw"]) + wobble * (1.0 + 0.3 * float(s.index)), deg_to_rad(REST_PITCH))
			s.in_arc = false
			if has_target and want_out:
				var v := la - pivot
				if v.length_squared() > 0.04:
					var vn := v.normalized()
					var rel := wrapf(atan2(-vn.x, -vn.z) - float(m["yaw"]), -PI, PI)
					var pitch := asin(clampf(vn.y, -1.0, 1.0))
					s.rel = absf(rel)
					s.to_target = vn
					s.in_arc = s.rel <= arc_yaw and pitch >= arc_pitch.x and pitch <= arc_pitch.y
					if s.in_arc:
						want = vn
			s.dir = _turn(s.dir, want, TURN_RATE * delta)
			# Erst schießen, wenn die Waffe auch SICHTBAR draußen ist: Scheibe runter (0,3 s bis 75 %) + Arm raus (0,3 s) dauern länger
			# als EXTEND_TIME – vorher kam der Schuss aus der Fensterhalterung, ohne dass eine Uzi zu sehen war (Review scheibe-und-scan A).
			if s.rig_on and not s.arm_ready:
				var st: Variant = sh.occ_call("arm_state", [root, s.index])
				s.arm_ready = st == null or (st is Dictionary and bool((st as Dictionary).get("ready", false)))
			var arm_ok := not s.rig_on or s.arm_ready
			s.aligned = s.in_arc and s.out_t >= 1.0 and s.dir.angle_to(s.to_target) < AIM_TOLERANCE and arm_ok
			_rig_check(s, delta)
			_pose(s, xf, la if s.in_arc else Vector3.INF)
		active = any
		if has_target and any:
			los_t -= delta
			if los_t <= 0.0 or target_key != last_key:
				los_t = LOS_TICK
				last_key = target_key
				_check_los(space, aim, xf, inv, mask)
		elif not has_target:
			for s: Seat in seats:
				s.los = LOS_WORLD
			if sh.debug and debug_mesh != null:
				debug_mesh.clear_surfaces()

	static func _turn(cur: Vector3, want: Vector3, max_angle: float) -> Vector3:
		var angle := cur.angle_to(want)
		if angle <= max_angle or angle < 0.0001:
			return want
		return cur.slerp(want, max_angle / angle).normalized()

	func _rig_check(s: Seat, delta: float) -> void:
		s.rig_t -= delta
		if s.rig_t > 0.0 and (s.rig == null or is_instance_valid(s.rig)):
			return
		s.rig_t = RIG_CHECK
		var rig: Variant = sh.occ_call("seat_rig", [root, s.index])
		var had := s.rig != null and is_instance_valid(s.rig)
		s.rig = rig as Node3D if is_instance_valid(rig) and rig is Node3D else null   # erst gültig, dann Typ (freigegebene Knoten)
		if had and s.rig == null:
			s.arm_ready = false
			s.rig_on = false   # Rig weg (ausgestiegen, Kabine aus der Nähe): Ersatzlauf übernimmt

	## Arm (Rig) bzw. Ersatzlauf in die geführte Richtung stellen. aim_local: Ziel im Fahrzeugraum, INF = Ruhelage
	func _pose(s: Seat, xf: Transform3D, aim_local: Vector3) -> void:
		var m: Dictionary = mounts[s.index]
		var pivot: Vector3 = m["pos"]
		s.shown = true
		if s.rig != null and is_instance_valid(s.rig):
			if s.rig_on and s.dir.angle_to(s.sent_dir) < ARM_RESEND_ANGLE and now - s.sent_t < ARM_RESEND_TIME:
				return   # Arm zeigt schon dorthin (car_occupants führt ihn zu Ende)
			var reach := AIM_REACH
			if aim_local != Vector3.INF:
				reach = maxf(reach, (aim_local - pivot).length())
			var point: Vector3 = xf * (pivot + s.dir * reach)
			sh.occ_call("aim_arm", [root, s.index, point, true])
			s.sent_dir = s.dir
			s.sent_t = now
			if not s.rig_on:
				s.rig_on = true
				s.arm_ready = false
				sh.stats["rig_seats"] = int(sh.stats["rig_seats"]) + 1
			if s.gun != null and is_instance_valid(s.gun):
				s.gun.visible = false
			return
		if s.gun == null or not is_instance_valid(s.gun):
			s.gun = _make_gun(s.index)
			if s.gun == null:
				return
		var out: Vector3 = m["out"]
		var slide := 0.35 * (1.0 - smoothstep(0.0, 1.0, s.out_t))
		s.gun.transform = Transform3D(Basis.looking_at(s.dir, Vector3.UP).scaled(Vector3.ONE * GUN_SCALE), pivot - out * slide)
		s.gun.visible = true

	func _make_gun(seat: int) -> MeshInstance3D:
		var mesh := sh.fallback_mesh(WEAPON, materials)
		if mesh == null:
			return null
		var gun := MeshInstance3D.new()
		gun.name = "WindowGun_%d" % seat
		gun.mesh = mesh
		gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gun.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		gun.visibility_range_end = VIEW_RANGE
		gun.visibility_range_end_margin = 6.0
		gun.visible = false
		parent.add_child(gun)
		sh.stats["fallback_guns"] = int(sh.stats["fallback_guns"]) + 1
		return gun

	func _retract(s: Seat) -> void:
		s.shown = false
		s.out_t = 0.0
		s.arm_ready = false
		if s.rig_on:
			s.rig_on = false
			sh.occ_call("aim_arm", [root, s.index, Vector3.ZERO, false])
		if s.gun != null and is_instance_valid(s.gun):
			s.gun.visible = false

	## Mündung (Welt): Hand des Insassen (CarOccupants.muzzle_point), sobald sein Arm draußen ist – sonst die Mündung des
	## Ersatzlaufs bzw. die Soll-Mündung entlang der geführten Richtung.
	func muzzle(seat: int) -> Vector3:
		if seat < 0 or seat >= seats.size() or not valid():
			return Vector3.INF
		var s: Seat = seats[seat]
		var xf := parent.global_transform
		var m: Dictionary = mounts[seat]
		var mount_w: Vector3 = xf * (m["pos"] as Vector3)
		if s.rig_on and s.out_t >= 1.0 and s.rig != null and is_instance_valid(s.rig):
			var p: Variant = sh.occ_call("muzzle_point", [root, seat])
			if p is Vector3 and (p as Vector3).is_finite() and (p as Vector3).distance_to(mount_w) < MUZZLE_TRUST:
				return p
		return xf * _local_muzzle(s)

	func _local_muzzle(s: Seat) -> Vector3:
		var m: Dictionary = mounts[s.index]
		var basis := Basis.looking_at(s.dir, Vector3.UP).scaled(Vector3.ONE * GUN_SCALE)
		var muzzle_len: float = float(WeaponStats.of(WEAPON).get("muzzle", 0.31))
		return (m["pos"] as Vector3) + basis * (Vector3(0.0, 0.06, -muzzle_len) * WeaponModel.MODEL_SCALE)

	## Sichtprüfung je Mündung (nur Plätze im Bogen bekommen einen Strahl)
	func _check_los(space: PhysicsDirectSpaceState3D, aim: Vector3, xf: Transform3D, inv: Transform3D, mask: int) -> void:
		var lines: Array = []
		for s: Seat in seats:
			if not s.on or s.out_t <= 0.0:
				continue
			var from := muzzle(s.index) if s.out_t >= 1.0 else xf * _local_muzzle(s)
			if not s.in_arc:
				s.los = LOS_WORLD
				s.los_at = now
				sh.stats["out_of_arc"] = int(sh.stats["out_of_arc"]) + 1
				lines.append([from, 3])
				_debug_print(s, 3)
				continue
			if not sh.take_ray():
				continue   # Budget dieses Bildes leer: altes Ergebnis gilt bis LOS_TTL, danach gesperrt
			var to := aim
			var span := aim - from
			if span.length() > LOS_MARGIN * 2.0:
				to = aim - span.normalized() * LOS_MARGIN
			var r := sh.clear_line(space, from, to, inv, boxes, mask, exclude)
			s.los = r
			s.los_at = now
			match r:
				LOS_FREE:
					sh.stats["free"] = int(sh.stats["free"]) + 1
				LOS_OWN:
					sh.stats["blocked_own"] = int(sh.stats["blocked_own"]) + 1
				_:
					sh.stats["blocked_world"] = int(sh.stats["blocked_world"]) + 1
			lines.append([from, r])
			_debug_print(s, r)
		if sh.debug:
			_draw_debug(lines, aim)

	func _debug_print(s: Seat, state: int) -> void:
		if not sh.debug or s.debug_state == state:
			return
		s.debug_state = state
		print("GUN_DEBUG %s kind=%s seat=%d los=%s rig=%s" % [String(root.name), kind, s.index,
			["free", "own_hull", "world", "out_of_arc"][clampi(state, 0, 3)], str(s.rig_on)])

	func _draw_debug(lines: Array, aim: Vector3) -> void:
		if debug_node == null or not is_instance_valid(debug_node):
			debug_mesh = ImmediateMesh.new()
			debug_node = MeshInstance3D.new()
			debug_node.name = "GunDebug"
			debug_node.mesh = debug_mesh
			debug_node.top_level = true
			debug_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(debug_node)
			debug_node.global_transform = Transform3D.IDENTITY
		debug_mesh.clear_surfaces()
		if lines.is_empty():
			return
		debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES, sh.line_material())
		for entry: Array in lines:
			var from: Vector3 = entry[0]
			var state := int(entry[1])
			# Farben 0..1 (ImmediateMesh-Falle, siehe cerberus-iff)
			var color := Color(0.1, 1.0, 0.2) if state == LOS_FREE else (Color(1.0, 0.85, 0.1) if state == LOS_OWN \
				else (Color(0.5, 0.5, 0.5) if state == 3 else Color(1.0, 0.1, 0.1)))
			var to := aim
			if from.distance_to(to) > DEBUG_LINE_LEN:
				to = from + (aim - from).normalized() * DEBUG_LINE_LEN
			debug_mesh.surface_set_color(color)
			debug_mesh.surface_add_vertex(from)
			debug_mesh.surface_set_color(color)
			debug_mesh.surface_add_vertex(to)
		debug_mesh.surface_end()

	## Wer feuern darf: sichtbar ∧ im Bogen ∧ Sicht frei (frisch) ∧ ausgerichtet; nach Winkel sortiert, höchstens cap.
	## out bekommt die Plätze, Rückgabe = Anzahl.
	func shooters(cap: int, out: Array[int]) -> int:
		out.clear()
		if cap <= 0 or not valid():
			return 0
		for s: Seat in seats:
			if s.on and s.shown and s.aligned and s.los == LOS_FREE and now - s.los_at <= LOS_TTL:
				out.append(s.index)
		if out.size() > 1:
			var list := seats
			out.sort_custom(func(a: int, b: int) -> bool: return list[a].rel < list[b].rel)
		if out.size() > cap:
			out.resize(cap)
		return out.size()

	## Hat irgendein Lauf im Bogen gerade freie Sicht?
	func any_los() -> bool:
		for s: Seat in seats:
			if s.on and s.in_arc and s.los == LOS_FREE and now - s.los_at <= LOS_TTL:
				return true
		return false

	## Sichtbare Läufe (für Tests und Anzeige)
	func shown_count() -> int:
		var n := 0
		for s: Seat in seats:
			if s.shown:
				n += 1
		return n

	## Alles einfahren (Absturz, Schlaf) – Knoten bleiben für später
	func hide_all() -> void:
		for s: Seat in seats:
			if s.shown or s.rig_on:
				_retract(s)
			s.aligned = false
			s.in_arc = false
		active = false
		hold = 0.0
		if debug_mesh != null:
			debug_mesh.clear_surfaces()

	## Fahrzeug zerstört / Wrack: Arme loslassen, Knoten weg (sonst hingen die Läufe am Wrack)
	func free_all() -> void:
		for s: Seat in seats:
			if s.rig_on and root != null and is_instance_valid(root):
				sh.occ_call("aim_arm", [root, s.index, Vector3.ZERO, false])
			s.rig_on = false
			s.shown = false
			s.rig = null
			if s.gun != null and is_instance_valid(s.gun):
				s.gun.queue_free()
			s.gun = null
		if debug_node != null and is_instance_valid(debug_node):
			debug_node.queue_free()
		debug_node = null
		debug_mesh = null
		active = false

	## Für Tests: {crew, shown, eligible-fähige Plätze, los je Platz, rig je Platz}
	func info() -> Dictionary:
		var los: Array = []
		var rigs: Array = []
		var arcs: Array = []
		for s: Seat in seats:
			los.append(s.los if s.on and s.shown else -1)
			rigs.append(s.rig_on)
			arcs.append(s.in_arc)
		return {"kind": kind, "crew": crew, "shown": shown_count(), "los": los, "rig": rigs, "in_arc": arcs, "active": active}


# ==============================================================================
#  ÖFFENTLICH (statisch)
# ==============================================================================

static func shared() -> Shared:
	if _shared == null:
		_shared = Shared.new()
	return _shared


## Zähler (Tests): rays, rays_max_frame, free, blocked_own, blocked_world, out_of_arc, throttled, rig_calls, fallback_guns …
static func stats() -> Dictionary:
	return shared().stats


## Statische Vorräte freigeben (police_drones._exit_tree, npc_combat._exit_tree)
static func release() -> void:
	_shared = null


## Ersatzlauf vorab backen (kein Ruckler im ersten Gefecht)
static func prewarm(materials) -> void:
	shared().fallback_mesh(WEAPON, materials)


## Rack für ein Fahrzeug. root = car.node bzw. Drone.node (CarOccupants), parent = Raum der Halterungen (car.node bzw. „Hull“),
## kind = "car" (Streife), "van" (Bulli) oder "flyer" (Flugstreife, Halterungen wie "car").
static func make(root: Node3D, parent: Node3D, kind: String, materials) -> Rack:
	return Rack.new(shared(), root, parent, kind, materials)


## Fensterplätze je Art (Streife/Flugstreife 4, Bulli 2)
static func seat_count(kind: String) -> int:
	return (MOUNTS["van"] as Array).size() if kind == "van" else (MOUNTS["car"] as Array).size()


## Sichtprüfung einer Strecke wie die Racks sie machen (Tests): 0 frei, 1 eigener Rumpf, 2 Welt.
static func clear_line(space: PhysicsDirectSpaceState3D, from_w: Vector3, to_w: Vector3, inv: Transform3D, kind: String,
		mask: int) -> int:
	var boxes: Array = CORE["van"] if kind == "van" else CORE["car"]
	return shared().clear_line(space, from_w, to_w, inv, boxes, mask, [])


## SICHTKEGEL DER INSASSEN (Nutzer: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Sieht ein Insasse am Fenster
## dieses Fahrzeugs den Punkt point (Füße des Ziels) in seinem Kegel – ohne Strahl und ohne Reichweite (die prüft der Aufrufer
## wie bisher)? vision.gd (Paket V6) liefert die Insassen (window_viewers_of) und die Regeln (window_in_cone, window_frame_ok:
## Dach, Boden, über die Wagenmitte). OHNE RIG (Fixer 2026-10-21: Bau-Budget, Wagen fern von Kamera und Agenten, Insassen aus)
## sehen die crew Insassen über CarOccupants.virtual_eyes – Sitz, Kopfhöhe und DERSELBE Blick, den ein Rig dort hätte
## (idle_gaze/Ziel). So hängt die Zielsuche nie davon ab, wohin die Kamera schaut. crew < 0: unbekannt (nur Rigs).
## 1 = ja, 0 = nein, -1 = keine Insassendaten (vision/car_occupants ohne Vertrag, keine Kabine) – dann gilt der alte Weg (rundum).
static func crew_sees(vehicle, root: Node3D, point: Vector3, crew := -1) -> int:
	var sh := shared()
	if not sh.vision_has("window_viewers_of") or not sh.vision_has("window_in_cone"):
		return -1
	if crew == 0:
		return 0   # niemand drin: niemand schaut
	var list: Variant = (Vision as Script).call("window_viewers_of", vehicle)
	if (not (list is Array) or (list as Array).is_empty()) and root != null and root != vehicle:
		list = (Vision as Script).call("window_viewers_of", root)
	if not (list is Array) or (list as Array).is_empty():
		return _virtual_sees(root, point, crew, {})
	var frame := sh.vision_has("window_frame_ok") and sh.vision_has("window_eye")
	var covered := {}   # Plätze mit Rig – die übrigen (noch nicht gebaut) schauen über virtual_eyes
	for entry: Variant in list:
		if not (entry is Dictionary):
			continue
		covered[int((entry as Dictionary).get("seat", -1))] = true
		var eye := Vector3.INF
		if frame:
			eye = (Vision as Script).call("window_eye", entry)
			if eye.is_finite():
				var aim := point + Vector3.UP * Config.VISION_AIM
				if not bool((Vision as Script).call("window_frame_ok", entry, eye, aim.x - eye.x, aim.z - eye.z, aim.y - eye.y)):
					continue
		if bool((Vision as Script).call("window_in_cone", entry, point, eye)):
			return 1
	if crew > covered.size():
		return maxi(_virtual_sees(root, point, crew, covered), 0)
	return 0


## crew_sees ohne Rig: Augen aus CarOccupants.virtual_eyes (Plätze in skip haben ein Rig und sind schon geprüft), Regeln wie oben
## (eigener Wagen, Kegel der Bewaffneten). -1 ohne Daten.
static func _virtual_sees(root: Node3D, point: Vector3, crew: int, skip: Dictionary) -> int:
	if crew <= 0 or root == null or not is_instance_valid(root):
		return -1
	var sh := shared()
	var script := sh.occupants()
	if script == null or not sh.occ_has.has("virtual_eyes") or not sh.vision_has("window_frame_ok"):
		return -1
	var eyes: Variant = script.call("virtual_eyes", root, crew)
	if not (eyes is Array) or (eyes as Array).is_empty():
		return -1
	var cos_half := cos(deg_to_rad(Config.VISION_CONE_DEG_ARMED))   # Beamte sind bewaffnet
	var aim := point + Vector3.UP * Config.VISION_AIM
	for e: Dictionary in eyes:
		if skip.has(int(e["seat"])):
			continue
		var eye: Vector3 = e["eye"]
		var entry := {"root": e.get("root", root), "seat": int(e["seat"])}   # root = Halter der Kabine (wie window_viewers)
		if not bool((Vision as Script).call("window_frame_ok", entry, eye, aim.x - eye.x, aim.z - eye.z, aim.y - eye.y)):
			continue
		var dx := point.x - eye.x
		var dz := point.z - eye.z
		var d2 := dx * dx + dz * dz
		if d2 <= Config.VISION_CLOSE * Config.VISION_CLOSE:
			return 1
		var f: Vector3 = e["dir"]
		if f.x * dx + f.z * dz >= cos_half * sqrt(d2):
			return 1
	return 0


## Sichtweite mit der Höhe (Nutzer: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“, vision.height_factor –
## Paket V6, dynamisch): base gilt bei der Bezugshöhe ref_feet_y über dem Boden; wer höher ist, sieht weiter (nie weniger als
## base). Ohne vision.height_factor: base.
static func reach_with_height(base: float, feet: Vector3, ref_feet_above_ground := 0.0) -> float:
	var sh := shared()
	if not sh.vision_has("height_factor"):
		return base
	var now := float((Vision as Script).call("height_factor", feet))
	var ground := Terrain.ground_at(feet.x, feet.z)
	var ref := float((Vision as Script).call("height_factor", Vector3(feet.x, ground + ref_feet_above_ground, feet.z)))
	return base * maxf(1.0, now / maxf(ref, 0.001))
