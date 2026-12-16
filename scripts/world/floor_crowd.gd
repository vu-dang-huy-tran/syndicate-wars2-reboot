extends Node
## floor_crowd.gd – Leute, die auf der Etage HERUMLAUFEN, auf der gerade ein Agent steht.
##
## floor_life.gd stellt in jedes Obergeschoss 0–2 Bewohner, die an ihrem Platz stehen. Für eine 7-m-Wohnung
## reicht das. Für die blockgroßen Häuser nicht: Eine Büroetage von 53 x 53 m hat 2.800 m², und zwei
## Stehende darin lesen sich als „verlassen“ – der Spieler betritt die Etage und fragt, wo die Leute sind.
##
## NUR WO EIN AGENT STEHT. Jede wache Figur kostet gemessen rund 0,26 ms je Frame; ein Turm mit acht Etagen
## zu je 14 Leuten wären 29 ms und damit das Ende der 60 FPS. Die anderen Etagen des Hauses behalten deshalb
## die billigen Stehenden aus floor_life (die Röntgen-Ansicht zeigt sie), und das Gewimmel gibt es genau
## dort, wo der Spieler hinsieht: auf der Etage, auf der ein Agent steht. Es ERSCHEINT, sobald der erste
## Agent dort ankommt (schon beim Einsteigen in den Aufzug – building_interiors zählt ihn während der Fahrt
## zur Zieletage, die Leute sind also da, wenn die Tür aufgeht: gemessen 14 von 14 beim Signal
## floor_changed), und es GEHT, wenn LEAVE_AFTER Sekunden lang kein Agent mehr dort war oder das Haus
## verlassen wurde.
## IN DER SCHONFRIST STEHT DIE ETAGE STILL (_freeze): Die Leute bleiben, wo sie sind, aber ohne Physik und
## ohne Ausweichen – derselbe Handgriff wie pedestrian.set_asleep, nur ohne dessen Kennzeichen (activity_manager
## weckte sie sonst sofort wieder, sie stehen ja neben dem Agenten). Ohne das standen beim Etagenwechsel
## gemessen 20 wache Figuren zugleich (12 alte, 8 neue), und die neue Etage war bei der Ankunft erst halb
## voll. So kostet die verlassene Etage nichts, die neue ist bei der Ankunft vollzählig, und wer nach drei
## Sekunden wieder herunterfährt, findet DIESELBEN Figuren an derselben Stelle (gemessen 11 von 11).
##
## KOPFZAHL nach Fläche und Nutzung: ein Mensch je AREA_PER_PERSON m², mindestens MIN_PEOPLE, höchstens
## MAX_PER_FLOOR – die Bewohner aus floor_life zählen dabei mit, die Decke gilt für die Etage, nicht für
## dieses Skript. Über ALLE Etagen zusammen gilt MAX_TOTAL für die WACHEN Figuren, und zwar hart: Vier
## Agenten auf vier Etagen dürfen nicht viermal 14 Leute wecken. Reicht die Decke nicht, gewinnt die Etage,
## die der Spieler SIEHT (_rank): Für jeden, der dort erscheint, geht einer von der Etage mit niedrigerem Rang.
##
## DIESELBEN LEUTE BEI JEDEM BESUCH. Der Würfel hängt wie in floor_life am Ort (Gebäudeposition, Etage), mit
## eigenem Versatz SEED_OFFSET – der Stadt-Zufall wird nicht angefasst. Auch das AUSSEHEN hängt am Ort:
## humanoid_builder würfelt Haut, Haar und Kleidung aus dem Stadt-Generator; für die Dauer eines Figurenbaus
## bekommt der den Seed der Person und danach seinen alten Zustand zurück (_build_person). Für die Stadt ist
## damit kein einziger Zug passiert, und dieselbe Person trägt beim zweiten Besuch dieselbe Jacke.
## WER STIRBT, BLEIBT TOT – je Person, nicht je Etage: In einem Großraumbüro mit 14 Leuten soll ein Toter
## nicht die ganze Etage für immer entvölkern. Seine Nummer kommt auf die Liste _gone und wird beim
## nächsten Besuch übersprungen; die anderen dreizehn sind wieder da.
##
## SIE LAUFEN. Jede Person bekommt eine Runde aus 3–6 freien Stehpunkten quer über die Etage
## (building_interiors.free_spots: gewürfelt, nie in einer Möbel-Stellfläche), geht zu einem, bleibt 2–8 s
## davor stehen (Blick zum nächsten Möbel, falls eines in 2 m steht), geht zum nächsten. STANDER_SHARE der
## Leute steht überwiegend an einem Stammpunkt. Gesteuert wird aus EINEM Takt (TICK) für alle – je Frame
## kostet dieses Skript einen Zeitzähler, je Person nichts. Zwei Leute teilen sich nie einen Punkt
## (Crowd.claimed), sonst schöben sie sich dort ewig.
##
## DER WEG FÜHRT UM DIE MÖBEL HERUM. Die Navigation der Etage kennt die Möbel nicht (sie ist aus den
## Raumrechtecken gebaut), schwere Stücke haben aber Kollision – und sie stehen dicht: gemessen 1.070 m²
## Stellfläche auf 2.500 m² Wohnetage, 72 Schreibtischinseln zu 3,2 x 3,4 m im Großraumbüro. Der kürzeste
## Weg der Navigation führte bei 9 von 10 Zielen mitten durch eine Stellfläche; die Figur schob sich an der
## Tischkante fest, und 2 von 8 Läufern kamen in 12 s keinen Meter weit. Deshalb hält jede Etage ein
## eigenes RASTER (AStarGrid2D, CELL 0,5 m): gesperrt sind schwere Möbel und Trennwände plus BODY_MARGIN.
## Der Weg darauf wird zu wenigen geraden Stücken geglättet (_route), und der Läufer bekommt diese Stücke
## eines nach dem anderen als Ziel – das nächste schon kurz VOR dem Ankommen (_hop_reach), sonst bliebe er
## an jeder Ecke einen Takt lang stehen. Kommt trotzdem jemand STUCK_AFTER Sekunden nicht voran (zwei Leute
## im selben Gang), sucht er sich von dort, wo er klemmt, das nächste Ziel.
## Gemessen mit Raster, dieselbe Wohnetage: 0 von 8 Läufern blockiert, im Mittel 8,5 m Weg in 12 s, noch 3
## Stau-Fälle in 15 s. Preis: das Raster einmal je Besuch 0,2–1,8 ms, eine Wegsuche im Mittel 0,13 ms
## (höchstens 0,65 ms) – rund zwei Suchen je Sekunde für eine volle Etage.
##
## PANIK IM HAUS: genau wie draußen einfach geradeaus weg vom Geschehen, OHNE Navigation (Wunsch des Spielers).
## pedestrian._flee() setzt die Richtung (walker.run_dir), hier wird nur der Platz am Möbel freigegeben. Früher
## gab es eine eigene Fluchtroute über das Raster zu einem sicheren Stehpunkt samt Kauern – bei Panikbeginn bis
## zu 14 Figuren × (Sortieren + 1–4 Wegsuchen) in einem Takt.
##
## PAUSEN (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Die Leute einer Etage melden sich bei
## breaks.gd an (Gruppe = Etage, höchstens ein Drittel zugleich weg). In der Pause ruht ihre Runde wie beim OP-Team (Platz am
## Möbel frei, AWAY) und geht danach weiter. Stillgelegt wird niemand in der Pause (er steht womöglich draußen), und löst sich
## die Etage auf, während er beim Essen ist, übernimmt ihn floor_life als Pausengänger (verschwindet erst außer Sicht).
##
## WER VON DER STRASSE HINEINGING (Stadtleben, city_life.gd, Plan „Lebendige Stadt“ 2026-10-20): Passanten gehen sichtbar in Bars
## und Läden und sind dann „drinnen“ versteckt (kein Innenraum gebaut). Betritt ein Agent das öffentliche ERDGESCHOSS, kommen bis
## zu INSIDE_BIAS_MAX zusätzliche Leute dazu (CityLife.inside_count) – die Bar, in die man drei hat gehen sehen, ist nicht leer.
## Löst sich das Erdgeschoss auf, sagt _dissolve es dem Stadtleben (on_floor_closed): Die Versteckten kommen bald wieder heraus.
## Per Knotenname "CityLife" unter der Spielszene – fehlt er (SW2_LIFE=0, Editor), ändert sich nichts.

const Config = preload("res://scripts/config.gd")
const Pedestrian = preload("res://scripts/characters/pedestrian.gd")
const Districts = preload("res://scripts/data/districts.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## EIGENES HQ (player_hq.gd): dort arbeitet und kauft niemand Fremdes mehr – kein Gewimmel
const PlayerHq = preload("res://scripts/world/player_hq.gd")
const Squads = preload("res://scripts/net/squads.gd")   # Multiplayer Stufe 0: Agenten aller Trupps
const NetIds = preload("res://scripts/net/net_ids.gd")   # Multiplayer Stufe 0: Spiel-ID der Etagenbewohner
## PAUSEN (siehe Kopf): Anteil einer Etage, der gleichzeitig weg sein darf (aufgerundet)
const BREAK_SHARE := 1.0 / 3.0

const SEED_OFFSET := 5527            # eigener Würfel (floor_life hat 5519, der Detailpass 9137)
const AREA_PER_PERSON := Vector2(120.0, 180.0)  # m² je Person, je Etage einmal gewürfelt
const MIN_PEOPLE := 2
const MIN_WALK_AREA := 60.0          # ab dieser Grundfläche läuft auf einer Etage mit Agent mindestens einer herum
## Decke je Etage, Bewohner aus floor_life eingerechnet: 14 x 0,26 ms = 3,6 ms, das ist der Preis, den eine
## einzelne Etage kosten darf.
const MAX_PER_FLOOR := 14
## Decke über alle Etagen zusammen (siehe Kopf): nie mehr WACHE Figuren aus diesem Skript als eine volle Etage.
## Stillgelegte Etagen (Schonfrist) zählen nicht – sie kosten weder Physik noch Ausweichen.
const MAX_TOTAL := 14
const INSIDE_BIAS_MAX := 4           # Stadtleben: höchstens so viele „Hineingegangene“ zusätzlich im öffentlichen Erdgeschoss
const CITY_LIFE_NODE := "CityLife"
const LEAVE_AFTER := 6.0             # Schonfrist: kurz hoch und wieder runter würfelt die Etage nicht neu
const TICK := 0.25                   # ein Takt für alles: Agenten suchen, Leute steuern
## Eine Figur je so vielen Sekunden: Der Bau einer Figur (rund 30 Meshes) kostet gemessen 0,9–1,3 ms, 14 in
## einem Frame wären ein sichtbarer Hakler. So stehen sie nach gut einer halben Sekunde – während der
## Aufzug noch fährt bzw. das Haus noch aufblendet (building_interiors.FADE_DURATION 0,6 s).
const SPAWN_INTERVAL := 0.04
const POOL_TRIES := 25               # so oft (je SPAWN_INTERVAL) wird auf die Navigation einer frischen Etage gewartet
const STANDER_SHARE := 0.3           # so viele stehen überwiegend an ihrem Stammpunkt
const FEMALE_SHARE := 0.45   # gewürfelt wird für alle, Frau wird nur, wer zivil oder Unguided ist (Config.can_be_female, Nutzer 2026-10-13)
## FRAKTIONEN IM HAUS. Drinnen liefen nur Zivilisten, Ärzte und Hostessen herum – die halbe Stadt (Unguided,
## Miliz, Kirche, fremdes Syndikat, Polizei) kam nur auf der Straße vor. Der Anteil je Etage hängt am VIERTEL
## (districts.gd führt seine "roles"-Gewichte schon für die Straßenbevölkerung) und am BAUTYP: In der
## Datenfestung sitzt Konzernsicherheit, im Club stehen Unguided, in der Klinik Polizei am Eingang.
## Bewaffnet wie draußen (crowd.spawn_unit mit Waffe) – npc_combat behandelt sie danach wie jede andere
## Fraktionsfigur, samt Feindschaften untereinander.
const FACTION_SHARE := 0.32        # so viel der Leute einer Etage gehört einer Fraktion an
const FACTION_HEALTH := 80.0       # Fraktionsfiguren tragen Schutz (Zivilisten: HEALTH)
## Zusatzgewichte je Bautyp, addiert auf die Gewichte des Viertels.
const TYPE_ROLES := {
	"datenfestung": {Config.ROLE_SOLDIER: 2.0, Config.ROLE_RIVAL_AGENT: 2.5},
	"klinik": {Config.ROLE_POLICE: 1.5, Config.ROLE_ZEALOT: 0.8},
	"kaufhaus": {Config.ROLE_POLICE: 1.2, Config.ROLE_PUNK: 1.0},
	"wohnsilo": {Config.ROLE_PUNK: 2.0, Config.ROLE_ZEALOT: 0.6},
	"turm": {Config.ROLE_RIVAL_AGENT: 2.0, Config.ROLE_SOLDIER: 1.0},
	"stripclub": {Config.ROLE_PUNK: 2.5},
	"ripperdoc": {Config.ROLE_PUNK: 1.5},
	# Das große Cyber Lab (building_types "cyberlab", Nutzer 2026-10-12) zieht dieselbe Kundschaft an wie früher der kleine Laden
	"cyberlab": {Config.ROLE_PUNK: 1.5},
	"pfandhaus": {Config.ROLE_PUNK: 1.5},
}
## Zusatzgewichte je NUTZUNG der Etage (Bar und Club ziehen anderes Publikum an als eine Büroetage).
const USE_ROLES := {
	"club": {Config.ROLE_PUNK: 2.5, Config.ROLE_RIVAL_AGENT: 0.8},
	"bar": {Config.ROLE_PUNK: 1.8, Config.ROLE_SOLDIER: 0.6},
	"server": {Config.ROLE_SOLDIER: 1.5, Config.ROLE_RIVAL_AGENT: 1.2},
	"lab": {Config.ROLE_RIVAL_AGENT: 1.0},
	"storage": {Config.ROLE_PUNK: 1.2, Config.ROLE_SOLDIER: 0.8},
	"klinik": {Config.ROLE_POLICE: 1.0},
	"verkauf": {Config.ROLE_POLICE: 0.8, Config.ROLE_PUNK: 0.8},
}
## Grundgewichte, damit auch ein Viertel ohne eigene "roles" jede Fraktion sehen kann.
const BASE_ROLES := {
	Config.ROLE_PUNK: 0.8, Config.ROLE_POLICE: 0.6, Config.ROLE_SOLDIER: 0.5,
	Config.ROLE_ZEALOT: 0.4, Config.ROLE_RIVAL_AGENT: 0.5,
}
## Waffen je Rolle – wie die Fensterposten (lookouts.WINDOW_WEAPONS): drinnen wird auf kurze Distanz gekämpft.
const ROLE_WEAPONS := {
	Config.ROLE_POLICE: ["uzi", "uzi"],   # nur Uzi (Nutzer 2026-10-21: „Standardwaffen der Polizei nur noch Uzi, sie sind schon stark genug“) – gleiche Länge, gleiche Würfelfolge
	Config.ROLE_SOLDIER: ["minigun", "pulse_laser"],
	Config.ROLE_RIVAL_AGENT: ["pulse_laser", "uzi"],
	Config.ROLE_PUNK: ["uzi", "uzi", "flamer"],
	Config.ROLE_ZEALOT: ["electron_mace", "pulse_laser"],
	Config.ROLE_PRIEST: ["plasma_lance"],
}
const LOOP_SPOTS := Vector2i(3, 6)   # Stehpunkte je Runde
const LINGER := Vector2(2.0, 8.0)    # Aufenthalt an einem Punkt der Runde
const HOME_LINGER := Vector2(10.0, 25.0)  # Aufenthalt eines Stehenden an seinem Stammpunkt
const STUCK_AFTER := 4.0             # so lange ohne Fortschritt, dann das nächste Ziel
const PROGRESS_STEP := 0.5           # ab so viel Weg zählt es als Fortschritt
const DETOUR_TRIES := 3              # so viele fremde Punkte werden probiert, wenn zu keinem der Runde ein Weg führt
const WALK_SPEED := Vector2(1.3, 1.8)  # drinnen wird geschlendert (Straße: Config.NPC_SPEED 2,2)
const HEALTH := 40.0
const TURN_TIME := 0.5               # Drehung zum Möbel
## --- Wegraster (siehe Kopf) ---
const CELL := 0.5                    # Rasterweite: fein genug für einen 1,2-m-Gang, 106 x 106 Zellen im Blockhaus
## Möbel und Wände wachsen um so viel: Gesperrt ist eine Zelle, deren MITTE so nah an einer Stellfläche liegt.
## Knapper als der Figurenradius (0,35), mit Absicht: Mit 0,3 waren die Gänge zwischen Regalreihen zu – auf
## zwei Verkaufsetagen hingen nur 17 bzw. 18 von 48 Stehpunkten zusammen, in einer Bar 7 von 11. Mit 0,2 sind
## es 48 von 48 und 11 von 11. Wer dabei eine Tischkante streift, gleitet an ihr entlang (move_and_slide) –
## er läuft ja parallel zu ihr.
const BODY_MARGIN := 0.2
const BORDER_CELLS := 2              # Rand an der Fassade: Dort endet die Navigation (Wand 0,3 + Abstand 0,5 m)
const LOOKAHEAD := 16                # so viele Zellen (8 m) wird beim Glätten höchstens zu einer Geraden gezogen
const HOP_MARGIN := 0.5              # siehe _hop_reach

## Wer auf welcher Nutzung herumläuft. "doctor" / "hostess": Anteil der Rolle (Rest Zivilisten – Kittel gibt
## es als Rolle, Anzüge nicht, siehe humanoid_builder), "density": Faktor auf die Kopfzahl, "bend": so oft
## bückt sich jemand beim Stehenbleiben (Techniker am Rack, Kundin am unteren Regal).
const USE_PROFILE := {
	"office": {"density": 1.0},
	"flat": {"density": 0.7},
	"lab": {"doctor": 0.7, "density": 1.0, "bend": 0.15},
	"klinik": {"doctor": 0.45, "density": 1.1},          # Kittel plus Patienten
	"shop": {"density": 1.25, "bend": 0.25},
	"verkauf": {"density": 1.25, "bend": 0.25},
	"bar": {"hostess": 0.15, "density": 1.25},
	"club": {"hostess": 0.25, "density": 1.4},
	"server": {"doctor": 0.3, "density": 0.6, "bend": 0.35},  # Techniker, ein Teil im Kittel
	"storage": {"density": 0.6, "bend": 0.35},
}
## Private Erdgeschosse bleiben leere Lobbys: so oft steht dort niemand (< x), einer (< y), sonst zwei.
const PRIVATE_LOBBY := Vector2(0.35, 0.75)
## Merkmal des OP-Teams im Cyber Lab (surgery_crew.CREW_META): solange es steht, führt surgery_crew.gd die Figur
const CREW_META := "surgery_crew"

enum State { LINGER, WALK, PANIC, AWAY }


## Eine Person der Etage.
class Dweller:
	var node: Pedestrian
	var index := 0
	var loop: Array = []         # Indizes in Crowd.spots
	var at := 0                  # Stelle in der Runde
	var claim := -1              # beanspruchter Stehpunkt (Index in spots), -1 = keiner
	var stander := false
	var state := State.LINGER
	var timer := 0.0
	var route := PackedVector3Array()  # geglätteter Weg zum Ziel, letzter Punkt = Ziel
	var hop := 0                 # Stück des Wegs, das gerade gelaufen wird
	var mark := Vector3.ZERO     # letzte Stelle, an der es voranging
	var stall := 0.0
	var walked := false          # hatte seit dem Erscheinen mindestens ein Laufziel (für Tests)


## Das Gewimmel einer Etage.
class Crowd:
	var entry
	var level := 0
	var key := ""
	var rng := RandomNumberGenerator.new()
	var pool_state := 0          # Zustand des Würfels VOR dem Würfeln der Stehpunkte (für Wiederholungen)
	var plans: Array = []        # je Person {"role", "female", "height", "speed", "stander", "seed", "loop"}
	var wanted := 0              # Kopfzahl der Etage, Bewohner aus floor_life noch eingerechnet
	var spots: Array = []        # building_interiors.free_spots()
	var grid: AStarGrid2D        # Wegraster (siehe Kopf)
	var origin := Vector2.ZERO   # Weltpunkt (x, z) der Ecke von Zelle (0, 0)
	var people: Array = []       # Dweller
	var claimed := {}            # Stehpunkt-Index -> Dweller
	var group := PackedInt32Array()  # je Stehpunkt sein Vorgänger in der Gruppe (siehe _joined): wer hängt mit wem zusammen
	var apart: Array[Vector2i] = []  # Paare von Stehpunkten, zwischen denen nachweislich KEIN Weg führt
	var present := {}            # Personennummer -> Dweller: wer gerade da ist
	var frozen := false          # Schonfrist: Die Leute stehen still und kosten nichts (_freeze)
	var tries := 0
	var idle := 0.0              # Sekunden ohne Agent auf der Etage
	var bend := 0.0


var _interiors
var _crowd
var _squad
var _life                        # floor_life.gd: resident_count(), release_empty()
var _crowds := {}                # Schlüssel (Gebäude_Etage) -> Crowd
var _gone := {}                  # Schlüssel -> {Personennummer: true}: tot oder mitgenommen, kommt nie wieder
var _tick := 0.0
var _spawn_timer := 0.0
var _filling := false
var _serial := 0
var _stats := {"peak": 0, "spawned": 0, "removed": 0, "plan_usec": 0, "spots_usec": 0, "grid_usec": 0, "spawn_usec_max": 0,
	"unstuck": 0, "fled": 0, "routes": 0, "no_route": 0, "detours": 0, "blind": 0, "route_usec_max": 0, "route_usec_sum": 0}


func _init() -> void:
	name = "FloorCrowd"


func setup(interiors, crowd, squad, life) -> void:
	_interiors = interiors
	_crowd = crowd
	_squad = squad
	_life = life


## Beim nächsten Frame prüfen statt erst im Takt (floor_life ruft das bei door_passed und floor_changed).
func poke() -> void:
	_tick = 0.0


func _process(delta: float) -> void:
	if _interiors == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_scan()
		for crowd: Crowd in _crowds.values():
			if not crowd.frozen:
				_steer(crowd)
	if _filling:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = SPAWN_INTERVAL
			_fill_one()


# ==============================================================================
#  WO STEHT EIN AGENT?
# ==============================================================================

## Etagen mit Agent bekommen ihr Gewimmel, Etagen ohne zählen die Schonfrist herunter. Ein Haus ohne
## lebenden Agenten wird sofort geräumt – auch wenn der letzte nicht hinausging, sondern starb: door_passed
## kommt dann nie, und die Bewohner (die das Haus als beobachtete Figuren offen halten) blieben für immer.
func _scan() -> void:
	var active := {}
	var houses := {}
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps (ein Trupp: wie squad.agents)
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		var entry = _interiors.building_of(agent)
		if entry == null or not is_instance_valid(entry.body):
			continue
		houses[entry.body.get_instance_id()] = true
		var level: int = _interiors.floor_of(agent)
		if level < 0 or level >= int(entry.floor_count):
			continue  # draußen bzw. auf dem Dach: dort arbeitet niemand
		var key := _key(entry, level)
		active[key] = true
		if not _crowds.has(key) and entry.floors.has(level) and not PlayerHq.is_hq(entry):
			_crowds[key] = _plan(entry, level)
	_filling = false
	for key: String in _crowds.keys():
		var crowd: Crowd = _crowds[key]
		var standing: bool = is_instance_valid(crowd.entry.body) and _interiors.entries.has(crowd.entry)
		if not standing or not houses.has(int(key.split("_")[0])) or PlayerHq.is_hq(crowd.entry):
			_dissolve(key)
			continue
		if active.has(key):
			crowd.idle = 0.0
			if crowd.frozen:
				_freeze(crowd, false)
			if _missing(crowd) >= 0:
				_filling = true
		else:
			crowd.idle += TICK
			if not crowd.frozen:
				_freeze(crowd, true)
			if crowd.idle >= LEAVE_AFTER:
				_dissolve(key)
	if _life != null:
		_life.release_empty(houses)


## Alle Gewimmel in Häusern ohne Agent sofort auflösen (floor_life._check_empty beim Verlassen des Hauses).
func clear_except(houses: Dictionary) -> void:
	for key: String in _crowds.keys():
		if not houses.has(int(key.split("_")[0])):
			_dissolve(key)


static func _key(entry, level: int) -> String:
	return "%d_%d" % [entry.body.get_instance_id(), level]


# ==============================================================================
#  WER IST DA?
# ==============================================================================

## Die Leute einer Etage auswürfeln – noch ohne Figuren und ohne Stehpunkte (die kommen in _fill_one, wenn
## die Navigation der Etage beim Server ist). Reihenfolge der Züge ist fest: Kopfzahl, dann je Person Rolle,
## Geschlecht, Größe, Tempo, Steher. Erst DANACH die Stehpunkte – deren Zahl an Würfen hängt an den Möbeln.
func _plan(entry, level: int) -> Crowd:
	var started := Time.get_ticks_usec()
	if _life != null and _life.has_method("drop_leavers"):
		_life.drop_leavers(_key(entry, level))   # Pausengänger der letzten Auflösung (siehe Kopf) – gleich erscheint er neu
	var crowd := Crowd.new()
	crowd.entry = entry
	crowd.level = level
	crowd.key = _key(entry, level)
	var at: Vector3 = entry.body.global_position
	var base: int = hash(Vector3i(roundi(at.x * 10.0), level, roundi(at.z * 10.0))) + SEED_OFFSET
	crowd.rng.seed = base
	var storey = entry.floors.get(level)
	var use: String = String(storey.use) if storey != null else ""
	var profile: Dictionary = USE_PROFILE.get(use, {})
	crowd.bend = float(profile.get("bend", 0.0))

	var size: Vector3 = entry.size
	var density := crowd.rng.randf_range(AREA_PER_PERSON.x, AREA_PER_PERSON.y)
	var lobby_roll := crowd.rng.randf()
	var wanted := clampi(roundi(size.x * size.z * float(profile.get("density", 1.0)) / density), MIN_PEOPLE, MAX_PER_FLOOR)
	if level == 0:
		if String(entry.faction) != "":
			wanted = 0   # Zentrale: unten stehen die Wachen von faction_squads, keine Laufkundschaft
		elif not bool(entry.public):
			wanted = 0 if lobby_roll < PRIVATE_LOBBY.x else (1 if lobby_roll < PRIVATE_LOBBY.y else 2)
		else:
			# Stadtleben (siehe Kopf): wer von der Straße hineinging, ist da. Die zusätzlichen Leute würfeln HINTER den anderen (die
			# Folge der ersten bleibt gleich), die Decke der Etage gilt weiter.
			wanted = clampi(wanted + mini(_inside_count(entry), INSIDE_BIAS_MAX), MIN_PEOPLE, MAX_PER_FLOOR)
	crowd.wanted = wanted
	var factions := _faction_weights(entry, use)
	for i in wanted:
		var role := Config.ROLE_CIVILIAN
		var roll := crowd.rng.randf()
		if roll < float(profile.get("doctor", 0.0)):
			role = Config.ROLE_DOCTOR
		elif roll < float(profile.get("doctor", 0.0)) + float(profile.get("hostess", 0.0)):
			role = Config.ROLE_HOSTESS
		elif not factions.is_empty() and crowd.rng.randf() < FACTION_SHARE:
			role = _pick_role(factions, crowd.rng)
		var female := (crowd.rng.randf() < FEMALE_SHARE or role == Config.ROLE_HOSTESS) and Config.can_be_female(role)
		var tall := crowd.rng.randf()
		crowd.plans.append({
			"role": role,
			"female": female,
			"height": lerpf(1.55, 1.75, tall) if female else lerpf(1.7, 1.9, tall),
			"speed": crowd.rng.randf_range(WALK_SPEED.x, WALK_SPEED.y),
			# Nummer 0 läuft immer: Auf kleinen Etagen ist sie die einzige, und die soll kein Steher sein
			"stander": crowd.rng.randf() < STANDER_SHARE and i > 0,
			"seed": hash([base, i]),
			"weapon": _weapon_for(role, crowd.rng),
		})
	crowd.pool_state = crowd.rng.state
	_stats["plan_usec"] = maxi(int(_stats["plan_usec"]), Time.get_ticks_usec() - started)
	return crowd


## Gewichte der Fraktionsrollen für dieses Haus: Grundgewichte + Viertel (districts.gd "roles") + Bautyp + Nutzung.
## Eine Fraktionszentrale bekommt keine fremden Fraktionen ins Haus – dort stehen die eigenen Wachen
## (faction_squads.gd), und ein Unguided mitten in der Polizeizentrale wäre ein Dauergefecht.
static func _faction_weights(entry, use: String) -> Dictionary:
	if String(entry.faction) != "":
		return {}
	var weights := BASE_ROLES.duplicate()
	var district: Dictionary = Districts.info(Districts.at_position(entry.body.global_position))
	for table: Dictionary in [district.get("roles", {}), TYPE_ROLES.get(String(entry.type_key), {}), USE_ROLES.get(use, {})]:
		for role in table:
			weights[role] = float(weights.get(role, 0.0)) + float(table[role])
	return weights


## Eine Rolle nach Gewicht ziehen.
static func _pick_role(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for role in weights:
		total += float(weights[role])
	if total <= 0.0:
		return Config.ROLE_CIVILIAN
	var pick := rng.randf() * total
	for role in weights:
		pick -= float(weights[role])
		if pick <= 0.0:
			return String(role)
	return Config.ROLE_CIVILIAN


## Waffe einer Rolle (Zivilisten, Ärzte und Hostessen tragen keine).
static func _weapon_for(role: String, rng: RandomNumberGenerator) -> String:
	var pool: Array = ROLE_WEAPONS.get(role, [])
	if pool.is_empty():
		return ""
	return String(pool[rng.randi() % pool.size()])


## Stehpunkte der Etage würfeln. false = die Navigation der Etage ist noch nicht beim Server (frisch gebaut),
## gleich noch einmal fragen. Ein eigener Schritt, getrennt von _finish_pool: Beides zusammen kostete gemessen
## bis 4,1 ms in einem Frame (Punkte bis 2,8, Raster 0,7, dazu der Einzug der Stehenden aus floor_life).
func _make_spots(crowd: Crowd) -> bool:
	var started := Time.get_ticks_usec()
	crowd.rng.state = crowd.pool_state  # jede Wiederholung würfelt dieselben Punkte
	crowd.spots = _interiors.free_spots(crowd.entry, crowd.level, clampi(crowd.plans.size() * 3 + 6, 12, 48), crowd.rng)
	_stats["spots_usec"] = maxi(int(_stats["spots_usec"]), Time.get_ticks_usec() - started)
	return not crowd.spots.is_empty()


## Das Wegraster bauen, die Kopfzahl festlegen und jeder Person ihre Runde geben.
func _finish_pool(crowd: Crowd) -> void:
	var started := Time.get_ticks_usec()
	var people := crowd.plans.size()
	_make_grid(crowd)
	# Die Stehenden aus floor_life gehören zur Etage und zählen in ihre Decke. ERST HIER gefragt: Die Frage
	# lässt floor_life die Etage beziehen, und das geht nur mit fertiger Navigation (floor_points) – die steht
	# jetzt, sonst wäre die Punkteliste leer geblieben. Gekürzt wird von hinten, die Übrigen bleiben dieselben.
	var residents: int = _life.resident_count(crowd.entry, crowd.level) if _life != null else 0
	# ... aber EINER LÄUFT IMMER, sobald die Etage dafür groß genug ist: In einem 15x15-m-Haus (225 m², Kopfzahl
	# 2) füllten die zwei Stehenden die Etage schon aus – gemessen 0 Läufer, und der Spieler wollte ja gerade
	# Leute, die herumlaufen.
	var size: Vector3 = crowd.entry.size
	var walkers := 1 if crowd.level > 0 and size.x * size.z >= MIN_WALK_AREA else 0
	people = mini(people, maxi(crowd.wanted - residents, walkers))
	# Ein Punkt mehr als Leute: Jeder Punkt gehört immer nur einem (claimed), und ohne freien Punkt geht
	# niemand mehr irgendwohin. Auf einer winzigen, vollgestellten Etage also lieber weniger Leute.
	people = mini(people, maxi(crowd.spots.size() - 1, 1))
	crowd.plans.resize(people)
	# Startpunkte: jeder einen eigenen
	var order: Array = range(crowd.spots.size())
	for i in range(order.size() - 1, 0, -1):
		var j := crowd.rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap
	for i in crowd.plans.size():
		var plan: Dictionary = crowd.plans[i]
		plan["loop"] = _make_loop(crowd, int(order[i]), bool(plan["stander"]))
	crowd.group.resize(crowd.spots.size())
	for i in crowd.spots.size():
		crowd.group[i] = i
	_stats["plan_usec"] = maxi(int(_stats["plan_usec"]), Time.get_ticks_usec() - started)


## Runde einer Person. Läufer: jeder nächste Punkt ist der FERNSTE von drei gewürfelten – so führt die Runde
## quer über die Etage und durch mehrere Räume statt um den eigenen Schreibtisch. Steher: der Stammpunkt und
## ein, zwei Punkte in der Nähe (Kaffee holen), falls es welche gibt.
func _make_loop(crowd: Crowd, start: int, stander: bool) -> Array:
	var loop: Array = [start]
	var spots := crowd.spots
	if stander:
		var home: Vector3 = spots[start]["at"]
		var near: Array = []
		for i in spots.size():
			if i != start and home.distance_to(spots[i]["at"]) < 7.0:
				near.append(i)
		for n in mini(near.size(), crowd.rng.randi_range(1, 2)):
			loop.append(near.pop_at(crowd.rng.randi_range(0, near.size() - 1)))
		return loop
	var length := crowd.rng.randi_range(LOOP_SPOTS.x, LOOP_SPOTS.y)
	while loop.size() < mini(length, spots.size()):
		var last: Vector3 = spots[loop[loop.size() - 1]]["at"]
		var best := -1
		var best_distance := -1.0
		for n in 3:
			var candidate := crowd.rng.randi_range(0, spots.size() - 1)
			if loop.has(candidate):
				continue
			var distance := last.distance_to(spots[candidate]["at"])
			if distance > best_distance:
				best_distance = distance
				best = candidate
		if best < 0:
			for i in spots.size():  # dreimal Pech: den ersten freien nehmen
				if not loop.has(i):
					best = i
					break
		if best < 0:
			break
		loop.append(best)
	return loop


# ==============================================================================
#  WEGRASTER
# ==============================================================================

## Raster der Etage: gesperrt sind der Rand an der Fassade, die Trennwände und alle SCHWEREN Möbel (nur die
## haben Kollision; Leichtes wird durchlaufen), jeweils um BODY_MARGIN gewachsen. Gemessen 0,5–1,5 ms für
## eine 53x53-m-Etage – einmal je Besuch, im selben Frame wie die Stehpunkte.
## Eine Momentaufnahme: Was der Spieler danach zerschießt, bleibt für die Leute ein Hindernis. Das ist
## harmlos (sie gehen um Trümmer herum) und erspart es, jedem Möbel nachzulaufen.
func _make_grid(crowd: Crowd) -> void:
	var started := Time.get_ticks_usec()
	var size: Vector3 = crowd.entry.size
	var center: Vector3 = crowd.entry.body.global_position
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, maxi(ceili(size.x / CELL), 1), maxi(ceili(size.z / CELL), 1))
	grid.cell_size = Vector2(CELL, CELL)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES  # nicht schräg zwischen zwei Tischecken hindurch
	grid.update()
	crowd.grid = grid
	crowd.origin = Vector2(center.x - size.x / 2.0, center.z - size.z / 2.0)
	var w := grid.region.size.x
	var h := grid.region.size.y
	if w > 4 * BORDER_CELLS and h > 4 * BORDER_CELLS:
		grid.fill_solid_region(Rect2i(0, 0, w, BORDER_CELLS))
		grid.fill_solid_region(Rect2i(0, h - BORDER_CELLS, w, BORDER_CELLS))
		grid.fill_solid_region(Rect2i(0, 0, BORDER_CELLS, h))
		grid.fill_solid_region(Rect2i(w - BORDER_CELLS, 0, BORDER_CELLS, h))
	var storey = crowd.entry.floors.get(crowd.level)
	if storey == null:
		return
	for wall: Dictionary in storey.walls:
		var c: Vector2 = wall["center"]
		var half: Vector2 = wall["half"]
		# Wände wachsen nur in ihrer DICKE: In der Länge endet eine Wand an der Türöffnung, und die ist kaum
		# breiter als zwei Zellen – rundum gewachsen wäre jede Tür zu (gemessen: zu 14 von 29 Zielen einer
		# Wohnetage gab es keinen Weg).
		var along_x := half.x >= half.y
		_block(crowd, Rect2(Vector2(center.x, center.z) + c - half, half * 2.0),
			Vector2(0.0, BODY_MARGIN) if along_x else Vector2(BODY_MARGIN, 0.0))
	for list: Array in [storey.furniture_props, storey.detail_props]:
		for prop in list:
			if prop != null and prop.heavy and not prop.removed and not prop.destroyed:
				_block(crowd, prop.rect, Vector2(BODY_MARGIN, BODY_MARGIN))
	_stats["grid_usec"] = maxi(int(_stats["grid_usec"]), Time.get_ticks_usec() - started)


## Alle Zellen sperren, deren Mitte in rect plus margin (je Achse) liegt (Weltkoordinaten x/z).
func _block(crowd: Crowd, rect: Rect2, margin: Vector2) -> void:
	var grown := Rect2(rect.position - margin, rect.size + margin * 2.0)
	var low := Vector2i(ceili((grown.position.x - crowd.origin.x) / CELL - 0.5), ceili((grown.position.y - crowd.origin.y) / CELL - 0.5))
	var high := Vector2i(floori((grown.end.x - crowd.origin.x) / CELL - 0.5), floori((grown.end.y - crowd.origin.y) / CELL - 0.5))
	var area := Rect2i(low, high - low + Vector2i.ONE).intersection(crowd.grid.region)
	if area.size.x > 0 and area.size.y > 0:
		crowd.grid.fill_solid_region(area)


func _cell(crowd: Crowd, at: Vector3) -> Vector2i:
	return Vector2i(floori((at.x - crowd.origin.x) / CELL), floori((at.z - crowd.origin.y) / CELL))


func _cell_center(crowd: Crowd, cell: Vector2i, y: float) -> Vector3:
	return Vector3(crowd.origin.x + (float(cell.x) + 0.5) * CELL, y, crowd.origin.y + (float(cell.y) + 0.5) * CELL)


## Weg von from nach to um Möbel und Wände herum, geglättet zu wenigen geraden Stücken; der letzte Punkt ist
## to selbst. Leer = kein Weg (Ziel eingeschlossen, Start außerhalb des Hauses).
## Glätten: vom Ankerpunkt aus die fernste Zelle des Rasterwegs suchen (höchstens LOOKAHEAD voraus), zu der
## die gerade Linie frei ist. Ohne das liefe die Figur den Treppenstufen des Rasters nach.
func _route(crowd: Crowd, from: Vector3, to: Vector3) -> PackedVector3Array:
	var started := Time.get_ticks_usec()
	var result := PackedVector3Array()
	var grid := crowd.grid
	_stats["routes"] = int(_stats["routes"]) + 1
	if grid != null:
		var a := _free_cell(crowd, _cell(crowd, from))
		var b := _free_cell(crowd, _cell(crowd, to))
		if a.x >= 0 and b.x >= 0:
			var cells: Array[Vector2i] = grid.get_id_path(a, b)
			var anchor := 0
			while anchor < cells.size() - 1:
				var far := anchor + 1
				var probe := mini(anchor + LOOKAHEAD, cells.size() - 1)
				while probe > far:
					if _line_free(grid, cells[anchor], cells[probe]):
						far = probe
						break
					probe -= 2
				if far < cells.size() - 1:
					result.append(_cell_center(crowd, cells[far], to.y))
				anchor = far
			if cells.size() > 0:
				result.append(to)
	if result.is_empty():
		_stats["no_route"] = int(_stats["no_route"]) + 1
	var spent := Time.get_ticks_usec() - started
	_stats["route_usec_max"] = maxi(int(_stats["route_usec_max"]), spent)
	_stats["route_usec_sum"] = int(_stats["route_usec_sum"]) + spent
	return result


## Die Zelle selbst, wenn sie frei ist – sonst die nächste freie im Umkreis von zwei Zellen (wer an einer
## Tischkante klemmt, steht mit dem Mittelpunkt schon in der gewachsenen Sperrfläche). (-1, -1) = keine.
func _free_cell(crowd: Crowd, cell: Vector2i) -> Vector2i:
	var grid := crowd.grid
	if grid.is_in_boundsv(cell) and not grid.is_point_solid(cell):
		return cell
	var best := Vector2i(-1, -1)
	var best_distance := 99
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var other := cell + Vector2i(dx, dz)
			var distance := dx * dx + dz * dz
			if distance < best_distance and grid.is_in_boundsv(other) and not grid.is_point_solid(other):
				best_distance = distance
				best = other
	return best


## Ist die gerade Linie zwischen zwei Zellmitten frei? Abgetastet in halben Zellen.
static func _line_free(grid: AStarGrid2D, a: Vector2i, b: Vector2i) -> bool:
	var delta := Vector2(b - a)
	var steps := maxi(ceili(delta.length() * 2.0), 1)
	for s in range(1, steps):
		var p := Vector2(a) + delta * (float(s) / float(steps))
		if grid.is_point_solid(Vector2i(roundi(p.x), roundi(p.y))):
			return false
	return true


# ==============================================================================
#  ERSCHEINEN UND GEHEN
# ==============================================================================

## Eine Figur je Aufruf – auf der Etage mit dem höchsten Rang, der noch jemand fehlt. Ist die Decke erreicht,
## muss dafür einer von einer Etage mit NIEDRIGEREM Rang gehen; gibt es keine, erscheint niemand.
func _fill_one() -> void:
	var target: Crowd = null
	var target_rank := 0
	for crowd: Crowd in _crowds.values():
		var rank := _rank(crowd)
		if rank <= target_rank or crowd.plans.is_empty():
			continue  # stillgelegte Etagen (Rang 0) werden nicht aufgefüllt
		if crowd.spots.is_empty():
			if crowd.tries >= POOL_TRIES:
				crowd.plans.clear()  # Etage ohne begehbare Fläche (Technikgeschoss): aufgeben, nicht ewig fragen
				continue
			crowd.tries += 1
			_make_spots(crowd)
			return  # ein teurer Schritt je Aufruf: Punkte, dann Raster, dann die Figuren eine nach der anderen
		if crowd.grid == null:
			_finish_pool(crowd)
			return
		if _missing(crowd) < 0:
			continue
		target = crowd
		target_rank = rank
	if target == null:
		return
	if _total() >= MAX_TOTAL and not _thin(target_rank):
		return
	_appear(target, _missing(target))


## Rang einer Etage im Streit um die Decke: 2 = ein Agent steht dort UND sie ist die gezeigte Etage des Hauses
## (die des ausgewählten Agenten, building_interiors._level_to_show), 1 = Agent dort, aber eine andere Etage
## ist aufgeschnitten (man sieht die Leute nur in der Röntgen-Ansicht), 0 = Schonfrist (stillgelegt).
func _rank(crowd: Crowd) -> int:
	if crowd.frozen or crowd.idle > 0.0:
		return 0
	return 2 if int(crowd.entry.shown_floor) == crowd.level else 1


## Erste Personennummer, die fehlt und wiederkommen darf; -1 = alle da (oder tot bzw. mitgenommen).
func _missing(crowd: Crowd) -> int:
	var gone: Dictionary = _gone.get(crowd.key, {})
	for i in crowd.plans.size():
		if not crowd.present.has(i) and not gone.has(i):
			return i
	return -1


## Platz unter der Decke schaffen: Von der WACHEN Etage mit dem niedrigsten Rang unter below geht der zuletzt
## Erschienene. Er ist nicht tot und kommt wieder, sobald seine Etage wieder an der Reihe ist.
func _thin(below: int) -> bool:
	var victim: Crowd = null
	var victim_rank := below
	for crowd: Crowd in _crowds.values():
		var rank := _rank(crowd)
		if rank < victim_rank and not crowd.frozen and not crowd.people.is_empty():
			victim = crowd
			victim_rank = rank
	if victim == null:
		return false
	for i in range(victim.people.size() - 1, -1, -1):
		var dweller: Dweller = victim.people[i]
		var person := dweller.node
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null or BreakRoles.on_break(person) \
				or (_life != null and _life.has_method("is_returning") and _life.is_returning(person)):
			continue
		_release(victim, dweller)
		victim.present.erase(dweller.index)
		victim.people.remove_at(i)
		_crowd.remove_person(person)
		_stats["removed"] = int(_stats["removed"]) + 1
		return true
	return false


## Wache Figuren aus diesem Skript. Stillgelegte Etagen zählen nicht (siehe MAX_TOTAL).
func _total() -> int:
	var total := 0
	for crowd: Crowd in _crowds.values():
		if not crowd.frozen:
			total += crowd.people.size()
	return total


## Eine Etage stilllegen oder wieder anlaufen lassen (siehe Kopf). Still heißt: kein _physics_process, kein
## Ausweichen (das stößt der Navigationsserver sonst auch bei abgeschalteten Knoten an), Tweens der Figur
## halten mit an. Ziel, Runde und Zustand bleiben stehen und laufen beim Wecken einfach weiter.
func _freeze(crowd: Crowd, on: bool) -> void:
	crowd.frozen = on
	for dweller: Dweller in crowd.people:
		var person := dweller.node
		if not is_instance_valid(person) or person.is_dead:
			continue
		# Ein Gefolgsmann wird NIE stillgelegt: Er geht mit dem Trupp aus der Etage, und die Schonfrist beginnt
		# genau dann, wenn der letzte Agent sie verlässt – er stünde als Standbild ohne Physik auf der alten
		# Etage, bis sie sich auflöst. _steer nimmt ihn beim nächsten Takt ganz aus dem Gewimmel; dieser Fall
		# ist die Lücke dazwischen (Bekehrung und Etagenwechsel im selben Viertelsekunden-Takt).
		if on and person.persuaded_by != null:
			continue
		if on and (BreakRoles.on_break(person) or (_life != null and _life.has_method("is_returning") and _life.is_returning(person))):
			continue   # in der Pause (siehe Kopf): steht womöglich draußen – ein Standbild auf der Straße wäre schlimmer
		if on:
			person.velocity = Vector3.ZERO
			person.nav_agent.velocity = Vector3.ZERO
			person.nav_agent.avoidance_enabled = false
			person.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			person.process_mode = Node.PROCESS_MODE_INHERIT
			person.nav_agent.avoidance_enabled = not person.is_down
			dweller.mark = person.global_position
			dweller.stall = 0.0


func _appear(crowd: Crowd, index: int) -> void:
	var started := Time.get_ticks_usec()
	var plan: Dictionary = crowd.plans[index]
	var loop: Array = plan["loop"]
	var start := int(loop[0])
	var spot: Dictionary = crowd.spots[start]
	var person := _build_person(plan, spot["at"])
	if person == null:
		return
	person.set_meta("floor_crowd", crowd.key)
	person.set_meta("look_seed", int(plan["seed"]))
	_interiors.watch_resident(person, crowd.entry, crowd.level)
	person.move_to(spot["at"])

	var dweller := Dweller.new()
	dweller.node = person
	dweller.index = index
	dweller.loop = loop
	dweller.stander = bool(plan["stander"])
	if not crowd.claimed.has(start):          # beim Wiederkommen kann der Startpunkt gerade besetzt sein
		dweller.claim = start
		crowd.claimed[start] = dweller
	dweller.mark = person.global_position
	# nicht alle im selben Augenblick losgehen: Wer steht, steht; die Läufer brechen über 4 s verteilt auf
	dweller.timer = crowd.rng.randf_range(HOME_LINGER.x, HOME_LINGER.y) * 0.5 if dweller.stander \
		else crowd.rng.randf_range(0.2, 4.0)
	_face(person, spot["face"], true)
	crowd.people.append(dweller)
	crowd.present[index] = dweller
	BreakRoles.register(person, "resident", {
		"group": "floor:" + crowd.key,
		"cap": BREAK_SHARE,
		"home": spot["at"],
		"entry": crowd.entry,
		"floor": crowd.level,
		"key": "crowd:%s:%d" % [crowd.key, index],
		"activities": ["smoke", "lunch"],
		"can_leave": _break_ok.bind(crowd.key),
		"detach": _break_detach.bind(crowd.key),
		"resume": _break_resume.bind(crowd.key, spot["at"]),
	})
	_stats["spawned"] = int(_stats["spawned"]) + 1
	_stats["peak"] = maxi(int(_stats["peak"]), _total())
	_stats["spawn_usec_max"] = maxi(int(_stats["spawn_usec_max"]), Time.get_ticks_usec() - started)


## Die Figur selbst – dieselben Schritte wie crowd_spawner.spawn_unit (Kollision, Navigation mit Innenräumen,
## controlled, no_respawn, Eintrag in pedestrians/awake, Signale), aber mit VORGEGEBENEM Geschlecht, Größe und
## Aussehen: spawn_unit würfelt beides aus dem globalen Zufall und baut Zivilisten immer männlich – ein
## Großraumbüro nur aus Männern, die bei jedem Besuch anders aussehen. Fehlt der Zugriff auf den Figurenbau,
## bleibt spawn_unit als Rückfall.
## controlled = true heißt: pedestrian sucht sich keine eigenen Ziele (das macht _steer), und Streifen,
## Drohnen-Scans und Straßenkriminalität lassen die Figur in Ruhe (sie prüfen alle controlled).
func _build_person(plan: Dictionary, at: Vector3) -> Pedestrian:
	var role: String = plan["role"]
	# FRAKTIONSFIGUREN kommen aus dem Stadt-Spawner: Der baut Waffenmodell, Panzerung und die Anmeldung bei
	# npc_combat mit. Der eigene Bau unten ist für Zivilisten gedacht (Aussehen aus dem Ort, keine Waffe).
	var weapon := String(plan.get("weapon", ""))
	if weapon != "":
		var armed: Pedestrian = _crowd.spawn_unit(role, at, weapon, FACTION_HEALTH)
		if armed != null:
			armed.speed = float(plan["speed"])
			armed.set_meta("no_respawn", true)
		return armed
	var humanoids = _crowd.get("_humanoids")
	var navigation = _crowd.get("_navigation")
	var ctx = humanoids.get("_ctx") if humanoids != null else null
	if humanoids == null or navigation == null or ctx == null:
		var fallback: Pedestrian = _crowd.spawn_unit(role, at, "", HEALTH)
		if fallback != null:
			fallback.speed = float(plan["speed"])
		return fallback
	_serial += 1
	var person := Pedestrian.new()
	NetIds.assign(person)   # Multiplayer Stufe 0: Spiel-ID (Entstehen hängt am Agenten, der das Haus betritt)
	person.name = "Etage_%s_%d" % [role.capitalize(), _serial]
	person.position = at + Vector3(0.0, 0.2, 0.0)
	_crowd.add_child(person)
	person.role = role
	person.female = bool(plan["female"])
	person.set_meta("no_respawn", true)   # activity_manager lässt sie nie ruhen, der Nachschub ersetzt sie nicht
	# AUSSEHEN AUS DEM ORT: Der Figurenbau würfelt aus dem Stadt-Generator. Der bekommt für diesen einen Bau
	# den Seed der Person und danach Seed UND Zustand zurück – für die Stadt ist kein Zug passiert.
	var city_rng: RandomNumberGenerator = ctx.rng
	var kept_seed := city_rng.seed
	var kept_state := city_rng.state
	city_rng.seed = int(plan["seed"])
	person.rig = humanoids.build(person, float(plan["height"]), role, person.female)
	city_rng.seed = kept_seed
	city_rng.state = kept_state
	person.max_health = HEALTH
	person.health = HEALTH
	person.setup(float(plan["speed"]), 0.35, float(plan["height"]), 0.45, navigation,
		Config.NAV_LAYER_WALKWAY | Config.NAV_LAYER_INTERIOR)
	person.controlled = true
	person.died.connect(_crowd._on_died.bind(person))
	_crowd.pedestrians.append(person)
	_crowd.awake.append(person)
	_crowd.spawned.emit(person)   # Schmerzens- und Schreckenslaute hängt main.gd hier an
	return person


## LABORPERSONAL eines Cyber Labs (floor_life._populate_staff, Nutzer 2026-10-12): dieselbe Figur wie im Gewimmel – Aussehen,
## Geschlecht, Größe und Tempo aus seed (dieselbe Wissenschaftlerin bei jedem Besuch), unbewaffnet, controlled. Ein EIGENER
## Würfel aus seed, nicht der der Etage: Kopfzahl und Leute des Gewimmels bleiben, wie sie waren. Gehört zu KEINEM Gewimmel
## (keine Runde, kein Platz in MAX_TOTAL) – Stammplatz und Abmeldung macht floor_life wie bei seinen Stehenden.
func build_staff(role: String, at: Vector3, seed: int) -> Pedestrian:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var female := rng.randf() < FEMALE_SHARE and Config.can_be_female(role)
	var tall := rng.randf()
	var plan := {
		"role": role,
		"female": female,
		"height": lerpf(1.55, 1.75, tall) if female else lerpf(1.7, 1.9, tall),
		"speed": rng.randf_range(WALK_SPEED.x, WALK_SPEED.y),
		"seed": seed,
		"weapon": "",
	}
	return _build_person(plan, at)


## Das Gewimmel einer Etage verlässt die Welt. Tote bleiben liegen und kommen auf die Liste; wer vom Spieler
## überzeugt wurde (Persuadertron), gehört jetzt ihm – er bleibt, kommt aber ebenfalls nie wieder als Neuer.
func _dissolve(key: String) -> void:
	var crowd: Crowd = _crowds[key]
	if crowd.level == 0:
		_life_floor_closed(crowd.entry)   # Stadtleben: die Hineingegangenen kommen bald wieder heraus (siehe Kopf)
	for dweller: Dweller in crowd.people:
		var person := dweller.node
		if not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
			_mark_gone(key, dweller.index)
			if is_instance_valid(person) and person.process_mode == Node.PROCESS_MODE_DISABLED:
				person.process_mode = Node.PROCESS_MODE_INHERIT  # ein Gefolgsmann darf nicht stillgelegt zurückbleiben
			continue
		if _life != null and _life.has_method("hold_leaver") \
				and (BreakRoles.on_break(person) or (_life.has_method("is_returning") and _life.is_returning(person))):
			_life.hold_leaver(person, key, -2, crowd.entry)   # beim Essen (siehe Kopf): geht erst, wenn ihn keiner mehr sieht
			continue
		_crowd.remove_person(person)
		_stats["removed"] = int(_stats["removed"]) + 1
	_crowds.erase(key)


## Stadtleben (siehe Kopf): Knoten "CityLife" unter der Spielszene, null ohne ihn.
func _city_life() -> Node:
	if not is_inside_tree():
		return null
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(CITY_LIFE_NODE)


## Wie viele gerade „drinnen“ in diesem Haus sind (0 ohne Stadtleben).
func _inside_count(entry) -> int:
	var life := _city_life()
	if life == null or not life.has_method("inside_count"):
		return 0
	return int(life.inside_count(entry))


func _life_floor_closed(entry) -> void:
	var life := _city_life()
	if life != null and life.has_method("on_floor_closed"):
		life.on_floor_closed(entry)


func _mark_gone(key: String, index: int) -> void:
	if not _gone.has(key):
		_gone[key] = {}
	_gone[key][index] = true


## Eine Figur aus dem Gewimmel AUSTRAGEN, ohne sie aus der Welt zu nehmen – wie einen Bekehrten in _steer (Platz am Möbel frei,
## Nummer auf _gone). floor_life ruft das, wenn ein bekehrter Wissenschaftler einem Cyber Lab beitritt (Review 2026-10-13): Eine
## stillgelegte Etage steuert niemand (_steer läuft nur auf wachen), und bliebe er dort eingetragen, nähme _dissolve den Rekruten
## beim Auszug des alten Hauses aus der Welt – er ist ja nicht mehr bekehrt.
func forget(person) -> void:
	for crowd: Crowd in _crowds.values():
		for i in range(crowd.people.size() - 1, -1, -1):
			var dweller: Dweller = crowd.people[i]
			if dweller.node != person:
				continue
			_release(crowd, dweller)
			_mark_gone(crowd.key, dweller.index)
			crowd.present.erase(dweller.index)
			crowd.people.remove_at(i)
			return


# ==============================================================================
#  STEUERN
# ==============================================================================

## Ein Takt für alle Leute einer Etage. Je Person: ein Zeitzähler, ein Abstand, eine Frage an den Agenten.
func _steer(crowd: Crowd) -> void:
	for i in range(crowd.people.size() - 1, -1, -1):
		var dweller: Dweller = crowd.people[i]
		var person := dweller.node
		if not is_instance_valid(person) or person.is_dead:
			_release(crowd, dweller)
			_mark_gone(crowd.key, dweller.index)
			crowd.present.erase(dweller.index)
			crowd.people.remove_at(i)
			continue
		if person.is_down or person.displaced:
			dweller.stall = 0.0
			continue
		if person.persuaded_by != null:
			# Bekehrt (Persuadertron): Er gehört jetzt dem Spieler und verlässt mit dem Trupp die Etage. Bisher
			# blieb er als AWAY in der Liste – und damit in allem, was diese Datei mit ihren Leuten tut: _freeze
			# legte ihn still, sobald der Trupp die Etage verließ, _total zählte ihn gegen MAX_TOTAL, und nach
			# einer Freigabe (Disrupter) hätte _steer ihn über das Raster SEINER alten Etage geschickt, egal wo er
			# gerade steht. Deshalb ganz heraus, wie ein Toter: Platz am Möbel frei, Nummer auf _gone – er
			# erscheint auch beim nächsten Besuch nicht ein zweites Mal. controlled setzt hier niemand wieder.
			_release(crowd, dweller)
			_mark_gone(crowd.key, dweller.index)
			crowd.present.erase(dweller.index)
			crowd.people.remove_at(i)
			continue
		if person.panic_time > 0.0 or person.is_psycho():
			_steer_panic(crowd, dweller)
			continue
		if BreakRoles.on_break(person) or (_life != null and _life.has_method("is_returning") and _life.is_returning(person)):
			# PAUSE (siehe Kopf): Platz am Möbel frei, die Runde ruht; danach wie nach einer Freigabe (AWAY -> LINGER -> weiter).
			# Ebenso auf dem Rückweg nach einer abgebrochenen Pause (floor_life.bring_back) – die Runde auf dem Raster der Etage
			# fände von draußen keinen Weg
			if dweller.state != State.AWAY:
				_release(crowd, dweller)
				dweller.state = State.AWAY
			dweller.stall = 0.0
			continue
		if person.has_meta(CREW_META):
			# OP-TEAM IM CYBER LAB (surgery_crew.gd führt ihn ans Rohr): Platz am Möbel frei, die Runde ruht. Danach geht es wie
			# nach einer Freigabe weiter (AWAY: kurz verschnaufen, dann zurück in die Runde).
			if dweller.state != State.AWAY:
				_release(crowd, dweller)
				dweller.state = State.AWAY
			dweller.stall = 0.0
			continue
		match dweller.state:
			State.PANIC, State.AWAY:
				# Gefahr vorbei bzw. wieder freigelassen: kurz verschnaufen, dann zurück in die Runde
				dweller.state = State.LINGER
				dweller.timer = crowd.rng.randf_range(1.0, 3.0)
			State.LINGER:
				dweller.timer -= TICK
				if dweller.timer <= 0.0:
					_walk_on(crowd, dweller)
			State.WALK:
				if _follow(dweller):
					_arrive(crowd, dweller)
				elif _stalled(dweller, STUCK_AFTER):
					_stats["unstuck"] = int(_stats["unstuck"]) + 1
					_walk_on(crowd, dweller)


## PAUSEN (siehe Kopf): Darf er jetzt gehen? Nur auf einer wachen Etage, im Haus, an einem Stehpunkt verweilend (nicht mitten im
## Weg, nicht in Panik oder im OP-Team).
func _break_ok(person, key: String) -> bool:
	var crowd: Crowd = _crowds.get(key)
	if not is_instance_valid(person):
		return false
	if BreakRoles.on_break(person):
		return true   # schon unterwegs: Etage still oder aufgelöst ändert daran nichts (floor_life übernimmt ihn dann)
	if crowd == null or crowd.frozen or person.has_meta(CREW_META) \
			or (_life != null and _life.has_method("is_returning") and _life.is_returning(person)):
		return false
	if _interiors.building_of(person) != crowd.entry:
		return false
	for dweller: Dweller in crowd.people:
		if dweller.node == person:
			return dweller.state == State.LINGER and dweller.claim >= 0
	return false


## Loslassen: Platz am Möbel frei, die Runde ruht (_steer hält ihn danach auf AWAY)
func _break_detach(person, key: String) -> void:
	var crowd: Crowd = _crowds.get(key)
	if crowd == null:
		return
	for dweller: Dweller in crowd.people:
		if dweller.node == person:
			_release(crowd, dweller)
			dweller.state = State.AWAY
			return


## Zurück: _steer sieht ihn wieder (AWAY -> LINGER -> nächster Punkt der Runde). Abgebrochen und draußen bzw. auf der falschen
## Etage: Er geht erst selbst zurück (floor_life.bring_back, wie Bewohner und Laborpersonal), solange ruht seine Runde.
func _break_resume(person, key: String, home: Vector3) -> void:
	var crowd: Crowd = _crowds.get(key)
	if crowd == null or not is_instance_valid(person) or person.is_dead or person.persuaded_by != null:
		return
	if _interiors.building_of(person) != crowd.entry or int(_interiors.floor_of(person)) != crowd.level:
		if _life != null and _life.has_method("bring_back"):
			_life.bring_back(person, crowd.entry, crowd.level, home)


## Dem Weg folgen: das nächste Stück schon kurz VOR dem Ende des laufenden ansagen. true = am Ziel.
func _follow(dweller: Dweller) -> bool:
	var person := dweller.node
	if dweller.hop < dweller.route.size() - 1:
		var corner := dweller.route[dweller.hop]
		var left := Vector2(person.global_position.x - corner.x, person.global_position.z - corner.z).length()
		if left < _hop_reach(person) or person.nav_agent.is_navigation_finished():
			dweller.hop += 1
			person.move_to(dweller.route[dweller.hop])
		return false
	return person.nav_agent.is_navigation_finished()


## So nah an einer Ecke des Wegs gilt sie als genommen: der Weg eines Takts plus HOP_MARGIN. Der Agent der
## Figur hält 0,4 m vor seinem Ziel an – würde erst DANN weitergeschaltet, stünde sie an jeder Ecke bis zu
## einem Takt lang still und die Beine fielen in die Ruhehaltung: ein sichtbares Stottern.
static func _hop_reach(person: Pedestrian) -> float:
	return person.speed * person.speed_factor * TICK + HOP_MARGIN


## Kommt die Person voran? Gemessen wird gegen die letzte Stelle mit Fortschritt, nicht gegen die
## Geschwindigkeit: Wer sich an einer Tischkante entlangschiebt, hat Tempo, aber keinen Weg.
func _stalled(dweller: Dweller, limit: float) -> bool:
	var here: Vector3 = dweller.node.global_position
	if here.distance_to(dweller.mark) > PROGRESS_STEP:
		dweller.mark = here
		dweller.stall = 0.0
		return false
	dweller.stall += TICK
	return dweller.stall >= limit


## Weiter – zum nächsten Punkt der Runde, der FREI ist und zu dem ein WEG führt (siehe Kopf). Führt zu keinem
## einer, tut es irgendein freier Punkt der Etage (die Runde geht danach von dort weiter). Findet sich auch
## der nicht, bleibt die Person, wo sie ist – lieber einer, der steht, als einer, der gegen ein Sofa läuft.
## GRUPPEN: Eine Etage zerfällt auf dem Raster manchmal in Teile – gemessen eine Wohnetage, deren einziger Gang
## hinter der Tür von einer hohen Zimmerpflanze auf 0,63 m verengt war (Figur: 0,7 m): 10 Stehpunkte im Flur,
## 9 dahinter, kein Weg dazwischen. Eine vergebliche Suche ist die teure (das Raster wird ganz abgesucht, bis
## 0,6 ms), deshalb wird gelernt: Jeder gefundene Weg verbindet zwei Stehpunkte zu einer Gruppe, jeder
## vergebliche merkt sich das Paar (Crowd.apart) – und was als getrennt bekannt ist, wird nicht mehr gefragt.
## Nach wenigen Entscheidungen läuft jeder nur noch in seinem Teil der Etage, ohne eine einzige Fehlsuche.
## Nur wer an KEINEM Stehpunkt steht (mitten im Weg festgefahren), geht notfalls blind los: geradeaus über
## die Navigation, wie vor dem Raster – die Stau-Regel holt ihn wieder heraus.
func _walk_on(crowd: Crowd, dweller: Dweller) -> void:
	var here := dweller.claim   # der Punkt, an dem sie steht, ist kein Ziel – sonst "ginge" sie ewig zu sich selbst
	_release(crowd, dweller)
	var from: Vector3 = dweller.node.global_position
	var blind := -1
	for step in dweller.loop.size():
		var at := (dweller.at + 1 + step) % dweller.loop.size()
		var index: int = dweller.loop[at]
		if index == here or crowd.claimed.has(index):
			continue
		if blind < 0:
			blind = at
		if _try_route(crowd, dweller, here, index):
			dweller.at = at
			return
	# Steher bleiben in der Nähe ihres Stammpunkts: kein Umweg quer über die Etage
	var tries := 0 if dweller.stander else DETOUR_TRIES
	var offset := crowd.rng.randi_range(0, crowd.spots.size() - 1)
	for n in crowd.spots.size():
		if tries <= 0:
			break
		var index := (offset + n) % crowd.spots.size()   # Nachbarn in der Liste sind keine Nachbarn im Raum (free_spots mischt)
		if index == here or crowd.claimed.has(index) or from.distance_to(crowd.spots[index]["at"]) < 2.0:
			continue
		if here >= 0 and _known_apart(crowd, here, index):
			continue
		tries -= 1
		if _try_route(crowd, dweller, here, index):
			_stats["detours"] = int(_stats["detours"]) + 1
			return
	if blind >= 0 and here < 0 and not dweller.stander:
		_stats["blind"] = int(_stats["blind"]) + 1
		dweller.at = blind
		var index: int = dweller.loop[blind]
		_head_for(crowd, dweller, index, PackedVector3Array([crowd.spots[index]["at"]]))
		return
	# nichts erreichbar: bleiben, wo sie ist – und den eigenen Punkt wieder beanspruchen
	if here >= 0 and not crowd.claimed.has(here):
		crowd.claimed[here] = dweller
		dweller.claim = here
	dweller.state = State.LINGER
	dweller.timer = crowd.rng.randf_range(LINGER.x, LINGER.y)


## Weg zum Stehpunkt index suchen und losgehen. here = Stehpunkt, an dem die Person steht (-1 = an keinem):
## Nur dann sagt das Ergebnis etwas über die beiden PUNKTE und wird gemerkt.
func _try_route(crowd: Crowd, dweller: Dweller, here: int, index: int) -> bool:
	if here >= 0 and _known_apart(crowd, here, index):
		return false
	var route := _route(crowd, dweller.node.global_position, crowd.spots[index]["at"])
	if route.is_empty():
		if here >= 0:
			crowd.apart.append(Vector2i(here, index))
		return false
	if here >= 0:
		crowd.group[_root(crowd, here)] = _root(crowd, index)
	_head_for(crowd, dweller, index, route)
	return true


## Oberster Vorgänger eines Stehpunkts in seiner Gruppe (Union-Find mit Pfadverkürzung; höchstens 48 Punkte).
func _root(crowd: Crowd, index: int) -> int:
	var root := index
	while crowd.group[root] != root:
		root = crowd.group[root]
	while crowd.group[index] != root:
		var next := crowd.group[index]
		crowd.group[index] = root
		index = next
	return root


## Ist von diesen beiden Stehpunkten schon bekannt, dass kein Weg zwischen ihren Gruppen führt?
func _known_apart(crowd: Crowd, a: int, b: int) -> bool:
	var ra := _root(crowd, a)
	var rb := _root(crowd, b)
	if ra == rb:
		return false
	for pair in crowd.apart:
		var rx := _root(crowd, pair.x)
		var ry := _root(crowd, pair.y)
		if (rx == ra and ry == rb) or (rx == rb and ry == ra):
			return true
	return false


func _head_for(crowd: Crowd, dweller: Dweller, index: int, route: PackedVector3Array) -> void:
	crowd.claimed[index] = dweller
	dweller.claim = index
	_set_route(dweller, route)
	dweller.state = State.WALK
	dweller.walked = true


func _set_route(dweller: Dweller, route: PackedVector3Array) -> void:
	dweller.route = route
	dweller.hop = 0
	dweller.node.move_to(route[0])
	dweller.mark = dweller.node.global_position
	dweller.stall = 0.0


func _arrive(crowd: Crowd, dweller: Dweller) -> void:
	dweller.state = State.LINGER
	var at_home := dweller.stander and dweller.at == 0
	var span := HOME_LINGER if at_home else LINGER
	dweller.timer = crowd.rng.randf_range(span.x, span.y)
	if dweller.claim < 0:
		return
	var face: Vector3 = crowd.spots[dweller.claim]["face"]
	_face(dweller.node, face, false)
	# KEIN Bücken mehr (Nutzer 2026-10-21: „sie soll einfach nur eine Idle-Bewegung machen“ – das place_down sah aus wie
	# Aufheben): Wer stehen bleibt, macht die normale Idle-Bewegung (Atmen, Umschauen, Körperdrehung). Der Wurf bleibt,
	# damit die Würfelfolge der Etage gleich bleibt.
	crowd.rng.randf()


func _release(crowd: Crowd, dweller: Dweller) -> void:
	if dweller.claim >= 0 and crowd.claimed.get(dweller.claim) == dweller:
		crowd.claimed.erase(dweller.claim)
	dweller.claim = -1


## Zum Möbel drehen. Im Stand fasst walker die Drehung nicht an (nur beim Laufen und beim Zielen), ein
## einzelner Tween genügt also – kein facing_override, das hielte die Figur je Frame beschäftigt.
func _face(person: Pedestrian, point: Vector3, at_once: bool) -> void:
	if not point.is_finite():
		return
	var to := point - person.global_position
	if Vector2(to.x, to.z).length_squared() < 0.04:
		return
	var yaw := atan2(-to.x, -to.z)
	if at_once:
		person.rotation.y = yaw
		return
	var tween := person.create_tween()
	tween.tween_property(person, "rotation:y", person.rotation.y + wrapf(yaw - person.rotation.y, -PI, PI), TURN_TIME) \
		.set_trans(Tween.TRANS_SINE)


# ==============================================================================
#  PANIK
# ==============================================================================

## Siehe Kopf: geradeaus weg (walker.run_dir aus pedestrian._flee). Hier nur den Platz am Möbel freigeben.
func _steer_panic(crowd: Crowd, dweller: Dweller) -> void:
	if dweller.state != State.PANIC:
		_release(crowd, dweller)
		dweller.state = State.PANIC
		_stats["fled"] = int(_stats["fled"]) + 1


# ==============================================================================
#  FÜR TESTS UND ANZEIGEN
# ==============================================================================

## "people" sind die WACHEN Figuren (das zählt gegen MAX_TOTAL), "frozen" die stillgelegten der Schonfrist.
func stats() -> Dictionary:
	var result := _stats.duplicate()
	result["floors"] = _crowds.size()
	result["people"] = _total()
	var frozen := 0
	var spots := 0
	var apart := 0
	for crowd: Crowd in _crowds.values():
		spots += crowd.spots.size()
		apart += crowd.apart.size()
		if crowd.frozen:
			frozen += crowd.people.size()
	result["frozen"] = frozen
	result["spots"] = spots
	result["apart_pairs"] = apart
	return result


## Die Leute einer Etage: je Person {"node", "index", "role", "female", "height", "seed", "state", "walked",
## "stander"}. Leer, wenn dort gerade kein Gewimmel ist.
func people_on(entry, level: int) -> Array:
	var crowd: Crowd = _crowds.get(_key(entry, level))
	var result: Array = []
	if crowd == null:
		return result
	for dweller: Dweller in crowd.people:
		if not is_instance_valid(dweller.node):
			continue
		var plan: Dictionary = crowd.plans[dweller.index]
		result.append({"node": dweller.node, "index": dweller.index, "role": plan["role"], "female": plan["female"],
			"height": plan["height"], "seed": plan["seed"], "state": dweller.state, "walked": dweller.walked,
			"stander": dweller.stander})
	return result
