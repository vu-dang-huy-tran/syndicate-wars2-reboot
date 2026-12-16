extends RefCounted
## session.gd – WECHSEL ZWISCHEN MENÜ, SPIEL UND MISSIONSEDITOR im selben Prozess.
##
## Der Auftrag an die nächste Szene („spiele Mission X“, „öffne den Editor mit Datei Y“) liegt als Meta am
## Engine-Singleton: Das überlebt jeden Szenenwechsel, ohne dass das Projekt einen Autoload braucht.
##
## STATISCHER ZUSTAND: Die Stadt ist ~175.000 Knoten groß und wird beim Wechsel komplett abgebaut und neu gebaut.
## Was an Knoten hängt, verschwindet mit; was in STATISCHEN Variablen steht (Effekt-Zähler, Register von Brandstellen,
## Wasserflächen, Verweise auf Figuren), überlebte den Abbau und zählte in der nächsten Stadt weiter. Die meisten
## Systeme räumen das in ihrem _exit_tree selbst ab (combat: Fx/Marks/Gore, water: Water.release) – reset() macht
## es zusätzlich hier, auch für Szenen ohne diese Knoten (der Editor baut Wasser, aber kein Water-System).

const META := "sw2_session"
const GAME_SCENE := "res://node_3d.tscn"
const EDITOR_SCENE := "res://editor.tscn"
## Arbeitsstand des Editors über TEST SPIELEN (F5) und REBUILD (F6) hinweg: Rückgängig-Verlauf, Werkzeug, Pinsel,
## Auswahl, offenes Haus. Eigener Schlüssel neben META – der Auftrag wird beim Start gelesen und gelöscht, der
## Stand muss aber den Umweg über die Spielszene überleben.
const STATE_META := "sw2_editor_state"
## Zuletzt bearbeitete Mission (Menü -> MISSION EDITOR öffnet sie wieder)
const EDITOR_CFG := "user://editor.cfg"

const Fx = preload("res://scripts/combat/fx.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const Water = preload("res://scripts/effects/water.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const Combat = preload("res://scripts/combat/combat.gd")
const Districts = preload("res://scripts/data/districts.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const GroundSurface = preload("res://scripts/world/ground_surface.gd")
const SurfacePaint = preload("res://scripts/world/surface_paint.gd")
const CityModel = preload("res://scripts/world/freeform/city_model.gd")
const UndergroundPlan = preload("res://scripts/world/underground/underground_plan.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")
const ScreenRecorder = preload("res://scripts/util/screen_recorder.gd")
const Config = preload("res://scripts/config.gd")

## Statische Zustände der FREIEN KARTEN (city.base == "freeform") in Dateien anderer Arbeitspakete: [Pfad, Name,
## "object" | "callable"]. Bewusst über den Pfad statt preload: Diese Dateien entstehen parallel, und ein Skript, das
## in diesem Prozess nie geladen wurde, hält ohnehin nichts – es wird dann gar nicht erst geladen.
const FREEFORM_STATICS := [
	["res://scripts/world/freeform/road_geometry.gd", "active", "object"],
	["res://scripts/world/freeform/ground_index.gd", "active", "object"],
	["res://scripts/vehicles/road_graph.gd", "active", "object"],
	["res://scripts/vehicles/flight_net.gd", "active", "object"],
	["res://scripts/world/terrain.gd", "ground_override", "callable"],
	["res://scripts/vehicles/traffic.gd", "surface_hook", "callable"],
]


## Auftrag lesen UND löschen (die Szene, die ihn ausführt, ruft das einmal beim Start)
static func take() -> Dictionary:
	if not Engine.has_meta(META):
		return {}
	var request: Variant = Engine.get_meta(META)
	Engine.remove_meta(META)
	return request if request is Dictionary else {}


## Auftrag lesen, ohne ihn zu löschen
static func peek() -> Dictionary:
	if not Engine.has_meta(META):
		return {}
	var request: Variant = Engine.get_meta(META)
	return request if request is Dictionary else {}


## Mission spielen. from_editor: Das Spiel bietet ESC -> zurück in den Editor an. loadout: die im Briefing gewählte
## Ausrüstung (vier Listen von Waffen-Kennungen, main.gd schreibt sie in squad[i].weapons); leer = die der Mission.
static func play_mission(tree: SceneTree, path: String, from_editor := false, loadout: Array = []) -> void:
	var request := {"mode": "mission", "path": path, "from_editor": from_editor}
	if not loadout.is_empty():
		request["loadout"] = loadout.duplicate(true)
	_switch(tree, GAME_SCENE, request)


## Freies Spiel ohne Mission (die bisherige Stadt). faction: Spielerfraktion (PlayerFaction.KEYS); main.gd setzt sie vor
## dem Stadtbau – "eurocorp" ist genau das bisherige Spiel.
static func play_free(tree: SceneTree, faction := "eurocorp") -> void:
	_switch(tree, GAME_SCENE, {"mode": "free", "faction": PlayerFaction.sanitize(faction)})


## MEHRSPIELER (Multiplayer Stufe 1, 2026-11-17): Auftrag "net" – main._ready liest START aus der Netz-Sitzung
## (/root/NetSession, Zustand STARTING) und baut die gemeinsame Partie. Der gewöhnliche Weg dorthin ist die Menüwahl der Lobby
## im selben Szenenlauf (main_menu: chosen {"mode": "net"}); dieser hier ist der Ersatzweg für Treiber und später Stufe 4.
## Ohne gültige Sitzung geht main zurück ins Menü (Seite MULTIPLAYER mit Hinweis).
static func play_net(tree: SceneTree) -> void:
	_switch(tree, GAME_SCENE, {"mode": "net"})


## Hauptmenü (das Spiel startet ohne Auftrag mit dem Menü). open: wohin das Menü gleich geht, statt auf der Hauptseite
## zu beginnen – {"open": "briefing", "path": …} (NEXT MISSION ▶ am Missionsende), {"open": "campaign", "campaign": …},
## {"open": "missions"} … (vollständig im Kopf von main_menu.gd). Leer = wie bisher.
## Multiplayer Stufe 1 (2026-11-17): {"open": "multiplayer", "notice": text} – die Seite MULTIPLAYER, notice als rote
## Hinweiszeile (CONNECTION LOST, HOST CLOSED THE GAME …; leer = keine). So enden MAIN MENU und ein Verbindungsende im Spiel.
static func main_menu(tree: SceneTree, open: Dictionary = {}) -> void:
	# Wer ins Menü geht, verlässt den Editor: Ein alter Arbeitsstand darf nie in einer späteren Sitzung auftauchen
	if Engine.has_meta(STATE_META):
		Engine.remove_meta(STATE_META)
	var request := {"mode": "menu"}
	if not open.is_empty():
		request["open"] = open.duplicate(true)
	_switch(tree, GAME_SCENE, request)


## Missionseditor; path leer = neue Mission. unsaved: ungespeicherter Stand (Stadt neu bauen), dirty: gilt als geändert
static func open_editor(tree: SceneTree, path := "", unsaved := {}, dirty := false) -> void:
	_switch(tree, EDITOR_SCENE, {"mode": "editor", "path": path, "unsaved": unsaved, "dirty": dirty})


## Arbeitsstand des Editors ablegen (vor F5/F6). Die Rückgängig-Schnappschüsse wandern unkopiert mit – sie liegen
## ohnehin im Speicher, und es ist derselbe Prozess.
static func store_editor_state(state: Dictionary) -> void:
	Engine.set_meta(STATE_META, state)


## Arbeitsstand lesen UND löschen (der Editor ruft das einmal beim Start; {} = keiner)
static func take_editor_state() -> Dictionary:
	if not Engine.has_meta(STATE_META):
		return {}
	var state: Variant = Engine.get_meta(STATE_META)
	Engine.remove_meta(STATE_META)
	return state if state is Dictionary else {}


## Zuletzt im Editor geöffnete oder gespeicherte Mission merken (Datei user://editor.cfg, Abschnitt [editor])
static func remember_editor_mission(path: String) -> void:
	if path == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(EDITOR_CFG)   # fehlt die Datei, bleibt cfg leer – kein Fehler
	cfg.set_value("editor", "last_path", path)
	cfg.save(EDITOR_CFG)


## Zuletzt bearbeitete Mission, wenn es die Datei noch gibt – sonst ""
static func last_editor_mission() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(EDITOR_CFG) != OK:
		return ""
	var last := str(cfg.get_value("editor", "last_path", ""))
	return last if last != "" and FileAccess.file_exists(last) else ""


## KEIN HARTER SCHNITT (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“): Erst fällt der Vorhang
## (transition_curtain.gd, hängt an der Wurzel und überlebt den Wechsel), DANN wird gewechselt – Abbau der alten Stadt,
## Laden und _ready der neuen Szene passieren verdeckt. Die neue Szene hebt ihn (Menü, Verbindungsschirm), sonst hebt
## er sich selbst (Editor). Der Auftrag steht sofort am Engine-Singleton; ein zweiter Wechsel während des Abblendens
## überschreibt ihn, und der Vorhang führt nur den letzten aus (when_covered) – ein Doppelklick lädt nicht zweimal.
## Pause und Zeitlupe bleiben bis zum Wechsel stehen: Über dem Pausenmenü fällt der Vorhang auf ein stehendes Bild,
## statt dass die Stadt für einen Augenblick weiterläuft.
static func _switch(tree: SceneTree, scene: String, request: Dictionary) -> void:
	Engine.set_meta(META, request)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	TransitionCurtain.drop(tree)
	# Wechsel erst, wenn der Vorhang deckt – nie im Aufrufer selbst (der steckt meist mitten in einem Knopf-Signal)
	TransitionCurtain.when_covered(tree, _change.bind(tree, scene))


static func _change(tree: SceneTree, scene: String) -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	TransitionCurtain.change_scene(tree, scene)


## Statische Register leeren (siehe Kopf). Ruft die NEUE Szene zu Beginn ihres _ready – nicht der Wechsel selbst:
## Die alte Stadt läuft bis zum Abbau noch ein Bild weiter, und ihre Figuren griffen dabei auf Walker.interiors zu.
## Mehrfaches Aufrufen schadet nicht.
static func reset() -> void:
	Fx.release()
	Marks.release()
	Water.release()
	Walker.interiors = null
	Walker.gore = null
	Walker.furniture = null
	Combat._wild_shooter = null
	Districts.block_overrides = {}
	# Stadtgröße einer Mission (city_size.gd) gilt nur für EIN Spiel: der Editor wechselt die Szene ohne Autoload, und ohne
	# das hier erbte das nächste freie Spiel oder die nächste Mission die kleine Stadt der vorigen
	Config.set_city_half(-1)
	Terrain.reset()
	StreetLayout.removed = {}
	SurfacePaint.reset()
	GroundSurface.reset()
	# Spielerfraktion und Editor-Testlauf gelten nur für EIN Spiel: main.gd setzt beide neu, bevor die Stadt entsteht –
	# eine Kirchen-Mission oder ein Testlauf darf nie ins nächste freie Spiel durchsickern. Das aktive Profil selbst bleibt.
	PlayerFaction.current = PlayerFaction.DEFAULT
	Profiles.suppressed = false
	release_all()
	# F12-Aufnahme (screen_recorder.gd): hängt wie der Vorhang an der Wurzel und überlebt jeden Wechsel – hier nur
	# beim ersten Mal anlegen. reset() läuft zu Beginn JEDER Szene (Spiel, Menü, Editor), ein Autoload braucht es nicht.
	ScreenRecorder.ensure_installed()


## Alles leeren, was eine FREIE KARTE statisch hinterlegt: Modell, Geometrie, Bodenraster, Spurgraph, Flugnetz und
## die Callables (Viertel, Bodenhöhe, Fahrbahn-Abfrage). Aufruf aus reset() und aus _exit_tree von Spiel und Editor:
## Ein statisches Callable auf ein freigegebenes Objekt überlebte sonst den Szenenwechsel – und beim Beenden gab es
## damit schon einmal einen Absturz. Auf der Rasterstadt ist alles schon leer; mehrfaches Aufrufen schadet nicht.
static func release_all() -> void:
	CityModel.deactivate()
	# KELLER (underground_plan.gd): Vorgaben und AUTO der letzten Stadt – eine Mission mit Kellervorgaben darf nie ins
	# nächste freie Spiel durchsickern (dessen Häuser fänden sonst fremde Vorgaben im Fangradius)
	UndergroundPlan.reset()
	DistrictDecay.release()   # Stadtteil-Karte der Verfalls-Shader (ImageTexture in static var)
	Districts.position_override = Callable()
	Districts.freeform = false
	for entry: Array in FREEFORM_STATICS:
		var path: String = entry[0]
		if not ResourceLoader.has_cached(path):
			continue
		var script: Variant = load(path)
		if script is Script:
			(script as Script).set(entry[1], Callable() if entry[2] == "callable" else null)
