extends Node3D
## vision_cones.gd – SICHTKEGEL AM BODEN (Nutzerwunsch 2026-10-11: „führe sichtkegel ein“). Zeigt wie in Commandos / Shadow
## Tactics, was eine Figur sieht: ein flacher, durchscheinender Fächer vor ihr, der an Hauswänden abbricht.
##
## DIESELBE REGEL WIE IM SPIEL (scripts/characters/vision.gd) – Zeichnung und Spielregel dürfen sich nicht anlügen:
##   Blickrichtung Vision.eye_dir (Körper + Oberkörper + Kopf, der Kegel schwenkt mit dem umherschauenden Kopf), halber
##   Winkel Vision.half_angle_deg (Passanten 60°, Bewaffnete 70°), Länge Config.VISION_RANGE, Sichtstrahlen gegen
##   LAYER_BUILDINGS von Augenhöhe (Füße + VISION_EYE) zum Zielpunkt (Boden + VISION_AIM) wie Vision.sees, dazu der kleine
##   Rücken-Bogen Config.VISION_CLOSE (so nah bemerkt jeder jeden). Wer im Gefecht ist (Vision.alerted), sieht rundum:
##   roter Kreis, bewusst kürzer gezeichnet (ALERT_REACH), sonst deckte er halbe Straßen zu.
##
## WER EINEN KEGEL BEKOMMT – nur diese, das HUD bleibt sauber (keine Schrift, keine Legende, keine Tastenhinweise):
##   NUR GESCANNTE PERSONEN (Nutzer 2026-10-11: „sichtkegel können nur bei zuvor gescannten personen angezeigt werden“):
##   target_info.is_scanned – also nach dem automatischen Nahscan der Agenten (agent_scanner.gd); Polizei, Gefolge und
##   Verbündete der Spielerfraktion gelten dort ohnehin als bekannt. Wer nicht gescannt ist, hat nie einen Kegel – auch
##   nicht unter der Maus oder als Zeuge beim MD-9-Anlauf.
##   1) die Person unter der Maus (hud.target_info.hovered()),
##   2) solange die Sichtkegel-Ansicht läuft (Taste I bzw. der mittlere Balken der linken Säule, vision_modes.CONES – Nutzer
##      2026-10-11: „mach mir den sichtkegel sichtbar. das soll das infrarot view ersetzen.“): die nächsten MAX_VIEW wachen,
##      sichtbaren Personen in VIEW_RADIUS um den Kamerapunkt (dorthin schaut der Spieler),
##   3) von selbst, solange ein ausgewählter Agent mit dem MD-9 auf sein Opfer zuläuft (dissolve_orders.target_of): das
##      Opfer und die nächsten MAX_WITNESSES Zeugen um den Agenten – genau dann muss der Spieler wissen, wer hinschaut
##      („wenn jemand sieht dass ich jemanden attackiere“).
##   Ein- und Ausblenden in FADE_TIME. In Zwischensequenzen aus (main.set_cinematic), ebenso mit dem HUD-Schalter
##   SETTINGS → HUD → VISION CONES (cones_enabled) und für Figuren auf nicht gezeigten Etagen (is_visible_in_tree).
##
## FARBE: ruhig blassblau, Bewaffnete (Polizei, Wachen, Banden) bernstein; ROT und pulsierend, sobald ein ungetarnter Agent im
##   Kegel steht und frei sichtbar ist (Vision.sees) oder die Figur im Gefecht ist.
##
## GEOMETRIE: je Kegel ein MeshInstance3D (top_level) mit eigenem ArrayMesh, gebaut im Raum des Beobachters (Füße = Ursprung,
##   Blick = -Z) beim letzten Auffrischen: SPOKES_CONE Speichen über den Winkel (Kanten eingeschlossen), RINGS Ringe, jede
##   Speiche so lang, wie ihr Sichtstrahl reicht. Jedes Bild wird nur die Lage der Instanz nachgeführt (Füße, aktueller
##   Blickwinkel) – der Fächer dreht sich also flüssig mit, die Verdeckung kommt mit dem nächsten Auffrischen nach.
##   Gelände: Steht die Figur am Boden (Terrain.height_at höchstens NEAR_GROUND unter den Füßen), folgen die Ringe dem Hang,
##   sonst liegt der Fächer eben in Fußhöhe (Etagen, Dächer, Posten an Fassaden). Gegen Bordsteine hebt und zieht der
##   Shader den Fächer etwas zur Kamera (vision_cone.gdshader).
##
## HÖHE (Nutzer 2026-10-21: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“): Länge × Vision.height_factor
##   der Füße – auf der Straße wie bisher, auf Brücken, Dächern, oberen Etagen und in Flugwagen länger. Gleiche Regel wie im Spiel.
##
## INSASSEN AM FENSTER (Nutzer 2026-10-21: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Vision.window_viewers()
##   (car_occupants.gd). Kegel ab dem Kopf, Blick = Kopf, auf Höhe der Wagenwurzel gezeichnet (Straße: am Boden, Flugwagen:
##   eben in Flughöhe). Was der eigene Wagen verdeckt (Vision.window_frame_ok: über die Wagenmitte, Dach, Boden), bekommt eine
##   kurze Speiche ohne Strahl. Wer: im I-Modus die nächsten MAX_VIEW_WINDOWS um den Kamerapunkt, unter der Maus alle Insassen
##   des Wagens, beim MD-9-Anlauf die nächsten MAX_WINDOW_WITNESSES – nur gescannte Wagen bzw. Figuren (Polizei gilt als bekannt).
##
## KOSTEN: Zeigt nichts (der Normalfall), kostet der Knoten je Bild nur hovered(), einen Blick auf den Sichtmodus und alle
##   SCAN_EVERY eine Runde über die vier Agenten – keine Strahlen, keine Schleife über die Menge. Sichtbare Kegel frischen im Wechsel auf
##   (bewegt > REFRESH_MOVE, gedreht > REFRESH_TURN oder älter als REFRESH_AGE; der unter der Maus zuerst), höchstens
##   RAY_BUDGET Strahlen je Bild. Ein Strahlobjekt für alle Speichen (keine Anlage je Strahl).

## Sichtkegel zeigen? Aus: alle Kegel sofort weg, keine Strahlen, keine Suche (graphics_settings.gd, Ziel „static“).
static var cones_enabled := true

const Config = preload("res://scripts/config.gd")
const Vision = preload("res://scripts/characters/vision.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const AgentScript = preload("res://scripts/characters/agent.gd")
const VisionModes = preload("res://scripts/render/vision_modes.gd")
const SHADER := preload("res://shaders/vision_cone.gdshader")

const VIEW_RADIUS := 32.0         # Sichtkegel-Ansicht: so weit um den Kamerapunkt
const MAX_VIEW := 20              # Sichtkegel-Ansicht: höchstens so viele Kegel, die nächsten zuerst
const MAX_WITNESSES := 8          # MD-9-Anlauf: so viele Zeugen um den Agenten (dazu das Opfer)
const MAX_VIEW_WINDOWS := 8       # Sichtkegel-Ansicht: höchstens so viele Insassen am Fenster
const MAX_WINDOW_WITNESSES := 4   # MD-9-Anlauf: so viele Insassen um den Agenten
const POOL_MAX := 32              # Kegel gleichzeitig (Maus + Opfer + Zeugen + Ansicht + Ausblendende)
const SCAN_EVERY := 0.15          # so oft wird neu gesucht, wer in der Ansicht / beim Anlauf einen Kegel bekommt
const FADE_TIME := 0.15
const SPOKES_CONE := 25           # 24 Abschnitte über den Kegel, beide Kanten eingeschlossen (5° bei 60° halbem Winkel)
const SPOKES_CIRCLE := 37         # Kreis rundum: 36 Abschnitte à 10°, erste und letzte Speiche fallen zusammen
const RINGS := 5
const ARC_SEGMENTS := 12          # Rücken-Bogen hinter der Figur (Radius VISION_CLOSE)
const ARC_INNER := 0.55           # ... von 55 % bis 100 % von VISION_CLOSE
const ALERT_REACH := 0.6          # Kreis im Gefecht: 0,6 × VISION_RANGE (die Regel sieht weiter – das hier ist ein Hinweis)
const MIN_REACH := 0.15           # kürzeste Speiche (Figur steht vor der Wand)
const RAY_BUDGET := 120           # Sichtstrahlen je Bild für alle Kegel zusammen
const REFRESH_MOVE := 0.3         # m
const REFRESH_TURN := deg_to_rad(4.0)
const REFRESH_AGE := 0.25         # s – auch stillstehende Kegel prüfen so oft, ob ein Agent hineingeraten ist
const NEAR_GROUND := 1.0          # höchstens so hoch über dem Gelände folgt der Fächer dem Hang
const TINT_SPEED := 10.0          # Farbwechsel (1/s)
const PULSE_SPEED := 4.0          # Puls ein/aus (1/s)
const COLOR_CALM := Color(0.45, 0.85, 1.0)
const COLOR_ARMED := Color(1.0, 0.65, 0.15)   # wie combat_mode.COL_CAR
const COLOR_SPOT := Color(1.0, 0.25, 0.25)    # wie target_info.COL_HOSTILE


## Ein Kegel im Vorrat. used = false: frei. Belegt wird über used, nicht über person == null: Eine freigegebene Figur
## ist in Godot 4 beim Vergleich gleich null – der Kegel bliebe sonst für immer belegt und unsichtbar hängen.
class Cone:
	var used := false
	var person = null              # untypisiert: kann zwischen zwei Bildern freigegeben werden (Insasse: sein Kopf)
	var window := false            # Insasse am Fenster: entry ist sein Eintrag aus Vision.window_viewers()
	var entry: Dictionary = {}
	var instance: MeshInstance3D
	var mesh: ArrayMesh
	var alpha := 0.0
	var wanted := false
	var built := false
	var circle := false            # zuletzt als Kreis rundum gebaut (im Gefecht)
	var built_pos := Vector3.ZERO
	var built_yaw := 0.0
	var age := 0.0
	var feet := Vector3.ZERO       # in diesem Bild
	var yaw_now := 0.0             # in diesem Bild (Blickwinkel wie rotation.y, vorwärts -Z)
	var tint := Color()
	var goal_color := Color()
	var pulse := 0.0
	var goal_pulse := 0.0
	var sent_color := Vector4(-1.0, -1.0, -1.0, -1.0)
	var sent_info := Vector4(-1.0, -1.0, -1.0, -1.0)


var _squad
var _crowd
var _combat
var _target_info
var _camera_rig
var _interiors
var _vision                        # vision_modes.gd (darf fehlen): Sichtkegel-Ansicht (Taste I)
var _material: ShaderMaterial
var _cones: Array[Cone] = []
var _live := 0                     # Kegel mit Person (sichtbar oder am Ausblenden)
var _want: Array = []              # wer in diesem Bild einen Kegel haben soll, Maus zuerst
var _auto: Array = []              # Sichtkegel-Ansicht und MD-9-Anlauf, aus dem letzten Suchtakt
var _hover = null
var _hover_cone: Cone = null
var _scan_left := 0.0
var _view_was := false
var _next := 0                     # Rundlauf beim Auffrischen
var _ray := PhysicsRayQueryParameters3D.new()
var _reach := PackedFloat32Array()
var _near_d := PackedFloat32Array()
var _near_p: Array = []
var _index_cone := PackedInt32Array()
var _index_circle := PackedInt32Array()


func _init() -> void:
	name = "VisionCones"


## Früh (direkt nach agent_paths): Trupp, Kamera, Gebäude. Menge, Kampf und Zielanzeige reicht attach() nach.
func setup(squad, camera_rig, interiors) -> void:
	_squad = squad
	_camera_rig = camera_rig
	_interiors = interiors
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.render_priority = Material.RENDER_PRIORITY_MAX  # auch im Röntgen über dem Bild (wie agent_paths)
	_ray.collision_mask = Config.LAYER_BUILDINGS  # genau wie Vision.sees
	_reach.resize(maxi(SPOKES_CONE, SPOKES_CIRCLE))
	_index_cone = _fan_indices(SPOKES_CONE, true)
	_index_circle = _fan_indices(SPOKES_CIRCLE, false)


## Später in main.gd: die Menge (crowd.awake), combat (dissolve_orders für den MD-9-Anlauf), die Zielanzeige (Maus) und
## die Sichtmodi (Taste I).
func attach(crowd, combat, target_info, vision = null) -> void:
	_crowd = crowd
	_combat = combat
	_target_info = target_info
	_vision = vision


## Statische Insassen-Liste und den Verweis auf car_occupants.gd in vision.gd freigeben (Beenden, Szenenwechsel).
func _exit_tree() -> void:
	Vision.release()


func _process(delta: float) -> void:
	if _squad == null or _crowd == null:
		return
	if not cones_enabled or not is_visible_in_tree():
		if _live > 0:
			_hide_all()
		return
	_collect(delta)
	if _want.is_empty() and _live == 0:
		return
	_assign()
	_track()
	_refresh(delta)
	_place(delta)


# ==============================================================================
#  WER BEKOMMT EINEN KEGEL
# ==============================================================================

func _collect(delta: float) -> void:
	_want.clear()
	_hover = null
	if _target_info != null:
		var h = _target_info.hovered()
		if _watchable(h):
			_hover = h
			_want.append(h)
		elif h != null and not (h is Node3D):
			# Wagen unter der Maus: die Kegel seiner Insassen am Fenster
			for entry: Dictionary in Vision.window_viewers_of(h):
				if _window_watchable(entry) and not _want.has(entry["head"]):
					_want.append(entry["head"])
	# Sichtkegel-Ansicht an oder aus sucht sofort neu, sonst im Takt
	var view := _vision != null and int(_vision.mode) == VisionModes.CONES
	if view != _view_was:
		_scan_left = 0.0
		_view_was = view
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = SCAN_EVERY
		_scan(view)
	for person in _auto:
		if _watchable_any(person) and not _want.has(person):
			_want.append(person)


## Ein lebender Nicht-Agent, sichtbar (gezeigte Etage), fähig zu bezeugen – und GESCANNT (Nutzer 2026-10-11).
func _watchable(p) -> bool:
	if p == null or not is_instance_valid(p) or not (p is Walker) or p is AgentScript:
		return false
	return (p as Node3D).is_visible_in_tree() and Vision.can_witness(p) and _scanned(p)


## Kegel nur für Personen, die schon gescannt sind (target_info.is_scanned; ohne Zielanzeige keine Kegel).
func _scanned(p) -> bool:
	return _target_info != null and bool(_target_info.is_scanned(p))


## Figur ODER Kopf eines Insassen (dann gilt sein aktueller Eintrag).
func _watchable_any(x) -> bool:
	# 2026-11-25: _auto kann eine schon freigegebene Figur halten (z. B. Neueinreihung einer ONSLAUGHT-Wellenfigur) – „x is Walker“ auf
	# einer freigegebenen Instanz ist ein SCRIPT ERROR („Left operand of 'is' is a previously freed instance“). Erst die Gültigkeit prüfen.
	if x == null or not is_instance_valid(x):
		return false
	if x is Walker:
		return _watchable(x)
	var entry := _entry_of(x)
	return not entry.is_empty() and _window_watchable(entry)


## Insasse am Fenster: Wagen sichtbar, und gescannt – der Wagen (target_info: Polizeiwagen kennt man) oder die echte Figur
## darin; Polizei-Insassen gelten wie Polizisten zu Fuß als bekannt.
func _window_watchable(entry: Dictionary) -> bool:
	if _target_info == null:
		return false
	var root = entry.get("root")
	var head = entry.get("head")
	var shown = root if is_instance_valid(root) and root is Node3D else head
	if not is_instance_valid(shown) or not (shown is Node3D) or not (shown as Node3D).is_visible_in_tree():
		return false
	if String(entry.get("role", "")) == Config.ROLE_POLICE:
		return true
	var person = entry.get("person")
	if person != null and is_instance_valid(person) and _scanned(person):
		return true
	var vehicle = entry.get("vehicle")
	if vehicle != null and is_instance_valid(vehicle) and not (vehicle is Node3D) and vehicle.get("node") != null:
		return _scanned(vehicle)
	return is_instance_valid(root) and root is Node3D and _scanned(root)


## Aktueller Eintrag zu diesem Kopf ({} = sitzt nicht mehr am Fenster). Wenige Einträge – linear.
func _entry_of(head) -> Dictionary:
	if head == null or not is_instance_valid(head):
		return {}
	for entry: Dictionary in Vision.window_viewers():
		if entry.get("head") == head:
			return entry
	return {}


## Die k nächsten Insassen am Fenster (Kopf) um center nach _auto.
func _nearest_windows(center: Vector3, radius: float, k: int) -> void:
	var picked: Array = []
	var dist := PackedFloat32Array()
	for entry: Dictionary in Vision.window_viewers():
		var eye := Vision.window_eye(entry)
		if eye == Vector3.INF:
			continue
		var d2 := eye.distance_squared_to(center)
		if d2 > radius * radius or (picked.size() >= k and d2 >= dist[dist.size() - 1]):
			continue
		if not _window_watchable(entry):
			continue
		var at := picked.size()
		while at > 0 and dist[at - 1] > d2:
			at -= 1
		dist.insert(at, d2)
		picked.insert(at, entry["head"])
		if picked.size() > k:
			picked.resize(k)
			dist.resize(k)
	for head in picked:
		if not _auto.has(head):
			_auto.append(head)


## Sichtkegel-Ansicht und MD-9-Anlauf. Ohne beides bleibt _auto leer und die Menge unberührt.
func _scan(view: bool) -> void:
	_auto.clear()
	var orders = _combat.get("dissolve_orders") if _combat != null else null
	if orders != null:
		var witnesses := 0
		for agent in _squad.agents:
			if not agent.selected or not agent.is_alive():
				continue
			var victim = orders.target_of(agent)
			if victim == null or not is_instance_valid(victim):
				continue
			if not _auto.has(victim):
				_auto.append(victim)
			if witnesses < MAX_WITNESSES:
				witnesses += _nearest((agent as Node3D).global_position, Config.VISION_RANGE,
					MAX_WITNESSES - witnesses, victim)
			_nearest_windows((agent as Node3D).global_position, Config.VISION_RANGE, MAX_WINDOW_WITNESSES)
	if view:
		var center := _view_center()
		_nearest(center, VIEW_RADIUS, MAX_VIEW, null)
		_nearest_windows(center, VIEW_RADIUS, MAX_VIEW_WINDOWS)


## Kamerapunkt (dorthin schaut der Spieler); ohne Kamera die Mitte der Auswahl.
func _view_center() -> Vector3:
	if _camera_rig != null:
		return (_camera_rig as Node3D).global_position
	var sum := Vector3.ZERO
	var count := 0
	for agent in _squad.agents:
		if agent.selected and agent.is_alive():
			sum += (agent as Node3D).global_position
			count += 1
	return sum / float(count) if count > 0 else Vector3.ZERO


## Die k nächsten wachen, sichtbaren Zeugen um center (ohne skip) nach _auto, nächste zuerst. Abstand vor allem anderen,
## Sichtbarkeit und can_witness nur für die, die es in die Liste schaffen könnten. Gibt zurück, wie viele neu dazukamen.
func _nearest(center: Vector3, radius: float, k: int, skip) -> int:
	_near_d.clear()
	_near_p.clear()
	var r2 := radius * radius
	for person in _crowd.awake:
		if person == null or not is_instance_valid(person) or person == skip:
			continue
		var body := person as Node3D
		var d2 := body.global_position.distance_squared_to(center)
		if d2 > r2:
			continue
		var count := _near_d.size()
		if count >= k and d2 >= _near_d[count - 1]:
			continue
		if not body.is_visible_in_tree() or not Vision.can_witness(person) or not _scanned(person):
			continue
		var at := count
		while at > 0 and _near_d[at - 1] > d2:
			at -= 1
		_near_d.insert(at, d2)
		_near_p.insert(at, person)
		if _near_d.size() > k:
			_near_d.resize(k)
			_near_p.resize(k)
	var added := 0
	for person in _near_p:
		if not _auto.has(person):
			_auto.append(person)
			added += 1
	return added


# ==============================================================================
#  VORRAT
# ==============================================================================

## Erst die vorhandenen Kegel markieren, dann den Neuen freie geben – so stiehlt kein Neuer einen, der weiter gebraucht wird.
func _assign() -> void:
	for c in _cones:
		c.wanted = false
		if c.used and not is_instance_valid(c.person):
			_release(c)  # freigegeben (Leiche abgeräumt, Missionsende): Kegel sofort weg
	_hover_cone = null
	for person in _want:
		var c := _cone_of(person)
		if c != null:
			c.wanted = true
	for person in _want:
		var c := _cone_of(person)
		if c == null:
			c = _free_cone()
			if c == null:
				continue
			c.used = true
			c.person = person
			c.window = not (person is Walker)
			c.entry = {}
			c.built = false
			c.alpha = 0.0
			c.age = 0.0
			_live += 1
		c.wanted = true
		if person == _hover:
			_hover_cone = c


func _cone_of(person) -> Cone:
	for c in _cones:
		if c.used and c.person == person:
			return c
	return null


## Freier Kegel; sonst ein neuer (bis POOL_MAX); sonst der blasseste, der nicht mehr gebraucht wird.
func _free_cone() -> Cone:
	for c in _cones:
		if not c.used:
			return c
	if _cones.size() < POOL_MAX:
		return _new_cone()
	var best: Cone = null
	for c in _cones:
		if not c.wanted and (best == null or c.alpha < best.alpha):
			best = c
	if best != null:
		_release(best)
	return best


func _new_cone() -> Cone:
	var c := Cone.new()
	c.mesh = ArrayMesh.new()
	var instance := MeshInstance3D.new()
	instance.name = "Cone_%d" % _cones.size()
	instance.top_level = true  # Lage in Weltkoordinaten, jedes Bild gesetzt
	instance.mesh = c.mesh
	instance.material_override = _material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.visible = false
	instance.set_meta("keep_visible", true)  # Sichtweiten (level_of_detail.gd) gelten hier nicht
	add_child(instance)
	c.instance = instance
	_cones.append(c)
	return c


func _release(c: Cone) -> void:
	if c.used:
		_live -= 1
	c.used = false
	c.person = null
	c.window = false
	c.entry = {}
	c.wanted = false
	c.built = false
	c.alpha = 0.0
	c.instance.visible = false


func _hide_all() -> void:
	for c in _cones:
		if c.used:
			_release(c)
	_live = 0
	_auto.clear()
	_hover_cone = null


# ==============================================================================
#  NACHFÜHREN UND AUFFRISCHEN
# ==============================================================================

## Füße und Blickwinkel in diesem Bild. Freigegebene Figuren sofort weg, Figuren ohne Blickrichtung blenden aus.
func _track() -> void:
	for c in _cones:
		if not c.used:
			continue
		if not is_instance_valid(c.person):
			_release(c)
			continue
		if c.window:
			_track_window(c)
			continue
		var p: Node3D = c.person
		c.feet = p.global_position
		var dir := Vision.eye_dir(p)
		if dir == Vector3.ZERO:
			c.wanted = false
			continue
		c.yaw_now = atan2(-dir.x, -dir.z)


## Insasse: Füße = unter dem Kopf auf Höhe der Wagenwurzel (Straße: Boden, Flugwagen: Flughöhe), Blick = Kopf. Steigt er aus
## oder sitzt nicht mehr am Fenster (kein Eintrag): ausblenden, am letzten Fleck.
func _track_window(c: Cone) -> void:
	var entry := _entry_of(c.person)
	if entry.is_empty():
		c.wanted = false
		return
	c.entry = entry
	var eye := Vision.window_eye(entry)
	var root = entry.get("root")
	var base_y: float = eye.y - Config.VISION_EYE
	if is_instance_valid(root) and root is Node3D:
		base_y = (root as Node3D).global_position.y
	c.feet = Vector3(eye.x, base_y, eye.z)
	var dir := Vision.window_dir(entry)
	if dir == Vector3.ZERO:
		c.wanted = false
		return
	c.yaw_now = atan2(-dir.x, -dir.z)


func _alerted(c: Cone) -> bool:
	return Vision.window_alerted(c.entry) if c.window else Vision.alerted(c.person)


func _refresh(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	for c in _cones:
		if c.used:
			c.age += delta
	var budget := RAY_BUDGET
	if _hover_cone != null and _hover_cone.used and _hover_cone.wanted and _due(_hover_cone):
		budget -= _rebuild(_hover_cone, space)
	var n := _cones.size()
	if n == 0:
		return
	var start := _next % n
	for i in n:
		var index := (start + i) % n
		var c := _cones[index]
		if c == _hover_cone or not c.used or not c.wanted or not _due(c):
			continue
		if budget < SPOKES_CONE:
			_next = index  # hier geht es im nächsten Bild weiter
			return
		budget -= _rebuild(c, space)
		_next = index + 1


func _due(c: Cone) -> bool:
	if not c.built or c.age >= REFRESH_AGE:
		return true
	if c.feet.distance_squared_to(c.built_pos) > REFRESH_MOVE * REFRESH_MOVE:
		return true
	if _alerted(c) != c.circle:
		return true
	return not c.circle and absf(angle_difference(c.built_yaw, c.yaw_now)) > REFRESH_TURN


## Strahlen werfen, Fächer neu bauen, Zustand (Farbe) bestimmen. Gibt die Zahl der Strahlen zurück (für das Budget).
func _rebuild(c: Cone, space: PhysicsDirectSpaceState3D) -> int:
	var p: Node3D = c.person
	var feet := c.feet
	var entry := c.entry
	var circle := _alerted(c)
	var half_deg := Vision.window_half_angle_deg(entry) if c.window else Vision.half_angle_deg(p)
	var half := PI if circle else deg_to_rad(half_deg)
	# Kreis: in Weltrichtungen gebaut (Verdeckung rundum hängt nicht am Kopf), Kegel: relativ zum Blick beim Bauen
	var yaw := 0.0 if circle else c.yaw_now
	var spokes := SPOKES_CIRCLE if circle else SPOKES_CONE
	# Augen: Füße + VISION_EYE, beim Insassen der Kopf. HÖHE: die Regel (Vision.height_factor) verlängert die Sicht.
	var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
	if c.window:
		eye = Vision.window_eye(entry)
	var range_now := Config.VISION_RANGE * Vision.height_factor(eye - Vector3.UP * Config.VISION_EYE)
	# Vision.sees misst von den Augen: auf ebenem Boden reicht die Sicht waagerecht sqrt(R² − Augenhöhe²)
	var eye_h := maxf(0.0, eye.y - feet.y)
	var reach := range_now * ALERT_REACH if circle else sqrt(maxf(1.0, range_now * range_now - eye_h * eye_h))
	var ground := Terrain.height_at(feet.x, feet.z) if Terrain.active else 0.0
	var follow := Terrain.active and absf(feet.y - ground) <= NEAR_GROUND
	_ray.from = eye
	var rays := 0
	for k in spokes:
		if circle and k == spokes - 1:
			_reach[k] = _reach[0]  # +180° = −180°
			continue
		var w := yaw - half + 2.0 * half * float(k) / float(spokes - 1)
		var end_x := feet.x - sin(w) * reach
		var end_z := feet.z - cos(w) * reach
		var dh := Terrain.height_at(end_x, end_z) - ground if follow else 0.0
		_ray.to = Vector3(end_x, feet.y + dh + Config.VISION_AIM, end_z)
		# Insasse: was der eigene Wagen verdeckt (andere Wagenseite, Dach, Boden), bekommt keinen Strahl
		if c.window and not Vision.window_frame_ok(entry, eye, _ray.to.x - eye.x, _ray.to.z - eye.z, _ray.to.y - eye.y):
			_reach[k] = MIN_REACH
			continue
		rays += 1
		var hit := space.intersect_ray(_ray)
		var r := reach
		if not hit.is_empty():
			var at: Vector3 = hit["position"]
			r = maxf(MIN_REACH, Vector2(at.x - feet.x, at.z - feet.z).length())
		_reach[k] = r
	_build_mesh(c, spokes, half, circle, follow, ground, yaw, feet)

	# SPOTTING: ein ungetarnter, lebender Agent im Kegel und frei sichtbar – dieselbe Prüfung wie bei den Zeugen
	var spotting := false
	if not circle:
		for agent in _squad.agents:
			if not agent.is_alive() or agent.is_dead or float(agent.disguise_time) > 0.0:
				continue
			rays += 1
			var seen := false
			if c.window:
				seen = Vision.window_sees(entry, agent.presence_point(), Config.VISION_RANGE, space, _interiors, agent)
			else:
				seen = Vision.sees(p, agent.presence_point(), Config.VISION_RANGE, space, _interiors, agent)
			if seen:
				spotting = true
				break
	var alarm := circle or spotting
	var is_armed: bool = bool(entry.get("armed", false)) if c.window else Vision.armed(p)
	c.goal_color = COLOR_SPOT if alarm else (COLOR_ARMED if is_armed else COLOR_CALM)
	c.goal_pulse = 1.0 if alarm else 0.0
	if not c.built:
		c.tint = c.goal_color
		c.pulse = c.goal_pulse
	c.circle = circle
	c.built_yaw = yaw
	c.built_pos = feet
	c.age = 0.0
	c.built = true
	return rays


## Fächer im Raum des Beobachters: Speiche k, Ring j (j = 0 ist die Spitze an den Füßen). Dahinter (nur Kegel) der
## Rücken-Bogen. UV/UV2 siehe vision_cone.gdshader.
func _build_mesh(c: Cone, spokes: int, half: float, circle: bool, follow: bool, ground: float, yaw: float,
		feet: Vector3) -> void:
	var rows := RINGS + 1
	var count := spokes * rows + (0 if circle else (ARC_SEGMENTS + 1) * 2)
	var verts := PackedVector3Array()
	verts.resize(count)
	var uvs := PackedVector2Array()
	uvs.resize(count)
	var uv2s := PackedVector2Array()
	uv2s.resize(count)
	var v := 0
	for k in spokes:
		var u := float(k) / float(spokes - 1)
		var a := -half + 2.0 * half * u
		var lx := -sin(a)
		var lz := -cos(a)
		var wx := -sin(yaw + a)
		var wz := -cos(yaw + a)
		var r := _reach[k]
		for j in rows:
			var t := float(j) / float(RINGS)
			var d := r * t
			var y := 0.0
			if follow and j > 0:
				y = Terrain.height_at(feet.x + wx * d, feet.z + wz * d) - ground
			verts[v] = Vector3(lx * d, y, lz * d)
			uvs[v] = Vector2(u, t)
			uv2s[v] = Vector2(d, 0.0)
			v += 1
	if not circle:
		var inner := Config.VISION_CLOSE * ARC_INNER
		var outer := Config.VISION_CLOSE
		for s in ARC_SEGMENTS + 1:
			var f := float(s) / float(ARC_SEGMENTS)
			var a := lerpf(half, TAU - half, f)
			var lx := -sin(a)
			var lz := -cos(a)
			verts[v] = Vector3(lx * inner, 0.0, lz * inner)
			uvs[v] = Vector2(f, 0.0)
			uv2s[v] = Vector2(inner, 1.0)
			v += 1
			verts[v] = Vector3(lx * outer, 0.0, lz * outer)
			uvs[v] = Vector2(f, 1.0)
			uv2s[v] = Vector2(outer, 1.0)
			v += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = _index_circle if circle else _index_cone
	c.mesh.clear_surfaces()
	c.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Dreiecke des Fächers (und des Rücken-Bogens) – hängen nur an der Speichenzahl, darum einmal vorab.
static func _fan_indices(spokes: int, with_arc: bool) -> PackedInt32Array:
	var rows := RINGS + 1
	var result := PackedInt32Array()
	for k in spokes - 1:
		for j in RINGS:
			var a := k * rows + j
			var b := (k + 1) * rows + j
			result.append_array(PackedInt32Array([a, b, b + 1, a, b + 1, a + 1]))
	if with_arc:
		var base := spokes * rows
		for s in ARC_SEGMENTS:
			var i := base + s * 2   # innen s, außen s, innen s+1, außen s+1
			result.append_array(PackedInt32Array([i, i + 1, i + 3, i, i + 3, i + 2]))
	return result


# ==============================================================================
#  ZEIGEN
# ==============================================================================

## Ein-/Ausblenden, Lage (Füße + aktueller Blick; Kreis bleibt weltfest), Farbe und Puls.
func _place(delta: float) -> void:
	var fade := delta / FADE_TIME
	var tint_step := minf(1.0, delta * TINT_SPEED)
	for c in _cones:
		if not c.used:
			continue
		var goal := 1.0 if c.wanted and c.built else 0.0
		c.alpha = move_toward(c.alpha, goal, fade)
		if c.alpha <= 0.0:
			if not c.wanted:
				_release(c)
			else:
				c.instance.visible = false  # noch nicht gebaut: wartet aufs Strahlbudget
			continue
		var yaw := c.built_yaw if c.circle else c.yaw_now
		c.instance.global_transform = Transform3D(Basis(Vector3.UP, yaw), c.feet)
		c.instance.visible = true
		c.tint = c.tint.lerp(c.goal_color, tint_step)
		if _color_gap(c.tint, c.goal_color) < 0.004:
			c.tint = c.goal_color
		c.pulse = move_toward(c.pulse, c.goal_pulse, delta * PULSE_SPEED)
		var color := Vector4(c.tint.r, c.tint.g, c.tint.b, c.alpha)
		if color != c.sent_color:
			c.sent_color = color
			c.instance.set_instance_shader_parameter("cone_color", color)
		var info := Vector4(c.pulse, 1.0 if c.circle else 0.0, 0.0, 0.0)
		if info != c.sent_info:
			c.sent_info = info
			c.instance.set_instance_shader_parameter("cone_info", info)


static func _color_gap(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
