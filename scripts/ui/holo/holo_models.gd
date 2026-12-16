extends RefCounted
## holo_models.gd – DIE MODELLE DER HOLOGRAMME (Nutzerwünsche 2026-10-05: „im Menü … wird mir das 3D-Modell als
## Hologramm drehend langsam angezeigt“ und „das kannst du direkt in der TARGET-Tab bei den Cams anzeigen“): baut ein
## Ding der Mission als 3D-Knoten OHNE Stadt – im Menü steht keine. holo_cam.gd stellt ihn in eine eigene kleine Welt
## und überzieht ihn mit dem Hologramm-Material; hier entsteht nur die Form.
##
## WAS JEDES DING ZEIGT (spec.type, Baupläne aus spec_for_thing / spec_for_agent / spec_for_marker)
##   person    Figur der Mission: dieselbe Figur wie im Spiel für Rolle und Waffe, gebaut wie editor_markers.
##             _figure_marker (Würfel aus der Kennung, 30 % Frauen – nur in zivilen Rollen –, Größe gewürfelt) – der
##             Autor sieht im Briefing dasselbe Gesicht wie im Editor. Bewaffnete tragen die Waffe gezogen im Anschlag
##             (WeaponModel, Armhaltung wie walker/WeaponModel.mount) – unbewaffnet hängen die Arme.
##   spider    MILITIA SPIDER: das echte Modell (spider_model.gd) in Ruhestellung, ohne Bauchlicht
##   vehicle   POLIZEIFAHRZEUG (Streifenwagen, Bulli, Flugstreife): das SW-Modell (VehicleBuilder.model_body), keine Figur
##   agent     Agent des Trupps im Körper der gespielten Seite (PlayerFaction.look_role), Würfel "AGENT-<Platz>" wie
##             squad.build_body – kein Wurf vor dem Bau, 1,8 m, männlich – mit der Waffe in der Hand
##   object    Original-Objekt: SwarsObjects.instantiate(asset, true, "none") im Maßstab der Mission (eine Kopie über
##             _copy, nie duplicate() – siehe swars_objects.gd)
##   item      Waffe am Boden: WeaponModel.build; Missionsgegenstand (Koffer, Datenkern – cargo.gd): Cargo.build, aufrecht am
##             Griff hängend wie in der Hand des Agenten
##   prop      Straßenmöbel: eine schlichte Form je Sorte (Laterne, Kübel, Bank …). Die echten Bauteile hängen an Straßen-
##             und Blockbauer der Stadt (city_edits.build_prop), die es hier nicht gibt.
##   beacon    Zone oder Marker des Autors: Leuchtfeuer aus Bodenringen, Lichtsäule und Raute bzw. Schwebering
##   unknown   und jeder Fehlschlag: Drahtwürfel mit Meta "holo_fallback" (holo_cam schreibt NO SCAN DATA dazu)
##
## EINE INSTANZ JE BRIEFING: Sie hält die Bauwerkzeuge (MaterialLibrary + HumanoidBuilder kosten gemessen ~100 ms beim
## ersten Mal – darum erst beim ersten Bedarf) und die gebauten Modelle, solange das Briefing offen ist.
##   take(spec)            baut höchstens EIN Modell je Bild: Ein Original-Objekt kostet beim ersten Lesen bis 150 ms,
##                         fünf Akten auf einmal wären ein spürbarer Hänger beim Öffnen des Reiters. null = nächstes Bild.
##   give_back(key, node)  Kamera geht (Scan-Karte ersetzt, Bildschirm zu): Modell zurück in den Vorrat – derselbe
##                         Klick noch einmal baut nicht neu.
##   release()             alles frei. Mit release_statics auch die statischen Zwischenspeicher, die das Briefing selbst
##                         gefüllt hat (Original-Objekte, Spinne, Grundformen): Im Menü räumt sie sonst niemand ab, und
##                         Godot meldet beim Beenden Lecks (im Spiel macht das combat._exit_tree). In der Editor-Vorschau
##                         bleibt das aus – dort gehören sie dem Editor, der sie beim Schließen selbst freigibt.
##   shared(key, code)     Shader der Kameras – einmal je Briefing übersetzt, nicht je Kamera.
## Eigener Würfel: Kein Zug fällt aus einem Stadt-Würfel (im Editor bliebe dessen Stadt sonst nicht dieselbe).
##
## HINWEISE AN DIE KAMERA (Metas am gelieferten Knoten bzw. an Teilen, holo_cam.gd liest sie – Polish 2026-10-05, dritter
## Durchgang: Konsole und Tank wirkten wie massive, bemalte Klötze statt wie Hologramme):
##   holo_yaw     Anfangsdrehung des Drehtellers (siehe YAW_*)
##   holo_facet   0..1 – so eben rechnet die Kamera die Flächen (Original-Objekte 1, Straßenmöbel OBJECT_FACET_PROP):
##                große ebene Flächen bleiben dunkel, Umriss und Kanten tragen das Bild
##   holo_points  PackedVector3Array, die echten Ecken (Knotenraum) – der Bildausschnitt rechnet mit ihnen statt mit den
##                Ecken der Hüllboxen (ein Achteck-Tank ist schmaler als die Diagonale seiner Box)
##   holo_axis    Vector2 (x, z im Knotenraum): Drehachse statt Mitte der Hüllbox – Figuren drehen sich um ihre Füße,
##                auch wenn die Waffe im Anschlag die Box nach vorn verlängert (sonst kreiste der Körper um die Waffe)
##   holo_edges   an einem Linien-Mesh (edge_lines): Knickkanten, die als helle Linien leuchten
##   holo_accent  an der Waffe in der Hand: leuchtet heller, damit sie sich neben dem Körper lesen lässt

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
## Missionsgegenstände (items[] mit Koffer-Kennung): reine Daten + mesh_factory, kein Zyklus
const Cargo = preload("res://scripts/data/cargo.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")

## Baukästen erst beim ersten Bedarf laden (load statt preload): Das Hauptmenü lädt briefing_screen.gd beim Start, und
## Figuren-, Material- und Spinnenbaukasten samt ihren Shadern sollen den Menüstart nicht verlängern.
const MATERIAL_LIBRARY := "res://scripts/util/material_library.gd"
const BUILD_CONTEXT := "res://scripts/util/build_context.gd"
const HUMANOID_BUILDER := "res://scripts/characters/humanoid_builder.gd"
const WEAPON_MODEL := "res://scripts/characters/weapon_model.gd"
const SPIDER_MODEL := "res://scripts/characters/spider_model.gd"
const MESH_FACTORY := "res://scripts/util/mesh_factory.gd"

const PERSON := "person"
const SPIDER := "spider"
const VEHICLE := "vehicle"
## POLIZEIFAHRZEUG der Mission (units kind "police_vehicle", Review 2026-10-21: das Holo zeigte eine Figur): das echte
## SW-Modell wie im Editor (editor_police_tool.MODELS – Streifenwagen und Flugstreife #08, Bulli #09)
const VEHICLE_BUILDER := "res://scripts/vehicles/vehicle_builder.gd"
const VEHICLE_MODELS := {"car": 8, "van": 9, "flyer": 8}
const AGENT := "agent"
const OBJECT := "object"
const ITEM := "item"
const PROP := "prop"
const BEACON := "beacon"
const UNKNOWN := "unknown"

## Rollen, die das Spiel kennt (mission_runner.ROLES) – eine unbekannte wird Miliz wie dort
const ROLES := [Config.ROLE_AGENT, Config.ROLE_CIVILIAN, Config.ROLE_DOCTOR, Config.ROLE_PUNK, Config.ROLE_POLICE,
	Config.ROLE_SOLDIER, Config.ROLE_ZEALOT, Config.ROLE_PRIEST, Config.ROLE_RIVAL_AGENT, Config.ROLE_HOSTESS]
## Rollen mit Geschlechtswurf: 30 % gewürfelte Frauen (dieselbe Regel und Reihenfolge der Würfe wie editor_markers._figure_marker).
## Frau wird davon nur, wer zivil oder Unguided ist (Config.can_be_female, Nutzer 2026-10-13) – den Rest macht humanoid_builder.build aus dem Wurf
## zum Mann, mit denselben Würfeln wie vorher.
const MIXED_ROLES := [Config.ROLE_PUNK, Config.ROLE_ZEALOT, Config.ROLE_RIVAL_AGENT, Config.ROLE_CIVILIAN,
	Config.ROLE_HOSTESS, Config.ROLE_DOCTOR]
## Maßstab der Original-Objekte wie in der Zusammenfassung (briefing_data._objects)
const SCALE_MIN := 0.05
const SCALE_MAX := 20.0
## Anfangsdrehung des Drehtellers (Meta "holo_yaw"): Figuren, Spinne und Waffen schauen nach −Z – also von der Kamera
## weg; um 180° gedreht zeigen sie zuerst ihr Gesicht. Original-Objekte haben ihre Vorderseite schon bei +Z.
const YAW_FRONT_NEG_Z := PI
const YAW_SIDE := PI * 0.5

## Straßenmöbel: Maße der schlichten Formen (Meter)
const LAMP_HEIGHT := 5.6
const BENCH := Vector3(1.8, 0.45, 0.5)
## Ebene Flächen (Meta "holo_facet"): Straßenmöbel etwas weicher als Original-Objekte – Säulen und Kugeln sind rund
## gebaut, voll eben gerechnet stünden ihre 24 Segmente als Streifen da
const OBJECT_FACET := 1.0
const OBJECT_FACET_PROP := 0.8
const ITEM_FACET := 0.5
## Knickkante (edge_lines): ab diesem Winkel zwischen zwei Flächen leuchtet ihre gemeinsame Kante. 30° lässt die
## Segmente runder Formen (15–18°) glatt und nimmt jede echte Kante (Achteck 45°, Quader 90°).
const CREASE_DEG := 30.0
## Ecken zusammenführen (Meter): Die glb-Netze tragen je Fläche eigene Ecken (Normalen, UV) – ohne Zusammenführen hätte
## keine Kante zwei Flächen, und jede Dreieckskante wäre ein „Rand“
const WELD := 0.001
## Mehr Linien als das wären ein Drahtknäuel statt eines Umrisses (dichte Formen): dann nur Flächen und Fresnel
const EDGE_MAX := 4000

var release_statics := true

var _idle := {}                   # Schlüssel -> Node3D (gebaut, gerade in keiner Kamera)
var _built: Array[Node3D] = []    # alles, was je gebaut wurde (release gibt frei, was niemandem mehr gehört)
var _frame := -1                  # Bild des letzten Baus (höchstens einer je Bild)
var _rng := RandomNumberGenerator.new()
var _mats = null                  # MaterialLibrary (material_library.gd) – erst beim ersten Bedarf
var _humans = null                # HumanoidBuilder (humanoid_builder.gd)
var _weapon_model: GDScript = null
var _spider_model: GDScript = null
var _shared := {}                 # Schlüssel -> Shader
var _used_objects := false        # SwarsObjects-Zwischenspeicher gefüllt
var _used_spider := false         # Spinnen-Meshes gebaut
var _used_meshes := false         # Grundformen (MeshFactory) über Figuren/Waffen gefüllt
var _used_vehicles := false       # Fahrzeugmodelle (VehicleBuilder-Vorrat) gebaut


# ==============================================================================
#  BAUPLÄNE
# ==============================================================================

## Ding der Mission (Kennung aus units / items / zones / city.objects / city.props) -> Bauplan. Unbekannt oder leer =
## Drahtwürfel. key fasst alles, was das Aussehen bestimmt: Ändert der Autor in der Editor-Vorschau Rolle oder Waffe,
## passt das alte Modell im Vorrat nicht mehr und wird nicht wiederverwendet.
static func spec_for_thing(data: Dictionary, thing: String) -> Dictionary:
	var kind := MissionData.thing_kind(data, thing)
	var entry := MissionData.find_thing(data, thing)
	match kind:
		"unit":
			if MissionData.is_spider(entry):
				return {"key": "spider", "type": SPIDER}
			if MissionData.is_police_vehicle(entry):
				var vehicle := MissionData.vehicle_of(entry)
				return {"key": "vehicle|" + vehicle, "type": VEHICLE, "vehicle": vehicle}
			var role := str(entry.get("role", Config.ROLE_SOLDIER))
			if not ROLES.has(role):
				role = Config.ROLE_SOLDIER
			# unbewaffnet wie im Spiel (mission_runner._spawn_now): unbekannte Waffe oder Zivilist
			var weapon := str(entry.get("weapon", ""))
			if not Weapons.WEAPONS.has(weapon) or str(entry.get("team", "")) == MissionData.TEAM_CIVILIAN:
				weapon = ""
			return {"key": "person|%s|%s|%s" % [role, weapon, thing], "type": PERSON, "role": role, "weapon": weapon,
				"seed": thing}
		"item":
			var weapon := str(entry.get("weapon", ""))
			return {"key": "item|" + weapon, "type": ITEM, "weapon": weapon}
		"object":
			var asset := str(entry.get("asset", ""))
			var scale := clampf(float(entry.get("scale", 1.0)), SCALE_MIN, SCALE_MAX)
			return {"key": "object|%s|%.3f" % [asset, scale], "type": OBJECT, "asset": asset, "scale": scale}
		"prop":
			var sort := str(entry.get("kind", ""))
			return {"key": "prop|" + sort, "type": PROP, "prop": sort}
		"zone":
			return {"key": "beacon|zone", "type": BEACON, "marker": false}
	return {"key": UNKNOWN, "type": UNKNOWN}


## Agent des Trupps (slot 0..3) im Körper der gespielten Seite, hand = Waffe in der Hand ("" = leere Hand)
static func spec_for_agent(slot: int, faction: String, hand: String) -> Dictionary:
	var role := PlayerFaction.look_role(PlayerFaction.sanitize(faction))
	if not Weapons.WEAPONS.has(hand):
		hand = ""
	return {"key": "agent|%s|%d|%s" % [role, slot, hand], "type": AGENT, "role": role, "weapon": hand,
		"seed": "AGENT-%d" % slot}


## Marker des Autors ohne Ding: Leuchtfeuer mit Raute (die Form des Kartenmarkers)
static func spec_for_marker() -> Dictionary:
	return {"key": "beacon|marker", "type": BEACON, "marker": true}


# ==============================================================================
#  VORRAT
# ==============================================================================

## Modell nach Bauplan: aus dem Vorrat, sonst neu gebaut – höchstens ein Neubau je Bild (null = im nächsten Bild noch
## einmal fragen). force: trotzdem jetzt bauen.
func take(spec: Dictionary, force := false) -> Node3D:
	var key := str(spec.get("key", UNKNOWN))
	var idle: Variant = _idle.get(key)
	_idle.erase(key)
	# erst prüfen, ob es noch lebt: `is` auf einem freigegebenen Objekt ist in Godot 4 ein Laufzeitfehler
	if is_instance_valid(idle) and idle is Node3D and (idle as Node3D).get_parent() == null:
		return idle
	var frame := Engine.get_process_frames()
	if not force and frame == _frame:
		return null
	_frame = frame
	var node := _build(spec)
	if node == null:
		node = wire_cube()
	_built.append(node)
	return node


## Modell zurück in den Vorrat (aus seiner Kamera gelöst). Liegt dort schon eins mit demselben Schlüssel, geht dieses weg.
func give_back(key: String, node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	var held: Variant = _idle.get(key)
	if is_instance_valid(held) and held != node:
		_built.erase(node)
		node.free()   # nie im Baum gewesen seit dem Lösen, gehört niemandem mehr
		return
	_idle[key] = node
	# Auch nach einem release() (Bildschirm wird gerade freigegeben: erst release, dann gehen die Kameras) bleibt es
	# so in der Liste, die das nächste release abräumt
	if not _built.has(node):
		_built.append(node)


## Alles freigeben, was gerade keiner Kamera gehört, dazu die Bauwerkzeuge – siehe Kopf. Danach wieder benutzbar
## (ein Bildschirm, der erneut in den Baum kommt, baut von vorn).
func release() -> void:
	# ungetypte Liste: Modelle, die mit ihrer Kamera gegangen sind, liegen hier schon freigegeben
	var owned: Array = []
	owned.append_array(_built)
	owned.append_array(_idle.values())
	for node: Variant in owned:
		if is_instance_valid(node) and (node as Node3D).get_parent() == null:
			(node as Node3D).free()
	_built.clear()
	_idle.clear()
	_shared.clear()
	_mats = null
	_humans = null
	if release_statics:
		if _used_objects:
			SwarsObjects.release()
		if _used_spider and _spider_model != null:
			_spider_model.call("release")
		if _used_meshes:
			(load(MESH_FACTORY) as GDScript).call("release")
		if _used_vehicles:
			(load(VEHICLE_BUILDER) as GDScript).call("release")
	_used_objects = false
	_used_spider = false
	_used_meshes = false
	_used_vehicles = false


## Geteilter Shader der Kameras (Schlüssel -> einmal übersetzt)
func shared(key: String, code: String) -> Shader:
	var shader: Variant = _shared.get(key)
	if shader is Shader:
		return shader
	var made := Shader.new()
	made.code = code
	_shared[key] = made
	return made


# ==============================================================================
#  BAU
# ==============================================================================

func _build(spec: Dictionary) -> Node3D:
	match str(spec.get("type", UNKNOWN)):
		PERSON:
			return _figure(str(spec.get("role", Config.ROLE_SOLDIER)), str(spec.get("seed", "")),
				str(spec.get("weapon", "")), false)
		AGENT:
			return _figure(str(spec.get("role", Config.ROLE_AGENT)), str(spec.get("seed", "")),
				str(spec.get("weapon", "")), true)
		SPIDER:
			return _spider()
		VEHICLE:
			return _vehicle(str(spec.get("vehicle", "car")))
		OBJECT:
			return _object(str(spec.get("asset", "")), float(spec.get("scale", 1.0)))
		ITEM:
			return _item(str(spec.get("weapon", "")))
		PROP:
			return _prop(str(spec.get("prop", "")))
		BEACON:
			return _beacon(bool(spec.get("marker", false)))
	return null


## Bauwerkzeuge beim ersten Bedarf: MaterialLibrary mit eigenem Würfel (zieht beim Anlegen Fassadenmuster – aus
## unserem Würfel, nie aus dem einer Stadt), Kontext ohne Lichtanimation (Figuren brauchen keine), Figurenbaukasten.
func _tools() -> void:
	if _humans != null:
		return
	_rng.seed = hash("HOLO-MODELS")
	_mats = (load(MATERIAL_LIBRARY) as GDScript).new(_rng)
	var ctx: Variant = (load(BUILD_CONTEXT) as GDScript).new(_rng, _mats, null)
	_humans = (load(HUMANOID_BUILDER) as GDScript).new(ctx)
	_weapon_model = load(WEAPON_MODEL) as GDScript
	_used_meshes = true


## Figur wie editor_markers._figure_marker: Würfel aus seed_text, dann (nicht für Agenten) Geschlecht und Größe
## gewürfelt, gebaut. squad_look: Agent – kein Wurf vor dem Bau, Agentengröße, männlich (squad.build_body).
func _figure(role: String, seed_text: String, weapon: String, squad_look: bool) -> Node3D:
	_tools()
	var holder := Node3D.new()
	holder.name = "HoloFigure"
	var figure := Node3D.new()
	figure.name = "Figure"
	holder.add_child(figure)
	_rng.seed = hash(seed_text)
	var rolled_female := false   # der WURF – build() baut nur in zivilen Rollen eine Frau daraus (Config.can_be_female)
	var height := Config.AGENT_HEIGHT
	if not squad_look:
		rolled_female = role != Config.ROLE_POLICE and _rng.randf() < 0.3 and role in MIXED_ROLES
		height = 1.8 if role == Config.ROLE_AGENT else _rng.randf_range(1.66, 1.86)
	var rig: Dictionary = _humans.build(figure, height, role, rolled_female)
	if weapon != "" and Weapons.WEAPONS.has(weapon):
		_arm(rig, weapon, height / 1.8)
	holder.set_meta("holo_yaw", YAW_FRONT_NEG_Z)
	holder.set_meta("holo_axis", Vector2.ZERO)   # um die Füße drehen, nicht um die Mitte samt Waffe
	return holder


## Waffe gezogen in die rechte Hand (Lage wie WeaponModel.mount) und die Arme in die Haltung, die walker daraus macht:
## Anschlag bzw. locker tief gehaltene Ausrüstung, bei Langwaffen stützt die linke Hand den Lauf.
func _arm(rig: Dictionary, weapon: String, s: float) -> void:
	var arms: Array = rig.get("arms", [])
	var elbows: Array = rig.get("elbows", [])
	if arms.size() < 2:
		return
	var gun: Node3D = _weapon_model.call("build", weapon, _mats)
	if gun == null:
		return
	var hand: Node3D = elbows[1] if elbows.size() == 2 else arms[1]
	gun.set_meta("holo_accent", true)   # die Kamera lässt sie heller leuchten als den Körper
	hand.add_child(gun)
	gun.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), (_weapon_model.call("gun_seat", rig, weapon) as Vector3) * s)
	_weapon_model.call("set_hand", rig, 1, true)
	gun.scale = Vector3.ONE * s
	var low: bool = _weapon_model.call("is_carried_low", weapon)
	# Haltungswinkel aus weapon_model.gd (dieselben Zahlen, die walker im Spiel setzt)
	var pose := _weapon_model.get_script_constant_map()
	(arms[1] as Node3D).rotation.x = float(pose["CARRY_ARM_POSE"] if low else pose["AIM_ARM_POSE"])
	if elbows.size() == 2:
		(elbows[1] as Node3D).rotation.x = float(pose["CARRY_ELBOW_POSE"] if low else pose["AIM_ELBOW_POSE"])
	if str(_weapon_model.call("holster_slot", weapon)) == "back":
		(arms[0] as Node3D).rotation.x = float(pose["SUPPORT_ARM_POSE"])
		(arms[0] as Node3D).rotation.z = float(pose["SUPPORT_INWARD"])
		if elbows.size() == 2:
			(elbows[0] as Node3D).rotation.x = float(pose["SUPPORT_ELBOW_POSE"])
		# echte Hände: Langwaffe eingezogen, Stützhand an den Vorderschaft (dieselbe Rechnung wie im Spiel) und als Faust
		if bool(_weapon_model.call("rifle_hold", rig, weapon)):
			var seat: Transform3D = _weapon_model.call("rifle_seat", rig, weapon)
			gun.transform = Transform3D(seat.basis, seat.origin * s)
			gun.scale = Vector3.ONE * s
			(arms[1] as Node3D).rotation.x = float(pose["RIFLE_ARM_POSE"])
			(arms[1] as Node3D).rotation.z += float(pose["RIFLE_INWARD"])
			(elbows[1] as Node3D).rotation.x = float(pose["RIFLE_ELBOW_POSE"])
		var sp: Vector3 = _weapon_model.call("support_pose", rig, weapon)
		if sp != Vector3.ZERO:
			(arms[0] as Node3D).rotation.x = sp.x
			(arms[0] as Node3D).rotation.z = sp.z
			(elbows[0] as Node3D).rotation.x = sp.y
		_weapon_model.call("set_hand", rig, 0, true)


func _spider() -> Node3D:
	_tools()
	if _spider_model == null:
		_spider_model = load(SPIDER_MODEL) as GDScript
	var model: Dictionary = _spider_model.call("build", _mats)
	var root: Variant = model.get("root")
	if not (root is Node3D):
		return null
	_used_spider = true
	# Das rote Bauchlicht leuchtet in der eigenen Welt ohnehin nichts an (alles ist unbeleuchtet) – aus
	var light: Variant = model.get("belly_light")
	if light is Light3D:
		(light as Light3D).visible = false
	var holder := Node3D.new()
	holder.name = "HoloSpider"
	holder.add_child(root as Node3D)
	holder.set_meta("holo_yaw", YAW_FRONT_NEG_Z)
	return holder


## POLIZEIFAHRZEUG: der Rumpf des SW-Modells (VehicleBuilder.model_body – dieselbe Form wie Verkehr und Editor-Marke), längs
## quer zur Kamera gedreht wie eine Waffe: man sieht zuerst die Seite mit Türen und Leuchtbalken. Keine Kantenlinien: die
## Dreiecke stünden nur auf der Grafikkarte (surface_get_arrays läse zurück) – Flächen und Fresnel tragen das Bild.
func _vehicle(kind: String) -> Node3D:
	_tools()
	var builder := load(VEHICLE_BUILDER) as GDScript
	if builder == null:
		return null
	var body: Variant = builder.call("model_body", int(VEHICLE_MODELS.get(kind, 8)), _mats)
	if not (body is MeshInstance3D):
		return null
	_used_vehicles = true
	(body as MeshInstance3D).visibility_range_end = 0.0
	var holder := Node3D.new()
	holder.name = "HoloVehicle"
	holder.add_child(body as MeshInstance3D)
	holder.set_meta("holo_yaw", YAW_SIDE)
	holder.set_meta("holo_facet", OBJECT_FACET)
	return holder


func _object(asset: String, scale: float) -> Node3D:
	if asset == "" or SwarsObjects.entry(asset).is_empty():
		return null
	_used_objects = true
	var model := SwarsObjects.instantiate(asset, true, "none")
	if model == null:
		return null
	var s := clampf(scale, SCALE_MIN, SCALE_MAX)
	model.scale = Vector3.ONE * s
	var holder := Node3D.new()
	holder.name = "HoloObject"
	holder.add_child(model)
	holder.set_meta("holo_yaw", 0.0)
	holder.set_meta("holo_facet", OBJECT_FACET)
	# Dreiecke aus den CPU-Daten der glb (SwarsObjects.faces, Objektraum = Raum der Kopie bei Maßstab 1) – nie über
	# surface_get_arrays, das läse von der Grafikkarte zurück
	var source := SwarsObjects.faces(asset)
	if not source.is_empty():
		var tris := PackedVector3Array()
		tris.resize(source.size())
		for i in source.size():
			tris[i] = source[i] * s
		_mark_shape(holder, tris)
	return holder


func _item(weapon: String) -> Node3D:
	if Cargo.has(weapon):
		return _cargo(weapon)
	if not Weapons.WEAPONS.has(weapon):
		return null
	_tools()
	var gun: Node3D = _weapon_model.call("build", weapon, _mats)
	if gun == null:
		return null
	var holder := Node3D.new()
	holder.name = "HoloItem"
	holder.add_child(gun)
	holder.set_meta("holo_yaw", YAW_SIDE)   # Lauf quer zur Kamera: die Waffe zeigt zuerst ihr Profil
	holder.set_meta("holo_facet", ITEM_FACET)   # kantig gebaut, aber klein – halb eben wie die Waffe in der Hand
	return holder


## MISSIONSGEGENSTAND: der Koffer, wie er in der Hand hängt (Griff oben, Ursprung = Griff – cargo.gd). Direkt über
## Cargo.build statt über WeaponModel: dasselbe Modell, ohne dass das Briefing vom Stand von weapon_model.gd abhängt.
## Quer gedreht wie eine Waffe: Die Länge (Z) läuft quer zur Kamera, man sieht zuerst die breite Seite mit den Schlössern.
func _cargo(cargo_id: String) -> Node3D:
	_tools()
	var model := Cargo.build(cargo_id, _mats)
	if model == null:
		return null
	var holder := Node3D.new()
	holder.name = "HoloCargo"
	holder.add_child(model)
	holder.set_meta("holo_yaw", YAW_SIDE)
	holder.set_meta("holo_facet", ITEM_FACET)
	return holder


## Straßenmöbel als schlichte Form je Sorte (city_edits.PROP_KINDS). Unbekannte Sorte: Kiste.
func _prop(sort: String) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloProp"
	match sort:
		"street_light":
			_part(root, _cylinder(0.07, 0.11, LAMP_HEIGHT), Vector3(0.0, LAMP_HEIGHT * 0.5, 0.0))
			_part(root, _box(Vector3(1.5, 0.08, 0.1)), Vector3(0.7, LAMP_HEIGHT - 0.1, 0.0))
			_part(root, _box(Vector3(0.55, 0.14, 0.28)), Vector3(1.35, LAMP_HEIGHT - 0.2, 0.0))
		"planter":
			_part(root, _box(Vector3(1.3, 0.55, 1.3)), Vector3(0.0, 0.275, 0.0))
			_part(root, _cylinder(0.09, 0.12, 1.6), Vector3(0.0, 1.35, 0.0))
			_part(root, _sphere(1.0, 1.5), Vector3(0.0, 2.6, 0.0))
		"bench":
			_part(root, _box(BENCH), Vector3(0.0, BENCH.y * 0.5, 0.0))
			_part(root, _box(Vector3(BENCH.x, 0.45, 0.08)), Vector3(0.0, BENCH.y + 0.22, BENCH.z * 0.5 - 0.04))
		"bin":
			_part(root, _cylinder(0.32, 0.32, 0.9), Vector3(0.0, 0.45, 0.0))
		"bag":
			_part(root, _sphere(0.36, 0.55), Vector3(0.0, 0.27, 0.0))
		"bollard":
			_part(root, _cylinder(0.12, 0.14, 0.95), Vector3(0.0, 0.475, 0.0))
		"ad_column":
			_part(root, _cylinder(0.6, 0.6, 3.0), Vector3(0.0, 1.5, 0.0))
			_part(root, _cylinder(0.72, 0.66, 0.25), Vector3(0.0, 3.12, 0.0))
		"vending":
			_part(root, _box(Vector3(1.0, 1.9, 0.8)), Vector3(0.0, 0.95, 0.0))
		"steam_vent":
			_part(root, _box(Vector3(1.2, 0.08, 1.2)), Vector3(0.0, 0.04, 0.0))
			for k in 3:
				_part(root, _cylinder(0.12 + 0.08 * k, 0.06, 0.9), Vector3((k - 1) * 0.3, 0.55 + 0.25 * k, 0.0))
		_:
			_part(root, _box(Vector3(1.0, 1.0, 1.0)), Vector3(0.0, 0.5, 0.0))
	root.set_meta("holo_yaw", 0.4)
	root.set_meta("holo_facet", OBJECT_FACET_PROP)
	_mark_shape(root, _primitive_tris(root))
	return root


## Leuchtfeuer einer Zone bzw. eines Markers: zwei Bodenringe, Lichtsäule, darüber eine Raute (Marker – die Form des
## Kartenmarkers) oder ein schwebender Ring (Zone)
func _beacon(marker: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloBeacon"
	_part(root, _torus(1.3, 0.04), Vector3(0.0, 0.03, 0.0))
	_part(root, _torus(0.72, 0.03), Vector3(0.0, 0.03, 0.0))
	_part(root, _cylinder(0.05, 0.05, 2.2), Vector3(0.0, 1.1, 0.0))
	if marker:
		var gem := SphereMesh.new()
		gem.radius = 0.32
		gem.height = 0.9
		gem.radial_segments = 4
		gem.rings = 2
		_part(root, gem, Vector3(0.0, 2.65, 0.0))
	else:
		_part(root, _torus(0.5, 0.035), Vector3(0.0, 2.3, 0.0))
		_part(root, _sphere(0.14, 0.28), Vector3(0.0, 2.3, 0.0))
	root.set_meta("holo_yaw", 0.0)
	return root


## Rückfall ohne Scandaten: Drahtwürfel (Linien, Meta "holo_wire") mit schwach leuchtenden Flächen darin
static func wire_cube() -> Node3D:
	var root := Node3D.new()
	root.name = "HoloNoData"
	var corners: Array[Vector3] = []
	for y: float in [0.0, 1.0]:
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				corners.append(Vector3(x, y, z))
	var lines := PackedVector3Array()
	for i in corners.size():
		for j in range(i + 1, corners.size()):
			var d := corners[j] - corners[i]
			# Kanten: genau eine Achse verschieden
			if (1 if d.x != 0.0 else 0) + (1 if d.y != 0.0 else 0) + (1 if d.z != 0.0 else 0) == 1:
				lines.append(corners[i])
				lines.append(corners[j])
	var normals := PackedVector3Array()
	normals.resize(lines.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var wire := MeshInstance3D.new()
	wire.name = "Wire"
	wire.mesh = mesh
	wire.set_meta("holo_wire", true)
	root.add_child(wire)
	_part(root, _box(Vector3(0.96, 0.96, 0.96)), Vector3(0.0, 0.5, 0.0))
	root.set_meta("holo_fallback", true)
	root.set_meta("holo_yaw", 0.6)
	return root


# ==============================================================================
#  FORM FÜR DIE KAMERA: ECKEN UND KANTEN
# ==============================================================================

## Echte Ecken (Meta "holo_points") und Knickkanten (Kind mit Meta "holo_edges") an den Knoten hängen.
## tris: Dreiecke im Knotenraum, 3 Ecken je Dreieck.
static func _mark_shape(holder: Node3D, tris: PackedVector3Array) -> void:
	if tris.size() < 3:
		return
	holder.set_meta("holo_points", _weld(tris)[1])
	var edges := edge_lines(tris)
	if edges != null:
		holder.add_child(edges)


## Knickkanten eines Dreiecksnetzes (3 Ecken je Dreieck) als Linien-Mesh mit Meta "holo_edges" – null, wenn keine da
## sind oder es mehr als EDGE_MAX wären. Kante = Rand (nur eine Fläche), Naht von mehr als zwei Flächen oder ein Knick
## über crease_deg. Der Umlaufsinn der Original-Netze ist nicht verlässlich: Jede Fläche merkt sich ihre Normale samt
## der Richtung, in der sie die Kante abläuft – zwei richtig umlaufende Nachbarn laufen sie gegensinnig ab, ein
## umgedrehter gleichsinnig und mit umgedrehter Normale; der Vergleich liefert so in beiden Fällen den echten Knick.
## Doppelte Dreiecke (beidseitige Bleche) zählen einmal – ihre Außenkanten sind dann Ränder und leuchten.
static func edge_lines(tris: PackedVector3Array, crease_deg := CREASE_DEG) -> MeshInstance3D:
	var welded := _weld(tris)
	var ids: PackedInt32Array = welded[0]
	var points: PackedVector3Array = welded[1]
	var seen := {}    # Vector3i (Ecken sortiert) -> true
	var edges := {}   # Vector2i (kleinere, größere Ecke) -> Array der Normalen, gerichtet nach Laufrichtung
	for t in range(0, ids.size() - 2, 3):
		var a := ids[t]
		var b := ids[t + 1]
		var c := ids[t + 2]
		if a == b or b == c or a == c:
			continue
		var n := (points[b] - points[a]).cross(points[c] - points[a])
		if n.length_squared() < 1e-14:
			continue
		var key := Vector3i(mini(a, mini(b, c)), a + b + c - mini(a, mini(b, c)) - maxi(a, maxi(b, c)),
			maxi(a, maxi(b, c)))
		if seen.has(key):
			continue
		seen[key] = true
		n = n.normalized()
		for pair: Vector2i in [Vector2i(a, b), Vector2i(b, c), Vector2i(c, a)]:
			var edge := Vector2i(mini(pair.x, pair.y), maxi(pair.x, pair.y))
			var along := n if pair.x < pair.y else -n
			if edges.has(edge):
				(edges[edge] as Array).append(along)
			else:
				edges[edge] = [along]
	var cos_limit := cos(deg_to_rad(crease_deg))
	var lines := PackedVector3Array()
	for edge: Vector2i in edges:
		var normals: Array = edges[edge]
		var crease := normals.size() != 2
		if not crease:
			crease = -(normals[0] as Vector3).dot(normals[1] as Vector3) < cos_limit
		if crease:
			lines.append(points[edge.x])
			lines.append(points[edge.y])
	if lines.is_empty() or lines.size() > EDGE_MAX * 2:
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var part := MeshInstance3D.new()
	part.name = "Edges"
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_meta("holo_edges", true)
	return part


## Gleiche Ecken zusammenführen (Raster WELD): [PackedInt32Array Eckennummer je Eingabepunkt, PackedVector3Array Ecken]
static func _weld(tris: PackedVector3Array) -> Array:
	var lookup := {}
	var ids := PackedInt32Array()
	ids.resize(tris.size())
	var points := PackedVector3Array()
	for i in tris.size():
		var p := tris[i]
		var key := Vector3i(roundi(p.x / WELD), roundi(p.y / WELD), roundi(p.z / WELD))
		var id: int = lookup.get(key, -1)
		if id < 0:
			id = points.size()
			lookup[key] = id
			points.append(p)
		ids[i] = id
	return [ids, points]


## Dreiecke der Grundformen eines Straßenmöbels im Knotenraum (PrimitiveMesh.get_mesh_arrays rechnet auf der CPU)
static func _primitive_tris(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for child: Node in root.get_children():
		var part := child as MeshInstance3D
		if part == null or not (part.mesh is PrimitiveMesh):
			continue
		var arrays := (part.mesh as PrimitiveMesh).get_mesh_arrays()
		if arrays.size() < Mesh.ARRAY_MAX or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var xf := part.transform
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			for i: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
				out.append(xf * verts[i])
		else:
			for v: Vector3 in verts:
				out.append(xf * v)
	return out


static func _part(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	return mesh


static func _sphere(radius: float, height: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 10
	return mesh


static func _torus(radius: float, thickness: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 48
	mesh.ring_segments = 6
	return mesh
