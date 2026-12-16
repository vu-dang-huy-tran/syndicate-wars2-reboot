extends RefCounted
## vision.gd – SICHTKEGEL (Nutzerwunsch 2026-10-11: „führe sichtkegel ein“). Die EINE Regel dafür, was eine Figur sieht.
##   Eine Figur bemerkt nur, was in ihrem Kegel VOR ihr liegt: halber Winkel Config.VISION_CONE_DEG (Passanten, 120°),
##   Config.VISION_CONE_DEG_ARMED für Bewaffnete (140°). Ganz nah (Config.VISION_CLOSE) bemerkt jeder jeden, wer im Gefecht
##   ist (in_combat), sieht rundum. Danach wie bisher: Reichweite, im Haus nur nah (building_interiors.visible_inside),
##   ein Sichtstrahl gegen LAYER_BUILDINGS (Augen Füße + 1,6 -> Ziel Füße + 1,0).
##   Blickrichtung = Körper (rotation) + Oberkörper + Kopf aus dem Rig: Die Idle-Drehung (walker._idle_turn) und der
##   umherschauende Kopf schwenken den Kegel mit – Wachen „suchen“ die Straße ab. Für die MD-9 (vorn/hinten) zählt dagegen
##   nur der KÖRPER (body_dir/front_dot): Der Rücken ist der Rücken, auch wenn der Kopf über die Schulter schaut.
## Dieselben Zahlen zeichnet vision_cones.gd (scripts/ui) auf den Boden – Zeichnung und Spielregel lügen sich nicht an.
## Statisch und ohne Zustand; keine gecachten Knoten (agent.wear_clone tauscht das Rig aus).
##
## HÖHE (Nutzer 2026-10-21: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“): Jede Reichweite, die hier
##   geprüft wird, wächst mit der Höhe der Füße über dem Boden darunter (Terrain.ground_at: Gehweg, Blockplatte, Fahrbahn –
##   nicht das Dach, auf dem man steht): Reichweite × (1 + VISION_HEIGHT_GAIN × (h − HEIGHT_DEAD)), höchstens
##   × VISION_HEIGHT_MAX (height_factor). Auf der Straße bleibt alles wie bisher (Faktor 1); Posten auf Dächern und Brücken,
##   obere Etagen und Flugwagen sehen weiter. Die Konstanten kommen aus config.gd (sonst HEIGHT_GAIN_DEFAULT / _MAX_DEFAULT).
##   Die EIGENE Höhe kostet dabei keine Reichweite (seen_distance): Wer von der 15-m-Brücke auf die Straße schaut, misst
##   waagerecht plus Augenhöhe – sonst fräße der senkrechte Abstand den Zuwachs auf (gemessen: 15 m × 1,43 = 23 m, aber 16,5 m
##   davon senkrecht – waagerecht blieb es bei 16 m). Wer selbst vorab nach Abstand siebt, nimmt in_reach(feet, eye, point,
##   reach) – sonst siebt er die Weitsicht der Hohen weg.
##
## INSASSEN AM FENSTER (Nutzer 2026-10-21: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): window_viewers()
##   holt die Insassen an Fenstern aus car_occupants.gd (CarOccupants.window_viewers(), Vertrag V2), je Bild einmal.
##   Kopf = Ursprung und Blickrichtung, sonst dieselbe Regel (Kegel, Höhe, im Haus nur nah, Sichtstrahl gegen Gebäude);
##   dazu der eigene Wagen: über die Wagenmitte hinweg nur schräg (WINDOW_ACROSS), steil nach oben verdeckt das Dach,
##   steil nach unten Tür und Boden (_window_frame). first_witness liefert so einen Insassen als WindowWitness (role,
##   faction, person, vehicle …) – die Aufrufer fragen nur witness.get("role"), das klappt damit unverändert.

const Config = preload("res://scripts/config.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const CAR_OCCUPANTS_PATH := "res://scripts/vehicles/car_occupants.gd"

## HÖHE – Vorgaben, solange config.gd VISION_HEIGHT_GAIN / VISION_HEIGHT_MAX nicht kennt (dann gelten die aus config.gd).
const HEIGHT_GAIN_DEFAULT := 0.03   # = config.VISION_HEIGHT_GAIN (gilt, wenn config ihn kennt): Brücke 15 m -> ×1,44 (16 -> 23 m)
const HEIGHT_MAX_DEFAULT := 2.0     # höchstens doppelt so weit. VISION_HEIGHT_MAX <= 4 gilt als Faktor, darüber als Meter
const HEIGHT_DEAD := 0.5            # so hoch über dem Boden zählt noch als „unten“ (Bordstein, Stufen, Wagenboden)

## FENSTER – der eigene Wagen verdeckt (siehe _window_frame).
const WINDOW_ACROSS := 0.26         # sin 15°: so weit sieht ein Insasse über die Wagenmitte zur anderen Seite (schräg vorn/hinten)
const WINDOW_SIDE_MIN := 0.15       # näher an der Wagenmitte (Motorrad, Mittelsitz): keine Seite, nur Dach/Boden zählen
const WINDOW_UP_DEG := 30.0         # steiler nach oben: das Dach
const WINDOW_DOWN_DEG := 50.0       # steiler nach unten: Tür und Wagenboden (Flugwagen sehen nicht senkrecht unter sich)

## Ersatzquelle für window_viewers() (Tests, Werkzeuge): liefert dasselbe Format wie CarOccupants.window_viewers().
static var window_source := Callable()

static var _gain := -1.0
static var _gain_max := 1.0
static var _occ_script = null
static var _occ_state := 0          # 0 = ungeprüft, 1 = da, 2 = (noch) ohne window_viewers
static var _wv_frame := -1
static var _wv_list: Array = []

static var _cos_civil := cos(deg_to_rad(Config.VISION_CONE_DEG))
static var _cos_armed := cos(deg_to_rad(Config.VISION_CONE_DEG_ARMED))


## Kann diese Figur überhaupt etwas bezeugen? Tote, Liegende, Betäubte, aus der Welt Genommene (displaced: Graviton-Strahl,
## Lift, geklauter Wagen), Mitfahrer, Psychos, Gefolgsleute (Seite des Spielers), gerade Bekehrte und Zerfallende nicht.
static func can_witness(p) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.is_dead or p.is_down or p.displaced or p.in_vehicle != null:
		return false
	if float(p.psycho_time) > 0.0:
		return false
	if p.get("persuaded_by") != null:
		return false
	var converting = p.get("convert_time")
	if converting != null and float(converting) > 0.0:
		return false
	return not p.has_meta("dissolving")


## Wer schon kämpft, schaut sich um: kein Kegel, rundum.
static func alerted(p) -> bool:
	return p.get("in_combat") == true


## Trägt die Figur eine Waffe (Polizei, Soldaten, Sekte, fremde Agenten, Banden mit Waffe)? Dieselbe Regel wie
## bystanders._armed – Bewaffnete sind wacher und haben den breiteren Kegel.
static func armed(p) -> bool:
	return p.get("role") in Config.HARD_ROLES or String(p.get("weapon_name")) != ""


## Halber Öffnungswinkel in Grad (180 = rundum). Für die Zeichnung.
static func half_angle_deg(p) -> float:
	if alerted(p):
		return 180.0
	return Config.VISION_CONE_DEG_ARMED if armed(p) else Config.VISION_CONE_DEG


## cos des halben Winkels (-1 = rundum). Für die Rechnung.
static func cos_half(p) -> float:
	if alerted(p):
		return -1.0
	return _cos_armed if armed(p) else _cos_civil


## Blickrichtung (waagerecht, Länge 1) aus Körper + Oberkörper + Kopf. ZERO, wenn die Figur keine waagerechte Richtung
## hat (dann gilt rundum). Die Körperrichtung kommt aus der globalen Basis (Bewohner in Häusern hängen nicht am Ursprung),
## die Dreh-Anteile von Oberkörper und Kopf sind lokale Gierwinkel und werden darauf gedreht.
static func eye_dir(p: Node3D) -> Vector3:
	var f := body_dir(p)
	if f == Vector3.ZERO:
		return f
	var offset := _look_offset(p)
	if absf(offset) < 0.001:
		return f
	var c := cos(offset)
	var s := sin(offset)
	# Drehung um Y: x' = x·cos + z·sin, z' = -x·sin + z·cos (vorwärts −Z bei Gierwinkel 0)
	return Vector3(f.x * c + f.z * s, 0.0, -f.x * s + f.z * c)


## Körperrichtung (waagerecht, Länge 1) – vorn/hinten für die MD-9. ZERO, wenn entartet.
static func body_dir(p: Node3D) -> Vector3:
	var z := p.global_transform.basis.z
	var f := Vector3(-z.x, 0.0, -z.z)
	var length := f.length()
	if length < 0.0001:
		return Vector3.ZERO
	return f / length


## Gierwinkel von Oberkörper + Kopf relativ zum Körper (rad). rig über get(), weil nicht jede Figur eines hat.
static func _look_offset(p: Node3D) -> float:
	var rig = p.get("rig")
	if not (rig is Dictionary):
		return 0.0
	var offset := 0.0
	var upper = rig.get("upper")
	if upper is Node3D and is_instance_valid(upper):
		offset += (upper as Node3D).rotation.y
		var head = rig.get("head")
		if head is Node3D and is_instance_valid(head):
			offset += (head as Node3D).rotation.y
	return offset


## Liegt point (waagerecht betrachtet) im Kegel? Ohne Strahl, ohne Reichweite. Ganz nah und im Gefecht immer.
## fwd: schon berechnete Blickrichtung (spart den Rig-Zugriff, wenn mehrere Punkte geprüft werden).
static func in_cone(p: Node3D, point: Vector3, fwd := Vector3.INF) -> bool:
	if alerted(p):
		return true
	var origin := p.global_position
	var dx := point.x - origin.x
	var dz := point.z - origin.z
	var d2 := dx * dx + dz * dz
	if d2 <= Config.VISION_CLOSE * Config.VISION_CLOSE:
		return true
	var f := eye_dir(p) if fwd == Vector3.INF else fwd
	if f == Vector3.ZERO:
		return true
	return f.x * dx + f.z * dz >= cos_half(p) * sqrt(d2)


## SIEHT p den Punkt point (Füße des Beobachteten; im Wagen dessen presence_point)? Billigstes zuerst:
## Zeuge möglich -> Reichweite (Augen -> point) -> Kegel (cone = false: rundum, z. B. für Hörbares) -> im Haus nur nah
## (interiors.visible_inside(target, p, d), nur wenn beide übergeben) -> Sichtstrahl gegen LAYER_BUILDINGS (nur mit space).
static func sees(p, point: Vector3, reach: float, space: PhysicsDirectSpaceState3D = null, interiors = null,
		target = null, cone := true) -> bool:
	if not can_witness(p):
		return false
	var feet: Vector3 = (p as Node3D).global_position
	var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
	var distance := eye.distance_to(point)
	if distance > reach and not in_reach(feet, eye, point, reach):
		return false
	if cone and not in_cone(p, point):
		return false
	if interiors != null and target != null and is_instance_valid(target) \
			and not interiors.visible_inside(target, p, distance):
		return false
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			return false
	return true


## Erster Zeuge aus people, der point sieht (oder null). exclude: Figuren, die nicht zählen (Täter, Opfer ...).
## max_rays begrenzt die SICHTSTRAHLEN je Aufruf: Gezählt wird erst, wenn wirklich ein Strahl fliegt – wer schon am Kegel
## oder an der Innenraum-Regel (visible_inside) scheitert, kostet nichts und verbraucht auch keinen Platz. Sonst konnten
## acht Leute hinter einem Fenster, die die Innenraum-Regel ohnehin verwirft, den echten Zeugen im selben Raum verdrängen.
## INSASSEN: Nach den Leuten zu Fuß die Insassen an Fenstern (window_viewers, _first_window) – mit demselben Strahlbudget.
## Treffer dort ist ein WindowWitness (role, faction, person …), kein Walker.
static func first_witness(people: Array, point: Vector3, reach: float, space: PhysicsDirectSpaceState3D,
		interiors = null, target = null, exclude: Array = [], max_rays := 12):
	var rays := 0
	for person in people:
		if person == null or not is_instance_valid(person) or exclude.has(person):
			continue
		if not can_witness(person):
			continue
		var feet: Vector3 = (person as Node3D).global_position
		var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
		var distance := eye.distance_to(point)
		if (distance > reach and not in_reach(feet, eye, point, reach)) or not in_cone(person, point):
			continue
		if interiors != null and target != null and is_instance_valid(target) \
				and not interiors.visible_inside(target, person, distance):
			continue
		if space == null:
			return person
		if rays >= max_rays:
			break
		rays += 1
		var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
		if space.intersect_ray(query).is_empty():
			return person
	if rays >= max_rays and space != null:
		return null
	return _first_window(point, reach, space, interiors, target, exclude, max_rays - rays)


## AUS DEN AUGEN (Kontrolle verweigert, Nutzer 2026-10-12: Vorschläge 1 + 2 – „weitergehen“ und „im Gedränge abtauchen“):
## Hat ein VERFOLGER sein Ziel gerade NICHT im Blick? Kein Kegel – er schaut es ja an. Verloren ist es
##   hinter einer Hauswand (Sichtstrahl gegen LAYER_BUILDINGS, Augen -> Brust),
##   drinnen und nicht nah genug (interiors.visible_inside, wenn übergeben),
##   hinter einem Wagen (ihr Kasten liegt nur auf LAYER_VEHICLE, kein Sichtstrahl sieht ihn: ein Wagenmittelpunkt nah an der Sichtlinie, nicht an den Enden),
##   in einer MENGE: mindestens HIDE_CROWD Leute dicht um das Ziel und der Verfolger weiter als HIDE_CROWD_MIN weg.
## people: crowd.awake; car_nodes: Wagenknoten (traffic.awake -> node). Billig zuerst, ein Sichtstrahl am Ende.
const HIDE_CROWD := 3               # so viele Leute in HIDE_CROWD_RADIUS verbergen ein Ziel
const HIDE_CROWD_RADIUS := 2.0
const HIDE_CROWD_MIN := 5.0         # näher als das sieht der Verfolger trotzdem, wer da steht
const HIDE_CAR_RADIUS := 1.6        # so nah an der Sichtlinie verdeckt ein Wagen (halbe Wagenbreite plus etwas)

static func hidden_from(observer: Node3D, target: Node3D, space: PhysicsDirectSpaceState3D, people: Array,
		car_nodes: Array, interiors = null) -> bool:
	var from: Vector3 = observer.global_position + Vector3.UP * Config.VISION_EYE
	var at: Vector3 = (target.call("presence_point") if target.has_method("presence_point") else target.global_position) \
		+ Vector3.UP * Config.VISION_AIM
	var flat := Vector2(at.x - from.x, at.z - from.z)
	var distance := flat.length()
	if interiors != null and not interiors.visible_inside(target, observer, distance):
		return true
	if distance > HIDE_CROWD_MIN:
		var around := 0
		var tp := target.global_position
		for person in people:
			if person == target or person == observer or not is_instance_valid(person) or person.is_dead:
				continue
			var q: Vector3 = (person as Node3D).global_position
			if absf(q.y - tp.y) < 2.0 and Vector2(q.x - tp.x, q.z - tp.z).length() <= HIDE_CROWD_RADIUS:
				around += 1
				if around >= HIDE_CROWD:
					return true
	if distance > 2.0:
		var dir := flat / distance
		for node in car_nodes:
			if node == null or not is_instance_valid(node):
				continue
			var c: Vector3 = (node as Node3D).global_position
			var rel := Vector2(c.x - from.x, c.z - from.z)
			var along := rel.dot(dir)
			if along < 1.0 or along > distance - 1.0:
				continue
			if absf(rel.x * dir.y - rel.y * dir.x) <= HIDE_CAR_RADIUS:
				return true
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, at, Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			return true
	return false


## MD-9: Wo steht der Angreifer, vom Körper des Opfers aus? +1 genau vorn, 0 seitlich, -1 genau hinten.
## Entartete Richtung (liegt, kein Körper) = 0 (seitlich).
static func front_dot(victim: Node3D, attacker_pos: Vector3) -> float:
	var f := body_dir(victim)
	var to := Vector3(attacker_pos.x - victim.global_position.x, 0.0, attacker_pos.z - victim.global_position.z)
	var length := to.length()
	if f == Vector3.ZERO or length < 0.0001:
		return 0.0
	return f.dot(to / length)


# ==============================================================================
#  HÖHE: je höher, desto weiter (Nutzer 2026-10-21)
# ==============================================================================

## Konstanten einmal lesen: config.gd, falls es VISION_HEIGHT_GAIN / VISION_HEIGHT_MAX schon gibt, sonst die Vorgaben.
## VISION_HEIGHT_MAX bis 4 ist ein Faktor, darüber eine Reichweite in Metern (dann Faktor = Meter / VISION_RANGE).
static func _load_height() -> void:
	if _gain >= 0.0:
		return
	var constants: Dictionary = (Config as Script).get_script_constant_map()
	_gain = maxf(0.0, float(constants.get("VISION_HEIGHT_GAIN", HEIGHT_GAIN_DEFAULT)))
	var cap := float(constants.get("VISION_HEIGHT_MAX", HEIGHT_MAX_DEFAULT))
	_gain_max = maxf(1.0, cap / Config.VISION_RANGE if cap > 4.0 else cap)


## Höhe der Füße über dem Boden darunter (Terrain.ground_at – Gehweg, Blockplatte oder Fahrbahn, nicht das Dach oder die
## Brücke selbst). Keller und Tunnel (unter dem Boden) = 0.
static func lift_of(feet: Vector3) -> float:
	return maxf(0.0, feet.y - Terrain.ground_at(feet.x, feet.z))


## Faktor auf jede Sichtweite bei dieser Höhe: 1 bis HEIGHT_DEAD, dann 1 + VISION_HEIGHT_GAIN je Meter, höchstens
## max_height_factor().
static func factor_for_lift(lift: float) -> float:
	_load_height()
	var h := lift - HEIGHT_DEAD
	if _gain <= 0.0 or h <= 0.0:
		return 1.0
	return minf(1.0 + _gain * h, _gain_max)


## Faktor für jemanden, dessen Füße bei feet stehen.
static func height_factor(feet: Vector3) -> float:
	return factor_for_lift(lift_of(feet))


## Größter möglicher Faktor – für billige Vorabsiebe (wer waagerecht weiter als reach × das ist, sieht es von nirgends).
static func max_height_factor() -> float:
	_load_height()
	return _gain_max


## Reichweite base für die Figur p (Füße = global_position) bzw. für Füße bei feet – nur der Faktor; gemessen wird mit
## seen_distance (in_reach), nicht mit dem schlichten 3D-Abstand.
static func reach_of(p: Node3D, base: float) -> float:
	return base * height_factor(p.global_position)


static func reach_at(feet: Vector3, base: float) -> float:
	return base * height_factor(feet)


## Abstand, wie die Höhenregel ihn misst: von from (Augen) zu point, aber die eigene Höhe des Zuschauers (lift) zählt nicht als
## Weg – liegt das Ziel tiefer als seine Augenhöhe, gilt höchstens noch die Augenhöhe bzw. was nach Abzug von lift übrig bleibt.
## Auf der Straße (lift 0) ist das der gewohnte 3D-Abstand. Ein Ziel ÜBER dem Zuschauer zählt voll (Flugwagen über der Straße).
static func seen_distance(lift: float, from: Vector3, point: Vector3) -> float:
	var dx := point.x - from.x
	var dz := point.z - from.z
	var dy := from.y - point.y
	if dy > Config.VISION_EYE and lift > 0.0:
		dy = maxf(Config.VISION_EYE, dy - lift)
	return sqrt(dx * dx + dy * dy + dz * dz)


## DIE Reichweitenprüfung mit Höhe: feet = Füße des Zuschauers (für Boden und Höhe), eye = Ursprung des Blicks (Augen bzw.
## Kopf des Insassen), point = Füße des Beobachteten. Billig zuerst: 3D-Abstand innerhalb reach -> ja; waagerecht weiter als
## reach × Höchstfaktor -> nein; nur dazwischen wird der Boden gefragt.
static func in_reach(feet: Vector3, eye: Vector3, point: Vector3, reach: float) -> bool:
	if eye.distance_squared_to(point) <= reach * reach:
		return true
	_load_height()
	if _gain <= 0.0:
		return false
	var dx := point.x - eye.x
	var dz := point.z - eye.z
	var far := reach * _gain_max
	if dx * dx + dz * dz > far * far:
		return false
	var lift := lift_of(feet)
	var f := factor_for_lift(lift)
	if f <= 1.0:
		return false
	return seen_distance(lift, eye, point) <= reach * f


# ==============================================================================
#  INSASSEN AM FENSTER (Nutzer 2026-10-21: „sichtkegel aus dem auto pro insasse der am fenster sitzt“)
# ==============================================================================

## Ein Insasse als Zeuge (first_witness). Die Aufrufer fragen witness.get("role") – Polizei-Insasse = Polizei-Zeuge.
class WindowWitness extends RefCounted:
	var role := ""
	var faction := ""
	var person = null               # echte Figur im Wagen (Walker) oder null (gedachter Insasse: Polizeibesatzung, Mitfahrer)
	var vehicle = null              # Fahrzeug-Objekt (traffic-Car, Drohne, Flugwagen …)
	var root: Node3D = null         # Wagenknoten
	var head: Node3D = null
	var seat := -1
	var armed := false
	var global_position := Vector3.ZERO   # Kopf


## Insassen an Fenstern: CarOccupants.window_viewers() (Vertrag V2: {head, seat, vehicle, root, role, faction, person,
## armed}), je Bild einmal geholt und gesiebt (_window_ok). Ohne car_occupants bzw. ohne die Funktion: leer.
static func window_viewers() -> Array:
	var frame := Engine.get_process_frames()
	if frame == _wv_frame:
		return _wv_list
	_wv_frame = frame
	_wv_list = []
	var raw = null
	if window_source.is_valid():
		raw = window_source.call()
	else:
		var script = _occupants_script()
		if script != null:
			raw = script.call("window_viewers")
	if raw is Array:
		for entry in raw:
			if entry is Dictionary and _window_ok(entry):
				_wv_list.append(entry)
	return _wv_list


## Die Insassen eines Fahrzeugs (vehicle = Objekt oder Wagenknoten) – für die Kegel unter der Maus.
static func window_viewers_of(vehicle) -> Array:
	var result: Array = []
	if vehicle == null:
		return result
	for entry: Dictionary in window_viewers():
		if entry.get("vehicle") == vehicle or entry.get("root") == vehicle:
			result.append(entry)
	return result


## car_occupants.gd zur Laufzeit holen (kein preload: car_occupants zieht humanoid_builder & Co. nach und dürfte selbst
## vision.gd laden – so gibt es keinen Kreis). Einmal geprüft, ob es window_viewers schon gibt (Vertrag V2).
static func _occupants_script():
	if _occ_state == 0:
		_occ_state = 2
		if ResourceLoader.exists(CAR_OCCUPANTS_PATH):
			var script = load(CAR_OCCUPANTS_PATH)
			if script is Script:
				for method: Dictionary in (script as Script).get_script_method_list():
					if String(method.get("name", "")) == "window_viewers":
						_occ_script = script
						_occ_state = 1
						break
	return _occ_script if _occ_state == 1 else null


## Darf dieser Insasse bezeugen? Kopf in der Welt; eine echte Figur wach, nicht bekehrt, kein Psycho, nicht zerfallend –
## und kein Agent und kein Gefolgsmann (die Seite des Spielers sitzt auch im Wagen, bezeugt aber nichts gegen sich selbst).
static func _window_ok(entry: Dictionary) -> bool:
	var head = entry.get("head")
	# is_instance_valid ZUERST: „is“ auf einem freigegebenen Knoten ist ein Skriptfehler (Flugstreife entfernt, Liste noch alt)
	if not is_instance_valid(head) or not (head is Node3D) or not (head as Node3D).is_inside_tree():
		return false
	var person = entry.get("person")
	if person == null:
		return String(entry.get("role", "")) != "agent"
	if not is_instance_valid(person):
		return false
	if person.has_method("set_disguised") or person.get("persuaded_by") != null:
		return false
	if person.get("is_dead") == true or person.get("is_down") == true or person.has_meta("dissolving"):
		return false
	var psycho = person.get("psycho_time")
	return psycho == null or float(psycho) <= 0.0


## Blickrichtung des Insassen (waagerecht, Länge 1): der Kopf – dreht er sich, schwenkt der Kegel mit. ZERO = rundum.
static func window_dir(entry: Dictionary) -> Vector3:
	var head = entry.get("head")
	if not is_instance_valid(head) or not (head is Node3D) or not (head as Node3D).is_inside_tree():
		return Vector3.ZERO
	var z := (head as Node3D).global_transform.basis.z
	var f := Vector3(-z.x, 0.0, -z.z)
	var length := f.length()
	return f / length if length > 0.0001 else Vector3.ZERO


## Kämpft der Insasse (echte Figur im Gefecht)? Dann rundum wie zu Fuß. Gedachte Insassen haben immer einen Kegel.
static func window_alerted(entry: Dictionary) -> bool:
	var person = entry.get("person")
	return person != null and is_instance_valid(person) and alerted(person)


static func window_half_angle_deg(entry: Dictionary) -> float:
	if window_alerted(entry):
		return 180.0
	return Config.VISION_CONE_DEG_ARMED if bool(entry.get("armed", false)) else Config.VISION_CONE_DEG


## Kopf in der Welt (Ursprung von Kegel und Sichtstrahl). INF = kein Kopf – auch, wenn er im selben Bild aus dem Baum genommen
## wurde (Wrack: CarOccupants.strip; die Liste gilt je Bild).
static func window_eye(entry: Dictionary) -> Vector3:
	var head = entry.get("head")
	if not is_instance_valid(head) or not (head is Node3D) or not (head as Node3D).is_inside_tree():
		return Vector3.INF
	return (head as Node3D).global_position


## Sitzt target in DIESEM Wagen (oder ist es der Insasse selbst)? Dann zählt er nicht als gesehen.
static func _same_vehicle(entry: Dictionary, target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target == entry.get("person"):
		return true
	var car = target.get("in_vehicle")
	if car == null:
		return false
	if car == entry.get("vehicle"):
		return true
	var node = car.get("node") if car is Object else null
	return node != null and node == entry.get("root")


## Liegt point im Kegel des Insassen (waagerecht, ohne Strahl)? Ganz nah und im Gefecht immer.
static func window_in_cone(entry: Dictionary, point: Vector3, eye := Vector3.INF) -> bool:
	if window_alerted(entry):
		return true
	var from := window_eye(entry) if eye == Vector3.INF else eye
	var dx := point.x - from.x
	var dz := point.z - from.z
	var d2 := dx * dx + dz * dz
	if d2 <= Config.VISION_CLOSE * Config.VISION_CLOSE:
		return true
	var f := window_dir(entry)
	if f == Vector3.ZERO:
		return true
	var c := _cos_armed if bool(entry.get("armed", false)) else _cos_civil
	return f.x * dx + f.z * dz >= c * sqrt(d2)


## DER EIGENE WAGEN verdeckt: Über die Wagenmitte hinweg sieht der Insasse nur schräg nach vorn/hinten (WINDOW_ACROSS –
## die andere Seite gehört dem Insassen dort), steil nach oben ist das Dach (WINDOW_UP_DEG), steil nach unten Tür und Boden
## (WINDOW_DOWN_DEG). dir_x/dir_z = waagerechte Richtung vom Kopf zum Ziel, dy = Höhe des Ziels über dem Kopf.
static func window_frame_ok(entry: Dictionary, eye: Vector3, dir_x: float, dir_z: float, dy: float) -> bool:
	var flat := sqrt(dir_x * dir_x + dir_z * dir_z)
	if flat < 0.01:
		return false   # senkrecht über oder unter dem Kopf: Dach bzw. Boden
	var pitch := atan2(dy, flat)
	if pitch > deg_to_rad(WINDOW_UP_DEG) or pitch < -deg_to_rad(WINDOW_DOWN_DEG):
		return false
	var root = entry.get("root")
	if not is_instance_valid(root) or not (root is Node3D) or not (root as Node3D).is_inside_tree():
		return true
	var x := (root as Node3D).global_transform.basis.x
	var right := Vector2(x.x, x.z)
	if right.length_squared() < 0.0001:
		return true
	right = right.normalized()
	var rel := eye - (root as Node3D).global_position
	var lateral := rel.x * right.x + rel.z * right.y
	if absf(lateral) < WINDOW_SIDE_MIN:
		return true
	var across := -(dir_x * right.x + dir_z * right.y) * signf(lateral)
	return across <= WINDOW_ACROSS * flat


## SIEHT der Insasse den Punkt point (Füße des Beobachteten)? Dieselbe Regel wie sees(): Reichweite (mit Höhe, vom Kopf
## gemessen) -> eigener Wagen -> Kegel (cone = false: rundum) -> im Haus nur nah -> Sichtstrahl gegen LAYER_BUILDINGS.
## Wer im selben Wagen sitzt, zählt nie.
static func window_sees(entry: Dictionary, point: Vector3, reach: float, space: PhysicsDirectSpaceState3D = null,
		interiors = null, target = null, cone := true) -> bool:
	var eye := _window_pre(entry, point, reach, interiors, target, cone)
	return eye.is_finite() and _window_ray(eye, point, space)


## Alles vor dem Sichtstrahl (billig, ohne Strahl): Kopf da, nicht derselbe Wagen, Reichweite mit Höhe, eigener Wagen, Kegel,
## Innenraum. Liefert den Kopf (Ursprung des Strahls) oder INF = sieht es nicht. Die Strahlbudgets (_first_window,
## window_witness_count) zählen erst danach – wer schon hier scheitert, kostet nichts (wie first_witness zu Fuß).
static func _window_pre(entry: Dictionary, point: Vector3, reach: float, interiors, target, cone: bool) -> Vector3:
	var eye := window_eye(entry)
	if eye == Vector3.INF or _same_vehicle(entry, target):
		return Vector3.INF
	var distance := eye.distance_to(point)
	if distance > reach and not in_reach(eye - Vector3.UP * Config.VISION_EYE, eye, point, reach):
		return Vector3.INF
	var aim := point + Vector3.UP * Config.VISION_AIM
	if not window_frame_ok(entry, eye, aim.x - eye.x, aim.z - eye.z, aim.y - eye.y):
		return Vector3.INF
	if cone and not window_in_cone(entry, point, eye):
		return Vector3.INF
	if interiors != null and target != null and is_instance_valid(target) \
			and not interiors.visible_inside(target, null, distance):
		return Vector3.INF
	return eye


## Der Sichtstrahl vom Kopf zum Ziel (Brust) gegen LAYER_BUILDINGS; ohne space: frei.
static func _window_ray(eye: Vector3, point: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if space == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
	return space.intersect_ray(query).is_empty()


## Erster Insasse am Fenster, der point sieht (für first_witness). exclude gilt für die echten Figuren im Wagen.
## Strahlen nur bis rays_left – gezählt erst, wenn alle billigen Prüfungen bestanden sind (_window_pre); ohne space zählt die
## Sicht ohne Strahl (wie first_witness).
static func _first_window(point: Vector3, reach: float, space: PhysicsDirectSpaceState3D, interiors, target,
		exclude: Array, rays_left: int):
	var list := window_viewers()
	if list.is_empty():
		return null
	var far := reach * max_height_factor()
	for entry: Dictionary in list:
		var person = entry.get("person")
		if person != null and exclude.has(person):
			continue
		var head_at := window_eye(entry)
		if head_at == Vector3.INF or Vector2(point.x - head_at.x, point.z - head_at.z).length() > far:
			continue
		var eye := _window_pre(entry, point, reach, interiors, target, true)
		if not eye.is_finite():
			continue
		if space != null:
			if rays_left <= 0:
				break
			rays_left -= 1
		if _window_ray(eye, point, space):
			return witness_of(entry)
	return null


## Alle Insassen am Fenster, die pos sehen: Vector2i(Anzahl, davon Polizei). Für Zählungen wie notoriety._witnesses –
## dort einfach dazuzählen. cone = false: rundum (Hörbares). Höchstens max_rays Sichtstrahlen (gezählt nach _window_pre).
static func window_witness_count(pos: Vector3, reach: float, space: PhysicsDirectSpaceState3D, interiors = null,
		target = null, cone := true, max_rays := 8) -> Vector2i:
	var count := 0
	var police := 0
	var list := window_viewers()
	if list.is_empty():
		return Vector2i.ZERO
	var far := reach * max_height_factor()
	for entry: Dictionary in list:
		var head_at := window_eye(entry)
		if head_at == Vector3.INF or Vector2(pos.x - head_at.x, pos.z - head_at.z).length() > far:
			continue
		var eye := _window_pre(entry, pos, reach, interiors, target, cone)
		if not eye.is_finite():
			continue
		if space != null:
			if max_rays <= 0:
				break
			max_rays -= 1
		if _window_ray(eye, pos, space):
			count += 1
			if String(entry.get("role", "")) == Config.ROLE_POLICE:
				police += 1
	return Vector2i(count, police)


## Insassen-Eintrag -> Zeuge (für first_witness und Aufrufer, die einen Gegenstand mit role brauchen).
static func witness_of(entry: Dictionary) -> WindowWitness:
	var w := WindowWitness.new()
	w.role = String(entry.get("role", ""))
	w.faction = String(entry.get("faction", ""))
	w.person = entry.get("person")
	w.vehicle = entry.get("vehicle")
	var root = entry.get("root")
	w.root = root if is_instance_valid(root) and root is Node3D else null
	var head = entry.get("head")
	w.head = head if is_instance_valid(head) and head is Node3D else null
	w.seat = int(entry.get("seat", -1))
	w.armed = bool(entry.get("armed", false))
	w.global_position = window_eye(entry)
	return w


## Statische Zustände verwerfen (Szenenwechsel, Beenden): Die Liste hält Knoten, _occ_script das Skript car_occupants.gd
## (ein Skript in einer statischen Variablen eines anderen wird beim Beenden nie frei – samt allem, was es vorlädt).
## Aufgerufen aus vision_cones._exit_tree und car_occupants._exit_tree.
static func release() -> void:
	_wv_list = []
	_wv_frame = -1
	_occ_script = null
	_occ_state = 0
	window_source = Callable()


# ==============================================================================
#  VERSUS-NEBEL (Multiplayer Stufe 4, 2026-11-18)
# ==============================================================================

## Multiplayer Stufe 4 (2026-11-18), VERTRAG mp4 4.1/4.3: SIEHT der Agent observer den Punkt point (Füße des Beobachteten, im Wagen
## dessen presence_point)? Die Sehregel des VERSUS-Nebels (match_versus) – dieselben Stufen wie sees(..., cone = false), nur ohne
## can_witness (ein Agent ist kein Zeuge): lebend und nicht im Zerfall; im Wagen schaut er vom Wagen aus (presence_point), sonst von
## den Füßen; Reichweite mit Höhe (in_reach), im Haus nur nah (interiors.visible_inside, wenn interiors und target da), Sichtstrahl
## gegen LAYER_BUILDINGS (nur mit space). Im Einzelspieler ruft das niemand.
static func sees_from(observer, point: Vector3, reach: float, space: PhysicsDirectSpaceState3D = null, interiors = null,
		target = null) -> bool:
	if observer == null or not is_instance_valid(observer) or not (observer is Node3D):
		return false
	if observer.get("is_dead") == true or (observer as Node).has_meta("dissolving"):
		return false
	var feet: Vector3 = (observer as Node3D).global_position
	if observer.get("in_vehicle") != null and observer.has_method("presence_point"):
		feet = observer.call("presence_point")
	var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
	var distance := eye.distance_to(point)
	if distance > reach and not in_reach(feet, eye, point, reach):
		return false
	if interiors != null and target != null and is_instance_valid(target) \
			and not interiors.visible_inside(target, observer, distance):
		return false
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			return false
	return true
