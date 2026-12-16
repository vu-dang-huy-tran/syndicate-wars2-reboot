extends Node3D
## mission_editor.gd – DER MISSIONSEDITOR (Szene res://editor.tscn). Baut dieselbe Stadt wie das Spiel (gleicher
## Seed, gleiche Eingriffe der Mission), aber ohne Leben darin: keine Passanten, kein Verkehr, keine Navigation.
## Darüber liegen die Marker (editor_markers.gd), die Oberfläche (editor_ui.gd) und die Kamera (editor_camera.gd).
##
## DATEN: data ist die Mission als Dictionary (Format: mission_data.gd). Jede Änderung läuft über edit(): Das legt
## einen Rückgängig-Schnappschuss an (tiefe Kopie – eine Mission ist wenige KB groß), ändert und zeichnet neu.
##
## STADT: Blöcke und Viertel ändern die Bebauung – das zeigt der Editor als Geisterquader und baut es erst mit
## REBUILD CITY (F6) wirklich (Szene neu laden mit dem ungespeicherten Stand). Straßenmöbel und Original-Objekte
## entstehen dagegen sofort mit denselben Bauaufrufen wie im Spiel (city_edits.gd).
##
## Wechsel ins Spiel und zurück: session.gd (Test spielen: F5).
##
## ARBEIT GEHT NIE VERLOREN: Fenster schließen, NEU, ÖFFNEN und MENÜ fragen bei ungespeicherter Arbeit (SAVE FIRST /
## DISCARD); alle zwei Minuten eine Sicherung je Karte unter user://editor_autosaves/; F5 und F6 legen Rückgängig-Verlauf,
## Werkzeug, Pinsel, Auswahl und offenes Haus in session.gd ab (STATE_META) und holen sie nach dem Neuladen zurück.

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const CitySize = preload("res://scripts/world/city_size.gd")
const Session = preload("res://scripts/mission/session.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const PixelViewport = preload("res://scripts/render/pixel_viewport.gd")
const OutlinePostProcess = preload("res://scripts/render/outline_post_process.gd")
const WorldEnvironmentBuilder = preload("res://scripts/world/world_environment_builder.gd")
const CityBuilder = preload("res://scripts/world/city_builder.gd")
const CityEdits = preload("res://scripts/world/city_edits.gd")
const LightCuller = preload("res://scripts/world/light_culler.gd")
const LightAnimator = preload("res://scripts/effects/light_animator.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")
const HumanoidBuilder = preload("res://scripts/characters/humanoid_builder.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const EditorCamera = preload("res://scripts/editor/editor_camera.gd")
const EditorWorld = preload("res://scripts/editor/editor_world.gd")
const EditorMarkers = preload("res://scripts/editor/editor_markers.gd")
const EditorUI = preload("res://scripts/editor/editor_ui.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const SwarsObjects = preload("res://scripts/world/swars_objects.gd")
const Names = preload("res://scripts/data/names.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const EditorTerrain = preload("res://scripts/editor/editor_terrain.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const Inspector = preload("res://scripts/editor/editor_inspector.gd")
## BEFEHLE einer Person (Nutzer 2026-10-13: „Einem NPC kann ich Aktionen triggern“): Formulare, Punkteklicken, Skriptzeilen.
## Lädt diese Datei nicht vor (kein preload-Kreis) – orders_tool unten.
const EditorOrders = preload("res://scripts/editor/editor_orders.gd")
## FREIE KARTE (city.base "freeform"): Live-Stadt, Werkzeuge ROADS/HOUSES, NEU-Dialog. Keine dieser Dateien lädt
## mission_editor.gd vor (kein preload-Kreis); die Freiform-Pakete laden sie selbst dynamisch.
const EditorCityLive = preload("res://scripts/editor/editor_city_live.gd")
const EditorRoads = preload("res://scripts/editor/editor_roads.gd")
const EditorHouses = preload("res://scripts/editor/editor_houses.gd")
const EditorDistricts = preload("res://scripts/editor/editor_districts.gd")
## KELLER, TUNNEL, BRÜCKEN (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4): CITY › UNDERGROUND (U) und
## CITY › BRIDGES (Y) – anders als ROADS/HOUSES in BEIDEN Stadtarten (freie Karte live, Rasterstadt als Geister + F6).
## Die Werkzeuge werden erst in _create_tools GELADEN (load, nicht preload – wie der Briefing-Schirm): Ein Fehler in einem
## von ihnen legt nur dieses Werkzeug still (Hinweis beim Öffnen), nie den ganzen Editor. Sie laden mission_editor.gd nicht
## vor. Die Untergrund-Ansicht schneidet mit der EDITORKAMERA den Boden über einem gezeigten Keller auf (dieselbe Klasse wie
## im Spiel, ohne Abdunkeln).
const UNDERGROUND_TOOL := "res://scripts/editor/editor_underground.gd"
const BRIDGES_TOOL := "res://scripts/editor/editor_bridges.gd"
const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")
const Levels = preload("res://scripts/world/levels.gd")
## CITY-Modi, die es auf beiden Kartenarten gibt (city_tool / open_city_mode)
const UNDERGROUND_MODES := ["underground", "bridges"]
const NewMapDialog = preload("res://scripts/editor/new_map_dialog.gd")
## MILITIA SPIDER: Vorschau am Zeiger (dasselbe Modell wie der Marker, durchscheinend) und release() beim Beenden
const SpiderModel = preload("res://scripts/characters/spider_model.gd")
## Ton der Zwischensequenz-Vorschau (Musik der Sequenz, Ton je Einstellung) – der Editor hat keine Spielmusik
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
## Vorhang zwischen den Szenen (Menü, BACK TO EDITOR, F6): der Editor hebt ihn vor dem Stadtbau selbst (siehe _ready);
## so lange wird höchstens darauf gewartet, dass er weg ist (er hebt sich in 0,45 s)
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")
const CURTAIN_WAIT_MS := 1500
## INTEL-FOTO (BRIEFING › „📷 FROM VIEW“): speichert die Aufnahme in den Missionsbildern
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
## Briefing-Schirm des Spiels für die Vorschau (PREVIEW BRIEFING, Umschalt+F5). Erst beim Öffnen geladen, nicht
## vorgeladen: Ein Fehler im Schirm (er gehört dem Spielmenü) soll nie den ganzen Editor am Start hindern.
const BRIEFING_SCREEN := "res://scripts/ui/briefing_screen.gd"
## Ebenen über dem Editor: Oberfläche 50, Zwischensequenz 60 – das Briefing liegt darüber, der Ladeschirm (120) bleibt oben
const BRIEFING_LAYER := 110
## INTEL-FOTO: Seitenverhältnis und größte Kantenlänge des gespeicherten Bildes (der Briefing-Schirm zeigt 16:9)
const PHOTO_ASPECT := 16.0 / 9.0
const PHOTO_SIZE := Vector2i(1280, 720)
## Objekte/Props mit APPEARS BY SCRIPT: so durchsichtig steht ihr Editor-Knoten da (Instanz-Transparenz)
const SCRIPTED_ALPHA := 0.5
## MOVE OBJECT-Vorschau: so lange steht das Objekt am Ziel, bevor es zurückfährt
const MOVE_PREVIEW_HOLD := 0.8
## Vorschau-Musik leiser, solange eine Sprachzeile läuft (wie MissionAudio.voice im Spiel)
const PREVIEW_DUCK_DB := 8.0

## Gewählt im NEU-Dialog über dem Ladeschirm (kind "empty" | "generated", Bodenart)
signal _map_picked(kind: String, style: String)

const UNDO_LIMIT := 200
## Rückgängig-Schnappschüsse sind tiefe Kopien der ganzen Mission. Ab so viel Layout (Bytes, geschätzt) werden es
## weniger – eine große gezeichnete Stadt mal 200 Schritte füllte sonst den Speicher.
const UNDO_BYTES := 1000000
const DRAG_PX := 5.0
const ROTATE_STEP := 45.0
## Sicherung ungespeicherter Arbeit (alle AUTOSAVE_SECONDS, solange etwas geändert ist)
const AUTOSAVE_PATH := "user://editor_autosave.json"
const AUTOSAVE_SECONDS := 120.0
## Werkzeuge, die mit jedem Klick etwas Neues hinstellen (ESC/Rechtsklick beendet sie)
const PLACING_TOOLS := ["agent", "enemy", "person", "spider", "weapon", "zone", "props", "assets"]
## Werkzeuge, bei denen ein Klick auf eine Hauswand erst die Etage öffnet (statt vor der Wand zu platzieren). SPIDER
## nicht: Die Spinne geht in kein Haus – ein Wandklick setzt sie auf die Straße davor (siehe auch _facade_tool).
const FACADE_TOOLS := ["agent", "enemy", "person", "weapon", "zone", "patrol"]
## Werkzeuge, deren Schatten einen Richtungspfeil trägt (R dreht)
const FACING_TOOLS := ["agent", "enemy", "person", "spider", "props", "assets"]
## Kopie einer Spinne (STRG+D): eine Beinspanne daneben, sonst stünden zwei 25-m-Maschinen ineinander
const SPIDER_COPY_OFFSET := 14.0
## Gold der Zutritts-Umrisse (wie im Spiel, target_info COL_ACCESS)
const COL_ACCESS := Color(1.0, 0.82, 0.3)
## Blickrichtung in Worten: Index = posmod(roundi(yaw / 45), 8). yaw 0 schaut nach -Z (Norden), 90 nach -X (Westen).
const COMPASS := ["NORTH", "NORTH-WEST", "WEST", "SOUTH-WEST", "SOUTH", "SOUTH-EAST", "EAST", "NORTH-EAST"]
## Wörter für die Arten, die ein Skript-Auswahlmodus anklicken lässt. "item" = Ding am Boden: Waffe ODER Missions-
## gegenstand (Koffer …, seit 2026-10-12) – „CLICK A WEAPON OR ITEM“ (bloß „ITEM“ ergäbe „CLICK A ITEM“)
const PICK_WORDS := {"unit": "PERSON", "zone": "ZONE", "item": "WEAPON OR ITEM", "agent": "AGENT", "waypoint": "WAYPOINT",
	"shot": "SHOT", "prop": "FURNITURE", "object": "OBJECT"}

var data: Dictionary = {}
var path := ""
var dirty := false
var tool := "select"
## Einstellungen der Werkzeuge (Rolle, Waffe, Radius, Bautyp …) – bleiben beim Werkzeugwechsel erhalten.
## rot_<werkzeug>: Drehung des nächsten Stücks je Werkzeug (fällt auf rot zurück). enemy_spawn/person_spawn:
## "start" | "script". patrol_insert: Wegpunkte ab diesem Index einfügen (-1 = anhängen). arche "__pick": nur wählen.
## spider_*: SPIDER-Werkzeug – Vorgabe PATROL, damit es nach dem Setzen gleich ans Routenklicken auf die Dächer geht.
var brush := {"agent": 0, "enemy_role": "soldier", "person_role": "civilian", "weapon_item": "minigun",
	"spider_team": "hostile", "spider_behavior": "patrol", "spider_alert": 45.0, "spider_health": 1.0,
	"spider_spawn": "start",
	"zone_radius": 6.0, "zone_name": "ZONE", "arche": "solitaer", "big_type": "turm", "height": 72.0,
	"district": "zentrum", "city_mode": "building", "prop": "street_light", "rot": 0.0,
	"terrain_mode": "raise", "terrain_radius": 20.0, "terrain_strength": 4.0,
	"paint_kind": "grass", "paint_radius": 6.0, "patrol_insert": -1,
	"road_mode": "draw", "house_mode": "single", "house_type": "", "house_w": 8.0, "house_d": 12.0,
	"house_floors": 0, "house_door": 0, "house_yaw": 0.0}
var selection := {}
var hover := {}
var selected_building = null   # BuildingInteriors.Entry

var ctx: BuildContext
var materials: MaterialLibrary
var humanoids: HumanoidBuilder
var city: CityBuilder
var navigation   # CityNavigation
var interiors    # BuildingInteriors
var environment: Environment
var light_culler: LightCuller
var cam: EditorCamera
var world: EditorWorld
var markers: EditorMarkers
var ui: EditorUI
var terrain_edit: EditorTerrain
## Befehle der Personen (editor_orders.gd) – vor _create_tools null; Inspektor, Marker und Skriptfeld fragen über get()
var orders_tool = null
## FREIE KARTE: Live-Stadt (editor_city_live.gd) und die Werkzeuge im CITY-Werkzeug – null auf der Rasterstadt
## (und wenn die Freiform-Pakete fehlen: dann verhält sich der Editor wie bisher)
var city_live = null   # EditorCityLive
var _roads = null      # EditorRoads
var _houses = null     # EditorHouses
var _districts = null  # EditorDistricts (CITY › DISTRICTS auf freien Karten)
## CITY › UNDERGROUND / BRIDGES – auf BEIDEN Kartenarten angelegt (Raster: city_live ist für sie null)
var _underground = null   # EditorUnderground
var _bridges = null       # EditorBridges
## Schnitt in den Boden über einem gezeigten Keller (editor_world meldet ihn bei building_interiors an) – Editorkamera
var _ug_view: UndergroundView

var _render_viewport: Viewport
var _undo: Array = []
var _redo: Array = []
## Namen der Rückgängig-Schritte, parallel zu _undo/_redo ("Place person", "Move" …) – für Toast und Knopf-Tooltip
var _undo_labels: Array = []
var _redo_labels: Array = []
var _last_label := ""
var _last_ms := 0
var _built_blocks := {}      # Blockvorgaben, mit denen die Stadt gebaut wurde ("gx,gz" -> JSON)
var _prop_nodes := {}        # id -> {"node": Node3D, "sig": String}
var _object_nodes := {}      # id -> {"node": Node3D, "sig": String}
var _hidden := {}            # Schlüssel -> {"found": Dictionary, "xform": Transform3D}
var _press := {}             # linke Taste gedrückt: {"screen", "sel", "dragging", "panning"}
var _painting := false
var _mouse := Vector2.ZERO
var _cursor: Node3D                 # Platzierungsschatten (Ring, Stab, Richtungspfeil) – dreht mit der Pinsel-Drehung
var _cursor_label: Label3D
var _label_anchor: Node3D           # trägt _cursor_label UNGEDREHT (sonst schwänge die Schrift mit R herum)
var _cursor_ring: MeshInstance3D
var _cursor_stick: MeshInstance3D
var _cursor_arrow: MeshInstance3D
## SPIDER: durchscheinende Spinne am Zeiger (erst beim ersten Gebrauch gebaut, siehe _show_spider_ghost)
var _spider_ghost: Node3D
## Pinselkreis für Gelände und Gras/Wasser (und rot für ERASE): dünner Ring in echter Größe plus zarte Scheibe
var _brush_ring: MeshInstance3D
var _brush_disc: MeshInstance3D
var _brush_r := 0.0
var _brush_w := 0.0
var _lot_box: MeshInstance3D        # Grundstücksrahmen unter dem Zeiger (CITY: BUILDINGS/DISTRICTS)
var _lot_key := ""                  # gezeichneter Rahmen (Block|Farbe|Höhe) – nur bei Änderung neu
var _erase_probe := {}              # zuletzt gesuchtes Stück für ERASE ({"at", "ms", "found"}) – die Suche ist teuer
var _district_overlay: Node3D
var _street_overlay: Node3D
var _street_hover := ""
var _building_box: MeshInstance3D   # Umriss des Hauses unter dem Zeiger (Werkzeug SELECT)
var _selected_box: MeshInstance3D   # weißer Umriss des gewählten Hauses (bzw. Grundriss der offenen Etage)
var _selected_label: Label3D        # "BLDG 7356 · FLOOR 3" an einer oberen Ecke
## Freie Karte: Kennung des gewählten Hauses ("" = Rasterhaus oder keins). Überlebt den Neubau des Hauses – der alte
## Körper ist dann schon weg und verrät seinen Namen nicht mehr (siehe _follow_rebuilt_house).
var _selected_house_id := ""
## ZUTRITT VERGEBEN: Kennung der Person, für die gerade Häuser angeklickt werden ("" = aus). Jeder Klick auf ein
## Haus schaltet dessen Zutritt um; ESC oder DONE beendet (ein Klick daneben nicht mehr).
var access_pick := ""
## SKRIPT-AUSWAHL: Das Skript (oder ein Formular) lässt ein Ding in der Stadt anklicken statt es aus einer Liste
## zu suchen. {"kinds", "prompt", "on_pick", "multi", "on_done"} – {} = aus. Hat Vorrang vor jedem Werkzeug.
var _script_pick := {}
## Werkzeug, in das PATROL nach DONE zurückkehrt (z. B. ENEMY nach dem Platzieren einer Streife)
var _return_tool := ""
var _banner_key := ""               # zuletzt gezeigtes Hinweisband (nur bei Änderung neu bauen)
var _access_box: MeshInstance3D     # goldene Umrisse der Häuser, die die gewählte Person betreten darf
var _stroke := {}                   # laufender Geländepinsel: {"target": Höhe für FLATTEN}
## GRAS & WASSER (surface_paint.gd): Pinselstrich läuft, Kacheln, die neu gebaut werden müssen, Zeit bis zum
## nächsten Neubau (gedrosselt), gezeigter Stand (encodierte Daten) und Grundflächen der Häuser (einmal gesammelt)
var _paint_stroke := false
var _paint_dirty := {}
var _paint_wait := 0.0
var _paint_shown := ""
var _house_rects: Array = []
var _hover_building = null
var _light: DirectionalLight3D
var _light_saved := {}
var _preview := {}           # laufende Vorschau einer Zwischensequenz
## Ton der Vorschau: eigene Spieler (im Spiel macht das MissionAudio), Dateien je Vorschau einmal geladen
var _preview_music: AudioStreamPlayer
var _preview_voice: AudioStreamPlayer
var _preview_streams := {}   # Pfad -> AudioStream (null = nicht gefunden, nur einmal melden)
## ▶ PREVIEW einer MOVE OBJECT-Aktion (preview_object_move): laufende Bewegung des Editor-Knotens
var _move_tween: Tween
var _letterbox: Array[ColorRect] = []
var _caption: Label
var _preview_info: Label     # "PREVIEW · SHOT 2/3 · ESC OR CLICK TO STOP"
var _briefing: CanvasLayer   # offene Briefing-Vorschau (preview_briefing) – null = zu
var _photo := false          # INTEL-FOTO läuft (capture_view_image): Zeichnung weg, Eingabe gesperrt
var _loading: CanvasLayer
var _loading_label: Label
var _first_street_hint := false   # leere Freiform-Karte: nach dem Aufbau gleich ROADS mit Hinweis
var _autosave_timer: Timer
var _unreadable := ""        # Datei, die beim Start nicht zu lesen war (Dialog nach dem Aufbau)
var _restored_reason := ""   # "rebuild" | "test": Arbeitsstand nach F5/F6 übernommen
var _skip_autosave_check := false
var _ready_done := false
var _frames := 0
var _saved_content_scale := Vector2i.ZERO
var _fog_density := 0.0
var _volumetric_density := 0.0

## Oberflächen-Maßstab des Editors: Das Projekt rechnet in 1152 x 648 (canvas_items) – ein 1920er-Fenster zieht
## alles um 1,67 hoch, für ein Werkzeug mit vielen Feldern viel zu grob. Der Editor rechnet deshalb in 1600 x 900
## und setzt den Maßstab beim Verlassen zurück (das Spiel und sein HUD sind auf 1152 x 648 gebaut).
const UI_BASE := Vector2i(1600, 900)


# ==============================================================================
#  START
# ==============================================================================

func _ready() -> void:
	Session.reset()
	# Fenster-X / Alt+F4 fragt bei ungespeicherter Arbeit erst nach (_notification). Die Einstellung gilt für den
	# ganzen SceneTree – _exit_tree schaltet sie zurück, sonst ließen sich Spiel und Menü nicht mehr schließen.
	get_tree().set_auto_accept_quit(false)
	var request := Session.take()
	path = String(request.get("path", ""))
	_migrate_autosave()
	var unsaved: Variant = request.get("unsaved", {})
	if unsaved is Dictionary and not (unsaved as Dictionary).is_empty():
		data = MissionData.normalize((unsaved as Dictionary).duplicate(true))
		dirty = bool(request.get("dirty", true))
		# Stand kommt aus REBUILD, NEU oder einer Wiederherstellung – die Sicherungsdatei gehört nicht dazu
		_skip_autosave_check = true
	elif path != "":
		data = MissionData.load_file(path)
		if data.is_empty():
			push_warning("Missionseditor: %s nicht lesbar – neue Mission" % path)
			_unreadable = path
			path = ""
		else:
			Session.remember_editor_mission(path)
	var ask_map := data.is_empty() and _wants_map_dialog()
	if data.is_empty():
		data = MissionData.new_mission()
	var win := get_window()
	_saved_content_scale = win.content_scale_size
	win.content_scale_size = UI_BASE
	_show_loading()
	# VORHANG (transition_curtain.gd): Nach einem Szenenwechsel liegt er noch über dem Ladeschirm. Sein Selbst-Heben wartet
	# 0,3 s ruhiger Bilder ab – der Stadtbau finge schon nach drei Bildern an, und die ganze Bauzeit stünde nur der dunkle
	# Vorhang da statt „BUILDING CITY …“. Darum hier heben (die Szene ist schon current, er nimmt es an); ohne Vorhang
	# (Editor direkt gestartet) passiert nichts.
	TransitionCurtain.lift(get_tree())
	if ask_map:
		# Ohne Datei und ohne Sicherung erst fragen, WAS gebaut wird – sonst entstünde die ganze Rasterstadt, um
		# gleich wieder verworfen zu werden (EMPTY GROUND baut nur Boden, Himmel und Gelände)
		var holder := Control.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_loading.add_child(holder)
		NewMapDialog.open(holder, func(kind: String, style: String) -> void: _map_picked.emit(kind, style))
		var picked: Array = await _map_picked
		holder.queue_free()
		if String(picked[0]) == "empty":
			data = _freeform_mission(String(picked[1]))
			if _loading_label != null:
				_loading_label.text = "MISSION EDITOR\nPREPARING EMPTY GROUND …"
	# Der Stadtbau blockiert den Hauptfaden viele Sekunden am Stück – vorher muss der Ladeschirm gezeichnet sein, und der
	# Vorhang muss ganz weg sein: ein halb gehobener fröre sonst über dem Bau ein (Notbremse CURTAIN_WAIT_MS)
	var target := _frames + 3
	var curtain_from := Time.get_ticks_msec()
	while _frames < target or (TransitionCurtain.is_present(get_tree())
			and Time.get_ticks_msec() - curtain_from < CURTAIN_WAIT_MS):
		await get_tree().process_frame
	var started := Time.get_ticks_msec()
	_build_world()
	_create_tools()
	print("Missionseditor: Stadt in %.1f s gebaut" % ((Time.get_ticks_msec() - started) / 1000.0))
	target = _frames + 2
	while _frames < target:
		await get_tree().process_frame
	if _loading != null:
		_loading.queue_free()
		_loading = null
	_ready_done = true
	toggle_light()   # Arbeitslicht von Anfang an – die Nachtstadt ist zum Bauen zu dunkel (Taste/Knopf LIGHT)
	_start_autosave()
	match _restored_reason:
		"rebuild":
			ui.toast("CITY REBUILT – UNDO STILL WORKS")
		"test":
			ui.toast("BACK FROM TEST – UNDO STILL WORKS")
		_:
			if _first_street_hint:
				ui.toast("CITY (9) → ROADS (K): CLICK TO START YOUR FIRST STREET")
			else:
				ui.toast("MISSION EDITOR READY – %s" % String(data.get("title", "")))
	if _unreadable != "":
		_show_unreadable()
	elif _restored_reason == "" and not _skip_autosave_check:
		_offer_autosave()


func _exit_tree() -> void:
	if is_inside_tree():
		get_tree().set_auto_accept_quit(true)   # Spiel und Menü schließen wieder sofort (siehe _ready)
	# Laufende Vorschau-Töne anhalten: ein spielender Stream beim Beenden meldet Godot als Leck (wie music_player)
	for player: AudioStreamPlayer in [_preview_music, _preview_voice]:
		if player != null and is_instance_valid(player):
			player.stop()
			player.stream = null
	_preview_streams.clear()
	if _saved_content_scale != Vector2i.ZERO:
		get_window().content_scale_size = _saved_content_scale
	SwarsObjects.release()   # statische Meshes/Materialien der Original-Objekte, sonst meldet Godot Lecks
	SpiderModel.release()    # geteilte Meshes der Spinnen-Marker (im Spiel räumt combat._exit_tree sie ab)
	SurfacePaint.reset()     # gemalte Flächen und Grasbüschel (statische Materialien)
	# Freie Karte: Modell, Geometrie, Bodenraster und die statischen Callables (Viertel, Bodenhöhe) – ein Callable auf
	# ein freigegebenes Objekt überlebte sonst den Szenenwechsel (Absturz beim Beenden schon einmal gesehen)
	_cancel_city_tools()
	city_live = null
	_roads = null
	_houses = null
	_districts = null
	_underground = null
	_bridges = null
	# Schnittvolumen sind statische Globals (UndergroundView.is_cut fragt ohne Knoten): ausdrücklich abgeben, bevor das Spiel
	# oder das Menü startet – sonst begänne die nächste Szene mit einem Loch im Boden (der Knoten tut es in seinem
	# _exit_tree auch, die Reihenfolge der Kinder ist aber nicht die Sache dieser Datei)
	if _ug_view != null and is_instance_valid(_ug_view):
		_ug_view.release()
	_ug_view = null
	Session.release_all()


## Fenster schließen (X, Alt+F4): mit ungespeicherter Arbeit erst fragen – ohne diese Frage wäre alles seit dem
## letzten Speichern kommentarlos weg
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if not dirty or not _ready_done or ui == null:
		if dirty and not data.is_empty():
			_autosave(true)   # noch im Aufbau (z. B. nach F6): fragen geht nicht – dann wenigstens sichern
		get_tree().quit()
		return
	if not _preview.is_empty():
		_stop_preview()
	close_briefing_preview()   # die Frage erscheint in der Oberfläche – die liegt unter dem Briefing und ist versteckt
	var where := path.get_file() if path != "" else "this new mission"
	var tree := get_tree()
	var save_and_quit := func() -> void: save_then(tree.quit)
	var quit_now := func() -> void:
		_drop_autosave()
		tree.quit()
	ui.choice("QUIT EDITOR", "You have unsaved changes in %s." % where, [
		{"text": "SAVE & QUIT", "call": save_and_quit},
		{"text": "QUIT WITHOUT SAVING", "call": quit_now, "color": EditorTheme.COL_HOSTILE}])


# ==============================================================================
#  SICHERUNG UNGESPEICHERTER ARBEIT, ZULETZT BEARBEITET
# ==============================================================================

## Alle zwei Minuten eine Sicherungskopie, solange etwas ungespeichert ist (Absturz, Stromausfall). Die echte
## Missionsdatei bleibt dabei unberührt – erst SAVE schreibt sie.
func _start_autosave() -> void:
	_autosave_timer = Timer.new()
	_autosave_timer.name = "Autosave"
	_autosave_timer.wait_time = AUTOSAVE_SECONDS
	_autosave_timer.timeout.connect(_autosave)
	add_child(_autosave_timer)
	_autosave_timer.start()


## force: auch während des Aufbaus (Fenster wird dann geschlossen)
func _autosave_path(origin: String) -> String:
	var key := "new" if origin == "" else origin.sha256_text()
	return "user://editor_autosaves/" + key + ".json"


func _migrate_autosave() -> void:
	if not FileAccess.file_exists(AUTOSAVE_PATH):
		return
	var saved := MissionData.load_file(AUTOSAVE_PATH)
	if saved.is_empty():
		return
	var target := _autosave_path(str(saved["editor"].get("autosave_of", "")))
	if not FileAccess.file_exists(target) and DirAccess.make_dir_recursive_absolute(target.get_base_dir()) == OK:
		DirAccess.rename_absolute(AUTOSAVE_PATH, target)


func _autosave(force := false) -> void:
	if not dirty or (not _ready_done and not force):
		return
	var copy := data.duplicate(true)
	if not (copy.get("editor") is Dictionary):
		copy["editor"] = {}
	copy["editor"]["autosave_of"] = path
	if cam != null:
		copy["editor"]["camera"] = {"pivot": MissionData.arr3(cam.pivot), "yaw": cam.yaw, "pitch": cam.pitch,
			"distance": cam.distance}
	var err := MissionData.save_file(copy, _autosave_path(path))
	if err != OK:
		push_warning("Missionseditor: Sicherung fehlgeschlagen (%s)" % error_string(err))


func _drop_autosave() -> void:
	_remove_snapshot(_autosave_path(path))


func _remove_snapshot(snapshot: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(snapshot + suffix):
			DirAccess.remove_absolute(snapshot + suffix)


## Beim Start: Gibt es eine Sicherung dieser Mission, die neuer ist als die Datei – oder einer nie gespeicherten
## neuen Mission (autosave_of "")? Dann anbieten. Die neue Mission zählt immer: Der Editor öffnet beim Start die
## zuletzt bearbeitete Datei, eine abgestürzte NEUE Mission käme sonst nie wieder zur Sprache.
func _offer_autosave(include_new := true) -> void:
	var snapshot := _autosave_path(path)
	if include_new and not FileAccess.file_exists(snapshot):
		snapshot = _autosave_path("")
	if not FileAccess.file_exists(snapshot):
		return
	var saved := MissionData.load_file(snapshot)
	if saved.is_empty():
		return
	var origin := String((saved["editor"] as Dictionary).get("autosave_of", ""))
	if origin != path and origin != "":
		return   # Sicherung einer anderen Datei – bleibt für die liegen
	var when := FileAccess.get_modified_time(snapshot)
	if origin != "" and FileAccess.file_exists(origin) and when < FileAccess.get_modified_time(origin):
		_remove_snapshot(snapshot)
		return
	# Zeitstempel in Ortszeit (get_modified_time liefert UTC-Sekunden)
	var local := when + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var stamp := Time.get_datetime_string_from_unix_time(local, true)
	var text := "Changes from %s were never saved." % stamp
	if origin == "" and path != "":
		text = "A new mission from %s was never saved. Restoring it closes %s (nothing is lost there)." % [stamp, path.get_file()]
	var restore := func() -> void: _restore_autosave(saved, origin)
	ui.choice("RESTORE UNSAVED WORK?", text, [
		{"text": "RESTORE", "call": restore, "color": EditorTheme.COL_CIVILIAN},
		{"text": "IGNORE", "call": _remove_snapshot.bind(snapshot)}])


## Sicherung übernehmen. target = Datei, zu der sie gehört ("" = neue Mission).
func _restore_autosave(saved: Dictionary, target: String) -> void:
	var restored := MissionData.normalize(saved.duplicate(true))
	(restored["editor"] as Dictionary).erase("autosave_of")
	if _block_snapshot(restored) != _built_blocks:
		# Andere Blöcke/Straßen/Hügel: die Stadt muss dafür neu gebaut werden
		ui.busy("RESTORING – BUILDING CITY")
		Session.open_editor(get_tree(), target, restored, true)
		return
	if target == path:
		_push_undo("Restore unsaved work")   # CTRL+Z führt zurück zum Stand der Datei
	else:
		path = target
		_clear_history()
	data = restored
	dirty = true
	selection = {}
	_after_history("RESTORED")


func _show_unreadable() -> void:
	var file := _unreadable.get_file()
	var text := "%s is not valid mission JSON – a new mission was started instead. Fix the file (missing comma?) or open another mission." % file
	if not FileAccess.file_exists(_unreadable):
		text = "%s was not found – a new mission was started instead. Open another mission." % file
	ui.confirm("COULD NOT OPEN", text, "OPEN ANOTHER…", ui.open_dialog, "CLOSE")


func _show_loading() -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 120
	add_child(_loading)
	var black := ColorRect.new()
	black.color = Color(0.01, 0.01, 0.03)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.add_child(black)
	var label := Label.new()
	_loading_label = label
	label.text = "MISSION EDITOR\nBUILDING CITY …"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	_loading.add_child(label)


func _build_world() -> void:
	# Dieselbe Reihenfolge wie main._build_world bis zum Stadtbau: MaterialLibrary und HumanoidBuilder ziehen beim
	# Anlegen aus dem Stadt-Würfel – eine andere Reihenfolge ergäbe eine andere Stadt als im Spiel.
	# Stadtgröße der Mission (city.size_blocks) ZUERST, wie im Spiel (main._load_mission): Bodendunst (WorldEnvironmentBuilder)
	# und Straßenmaterial (MaterialLibrary: Mittellinien nur bis zum Stadtrand) lesen sie schon beim Anlegen – sonst trüge
	# die 9x9-Stadt im Editor Fahrbahnmarkierungen auf der halben Randstraße und Dunst bis zum 11x11-Rand. Würfelt nicht.
	CitySize.apply(data)
	var rng := RandomNumberGenerator.new()
	rng.seed = Config.CITY_SEED
	_render_viewport = PixelViewport.setup(self)
	environment = WorldEnvironmentBuilder.build(self, float(data.get("world", {}).get("dusk", 0.0)))
	var lights := LightAnimator.new()
	add_child(lights)
	materials = MaterialLibrary.new(rng)
	ctx = BuildContext.new(rng, materials, lights)
	humanoids = HumanoidBuilder.new(ctx)
	city = CityBuilder.new(ctx)
	city.edits = data["city"]
	navigation = city.build(self)
	interiors = city.interiors
	light_culler = LightCuller.new()
	add_child(light_culler)
	light_culler.collect(self)
	if EditorCityLive.is_freeform(data["city"]):
		# Freie Karte: jede Straße und jedes Haus entsteht live (kein REBUILD) – über den FreeformBuilder der Stadt
		var live = EditorCityLive.new(city, self, light_culler)
		if live.ready():
			city_live = live
			city_live.streets_root = navigation.streets
			city_live.prime(data)
		else:
			push_warning("Missionseditor: freie Karte, aber der FreeformBuilder fehlt – Straßen und Häuser nicht bearbeitbar")

	cam = EditorCamera.new()
	if _render_viewport == get_viewport():
		add_child(cam)
	else:
		_render_viewport.add_child(cam)
	if Config.TOON_OUTLINES:
		var post: Variant = OutlinePostProcess.attach(cam.camera).material_override
		if post is ShaderMaterial:
			(post as ShaderMaterial).set_shader_parameter("dof_strength", 0.0)   # keine Unschärfe im Editor
	light_culler.camera = cam.camera
	lights.camera = cam.camera
	# UNTERGRUND-ANSICHT: dieselbe Klasse wie im Spiel (main.gd), aber mit der Editorkamera und OHNE Abdunkeln (dim_above
	# bleibt aus – im Editor soll die Stadt drumherum lesbar bleiben). Sie schneidet nur, wenn editor_world eine Kellerebene
	# zeigt; Durchgänge (Tunnelröhren) aus city.passages, per get – ältere Stadtpfade haben das Feld nicht.
	_ug_view = UndergroundView.new()
	_ug_view.name = "UndergroundView"
	add_child(_ug_view)
	refresh_underground_view()
	_fog_density = environment.fog_density
	_volumetric_density = environment.volumetric_fog_density
	LevelOfDetail.apply(self)
	light_culler.update_now()
	var surface: Variant = data["city"].get("surface", {})
	_paint_shown = String((surface as Dictionary).get("data", "")) if surface is Dictionary else ""
	_built_blocks = _block_snapshot()


func _create_tools() -> void:
	world = EditorWorld.new(self, interiors)
	orders_tool = EditorOrders.new(self)
	markers = EditorMarkers.new()
	add_child(markers)
	markers.setup(self)
	terrain_edit = EditorTerrain.new()
	add_child(terrain_edit)
	terrain_edit.load_from(data)
	# UNDERGROUND / BRIDGES auf beiden Kartenarten (Raster: city_live = null – die Werkzeuge zeigen dann Geister, gebaut
	# wird mit F6)
	_underground = _new_city_tool(UNDERGROUND_TOOL)
	_bridges = _new_city_tool(BRIDGES_TOOL)
	if city_live != null:
		_roads = EditorRoads.new(self, world, city_live)
		_houses = EditorHouses.new(self, world, city_live)
		_districts = EditorDistricts.new(self, world, city_live)
		# Aus einer Sitzung auf der Rasterstadt können noch deren Modi im Pinsel stehen – hier gibt es sie nicht
		if not (String(brush.get("city_mode", "")) in (["roads", "houses", "districts", "terrain", "paint"] + UNDERGROUND_MODES)):
			brush["city_mode"] = "roads"
	ui = EditorUI.new()
	add_child(ui)
	ui.setup(self)
	_build_cursor()
	_build_cinema()
	var saved: Variant = data["editor"].get("camera", {})
	if saved is Dictionary and not (saved as Dictionary).is_empty():
		cam.pivot = MissionData.v3(saved.get("pivot"))
		cam.yaw = float(saved.get("yaw", 45.0))
		cam.pitch = float(saved.get("pitch", 55.0))
		cam.distance = float(saved.get("distance", 90.0))
	elif city_live != null and city_live.roads().is_empty():
		# Leeres Gelände: Draufsicht aus ~250 m über dem Ursprung (dort steht der Trupp) – man sieht, wo man zeichnet
		cam.pivot = Vector3.ZERO
		cam.distance = 250.0
		cam.top_view()
	else:
		cam.pivot = _squad_center()
		cam.pitch = 55.0
		cam.distance = 95.0
	cam.ground = Callable(Terrain, "ground_at")
	cam.snap()
	_sync_city()
	markers.sync()
	# Arbeitsstand von vor F5/F6 IMMER abholen (take löscht ihn) – übernommen wird er nur für dieselbe Datei
	var state := Session.take_editor_state()
	if not state.is_empty() and String(state.get("path", "")) == path:
		_apply_state(state)
	elif city_live != null and city_live.roads().is_empty() and city_live.houses().is_empty():
		# Frisch angelegtes leeres Gelände: gleich im Straßenwerkzeug – der erste Klick zeichnet
		brush["city_mode"] = "roads"
		brush["road_mode"] = "draw"
		set_tool("city")
		_first_street_hint = true
	ui.refresh_all()


## Rückgängig-Verlauf, Pinsel, Auswahl, offenes Haus und Werkzeug nach F5/F6 wiederherstellen (_store_state)
func _apply_state(state: Dictionary) -> void:
	_undo = state.get("undo", []) as Array
	_redo = state.get("redo", []) as Array
	_undo_labels = state.get("undo_labels", []) as Array
	_redo_labels = state.get("redo_labels", []) as Array
	var saved_brush: Variant = state.get("brush", {})
	if saved_brush is Dictionary:
		for key: Variant in saved_brush:
			brush[key] = saved_brush[key]
	_restored_reason = String(state.get("reason", "rebuild"))
	var entry = access_building(state.get("building", []))
	var level := int(state.get("level", EditorWorld.CLOSED))
	if entry != null:
		selected_building = entry
		if level >= 0:   # intern gemerkt (_store_state): jede offene Ebene, auch ein Keller (28/29), ist >= 0
			show_level(entry, level)
		else:
			_draw_selected_box()
	var sel: Variant = state.get("selection", {})
	if sel is Dictionary and not (sel as Dictionary).is_empty():
		var s := sel as Dictionary
		if not _sel_dict(s).is_empty() or String(s.get("type", "")) == "block":
			select(s, false)
	elif bool(state.get("building_selected", false)) and entry != null:
		selection = {"type": "building"}
		markers.set_highlight(selection, hover)
		ui.refresh_selection()
	var tab := int(state.get("tab", 0))
	if tab >= 0 and tab < ui._tabs.get_tab_count():
		ui._tabs.current_tab = tab
	# Zuletzt: set_tool baut Überlagerungen (Viertel, Straßen, Geländevorschau) und das Hinweisband neu auf
	set_tool(String(state.get("tool", "select")))


## Arbeitsstand für die Rückkehr ablegen (vor REBUILD und TEST SPIELEN). reason: "rebuild" | "test"
func _store_state(reason: String) -> void:
	var sel := selection
	if String(sel.get("type", "")) == "building":
		sel = {}   # ein Haus ist ein Knotenverweis und überlebt den Neubau nicht – building/level stellen es wieder her
	var anchor: Array = []
	var level := EditorWorld.CLOSED   # intern (Keller 28/29) – der Arbeitsstand bleibt im Speicher, nie auf Platte
	if selected_building != null and is_instance_valid(selected_building.body):
		anchor = access_anchor(selected_building)
		if world.shown_entry == selected_building:
			level = world.shown_level
	Session.store_editor_state({"path": path, "reason": reason, "undo": _undo, "redo": _redo,
		"undo_labels": _undo_labels, "redo_labels": _redo_labels, "tool": tool, "brush": brush.duplicate(true),
		"selection": sel.duplicate(true), "building_selected": String(selection.get("type", "")) == "building",
		"tab": ui.current_tab(), "building": anchor, "level": level})


func _squad_center() -> Vector3:
	var sum := Vector3.ZERO
	for slot: Dictionary in data["squad"]:
		sum += MissionData.v3(slot["pos"])
	return sum / 4.0


# ==============================================================================
#  ÄNDERN, RÜCKGÄNGIG
# ==============================================================================

## Eine Änderung an der Mission. rebuild_forms = false: das auslösende Formularfeld behält den Fokus (Zahlenfelder);
## schnell aufeinanderfolgende Änderungen desselben Felds werden dann zu EINEM Rückgängig-Schritt.
func edit(label: String, change: Callable, rebuild_forms := true) -> void:
	var now := Time.get_ticks_msec()
	var merge := not rebuild_forms and label == _last_label and now - _last_ms < 900
	if not merge:
		_push_undo(label)
	_last_label = label
	_last_ms = now
	change.call()
	_after_change(rebuild_forms)


## Rückgängig-Schnappschuss mit Namen (label steht im Toast "UNDONE: …" und im Tooltip des UNDO-Knopfs)
func _push_undo(label := "") -> void:
	_undo.append(data.duplicate(true))
	_undo_labels.append(label if label != "" else "Change")
	var limit := UNDO_LIMIT
	if city_live != null:
		var weight: int = city_live.layout_weight()
		if weight > UNDO_BYTES:
			limit = maxi(20, int(float(UNDO_LIMIT) * float(UNDO_BYTES) / float(weight)))
	while _undo.size() > limit:
		_undo.pop_front()
	while _undo_labels.size() > _undo.size():
		_undo_labels.pop_front()
	_redo.clear()
	_redo_labels.clear()


func _clear_history() -> void:
	_undo.clear()
	_redo.clear()
	_undo_labels.clear()
	_redo_labels.clear()


## Name des Schritts, den UNDO zurücknimmt ("" = nichts zu tun)
func undo_label() -> String:
	return String(_undo_labels.back()) if not _undo_labels.is_empty() and not _undo.is_empty() else ""


## Name des Schritts, den REDO wiederholt ("" = nichts zu tun)
func redo_label() -> String:
	return String(_redo_labels.back()) if not _redo_labels.is_empty() and not _redo.is_empty() else ""


func _after_change(rebuild_forms: bool) -> void:
	dirty = true
	_validate_selection()
	_sync_city()
	markers.sync()
	markers.set_highlight(selection, hover)
	ui.data_changed(rebuild_forms)
	_update_district_overlay()
	_update_street_overlay()
	_draw_access_boxes()
	refresh_underground_view()   # Rückgängig/Neu-Abgleich: Durchgänge und Keller können neu gebaut sein


## Untergrund-Ansicht des Editors neu ausrichten: Kamera, Gebäuderegister und das AKTUELLE Durchgangsregister
## (city.passages – nach einem Neuaufbau der Durchgänge, CityUnderground.rebuild_live, kann es ein anderer Knoten sein).
## Die Schnittvolumen werden im nächsten Bild neu aus building_interiors.underground_spaces() gerechnet. Billig (eine
## Schleife über die offenen Häuser) – die Werkzeuge rufen es nach jedem Untergrund-Neuaufbau und nach Rückgängig.
func refresh_underground_view() -> void:
	if _ug_view == null or not is_instance_valid(_ug_view) or cam == null or interiors == null:
		return
	var passages_v: Variant = city.get("passages") if city != null else null
	var passages: Node = passages_v if is_instance_valid(passages_v) and passages_v is Node else null
	_ug_view.setup(cam.camera, interiors, passages)


## Eine Änderung an der gezeichneten Stadt (Straßen, Häuser, Blockflächen): Rückgängig-Schnappschuss, Änderung am
## CityModel (change bekommt das Modell), Live-Abgleich – nur das Geänderte wird neu gebaut –, dann das Layout in die
## Mission schreiben. EIN Rückgängig-Schritt je Aufruf (ein ganzer Straßenstrich, ein Haus, eine Reihe).
func city_edit(label: String, change: Callable) -> void:
	if city_live == null:
		return
	_push_undo(label)
	_last_label = ""
	change.call(city_live.model)
	_commit_city()


## Griff ziehen (Kreuzung, Kurvenpunkt): erst der Schnappschuss, dann gedrosselte Zwischenstände (nur die 3D-Ansicht,
## das Layout wird erst beim Loslassen geschrieben), dann city_drag_end – zusammen EIN Rückgängig-Schritt
func city_drag_begin(label: String) -> void:
	if city_live == null:
		return
	_push_undo(label)
	_last_label = ""


func city_drag_step(change: Callable) -> void:
	if city_live == null:
		return
	change.call(city_live.model)
	city_live.sync()
	_follow_rebuilt_house()   # der weiße Rahmen zieht mit dem Haus mit, statt an der alten Stelle stehen zu bleiben
	dirty = true


## commit = false (ESC beim Ziehen): Schnappschuss verwerfen und das Modell aus der unveränderten Mission neu lesen
func city_drag_end(commit: bool) -> void:
	if city_live == null:
		return
	if commit:
		_commit_city()
		return
	if not _undo.is_empty():
		_undo.pop_back()
		if not _undo_labels.is_empty():
			_undo_labels.pop_back()
	var cm: Script = city_live.lib("city_model.gd")
	if cm != null:
		city_live.sync(cm.call("from_city", data["city"]))
	city_live.mark_synced(data["city"].get("layout"))
	_follow_rebuilt_house()
	ui.refresh_top()


func _commit_city() -> void:
	city_live.sync()
	var model = city_live.model
	if model.has_method("to_dict"):
		data["city"]["layout"] = model.to_dict()
	city_live.mark_synced(data["city"].get("layout"))
	_house_rects = []   # Gras/Wasser malt nie unter Häuser – die Grundflächen neu sammeln
	if float(city_live.last_commit_ms) > 50.0:
		print("Missionseditor: Stadt-Übernahme %.1f ms (Budget 50 ms)" % float(city_live.last_commit_ms))
	_after_change(true)


## Das aktive Werkzeug der freien Karte (CITY › ROADS bzw. HOUSES) – null sonst. Es bekommt Tasten, Klicks und
## Zeigerbewegungen ZUERST (siehe _key, _on_press …): Mitten im Straßenstrich darf „3“ nicht das Werkzeug wechseln.
## UNDERGROUND und BRIDGES gibt es auf BEIDEN Kartenarten (krit_darstellung 8: city_tool hing bisher an city_live) – auf der
## Rasterstadt arbeiten sie als Geister-Vorschau, gebaut wird mit F6 wie bei jeder Rasteränderung (city_changed).
func city_tool() -> Object:
	if tool != "city":
		return null
	var mode := String(brush.get("city_mode", ""))
	match mode:
		"underground":
			return _underground
		"bridges":
			return _bridges
	if city_live == null:
		return null
	match mode:
		"roads":
			return _roads
		"houses":
			return _houses
		"districts":
			return _districts
	return null


## Werkzeug UNDERGROUND/BRIDGES laden und anlegen (Schnittstelle wie editor_houses: new(editor, world, city_live) – auf
## der Rasterstadt ist city_live null). null, wenn die Datei fehlt oder nicht kompiliert (siehe Kopf).
func _new_city_tool(script_path: String) -> Object:
	var script: Variant = load(script_path) if ResourceLoader.exists(script_path) else null
	if not (script is GDScript) or not (script as GDScript).can_instantiate():
		push_warning("Missionseditor: Werkzeug %s nicht ladbar – CITY-Modus bleibt aus" % script_path)
		return null
	return (script as GDScript).new(self, world, city_live)


## Werkzeug CITY › UNDERGROUND bzw. BRIDGES (beide Kartenarten; null vor _create_tools) – für Tafel und Inspektor
func underground_tool() -> Object:
	return _underground


func bridges_tool() -> Object:
	return _bridges


## K / H / U / Y (und die Knöpfe der Tafel): ins CITY-Werkzeug, Modus ROADS, HOUSES, UNDERGROUND bzw. BRIDGES.
## ROADS/HOUSES nur auf freien Karten; UNDERGROUND/BRIDGES überall.
func open_city_mode(mode: String) -> void:
	if city_live == null and not (mode in UNDERGROUND_MODES):
		ui.toast("ROADS AND HOUSES NEED AN EMPTY-GROUND MAP – NEW (CTRL+N) → EMPTY GROUND", EditorTheme.COL_NEUTRAL)
		return
	if (mode == "underground" and _underground == null) or (mode == "bridges" and _bridges == null):
		ui.toast("CITY › %s IS NOT AVAILABLE (TOOL FAILED TO LOAD – SEE CONSOLE)" % mode.to_upper(), EditorTheme.COL_NEUTRAL)
		return
	brush["city_mode"] = mode
	if tool != "city":
		set_tool("city")
	else:
		city_mode_changed()
		ui.refresh_tool()
		_refresh_banner()
	ui.toast("CITY › " + mode.to_upper())


## Offene Striche, Geister und Vorschauen aller Stadtwerkzeuge abbrechen – auf der Rasterstadt nur UNDERGROUND/BRIDGES
## (die anderen sind dort null), die Live-Vorschau nur auf freien Karten.
func _cancel_city_tools() -> void:
	for t: Variant in [_roads, _houses, _districts, _underground, _bridges]:
		if t != null and is_instance_valid(t):
			(t as Object).call("cancel")
	if city_live != null:
		city_live.clear_preview()


## Umschalt/Strg/Alt gerade gedrückt – als KeyModifierMask für die Werkzeuge der freien Karte
static func _mods() -> int:
	var m := 0
	if Input.is_key_pressed(KEY_SHIFT):
		m |= KEY_MASK_SHIFT
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		m |= KEY_MASK_CTRL
	if Input.is_key_pressed(KEY_ALT):
		m |= KEY_MASK_ALT
	return m


## Neue Mission auf leerem Gelände (NEU → EMPTY GROUND)
static func _freeform_mission(style: String) -> Dictionary:
	return MissionData.new_mission(EditorCityLive.BASE_FREEFORM, style if style != "" else "concrete")


## Beim Öffnen ohne Datei den NEU-Dialog zeigen? Nicht mit Sicherungsdatei (die wird nach dem Aufbau angeboten),
## nicht nach einer unlesbaren Datei und nicht headless (Testläufe öffnen den Editor ohne Datei und warten nicht).
func _wants_map_dialog() -> bool:
	return path == "" and _unreadable == "" and not FileAccess.file_exists(_autosave_path("")) \
		and DisplayServer.get_name() != "headless"


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	var label := undo_label()
	_redo.append(data.duplicate(true))
	_redo_labels.append(label)
	data = _undo.pop_back()
	if not _undo_labels.is_empty():
		_undo_labels.pop_back()
	_last_label = ""
	_after_history("UNDONE: " + label if label != "" else "UNDONE")


func redo() -> void:
	if _redo.is_empty():
		return
	var label := redo_label()
	_undo.append(data.duplicate(true))
	_undo_labels.append(label)
	data = _redo.pop_back()
	if not _redo_labels.is_empty():
		_redo_labels.pop_back()
	_last_label = ""
	_after_history("REDONE: " + label if label != "" else "REDONE")


func _after_history(text: String) -> void:
	dirty = true
	_validate_selection()
	_sync_city()
	markers.sync()
	markers.set_highlight(selection, hover)
	terrain_edit.load_from(data)
	ui.refresh_all()
	_update_district_overlay()
	_update_street_overlay()
	_draw_access_boxes()
	_refresh_banner()
	refresh_underground_view()   # das Layout ist ein neues Wörterbuch – Durchgänge/Keller können neu gebaut sein
	ui.toast(text)


## Auswahl, die es nach einer Änderung nicht mehr gibt, fallen lassen
func _validate_selection() -> void:
	if selection.is_empty() or selection.get("type", "") == "building":
		return
	if selection.get("type", "") == "pose" and pose_action(selection).is_empty():
		_follow_pose()   # Aktionen umsortiert/gelöscht: der Bewegung desselben Objekts folgen
	if _sel_dict(selection).is_empty() and selection.get("type", "") != "block":
		selection = {}


# ==============================================================================
#  AUSWAHL
# ==============================================================================

func select(sel: Dictionary, focus := false, outline := true) -> void:
	sel = _stamp_pose(sel)
	selection = sel
	# Ein Ding in einer Etage auswählen öffnet sein Haus auf dieser Etage – so sieht man, wo es steht. Auch das
	# ERDGESCHOSS (level 0 innerhalb eines Grundrisses): sonst stünde die Person unsichtbar im geschlossenen Haus.
	var holder := _sel_dict(sel)
	# Spinne und ihre Wegpunkte stehen AUF einem Haus, nie in einer Etage: nichts aufschneiden
	if not holder.is_empty() and holder.has("level") and not _spider_sel(sel):
		var at := MissionData.v3(holder["pos"])
		var entry = world.building_for(at, int(holder["level"]))   # im Tunnel: das Haus, dem die Hälfte gehört
		if entry != null:
			if int(holder["level"]) > 0:
				show_level(entry, int(holder["level"]))
			elif at.y < world.base_y(entry) + Config.FLOOR_HEIGHT:
				show_level(entry, 0)
	markers.set_highlight(selection, hover)
	if access_pick != "" and (String(sel.get("type", "")) != "unit" or String(sel.get("id", "")) != access_pick):
		access_pick = ""
		_hover_building = null
		_draw_building_box(null)
	_draw_access_boxes()
	ui.refresh_selection()
	if outline:
		ui.refresh_outline()
	if focus:
		focus_selection()
	_refresh_banner()


## Gehört die Auswahl zu einer Spinne (sie selbst oder einer ihrer Wegpunkte)?
func _spider_sel(sel: Dictionary) -> bool:
	if not (String(sel.get("type", "")) in ["unit", "waypoint"]):
		return false
	return MissionData.is_spider(MissionData.find(data, "units", String(sel.get("id", ""))))


## Auswählen und das Formular zeigen – außer der SKRIPT-Reiter ist offen (dort baut man gerade eine Regel und
## will nach dem Klick auf eine Figur nicht herausgerissen werden)
func _select_and_inspect(sel: Dictionary) -> void:
	select(sel, false)
	if ui.current_tab() != 2:
		ui.show_inspector()


func select_building(entry, inspect := true) -> void:
	selected_building = entry
	selection = {"type": "building"}
	markers.set_highlight(selection, hover)
	ui.refresh_selection()
	if inspect and ui.current_tab() != 2:
		ui.show_inspector()
	_draw_selected_box()
	_refresh_banner()


## Das Dictionary, das zur Auswahl gehört (hat pos/level) – {} wenn keins
func _sel_dict(sel: Dictionary) -> Dictionary:
	match String(sel.get("type", "")):
		"agent":
			var i := int(sel["index"])
			return data["squad"][i] if i < (data["squad"] as Array).size() else {}
		"unit":
			return MissionData.find(data, "units", String(sel["id"]))
		"waypoint":
			var unit := MissionData.find(data, "units", String(sel["id"]))
			if unit.is_empty():
				return {}
			var points: Array = unit["patrol"]["points"]
			var i := int(sel["index"])
			return points[i] if i < points.size() else {}
		"item":
			return MissionData.find(data, "items", String(sel["id"]))
		"zone":
			return MissionData.find(data, "zones", String(sel["id"]))
		"shot":
			var scene := MissionData.find(data, "cutscenes", String(sel["id"]))
			if scene.is_empty():
				return {}
			var shots: Array = scene["shots"]
			var i := int(sel["index"])
			return shots[i] if i < shots.size() else {}
		"prop":
			return _city_find("props", String(sel["id"]))
		"object":
			return _city_find("objects", String(sel["id"]))
		"removed":
			var removed: Array = data["city"]["removed"]
			var i := int(sel["index"])
			return removed[i] if i < removed.size() else {}
		"block":
			return {}
		"road", "house", "face":
			return _freeform_holder(sel)
		"pose":
			# Ziel einer MOVE OBJECT-Aktion: die Aktion selbst (offset/turn), ohne pos – Ort über selection_position
			return pose_action(sel)
		"order_step":
			# Schritt eines Befehlssatzes: GO TO zu einem Punkt = sein Ziel {pos, level} (ziehbar), sonst der Schritt selbst
			return orders_tool.step_holder(sel) if orders_tool != null else {}
	return {}


## MOVE OBJECT-Aktion hinter einer Ziel-Auswahl {"type":"pose","id":Regel,"index":Aktion} – {} wenn es die Regel, die
## Aktion oder ihre Art nicht mehr gibt (dann fällt die Auswahl nach einer Änderung weg, _validate_selection)
func pose_action(sel: Dictionary) -> Dictionary:
	var rule := MissionData.find(data, "rules", String(sel.get("id", "")))
	var actions: Variant = rule.get("do", []) if not rule.is_empty() else []
	var i := int(sel.get("index", -1))
	if not (actions is Array) or i < 0 or i >= (actions as Array).size():
		return {}
	var action: Variant = (actions as Array)[i]
	if action is Dictionary and String((action as Dictionary).get("do", "")) == MissionData.ACT_MOVE_OBJECT:
		if sel.has("object") and String((action as Dictionary).get("object", "")) != String(sel["object"]):
			return {}   # an dieser Stelle steht jetzt die Bewegung eines ANDEREN Objekts (umsortiert/gelöscht)
		return action
	return {}


## Ziel-Auswahl merkt sich ihr Objekt (Kopie, nicht die Vorlage des Aufrufers ändern): Werden Aktionen umsortiert
## oder gelöscht, zeigte die Nummer allein still auf die Bewegung eines anderen Objekts – pose_action prüft es,
## _validate_selection folgt der Bewegung oder lässt die Auswahl fallen
func _stamp_pose(sel: Dictionary) -> Dictionary:
	if String(sel.get("type", "")) != "pose" or sel.has("object"):
		return sel
	var id := String(pose_action(sel).get("object", ""))
	if id == "":
		return sel
	var stamped := sel.duplicate()
	stamped["object"] = id
	return stamped


## Ziel-Auswahl, deren Nummer nach ▲▼/Löschen in der Regel auf etwas anderes zeigt: der Bewegung IHRES Objekts in
## derselben Regel folgen (der nächstgelegenen) – gibt es keine mehr, fällt die Auswahl danach weg
func _follow_pose() -> void:
	var id := String(selection.get("object", ""))
	var rule := MissionData.find(data, "rules", String(selection.get("id", "")))
	var actions: Variant = rule.get("do", []) if not rule.is_empty() else []
	if id == "" or not (actions is Array):
		return
	var old := int(selection.get("index", -1))
	var best := -1
	for i in (actions as Array).size():
		var action: Variant = (actions as Array)[i]
		if action is Dictionary and String((action as Dictionary).get("do", "")) == MissionData.ACT_MOVE_OBJECT \
				and String((action as Dictionary).get("object", "")) == id and (best < 0 or absi(i - old) < absi(best - old)):
			best = i
	if best >= 0:
		selection = selection.duplicate()
		selection["index"] = best


## Freie Karte: Straße, Haus oder Blockfläche als „Halter“ mit pos (Mitte) – für Fokus, Minikarte und die Prüfung,
## ob es die Auswahl noch gibt. Nur zum Lesen: Geändert wird über city_edit.
func _freeform_holder(sel: Dictionary) -> Dictionary:
	if city_live == null:
		return {}
	var at := Vector2.INF
	match String(sel.get("type", "")):
		"road":
			var line: PackedVector2Array = city_live.centerline(String(sel.get("id", "")))
			if line.size() >= 2:
				at = EditorCityLive.point_at(line, EditorCityLive.length_of(line) * 0.5)["point"]
		"house":
			var h: Variant = city_live.houses().get(String(sel.get("id", "")))
			if h is Dictionary:
				at = EditorCityLive._house_p(h)
		"face":
			var p: Variant = sel.get("at", [])
			if p is Array and (p as Array).size() >= 2:
				at = Vector2(float(p[0]), float(p[1]))
	if at == Vector2.INF:
		return {}
	return {"pos": [at.x, Terrain.ground_at(at.x, at.y), at.y]}


func _city_find(list_key: String, id: String) -> Dictionary:
	for entry: Dictionary in data["city"].get(list_key, []):
		if String(entry.get("id", "")) == id:
			return entry
	return {}


func selection_position(sel: Dictionary) -> Vector3:
	if sel.get("type", "") == "block":
		var cell := CityEdits.parse_key(String(sel["cell"]))
		var at := EditorWorld.cell_center(cell)
		at.y = Terrain.ground_at(at.x, at.z)
		return at
	if sel.get("type", "") == "building" and selected_building != null:
		return selected_building.body.global_position
	if sel.get("type", "") == "pose":
		var target := EditorMarkers.pose_target(data, pose_action(sel))
		if target.is_empty():
			return Vector3.INF
		var at: Vector3 = target["pos"]
		return at
	if sel.get("type", "") == "order_step" and orders_tool != null:
		return orders_tool.step_position(sel)   # Ort, an dem der Schritt geschieht (auch Bombe, Warten …)
	var holder := _sel_dict(sel)
	if holder.is_empty():
		return Vector3.INF
	return MissionData.v3(holder.get("pos"))


func focus_selection() -> void:
	var at := selection_position(selection)
	if at == Vector3.INF:
		_focus_mission()
		return
	if selection.get("type", "") == "shot":
		view_shot(_sel_dict(selection))
		return
	cam.focus(at, minf(cam.distance, 70.0))


## Nichts gewählt: die ganze Mission ins Bild (Trupp und alle Personen) – F findet so immer zurück
func _focus_mission() -> void:
	var box := AABB()
	var first := true
	var points: Array[Vector3] = []
	for slot: Dictionary in data["squad"]:
		points.append(MissionData.v3(slot["pos"]))
	for unit: Dictionary in data["units"]:
		points.append(MissionData.v3(unit["pos"]))
	for p: Vector3 in points:
		if first:
			box = AABB(p, Vector3.ZERO)
			first = false
		else:
			box = box.expand(p)
	if first:
		return
	var extent := maxf(box.size.x, box.size.z)
	cam.focus(box.get_center(), clampf(extent * 1.4, 40.0, 400.0))
	ui.toast("WHOLE MISSION")


## Gilt ein Marker an dieser Stelle in der Etagenansicht als sichtbar? (siehe editor_markers.apply_levels)
## KELLER (intern 28/29) nur, wenn genau diese Kellerebene seines Hauses offen ist – Grundriss oder Tunnelhälfte
## (editor_world.holds). Sonst stünde die Wache als Marker mitten auf der Straße über ihrem Keller.
func visible_at(pos: Vector3, level: int) -> bool:
	var entry = world.shown_entry
	if Levels.is_basement(level):
		return entry != null and world.shown_level == level and world.holds(entry, pos, level)
	if entry == null or not is_instance_valid(entry.body):
		return true
	var c: Vector3 = entry.body.global_position
	if absf(pos.x - c.x) >= entry.size.x / 2.0 or absf(pos.z - c.z) >= entry.size.z / 2.0:
		return true
	return level == world.shown_level or (level <= 0 and world.shown_level <= 0)


# ==============================================================================
#  ETAGEN
# ==============================================================================

## Ebene eines Hauses öffnen (intern: 0 = Erdgeschoss, floor_count = Dach, 28/29 = Keller) – EditorWorld.CLOSED schließt.
## Früher schloss „level < 0“; seit den Kellern ist -1/-2 deren öffentliche Nummer (Datei, Anzeige) – wer sie übergibt,
## bekommt den Keller (editor_world.clamp_level rechnet um), nicht ein geschlossenes Haus.
func show_level(entry, level: int) -> void:
	if entry == null or level == EditorWorld.CLOSED:
		world.close_level()
		cam.ground = Callable(Terrain, "ground_at")   # sonst klebte die Kamera auf Etagenhöhe (CLOSE VIEW)
	else:
		var changed: bool = world.shown_entry != entry
		world.show_level(entry, level)
		selected_building = entry
		cam.ground = Callable()   # die Etagenansicht hält die Pivothöhe selbst (im Keller unter der Straße)
		cam.pivot.y = world.level_y(entry, world.shown_level)
		if changed:
			_center_on_building(entry)
	markers.apply_levels()
	ui.refresh_selection()
	_draw_selected_box()


## Liegt das Haus am Rand oder außerhalb des freien 3D-Bereichs (zwischen den Tafeln)? Dann die Kamera darüber
## schieben – sonst öffnet ein Klick eine Etage, die man gar nicht sieht.
func _center_on_building(entry) -> void:
	if entry == null or not is_instance_valid(entry.body):
		return
	var c: Vector3 = entry.body.global_position
	var camera := cam.camera
	var inside := false
	if not camera.is_position_behind(c):
		var at := camera.unproject_position(c)
		var view := get_viewport().get_visible_rect().size
		var left := EditorUI.LEFT_W
		var right := view.x - EditorUI.RIGHT_W
		var top := EditorUI.TOP_H
		var bottom := view.y - EditorUI.STATUS_H
		var margin_x := (right - left) * 0.2
		var margin_y := (bottom - top) * 0.2
		inside = at.x > left + margin_x and at.x < right - margin_x and at.y > top + margin_y and at.y < bottom - margin_y
	if not inside:
		cam.pivot.x = c.x
		cam.pivot.z = c.z


func close_building() -> void:
	world.close_level()
	selected_building = null
	cam.ground = Callable(Terrain, "ground_at")
	if selection.get("type", "") == "building":
		selection = {}
	markers.apply_levels()
	ui.refresh_selection()
	_draw_selected_box()
	_refresh_banner()


## FREIE KARTE: Jeder Abgleich (Straße gezogen, Haus verschoben, Etagen geändert, Nachbar gesetzt, Gelände gemalt) baut
## die betroffenen Häuser NEU – neuer Körper, neuer Innenraum-Eintrag. Das gewählte Haus zeigte danach auf den alten,
## abgemeldeten Eintrag: Der weiße Rahmen (1-px-Linien ohne Tiefentest, also über allem) blieb an der alten Stelle und
## in der alten Höhe stehen – DÜNNE WEISSE SENKRECHTE LINIEN ohne Haus bzw. über dem neuen Dach –, Etagenleiste und
## Etagenansicht gehörten zu einem abgerissenen Haus. Die alte Prüfung (Körper ungültig) griff nie: HouseBuilder hängt
## den Körper aus und gibt ihn erst am Bildende frei, im selben Bild ist er noch gültig.
## Jetzt: Haus über seine Kennung auf den neuen Eintrag umhängen, dieselbe Etage wieder öffnen – oder schließen, wenn
## es das Haus nicht mehr gibt. Rasterhäuser (keine Kennung) werden nie neu gebaut und bleiben unberührt.
func _follow_rebuilt_house() -> void:
	var old = selected_building
	if old == null or city_live == null:
		return
	if is_instance_valid(old.body) and (old.body as Node).is_inside_tree():
		return   # steht noch
	var id := _selected_house_id
	var fresh = city_live.house_entry(id) if id != "" else null
	if fresh == null:
		close_building()
		return
	var level: int = world.shown_level if world.shown_entry == old else EditorWorld.CLOSED
	world.close_level()   # nur die Buchführung – das alte Haus klappt nicht mehr zu (editor_world.close_level)
	selected_building = fresh
	if level >= 0:
		world.show_level(fresh, level)
		cam.pivot.y = world.level_y(fresh, world.shown_level)
	markers.apply_levels()
	if String(selection.get("type", "")) == "building":
		ui.refresh_selection()   # das Gebäudeformular zeigt den Eintrag selbst
	else:
		ui._refresh_floor_bar()  # nur die Etagenleiste – ein offenes Hausformular behält seinen Fokus
	_draw_selected_box()


## Weißer Rahmen um das gewählte Haus: ganz, solange keine Etage offen ist – sonst nur der Grundriss auf Höhe der
## gezeigten Etage (die aufgeschnittenen Wände zeichnet building_interiors schon). Dazu die Ecke "BLDG · FLOOR".
func _draw_selected_box() -> void:
	if _selected_box == null:
		_selected_box = MeshInstance3D.new()
		_selected_box.name = "SelectedBuilding"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.disable_fog = true
		mat.no_depth_test = true
		mat.render_priority = 10
		_selected_box.material_override = mat
		_selected_box.mesh = ImmediateMesh.new()
		_selected_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_selected_box)
		_selected_label = Label3D.new()
		_selected_label.name = "SelectedBuildingLabel"
		_selected_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_selected_label.fixed_size = true
		_selected_label.pixel_size = 0.0005
		_selected_label.font_size = 22
		_selected_label.outline_size = 8
		_selected_label.no_depth_test = true
		_selected_label.render_priority = 10
		_selected_label.modulate = Color.WHITE
		_selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(_selected_label)
	var mesh := _selected_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var entry = selected_building
	if entry == null:
		_selected_house_id = ""
	# Ausgehängter Körper (freie Karte, Haus gerade neu gebaut): keinen Rahmen um ein Haus zeichnen, das es nicht mehr gibt
	if entry == null or not is_instance_valid(entry.body) or not (entry.body as Node).is_inside_tree():
		_selected_label.visible = false
		return
	_selected_house_id = EditorCityLive.house_id_of(entry) if city_live != null else ""
	var c: Vector3 = entry.body.global_position
	var h: Vector3 = entry.size / 2.0
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var corner := Vector3.ZERO
	var text := world.building_code(entry)
	if world.shown_entry == entry and world.shown_level >= 0:
		var y := world.level_y(entry, world.shown_level) + 0.08
		var rect: Array[Vector3] = [Vector3(c.x - h.x, y, c.z - h.z), Vector3(c.x + h.x, y, c.z - h.z),
			Vector3(c.x + h.x, y, c.z + h.z), Vector3(c.x - h.x, y, c.z + h.z)]
		for i in 4:
			mesh.surface_add_vertex(rect[i])
			mesh.surface_add_vertex(rect[(i + 1) % 4])
		corner = rect[0] + Vector3(0.0, 2.6, 0.0)
		text += " · " + EditorWorld.level_name(entry, world.shown_level)
	else:
		var corners: Array[Vector3] = []
		for y: float in [-h.y, h.y]:
			for x: float in [-h.x, h.x]:
				for z: float in [-h.z, h.z]:
					corners.append(c + Vector3(x, y, z))
		for pair: Array in [[0, 1], [1, 3], [3, 2], [2, 0], [4, 5], [5, 7], [7, 6], [6, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
			mesh.surface_add_vertex(corners[pair[0]])
			mesh.surface_add_vertex(corners[pair[1]])
		corner = corners[4] + Vector3(0.0, 1.5, 0.0)
	mesh.surface_end()
	_selected_label.text = text
	_selected_label.position = corner
	_selected_label.visible = true


func _step_level(delta: int) -> void:
	var entry = selected_building
	if entry == null:
		entry = world.pick_building(cam.camera, _mouse)
	if entry == null:
		ui.toast("CLICK A BUILDING FIRST", EditorTheme.COL_NEUTRAL)
		return
	# Schritte über die Ebenenliste (editor_world.levels, unten -> oben: B2, B1, Erdgeschoss .. Dach) statt über Zahlen –
	# die Keller sind intern 28/29 und liegen nicht unter der 0. Geschlossen: BILD AUF öffnet die 1. Etage über dem
	# Erdgeschoss, BILD AB das Dach (wie bisher).
	var list: Array[int] = world.levels(entry)
	if list.is_empty():
		return
	var at := list.find(world.shown_level) if world.shown_entry == entry else -1
	if at < 0:
		at = list.find(0) if delta > 0 else list.size()
	var next: int = list[clampi(at + delta, 0, list.size() - 1)]
	if selection.get("type", "") != "building" and selected_building != entry:
		selected_building = entry
		selection = {"type": "building"}
	show_level(entry, next)
	ui.toast(EditorWorld.level_name(entry, next))


# ==============================================================================
#  WERKZEUGE
# ==============================================================================

func set_tool(id: String) -> void:
	_cancel_city_tools()   # offener Straßenstrich, Hausgeist und Vorschau gehören zum alten Werkzeug
	if id == "patrol" and patrol_unit().is_empty():
		ui.toast("SELECT A PERSON FIRST – THEN CLICK WAYPOINTS", EditorTheme.COL_NEUTRAL)
	if id == "patrol":
		if tool != "patrol" and _return_tool == "":
			_return_tool = tool   # auch über Taste 6: DONE kehrt ins vorige Werkzeug zurück
	else:
		brush["patrol_insert"] = -1   # Einfügen gilt nur für die eine Wegpunkt-Runde
		_return_tool = ""
	if id == "spider" and tool != "spider" and tool != "patrol":
		ui.toast("SPIDER: CLICK A ROOF OR A STREET TO PLACE IT – THEN CLICK ROOFS FOR ITS ROUTE")
	tool = id
	ui.refresh_tool()
	_update_district_overlay()
	_update_street_overlay()
	_show_terrain_preview()
	_draw_lot(Vector2i.ZERO, false)
	if _hover_building != null:
		_hover_building = null   # Umriss des vorigen Werkzeugs weg; der nächste Zeigerschritt setzt ihn neu
		_draw_building_box(null)
	_refresh_banner()


## PATROL starten und merken, woher man kam – DONE kehrt dorthin zurück (z. B. zum ENEMY-Pinsel)
func start_patrol_tool() -> void:
	if tool != "patrol":
		_return_tool = tool
	set_tool("patrol")


## Wegpunkte fertig (DONE, ENTER, Rechtsklick): zurück ins vorige Werkzeug
func finish_patrol() -> void:
	var back := _return_tool if _return_tool != "" and _return_tool != "patrol" else "select"
	_return_tool = ""
	set_tool(back)
	var unit := patrol_unit()
	if not unit.is_empty():
		var n := (unit["patrol"]["points"] as Array).size()
		if n == 0 and MissionData.is_spider(unit) and String(unit.get("behavior", "")) == MissionData.BEHAVIOR_PATROL:
			# Spinne ohne Route: still als Wache stehen lassen statt eines Prüffehlers („patrols but has no waypoints“)
			edit("Behavior", func() -> void: unit["behavior"] = MissionData.BEHAVIOR_GUARD)
			ui.toast("NO ROUTE – SPIDER %s GUARDS ITS SPOT · + PATROL ROUTE (6) GIVES IT ONE" % unit["id"],
				EditorTheme.COL_NEUTRAL)
			return
		ui.toast("ROUTE OF %s: %d WAYPOINT%s" % [unit["id"], n, "" if n == 1 else "S"])


func city_mode_changed() -> void:
	_cancel_city_tools()
	_update_district_overlay()
	_update_street_overlay()
	_show_terrain_preview()
	_draw_lot(Vector2i.ZERO, false)


## Geländevorschau: im TERRAIN-Pinsel immer, im übrigen CITY-Werkzeug solange Hügel auf REBUILD warten – sonst
## wären gemalte Hügel nach dem Moduswechsel unsichtbar, bis man neu baut
func _show_terrain_preview() -> void:
	terrain_edit.show_preview(terrain_mode() or (tool == "city" and terrain_pending()))


## Wartet ein geändertes Gelände auf REBUILD CITY? (Auf freien Karten nie: dort folgt die Stadt dem Pinsel live.)
func terrain_pending() -> bool:
	if city_live != null:
		return false
	return String(_block_snapshot().get("__terrain", "")) != String(_built_blocks.get("__terrain", ""))


# ------------------------------------------------------------------------------
#  SKRIPT-AUSWAHL: ein Ding in der Stadt anklicken (für SKRIPT-Reiter und Formulare)
# ------------------------------------------------------------------------------

## kinds: Marker-Arten ("unit", "zone", "item", "agent" …). on_pick bekommt die Auswahl ({"type", "id"} bzw.
## {"type", "index"}). multi: mehrere nacheinander, ENTER/DONE beendet und ruft on_done.
func start_script_pick(kinds: Array, prompt: String, on_pick: Callable, multi := false, on_done := Callable()) -> void:
	_script_pick = {"kinds": kinds.duplicate(), "prompt": prompt, "on_pick": on_pick, "multi": multi, "on_done": on_done}
	_press = {}
	_banner_key = ""
	_refresh_banner()
	ui.toast(prompt, EditorTheme.COL_CYAN)


## Auswahl beenden. commit: on_done rufen (DONE/ENTER bei multi), sonst still abbrechen.
func stop_script_pick(commit := false) -> void:
	if _script_pick.is_empty():
		return
	var done: Callable = _script_pick.get("on_done", Callable())
	_script_pick = {}
	_refresh_banner()
	if commit and done.is_valid():
		done.call()


func script_pick_active() -> bool:
	return not _script_pick.is_empty()


func _pick_words(kinds: Array) -> String:
	var words := PackedStringArray()
	for kind: Variant in kinds:
		words.append(String(PICK_WORDS.get(String(kind), String(kind).to_upper())))
	return " OR ".join(words) if not words.is_empty() else "MARKER"


## Klick während der Skript-Auswahl (hat Vorrang vor jedem Werkzeug)
func _script_pick_click(screen: Vector2) -> void:
	var kinds: Array = _script_pick.get("kinds", [])
	var hit := markers.pick(cam.camera, screen, kinds)
	if hit.is_empty():
		ui.toast("CLICK A %s – ESC CANCELS" % _pick_words(kinds), EditorTheme.COL_NEUTRAL)
		return
	var on_pick: Callable = _script_pick.get("on_pick", Callable())
	var multi := bool(_script_pick.get("multi", false))
	if on_pick.is_valid():
		on_pick.call(hit)
	if not multi:
		stop_script_pick(false)
		return
	var picked := String(hit.get("id", "")) if hit.has("id") else "AGENT %d" % (int(hit.get("index", 0)) + 1)
	ui.toast("+ %s – ENTER WHEN DONE" % picked)


## Hinweisband oben: Es gibt nur eins – Skript-Auswahl vor Zutritt vor Wegpunkten. Nur bei Änderung neu bauen.
func _refresh_banner() -> void:
	if ui == null:
		return
	var key := ""
	var text := ""
	var button := ""
	var action := Callable()
	var color := EditorTheme.COL_NEUTRAL
	if not _script_pick.is_empty():
		var multi := bool(_script_pick.get("multi", false))
		text = String(_script_pick.get("prompt", ""))
		button = "DONE (ENTER)" if multi else "CANCEL (ESC)"
		action = func() -> void: stop_script_pick(multi)
		color = EditorTheme.COL_CYAN
		key = "pick|" + text + "|" + button
	elif access_pick != "":
		text = "PICK THE BUILDINGS %s MAY ENTER" % access_pick
		button = "DONE (ESC)"
		action = stop_access_pick
		color = COL_ACCESS
		key = "access|" + access_pick
	elif orders_tool != null and orders_tool.picking():
		# BEFEHLE: Punkte auf der Karte klicken (GO TO) – editor_orders.gd
		var info: Dictionary = orders_tool.banner()
		text = String(info.get("text", ""))
		button = String(info.get("button", "DONE (ENTER)"))
		action = orders_tool.stop_pick
		color = EditorOrders.COL_ORDERS
		key = String(info.get("key", "orders"))
	elif tool == "patrol" and not patrol_unit().is_empty():
		var unit_id := String(patrol_unit()["id"])
		text = "ADDING WAYPOINTS FOR %s" % unit_id
		if MissionData.is_spider(patrol_unit()):
			text = "ROUTE OF SPIDER %s – CLICK ROOFS (A STREET POINT = DOWN INTO THE CANYON)" % unit_id
		button = "DONE (ENTER)"
		action = finish_patrol
		key = "patrol|" + unit_id
	if key == _banner_key:
		return
	_banner_key = key
	if key == "":
		ui.clear_mode_banner()
	else:
		ui.mode_banner(text, button, action, color)


## Gelände-Pinsel aktiv? (Werkzeug CITY, Modus TERRAIN)
func terrain_mode() -> bool:
	return tool == "city" and String(brush.get("city_mode", "")) == "terrain"


## Gras-/Wasser-Pinsel aktiv? (Werkzeug CITY, Modus GRASS & WATER)
func paint_mode() -> bool:
	return tool == "city" and String(brush.get("city_mode", "")) == "paint"


## Person, der das Wegpunkt-Werkzeug gerade Punkte anhängt ({} = keine)
func patrol_unit() -> Dictionary:
	match String(selection.get("type", "")):
		"unit", "waypoint":
			return MissionData.find(data, "units", String(selection["id"]))
	return {}


static func default_weapon(role: String, hostile: bool) -> String:
	match role:
		"soldier":
			return "minigun"
		"police", "punk":
			return "uzi"
		"zealot":
			return "flamer"
		"rival_agent":
			return "pulse_laser"
		"priest", "civilian", "doctor", "hostess":
			return "uzi" if hostile else ""
	return "uzi"


## Drehung des nächsten Stücks im aktuellen Werkzeug (jedes Werkzeug merkt sich seine eigene)
func _brush_rot() -> float:
	return float(brush.get("rot_" + tool, brush.get("rot", 0.0)))


## "90° · WEST" – yaw 0 schaut nach Norden (-Z), 90 nach Westen (-X), wie im Spiel
static func _facing_text(yaw: float) -> String:
	return "%d° · %s" % [posmod(roundi(yaw), 360), COMPASS[posmod(roundi(yaw / 45.0), 8)]]


## Waffe, die der ENEMY-/PERSON-Pinsel der nächsten Figur gibt
func _brush_weapon(hostile: bool) -> String:
	var role := String(brush.get("enemy_role" if hostile else "person_role", "soldier"))
	return String(brush.get("enemy_weapon" if hostile else "person_weapon", default_weapon(role, hostile)))


## Ein Klick (ohne Ziehen) in die Welt
func _click(screen: Vector2, shift: bool) -> void:
	if not _script_pick.is_empty():
		_script_pick_click(screen)
		return
	if access_pick != "":
		var house = world.pick_building(cam.camera, screen)
		if house == null:
			# Daneben geklickt: Der Modus bleibt (früher endete er stumm, der nächste Klick wählte dann ein Haus aus)
			ui.toast("NOT A BUILDING – CLICK A BUILDING OR PRESS DONE (ESC)", EditorTheme.COL_NEUTRAL)
		else:
			toggle_access(access_pick, house)
		return
	if orders_tool != null and orders_tool.picking():
		orders_tool.pick_click(screen)   # BEFEHLE: jeder Klick ein GO TO-Punkt (bzw. das neue Ziel eines Schritts)
		return
	var hit := world.pick(cam.camera, screen)
	match tool:
		"select":
			var marker := markers.pick(cam.camera, screen)
			if not marker.is_empty():
				_select_and_inspect(marker)
				return
			var building := world.pick_building_hit(cam.camera, screen)
			if not building.is_empty():
				var entry = building["entry"]
				if entry == selected_building and world.shown_entry == entry:
					return   # Klick auf das offene Haus: Ansicht bleibt
				# Sofort aufschneiden: Dach, getroffene Etage oder Erdgeschoss – sonst sah man nach dem Klick nichts
				select_building(entry)
				show_level(entry, _open_level(entry, int(building.get("level", 0))))
				return
			if world.shown_entry != null:
				close_building()
			select({})
		"agent":
			# Klick auf einen Agenten wählt IHN (statt den gerade dran befindlichen auf ihn zu stellen)
			var agent_hit := markers.pick(cam.camera, screen, ["agent"], false)
			if not agent_hit.is_empty():
				brush["agent"] = int(agent_hit.get("index", 0))
				_select_and_inspect(agent_hit)
				ui.refresh_tool()
				return
			if _open_facade(hit) or hit.is_empty():
				return
			var i := clampi(int(brush.get("agent", 0)), 0, (data["squad"] as Array).size() - 1)
			var yaw := _brush_rot()
			edit("Place agent", func() -> void:
				var slot: Dictionary = data["squad"][i]
				slot["pos"] = MissionData.arr3(hit["pos"])
				slot["level"] = int(hit["level"])
				slot["yaw"] = yaw)
			_select_and_inspect({"type": "agent", "index": i})
			# Weiter zum nächsten – nach dem vierten NICHT wieder von vorn (ein fünfter Klick versetzte sonst Agent 1)
			if i < 3:
				brush["agent"] = i + 1
			else:
				brush["agent"] = 3
				ui.toast("ALL 4 AGENTS PLACED – CLICK AN AGENT TO MOVE HIM AGAIN · ESC = DONE")
			ui.refresh_tool()
		"enemy", "person":
			var existing := markers.pick(cam.camera, screen, ["unit"], false)
			if not existing.is_empty():
				_select_and_inspect(existing)
				return
			if _open_facade(hit) or hit.is_empty():
				return
			var hostile := tool == "enemy"
			var id := MissionData.new_id(data)
			var role := String(brush.get("enemy_role" if hostile else "person_role", "soldier"))
			var unit := MissionData.new_unit(id, hit["pos"], int(hit["level"]))
			unit["role"] = role
			unit["weapon"] = _brush_weapon(hostile)
			unit["team"] = MissionData.TEAM_HOSTILE if hostile else String(brush.get("person_team", "civilian"))
			unit["behavior"] = String(brush.get("enemy_behavior" if hostile else "person_behavior", "guard" if hostile else "wander"))
			unit["spawn"] = String(brush.get("enemy_spawn" if hostile else "person_spawn", MissionData.SPAWN_START))
			unit["yaw"] = _brush_rot()
			if unit["team"] == MissionData.TEAM_CIVILIAN:
				unit["weapon"] = ""
			edit("Place person", func() -> void: data["units"].append(unit))
			_select_and_inspect({"type": "unit", "id": id})
			# Streife ohne Wegpunkte liefe nirgendwohin: gleich ins Wegpunkt-Werkzeug, DONE kehrt hierher zurück
			if String(unit["behavior"]) == MissionData.BEHAVIOR_PATROL:
				start_patrol_tool()
				ui.toast("NOW CLICK WAYPOINTS FOR %s – ENTER WHEN DONE" % id)
		"spider":
			# Klick auf eine vorhandene Einheit (auch auf den KÖRPER einer Spinne, areas) wählt sie, statt eine zweite zu setzen
			var existing := markers.pick(cam.camera, screen, ["unit"], true)
			if not existing.is_empty():
				_select_and_inspect(existing)
				return
			var spot := _spider_hit(hit)
			if spot.is_empty():
				return
			var id := MissionData.new_id(data)
			var unit := MissionData.new_spider(id, spot["pos"], int(spot["level"]))
			var neutral := String(brush.get("spider_team", MissionData.TEAM_HOSTILE)) == MissionData.TEAM_NEUTRAL
			unit["team"] = MissionData.TEAM_NEUTRAL if neutral else MissionData.TEAM_HOSTILE
			unit["behavior"] = String(brush.get("spider_behavior", MissionData.BEHAVIOR_PATROL))
			unit["alert"] = float(brush.get("spider_alert", MissionData.SPIDER_ALERT))
			unit["health"] = float(brush.get("spider_health", 1.0))
			unit["spawn"] = String(brush.get("spider_spawn", MissionData.SPAWN_START))
			unit["yaw"] = _brush_rot()
			edit("Place spider", func() -> void: data["units"].append(unit))
			_select_and_inspect({"type": "unit", "id": id})
			var where := "ON THE ROOF" if String(spot.get("kind", "")) == EditorWorld.HIT_ROOF else "ON THE STREET"
			# Wie die Streife beim ENEMY-Werkzeug: gleich ins Routenklicken, DONE (ENTER) kehrt zu SPIDER zurück
			if String(unit["behavior"]) == MissionData.BEHAVIOR_PATROL:
				start_patrol_tool()
				ui.toast("SPIDER %s PLACED %s – NOW CLICK ROOFS FOR ITS ROUTE · ENTER WHEN DONE" % [id, where])
			else:
				ui.toast("SPIDER %s PLACED %s – + PATROL ROUTE (6) GIVES IT A ROUTE OVER THE ROOFS" % [id, where])
		"weapon":
			var existing := markers.pick(cam.camera, screen, ["item"], false)
			if not existing.is_empty():
				_select_and_inspect(existing)
				return
			if _open_facade(hit) or hit.is_empty():
				return
			var id := MissionData.new_id(data)
			var chosen := String(brush.get("weapon_item", "minigun"))
			var item := MissionData.new_item(id, chosen, hit["pos"], int(hit["level"]))
			var cargo := Cargo.has(chosen)
			edit("Place item" if cargo else "Place weapon", func() -> void: data["items"].append(item))
			_select_and_inspect({"type": "item", "id": id})
			if cargo:
				# Der nächste Schritt steht im Formular rechts – einmal sagen, wo (Nutzer: „super intuitiv“). Ohne Zone
				# zeigt das Formular statt des Menüs „PLACE A ZONE (7)“ – dann diesen Schritt nennen, nicht ein fehlendes Menü
				var what := "%s %s PLACED" % [Cargo.display_name(chosen).to_upper(), id]
				if (data["zones"] as Array).is_empty():
					ui.toast(what + " – NOW PLACE THE DROP-OFF ZONE (7), THEN + ITEM DELIVERED HERE ▾ IN ITS FORM")
				else:
					ui.toast(what + " – + BRING TO ZONE ▾ ON THE RIGHT MAKES THE DELIVERY OBJECTIVE")
		"patrol":
			# Wegpunkte UND Personen zugleich suchen (der nächste gewinnt): Wegpunkt 1 liegt oft auf der Person
			var route_hit := markers.pick(cam.camera, screen, ["waypoint", "unit"], false)
			if not route_hit.is_empty():
				if String(route_hit.get("id", "")) != String(patrol_unit().get("id", "")):
					# Einfügen galt der Runde der vorigen Person – auch der Wegpunkt einer ANDEREN Person wechselt die Person
					brush["patrol_insert"] = -1
				if String(route_hit.get("type", "")) == "waypoint":
					_select_and_inspect(route_hit)   # wählen statt einen zweiten Punkt darauf zu setzen
					return
				_select_and_inspect(route_hit)
				ui.refresh_tool()
				return
			if MissionData.is_spider(patrol_unit()):
				hit = _spider_hit(hit)   # Spinne: Dach bleibt Dach, ein Wandklick meint die Straße davor – keine Etage
			elif _open_facade(hit):
				return
			var unit := patrol_unit()
			if unit.is_empty() or hit.is_empty():
				ui.toast("CLICK A PERSON FIRST", EditorTheme.COL_NEUTRAL)
				return
			var points: Array = unit["patrol"]["points"]
			var insert := int(brush.get("patrol_insert", -1))
			var waypoint := MissionData.new_waypoint(hit["pos"], int(hit["level"]))
			edit("Add waypoint", func() -> void:
				if insert >= 0:
					points.insert(mini(insert, points.size()), waypoint)
				else:
					points.append(waypoint)
				if String(unit.get("behavior", "")) == MissionData.BEHAVIOR_GUARD:
					unit["behavior"] = MissionData.BEHAVIOR_PATROL)
			if insert >= 0:
				brush["patrol_insert"] = mini(insert, points.size() - 1) + 1
			selection = {"type": "unit", "id": unit["id"]}
			markers.set_highlight(selection, hover)
			ui.refresh_tool()
		"zone":
			var existing := markers.pick(cam.camera, screen, ["zone"], false)
			if not existing.is_empty():
				_select_and_inspect(existing)
				return
			if _open_facade(hit) or hit.is_empty():
				return
			var id := MissionData.new_id(data)
			var zone := MissionData.new_zone(id, hit["pos"], int(hit["level"]))
			zone["radius"] = float(brush.get("zone_radius", 6.0))
			var base := String(brush.get("zone_name", "ZONE")).strip_edges()
			zone["name"] = _unique_zone_name(base if base != "" else "ZONE")
			edit("Place zone", func() -> void: data["zones"].append(zone))
			_select_and_inspect({"type": "zone", "id": id})
		"camera":
			var shot := markers.pick(cam.camera, screen, ["shot"])
			if not shot.is_empty():
				_select_and_inspect(shot)   # sonst blieben Text und Zeiten der Einstellung hinter dem MISSION-Reiter
		"city":
			_city_click(hit, false)
		"props":
			_props_click(screen, hit)
		"assets":
			_asset_click(screen, hit)


## Klick auf eine Hauswand ab dem 1. Stock (Platzierungswerkzeuge): erst die Etage öffnen, statt vor der Wand auf dem
## Gehweg zu platzieren. true = erledigt (nichts platzieren).
func _open_facade(hit: Dictionary) -> bool:
	if not hit.has("facade") or hit["facade"] == null:
		return false
	var entry = hit["facade"]
	var level := int(hit.get("facade_level", 0))
	if tool != "patrol":
		select_building(entry)   # PATROL behält die Person gewählt – ihr gehören die Wegpunkte
	show_level(entry, level)
	ui.toast("%s OPEN – CLICK INSIDE THE OUTLINE TO PLACE" % EditorWorld.level_name(entry, level))
	return true


## Gehört ein Klick auf eine Hauswand gerade der Etage dahinter (FACADE_TOOLS)? Nicht beim Routenklicken einer Spinne:
## Sie geht in kein Haus – ein Wandklick meint dort die Straße davor (sie steigt in die Häuserschlucht hinab).
func _facade_tool() -> bool:
	if not (tool in FACADE_TOOLS):
		return false
	return not (tool == "patrol" and MissionData.is_spider(patrol_unit()))


## Platzierungspunkt einer Spinne (Setzen, Route, Ziehen): Liegt der Klick IN einem aufgeschnittenen Haus (auf einer
## Etage), gilt dessen Dach – eine Spinne steht auf Häusern, nie darin. Dach, Straße und der Boden vor einer getroffenen
## Wand bleiben, wie sie sind.
func _spider_hit(hit: Dictionary) -> Dictionary:
	if hit.is_empty() or String(hit.get("kind", "")) != EditorWorld.HIT_FLOOR or hit.get("entry") == null:
		return hit
	var entry = hit["entry"]
	var top := int(entry.floor_count)
	var p: Vector3 = hit["pos"]
	var out := hit.duplicate()
	out["pos"] = Vector3(p.x, float(world.level_y(entry, top)), p.z)
	out["level"] = top
	out["kind"] = EditorWorld.HIT_ROOF
	out["reachable"] = world.roof_reachable(entry)
	return out


## Oberfläche senkrecht unter p (Dach oder Boden) als Platz für eine Spinne: {"pos", "level"} – {} ohne Treffer.
## Für die Kopie (STRG+D): eine Beinspanne daneben liegt oft ein anderes Dach oder die Straße.
func _spider_surface(p: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 120.0, p.z), Vector3(p.x, p.y - 200.0, p.z),
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return {}
	var at: Vector3 = hit["position"]
	var entry = world.building_at(at)
	if entry != null and at.y > world.base_y(entry) + 2.0:
		return {"pos": at, "level": int(entry.floor_count)}
	return {"pos": at, "level": 0}


## SPIDER: Vorschau unter dem Zeiger – die Spinne selbst (durchscheinend, Beine in Ruhehaltung), ihr Fußkreis in echter
## Größe (dort stehen die Füße in Ruhe) und ein Schild darüber: was gesetzt wird, wohin sie schaut, Dach oder Straße und
## was nach dem Klick kommt. So sieht man vor dem Klick, welche Dächer sie überspannt.
func _spider_cursor(hit: Dictionary) -> String:
	if hit.is_empty():
		return ""
	var hostile := String(brush.get("spider_team", MissionData.TEAM_HOSTILE)) != MissionData.TEAM_NEUTRAL
	var color := EditorTheme.COL_HOSTILE if hostile else EditorTheme.team_color(MissionData.TEAM_NEUTRAL)
	var p: Vector3 = hit["pos"]
	_show_brush(p + Vector3(0.0, 0.2, 0.0), EditorMarkers.SPIDER_FOOT_RING, color)
	_show_spider_ghost(p, _brush_rot())
	var lines := PackedStringArray()
	lines.append("%s · %s" % [Inspector.SPIDER_NAME, Inspector.SPIDER_WEAPON_TEXT])
	lines.append("FACING %s  (R)" % _facing_text(_brush_rot()))
	if String(hit.get("kind", "")) == EditorWorld.HIT_ROOF:
		lines.append("ON THE ROOF · " + world.place_text(p, int(hit["level"])))
	else:
		lines.append("ON THE STREET")
	if String(brush.get("spider_spawn", MissionData.SPAWN_START)) == MissionData.SPAWN_SCRIPT:
		lines.append("APPEARS BY SCRIPT")
	if String(brush.get("spider_behavior", MissionData.BEHAVIOR_PATROL)) == MissionData.BEHAVIOR_PATROL:
		lines.append("CLICK – THEN CLICK ROOFS FOR ITS ROUTE")
	else:
		lines.append("CLICK TO PLACE")
	_show_label(p, "\n".join(lines), color, EditorMarkers.SPIDER_LABEL_Y + 1.0)
	return "CLICK: place a MILITIA SPIDER here · R turns it · it walks over roofs and up walls · ESC = done"


## Durchscheinende Spinne am Zeiger: einmal gebaut, die Beine einmal in Ruhehaltung gelegt – danach nur verschoben und
## gedreht (die Glieder hängen an der Wurzel). GeometryInstance3D.transparency statt eigener Materialien: Die Materialien
## des Baukastens sind geteilt und dürfen nicht verändert werden. Ohne Modell (Baukasten liefert nichts) bleibt es beim
## Fußkreis und dem Schild.
func _show_spider_ghost(pos: Vector3, yaw_deg: float) -> void:
	if _spider_ghost == null:
		_spider_ghost = Node3D.new()
		_spider_ghost.name = "SpiderGhost"
		add_child(_spider_ghost)
		var model: Dictionary = SpiderModel.build(materials)
		var root: Variant = model.get("root")
		if root is Node3D:
			(root as Node3D).position = Vector3(0.0, EditorMarkers.SPIDER_DROP, 0.0)
			_spider_ghost.add_child(root as Node3D)
			for mesh: Variant in model.get("meshes", []):
				if mesh is GeometryInstance3D:
					var geo := mesh as GeometryInstance3D
					geo.transparency = 0.55
					geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					geo.visibility_range_end = 0.0
			var light: Variant = model.get("belly_light")
			if light is Light3D:
				(light as Light3D).visible = false   # ein wandernder roter Lichtfleck am Zeiger wäre nur störend
			SpiderModel.rest_pose(model, EditorMarkers.SPIDER_DROP)
	_spider_ghost.visible = true
	_spider_ghost.global_position = pos
	_spider_ghost.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)


## Welche Ebene ein Klick aufs Haus öffnet: das Dach nur, wenn Agenten hinaufkommen – sonst die oberste Etage
func _open_level(entry, level: int) -> int:
	if Levels.is_basement(level) or level < 0:
		return world.clamp_level(entry, level)   # ein Keller ist kein Dach (intern 28/29 > floor_count)
	if level >= int(entry.floor_count) and not world.roof_reachable(entry):
		return maxi(int(entry.floor_count) - 1, 0)
	return clampi(level, 0, int(entry.floor_count))


func _unique_zone_name(base: String) -> String:
	var used := {}
	for zone: Dictionary in data["zones"]:
		used[String(zone.get("name", ""))] = true
	if not used.has(base):
		return base
	for n in range(2, 200):
		var candidate := "%s %d" % [base, n]
		if not used.has(candidate):
			return candidate
	return base


func _cancel() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_end_object_preview()   # ESC hält die Bewegungs-Vorschau an – das Objekt steht wieder auf seinem Platz
		ui.toast("PREVIEW STOPPED", EditorTheme.COL_NEUTRAL)
		return
	if not _script_pick.is_empty():
		stop_script_pick(false)   # nur die Auswahl endet – das Werkzeug bleibt
		return
	if access_pick != "":
		stop_access_pick()
		return
	if orders_tool != null and orders_tool.picking():
		orders_tool.stop_pick()   # Punkteklicken der Befehle endet – die Person bleibt gewählt
		return
	if not _preview.is_empty():
		_stop_preview()
		return
	if ui.dialog_open():
		ui.close_dialog()
		return
	if tool == "patrol":
		finish_patrol()
		return
	if tool != "select":
		var placing: bool = tool in PLACING_TOOLS
		set_tool("select")
		if placing:
			ui.toast("PLACING STOPPED – SELECT TOOL")
		return
	if not selection.is_empty():
		select({})
		return
	if world.shown_entry != null or selected_building != null:
		close_building()


# ==============================================================================
#  STADT: Blöcke, Viertel, Straßenmöbel, Original-Objekte
# ==============================================================================

## from_drag: Aufruf aus dem Malen über mehrere Blöcke – dann keine Wahrzeichen-Meldung bei jedem Block
func _city_click(hit: Dictionary, erase: bool, from_drag := false) -> void:
	if hit.is_empty() or city_live != null:
		return   # freie Karte: Blöcke, Viertel und Rasterstraßen gibt es nicht – ROADS/HOUSES klicken selbst
	if String(brush.get("city_mode", "")) in UNDERGROUND_MODES:
		return   # UNDERGROUND/BRIDGES klicken selbst (city_tool) – kein Blockklick, keine Wahrzeichen-Meldung
	var cell := EditorWorld.cell_at(hit["pos"])
	var key := CityEdits.block_key(cell)
	if not EditorWorld.cell_editable(cell):
		if not from_drag:
			ui.toast("LANDMARK OR OUTSIDE THE CITY – CANNOT BE CHANGED", EditorTheme.COL_NEUTRAL)
		return
	var blocks: Dictionary = data["city"]["blocks"]
	var mode := String(brush.get("city_mode", "building"))
	if mode == "district":
		var current := String((blocks.get(key, {}) as Dictionary).get("district", ""))
		var wanted := "" if erase else String(brush.get("district", "zentrum"))
		if current == wanted:
			return
		edit("Paint district", func() -> void:
			var b: Dictionary = blocks.get(key, {})
			if wanted == "":
				b.erase("district")
			else:
				b["district"] = wanted
			if b.is_empty():
				blocks.erase(key)
			else:
				blocks[key] = b, false)
		return
	if mode == "streets":
		_street_click(hit, erase)
		return
	if mode == "terrain":
		return   # gemalt wird über _stroke (gedrückt halten), nicht per Klick
	if mode != "building":
		return
	if erase:
		edit("Reset block", func() -> void:
			var b: Dictionary = blocks.get(key, {})
			for field: String in ["archetype", "type", "height"]:
				b.erase(field)
			if b.is_empty():
				blocks.erase(key)
			else:
				blocks[key] = b)
		select({"type": "block", "cell": key})
		return
	if String(brush.get("arche", "")) == "__pick":
		# "— JUST SELECT A BLOCK —": nur wählen und das Formular zeigen, nichts überschreiben
		_select_and_inspect({"type": "block", "cell": key})
		return
	var wanted := _brush_block()
	edit("Set block", func() -> void:
		var b: Dictionary = blocks.get(key, {})
		for field: String in ["archetype", "type", "height"]:
			b.erase(field)
		b.merge(wanted, true)
		if b.is_empty():
			blocks.erase(key)
		else:
			blocks[key] = b)
	_select_and_inspect({"type": "block", "cell": key})


## Blockvorgabe, die der BUILDINGS-Pinsel gerade setzen würde (Bauart, Typ, Höhe – ohne Viertel)
func _brush_block() -> Dictionary:
	var b := {}
	var arche := String(brush.get("arche", "solitaer"))
	if arche == "__pick":
		return b
	if arche != "":
		b["archetype"] = arche
	if arche == "solitaer" and String(brush.get("big_type", "")) != "":
		b["type"] = String(brush["big_type"])
	if arche in ["solitaer", "tuerme", ""] and float(brush.get("height", 0.0)) > 0.0:
		b["height"] = float(brush["height"])
	return b


## Straße zwischen zwei Kreuzungen schließen (Klick) oder wieder öffnen (erneuter Klick / Rechtsklick)
func _street_click(hit: Dictionary, erase: bool) -> void:
	var segment := StreetLayout.segment_at(hit["pos"])
	if segment == "":
		ui.toast("CLICK ONTO A STREET BETWEEN TWO CROSSINGS", EditorTheme.COL_NEUTRAL)
		return
	var streets: Dictionary = data["city"]["streets"]
	var removed: Array = streets.get("removed", [])
	var closed := removed.has(segment)
	if erase and not closed:
		return
	edit("Open street" if closed else "Close street", func() -> void:
		var list: Array = streets.get("removed", [])
		if closed:
			list.erase(segment)
		else:
			list.append(segment)
		list.sort()
		if list.is_empty():
			streets.erase("removed")
		else:
			streets["removed"] = list)
	ui.toast("STREET %s – REBUILD CITY (F6) TO SEE IT" % ("REOPENED" if closed else "CLOSED"),
		EditorTheme.COL_CIVILIAN if closed else EditorTheme.COL_NEUTRAL)


## Straßen-Karte über der Stadt (Werkzeug CITY, Modus STREETS): geschlossene Abschnitte rot, der Abschnitt unter
## dem Zeiger hell
func _update_street_overlay() -> void:
	var want := tool == "city" and String(brush.get("city_mode", "")) == "streets"
	if not want:
		if _street_overlay != null:
			_street_overlay.queue_free()
			_street_overlay = null
		return
	if _street_overlay == null:
		_street_overlay = Node3D.new()
		_street_overlay.name = "StreetOverlay"
		add_child(_street_overlay)
	for child in _street_overlay.get_children():
		child.queue_free()
	var removed: Array = data["city"]["streets"].get("removed", [])
	var segments: Array = removed.duplicate()
	if _street_hover != "" and not segments.has(_street_hover):
		segments.append(_street_hover)
	for segment: String in segments:
		var rect := StreetLayout.strip(segment)
		var quad := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = rect.size
		quad.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.disable_fog = true
		mat.no_depth_test = true
		mat.render_priority = 6
		var closed := removed.has(segment)
		var color := Color(1.0, 0.3, 0.25) if closed else Color(0.4, 1.0, 0.6)
		if segment == _street_hover:
			color = color.lightened(0.35)
		mat.albedo_color = Color(color.r, color.g, color.b, 0.55 if segment == _street_hover else 0.4)
		quad.material_override = mat
		quad.position = Vector3(rect.get_center().x, Terrain.height_at(rect.get_center().x, rect.get_center().y) + 0.35,
			rect.get_center().y)
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_street_overlay.add_child(quad)
		if closed:
			var label := Label3D.new()
			label.text = "CLOSED"
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size = true
			label.pixel_size = 0.0005
			label.font_size = 20
			label.outline_size = 8
			label.no_depth_test = true
			label.modulate = Color(1.0, 0.55, 0.5)
			label.position = quad.position + Vector3(0.0, 1.5, 0.0)
			label.visibility_range_end = 3000.0
			_street_overlay.add_child(label)


func _props_click(screen: Vector2, hit: Dictionary) -> void:
	if bool(brush.get("prop_erase", false)):
		if not _remove_under(screen):
			ui.toast("NOTHING TO REMOVE HERE", EditorTheme.COL_NEUTRAL)
		return
	var existing := markers.pick(cam.camera, screen, ["prop", "object"], false)
	if not existing.is_empty():
		_select_and_inspect(existing)
		return
	if hit.is_empty():
		return
	var id := MissionData.new_id(data)
	# spawn gleich mit: mission_data hat keine Fabrik für Props, und Runner/Objekte lesen das Feld (normalize liefe erst
	# beim nächsten Laden)
	var prop := {"id": id, "kind": String(brush.get("prop", "street_light")), "pos": MissionData.arr3(hit["pos"]),
		"yaw": _brush_rot(), "spawn": MissionData.SPAWN_START}
	edit("Place prop", func() -> void: data["city"]["props"].append(prop))
	select({"type": "prop", "id": id}, false)


## Entfernen unter dem Zeiger (Rechtsklick in FURNITURE/ORIGINALS, Linksklick im ERASE-Modus): eigene Stücke der
## Mission, sonst das gewürfelte Straßenmöbel der Stadt. false = da war nichts.
func _remove_under(screen: Vector2) -> bool:
	var kinds := ["object"] if tool == "assets" else ["prop", "object", "removed"]
	var own := markers.pick(cam.camera, screen, kinds, false)
	if not own.is_empty():
		selection = own
		delete_selection()
		return true
	if tool == "assets":
		return false
	var found := _procedural_under(screen)
	if found.is_empty():
		return false
	var kind_name := String(CityEdits.PROP_KINDS.get(String(found["kind"]), {}).get("name", found["kind"])).to_upper()
	edit("Remove " + kind_name.to_lower(), func() -> void:
		data["city"]["removed"].append({"kind": found["kind"], "pos": MissionData.arr3(found["pos"])}))
	_erase_probe = {}
	ui.toast("REMOVED %s – CTRL+Z UNDOES" % kind_name)
	return true


## Gewürfeltes Straßenmöbel nahe dem Zeiger (Bildschirmabstand zu Fuß und Kopf): {"kind", "pos"} oder {}
func _procedural_under(screen: Vector2) -> Dictionary:
	var tree := get_tree()
	var best := {}
	var best_d := 18.0
	var camera := cam.camera
	for kind: String in CityEdits.PROP_KINDS:
		var spec: Dictionary = CityEdits.PROP_KINDS[kind]
		var points: Array = []   # [Vector3 Fuß, Höhe]
		if bool(spec.get("clutter", false)):
			for node in tree.get_nodes_in_group("clutter"):
				var field := node as MultiMeshInstance3D
				if field == null or field.multimesh == null or String(field.get_meta("kind", "")) != kind:
					continue
				for i in field.multimesh.instance_count:
					var xform := field.multimesh.get_instance_transform(i)
					if xform.basis.get_scale().x < 0.01:
						continue   # versteckt (city_edits.hide_found schrumpft die Instanz)
					var at := field.global_transform * xform.origin
					points.append([at, 0.5])
		else:
			var nodes: Array = []
			for group: String in spec.get("groups", []):
				nodes.append_array(tree.get_nodes_in_group(group))
			if spec.has("props_kind"):
				for node in tree.get_nodes_in_group("props"):
					if String(node.get_meta("kind", "")) == String(spec["props_kind"]):
						nodes.append(node)
			for node: Variant in nodes:
				var n := node as Node3D
				if n != null and n.is_visible_in_tree():
					points.append([n.global_position, 3.5 if kind == "street_light" else 1.2])
		for entry: Array in points:
			var foot: Vector3 = entry[0]
			if foot.distance_to(camera.global_position) > 400.0 or camera.is_position_behind(foot):
				continue
			# Abstand zur ganzen Figur im Bild (Fuß bis Kopf), nicht zu zwei Punkten: Aus der Nähe liegen Fuß und
			# Kopf einer Laterne weit auseinander, ein Klick auf den Mast träfe sonst keins von beiden
			var a := camera.unproject_position(foot + Vector3(0.0, 0.1, 0.0))
			var b := camera.unproject_position(foot + Vector3(0.0, float(entry[1]), 0.0))
			var d := Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)
			if d < best_d:
				best_d = d
				best = {"kind": kind, "pos": foot}
	return best


func _asset_click(screen: Vector2, hit: Dictionary) -> void:
	var existing := markers.pick(cam.camera, screen, ["object"], false)
	if not existing.is_empty():
		_select_and_inspect(existing)   # nicht ein zweites Objekt daraufstellen
		return
	var asset := String(brush.get("asset", ""))
	if asset == "":
		ui.toast("PICK AN OBJECT IN THE LIST FIRST", EditorTheme.COL_NEUTRAL)
		return
	if hit.is_empty():
		return
	var id := MissionData.new_id(data)
	# Alle Felder wie nach normalize (mission_data hat keine Objekt-Fabrik): Formular, Prüfung und Test-Start ohne
	# erneutes Laden sehen sonst ein Objekt ohne spawn/physics
	var obj := {"id": id, "asset": asset, "pos": MissionData.arr3(hit["pos"]), "yaw": _brush_rot(), "scale": 1.0,
		"indestructible": false, "physics": "auto", "spawn": MissionData.SPAWN_START}
	edit("Place object", func() -> void: data["city"]["objects"].append(obj))
	select({"type": "object", "id": id}, false)


## Straßenmöbel, Original-Objekte und entfernte Stücke der Mission mit der Welt abgleichen (sofort sichtbar)
func _sync_city() -> void:
	# Jede Änderung (Ziehen, Formular, RÜCKGÄNGIG, Öffnen/Neu) beendet eine laufende Bewegungs-Vorschau – ihr Tween
	# zöge den Knoten sonst beim nächsten Schritt zurück auf die alte Bahn (lerp vom Platz beim Vorschau-Start)
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	if city == null:
		return
	if city_live != null:
		# Freie Karte: nach RÜCKGÄNGIG/ÖFFNEN ist data.city.layout eine andere Instanz – Straßen und Häuser abgleichen
		# (nur Geändertes wird neu gebaut), ebenso ein per RÜCKGÄNGIG geändertes Gelände
		city_live.sync_data(data)
		_built_blocks = _block_snapshot()
		_house_rects = []
		_validate_selection()   # nach RÜCKGÄNGIG: gewählte Straße/Haus gibt es im neuen Modell vielleicht nicht mehr
		_follow_rebuilt_house()   # das Haus wurde eben neu gebaut (umhängen) oder abgerissen (schließen)
	_sync_paint()
	var sidewalks: Node3D = navigation.sidewalks
	var alive := {}
	if not city.city_edits.built.is_empty():
		# Beim Stadtbau schon aufgestellt – übernehmen statt doppelt bauen (einmalig nach dem Laden)
		for prop: Dictionary in data["city"]["props"]:
			var node: Variant = city.city_edits.built.get(String(prop.get("id", "")))
			if node is Node3D:
				_prop_nodes[String(prop["id"])] = {"node": node, "sig": _prop_sig(prop)}
		for obj: Dictionary in data["city"]["objects"]:
			var node: Variant = city.city_edits.built.get(String(obj.get("id", "")))
			if node is Node3D:
				_object_nodes[String(obj["id"])] = {"node": node, "sig": String(obj.get("asset", ""))}
		city.city_edits.built.clear()
	for prop: Dictionary in data["city"]["props"]:
		var id := String(prop.get("id", ""))
		var sig := _prop_sig(prop)
		var scripted := MissionData.is_scripted(prop)
		alive[id] = true
		var have: Dictionary = _prop_nodes.get(id, {})
		if not have.is_empty() and String(have["sig"]) == sig:
			if bool(have.get("ghost", false)) != scripted:
				_set_scripted_look(have["node"], scripted)
				have["ghost"] = scripted
			continue
		if not have.is_empty():
			_free_built(have["node"])
		var node := city.city_edits.build_prop(self, sidewalks, String(prop.get("kind", "")),
			MissionData.v3(prop["pos"]), deg_to_rad(float(prop.get("yaw", 0.0))))
		_prop_nodes[id] = {"node": node, "sig": sig, "ghost": scripted}
		if scripted:
			_set_scripted_look(node, true)
	for id: String in _prop_nodes.keys():
		if not alive.has(id):
			_free_built(_prop_nodes[id]["node"])
			_prop_nodes.erase(id)
	alive.clear()
	for obj: Dictionary in data["city"]["objects"]:
		var id := String(obj.get("id", ""))
		var sig := String(obj.get("asset", ""))
		alive[id] = true
		var have: Dictionary = _object_nodes.get(id, {})
		var node: Node3D = null
		if not have.is_empty() and String(have["sig"]) == sig and is_instance_valid(have["node"]):
			node = have["node"]
		else:
			if not have.is_empty():
				_free_built(have["node"])
			node = CityEdits.build_object(sig)
			if node != null:
				sidewalks.add_child(node)
			_object_nodes[id] = {"node": node, "sig": sig}
		if node != null:
			node.global_position = MissionData.v3(obj["pos"])
			node.rotation = Vector3(0.0, deg_to_rad(float(obj.get("yaw", 0.0))), 0.0)
			node.scale = Vector3.ONE * clampf(float(obj.get("scale", 1.0)), 0.05, 20.0)
			var scripted := MissionData.is_scripted(obj)
			var entry: Dictionary = _object_nodes[id]
			if bool(entry.get("ghost", false)) != scripted:
				_set_scripted_look(node, scripted)
				entry["ghost"] = scripted
	for id: String in _object_nodes.keys():
		if not alive.has(id):
			_free_built(_object_nodes[id]["node"])
			_object_nodes.erase(id)
	var wanted := {}
	for entry: Dictionary in data["city"]["removed"]:
		var p := MissionData.v3(entry.get("pos"))
		wanted["%s|%.1f|%.1f" % [entry.get("kind", ""), p.x, p.z]] = entry
	for key: String in wanted:
		if _hidden.has(key):
			continue
		var entry: Dictionary = wanted[key]
		var found := CityEdits.find_procedural(get_tree(), String(entry.get("kind", "")), MissionData.v3(entry.get("pos")))
		if found.is_empty():
			continue
		_hidden[key] = {"found": found, "xform": CityEdits.hide_found(found)}
	for key: String in _hidden.keys():
		if not wanted.has(key):
			CityEdits.show_found(_hidden[key]["found"], _hidden[key]["xform"])
			_hidden.erase(key)


func _prop_sig(prop: Dictionary) -> String:
	return "%s|%s|%.1f" % [prop.get("kind", ""), str(prop.get("pos")), float(prop.get("yaw", 0.0))]


## APPEARS BY SCRIPT im Editor: halb durchsichtig – im Spiel ist das Ding bis zu seiner SPAWN-Aktion unsichtbar und
## ohne Kollision, hier muss man es trotzdem sehen und anfassen können. Über GeometryInstance3D.transparency je
## Instanz: Die Materialien der Bibliothek (swars_objects) und der Straßenmöbel sind geteilt und bleiben unberührt.
func _set_scripted_look(node: Variant, on: bool) -> void:
	if not is_instance_valid(node) or not (node is Node3D):
		return
	var root := node as Node3D
	var geos: Array[Node] = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		geos.append(root)
	for n: Node in geos:
		(n as GeometryInstance3D).transparency = SCRIPTED_ALPHA if on else 0.0


func _free_built(node: Variant) -> void:
	if not (node is Node) or not is_instance_valid(node):
		return
	var n := node as Node
	if n is MultiMeshInstance3D and n.has_meta("collisions"):
		for collision: Variant in n.get_meta("collisions"):
			if collision is Node and is_instance_valid(collision):
				var body := (collision as Node).get_parent()
				if body != null and body.name.begins_with("EditorClutterCollider"):
					body.queue_free()
	var parent := n.get_parent()
	if parent != null:
		parent.remove_child(n)
	n.queue_free()


## Stand der Stadt, mit dem gebaut wurde: Blockvorgaben, gestrichene Straßen und Gelände (alles braucht REBUILD).
## d = andere Mission (NEU/ÖFFNEN/Wiederherstellen: dieselbe Stadt?), leer = die offene.
func _block_snapshot(d: Dictionary = {}) -> Dictionary:
	var source := data if d.is_empty() else d
	if EditorCityLive.is_freeform(source["city"]):
		# Freie Karte: Straßen und Häuser entstehen live. Neu gebaut wird nur für eine andere Kartenart, einen anderen
		# Boden oder ein anderes Gelände (ÖFFNEN/NEU/WIEDERHERSTELLEN) – Blöcke und Rasterstraßen zählen hier nicht.
		var layout: Variant = source["city"].get("layout", {})
		var map: Variant = (layout as Dictionary).get("map", {}) if layout is Dictionary else {}
		var ground: Variant = (map as Dictionary).get("ground", "") if map is Dictionary else ""
		var terrain_data: Variant = source["city"].get("terrain", {})
		return {"__base": EditorCityLive.BASE_FREEFORM, "__ground": str(ground),
			"__terrain": String((terrain_data as Dictionary).get("data", "")) if terrain_data is Dictionary else ""}
	var snap := {}
	var blocks: Dictionary = source["city"]["blocks"]
	for key: String in blocks:
		snap[key] = JSON.stringify(blocks[key], "", true)
	var removed: Array = (source["city"]["streets"] as Dictionary).get("removed", [])
	if not removed.is_empty():
		snap["__streets"] = JSON.stringify(removed)
	var terrain: Dictionary = source["city"].get("terrain", {})
	if not terrain.is_empty():
		snap["__terrain"] = String(terrain.get("data", ""))
	var size := CitySize.blocks_of(source)
	if size != 2 * Config.full_half() + 1:
		snap["__size"] = str(size)   # andere Stadtgröße (CITY › SIZE) = anderer Bau
	# KELLER, TUNNEL, BRÜCKEN, KIOSKS, versiegelte Türen der Rasterstadt (city.underground, CITY › UNDERGROUND / BRIDGES):
	# entstehen beim Stadtbau vor dem Navigations-Bake – geändert heißt also NOT BUILT YET bis F6, wie jede Rasteränderung.
	var underground: Variant = source["city"].get("underground")
	if underground is Dictionary and not (underground as Dictionary).is_empty():
		snap["__underground"] = JSON.stringify(underground, "", true)
	return snap


# ==============================================================================
#  GELÄNDE-PINSEL
# ==============================================================================

func _start_stroke(screen: Vector2) -> void:
	var p := terrain_edit.pick(cam.camera, screen)
	if p == Vector3.INF:
		return
	_push_undo("Terrain stroke")
	_last_label = ""
	_stroke = {"target": p.y}
	_stroke_dab(p, 0.12)


## Tupfer an p; seconds bestimmt die Menge (Stärke in Metern je Sekunde gedrückt halten)
func _stroke_dab(p: Vector3, seconds: float) -> void:
	# Berührtes Rechteck merken: Auf freien Karten folgen Straßen, Pflaster und Häuser darin beim Loslassen
	var reach := float(brush.get("terrain_radius", 45.0))
	var box := Rect2(p.x - reach, p.z - reach, reach * 2.0, reach * 2.0)
	_stroke["rect"] = (_stroke["rect"] as Rect2).merge(box) if _stroke.has("rect") else box
	var mode := String(brush.get("terrain_mode", "raise"))
	if Input.is_key_pressed(KEY_SHIFT):
		# Umschalt kehrt Heben/Senken um
		if mode == Terrain.BRUSH_RAISE:
			mode = Terrain.BRUSH_LOWER
		elif mode == Terrain.BRUSH_LOWER:
			mode = Terrain.BRUSH_RAISE
	terrain_edit.dab(mode, p, float(brush.get("terrain_radius", 45.0)),
		float(brush.get("terrain_strength", 4.0)) * seconds, float(_stroke.get("target", 0.0)))


func _end_stroke() -> void:
	if _stroke.is_empty():
		return
	var touched: Rect2 = _stroke.get("rect", Rect2())
	_stroke = {}
	var encoded := terrain_edit.to_data()
	data["city"]["terrain"] = encoded
	dirty = true
	if city_live != null:
		# Freie Karte: Straßen, Pflaster und Häuser im berührten Rechteck folgen dem neuen Boden – sofort
		city_live.terrain_changed(touched, encoded)
		_built_blocks = _block_snapshot()
		_house_rects = []
		_follow_rebuilt_house()   # ein Haus im Pinselrechteck steht jetzt neu (andere Höhe)
	ui.data_changed(false)
	ui.refresh_tool()


# ==============================================================================
#  GRAS & WASSER (surface_paint.gd) – live gemalt, kein REBUILD nötig
# ==============================================================================

func _start_paint(screen: Vector2) -> void:
	var hit := world.pick(cam.camera, screen)
	if hit.is_empty():
		return
	_push_undo("Paint stroke")
	_last_label = ""
	_paint_stroke = true
	_paint_wait = 0.0
	_paint_dab(screen)
	_flush_paint()


## Pinsel an der Stelle unter dem Zeiger: Kreis auf die gewählte Sorte setzen (SHIFT = radieren)
func _paint_dab(screen: Vector2) -> void:
	var hit := world.pick(cam.camera, screen)
	if hit.is_empty():
		return
	var kind := {"grass": SurfacePaint.GRASS, "water": SurfacePaint.WATER}.get(String(brush.get("paint_kind", "grass")),
		SurfacePaint.NONE) as int
	if Input.is_key_pressed(KEY_SHIFT):
		kind = SurfacePaint.NONE
	for chunk: Vector2i in SurfacePaint.paint(hit["pos"], float(brush.get("paint_radius", 6.0)), kind):
		_paint_dirty[chunk] = true


## Berührte Kacheln neu bauen (höchstens alle 0,06 s – ein Neubau kostet je Kachel ein paar Millisekunden)
func _flush_paint() -> void:
	_paint_wait = 0.06
	if _paint_dirty.is_empty() or city == null:
		return
	if _house_rects.is_empty():
		_house_rects = city.house_rects()
	for chunk: Vector2i in _paint_dirty:
		var old: Variant = city.paint_chunks.get(chunk)
		if old is Node and is_instance_valid(old):
			(old as Node).get_parent().remove_child(old)
			(old as Node).queue_free()
		city.paint_chunks.erase(chunk)
		var node := SurfacePaint.build_chunk(city.paint_root, materials, chunk, _house_rects)
		if node != null:
			city.paint_chunks[chunk] = node
	_paint_dirty.clear()


func _end_paint() -> void:
	if not _paint_stroke:
		return
	_paint_stroke = false
	_flush_paint()
	data["city"]["surface"] = SurfacePaint.encode()
	_paint_shown = String((data["city"]["surface"] as Dictionary).get("data", ""))
	dirty = true
	ui.data_changed(false)
	ui.refresh_tool()


## Gezeigte Flächen an die Daten angleichen (nach Rückgängig, Wiederholen, ALLES LÖSCHEN): alle Kacheln neu
func _sync_paint() -> void:
	if city == null or city.paint_root == null or _paint_stroke:
		return
	var surface: Variant = data["city"].get("surface", {})
	var want := String((surface as Dictionary).get("data", "")) if surface is Dictionary else ""
	if want == _paint_shown:
		return
	_paint_shown = want
	SurfacePaint.set_from_city(data["city"])
	for node: Variant in city.paint_chunks.values():
		if node is Node and is_instance_valid(node):
			(node as Node).get_parent().remove_child(node)
			(node as Node).queue_free()
	if _house_rects.is_empty():
		_house_rects = city.house_rects()
	city.paint_chunks = SurfacePaint.build(city.paint_root, materials, _house_rects)


func clear_paint() -> void:
	edit("Clear grass & water", func() -> void: data["city"]["surface"] = {})


## Pinselkreis des Gras-/Wasser-Pinsels: dünner Ring in Pinselgröße, Beschriftung mit Sorte und Größe am Rand
func _paint_cursor(hit: Dictionary, busy: bool) -> void:
	if hit.is_empty() or busy:
		return
	var radius := float(brush.get("paint_radius", 6.0))
	var kind := String(brush.get("paint_kind", "grass"))
	var erase := Input.is_key_pressed(KEY_SHIFT) or kind == "erase"
	var color := Color(1.0, 0.45, 0.4) if erase else (Color(0.45, 1.0, 0.45) if kind == "grass" else Color(0.4, 0.8, 1.0))
	var center := (hit["pos"] as Vector3) + Vector3(0.0, 0.15, 0.0)
	_show_brush(center, radius, color)
	_show_edge_label(center, radius, "%s  R %.0f M" % ["ERASE" if erase else kind.to_upper(), radius], color)


func reset_terrain() -> void:
	edit("Flatten terrain", func() -> void: data["city"]["terrain"] = {})
	terrain_edit.load_from(data)


func is_block_built(key: String) -> bool:
	var blocks: Dictionary = data["city"]["blocks"]
	var now := JSON.stringify(blocks.get(key, {}), "", true) if blocks.has(key) else ""
	return now == String(_built_blocks.get(key, ""))


func city_changed() -> bool:
	if city_live != null:
		return false   # freie Karte: alles live, nie „NOT BUILT YET“
	return _block_snapshot() != _built_blocks


func built_archetype(cell: Vector2i) -> String:
	var landmark := Districts.landmark_at(cell.x, cell.y)
	if not landmark.is_empty():
		return String(landmark.get("name", "LANDMARK"))
	var built: Variant = navigation.sidewalks.get_meta("block_archetypes", {}) if navigation.sidewalks.has_meta("block_archetypes") else {}
	if built is Dictionary:
		var arche := String((built as Dictionary).get(cell, ""))
		return String(EditorMarkers.ARCHETYPE_NAMES.get(arche, arche))
	return ""


## STADTGRÖSSE (CITY › SIZE; Nutzer 2026-10-13: „Mach die Free-Roam-Map etwas kleiner. Es ruckelt auf meiner Kiste.“):
## 5 x 5 bis 11 x 11 Blöcke, gespeichert als city.size_blocks (11 = Feld weg, die Datei bleibt wie früher). Orte auf dem
## Platz eines umziehenden Wahrzeichens ziehen mit (city_size.gd): erst zurück in Koordinaten der vollen Stadt, dann in die
## neue Größe – hin und her verliert nichts. Danach SOFORT neu bauen: Eine andere Stadtgröße will man sehen, und bis zum
## Neubau passten Straßen-Klicks (zählen vom Stadtrand) nicht zur gezeigten Stadt. Rückgängig bleibt (rebuild_city).
func set_city_size(blocks: int) -> void:
	if city_live != null or CitySize.blocks_of(data) == blocks:
		return
	edit("City size", func() -> void:
		CitySize.to_file(data)
		if blocks >= 2 * Config.full_half() + 1:
			(data["city"] as Dictionary).erase(CitySize.KEY)
		else:
			(data["city"] as Dictionary)[CitySize.KEY] = blocks
		CitySize.to_city(data))
	rebuild_city()


func rebuild_city() -> void:
	if city_live != null:
		ui.toast("THIS MAP UPDATES LIVE – NO REBUILD NEEDED")
		return
	_store_camera()
	_store_state("rebuild")   # Rückgängig, Werkzeug, Pinsel und Auswahl überleben den Neubau
	ui.busy("REBUILDING CITY")
	Session.open_editor(get_tree(), path, data.duplicate(true), dirty)


## Viertel-Karte über der Stadt (Werkzeug CITY, Modus DISTRICTS): jeder Block in der Farbe seines Viertels
func _update_district_overlay() -> void:
	var want := tool == "city" and String(brush.get("city_mode", "")) == "district"
	if not want:
		if _district_overlay != null:
			_district_overlay.queue_free()
			_district_overlay = null
		return
	if _district_overlay == null:
		_district_overlay = Node3D.new()
		_district_overlay.name = "DistrictOverlay"
		add_child(_district_overlay)
	for child in _district_overlay.get_children():
		child.queue_free()
	var half := Config.half_blocks()
	var blocks: Dictionary = data["city"]["blocks"]
	var mats := {}
	var plane := PlaneMesh.new()
	plane.size = Vector2(Config.SIDEWALK_SIZE - 2.0, Config.SIDEWALK_SIZE - 2.0)
	for gx in range(-half, half + 1):
		for gz in range(-half, half + 1):
			if not Districts.landmark_at(gx, gz).is_empty():
				continue
			var key := CityEdits.block_key(Vector2i(gx, gz))
			var painted := String((blocks.get(key, {}) as Dictionary).get("district", ""))
			var district := painted if painted != "" else Districts.of_block(gx, gz)
			var color: Color = Districts.info(district).get("map_color", Color.WHITE)
			var mat_key := district + ("*" if painted != "" else "")
			if not mats.has(mat_key):
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(color.r, color.g, color.b, 0.5 if painted != "" else 0.28)
				mat.disable_fog = true
				mat.no_depth_test = true
				mat.render_priority = 5
				mats[mat_key] = mat
			var quad := MeshInstance3D.new()
			quad.mesh = plane
			quad.material_override = mats[mat_key]
			quad.position = Vector3(gx * Config.BLOCK_SPACING, 0.0, gz * Config.BLOCK_SPACING)
			quad.position.y = Terrain.ground_at(quad.position.x, quad.position.z) + 0.4
			quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_district_overlay.add_child(quad)
			var label := Label3D.new()
			label.text = String(Districts.info(district).get("name", district)).get_slice(" ", 0)
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size = true
			label.pixel_size = 0.0005
			label.font_size = 22
			label.outline_size = 8
			label.no_depth_test = true
			label.modulate = color.lightened(0.4)
			label.position = quad.position + Vector3(0.0, 2.0, 0.0)
			label.visibility_range_end = 3000.0
			_district_overlay.add_child(label)


# ==============================================================================
#  LÖSCHEN, KOPIEREN, DREHEN, VERSCHIEBEN
# ==============================================================================

## Löschen (DEL, Knopf, ERASE). Personen, Zonen, Waffen, Objekte und Möbel, auf die das Skript zeigt, erst nach
## Rückfrage – sonst wäre ein Ziel still kaputt ("tötet C3D8" ohne C3D8, "Tor 3F9A senken" ohne Tor).
func delete_selection() -> void:
	var sel := selection
	var kind := String(sel.get("type", ""))
	if kind in ["unit", "zone", "item", "object", "prop"]:
		var id := String(sel.get("id", ""))
		var refs: Array = MissionData.references(data, kind, id)
		if not refs.is_empty():
			var lines := PackedStringArray()
			for ref: Variant in refs:
				if ref is Dictionary:
					lines.append("• " + String((ref as Dictionary).get("text", "")))
			var go := func() -> void: _delete(sel)
			ui.choice("%s IS USED BY THE SCRIPT" % id, "\n".join(lines), [
				{"text": "DELETE ANYWAY", "call": go, "color": EditorTheme.COL_HOSTILE}])
			return
	_delete(sel)


func _delete(sel: Dictionary) -> void:
	match String(sel.get("type", "")):
		"unit":
			edit("Delete person", func() -> void: data["units"].erase(MissionData.find(data, "units", String(sel["id"]))))
		"waypoint":
			var unit := MissionData.find(data, "units", String(sel["id"]))
			if not unit.is_empty():
				edit("Delete waypoint", func() -> void: (unit["patrol"]["points"] as Array).remove_at(int(sel["index"])))
		"item":
			var item := MissionData.find(data, "items", String(sel["id"]))
			edit("Delete item" if Cargo.has(String(item.get("weapon", ""))) else "Delete weapon",
				func() -> void: data["items"].erase(item))
		"zone":
			edit("Delete zone", func() -> void: data["zones"].erase(MissionData.find(data, "zones", String(sel["id"]))))
		"shot":
			var scene := MissionData.find(data, "cutscenes", String(sel["id"]))
			if not scene.is_empty():
				edit("Delete shot", func() -> void: (scene["shots"] as Array).remove_at(int(sel["index"])))
		"prop":
			edit("Delete prop", func() -> void: data["city"]["props"].erase(_city_find("props", String(sel["id"]))))
		"object":
			edit("Delete object", func() -> void: data["city"]["objects"].erase(_city_find("objects", String(sel["id"]))))
		"removed":
			edit("Restore street furniture", func() -> void: (data["city"]["removed"] as Array).remove_at(int(sel["index"])))
		"block":
			edit("Reset block", func() -> void: data["city"]["blocks"].erase(String(sel["cell"])))
		"agent":
			ui.toast("AGENTS CANNOT BE DELETED – MOVE THEM INSTEAD", EditorTheme.COL_NEUTRAL)
			return
		"pose":
			# Der Geist gehört zu einer Aktion – die löscht man im SCRIPT-Reiter. DEL setzt nur das Ziel zurück (kein
			# Versatz, keine Drehung); die Auswahl bleibt, damit man gleich ein neues Ziel ziehen kann.
			var action := pose_action(sel)
			if action.is_empty():
				return
			edit("Reset move target", func() -> void:
				action["offset"] = [0.0, 0.0, 0.0]
				action["turn"] = 0.0)
			ui.toast("TARGET RESET – DRAG THE GHOST AGAIN · THE ACTION ITSELF IS DELETED IN THE SCRIPT TAB",
				EditorTheme.COL_NEUTRAL)
			return
		"order_step":
			# Schritt eines Befehlssatzes: editor_orders löscht (ein Rückgängig-Schritt) und wählt die Person
			if orders_tool != null:
				orders_tool.delete_step(sel)
			return
		# Freie Karte: die Werkzeuge löschen selbst (ein Rückgängig-Schritt, Meldung, Auswahl leeren)
		"road":
			if _roads != null:
				_roads.delete_road(String(sel.get("id", "")))
			return
		"house":
			if _houses != null:
				_houses.delete_house(String(sel.get("id", "")))
			return
		_:
			return
	select({})


func duplicate_selection() -> void:
	var sel := selection
	var offset := Vector3(1.6, 0.0, 0.0)
	var spider := String(sel.get("type", "")) == "unit" and _spider_sel(sel)
	if spider:
		offset = Vector3(SPIDER_COPY_OFFSET, 0.0, 0.0)
	var copy_of := func(list: Array, source: Dictionary) -> Dictionary:
		var copy := source.duplicate(true)
		copy["id"] = MissionData.new_id(data)
		copy["pos"] = MissionData.arr3(MissionData.v3(copy.get("pos")) + offset)
		list.append(copy)
		return copy
	var made: Array = []    # Lambdas fangen Variablen als Wert – das Ergebnis kommt über ein Array zurück
	var rules: Array = []   # Regeln, in deren SPAWN-Liste die Kopie mit aufgenommen wurde
	match String(sel.get("type", "")):
		"unit", "item", "zone":
			var key := {"unit": "units", "item": "items", "zone": "zones"}[String(sel["type"])] as String
			var source := MissionData.find(data, key, String(sel["id"]))
			if source.is_empty():
				return
			var make := func() -> void:
				var copy: Dictionary = copy_of.call(data[key], source)
				made.append(copy)
				if key == "items":
					_join_spawns(source, copy, "items", rules)
				if key != "units":
					return
				if spider:
					# Eine Beinspanne daneben liegt oft ein anderes Dach oder die Straße: auf die Oberfläche dort stellen
					var surface := _spider_surface(MissionData.v3(copy.get("pos")))
					if not surface.is_empty():
						copy["pos"] = MissionData.arr3(surface["pos"])
						copy["level"] = int(surface["level"])
				# Streife: Wegpunkte um dasselbe Stück versetzen – sonst liefen beide exakt dieselbe Runde
				var patrol: Variant = copy.get("patrol")
				if patrol is Dictionary:
					for point: Variant in (patrol as Dictionary).get("points", []):
						if point is Dictionary:
							point["pos"] = MissionData.arr3(MissionData.v3(point.get("pos")) + offset)
							if spider:
								# wie die Spinne selbst: auf die Oberfläche dort (sonst schwebte ein Dachpunkt 36 m in der
								# Luft, und im Spiel liefe die Kopie wegen der Höhe geradewegs über die Türme)
								var ps := _spider_surface(MissionData.v3(point.get("pos")))
								if not ps.is_empty():
									point["pos"] = MissionData.arr3(ps["pos"])
									point["level"] = int(ps["level"])
				# Erscheint per Skript: die Kopie in dieselben SPAWN-Aktionen aufnehmen, sonst erschiene sie nie
				if String(source.get("spawn", "")) == MissionData.SPAWN_SCRIPT:
					for rule: Dictionary in data["rules"]:
						for action: Dictionary in rule.get("do", []):
							if String(action.get("do", "")) != MissionData.ACT_SPAWN:
								continue
							var ids: Array = action.get("units", [])
							if ids.has(source["id"]) and not ids.has(copy["id"]):
								ids.append(copy["id"])
								action["units"] = ids
								rules.append(String(rule.get("name", rule.get("id", ""))))
			edit("Duplicate", make)
		"prop", "object":
			var key := "props" if sel["type"] == "prop" else "objects"
			var source := _city_find(key, String(sel["id"]))
			if source.is_empty():
				return
			edit("Duplicate", func() -> void:
				var copy: Dictionary = copy_of.call(data["city"][key], source)
				made.append(copy)
				_join_spawns(source, copy, "objects", rules))
		"house":
			if _houses != null:
				_houses.duplicate_house(String(sel.get("id", "")))   # nächster freier Platz an derselben Straße
			return
		_:
			return
	if made.is_empty():
		return
	select({"type": sel["type"], "id": (made[0] as Dictionary).get("id", "")})
	var text := "COPY OF %s PLACED NEXT TO IT – DRAG IT INTO PLACE" % String(sel.get("id", ""))
	if not rules.is_empty():
		text += " · ADDED TO RULE " + ", ".join(PackedStringArray(rules))
	ui.toast(text)


## Kopie eines Dings, das per Skript erscheint: in dieselben SPAWN-Aktionen aufnehmen (Liste key: "items", "objects"),
## sonst erschiene sie nie. rules sammelt die Regelnamen für die Meldung.
func _join_spawns(source: Dictionary, copy: Dictionary, key: String, rules: Array) -> void:
	if not MissionData.is_scripted(source):
		return
	for rule: Dictionary in data["rules"]:
		for action: Dictionary in rule.get("do", []):
			if String(action.get("do", "")) != MissionData.ACT_SPAWN:
				continue
			var ids: Variant = action.get(key, [])
			if ids is Array and (ids as Array).has(source["id"]) and not (ids as Array).has(copy["id"]):
				(ids as Array).append(copy["id"])
				var rule_name := String(rule.get("name", rule.get("id", "")))
				if not rules.has(rule_name):
					rules.append(rule_name)


## R: Ist etwas Drehbares gewählt (Agent, Person, Möbel, Objekt), dreht R es – in JEDEM Werkzeug. Ein MOVE OBJECT-Ziel
## dreht R um seine Drehung (turn). Sonst dreht R das nächste Stück des Werkzeugs (der Richtungspfeil am Zeiger zeigt es).
func _rotate(step: float) -> void:
	var holder := _sel_dict(selection)
	var kind := String(selection.get("type", ""))
	if kind == "pose" and not holder.is_empty():
		if bool(holder.get("back", false)):
			ui.toast("BACK TO START – THIS MOVE HAS NO TARGET TO TURN", EditorTheme.COL_NEUTRAL)
			return
		# turn ist eine Drehung WÄHREND der Fahrt, kein Winkel: nicht umbrechen (360° = volle Runde, nicht 0°) –
		# nur auf den Bereich des TURN-Felds im Zielformular begrenzen
		var turn := clampf(float(holder.get("turn", 0.0)) + step, -720.0, 720.0)
		edit("Turn target", func() -> void: holder["turn"] = turn, true)
		ui.toast("TARGET TURNS BY %d° WHILE MOVING" % roundi(turn))
		return
	if kind in ["agent", "unit", "prop", "object"] and not holder.is_empty():
		var yaw := wrapf(float(holder.get("yaw", 0.0)) + step, -180.0, 180.0)
		edit("Rotate", func() -> void: holder["yaw"] = yaw, true)
		ui.toast("TURNED TO %s" % _facing_text(yaw))
		return
	if not (tool in FACING_TOOLS):
		ui.toast("SELECT A PERSON, AGENT OR OBJECT TO TURN IT (R)", EditorTheme.COL_NEUTRAL)
		return
	var rot := wrapf(_brush_rot() + step, -180.0, 180.0)
	brush["rot_" + tool] = rot
	ui.toast("NEXT PIECE FACES %s" % _facing_text(rot))


## Auswahl an den Punkt unter dem Zeiger ziehen (ohne eigenen Rückgängig-Schritt – der fiel beim Anfassen)
func _drag_to(sel: Dictionary, hit: Dictionary) -> void:
	if hit.is_empty():
		return
	var holder := _sel_dict(sel)
	if holder.is_empty() or sel.get("type", "") == "removed" or sel.get("type", "") == "pose":
		return   # pose: die Aktion hat keinen Ort, das Ziehen rechnet _drag_pose als Versatz
	if sel.get("type", "") == "order_step" and not holder.has("pos"):
		return   # Schritt ohne eigenen Punkt (Bombe, Warten, GO TO zu einer Zone): er geschieht dort, wo der Weg hinführt
	if _spider_sel(sel):
		hit = _spider_hit(hit)   # Spinne/ihr Wegpunkt: in einem offenen Haus aufs Dach statt auf die Etage
	holder["pos"] = MissionData.arr3(hit["pos"])
	if holder.has("level"):
		holder["level"] = int(hit["level"])
	dirty = true
	_sync_city()
	markers.sync()


## MOVE OBJECT-Ziel ziehen: Der Geist folgt dem Zeiger auf der waagrechten Ebene SEINER Höhe (gesetzter Platz +
## offset.y) – ein versenktes Tor liegt unter der Straße, ein Aufzugziel darüber; ein Strahl auf die Stadt träfe dort
## das Objekt selbst oder ein Dach. Gespeichert wird der Versatz zum gesetzten Platz (offset.x/z), offset.y bleibt.
## SHIFT: stattdessen hoch/runter auf einer senkrechten Ebene quer zum Blick (x/z bleiben).
func _drag_pose(sel: Dictionary, screen: Vector2) -> void:
	var action := pose_action(sel)
	var target := EditorMarkers.pose_target(data, action)
	if action.is_empty() or target.is_empty() or bool(action.get("back", false)):
		return
	var home: Vector3 = target["home"]
	var at: Vector3 = target["pos"]
	var camera := cam.camera
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var offset := at - home
	if Input.is_key_pressed(KEY_SHIFT):
		var normal := Vector3(dir.x, 0.0, dir.z)
		if normal.length() < 0.05:
			return   # Draufsicht: keine senkrechte Ebene, in der sich die Höhe ablesen ließe
		normal = normal.normalized()
		var denom := dir.dot(normal)
		if absf(denom) < 0.0001:
			return
		var t := (at - from).dot(normal) / denom
		if t <= 0.0:
			return
		offset.y = snappedf((from + dir * t).y - home.y, 0.1)
	else:
		if absf(dir.y) < 0.0001:
			return
		var t := (at.y - from.y) / dir.y
		if t <= 0.0:
			return
		var p := from + dir * t
		offset.x = snappedf(p.x - home.x, 0.05)
		offset.z = snappedf(p.z - home.z, 0.05)
	action["offset"] = MissionData.arr3(offset)
	dirty = true
	markers.sync()


# ==============================================================================
#  ZWISCHENSEQUENZEN
# ==============================================================================

func add_shot_from_view(scene_id: String) -> void:
	var scene := MissionData.find(data, "cutscenes", scene_id)
	if scene.is_empty():
		return
	var shots: Array = scene["shots"]
	var shot := MissionData.new_shot(cam.pivot, cam.distance, cam.yaw, cam.pitch)
	if shots.is_empty():
		shot["move"] = 0.0   # die erste Einstellung springt, sonst flöge die Kamera vom Trupp herüber
	edit("Record shot", func() -> void: shots.append(shot))
	select({"type": "shot", "id": scene_id, "index": shots.size() - 1}, false, true)
	ui.toast("SHOT %d RECORDED" % shots.size())
	ui.refresh_tool()


func set_shot_from_view(shot: Dictionary) -> void:
	var number := 0
	for scene: Dictionary in data["cutscenes"]:
		var shots: Array = scene.get("shots", [])
		for i in shots.size():
			if is_same(shots[i], shot):
				number = i + 1
	edit("Shot from view", func() -> void:
		shot["pos"] = MissionData.arr3(cam.pivot)
		shot["zoom"] = snappedf(cam.distance, 0.1)
		shot["yaw"] = snappedf(cam.yaw, 0.1)
		shot["pitch"] = snappedf(cam.pitch, 0.1))
	ui.toast("SHOT %d REPLACED – CTRL+Z UNDOES" % number if number > 0 else "SHOT REPLACED – CTRL+Z UNDOES")


func view_shot(shot: Dictionary) -> void:
	if shot.is_empty():
		return
	cam.pivot = MissionData.v3(shot.get("pos"))
	cam.distance = float(shot.get("zoom", 40.0))
	cam.yaw = float(shot.get("yaw", 45.0))
	cam.pitch = float(shot.get("pitch", 40.0))


## Zwischensequenz im Editor abspielen, ab Einstellung from (0 = von vorn; "PREVIEW FROM HERE" im Formular)
func preview_cutscene(scene_id: String, from := 0) -> void:
	var scene := MissionData.find(data, "cutscenes", scene_id)
	if scene.is_empty() or (scene["shots"] as Array).is_empty():
		ui.toast("THIS CUTSCENE HAS NO SHOTS YET", EditorTheme.COL_NEUTRAL)
		return
	var start := clampi(from, 0, (scene["shots"] as Array).size() - 1)
	var boxed := bool(scene.get("letterbox", true))
	_preview = {"shots": scene["shots"], "index": start - 1, "t": 0.0, "phase": "", "letterbox": boxed,
		"back": cam.current_shot()}
	for bar in _letterbox:
		bar.visible = boxed
	# Text wie im Spiel: im unteren Balken, ohne Balken etwas darüber
	_caption.offset_top = -110.0 if boxed else -146.0
	_caption.offset_bottom = 0.0 if boxed else -36.0
	_preview_info.visible = true
	# Zeiger, Pinsel und Grundstücksrahmen gehören nicht ins Bild der Vorschau
	_cursor.visible = false
	_label_anchor.visible = false
	_brush_ring.visible = false
	_brush_disc.visible = false
	_draw_lot(Vector2i.ZERO, false)
	# Musik der Sequenz (im Spiel ersetzt sie die Spielmusik, solange die Sequenz läuft) – als Schleife, wie set_music
	_preview["music_db"] = Config.MUSIC_VOLUME_DB + float(scene.get("music_volume", 0.0))
	var music := _preview_stream(String(scene.get("music", "")))
	if music != null:
		_preview_music.stream = AudioLoader.looped_copy(music)
		_preview_music.volume_db = float(_preview["music_db"])
		_preview_music.play()
	_next_shot()
	ui.root.visible = false


func _next_shot() -> void:
	var shots: Array = _preview["shots"]
	var index := int(_preview["index"]) + 1
	if index >= shots.size():
		_stop_preview()
		return
	var shot: Dictionary = shots[index]
	_preview["index"] = index
	_preview["from"] = {"pos": cam.pivot, "zoom": cam.distance, "yaw": cam.yaw, "pitch": cam.pitch}
	_preview["t"] = 0.0
	_preview["phase"] = "move"
	_caption.text = String(shot.get("text", "")).strip_edges().to_upper()
	_caption.visible = _caption.text != ""
	_preview_info.text = "PREVIEW · SHOT %d/%d · ESC OR CLICK TO STOP" % [index + 1, shots.size()]
	# Ton der Einstellung (Sprachzeile, Geräusch) ab ihrem Beginn; ohne eigenen Ton läuft ein langer Satz der vorigen
	# Einstellung weiter (eine Stimme wie MissionAudio.voice). WAIT FOR AUDIO: halten, bis er verklungen ist – dieselbe
	# Rechnung wie cutscene_player (hold = max(hold, Länge − Flugzeit)).
	var hold := float(shot.get("hold", 2.0))
	var voice := _preview_stream(String(shot.get("audio", "")))
	if voice != null:
		_preview_voice.stop()
		_preview_voice.stream = AudioLoader.once(voice)
		_preview_voice.volume_db = float(shot.get("audio_volume", 0.0))
		_preview_voice.play()
		if bool(shot.get("audio_wait", false)):
			hold = maxf(hold, voice.get_length() - float(shot.get("move", 1.5)))
	_preview["hold"] = hold


## Audiodatei für die Vorschau (je Vorschau einmal geladen). Fehlt sie, einmal melden und still weiterspielen – die
## Prüfung im SCRIPT-Reiter zeigt den Fehler ohnehin.
func _preview_stream(file: String) -> AudioStream:
	file = file.strip_edges()
	if file == "" or _preview_music == null:
		return null
	if _preview_streams.has(file):
		return _preview_streams[file]
	var stream := AudioLoader.load_stream(file)
	_preview_streams[file] = stream
	if stream == null:
		ui.toast("AUDIO NOT FOUND: " + file.get_file(), EditorTheme.COL_NEUTRAL)
	return stream


func _stop_preview() -> void:
	if _preview.is_empty():
		return
	var back: Dictionary = _preview["back"]
	_preview = {}
	for player: AudioStreamPlayer in [_preview_music, _preview_voice]:
		if player != null:
			player.stop()
			player.stream = null
	_preview_streams.clear()
	cam.pivot = back["pos"]
	cam.distance = float(back["zoom"])
	cam.yaw = float(back["yaw"])
	cam.pitch = float(back["pitch"])
	for bar in _letterbox:
		bar.visible = false
	_caption.visible = false
	_preview_info.visible = false
	ui.root.visible = true


func _update_preview(delta: float) -> void:
	var shots: Array = _preview["shots"]
	var shot: Dictionary = shots[int(_preview["index"])]
	_preview["t"] = float(_preview["t"]) + delta
	var t := float(_preview["t"])
	if String(_preview["phase"]) == "move":
		var move := float(shot.get("move", 1.5))
		var k := 1.0 if move <= 0.0 else clampf(t / move, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		var from: Dictionary = _preview["from"]
		var target := MissionData.v3(shot.get("pos"))
		var follow := String(shot.get("follow", ""))
		if follow != "":
			var unit := MissionData.find(data, "units", follow)
			if not unit.is_empty():
				target = MissionData.v3(unit["pos"])
		cam.pivot = (from["pos"] as Vector3).lerp(target, k)
		cam.distance = lerpf(float(from["zoom"]), float(shot.get("zoom", 40.0)), k)
		cam.yaw = float(from["yaw"]) + wrapf(float(shot.get("yaw", 45.0)) - float(from["yaw"]), -180.0, 180.0) * k
		cam.pitch = lerpf(float(from["pitch"]), float(shot.get("pitch", 40.0)), k)
		cam.snap()
		if t >= move:
			_preview["phase"] = "hold"
			_preview["t"] = 0.0
	elif t >= float(_preview.get("hold", shot.get("hold", 2.0))):
		_next_shot()
		return
	# Musik weich leiser, solange eine Sprachzeile läuft
	if _preview_music != null and _preview_music.playing:
		var want := float(_preview.get("music_db", Config.MUSIC_VOLUME_DB))
		if _preview_voice.playing:
			want -= PREVIEW_DUCK_DB
		_preview_music.volume_db = move_toward(_preview_music.volume_db, want, delta * 24.0)


func _build_cinema() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			bar.offset_bottom = 110.0
		else:
			bar.offset_top = -110.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		layer.add_child(bar)
		_letterbox.append(bar)
	# Untertitel wie im Spiel (cutscene_player.gd): umbrechen zwischen 12 % und 88 % der Breite, Großbuchstaben
	_caption = Label.new()
	_caption.anchor_left = 0.12
	_caption.anchor_right = 0.88
	_caption.anchor_top = 1.0
	_caption.anchor_bottom = 1.0
	_caption.offset_top = -110.0
	_caption.offset_bottom = 0.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 24)
	_caption.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	_caption.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.visible = false
	layer.add_child(_caption)
	# Hinweis oben links: welche Einstellung läuft und wie man aufhört (die Oberfläche ist in der Vorschau weg)
	_preview_info = Label.new()
	_preview_info.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_preview_info.position = Vector2(18.0, 14.0)
	_preview_info.add_theme_font_size_override("font_size", 16)
	_preview_info.add_theme_color_override("font_color", EditorTheme.COL_CYAN)
	_preview_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_preview_info.add_theme_constant_override("outline_size", 5)
	_preview_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_info.visible = false
	layer.add_child(_preview_info)
	# Ton der Vorschau: Musik der Sequenz und der Ton je Einstellung (nicht ortsgebunden, wie im Spiel)
	_preview_music = AudioStreamPlayer.new()
	_preview_music.name = "PreviewMusic"
	add_child(_preview_music)
	_preview_voice = AudioStreamPlayer.new()
	_preview_voice.name = "PreviewVoice"
	add_child(_preview_voice)


# ==============================================================================
#  BRIEFING: VORSCHAU UND INTEL-FOTO
# ==============================================================================

## BRIEFING › „▶ PREVIEW BRIEFING“ (und UMSCHALT+F5): der echte Briefing-Schirm des Spiels als Vollbild über dem
## Editor – der Autor sieht genau, was der Spieler vor dem Einsatz liest, und wählt die Ausrüstung wie er. PLAY TEST
## startet den Test wie F5 (speichert vorher) mit der gewählten Ausrüstung; CLOSE oder ESC kehrt zurück. Solange er
## offen ist, ist die Editor-Oberfläche weg und die Karte nimmt keine Eingabe an (_unhandled_input, _process).
func preview_briefing() -> void:
	if not _ready_done or _photo or _briefing != null:
		return
	if not _preview.is_empty():
		_stop_preview()
	var screen := _new_briefing_screen()
	if screen == null:
		ui.toast("BRIEFING SCREEN NOT AVAILABLE – SEE THE CONSOLE", EditorTheme.COL_HOSTILE)
		return
	_briefing = CanvasLayer.new()
	_briefing.name = "BriefingPreview"
	_briefing.layer = BRIEFING_LAYER
	add_child(_briefing)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing.add_child(screen)   # vor setup: Musik und Sprecher spielen nur im Baum
	if screen.has_signal("accepted"):
		screen.connect("accepted", _on_briefing_accepted)
	if screen.has_signal("back"):
		screen.connect("back", close_briefing_preview)
	ui.visible = false
	# Tiefe Kopie: Der Schirm liest nur – aber eine Vorschau darf die Mission unter keinen Umständen verändern (etwa
	# eine gewählte Ausrüstung in den Trupp schreiben); die Änderung landete sonst ohne Rückgängig in der Datei
	screen.call("setup", data.duplicate(true), {"accept_text": "PLAY TEST ▶", "back_text": "CLOSE", "editor": true})


## Briefing-Vorschau schließen (CLOSE, ESC, Fenster schließen, PLAY TEST). Musik und Sprecher hält der Schirm selbst
## an, sobald er den Baum verlässt.
func close_briefing_preview() -> void:
	if _briefing == null:
		return
	if is_instance_valid(_briefing):
		_briefing.queue_free()
	_briefing = null
	if ui != null:
		ui.visible = true
	# Kam das Schließen aus einem Tastendruck (ESC im Schirm), ist die Taste damit verbraucht – sonst bräche sie danach
	# in der Karte noch Auswahl oder Werkzeug ab. Außerhalb der Eingabeverarbeitung bewirkt der Aufruf nichts.
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## PLAY TEST im Briefing: Vorschau zu, dann wie F5 – mit der Ausrüstung, die im Briefing gewählt wurde (MISSION
## LOADOUT = die Vorgaben, OWN LOADOUT = die eigene Wahl). Ohne Argument (älterer Schirm) = wie F5.
func _on_briefing_accepted(loadout: Array = []) -> void:
	close_briefing_preview()
	play_test(_clean_loadout(loadout))


## Ausrüstung aus dem Briefing als reine Daten: Listen von Waffen-Kennungen je Agent. Etwas anderes als Listen = keine
## Vorgabe (der Test nimmt dann die Ausrüstung der Mission, wie F5) – Session und main.gd prüfen den Rest.
static func _clean_loadout(raw: Array) -> Array:
	var out: Array = []
	for slot: Variant in raw:
		if not (slot is Array):
			return []
		var ids: Array = []
		for id: Variant in slot:
			ids.append(str(id))
		out.append(ids)
	return out


## Briefing-Schirm erzeugen (erst jetzt geladen, siehe BRIEFING_SCREEN) – null, wenn die Datei fehlt, nicht lädt oder
## kein Control mit setup() ist
func _new_briefing_screen() -> Control:
	if not ResourceLoader.exists(BRIEFING_SCREEN):
		push_warning("Missionseditor: %s fehlt – keine Briefing-Vorschau" % BRIEFING_SCREEN)
		return null
	var script := load(BRIEFING_SCREEN) as GDScript
	if script == null or not script.can_instantiate() \
			or not ClassDB.is_parent_class(script.get_instance_base_type(), &"Control"):
		push_warning("Missionseditor: %s lässt sich nicht als Control anlegen (Skriptfehler?)" % BRIEFING_SCREEN)
		return null
	var screen := script.new() as Control
	if screen != null and not screen.has_method("setup"):
		push_warning("Missionseditor: %s hat kein setup()" % BRIEFING_SCREEN)
		screen.free()   # nie im Baum gewesen
		return null
	return screen


## INTEL-FOTO (BRIEFING › „📷 FROM VIEW“ an den Bildfeldern): die Stadt so, wie die Editor-Kamera sie gerade sieht,
## als PNG in den Missionsbildern – für INTEL-Seiten und Zielakten. Ohne Editor-Zeichnung (_photo_hide): Oberfläche,
## Zeiger, Pinsel, Rahmen, Schilder, Ringe und Linien sind für die Aufnahme weg; die Leute der Mission bleiben stehen
## (editor_markers.photo_mode). Asynchron – Aufrufer warten: `var p: String = await editor.capture_view_image(name)`.
## Rückgabe: virtueller Pfad des Bildes ("res://missions/images/…"), "" bei Fehler.
func capture_view_image(base_name: String) -> String:
	if not _ready_done or _photo or _briefing != null or _render_viewport == null:
		return ""
	if not _preview.is_empty():
		_stop_preview()
	_photo = true
	var hidden := _photo_hide()
	# Gerendert wird erst im nächsten Bild – zwei Bilder abwarten, dann frame_post_draw: Danach liegt ein Bild OHNE
	# Zeichnung sicher fertig in der Textur (ein Bild früher stand der Zeiger manchmal noch drin)
	var tree := get_tree()
	for _i in 2:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return ""   # Szene gewechselt, während gewartet wurde
	# Der 3D-Viewport selbst (PixelViewport, sonst das Fenster): nur die Welt, ohne Oberfläche und Palettenfilter –
	# den Look eines Überwachungsfotos legt der Briefing-Schirm selbst darüber
	var shot: Image = null
	var texture := _render_viewport.get_texture()
	if texture != null:
		shot = texture.get_image()
	_photo_restore(hidden)
	_photo = false
	var saved := ""
	if shot != null and not shot.is_empty():
		var base := base_name.strip_edges()
		if base == "":
			base = "%s_intel" % MissionData.slug(String(data.get("title", "mission")))
		saved = TextureLoader.save_mission_image(_photo_frame(shot), base)
	if saved == "":
		ui.toast("PHOTO FAILED – THE IMAGE COULD NOT BE SAVED", EditorTheme.COL_HOSTILE)
		return ""
	_photo_flash()
	ui.toast("INTEL PHOTO SAVED: " + saved.get_file())
	return saved


## Was für die Aufnahme verschwindet: die ganze Oberfläche (Ebene 50: Tafeln, Meldungen, offene Fragen), Zeiger und
## Pinsel, Grundstücks- und Hausrahmen, Viertel- und Straßenfarben, Zutrittsumrisse, der Spinnen-Geist, die
## Gelände-Vorschau und die Zeichnung der Freiform-Werkzeuge (Straßen-/Hausgriffe, Spielfeldrahmen). Nur was gerade
## sichtbar ist, wird gemerkt – _photo_restore schaltet genau das wieder ein. Dinge mit APPEARS BY SCRIPT stehen im
## Editor halb durchsichtig da; im Foto sollen sie fest aussehen (oft ist genau so ein Ding das Ziel der Akte).
## {"nodes": [Knoten], "solid": [Knoten, deren Durchsichtigkeit zurück muss]}
func _photo_hide() -> Dictionary:
	var nodes: Array = []
	if ui != null and ui.visible:
		ui.visible = false
		nodes.append(ui)
	var parts: Array = [terrain_edit, _cursor, _label_anchor, _brush_ring, _brush_disc, _lot_box, _district_overlay,
		_street_overlay, _building_box, _selected_box, _selected_label, _access_box, _spider_ghost]
	for part_name: String in ["RoadToolOverlay", "HouseToolOverlay", "PlayFieldFrame", "PlayFieldShade"]:
		parts.append(get_node_or_null(part_name))
	for part: Variant in parts:
		if is_instance_valid(part) and part is Node3D and (part as Node3D).visible:
			(part as Node3D).visible = false
			nodes.append(part)
	var solid: Array = []
	for built: Dictionary in [_prop_nodes, _object_nodes]:
		for id: String in built:
			var entry: Dictionary = built[id]
			if bool(entry.get("ghost", false)) and is_instance_valid(entry.get("node")):
				_set_scripted_look(entry["node"], false)
				solid.append(entry["node"])
	if markers != null:
		markers.photo_mode(true)
	return {"nodes": nodes, "solid": solid}


func _photo_restore(hidden: Dictionary) -> void:
	if markers != null:
		markers.photo_mode(false)
	for node: Variant in hidden.get("nodes", []):
		if is_instance_valid(node):
			(node as Object).set("visible", true)
	for node: Variant in hidden.get("solid", []):
		_set_scripted_look(node, true)


## Aufnahme auf 16:9 um die Mitte zuschneiden und auf höchstens PHOTO_SIZE verkleinern (größer bringt im Briefing
## nichts und bläht nur die Mission auf). Ohne Alphakanal: Ein halbdurchsichtiger Pixel ließe später den Schirm durch.
static func _photo_frame(image: Image) -> Image:
	var shot := image
	if shot.is_compressed():
		shot.decompress()
	shot.convert(Image.FORMAT_RGB8)
	var w := shot.get_width()
	var h := shot.get_height()
	var cw := w
	var ch := roundi(float(w) / PHOTO_ASPECT)
	if ch > h:
		ch = h
		cw = roundi(float(h) * PHOTO_ASPECT)
	if cw != w or ch != h:
		shot = shot.get_region(Rect2i(floori((w - cw) / 2.0), floori((h - ch) / 2.0), cw, ch))
	if cw > PHOTO_SIZE.x:
		shot.resize(PHOTO_SIZE.x, PHOTO_SIZE.y, Image.INTERPOLATE_LANCZOS)
	return shot


## Kurzer heller Blitz nach der Aufnahme: das sichtbare „Klick“ – man weiß sofort, dass das Bild im Kasten ist
func _photo_flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = BRIEFING_LAYER - 1
	add_child(layer)
	var flash := ColorRect.new()
	flash.color = Color(1.0, 1.0, 1.0, 0.35)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(flash)
	var tween := layer.create_tween()
	tween.tween_property(flash, "color:a", 0.0, 0.3)
	tween.tween_callback(layer.queue_free)


## Alte Einstiege (Knöpfe, die es noch geben kann): Die SKRIPT-Tafel (editor_script_panel.gd) kann es besser – sie
## findet ein vorhandenes Intro, springt zur neuen Regel. Ohne Tafel bleibt der alte Weg.
func add_intro_rule() -> void:
	if ui.script_panel != null:
		ui.script_panel.add_intro()
		return
	edit("Intro cutscene rule", func() -> void:
		var scenes: Array = data["cutscenes"]
		if scenes.is_empty():
			var scene := MissionData.new_cutscene(MissionData.new_id(data))
			scene["name"] = "INTRO"
			scene["shots"].append(MissionData.new_shot(cam.pivot, cam.distance, cam.yaw, cam.pitch))
			scenes.append(scene)
		var rule := MissionData.new_rule(MissionData.new_id(data))
		rule["name"] = "INTRO"
		var action := MissionData.new_action(MissionData.ACT_CUTSCENE)
		action["cutscene"] = String(scenes[0]["id"])
		rule["do"] = [action]
		data["rules"].append(rule))
	ui.toast("RULE ADDED: WHEN MISSION STARTS THEN PLAY CUTSCENE")


func add_rule_for_zone(zone_id: String) -> void:
	if ui.script_panel != null:
		ui.script_panel.add_zone_rule(zone_id, "message")
		return
	edit("Zone rule", func() -> void:
		var rule := MissionData.new_rule(MissionData.new_id(data))
		rule["name"] = "ENTER " + MissionData.zone_name(data, zone_id)
		var cond := MissionData.new_condition(MissionData.COND_IN_ZONE)
		cond["zone"] = zone_id
		rule["when"] = [cond]
		var action := MissionData.new_action(MissionData.ACT_MESSAGE)
		action["text"] = "AGENT IN " + MissionData.zone_name(data, zone_id)
		rule["do"] = [action]
		data["rules"].append(rule))
	ui._tabs.current_tab = 2
	ui.toast("RULE ADDED – EDIT IT IN THE SCRIPT TAB")


# ==============================================================================
#  ORIGINAL-OBJEKTE (swars_objects.gd, erzeugt von der Asset-Pipeline)
# ==============================================================================

func assets_available() -> bool:
	return not SwarsObjects.catalog().is_empty()


func search_assets(query: String, limit: int) -> Array:
	return SwarsObjects.search(query, limit)


func asset_thumbnail(id: String) -> Texture2D:
	return SwarsObjects.thumbnail(id)


func asset_info(id: String) -> Dictionary:
	return SwarsObjects.entry(id)


## ▶ PREVIEW einer MOVE OBJECT-Aktion (Regel rule_id, Aktion index): den Editor-Knoten des Objekts zum Ziel fahren,
## kurz halten, zurückfahren – nur die Ansicht, die Daten bleiben unberührt; am Ende stellt _sync_city den Knoten aus
## den Daten wieder hin. BACK TO START zeigt die Rückfahrt von dem Ziel, das eine andere MOVE OBJECT-Aktion desselben
## Objekts setzt (sonst gibt es nichts zu zeigen).
func preview_object_move(rule_id: String, index: int) -> void:
	var action := pose_action({"id": rule_id, "index": index})
	if action.is_empty():
		ui.toast("THIS MOVE NO LONGER EXISTS", EditorTheme.COL_NEUTRAL)
		return
	var id := String(action.get("object", ""))
	var have: Dictionary = _object_nodes.get(id, {})
	if have.is_empty() or not is_instance_valid(have.get("node")):
		if MissionData.object_list_of(data, id) == "props":
			ui.toast("ONLY ORIGINAL OBJECTS CAN MOVE – FURNITURE STAYS PUT", EditorTheme.COL_HOSTILE)
		else:
			ui.toast("CHOOSE THE OBJECT TO MOVE FIRST", EditorTheme.COL_NEUTRAL)
		return
	var node: Node3D = have["node"]
	var obj := _city_find("objects", id)
	var home := MissionData.v3(obj.get("pos"))
	var yaw := float(obj.get("yaw", 0.0))
	var away := action
	if bool(action.get("back", false)):
		away = {}
		for rule: Dictionary in data["rules"]:
			for other: Dictionary in rule.get("do", []):
				if String(other.get("do", "")) == MissionData.ACT_MOVE_OBJECT and String(other.get("object", "")) == id \
						and not bool(other.get("back", false)):
					away = other
					break
			if not away.is_empty():
				break
		if away.is_empty():
			ui.toast("BACK TO START – NO OTHER MOVE OF %s TO COME BACK FROM" % id, EditorTheme.COL_NEUTRAL)
			return
	var far := home + MissionData.v3(away.get("offset"))
	var far_yaw := yaw + float(away.get("turn", 0.0))
	var seconds := maxf(float(action.get("seconds", 2.0)), 0.25)   # 0 s = Sprung: kurz zeigen, sonst sähe man nichts
	var linear := String(action.get("ease", MissionData.EASE_SMOOTH)) == MissionData.EASE_LINEAR
	_end_object_preview()
	# k = 0 am Platz, 1 am Ziel; Hinfahrt der Aktion zuerst (BACK: vom Ziel zum Platz), dann zurück zum Ausgang
	var apply := func(k: float) -> void:
		if is_instance_valid(node):
			node.global_position = home.lerp(far, k)
			node.rotation = Vector3(0.0, deg_to_rad(lerpf(yaw, far_yaw, k)), 0.0)
	# Hinfahrt, halten, zurück. BACK: erst am fremden Ziel zeigen, dann die Rückfahrt an den Platz – dort endet sie.
	var legs: Array = [[1.0, 0.0]] if bool(action.get("back", false)) else [[0.0, 1.0], [1.0, 0.0]]
	var tween := create_tween()
	_move_tween = tween
	if bool(action.get("back", false)):
		apply.call(1.0)
		tween.tween_interval(MOVE_PREVIEW_HOLD)
	for i in legs.size():
		var leg: Array = legs[i]
		var step := tween.tween_method(apply, float(leg[0]), float(leg[1]), seconds)
		if linear:
			step.set_trans(Tween.TRANS_LINEAR)
		else:
			step.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if i < legs.size() - 1:
			tween.tween_interval(MOVE_PREVIEW_HOLD)
	tween.tween_callback(_object_preview_done.bind(tween))
	ui.toast("PREVIEW: %s %s IN %.1f S" % [MissionData.object_ref(data, id).to_upper(),
		"MOVES BACK" if bool(action.get("back", false)) else "MOVES", seconds])


## Vorschau der Objektbewegung abbrechen (eine neue ersetzt sie): Knoten wieder aus den Daten stellen
func _end_object_preview() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	_sync_city()


## Vorschau zu Ende gelaufen (Rückruf des Tweens selbst – den nicht aus seinem eigenen Rückruf heraus töten)
func _object_preview_done(tween: Tween) -> void:
	if _move_tween != tween:
		return   # schon beendet oder von einer neueren ersetzt – _sync_city würde die neuere sonst abbrechen
	_move_tween = null
	_sync_city()


# ==============================================================================
#  DATEI, TESTSPIEL
# ==============================================================================

func _store_camera() -> void:
	data["editor"]["camera"] = {"pivot": MissionData.arr3(cam.pivot), "yaw": cam.yaw, "pitch": cam.pitch, "distance": cam.distance}


func _needs_save_as() -> bool:
	# Im Export ist die mitgelieferte Karte im Paket schreibgeschützt.
	return path == "" or (not OS.has_feature("editor") and path.begins_with("res://"))


func save() -> bool:
	if _needs_save_as():
		ui.save_as_dialog()
		return false
	_store_camera()
	var err := MissionData.save_file(data, path)
	if err != OK:
		ui.toast("SAVE FAILED (%s)" % error_string(err), EditorTheme.COL_HOSTILE)
		return false
	dirty = false
	_drop_autosave()                       # gespeichert – die Sicherungskopie ist überholt
	Session.remember_editor_mission(path)  # Menü -> MISSION EDITOR öffnet diese Datei wieder
	ui.refresh_top()
	ui.toast("SAVED  " + path.get_file())
	return true


## Unter neuem Namen speichern (SAVE-AS-Dialog). Liefert das Ergebnis von save().
func save_as(new_path: String) -> bool:
	var previous := path
	path = new_path
	var ok := save()
	if not ok:
		path = previous
	elif previous != new_path:
		_remove_snapshot(_autosave_path(previous))
	ui.data_changed(false)
	return ok


## Speichern und dann next – ohne Dateinamen erst der SAVE-AS-Dialog, der next nach dem Speichern ruft.
## next läuft nur, wenn wirklich gespeichert wurde.
func save_then(next: Callable) -> void:
	if _needs_save_as():
		ui.save_as_dialog(next)
		return
	if save() and next.is_valid():
		next.call()


## Ungespeicherte Arbeit vor NEU / ÖFFNEN / MENÜ: SAVE FIRST (dann weiter) oder DISCARD – nie stumm verwerfen
func _ask_unsaved(title: String, go: Callable) -> void:
	if not dirty:
		go.call()
		return
	var save_first := func() -> void: save_then(go)
	var discard := func() -> void:
		_drop_autosave()   # bewusst verworfen: beim nächsten Start nicht zur Wiederherstellung anbieten
		go.call()
	ui.choice(title, "You have unsaved changes.", [
		{"text": "SAVE FIRST", "call": save_first},
		{"text": "DISCARD CHANGES", "call": discard, "color": EditorTheme.COL_HOSTILE}])


## NEU (Strg+N): erst fragen, womit die Karte beginnt – leeres Gelände (Straßen und Häuser selbst zeichnen) oder die
## generierte Stadt (new_map_dialog.gd)
func new_mission() -> void:
	var go := func() -> void:
		ui.new_map_dialog(func(kind: String, style: String) -> void: _start_new(kind, style))
	_ask_unsaved("NEW MISSION", go)


func _start_new(kind: String, style: String) -> void:
	var fresh := _freeform_mission(style) if kind == "empty" else MissionData.new_mission()
	# Andere Stadt als die gebaute (Kartenart, Blöcke, Straßen ODER Hügel): neu bauen – sonst blieben alte Hügel stehen
	if _block_snapshot(fresh) != _built_blocks:
		ui.busy("NEW MISSION – " + ("PREPARING EMPTY GROUND" if kind == "empty" else "BUILDING CITY"))
		Session.open_editor(get_tree(), "", fresh, false)
		return
	_end_modes()
	data = fresh
	path = ""
	_clear_history()
	selection = {}
	_after_history("NEW MISSION")
	dirty = false
	ui.refresh_top()
	if city_live != null:
		open_city_mode("roads")
		ui.toast("CITY (9) → ROADS (K): CLICK TO START YOUR FIRST STREET")


func open_mission(new_path: String) -> void:
	var go := func() -> void:
		var loaded := MissionData.load_file(new_path)
		if loaded.is_empty():
			ui.toast("COULD NOT READ " + new_path.get_file(), EditorTheme.COL_HOSTILE)
			return
		if _block_snapshot(loaded) != _built_blocks:
			ui.busy("OPENING " + new_path.get_file())
			Session.open_editor(get_tree(), new_path)
			return
		_end_modes()
		data = loaded
		path = new_path
		Session.remember_editor_mission(path)
		_clear_history()
		selection = {}
		_after_history("OPENED " + new_path.get_file())
		dirty = false
		ui.refresh_top()
		var saved: Variant = data["editor"].get("camera", {})
		if saved is Dictionary and not (saved as Dictionary).is_empty():
			cam.focus(MissionData.v3(saved.get("pivot")), float(saved.get("distance", 90.0)))
		_offer_autosave.call_deferred(false)
	_ask_unsaved("OPEN MISSION", go)


## Laufende Modi beenden, bevor eine andere Mission die Daten ersetzt (sie zeigten sonst auf Verschwundenes)
func _end_modes() -> void:
	stop_script_pick(false)
	if access_pick != "":
		stop_access_pick()
	if tool == "patrol":
		set_tool("select")


## TEST SPIELEN (F5): Ohne Dateinamen erst SAVE AS (kein erfundener Name, der dann im Spielmenü auftaucht).
## Kennt die Prüfung Fehler, erst fragen – der Test liefe sonst in eine Mission, die nie zu gewinnen ist.
## loadout: Ausrüstung je Agent aus der Briefing-Vorschau (4 Listen von Waffen-Kennungen) – leer = wie in der Mission
## gesetzt (F5). Sie geht durch SAVE AS und die Fehlerfrage mit, sonst spielte der Test mit anderen Waffen als gewählt.
func play_test(loadout: Array = []) -> void:
	if _needs_save_as():
		ui.save_as_dialog(func() -> void: play_test(loadout), "SAVE & PLAY")
		return
	var problems: Array = []
	if ui.script_panel != null:
		problems = ui.script_panel.error_texts()
	else:
		problems = MissionData.validate(data)
	if problems.is_empty():
		_launch_test(loadout)
		return
	var n := problems.size()
	var lines := PackedStringArray()
	for i in mini(n, 5):
		lines.append(String(problems[i]))
	var text := "\n".join(lines) + ("\n…" if n > 5 else "")
	ui.choice("MISSION HAS %d PROBLEM%s" % [n, "S" if n != 1 else ""], text, [
		{"text": "FIX FIRST", "call": func() -> void: ui.show_script(true)},
		{"text": "PLAY ANYWAY", "call": func() -> void: _launch_test(loadout), "color": EditorTheme.COL_NEUTRAL}])


func _launch_test(loadout: Array = []) -> void:
	if not save():
		return
	_store_state("test")   # Rückgängig, Werkzeug und Auswahl sind nach der Rückkehr (ESC im Spiel) wieder da
	ui.busy("STARTING MISSION")
	# Die gewählte Ausrüstung schreibt main.gd vor dem Aufbau in den Trupp (Kopie – die Datei bleibt, wie sie ist)
	Session.play_mission(get_tree(), path, true, loadout)


func quit_to_menu() -> void:
	_ask_unsaved("LEAVE EDITOR", func() -> void: Session.main_menu(get_tree()))


func toggle_labels() -> void:
	markers.show_labels = not markers.show_labels
	markers._apply_highlight()
	ui.set_view_check("labels", markers.show_labels)


## Hellere Arbeitsbeleuchtung (die Stadt ist nachts sehr dunkel)
func toggle_light() -> void:
	if _light == null:
		_light = DirectionalLight3D.new()
		_light.name = "EditorLight"
		_light.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
		_light.light_energy = 0.9
		_light.light_color = Color(0.85, 0.9, 1.0)
		_light.shadow_enabled = false
		add_child(_light)
		_light_saved = {"ambient": environment.ambient_light_energy, "exposure": environment.tonemap_exposure}
		environment.ambient_light_energy = float(_light_saved["ambient"]) * 2.5 + 0.3
		environment.tonemap_exposure = float(_light_saved["exposure"]) * 1.25
		ui.set_view_check("light", true)
	else:
		_light.queue_free()
		_light = null
		environment.ambient_light_energy = float(_light_saved.get("ambient", environment.ambient_light_energy))
		environment.tonemap_exposure = float(_light_saved.get("exposure", environment.tonemap_exposure))
		ui.set_view_check("light", false)


# ==============================================================================
#  EINGABE
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not _ready_done or _photo:
		return   # INTEL-FOTO: zwei, drei Bilder lang gehört nichts der Karte (kein Klick ins halb versteckte Bild)
	if _briefing != null:
		# Briefing-Vorschau: Tastatur und Maus gehören dem Schirm. ESC, die er nicht selbst verbraucht hat, schließt ihn –
		# sonst landete sie bei der Karte (Auswahl weg, Werkzeug beendet), die man gar nicht sieht.
		var key := event as InputEventKey
		if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_briefing_preview()
		get_viewport().set_input_as_handled()
		return
	if not _preview.is_empty():
		var stop: bool = event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.keycode == KEY_SPACE)
		stop = stop or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
		if stop:
			_stop_preview()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		_key(event as InputEventKey)
		return
	if ui.dialog_open():
		return
	# Beim Ziehen oder Greifen darf der Zeiger über die Tafeln wandern, ohne dass Bewegung/Loslassen verloren gehen
	var holding := bool(_press.get("dragging", false)) or bool(_press.get("panning", false)) \
		or bool(_press.get("city_tool", false))   # Hausgröße aufziehen, Griff ziehen: Loslassen über einer Tafel zählt
	if event is InputEventMouse and ui.over_ui((event as InputEventMouse).position) and not holding:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		# Klick in die Welt nimmt Textfeldern den Fokus: Form.line übernimmt den Wert (focus_exited), und WASD, R
		# und die Werkzeugtasten gehören wieder der Karte statt dem Feld
		get_viewport().gui_release_focus()
		if _wheel_resize(event as InputEventMouseButton):
			get_viewport().set_input_as_handled()
			return
	# Offener Straßenstrich: ALT + Linksklick ist „Punkt ohne Einrasten“, nicht Kreisen der Kamera
	var ct := city_tool()
	var tool_first: bool = ct != null and bool(ct.call("busy")) and event is InputEventMouseButton \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if not tool_first and cam.handle_input(event):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_press(mb.position)
			else:
				_on_release(mb.position, mb.shift_pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			_right_click(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse = mm.position
		_on_motion(mm.position)


## Kurzer Rechtsklick (nicht gekreist): je Werkzeug entfernen/zurücksetzen/fertig – sonst Abbruch
func _right_click(screen: Vector2) -> void:
	if not _script_pick.is_empty():
		stop_script_pick(bool(_script_pick.get("multi", false)))   # mehrere: Rechtsklick = fertig
		return
	if access_pick != "":
		stop_access_pick()
		return
	if orders_tool != null and orders_tool.picking():
		orders_tool.stop_pick()   # Rechtsklick = fertig mit dem Punkteklicken (wie bei den Wegpunkten)
		return
	var ct := city_tool()
	if ct != null and bool(ct.call("right_click", screen, world.pick_ground(cam.camera, screen), _mods())):
		return   # Strich fertig, Punkt/Straße/Haus gelöscht
	match tool:
		"city":
			_city_click(world.pick(cam.camera, screen), true)
		"patrol":
			finish_patrol()
		"props", "assets":
			# Rechtsklick entfernt das Stück unter dem Zeiger; nur ins Leere beendet er das Werkzeug
			if not _remove_under(screen):
				_cancel()
		_:
			_cancel()


## STRG + Mausrad: Pinselgröße (Gelände, Gras/Wasser, Zone) statt Zoom. Die [ ]-Tasten liegen auf deutschen
## Tastaturen hinter AltGr – und AltGr kommt als Strg+Alt an.
func _wheel_resize(mb: InputEventMouseButton) -> bool:
	if not mb.ctrl_pressed:
		return false
	if mb.button_index != MOUSE_BUTTON_WHEEL_UP and mb.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return false
	return _scale_brush(1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)


## Pinsel des aktiven Werkzeugs vergrößern/verkleinern; false = dieses Werkzeug hat keine Pinselgröße
func _scale_brush(factor: float) -> bool:
	var ct := city_tool()
	if ct != null and bool(ct.call("scale_brush", factor)):
		ui.refresh_tool()   # HOUSES: Etagen des gewählten Hauses bzw. des Pinsels
		return true
	if terrain_mode():
		brush["terrain_radius"] = clampf(float(brush.get("terrain_radius", 20.0)) * factor, 6.0, 200.0)
	elif paint_mode():
		brush["paint_radius"] = clampf(float(brush.get("paint_radius", 6.0)) * factor, 1.0, 60.0)
	elif tool == "zone":
		brush["zone_radius"] = clampf(float(brush.get("zone_radius", 6.0)) * factor, 1.0, 120.0)
	else:
		return false
	ui.refresh_tool()
	return true


func _on_press(screen: Vector2) -> void:
	if not _script_pick.is_empty() or (orders_tool != null and orders_tool.picking()):
		# Skript-Auswahl / Punkteklicken der Befehle: nur Klicks (und Greifen im SELECT) – kein Ziehen von Markern, kein Malen
		_press = {"screen": screen, "sel": {}, "dragging": false, "panning": false}
		return
	# Freie Karte, CITY › ROADS/HOUSES: das Werkzeug zuerst (Punkt setzen, Haus setzen, Griff greifen)
	var ct := city_tool()
	if ct != null and access_pick == "" \
			and bool(ct.call("press", screen, world.pick_ground(cam.camera, screen), _mods())):
		_press = {"screen": screen, "sel": {}, "dragging": false, "panning": false, "city_tool": true}
		return
	# Je Werkzeug den Marker suchen, den ein Ziehen verschiebt – sonst legte Ziehen in ENEMY/WEAPON … beim Loslassen
	# einen ZWEITEN an, statt den ersten zu bewegen
	var sel := {}
	match tool:
		"select", "camera":
			sel = markers.pick(cam.camera, screen, [], false)
		"patrol":
			sel = markers.pick(cam.camera, screen, ["waypoint"], false)
		"enemy", "person":
			sel = markers.pick(cam.camera, screen, ["unit"], false)
		"spider":
			sel = markers.pick(cam.camera, screen, ["unit"], true)   # auch der Körper einer Spinne greift sie
		"weapon":
			sel = markers.pick(cam.camera, screen, ["item"], false)
		"zone":
			sel = markers.pick(cam.camera, screen, ["zone"], false)
		"agent":
			sel = markers.pick(cam.camera, screen, ["agent"], false)
		"props":
			if not bool(brush.get("prop_erase", false)):
				sel = markers.pick(cam.camera, screen, ["prop", "object"], false)
		"assets":
			sel = markers.pick(cam.camera, screen, ["object"], false)
	_press = {"screen": screen, "sel": sel, "dragging": false, "panning": false}
	if terrain_mode():
		_start_stroke(screen)
		return
	if paint_mode():
		_start_paint(screen)
		return
	if tool == "city" and String(brush.get("city_mode", "")) == "district":
		_painting = true
		_city_click(world.pick(cam.camera, screen), false)


func _on_release(screen: Vector2, shift: bool) -> void:
	var was := _press
	_press = {}
	if bool(was.get("panning", false)):
		cam.end_grab()
		return   # gegriffen, nicht geklickt: keine Abwahl, kein Haus auswählen
	if bool(was.get("city_tool", false)):
		var ct := city_tool()
		if ct != null:
			ct.call("release", screen, world.pick_ground(cam.camera, screen), _mods())
		return
	if not _stroke.is_empty():
		_end_stroke()
		return
	if _paint_stroke:
		_end_paint()
		return
	if _painting:
		_painting = false
		return
	if was.is_empty():
		return
	if bool(was.get("dragging", false)):
		ui.data_changed(true)
		return
	_click(screen, shift)


func _on_motion(screen: Vector2) -> void:
	if _painting:
		_city_click(world.pick(cam.camera, screen), false, true)
		return
	var ct := city_tool()
	if ct != null and access_pick == "" and _script_pick.is_empty() and not bool(_press.get("panning", false)) \
			and bool(ct.call("motion", screen, world.pick_ground(cam.camera, screen), _mods())):
		return   # Strich, Griff oder Hausgeist gehört dem Werkzeug
	if not _press.is_empty():
		var sel: Dictionary = _press["sel"]
		if not sel.is_empty() and sel.get("type", "") != "shot" and sel.get("type", "") != "block":
			if not bool(_press["dragging"]) and screen.distance_to(_press["screen"]) > DRAG_PX:
				_press["dragging"] = true
				_push_undo("Move")
				_last_label = ""
				if selection_key(selection) != selection_key(sel):
					selection = _stamp_pose(sel)
					markers.set_highlight(selection, hover)
			if bool(_press["dragging"]):
				if sel.get("type", "") == "pose":
					_drag_pose(sel, screen)
				else:
					_drag_to(sel, world.pick(cam.camera, screen))
				return
		elif sel.is_empty() and tool == "select" and not bool(_press.get("panning", false)) \
				and screen.distance_to(_press["screen"]) > DRAG_PX:
			# SELECT: links ziehen auf leerem Boden greift die Stadt (wie die mittlere Taste) – die Kamera nimmt ab
			# jetzt die Bewegungen, das Loslassen gilt nicht als Klick
			cam.start_grab(_press["screen"])
			_press["panning"] = true
			return
	if tool == "city" and String(brush.get("city_mode", "")) == "streets":
		var hit := world.pick(cam.camera, screen)
		var segment := StreetLayout.segment_at(hit["pos"]) if not hit.is_empty() else ""
		if segment != _street_hover:
			_street_hover = segment
			_update_street_overlay()
	# Skript-Auswahl: nur die Arten hervorheben, die angeklickt werden können
	var kinds: Array = _script_pick.get("kinds", []) if not _script_pick.is_empty() else []
	var over := markers.pick(cam.camera, screen, kinds)
	if EditorMarkers.selection_key(over) != EditorMarkers.selection_key(hover):
		hover = over
		markers.set_highlight(selection, hover)
	# Den Fassaden-Umriss der Platzierungswerkzeuge setzt _update_cursor (braucht den Treffer ohnehin je Bild)
	if _facade_tool() and access_pick == "" and _script_pick.is_empty():
		return
	# Haus unter dem Zeiger umrahmen: zeigt, dass ein Klick es auswählt (und seine Etagen öffnet)
	var building = null
	if _script_pick.is_empty() and (access_pick != "" or (tool == "select" and over.is_empty())) \
			and not ui.over_ui(screen):
		building = world.pick_building(cam.camera, screen)
	if building != _hover_building:
		_hover_building = building
		_draw_building_box(building)


static func selection_key(sel: Dictionary) -> String:
	return EditorMarkers.selection_key(sel)


func _key(key: InputEventKey) -> void:
	if not key.pressed or key.echo and key.keycode != KEY_Z and key.keycode != KEY_Y:
		return
	if key.keycode == KEY_F1:
		ui.help_dialog()   # schaltet um: F1 öffnet und schließt die Hilfe, auch über anderen Dialogen
		get_viewport().set_input_as_handled()
		return
	if ui.typing():
		return
	# Offener Dialog (Vorhang): auch die Strg-Kürzel bleiben gesperrt – sonst nähme Strg+Z hinter einer offenen Frage
	# still etwas zurück, oder Strg+O/N ersetzte die Frage durch einen anderen Dialog
	if ui.dialog_open():
		if key.keycode == KEY_ESCAPE:
			ui.close_dialog()
		get_viewport().set_input_as_handled()
		return
	# Freie Karte, CITY › ROADS/HOUSES: das Werkzeug zuerst – VOR Strg-Kürzeln, Pinselgröße, Werkzeugtasten und Entf.
	# Mitten im Straßenstrich ist Rücktaste „letzter Punkt weg“, Strg+Z ebenso, und eine „3“ wechselt kein Werkzeug.
	var ct := city_tool()
	if ct != null and bool(ct.call("key", key)):
		get_viewport().set_input_as_handled()
		return
	var ctrl := key.ctrl_pressed or key.meta_pressed
	if ctrl:
		match key.keycode:
			KEY_S:
				if key.shift_pressed:
					ui.save_as_dialog()
				else:
					save()
			KEY_O:
				ui.open_dialog()
			KEY_N:
				new_mission()
			KEY_Z:
				if key.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_D:
				duplicate_selection()
		get_viewport().set_input_as_handled()
		return
	# Pinselgröße: [ ] – und dieselben Tasten nach Lage (physical_keycode), auf QWERTZ also Ü und +
	var smaller := key.keycode == KEY_BRACKETLEFT or key.physical_keycode == KEY_BRACKETLEFT
	var bigger := key.keycode == KEY_BRACKETRIGHT or key.physical_keycode == KEY_BRACKETRIGHT
	if (smaller or bigger) and _scale_brush(0.8 if smaller else 1.25):
		return
	# K = Straßen zeichnen, H = Häuser setzen (freie Karte; sonst ein Hinweis, wie man zu einer kommt)
	if key.keycode == KEY_K or key.keycode == KEY_H:
		open_city_mode("roads" if key.keycode == KEY_K else "houses")
		return
	# U = Keller, Kellereingänge, Tunnel, versiegelte Türen · Y = Brücken (beide Kartenarten; Strg+Y bleibt REDO, oben)
	if key.keycode == KEY_U or key.keycode == KEY_Y:
		open_city_mode("underground" if key.keycode == KEY_U else "bridges")
		return
	for t: Dictionary in EditorUI.TOOLS:
		if OS.get_keycode_string(key.keycode) == String(t["key"]):
			set_tool(String(t["id"]))
			return
	match key.keycode:
		KEY_ESCAPE:
			_cancel()
		KEY_DELETE, KEY_BACKSPACE:
			# Ein Zahlen-/Textfeld behält nach Enter den Fokus, tippt aber nicht mehr (typing() = false, damit WASD
			# wieder geht) – Rücktaste/Entf meinen dort den Text, nie „das gewählte Ding löschen“
			if not (get_viewport().gui_get_focus_owner() is LineEdit):
				delete_selection()
		KEY_F:
			focus_selection()
		KEY_T:
			cam.top_view()
		KEY_G:
			cam.game_view()
		KEY_L:
			toggle_labels()
		KEY_R:
			_rotate(-ROTATE_STEP if key.shift_pressed else ROTATE_STEP)
		KEY_PAGEUP:
			_step_level(1)
		KEY_PAGEDOWN:
			_step_level(-1)
		KEY_HOME:
			close_building()
		KEY_C:
			if tool == "camera":
				var scene_id := String(brush.get("cutscene", ""))
				if scene_id == "":
					edit("New cutscene", func() -> void:
						var scene := MissionData.new_cutscene(MissionData.new_id(data))
						data["cutscenes"].append(scene)
						brush["cutscene"] = scene["id"])
					scene_id = String(brush["cutscene"])
				add_shot_from_view(scene_id)
		KEY_ENTER, KEY_KP_ENTER:
			if not _script_pick.is_empty():
				if bool(_script_pick.get("multi", false)):
					stop_script_pick(true)
			elif orders_tool != null and orders_tool.picking():
				orders_tool.stop_pick()
			elif tool == "patrol":
				finish_patrol()
		KEY_F5:
			# F5 startet sofort (schnelle Prüfschleife); UMSCHALT+F5 zeigt erst das Briefing – ACCEPT startet dann den Test
			if key.shift_pressed:
				preview_briefing()
			else:
				play_test()
		KEY_F6:
			rebuild_city()


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(delta: float) -> void:
	_frames += 1
	if not _ready_done:
		return
	cam.keys_enabled = not ui.typing() and _preview.is_empty() and not ui.dialog_open() and _briefing == null and not _photo
	_adapt_fog()
	if _photo:
		return   # INTEL-FOTO: Zeiger, Pinsel und Werkzeug-Zeichnung blieben sonst nicht versteckt (_update_cursor je Bild)
	if not _preview.is_empty():
		_update_preview(delta)
		return
	if not _stroke.is_empty():
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var p := terrain_edit.pick(cam.camera, _mouse)
			if p != Vector3.INF:
				_stroke_dab(p, delta)
		else:
			_end_stroke()   # losgelassen außerhalb des Fensters
	if _paint_stroke:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_paint_dab(_mouse)
			_paint_wait -= delta
			if _paint_wait <= 0.0:
				_flush_paint()
		else:
			_end_paint()
	var ct := city_tool()
	if ct != null:
		ct.call("process", delta)   # gedrosselte Vorschau und Griff-Neubau nachholen, Überlagerung nachführen
	_update_cursor()


## Nebel mit dem Abstand dünner machen: Das Spiel sieht die Stadt aus 12–70 m, der Editor bis aus 1 km – mit der
## Nebeldichte des Spiels (0,008) läge schon ab 300 m alles im Dunst.
func _adapt_fog() -> void:
	var factor := clampf(55.0 / maxf(cam.distance, 1.0), 0.02, 1.0)
	environment.fog_density = _fog_density * factor
	environment.volumetric_fog_enabled = cam.distance < 180.0
	environment.volumetric_fog_density = _volumetric_density * factor


## Pinselkreis des Geländes: dünner Ring in Pinselgröße auf der Vorschaufläche, Beschriftung mit Höhe und Modus am
## Rand. Liefert den Punkt unter dem Zeiger (INF = keiner).
func _terrain_cursor(busy: bool) -> Vector3:
	var p := terrain_edit.pick(cam.camera, _mouse)
	if p == Vector3.INF or busy:
		return Vector3.INF
	var radius := float(brush.get("terrain_radius", 20.0))
	var color := Color(0.6, 1.0, 0.7)
	var center := p + Vector3(0.0, EditorTerrain.PREVIEW_LIFT, 0.0)
	_show_brush(center, radius, color)
	var mode := String(brush.get("terrain_mode", "raise")).to_upper()
	_show_edge_label(center, radius, "%s  R %d M\nHEIGHT %.1f M" % [mode, roundi(radius), p.y], color)
	return p


## Pinselring in echter Größe: Die Linienstärke hängt am Kameraabstand (bleibt ein paar Pixel dünn), nicht am
## Radius – früher wurde ein kleiner Ring hochskaliert und bei 45 m zu einem 11 m dicken Wulst über der Stadt.
func _show_brush(center: Vector3, radius: float, color: Color) -> void:
	var w := minf(clampf(cam.distance * 0.003, 0.12, 1.2), radius * 0.3)
	if _brush_r <= 0.0 or absf(radius - _brush_r) > _brush_r * 0.05 or absf(w - _brush_w) > _brush_w * 0.05:
		_brush_r = radius
		_brush_w = w
		var torus := _brush_ring.mesh as TorusMesh
		torus.inner_radius = maxf(radius - w, 0.01)
		torus.outer_radius = radius + w
		var disc := _brush_disc.mesh as CylinderMesh
		disc.top_radius = radius
		disc.bottom_radius = radius
	_brush_ring.global_position = center
	_brush_disc.global_position = center
	_brush_ring.visible = true
	_brush_disc.visible = true
	(_brush_ring.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.55)
	(_brush_disc.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.1)


## Beschriftung am Ringrand auf der rechten Bildseite (nicht in der Mitte, dort stehen die Beschriftungen der Mission)
func _show_edge_label(center: Vector3, radius: float, text: String, color: Color) -> void:
	var side := cam.camera.global_transform.basis.x
	side.y = 0.0
	side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
	_show_label(center + side * (radius + _brush_w * 2.0 + 0.3), text, color, 0.6, HORIZONTAL_ALIGNMENT_LEFT)


## Zeiger-Beschriftung (ungedreht) über pos anzeigen
func _show_label(pos: Vector3, text: String, color: Color, lift := 2.3,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	_label_anchor.visible = true
	_label_anchor.global_position = pos + Vector3(0.0, lift, 0.0)
	if _cursor_label.text != text:
		_cursor_label.text = text
	_cursor_label.modulate = color
	_cursor_label.horizontal_alignment = align


func _draw_building_box(entry) -> void:
	if _building_box == null:
		_building_box = MeshInstance3D.new()
		_building_box.name = "BuildingHover"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(EditorTheme.COL_CYAN, 0.5)
		mat.disable_fog = true
		mat.no_depth_test = true
		mat.render_priority = 9
		_building_box.material_override = mat
		_building_box.mesh = ImmediateMesh.new()
		_building_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_building_box)
	var mesh := _building_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if entry == null or not is_instance_valid(entry.body):
		return
	# Zutritt vergeben: Gold = Klick gibt Zutritt, Rot = Klick nimmt ihn weg. Sonst Cyan, halb durchsichtig – und
	# nie über dem gewählten Haus (das hat seinen eigenen weißen Rahmen).
	var color := Color(EditorTheme.COL_CYAN, 0.5)
	if access_pick != "":
		var unit := MissionData.find(data, "units", access_pick)
		var removing := not unit.is_empty() and _access_index(unit, entry) >= 0
		color = Color(EditorTheme.COL_HOSTILE, 0.95) if removing else Color(COL_ACCESS, 0.95)
	elif entry == selected_building:
		return
	(_building_box.material_override as StandardMaterial3D).albedo_color = color
	var c: Vector3 = entry.body.global_position
	var h: Vector3 = entry.size / 2.0
	var corners: Array[Vector3] = []
	for y: float in [-h.y, h.y]:
		for x: float in [-h.x, h.x]:
			for z: float in [-h.z, h.z]:
				corners.append(c + Vector3(x, y, z))
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for pair: Array in [[0, 1], [1, 3], [3, 2], [2, 0], [4, 5], [5, 7], [7, 6], [6, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		mesh.surface_add_vertex(corners[pair[0]])
		mesh.surface_add_vertex(corners[pair[1]])
	mesh.surface_end()


# ==============================================================================
#  ZUTRITT ZU GEBÄUDEN (unit "access": Mitte der Grundfläche je Haus)
# ==============================================================================

## Haus zu einem gespeicherten Zutrittseintrag – null, wenn dort keins (mehr) steht. [x, z] = Lage (Rasterstadt);
## {"house": id, "at": [x, z]} = Haus einer freien Karte über seine Kennung (es darf mit seiner Straße wandern),
## die Lage nur als Rückfall.
func access_building(anchor: Variant):
	if anchor is Dictionary:
		var id := String((anchor as Dictionary).get("house", ""))
		if id != "" and city_live != null:
			var entry = city_live.house_entry(id)
			if entry != null:
				return entry
		anchor = (anchor as Dictionary).get("at", [])
	if not (anchor is Array) or (anchor as Array).size() < 2:
		return null
	return world.building_at(Vector3(float(anchor[0]), 0.0, float(anchor[1])))


static func access_anchor(entry) -> Array:
	var c: Vector3 = entry.body.global_position
	return [snappedf(c.x, 0.1), snappedf(c.z, 0.1)]


## Zutrittseintrag für ein Haus: Häuser freier Karten über ihre Kennung ({"house", "at"}), sonst die Lage [x, z]
func access_ref(entry) -> Variant:
	var id := EditorCityLive.house_id_of(entry)
	if id != "" and city_live != null:
		return {"house": id, "at": access_anchor(entry)}
	return access_anchor(entry)


## Index des Hauses in der Zutrittsliste der Person (-1 = nicht drin)
func _access_index(unit: Dictionary, entry) -> int:
	var list: Array = unit.get("access", [])
	for i in list.size():
		if access_building(list[i]) == entry:
			return i
	return -1


func start_access_pick(unit_id: String) -> void:
	stop_script_pick(false)
	access_pick = unit_id
	_refresh_banner()
	ui.toast("CLICK BUILDINGS TO GIVE %s ACCESS – CLICK AGAIN TO REMOVE · ESC = DONE" % unit_id)
	ui.refresh_selection()


func stop_access_pick() -> void:
	access_pick = ""
	_hover_building = null
	_draw_building_box(null)
	_refresh_banner()
	ui.refresh_selection()


## Statuszeile im Zutritts-Modus: was der Klick auf das Haus unter dem Zeiger bewirkt
func _access_hint() -> String:
	var unit := MissionData.find(data, "units", access_pick)
	var entry = _hover_building
	if entry == null or unit.is_empty() or not is_instance_valid(entry.body):
		return "CLICK A BUILDING %s MAY ENTER · ESC / DONE when finished" % access_pick
	var code := Names.building_id(entry.body.global_position)
	var text := ""
	if _access_index(unit, entry) >= 0:
		text = "CLICK: take away %s's access to BLDG %s" % [access_pick, code]
	else:
		text = "CLICK: let %s enter BLDG %s (no alarm)" % [access_pick, code]
	if entry.public:
		text += " · PUBLIC – access not needed"
	return text + " · ESC / DONE when finished"


## Zutritt dieser Person zu diesem Haus umschalten (rückgängig machbar)
func toggle_access(unit_id: String, entry) -> void:
	var unit := MissionData.find(data, "units", unit_id)
	if unit.is_empty() or entry == null:
		return
	var index := _access_index(unit, entry)
	var code := Names.building_id(entry.body.global_position)
	if index >= 0:
		edit("Remove access", func() -> void: (unit["access"] as Array).remove_at(index))
		ui.toast("%s: NO LONGER ALLOWED IN BLDG %s" % [unit_id, code])
	else:
		var anchor: Variant = access_ref(entry)
		edit("Grant access", func() -> void:
			if not (unit.get("access") is Array):
				unit["access"] = []
			(unit["access"] as Array).append(anchor))
		ui.toast("%s MAY ENTER BLDG %s – NO ALARM" % [unit_id, code])
	# Umriss unter dem Zeiger umfärben: derselbe Klick würde jetzt das Gegenteil tun
	if entry == _hover_building:
		_draw_building_box(entry)


## Personen der Mission mit Zutritt zu diesem Haus (Kennungen)
func access_holders(entry) -> Array:
	var ids: Array = []
	for unit: Dictionary in data["units"]:
		if _access_index(unit, entry) >= 0:
			ids.append(String(unit["id"]))
	return ids


## Goldene Umrisse um die Häuser, die die gewählte Person betreten darf – bzw. um das gewählte Haus nichts (dort
## steht die Liste im Formular). Gleiches Gold wie im Spiel (target_info COL_ACCESS).
func _draw_access_boxes() -> void:
	if _access_box == null:
		_access_box = MeshInstance3D.new()
		_access_box.name = "AccessBoxes"
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.82, 0.3, 0.95)
		mat.disable_fog = true
		mat.no_depth_test = true
		mat.render_priority = 8
		_access_box.material_override = mat
		_access_box.mesh = ImmediateMesh.new()
		_access_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_access_box)
	var mesh := _access_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if String(selection.get("type", "")) != "unit":
		return
	var unit := MissionData.find(data, "units", String(selection.get("id", "")))
	if unit.is_empty():
		return
	var houses: Array = []
	for anchor: Variant in unit.get("access", []):
		var entry = access_building(anchor)
		if entry != null and is_instance_valid(entry.body):
			houses.append(entry)
	if houses.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var from := MissionData.v3(unit["pos"]) + Vector3.UP * 1.0
	for entry in houses:
		var c: Vector3 = entry.body.global_position
		var h: Vector3 = entry.size / 2.0 + Vector3(0.4, 0.4, 0.4)
		var corners: Array[Vector3] = []
		for y: float in [-h.y, h.y]:
			for x: float in [-h.x, h.x]:
				for z: float in [-h.z, h.z]:
					corners.append(c + Vector3(x, y, z))
		for pair: Array in [[0, 1], [1, 3], [3, 2], [2, 0], [4, 5], [5, 7], [7, 6], [6, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
			mesh.surface_add_vertex(corners[pair[0]])
			mesh.surface_add_vertex(corners[pair[1]])
		# Linie von der Person zur Haustür-Höhe des Hauses: wer gehört wohin
		mesh.surface_add_vertex(from)
		mesh.surface_add_vertex(Vector3(c.x, c.y - h.y + 2.0, c.z))
	mesh.surface_end()


func _build_cursor() -> void:
	_cursor = Node3D.new()
	_cursor.name = "PlacementCursor"
	add_child(_cursor)
	_cursor_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.55
	torus.outer_radius = 0.7
	torus.rings = 32
	torus.ring_segments = 6
	_cursor_ring.mesh = torus
	var mat := _overlay_material(Color(1, 1, 1, 0.8), 8)
	_cursor_ring.material_override = mat
	_cursor_ring.position = Vector3(0.0, 0.08, 0.0)
	_cursor.add_child(_cursor_ring)
	_cursor_stick = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 1.8, 0.05)
	_cursor_stick.mesh = box
	_cursor_stick.material_override = mat
	_cursor_stick.position = Vector3(0.0, 0.9, 0.0)
	_cursor.add_child(_cursor_stick)
	# Richtungspfeil wie an den Figuren-Markern (editor_markers._figure_marker): zeigt, wohin das nächste Stück schaut
	_cursor_arrow = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.45, 0.55, 0.04)
	_cursor_arrow.mesh = prism
	_cursor_arrow.material_override = mat
	_cursor_arrow.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	_cursor_arrow.position = Vector3(0.0, 0.1, -0.95)
	_cursor.add_child(_cursor_arrow)
	for part: MeshInstance3D in [_cursor_ring, _cursor_stick, _cursor_arrow]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor.visible = false
	# Beschriftung in einem eigenen, UNGEDREHTEN Knoten: als Kind von _cursor schwänge sie mit R um den Fußpunkt
	_label_anchor = Node3D.new()
	_label_anchor.name = "CursorLabel"
	add_child(_label_anchor)
	_cursor_label = Label3D.new()
	_cursor_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cursor_label.fixed_size = true
	_cursor_label.pixel_size = 0.0005
	_cursor_label.font_size = 24
	_cursor_label.outline_size = 8
	_cursor_label.no_depth_test = true
	_label_anchor.add_child(_cursor_label)
	_label_anchor.visible = false
	# Pinselring (Gelände, Gras/Wasser, ERASE) in echter Größe; die Linienstärke folgt dem Kameraabstand (_show_brush)
	_brush_ring = MeshInstance3D.new()
	_brush_ring.name = "BrushRing"
	var ring := TorusMesh.new()
	ring.rings = 128
	ring.ring_segments = 6
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	_brush_ring.mesh = ring
	_brush_ring.set_meta(&"keep_mesh", true)   # wird umgebaut (_show_brush) – mesh_lod.gd lässt ihn
	_brush_ring.material_override = _overlay_material(Color(1, 1, 1, 0.55), 8)
	_brush_disc = MeshInstance3D.new()
	_brush_disc.name = "BrushDisc"
	var disc := CylinderMesh.new()
	disc.height = 0.02
	disc.radial_segments = 64
	disc.rings = 1
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	_brush_disc.mesh = disc
	_brush_disc.set_meta(&"keep_mesh", true)
	_brush_disc.material_override = _overlay_material(Color(1, 1, 1, 0.1), 7)
	for part: MeshInstance3D in [_brush_ring, _brush_disc]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visible = false
		add_child(part)
	_brush_r = 0.0


## Unbeleuchtetes, durchscheinendes Material, das immer oben liegt (Zeiger, Rahmen, Pinsel)
func _overlay_material(color: Color, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.disable_fog = true
	mat.no_depth_test = true
	mat.render_priority = priority
	return mat


## Platzierungsvorschau unter dem Zeiger und die Statuszeile (je Bild). Erst alles aus – was dieses Bild gebraucht
## wird, schalten die Zweige unten wieder ein.
func _update_cursor() -> void:
	var over_ui := ui.over_ui(_mouse) or ui.dialog_open()
	var hit := {} if over_ui else world.pick(cam.camera, _mouse)
	_cursor.visible = false
	_label_anchor.visible = false
	_brush_ring.visible = false
	_brush_disc.visible = false
	if _spider_ghost != null:
		_spider_ghost.visible = false
	var lot_on := false
	var busy := cam.is_dragging() or bool(_press.get("dragging", false)) or bool(_press.get("panning", false))
	var hint := _tool_hint()
	var right := ""
	var coords := ""
	if not hit.is_empty():
		var p: Vector3 = hit["pos"]
		var cell := EditorWorld.cell_at(p)
		# Freie Karte: keine Blöcke im 66-m-Raster – nur der Ort und die Koordinaten
		right = world.place_text(p, int(hit["level"])) if city_live != null \
			else _district_name(cell) + " · " + world.place_text(p, int(hit["level"]))
		var entry = hit.get("entry")
		if entry != null:
			# die Hauskennung steht schon in place_text – nicht doppelt
			right += " · " + world.describe(entry).trim_prefix(world.building_code(entry) + " · ")
		coords = "X %.1f  Z %.1f  H %.1f" % [p.x, p.z, p.y] if city_live != null \
			else "X %.1f  Z %.1f  H %.1f  BLOCK %d,%d" % [p.x, p.z, p.y, cell.x, cell.y]
	# Platzierungswerkzeuge: Umriss des Hauses, dessen Wand der Zeiger trifft – ein Klick öffnet dort die Etage
	if _facade_tool() and access_pick == "" and _script_pick.is_empty():
		var facade = hit.get("facade") if not busy else null
		if facade != _hover_building:
			_hover_building = facade
			_draw_building_box(facade)
	if not _script_pick.is_empty():
		# Auswahl fürs Skript: kein Platzierungsschatten, nur der Auftrag
		var multi := bool(_script_pick.get("multi", false))
		hint = String(_script_pick.get("prompt", "")) + (" · ENTER = done · ESC cancels" if multi else " · ESC cancels")
	elif access_pick != "":
		hint = _access_hint()
	elif over_ui:
		pass
	elif city_tool() != null:
		# CITY › ROADS/HOUSES: Beschriftung am Zeiger („STREET · 84 M · TURN 12°“, Hausgeist) und die Statuszeile
		var ct := city_tool()
		var label: Dictionary = ct.call("cursor_label") if not cam.is_dragging() else {}
		if not label.is_empty():
			_show_label(label["pos"], String(label.get("text", "")), label.get("color", Color.WHITE), 1.6)
		hint = _city_hint()   # = status_hint des Werkzeugs; auf der Rasterstadt (UNDERGROUND/BRIDGES) mit „F6“ dahinter
	elif terrain_mode():
		var tp := _terrain_cursor(busy)
		if tp != Vector3.INF:
			coords = "X %.1f  Z %.1f  TERRAIN %.1f M" % [tp.x, tp.z, tp.y]
	elif paint_mode():
		_paint_cursor(hit, busy)
	elif tool == "city":
		lot_on = _city_cursor(hit, busy)
	elif tool == "props" and bool(brush.get("prop_erase", false)):
		if not busy:
			_erase_cursor()
	elif (tool in PLACING_TOOLS or tool == "patrol") and not busy:
		var override := _place_cursor(hit)
		if override != "":
			hint = override
	if not lot_on:
		_draw_lot(Vector2i.ZERO, false)
	ui.set_status(hint, right, coords)


## Hinweis links in der Statuszeile je Werkzeug (und CITY je Modus)
func _tool_hint() -> String:
	if tool == "select" and _hover_building != null:
		return "CLICK: open this building · PAGE UP / PAGE DOWN walks its floors"
	match tool:
		"city":
			return _city_hint()
		"props":
			if bool(brush.get("prop_erase", false)):
				return "CLICK = remove the red-marked piece · RIGHT-CLICK = remove · ESC = done"
			return "LEFT-CLICK = add · RIGHT-CLICK = remove · ESC = done"
		"assets":
			return "LEFT-CLICK = add · RIGHT-CLICK = remove · ESC = done"
		"patrol":
			if int(brush.get("patrol_insert", -1)) >= 0:
				return "Click to insert waypoints here in the route · ENTER or right-click = done"
	for t: Dictionary in EditorUI.TOOLS:
		if String(t["id"]) == tool:
			return String(t.get("hint", ""))
	return ""


## CITY: was ein Klick im gewählten Modus tut – und ob man dafür neu bauen muss
func _city_hint() -> String:
	if city_live != null:
		var ct := city_tool()
		if ct != null:
			return String(ct.call("status_hint"))
		if String(brush.get("city_mode", "")) == "terrain":
			return "Hold left mouse to paint hills · SHIFT inverts raise/lower · CTRL + WHEEL = brush size · " + \
				"streets and houses follow when you let go"
		if String(brush.get("city_mode", "")) == "paint":
			return "Hold left mouse to paint · SHIFT erases · CTRL + WHEEL = brush size · shows at once"
		return "K = draw streets · H = place houses · U = underground · Y = bridges · every change shows at once"
	var suffix := " · REBUILD CITY (F6) to see it"
	var grid_tool := city_tool()
	if grid_tool != null:
		# UNDERGROUND / BRIDGES auf der Rasterstadt: der Hinweis des Werkzeugs, dazu F6 (die Geister zeigen den Plan)
		var tool_hint := String(grid_tool.call("status_hint"))
		return (tool_hint + suffix) if tool_hint != "" else ("CITY › " + String(brush.get("city_mode", "")).to_upper() + suffix)
	match String(brush.get("city_mode", "building")):
		"building":
			if String(brush.get("arche", "")) == "__pick":
				return "Click a block to select it · right-click resets it"
			var what := EditorMarkers.block_text(_brush_block())
			return "Click a block to build %s there · right-click resets it" % (what if what != "" else "AUTO (RANDOM)") + suffix
		"district":
			var district := String(Districts.info(String(brush.get("district", "zentrum"))).get("name", "")).to_upper()
			return "Click or drag over blocks to paint %s · right-click = natural district" % district + suffix
		"streets":
			return "Click a street to close it · click a red street to reopen" + suffix
		"terrain":
			return "Hold left mouse to paint · SHIFT inverts raise/lower · CTRL + WHEEL = brush size" + suffix
		"paint":
			return "Hold left mouse to paint · SHIFT erases · CTRL + WHEEL = brush size · shows at once, no rebuild needed"
	return ""


func _district_name(cell: Vector2i) -> String:
	var district := Districts.of_block(cell.x, cell.y)
	var painted := String((data["city"]["blocks"].get(CityEdits.block_key(cell), {}) as Dictionary).get("district", ""))
	if painted != "":
		district = painted
	return String(Districts.info(district).get("name", "")).to_upper()


static func _prop_name(kind: String) -> String:
	return String(CityEdits.PROP_KINDS.get(kind, {}).get("name", kind)).to_upper()


## Name eines Original-Objekts ohne die Größenangabe am Ende ("Statue (4 m)" -> "STATUE")
func _asset_title(id: String) -> String:
	var title := String(asset_info(id).get("name_en", id))
	var cut := title.rfind(" (")
	if cut > 0 and title.ends_with(")"):
		title = title.substr(0, cut)
	return title.to_upper()


## Schatten des nächsten Stücks am Zeiger. Liefert einen Statuszeilen-Hinweis, wenn der Klick etwas anderes tut
## ("" = Werkzeughinweis bleibt).
func _place_cursor(hit: Dictionary) -> String:
	if hit.is_empty():
		return ""
	if tool == "spider":
		return _spider_cursor(_spider_hit(hit))
	var spider_route := tool == "patrol" and MissionData.is_spider(patrol_unit())
	if spider_route:
		hit = _spider_hit(hit)
	var facade = hit.get("facade") if _facade_tool() else null
	if facade != null:
		var level_text := EditorWorld.level_name(facade, int(hit.get("facade_level", 0)))
		_show_label(hit["pos"], "%s – CLICK TO OPEN" % level_text, EditorTheme.COL_CYAN)
		return "CLICK: open %s of %s to place inside it" % [level_text, world.building_code(facade)]
	_cursor.visible = true
	_cursor.global_position = hit["pos"]
	_cursor.rotation = Vector3(0.0, deg_to_rad(_brush_rot()), 0.0)
	_cursor_ring.visible = true
	_cursor_arrow.visible = tool in FACING_TOOLS
	var color := Color.WHITE
	var lines := PackedStringArray()
	match tool:
		"agent":
			color = EditorTheme.COL_AGENT
			lines.append("AGENT %d START" % (int(brush.get("agent", 0)) + 1))
		"enemy", "person":
			var hostile := tool == "enemy"
			var role := String(brush.get("enemy_role" if hostile else "person_role", "soldier"))
			var team := MissionData.TEAM_HOSTILE if hostile else String(brush.get("person_team", "civilian"))
			color = EditorTheme.COL_HOSTILE if hostile else EditorTheme.team_color(team)
			var weapon := _brush_weapon(hostile)
			var armed := weapon != "" and team != MissionData.TEAM_CIVILIAN
			lines.append("%s · %s" % [Inspector.role_name(role), Weapons.display_name(weapon).to_upper() if armed else "UNARMED"])
			if String(brush.get("enemy_spawn" if hostile else "person_spawn", MissionData.SPAWN_START)) == MissionData.SPAWN_SCRIPT:
				lines.append("APPEARS BY SCRIPT")
		"weapon":
			color = EditorTheme.COL_ITEM
			var chosen := String(brush.get("weapon_item", "minigun"))
			if Cargo.has(chosen):
				lines.append(Cargo.display_name(chosen).to_upper())
				lines.append("MISSION ITEM · AN AGENT CARRIES IT")
			else:
				lines.append(Weapons.display_name(chosen).to_upper())
		"patrol":
			color = EditorTheme.COL_NEUTRAL
			var unit := patrol_unit()
			if unit.is_empty():
				lines.append("CLICK A PERSON")
			else:
				var count := (unit["patrol"]["points"] as Array).size()
				var insert := int(brush.get("patrol_insert", -1))
				if insert >= 0:
					lines.append("INSERT AS WAYPOINT %d" % (mini(insert, count) + 1))
				else:
					lines.append("WAYPOINT %d" % (count + 1))
				if spider_route:
					# Was dieser Punkt für die Spinne heißt: oben über die Dächer – oder hinab in die Straße
					if String(hit.get("kind", "")) == EditorWorld.HIT_ROOF:
						lines.append("SPIDER ROUTE · OVER THE ROOFS")
					else:
						lines.append("SPIDER ROUTE · DOWN INTO THE STREET")
		"zone":
			color = EditorTheme.COL_ZONE
			lines.append("ZONE (%d M)" % roundi(float(brush.get("zone_radius", 6.0))))
		"props":
			color = EditorTheme.COL_CITY
			lines.append(_prop_name(String(brush.get("prop", ""))))
		"assets":
			color = EditorTheme.COL_CITY
			var asset := String(brush.get("asset", ""))
			if asset == "":
				color = EditorTheme.COL_NEUTRAL
				lines.append("PICK AN OBJECT IN THE LIST")
				_cursor_ring.visible = false
				_cursor_arrow.visible = false
			else:
				lines.append(_asset_title(asset))
	if _cursor_arrow.visible:
		lines.append("FACING %s  (R)" % _facing_text(_brush_rot()))
	# Dach ohne Aufzug: Waffen, Agenten und Zonen wären dort unerreichbar; Figuren bleiben als Späher oben
	if hit.has("reachable") and not bool(hit["reachable"]):
		if tool in ["weapon", "agent", "zone"]:
			color = EditorTheme.COL_HOSTILE
			lines.append("ROOF – AGENTS CAN'T GET UP HERE")
		elif tool in ["enemy", "person"]:
			color = EditorTheme.COL_NEUTRAL
			lines.append("LOOKOUT – STAYS ON THIS ROOF")
	var place := world.place_text(hit["pos"], int(hit["level"]))
	if place != "STREET":
		lines.append(place)
	(_cursor_ring.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.85)
	_show_label(hit["pos"], "\n".join(lines), color)
	return ""


## CITY › BUILDINGS/DISTRICTS: Rahmen um das Grundstück unter dem Zeiger (+ Geisterquader in Bauhöhe) und was ein
## Klick dort tut. true = Rahmen gezeichnet.
func _city_cursor(hit: Dictionary, busy: bool) -> bool:
	var mode := String(brush.get("city_mode", "building"))
	if hit.is_empty() or busy or (mode != "building" and mode != "district"):
		return false
	var cell := EditorWorld.cell_at(hit["pos"])
	var center := EditorWorld.cell_center(cell)
	center.y = Terrain.ground_at(center.x, center.z)
	var color := EditorTheme.COL_CITY
	var text := ""
	var height := 0.0
	if not EditorWorld.cell_editable(cell):
		color = EditorTheme.COL_HOSTILE
		if Districts.landmark_at(cell.x, cell.y).is_empty():
			text = "OUTSIDE THE CITY – CANNOT CHANGE"
		else:
			text = "LANDMARK – CANNOT CHANGE"
	elif mode == "district":
		var info: Dictionary = Districts.info(String(brush.get("district", "zentrum")))
		var tint: Color = info.get("map_color", EditorTheme.COL_CITY)
		color = tint.lightened(0.3)
		text = "PAINT: " + String(info.get("name", "")).to_upper()
	elif String(brush.get("arche", "")) == "__pick":
		text = "BLOCK %d,%d – CLICK TO SELECT" % [cell.x, cell.y]
	else:
		var block := _brush_block()
		var what := EditorMarkers.block_text(block)
		text = (what if what != "" else "AUTO (RANDOM)") + " – CLICK TO PLAN"
		height = EditorMarkers._block_height(block)
	_draw_lot(cell, true, color, height)
	_show_label(center, text, color, maxf(height, 0.0) + 4.0)
	return true


## Grundstücksrahmen (Config.SIDEWALK_SIZE, wie die Stadtkarte) und dünner Geisterquader in Bauhöhe.
## Nur neu zeichnen, wenn sich Block, Farbe oder Höhe ändern.
func _draw_lot(cell: Vector2i, on: bool, color := EditorTheme.COL_CITY, height := 0.0) -> void:
	var key := "%d,%d|%s|%.1f" % [cell.x, cell.y, color.to_html(), height] if on else ""
	if key == _lot_key:
		return
	_lot_key = key
	if _lot_box == null:
		_lot_box = MeshInstance3D.new()
		_lot_box.name = "LotOutline"
		_lot_box.material_override = _overlay_material(Color.WHITE, 9)
		_lot_box.mesh = ImmediateMesh.new()
		_lot_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_lot_box)
	var mesh := _lot_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	_lot_box.visible = on
	if not on:
		return
	(_lot_box.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.95)
	var c := EditorWorld.cell_center(cell)
	var y := Terrain.ground_at(c.x, c.z) + 0.3
	var half := Config.SIDEWALK_SIZE / 2.0
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_rect_lines(mesh, c, half, y)
	if height > 0.0:
		# etwas eingerückt, damit er als Haus AUF dem Grundstück liest
		var inner := half * 0.8
		_rect_lines(mesh, c, inner, y + height)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				mesh.surface_add_vertex(Vector3(c.x + sx * inner, y, c.z + sz * inner))
				mesh.surface_add_vertex(Vector3(c.x + sx * inner, y + height, c.z + sz * inner))
	mesh.surface_end()


static func _rect_lines(mesh: ImmediateMesh, c: Vector3, half: float, y: float) -> void:
	var pts: Array[Vector3] = [Vector3(c.x - half, y, c.z - half), Vector3(c.x + half, y, c.z - half),
		Vector3(c.x + half, y, c.z + half), Vector3(c.x - half, y, c.z + half)]
	for i in 4:
		mesh.surface_add_vertex(pts[i])
		mesh.surface_add_vertex(pts[(i + 1) % 4])


## FURNITURE › ERASE: das Stück, das ein Klick entfernen würde, rot umkreisen (zurückholen: grün)
func _erase_cursor() -> void:
	var at := Vector3.INF
	var text := ""
	var color := EditorTheme.COL_HOSTILE
	var own := markers.pick(cam.camera, _mouse, ["prop", "object", "removed"], false)
	if not own.is_empty():
		var holder := _sel_dict(own)
		if holder.is_empty():
			return
		at = MissionData.v3(holder.get("pos"))
		match String(own.get("type", "")):
			"object":
				text = "REMOVE " + _asset_title(String(holder.get("asset", "")))
			"removed":
				text = "RESTORE " + _prop_name(String(holder.get("kind", "")))
				color = EditorTheme.COL_CIVILIAN
			_:
				text = "REMOVE " + _prop_name(String(holder.get("kind", "")))
	else:
		# Die Suche über alle gewürfelten Stücke kostet – höchstens alle 60 ms (beim Bewegen), sonst alle 250 ms
		var now := Time.get_ticks_msec()
		var age := now - int(_erase_probe.get("ms", -100000))
		var last_at: Vector2 = _erase_probe.get("at", Vector2(-9999.0, -9999.0))
		var moved := last_at.distance_to(_mouse) > 2.0
		if _erase_probe.is_empty() or (moved and age > 60) or age > 250:
			_erase_probe = {"at": _mouse, "ms": now, "found": _procedural_under(_mouse)}
		var found: Dictionary = _erase_probe["found"]
		if found.is_empty():
			return
		at = found["pos"]
		text = "REMOVE " + _prop_name(String(found["kind"]))
	_show_brush(at + Vector3(0.0, 0.1, 0.0), 0.8, color)
	_show_label(at, text, color, 2.0)
