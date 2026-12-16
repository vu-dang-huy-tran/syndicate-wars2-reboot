extends Node
## bystanders.gd – Wie die Stadt auf Verbrechen reagiert, bei denen noch niemand geschossen hat:
##   GEZOGENE WAFFE: Passanten, die einen Agenten mit gezogener Waffe sehen, rennen schreiend weg.
##   GEFECHT:        Wo NPC aufeinander schießen (Punks gegen Miliz, Polizei gegen Bewaffnete), räumen die
##                   unbewaffneten Umstehenden ebenfalls das Feld.
##   AUTODIEBSTAHL:  Jedes abgestellte Auto gehört jemandem. Wer in der Nähe steht und den Diebstahl sieht,
##                   wird zum Besitzer: Bewaffnete (Punks, Miliz, fremde Agenten) eröffnen das Feuer,
##                   normale Bürger rennen weg und rufen die Polizei (das treibt die Fahndungsstufe).
##   HAUSFRIEDENSBRUCH: Dasselbe gilt für private Gebäude (building_interiors.gd: rote Türplakette). In einen
##                   Laden oder ein Wahrzeichen darf jeder, in ein fremdes Wohnhaus nicht. In der Zentrale einer
##                   Fraktion gibt es keinen Anruf, sondern die gesamte Wachmannschaft – außer in der Zentrale der eigenen
##                   Seite (Spielerfraktion Kirche oder Unguided, _own_hq): Dort sind die Agenten zu Hause.
##   BEWAFFNETE GRUPPE AUF DER FLUCHT (Nutzerwunsch 2026-10-01: „panik: man rennt in einer bewaffneten gruppe“): Rennen
##                   mindestens zwei Bewaffnete innerhalb von 8 m (Agenten, Gefolge, Banden – Conspicuous.group_members;
##                   die Waffen dürfen weggesteckt sein), fliehen unbewaffnete Passanten in 12 m Reichweite und Sicht.
##                   Ein einzelner Rennender oder eine gehende bewaffnete Gruppe schreckt niemanden. Gefolge und Agenten
##                   geraten nie in Panik (_can_react, nicht in crowd.awake), Bewaffnete fliehen nie (pedestrian.panic).
##                   Takt 0,5 s, ein Sichtstrahl je Passant in Reichweite (höchstens GROUP_PANIC_RAYS je Takt), und
##                   dieselbe Sperre _scared (SEEN_AGAIN, 9 s) wie bei der gezogenen Waffe: kein Dauerfeuer.
## Nur der Spieler wird gesucht: Klaut ein Punk ein Auto (street_crime.gd), reagiert zwar der Besitzer,
## die Fahndungsstufe der Agenten bleibt aber unberührt.
## Der Schreck-Sound kommt aus pedestrian.panic() heraus (Signal "panicked", siehe main.gd) – damit schreien
## Passanten bei JEDER Panik, also auch bei Schüssen und Explosionen, nicht nur hier.
## Gerechnet wird nur über crowd.awake (ruhende Passanten sind weiter weg als jede Sichtweite) und nur
## viermal je Sekunde.
## SICHTKEGEL (vision.gd, Nutzerwunsch 2026-10-11: „führe sichtkegel ein“): Gezogene Waffe, rennende Gruppe, Autodiebstahl
## und Einbruch bemerkt nur, wer in die Richtung SCHAUT (Vision.in_cone, billig und vor jedem Sichtstrahl); die gezogene
## Waffe zusätzlich nur im Haus nah (visible_inside, wie notoriety). Gefechte (laut) und der Zentralen-Alarm (Funk) rundum.
## HÖHE (vision.gd, Nutzer 2026-10-21: „je höher man ist desto weiter ist die sichtweite vom sichtkegel“): Die Sichtweiten
## für die gezogene Waffe (WEAPON_SIGHT), den Toten (BODY_SIGHT) und den Besitzer (_nearest_witness) wachsen mit
## Vision.height_factor des Zuschauers – auf der Straße wie bisher.
## INSASSEN AM FENSTER (Nutzer 2026-10-21: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Sie melden Tote vom
## Sitz aus (_window_bodies: ansehen, INSPECT_TIME, dann wie _report_body – Polizei/Bürger rufen an, Kameraden holen
## Verstärkung). Sie fliehen nicht (sie sitzen). Ertappt beim Schleifen und die gezogene Waffe zählen über
## Vision.first_witness (corpse_haul, notoriety) – dort sind die Insassen schon mit drin.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Conspicuous = preload("res://scripts/characters/conspicuous.gd")
const Vision = preload("res://scripts/characters/vision.gd")
## SPIELERFRAKTION (PlayerFaction.current): Die Zentrale der EIGENEN Seite (Kirche: der Tempel, Unguided: das Versteck) ist
## kein Einbruch – siehe _on_door_passed. Als EuroCorp hat der Spieler in der Stadt keine Zentrale (ally ""), alles wie bisher.
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const PlayerHq = preload("res://scripts/world/player_hq.gd")   # eigenes HQ: Keycard statt Einbruch
## Multiplayer Stufe 0 (2026-11-17): Register aller Trupps – Waffen-Sicht und Türen gelten für die Agenten ALLER Trupps
## (Squads.all_agents), die eigene Zentrale und der Zentralen-Alarm nach der Fraktion des Trupps des Eindringlings (Squads.faction_of).
const Squads = preload("res://scripts/net/squads.gd")

const TICK := 0.25
const WEAPON_SIGHT := 13.0      # so weit sieht ein Passant die gezogene Waffe
const OWNER_RANGE := 22.0       # so weit reicht der Blick auf das eigene Auto
const FLEE_TIME := 6.0
const OWNER_CALL := 22.0        # Aufmerksamkeit, wenn der Besitzer die Polizei ruft
const CALL_AGAIN := 12.0        # so lange ruft derselbe Besitzer nicht erneut an
const SEEN_AGAIN := 9.0         # so lange erschrickt dieselbe Person nicht erneut über dieselbe Waffe
## LEICHENFUND (_discover_bodies, Nutzer 2026-10-11: „jeder bürger/polizei der einen toten sieht verständigt die polizei“)
const BODY_TICK := 0.5          # so oft schauen die Leute, ob ein Toter in ihrem Blick liegt
const BODY_SIGHT := 14.0        # so weit erkennt man einen Toten am Boden (waagerecht)
const BODY_BAND := 3.0          # mehr Höhenunterschied = andere Etage, da sieht man ihn nicht
const BODY_AIM := 0.35          # Sichtstrahl auf den liegenden Körper (knapp über dem Boden, nicht auf Brusthöhe)
const BODY_RAYS := 8            # Sichtstrahlen je Takt für alle Toten zusammen
const WINDOW_BODY_RAYS := 4     # ... dazu für die Insassen am Fenster (_window_bodies)
const BODY_CELL_GAIN := 1.25    # Zellen des Leichenfunds: so viel größer als BODY_SIGHT (HÖHE, siehe _discover_bodies)
## Sichtstrahl verdeckt (Hausecke): so lange bekommt dieselbe Figur zu diesem Toten keinen neuen Strahl (Meta body_unseen).
## Ohne die Sperre verbrauchten acht Verdeckte hinter derselben Ecke jeden Takt alle BODY_RAYS – kein anderer Toter der Stadt
## und kein echter Zeuge weiter hinten in der Liste kam je dran.
const BODY_UNSEEN_MS := 2000
const BODY_TEXT := "BODY FOUND – POLICE ALERTED"
const BODY_SQUAD_TEXT := "BODY FOUND – %s SENDS REINFORCEMENTS"          # Fahndung läuft: die Jagd geht weiter
const BODY_SWEEP_TEXT := "BODY FOUND – %s SENDS A SEARCH TEAM"            # sonst: ein Trupp sucht die Gegend ab
const BODY_ALARM_TEXT := "BODY FOUND – GUARDS SEARCH THE AREA"
const MISSION_HOSTILE := "hostile"   # = MissionData.TEAM_HOSTILE (feindliche Missionsseite)
## ERST NACHSEHEN, DANN MELDEN (Nutzer 2026-10-11: „Tote müssen erst kurz untersucht werden bevor es gemeldet wird. Der
## jenige der die Leiche sieht läuft erst mal zu der Leiche und guckt erst mal nach.“) – siehe _start_inspection.
const INSPECT_REACH := 1.2       # so nah tritt er an den Toten heran (Abstand zum Körper)
const INSPECT_ARRIVE := 1.8      # ab diesem Abstand gilt er als angekommen (der Körper liegt, Navigation endet davor)
const INSPECT_TIME := 2.6        # so lange sieht er nach: in die Hocke (walker.PLACE_TIME 1,2 s), aufstehen, kurz schauen
const INSPECT_WALK_MAX := 20.0   # länger unterwegs (versperrter Weg, Leiche hinter dem Zaun): er meldet, was er gesehen hat
const INSPECT_SETTLE := 0.5      # erst danach zählt „Weg zu Ende“ als Ankunft (Leiche auf der Fahrbahn: Bordsteinkante)
const INSPECT_MAX := 6           # gleichzeitig in der ganzen Stadt
const INSPECT_PER_BODY := 3      # gleichzeitig je Toter – die übrigen kommen dran, wenn einer fertig ist
## LEICHE WEGGESCHAFFT (Nutzerwunsch 2026-10-12: „Ich kann Leichen ... ziehen und aus dem Sichtfeld von Zeugen schaffen.
## Zum Beispiel kann ich die Leichen ins Wasser schmeißen.“ – corpse_haul.gd): Liegt der Tote so weit von dem Fleck entfernt,
## an dem ihn der Nachsehende gesehen hat (weggeschleift, geworfen, von einer Explosion verweht), bricht das Nachsehen ab –
## er darf ihn neu entdecken, dort, wo er jetzt liegt (oder ihn beim Schleifen erwischen). Versunkene (Meta "sunk") sind weg.
const INSPECT_MOVED := 2.5
## AUF FRISCHER TAT ERTAPPT: Wer einen Toten sieht, während ein Agent ihn schleift (Meta "hauled_by"), läuft nicht erst hin
## und schaut nach – er hat genug gesehen und meldet sofort (_caught_hauling).
const BODY_HAUL_TEXT := "BODY BEING DRAGGED – POLICE ALERTED"
## Beim Schleifen ertappt ruft je Toter nur EINER die Polizei, dann so lange Ruhe (Meta haul_call_ms). Ohne die Sperre riefe
## jeder Zeuge (bis BODY_RAYS je Takt, keine INSPECT-Grenzen) mit BODY_CALL_HEAT an – eine Menge von acht hob den Tatort im
## selben Takt auf Einsatz, später Großeinsatz; der gesehene Mord selbst gibt nur EINEN Alarm. Fliehen und seen_hauling
## (Aufmerksamkeit) bleiben je Zeuge.
const HAUL_CALL_AGAIN_MS := 4000
const TRESPASS_AGAIN := 8.0     # so lange löst derselbe Agent nicht erneut Alarm aus (Tür auf, Tür zu, Tür auf)
const HQ_ALARM_RANGE := 30.0    # so weit reicht der Alarm in einer Zentrale (Wachen vor der Tür und im Hof)
const OWNER_COLOR := Color(1.0, 0.45, 0.2)
const ALARM_COLOR := Color(1.0, 0.3, 0.25)
const ACCESS_COLOR := Color(1.0, 0.82, 0.3)   # Gold wie die Zutrittszeile im Scan-Fenster (target_info COL_ACCESS)
## Meldung je Fraktionszentrale – kurz, groß und mit dem richtigen Fall, statt eines zusammengesetzten Satzes.
const HQ_ALARM_TEXT := {
	"police": "INTRUDER IN POLICE HQ",
	"unguided": "INTRUDER IN UNGUIDED HIDEOUT",
	"militia": "INTRUDER IN MILITIA BARRACKS",
	"church": "INTRUDER IN THE TEMPLE",
	"syndicate": "INTRUDER IN SYNDICATE HQ",
}

var _squad
var _crowd
var _notoriety
var _npc_combat
var _interiors
## police_response.gd – nachgereicht von main.gd (wie vehicle_control.bystanders): Leichenfund -> Anruf (report_body).
## null oder abgeschaltet (Mission ohne Polizei): niemand ruft an.
var police_response
## mission_runner.gd – nur in Missionen (main.gd reicht es nach): Missionswachen sehen nach, ein toter Kamerad = Alarm.
var mission_runner
## faction_squads.gd – ebenso nachgereicht: Toter der eigenen Fraktion gefunden -> Verstärkung (report_body).
var faction_squads
var _body_timer := 0.0
var _body_next := 0    # Rundlauf über die Leichen, wenn das Strahlbudget eines Takts nicht für alle reicht
var _banner
var _timer := 0.0
var _group_phase := false   # jeder zweite Takt (0,5 s) prüft die rennenden Gruppen
var _scared := {}      # Passant -> Restzeit, bis er wieder über eine Waffe, ein Gefecht oder eine Gruppe erschrickt
var _called := {}      # Besitzer -> Restzeit, bis er wieder anrufen darf
## Einer, der einem Toten nachgeht (_start_inspection): hinlaufen (walked) oder vom Posten aus hinschauen, dann melden.
class Inspection:
	var person
	var body
	var at := Vector3.ZERO
	var calls_police := false     # Bürger oder Polizist: ruft danach die Polizei
	var comrade := false          # gleiche Fraktion wie der Tote: holt danach Verstärkung
	var faction := ""
	var walked := false           # läuft hin (controlled übernommen) – sonst schaut er von seinem Platz aus
	var arrived := false
	var time := 0.0
var _inspections: Array[Inspection] = []
var _inspecting := {}  # Person -> Inspection (jeder geht immer nur einem Toten nach)
## Insassen, die gerade vom Sitz aus einen Toten ansehen (_window_bodies): Kopf-ID -> Inspection (person = echte Figur
## oder null, walked = false; head im Meta-Wörterbuch _window_heads).
var _window_looks := {}
var _window_heads := {}   # Kopf-ID -> Kopf (Node3D)
var _trespassed := {}  # Agent -> Restzeit, bis sein Eindringen wieder auffällt
## DURCHGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2, 2026-10-19): Häuser, die in der laufenden Frist
## schon gemeldet sind (Agent -> Array der Einträge). Die Frist galt vorher nur je Agent – sie soll „Tür auf, Tür zu, Tür auf“
## an DEMSELBEN Haus schlucken. Ein Tunnel oder eine Brücke führt aber in 1–2 s von Haus A nach Haus B (die Mitte ist ein
## door_passed-Paar am Schott): Ohne den Hausbezug wäre der Einbruch in B verschluckt, solange A noch in der Frist steht.
## Pendeln am Schott (A, B, A, B …) meldet trotzdem nur einmal je Haus.
var _trespass_houses := {}


func _init() -> void:
	name = "Bystanders"


func setup(squad, crowd, notoriety, npc_combat, interiors, banner) -> void:
	_squad = squad
	_crowd = crowd
	_notoriety = notoriety
	_npc_combat = npc_combat
	_interiors = interiors
	_banner = banner
	if _interiors != null and not _interiors.door_passed.is_connected(_on_door_passed):
		_interiors.door_passed.connect(_on_door_passed)


func _process(delta: float) -> void:
	_count_down(_scared, delta)
	_count_down(_called, delta)
	_count_down(_trespassed, delta)
	if _trespass_houses.size() > _trespassed.size():
		for key in _trespass_houses.keys():   # Frist abgelaufen oder Agent gelöscht: auch seine Hausliste weg
			if not is_instance_valid(key) or not _trespassed.has(key):
				_trespass_houses.erase(key)
	if not _inspections.is_empty():
		_update_inspections(delta)
	if not _window_looks.is_empty():
		_update_window_looks(delta)
	_body_timer -= delta
	if _body_timer <= 0.0:
		_body_timer = BODY_TICK
		_discover_bodies()
		_window_bodies()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = TICK
	for agent in Squads.all_agents():
		if agent.is_dead or not agent.is_alive() or not agent.weapon_drawn or agent.disguise_time > 0.0:
			continue
		if not looks_like_weapon(agent.weapon_name):
			continue
		# Die Waffe sieht man dort, wo der Agent IST: im Wagen am Wagen (presence_point, im Flugwagen 25 m hoch
		# und damit außer WEAPON_SIGHT), sonst an ihm selbst. Einmal je Agent, nicht je Passant.
		var at: Vector3 = agent.presence_point()
		for person: Node3D in _crowd.awake:
			if _scared.has(person) or not _can_react(person):
				continue
			var feet := person.global_position
			if feet.distance_squared_to(at) > WEAPON_SIGHT * WEAPON_SIGHT \
					and not Vision.in_reach(feet, feet + Vector3.UP * Config.VISION_EYE, at, WEAPON_SIGHT):
				continue   # HÖHE: wer höher steht, sieht weiter (Vision.in_reach)
			# SICHTKEGEL: Wer wegschaut, sieht die Waffe nicht – auch nicht die MD-9-Klinge, die erst beim Ausholen (<= 1,25 m)
			# gezogen wird: Ein Opfer, das von hinten angegangen wird, gerät davon nicht in Panik (erst unter VISION_CLOSE).
			if not _sees_in_cone(person, at, agent):
				continue
			_scared[person] = SEEN_AGAIN
			# Bewaffnete gehen nicht weg – sie halten dagegen, sobald man sie bedroht (das macht npc_combat)
			if _armed(person):
				continue
			person.panic(at, FLEE_TIME)
	_flee_from_fights()
	_flee_from_runners()


## Erkennt ein Passant das, was der Agent in der Hand hält, als WAFFE? Seit 2026-09-26 JEDES Gerät, auch
## Persuadertron und Clone Shield (Wunsch des Spielers: „gelten auch als Waffe, machen Leuten Angst, und die Polizei
## sieht den Agenten als Bedrohung, wenn sie das sieht“). Vorher war der Persuadertron ausgenommen, damit das Ziel
## nicht vor dem Agenten davonläuft. Das löst jetzt der Auftrag selbst: persuade_orders/clone_orders ziehen das
## Gerät erst auf den letzten Metern (DRAW_AT). Leere Hand zeigt nichts – WeaponStats.of("") wäre die Uzi.
## Das gilt AUCH für den Molecular Dissolver (Nachwunsch 2026-09-26: „mit gezogener Waffe, auch Messer, löse ich
## Panik aus, wenn man das sieht“): Eine gezogene Klinge sieht jeder. Nur der Polizei-SCANNER findet sie nicht – das
## regelt scan_betrays mit "concealed" (weapon_stats.gd).
## Öffentlich und statisch: notoriety, npc_combat und police_drones fragen dieselbe Regel.
static func looks_like_weapon(weapon_id: String) -> bool:
	return weapon_id != ""


## SCAN (Wunsch 2026-09-26, seit 2026-10-12 übers GANZE GEPÄCK – Nutzer: „Scans sind über das gesamte Gepäck“): Verrät der Scan
## diesen Agenten? Ja, sobald er irgendeine WAFFE bei sich hat (weapons.gd Art „waffe“) – gewählt oder nicht, gezogen oder
## weggesteckt. Vorher zählte nur die gewählte: Umschalten aufs MD-9 machte vor der Fußstreife sauber. Ausgenommen die
## verdeckten (weapon_stats "concealed": Molecular Dissolver) und Ausrüstung (Persuadertron, Clone Shield, Medikit, Razor
## Wire …); wer getarnt ist (Clone Shield), täuscht den Scanner ganz. Die EINE Regel für jeden Scan: Fußstreife, Streifenwagen
## und Drohnen (notoriety.police_scan) ebenso wie Absuch-Trupps, Tatort-Polizei und Missionswachen (sweep_scans).
static func scan_betrays(agent) -> bool:
	if agent == null or not is_instance_valid(agent) or agent.disguise_time > 0.0:
		return false
	var carried: Array = agent.carried_weapons() if agent.has_method("carried_weapons") else []
	var held := String(agent.weapon_name)
	if held != "" and not carried.has(held):
		carried.append(held)
	for weapon_id in carried:
		var entry: Dictionary = Weapons.WEAPONS.get(String(weapon_id), {})
		if String(entry.get("kind", "")) == "waffe" and not WeaponStats.is_concealed(String(weapon_id)):
			return true
	return false


## LEICHENFUND (Nutzer 2026-10-11: „wenn jemand eine leiche sieht wird auch die polizei verständigt“, „jeder bürger/polizei
## der einen toten sieht verständigt die polizei“, „… es sei denn der entdeckte Tote ist von der gleichen Fraktion. Dann wird
## auch Verstärkung geholt.“): Wer einen Toten in seinem Sichtkegel frei vor Augen hat, meldet ihn EINMAL (Meta body_callers):
##   POLIZEI RUFEN – jeder Bürger (unbewaffnet) und jeder Polizist (police_response.report_body). Der erste Anruf zu einem
##     Toten, von dem die Polizei noch nichts weiß (kein Meta body_reported – niemand sah den Mord), schickt eine Streife;
##     jeder weitere heizt den Tatort nach. Tote der Polizei selbst (police_kill) meldet niemand bei ihr.
##   VERSTÄRKUNG HOLEN – jedes Mitglied DERSELBEN Fraktion wie der Tote (Polizist findet Polizisten, Punk findet Punk, Soldat
##     Soldaten …): Seine Zentrale schickt Trupps zum Fundort (faction_squads.report_body – nur wenn einer der Agenten der
##     Täter war, Meta killed_by; sonst jagen die Fraktionen niemanden). Ein Polizist, der einen toten Kollegen findet, tut beides.
##   Andere Bewaffnete (Banden, Miliz, Sekte, fremde Agenten bei fremden Toten) melden nichts. Zerfallende (MD-9) sind keine Leichen,
##   Versunkene (Meta "sunk", corpse_haul.gd: ins Wasser geworfen) auch nicht mehr.
##   GESCHLEIFT (Meta "hauled_by" = der Agent, corpse_haul.gd): Wer das sieht, meldet SOFORT, ohne hinzulaufen (_caught_hauling) –
##     auch einen Toten der Polizei selbst (police_kill), denn gemeldet wird jetzt der, der ihn wegschafft. Die Grenzen fürs
##     Nachsehen (INSPECT_MAX, INSPECT_PER_BODY, jagende Missionswache, schon unterwegs zu einem anderen Toten) gelten dafür nicht.
## Kosten: Abstand und Kegel ohne Strahl, höchstens BODY_RAYS Sichtstrahlen je Takt (BODY_TICK); ohne Leichen nichts.
## RASTER: Die Wachen werden EINMAL je Takt in Zellen von BODY_SIGHT einsortiert, je Toten zählen nur die 3 x 3 Zellen um ihn.
## Vorher lief jeder Tote gegen jede wache Figur (gemessen 2,4 ms bei 40 x 180, bei 70 x 250 rund 6 ms zweimal je Sekunde) –
## ein Toter fern von allen kostet jetzt neun Wörterbuch-Zugriffe.
func _discover_bodies() -> void:
	var police_on: bool = police_response != null and is_instance_valid(police_response) 		and police_response.process_mode != Node.PROCESS_MODE_DISABLED
	var squads_on: bool = faction_squads != null and is_instance_valid(faction_squads)
	if not police_on and not squads_on:
		return
	var bodies: Array = _crowd.corpses
	var n := bodies.size()
	if n == 0:
		return
	var cells := {}   # Vector2i -> Array der Wachen in dieser Zelle
	# HÖHE: Zellen etwas größer als BODY_SIGHT (BODY_CELL_GAIN) – 3 x 3 deckt dann auch die längere Sicht der Höheren bis
	# zu diesem Faktor (etwa zweite Etage). Darüber reicht die Suche nur so weit (far_sq): selten, und es bleibt billig.
	var cell := BODY_SIGHT * minf(BODY_CELL_GAIN, Vision.max_height_factor())
	for person: Node3D in _crowd.awake:
		var q := person.global_position
		var key := Vector2i(floori(q.x / cell), floori(q.z / cell))
		var list = cells.get(key)
		if list == null:
			cells[key] = [person]
		else:
			list.append(person)
	if cells.is_empty():
		return
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	var rays := 0
	var sight_sq := BODY_SIGHT * BODY_SIGHT
	var far_sq := cell * cell
	var now := Time.get_ticks_msec()
	var near: Array = []
	for i in n:
		var index := (_body_next + i) % n
		var body = bodies[index]
		if body == null or not is_instance_valid(body) or body.has_meta("dissolving") or body.has_meta("sunk"):
			continue
		var at: Vector3 = (body as Node3D).global_position
		# Schleift ihn gerade ein Agent (corpse_haul.gd)? Dann ist jeder, der hinsieht, Augenzeuge (_caught_hauling).
		var hauler: Node3D = _hauler_of(body)
		# Genug Leute unterwegs (INSPECT_MAX): liegende Tote warten bis zum nächsten Takt – ein GESCHLEIFTER nicht. Früher
		# beendete die Grenze den ganzen Takt (return): Ein älterer liegender Toter vorn in der Liste mit einem Zeugen davor
		# blockierte so jeden Takt den geschleiften weiter hinten, und niemand meldete das Schleifen.
		if hauler == null and _inspections.size() >= INSPECT_MAX:
			continue
		# Wer steht überhaupt in der Nähe? (vor allem anderen – die meisten Toten liegen fern von allen Wachen)
		near.clear()
		var cx := floori(at.x / cell)
		var cz := floori(at.z / cell)
		for ox in 3:
			for oz in 3:
				var list = cells.get(Vector2i(cx + ox - 1, cz + oz - 1))
				if list != null:
					near.append_array(list)
		if near.is_empty():
			continue
		# SCHIESSEREI in der Nähe: niemand geht hin und sieht nach (police_response.fight_near) – nach dem Gefecht schon
		if police_response != null and is_instance_valid(police_response) and police_response.fight_near(at):
			continue
		# Beim Schleifen gemeldet wird der Agent, nicht der Tote: auch einer, den die Polizei selbst erschossen hat (police_kill)
		var body_police: bool = police_on and (hauler != null or not body.has_meta("police_kill"))
		var body_faction := String(Config.FACTION_OF_ROLE.get(body.get("role"), "")) if squads_on else ""
		# Missionsseite des Toten: Feindliche Missionsfiguren sind Kameraden, auch mit verschiedenen Rollen (mission_runner)
		var body_hostile: bool = mission_runner != null and body.has_meta("mission_team") 			and String(body.get_meta("mission_team")) == MISSION_HOSTILE
		if not body_police and body_faction == "" and not body_hostile:
			continue
		var callers: Dictionary = body.get_meta("body_callers") if body.has_meta("body_callers") else {}
		var unseen: Dictionary = body.get_meta("body_unseen") if body.has_meta("body_unseen") else {}
		for person: Node3D in near:
			if person == body or callers.has(person.get_instance_id()):
				continue
			var p := person.global_position
			var dx := at.x - p.x
			var dz := at.z - p.z
			var d2 := dx * dx + dz * dz
			if absf(at.y - p.y) > BODY_BAND:
				continue
			if d2 > sight_sq and (d2 > far_sq or sqrt(d2) > Vision.reach_of(person, BODY_SIGHT)):
				continue   # HÖHE: wer höher steht, erkennt ihn etwas weiter (BODY_BAND begrenzt das: kaum Fall dazwischen)
			var calls_police: bool = body_police and (person.role == Config.ROLE_POLICE or not _armed(person))
			var comrade: bool = (body_faction != "" and String(Config.FACTION_OF_ROLE.get(person.role, "")) == body_faction) 				or (body_hostile and person.has_meta("mission_team") and String(person.get_meta("mission_team")) == MISSION_HOSTILE)
			if not calls_police and not comrade:
				continue
			# Wer flieht oder kämpft, sieht nicht nach (und meldet auch nichts – nach Flucht oder Gefecht vielleicht doch noch)
			if person.panic_time > 0.0 or person.in_combat:
				continue
			if hauler != null and person == hauler:
				continue
			# Die Grenzen fürs Hinlaufen – beim Schleifen ertappt wird ohne Weg gemeldet (_caught_hauling), dafür gilt keine davon
			if hauler == null:
				if _inspecting.has(person):
					continue
				# JAGENDE MISSIONSWACHE (Alarm): kein Umweg zur Leiche – body_found täte bei Alarm ohnehin nichts, und jedes
				# Nachsehen hielte die Jagd (mission_runner._busy) bis zu 20 s an, gleich nach dem Gefecht, das den Alarm auslöste
				if mission_runner != null and person.has_meta("mission_unit") and is_instance_valid(mission_runner) \
						and mission_runner.has_method("hunting") and mission_runner.hunting(person):
					continue
				if person.has_meta("ons_wave"): continue   # ONSLAUGHT (2026-11-24): Wellenfiguren (wave_director.gd) jagen immer – nie bei Leichen nachsehen
			if not Vision.can_witness(person) or not Vision.in_cone(person, at):
				continue
			if hauler == null:
				if _inspections.size() >= INSPECT_MAX:
					break   # genug Leute unterwegs – die übrigen sehen ihn im nächsten Takt noch (geschleifte Tote laufen weiter)
				if _inspectors_of(body) >= INSPECT_PER_BODY:
					break
			if _interiors != null and not _interiors.visible_inside(body, person, sqrt(d2)):
				continue
			var pid := person.get_instance_id()
			if int(unseen.get(pid, 0)) > now:
				continue   # eben noch verdeckt (BODY_UNSEEN_MS)
			if rays >= BODY_RAYS:
				# Weiter beim NÄCHSTEN Toten: Die übrigen Zeugen dieses Toten kommen in der nächsten Runde dran (die
				# Verdeckten sind dann gesperrt) – sonst hinge der Rundlauf an einem Toten mit vielen Verdeckten fest
				_body_next = (index + 1) % n
				return
			rays += 1
			if space != null:
				var eye := p + Vector3.UP * Config.VISION_EYE
				var query := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * BODY_AIM, Config.LAYER_BUILDINGS)
				if not space.intersect_ray(query).is_empty():
					if unseen.is_empty():
						body.set_meta("body_unseen", unseen)   # Dictionary als Verweis, wie body_callers
					unseen[pid] = now + BODY_UNSEEN_MS
					continue
			# Ertappt, während er gerade einem (anderen oder genau diesem) Toten nachgeht: Das Nachsehen endet hier – VOR dem
			# Eintrag in body_callers, denn ein abgebrochenes Nachsehen streicht ihn dort (_end_inspection)
			if hauler != null and _inspecting.has(person):
				_end_inspection(_inspecting[person], false)
			if callers.is_empty():
				body.set_meta("body_callers", callers)   # Dictionary als Verweis: weitere Melder landen im selben Meta
			callers[person.get_instance_id()] = true
			if hauler != null:
				_caught_hauling(person, body, hauler, at, calls_police, comrade, body_faction)
			else:
				_start_inspection(person, body, at, calls_police, comrade, body_faction)
	_body_next = 0


## LEICHENFUND AUS DEM WAGEN (Nutzer 2026-10-21: „sichtkegel aus dem auto pro insasse der am fenster sitzt“): Insassen am
## Fenster (Vision.window_viewers – Polizeibesatzung, Mitfahrer, echte Figuren im Wagen) sehen Tote mit derselben Regel wie
## zu Fuß (Kegel ab dem Kopf, BODY_SIGHT mit Höhe, eigener Wagen verdeckt, Sichtstrahl), aber ohne BODY_BAND: Aus dem
## Flugwagen sieht man auf die Straße (Dach/Boden regelt Vision.window_frame_ok). Sie steigen nicht aus: Sie sehen vom Sitz
## aus INSPECT_TIME hin (_update_window_looks) und melden dann wie _report_body. Wer meldet: Polizei-Insassen und Unbewaffnete
## rufen die Polizei, Kameraden der Fraktion des Toten holen Verstärkung. Je Figur (bzw. Kopf) und Toter einmal (body_callers).
## Ein geschleifter Toter läuft über corpse_haul (Vision.first_witness – Insassen eingeschlossen), hier nicht.
## Kosten: Tote in Zellen (Größe = BODY_SIGHT × Höchstfaktor), je Insasse 3 x 3 Zellen; höchstens WINDOW_BODY_RAYS Strahlen.
func _window_bodies() -> void:
	var police_on: bool = police_response != null and is_instance_valid(police_response) \
		and police_response.process_mode != Node.PROCESS_MODE_DISABLED
	var squads_on: bool = faction_squads != null and is_instance_valid(faction_squads)
	if (not police_on and not squads_on) or _crowd == null or _crowd.corpses.is_empty():
		return
	var viewers: Array = Vision.window_viewers()
	if viewers.is_empty():
		return
	var cell := BODY_SIGHT * Vision.max_height_factor()
	var cells := {}
	for body in _crowd.corpses:
		if body == null or not is_instance_valid(body) or body.has_meta("dissolving") or body.has_meta("sunk"):
			continue
		if _hauler_of(body) != null:
			continue   # geschleift: corpse_haul fragt Vision.first_witness
		var q: Vector3 = (body as Node3D).global_position
		var key := Vector2i(floori(q.x / cell), floori(q.z / cell))
		var list = cells.get(key)
		if list == null:
			cells[key] = [body]
		else:
			list.append(body)
	if cells.is_empty():
		return
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	var rays := 0
	for entry: Dictionary in viewers:
		var head = entry.get("head")
		var hid: int = (head as Node3D).get_instance_id()
		if _window_looks.has(hid):
			continue   # sieht schon einem Toten nach
		var person = entry.get("person")
		var caller_id: int = (person as Node).get_instance_id() if person != null and is_instance_valid(person) else hid
		if person != null and is_instance_valid(person) and _inspecting.has(person):
			continue
		var role := String(entry.get("role", ""))
		var eye := Vision.window_eye(entry)
		var cx := floori(eye.x / cell)
		var cz := floori(eye.z / cell)
		for ox in 3:
			for oz in 3:
				var list = cells.get(Vector2i(cx + ox - 1, cz + oz - 1))
				if list == null:
					continue
				for body in list:
					if _window_looks.has(hid):
						break
					var at: Vector3 = (body as Node3D).global_position
					var callers: Dictionary = body.get_meta("body_callers") if body.has_meta("body_callers") else {}
					if callers.has(caller_id):
						continue
					var calls_police: bool = police_on and not body.has_meta("police_kill") \
						and (role == Config.ROLE_POLICE or not (role in Config.HARD_ROLES or bool(entry.get("armed", false))))
					var body_faction := String(Config.FACTION_OF_ROLE.get(body.get("role"), "")) if squads_on else ""
					var comrade: bool = body_faction != "" and String(Config.FACTION_OF_ROLE.get(role, "")) == body_faction
					if not calls_police and not comrade:
						continue
					if _inspections.size() + _window_looks.size() >= INSPECT_MAX:
						return   # genug Leute sehen gerade nach – der Rest im nächsten Takt
					if _inspectors_of(body) >= INSPECT_PER_BODY:
						continue
					if police_response != null and is_instance_valid(police_response) and police_response.fight_near(at):
						continue
					# billig zuerst (ohne Strahl), dann Strahl im Budget
					if not Vision.window_sees(entry, at, BODY_SIGHT, null, _interiors, body):
						continue
					if space != null:
						if rays >= WINDOW_BODY_RAYS:
							return
						rays += 1
						var query := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * BODY_AIM, Config.LAYER_BUILDINGS)
						if not space.intersect_ray(query).is_empty():
							continue
					if callers.is_empty():
						body.set_meta("body_callers", callers)
					callers[caller_id] = true
					var ins := Inspection.new()
					ins.person = person if person != null and is_instance_valid(person) else null
					ins.body = body
					ins.at = at
					ins.calls_police = calls_police
					ins.comrade = comrade
					ins.faction = body_faction
					ins.walked = false
					ins.arrived = true
					_window_looks[hid] = ins
					_window_heads[hid] = head


## Insassen sehen vom Sitz aus hin: nach INSPECT_TIME melden. Abbruch (nichts gemeldet, darf neu entdecken): Kopf weg oder
## nicht mehr am Fenster (ausgestiegen, Wagen zerstört), Toter weg oder weggeschafft, Schießerei in der Nähe.
func _update_window_looks(delta: float) -> void:
	var viewers: Array = Vision.window_viewers()
	for hid: int in _window_looks.keys():
		var ins: Inspection = _window_looks[hid]
		var head = _window_heads.get(hid)
		var seated := false
		if head != null and is_instance_valid(head):
			for entry: Dictionary in viewers:
				if entry.get("head") == head:
					seated = true
					break
		var body = ins.body
		var ok: bool = seated and body != null and is_instance_valid(body) and not body.has_meta("dissolving") \
			and not body.has_meta("sunk")
		if ok:
			var now_at: Vector3 = (body as Node3D).global_position
			ok = Vector2(now_at.x - ins.at.x, now_at.z - ins.at.z).length() <= INSPECT_MOVED
		if ok and police_response != null and is_instance_valid(police_response) and police_response.fight_near(ins.at):
			ok = false
		if not ok:
			if body != null and is_instance_valid(body) and body.has_meta("body_callers"):
				var callers: Dictionary = body.get_meta("body_callers")
				var person = ins.person
				callers.erase((person as Node).get_instance_id() if person != null and is_instance_valid(person) else hid)
			_window_looks.erase(hid)
			_window_heads.erase(hid)
			continue
		ins.time += delta
		if ins.time >= INSPECT_TIME:
			_window_looks.erase(hid)
			_window_heads.erase(hid)
			_report_window_body(ins)


## Gemeldet aus dem Wagen – wie _report_body, nur ohne die Fragen an die Figur (Dienst, Missionsseite): Ein Wagen ist keine
## Missionswache. Polizei: erster Anruf zu einem unbekannten Toten = Streife, jeder weitere heizt nach. Kameraden: Verstärkung.
func _report_window_body(ins: Inspection) -> void:
	var body = ins.body
	var at: Vector3 = (body as Node3D).global_position
	if ins.calls_police and police_response != null and is_instance_valid(police_response) \
			and police_response.process_mode != Node.PROCESS_MODE_DISABLED:
		var first: bool = not body.has_meta("body_reported")
		body.set_meta("body_reported", true)
		var on_duty: bool = ins.person != null and police_response.on_duty(ins.person)
		if not on_duty and bool(police_response.report_body(at, first)) and first and body.has_meta("body_by_squad"):
			_post(BODY_TEXT, OWNER_COLOR)
	if ins.comrade and faction_squads != null and is_instance_valid(faction_squads):
		var sent := String(faction_squads.report_body(ins.faction, body))
		if sent != "" and not body.has_meta("body_reinforced"):
			body.set_meta("body_reinforced", true)
			var text: String = BODY_SQUAD_TEXT if sent == "hunt" else BODY_SWEEP_TEXT
			_post(text % String(faction_squads.short_name(ins.faction)), ALARM_COLOR)
	# MISSION: auch aus dem Wagen gemeldet zählt als LEICHE GEFUNDEN (body_found; ein Insasse ist keine Missionswache –
	# ausschwärmen lässt body_found deshalb niemanden)
	if mission_runner != null and is_instance_valid(mission_runner):
		mission_runner.body_found(ins.person, body)


## Der Agent, der diesen Toten gerade schleift (corpse_haul.gd setzt das Meta "hauled_by" beim Greifen und nimmt es beim
## Loslassen/Werfen wieder ab), oder null. Freigegebene Agenten zählen nicht. Erst has_meta, dann get_meta – get_meta(name,
## null) meckert in der Konsole, wenn es den Eintrag nicht gibt.
static func _hauler_of(body) -> Node3D:
	if not body.has_meta("hauled_by"):
		return null
	var hauler = body.get_meta("hauled_by")
	if hauler == null or not is_instance_valid(hauler) or not (hauler is Node3D):
		return null
	return hauler as Node3D


## AUF FRISCHER TAT ERTAPPT (Nutzerwunsch 2026-10-12, Leichen „aus dem Sichtfeld von Zeugen schaffen“ – wer es dabei doch
## sieht, hat alles gesehen): kein Hinlaufen, kein Nachsehen. Der Tote gilt sofort als Tat des Trupps (body_by_squad; killed_by
## = der Schleifende, falls noch niemand eingetragen ist und es kein Toter der Polizei ist – damit die Fraktion weiß, wen sie
## jagt), unbewaffnete Zeugen fliehen schreiend (Bürger rufen dabei an, wie bisher), und gemeldet wird wie nach dem Nachsehen
## (_report_body: Polizei, Verstärkung der eigenen Fraktion, Missionsalarm). Der Agent selbst wird VERDÄCHTIG, vor einem
## Polizisten GESUCHT (notoriety.seen_hauling) – corpse_haul.gd prüft das auch selbst im Halbsekundentakt (Vision.first_witness
## liefert aber nur EINEN Zeugen: Steht ein Bürger vorn in der Liste, sähe sie den Polizisten dahinter nie).
func _caught_hauling(person, body, hauler: Node3D, at: Vector3, calls_police: bool, comrade: bool, faction: String) -> void:
	body.set_meta("body_by_squad", true)
	if not body.has_meta("killed_by") and not body.has_meta("police_kill"):
		body.set_meta("killed_by", hauler)
	if not _armed(person):
		_scared[person] = SEEN_AGAIN
		person.panic(at, FLEE_TIME)
	var ins := Inspection.new()
	ins.person = person
	ins.body = body
	ins.at = at
	ins.calls_police = calls_police
	ins.comrade = comrade
	ins.faction = faction
	ins.arrived = true
	_report_body(ins, true)
	if _notoriety != null and _notoriety.has_method("seen_hauling"):
		_notoriety.seen_hauling(hauler, person.role == Config.ROLE_POLICE)


## Läuft diese Missionsfigur gerade in einer Marschkolonne (mission_runner._marching – einmal je Nachsehen, nicht je Takt)?
func _marching(person) -> bool:
	return mission_runner != null and is_instance_valid(mission_runner) and mission_runner.has_method("_marching") \
		and bool(mission_runner._marching(person))


## Wie viele gehen diesem Toten gerade nach?
func _inspectors_of(body) -> int:
	var count := 0
	for ins in _inspections:
		if ins.body == body:
			count += 1
	return count


## ERST NACHSEHEN: Wer den Toten gesehen hat, läuft hin (controlled – wie ein Beamter auf dem Weg zum Tatort,
## police_response._assign), geht daneben in die Hocke (walker.place_down, dieselbe Hocke wie beim Aufheben) und schaut
## kurz; erst danach meldet er (_report_body). Wer seinen Platz nicht verlassen darf, schaut von dort aus und meldet nach
## INSPECT_TIME: Posten an Fenstern/Dächern (lookout, hold_still), Wachen und Trupps der Zentralen (faction_hq: die führt
## faction_squads), Missionsfiguren (deren Wege legt mission_runner fest), Figuren unter fremder Steuerung (controlled).
func _start_inspection(person, body, at: Vector3, calls_police: bool, comrade: bool, faction: String) -> void:
	var ins := Inspection.new()
	ins.person = person
	ins.body = body
	ins.at = at
	ins.calls_police = calls_police
	ins.comrade = comrade
	ins.faction = faction
	# MISSIONSWACHEN laufen auch hin (Nutzer 2026-10-11: „Auch Missions wachen sollen Leichen begutachten“): Sie sind immer
	# controlled (mission_runner führt sie), lassen sich aber über das Meta inspecting anhalten (mission_runner._busy) und
	# gehen danach von selbst zurück auf ihren Posten. Nur Posten auf Dach oder Sims (hold_still, lookout) bleiben stehen.
	# Ebenso vom Platz aus schaut, wen gerade ein anderes System LAUFEN lässt und dessen Ziel laufend neu setzt: ein Scan beim
	# Absuchen (sweep_scans, Meta sweep_scanning: Ziel alle 0,4 s) und eine Marschkolonne (march_column: alle 0,2 s, beim
	# Führenden bräche sie ab). Ein einmaliges move_to zur Leiche ginge darin unter – er stünde bis INSPECT_WALK_MAX herum.
	var mission_unit: bool = person.has_meta("mission_unit")
	if mission_unit:
		ins.walked = not (person.hold_still or person.has_meta("lookout") or person.has_meta("sweep_scanning")
			or _marching(person))
	else:
		ins.walked = not (person.controlled or person.hold_still or person.has_meta("lookout")
			or person.has_meta("faction_hq") or person.has_meta("garrison"))
	_inspections.append(ins)
	_inspecting[person] = ins
	person.set_meta("inspecting", true)
	person.wake(INSPECT_WALK_MAX + INSPECT_TIME + 5.0)
	if not ins.walked:
		ins.arrived = true
		return
	person.controlled = true
	person.facing_override = false
	person.post_sway = false
	var away: Vector3 = person.global_position - at
	away.y = 0.0
	var spot: Vector3 = at + (away.normalized() if away.length() > 0.1 else Vector3.FORWARD) * INSPECT_REACH
	person.move_to(spot)


## Jedes Bild (wenige Figuren): hinlaufen, ankommen -> Hocke und hinschauen, nach INSPECT_TIME melden. Abgebrochen (nichts
## gemeldet) wird, wenn der Nachsehende stirbt, fällt, flieht, kämpft, bekehrt oder weggenommen wird oder der Tote
## verschwindet (Müllabfuhr, CORPSE_LIMIT, versunken) oder weiter als INSPECT_MOVED weggeschafft wird – dann darf er ihn
## später erneut entdecken (aus body_callers gestrichen).
func _update_inspections(delta: float) -> void:
	for ins: Inspection in _inspections.duplicate():
		var p = ins.person
		if not is_instance_valid(p) or p.is_dead or p.is_down or p.displaced or p.in_combat \
				or p.panic_time > 0.0 or p.persuaded_by != null or p.in_vehicle != null:
			_end_inspection(ins, false)
			continue
		if ins.body == null or not is_instance_valid(ins.body) or ins.body.has_meta("dissolving") or ins.body.has_meta("sunk"):
			_end_inspection(ins, false)
			continue
		# WEGGESCHAFFT (corpse_haul.gd: geschleift, geworfen – oder eine Explosion hat ihn verweht): Dort, wo er ihn sah, liegt
		# nichts mehr. Abbrechen; aus body_callers gestrichen, entdeckt er ihn neu – wo er jetzt liegt, oder beim Schleifen
		# (_caught_hauling). Waagerecht gemessen: Der Fußpunkt einer wachen Ragdoll sitzt etwas anders als der eines liegenden Toten.
		var now_at: Vector3 = (ins.body as Node3D).global_position
		if Vector2(now_at.x - ins.at.x, now_at.z - ins.at.z).length() > INSPECT_MOVED:
			_end_inspection(ins, false)
			continue
		# Es geht eine Schießerei los: abbrechen (wer unbewaffnet ist, flieht ohnehin schon – panic_time oben)
		if police_response != null and is_instance_valid(police_response) and police_response.fight_near(ins.at):
			_end_inspection(ins, false)
			continue
		ins.time += delta
		if not ins.arrived:
			var gap := Vector2(p.global_position.x - ins.at.x, p.global_position.z - ins.at.z).length()
			# Angekommen: nah genug – oder sein Weg ist zu Ende (Leiche auf der Fahrbahn: Passanten laufen nur auf dem Gehweg und
			# bleiben an der Bordsteinkante stehen; Zaun dazwischen). Dann schaut er von dort, statt bis INSPECT_WALK_MAX zu starren
			# und so lange einen der INSPECT_PER_BODY/INSPECT_MAX Plätze zu belegen.
			var ended: bool = ins.time > INSPECT_SETTLE and p.nav_agent.is_navigation_finished()
			if gap > INSPECT_ARRIVE and not ended and ins.time < INSPECT_WALK_MAX:
				continue
			ins.arrived = true
			ins.time = 0.0
			p.move_to(p.global_position)
			p.facing_override = true
			p.face_point = ins.at
			if gap <= INSPECT_ARRIVE:
				p.place_down = p.PLACE_TIME   # in die Hocke neben den Toten
			continue
		if ins.time >= INSPECT_TIME:
			_report_body(ins)
			_end_inspection(ins, true)


## Nachgesehen – jetzt melden: die Polizei rufen (erster Anruf zu einem unbekannten Toten = Streife, jeder weitere heizt
## nach) und/oder die eigene Zentrale (Verstärkung zum Fundort, nur wenn ein Agent der Täter war).
## caught: beim Schleifen ertappt (_caught_hauling) – nur die Bannerzeile ist eine andere.
func _report_body(ins: Inspection, caught := false) -> void:
	var body = ins.body
	var at: Vector3 = (body as Node3D).global_position
	if ins.calls_police and police_response != null and is_instance_valid(police_response) \
			and police_response.process_mode != Node.PROCESS_MODE_DISABLED:
		var first: bool = not body.has_meta("body_reported")
		body.set_meta("body_reported", true)
		# Ein Beamter im Einsatz (Tatort, Zugriff) IST die Polizei: Er ruft nicht bei sich selbst an – sonst stufte jeder Tote
		# am eigenen Tatort den Einsatz hoch. Die Polizei weiß damit trotzdem Bescheid (body_reported oben).
		# report_body selbst schweigt, wenn am Fundort schon Beamte stehen (false: kein Banner).
		# Beim Schleifen ertappt: nur ein Anruf je Toter und HAUL_CALL_AGAIN_MS (_haul_call_waits setzt die Sperre beim Anruf)
		if not police_response.on_duty(ins.person) and not (caught and _haul_call_waits(body)) \
				and bool(police_response.report_body(at, first)) and first and body.has_meta("body_by_squad"):
			_post(BODY_HAUL_TEXT if caught else BODY_TEXT, OWNER_COLOR)
	if ins.comrade and faction_squads != null and is_instance_valid(faction_squads):
		var sent := String(faction_squads.report_body(ins.faction, body))
		if sent != "" and not body.has_meta("body_reinforced"):
			body.set_meta("body_reinforced", true)
			var text: String = BODY_SQUAD_TEXT if sent == "hunt" else BODY_SWEEP_TEXT
			_post(text % String(faction_squads.short_name(ins.faction)), ALARM_COLOR)
	# MISSION: Eine feindliche Wache hat einen toten Kameraden ihrer Seite gefunden -> sie suchen die Gegend ab (body_found)
	if mission_runner != null and is_instance_valid(mission_runner) and mission_runner.body_found(ins.person, body):
		_post(BODY_ALARM_TEXT, ALARM_COLOR)


## Hat zu diesem geschleiften Toten eben schon jemand angerufen (HAUL_CALL_AGAIN_MS)? false = dieser Zeuge ruft – dann
## gilt ab jetzt die Sperre. Erst has_meta, dann get_meta.
func _haul_call_waits(body) -> bool:
	var now := Time.get_ticks_msec()
	if body.has_meta("haul_call_ms") and int(body.get_meta("haul_call_ms")) > now:
		return true
	body.set_meta("haul_call_ms", now + HAUL_CALL_AGAIN_MS)
	return false


## Nachsehen beenden: Steuerung zurückgeben (nur wer hingelaufen ist). Abgebrochen: aus body_callers streichen.
func _end_inspection(ins: Inspection, done: bool) -> void:
	_inspections.erase(ins)
	_inspecting.erase(ins.person)
	var p = ins.person
	if is_instance_valid(p) and p.has_meta("inspecting"):
		p.remove_meta("inspecting")
	if not done and ins.body != null and is_instance_valid(ins.body) and ins.body.has_meta("body_callers") \
			and is_instance_valid(p):
		var callers: Dictionary = ins.body.get_meta("body_callers")
		callers.erase(p.get_instance_id())
	if not ins.walked or not is_instance_valid(p):
		return
	# Im Gefecht gehört die Blickrichtung npc_combat: _start_warning setzt facing_override nur EINMAL – hier zurückgesetzt,
	# sähe der warnende Beamte den Agenten während der Warnung nicht mehr an
	if not p.in_combat:
		p.facing_override = false
	# Missionsfigur: controlled bleibt – mission_runner übernimmt sie im nächsten Takt wieder (interrupted -> zurück auf den Posten)
	if p.has_meta("mission_unit"):
		return
	# controlled zurücknehmen, außer ein anderes System hat ihn inzwischen übernommen: die Bekehrung (persuade räumt selbst ab)
	# oder die Polizei (Zugriff auf den Agenten, mit dem er im Gefecht steht: police_response.on_duty). NICHT an in_combat
	# knüpfen: npc_combat setzt controlled nie und nimmt es nie zurück – ein vom Gefecht abgebrochenes Nachsehen ließ die Figur
	# danach für immer stehen (kein Bummeln, keine Streife, kein Einsatz, kein Schlaf). Kontrollen (police_patrol) und Scans
	# (sweep_scans) nehmen nur Figuren ohne controlled, also nie einen, der gerade nachsieht.
	if p.persuaded_by != null:
		return
	if police_response != null and is_instance_valid(police_response) and police_response.on_duty(p):
		return
	p.controlled = false


## Gefechte zwischen NPC vertreiben die Umstehenden genauso wie ein Agent mit gezogener Waffe.
## Die Liste der Kämpfenden ist fast immer leer – dann kostet der ganze Durchgang nur einen Wörterbuch-Zugriff
## je wacher Figur, und der teure Sicht-Raycast fällt komplett weg.
func _flee_from_fights() -> void:
	if _npc_combat == null:
		return
	var fighters: Array = []
	for person: Node3D in _crowd.awake:
		if not person.is_dead and _armed(person) and _npc_combat.is_attacking(person):
			fighters.append(person)
	if fighters.is_empty():
		return
	for person: Node3D in _crowd.awake:
		if _scared.has(person) or not _can_react(person) or _armed(person):
			continue
		for fighter: Node3D in fighters:
			var at: Vector3 = fighter.global_position
			if person.global_position.distance_to(at) > Config.FIGHT_FLEE_RANGE:
				continue
			if not _sees(person, at):
				continue
			_scared[person] = SEEN_AGAIN
			person.panic(at, FLEE_TIME)
			break


## BEWAFFNETE GRUPPE RENNT: Unbewaffnete Passanten in GROUP_PANIC_RANGE und Sicht der Gruppe fliehen von ihr weg (der
## vorhandene Mechanismus: person.panic). Die Gruppe selbst kommt aus conspicuous.gd (mindestens zwei bewaffnete Rennende
## innerhalb von 8 m, nach ECHTER Geschwindigkeit). Rechenlast: alle 0,5 s; ohne Gruppe (fast immer) kostet es einen
## Blick auf die leere Mitgliederliste; mit Gruppe je wachem Passanten eine Abstandsprüfung gegen die Mitglieder (wenige) und
## höchstens GROUP_PANIC_RAYS Sichtstrahlen. Passanten, die schon fliehen, kosten nichts (_scared).
func _flee_from_runners() -> void:
	_group_phase = not _group_phase
	if _group_phase:
		return
	Conspicuous.refresh(_crowd, _squad)
	var members: Array = Conspicuous.group_members()
	if members.is_empty():
		return
	var range_sq: float = Config.GROUP_PANIC_RANGE * Config.GROUP_PANIC_RANGE
	var rays := 0
	for person: Node3D in _crowd.awake:
		if _scared.has(person) or not _can_react(person) or _armed(person):
			continue
		var near = null
		var near_sq := range_sq
		var p := person.global_position
		var fwd := Vector3.INF   # Blickrichtung erst holen, wenn ein Mitglied in Reichweite ist (Rig-Zugriff)
		for member: Node3D in members:
			if not is_instance_valid(member):
				continue
			var q := member.global_position
			var dx := q.x - p.x
			var dz := q.z - p.z
			var d2 := dx * dx + dz * dz
			if d2 < near_sq and absf(q.y - p.y) <= Conspicuous.BAND:
				# SICHTKEGEL: nur Mitglieder, auf die der Passant schaut – der nächste davon zählt (vor dem Strahl, kostet keinen)
				if fwd == Vector3.INF:
					fwd = Vision.eye_dir(person)
				if not Vision.in_cone(person, q, fwd):
					continue
				near_sq = d2
				near = member
		if near == null:
			continue
		if rays >= Config.GROUP_PANIC_RAYS:
			break   # der Rest kommt im nächsten Takt
		rays += 1
		var at: Vector3 = (near as Node3D).global_position
		if not _sees(person, at):
			continue
		_scared[person] = SEEN_AGAIN
		person.panic(at, FLEE_TIME)


## Gehört die Figur dem Spieler? squad.agents ist Array[Agent]; ein has() mit einem Node3D darin lässt
## Godot bei JEDER Tür zwei Fehlerzeilen ins Log schreiben ("Attempted to use 'has' an object into a
## TypedArray"). Seit Wachen und Nachrücker durch Türen gehen, wäre das Dauergeklingel – die vier Agenten
## einzeln zu vergleichen kostet nichts.
## Multiplayer Stufe 0 (2026-11-17): Identität gegen das Register aller Trupps (Squads.all_agents) – weiter per Schleife, nicht per
## has(): Das Sammel-Array ist ebenfalls Array[Agent] und klingelte bei jeder Tür eines Nicht-Agenten genauso.
func _is_agent(walker: Node3D) -> bool:
	if _squad == null:
		return false
	for agent in Squads.all_agents():
		if agent == walker:
			return true
	return false


## Ein Agent ist durch eine Tür gegangen. Das Signal feuert auch für die Fahndungstrupps (watch_extra) –
## die dürfen überall hinein, gemeint sind nur die Agenten des Spielers.
## DURCHGANG (Etappe 2): Über die Mitte eines Tunnels oder einer Brücke feuert building_interiors dasselbe Paar
## door_passed(false, A) / door_passed(true, B) wie an einer Haustür – building_of ist beim true schon B. Zutritt, Zentrale und
## Einbruch laufen deshalb unverändert; nur der TATORT ist das Schott (_entry_spot) statt der Straßentür von B.
func _on_door_passed(walker: Node3D, entered: bool) -> void:
	if not entered or not _is_agent(walker) or bool(walker.get("is_dead")) \
			or (walker.has_method("is_psycho") and walker.is_psycho()):
		return
	var entry = _interiors.building_of(walker)
	if entry == null or entry.public or _trespass_known(walker, entry):
		return
	# EIGENES HQ (player_hq.gd): Die Agenten tragen die Keycard – auch geklont, kein Einbruch
	if PlayerHq.is_hq(entry) and (not Squads.is_multi() or _team_hq(walker, entry)):   # Versus 0.9 (E1): nur das HQ des eigenen Teams
		_mark_trespass(walker, entry)
		_post("ACCESS GRANTED · YOUR HQ · BLDG %s" % _interiors.building_code(entry), PlayerHq.TINT, walker)
		return
	# ZUTRITT: Ein Agent in der Kopie eines Berechtigten (Clone Shield) geht hinein wie der Berechtigte selbst
	if _interiors.has_access(walker, entry):
		_mark_trespass(walker, entry)
		_post("ACCESS GRANTED · BLDG %s" % _interiors.building_code(entry), ACCESS_COLOR, walker)
		return
	_mark_trespass(walker, entry)
	var faction: String = entry.faction
	var at := _door_spot(entry)
	var sight_mask := Config.LAYER_BUILDINGS
	var portal := _entry_spot(walker)
	if portal.is_finite():
		at = portal
		# Unter der Straße liegt Erde dazwischen: Der Strahl eines Passanten oben sähe sonst durch den Boden in den Tunnel
		# (_sees fragt sonst nur LAYER_BUILDINGS). Bei einer Brücke von unten hält ohnehin das Deck den Strahl auf.
		sight_mask |= Config.LAYER_GROUND
	if faction != "":
		var side := Squads.faction_of(walker)   # Multiplayer Stufe 0: Fraktion SEINES Trupps (Spieler 1 = PlayerFaction.current)
		if _own_hq(faction, side):
			# EIGENE ZENTRALE: Die Agenten der Kirche gehen im Tempel ein und aus, die der Unguided in ihrem Versteck. Über den
			# Zutritt (building_interiors.access_of) geht das nicht – der liest bei Agenten nur den Klon (clone_access).
			_post("ACCESS GRANTED · BLDG %s" % _interiors.building_code(entry), ACCESS_COLOR, walker)
			return
		_hq_alarm(faction, walker, at, side)
		return
	# Privatwohnung: genau dieselbe Behandlung wie ein Autodiebstahl – sieht es keiner, kommt man ungesehen rein
	_owner_reacts(walker, at, Config.TRESPASS_RANGE, Config.TRESPASS_NOTORIETY, "BREAK-IN REPORTED", sight_mask)


## Versus 0.9 (E1) (2026-11-22), Nebel-Leck N4: „ACCESS GRANTED · YOUR HQ“ nur, wenn das HQ einem Spieler im TEAM des Agenten gehört
## (PlayerHq.is_hq(entry, p) je Spieler des Teams; Koop: beide, Versus: nur der eigene). Nur mit mehreren Trupps gerufen.
func _team_hq(walker: Node3D, entry) -> bool:
	var team := Squads.team_of(walker)
	if team == 0:
		return false
	for sq in Squads.squads():
		if sq != null and is_instance_valid(sq) and int(sq.get("team")) == team and PlayerHq.is_hq(entry, int(sq.get("player"))):
			return true
	return false


## Ist das Eindringen des Agenten in DIESES Haus in der laufenden Frist schon gemeldet (siehe _trespass_houses)?
func _trespass_known(walker: Node3D, entry) -> bool:
	if not _trespassed.has(walker):
		return false
	var houses: Variant = _trespass_houses.get(walker)
	return houses is Array and (houses as Array).has(entry)


## Frist (neu) starten und das Haus dazu merken – eine abgelaufene Frist beginnt mit leerer Liste.
func _mark_trespass(walker: Node3D, entry) -> void:
	if not _trespassed.has(walker) or not (_trespass_houses.get(walker) is Array):
		_trespass_houses[walker] = []
	(_trespass_houses[walker] as Array).append(entry)
	_trespassed[walker] = TRESPASS_AGAIN


## Wo ist der Agent hineingekommen, wenn nicht durch die Straßentür? building_interiors.portal_spot liefert das Portal seiner
## Ebene (Schott eines Tunnels/einer Brücke, Kiosk-Ausgang); INF = normale Haustür. Steht er auf einem Annex, ohne dass ein
## Portal gemeldet wird, gilt dessen Teilungspunkt – dort steht das Schott, durch das er gerade gegangen ist. Ohne beides
## INF: dann bleibt _door_spot, alles wie bisher. Die Schnittstellen stehen im Vertrag; has_method hält ältere Stände aus.
func _entry_spot(walker: Node3D) -> Vector3:
	if _interiors == null:
		return Vector3.INF
	if _interiors.has_method("portal_spot"):
		var portal: Vector3 = _interiors.portal_spot(walker)
		if portal.is_finite():
			return portal
	if _interiors.has_method("annex_of"):
		var annex: Dictionary = _interiors.annex_of(walker)
		var split: Variant = annex.get("split")
		if split is Vector3 and (split as Vector3).is_finite():
			return split
	return Vector3.INF


## Ein Auto wurde gestohlen – von einem Agenten (vehicle_control.gd) oder einem Punk (street_crime.gd).
## Der nächste Zeuge in Sichtweite gilt als Besitzer.
func car_stolen(thief, car) -> void:
	if car == null or not is_instance_valid(car.node):
		return
	_owner_reacts(thief, car.node.global_position, OWNER_RANGE, OWNER_CALL, "THE OWNER CALLS THE POLICE")


## Der nächste Zeuge mit freier Sicht auf den Tatort fühlt sich bestohlen: Bewaffnete eröffnen das Feuer,
## normale Bürger rennen weg und rufen die Polizei. Gemeinsame Reaktion für Autodiebstahl und Einbruch.
## mask = Ebenen, die den Sichtstrahl aufhalten (Einbruch durch einen Tunnel: auch der Boden, siehe _on_door_passed).
func _owner_reacts(culprit, at: Vector3, sight: float, report: float, call_text: String,
		mask: int = Config.LAYER_BUILDINGS) -> void:
	var owner_person = _nearest_witness(at, sight, culprit, mask)
	if owner_person == null:
		return   # niemand hat es gesehen
	if _armed(owner_person) and _npc_combat != null:
		# Der Besitzer ist bewaffnet: Er eröffnet das Feuer, statt die Polizei zu rufen
		_npc_combat.provoke(owner_person, culprit)
		_post("THE OWNER FIGHTS BACK", OWNER_COLOR, culprit)
		return
	owner_person.panic(at, FLEE_TIME + 2.0)
	if _called.has(owner_person):
		return
	_called[owner_person] = CALL_AGAIN
	# Gesucht wird nur der Spieler: Ein NPC-Dieb lässt die Fahndungsstufe der Agenten unberührt.
	# seen = true, weil der Zeuge oben schon gefunden ist – notoriety soll nicht noch einmal suchen
	# und dabei den Agenten im Haus für ungesehen halten.
	if _notoriety != null and culprit != null and culprit.has_method("set_disguised"):
		_notoriety.report(culprit, report, at, true)
	_post(call_text, OWNER_COLOR, culprit)


## Eindringling in einer Zentrale: kein ziviler Einbruch, sondern ein Angriff auf die Fraktion.
## Alle wachen Bewaffneten dieser Fraktion in der Nähe gehen auf den Agenten los.
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion des Trupps des Eindringlings; "" = PlayerFaction.current (wie bisher).
func _hq_alarm(faction: String, agent, at: Vector3, side_faction := "") -> void:
	if _npc_combat == null:
		return
	var alarmed := 0
	for person: Node3D in _crowd.awake:
		if not _can_react(person) or not _armed(person):
			continue
		if String(Config.FACTION_OF_ROLE.get(person.role, "")) != faction:
			continue
		if person.global_position.distance_to(at) > HQ_ALARM_RANGE:
			continue
		# Als einer der Ihren getarnt (Clone Shield, Nutzer 2026-10-06): Die eigene Zentrale schlägt keinen Alarm
		if _npc_combat.fooled_by(person, agent):
			continue
		_npc_combat.provoke(person, agent)
		alarmed += 1
	if alarmed > 0:
		var text := String(HQ_ALARM_TEXT.get(faction, "INTRUDER IN HQ"))
		# E4a (2026-11-23), Vertrag e4 5.3: Rückfall "" = PlayerFaction.city_key() (NEUTRAL: die Stadt sieht EUROCORP; sonst current)
		if faction == "syndicate" and not PlayerFaction.is_default(side_faction if side_faction != "" else PlayerFaction.city_key()):
			text = "INTRUDER IN EUROCORP HQ"   # für die Kirche und die Unguided IST das fremde Syndikat EuroCorp
		_post(text, ALARM_COLOR, agent)


## Ist diese Fraktionszentrale die der eigenen Seite? (Spielerfraktion Kirche oder Unguided; als EuroCorp nie)
## Multiplayer Stufe 0 (2026-11-17): side_faction = Fraktion des Trupps des Agenten; "" = PlayerFaction.current (wie bisher).
## E4a (2026-11-23), Vertrag e4 5.3: Rückfall "" = PlayerFaction.city_key() (NEUTRAL; Einzelspieler = current)
static func _own_hq(faction: String, side_faction := "") -> bool:
	var side: String = side_faction if side_faction != "" else PlayerFaction.city_key()
	if side == PlayerFaction.EUROCORP:
		return false
	return faction == PlayerFaction.ally(side)


## Nächster Zeuge mit freier Sicht auf den Tatort – der Täter selbst zählt natürlich nicht.
## Der Raycast läuft nur für Kandidaten, die näher stehen als der bisher beste UND zum Tatort schauen (Sichtkegel,
## vision.gd: wer dem Dieb den Rücken zukehrt, wird nicht zum Besitzer).
func _nearest_witness(at: Vector3, sight: float, culprit, mask: int = Config.LAYER_BUILDINGS):
	var best := INF
	var found = null
	for person: Node3D in _crowd.awake:
		if person == culprit or not _can_react(person):
			continue
		var feet := person.global_position
		var distance := feet.distance_to(at)
		if distance >= best:
			continue
		if distance > sight and not Vision.in_reach(feet, feet + Vector3.UP * Config.VISION_EYE, at, sight):
			continue   # HÖHE: wer höher steht, sieht weiter (Vision.in_reach)
		if Vision.in_cone(person, at) and _sees(person, at, mask):
			best = distance
			found = person
	return found


## Punkt vor der Tür: Der Zeuge steht draußen und hat auf den Agenten IM Haus nie freie Sicht –
## gesehen haben muss er, wie jemand durch die Tür verschwindet.
static func _door_spot(entry) -> Vector3:
	var normal: Vector3 = entry.door_normal
	var tangent := normal.cross(Vector3.UP)
	var center: Vector3 = entry.body.global_position
	var size: Vector3 = entry.size
	return center + tangent * float(entry.door_offset) + normal * (MeshFactory.facade_half_extent(size, normal) + 1.2)


## Reagiert diese Figur überhaupt? Tote, Liegende und Überredete bleiben außen vor – und displaced:
## Wer vom Graviton-Strahl aus der Welt genommen wurde oder unsichtbar in einem geklauten Wagen sitzt
## (street_crime.gd), steht mit seinem Körper noch am alten Fleck und hätte von dort freie Sicht. Ohne
## diese Bedingung würde er als Augenzeuge eines Einbruchs gelten, den er unmöglich gesehen haben kann –
## und als Besitzer, der die Polizei ruft.
func _can_react(person) -> bool:
	return is_instance_valid(person) and not person.is_dead and not person.is_down \
		and not person.displaced and person.persuaded_by == null


## Trägt die Figur selbst eine Waffe (Punk, Miliz, fremder Agent, Sekte, Polizei)?
func _armed(person) -> bool:
	return person.role in Config.HARD_ROLES or person.weapon_name != ""


## SIEHT die Figur den Punkt at (Füße des Beobachteten)? Für die stillen Dinge (gezogene Waffe): erst der Sichtkegel
## (Vision.in_cone, ohne Strahl), dann im Haus nur nah (visible_inside – dieselbe Regel wie notoriety._witnesses, damit
## Schreck und Fahndung sich einig sind; target = der Beobachtete), zuletzt der Sichtstrahl. Die Reichweite prüft der Aufrufer.
func _sees_in_cone(person: Node3D, at: Vector3, target: Node3D = null) -> bool:
	if not Vision.in_cone(person, at):
		return false
	if target != null and _interiors != null:
		var eye: Vector3 = person.global_position + Vector3.UP * Config.VISION_EYE
		if not _interiors.visible_inside(target, person, eye.distance_to(at)):
			return false
	return _sees(person, at)


## Freie Sicht von den Augen der Figur auf einen Punkt (Gebäude blockieren). Rundum (ohne Kegel): für Lautes wie Gefechte.
## mask: Standard nur Gebäude wie bisher; der Einbruch durch einen Tunnel nimmt den Boden dazu (_on_door_passed).
func _sees(person: Node3D, at: Vector3, mask: int = Config.LAYER_BUILDINGS) -> bool:
	var eye: Vector3 = person.global_position + Vector3.UP * 1.6
	var space := get_viewport().world_3d.direct_space_state if get_viewport() != null else null
	if space == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * 1.0, mask)
	return space.intersect_ray(query).is_empty()


## subject (Multiplayer Stufe 3, 2026-11-18; notoriety_banner.post_for): der Agent, den die Meldung nennt (Zutritt, Besitzer wehrt
## sich, HQ-Alarm) – nur sein Besitzer sieht sie; null = Weltmeldung (Leiche gefunden) an alle. Einzelspieler: post wie bisher.
func _post(text: String, color: Color, subject = null) -> void:
	if _banner != null:
		_banner.post_for(subject, text, color)


static func _count_down(timers: Dictionary, delta: float) -> void:
	for key in timers.keys():
		var left: float = float(timers[key]) - delta
		if left <= 0.0 or not is_instance_valid(key):
			timers.erase(key)
		else:
			timers[key] = left
