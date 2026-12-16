extends Node3D
## editor_police_tool.gd – Werkzeug POLICE (Taste P) des Missionseditors: Streifenwagen, Polizei-Bulli und Flugstreife MIT
## Besatzung setzen (Nutzer 2026-10-21: „drohnen so umbauen dass es eigentlich nur flug polizei autos sind mit 1 - 4 polizisten
## drin … es gibt polizei bullies. da könen bis zu 8 polizisten drin sitzen“). Format: units[] kind "police_vehicle"
## (mission_data.gd), Spiel: mission_runner.gd (Kopf POLIZEIFAHRZEUG).
##
## Was das Werkzeug tut (Nutzer: „der Editor muss super intuitiv sein“):
##   - Am Zeiger steht das ECHTE Modell (SW-Original #08 Streifenwagen/Flugstreife, #09 Bulli) halb durchsichtig, so
##     ausgerichtet, wie der Wagen im Spiel stehen wird (Rasterstadt: längs der nächsten Straße wie traffic.spawn_type_at;
##     gezeichnete Karte: nach Norden), die Flugstreife in Streifenflughöhe mit Lot zum Boden. Darunter in zwei Zeilen Art,
##     Besatzung und Verhalten – rot, wo nicht gesetzt werden kann (Dach, Etage).
##   - Klick auf den Boden = setzen (dann gleich gewählt, Formular rechts mit Schieber für die Besatzung), Klick auf eine
##     Einheit = wählen, Ziehen eines Fahrzeugs = verschieben (ein Rückgängig-Schritt), ESC/Rechtsklick = fertig (Editor).
##   - STRG+D kopiert ein Fahrzeug eine Wagenlänge weiter (die Kopie des Editors läge 1,6 m daneben, im Blech des ersten);
##     R sagt, dass Fahrzeuge sich selbst längs der Straße stellen (die Drehung wirkt im Spiel nicht).
## WARUM EIN EIGENER KNOTEN: mission_editor.gd gehört nicht zu diesem Paket (P5 besitzt die Marker, das UI, Werkzeugtafel und
## Inspektor). Der Knoten hängt unter den Markern, also unter dem Editor – Kinder bekommen _unhandled_input VOR ihren Eltern.
## Er nimmt nur die Linksklicks des eigenen Werkzeugs (und STRG+D/R bei gewähltem Fahrzeug) und lässt alles andere durch:
## Kamera (Mausrad, rechts/Mitte ziehen, ALT+links), Tasten, ESC und Rechtsklick behandelt weiter der Editor.

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const StreetBuilder = preload("res://scripts/world/street_builder.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")

const TOOL_ID := "police"
## Farbe des Werkzeugs (Knopf, Karte): Polizeiblau – die Teamfarbe (gelb neutral, rot feindlich) tragen Marke und Geist
const COL_POLICE := Color(0.4, 0.62, 1.0)
const DRAG_PX := 5.0
## SW-Modelle: Streifenwagen und Flugstreife #08, Bulli #09 – nur Rückfall, gelesen wird TYPES[..]["models"] (model_of)
const MODELS := {"car": 8, "van": 9, "flyer": 8}
## Bauplan je Art in vehicle_builder.TYPES – die Flugstreife ist der Streifenwagen (police_drones.CAR_TYPE "police")
const TYPE_OF := {"car": "police", "van": "van", "flyer": "police"}
## MASSE (m) je Art: Länge, Breite, Höhe, gelesen aus VehicleBuilder.TYPES – keine eigenen Zahlen mehr. Seit dem
## gleichmäßigen Maßstab je Modell (scale_plan, Variante A: Streife/Flugstreife #08 × 1,30) stehen dort die SKALIERTEN Maße
## (Streife 5,98 × 2,89 × 1,18; Bulli × 1,0 = 4,81 × 3,50 × 2,57). Kopie-Abstand, Ring, Schild, Lot und Marke folgen damit
## von selbst. Statisch beim Laden gefüllt (editor_markers liest PoliceTool.HEIGHT[art] direkt).
static var LENGTH := _dims("length", 4.6)
static var WIDTH := _dims("width", 2.2)
static var HEIGHT := _dims("height", 1.0)
## Flugstreife: Wagenmitte in Streifenflughöhe, Ursprung des Modells ist die Unterkante
const FLY_ALT := Config.POLICE_DRONE_ALTITUDE
const PARK_LIFT := 0.12          # abgestellt schwebt der Wagen knapp über dem Boden
const COPY_GAP := 2.0            # Kopie: eine Wagenlänge + so viel Luft weiter
const GHOST_ALPHA := 0.45        # GeometryInstance3D.transparency des Geistes

var editor           # mission_editor.gd
var markers          # editor_markers.gd (Eltern)
var _ghost: Node3D
var _ghost_kind := ""
var _ghost_label: Label3D
var _ghost_ring: MeshInstance3D
var _ghost_stem: MeshInstance3D
var _press := {}     # {"screen", "sel", "dragging", "pos", "level"} – nur solange die linke Taste in diesem Werkzeug gedrückt ist
var _mouse := Vector2(-1.0, -1.0)
static var _models_used := false   # VehicleBuilder-Vorrat am Ende freigeben (combat._exit_tree tut das nur im Spiel)


func _init() -> void:
	name = "PoliceTool"


func setup(mission_editor, marker_root) -> void:
	editor = mission_editor
	markers = marker_root


func _exit_tree() -> void:
	if _models_used:
		_models_used = false
		VehicleBuilder.release()


# ==============================================================================
#  EINGABE (siehe Kopf: nur das eigene Werkzeug)
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if editor == null or not _input_open():
		return
	var key := event as InputEventKey
	if key != null:
		_key(key)
		return
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		if not _press.is_empty():
			_motion(_mouse)
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if String(editor.tool) != TOOL_ID:
		_press = {}
		return
	if mb.pressed:
		if mb.alt_pressed or editor.ui.over_ui(mb.position) or _picking():
			return   # ALT+links kreist die Kamera, Tafeln und Auswahlmodi gehören dem Editor
		get_viewport().gui_release_focus()
		var sel: Dictionary = markers.pick(editor.cam.camera, mb.position, ["unit"], true)
		_press = {"screen": mb.position, "sel": sel, "dragging": false}
		if not sel.is_empty():
			var unit := MissionData.find(editor.data, "units", String(sel.get("id", "")))
			if MissionData.is_police_vehicle(unit):
				_press["pos"] = (unit.get("pos", [0.0, 0.0, 0.0]) as Array).duplicate()
				_press["level"] = int(unit.get("level", 0))
		get_viewport().set_input_as_handled()
		return
	if _press.is_empty():
		return
	var was := _press
	_press = {}
	get_viewport().set_input_as_handled()
	if bool(was.get("dragging", false)):
		_drop(was)
		return
	var sel: Dictionary = was["sel"]
	if not sel.is_empty():
		editor.select(sel, false)
		if editor.ui.current_tab() != 2:
			editor.ui.show_inspector()
		return
	_place(mb.position)


## Darf die Karte gerade überhaupt Eingaben haben? Dieselben Sperren wie mission_editor._unhandled_input.
func _input_open() -> bool:
	if not bool(editor.get("_ready_done")) or bool(editor.get("_photo")) or editor.get("_briefing") != null:
		return false
	var preview: Variant = editor.get("_preview")
	if preview is Dictionary and not (preview as Dictionary).is_empty():
		return false
	return editor.ui != null and not editor.ui.dialog_open()


## Skript-Auswahl, Zutritt oder Befehlspunkte klicken: dann gehört jeder Klick dem Editor
func _picking() -> bool:
	if editor.script_pick_active() or String(editor.access_pick) != "":
		return true
	var orders = editor.get("orders_tool")
	return orders != null and orders.has_method("picking") and bool(orders.picking())


func _key(key: InputEventKey) -> void:
	if not key.pressed or key.echo or editor.ui.typing():
		return
	var unit := _selected_vehicle()
	if unit.is_empty():
		return
	var ctrl := key.ctrl_pressed or key.meta_pressed
	if ctrl and key.keycode == KEY_D:
		duplicate_vehicle(unit)
		get_viewport().set_input_as_handled()
	elif not ctrl and key.keycode == KEY_R:
		editor.ui.toast("VEHICLES LINE UP ALONG THE STREET BY THEMSELVES – NOTHING TO TURN", EditorTheme.COL_NEUTRAL)
		get_viewport().set_input_as_handled()


func _selected_vehicle() -> Dictionary:
	var sel: Dictionary = editor.selection
	if String(sel.get("type", "")) != "unit":
		return {}
	var unit := MissionData.find(editor.data, "units", String(sel.get("id", "")))
	return unit if MissionData.is_police_vehicle(unit) else {}


## Ziehen eines Fahrzeugs: live verschieben (ohne Rückgängig-Schritt), _drop legt EINEN an
func _motion(screen: Vector2) -> void:
	if not _press.has("pos"):
		return
	if not bool(_press["dragging"]):
		if screen.distance_to(_press["screen"]) <= DRAG_PX:
			return
		_press["dragging"] = true
		editor.select(_press["sel"], false)
	var hit: Dictionary = editor.world.pick(editor.cam.camera, screen)
	if not _ground_ok(hit):
		return
	var unit := MissionData.find(editor.data, "units", String((_press["sel"] as Dictionary).get("id", "")))
	if unit.is_empty():
		return
	unit["pos"] = MissionData.arr3(hit["pos"])
	unit["level"] = 0
	editor.dirty = true
	markers.sync()


func _drop(was: Dictionary) -> void:
	var unit := MissionData.find(editor.data, "units", String((was["sel"] as Dictionary).get("id", "")))
	if unit.is_empty() or not was.has("pos"):
		return
	var final: Variant = (unit["pos"] as Array).duplicate()
	var level := int(unit.get("level", 0))
	# Ausgangsstand zurück, dann EIN Schritt über edit() – so nimmt STRG+Z das ganze Ziehen zurück
	unit["pos"] = was["pos"]
	unit["level"] = was["level"]
	editor.edit("Move police vehicle", func() -> void:
		unit["pos"] = final
		unit["level"] = level)


## Boden der Straße (oder eines Platzes)? Dächer und Etagen nicht – Fahrzeuge stehen unten.
static func _ground_ok(hit: Dictionary) -> bool:
	return not hit.is_empty() and String(hit.get("kind", "")) == EditorWorld.HIT_GROUND and int(hit.get("level", 0)) == 0


func _place(screen: Vector2) -> void:
	var hit: Dictionary = editor.world.pick(editor.cam.camera, screen)
	if hit.is_empty():
		return
	if not _ground_ok(hit):
		editor.ui.toast("POLICE VEHICLES GO ON THE STREET – CLICK THE GROUND, NOT A ROOF OR A FLOOR", EditorTheme.COL_NEUTRAL)
		return
	var brush: Dictionary = editor.brush
	var kind := brush_kind(brush)
	var id := MissionData.new_id(editor.data)
	var unit := MissionData.new_police_vehicle(id, hit["pos"], kind)
	unit["crew"] = brush_crew(brush, kind)
	unit["behavior"] = brush_behavior(brush, kind)
	var hostile := String(brush.get("police_team", MissionData.TEAM_NEUTRAL)) == MissionData.TEAM_HOSTILE
	unit["team"] = MissionData.TEAM_HOSTILE if hostile else MissionData.TEAM_NEUTRAL
	unit["alert"] = float(brush.get("police_alert", MissionData.VEHICLE_ALERT))
	unit["spawn"] = String(brush.get("police_spawn", MissionData.SPAWN_START))
	editor.edit("Place police vehicle", func() -> void: editor.data["units"].append(unit))
	editor.select({"type": "unit", "id": id}, false)
	if editor.ui.current_tab() != 2:
		editor.ui.show_inspector()
	var crew := int(unit["crew"])
	editor.ui.toast("%s %s PLACED – %d %s ON BOARD · %s" % [MissionData.vehicle_name(unit), id, crew,
		"OFFICER" if crew == 1 else "OFFICERS", behavior_word(String(unit["behavior"]))])


## STRG+D / DUPLICATE: eine Wagenlänge weiter längs seiner Straße (der Editor legte die Kopie 1,6 m daneben – ins Blech).
## Erscheint das Original per Skript, kommt die Kopie in dieselben SPAWN-Aktionen (wie mission_editor.duplicate_selection).
func duplicate_vehicle(source: Dictionary) -> void:
	if source.is_empty():
		return
	var kind := MissionData.vehicle_of(source)
	var at := MissionData.v3(source.get("pos"))
	var yaw := street_yaw(at, editor.city_live != null)
	var along := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var offset := along * (float(LENGTH[kind]) + COPY_GAP)
	if kind == MissionData.VEHICLE_FLYER:
		offset = Vector3(float(LENGTH[kind]) + COPY_GAP, 0.0, 0.0)
	var made: Array = []
	var rules: Array = []
	editor.edit("Duplicate", func() -> void:
		var copy: Dictionary = source.duplicate(true)
		copy["id"] = MissionData.new_id(editor.data)
		copy["pos"] = MissionData.arr3(at + offset)
		editor.data["units"].append(copy)
		made.append(copy)
		if String(source.get("spawn", "")) == MissionData.SPAWN_SCRIPT:
			for rule: Dictionary in editor.data["rules"]:
				for action: Dictionary in rule.get("do", []):
					if String(action.get("do", "")) != MissionData.ACT_SPAWN:
						continue
					var ids: Array = action.get("units", [])
					if ids.has(source["id"]) and not ids.has(copy["id"]):
						ids.append(copy["id"])
						action["units"] = ids
						rules.append(String(rule.get("name", rule.get("id", "")))))
	if made.is_empty():
		return
	editor.select({"type": "unit", "id": String((made[0] as Dictionary)["id"])}, false)
	var text := "COPY OF %s PLACED BEHIND IT – DRAG IT INTO PLACE" % String(source.get("id", ""))
	if not rules.is_empty():
		text += " · ADDED TO RULE " + ", ".join(PackedStringArray(rules))
	editor.ui.toast(text)


# ==============================================================================
#  GEIST AM ZEIGER
# ==============================================================================

func _process(_delta: float) -> void:
	if editor == null or editor.cam == null:
		return
	var on: bool = String(editor.tool) == TOOL_ID and _input_open() and _press.get("dragging", false) == false \
		and _mouse.x >= 0.0 and not editor.ui.over_ui(_mouse) and not _picking() and not editor.cam.is_dragging()
	if not on:
		if _ghost != null:
			_ghost.visible = false
		return
	var hit: Dictionary = editor.world.pick(editor.cam.camera, _mouse)
	if hit.is_empty():
		if _ghost != null:
			_ghost.visible = false
		return
	var kind := brush_kind(editor.brush)
	if _ghost == null or _ghost_kind != kind:
		_build_ghost(kind)
	var ok := _ground_ok(hit)
	var at: Vector3 = hit["pos"]
	_ghost.visible = true
	_ghost.global_position = at
	_ghost.rotation = Vector3(0.0, street_yaw(at, editor.city_live != null), 0.0)
	var hostile := String(editor.brush.get("police_team", MissionData.TEAM_NEUTRAL)) == MissionData.TEAM_HOSTILE
	var color: Color = (EditorTheme.COL_HOSTILE if hostile else EditorTheme.COL_NEUTRAL) if ok else EditorTheme.COL_HOSTILE
	(_ghost_ring.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.8)
	var crew := brush_crew(editor.brush, kind)
	var lines := PackedStringArray()
	lines.append("%s · %d %s" % [str(MissionData.VEHICLE_NAMES[kind]), crew, "OFFICER" if crew == 1 else "OFFICERS"])
	if ok:
		lines.append(behavior_word(brush_behavior(editor.brush, kind)) + (" · HOSTILE" if hostile else ""))
		if kind == MissionData.VEHICLE_FLYER:
			lines.append("TAKES OFF FROM THE NEAREST CROSSING")
	else:
		lines.append("ON THE STREET ONLY – NOT ON A ROOF OR A FLOOR")
	_ghost_label.text = "\n".join(lines)
	_ghost_label.modulate = color


func _build_ghost(kind: String) -> void:
	if _ghost != null:
		_ghost.queue_free()
	_ghost_kind = kind
	_ghost = Node3D.new()
	_ghost.name = "PoliceGhost"
	add_child(_ghost)
	var body := vehicle_model(kind, editor.materials)
	if body != null:
		body.transparency = GHOST_ALPHA
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.position.y += FLY_ALT - float(HEIGHT[kind]) * 0.5 if kind == MissionData.VEHICLE_FLYER else PARK_LIFT
		_ghost.add_child(body)
	_ghost_ring = ring(footprint_radius(kind), Color(1.0, 0.82, 0.25, 0.8))
	_ghost.add_child(_ghost_ring)
	_ghost_stem = null
	if kind == MissionData.VEHICLE_FLYER:
		_ghost_stem = stem(FLY_ALT - float(HEIGHT[kind]) * 0.5, Color(1.0, 0.82, 0.25, 0.6))
		_ghost.add_child(_ghost_stem)
	_ghost_label = Label3D.new()
	_ghost_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_ghost_label.no_depth_test = true
	_ghost_label.fixed_size = true
	_ghost_label.pixel_size = 0.0006
	_ghost_label.font_size = 26
	_ghost_label.outline_size = 8
	_ghost_label.outline_modulate = Color(0.0, 0.0, 0.05, 0.9)
	_ghost_label.position = Vector3(0.0, label_height(kind), 0.0)
	_ghost.add_child(_ghost_label)


# ==============================================================================
#  GETEILT MIT WERKZEUGTAFEL, MARKERN UND INSPEKTOR
# ==============================================================================

## Gewählte Art im Pinsel (Vorgabe Streifenwagen)
static func brush_kind(brush: Dictionary) -> String:
	var kind := String(brush.get("police_vehicle", MissionData.VEHICLE_CAR))
	return kind if MissionData.VEHICLES.has(kind) else MissionData.VEHICLE_CAR


## Besatzung im Pinsel – je Art gemerkt (ein Bulli mit 6 macht den nächsten Streifenwagen nicht zu einem mit 4)
static func brush_crew(brush: Dictionary, kind: String) -> int:
	var span := MissionData.crew_range(kind)
	return clampi(int(brush.get("police_crew_" + kind, MissionData.VEHICLE_CREW_DEFAULT[kind])), span.x, span.y)


## Verhalten im Pinsel – je Art (die Flugstreife kennt kein PARKED)
static func brush_behavior(brush: Dictionary, kind: String) -> String:
	var allowed := MissionData.vehicle_behaviors(kind)
	var fallback := MissionData.VEHICLE_PATROL if kind == MissionData.VEHICLE_FLYER else MissionData.VEHICLE_PARKED
	var behavior := String(brush.get("police_behavior_" + kind, fallback))
	return behavior if allowed.has(behavior) else fallback


static func behavior_word(behavior: String) -> String:
	match behavior:
		MissionData.VEHICLE_PARKED:
			return "PARKED"
		MissionData.VEHICLE_RESPOND:
			return "COMES ON ALARM"
	return "ON PATROL"


## Ausrichtung wie im Spiel: traffic._street_dir_at (Rasterstadt – Nord-Süd-Straße östlich der Mitte nach Norden, westlich
## nach Süden; Ost-West-Straße südlich der Mitte nach Osten, nördlich nach Westen), gezeichnete Karte: Norden (−Z).
## Liefert den Gierwinkel (Bogenmaß, Nase −Z).
static func street_yaw(pos: Vector3, freeform: bool) -> float:
	if freeform:
		return 0.0
	var lines := StreetBuilder.street_lines()
	if lines.is_empty():
		return 0.0
	var best_x := INF
	var line_x := 0.0
	var best_z := INF
	var line_z := 0.0
	for l: float in lines:
		if absf(pos.x - l) < best_x:
			best_x = absf(pos.x - l)
			line_x = l
		if absf(pos.z - l) < best_z:
			best_z = absf(pos.z - l)
			line_z = l
	var dir := Vector3.FORWARD
	if best_x <= best_z:
		dir = Vector3.FORWARD if pos.x >= line_x else Vector3.BACK
	else:
		dir = Vector3.RIGHT if pos.z >= line_z else Vector3.LEFT
	return atan2(-dir.x, -dir.z)


## Ein Maß aller Arten aus VehicleBuilder.TYPES ({"car": .., "van": .., "flyer": ..}); fehlt der Typ, die alte Vorgabe
static func _dims(key: String, fallback: float) -> Dictionary:
	var out := {}
	for kind: String in TYPE_OF:
		var spec: Variant = VehicleBuilder.TYPES.get(TYPE_OF[kind])
		out[kind] = float((spec as Dictionary).get(key, fallback)) if spec is Dictionary else fallback
	return out


## SW-Modellnummer der Art: das erste Modell ihres Bauplans in VehicleBuilder.TYPES (Streife/Flugstreife #08, Bulli #09);
## MODELS nur als Rückfall
static func model_of(kind: String) -> int:
	var spec: Variant = VehicleBuilder.TYPES.get(String(TYPE_OF.get(kind, "police")))
	var models: Variant = (spec as Dictionary).get("models", []) if spec is Dictionary else []
	if models is Array and not (models as Array).is_empty():
		return int((models as Array)[0])
	return int(MODELS.get(kind, 8))


## Das SW-Modell der Art (Karosserie, Unterkante auf y = 0, Grundfläche mittig) – im Editor aus jeder Höhe sichtbar.
## Dasselbe Mesh wie im Spiel (VehicleBuilder._model: gerundete _round.glb, falls da, dann mit dem Faktor je Modell
## skaliert) – der Geist am Zeiger ist also so groß und so rund wie der Wagen später auf der Straße.
static func vehicle_model(kind: String, mats) -> MeshInstance3D:
	var body := VehicleBuilder.model_body(model_of(kind), mats)
	if body == null:
		return null
	_models_used = true
	body.visibility_range_end = 0.0
	return body


## Halbe Diagonale der Grundfläche (+ etwas Luft): der Kreis um den Wagen
static func footprint_radius(kind: String) -> float:
	return Vector2(float(LENGTH.get(kind, 4.6)), float(WIDTH.get(kind, 2.2))).length() * 0.5 + 0.3


## Höhe des Schildes über dem Platz (über dem Dach bzw. über der fliegenden Streife)
static func label_height(kind: String) -> float:
	if kind == MissionData.VEHICLE_FLYER:
		return FLY_ALT + 1.6
	return float(HEIGHT.get(kind, 1.0)) + 1.6


static func ring(radius: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.12
	mesh.outer_radius = radius + 0.12
	mesh.rings = 48
	mesh.ring_segments = 6
	var node := MeshInstance3D.new()
	node.name = "Ring"
	node.mesh = mesh
	node.position = Vector3(0.0, 0.08, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = flat(color)
	return node


## Lot der Flugstreife zum Boden (wo sie gesetzt ist)
static func stem(height: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.05
	mesh.height = maxf(height, 0.1)
	mesh.radial_segments = 6
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.name = "Stem"
	node.mesh = mesh
	node.position = Vector3(0.0, height * 0.5, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = flat(color)
	return node


static func flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	return mat


## MODELLVORSCHAU in der Werkzeugtafel: das SW-Modell der Art dreht sich langsam in einem eigenen kleinen 3D-Fenster
## (eigene Welt, transparenter Grund, Licht und Kamera nur dafür). Headless zeichnet es nichts – stört aber auch nicht.
static func model_preview(parent: Control, kind: String, mats, height := 104.0) -> SubViewportContainer:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(0.0, height)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vp.size = Vector2i(256, int(height))
	holder.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.85)
	env.ambient_light_energy = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(35.0), 0.0)
	sun.light_energy = 1.4
	vp.add_child(sun)
	var spin := Spinner.new()
	vp.add_child(spin)
	var body := vehicle_model(kind, mats)
	if body != null:
		spin.add_child(body)   # model_body hat die Mitte schon versetzt (Grundfläche mittig im Ursprung)
	var cam := Camera3D.new()
	cam.fov = 32.0
	var size := maxf(float(LENGTH.get(kind, 4.6)), float(HEIGHT.get(kind, 1.0)) * 2.2)
	var eye := Vector3(0.0, size * 0.55 + 0.6, size * 1.55 + 2.0)
	cam.transform = Transform3D(Basis(), eye).looking_at(Vector3(0.0, float(HEIGHT.get(kind, 1.0)) * 0.45, 0.0), Vector3.UP)
	vp.add_child(cam)
	parent.add_child(holder)
	return holder


## Dreht das Vorschaumodell (eine Umdrehung in ~10 s)
class Spinner extends Node3D:
	func _process(delta: float) -> void:
		rotation.y = wrapf(rotation.y + delta * 0.6, 0.0, TAU)
