extends Node3D
## editor_markers.gd – Alles, was der Missionseditor IN DIE WELT zeichnet: Figuren an ihrem Platz (echte Modelle
## aus dem humanoid_builder, damit man sieht, wer da steht), Ringe in Teamfarbe, Blickrichtung, Beschriftung,
## Wegpunkte mit Linien, Waffen, Zonen, Kameraeinstellungen, entfernte Straßenmöbel, geplante Hochhäuser.
##
## sync() gleicht die Zeichnung mit den Missionsdaten ab: Ein Marker wird nur NEU GEBAUT, wenn sich sein Aussehen
## ändert (Rolle, Team, Waffe, Radius – die "Signatur"); Position und Drehung werden nur umgesetzt. Beim Ziehen
## einer Figur läuft sync() in jedem Bild, und ein Neubau der Figur je Bild wäre spürbar.
##
## AUSWAHL PER BILDSCHIRMABSTAND: Jeder Marker hat einen Zeigepunkt; gewählt wird der nächste unter dem Mauszeiger
## (höchstens PICK_PX Pixel). Das braucht keine Physik-Formen und trifft auch Dinge hinter Hauswänden, deren
## Beschriftung man sieht. Bei eingeschalteten Beschriftungen zählt auch ein Klick auf das Schild selbst (und auf
## die gedachte Linie zwischen Figur und Schild) – dorthin klickt man, wenn man "den da" meint.
##
## LESBARKEIT: Die Schilder haben feste Bildschirmgröße und kein Tiefentest, sie würden sich also beliebig
## überdecken. Die Entzerrung (_declutter, 10x je Sekunde und nach jedem Abgleich) setzt sie nach Wichtigkeit:
## Auswahl und Zeiger immer voll, dann Agenten, Feinde, andere Personen, Waffen, Zonen, Blöcke, Wegpunkte, Möbel,
## Kameras. Wer keinen Platz hat, zeigt nur seine Kennung – oder gar nichts. Dicht stehende Agenten werden zu
## einem Schild "SQUAD A1–A4". Weit weg (über LABEL_RANGE) tragen Personen und Waffen statt Schrift ein
## Symbol in Teamfarbe; das schaltet die Engine selbst um (Sichtweite je Kamera), ohne Code je Bild.
##
## ROLLEN IM SKRIPT stehen golden unter dem Schild ("★ TARGET #1", "♥ MUST SURVIVE", "OBJECTIVE #2") – vorher war
## das Ziel der Mission im Bild ein Feind wie jeder andere. Objekte und Props tragen ihre Auslöser ebenso
## ("⚡ TOUCH: GATE", "✖ DESTROY: …", "⇄ MOVES: …").
##
## EREIGNISSE IM BILD: Jede MOVE OBJECT-Aktion zeigt ihr Ziel als durchsichtigen Geist des Objekts (Auswahl "pose",
## ziehbar) mit gestricheltem Pfeil dorthin. EVENT WIRES – goldene Strichlinien vom Auslöser (Zone, Objekt, Person,
## Waffe im WHEN) zu dem, was die Regel bewegt, erscheinen lässt oder sprengt – zeigen alle Regeln, solange der
## SCRIPT-Reiter offen ist, sonst nur die Regeln des gewählten Dings.
##
## MISSIONSGEGENSTÄNDE (cargo.gd – Koffer, Datenkern; Nutzerwunsch 2026-10-12 „Koffer aus einer Zentrale stehlen und zu
## einem Punkt bringen“) liegen in items[] wie Waffen: flach hingelegt, mit Doppelring und „MISSION ITEM“ im Schild.
## Jede Bedingung ITEM DELIVERED TO ZONE zeichnet einen Pfeil vom Gegenstand zur Zone – der Weg, den der Trupp ihn
## tragen muss.

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const Roles = preload("res://scripts/data/roles.gd")
const Districts = preload("res://scripts/data/districts.gd")
const WeaponModel = preload("res://scripts/characters/weapon_model.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
## Missionsgegenstände: Modell und Maße direkt von dort – der Marker legt den Koffer selbst mittig auf den Ring
const Cargo = preload("res://scripts/data/cargo.gd")
const BuildingTypes = preload("res://scripts/data/building_types.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## MILITIA SPIDER als Marker: das echte Modell (statischer Baukasten, keine Spiel-Systeme nötig)
const SpiderModel = preload("res://scripts/characters/spider_model.gd")
## Geist am Ziel einer MOVE OBJECT-Aktion: dasselbe Original-Objekt, ohne Körper (body "none")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
## Fraktion des Spielers (MISSION-Reiter PLAY AS): die vier Agenten tragen den Körper ihrer Seite
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## BEFEHLE der Personen (Nutzer 2026-10-13): Schrittmarker, Wege, goldene Zeilen – lädt diese Datei nicht vor
const OrdersMarkers = preload("res://scripts/editor/editor_orders_markers.gd")
## Werkzeug POLICE (Taste P): Geist am Zeiger, Klicks des Werkzeugs, Modell und Ausrichtung der Fahrzeuge – hängt als Kind
## an diesen Markern (siehe Kopf von editor_police_tool.gd)
const PoliceTool = preload("res://scripts/editor/editor_police_tool.gd")

## MOVE OBJECT-Geist: Durchsichtigkeit (GeometryInstance3D.transparency je Instanz – die Materialien der Bibliothek
## sind geteilt und bleiben unberührt), Farbe von Ring, Pfeil und Schild
const POSE_ALPHA := 0.55
const COL_POSE := Color(0.35, 0.95, 1.0)
## EVENT WIRES: Auslöser → Ziel einer Regel (golden wie die Skriptzeilen unter den Schildern)
const COL_WIRE := Color(1.0, 0.82, 0.25)
const WIRE_LIFT := 1.2
## ITEM DELIVERED: Pfeil Gegenstand → Zone in Gegenstandsfarbe, knapp über dem Boden (unter den Regel-Drähten)
const DELIVER_LIFT := 0.5
## Agent startet getarnt (COVER): mintgrüner Außenring um den Klon-Körper
const COL_CLONE := Color(0.3, 1.0, 0.7)

## SPINNE: Der Marker steht mit dem Halter auf dem gesetzten Punkt (Dach oder Straße), der Körper SPIDER_DROP darüber
## (im Spiel SPIDER_PATROL_ALT = 2,6 m – geduckt, die Knie ragen darüber), die Füße auf einem Ring von SPIDER_FOOT_RING (SpiderModel.rest_pose). Groß wie
## sie ist, zählt ein Klick auf ihren Körper (pick_radius) – nicht nur auf den Fußpunkt unter dem Bauch.
const SPIDER_DROP := 2.6
const SPIDER_FOOT_RING := 7.8     # = spiders.FOOT_RING (06.10. abends kürzere Beine; davor 9,0 bzw. 6,4)
const SPIDER_LABEL_Y := 9.0       # Schild über Panzer, Sensorturm UND den Knien (~6,9 m), nicht zwischen den Beinen
const SPIDER_PICK_RADIUS := 3.5
## Anzeigewörter (dieselben wie editor_inspector.SPIDER_NAME – der lädt diese Datei vor, also hier eigens)
const SPIDER_NAME := "MILITIA SPIDER"
const SPIDER_WEAPON_TEXT := "PULSE LASER ×4"

const PICK_PX := 22.0
const LABEL_HIT_PX := 11.0       # Klick IN ein Schild zählt wie so nah – ein Fuß direkt unter dem Zeiger gewinnt
const LABEL_RANGE := 220.0       # weiter weg keine Beschriftung (sonst ein Schriftteppich über der Stadt)
const LABEL_Y := 2.6             # Schild über den Füßen (Figuren sind bis 1,86 m groß)
const LABEL_PIXEL := 0.00055     # pixel_size der Schilder (fixed_size: Bildschirmgröße hängt nur daran und am FOV)
const LABEL_FONT := 22
const LABEL_FONT_ON := 28        # ausgewählt
const ICON_FONT := 28
## Schildmaße je Schriftpixel, gemessen in 02_tool_agents (1920x1080, FOV 40): "UNARMED · WANDER" = 16 Zeichen
## auf 183 px, Zeilenabstand 25,7 px bei 0,816 Bildpunkten je Schriftpixel.
const LINE_EM := 1.43
const CHAR_EM := 0.64
const DECLUTTER_EVERY := 0.1     # s – die Kamera bewegt sich, auch ohne dass sich die Daten ändern
const VIEW_MARGIN := 120.0       # px – Schilder knapp außerhalb des Bildes ragen noch hinein
const HYSTERESIS_PX := 3.0       # ein Schild wechselt die Form erst mit etwas Luft (kein Flackern beim Zoomen)
const ROUTE_MERGE_M := 0.6       # Wegpunkt so nah am Standplatz: seine Zeile kommt ins Schild der Person
const DIM_ALPHA := 0.35          # Schilder beim Malen/Stadtbau (die Pinselbeschriftung gehört nach vorn)
const GHOST_ALPHA := 0.45        # Auswahl auf einer anderen Etage
const SHOTS_FADED_ALPHA := 0.08  # Kameralinien, wenn gerade niemand an Zwischensequenzen arbeitet
const ALERT_SEGMENTS := 48

## Anzeigeform eines Schildes (Entzerrung)
const SHOW_HIDDEN := 0
const SHOW_FULL := 1
const SHOW_SHORT := 2
const SHOW_SQUAD := 3

## Rangfolge der Entzerrung (kleiner = wichtiger). Auswahl und Zeiger stehen immer voll da.
const RANK_HIGHLIGHT := 0
const RANK_HOVER := 1
const RANK_ROUTE := 2      # Wegpunkte der gewählten Person
const RANK_AGENT := 3
const RANK_KEY_UNIT := 4   # Person mit Rolle im Skript (Ziel, muss überleben, erscheint per Regel)
const RANK_HOSTILE := 5
const RANK_UNIT := 6
const RANK_ITEM := 7
const RANK_ZONE := 8
const RANK_BLOCK := 9
const RANK_WAYPOINT := 10
const RANK_CITY := 11
const RANK_SHOT := 12

class Gizmo:
	var key: String
	var node: Node3D
	var sig: String
	var pick: Vector3          # Zeigepunkt in Weltkoordinaten
	var selection: Dictionary  # was ein Klick darauf auswählt
	var ring: MeshInstance3D
	var label: Label3D
	var tag: Label3D           # goldene Zeile(n) unter dem Schild: Rolle im Skript – null = keine
	var icon: Label3D          # Symbol für die Fernsicht (●, 1–4, ◆) – null bei Dingen ohne
	var base_color: Color
	var pick_radius := 0.0     # > 0: Fläche (Zone) – ein Klick hinein zählt auch
	var level := -1            # Ebene (für die Etagenansicht), -1 = gilt überall
	var hostile := false
	var scripted := false      # hat eine Rolle im Skript (goldene Zeile) – wichtiger als andere Personen
	var has_label := true      # false: die Zeile steht im Schild der Person (Wegpunkt am Standplatz)
	var want_label := false    # soll sichtbar sein (Schalter L, Auswahl) – die Entzerrung entscheidet endgültig
	var ghost := false         # ausgewählt, aber auf einer anderen Etage: halb durchsichtig trotzdem da
	var full_text := ""
	var short_text := ""       # nur die Kennung (bei Wegpunkten die Nummer); leer = dann lieber ganz weg
	var squad_text := ""       # nur beim Wortführer eines zusammengefassten Trupps
	var floor_line := ""       # "[FLOOR 3]" – kommt auch ins Truppschild
	var merged := false        # im Truppschild eines anderen Agenten enthalten
	var mode := 0              # SHOW_*
	var full_lines := 1
	var full_chars := 0
	var tag_lines := 0
	var tag_chars := 0
	var screen := Vector2.ZERO # Ankerpunkt des Schildes auf dem Bildschirm (zuletzt berechnet)

var editor   # mission_editor.gd
var show_labels := true
var last_declutter_usec := 0   # Dauer des letzten Entzerrungslaufs (Messung; Ziel unter 300 µs)
var _gizmos := {}        # key -> Gizmo
var _mats := {}          # Farbe (+Art) -> Material
var _paths: MeshInstance3D
var _path_mesh: ImmediateMesh
var _highlight := ""
var _hover := ""
var _shots_active := false   # Zwischensequenz-Zeichnung voll (Werkzeug CAMERA, Einstellung gewählt, MISSION-Tafel)
var _dimmed := false         # Schilder gedimmt (Stadtwerkzeug, Gelände, Gras & Wasser)
var _wires_all := false      # EVENT WIRES aller Regeln (SCRIPT-Reiter offen) – sonst nur die des gewählten Dings
var _declutter_wait := 0.0
var _beam_mesh: CylinderMesh
var _beam: MeshInstance3D    # Lichtsäule über der Auswahl (siehe _update_beam)
var _photo_on := false           # INTEL-FOTO läuft (photo_mode) – _process ruht
var police_tool: PoliceTool      # Werkzeug POLICE (setup) – Inspektor und Werkzeugtafel nutzen seine Kopie und Vorschau
var _photo: Array[Node3D] = []   # dabei versteckte Knoten (photo_mode(false) schaltet genau die wieder ein)


func _init() -> void:
	name = "EditorMarkers"


## Je Bild: Zustandswechsel erkennen (Zwischensequenzen, Abdunkeln), Kamerasymbole nahe am Auge ausblenden und
## die Entzerrung im 0,1-s-Takt – die Schilder müssen dem Zoomen und Drehen folgen, auch ohne Datenänderung.
func _process(delta: float) -> void:
	if editor == null or editor.cam == null:
		return
	if _photo_on:
		return   # INTEL-FOTO: die Entzerrung schaltete die eben versteckten Schilder sonst gleich wieder ein
	var shots := _shots_wanted()
	var dim := _dim_wanted()
	var wires := _wires_wanted()
	var changed := shots != _shots_active or dim != _dimmed or wires != _wires_all
	_shots_active = shots
	_dimmed = dim
	_wires_all = wires
	var eye: Vector3 = editor.cam.camera.global_position
	for key: String in _gizmos:
		if key.begins_with("shot:"):
			var g: Gizmo = _gizmos[key]
			if is_instance_valid(g.node):
				# Kamerasymbole nur, wenn man an Zwischensequenzen arbeitet – sonst schwebt eine weiße Kiste ohne
				# Erklärung über der Stadt. Und nie die, in der die Editor-Kamera gerade selbst steht (eine gerade
				# aufgenommene Einstellung liegt genau an der Kamera und füllte das ganze Bild).
				g.node.visible = _shots_active and g.node.global_position.distance_to(eye) > 4.0
	if changed:
		_draw_paths()
		_apply_highlight()   # entzerrt gleich mit
	if is_instance_valid(_beam) and _beam.is_inside_tree():
		# Die Säule wird mit dem Abstand dicker, damit sie auch weit weg nicht unter ein Pixel schrumpft
		var s := maxf(1.0, eye.distance_to(_beam.global_position) / 60.0)
		_beam.scale = Vector3(s, 1.0, s)
	_declutter_wait -= delta
	if _declutter_wait <= 0.0:
		_declutter()


func setup(mission_editor) -> void:
	editor = mission_editor
	_path_mesh = ImmediateMesh.new()
	_paths = MeshInstance3D.new()
	_paths.name = "Paths"
	_paths.mesh = _path_mesh
	_paths.material_override = _line_material()
	_paths.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paths.extra_cull_margin = 16384.0
	add_child(_paths)
	_beam_mesh = CylinderMesh.new()
	_beam_mesh.top_radius = 0.04
	_beam_mesh.bottom_radius = 0.04
	_beam_mesh.height = 6.0
	_beam_mesh.radial_segments = 6
	_beam_mesh.rings = 1
	police_tool = PoliceTool.new()
	add_child(police_tool)
	police_tool.setup(mission_editor, self)


## Zwischensequenz-Gizmos voll zeichnen? Nur wenn jemand an ihnen arbeitet: Werkzeug CAMERA, eine Einstellung
## gewählt oder die MISSION-Tafel (dort stehen die Zwischensequenzen) offen.
func _shots_wanted() -> bool:
	if String(editor.tool) == "camera":
		return true
	if String(editor.selection.get("type", "")) == "shot":
		return true
	return editor.ui != null and int(editor.ui.current_tab()) == 3


## Schilder dimmen, solange die Stadt bearbeitet wird – dann gehört der Blick dem Pinsel und seiner Beschriftung
func _dim_wanted() -> bool:
	return String(editor.tool) == "city" or editor.terrain_mode() or editor.paint_mode()


## Alle EVENT WIRES zeigen? Nur bei offenem SCRIPT-Reiter – dort baut man Regeln und will sehen, was womit
## verdrahtet ist. Sonst zeichnet _draw_paths nur die Drähte der Regeln, an denen die Auswahl hängt.
func _wires_wanted() -> bool:
	return editor.ui != null and int(editor.ui.current_tab()) == 2


## INTEL-FOTO (mission_editor.capture_view_image): Für die Aufnahme bleibt nur, was es im Einsatz wirklich gibt – die
## Leute der Mission und Spinnen an ihrem Platz (ein Foto des Ziels ohne das Ziel wäre wertlos) und liegende Waffen.
## Ringe, Pfeile, Schilder, Fernsymbole, Lichtsäule, Wegpunkte, Zonen, Kameras, Geister, Blockrahmen und Linien sind
## Editor-Zeichnung. Die Agenten fehlen ebenfalls: Vor dem Einsatz steht der Trupp noch nicht in der Stadt.
## Bei Figuren, Spinnen und Waffen sind die Modelle schlichte Node3D-Kinder des Halters, alles Gezeichnete daneben
## Geometrie (Ring, Pfeil, Säule = MeshInstance3D, Schild/Zeile/Symbol = Label3D) – das trennt sie ohne Namensliste.
## photo_mode(false) schaltet genau das wieder ein, was versteckt wurde (Entzerrung und Etagenansicht hatten vorher
## schon Schilder und Marker aus- und eingeschaltet – dieser Stand bleibt).
func photo_mode(on: bool) -> void:
	if on == _photo_on:
		return
	_photo_on = on
	if not on:
		for node in _photo:
			if is_instance_valid(node):
				node.visible = true
		_photo.clear()
		return
	_photo_hide(_paths)
	for key: String in _gizmos:
		var g: Gizmo = _gizmos[key]
		if not is_instance_valid(g.node) or not g.node.visible:
			continue
		var kind := String(g.selection.get("type", ""))
		# Auswahl auf einer anderen Etage (halb durchsichtig): steht im Foto nicht an ihrem Platz – ganz weg
		if (kind != "unit" and kind != "item") or g.ghost:
			_photo_hide(g.node)
			continue
		for child: Node in g.node.get_children():
			if child is GeometryInstance3D:
				_photo_hide(child as Node3D)


func _photo_hide(node: Node3D) -> void:
	if node != null and is_instance_valid(node) and node.visible:
		node.visible = false
		_photo.append(node)


# ==============================================================================
#  ABGLEICH
# ==============================================================================

func sync() -> void:
	var data: Dictionary = editor.data
	var alive := {}
	var roles := script_roles(data)
	_shots_active = _shots_wanted()
	_dimmed = _dim_wanted()
	var squad: Array = data["squad"]
	# Seite der Agenten (in einer Kampagne die der Kampagne – auch ungespeichert); gehört in die Signatur, sonst bliebe
	# nach PLAY AS der alte Körper stehen
	var faction := MissionData.player_faction_of(data)
	for i in squad.size():
		var slot: Dictionary = squad[i]
		var key := "agent:%d" % i
		var weapons: Array = slot.get("weapons", [])
		var weapon := String(weapons[0]) if not weapons.is_empty() else ""
		# Starttarnung (COVER): Rolle und Würfel-Saat gehören in die Signatur – andere Rolle der kopierten Person,
		# andere Person oder keine Tarnung mehr baut den Marker neu
		var look: Dictionary = MissionData.disguise_of(data, slot, i)
		var look_role := String(look.get("role", ""))
		var look_seed := String(look.get("seed", ""))
		var sig := "agent|%s|%s|%s|%s" % [weapon, faction, look_role, look_seed]
		var g := _ensure(key, sig, func() -> Node3D: return _agent_marker(i, faction, look_role, look_seed),
			str(i + 1), EditorTheme.COL_AGENT, 1.0)
		_place(g, MissionData.v3(slot["pos"]), float(slot.get("yaw", 0.0)))
		g.selection = {"type": "agent", "index": i}
		# Kurz, einzeilig: Die vier Agenten stehen meist dicht beieinander. Die Waffe in der Hand plus die Zahl der
		# übrigen ("+1") – sonst sah ein Agent mit UZI und MEDIKIT aus, als trüge er nur die UZI.
		var loadout := "ALL WEAPONS"
		if weapon != "":
			loadout = Weapons.display_name(weapon).to_upper()
			if weapons.size() > 1:
				loadout += " +%d" % (weapons.size() - 1)
		var text := "A%d %s" % [i + 1, loadout]
		if look_role != "":
			text = "A%d AS %s · %s" % [i + 1, Roles.short_name(look_role), loadout]
		_set_label(g, text, EditorTheme.COL_AGENT, int(slot.get("level", 0)), "A%d" % (i + 1))
		alive[key] = true

	for unit: Dictionary in data["units"]:
		var id := String(unit["id"])
		var key := "unit:" + id
		var team := String(unit.get("team", MissionData.TEAM_HOSTILE))
		var color := EditorTheme.team_color(team)
		var role := String(unit.get("role", Config.ROLE_CIVILIAN))
		var spider := MissionData.is_spider(unit)
		# POLIZEIFAHRZEUG: das echte Modell, so ausgerichtet wie im Spiel (längs der Straße), Flugstreife in Flughöhe
		var vehicle := MissionData.is_police_vehicle(unit)
		var vkind := MissionData.vehicle_of(unit) if vehicle else ""
		# Die Art gehört in die Signatur: Figur <-> Spinne <-> Fahrzeug (und Wagen <-> Bulli) baut den Marker neu
		var sig := "unit|%s|%s|%s|%s" % [str(unit.get("kind", MissionData.KIND_PERSON)), role, team, vkind]
		var builder := func() -> Node3D:
			if vehicle:
				return _vehicle_marker(vkind, color)
			return _spider_marker(color) if spider else _figure_marker(role, id, color)
		var icon_y := SPIDER_DROP if spider else 1.0
		if vehicle:
			icon_y = PoliceTool.FLY_ALT if vkind == MissionData.VEHICLE_FLYER else float(PoliceTool.HEIGHT[vkind]) * 0.6
		var g := _ensure(key, sig, builder, "■" if vehicle else "●", color, icon_y)
		if spider and g.label.position == Vector3.ZERO:
			g.label.position = Vector3(0.0, SPIDER_LABEL_Y, 0.0)   # vor _set_label: das setzt sonst LABEL_Y
		if vehicle and g.label.position == Vector3.ZERO:
			g.label.position = Vector3(0.0, PoliceTool.label_height(vkind), 0.0)
		var at := MissionData.v3(unit["pos"])
		if vehicle:
			_place(g, at, rad_to_deg(PoliceTool.street_yaw(at, editor.city_live != null)))
			var center := float(PoliceTool.HEIGHT[vkind]) * 0.5
			if vkind == MissionData.VEHICLE_FLYER:
				center = PoliceTool.FLY_ALT
			g.pick = at + Vector3(0.0, center, 0.0)   # Wagenmitte – dorthin klickt man (auch irgendwo aufs Blech, pick_radius)
			g.pick_radius = PoliceTool.footprint_radius(vkind) * 0.85
		else:
			_place(g, at, float(unit.get("yaw", 0.0)))
		if spider:
			g.pick = at + Vector3(0.0, SPIDER_DROP, 0.0)   # Körpermitte – dorthin klickt man
			g.pick_radius = SPIDER_PICK_RADIUS
			_pose_spider(g.node)
		g.selection = {"type": "unit", "id": id}
		g.hostile = team == MissionData.TEAM_HOSTILE
		var points: Array = unit["patrol"]["points"]
		# Wegpunkt genau am Standplatz (meist der erste): keine eigene Beschriftung, seine Zeile kommt ins Schild der
		# Person – sonst lagen beide Schilder übereinander ("MINIGUN(2.0s)PATROL")
		var merged := -1
		for p in points.size():
			if MissionData.v3(points[p]["pos"]).distance_to(at) < ROUTE_MERGE_M:
				merged = p
				break
		var weapon := String(unit.get("weapon", ""))
		var behavior := String(unit.get("behavior", "guard")).to_upper()
		var tags: PackedStringArray = roles.get(key, PackedStringArray())
		g.scripted = not tags.is_empty()
		var lines := PackedStringArray()
		if spider:
			lines.append("%s  %s" % [id, SPIDER_NAME])
			lines.append("%s · %s" % [SPIDER_WEAPON_TEXT, behavior])
		elif vehicle:
			var crew := MissionData.crew_of(unit)
			lines.append("%s  %s" % [id, MissionData.vehicle_name(unit)])
			lines.append("%d %s · %s" % [crew, "OFFICER" if crew == 1 else "OFFICERS",
				PoliceTool.behavior_word(String(unit.get("behavior", "")))])
		else:
			lines.append("%s  %s" % [id, Roles.short_name(role)])
			lines.append("%s · %s" % [Weapons.display_name(weapon).to_upper() if weapon != "" else "UNARMED", behavior])
		if String(unit.get("spawn", "start")) == MissionData.SPAWN_SCRIPT and not _has_prefix(tags, "APPEARS:"):
			lines.append("APPEARS BY SCRIPT")
		if merged >= 0:
			var wait := float(points[merged].get("wait", 0.0))
			var what := "ROUTE START" if merged == 0 else "WAYPOINT %d" % (merged + 1)
			lines.append(what + (" (%ss)" % str(snappedf(wait, 0.1)) if wait > 0.0 else ""))
		_set_label(g, "\n".join(lines), color, int(unit.get("level", 0)), id, "\n".join(tags))
		alive[key] = true
		for p in points.size():
			var wp: Dictionary = points[p]
			var wkey := "wp:%s:%d" % [id, p]
			var wg := _ensure(wkey, "wp", func() -> Node3D: return _waypoint_marker(color))
			_place(wg, MissionData.v3(wp["pos"]), 0.0)
			wg.pick = MissionData.v3(wp["pos"]) + Vector3(0.0, 0.5, 0.0)
			wg.selection = {"type": "waypoint", "id": id, "index": p}
			wg.has_label = p != merged
			var wait := float(wp.get("wait", 0.0))
			var number := "%d" % (p + 1)
			_set_label(wg, number + (" (%ss)" % str(snappedf(wait, 0.1)) if wait > 0.0 else ""), color,
				int(wp.get("level", 0)), number)
			alive[wkey] = true

	for item: Dictionary in data["items"]:
		var id := String(item["id"])
		var key := "item:" + id
		var weapon := String(item.get("weapon", "uzi"))
		var g := _ensure(key, "item|" + weapon, func() -> Node3D: return _item_marker(weapon), "◆", EditorTheme.COL_ITEM, 0.3)
		_place(g, MissionData.v3(item["pos"]), 0.0)
		g.pick = MissionData.v3(item["pos"]) + Vector3(0.0, 0.3, 0.0)
		g.selection = {"type": "item", "id": id}
		var item_tags: PackedStringArray = roles.get(key, PackedStringArray())
		var item_text := "%s  %s" % [id, Weapons.display_name(weapon).to_upper()]
		if Cargo.has(weapon):
			item_text += "\nMISSION ITEM"   # kein Waffenfund: Agenten tragen ihn in der Hand, er zählt für ITEM DELIVERED
		if MissionData.is_scripted(item) and not _has_prefix(item_tags, "APPEARS:"):
			item_text += "\nAPPEARS BY SCRIPT"
		_set_label(g, item_text, EditorTheme.COL_ITEM, int(item.get("level", 0)), id, "\n".join(item_tags))
		alive[key] = true

	for zone: Dictionary in data["zones"]:
		var id := String(zone["id"])
		var key := "zone:" + id
		var radius := float(zone.get("radius", 6.0))
		var g := _ensure(key, "zone|%.2f" % radius, func() -> Node3D: return _zone_marker(radius))
		_place(g, MissionData.v3(zone["pos"]), 0.0)
		g.pick = MissionData.v3(zone["pos"]) + Vector3(0.0, 0.2, 0.0)
		g.pick_radius = radius
		g.selection = {"type": "zone", "id": id}
		var zone_name := String(zone.get("name", id))
		_set_label(g, "%s\n(%s)" % [zone_name, id], EditorTheme.COL_ZONE, int(zone.get("level", 0)), zone_name,
			"\n".join(roles.get(key, PackedStringArray())))
		alive[key] = true

	for scene: Dictionary in data["cutscenes"]:
		var id := String(scene["id"])
		var shots: Array = scene["shots"]
		for s in shots.size():
			var shot: Dictionary = shots[s]
			var key := "shot:%s:%d" % [id, s]
			var g := _ensure(key, "shot", func() -> Node3D: return _shot_marker())
			var geo := shot_geometry(shot)
			g.node.global_transform = geo["xform"]
			g.pick = geo["xform"].origin
			g.selection = {"type": "shot", "id": id, "index": s}
			_set_label(g, "%s · SHOT %d" % [String(scene.get("name", id)), s + 1], EditorTheme.COL_SHOT, -1,
				"SHOT %d" % (s + 1))
			alive[key] = true

	var city: Dictionary = data["city"]
	for prop: Dictionary in city.get("props", []):
		var id := String(prop.get("id", ""))
		var key := "prop:" + id
		var g := _ensure(key, "prop", func() -> Node3D: return _small_ring(EditorTheme.COL_CITY, 0.8))
		_place(g, MissionData.v3(prop["pos"]), 0.0)
		g.pick = MissionData.v3(prop["pos"]) + Vector3(0.0, 0.8, 0.0)
		g.selection = {"type": "prop", "id": id}
		var spec: Dictionary = CityEdits.PROP_KINDS.get(String(prop.get("kind", "")), {})
		# Kennung vorn: Regeln nennen Möbel beim Kennwort ("street light 3F9A"), das muss man im Bild wiederfinden
		var prop_tags: PackedStringArray = roles.get(key, PackedStringArray())
		var prop_text := "%s  %s" % [id, String(spec.get("name", prop.get("kind", ""))).to_upper()]
		if MissionData.is_scripted(prop) and not _has_prefix(prop_tags, "APPEARS:"):
			prop_text += "\nAPPEARS BY SCRIPT"
		g.scripted = not prop_tags.is_empty()
		_set_label(g, prop_text, EditorTheme.COL_CITY, -1, id, "\n".join(prop_tags))
		alive[key] = true
	var removed: Array = city.get("removed", [])
	for i in removed.size():
		var entry: Dictionary = removed[i]
		var key := "removed:%d" % i
		var g := _ensure(key, "removed", func() -> Node3D: return _cross_marker())
		_place(g, MissionData.v3(entry["pos"]), 0.0)
		g.pick = MissionData.v3(entry["pos"]) + Vector3(0.0, 0.5, 0.0)
		g.selection = {"type": "removed", "index": i}
		_set_label(g, "REMOVED", Color(1.0, 0.35, 0.3), -1)
		alive[key] = true
	for obj: Dictionary in city.get("objects", []):
		var id := String(obj.get("id", ""))
		var key := "object:" + id
		var g := _ensure(key, "object", func() -> Node3D: return _small_ring(EditorTheme.COL_CITY, 1.4))
		_place(g, MissionData.v3(obj["pos"]), 0.0)
		g.pick = MissionData.v3(obj["pos"]) + Vector3(0.0, 1.0, 0.0)
		g.selection = {"type": "object", "id": id}
		var info: Dictionary = editor.asset_info(String(obj.get("asset", "")))
		var obj_tags: PackedStringArray = roles.get(key, PackedStringArray())
		var obj_text := "%s  %s" % [id, _object_name(String(info.get("name_en", obj.get("asset", ""))))]
		if MissionData.is_scripted(obj) and not _has_prefix(obj_tags, "APPEARS:"):
			obj_text += "\nAPPEARS BY SCRIPT"
		g.scripted = not obj_tags.is_empty()
		_set_label(g, obj_text, EditorTheme.COL_CITY, -1, id, "\n".join(obj_tags))
		alive[key] = true
	_sync_poses(data, alive)
	OrdersMarkers.sync(self, data, alive)   # BEFEHLE: je Schritt ein Marker (Wegmarke, Bombe, Koffer, Uhr …)
	var blocks: Dictionary = city.get("blocks", {})
	for cell_key: String in blocks:
		var block: Dictionary = blocks[cell_key]
		if String(block.get("archetype", "")) == "" and float(block.get("height", 0.0)) <= 0.0:
			continue
		var key := "block:" + cell_key
		var height := _block_height(block)
		var built: bool = editor.is_block_built(cell_key)
		var g := _ensure(key, "block|%.1f|%s" % [height, str(built)], func() -> Node3D: return _block_marker(height, built))
		var cell := CityEdits.parse_key(cell_key)
		var block_at := Vector3(cell.x * Config.BLOCK_SPACING, 0.0, cell.y * Config.BLOCK_SPACING)
		block_at.y = Terrain.ground_at(block_at.x, block_at.z)
		_place(g, block_at, 0.0)
		g.pick = g.node.global_position + Vector3(0.0, maxf(height, 4.0), 0.0)
		g.selection = {"type": "block", "cell": cell_key}
		var text := block_text(block)
		if not built:
			text += "\nREBUILD CITY (F6) TO SEE IT"
		_set_label(g, text, EditorTheme.COL_CITY, -1)
		g.label.position.y = maxf(height, 4.0) + 3.0
		alive[key] = true

	for key: String in _gizmos.keys():
		if not alive.has(key):
			var gone: Gizmo = _gizmos[key]
			if is_instance_valid(gone.node):
				gone.node.queue_free()
			_gizmos.erase(key)
	_draw_paths()
	apply_levels()


## MOVE OBJECT: je Aktion ein durchsichtiger Geist des Objekts am Ziel (Auswahl {"type":"pose","id":Regel,"index":
## Aktion}) – anklicken öffnet das Zielformular, Ziehen setzt die Verschiebung, R dreht. Keiner für BACK TO START
## (das Ziel ist der Platz selbst) und keiner für Props (die bewegt das Spiel nicht – die Prüfung meldet es).
func _sync_poses(data: Dictionary, alive: Dictionary) -> void:
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		var rule_id := String((rule as Dictionary).get("id", ""))
		var rule_name := String((rule as Dictionary).get("name", rule_id)).strip_edges().to_upper()
		var actions: Variant = (rule as Dictionary).get("do", [])
		if not (actions is Array):
			continue
		for i in (actions as Array).size():
			var action: Variant = (actions as Array)[i]
			if not (action is Dictionary) or String((action as Dictionary).get("do", "")) != MissionData.ACT_MOVE_OBJECT:
				continue
			if bool((action as Dictionary).get("back", false)):
				continue
			var obj_id := String((action as Dictionary).get("object", ""))
			if MissionData.object_list_of(data, obj_id) != "objects":
				continue
			var obj := MissionData.find_object(data, obj_id)
			var asset := String(obj.get("asset", ""))
			var scale := clampf(float(obj.get("scale", 1.0)), 0.05, 20.0)
			var key := "pose:%s:%d" % [rule_id, i]
			var g := _ensure(key, "pose|%s|%.2f" % [asset, scale], func() -> Node3D: return _pose_marker(asset, scale))
			var target := pose_target(data, action)
			_place(g, target["pos"], float(target["yaw"]))
			# Zeigepunkt über dem des Objekts (pos + 1 m): Steht der Geist noch auf dem Objekt (nur gedreht, Ziel eben
			# zurückgesetzt), bleibt er so trotzdem greifbar
			g.pick = g.node.global_position + Vector3(0.0, 1.8, 0.0)
			g.selection = {"type": "pose", "id": rule_id, "index": i}
			_set_label(g, "%s ▸ TARGET\nRULE '%s'" % [obj_id, rule_name], COL_POSE, -1, "▸ " + obj_id)
			alive[key] = true


## Wohin eine MOVE OBJECT-Aktion ihr Objekt bringt: {"obj", "home" (Vector3), "pos" (Vector3), "yaw" (Grad)} – {}
## ohne Objekt. Die Verschiebung gilt in Weltmetern ab dem GESETZTEN Platz (so wandert das Ziel mit, wenn man das
## Tor verschiebt); BACK TO START = zurück an den Platz selbst. Für Marker, Ziehen, Formular und Vorschau.
static func pose_target(data: Dictionary, action: Dictionary) -> Dictionary:
	var obj := MissionData.find_object(data, String(action.get("object", "")))
	if obj.is_empty():
		return {}
	var home := MissionData.v3(obj.get("pos"))
	var yaw := float(obj.get("yaw", 0.0))
	if bool(action.get("back", false)):
		return {"obj": obj, "home": home, "pos": home, "yaw": yaw}
	return {"obj": obj, "home": home, "pos": home + MissionData.v3(action.get("offset")),
		"yaw": yaw + float(action.get("turn", 0.0))}


## Etagenansicht: Marker IM aufgeschnittenen Haus zeigen nur die gezeigte Ebene (sonst stünden die Leute der
## anderen Etagen mitten in der Strichzeichnung). KELLER (intern 28/29) zeigen sich nur, wenn genau ihre Kellerebene offen
## ist – auch bei geschlossenem Haus nicht (mission_editor.visible_at), sonst stünde die Kellerwache auf der Straße. Danach
## Farben und Schilder neu (die Entzerrung braucht die Sichtbarkeit).
func apply_levels() -> void:
	_update_levels()
	_apply_highlight()


func _update_levels() -> void:
	for key: String in _gizmos:
		var g: Gizmo = _gizmos[key]
		if g.level < 0 or not is_instance_valid(g.node):
			g.ghost = false
			continue
		var shown: bool = editor.visible_at(g.node.global_position, g.level)
		# Die Auswahl bleibt sichtbar (halb durchsichtig), auch wenn gerade eine andere Etage offen ist – sonst
		# könnte man sie nicht mehr sehen, anfassen und auf die richtige Etage ziehen
		g.ghost = not shown and key == _highlight
		g.node.visible = shown or g.ghost


## Lesbarer Text einer Blockvorgabe ("HIGH-RISE · 90 M · DOWNTOWN") – dieselben Wörter wie Auswahlliste und
## Minikarte, nie die internen Schlüssel ("ZENTRUM")
static func block_text(block: Dictionary) -> String:
	var parts := PackedStringArray()
	var arche := String(block.get("archetype", ""))
	if arche == "solitaer":
		var type_key := String(block.get("type", ""))
		parts.append(String(BuildingTypes.BIG.get(type_key, {}).get("name", "SINGLE BUILDING")))
	elif arche != "":
		parts.append(String(ARCHETYPE_NAMES.get(arche, arche.to_upper())))
	var h := float(block.get("height", 0.0))
	if h > 0.0:
		parts.append("%d M" % roundi(h))
	var district := String(block.get("district", ""))
	if district != "":
		parts.append(String(Districts.info(district).get("name", district.to_upper())))
	return " · ".join(parts)


const ARCHETYPE_NAMES := {"blockrand": "PERIMETER BLOCK", "tuerme": "TWIN TOWERS", "zeilen": "ROW HOUSES",
	"hallen": "WAREHOUSES", "gruen": "PARK", "wasser": "WATER PLAZA", "parkplatz": "PARKING LOT",
	"solitaer": "SINGLE BUILDING", "platz": "OPEN PLAZA"}


static func _block_height(block: Dictionary) -> float:
	var h := float(block.get("height", 0.0))
	if h > 0.0:
		return h
	match String(block.get("archetype", "")):
		"gruen", "wasser", "parkplatz", "platz":
			return 0.5
	return 0.0


## Katalogname ohne die angehängte Größe ("CRATE (2 x 1 M)" -> "CRATE") – die Größe sieht man am Ding selbst
static func _object_name(name_en: String) -> String:
	var cut := name_en.rfind(" (")
	if cut > 0 and name_en.ends_with(")"):
		name_en = name_en.substr(0, cut)
	return name_en.to_upper()


## Welche Rolle spielt ein Ding im Skript? Gizmo-Schlüssel ("unit:C3D8", "zone:B7E1", "item:8C2F") -> Zeilen.
## Nur aus den Daten gelesen, jeder Abgleich neu – so stimmt es auch direkt nach einer Änderung im Skript.
static func script_roles(data: Dictionary) -> Dictionary:
	var tags := {}
	var goals: Array = data.get("objectives", [])
	for n in goals.size():
		var goal: Dictionary = goals[n]
		for cond: Dictionary in goal.get("when", []):
			if bool(cond.get("not", false)):
				continue   # "... ist NICHT tot" macht niemanden zum Ziel
			match String(cond.get("if", "")):
				MissionData.COND_DEAD, MissionData.COND_PERSUADED:
					_add_tag(tags, "unit:", cond.get("unit", ""), "★ TARGET #%d" % (n + 1))
				MissionData.COND_IN_ZONE:
					_add_tag(tags, "zone:", cond.get("zone", ""), "OBJECTIVE #%d" % (n + 1))
				MissionData.COND_TAKEN:
					_add_tag(tags, "item:", cond.get("item", ""), "OBJECTIVE #%d" % (n + 1))
				MissionData.COND_DELIVERED:
					# Der Koffer ist das Ziel, die Zone der Abgabeort – beide sieht man in der Stadt
					_add_tag(tags, "item:", cond.get("item", ""), "★ DELIVER #%d" % (n + 1))
					_add_tag(tags, "zone:", cond.get("zone", ""), "DELIVER HERE #%d" % (n + 1))
				MissionData.COND_DESTROYED:
					_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""),
						"★ DESTROY #%d" % (n + 1))
				MissionData.COND_TOUCHED, MissionData.COND_DAMAGED:
					_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""),
						"OBJECTIVE #%d" % (n + 1))
	for cond: Dictionary in data.get("fail", []):
		if not bool(cond.get("not", false)) and String(cond.get("if", "")) == MissionData.COND_DEAD:
			_add_tag(tags, "unit:", cond.get("unit", ""), "♥ MUST SURVIVE")
		elif not bool(cond.get("not", false)) and String(cond.get("if", "")) == MissionData.COND_DESTROYED:
			_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""), "♥ PROTECT")
	for rule: Dictionary in data.get("rules", []):
		var rule_name := String(rule.get("name", rule.get("id", ""))).strip_edges().to_upper()
		for cond: Dictionary in rule.get("when", []):
			match String(cond.get("if", "")):
				MissionData.COND_IN_ZONE:
					_add_tag(tags, "zone:", cond.get("zone", ""), "TRIGGER: " + rule_name)
				MissionData.COND_TAKEN:
					_add_tag(tags, "item:", cond.get("item", ""), "TRIGGER: " + rule_name)
				MissionData.COND_DELIVERED:
					_add_tag(tags, "item:", cond.get("item", ""), "TRIGGER: " + rule_name)
					_add_tag(tags, "zone:", cond.get("zone", ""), "TRIGGER: " + rule_name)
				# Objekte als Auslöser: dasselbe Zeichen wie im Formular (EVENTS) – man sieht in der Stadt, welche
				# Kiste eine Falle ist, ohne das Skript zu lesen
				MissionData.COND_TOUCHED:
					_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""), "⚡ TOUCH: " + rule_name)
				MissionData.COND_DESTROYED:
					_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""), "✖ DESTROY: " + rule_name)
				MissionData.COND_DAMAGED:
					_add_tag(tags, _object_prefix(data, cond.get("object", "")), cond.get("object", ""), "◎ HIT: " + rule_name)
		for action: Dictionary in rule.get("do", []):
			match String(action.get("do", "")):
				MissionData.ACT_SPAWN:
					for unit_id: Variant in _ids(action, "units"):
						_add_tag(tags, "unit:", unit_id, "APPEARS: " + rule_name)
					for obj_id: Variant in _ids(action, "objects"):
						_add_tag(tags, _object_prefix(data, obj_id), obj_id, "APPEARS: " + rule_name)
					for item_id: Variant in _ids(action, "items"):
						_add_tag(tags, "item:", item_id, "APPEARS: " + rule_name)
				MissionData.ACT_REMOVE:
					for obj_id: Variant in _ids(action, "objects"):
						_add_tag(tags, _object_prefix(data, obj_id), obj_id, "VANISHES: " + rule_name)
				MissionData.ACT_DESTROY:
					for obj_id: Variant in _ids(action, "objects"):
						_add_tag(tags, _object_prefix(data, obj_id), obj_id, "✖ BLOWN UP: " + rule_name)
				MissionData.ACT_MOVE_OBJECT:
					_add_tag(tags, _object_prefix(data, action.get("object", "")), action.get("object", ""),
						"⇄ MOVES: " + rule_name)
				MissionData.ACT_DETONATE:
					# REMOTE EXPLOSIVE der Figuren (2026-10-19): unter dem Leger, welche Regel seine Bomben zündet
					for unit_id: String in _bombers(data, action):
						_add_tag(tags, "unit:", unit_id, "✹ BOMB SET OFF: " + rule_name)
	# BRIEFING: Dinge mit einer Zielakte tragen „▣ DOSSIER“ – man sieht in der Stadt, worüber der Spieler vor dem Einsatz
	# liest, und denkt beim Umbauen an die Akte (Foto, Text). thing_kind kennt Figur, Waffe, Zone, Objekt und Prop.
	var brief: Variant = data.get("brief")
	var dossiers: Variant = (brief as Dictionary).get("dossiers", []) if brief is Dictionary else []
	if dossiers is Array:
		for dossier: Variant in dossiers:
			if not (dossier is Dictionary):
				continue
			var thing := str((dossier as Dictionary).get("thing", ""))
			var kind := MissionData.thing_kind(data, thing)
			if kind != "":
				_add_tag(tags, kind + ":", thing, "▣ DOSSIER")
	# BEFEHLE: „▶ ORDERS A“ unter der Person, „▣ TAKEN BY 5F75“ unter dem Koffer, „▸ 5F75 GOES HERE“ unter der Zone
	OrdersMarkers.add_roles(data, tags)
	return tags


## Gizmo-Präfix eines "object"-Felds: Die Kennung kann ein Original-Objekt ODER ein Prop sein (beide Listen teilen
## sich das Feld, new_id hält sie eindeutig)
static func _object_prefix(data: Dictionary, id: Variant) -> String:
	return "prop:" if MissionData.object_list_of(data, str(id) if id != null else "") == "props" else "object:"


## Listenfeld einer Aktion (units/objects/items) – leer, wenn es fehlt oder von Hand kaputt bearbeitet ist
static func _ids(action: Dictionary, key: String) -> Array:
	var list: Variant = action.get(key, [])
	return list if list is Array else []


## DETONATE BOMB: wessen Bomben – die gewählte Person, bei ANY MISSION BOMB ("") jede, die eine REMOTE EXPLOSIVE anheftet
static func _bombers(data: Dictionary, action: Dictionary) -> Array[String]:
	var who := str(action.get("unit", "")) if action.get("unit") != null else ""
	if who != "":
		return [who]
	return MissionData.OrdersData.remote_planters(data)


static func _add_tag(tags: Dictionary, prefix: String, id: Variant, text: String) -> void:
	var sid := String(id) if id != null else ""
	if sid == "":
		return
	var key := prefix + sid
	var list: PackedStringArray = tags.get(key, PackedStringArray())
	if not list.has(text):
		list.append(text)
	tags[key] = list


static func _has_prefix(lines: PackedStringArray, prefix: String) -> bool:
	for line in lines:
		if line.begins_with(prefix):
			return true
	return false


# ==============================================================================
#  AUSWAHL
# ==============================================================================

## Marker unter dem Zeiger: Auswahl-Dictionary oder {}. types = nur diese Arten (leer = alle).
## Mit Beschriftung zählt auch ein Klick auf das Schild oder auf die Linie Figur–Schild; ohne nur der Fuß.
func pick(camera: Camera3D, screen: Vector2, types: Array = [], areas := true) -> Dictionary:
	var best := {}
	var best_d := PICK_PX
	var area_hit := {}
	var area_d := INF
	var k := _px_per_font(camera) if show_labels else 0.0
	for key: String in _gizmos:
		var g: Gizmo = _gizmos[key]
		if not types.is_empty() and not types.has(g.selection.get("type", "")):
			continue
		if not is_instance_valid(g.node) or not g.node.visible or camera.is_position_behind(g.pick):
			continue
		var at := camera.unproject_position(g.pick)
		var d := at.distance_to(screen)
		if show_labels and g.label != null and g.label.visible and g.mode != SHOW_HIDDEN:
			var anchor := g.label.global_position
			if not camera.is_position_behind(anchor):
				var top := camera.unproject_position(anchor)
				g.screen = top
				d = minf(d, Geometry2D.get_closest_point_to_segment(screen, at, top).distance_to(screen))
				if _label_rect(g, g.mode, k * float(g.label.font_size) * CHAR_EM,
						k * float(g.label.font_size) * LINE_EM).has_point(screen):
					d = minf(d, LABEL_HIT_PX)
		if d < best_d:
			best_d = d
			best = g.selection
		if areas and g.pick_radius > 0.0:
			# Fläche: Strahl auf die Ebene der Zone
			var from := camera.project_ray_origin(screen)
			var dir := camera.project_ray_normal(screen)
			if absf(dir.y) > 0.0001:
				var t := (g.pick.y - from.y) / dir.y
				if t > 0.0:
					var p := from + dir * t
					var r := Vector2(p.x - g.pick.x, p.z - g.pick.z).length()
					if r < g.pick_radius and r < area_d:
						area_d = r
						area_hit = g.selection
	return best if not best.is_empty() else area_hit


static func selection_key(sel: Dictionary) -> String:
	match String(sel.get("type", "")):
		"agent":
			return "agent:%d" % int(sel["index"])
		"unit":
			return "unit:" + String(sel["id"])
		"waypoint":
			return "wp:%s:%d" % [String(sel["id"]), int(sel["index"])]
		"item":
			return "item:" + String(sel["id"])
		"zone":
			return "zone:" + String(sel["id"])
		"shot":
			return "shot:%s:%d" % [String(sel["id"]), int(sel["index"])]
		"prop":
			return "prop:" + String(sel["id"])
		"removed":
			return "removed:%d" % int(sel["index"])
		"object":
			return "object:" + String(sel["id"])
		"block":
			return "block:" + String(sel["cell"])
		# Ziel einer MOVE OBJECT-Aktion: Regel und Nummer der Aktion (der Geist gehört zur Aktion, nicht zum Objekt)
		"pose":
			return "pose:%s:%d" % [String(sel.get("id", "")), int(sel.get("index", -1))]
		# Freiform-Karten: Straßen, Häuser und Blockflächen (Griffe zeichnen die Werkzeuge selbst)
		"road":
			return "road:" + String(sel.get("id", ""))
		"house":
			return "house:" + String(sel.get("id", ""))
		"face":
			return "face:" + str(sel.get("at", ""))
		# Schritt eines Befehlssatzes: Person, Satz, Nummer (editor_orders_markers.key_of)
		"order_step":
			return OrdersMarkers.key_of(String(sel.get("id", "")), String(sel.get("set", "")), int(sel.get("index", -1)))
	return ""


func set_highlight(selected: Dictionary, hovered: Dictionary) -> void:
	var h := selection_key(selected)
	var o := selection_key(hovered)
	if h == _highlight and o == _hover:
		return
	_highlight = h
	_hover = o
	_update_levels()   # die neue Auswahl bleibt auch auf einer anderen Etage sichtbar, die alte nicht mehr
	_apply_highlight()
	_draw_paths()


func _apply_highlight() -> void:
	# Blockschilder sind im Stadtwerkzeug das, woran man arbeitet – die bleiben hell (außer beim Gelände- und
	# Gras-/Wasser-Pinsel, die mit den Blöcken nichts zu tun haben)
	var dim_blocks: bool = _dimmed and editor != null and (editor.terrain_mode() or editor.paint_mode())
	for key: String in _gizmos:
		var g: Gizmo = _gizmos[key]
		if not is_instance_valid(g.node):
			continue
		var on := key == _highlight
		var hover := key == _hover
		# Wegpunkte gehören zur Figur: Ist die Figur gewählt, leuchten ihre Punkte mit
		var glow := on
		if not on and key.begins_with("wp:") and _highlight.begins_with("unit:"):
			glow = key.get_slice(":", 1) == _highlight.get_slice(":", 1)
		if g.ring != null:
			var c := g.base_color
			if glow:
				c = Color.WHITE
			elif hover:
				c = g.base_color.lightened(0.45)
			g.ring.material_override = _flat(c, GHOST_ALPHA if g.ghost else (0.9 if (glow or hover) else 0.65))
			g.ring.scale = Vector3.ONE * (1.18 if glow else 1.0)
		_update_beam(g, on)
		if g.label != null:
			# Ein Wegpunkt, dessen Zeile im Schild der Person steht, zeigt sein eigenes nur, wenn er selbst gewählt ist
			g.want_label = (g.has_label and (show_labels or on or hover)) or (on and not g.has_label)
			if key.begins_with("shot:") and not _shots_active and not on:
				g.want_label = false
			var alpha := 1.0
			if g.ghost:
				alpha = GHOST_ALPHA
			elif _dimmed and not on and not hover and (dim_blocks or not key.begins_with("block:")):
				alpha = DIM_ALPHA
			var col := Color.WHITE if glow else (g.base_color.lightened(0.3) if hover else g.base_color)
			col.a = alpha
			g.label.modulate = col
			g.label.outline_modulate = Color(0.0, 0.0, 0.0, 0.95 * alpha)
			var range_end := 0.0 if (on or hover) else LABEL_RANGE
			g.label.visibility_range_end = range_end
			g.label.font_size = LABEL_FONT_ON if glow else LABEL_FONT
			if g.tag != null:
				g.tag.modulate = Color(EditorTheme.COL_NEUTRAL, alpha)
				g.tag.outline_modulate = Color(0.0, 0.0, 0.0, 0.95 * alpha)
				g.tag.visibility_range_end = range_end
				g.tag.font_size = g.label.font_size
	_declutter()


## Lichtsäule über der gewählten Person/Waffe: sichtbar auch hinter Fassaden (kein Tiefentest), damit man die
## Auswahl in einer vollen Stadt wiederfindet. Genau eine; alle anderen verlieren ihre.
func _update_beam(g: Gizmo, on: bool) -> void:
	var beam := g.node.get_node_or_null("SelBeam") as MeshInstance3D
	var wants := on and String(g.selection.get("type", "")) in ["unit", "agent", "item"]
	if wants and beam == null:
		beam = MeshInstance3D.new()
		beam.name = "SelBeam"
		beam.mesh = _beam_mesh
		beam.material_override = _flat(Color.WHITE, 0.7, true)
		beam.position = Vector3(0.0, _beam_mesh.height / 2.0, 0.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.node.add_child(beam)
		_beam = beam
	elif not wants and beam != null:
		g.node.remove_child(beam)
		beam.queue_free()


# ==============================================================================
#  ENTZERRUNG DER SCHILDER
# ==============================================================================

## Bildpunkte je Schriftpixel eines fixed_size-Schildes: Die Engine skaliert es mit der Tiefe, auf dem Bildschirm
## bleibt pixel_size * Sichthöhe / (2 tan(FOV/2)). Gleicher Maßstab wie Mausposition und unproject_position.
func _px_per_font(camera: Camera3D) -> float:
	var vh := camera.get_viewport().get_visible_rect().size.y
	return LABEL_PIXEL * vh / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))


## Geschätztes Bildschirmrechteck eines Schildes in der Form mode. Das Schild hängt unten am Anker (unten
## ausgerichtet), die goldenen Zeilen darunter (oben ausgerichtet). cw/lh = Zeichenbreite/Zeilenhöhe in px.
func _label_rect(g: Gizmo, mode: int, cw: float, lh: float) -> Rect2:
	var lines := g.full_lines
	var chars := g.full_chars
	var below := 0
	match mode:
		SHOW_SHORT:
			lines = 1
			chars = g.short_text.length()
		SHOW_SQUAD:
			lines = g.squad_text.count("\n") + 1
			chars = _widest(g.squad_text.split("\n"))
		SHOW_FULL:
			if g.tag != null and g.tag_lines > 0:
				below = g.tag_lines
				chars = maxi(chars, g.tag_chars)
	var w := float(chars) * cw
	return Rect2(g.screen.x - w * 0.5, g.screen.y - float(lines) * lh, w, float(lines + below) * lh)


## Schilder ohne Überlappung setzen (gierig nach Rang, dann Nähe): voll, sonst nur Kennung, sonst gar nicht.
## Auswahl und Zeiger stehen immer voll da. Dicht stehende Agenten werden zu "SQUAD A1–A4" zusammengefasst.
func _declutter() -> void:
	_declutter_wait = DECLUTTER_EVERY
	var t0 := Time.get_ticks_usec()
	var camera: Camera3D = null
	if editor != null and editor.cam != null:
		camera = editor.cam.camera
	if camera == null or not camera.is_inside_tree():
		for key: String in _gizmos:
			var g: Gizmo = _gizmos[key]
			if g.label != null:
				_show(g, SHOW_FULL if g.want_label else SHOW_HIDDEN)
		return
	var k := _px_per_font(camera)
	var view := camera.get_viewport().get_visible_rect().grow(VIEW_MARGIN)
	var eye := camera.global_position
	var order: Array = []
	for key: String in _gizmos:
		var g: Gizmo = _gizmos[key]
		if g.label == null:
			continue
		g.squad_text = ""
		g.merged = false
		if not g.want_label or not is_instance_valid(g.node) or not g.node.is_visible_in_tree():
			_show(g, SHOW_HIDDEN)
			continue
		var anchor := g.label.global_position
		var rank := _rank(g, key)
		var dist := eye.distance_to(anchor)
		if (dist > LABEL_RANGE and rank > RANK_HOVER) or camera.is_position_behind(anchor):
			_show(g, SHOW_HIDDEN)   # zu weit (dort steht das Fernsymbol) oder hinter der Kamera
			continue
		g.screen = camera.unproject_position(anchor)
		if not view.has_point(g.screen):
			_show(g, SHOW_HIDDEN)
			continue
		order.append([rank, dist, g])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	_merge_squad(order, k)
	var placed: Array[Rect2] = []
	for entry: Array in order:
		var g: Gizmo = entry[2]
		var fs := float(g.label.font_size)
		var cw := fs * CHAR_EM * k
		var lh := fs * LINE_EM * k
		if int(entry[0]) <= RANK_HOVER:
			_show(g, SHOW_FULL)
			placed.append(_label_rect(g, SHOW_FULL, cw, lh))
			continue
		if g.merged:
			_show(g, SHOW_HIDDEN)
			continue
		var tries: Array = [SHOW_SQUAD] if g.squad_text != "" else [SHOW_FULL, SHOW_SHORT]
		var chosen := SHOW_HIDDEN
		for mode in tries:
			if mode == SHOW_SHORT and g.short_text == "":
				continue
			var rect := _label_rect(g, mode, cw, lh)
			# Wer die Form wechseln will, braucht etwas mehr Platz als wer sie behält – sonst flackert es beim Zoomen
			var probe := rect if g.mode == mode else rect.grow(HYSTERESIS_PX)
			if not _overlaps(probe, placed):
				chosen = mode
				placed.append(rect)
				break
		_show(g, chosen)
	last_declutter_usec = Time.get_ticks_usec() - t0


func _rank(g: Gizmo, key: String) -> int:
	if key == _highlight:
		return RANK_HIGHLIGHT
	if key == _hover:
		return RANK_HOVER
	match String(g.selection.get("type", "")):
		"agent":
			return RANK_AGENT
		"unit":
			if g.scripted:
				return RANK_KEY_UNIT
			return RANK_HOSTILE if g.hostile else RANK_UNIT
		"item":
			return RANK_ITEM
		"zone":
			return RANK_ZONE
		"block":
			return RANK_BLOCK
		"waypoint":
			if _highlight.begins_with("unit:") and key.get_slice(":", 1) == _highlight.get_slice(":", 1):
				return RANK_ROUTE
			return RANK_WAYPOINT
		"order_step":
			# Befehle der gewählten Person (oder eines ihrer Schritte) wie ihre Route vorn – sonst wie Wegpunkte
			if (_highlight.begins_with("unit:") or _highlight.begins_with("ostep:")) \
					and key.get_slice(":", 1) == _highlight.get_slice(":", 1):
				return RANK_ROUTE
			return RANK_WAYPOINT
		"shot":
			return RANK_SHOT
	return RANK_CITY


## Agenten, deren volle Schilder sich überlappen, bekommen EIN Schild beim kleinsten Agenten ("SQUAD A1–A4");
## die anderen schweigen. Gewählte oder überfahrene Agenten sind nicht dabei – die zeigen ihr volles Schild.
func _merge_squad(order: Array, k: float) -> void:
	var agents: Array[Gizmo] = []
	for entry: Array in order:
		if int(entry[0]) == RANK_AGENT:
			agents.append(entry[2])
	if agents.size() < 2:
		return
	var rects: Array[Rect2] = []
	for g in agents:
		var fs := float(g.label.font_size)
		# Um die halbe Hysterese vergrößert: Schilder, die sich fast berühren, gelten schon als Trupp – sonst
		# verlöre das Setzen unten einen einzelnen Agenten ganz, statt ihn im Truppschild zu nennen
		rects.append(_label_rect(g, SHOW_FULL, fs * CHAR_EM * k, fs * LINE_EM * k).grow(HYSTERESIS_PX * 0.5))
	# Gruppen überlappender Schilder (höchstens vier Agenten – einfaches Zusammenlegen genügt)
	var group: Array[int] = []
	for i in agents.size():
		group.append(i)
	for i in agents.size():
		for j in range(i + 1, agents.size()):
			if group[i] != group[j] and rects[i].intersects(rects[j]):
				var old := group[j]
				for m in agents.size():
					if group[m] == old:
						group[m] = group[i]
	for root_index in agents.size():
		var members: Array[int] = []   # Agentennummern (0..3)
		var leader: Gizmo = null
		for m in agents.size():
			if group[m] != root_index:
				continue
			var index := int(agents[m].selection.get("index", 0))
			members.append(index)
			if leader == null or index < int(leader.selection.get("index", 0)):
				leader = agents[m]
		if members.size() < 2:
			continue
		members.sort()
		var names := ""
		if members[members.size() - 1] - members[0] == members.size() - 1:
			names = "A%d–A%d" % [members[0] + 1, members[members.size() - 1] + 1]
		else:
			var parts := PackedStringArray()
			for index in members:
				parts.append("A%d" % (index + 1))
			names = " · ".join(parts)
		for m in agents.size():
			if group[m] == root_index and agents[m] != leader:
				agents[m].merged = true
		leader.squad_text = "SQUAD " + names + ("\n" + leader.floor_line if leader.floor_line != "" else "")


static func _overlaps(rect: Rect2, placed: Array[Rect2]) -> bool:
	for other in placed:
		if rect.intersects(other):
			return true
	return false


## Schild in eine Form bringen. Der Text wird nur bei einer echten Änderung gesetzt (das baut das Schild neu).
func _show(g: Gizmo, mode: int) -> void:
	if mode != SHOW_HIDDEN:
		var text := g.full_text
		if mode == SHOW_SHORT:
			text = g.short_text
		elif mode == SHOW_SQUAD:
			text = g.squad_text
		if g.label.text != text:
			g.label.text = text
	g.label.visible = mode != SHOW_HIDDEN
	if g.tag != null:
		g.tag.visible = mode == SHOW_FULL and g.tag_lines > 0
	g.mode = mode


static func _widest(lines: PackedStringArray) -> int:
	var widest := 0
	for line in lines:
		widest = maxi(widest, line.length())
	return widest


# ==============================================================================
#  BAUSTEINE
# ==============================================================================

## Marker holen oder (bei neuer Signatur) neu bauen. icon != "": Fernsymbol in icon_color auf Höhe icon_y.
func _ensure(key: String, sig: String, builder: Callable, icon := "", icon_color := Color.WHITE, icon_y := 1.0) -> Gizmo:
	var g: Gizmo = _gizmos.get(key)
	if g != null and g.sig == sig and is_instance_valid(g.node):
		return g
	if g != null and is_instance_valid(g.node):
		g.node.queue_free()
	g = Gizmo.new()
	g.key = key
	g.sig = sig
	g.node = builder.call()
	g.node.name = key.replace(":", "_")
	add_child(g.node)
	g.ring = g.node.get_meta("ring") if g.node.has_meta("ring") else null
	g.base_color = g.node.get_meta("color") if g.node.has_meta("color") else Color.WHITE
	g.label = _make_label()
	g.node.add_child(g.label)
	if icon != "":
		g.icon = _make_icon(icon, icon_color, icon_y)
		g.node.add_child(g.icon)
	_gizmos[key] = g
	return g


func _place(g: Gizmo, pos: Vector3, yaw_deg: float) -> void:
	g.node.global_position = pos
	g.node.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	g.pick = pos + Vector3(0.0, 1.0, 0.0)


## Schildtext festlegen. short = Kurzform für enge Stellen, tag = goldene Skriptzeilen. Welche Form wirklich zu
## sehen ist, entscheidet danach _declutter (die läuft am Ende jedes Abgleichs).
func _set_label(g: Gizmo, text: String, color: Color, level: int, short := "", tag := "") -> void:
	g.level = level
	var full := text
	g.floor_line = ""
	if level >= 0:
		# Etage immer, wenn das Ding in einem Haus steht – auch im Erdgeschoss (sonst hielt man es für draußen); im Keller
		# auch in einer Tunnelhälfte des Hauses ([BASEMENT 1], editor_world.building_for)
		var entry = editor.world.building_for(g.node.global_position, level)
		if entry != null:
			g.floor_line = "[%s]" % EditorWorld.level_name(entry, level)
			full += "\n" + g.floor_line
	g.full_text = full
	g.short_text = short
	var lines := full.split("\n")
	g.full_lines = lines.size()
	g.full_chars = _widest(lines)
	g.base_color = color
	if g.label.position == Vector3.ZERO:
		g.label.position = Vector3(0.0, LABEL_Y, 0.0)
	if tag != "":
		if g.tag == null:
			g.tag = _make_label()
			g.tag.name = "Tag"
			g.tag.vertical_alignment = VERTICAL_ALIGNMENT_TOP   # hängt unter dem Schild
			g.tag.modulate = EditorTheme.COL_NEUTRAL
			g.tag.visible = false
			g.node.add_child(g.tag)
		if g.tag.text != tag:
			g.tag.text = tag
		g.tag.position = g.label.position
		var tag_lines := tag.split("\n")
		g.tag_lines = tag_lines.size()
		g.tag_chars = _widest(tag_lines)
	else:
		g.tag_lines = 0
		g.tag_chars = 0
		if g.tag != null:
			g.tag.visible = false


func _make_label() -> Label3D:
	var label := Label3D.new()
	label.name = "Label"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = LABEL_PIXEL
	label.font_size = LABEL_FONT
	label.outline_size = 10
	label.no_depth_test = true
	label.render_priority = 20
	label.outline_render_priority = 19
	label.double_sided = true
	label.shaded = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.visibility_range_end = LABEL_RANGE
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return label


## Fernsymbol: erscheint erst jenseits der Schildweite (Sichtweite der Engine, je Kamera, weich eingeblendet) –
## herausgezoomt sah man sonst gar nicht mehr, wer wo steht
func _make_icon(text: String, color: Color, y: float) -> Label3D:
	var icon := Label3D.new()
	icon.name = "Icon"
	icon.text = text
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.fixed_size = true
	icon.pixel_size = LABEL_PIXEL
	icon.font_size = ICON_FONT
	icon.outline_size = 8
	icon.modulate = color
	icon.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	icon.no_depth_test = true
	icon.render_priority = 21
	icon.outline_render_priority = 20
	icon.double_sided = true
	icon.shaded = false
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.position = Vector3(0.0, y, 0.0)
	icon.visibility_range_begin = LABEL_RANGE - 10.0
	icon.visibility_range_begin_margin = 10.0
	icon.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return icon


## Unbeleuchtetes Material in einer Farbe (geteilt je Farbe und Deckkraft)
func _flat(color: Color, alpha := 1.0, no_depth := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%s" % [color.to_html(), alpha, str(no_depth)]
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	if alpha < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.no_depth_test = no_depth
	if no_depth:
		mat.render_priority = 10
	_mats[key] = mat
	return mat


func _line_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.no_depth_test = true
	mat.render_priority = 12
	return mat


func _ring_mesh(radius: float) -> TorusMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.07
	torus.outer_radius = radius + 0.07
	torus.rings = 32
	torus.ring_segments = 6
	return torus


func _add_ring(holder: Node3D, color: Color, radius: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = _ring_mesh(radius)
	ring.material_override = _flat(color, 0.65)
	ring.position = Vector3(0.0, 0.08, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(ring)
	holder.set_meta("ring", ring)
	holder.set_meta("color", color)
	return ring


## Agent index (0..3) des Spielers. EuroCorp: der bisherige Marker, unverändert. Kirche/Unguided: der Körper der
## Fraktion (PlayerFaction.look_role – Zelot bzw. Punk), gebaut wie squad.spawn ihn im Spiel baut: privater Würfel aus
## "AGENT-<index>", vor dem Bau kein weiterer Wurf, Config.AGENT_HEIGHT, immer männlich – so sieht der Autor hier
## denselben Agenten, mit dem der Spieler losläuft.
## disguise_role != "": Der Agent startet getarnt (COVER) – der Marker zeigt den Klon, gebaut mit derselben Regel wie
## im Spiel (HumanoidBuilder.build_seeded mit disguise_seed), dazu ein mintgrüner Ring „getarnt“.
func _agent_marker(index: int, faction: String, disguise_role := "", disguise_seed := "") -> Node3D:
	if disguise_role != "":
		var clone := _figure_marker(disguise_role, disguise_seed, EditorTheme.COL_AGENT)
		var mint := MeshInstance3D.new()
		mint.name = "CloneRing"
		mint.mesh = _ring_mesh(0.84)
		mint.material_override = _flat(COL_CLONE, 0.75)
		mint.position = Vector3(0.0, 0.1, 0.0)
		mint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clone.add_child(mint)   # ohne Meta: Auswahl und Hover leuchten weiter am Agentenring
		return clone
	var seed_text := "AGENT-%d" % index
	if PlayerFaction.is_default(faction):
		return _figure_marker(Config.ROLE_AGENT, seed_text, EditorTheme.COL_AGENT)
	return _figure_marker(PlayerFaction.look_role(faction), seed_text, EditorTheme.COL_AGENT, true)


## squad_look: Agent des Spielers im Körper einer Fraktion (_agent_marker) – feste Größe, männlich, kein Wurf vor dem
## Bau; sonst die Regel für Personen aus humanoid_builder.build_seeded (30 % Frauen, aber nur in zivilen Rollen – Nutzer
## 2026-10-13: „Nur Zivilisten können Frauen sein.“ –, Größe gewürfelt).
func _figure_marker(role: String, seed_text: String, color: Color, squad_look := false) -> Node3D:
	var holder := Node3D.new()
	var figure := Node3D.new()
	figure.name = "Figure"
	holder.add_child(figure)
	# Gleiche Figur bei jedem Neubau: Der Würfel des Baukastens wird aus der Kennung gesät
	var rig: Dictionary = {}
	if squad_look:
		var rng: RandomNumberGenerator = editor.ctx.rng
		var saved_seed := rng.seed
		var saved_state := rng.state
		rng.seed = hash(seed_text)
		rig = editor.humanoids.build(figure, Config.AGENT_HEIGHT, role, false)
		rng.seed = saved_seed
		rng.state = saved_state
	else:
		# DIESELBE Regel wie die Starttarnung im Spiel (mission_runner): Geschlecht, Größe und Aussehen aus der Saat,
		# Würfel und Bezirk gesichert – Vorschau = Spiel
		var body: Dictionary = editor.humanoids.build_seeded(figure, role, seed_text)
		var built: Variant = body.get("rig")
		if built is Dictionary:
			rig = built
	if squad_look:
		# Das Handy der Punks gehört nicht zum Agenten (squad.spawn wirft es ebenso weg) – unsichtbar wäre es zwar,
		# aber ein toter Knoten je Marker
		var phone: Variant = rig.get("phone")
		if phone is Node:
			(phone as Node).queue_free()
	_add_ring(holder, color, 0.62)
	# Blickrichtung: flaches Dreieck vor den Füßen (Figuren schauen nach -Z)
	var arrow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.45, 0.55, 0.04)
	arrow.mesh = prism
	arrow.material_override = _flat(color, 0.85)
	arrow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	arrow.position = Vector3(0.0, 0.1, -0.95)
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(arrow)
	return holder


## MILITIA SPIDER: das echte Modell (SpiderModel.build mit den Materialien des Editors), Körper SPIDER_DROP über dem
## gesetzten Punkt, ein Fußkreis in Teamfarbe (dort stehen die Füße in Ruhe – man sieht, welche Dächer sie überspannt)
## und ein großer Richtungspfeil vorn am Kreis. Die Beine legt _pose_spider, sobald der Marker im Baum an seinem Platz
## steht. Liefert der Baukasten nichts (Datei fehlt noch, Fehler), bleiben Kreis und Pfeil – der Marker ist trotzdem da.
func _spider_marker(color: Color) -> Node3D:
	var holder := Node3D.new()
	var model: Dictionary = SpiderModel.build(editor.materials)
	var root: Variant = model.get("root")
	if root is Node3D:
		var body := root as Node3D
		body.position = Vector3(0.0, SPIDER_DROP, 0.0)
		holder.add_child(body)
		for mesh: Variant in model.get("meshes", []):
			if mesh is GeometryInstance3D:
				# Im Spiel blendet VIEW_RANGE (260 m) sie aus – im Editor soll sie aus jeder Höhe zu sehen sein
				(mesh as GeometryInstance3D).visibility_range_end = 0.0
		holder.set_meta("model", model)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var torus := TorusMesh.new()
	torus.inner_radius = SPIDER_FOOT_RING - 0.25
	torus.outer_radius = SPIDER_FOOT_RING + 0.25
	torus.rings = 64
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = _flat(color, 0.65)
	ring.position = Vector3(0.0, 0.15, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(ring)
	holder.set_meta("ring", ring)
	holder.set_meta("color", color)
	# Blickrichtung: flaches Dreieck vorn am Fußkreis (vorn = −Z wie bei den Figuren und am Modell)
	var arrow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(2.4, 2.8, 0.1)
	arrow.mesh = prism
	arrow.material_override = _flat(color, 0.85)
	arrow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	arrow.position = Vector3(0.0, 0.2, -(SPIDER_FOOT_RING + 1.8))
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(arrow)
	return holder


## POLIZEIFAHRZEUG: das SW-Modell (#08 Streifenwagen/Flugstreife, #09 Bulli) über einem Kreis in Teamfarbe; die
## Flugstreife hängt in Streifenflughöhe (wie im Spiel) mit einem Lot zum gesetzten Punkt und einem kleinen Kreis darunter.
## Ohne Modell (Datei fehlt) bleiben Kreis und Lot – der Marker ist trotzdem da.
func _vehicle_marker(kind: String, color: Color) -> Node3D:
	var holder := Node3D.new()
	var body := PoliceTool.vehicle_model(kind, editor.materials)
	if body != null:
		if kind == MissionData.VEHICLE_FLYER:
			body.position.y += PoliceTool.FLY_ALT - float(PoliceTool.HEIGHT[kind]) * 0.5
		else:
			body.position.y += PoliceTool.PARK_LIFT
		# In einem schlichten Node3D wie Figur und Spinne: das INTEL-FOTO (photo_mode) blendet nur Geometrie-KINDER des Halters
		# aus (Ring, Lot) – der Wagen soll auf dem Foto bleiben
		var model := Node3D.new()
		model.name = "Model"
		model.add_child(body)
		holder.add_child(model)
	var radius := PoliceTool.footprint_radius(kind)
	var ring := PoliceTool.ring(radius, Color(color.r, color.g, color.b, 0.65))
	holder.add_child(ring)
	holder.set_meta("ring", ring)
	holder.set_meta("color", color)
	if kind == MissionData.VEHICLE_FLYER:
		holder.add_child(PoliceTool.stem(PoliceTool.FLY_ALT - float(PoliceTool.HEIGHT[kind]) * 0.5,
			Color(color.r, color.g, color.b, 0.55)))
	return holder


## Beine der Marker-Spinne EINMAL in Ruhehaltung legen: SpiderModel.rest_pose braucht die Wurzel im Baum an ihrem
## endgültigen Platz. Die Glieder hängen an der Wurzel, die am Halter – Ziehen und Drehen nehmen sie starr mit.
func _pose_spider(holder: Node3D) -> void:
	if holder.has_meta("posed") or not holder.has_meta("model") or not holder.is_inside_tree():
		return
	holder.set_meta("posed", true)
	var model: Dictionary = holder.get_meta("model")
	SpiderModel.rest_pose(model, SPIDER_DROP)


func _waypoint_marker(color: Color) -> Node3D:
	var holder := Node3D.new()
	var gem := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 8
	sphere.rings = 4
	gem.mesh = sphere
	gem.material_override = _flat(color, 0.9)
	gem.position = Vector3(0.0, 0.5, 0.0)
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(gem)
	_add_ring(holder, color, 0.35)
	return holder


func _item_marker(weapon: String) -> Node3D:
	if Cargo.has(weapon):
		return _cargo_marker(weapon)
	var holder := Node3D.new()
	var model := WeaponModel.build(weapon, editor.materials)
	model.position = Vector3(0.0, 0.18, 0.0)
	model.rotation = Vector3(0.0, 0.0, PI / 2.0)
	holder.add_child(model)
	_add_ring(holder, EditorTheme.COL_ITEM, 0.55)
	return holder


## MISSIONSGEGENSTAND: der Koffer flach auf der breiten Seite (um Z gedreht wie im Spiel am Boden), aber MITTIG auf dem
## Ring und auf dem Boden – sein Ursprung ist der Griff, mit der Waffen-Lage ragte er 0,4 m zur Seite und schwebte
## (Mitte und Dicke aus den Maßen der gebauten Teile, gilt so auch für den Datenkern ohne Griff). Dazu ein zweiter,
## goldener Innenring ohne Meta (Auswahl und Zeiger leuchten weiter am Außenring): schon von oben kein Waffenfund.
func _cargo_marker(cargo_id: String) -> Node3D:
	var holder := Node3D.new()
	var model := Cargo.build(cargo_id, editor.materials)
	var bounds := _model_bounds(model)
	model.position = -bounds.get_center()
	var lay := Node3D.new()
	lay.name = "Lying"
	lay.rotation = Vector3(0.0, 0.0, PI / 2.0)
	lay.position = Vector3(0.0, bounds.size.x * 0.5 + 0.01, 0.0)   # Dicke (X) wird nach der Drehung die Höhe
	lay.add_child(model)
	holder.add_child(lay)
	_add_ring(holder, EditorTheme.COL_ITEM, 0.62)
	var inner := MeshInstance3D.new()
	inner.name = "CargoRing"
	inner.mesh = _ring_mesh(0.44)
	inner.material_override = _flat(COL_WIRE, 0.75)
	inner.position = Vector3(0.0, 0.08, 0.0)
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(inner)
	return holder


## Umriss eines Modells aus seinen direkten Mesh-Kindern (im eigenen Raum des Modells) – leer ohne Meshes
static func _model_bounds(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child: Node in model.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var part := mesh_node.transform * mesh_node.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


func _zone_marker(radius: float) -> Node3D:
	var holder := Node3D.new()
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.04
	cyl.radial_segments = 48
	cyl.rings = 1
	disc.mesh = cyl
	disc.material_override = _flat(EditorTheme.COL_ZONE, 0.16)
	disc.position = Vector3(0.0, 0.06, 0.0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(disc)
	var wall := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = 2.4
	tube.radial_segments = 48
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	wall.mesh = tube
	wall.material_override = _flat(EditorTheme.COL_ZONE, 0.10)
	wall.position = Vector3(0.0, 1.2, 0.0)
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(wall)
	_add_ring(holder, EditorTheme.COL_ZONE, radius)
	return holder


func _shot_marker() -> Node3D:
	var holder := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = MeshFactoryBox.make(Vector3(0.9, 0.6, 1.2))
	body.material_override = _flat(Color(0.9, 0.9, 1.0), 0.9)
	holder.add_child(body)
	var lens := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.34
	cyl.height = 0.5
	lens.mesh = cyl
	lens.material_override = _flat(EditorTheme.COL_CYAN, 0.9)
	lens.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	lens.position = Vector3(0.0, 0.0, -0.8)
	holder.add_child(lens)
	holder.set_meta("color", EditorTheme.COL_SHOT)
	return holder


func _small_ring(color: Color, radius: float) -> Node3D:
	var holder := Node3D.new()
	_add_ring(holder, color, radius)
	return holder


## Geist am MOVE OBJECT-Ziel: das Original-Objekt OHNE Körper (body "none" – ein Körper auf LAYER_BUILDINGS finge
## die Mausstrahlen von editor_world.pick ab, und das Ziehen spränge auf den eigenen Geist), durchsichtig über die
## Instanz-Transparenz, ohne Schatten. Der Maßstab sitzt am Modell, nicht am Halter: Schild und Ring sollen nicht
## mitwachsen. Ohne Bibliothek (Export ohne assets/swars_objects) bleibt der Ring.
func _pose_marker(asset: String, scale: float) -> Node3D:
	var holder := Node3D.new()
	var model: Node3D = SwarsObjects.instantiate(asset, true, "none") if asset != "" else null
	var radius := 1.4
	if model != null:
		model.scale = Vector3.ONE * scale
		holder.add_child(model)
		for node: Node in model.find_children("*", "GeometryInstance3D", true, false):
			var geo := node as GeometryInstance3D
			geo.transparency = POSE_ALPHA
			geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Röntgen-Schimmer ohne Tiefentest: Ein versenktes Tor (Ziel unter dem Boden) war sonst unsichtbar – nur Pfeil
			# und Beschriftung standen da. Überlagerung je Instanz, die geteilten Materialien bleiben unberührt.
			geo.material_overlay = _flat(COL_POSE, 0.18, true)
		var size := SwarsObjects.size_of(asset) * scale
		radius = clampf(maxf(size.x, size.z) * 0.5, 0.8, 12.0)
	_add_ring(holder, COL_POSE, radius)
	return holder


func _cross_marker() -> Node3D:
	var holder := Node3D.new()
	var red := Color(1.0, 0.25, 0.2)
	for angle: float in [PI / 4.0, -PI / 4.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = MeshFactoryBox.make(Vector3(1.4, 0.08, 0.16))
		bar.material_override = _flat(red, 0.9, true)
		bar.rotation = Vector3(0.0, angle, 0.0)
		bar.position = Vector3(0.0, 0.25, 0.0)
		holder.add_child(bar)
	holder.set_meta("color", red)
	return holder


## Geplanter Block (noch nicht gebaut): durchscheinender Quader über dem Grundstück in der Zielhöhe.
## Schon gebaut: nur ein Rahmen am Boden, die Beschriftung sagt, was vorgegeben ist.
func _block_marker(height: float, built: bool) -> Node3D:
	var holder := Node3D.new()
	var lot := Config.SIDEWALK_SIZE - 2.0 * Config.SIDEWALK_SETBACK
	if not built and height > 0.6:
		var ghost := MeshInstance3D.new()
		ghost.mesh = MeshFactoryBox.make(Vector3(lot * 0.7, height, lot * 0.7))
		ghost.material_override = _flat(EditorTheme.COL_CITY, 0.22)
		ghost.position = Vector3(0.0, height / 2.0, 0.0)
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ghost)
	var frame := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = lot * 0.5 - 0.25
	torus.outer_radius = lot * 0.5 + 0.25
	torus.rings = 4
	torus.ring_segments = 4
	frame.mesh = torus
	frame.rotation = Vector3(0.0, PI / 4.0, 0.0)
	frame.scale = Vector3(1.41, 1.0, 1.41)
	frame.material_override = _flat(EditorTheme.COL_CITY, 0.5)
	frame.position = Vector3(0.0, 0.2, 0.0)
	holder.add_child(frame)
	holder.set_meta("color", EditorTheme.COL_CITY)
	return holder


## Wo steht die Kamera einer Einstellung? Gleiche Rechnung wie camera_rig/editor_camera: Pivot pos, Drehung yaw,
## Kamera um pitch geneigt im Abstand zoom dahinter.
static func shot_geometry(shot: Dictionary) -> Dictionary:
	var pivot := MissionData.v3(shot.get("pos"))
	var yaw := deg_to_rad(float(shot.get("yaw", Config.CAMERA_YAW_DEG)))
	var pitch := deg_to_rad(float(shot.get("pitch", Config.CAMERA_PITCH_DEG)))
	var zoom := float(shot.get("zoom", 40.0))
	var basis := Basis(Vector3.UP, yaw)
	var local := Vector3(0.0, sin(pitch), cos(pitch)) * zoom
	var cam_pos := pivot + basis * local
	var xform := Transform3D(basis * Basis(Vector3.RIGHT, -pitch), cam_pos)
	return {"pivot": pivot, "xform": xform}


# ==============================================================================
#  LINIEN (Patrouillen, Warnkreis, Kamerafahrten)
# ==============================================================================

func _draw_paths() -> void:
	_path_mesh.clear_surfaces()
	var data: Dictionary = editor.data
	var any := false
	for unit: Dictionary in data["units"]:
		var points: Array = unit["patrol"]["points"]
		if points.is_empty():
			continue
		var id := String(unit["id"])
		var selected := _highlight == "unit:" + id or _highlight.begins_with("wp:%s:" % id)
		var color := EditorTheme.team_color(String(unit.get("team", "")))
		color.a = 0.95 if selected else 0.45
		if not any:
			_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		var chain: Array[Vector3] = [MissionData.v3(unit["pos"])]
		for wp: Dictionary in points:
			chain.append(MissionData.v3(wp["pos"]))
		var lift := Vector3(0.0, 0.25, 0.0)
		for i in chain.size() - 1:
			_line(chain[i] + lift, chain[i + 1] + lift, color)
			_arrow_head(chain[i] + lift, chain[i + 1] + lift, color)
		if String(unit["patrol"].get("mode", "loop")) == MissionData.PATROL_LOOP and points.size() > 1:
			var back := color
			back.a *= 0.5
			_dashed(chain[chain.size() - 1] + lift, chain[1] + lift, back)
	# Warnkreis der gewählten feindlichen Person: so weit entdeckt sie den Trupp (ALERT RANGE im Inspektor).
	# Jede Änderung läuft über sync() hierher, der Kreis wächst also beim Drehen am Zahlenfeld mit.
	if _highlight.begins_with("unit:"):
		var guard := MissionData.find(data, "units", _highlight.substr(5))
		# Warnweite 0 (von Hand in der Datei) zeichnet keinen Strich – eine leer begonnene Fläche meldet
		# ImmediateMesh.surface_end() sonst als Fehler, und das bei jedem Neuzeichnen
		if not guard.is_empty() and String(guard.get("team", "")) == MissionData.TEAM_HOSTILE \
				and float(guard.get("alert", 22.0)) > 0.0:
			if not any:
				_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
				any = true
			_alert_circle(MissionData.v3(guard["pos"]), float(guard.get("alert", 22.0)))
	for scene: Dictionary in data["cutscenes"]:
		var shots: Array = scene["shots"]
		var id := String(scene["id"])
		var selected := _highlight.begins_with("shot:%s:" % id)
		# Außerhalb der Arbeit an Zwischensequenzen nur ein Hauch – sonst ziehen sich Kameralinien durch jedes Werkzeug
		var alpha := (0.8 if selected else 0.3) if _shots_active else SHOTS_FADED_ALPHA
		for s in shots.size():
			var geo := shot_geometry(shots[s])
			var cam: Vector3 = geo["xform"].origin
			var pivot: Vector3 = geo["pivot"]
			if not any:
				_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
				any = true
			var c := Color(1.0, 1.0, 1.0, alpha)
			_dashed(cam, pivot, c)
			_cross(pivot, 1.2, c)
			if s > 0:
				var prev: Vector3 = shot_geometry(shots[s - 1])["xform"].origin
				_line(prev, cam, Color(EditorTheme.COL_CYAN, alpha))
	# MOVE OBJECT-Pfeile (Objekt → Geist) und EVENT WIRES (Auslöser → Ziel): erst sammeln, dann zeichnen – eine leer
	# begonnene Fläche meldete surface_end() als Fehler
	var segments: Array = _pose_segments(data) + _wire_segments(data) + _deliver_segments(data)
	if not segments.is_empty():
		if not any:
			_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		for seg: Array in segments:
			_dashed(seg[0], seg[1], seg[2])
			_arrow_tip(seg[0], seg[1], seg[2])
	# BEFEHLE: Wege von der Person durch jeden GO TO / PICK UP (durchgezogen mit Pfeil), zurück auf Posten gestrichelt
	var order_paths: Array = OrdersMarkers.path_segments(self, data)
	if not order_paths.is_empty():
		if not any:
			_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		for seg: Array in order_paths:
			if bool(seg[3]):
				_dashed(seg[0], seg[1], seg[2])
			else:
				_line(seg[0], seg[1], seg[2])
			_arrow_head(seg[0], seg[1], seg[2])
	if any:
		_path_mesh.surface_end()


## Gestrichelter Pfeil vom gesetzten Platz jedes bewegten Objekts zu seinem Ziel – hell, wenn Objekt oder Ziel
## gewählt sind. [[von, nach, Farbe], …]
func _pose_segments(data: Dictionary) -> Array:
	var out: Array = []
	var lift := Vector3(0.0, 0.6, 0.0)
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		var rule_id := String((rule as Dictionary).get("id", ""))
		var actions: Variant = (rule as Dictionary).get("do", [])
		if not (actions is Array):
			continue
		for i in (actions as Array).size():
			var action: Variant = (actions as Array)[i]
			if not (action is Dictionary) or String((action as Dictionary).get("do", "")) != MissionData.ACT_MOVE_OBJECT \
					or bool((action as Dictionary).get("back", false)):
				continue
			var obj_id := String((action as Dictionary).get("object", ""))
			if MissionData.object_list_of(data, obj_id) != "objects":
				continue
			var target := pose_target(data, action)
			var a: Vector3 = target["home"] + lift
			var b: Vector3 = target["pos"] + lift
			if a.distance_to(b) < 0.3:
				continue   # nur gedreht: der Geist steht auf dem Objekt, ein Pfeil hätte keine Richtung
			var on := _highlight == "pose:%s:%d" % [rule_id, i] or _highlight == "object:" + obj_id
			out.append([a, b, Color(COL_POSE, 0.95 if on else 0.5)])
	return out


## EVENT WIRES: je Regel Strichlinien von jedem Auslöser-Ding im WHEN (Zone, Objekt, Person, Waffe) zu jedem Ding,
## das ihr DO anfasst (erscheinen, verschwinden, sprengen, bewegen, Ton/Explosion am Ort …). Bei offenem SCRIPT-Reiter
## alle Regeln (die der Auswahl heller), sonst nur die Regeln, an denen das gewählte Ding hängt – eine volle Mission
## wäre sonst ein Drahtverhau über der Stadt.
func _wire_segments(data: Dictionary) -> Array:
	var out: Array = []
	var focus := _wire_focus()
	var thing := String(focus[0])
	var focus_rule := String(focus[1])
	if not _wires_all and thing == "" and focus_rule == "":
		return out
	var lift := Vector3(0.0, WIRE_LIFT, 0.0)
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		var r := rule as Dictionary
		var sources := _rule_sources(r)
		var targets := _rule_targets(r, data)
		if sources.is_empty() or targets.is_empty():
			continue
		var mine := (focus_rule != "" and String(r.get("id", "")) == focus_rule) or \
			(thing != "" and (sources.has(thing) or targets.has(thing)))
		if not mine and not _wires_all:
			continue
		var color := Color(COL_WIRE, 0.9 if mine else 0.4)
		for s: String in sources:
			var a := _thing_pos(data, s)
			if a == Vector3.INF:
				continue
			for t: String in targets:
				if t == s:
					continue
				var b := _thing_pos(data, t)
				if b == Vector3.INF or a.distance_to(b) < 0.5:
					continue
				out.append([a + lift, b + lift, color])
	return out


## ITEM DELIVERED TO ZONE (Ziel, Niederlage oder Regel): je Paar ein Pfeil vom Gegenstand zur Zone – der Weg, den der
## Trupp ihn tragen muss. Immer da (blass wie die Patrouillen, eine Mission hat davon nur ein, zwei), hell, wenn
## Gegenstand oder Zone gewählt sind oder der SCRIPT-Reiter offen ist. Dasselbe Paar aus Ziel UND Regel nur einmal.
func _deliver_segments(data: Dictionary) -> Array:
	var out: Array = []
	var lift := Vector3(0.0, DELIVER_LIFT, 0.0)
	for pair: Array in delivered_pairs(data):
		var item_id := String(pair[0])
		var zone_id := String(pair[1])
		var a := _thing_pos(data, item_id)
		var b := _thing_pos(data, zone_id)
		if a == Vector3.INF or b == Vector3.INF or a.distance_to(b) < 0.5:
			continue   # gelöscht, oder der Koffer liegt schon in der Zone – ein Pfeil hätte keine Richtung
		var on := _wires_all or _highlight == "item:" + item_id or _highlight == "zone:" + zone_id
		out.append([a + lift, b + lift, Color(EditorTheme.COL_ITEM, 0.95 if on else 0.45)])
	return out


## Alle Paare [Gegenstand, Zone] aus ITEM DELIVERED-Bedingungen (Ziele, Niederlagen, Regeln) – jedes einmal, nur
## vollständige (beides gewählt)
static func delivered_pairs(data: Dictionary) -> Array:
	var lists: Array = [data.get("fail", [])]
	for key: String in ["objectives", "rules"]:
		var owners: Variant = data.get(key, [])
		if not (owners is Array):
			continue
		for owner: Variant in owners:
			if owner is Dictionary:
				lists.append((owner as Dictionary).get("when", []))
	var seen := {}
	var out: Array = []
	for list: Variant in lists:
		if not (list is Array):
			continue
		for cond: Variant in list:
			if not (cond is Dictionary) or String((cond as Dictionary).get("if", "")) != MissionData.COND_DELIVERED:
				continue
			var item_id := str((cond as Dictionary).get("item", ""))
			var zone_id := str((cond as Dictionary).get("zone", ""))
			var pair_key := item_id + ">" + zone_id
			if item_id == "" or zone_id == "" or seen.has(pair_key):
				continue
			seen[pair_key] = true
			out.append([item_id, zone_id])
	return out


## Worum es bei den Drähten geht: [Kennung des gewählten Dings, Regel-Kennung bei einem gewählten MOVE-Ziel]
func _wire_focus() -> Array:
	var parts := _highlight.split(":")
	if parts.size() < 2:
		return ["", ""]
	match parts[0]:
		"unit", "zone", "item", "object", "prop", "wp", "ostep":
			return [parts[1], ""]
		"pose":
			return ["", parts[1]]
	return ["", ""]


## Auslöser-Dinge einer Regel (Kennungen aus ihrem WHEN)
static func _rule_sources(rule: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for cond: Variant in rule.get("when", []):
		if not (cond is Dictionary):
			continue
		var c := cond as Dictionary
		var ids: Array = []
		match String(c.get("if", "")):
			MissionData.COND_IN_ZONE:
				ids = [c.get("zone", ""), c.get("who", "")]
			MissionData.COND_TOUCHED:
				ids = [c.get("object", ""), c.get("who", "")]
			MissionData.COND_DESTROYED, MissionData.COND_DAMAGED:
				ids = [c.get("object", "")]
			MissionData.COND_DEAD, MissionData.COND_PERSUADED, MissionData.COND_BODY_FOUND:
				ids = [c.get("unit", "")]
			MissionData.COND_TAKEN:
				ids = [c.get("item", "")]
			MissionData.COND_DELIVERED:
				ids = [c.get("item", ""), c.get("zone", "")]
			MissionData.COND_HEALTH:
				ids = [c.get("who", "")]
			MissionData.COND_ORDERS_DONE, MissionData.COND_ORDERS_STEP, MissionData.COND_BOMB_ARMED:
				ids = [c.get("unit", "")]
		for id: Variant in ids:
			var sid := str(id) if id != null else ""
			# "any_agent"/"all_agents" sind keine Dinge mit Platz
			if sid != "" and sid != MissionData.WHO_ANY_AGENT and sid != MissionData.WHO_ALL_AGENTS and not out.has(sid):
				out.append(sid)
	return out


## Ziel-Dinge einer Regel (Kennungen, die ihr DO anfasst). data nur für DETONATE BOMB ohne Person (jede, die eine Remote anheftet).
static func _rule_targets(rule: Dictionary, data: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	for action: Variant in rule.get("do", []):
		if not (action is Dictionary):
			continue
		var a := action as Dictionary
		var ids: Array = []
		match String(a.get("do", "")):
			MissionData.ACT_SPAWN, MissionData.ACT_REMOVE:
				ids = _ids(a, "units") + _ids(a, "objects") + _ids(a, "items")
			MissionData.ACT_DESTROY:
				ids = _ids(a, "objects")
			MissionData.ACT_KILL, MissionData.ACT_ALARM:
				ids = _ids(a, "units")
			MissionData.ACT_MOVE_OBJECT:
				ids = [a.get("object", "")]
			MissionData.ACT_MOVE:
				ids = [a.get("unit", ""), a.get("zone", "")]
			MissionData.ACT_ORDERS, MissionData.ACT_ORDERS_STOP:
				ids = [a.get("unit", "")]
			MissionData.ACT_DETONATE:
				ids = _bombers(data, a)   # Draht zum Leger (wie RUN ORDERS) – bei ANY MISSION BOMB zu jedem
			MissionData.ACT_SOUND, MissionData.ACT_EXPLODE:
				match String(a.get("where", "")):
					MissionData.WHERE_ZONE:
						ids = [a.get("zone", "")]
					MissionData.WHERE_OBJECT:
						ids = [a.get("object", "")]
		for id: Variant in ids:
			var sid := str(id) if id != null else ""
			if sid != "" and not out.has(sid):
				out.append(sid)
	return out


## Ort eines Dings für die Drähte (Figur, Waffe, Zone, Objekt, Prop) – Vector3.INF, wenn es das Ding nicht gibt
static func _thing_pos(data: Dictionary, id: String) -> Vector3:
	var thing := MissionData.find_thing(data, id)
	if thing.is_empty():
		return Vector3.INF
	return MissionData.v3(thing.get("pos"))


## Gestrichelter Bodenkreis (Warnweite) um eine Person
func _alert_circle(center: Vector3, radius: float) -> void:
	if radius <= 0.0:
		return
	var color := Color(EditorTheme.COL_HOSTILE, 0.6)
	var at := center + Vector3(0.0, 0.15, 0.0)
	for i in ALERT_SEGMENTS:
		var a0 := TAU * float(i) / float(ALERT_SEGMENTS)
		var a1 := TAU * float(i + 1) / float(ALERT_SEGMENTS)
		_dashed(at + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius),
			at + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius), color)


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_path_mesh.surface_set_color(color)
	_path_mesh.surface_add_vertex(a)
	_path_mesh.surface_set_color(color)
	_path_mesh.surface_add_vertex(b)


func _dashed(a: Vector3, b: Vector3, color: Color) -> void:
	var length := a.distance_to(b)
	var steps := clampi(int(length / 1.2), 1, 200)
	for i in steps:
		if i % 2 == 1:
			continue
		_line(a.lerp(b, float(i) / steps), a.lerp(b, float(i + 1) / steps), color)


func _arrow_head(a: Vector3, b: Vector3, color: Color) -> void:
	var dir := b - a
	dir.y = 0.0
	if dir.length() < 1.5:
		return
	dir = dir.normalized()
	var mid := a.lerp(b, 0.55)
	var side := dir.cross(Vector3.UP) * 0.45
	_line(mid, mid - dir * 0.8 + side, color)
	_line(mid, mid - dir * 0.8 - side, color)


## Pfeilspitze am Ende b, auch für senkrechte Pfeile (ein versinkendes Tor): _arrow_head kennt nur die Ebene. Senkrecht
## mit vier Zacken, damit die Spitze aus jedem Blickwinkel zu sehen ist.
func _arrow_tip(a: Vector3, b: Vector3, color: Color) -> void:
	var dir := b - a
	if dir.length() < 0.6:
		return
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP)
	var sides: Array[Vector3] = []
	if side.length() < 0.3:
		sides = [Vector3.RIGHT, Vector3.BACK]
	else:
		sides = [side.normalized()]
	var back := b - dir * 0.8
	for s: Vector3 in sides:
		_line(b, back + s * 0.45, color)
		_line(b, back - s * 0.45, color)


func _cross(p: Vector3, size: float, color: Color) -> void:
	_line(p - Vector3(size, 0, 0), p + Vector3(size, 0, 0), color)
	_line(p - Vector3(0, 0, size), p + Vector3(0, 0, size), color)
	_line(p - Vector3(0, size, 0), p + Vector3(0, size, 0), color)


## Kleiner Helfer: Quader-Mesh ohne den geteilten Cache von MeshFactory (die Editor-Marker dürfen ihre Meshes
## nicht mit der Stadt teilen – MeshFactory.release() im Spiel leert den Cache)
class MeshFactoryBox:
	static func make(size: Vector3) -> BoxMesh:
		var box := BoxMesh.new()
		box.size = size
		return box
