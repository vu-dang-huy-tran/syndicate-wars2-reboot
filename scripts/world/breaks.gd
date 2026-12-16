extends Node
## breaks.gd – PAUSEN DER STADT (Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar
## und kehren wieder ins Labor.“ – „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“)
##
## WER: jede Figur mit Arbeit, Posten oder Gewohnheit, die eine Rolle hier anmeldet (break_roles.gd, floor_life, faction_squads,
## mission_runner, power_maintenance …): Laborpersonal, Bewohner, Zentralenwachen, Trupps, Fußstreifen, Missionsfiguren,
## Hostessen, Techniker, gewöhnliche Passanten. NIE: Agenten (auch als Klon), Gefolge, Maschinen, Tote, Vorschau-Bewohner,
## Reparaturtrupps im Einsatz, Polizei im Einsatz – register() lehnt sie ab, und was unterwegs dazu wird, fällt heraus.
##
## WANN: je Person ein eigener Takt aus einem Hash ihres Schlüssels (SALT 7867) – KEIN Zug aus dem Stadtwürfel. Die erste Pause
## 60–180 s nach dem Missionsbeginn (der Spieler soll sie bald sehen), danach alle 4–8 min Spielzeit. Gestaffelt je Gruppe:
## im Labor höchstens die Hälfte weg, bei Posten/Trupps/Etagen höchstens ein Drittel (aufgerundet – ein einzelner Posten darf
## also leer werden, das ist ein Fenster für den Spieler). Fällige Pausen warten, solange is_alert() gilt (Gefecht, Jagd,
## Alarm, Panik, Leichenfund, Einsatz, Fahndung der eigenen Fraktion …). Kommt der Alarm WÄHREND der Pause, endet sie sofort:
## Stütze und Pose weg, eigene Merker zurück, die Rolle übernimmt (Bewaffnete essen nicht erst auf).
##
## WAS: Mittag in der nächsten NOODLE BAR (noodle_bars.gd, ~250 m Fußweg), Snack am Automaten (break_venues.gd, ~60 m) oder
## eine Zigarette vor der Tür/neben dem Posten (break_venues.smoke_spot – geht immer). Gewichtet je Art, Rückfall auf die
## nächste Möglichkeit, wenn eine Bar voll ist. Posen und Requisiten: break_poses.gd. Alle drei kommen per load() – fehlen sie
## (paralleler Bau, Testkopie), raucht die Figur eben an Ort und Stelle ohne Requisit.
##
## WEG: zu Fuß (speed_factor 1, nie rennen), mit dem Aufzug aus Obergeschossen (building_interiors.lift_spot/ride), durch die
## Tür über die Etagenkarte (beobachtete Figuren steigen in _ground_map von selbst um), zurück an den GENAUEN Platz, Blick wie
## vorher, dann resume. Laufbefehle über eine Warteschlange: höchstens MOVES_PER_FRAME move_to je Bild (eine Wegsuche auf der
## Stadtkarte kostet ~0,7 ms, firefight-performance).
##
## UNGESEHEN: Wer beim Fälligwerden weiter als watch_range von Kamera und Agenten steht, macht eine VIRTUELLE Pause – nur eine
## Uhr, keine Wegsuche, keine Bewegung, die Rolle pausiert (zählt in away_in). Kommt die Kamera näher, ist die Pause vorbei
## (er steht ja an seinem Platz). Passanten und Fußstreifen machen ungesehen gar keine Pause (sie schlafen in activity_manager),
## und sie gehen nur zu einer Bar bzw. einem Automaten IM Wach-Radius – sonst liefen sie aus dem Bild, bevor sie essen (_choose).
## Sichtbar gehen höchstens MAX_WALKERS gleichzeitig (davon höchstens MAX_STREET_WALKERS Passanten/Streife).
##
## RÜCKKEHR NACH DEM AUFRÄUMEN: Entfernt eine Rolle eine Figur mitten in ihrer Pause (Labor geräumt, weil der letzte Agent
## hinausging) und meldet sie später mit demselben opts "key" wieder an, merkt sich die Uhr den Rest. Ist er noch nicht um,
## bleibt die Figur versteckt (wie floor_life._park_recruit) und kommt danach durch die Haustür zurück an ihren Platz – das
## Labor zählt sie so lange als „AT LUNCH“.
##
## VERSIEGELTE HÄUSER (Etappe 4 des Plans „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-20 – Nutzer: „Gebäudeeingänge
## entfernen, sodass manche Gebäude nur durch Tunnel zu erreichen sind“): Kein Pausenweg führt durch eine zugemauerte Tür. Wer in
## einem Haus ohne offene Straßentür steht (building_interiors.all_sealed, _shut_in), raucht AM PLATZ – keine Bar, kein Automat,
## kein Gang vor die Tür; ungesehen nur auf der Uhr (virtuell, ebenfalls als Zigarette). Den Rest einer aufgeräumten Pause wartet
## er nicht versteckt ab, um dann „durch die Haustür“ zurückzukommen (die gibt es nicht) – er steht einfach wieder an seinem Platz.
## Eine Noodle Bar ohne offene Tür bedient nur noch draußen (reserve_spot "street"). Keller brauchen nichts Eigenes: Hinunter/
## hinauf geht es wie aus jedem Obergeschoss mit dem Aufzug (Ebene 28/29 ist „> 0“, ride nimmt jede Haltestelle).
##
## VERTRAG (alle Bauer programmieren dagegen):
##   const Breaks = preload("res://scripts/world/breaks.gd")
##   static func instance() -> Node          # null vor dem Stadtbau / nach dem Szenenwechsel
##   static func create(host: Node) -> Node  # city_builder.build ruft es nach dem Stromnetz (nur im Spiel); mehrfach harmlos.
##                                           # Ein zweiter, per .new() angelegter Knoten räumt sich selbst wieder ab (_enter_tree).
##   static func register(person: Node3D, kind: String, opts := {}) -> void
##      kind: "scientist" | "resident" | "guard" | "police" | "squad" | "mission" | "hostess" | "technician" | "pedestrian"
##      opts: "group": String, "cap": float, "home": Vector3, "facing": Vector3, "entry": Entry|null, "floor": int,
##            "activities": Array (Teilmenge von ["lunch","snack","smoke"]), "can_leave": Callable(person)->bool,
##            "detach": Callable(person), "resume": Callable(person)
##      ZUSÄTZLICH: "key": String (fester Schlüssel: Takt und Rest einer Pause überleben Abbau/Neuaufbau, z. B. "lab:<code>:<i>"),
##            "stay": bool (rauchen an Ort und Stelle, keine Bewegung, keine Merker – Fensterposten),
##            "alert": Callable(person)->bool (rollenspezifischer Alarm, gilt AUCH während der Pause – can_leave nur beim Start),
##            "return": bool (zurück an home laufen; Vorgabe: ja, außer Passanten, Streife, Techniker),
##            "prefer": String (diese Tätigkeit meist zuerst, PREFER_SHARE – Wissenschaftler "lunch", Wachen "smoke")
##   Zeiten (Spielzeit, für Tests verkürzbar): static var first_window, late_window, period_window, durations, watch_range
##   static func unregister(person) -> void
##   static func on_break(person) -> bool ; activity_of(person) -> String ; seconds_left(person) -> float
##   static func away_in(group: String) -> int ; is_alert(person) -> bool
##   static func interrupt(person) -> void   # Pause sofort beenden (abgebrochen), Anmeldung bleibt – z. B. Polizei-Einsatz
##   signal break_started(person, activity: String) ; signal break_ended(person, aborted: bool)
## Kein class_name: preload("res://scripts/world/breaks.gd").
##
## STADTLEBEN (Plan „Lebendige Stadt“ 2026-10-20, Nutzer: „achte drauf dass bürger nicht statisch die ganze zeit rumstehen, sehe
## laufen rum, gehen essen …“): Straßenpausen sind jetzt HÄUFIG und SICHTBAR – STREET_CHANCE 0,85, bis zu MAX_STREET_WALKERS 8
## Passanten gleichzeitig, wer schläft, fragt nach RETRY_ASLEEP 8–20 s wieder. Passanten haben eigene Zeiten (street_*: erste
## Pause nach 10–60 s, dann alle 120–260 s, kürzere Pausen) und rauchen auch (WEIGHTS). „Im Bild“ heißt der BILDAUSSCHNITT
## (activity_manager.in_view_i): Ziel höchstens VIEW_IN außerhalb, Ende erst VIEW_OUT jenseits – nicht mehr der Kreis um den
## Pivot (Pausengänger tragen controlled und schlafen nie; mit dem Kreis liefen sie wach aus dem Bild). Wer gerade vom Stadtleben
## geführt wird (Metas life_busy/life_away, city_life.gd), macht keine Pause. prestage() setzt vor dem ersten Bild einen Teil der
## Passanten gleich an ihren Pausenplatz (city_life). Der Takt je Person würfelt aus der Lebens-Saat (LifeSeed.value in _h) über
## einen festen Schlüssel (Name statt Instanz-Nummer).

const Config = preload("res://scripts/config.gd")
## Lebens-Saat der Karte (main.gd setzt sie vor dem Stadtbau): andere Saat = anderer Pausentakt, gleiche Saat = derselbe
const LifeSeed = preload("res://scripts/world/life_seed.gd")
## MEHRERE SICHTEN UND TRUPPS (Multiplayer Stufe 0, 2026-11-17): „im Bild“ (activity.in_view_i) = in IRGENDEINER Sicht, „aus dem
## Bild“ = außerhalb aller, „beobachtet“ (_watched) = nah an irgendeinem Pivot oder Agenten; Agenten aller Trupps (Squads.all_agents).
## Ohne Zusatzsicht und mit einem Trupp genau wie bisher.
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")

signal break_started(person, activity: String)
signal break_ended(person, aborted: bool)

const NOODLE_BARS_PATH := "res://scripts/world/noodle_bars.gd"
const BREAK_VENUES_PATH := "res://scripts/world/break_venues.gd"
const BREAK_POSES_PATH := "res://scripts/characters/break_poses.gd"
const BREAK_PROPS_PATH := "res://scripts/characters/break_props.gd"
const PROBE_POS := Vector3(0.0, -80.0, 0.0)   # Aufwärmen unter der Stadt (wie conversion_fx/clone_fx.prewarm)

const KINDS := ["scientist", "resident", "guard", "police", "squad", "mission", "hostess", "technician", "pedestrian"]
## Straßenvolk: kein Platz, zu dem es zurückmüsste; Pause nur wach und im Bild, eigene kleine Obergrenze
const STREET_KINDS := ["pedestrian", "police"]
## Diese Arten kommen nach dem Aufräumen versteckt zurück (siehe Kopf), wenn sie ein Haus haben
const INDOOR_KINDS := ["scientist", "resident"]
## Gewichte (Mittag, Snack, Zigarette) je Art. Nutzer: Wissenschaftler essen in der Noodle Bar; Drinnen-Arbeiter Mittag oder
## Zigarette vor der Tür; Wachen meist Zigarette; Passanten nur Mittag oder Snack (als Laufziel statt des nächsten Bummels).
const WEIGHTS := {
	"scientist": [0.85, 0.0, 0.15],
	"resident": [0.5, 0.0, 0.5],
	"guard": [0.3, 0.0, 0.7],
	"squad": [0.3, 0.0, 0.7],
	"mission": [0.25, 0.15, 0.6],
	"hostess": [0.3, 0.25, 0.45],
	"technician": [0.3, 0.3, 0.4],
	"police": [0.5, 0.5, 0.0],
	"pedestrian": [0.45, 0.35, 0.2],   # Stadtleben: Passanten rauchen auch (Tür, Wand – break_roles meldet "smoke" mit an)
}
const ACTIVITIES := ["lunch", "snack", "smoke"]
## opts "prefer": so oft kommt die bevorzugte Tätigkeit zuerst dran (Wissenschaftler Mittag, Wachen Zigarette) – der Rest nach Gewicht
const PREFER_SHARE := 0.85
## Anteil einer Gruppe, der gleichzeitig weg sein darf (aufgerundet): Labor die Hälfte, Posten/Trupps/Etagen ein Drittel
const CAPS := {"scientist": 0.5, "resident": 1.0 / 3.0, "guard": 1.0 / 3.0, "squad": 1.0 / 3.0, "mission": 1.0 / 3.0}

## Eigener Hash-Salz (frei laut Karte der Nachbarsitzungen; 7759 gehört der Noodle-Bar-Einrichtung)
const SALT := 7867
const TICK := 0.25                 # Takt der laufenden Pausen und der Fälligkeiten
const ALERT_TICK := 1.0            # Lagebild (gejagte Fraktionen, Alarm, Fahndung) einmal je Sekunde
const SWEEP_PER_TICK := 16         # so viele Anmeldungen je Takt auf tote/bekehrte/freigegebene Figuren prüfen
const MAX_DUE_PER_TICK := 24       # höchstens so viele Fälligkeiten je Takt entscheiden
const MOVES_PER_FRAME := 1         # höchstens so viele move_to je Bild (Wegsuche ~0,7 ms)
const MAX_WALKERS := 16            # sichtbare Pausengänger gleichzeitig (jede wache Figur ~0,26 ms im Fenster; Stadtleben: 12 -> 16)
const MAX_STREET_WALKERS := 8      # davon Passanten/Streife – sonst liefe die halbe Straße zur Nudelbar (Stadtleben: 5 -> 8)
const STREET_CHANCE := 0.85        # so oft wird eine fällige Passanten-Pause wirklich eine (sonst nächster Takt; vorher 0,4)
## Straßenpause und Bildausschnitt (activity_manager.in_view_i, vorzeichenrichtiger Rand): Ziel höchstens so weit AUSSERHALB des
## Bilds, Ende erst so weit jenseits. Ohne Bildausschnitt (älterer Kern) der alte Kreis um den Pivot.
const VIEW_IN := 8.0
const VIEW_OUT := 30.0
const LUNCH_RANGE := 250.0         # Fußweg zur Noodle Bar
const SNACK_RANGE := 60.0          # Fußweg zum Automaten
const FOOTPATH := 1.3              # Luftlinie x so viel = geschätzter Fußweg (keine Wegsuche je Kandidat)
const ARRIVE := 0.45               # so nah am Platz gilt er als angekommen
const SEAT_REACH := 0.8            # Hocker/Tisch drinnen: so nah reicht (break_poses.OFFSET_MAX rückt das Bild nach)
const HOP_FROM := 3.0              # näher als das: die letzten Meter per hop_to (Hocker, Theke – oft neben dem Netz)
const HOP_PACE := 1.0
const HOP_TIME := 4.0
const LEG_SLACK := 20.0            # Frist je Wegstück: Fußweg/Tempo + so viele Sekunden
const LEG_RETRIES := 3             # so oft wird ein Wegstück neu bestellt, bevor es aufgegeben wird
const STALL_NEAR := 3.0            # nahe am Ziel so lange kein Fortschritt: die letzten Meter per hop_to (Gedränge am Posten)
const STALL_FAR := 8.0             # weiter weg: Laufbefehl neu (walker._watch_jam sucht vorher schon Umwege)
const LEG_HARD := 120.0            # über die Frist hinaus höchstens so viel länger, solange er noch vorankommt
const LIFT_GIVE_UP := 45.0
const LIFT_PATIENCE := 8.0         # so lange nur dicht an der Kabine einsteigen, danach aus dem Mitfahrer-Umkreis
const LIFT_EST := 8.0              # geschätzte Aufzugszeit (seconds_left)
const VIRTUAL_MAX := 240.0
const HIDDEN_MIN := 5.0            # kürzerer Rest einer aufgeräumten Pause: einfach wieder am Platz
const REREGISTER_MIN := 20.0       # wieder angemeldet: frühestens so viel später die nächste Pause
const RETRY_ALERT := Vector2(8.0, 15.0)
const RETRY_CAP := Vector2(15.0, 30.0)
const RETRY_WALKERS := Vector2(5.0, 12.0)
const RETRY_ASLEEP := Vector2(8.0, 20.0)   # Stadtleben: schlafend/außer Bild bald wieder fragen (vorher 30–90 s)
const RETRY_NO_VENUE := Vector2(60.0, 120.0)
const AFTER_ABORT := Vector2(45.0, 90.0)
const HIDDEN_META := "break_hidden"
## Metas, die "gerade etwas anderes" heißen (Leichenfund, Absuch-Scan, Feuer, OP-Team, Laborflucht, geparkter Rekrut, Zugriff)
## Stadtleben (city_life.gd): life_busy = Besorgung mit Bindung (Tür, Kiosk, Gruppe, Wagen), life_away = versteckt „drinnen“.
const ALERT_METAS := ["inspecting", "sweep_scanning", "burning", "surgery_crew", "lab_fled", "lab_parked", "storming",
	"hauled_by", "ragdoll", "dissolving", "life_busy", "life_away"]
## Nie anmelden (Vorschau, Reparatur im Einsatz, Leichen/Teile, versteckt im Stadtleben)
const NEVER_METAS := ["peek", "power_crew", "storming", "ragdoll", "gib", "gibbed", "dissolving", "hauled_by", "sunk",
	"life_away"]

## ZEITEN – static var statt const, damit ein Test sie verkürzen kann (Spielzeit in Sekunden)
static var first_window := Vector2(60.0, 180.0)   # erste Pause nach dem Missionsbeginn
static var late_window := Vector2(30.0, 150.0)    # erste Pause einer später Angemeldeten (Labor beim Betreten …)
static var period_window := Vector2(240.0, 480.0) # danach alle 4–8 min
static var durations := {"lunch": Vector2(60.0, 90.0), "snack": Vector2(20.0, 40.0), "smoke": Vector2(30.0, 60.0)}
static var watch_range := 90.0                    # wie power_repair.WATCH_RANGE: näher = echte Pause, weiter = virtuell
## PASSANTEN (Stadtleben 2026-10-20): früher und öfter, dafür kürzer – man soll Pausen auf der Straße SEHEN
static var street_first_window := Vector2(10.0, 60.0)
static var street_period_window := Vector2(120.0, 260.0)
static var street_durations := {"lunch": Vector2(35.0, 60.0), "snack": Vector2(12.0, 25.0), "smoke": Vector2(20.0, 40.0)}

enum { P_NONE, P_DOWN, P_RIDE_DOWN, P_GO, P_HOP, P_AT, P_BACK, P_RIDE_UP, P_HOME, P_HOP_HOME, P_VIRTUAL, P_HIDDEN }


class Rec:
	var person = null
	var id := 0
	var key := ""
	var hkey := ""                 # Schlüssel des Takt-Hashes (_h): key, bei "#<Instanz>" der Name der Figur (fest je Karte)
	var kind := ""
	var group := ""
	var cap := 1.0
	var home := Vector3.INF
	var facing := Vector3.ZERO
	var entry = null
	var floor := -1
	var activities: Array = []
	var prefer := ""
	var stay := false
	var go_back := true
	var can_leave := Callable()
	var alert := Callable()
	var detach := Callable()
	var resume := Callable()
	var period := 300.0
	var due := 0.0
	var bucket := -1
	var cycle := 0
	# --- laufende Pause ---
	var phase := 0
	var activity := ""
	var spot := {}
	var venue = null
	var b_entry = null             # Haus und Etage, aus denen er ging (Rückweg)
	var b_floor := -1
	var b_home := Vector3.INF      # Rückkehrpunkt
	var t_end := 0.0
	var t_leg := 0.0
	var leg_target := Vector3.INF
	var want := Vector3.INF
	var queued := false
	var retries := 0
	var mark := Vector3.INF        # Stelle der letzten Bewegungsmessung …
	var best_at := 0.0             # … und wann er sich zuletzt einen Meter bewegt hat (Fortschritt; Umwege zählen mit)
	var lift_time := 0.0
	var goal := Vector3.INF        # Aufzugspunkt des laufenden Wegstücks (einmal eingerastet, nicht je Takt)
	var goal_floor := -1
	var saved := {}
	var mine := {}
	var hide_state := {}
	var est_back := 0.0
	var est_go := 0.0
	var posed := false             # break_poses.start lief (stop nur dann)
	var counted := false           # zählt in away der Gruppe
	var real := false              # sichtbarer Gänger (MAX_WALKERS)
	var pending_hidden := 0.0      # Rest einer aufgeräumten Pause, wird im nächsten Bild versteckt fortgesetzt


static var _inst: Node = null

## Schlüssel -> {"due", "cycle", "until"} – Takt und Pausenrest über Abbau/Neuaufbau einer Figur hinweg (siehe Kopf). Gehört
## zum Knoten (also zur Runde): Die Zeiten zählen auf dessen Uhr.
var _memory := {}
var _host: Node = null     # main (Felder crowd, interiors, squad, mission_runner …), siehe _host_node
var _recs := {}            # instance_id -> Rec
var _ids: Array[int] = []  # Reihenfolge für die rollende Prüfung
var _listed := {}          # instance_id -> true: steht in _ids (jede Figur nur einmal, siehe _register)
var _sweep_at := 0
var _buckets := {}         # Sekunde -> Array[int]
var _next_bucket := 0
var _groups := {}          # Gruppe -> [Mitglieder, weg]
var _active: Array = []    # Rec mit laufender Pause
var _moves: Array = []     # Rec, die auf ihr move_to warten
var _time := 0.0           # Spielzeit seit Missionsbeginn
var _tick := 0.0
var _alert_tick := 0.0
var _started := false
var _chose_tick := false   # in diesem Takt lief schon eine Ortswahl (_choose, siehe _consider)
var _ended := false
var _hunted := {}          # Fraktionsschlüssel -> true (Fahndung/Jagd/HQ angegriffen, Lagebild)
var _wanted := false       # Fahndungsstufe >= 2 (Polizei jagt einen Agenten)
var _alarm := false        # Alarm der Mission
var _cam := Vector3.INF
var _cam_radius := 70.0
var _activity = null       # activity_manager (in_view_i: Bildausschnitt), einmal je Takt geholt
var _agents_pos: Array[Vector3] = []
var _scripts := {}         # Pfad -> Script oder null (geladen)
var _methods := {}         # Pfad -> {Name: true}
var stats := {"registered": 0, "active": 0, "real": 0, "virtual": 0, "hidden": 0, "started": 0, "finished": 0,
	"aborted": 0, "usec": 0, "frames": 0, "moves": 0}


func _init() -> void:
	name = "Breaks"


## EIN Knoten je Runde: Legt ein zweiter Aufrufer noch einen an (city_builder ruft create(), eine Rolle vielleicht .new()), räumt
## sich der spätere wieder ab – sonst landeten Anmeldungen in zwei getrennten Plänen.
func _enter_tree() -> void:
	var other: Node = instance()
	if other != null and other != self and other.is_inside_tree():
		queue_free()
		return
	_inst = self


func _exit_tree() -> void:
	# Szenenwechsel: die Figuren gehen mit der Szene, Requisiten mit ihnen (break_poses hängt sie an die Figur)
	if _inst == self:
		_inst = null
		# Integration 2026-10-13: Die statischen Merklisten der Nachbarn (Plätze, Automatenraster) und die geteilten Netze/
		# Materialien der Kleinteile hingen sonst über das Rundenende hinaus – beim Beenden als Ressourcen „still in use“,
		# nach einem Szenenwechsel als Einträge einer Stadt, die es nicht mehr gibt. Alles baut sich beim nächsten Gebrauch neu.
		for path: String in [NOODLE_BARS_PATH, BREAK_VENUES_PATH, BREAK_PROPS_PATH]:
			_call(path, "release", [])


## Nachbarbausteine und Kleinteile JETZT vorbereiten: city_builder legt den Knoten im Stadtbau an, also hinter dem Ladeschirm.
## Review 2026-10-13, gemessen in der vollen Free-Roam-Stadt: Das erste load() von break_poses.gd mitten im Spiel (bei der
## ersten Ankunft am Pausenplatz) kostete EIN Bild 50–57 ms, das erste Backen der Kleinteil-Netze beim ersten start() noch
## einmal ~2 ms. Ein Duplikat (siehe _enter_tree) wärmt nichts vor.
func _ready() -> void:
	if is_queued_for_deletion():
		return
	for path: String in [NOODLE_BARS_PATH, BREAK_VENUES_PATH, BREAK_POSES_PATH]:
		_script(path)
	_prewarm_props()


## Je Kleinteil-Sorte und eine Fahne einmal unter der Stadt zeigen (Netze backen, Shader übersetzen – wie clone_fx.prewarm),
## nach einer halben Sekunde wieder weg.
func _prewarm_props() -> void:
	if not ResourceLoader.exists(BREAK_PROPS_PATH):
		return
	var props: Script = load(BREAK_PROPS_PATH)
	if props == null:
		return
	var probes: Array = []
	for kind: String in ["bowl", "bowl_white", "sticks", "cigarette", "can"]:
		probes.append(props.call("node", kind, "Weapon_BreakWarm"))
	probes.append(props.call("wisp", "Weapon_BreakWarmWisp", 0.0))
	for probe: Variant in probes:
		var mi := probe as MeshInstance3D
		if mi == null:
			continue
		mi.position = PROBE_POS
		add_child(mi)
		var tween := mi.create_tween()
		tween.tween_interval(0.5)
		tween.tween_callback(mi.queue_free)


# ==============================================================================
#  ÖFFENTLICH (statisch)
# ==============================================================================

static func instance() -> Node:
	if _inst != null and is_instance_valid(_inst) and not _inst.is_queued_for_deletion():
		return _inst
	return null


## Den Pausen-Knoten unter host anlegen (main nach dem Stadtbau). Mehrfach harmlos – gibt den bestehenden zurück.
static func create(host: Node) -> Node:
	var k := instance()
	if k != null:
		return k
	if host == null or not is_instance_valid(host):
		return null
	var script: Script = load("res://scripts/world/breaks.gd")
	k = script.new()
	_inst = k   # schon jetzt: Anmeldungen vor dem Einhängen landen hier (_enter_tree bestätigt ihn)
	host.add_child(k)
	return k


static func register(person: Node3D, kind: String, opts := {}) -> void:
	if _excluded(person):
		return
	var k := instance()
	if k == null:
		var tree := person.get_tree() if person.is_inside_tree() else (Engine.get_main_loop() as SceneTree)
		if tree == null or tree.current_scene == null:
			return
		k = create(tree.current_scene)
		if k == null:
			return
	k._register(person, kind, opts)


static func unregister(person) -> void:
	var k := instance()
	if k != null and person != null:
		k._unregister(person)


static func on_break(person) -> bool:
	var r: Rec = _rec_of(person)
	return r != null and r.phase != P_NONE


static func activity_of(person) -> String:
	var r: Rec = _rec_of(person)
	return r.activity if r != null and r.phase != P_NONE else ""


## Geschätzte Sekunden, bis er wieder an seinem Platz ist (Anzeige „back in 0:45“). 0 = keine Pause.
static func seconds_left(person) -> float:
	var r: Rec = _rec_of(person)
	if r == null or r.phase == P_NONE:
		return 0.0
	return instance()._left(r)


static func away_in(group: String) -> int:
	var k := instance()
	if k == null or not k._groups.has(group):
		return 0
	return int(k._groups[group][1])


## Darf diese Figur JETZT keine Pause machen bzw. muss sie abbrechen? Ohne Knoten nur die Merker der Figur selbst.
static func is_alert(person) -> bool:
	var k := instance()
	if k == null:
		return _person_alert(person, null)
	return k._alerted(person, k._recs.get(_id_of(person)))


static func interrupt(person) -> void:
	var k := instance()
	if k == null:
		return
	var r: Rec = k._recs.get(_id_of(person))
	if r != null and r.phase != P_NONE:
		k._abort(r, "interrupt")


static func _rec_of(person) -> Rec:
	var k := instance()
	if k == null or person == null:
		return null
	return k._recs.get(_id_of(person))


static func _id_of(person) -> int:
	if person == null or not is_instance_valid(person):
		return 0
	return (person as Object).get_instance_id()


## Wer nie eine Pause macht (siehe Kopf): Agenten, Gefolge, Maschinen (kein Gehwerk), Tote, Vorschau, Reparatur im Einsatz.
static func _excluded(p) -> bool:
	if p == null or not is_instance_valid(p) or not (p is Node3D):
		return true
	if p.has_method("set_disguised"):
		return true   # Agent – auch im fremden Körper (Clone Shield)
	if not ("controlled" in p) or not ("nav_agent" in p) or not p.has_method("move_to"):
		return true   # Spinnen, Drohnen, Autos
	if bool(p.get("is_dead")):
		return true
	if p.get("persuaded_by") != null or p.is_in_group("followers") or p.get("follow_managed") == true:
		return true
	for meta: String in NEVER_METAS:
		if p.has_meta(meta):
			return true
	return false


# ==============================================================================
#  ANMELDUNG
# ==============================================================================

func _register(person: Node3D, kind: String, opts: Dictionary) -> void:
	if not KINDS.has(kind):
		push_warning("breaks.gd: unbekannte Art '%s' – als mission behandelt" % kind)
		kind = "mission"
	var id := person.get_instance_id()
	var r: Rec = _recs.get(id)
	var fresh := r == null
	# Neu angemeldet MITTEN in der Pause (andere Gruppe möglich): Die Abwesenheit zieht mit um, sonst bliebe die alte Gruppe für
	# immer „1 AT LUNCH“ und ihr Anteil kleiner (Review 2026-10-13)
	var moving_away := not fresh and r.counted
	if fresh:
		r = Rec.new()
		r.person = person
		r.id = id
	else:
		if moving_away:
			_away_change(r, -1)
		if r.group != "":
			_group_change(r.group, -1)
	r.kind = kind
	r.key = str(opts.get("key", "")) if opts.has("key") else ""
	if r.key == "":
		r.key = "#%d" % id
	# Takt-Hash: die Instanz-Nummer ist kein fester Schlüssel (sie hängt an der Reihenfolge aller Objekte im Spiel) – der Name
	# der Figur schon (crowd_spawner: Rolle_Nummer in Spawn-Reihenfolge). Zusammen mit der Lebens-Saat in _h: gleiche Karte und
	# Saat = derselbe Takt.
	r.hkey = r.key if not r.key.begins_with("#") else "#" + String((person as Node).name)
	r.entry = opts.get("entry", null)
	r.floor = int(opts.get("floor", -1))
	r.home = opts.get("home", Vector3.INF) if opts.get("home", null) is Vector3 else Vector3.INF
	r.facing = opts.get("facing", Vector3.ZERO) if opts.get("facing", null) is Vector3 else Vector3.ZERO
	r.stay = bool(opts.get("stay", false))
	r.go_back = bool(opts.get("return", not (kind in STREET_KINDS or kind == "technician")))
	r.can_leave = opts.get("can_leave", Callable()) if opts.get("can_leave", null) is Callable else Callable()
	r.alert = opts.get("alert", Callable()) if opts.get("alert", null) is Callable else Callable()
	r.detach = opts.get("detach", Callable()) if opts.get("detach", null) is Callable else Callable()
	r.resume = opts.get("resume", Callable()) if opts.get("resume", null) is Callable else Callable()
	r.activities = []
	var wanted: Array = opts.get("activities", []) if opts.get("activities", null) is Array else []
	for act: String in ACTIVITIES:
		if wanted.is_empty() or wanted.has(act):
			r.activities.append(act)
	if r.stay and wanted.is_empty():
		r.activities = ["smoke"]
	r.prefer = str(opts.get("prefer", "")) if opts.get("prefer", null) is String else ""
	r.cap = float(opts.get("cap", CAPS.get(kind, 1.0)))
	r.group = str(opts.get("group", _default_group(r)))
	if r.group != "":
		_group_change(r.group, 1)
	if moving_away:
		_away_change(r, 1)
	var street := kind == "pedestrian"
	var period_span: Vector2 = street_period_window if street else period_window
	r.period = lerpf(period_span.x, period_span.y, _h(r.hkey, 1))
	if fresh:
		_recs[id] = r
		if not _listed.has(id):
			# abgemeldet und wieder angemeldet (Rekrut je Laborbesuch, Mauerposten): der alte Eintrag in _ids steht noch –
			# nicht doppelt führen, sonst wüchse die rollende Prüfung mit jedem Besuch
			_listed[id] = true
			_ids.append(id)
		stats["registered"] = _recs.size()
		var mem: Dictionary = _memory.get(r.key, {})
		if mem.is_empty():
			if not _started:
				var first: Vector2 = street_first_window if street else first_window
				_schedule(r, lerpf(first.x, first.y, _h(r.hkey, 2)))
			else:
				var late: Vector2 = street_first_window if street else late_window
				_schedule(r, _time + lerpf(late.x, late.y, _h(r.hkey, 3)))
		else:
			r.cycle = int(mem.get("cycle", 0))
			_schedule(r, maxf(float(mem.get("due", 0.0)), _time + REREGISTER_MIN))
			var left := float(mem.get("until", 0.0)) - _time
			if left > HIDDEN_MIN and r.entry != null and kind in INDOOR_KINDS and not r.stay and not _all_sealed(r.entry):
				r.pending_hidden = left
				_start_hidden.call_deferred(id)   # NACH dem Aufbau der Rolle in diesem Bild (Blick, Karte, Laufziel)
			_memory.erase(r.key)


static func _default_group(r: Rec) -> String:
	match r.kind:
		"scientist":
			return "lab:%d" % _entry_id(r.entry) if r.entry != null else ""
		"resident":
			return "floor:%d_%d" % [_entry_id(r.entry), r.floor] if r.entry != null else ""
		"guard", "squad", "mission":
			var at: Vector3 = r.home if r.home.is_finite() else (r.person as Node3D).global_position
			return "%s:%d_%d" % [r.kind, floori(at.x / 24.0), floori(at.z / 24.0)]
	return ""


static func _entry_id(entry) -> int:
	if entry == null:
		return 0
	var body = entry.get("body")
	return (body as Object).get_instance_id() if body != null and is_instance_valid(body) else 0


func _unregister(person) -> void:
	var id := _id_of(person)
	var r: Rec = _recs.get(id)
	if r == null:
		return
	_drop(r, true)


## Anmeldung löschen. restore: eigene Merker zurück (lebende, nicht bekehrte Figur). Pausenrest merken, wenn die Figur
## einfach verschwand (aufgeräumt) – siehe Kopf.
func _drop(r: Rec, restore: bool) -> void:
	var p = r.person
	var valid: bool = p != null and is_instance_valid(p)
	var leaving: bool = not valid or p.is_queued_for_deletion()
	# Lebend abgebaut (aufgeräumt, schlafende Wache entfernt, Rolle meldet ab): mit festem Schlüssel Takt und Pausenrest merken
	var remember: bool = r.key.substr(0, 1) != "#" and (not valid or (not bool(p.get("is_dead")) and p.get("persuaded_by") == null))
	if remember:
		_memory[r.key] = {"due": r.due, "cycle": r.cycle, "until": (_time + _left(r)) if r.phase != P_NONE else 0.0}
	if r.phase != P_NONE:
		_end_props(r)
		if valid and not leaving and r.phase == P_HIDDEN:
			_unhide(r, (p as Node3D).global_position)
		# Auch bei Toten: Ein Passant, der mitten in der Pause fiel, behielte sonst controlled = true – activity_manager legt
		# solche Leichen nie schlafen (_may_sleep), sie liefen bis zum Abräumen wach mit (Review 2026-10-13). Der Tod selbst
		# setzt keinen dieser Merker; zurück kommt ohnehin nur, was noch unser Wert ist. Bekehrte nicht (persuade setzt selbst).
		if valid and not leaving and restore and p.get("persuaded_by") == null:
			_restore_flags(r, false)
		_leave_active(r)
		r.phase = P_NONE
		if valid:
			break_ended.emit(p, true)
	if r.group != "":
		_group_change(r.group, -1)
	_recs.erase(r.id)
	stats["registered"] = _recs.size()


func _group_change(group: String, delta: int) -> void:
	var g: Array = _groups.get(group, [0, 0])
	g[0] = maxi(int(g[0]) + delta, 0)
	if int(g[0]) == 0 and int(g[1]) == 0:
		_groups.erase(group)
	else:
		_groups[group] = g


func _away_change(r: Rec, delta: int) -> void:
	if r.group == "":
		return
	var g: Array = _groups.get(r.group, [0, 0])
	g[1] = maxi(int(g[1]) + delta, 0)
	_groups[r.group] = g


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	if not _started:
		_started = _check_started()
	if _started:
		_time += delta
		_tick -= delta
		_alert_tick -= delta
		if _alert_tick <= 0.0:
			_alert_tick = ALERT_TICK
			_refresh_situation()
		if _tick <= 0.0:
			_tick = TICK
			_refresh_view()
			_sweep()
			_run_due()
			_run_active()
		_run_moves()
	stats["usec"] = int(stats["usec"]) + (Time.get_ticks_usec() - t0)
	stats["frames"] = int(stats["frames"]) + 1


## Missionsbeginn (mission_runner.begin, auch im freien Spiel) bzw. ohne Runner das Ende der Feuerpause. Ohne beides (Editor):
## nie – dort macht niemand Pause.
func _check_started() -> bool:
	var host := _host_node()
	if host == null:
		return false
	var runner = host.get("mission_runner")
	if runner != null and is_instance_valid(runner):
		return bool(runner.get("started"))
	if "_hold_fire_active" in host and host.get("crowd") != null:
		return not bool(host.get("_hold_fire_active"))
	return false


## main: der erste Vorfahre mit einer Passantenverwaltung (city_builder hängt den Knoten unter die Stadtwurzel), sonst die Szene
func _host_node() -> Node:
	if _host != null and is_instance_valid(_host):
		return _host
	var node := get_parent()
	while node != null:
		if "crowd" in node and "squad" in node:
			_host = node
			return _host
		node = node.get_parent()
	if is_inside_tree() and get_tree().current_scene != null and "crowd" in get_tree().current_scene:
		_host = get_tree().current_scene
	return _host


func _ref(field: String):
	var host := _host_node()
	if host == null:
		return null
	var v = host.get(field)
	if v == null or not is_instance_valid(v):
		return null
	return v


## Hat das Haus KEINE offene Straßentür (building_interiors.all_sealed, siehe Kopf)? Älterer Kern ohne die Abfrage: nein.
func _all_sealed(entry) -> bool:
	if entry == null:
		return false
	var it = _interiors()
	return it != null and it.has_method("all_sealed") and bool(it.all_sealed(entry))


## Steht die Figur gerade IN einem Haus ohne offene Straßentür (Keller, Tunnelhälfte und Obergeschosse eingeschlossen)?
func _shut_in(p) -> bool:
	var it = _interiors()
	if it == null:
		return false
	var inside = it.building_of(p)
	return inside != null and _all_sealed(inside)


func _interiors():
	var it = _ref("interiors")
	if it == null:
		var walker_script: Script = load("res://scripts/characters/walker.gd")
		it = walker_script.get("interiors") if walker_script != null else null
		if it != null and not is_instance_valid(it):
			it = null
	return it


## Kamera-Pivot, Wach-Radius, Agentenpositionen – einmal je Takt
func _refresh_view() -> void:
	var cam = _ref("camera_rig")
	_cam = (cam as Node3D).position if cam != null else Vector3.INF
	var activity = _ref("activity")
	_activity = activity if activity != null and activity.has_method("in_view_i") and _view_ready(activity) else null
	_cam_radius = float(activity.camera_radius()) if activity != null and activity.has_method("camera_radius") else 70.0
	_agents_pos.clear()
	var squad = _ref("squad")
	if squad != null:
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and not agent.is_dead:
				_agents_pos.append((agent as Node3D).global_position)


## LAGEBILD (einmal je Sekunde): Welche Fraktionen jagen gerade einen Agenten (Fahndungs-/Jagdtrupps, Belege der Zentralen,
## Fußkämpfer), läuft der Missionsalarm, sucht die Polizei (Stufe >= 2)? Die Prüfung je Figur liest dann nur noch Tabellen.
func _refresh_situation() -> void:
	_hunted.clear()
	var squad = _ref("squad")
	var fs = _ref("faction_squads")
	if squad != null and fs != null and fs.has_method("hunting_factions"):
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and not agent.is_dead:
				for key: String in fs.hunting_factions(agent):
					_hunted[key] = true
	var npc = _ref("npc_combat")
	if npc != null and npc.has_method("hunters_of_squad"):
		var hunters: Dictionary = npc.hunters_of_squad()
		for agent: Variant in hunters.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
			for faction: Variant in (hunters[agent] as Dictionary):
				_hunted[str(faction)] = true
	var notoriety = _ref("notoriety")
	_wanted = notoriety != null and notoriety.has_method("top_stage") and int(notoriety.top_stage()) >= 2
	var runner = _ref("mission_runner")
	_alarm = runner != null and bool(runner.get("alarm_raised"))
	_ended = runner != null and bool(runner.get("ended"))


## Rollende Prüfung der Anmeldungen: freigegeben, tot, bekehrt -> abmelden (Gruppenzählung bleibt richtig)
func _sweep() -> void:
	var n := mini(SWEEP_PER_TICK, _ids.size())
	for i in n:
		if _ids.is_empty():
			return
		if _sweep_at >= _ids.size():
			_sweep_at = 0
		var id: int = _ids[_sweep_at]
		var r: Rec = _recs.get(id)
		if r == null:
			_ids[_sweep_at] = _ids[_ids.size() - 1]
			_ids.pop_back()
			_listed.erase(id)
			continue
		if _gone(r):
			_drop(r, true)
			_ids[_sweep_at] = _ids[_ids.size() - 1]
			_ids.pop_back()
			_listed.erase(id)
			continue
		_sweep_at += 1


## Gehört nicht mehr in die Pausenwelt: freigegeben, tot, bekehrt (Gefolge)
func _gone(r: Rec) -> bool:
	var p = r.person
	if p == null or not is_instance_valid(p) or p.is_queued_for_deletion():
		return true
	if bool(p.get("is_dead")):
		return true
	return p.get("persuaded_by") != null or p.is_in_group("followers")


# ==============================================================================
#  FÄLLIGKEITEN
# ==============================================================================

func _schedule(r: Rec, due: float) -> void:
	r.due = due
	var b := maxi(int(floor(due)), _next_bucket)
	r.bucket = b
	if not _buckets.has(b):
		_buckets[b] = [] as Array[int]
	(_buckets[b] as Array[int]).append(r.id)


func _run_due() -> void:
	_chose_tick = false
	var now_b := int(floor(_time))
	var budget := MAX_DUE_PER_TICK
	while _next_bucket <= now_b and budget > 0:
		var list: Variant = _buckets.get(_next_bucket)
		if list == null:
			_next_bucket += 1
			continue
		var ids: Array[int] = list
		while not ids.is_empty() and budget > 0:
			var id: int = ids.pop_back()
			var r: Rec = _recs.get(id)
			if r == null or r.bucket != _next_bucket or r.phase != P_NONE:
				continue
			r.bucket = -1
			budget -= 1
			_consider(r)
		if ids.is_empty():
			_buckets.erase(_next_bucket)
			_next_bucket += 1


## Eine fällige Pause: darf er? wohin? sichtbar oder virtuell?
func _consider(r: Rec) -> void:
	if _gone(r):
		_drop(r, true)
		return
	var p = r.person
	if _ended:
		_retry(r, RETRY_NO_VENUE)
		return
	var street: bool = r.kind in STREET_KINDS
	var pos: Vector3 = (p as Node3D).global_position
	if street:
		# Nur wach und im Bild – wer schläft, braucht keine Pause (activity_manager); nicht jede fällige wird eine
		if bool(p.get("asleep")) or not _cam.is_finite() or not _in_view(pos):
			_retry(r, RETRY_ASLEEP)
			return
		if _h(r.hkey, 40 + r.cycle) > STREET_CHANCE:
			_next_cycle(r)
			return
	if _alerted(p, r) or (street and bool(p.get("controlled"))):
		# Passanten unter fremder Führung (Kontrolle, Einsatz, Straßenraub) gelten wie Alarm
		_retry(r, RETRY_ALERT)
		return
	if r.can_leave.is_valid() and not bool(r.can_leave.call(p)):
		_retry(r, RETRY_ALERT)
		return
	if fight_near(pos):
		_retry(r, RETRY_ALERT)
		return
	if r.group != "" and _away(r.group) >= _cap_count(r):
		_retry(r, RETRY_CAP)
		return
	# Ungesehen heißt auch: schlafend (activity_manager, z. B. Hostess am Rand des Wach-Radius) – sonst nähme er als „echter“
	# Gänger einen Platz von MAX_WALKERS und stünde bis zur Frist still (Review 2026-10-13). Ein Posten am Platz („stay“)
	# raucht ungesehen ebenso nur auf der Uhr: keine Pose, die je Bild für niemanden rechnet.
	var watched: bool = _watched(pos) and not bool(p.get("asleep"))
	if r.stay:
		if not watched:
			_start_virtual(r)
			return
		_start(r, {"activity": r.activities[0] if not r.activities.is_empty() else "smoke",
			"spot": {"pos": pos, "facing": _forward(p), "lean": false}}, false)
		return
	# VERSIEGELT (siehe Kopf): kein Weg hinaus – Zigarette am Platz (ungesehen auf der Uhr, _start_virtual wählt dann auch smoke)
	if _shut_in(p):
		if not watched:
			_start_virtual(r)
			return
		_start(r, {"activity": "smoke", "spot": {"pos": pos, "facing": _forward(p), "lean": false}, "here": true}, false)
		return
	if not watched:
		if street:
			_retry(r, RETRY_ASLEEP)
			return
		_start_virtual(r)
		return
	var walkers := 0
	var street_walkers := 0
	for a: Rec in _active:
		if a.real:
			walkers += 1
			if a.kind in STREET_KINDS:
				street_walkers += 1
	if walkers >= MAX_WALKERS or (street and street_walkers >= MAX_STREET_WALKERS):
		_retry(r, RETRY_WALKERS)
		return
	# Höchstens EINE Ortswahl je Takt (Review 2026-10-13, volle Free-Roam-Stadt gemessen): Mittag drinnen kostet 3–6 ms
	# (Bars, Plätze, beim ersten Mal das Erdgeschoss der Bar), zwei im selben Takt ergaben ein 23-ms-Bild. Der Nächste wählt
	# eine Sekunde später.
	if _chose_tick:
		_schedule(r, _time + 1.0)
		return
	_chose_tick = true
	var plan := _choose(r, pos)
	if plan.is_empty():
		# auch Straßenvolk nur später noch einmal statt erst im nächsten Takt (4–8 min): Ziele gibt es nur im Bild (_choose) –
		# ein paar Schritte weiter oder mit der Kamera woanders liegt oft eine Bar oder ein Automat darin
		_retry(r, RETRY_NO_VENUE)
		return
	_start(r, plan, true)


func _retry(r: Rec, window: Vector2) -> void:
	_schedule(r, _time + lerpf(window.x, window.y, _h(r.hkey, 50 + int(_time))))


func _next_cycle(r: Rec) -> void:
	r.cycle += 1
	_schedule(r, _time + r.period * lerpf(0.85, 1.15, _h(r.hkey, 60 + r.cycle)))


func _cap_count(r: Rec) -> int:
	var g: Array = _groups.get(r.group, [1, 0])
	return maxi(1, ceili(float(g[0]) * clampf(r.cap, 0.0, 1.0) - 0.0001))


func _away(group: String) -> int:
	var g: Array = _groups.get(group, [0, 0])
	return int(g[1])


## Nah an Kamera-Pivot oder einem lebenden Agenten (wie power_repair._watched)?
func _watched(pos: Vector3) -> bool:
	if _cam.is_finite() and _flat(pos, _cam) < watch_range:
		return true
	if Views.extra_count() > 0 and Views.near_extra_pivot(pos, watch_range):   # Multiplayer Stufe 0: Zusatz-Pivots
		return true
	for a: Vector3 in _agents_pos:
		if _flat(pos, a) < watch_range:
			return true
	return false


## Schießerei in der Nähe (police_response.fight_near)? Dann fängt niemand eine Pause an.
func fight_near(pos: Vector3) -> bool:
	var pr = _ref("police_response")
	return pr != null and pr.has_method("fight_near") and bool(pr.fight_near(pos))


# ==============================================================================
#  ORT UND TÄTIGKEIT
# ==============================================================================

## Reihenfolge der Tätigkeiten: eine gewichtete Wahl aus dem Hash dieses Takts zuerst, dann der Rest nach Gewicht.
func _order(r: Rec) -> Array:
	var weights: Array = WEIGHTS.get(r.kind, [0.33, 0.33, 0.34])
	var pool: Array = []
	var total := 0.0
	for i in ACTIVITIES.size():
		var act: String = ACTIVITIES[i]
		var w := float(weights[i])
		if r.activities.has(act) and (w > 0.0 or r.activities.size() == 1 or act == r.prefer):
			pool.append([act, maxf(w, 0.01)])
			total += maxf(w, 0.01)
	var out: Array = []
	if pool.is_empty():
		return out
	if r.prefer != "" and _h(r.hkey, 75 + r.cycle) < PREFER_SHARE:
		for i in pool.size():
			if pool[i][0] == r.prefer:
				out.append(r.prefer)
				total -= float(pool[i][1])
				pool.remove_at(i)
				break
	if pool.is_empty():
		return out
	var roll := _h(r.hkey, 70 + r.cycle) * total
	var first := 0
	for i in pool.size():
		roll -= float(pool[i][1])
		if roll <= 0.0:
			first = i
			break
		first = i
	out.append(pool[first][0])
	pool.remove_at(first)
	pool.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	for item: Array in pool:
		out.append(item[0])
	return out


## Ziel suchen und gleich reservieren: {"activity", "spot", "venue"} – leer, wenn nichts geht.
func _choose(r: Rec, from: Vector3) -> Dictionary:
	var p = r.person
	for act: String in _order(r):
		match act:
			"lunch":
				# noodle_bars.nearest: {"entry", "walk" (geschätzter Fußweg, schon <= LUNCH_RANGE), "door", …} oder {} – nur Bars
				# mit einem Platz, den DIESE Person nehmen kann (drinnen nur, wer drinnen laufen darf)
				var near = _call(NOODLE_BARS_PATH, "nearest", [from, LUNCH_RANGE, p])
				var bar = _venue_entry(near)
				if bar == null:
					continue
				# STRASSENVOLK (Passanten, Streife) nur zu einer Bar im Bild: Ihre Pause endet, sobald sie aus dem Wach-Radius laufen
				# (_run_active) – eine Bar 150 m weiter ergab nur „einer geht weg“, nie die Szene mit Schale und Dampf (Review
				# 2026-10-13, Free Roam gemessen: Passanten-Mittag lief aus dem Bild).
				if r.kind in STREET_KINDS and not _in_view(_venue_pos(near)):
					continue
				# VERSIEGELTE BAR (siehe Kopf): kein Weg durch die zugemauerte Tür – nur die Plätze draußen
				var spot = _call(NOODLE_BARS_PATH, "reserve_spot", [bar, p, "street" if _all_sealed(bar) else ""])
				if not (spot is Dictionary) or (spot as Dictionary).is_empty() or not ((spot as Dictionary).get("pos") is Vector3):
					continue
				return {"activity": act, "spot": spot, "venue": bar}
			"snack":
				var snack = _call(BREAK_VENUES_PATH, "snack_near", [from, SNACK_RANGE, p])
				if not (snack is Dictionary) or (snack as Dictionary).is_empty() or not ((snack as Dictionary).get("pos") is Vector3):
					continue
				if r.kind in STREET_KINDS and not _in_view((snack as Dictionary)["pos"]):
					_call(BREAK_VENUES_PATH, "release_snack", [p])   # snack_near hat den Automaten schon reserviert (wie oben: im Bild)
					continue
				return {"activity": act, "spot": snack, "venue": null}
			"smoke":
				var home := _home_of(r)
				var smoke = _call(BREAK_VENUES_PATH, "smoke_spot", [p, _entry_for(r), home])
				if smoke is Dictionary and not (smoke as Dictionary).is_empty() and (smoke as Dictionary).get("pos") is Vector3:
					return {"activity": act, "spot": smoke, "venue": null}
				# Rückfall, der immer geht (Nutzer-Entwurf: Zigarette als billige Pause): an Ort und Stelle
				return {"activity": act, "spot": {"pos": (p as Node3D).global_position, "facing": _forward(p),
					"lean": false}, "venue": null}
	return {}


## Gebäudeeintrag aus der Antwort von noodle_bars.nearest (Dictionary mit "entry"; zur Not ein Eintrag selbst)
static func _venue_entry(v):
	if v is Dictionary:
		var d: Dictionary = v
		return d.get("entry", null) if not d.is_empty() else null
	if v is Object and is_instance_valid(v):
		return v
	return null


func _venue_pos(v) -> Vector3:
	if v is Dictionary:
		var d: Dictionary = v
		if d.get("pos") is Vector3:
			return d["pos"]
		if d.get("door") is Vector3:
			return d["door"]
		if d.has("entry"):
			return _venue_pos(d["entry"])
		return Vector3.INF
	if v is Vector3:
		return v
	if v is Object and is_instance_valid(v):
		var body = v.get("body")
		if body != null and is_instance_valid(body):
			return (body as Node3D).global_position
		if v is Node3D:
			return (v as Node3D).global_position
	return Vector3.INF


func _entry_for(r: Rec):
	if r.entry != null:
		return r.entry
	var it = _interiors()
	return it.building_of(r.person) if it != null else null


func _home_of(r: Rec) -> Vector3:
	if r.home.is_finite():
		return r.home
	var h = r.person.get("home")
	if h is Vector3 and (h as Vector3).is_finite():
		return h
	return (r.person as Node3D).global_position


func _facing_of(r: Rec) -> Vector3:
	if r.facing != Vector3.ZERO:
		return r.facing
	var p = r.person
	var hf = p.get("home_facing")
	if hf is Vector3 and (hf as Vector3) != Vector3.ZERO:
		return hf
	if p.has_meta("lab_face"):
		var face = p.get_meta("lab_face")
		if face is Vector3 and (face as Vector3).is_finite():
			var d: Vector3 = (face as Vector3) - _home_of(r)
			d.y = 0.0
			if d.length_squared() > 0.01:
				return d.normalized()
	return Vector3.ZERO


func _duration(r: Rec, act: String) -> float:
	var table: Dictionary = street_durations if r.kind == "pedestrian" else durations
	var span: Vector2 = table.get(act, Vector2(30.0, 60.0))
	return lerpf(span.x, span.y, _h(r.hkey, 80 + r.cycle))


# ==============================================================================
#  PAUSE ANFANGEN
# ==============================================================================

func _start(r: Rec, plan: Dictionary, walk: bool) -> void:
	var p = r.person
	r.activity = str(plan["activity"])
	r.spot = plan["spot"]
	r.venue = plan.get("venue", null)
	r.retries = 0
	r.queued = false
	r.want = Vector3.INF
	r.leg_target = Vector3.INF
	r.goal = Vector3.INF
	r.saved = {}
	r.mine = {}
	var it = _interiors()
	var cur := int(it.floor_of(p)) if it != null else -1
	r.b_entry = _entry_for(r)
	r.b_floor = r.floor if r.floor >= 0 else cur
	r.b_home = _home_of(r) if r.go_back else Vector3.INF
	var spot_pos: Vector3 = r.spot["pos"]
	var speed := _speed(p)
	var dist := _flat((p as Node3D).global_position, spot_pos) * FOOTPATH
	var here := bool(plan.get("here", false))   # Pause am Platz (versiegeltes Haus, _consider): kein Weg, keine Fahrt
	var lift_go := LIFT_EST if cur > 0 and not here else 0.0
	var lift_back := LIFT_EST if r.b_floor > 0 and not here else 0.0
	r.est_go = dist / speed + lift_go
	r.est_back = (_flat(spot_pos, r.b_home) * FOOTPATH / speed + lift_back) if r.go_back else 0.0
	r.phase = P_GO   # on_break gilt ab jetzt – auch für detach (mission_runner._busy fragt on_break)
	r.real = walk
	_enter_active(r)
	if r.detach.is_valid():
		r.detach.call(p)
	if r.stay:
		_arrive(r)
	else:
		_take(r, "controlled", true)
		_take(r, "hold_still", false)
		_take(r, "facing_override", false)
		_take(r, "post_sway", false)
		_take(r, "speed_factor", 1.0)
		if here:
			_arrive(r)
		elif cur > 0 and r.b_entry != null and not (r.b_entry.get("lift") as Dictionary).is_empty():
			r.phase = P_DOWN
			r.lift_time = 0.0
		else:
			_go(r)
	stats["started"] = int(stats["started"]) + 1
	break_started.emit(p, r.activity)


## SCHON MITTEN IN DER PAUSE (Stadtleben, city_life.gd: Start-Vorbereitung vor dem ersten Bild – „30 % mitten in einer Pause“):
## Ein angemeldeter Passant bekommt jetzt einen Platz (Bar draußen, Automat, Zigarette) im Bild, wird DIREKT dorthin gesetzt
## (niemand sieht es) und steht gleich in der Pose. Gleiche Regeln wie eine fällige Pause (frei, kein Alarm, Obergrenzen),
## danach geht der Takt normal weiter. true = Pause läuft.
func prestage(person) -> bool:
	var r: Rec = _recs.get(_id_of(person))
	if r == null or r.phase != P_NONE or r.kind != "pedestrian" or r.stay or _gone(r):
		return false
	var p = r.person
	if _alerted(p, r) or bool(p.get("controlled")) or (r.can_leave.is_valid() and not bool(r.can_leave.call(p))):
		return false
	var street_walkers := 0
	for a: Rec in _active:
		if a.real and a.kind in STREET_KINDS:
			street_walkers += 1
	if street_walkers >= MAX_STREET_WALKERS:
		return false
	_refresh_view()   # vor dem Missionsbeginn lief noch kein Takt: Bildausschnitt und Agenten jetzt
	var pos: Vector3 = (p as Node3D).global_position
	var plan := _choose(r, pos)
	if plan.is_empty():
		return false
	_start(r, plan, true)
	if r.phase != P_GO:
		return true   # schon am Platz (am Ort geraucht)
	if r.queued:
		r.queued = false
		_moves.erase(r)
	var spot: Vector3 = r.spot["pos"]
	(p as Node3D).global_position = Vector3(spot.x, maxf(spot.y, pos.y), spot.z)
	if p.has_method("park"):
		p.park()   # das alte Laufziel nicht weiterverfolgen (keine Wegsuche)
	_arrive(r)
	return true


## VIRTUELLE Pause (ungesehen, siehe Kopf): Uhr, kein Weg. Die Rolle pausiert trotzdem (on_break), damit ein Missionsposten
## nicht "auf Pause" weiterpatrouilliert.
func _start_virtual(r: Rec) -> void:
	var p = r.person
	var order := _order(r)
	var act: String = order[0] if not order.is_empty() else "smoke"
	if _shut_in(p):
		act = "smoke"   # versiegeltes Haus (siehe Kopf): auch auf der Uhr kein Mittag in der Bar
	var travel := 10.0
	if act == "lunch":
		var near = _call(NOODLE_BARS_PATH, "nearest", [(p as Node3D).global_position, LUNCH_RANGE])
		var bar = _venue_entry(near)
		var at := _venue_pos(near) if near is Dictionary and (near as Dictionary).get("door") is Vector3 else _venue_pos(bar)
		if bar != null and at.is_finite():
			travel = 2.0 * _flat((p as Node3D).global_position, at) * FOOTPATH / _speed(p)
		else:
			act = "smoke"
	elif act == "snack":
		travel = 2.0 * SNACK_RANGE * 0.5 / _speed(p)
	r.activity = act
	r.spot = {}
	r.venue = null
	r.saved = {}
	r.mine = {}
	r.est_back = 0.0
	r.t_end = _time + minf(_duration(r, act) + travel, VIRTUAL_MAX)
	r.phase = P_VIRTUAL
	r.real = false
	_enter_active(r)
	if r.detach.is_valid():
		r.detach.call(p)
	stats["started"] = int(stats["started"]) + 1
	break_started.emit(p, act)


## Rest einer aufgeräumten Pause (siehe Kopf): versteckt abwarten, dann durch die Tür zurück an den Platz.
func _start_hidden(id: int) -> void:
	var r: Rec = _recs.get(id)
	if r == null or r.phase != P_NONE or r.pending_hidden <= 0.0 or _gone(r):
		return
	var left := r.pending_hidden
	r.pending_hidden = 0.0
	var p = r.person
	r.activity = "lunch"
	r.spot = {}
	r.venue = null
	r.saved = {}
	r.mine = {}
	r.b_entry = r.entry
	r.b_floor = maxi(r.floor, 0)
	r.b_home = _home_of(r)
	r.est_back = LIFT_EST + 10.0
	r.t_end = _time + left
	r.phase = P_HIDDEN
	r.real = false
	_enter_active(r)
	if r.detach.is_valid():
		r.detach.call(p)
	_take(r, "controlled", true)
	_take(r, "hold_still", false)
	_take(r, "facing_override", false)
	_take(r, "post_sway", false)
	_take(r, "speed_factor", 1.0)
	_hide(r)
	stats["started"] = int(stats["started"]) + 1
	break_started.emit(p, r.activity)


func _enter_active(r: Rec) -> void:
	if not _active.has(r):
		_active.append(r)
	if not r.counted:
		r.counted = true
		_away_change(r, 1)


func _leave_active(r: Rec) -> void:
	_active.erase(r)
	if r.counted:
		r.counted = false
		_away_change(r, -1)
	if r.queued:
		r.queued = false
		_moves.erase(r)


## Merker übernehmen: alten Wert merken, eigenen setzen. Zurück kommt nur, was noch UNSER Wert ist (siehe _restore_flags).
func _take(r: Rec, field: String, value: Variant) -> void:
	var p = r.person
	if not r.saved.has(field):
		r.saved[field] = p.get(field)
	p.set(field, value)
	r.mine[field] = value


# ==============================================================================
#  LAUFENDE PAUSEN
# ==============================================================================

func _run_active() -> void:
	var real := 0
	var virt := 0
	var hidden := 0
	for r: Rec in _active.duplicate():
		if r.phase == P_NONE:
			_active.erase(r)
			continue
		if _gone(r):
			_drop(r, true)
			continue
		var p = r.person
		if r.phase == P_HIDDEN:
			hidden += 1
			if _time >= r.t_end:
				_come_back(r)
			continue
		if _alerted(p, r) or _taken_over(r):
			_abort(r, "alert")
			continue
		if r.alert.is_valid() and bool(r.alert.call(p)):
			_abort(r, "role")
			continue
		if r.phase == P_VIRTUAL:
			virt += 1
			if _time >= r.t_end or _watched((p as Node3D).global_position):
				_finish(r, false)   # die Kamera kommt: er steht ohnehin an seinem Platz
			continue
		if r.real:
			real += 1
		if r.kind in STREET_KINDS and r.real and _out_of_view((p as Node3D).global_position):
			_finish(r, false)   # aus dem Bild gelaufen: aufhören, damit er wieder einschlafen kann
			continue
		_step(r)
	stats["active"] = _active.size()
	stats["real"] = real
	stats["virtual"] = virt
	stats["hidden"] = hidden


## Ein Schritt im Ablauf einer sichtbaren Pause (siehe Kopf, WEG)
func _step(r: Rec) -> void:
	var p = r.person
	var it = _interiors()
	match r.phase:
		P_DOWN:
			_lift_leg(r, 0, P_RIDE_DOWN)
		P_RIDE_DOWN:
			if it != null and it.is_riding(p):
				return
			if it != null and int(it.floor_of(p)) == 0:
				_go(r)
			else:
				r.phase = P_DOWN   # Fahrt abgebrochen: noch einmal
				r.goal = Vector3.INF
		P_GO:
			_walk_leg(r, r.spot["pos"], P_HOP)
		P_HOP:
			if p.is_hopping() and _time < r.t_leg:
				return
			if p.is_hopping():
				p.end_hop()
			_arrive(r)
		P_AT:
			if _time >= r.t_end:
				_leave_spot(r)
		P_BACK:
			if r.b_floor > 0 and r.b_entry != null and it != null:
				if it.building_of(p) == r.b_entry and int(it.floor_of(p)) == r.b_floor:
					# nie unten angekommen (Aufzug aufgegeben, oben geraucht – _skip_leg): gleich an den Platz, statt den Aufzug
					# im Erdgeschoss auf einer anderen Etagenkarte zu suchen (Review 2026-10-13)
					r.phase = P_HOME
					r.retries = 0
					r.leg_target = Vector3.INF
				elif it.building_of(p) == r.b_entry and int(it.floor_of(p)) >= 0:
					_lift_leg(r, r.b_floor, P_RIDE_UP)   # Erdgeschoss (oder eine andere Etage): Aufzug dieser Etage hinauf
				else:
					# Von draußen zum Aufzug im Erdgeschoss: Die Stadtkarte führt durch die Tür, drinnen steigt die beobachtete
					# Figur selbst auf die Etagenkarte um (building_interiors._sync_walker_map). Ziel einmal je Wegstück.
					if not r.goal.is_finite():
						r.goal = it.lift_spot(r.b_entry, 0)
					if not r.goal.is_finite():
						_finish(r, false)   # Haus weg oder Erdgeschoss nie gebaut: die Rolle übernimmt hier
						return
					var at: Vector3 = (p as Node3D).global_position
					if not r.mark.is_finite() or _flat(at, r.mark) > 1.0:
						r.mark = at
						r.best_at = _time
					if r.leg_target.is_finite() and _time > r.t_leg and (_time - r.best_at > STALL_FAR or _time > r.t_leg + LEG_HARD):
						_finish(r, false)
						return
					_walk_to(r, r.goal, false)
			else:
				_walk_leg(r, r.b_home, P_HOP_HOME)
		P_RIDE_UP:
			if it != null and it.is_riding(p):
				return
			if it != null and int(it.floor_of(p)) == r.b_floor:
				r.phase = P_HOME
				r.retries = 0
				r.leg_target = Vector3.INF
			else:
				r.phase = P_BACK
				r.goal = Vector3.INF
		P_HOME:
			_walk_leg(r, r.b_home, P_HOP_HOME)
		P_HOP_HOME:
			if p.is_hopping() and _time < r.t_leg:
				return
			if p.is_hopping():
				p.end_hop()
			_finish(r, false)


## Zum Aufzug dieser Etage und hinauf/hinunter nach level
func _lift_leg(r: Rec, level: int, riding_phase: int) -> void:
	var p = r.person
	var it = _interiors()
	if it == null or r.b_entry == null:
		_skip_leg(r)
		return
	r.lift_time += TICK
	if r.lift_time > LIFT_GIVE_UP:
		_skip_leg(r)
		return
	var here := int(it.floor_of(p))
	if here < 0:
		_skip_leg(r)
		return
	if here == level:
		r.phase = riding_phase   # schon dort (Fahrt lief, Takt verpasst): die Fahrphase geht weiter
		r.goal = Vector3.INF
		return
	# Wie surgery_crew: erst dicht an der Kabine, nach etwas Geduld auch aus dem Umkreis der Mitfahrer
	var reach: float = Config.LIFT_REACH if r.lift_time < LIFT_PATIENCE else Config.COMPANION_REACH
	if it.ride(p, level, reach):
		r.phase = riding_phase
		r.leg_target = Vector3.INF
		r.goal = Vector3.INF
		return
	if not r.goal.is_finite() or r.goal_floor != here:
		r.goal = it.lift_spot(r.b_entry, here)
		r.goal_floor = here
	if not r.goal.is_finite():
		_skip_leg(r)
		return
	if _flat((p as Node3D).global_position, r.goal) <= 1.0 and p.nav_agent.is_navigation_finished() and not r.queued:
		return   # steht vor der Kabine: warten, ride() versucht es jeden Takt (nach LIFT_PATIENCE mit größerem Umkreis)
	_walk_to(r, r.goal, false)


## Ein Wegstück nicht geschafft: auf dem Hinweg wird an Ort und Stelle geraucht (oder umgekehrt), auf dem Rückweg ist die Pause
## hier zu Ende und die Rolle übernimmt.
func _skip_leg(r: Rec) -> void:
	match r.phase:
		P_DOWN, P_RIDE_DOWN, P_GO, P_HOP:
			_release_venue(r)
			r.activity = "smoke"
			r.spot = {"pos": (r.person as Node3D).global_position, "facing": _forward(r.person), "lean": false}
			r.venue = null
			_arrive(r)
		_:
			_finish(r, false)


## Zum Punkt laufen, die letzten Meter per hop_to; next = Phase nach dem Sprung
func _walk_leg(r: Rec, target: Vector3, hop_phase: int) -> void:
	var p = r.person
	var at: Vector3 = (p as Node3D).global_position
	var d := _flat(at, target)
	var level_ok := absf(at.y - target.y) < 1.5
	# HOCKER/TISCH (noodle_bars, drinnen): Der Punkt liegt oft in der Aussparung des Tresens, das Netz endet davor –
	# break_poses setzt das Bild auf den Hocker (OFFSET_MAX). Kein Sprung in die Möbel, Ankunft mit Toleranz.
	var seated: bool = hop_phase == P_HOP and (bool(r.spot.get("seat", false)) or bool(r.spot.get("inside", false)))
	if seated and level_ok and (d <= SEAT_REACH or (d <= SEAT_REACH + 0.5 and p.nav_agent.is_navigation_finished()
			and not r.queued and r.leg_target.is_finite())):
		_arrive(r)
		return
	if d <= ARRIVE and level_ok:
		if hop_phase == P_HOP:
			_arrive(r)
		else:
			_finish(r, false)
		return
	var finished: bool = p.nav_agent.is_navigation_finished() and not r.queued and r.leg_target.is_finite()
	if not r.mark.is_finite() or _flat(at, r.mark) > 1.0:
		r.mark = at
		r.best_at = _time
	var stalled: bool = r.leg_target.is_finite() and not r.queued and _time - r.best_at > (STALL_NEAR if d <= HOP_FROM else STALL_FAR)
	if d <= HOP_FROM and level_ok and (finished or stalled or d <= 1.2):
		if p.hop_to(target, HOP_PACE, HOP_TIME):
			r.phase = hop_phase
			r.t_leg = _time + HOP_TIME + 0.5
			return
		if hop_phase == P_HOP:
			_arrive(r)
		else:
			_finish(r, false)
		return
	# Frist: Wer noch vorankommt (Umweg über den Zebrastreifen), darf länger – nur wer steht, gibt auf
	if r.leg_target.is_finite() and _time > r.t_leg and (_time - r.best_at > STALL_FAR or _time > r.t_leg + LEG_HARD):
		_skip_leg(r)
		return
	if stalled:
		r.best_at = _time
	_walk_to(r, target, finished or stalled)


## Laufbefehl bestellen (Warteschlange, MOVES_PER_FRAME). again = das letzte Wegstück endete vor dem Ziel: neu versuchen.
func _walk_to(r: Rec, target: Vector3, again: bool) -> void:
	if r.queued:
		r.want = target
		return
	var p = r.person
	var same := r.leg_target.is_finite() and _flat(r.leg_target, target) < 0.3
	if same and not again and not p.nav_agent.is_navigation_finished():
		return
	if same and (again or p.nav_agent.is_navigation_finished()):
		r.retries += 1
		if r.retries > LEG_RETRIES:
			_skip_leg(r)
			return
	r.want = target
	r.queued = true
	_moves.append(r)


func _run_moves() -> void:
	var n := 0
	while n < MOVES_PER_FRAME and not _moves.is_empty():
		var r: Rec = _moves.pop_front()
		r.queued = false
		if r.phase == P_NONE or r.phase == P_AT or r.phase == P_VIRTUAL or r.phase == P_HIDDEN or _gone(r):
			continue
		if not r.want.is_finite():
			continue
		var p = r.person
		if p.is_hopping():
			p.end_hop()
		p.move_to(r.want)
		var fresh := not r.leg_target.is_finite() or _flat(r.leg_target, r.want) >= 0.3
		r.leg_target = r.want
		r.mark = Vector3.INF
		r.best_at = _time
		if fresh:
			r.retries = 0
			# großzügig: über Zebrastreifen ist der Fußweg leicht doppelt so lang wie die Luftlinie
			r.t_leg = _time + _flat((p as Node3D).global_position, r.want) * FOOTPATH * 2.4 / _speed(p) + LEG_SLACK
		n += 1
		stats["moves"] = int(stats["moves"]) + 1


func _go(r: Rec) -> void:
	r.phase = P_GO
	r.retries = 0
	r.leg_target = Vector3.INF
	r.goal = Vector3.INF
	_walk_to(r, r.spot["pos"], false)


## Am Platz: Blick, Pose, Uhr
func _arrive(r: Rec) -> void:
	var p = r.person
	var facing: Vector3 = r.spot.get("facing", Vector3.ZERO) if r.spot.get("facing", null) is Vector3 else Vector3.ZERO
	# break_poses dreht den Körper selbst zum Tresen/Automaten, solange niemand facing_override hält – nur ohne sie halten wir den Blick
	if not r.stay and facing != Vector3.ZERO and not _has_script(BREAK_POSES_PATH):
		_take(r, "facing_override", true)
		var pos: Vector3 = (p as Node3D).global_position
		_take(r, "face_point", pos + Vector3(facing.x, 0.0, facing.z).normalized() * 3.0)
	_call(BREAK_POSES_PATH, "start", [p, r.activity, r.spot])
	r.posed = true
	r.t_end = _time + _duration(r, r.activity)
	r.phase = P_AT


## Pause am Platz vorbei: Pose und Platz frei, zurück (oder fertig, wer keinen Platz hat)
func _leave_spot(r: Rec) -> void:
	_end_props(r)
	_give_back(r, "facing_override")
	_give_back(r, "face_point")
	if r.stay or not r.go_back or not r.b_home.is_finite():
		_finish(r, false)
		return
	r.phase = P_BACK
	r.retries = 0
	r.lift_time = 0.0
	r.leg_target = Vector3.INF
	r.goal = Vector3.INF


## Ende der versteckten Pause: vor der Haustür auftauchen und hineingehen
func _come_back(r: Rec) -> void:
	var it = _interiors()
	var door: Vector3 = (r.person as Node3D).global_position
	if it != null and r.b_entry != null:
		door = it.outside_spot(r.b_entry, r.b_home)
	_unhide(r, door)
	r.real = true
	r.phase = P_BACK
	r.retries = 0
	r.lift_time = 0.0
	r.leg_target = Vector3.INF
	r.goal = Vector3.INF


# ==============================================================================
#  ENDE UND ABBRUCH
# ==============================================================================

func _finish(r: Rec, aborted: bool) -> void:
	var p = r.person
	_end_props(r)
	var was_virtual := r.phase == P_VIRTUAL
	if r.phase == P_HIDDEN:
		_unhide(r, _home_of(r))
	_restore_flags(r, aborted)
	_leave_active(r)
	r.phase = P_NONE
	if aborted:
		_schedule(r, _time + lerpf(AFTER_ABORT.x, AFTER_ABORT.y, _h(r.hkey, 90 + r.cycle)))
		r.cycle += 1
		stats["aborted"] = int(stats["aborted"]) + 1
	else:
		_next_cycle(r)
		stats["finished"] = int(stats["finished"]) + 1
		if not was_virtual and not r.stay and r.go_back:
			var facing := _facing_of(r)
			if facing != Vector3.ZERO:
				_face(p, facing)
	r.activity = ""
	if r.resume.is_valid() and not bool(p.get("is_dead")) and p.get("persuaded_by") == null:
		r.resume.call(p)
	break_ended.emit(p, aborted)


## ALARM mitten in der Pause (siehe Kopf): sofort aufhören, die Rolle (und Kampf/Flucht) übernimmt. Kein neuer Laufbefehl,
## der eine Flucht beenden würde (move_to löscht run_dir) – wer noch geht, bleibt geparkt stehen (kostet keine Wegsuche).
func _abort(r: Rec, _why: String) -> void:
	var p = r.person
	if r.phase != P_VIRTUAL and r.phase != P_HIDDEN and not r.stay and (p.run_dir as Vector3) == Vector3.ZERO \
			and not (p.get("in_combat") == true) and float(p.get("panic_time") if p.get("panic_time") != null else 0.0) <= 0.0 \
			and not p.is_hopping() and not bool(p.get("parked")):
		p.park()
	_finish(r, true)


func _end_props(r: Rec) -> void:
	var p = r.person
	if r.posed and p != null and is_instance_valid(p):
		_call(BREAK_POSES_PATH, "stop", [p])
	r.posed = false
	_release_venue(r)


func _release_venue(r: Rec) -> void:
	var p = r.person
	if r.activity == "lunch" and r.venue != null:
		_call(NOODLE_BARS_PATH, "release_spot", [p])
	elif r.activity == "snack" and not r.spot.is_empty():
		_call(BREAK_VENUES_PATH, "release_snack", [p])
	elif r.activity == "smoke" and not r.spot.is_empty():
		_call(BREAK_VENUES_PATH, "release_smoke", [p])   # sonst hielte der Platz bis SMOKE_HOLD_MS
	if r.activity == "smoke":
		r.spot = {}
	r.venue = null
	if r.activity == "snack":
		r.spot = {}


## Eigene Merker zurückgeben – nur, wo noch UNSER Wert steht (siehe _take). combat: im Gefecht bleibt die Blickführung beim
## Kampf (npc_combat zielt über facing_override).
func _restore_flags(r: Rec, combat: bool) -> void:
	var p = r.person
	if p == null or not is_instance_valid(p):
		return
	var fighting: bool = combat and p.get("in_combat") == true
	for field: String in r.saved.keys():
		if fighting and (field == "facing_override" or field == "face_point"):
			continue
		_give_back(r, field)
	r.saved = {}
	r.mine = {}


func _give_back(r: Rec, field: String) -> void:
	if not r.saved.has(field):
		return
	var p = r.person
	if p.get(field) == r.mine.get(field):
		p.set(field, r.saved[field])
	r.saved.erase(field)
	r.mine.erase(field)


## Hat ein anderes System die Figur übernommen? controlled/hold_still stehen nicht mehr auf unserem Wert.
func _taken_over(r: Rec) -> bool:
	if r.stay or r.phase == P_VIRTUAL or r.phase == P_HIDDEN:
		return false
	var p = r.person
	if r.mine.has("controlled") and p.controlled != r.mine["controlled"]:
		return true
	if r.mine.has("hold_still") and p.hold_still != r.mine["hold_still"]:
		return true
	return false


## Steht der Bildausschnitt schon (activity_manager.view_poly mit mindestens drei Ecken)? Vorher – und headless ohne Kamera – sagt
## in_view_i zu jedem Punkt „nein“; dann gilt der alte Kreis.
static func _view_ready(activity: Object) -> bool:
	var script: Script = activity.get_script()
	var poly: Variant = script.get("view_poly") if script != null else null
	return poly is PackedVector2Array and (poly as PackedVector2Array).size() >= 3


## Aus dem Bild gelaufen: mehr als VIEW_OUT jenseits des Bildausschnitts (activity_manager.in_view_i; ohne ihn Kamera-Kreis +
## Hysterese) und weiter als Agenten-Radius + Hysterese von jedem Agenten (wie activity_manager)
func _out_of_view(pos: Vector3) -> bool:
	if _activity != null and is_instance_valid(_activity):
		if bool(_activity.in_view_i(pos, VIEW_OUT)):
			return false
	elif _cam.is_finite() and _flat(pos, _cam) < _cam_radius + Config.ACTIVE_HYSTERESIS:
		return false
	elif Views.extra_count() > 0 and Views.extra_pivot_margin(pos, Config.ACTIVE_RADIUS_CAMERA_BASE,
			Config.ACTIVE_RADIUS_PER_ZOOM) < Config.ACTIVE_HYSTERESIS:
		return false   # Multiplayer Stufe 0: ohne Ausschnitt der Kreis um jeden Zusatz-Pivot (mit Ausschnitt fragt in_view_i alle)
	for a: Vector3 in _agents_pos:
		if _flat(pos, a) < Config.ACTIVE_RADIUS_AGENT + Config.ACTIVE_HYSTERESIS:
			return false
	return true


## Liegt der Ort im Bild (Bildausschnitt + VIEW_IN, activity_manager.in_view_i; ohne ihn der Wach-Radius um den Pivot) oder im
## Radius eines Agenten? Ziel einer Straßenpause (siehe _choose) und Bedingung, dass ein Passant überhaupt eine beginnt.
func _in_view(pos: Vector3) -> bool:
	if not pos.is_finite():
		return false
	if _activity != null and is_instance_valid(_activity):
		if bool(_activity.in_view_i(pos, VIEW_IN)):
			return true
	elif _cam.is_finite() and _flat(pos, _cam) <= _cam_radius:
		return true
	elif Views.extra_count() > 0 and Views.extra_pivot_margin(pos, Config.ACTIVE_RADIUS_CAMERA_BASE,
			Config.ACTIVE_RADIUS_PER_ZOOM) <= 0.0:
		return true   # Multiplayer Stufe 0: ohne Ausschnitt der Kreis um jeden Zusatz-Pivot (mit Ausschnitt fragt in_view_i alle)
	for a: Vector3 in _agents_pos:
		if _flat(pos, a) <= Config.ACTIVE_RADIUS_AGENT:
			return true
	return false


# ==============================================================================
#  ALARM (is_alert)
# ==============================================================================

## Merker der Figur selbst (ohne Lagebild): tot, liegt, betäubt, aus der Welt, im Wagen, Psycho, Flucht, Hände hoch, Hocke,
## Zustoßen, Schleifen, Gefecht, Panik, Bekehrung, Leichenfund, Absuchen, Feuer, OP-Team …
static func _person_alert(p, r: Rec) -> bool:
	if p == null or not is_instance_valid(p):
		return true
	if bool(p.get("is_dead")) or bool(p.get("is_down")):
		return true
	if p.has_method("stunned") and p.stunned():
		return true
	if bool(p.get("displaced")):
		var it = null
		var k := instance()
		if k != null:
			it = k._interiors()
		var riding: bool = it != null and it.is_riding(p)
		var hidden: bool = r != null and r.phase == P_HIDDEN
		if not riding and not hidden:
			return true
	if p.get("in_vehicle") != null or p.get("boarding") != null:
		return true
	if float(p.get("psycho_time")) > 0.0 or (p.get("run_dir") as Vector3) != Vector3.ZERO or bool(p.get("hands_up")):
		return true
	if float(p.get("place_down")) > 0.0 or float(p.get("stab_time")) > 0.0 or bool(p.get("hauling")) \
			or float(p.get("heave_time")) > 0.0:
		return true
	if p.get("in_combat") == true:
		return true
	var panic = p.get("panic_time")
	if panic != null and float(panic) > 0.0:
		return true
	var converting = p.get("convert_time")
	if converting != null and float(converting) > 0.0:
		return true
	if p.get("persuaded_by") != null:
		return true
	for meta: String in ALERT_METAS:
		if p.has_meta(meta):
			return true
	return false


## Volle Prüfung: Merker der Figur + Lagebild (Kampf-KI, Fraktionsjagd, Polizei, Missionsalarm) + Rollen-Alarm
func _alerted(p, r: Rec) -> bool:
	if _person_alert(p, r):
		return true
	var npc = _ref("npc_combat")
	if npc != null and (npc.is_attacking(p) or npc.describe(p) != ""):
		return true
	var role := str(p.get("role")) if p.get("role") != null else ""
	var faction: String = Config.FACTION_OF_ROLE.get(role, "")
	if faction != "" and _hunted.has(faction):
		return true   # Fahndung/Jagd der eigenen Fraktion (auch „aufgeflogen“), Zentrale angegriffen
	if role == Config.ROLE_POLICE:
		if _wanted:
			return true
		var pr = _ref("police_response")
		if pr != null and pr.has_method("on_duty") and pr.on_duty(p):
			return true
	if p.has_meta("mission_unit"):
		if _alarm:
			return true
		var runner = _ref("mission_runner")
		if runner != null:
			if runner.has_method("hunting") and runner.hunting(p):
				return true
			var units = runner.get("units")
			if units is Dictionary:
				var u = (units as Dictionary).get(str(p.get_meta("mission_unit")))
				if u != null and float(u.get("sweep_left")) > 0.0:
					return true
	if r != null and r.phase != P_NONE and r.phase != P_VIRTUAL and r.phase != P_HIDDEN:
		# Mitten in der Pause: Schießerei in der Nähe – Bewaffnete und Polizei lassen alles stehen (Zivilisten flüchten ohnehin)
		var armed: bool = str(p.get("weapon_name")) != "" or role == Config.ROLE_POLICE
		if armed and fight_near((p as Node3D).global_position):
			return true
	return false


# ==============================================================================
#  VERSTECKEN (Rest einer aufgeräumten Pause) – Muster floor_life._park_recruit
# ==============================================================================

func _hide(r: Rec) -> void:
	var p = r.person
	var it = _interiors()
	var watched := false
	if it != null:
		watched = it._is_watched(p)
		it.unwatch(p)
	r.hide_state = {"layer": p.collision_layer, "visible": p.visible, "mode": p.process_mode,
		"avoid": p.nav_agent.avoidance_enabled, "watched": watched}
	p.velocity = Vector3.ZERO
	p.nav_agent.velocity = Vector3.ZERO
	p.nav_agent.avoidance_enabled = false
	p.visible = false
	p.collision_layer = 0
	p.displaced = true
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var crowd = _ref("crowd")
	if crowd != null:
		crowd.pedestrians.erase(p)
		crowd.awake.erase(p)
	p.set_meta(HIDDEN_META, true)
	_unwatch_hidden.call_deferred(p)


## Noch einmal am Ende des Bildes abmelden (siehe floor_life._unwatch_parked: der 0,1-s-Durchlauf läuft über eine Kopie)
func _unwatch_hidden(p) -> void:
	var it = _interiors()
	if it != null and is_instance_valid(p) and p.has_meta(HIDDEN_META):
		it.unwatch(p)


func _unhide(r: Rec, at: Vector3) -> void:
	var p = r.person
	if p == null or not is_instance_valid(p) or not p.has_meta(HIDDEN_META):
		return
	p.remove_meta(HIDDEN_META)
	var s := r.hide_state
	(p as Node3D).global_position = at
	p.displaced = false
	p.collision_layer = int(s.get("layer", Config.LAYER_AGENTS))
	p.visible = bool(s.get("visible", true))
	p.process_mode = s.get("mode", Node.PROCESS_MODE_INHERIT)
	p.nav_agent.avoidance_enabled = bool(s.get("avoid", true))
	var crowd = _ref("crowd")
	if crowd != null:
		if not crowd.pedestrians.has(p):
			crowd.pedestrians.append(p)
		if not crowd.awake.has(p):
			crowd.awake.append(p)
	var it = _interiors()
	if it != null and bool(s.get("watched", false)):
		it.watch_extra(p)   # er kommt von draußen herein – das Haus trägt ihn beim Durchgehen der Tür selbst ein
	r.hide_state = {}


# ==============================================================================
#  HILFEN
# ==============================================================================

## Geschätzte Restzeit bis zurück am Platz
func _left(r: Rec) -> float:
	var p = r.person
	var valid: bool = p != null and is_instance_valid(p)
	var speed := _speed(p) if valid else Config.NPC_SPEED
	match r.phase:
		P_VIRTUAL:
			return maxf(r.t_end - _time, 0.0)
		P_HIDDEN:
			return maxf(r.t_end - _time, 0.0) + r.est_back
		P_AT:
			return maxf(r.t_end - _time, 0.0) + r.est_back
		P_DOWN, P_RIDE_DOWN, P_GO, P_HOP:
			var rest := r.est_go
			if valid and r.spot.get("pos") is Vector3:
				rest = _flat((p as Node3D).global_position, r.spot["pos"]) * FOOTPATH / speed
			return rest + _duration(r, r.activity) + r.est_back
		P_BACK, P_RIDE_UP, P_HOME, P_HOP_HOME:
			if valid and r.b_home.is_finite():
				return _flat((p as Node3D).global_position, r.b_home) * FOOTPATH / speed \
					+ (LIFT_EST if r.phase == P_BACK and r.b_floor > 0 else 0.0)
			return r.est_back
	return 0.0


static func _speed(p) -> float:
	if p == null or not is_instance_valid(p):
		return Config.NPC_SPEED
	return maxf(float(p.get("speed")) * maxf(float(p.get("speed_factor")), 0.5), 0.8)


static func _forward(p) -> Vector3:
	var f: Vector3 = -(p as Node3D).global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


## Weich in diese Richtung drehen (wie floor_life._face / pedestrian._face_street)
static func _face(p, dir: Vector3) -> void:
	if p == null or not is_instance_valid(p) or dir == Vector3.ZERO:
		return
	var node: Node3D = p
	var yaw := atan2(-dir.x, -dir.z)
	var tween := node.create_tween()
	tween.tween_property(node, "rotation:y", node.rotation.y + wrapf(yaw - node.rotation.y, -PI, PI), 0.5) \
		.set_trans(Tween.TRANS_SINE)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Gleichverteilter Wert 0..1 aus Schlüssel und Zweck – eigener Hash statt Würfel (der Stadtwürfel bleibt unberührt). Mit der
## Lebens-Saat der Karte: andere Saat = anderer Takt.
static func _h(key: String, purpose: int) -> float:
	return float(hash([key, purpose, SALT, LifeSeed.value]) & 0xFFFFFF) / float(0xFFFFFF)


# --- Bausteine der Nachbarn (noodle_bars, break_venues, break_poses), per load() ---

func _has_script(path: String) -> bool:
	return _script(path) != null


func _script(path: String) -> Script:
	if not _scripts.has(path):
		var s: Script = null
		if ResourceLoader.exists(path):
			s = load(path) as Script
		_scripts[path] = s
		var names := {}
		if s != null:
			for m: Dictionary in s.get_script_method_list():
				names[str(m.get("name", ""))] = true
		_methods[path] = names
	return _scripts[path]


## Statische Funktion eines Nachbarbausteins aufrufen; null, wenn es ihn (noch) nicht gibt.
func _call(path: String, method: String, args: Array) -> Variant:
	var s := _script(path)
	if s == null or not (_methods[path] as Dictionary).has(method):
		return null
	return s.callv(method, args)
