extends Node
## notoriety.gd – Aufmerksamkeit: Ziel ist, nicht aufzufallen. Jeder Agent hat einen Wert von 0 bis 100.
##   Steigt durch: gezogene Waffe vor Zeugen, Schüsse, Verletzte und Tote (Zivilisten und Polizei zählen mehr),
##   Explosionen, zerstörte Autos, einstürzende Gebäude, Überzeugen. Zeugen in Sichtweite verstärken das;
##   ungesehene Taten fallen weniger auf (Lärm hört man trotzdem).
##   Sinkt, solange der Agent unbeobachtet ist, die Waffe weggesteckt hat oder getarnt ist.
##   Taten überzeugter Gefolgsleute zählen für ihren Agenten. Eine offen getragene Waffe allein macht höchstens
##   VERDÄCHTIG – wer die Warnung der Polizei ignoriert (npc_combat.gd), wird aber gesucht.
## SICHTKEGEL (Nutzerwunsch 2026-10-11: „führe sichtkegel ein“): Zeuge ist nur, wer die Stelle VOR sich hat
##   (vision.gd: Kegel aus Körper + Oberkörper + Kopf, ganz nah und im Gefecht rundum), dann wie bisher Reichweite,
##   im Haus nur nah, Sichtstrahl. Das gilt für alles Leise: gezogene Waffe (1-Hz-Prüfung), Waffe aufheben/ablegen,
##   Überzeugen, Sachbeschädigung, Verletzte und Tote, report(). LAUTES hört man und dreht sich danach um – Schüsse,
##   Explosionen, Einstürze, Autowracks zählen weiter rundum (_witnesses(..., cone = false)).
## GESEHEN = VERDÄCHTIG (Nutzerwünsche 2026-10-11: „wenn jemand sieht wie ich eine waffe aufhebe macht mich das
##   verdächtig“, „wenn jemand sieht dass ich jemanden attackiere“): seen_floor hebt den Wert auf mindestens SEEN_FLOOR
##   (über der Schwelle VERDÄCHTIG), sobald ein Augenzeuge den TÄTER selbst sieht – beim Aufheben einer Waffe
##   (weapon_drops.take), beim Angriff (combat.attack_started: MD-9-Ausholen, Schuss auf eine Person) und bei jedem
##   DIREKTEN Treffer/Toten (der Täter hat eben selbst angegriffen, SEEN_FLOOR_ACT_MS – Zeitbombe, Draht, Brand, Schwarzes
##   Loch Sekunden später nicht; das überlebende Opfer zählt selbst als Zeuge, wenn es den Täter im Kegel hat).
##   Nicht in Notwehr (das Opfer greift gerade den Trupp an) und nicht getarnt (gesehen wurde der Klon).
##   Ungesehen aufheben/ablegen kostet gar nichts mehr (report_witnessed). Ein ungesehener MD-9-Mord (Opfer-Meta
##   "unseen_kill", combat.dissolve_now) zählt überhaupt nicht – kein Wert, keine Fahndungsmeldung.
## Stufen (mit etwas Abstand beim Herabstufen, damit sie nicht flackern):
##   0 UNAUFFÄLLIG, 1 VERDÄCHTIG (ab 25): Polizei warnt bei gezogener Waffe, Unguided werden aggressiv,
##   2 GESUCHT (ab 50): Fahndung – Polizei und Polizeiautos schießen auf Sicht, andere Fraktionen sind gewarnt,
##      Fahndungsbilder auf den Himmels-Werbungen über den Kreuzungen (wanted_posters.gd),
##   3 HÖCHSTE FAHNDUNG (ab 80): alle Bewaffneten schießen sofort. 100 = Limit überschritten.
## PAKET BTS (2026-11-24), S1 – MODUSREGEL ON_SHOT (police_checks, Modes.POLICE_ON_SHOT, heute ELIMINATION): Ein Spieler-Agent
##   (owner_player ≥ 1) wird nur kontrolliert (scan_ok) und steigt nur über VERDÄCHTIG (_set_level, Kappe ON_SHOT_CAP 49), wenn er in
##   den letzten CAUSE_KEEP_MS selbst eine Tat vor Zeugen begangen hat: eigener Schuss oder eigene Explosion GEHÖRT (Zeugen rundum)
##   oder eigener Treffer/Toter GESEHEN (Zeugen im Kegel an der Stelle des Opfers – genau die Zählung des Betrags). Gezogene Waffe,
##   Aufheben, „together“, Flucht, ignorierte Warnung, Bombe, Leiche sind KEIN Anlass (_raise_floor setzt keinen). Ein schon höherer
##   Wert sinkt durch die Kappe nicht. RANDOM/ON_CAUSE: Zeugenzählung, Beträge, Reihenfolge und Strahlen bit-gleich – dazu kommt nur
##   die Grund-Buchführung why_of (Grund der letzten Erhöhung: shot, blast, attack, scan, report, warning, drawn, pickup, together,
##   fled, haul, bomb, other …; für die heat-Zeile des MatchLogs).
## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2 – KEINE FAHNDUNG (heat_off, Modusspalte notoriety "off", heute ONSLAUGHT): setup
##   hängt sich an kein Signal, _levels bleibt leer, _process und _set_level tun nichts, scan_ok ist false. Damit bleibt jeder Agent
##   UNAUFFÄLLIG: kein stage_changed/noticed/scan_result/check_fled, keine Zeugenstrahlen – keine NOTICED-/MANHUNT-/MOST-WANTED-Zeile.

signal stage_changed(agent, stage: int)
## Jemand hat den Agenten gesehen (Tat vor Zeugen, gezogene Waffe, als Gesuchter erkannt) – für die Fahndung.
signal noticed(agent, position: Vector3)
## Ein Polizei-Scan ist fertig (police_scan): identified = als Agent erkannt (erkennbare Waffe dabei), sonst sauber.
## source: wer gescannt hat ("POLICE", "PATROL CAR", "AIR PATROL") – für das Banner.
signal scan_result(agent, source: String, identified: bool)
## Ein Agent hat sich einer Kontrolle entzogen (weitergegangen, police_patrol / sweep_scans) – fürs Banner.
signal check_fled(agent, source: String)

const Config = preload("res://scripts/config.gd")
## Nur für bystanders.looks_like_weapon/scan_betrays: EINE Regel dafür, was als Waffe gilt (Molecular Dissolver nicht).
const Bystanders = preload("res://scripts/characters/bystanders.gd")
## Sichtkegel: die EINE Regel dafür, was eine Figur sieht (dieselbe zeichnet vision_cones.gd auf den Boden).
const Vision = preload("res://scripts/characters/vision.gd")
## Multiplayer Stufe 0 (2026-11-17): Die Fahndung läuft für die Agenten ALLER Trupps (Squads.all_agents; mit einem Trupp dieselben
## Agenten in derselben Reihenfolge). Agenten eines später gegründeten Trupps bekommen ihre Werte beim ersten Gebrauch (level/stage
## lesen mit Vorgabe 0, _quiet setzt _process). Verdacht springt nur auf Kameraden desselben Teams (Squads.same_side).
const Squads = preload("res://scripts/net/squads.gd")
## Versus 0.9 (E1) (2026-11-22), A19: Rennen und Bewaffnung für den Kontroll-Anlass (scan_ok) – dieselbe Regel wie die
## Auffälligkeit der Streife (conspicuous.gd lädt ohnehin schon mit bystanders.gd).
const Conspicuous = preload("res://scripts/characters/conspicuous.gd")
## EIN REGELWERK (E-R) (2026-11-23): Polizeikontrolle als Modusregel M10 (Modes.POLICE_RANDOM / POLICE_ON_CAUSE, scan_ok)
const Modes = preload("res://scripts/data/modes.gd")

const STAGE_NAMES := ["UNNOTICED", "SUSPICIOUS", "WANTED", "MOST WANTED"]
const STAGE_COLORS := [Color(0.35, 0.9, 0.55), Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.15), Color(1.0, 0.15, 0.2)]
const THRESHOLDS := [0.0, 25.0, 50.0, 80.0]
const HYSTERESIS := 8.0
const MAX_LEVEL := 100.0

const WITNESS_RANGE := 16.0         # so weit sehen Passanten und Polizei eine Tat
const WINDOW_WITNESS_RAYS := 8      # Insassen an Fenstern (_witnesses): höchstens so viele Sichtstrahlen je Zählung
const UNSEEN_FACTOR := 0.35         # ungesehene Taten (nur hörbar) fallen weniger auf
const WITNESS_BONUS := 0.12         # je Zeuge zusätzlich
const POLICE_WITNESS_BONUS := 0.5   # Polizei als Zeuge wiegt schwerer
const DISGUISE_FACTOR := 0.2        # getarnt: Taten fallen kaum auf

## Grundwerte je Ereignis
const EVENT_SHOT := 3.0             # Feuern (etwa alle 0,5 s)
const EVENT_HURT := 5.0
const EVENT_KILL_CIVILIAN := 20.0
const EVENT_KILL_POLICE := 30.0
const EVENT_KILL_ARMED := 8.0       # bewaffnete Gegner (Unguided, Miliz, Church, fremde Agenten)
const EVENT_EXPLOSION := 12.0
const EVENT_CAR_DESTROYED := 10.0
const EVENT_BUILDING := 35.0
const EVENT_PERSUADE := 4.0
## SACHBESCHÄDIGUNG – absichtlich klein. Eine zertrümmerte Mülltonne ist kein Kapitalverbrechen, sie fällt
## nur auf, wenn jemand zusieht. Die beiden Ereignisse hängen an props.prop_destroyed und
## destruction.structure_destroyed; wer sie verursacht hat, steht in keiner der beiden Meldungen – das
## weiß nur combat.gd (culprit_for: letzter Treffer auf ein Objekt in der Nähe, höchstens 1,5 s her).
const EVENT_PROP_DESTROYED := 1.0   # Laterne, Tonne, Automat, Bank, Baum ...
const EVENT_STRUCTURE := 3.0        # Mauerabschnitt, Mast, Teil eines Wahrzeichens
## Waffen vom Boden aufheben und ablegen. Vor Zeugen ist beides auffällig: Wer sich mitten auf der
## Straße bückt und die Waffe eines Toten einsteckt, tut das nicht unbemerkt. Aufheben wiegt schwerer
## als Ablegen – man rüstet sich auf, statt sich zu entwaffnen. Seit dem Sichtkegel zählen beide NUR gesehen
## (report_witnessed); eine gesehene aufgehobene Waffe macht zudem VERDÄCHTIG (seen_floor).
const EVENT_WEAPON_TAKEN := 9.0
const EVENT_WEAPON_DROPPED := 4.0
const WEAPON_SHOWN_PER_WITNESS := 0.6  # je Sekunde und Zeuge bei gezogener Waffe
const WEAPON_SHOWN_CAP := 45.0      # so weit treibt die gezogene Waffe allein den Wert (unter GESUCHT)
const HURT_REPEAT_MS := 600         # Dauerwaffen (Flammenwerfer, Lanze) melden Treffer ständig – so oft zählt einer
## Dieselbe Sperre für Sachbeschädigung, aber je VERURSACHER statt je Opfer: Eine Minigun (Takt 0,06 s)
## räumt eine Reihe Mülltonnen ab und setzte sonst 16 Meldungen je Sekunde ab – die Aufmerksamkeit stünde
## in zwei Sekunden auf HÖCHSTE FAHNDUNG. Am Objekt zu sperren hülfe nichts: Ein Schwenk über zehn Objekte
## umginge die Sperre genau zehnmal.
const PROPERTY_REPEAT_MS := 600
## ... und hier hört Sachbeschädigung auf zu zählen: Wer nur Dinge kaputtmacht, wird VERDÄCHTIG (25), aber
## nie allein GESUCHT (50). Derselbe Gedanke wie bei der offen getragenen Waffe, darum derselbe Wert.
const PROPERTY_CAP := 45.0
## GESEHEN = VERDÄCHTIG (seen_floor): Ein Augenzeuge, der den Agenten eine Waffe aufheben oder jemanden angreifen sieht,
## hebt den Wert auf mindestens diesen. 30 statt knapp 25: Mit HYSTERESIS 8 fällt die Stufe erst unter 17 – ungesehen
## (2/s nach QUIET_TIME 6 s) also nach rund 12 s, unter Augen (0,6/s) nach rund 28 s. Knapp über 25 kippte sie sofort
## wieder hin und her, wenn das Banner noch steht.
const SEEN_FLOOR := 30.0
## je TÄTER höchstens so oft suchen (Dauerfeuer, Flammenwerfer: Strahlen sparen). Je Täter, nicht je Agent: Ein Gefolgsmann,
## der außer Sicht zuschlägt, sperrte sonst die Suche, wenn sein Agent im selben Augenblick vor einem Polizisten angreift.
const SEEN_FLOOR_REPEAT_MS := 500
const SEEN_FLOOR_RAYS := 8          # Sichtstrahlen je Suche (Kegel und Reichweite davor kosten keinen)
## Treffer und Tote (person_hurt/person_killed) machen nur VERDÄCHTIG, wenn der Täter eben selbst angegriffen hat
## (shots_fired, attack_started, höchstens so lange her). Sonst ist der Schaden VERZÖGERT – Zeitbombe (10 s), Draht,
## Ion-Mine, Brand, wanderndes Schwarzes Loch –, und wer den Agenten JETZT irgendwo harmlos gehen sieht, hat keinen
## Angriff gesehen. 2 s: Granate (Zünder 1,5 s) und Rakete zählen noch, die gesehene Wurf-/Schusshand ist eben erst gesunken.
const SEEN_FLOOR_ACT_MS := 2000
## Getarnt (Clone Shield) sahen die Zeugen den Polizisten/Passanten, nicht den Agenten – kein Mindestwert. Die Taten zählen
## weiter mit DISGUISE_FACTOR. true, falls die Tarnung davor doch nicht schützen soll.
const SEEN_FLOOR_DISGUISED := false
## GEZOGENE WAFFE VOR AUGEN = SEHR VERDÄCHTIG (Nutzerwunsch 2026-10-11: „wenn meine agenten im sichtfeld von wem eine waffe
## gezogen hat ist das sehr verdächtig“): Sieht jemand (Sichtkegel, freie Sicht) einen ungetarnten Agenten mit gezogener
## Waffe – beim Ziehen sofort (_drawn_floor), mit schon gezogener Waffe im Sekundentakt (_process) –, steigt der Wert auf
## mindestens diesen: obere Hälfte von VERDÄCHTIG, deutlich über dem Aufheben (SEEN_FLOOR 30). GESUCHT macht die Waffe
## allein weiterhin nicht (WEAPON_SHOWN_CAP 45) – das macht erst die ignorierte Polizei-Warnung (npc_combat).
## Ausgenommen: getarnt (wie das übrige „Waffe gezeigt“) und der laufende MD-9-Stoß – dort ist die Klinge ein Angriff
## (attack_started, „SEEN ATTACKING“), und das Opfer direkt am Agenten (VISION_CLOSE) wäre sonst Zeuge jedes Rückenstichs.
const SEEN_DRAWN_FLOOR := 40.0
## MITGEHANGEN (Nutzerwunsch 2026-10-11: „wenn jemand aus meinem Trupp verdächtig ist und meine Agents zusammen stehen, macht
## es sie alle verdächtig“): Steht ein ungetarnter Agent ab Stufe VERDÄCHTIG unter Augen (im Sekundentakt mindestens ein Zeuge),
## werden die ungetarnten Agenten in TOGETHER_RANGE um ihn mindestens VERDÄCHTIG (SEEN_FLOOR, Grund "together"). Weiter hinauf
## (GESUCHT) überträgt sich nichts. Getarnte zählen nicht dazu – sie sehen aus wie jemand anderes. In einer leeren Gasse
## (kein Zeuge) überträgt sich nichts.
const TOGETHER_RANGE := 6.0
const TOGETHER_BAND := 2.5          # mehr Höhenunterschied = andere Etage: nicht zusammen
## PAKET BTS (2026-11-24), S1 – ON_SHOT: so lange gilt eine eigene Tat vor Zeugen als Anlass (has_cause) ...
const CAUSE_KEEP_MS := 60000
## ... und so hoch (knapp unter GESUCHT 50) steigt ein Spieler-Agent ohne Anlass höchstens (_set_level)
const ON_SHOT_CAP := 49.0

## Abklingen je Sekunde
const DECAY_UNSEEN := 2.0
const DECAY_SEEN := 0.6
const DECAY_DISGUISED := 4.0
const QUIET_TIME := 6.0             # so lange nach einer Tat klingt nichts ab
## Gesucht: Zeugen erkennen den Agenten und melden ihn – der Wert sinkt erst, wenn ihn eine Weile niemand
## gesehen hat (in Gebäuden verstecken, tarnen), und dann langsamer.
const WANTED_UNSEEN_TIME := 15.0
const DECAY_WANTED := 0.5

var _squad
var _crowd
var _combat            # combat.gd: liefert zu einer Sachbeschädigung den Verursacher (culprit_for)
var interiors          # building_interiors.gd (optional): in Gebäuden sieht einen nur, wer nah dran ist
var _levels := {}      # Agent -> Wert
var _stages := {}      # Agent -> Stufe
var _quiet := {}       # Agent -> Sekunden seit der letzten Tat
var _tick := 0.0
var _last_blast := {}  # {"agent", "pos", "time"} – für Gebäude-Einstürze
var _hurt_ms := {}     # Opfer-ID -> Zeitpunkt des zuletzt gezählten Treffers
var _property_ms := {} # Agenten-ID -> Zeitpunkt der zuletzt gezählten Sachbeschädigung (PROPERTY_REPEAT_MS)
var _seen_ms := {}     # Agent -> zuletzt als Gesuchter gesehen (Zeugen, Polizei)
var _floor_ms := {}    # Täter-ID -> letzte Augenzeugen-Suche (SEEN_FLOOR_REPEAT_MS)
var _acted_ms := {}    # Täter-ID -> letzter eigener Angriff: shots_fired, attack_started (SEEN_FLOOR_ACT_MS)
var _reason := {}      # Agent -> "pickup"/"attack"/"drawn", nur WÄHREND _set_level (für das Banner, reason())
var _shown_was := {}   # Agent -> zeigte im letzten Bild ungetarnt eine Waffe (Übergang = gerade gezogen: _drawn_floor)
var _seen_now := {}    # Agent -> Zeugen im letzten Sekundentakt (für TOGETHER_RANGE)
## EIN REGELWERK (E-R) (2026-11-23), M10: POLICE CHECKS – "RANDOM" (Vorgabe; Kampagne, Free Roam, Koop: Kontrollen wie bisher)
## oder "ON_CAUSE" (Spieler-Agenten nur bei Anlass, scan_ok – ONSLAUGHT, wählbar auf der freien Karte). Statt des
## Versus-Schalters versus_calm (E1, A19); main._build_world setzt den Wert in BEIDEN Rollen aus Modes.police_checks(game_mode, Wahl).
## PAKET BTS (2026-11-24), S1: oder "ON_SHOT" (ELIMINATION, nur Modusvorgabe) – Anlass nur eigene Tat vor Zeugen (Kopf der Datei).
var police_checks := Modes.POLICE_RANDOM
## PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: true = keine Fahndung (Modes.notoriety_on false). main setzt es in BEIDEN Rollen
## VOR add_child/setup – später gesetzt wirkte es nicht mehr auf die Signale (siehe setup).
var heat_off := false
## PAKET BTS (2026-11-24), S1: Instanz-Id (int) → Zeitpunkt (ms) der letzten eigenen Tat vor Zeugen (nur bei ON_SHOT gefüllt, _note_cause).
## Schlüssel immer var id: int = agent.get_instance_id(); nie durchlaufen.
var _cause_ms := {}
## PAKET BTS (2026-11-24), B5-heat: Grund der laufenden Erhöhung ("shot", "blast", "attack", "scan", "report"/report(why), "drawn") –
## nur WÄHREND des Aufrufs gesetzt, danach wieder der alte Wert; _reason (Knoten-Schlüssel) geht vor.
var _why_ctx := ""
## PAKET BTS (2026-11-24), B5-heat: Instanz-Id (int) → Grund der letzten Erhöhung (why_of); nie durchlaufen.
var _why_last := {}


func _init() -> void:
	name = "Notoriety"


func setup(squad, crowd, combat, traffic, destruction) -> void:
	_squad = squad
	_crowd = crowd
	_combat = combat
	# PAKET BTS (2026-11-24), ONSLAUGHT-Nacharbeit M2: keine Fahndung – kein Signal, kein Agent in _levels. Jede öffentliche Meldung
	# (report, report_witnessed, police_scan, seen_floor, fled_check, seen_hauling, seen_planting) prüft _levels/_is_agent und tut nichts.
	if heat_off:
		return
	for agent in squad.agents:
		_levels[agent] = 0.0
		_stages[agent] = 0
		_quiet[agent] = QUIET_TIME
	combat.shots_fired.connect(_on_shots_fired)
	combat.person_hurt.connect(_on_person_hurt)
	combat.person_killed.connect(_on_person_killed)
	combat.explosion_caused.connect(_on_explosion)
	combat.persuaded.connect(func(agent, _target) -> void: _add(agent, EVENT_PERSUADE, agent.global_position))
	# Angriffsbeginn (MD-9-Ausholen, Schuss auf eine Person) – has_signal, damit ein combat ohne das Signal nicht abbricht.
	if combat.has_signal("attack_started"):
		combat.attack_started.connect(_on_attack_started)
	# Ferngezündete Remote Explosive (Nutzer 2026-10-19: „das kann man nicht nachvolziehen wer das war“): ohne Täter – nur die
	# letzte Explosion für Einstürze wird damit ANONYM (_on_anonymous_blast), sonst erbte ein Einsturz die Granate von vorhin
	if combat.has_signal("anonymous_blast"):
		combat.anonymous_blast.connect(_on_anonymous_blast)
	traffic.car_wrecked.connect(_on_car_wrecked)
	if destruction != null:
		destruction.building_collapsed.connect(_on_building_collapsed)
		# Sachbeschädigung. has_signal, weil die Aufmerksamkeit auch dann laufen muss, wenn eines der
		# beiden Register fehlt – ein fehlendes Signal darf den Stadtaufbau nicht abbrechen.
		if destruction.has_signal("structure_destroyed"):
			destruction.structure_destroyed.connect(_on_structure_destroyed)
		if destruction.props != null and destruction.props.has_signal("prop_destroyed"):
			destruction.props.prop_destroyed.connect(_on_prop_destroyed)


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

func level(agent) -> float:
	return _levels.get(agent, 0.0)


func stage(agent) -> int:
	return _stages.get(agent, 0)


## Höchste Stufe aller lebenden Agenten.
func top_stage() -> int:
	var top := 0
	for agent in Squads.all_agents():
		if agent.is_alive():
			top = maxi(top, stage(agent))
	return top


## Polizei (Beamte, Streifenwagen) hat den Agenten gesehen: Fahndung klingt vorerst nicht ab.
func police_saw(agent, _pos := Vector3.ZERO) -> void:
	if _levels.has(agent):
		_seen_ms[agent] = Time.get_ticks_msec()


## POLIZEI-SCAN FERTIG (Fußstreife, Streifenwagen, Drohne – police_patrol.gd, police_drones.gd). Trägt der Agent eine
## erkennbare Waffe, gezogen oder weggesteckt (bystanders.scan_betrays), ist er ENTTARNT: sofort GESUCHT – mit Abstand
## über der Schwelle, damit die Stufe nicht gleich wieder kippt (HYSTERESIS) –, gilt als gesehen, und die Fahndung weiß,
## wo er ist (noticed). Absichtlich NICHT über report()/_add: Der Scanner ist kein Zeuge, die Zeugen- und
## Tarnfaktoren verwässerten die Erkennung zur Nebensache. Gesenkt wird nie (maxf: vielleicht ist er schon HÖCHSTE
## FAHNDUNG). Liefert true, wenn er erkannt wurde; das Ergebnis geht in jedem Fall als scan_result hinaus.
## found: -1 = selbst prüfen (scan_betrays), 0/1 = das Ergebnis kommt vom Scanner (sweep_scans: Waffen außer Messer im
## ganzen Gepäck, nicht nur die gewählte) – Folgen und Banner sind dieselben.
## Versus 0.9 (E1) (2026-11-22), A19: ohne Anlass gar kein Scan – false OHNE scan_result. Gilt so für alle sieben Aufrufer
## (Streife, Streifenwagen, Luftstreife, Crew-Scan zweimal, faction_squads, police_response).
## EIN REGELWERK (E-R) (2026-11-23), M10: die Prüfung heißt scan_ok (police_checks statt versus_calm); RANDOM = immer erlaubt.
func police_scan(agent, source: String, found := -1) -> bool:
	if agent == null or not is_instance_valid(agent) or not _levels.has(agent):
		return false
	if not scan_ok(agent): return false
	var identified: bool = Bystanders.scan_betrays(agent) if found < 0 else found > 0
	if identified:
		var prev_why := _why_ctx   # PAKET BTS (2026-11-24), B5-heat: Grund "scan"
		_why_ctx = "scan"
		_set_level(agent, maxf(level(agent), THRESHOLDS[2] + HYSTERESIS + 2.0))
		_why_ctx = prev_why
		_quiet[agent] = 0.0
		_seen_ms[agent] = Time.get_ticks_msec()
		noticed.emit(agent, agent.global_position)
	scan_result.emit(agent, source, identified)
	return identified


## Aufmerksamkeit von außen erhöhen (z. B. Warnung der Polizei ignoriert).
## seen = true: Der Zeuge steht schon fest, weil ihn der Melder selbst gesucht hat (bystanders.gd).
## Ohne das zählte ein gemeldeter Einbruch nur zu UNSEEN_FACTOR: Beim Anruf steht der Agent bereits im
## Haus, und von draußen sieht ihn dann niemand mehr (visible_inside) – obwohl der Nachbar genau
## gesehen hat, wie er hineinging.
## Zeugen zählen mit Sichtkegel. cone = false: rundum – für Lautes, das man hört und nach dem man sich umdreht.
## PAKET BTS (2026-11-24), B5-heat: why = Grund für why_of ("warning" von npc_combat); leer → "report". Rechnung unverändert.
func report(agent, amount: float, pos: Vector3, seen := false, cone := true, why := "") -> void:
	if _levels.has(agent):
		var prev_why := _why_ctx
		_why_ctx = why if why != "" else "report"
		_add(agent, amount, pos, seen, cone)
		_why_ctx = prev_why


## Wie report(), aber NUR, wenn es jemand sieht (Sichtkegel): Ohne Zeugen passiert gar nichts – kein Wert, kein Neustart
## der Ruhezeit, keine Fahndungsmeldung. Für Taten, die nur durch Hinsehen auffallen (weapon_drops: Waffe aufheben,
## ablegen; Wunsch 2026-10-11 „wenn jemand SIEHT wie ich eine waffe aufhebe“). Früher kostete auch das ungesehene Bücken
## UNSEEN_FACTOR – als hätte es jemand gehört. why ("pickup"/"attack"): Grund fürs Banner, falls genau diese Meldung die
## Stufe hebt. true, wenn es jemand gesehen hat.
## suspicious = true: Dieselben Zeugen machen den Agenten zudem VERDÄCHTIG (GESEHEN = VERDÄCHTIG wie seen_floor, aber
## OHNE zweite Suche). Eine zweite, gedeckelte Suche (seen_floor: SEEN_FLOOR_RAYS, Sperre je Täter) fand manchmal keinen,
## wo diese ungedeckelte einen gefunden hatte – dann gab es Punkte, aber kein VERDÄCHTIG. Erst der Betrag, dann der
## Mindestwert (maxf), damit „mindestens 30“ nicht zu „30 + 10“ wird. Nur für Taten des Agenten selbst (pos = seine Füße).
func report_witnessed(agent, amount: float, pos: Vector3, why := "", suspicious := false) -> bool:
	if not _levels.has(agent):
		return false
	var witnesses := _witnesses(pos, agent)
	if int(witnesses["count"]) == 0:
		return false
	var raise := suspicious and _floor_open(agent)   # VOR dem Betrag: danach stünde der Wert vielleicht schon über 30
	if why != "":
		_reason[agent] = why
	_apply(agent, amount, witnesses)
	_reason.erase(agent)
	if raise:
		_raise_floor(agent, why, int(witnesses["police"]) > 0)
	return true


## GESEHEN = VERDÄCHTIG (Nutzerwünsche 2026-10-11: „wenn jemand sieht wie ich eine waffe aufhebe macht mich das
## verdächtig“, „wenn jemand sieht dass ich jemanden attackiere“). Sieht ein Augenzeuge den TÄTER (actor: der Agent oder
## sein Gefolgsmann – der Zeuge muss den sehen, der es tut, nicht das Opfer), steigt der Wert des Agenten auf mindestens
## SEEN_FLOOR (Stufe VERDÄCHTIG). Die Ereignisbeträge allein schafften das mit ein, zwei Zeugen nie (aufheben ≈ 10,
## Mord ≈ 22). kind: "pickup" oder "attack" – steht beim Stufenwechsel in reason() fürs Banner.
## victim (optional): zählt nicht als Augenzeuge. Beim Angriffsbeginn steht das Opfer noch – kommt der Angreifer von hinten
## bis auf VISION_CLOSE heran, „bemerkte“ es ihn rundum und jeder Rückenstich wäre gesehen. Ob das Opfer den Angreifer
## WIRKLICH sah, entscheidet der Treffer: Ein Überlebender ist bei _on_person_hurt sein eigener Zeuge (_attack_witness,
## eigens geprüft und OHNE die Sperre – die hat der Angriffsbeginn 0,17 s vorher gerade gesetzt).
## Billig zuerst und ohne Strahl zurück, wenn: kein eigener lebender Agent, getarnt (SEEN_FLOOR_DISGUISED), Wert schon
## mindestens SEEN_FLOOR, oder die letzte Suche dieses TÄTERS ist keine SEEN_FLOOR_REPEAT_MS her.
## true, wenn ein Augenzeuge gefunden und der Wert gehoben wurde.
func seen_floor(agent, actor, kind: String, victim = null) -> bool:
	if not _floor_open(agent):
		return false
	var witness = _eyewitness(agent, actor, victim)
	if witness == null:
		return false
	_raise_floor(agent, kind, witness.get("role") == Config.ROLE_POLICE)
	return true


## Darf GESEHEN = VERDÄCHTIG den Wert noch heben? Eigener lebender Agent, nicht getarnt (SEEN_FLOOR_DISGUISED), Wert unter
## SEEN_FLOOR. Billig, ohne Strahl.
func _floor_open(agent) -> bool:
	if not _is_agent(agent) or not agent.is_alive():
		return false
	if not SEEN_FLOOR_DISGUISED and float(agent.disguise_time) > 0.0:
		return false
	return level(agent) < SEEN_FLOOR


## Wer sieht den Täter (actor; ungültig = der Agent selbst)? Erster Augenzeuge oder null – höchstens alle
## SEEN_FLOOR_REPEAT_MS je Täter, höchstens SEEN_FLOOR_RAYS Strahlen. Täter und victim zählen nicht.
func _eyewitness(agent, actor, victim = null):
	if actor == null or not is_instance_valid(actor):
		actor = agent
	var now := Time.get_ticks_msec()
	var id: int = actor.get_instance_id()   # actor kommt untypisiert an, der Typ muss hier stehen
	if now - int(_floor_ms.get(id, -100000)) < SEEN_FLOOR_REPEAT_MS:
		return null
	_floor_ms[id] = now
	var exclude: Array = [actor]
	if victim != null and is_instance_valid(victim):
		exclude.append(victim)
	# target = actor: Im Haus sieht man den Täter von draußen nur aus der Nähe – den Täter, nicht seinen Agenten.
	return Vision.first_witness(_crowd.awake, _seen_at(actor), Config.VISION_RANGE, _space(), interiors, actor, exclude,
		SEEN_FLOOR_RAYS)


## Wo sehen Zeugen den Täter? presence_point: Wer im Wagen sitzt, wird am Wagen gesehen (walker.gd). Gefolgsleute sind
## Walker wie Agenten.
func _seen_at(actor) -> Vector3:
	return actor.presence_point() if actor.has_method("presence_point") else actor.global_position


## Wert auf mindestens SEEN_FLOOR heben (maxf: nie senken). kind steht während stage_changed in reason() fürs Banner;
## police: Ein Polizist war der Zeuge – die Fahndung klingt vorerst nicht ab. floor_value: SEEN_DRAWN_FLOOR für die gezogene Waffe.
func _raise_floor(agent, kind: String, police: bool, floor_value := SEEN_FLOOR) -> void:
	_reason[agent] = kind
	_set_level(agent, maxf(level(agent), floor_value))   # stage_changed feuert hier – das Banner liest reason()
	_reason.erase(agent)
	_quiet[agent] = 0.0
	noticed.emit(agent, agent.global_position)
	if police:
		police_saw(agent)


## GEZOGENE WAFFE GESEHEN (SEEN_DRAWN_FLOOR): Sieht ein Augenzeuge den ungetarnten Agenten mit gezogener Waffe? Dann
## mindestens SEEN_DRAWN_FLOOR. Billig zurück ohne Strahl, wenn der Wert schon so hoch ist oder ein MD-9-Stoß läuft.
## Aufgerufen beim Ziehen (Übergang in _process) – der Sekundentakt prüft danach mit den eigenen Zeugen weiter.
func _drawn_floor(agent) -> void:
	if level(agent) >= SEEN_DRAWN_FLOOR or _striking(agent):
		return
	var witness = Vision.first_witness(_crowd.awake, agent.presence_point(), Config.VISION_RANGE, _space(), interiors,
		agent, [agent], SEEN_FLOOR_RAYS)
	if witness != null:
		_raise_floor(agent, "drawn", witness.get("role") == Config.ROLE_POLICE, SEEN_DRAWN_FLOOR)


## Zeigt der Agent gerade ungetarnt eine Waffe (bystanders.looks_like_weapon: jedes gezogene Gerät)? Im Wagen oder aus der
## Welt genommen (displaced) ist sein Körper samt Waffe unsichtbar – dann nicht (wie npc_combat: im Wagen keine Warnung).
func _shows_weapon(agent) -> bool:
	return agent.is_alive() and agent.weapon_drawn and Bystanders.looks_like_weapon(agent.weapon_name) \
		and float(agent.disguise_time) <= 0.0 and agent.in_vehicle == null and not agent.displaced


## Läuft gerade ein MD-9-Stoß dieses Agenten (dissolve_orders.strike_target)? Dann ist die Klinge ein Angriff, keine
## „gezeigte Waffe“ – siehe SEEN_DRAWN_FLOOR.
func _striking(agent) -> bool:
	var orders = _combat.get("dissolve_orders") if _combat != null else null
	return orders != null and orders.has_method("strike_target") and orders.strike_target(agent) != null


## KONTROLLE VERWEIGERT (Nutzer 2026-10-12, Vorschlag 1: „einfach weitergehen“): Wer bei einer Kontrolle weitergeht, ist
## mindestens VERDÄCHTIG (SEEN_FLOOR, Grund "fled") – der Kontrolleur hat es ja gesehen. Auch getarnt: Wer sich der Kontrolle
## entzieht, fällt in jeder Gestalt auf. police: ein Polizist (die Fahndung klingt vorerst nicht ab). source fürs Banner.
func fled_check(agent, source: String, police: bool) -> void:
	if not _is_agent(agent) or not agent.is_alive():
		return
	if level(agent) < SEEN_FLOOR:
		_raise_floor(agent, "fled", police)
	else:
		_quiet[agent] = 0.0
		if police:
			police_saw(agent)
	check_fled.emit(agent, source)


## BEIM SCHLEIFEN EINER LEICHE GESEHEN (Nutzerwunsch 2026-10-12: „Ich kann Leichen ... ziehen und aus dem Sichtfeld von Zeugen
## schaffen.“ – corpse_haul.gd, im Halbsekundentakt sowie beim Greifen und Werfen; bystanders._caught_hauling für jeden, der den
## geschleiften Toten sieht). Wer das sieht, hat keinen harmlosen Passanten vor sich: mindestens SEHR VERDÄCHTIG
## (SEEN_DRAWN_FLOOR 40, wie die gezogene Waffe), Grund "haul" fürs Banner. Sieht es ein POLIZIST, ist der Agent sofort GESUCHT –
## derselbe Wert wie ein verratender Scan (police_scan: Schwelle + HYSTERESIS + 2, damit die Stufe nicht gleich kippt), dazu
## police_saw (die Fahndung klingt vorerst nicht ab). Gesenkt wird nie (maxf). Steht der Wert schon darüber, zählt es weiter als
## gesehene Tat: Ruhezeit neu, Fahndung weiß, wo er ist (noticed). Getarnt (Clone Shield) sahen die Zeugen den Klon schleifen,
## nicht den Agenten – wie beim gesehenen Angriff kein Mindestwert (SEEN_FLOOR_DISGUISED); gemeldet wird der Tote trotzdem.
func seen_hauling(agent, police: bool) -> void:
	if not _is_agent(agent) or not agent.is_alive():
		return
	if not SEEN_FLOOR_DISGUISED and float(agent.disguise_time) > 0.0:
		return
	var floor_value: float = THRESHOLDS[2] + HYSTERESIS + 2.0 if police else SEEN_DRAWN_FLOOR
	if level(agent) < floor_value:
		_raise_floor(agent, "haul", police, floor_value)
		return
	_quiet[agent] = 0.0
	noticed.emit(agent, agent.global_position)
	if police:
		police_saw(agent)


## BEIM ANHEFTEN EINER BOMBE GESEHEN (Nutzer 2026-10-19: „sobald man mich erwischt wie ich die trigger bomb irgendwo dran mache,
## geht ne fahndung raus“ – remote_bombs._attach): Sieht ein Zeuge (dieselbe Zeugenregel wie report_witnessed: Sichtkegel,
## Reichweite, im Haus nur nah, freie Sicht) den Agenten die Remote Explosive anheften, ist er sofort GESUCHT – derselbe Wert wie
## ein verratender Polizei-Scan (Schwelle + HYSTERESIS + 2, damit die Stufe nicht gleich wieder kippt), Grund "bomb" fürs Banner
## („MANHUNT: AGENT n IS WANTED – SEEN PLANTING A BOMB“), noticed (die Fahndung weiß, wo er ist), bei einem Polizisten als
## Zeugen police_saw. JEDER Zeuge zählt, nicht nur die Polizei (anders als beim Leichenschleifen): Eine Bombe meldet jeder.
## Danach der Betrag amount wie jede gesehene Tat – erst NACH dem Mindestwert, sonst stünde beim Sprung über VERDÄCHTIG ein
## zweites Banner. Unbeobachtet: gar nichts. Getarnt (Clone Shield) sahen die Zeugen den Klon – wie bei allen „gesehen“-Fällen
## kein Mindestwert (SEEN_FLOOR_DISGUISED), der Betrag zählt gedämpft (DISGUISE_FACTOR). true = gesehen.
func seen_planting(agent, amount: float, pos: Vector3) -> bool:
	if not _is_agent(agent) or not agent.is_alive():
		return false
	var witnesses := _witnesses(pos, agent)
	if int(witnesses["count"]) == 0:
		return false
	var police := int(witnesses["police"]) > 0
	if SEEN_FLOOR_DISGUISED or float(agent.disguise_time) <= 0.0:
		var wanted: float = THRESHOLDS[2] + HYSTERESIS + 2.0
		if level(agent) < wanted:
			_raise_floor(agent, "bomb", police, wanted)
		else:
			_quiet[agent] = 0.0
			noticed.emit(agent, agent.global_position)
			if police:
				police_saw(agent)
	_apply(agent, amount, witnesses)
	return true


## Warum ist der Agent gerade aufgefallen? "pickup" (beim Aufheben einer Waffe gesehen), "attack" (beim Angriff gesehen),
## "drawn" (mit gezogener Waffe gesehen), "haul" (beim Schleifen einer Leiche gesehen), "bomb" (beim Anheften einer Bombe
## gesehen), "together", "fled" oder "". Gilt nur während stage_changed (notoriety_banner hängt es an „HAS BEEN NOTICED“, bei
## "haul" und "bomb" auch an „IS WANTED“).
func reason(agent) -> String:
	return String(_reason.get(agent, ""))


## PAKET BTS (2026-11-24), B5-heat (Schnittstelle STADT → PARTIE, match_log heat.why): Grund der LETZTEN Erhöhung des Werts dieses
## Agenten – shot, blast, attack, scan, report, warning, drawn, pickup, together, fled, haul, bomb, other …; "" = noch nie erhöht
## oder ungültiger Agent. Gilt dauerhaft (anders als reason(), das nur während stage_changed steht).
func why_of(agent) -> String:
	if agent == null or not is_instance_valid(agent):
		return ""
	var id: int = agent.get_instance_id()   # agent kommt untypisiert an, der Typ muss hier stehen
	return String(_why_last.get(id, ""))


## PAKET BTS (2026-11-24), S1 – ON_SHOT: hat der Agent in den letzten CAUSE_KEEP_MS selbst eine Tat vor Zeugen begangen (_note_cause)?
func has_cause(agent) -> bool:
	if agent == null or not is_instance_valid(agent):
		return false
	var id: int = agent.get_instance_id()
	return Time.get_ticks_msec() - int(_cause_ms.get(id, -1000000)) <= CAUSE_KEEP_MS


## PAKET BTS (2026-11-24), S1: Spieler-Agent = Feld owner_player ≥ 1 (aus scan_ok herausgezogen; Gefolge und Passanten haben das Feld nicht)
func _player_agent(agent) -> bool:
	if agent == null or not is_instance_valid(agent):
		return false
	var player: Variant = (agent as Object).get("owner_player")
	return player != null and int(player) >= 1


## PAKET BTS (2026-11-24), S1 – ON_SHOT: Anlass merken, wenn die Tat Zeugen hatte (count = Zeugen des Betrags). Nur bei ON_SHOT und nur
## für Spieler-Agenten – RANDOM/ON_CAUSE schreiben nichts.
func _note_cause(agent, count: int) -> void:
	if police_checks == Modes.POLICE_ON_SHOT and count > 0 and _player_agent(agent):
		var id: int = agent.get_instance_id()
		_cause_ms[id] = Time.get_ticks_msec()


static func stage_name(value: int) -> String:
	return STAGE_NAMES[clampi(value, 0, 3)]


static func stage_color(value: int) -> Color:
	return STAGE_COLORS[clampi(value, 0, 3)]


# ==============================================================================
#  EREIGNISSE
# ==============================================================================

func _is_agent(node) -> bool:
	return node != null and is_instance_valid(node) and _levels.has(node)


## Multiplayer Stufe 3 (2026-11-18, Versus V6): Ist victim ein Agent eines Teams, das mit dem des Täters agent verfeindet ist?
## Mit einem Trupp oder im Koop immer false (Squads.is_multi kurzgeschlossen).
func _foe_victim(agent, victim) -> bool:
	return Squads.is_multi() and Squads.hostile(agent, victim)


## Wem wird eine Tat zugerechnet? Dem Agenten selbst oder dem Agenten, dem ein überzeugter Täter folgt.
func _responsible(shooter):
	if _is_agent(shooter):
		return shooter
	if shooter != null and is_instance_valid(shooter) and _is_agent(shooter.get("persuaded_by")):
		return shooter.persuaded_by
	return null


func _on_shots_fired(shooter, pos: Vector3) -> void:
	var agent = _responsible(shooter)
	if agent != null:
		_acted_ms[shooter.get_instance_id()] = Time.get_ticks_msec()   # greift eben selbst an (SEEN_FLOOR_ACT_MS)
		# Schießt der Agent selbst, sehen die Zeugen den Schützen dort, wo er ist: im Wagen am Wagen
		# (presence_point). combat meldet seine Fußposition – unter einem Flugwagen die leere Straße.
		var seen_at: Vector3 = pos
		if shooter == agent:
			seen_at = agent.presence_point()
		# PAKET BTS (2026-11-24), S1: Zeugen EINMAL zählen (rundum – Schüsse hört man), daraus der ON_SHOT-Anlass, dann derselbe Betrag
		# wie bisher _add(agent, EVENT_SHOT, seen_at, false, false): dieselbe Zählung, Rechnung und Reihenfolge
		var w := _witnesses(seen_at, agent, false)
		_note_cause(agent, int(w["count"]))
		var prev_why := _why_ctx
		_why_ctx = "shot"
		_apply(agent, EVENT_SHOT, w)
		_why_ctx = prev_why


## Verletzt: Betrag wie bisher an der Stelle des Opfers (Zeugen im Kegel), dazu GESEHEN = VERDÄCHTIG am Täter –
## innerhalb derselben Sperre je Opfer, damit Dauerwaffen (Flammenwerfer, Lanze) nicht jedes Bild suchen. Das noch
## stehende Opfer zählt dabei als Zeuge: Wer von vorn angegriffen wird und überlebt (MD-9 von vorn), hat den Täter gesehen.
## VERSUS V6 (Multiplayer Stufe 3, 2026-11-18): Ein Agent eines FEINDLICHEN Teams als Opfer zählt wie eine bewaffnete Person
## (_foe_victim) – Treffer EVENT_HURT, Tod EVENT_KILL_ARMED. Eigene/verbündete Agenten (Koop, Einzelspieler) wie bisher: nichts.
func _on_person_hurt(shooter, victim) -> void:
	var agent = _responsible(shooter)
	if agent == null or (_is_agent(victim) and not _foe_victim(agent, victim)):
		return
	var now := Time.get_ticks_msec()
	if now - int(_hurt_ms.get(victim.get_instance_id(), -100000)) < HURT_REPEAT_MS:
		return
	_hurt_ms[victim.get_instance_id()] = now
	_attack_add(agent, shooter, victim, EVENT_HURT, true)


## Getötet. UNGESEHENER MD-9-MORD (Opfer-Meta "unseen_kill", gesetzt von combat.dissolve_now, bevor der Schaden fällt –
## nur, wenn weder Täter noch Opfer im Kegel eines Zeugen standen): zählt GAR NICHT. Kein Wert, keine neue Ruhezeit,
## keine Fahndungsmeldung – der lautlose Rückenstich ist genau dafür da (Wunsch 2026-10-11: „von hinten ist diese Waffe
## sehr stark“). Sonst Betrag wie bisher, dazu GESEHEN = VERDÄCHTIG am Täter (nicht in Notwehr).
func _on_person_killed(shooter, victim) -> void:
	var agent = _responsible(shooter)
	var foe := false   # Versus V6 (Multiplayer Stufe 3): feindlicher Agent = bewaffneter Gegner
	# Multiplayer Stufe 4 (2026-11-18, Test-Trupp): Agenten FREMDER Trupps stehen nicht in _levels – auch sie sind Agenten (sonst
	# las der Zweig unten victim.role, das ein Agent nicht hat: SCRIPT ERROR bei jedem Abschuss im VERSUS)
	if agent != null and (_is_agent(victim) or victim.has_method("set_disguised")):
		foe = _foe_victim(agent, victim)
		if not foe:
			return
	if agent == null:
		return
	_hurt_ms.erase(victim.get_instance_id())
	if victim.has_meta("unseen_kill"):
		return
	var amount := EVENT_KILL_CIVILIAN
	if foe:
		amount = EVENT_KILL_ARMED
	elif victim.role == Config.ROLE_POLICE:
		amount = EVENT_KILL_POLICE
	elif victim.weapon_name != "" and victim.persuaded_by == null:
		amount = EVENT_KILL_ARMED
	_attack_add(agent, shooter, victim, amount, false)   # der Tote sieht nichts mehr


## Betrag eines Treffers/Toten (Zeugen im Kegel an der Stelle des Opfers) und GESEHEN = VERDÄCHTIG am Täter. Den Augenzeugen
## sucht es VOR dem Betrag: Hebt schon der Betrag die Stufe (Mord vor einem Polizisten: 20 × 1,62), stünde der Grund sonst
## nicht im Banner („… – SEEN ATTACKING“). Gehoben wird erst danach (maxf), damit „mindestens 30“ nicht zu „30 + Betrag“ wird.
## PAKET BTS (2026-11-24), S1: _attack_witness steuert weiter nur _reason/_raise_floor. Der ON_SHOT-Anlass kommt aus den Zeugen des
## BETRAGS (im Kegel an der Stelle des Opfers) – _note_cause VOR dem Betrag, damit die Kappe in _set_level ihn schon sieht. Der Betrag
## ist derselbe wie bisher _add(agent, amount, victim.global_position). Ein ungesehener MD-9-Mord kommt hier nie an (kein Anlass).
func _attack_add(agent, actor, victim, amount: float, victim_sees: bool) -> void:
	var witness = _attack_witness(agent, actor, victim, victim_sees)
	if witness != null:
		_reason[agent] = "attack"
	var w := _witnesses(victim.global_position, agent, true)
	_note_cause(agent, int(w["count"]))
	var prev_why := _why_ctx
	_why_ctx = "attack"
	_apply(agent, amount, w)
	_why_ctx = prev_why
	_reason.erase(agent)
	if witness != null:
		_raise_floor(agent, "attack", witness.get("role") == Config.ROLE_POLICE)


## Augenzeuge eines Treffers/Toten (oder null). Nicht in Notwehr, nicht wenn der Wert schon oben ist (_floor_open), und nur
## bei DIREKTEM Schaden: Der Täter hat in den letzten SEEN_FLOOR_ACT_MS selbst angegriffen (shots_fired, attack_started).
## Verzögerter Schaden (Zeitbombe, Draht, Ion-Mine, Brand, Schwarzes Loch) trifft, wenn der Agent längst woanders harmlos
## herumläuft – wer ihn DANN sieht, hat keinen Angriff gesehen. Der Betrag (_add) zählt trotzdem.
## victim_sees: Das noch stehende Opfer zuerst und eigens (ein Strahl, ohne die Sperre je Täter – die hat attack_started
## eben erst gesetzt, beim MD-9 0,17 s vor dem Treffer, beim Schuss im selben Bild): Wer den Täter im Kegel hat, hat ihn
## gesehen – die gemeinsame Regel (Vision.sees), samt VISION_CLOSE: Was überlebt, kam von vorn oder von der Seite.
func _attack_witness(agent, actor, victim, victim_sees: bool):
	if _self_defence(victim) or not _floor_open(agent):
		return null
	if actor == null or not is_instance_valid(actor):
		actor = agent
	var id: int = actor.get_instance_id()   # actor kommt untypisiert an, der Typ muss hier stehen
	if Time.get_ticks_msec() - int(_acted_ms.get(id, -100000)) > SEEN_FLOOR_ACT_MS:
		return null
	if victim_sees and Vision.sees(victim, _seen_at(actor), Config.VISION_RANGE, _space(), interiors, actor):
		return victim
	return _eyewitness(agent, actor, victim)


## ANGRIFFSBEGINN (combat.attack_started: MD-9-Ausholen in dissolve_orders, ein Schuss eines Agenten auf eine Person –
## höchstens alle 0,5 s je Agent). Sieht jemand den Täter dabei, wird der Agent VERDÄCHTIG – auch wenn der Schuss
## danebengeht oder der Stich erst gleich trifft. Das Opfer selbst zählt hier nicht (siehe seen_floor). Eigene Agenten
## als Ziel (Eigenbeschuss) und Notwehr machen nicht verdächtig.
func _on_attack_started(attacker, victim) -> void:
	var agent = _responsible(attacker)
	if agent == null:
		return
	_acted_ms[attacker.get_instance_id()] = Time.get_ticks_msec()   # greift eben selbst an (auch der lautlose Repulsor)
	if (_is_agent(victim) and not _foe_victim(agent, victim)) or _self_defence(victim):
		return   # Versus V6 (Multiplayer Stufe 3): der Angriff auf einen FEINDLICHEN Agenten macht verdächtig wie auf jeden
	seen_floor(agent, attacker, "attack", victim)


## NOTWEHR: Greift das Opfer gerade den Trupp an (Agent oder Gefolgsmann ist sein Ziel, npc_combat.attacks_squad), macht
## der Gegenangriff nicht verdächtig – sonst triebe jede Verteidigung gegen Punks oder Miliz die Stufe hoch. Die Beträge
## (Schüsse, Verletzte, Tote) zählen trotzdem. npc_combat hängt erst NACH notoriety.setup an combat (main.gd) – darum
## hier bei jedem Aufruf nachsehen statt in setup merken.
func _self_defence(victim) -> bool:
	if victim == null or not is_instance_valid(victim) or _combat == null:
		return false
	var npc = _combat.get("npc_combat")
	return npc != null and is_instance_valid(npc) and bool(npc.attacks_squad(victim))


func _on_explosion(shooter, pos: Vector3, _radius: float) -> void:
	var agent = _responsible(shooter)
	if agent != null:
		# PAKET BTS (2026-11-24), S1: wie _on_shots_fired – Zeugen einmal (rundum: Explosionen hört man), Anlass, derselbe Betrag
		var w := _witnesses(pos, agent, false)
		_note_cause(agent, int(w["count"]))
		var prev_why := _why_ctx
		_why_ctx = "blast"
		_apply(agent, EVENT_EXPLOSION, w)
		_why_ctx = prev_why
		_last_blast = {"agent": agent, "pos": pos, "time": Time.get_ticks_msec()}


## ANONYME EXPLOSION (combat.anonymous_blast – ferngezündete Remote Explosive samt Kette): Sie zählt niemandem. Hier nur eines:
## Sie ist jetzt die „letzte Explosion“ für Einstürze (_on_building_collapsed), aber ohne Agenten – ein Haus, das sie zum Einsturz
## bringt, ginge sonst auf die Rechnung einer früheren Granate desselben Agenten in 30 m. bomb_owner zählt hier NICHT.
func _on_anonymous_blast(_bomb_owner, pos: Vector3, _radius: float) -> void:
	_last_blast = {"agent": null, "pos": pos, "time": Time.get_ticks_msec()}


func _on_car_wrecked(node: Node3D) -> void:
	# get_meta(name, null) kann den Standardwert nicht von "kein Standardwert" unterscheiden und meckert
	# dann in der Konsole – deshalb vorher fragen. Ohne Angreifer (Einsturz, Kettenexplosion) ist niemand schuld.
	var agent = _responsible(node.get_meta("last_attacker") if node.has_meta("last_attacker") else null)
	if agent != null:
		_add(agent, EVENT_CAR_DESTROYED, node.global_position, false, false)   # Wrack: kracht, brennt – rundum


## Ein Objekt ist zerbrochen (props.gd). Die Meldung trägt nur Ort und Sorte.
func _on_prop_destroyed(pos: Vector3, _kind: String) -> void:
	_property_damage(pos, EVENT_PROP_DESTROYED)


## Eine Struktur ist zerstört (destruction.gd: Mauerabschnitt, Mast, Teil eines Wahrzeichens).
func _on_structure_destroyed(pos: Vector3) -> void:
	_property_damage(pos, EVENT_STRUCTURE)


## Zerstörtes Objekt oder zerstörte Struktur einem Agenten zurechnen – wenn es einen gibt. Fällt etwas
## durch eine Explosion, einen Einsturz oder ein ausgebranntes Feuer, findet combat keinen Verursacher
## mehr: Das ist Absicht. Eine Explosion kostet über EVENT_EXPLOSION ohnehin 12 Aufmerksamkeit, und jede
## Kiste in ihrem Radius soll nicht noch einmal obendrauf kommen.
func _property_damage(pos: Vector3, amount: float) -> void:
	if _combat == null:
		return
	var agent = _responsible(_combat.culprit_for(pos))
	if agent == null:
		return
	var now := Time.get_ticks_msec()
	var id: int = agent.get_instance_id()   # agent kommt untypisiert an, der Typ muss hier stehen
	if now - int(_property_ms.get(id, -100000)) < PROPERTY_REPEAT_MS:
		return
	_property_ms[id] = now
	if level(agent) >= PROPERTY_CAP:
		_quiet[agent] = 0.0   # zählt weiter als Tat (es klingt nichts ab), bringt aber keine Punkte mehr
		return
	_add(agent, amount, pos)
	_set_level(agent, minf(level(agent), PROPERTY_CAP))


func _on_building_collapsed(pos: Vector3) -> void:
	# Einsturz der Explosion zuschreiben, die kurz davor in der Nähe war
	if _last_blast.is_empty() or Time.get_ticks_msec() - int(_last_blast["time"]) > 8000:
		return
	if Vector2(pos.x - _last_blast["pos"].x, pos.z - _last_blast["pos"].z).length() < 30.0 and _is_agent(_last_blast["agent"]):
		_add(_last_blast["agent"], EVENT_BUILDING, pos, false, false)   # Einsturz: rundum


## Aufmerksamkeit erhöhen: Zeugen in Sichtweite verstärken, ungesehen nur gedämpft, Tarnung dämpft stark.
## seen = true: mindestens ein Zeuge, auch wenn die eigene Suche keinen findet (siehe report()).
## cone = false: Zeugen rundum (Lautes: Schüsse, Explosionen, Einstürze, Wracks), sonst nur im Sichtkegel.
func _add(agent, amount: float, pos: Vector3, seen := false, cone := true) -> void:
	_apply(agent, amount, _witnesses(pos, agent, cone), seen)


## Der Rechenteil von _add mit schon gezählten Zeugen (report_witnessed zählt sie vorher, um ungesehen nichts zu tun).
func _apply(agent, amount: float, witnesses: Dictionary, seen := false) -> void:
	var count: int = maxi(int(witnesses["count"]), 1 if seen else 0)
	var factor := UNSEEN_FACTOR
	if count > 0:
		factor = 1.0 + WITNESS_BONUS * count + POLICE_WITNESS_BONUS * int(witnesses["police"])
	if agent.disguise_time > 0.0:
		factor *= DISGUISE_FACTOR
	_set_level(agent, level(agent) + amount * factor)
	_quiet[agent] = 0.0
	if count > 0:
		noticed.emit(agent, agent.global_position)


## Wer sieht die Stelle pos? Mögliche Zeugen (Vision.can_witness: lebend, stehend, nicht aus der Welt genommen, nicht
## überzeugt, kein Psycho), in Reichweite, mit der Stelle im Sichtkegel (cone = false: rundum, für Hörbares), im Haus nur
## nah (visible_inside), mit freier Sicht. Billigstes zuerst: Abstand -> Zeuge möglich -> Kegel (ein Skalarprodukt) ->
## Innenraum -> Sichtstrahl – der Kegel spart die meisten Strahlen.
## HÖHE UND INSASSEN (Fixer 2026-10-21, Nutzer: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“ – für ALLE
## Kegel – und „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Wer erhöht steht (Brücke, Dach, obere Etage), sieht
## weiter (Vision.in_reach, derselbe Faktor wie der gezeichnete Kegel); danach zählen die Insassen an Fenstern mit
## (Vision.window_witness_count, höchstens WINDOW_WITNESS_RAYS Strahlen) – Polizei-Insassen als Polizei-Zeugen.
## Geht es um den Agenten selbst, übergibt der Aufrufer agent.presence_point() (im Wagen: der Wagen).
func _witnesses(pos: Vector3, agent = null, cone := true) -> Dictionary:
	var count := 0
	var police := 0
	var space := _space()
	var reach_sq := WITNESS_RANGE * WITNESS_RANGE
	var far := WITNESS_RANGE * Vision.max_height_factor()
	var far_sq := far * far
	for person in _crowd.awake:  # ruhende Passanten sind weiter weg als jede Zeugen-Reichweite
		var feet: Vector3 = person.global_position
		var eye: Vector3 = feet + Vector3.UP * Config.VISION_EYE
		var distance_sq := eye.distance_squared_to(pos)
		if distance_sq > reach_sq:
			# weiter als die Grundweite: nur noch, wer erhöht steht (waagerecht billig vorab, dann der Boden darunter)
			var dx := pos.x - eye.x
			var dz := pos.z - eye.z
			if dx * dx + dz * dz > far_sq or not Vision.in_reach(feet, eye, pos, WITNESS_RANGE):
				continue
		# displaced heißt aus der Welt genommen (Graviton-Strahl) oder unsichtbar in einem Wagen: Der
		# Körper steht noch am alten Fleck, sehen kann die Figur von dort aber nichts mehr (Vision.can_witness).
		if not Vision.can_witness(person):
			continue
		if cone and not Vision.in_cone(person, pos):
			continue
		if agent != null and interiors != null and not interiors.visible_inside(agent, person, sqrt(distance_sq)):
			continue
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(eye, pos + Vector3.UP * Config.VISION_AIM, Config.LAYER_BUILDINGS)
			if not space.intersect_ray(query).is_empty():
				continue
		count += 1
		if person.role == Config.ROLE_POLICE:
			police += 1
	var inside := Vision.window_witness_count(pos, WITNESS_RANGE, space, interiors, agent, cone, WINDOW_WITNESS_RAYS)
	count += inside.x
	police += inside.y
	return {"count": count, "police": police}


## Physikwelt für die Sichtstrahlen (null ohne Viewport: dann zählt die Sicht ohne Strahl, wie bisher).
func _space() -> PhysicsDirectSpaceState3D:
	var viewport := get_viewport()
	if viewport == null:
		return null
	var world := viewport.find_world_3d()
	return world.direct_space_state if world != null else null


# ==============================================================================
#  LAUFEND: gezogene Waffe, Abklingen
# ==============================================================================

func _process(delta: float) -> void:
	if _squad == null or heat_off:   # PAKET BTS (2026-11-24), M2: keine Fahndung – keine Prüfung der gezogenen Waffe, keine Strahlen
		return
	for agent in Squads.all_agents():
		_quiet[agent] = float(_quiet.get(agent, 0.0)) + delta
		# Gerade gezogen: sofort prüfen, wer es sieht (SEEN_DRAWN_FLOOR) – nicht erst im Sekundentakt
		var shown_now := _shows_weapon(agent)
		if shown_now and not bool(_shown_was.get(agent, false)):
			_drawn_floor(agent)
		_shown_was[agent] = shown_now
	_tick += delta
	if _tick < 1.0:
		return
	var step := _tick
	_tick = 0.0
	_seen_now.clear()
	for agent in Squads.all_agents():
		if not agent.is_alive():
			continue
		# presence_point: Wer in einem Wagen sitzt, wird DORT gesehen – nicht an seinem unsichtbaren Körper
		# auf der Straße darunter. Ein Flugwagen in 25 m Höhe liegt damit außerhalb jeder WITNESS_RANGE.
		var seen := _witnesses(agent.presence_point(), agent)
		_seen_now[agent] = int(seen["count"])
		# Gezeigt ist, was Passanten als Waffe erkennen (bystanders.looks_like_weapon) – seit 2026-09-26 jedes
		# gezogene Gerät, auch Persuadertron und Clone Shield. Dieselbe Regel lässt die Passanten fliehen.
		# Im Wagen (oder displaced) sieht niemand die Waffe – sonst hob schon das Ziehen im Auto auf SEEN_DRAWN_FLOOR.
		var shown: bool = agent.weapon_drawn and Bystanders.looks_like_weapon(agent.weapon_name) \
			and agent.in_vehicle == null and not agent.displaced
		if shown and agent.disguise_time <= 0.0 and seen["count"] > 0:
			# Laufender MD-9-Stoß: Das ist ein Angriff (attack_started), und das Opfer direkt am Agenten zählt hier mit –
			# diesen Takt auslassen (SEEN_DRAWN_FLOOR)
			if _striking(agent):
				continue
			# Waffe offen gezeigt: wer sie sieht, macht den Agenten SEHR VERDÄCHTIG (SEEN_DRAWN_FLOOR), danach steigt es weiter
			if level(agent) < SEEN_DRAWN_FLOOR:
				_raise_floor(agent, "drawn", int(seen["police"]) > 0, SEEN_DRAWN_FLOOR)
			var gain: float = WEAPON_SHOWN_PER_WITNESS * (seen["count"] + seen["police"] * 2.0) * step
			if level(agent) < WEAPON_SHOWN_CAP:
				_why_ctx = "drawn"   # PAKET BTS (2026-11-24), B5-heat: Grund der Erhöhung (sonst steht hier kein Grund)
				_set_level(agent, minf(level(agent) + minf(gain, 5.0 * step), WEAPON_SHOWN_CAP))
				_why_ctx = ""
			_quiet[agent] = 0.0
			noticed.emit(agent, agent.global_position)
			continue
		if stage(agent) >= 2 and agent.disguise_time <= 0.0:
			if seen["count"] > 0:
				# als Gesuchter erkannt und gemeldet
				_seen_ms[agent] = Time.get_ticks_msec()
				noticed.emit(agent, agent.global_position)
				continue
			if Time.get_ticks_msec() - int(_seen_ms.get(agent, 0)) < WANTED_UNSEEN_TIME * 1000.0:
				continue
			if float(_quiet[agent]) >= QUIET_TIME:
				_set_level(agent, level(agent) - DECAY_WANTED * step)
			continue
		if float(_quiet[agent]) < QUIET_TIME:
			continue
		var decay := DECAY_DISGUISED if agent.disguise_time > 0.0 else (DECAY_UNSEEN if seen["count"] == 0 else DECAY_SEEN)
		if shown:
			decay *= 0.5
		_set_level(agent, level(agent) - decay * step)
	_spread_suspicion()


## MITGEHANGEN (TOGETHER_RANGE): Wer unter Augen neben einem verdächtigen Agenten steht, wird selbst verdächtig.
func _spread_suspicion() -> void:
	var multi := Squads.is_multi()
	for suspect in Squads.all_agents():
		if not suspect.is_alive() or stage(suspect) < 1 or float(suspect.disguise_time) > 0.0:
			continue
		if int(_seen_now.get(suspect, 0)) <= 0:
			continue
		var at: Vector3 = suspect.presence_point()
		for mate in Squads.all_agents():
			if mate == suspect or not mate.is_alive() or float(mate.disguise_time) > 0.0 or level(mate) >= SEEN_FLOOR:
				continue
			if multi and not Squads.same_side(mate, suspect):
				continue   # Multiplayer Stufe 0: nur Kameraden desselben Teams
			var there: Vector3 = mate.presence_point()
			if absf(there.y - at.y) > TOGETHER_BAND or Vector2(there.x - at.x, there.z - at.z).length() > TOGETHER_RANGE:
				continue
			_raise_floor(mate, "together", false)


## PAKET BTS (2026-11-24): M2 – ohne Fahndung (heat_off) wird nie ein Wert geschrieben (_levels bleibt leer). S1 – ON_SHOT: ein
## Spieler-Agent ohne Anlass (has_cause) steigt höchstens auf ON_SHOT_CAP; ein schon höherer Wert sinkt dadurch nicht. B5-heat –
## steigt der Wert, steht der Grund in _why_last (VOR stage_changed, damit match_log ihn in der heat-Zeile schon liest).
func _set_level(agent, value: float) -> void:
	if heat_off:
		return
	value = clampf(value, 0.0, MAX_LEVEL)
	var old := level(agent)
	if police_checks == Modes.POLICE_ON_SHOT and value > old and value > ON_SHOT_CAP and _player_agent(agent) \
			and not has_cause(agent):
		value = maxf(old, ON_SHOT_CAP)
	if value > old:
		var id: int = agent.get_instance_id()   # agent kommt untypisiert an, der Typ muss hier stehen
		_why_last[id] = String(_reason.get(agent, _why_ctx if _why_ctx != "" else "other"))
	_levels[agent] = value
	var current: int = _stages.get(agent, 0)
	var next := current
	# hoch: sobald die Schwelle erreicht ist; runter: erst deutlich darunter
	while next < 3 and value >= THRESHOLDS[next + 1]:
		next += 1
	while next > 0 and value < THRESHOLDS[next] - HYSTERESIS:
		next -= 1
	if next != current:
		_stages[agent] = next
		stage_changed.emit(agent, next)


## Versus 0.9 (E1) (2026-11-22), A19 – ANLASS-KONTROLLE (Grundform von DESIGN 11.3; VERTRAG e1 A19). Darf die Polizei diesen
## Agenten kontrollieren (police_patrol._agent_scannable, Beginn) bzw. zählt ihr Scan (police_scan)? true = erlaubt.
## EIN REGELWERK (E-R) (2026-11-23), M10: Modusregel statt Versus-Schalter. police_checks RANDOM (Kampagne, Free Roam, Koop ohne
## Wahl) → IMMER true – ein Textvergleich, alles wie bisher. ON_CAUSE (ELIMINATION, auf der freien Karte wählbar): die Regel betrifft
## nur Agenten mit owner_player ≥ 1 (Spieler-Agenten; Gefolge und Passanten haben das Feld nicht → true). Anlass = Fahndungsstufe ab
## VERDÄCHTIG ODER der Agent rennt mit gezogener Waffe (Conspicuous.is_running + weapon_drawn + Conspicuous.armed). Sonst fände jeder
## Scan die Uzi des Kits (76 % in 2 s unter einer freien Streife). Liest nur: kein Würfel, kein Zustand.
## Haken (je „not X.scan_ok(…)“): police_scan, police_patrol._agent_scannable, sweep_scans._agent_ok (Auswahl, kein hold_still),
## police_response/faction_squads/mission_runner._on_sweep_scan (kein Feuer/keine Jagd), police_drones._scan_candidate und
## _officer_scans (Drohne und Crew am Fenster).
## PAKET BTS (2026-11-24): M2 – ohne Fahndung (heat_off) gar keine Kontrolle (false). S1 – ON_SHOT: Anlass nur has_cause (eigene Tat
## vor Zeugen in den letzten 60 s); RANDOM/ON_CAUSE unverändert (der Spieler-Test steht jetzt in _player_agent, gleiche Regel).
func scan_ok(agent) -> bool:
	if heat_off:
		return false
	if police_checks != Modes.POLICE_ON_CAUSE and police_checks != Modes.POLICE_ON_SHOT:
		return true
	if not _player_agent(agent):
		return true
	if police_checks == Modes.POLICE_ON_SHOT:
		return has_cause(agent)
	return stage(agent) >= 1 or (Conspicuous.is_running(agent) and agent.weapon_drawn and Conspicuous.armed(agent))


## EIN REGELWERK (E-R) (2026-11-23): dünne Hülle für ältere Treiber (e1n2_net_drv.gd) – dieselbe Prüfung wie scan_ok
func vs_scan_ok(agent) -> bool:
	return scan_ok(agent)
