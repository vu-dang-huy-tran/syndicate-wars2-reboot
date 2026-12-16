extends Node
## free_jobs.gd – ZUFÄLLIGE AUFTRÄGE IM FREIEN SPIEL (Nutzer 2026-10-25: „ich will für Free Roam zufällig Missionsziele wie Leute
## entführen, töten, etwas in die Luft sprengen – sei kreativ. Dafür bekomme ich in der Map Geld, was ich für Upgrades usw. nutzen
## kann. Hauptziel ist es, die Militärbasis zu zerstören.“). Knoten „FreeJobs“, Kind von main, nur im freien Spiel (main.gd lädt ihn
## dynamisch wie city_life und player_hq).
##
## ANGEBOT UND ANNAHME (Nutzer 2026-10-25: „Jobs sind zeitlich begrenzt, ich kann sie annehmen oder nicht, wenn ich sie nicht lösen
## kann, kostet mich das Geld“): Aufträge kommen als ANGEBOT (höchstens MAX_OFFERS, das erste FIRST_DELAY nach dem Spielbeginn, dann
## alle NEXT_DELAY). Die AUFTRAGSTAFEL (Taste J, ui/job_board.gd) zeigt Ziel, Lohn, Frist und was ein Scheitern kostet: ACCEPT oder
## DECLINE. Ein Angebot verfällt nach OFFER_TIME von selbst – ohne Kosten (auch, wenn sein Ziel inzwischen weg ist). Angenommen sind
## höchstens MAX_ACTIVE; jeder hat seine FRIST (limit: TIME_BASE + TIME_PER_100M je 100 m Weg). Läuft sie ab, wird das Ziel
## unmöglich (Geisel tot, Koffer weg) oder bricht man ihn ab (ABANDON), kostet das FAIL_SHARE des Lohns (Profiles.charge, „JOB FAILED ·
## −1,300 CR“). ERFÜLLT: Der Lohn geht SOFORT aufs Profil (Profiles.earn – das freie Spiel hat keinen Sieg, der buchen könnte, wie beim
## Cyber Lab), Banner „JOB DONE · +2,600 CR“. Was vor der Annahme schon erledigt ist (Automat zufällig zerschossen), wird zurückgezogen –
## bezahlt wird nur ein angenommener Auftrag. Das Hauptziel (Kaserne der
## Miliz zerstören, free_roam.json) bleibt unberührt – ein Auftrag „HACK THE BARRACKS RADAR“ kappt aber ihren Nachschub.
## ARTEN (je Wurf eine, die gerade nicht läuft und hier machbar ist):
##   assassinate – ein Manager (Hex-Kennung) steht mit zwei Leibwächtern vor seinem Haus. Tot = erledigt, egal wie.
##   kidnap      – ein Wissenschaftler mit einem Wachmann: mit dem Persuadertron bekehren und zum ABGABEPUNKT bringen (das eigene HQ,
##                 sonst ein Punkt in der Nähe). Dort wird er abgeholt (verschwindet aus dem Gefolge). Tot = gescheitert.
##   steal       – ein Sicherheitskoffer (cargo.gd "secure_case") liegt bei zwei Punks. Aufheben, zum Abgabepunkt tragen.
##   sabotage    – ein Objekt der Straße zerstören: Trafo, Generator, Tank, Automat, Holo-Säule … (props.gd).
##   blackout    – den Stromverteiler eines Blocks abschalten oder zerstören (power_grid.gd).
##   hack        – das Radar einer Fraktionszentrale hacken oder zerstören (faction_squads.radar_of) – kappt ihren Nachschub.
##   demolish    – ein Bürohaus eines Konkurrenten sprengen (destruction.is_body_destroyed – HE, Raketen, Atomgranate).
##   cull        – Bandenkrieg: n Leute einer Fraktion töten (combat.person_killed – Agent, Gefolge oder HQ-Wache als Täter).
## ANZEIGE: Zeilen in der Zieltafel unten links (mission_hud.gd fragt objective_lines – nur angenommene, dazu „n JOB OFFERS · PRESS J“),
## das Guthaben darunter; Marken im Bild über dem
## Ziel bzw. am Ort und Randpfeile, wenn er außerhalb liegt (_draw_marks, Deckschicht im HUD); bunte Punkte mit Nummer auf der
## Minikarte (minimap.gd fragt marks()). Leute dieser Aufträge tragen das Merkmal JOB_META (city_life schickt sie nicht weg).
## Kein Zug aus dem Stadtwürfel: eigener RandomNumberGenerator (randomize – die Aufträge SOLLEN jedes Mal andere sein).

signal changed

const Config = preload("res://scripts/config.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Names = preload("res://scripts/data/names.gd")
const PowerGrid = preload("res://scripts/world/power_grid.gd")
const PlayerHq = preload("res://scripts/world/player_hq.gd")
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
const Kit = preload("res://scripts/ui/campaign_screen.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten aller Trupps (Squads.all_agents – ein Trupp: wie squad.agents; Aufträge je Spieler
## sind Stufe 4). Anzeige-Kennung des Ziels aus der stabilen Netz-ID (Names.seed_of) statt get_instance_id.
## Achtung Namen: Squads = Trupp-Register (net/squads.gd), _squads = faction_squads (Zentralen).
const Squads = preload("res://scripts/net/squads.gd")
## Multiplayer Stufe 4 (2026-11-18): Annehmen/Ablehnen/Abbrechen als Befehl JOB (Abschnitt am Dateiende)
const Command = preload("res://scripts/net/command.gd")
const VerbsAgent = preload("res://scripts/net/verbs_agent.gd")

const MAX_ACTIVE := 3              # angenommen gleichzeitig
const MAX_OFFERS := 3              # Angebote gleichzeitig
const FIRST_DELAY := 6.0
const NEXT_DELAY := Vector2(18.0, 40.0)
const OFFER_TIME := 120.0          # so lange steht ein Angebot (Spielzeit-Sekunden)
const TIME_BASE := 200.0           # Frist eines angenommenen Auftrags: Grundzeit ...
const TIME_PER_100M := 80.0        # ... plus so viel je 100 m Weg zum Ziel
const FAIL_SHARE := 0.5            # Scheitern/Abbruch kostet diesen Anteil des Lohns
const TICK := 0.5
const NEAR := Vector2(70.0, 230.0) # so weit vom Trupp liegt ein Auftrag
const DROP_REACH := 7.0            # so nah am Abgabepunkt gilt etwas als abgeliefert
const JOB_META := "free_job"
const KINDS := ["assassinate", "kidnap", "steal", "sabotage", "blackout", "hack", "demolish", "cull"]
## Lohn je Art (Grundbetrag; dazu ein Zuschlag nach Entfernung, auf 100 gerundet)
const PAY := {"assassinate": 2400, "kidnap": 3400, "steal": 2600, "sabotage": 1400, "blackout": 1800, "hack": 3800,
	"demolish": 5500, "cull": 450}
const PAY_PER_100M := 400
const SABOTAGE_KINDS := {"transformer": "TRANSFORMER", "generator": "GENERATOR", "fuel_tank": "FUEL TANK", "tank": "STORAGE TANK",
	"vending": "VENDING MACHINE", "holo_column": "HOLO COLUMN", "ad_column": "AD COLUMN", "container": "CONTAINER"}
const CULL_TARGETS := {"punk": "PUNKS", "zealot": "ZEALOTS", "soldier": "SOLDIERS", "rival_agent": "RIVAL AGENTS"}
const HQ_NAMES := {"police": "POLICE HQ", "unguided": "HIDEOUT", "militia": "BARRACKS", "church": "TEMPLE", "syndicate": "SYNDICATE HQ"}
## Farben der Aufträge (Nummer 1..3), Abgabepunkte cyan
const COLORS := [Color(1.0, 0.36, 0.82), Color(1.0, 0.62, 0.18), Color(0.55, 0.72, 1.0)]
const COL_DROP := Color(0.3, 1.0, 0.8)
const COL_PAY := Color(1.0, 0.82, 0.3)
## Ton eines neuen Angebots (Nutzer 2026-10-25: Original „NewMail02.WAV“ = audio/menu/new_mail_02.wav, immer derselbe)
const OFFER_SOUND := "new_mail_02"

class Job:
	var id := 0
	var slot := 0              # 0..2: Nummer und Farbe
	var kind := ""
	var text := ""             # Zeile der Tafel (ohne Lohn)
	var reward := 0
	var started := 0.0
	var target = null          # Person (assassinate, kidnap)
	var guards: Array = []
	var at := Vector3.INF      # Ort der Marke (Objekt, Verteiler, Haus, Koffer)
	var drop := Vector3.INF    # Abgabepunkt (kidnap, steal)
	var prop = null            # props.gd Prop (sabotage)
	var record = null          # power_grid Record (blackout)
	var faction := ""          # hack (Zentrale), cull (Rolle)
	var house = null           # demolish: Gebäudeeintrag
	var tag := ""              # steal: Kennung des Koffers
	var need := 0              # cull: so viele
	var count := 0             # cull: so viele schon
	var label := ""            # Marke im Bild ("TARGET 3F9A", "CASE", "RADAR")
	var short := ""            # Kurzform für die Zieltafel ("KILL EXEC BD66") – die lange steht auf der Auftragstafel
	var accepted := false      # angenommen (sonst ein Angebot)
	var offered := 0.0         # seit wann angeboten (_clock)
	var limit := 0.0           # Frist ab der Annahme (s)
	var penalty := 0           # das kostet ein Scheitern
	var distance := 0.0        # Weg vom Trupp beim Angebot (m)
	var player := 1            # Multiplayer Stufe 4 (2026-11-18): Besitzer (Angebot, Lohn, Strafe)
	var net_carry := false     # Multiplayer Stufe 4: Spiegel des Mitspielers – Geisel/Koffer unterwegs (vom Host)

static var _id := 0

var _main
var _crowd
var _squad
var _navigation
var _interiors
var _drops
var _combat
var _props
var _destruction
var _squads
var _rng := RandomNumberGenerator.new()
var _jobs: Array[Job] = []
var _clock := 0.0
var _next_at := FIRST_DELAY
var _tick := 0.0
var _serial := 0
var _overlay: Control
## Auftragstafel (ui/job_board.gd, Taste J)
var board: Control = null
## Multiplayer Stufe 4 (2026-11-18): Rolle (0 Einzelspieler, 1 Host, 2 Spiegel des Mitspielers), Listen je Spieler (_jobs zeigt
## außerhalb des Takts immer auf die des LOKALEN Spielers), nächstes Angebot je Spieler, Spieler des gerade laufenden Wurfs
var _net_role := 0
var _lists := {}
var _next_ats := {}
var _cur := 0
var _net_went := false
var _net_sigs := {}
var _net_refresh := 0.0
var _net_seen := {}
var _net_beat := 0.0


static func create(main: Node) -> Node:
	var node = new()
	node.name = "FreeJobs"
	main.add_child(node)
	return node


## Der Knoten im laufenden Spiel (Minikarte, Tafel) – null ohne
static func instance() -> Node:
	if _id == 0:
		return null
	var node: Object = instance_from_id(_id)
	if node == null or not (node is Node) or not (node as Node).is_inside_tree():
		return null
	return node as Node


func setup(main: Node) -> void:
	_main = main
	if main.get("net_game") == true:
		_net_setup(main)   # Multiplayer Stufe 4: nur Rolle merken – vor GO entsteht nichts (ZEITPUNKT)
	_crowd = main.get("crowd")
	_squad = main.get("squad")
	_navigation = main.get("navigation")
	_interiors = main.get("interiors")
	_drops = main.get("weapon_drops")
	_combat = main.get("combat")
	_squads = main.get("faction_squads")
	_destruction = _combat.get("destruction") if _combat != null else null
	_props = _destruction.get("props") if _destruction != null else null
	_rng.randomize()
	_id = get_instance_id()
	if _combat != null and _combat.has_signal("person_killed"):
		_combat.person_killed.connect(_on_killed)
	var hud = main.get("hud")
	if hud != null:
		_overlay = Control.new()
		_overlay.name = "JobMarks"
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay.draw.connect(_draw_marks)
		hud.add_child(_overlay)
		hud.move_child(_overlay, 0)
		var board_script: Variant = load("res://scripts/ui/job_board.gd")
		if board_script is Script:
			board = (board_script as Script).new()
			hud.add_child(board)
			board.call("setup", self)
			if hud.has_method("_raise_pickers"):
				hud.call("_raise_pickers")
				hud.move_child(board, -1)
	var mission_hud = main.get("mission_hud")
	if mission_hud != null and mission_hud.has_method("attach_jobs"):
		mission_hud.attach_jobs(self)


func _exit_tree() -> void:
	if _id == get_instance_id():
		_id = 0


# ==============================================================================
#  ABFRAGEN (Tafel, Minikarte)
# ==============================================================================

## Zeilen für die Zieltafel: die angenommenen Aufträge mit Restzeit, darunter „2 JOB OFFERS · PRESS J“
func objective_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var offers := 0
	for job in _jobs:
		if not job.accepted:
			offers += 1
			continue
		var short := job.short if job.short != "" else job.text
		if job.kind == "cull":
			short += " %d/%d" % [job.count, job.need]
		out.append({"text": "%d · %s · %s" % [job.slot + 1, short, clock_text(time_left(job))], "state": "current",
			"color": COLORS[job.slot % COLORS.size()]})
	if offers > 0:
		out.append({"text": "%d OFFER%s · J" % [offers, "S" if offers > 1 else ""], "state": "current", "color": COL_PAY})
	return out


## Text eines Auftrags samt Fortschritt (Bandenkrieg 2/4)
func title_of(job: Job) -> String:
	return "%s (%d/%d)" % [job.text, job.count, job.need] if job.kind == "cull" else job.text


## Restzeit: angenommen die Frist, angeboten das Angebot (s)
func time_left(job: Job) -> float:
	if job.accepted:
		return job.limit - (_clock - job.started)
	return OFFER_TIME - (_clock - job.offered)


static func clock_text(seconds: float) -> String:
	var s := maxi(int(seconds), 0)
	return "%d:%02d" % [s / 60, s % 60]


## Alle Aufträge für die Tafel (Angebote zuerst)
func jobs() -> Array:
	var out: Array = []
	for job in _jobs:
		if not job.accepted:
			out.append(job)
	for job in _jobs:
		if job.accepted:
			out.append(job)
	return out


func max_active() -> int:
	return MAX_ACTIVE


func color_of(job: Job) -> Color:
	return COLORS[maxi(job.slot, 0) % COLORS.size()]


func active_count() -> int:
	var n := 0
	for job in _jobs:
		if job.accepted:
			n += 1
	return n


## ANNEHMEN: "" = angenommen, sonst der Grund
func accept(job: Job) -> String:
	if not _jobs.has(job) or job.accepted:
		return "GONE"
	if active_count() >= MAX_ACTIVE:
		return "TOO MANY JOBS (%d)" % MAX_ACTIVE
	job.accepted = true
	job.slot = _free_slot()
	job.started = _clock
	changed.emit()
	return ""


## ABLEHNEN (Angebot): weg, ohne Kosten
func decline(job: Job) -> void:
	if not _jobs.has(job) or job.accepted:
		return
	_jobs.erase(job)
	_withdraw(job)
	changed.emit()


## ABBRECHEN (angenommen): wie gescheitert – es kostet
func abandon(job: Job) -> void:
	if not _jobs.has(job) or not job.accepted:
		return
	_jobs.erase(job)
	_fail(job, "ABANDONED")
	_retire(job)
	changed.emit()


## Guthaben für die Tafel (-1 = kein Profil)
func credits() -> int:
	return int(Profiles.active().get("credits", 0)) if Profiles.enabled() else -1


## Marken für die Minikarte: [{"pos", "color", "number", "drop"}]
func marks() -> Array:
	var out: Array = []
	for job in _jobs:
		if not job.accepted:
			continue   # Angebote stehen nur auf der Auftragstafel
		var at := _job_point(job)
		var color: Color = COLORS[job.slot % COLORS.size()]
		if at.is_finite():
			out.append({"pos": at, "color": color, "number": job.slot + 1, "drop": false})
		if job.drop.is_finite() and _carrying(job):
			out.append({"pos": job.drop, "color": COL_DROP, "number": job.slot + 1, "drop": true})
	return out


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(delta: float) -> void:
	if _net_role != 0:
		_net_process(delta)   # Multiplayer Stufe 4 (2026-11-18): Abschnitt am Dateiende
		return
	if _main == null or not bool(_main.get("_world_ready")) or _main.get("_intro") != null:
		return
	if get_tree().paused:
		return
	_clock += delta
	if _overlay != null and not _jobs.is_empty():
		_overlay.queue_redraw()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	var offers := 0
	for job in _jobs.duplicate():
		var verdict := _check(job)
		if not job.accepted:
			# ANGEBOT: verfällt nach OFFER_TIME, und was sich schon erledigt hat oder unmöglich wurde, wird still zurückgezogen
			if verdict != "" or time_left(job) <= 0.0:
				_jobs.erase(job)
				_withdraw(job)
			else:
				offers += 1
			continue
		if verdict == "" and time_left(job) <= 0.0:
			verdict = "TIME UP"
		if verdict == "":
			continue
		_jobs.erase(job)
		if verdict == "done":
			_pay(job)
		else:
			_fail(job, verdict)
		_retire(job)
	if offers < MAX_OFFERS and _clock >= _next_at:
		var job := _new_job()
		_next_at = _clock + (_rng.randf_range(NEXT_DELAY.x, NEXT_DELAY.y) if job != null else 10.0)
		if job != null:
			_jobs.append(job)
			_post("NEW JOB OFFER · PRESS J", COL_PAY)
			HoloSounds.play(OFFER_SOUND)
	changed.emit()   # Restzeiten in Tafel und Auftragstafel (zweimal je Sekunde)


## "" = läuft weiter, "done" = erfüllt, sonst der Grund des Scheiterns (die Frist prüft _process)
func _check(job: Job) -> String:
	match job.kind:
		"assassinate":
			if job.target == null or not is_instance_valid(job.target):
				return "done"   # zu Staub (MD-9) oder als Leiche weggeräumt
			if job.target.is_dead:
				return "done"
			if job.target.persuaded_by != null:
				return "done"   # bekehrt ist er für seine Firma genauso verloren
		"kidnap":
			if job.target == null or not is_instance_valid(job.target) or job.target.is_dead:
				return "TARGET DEAD"
			if job.accepted and job.target.persuaded_by != null and _flat(job.target.global_position, job.drop) <= DROP_REACH:
				_deliver_person(job.target)
				return "done"
		"steal":
			for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
				if job.accepted and is_instance_valid(agent) and agent.is_alive() and agent.has_cargo_tag(job.tag) \
						and _flat(agent.global_position, job.drop) <= DROP_REACH:
					agent.remove_cargo_tag(job.tag)
					return "done"
			if not _case_exists(job):
				return "CASE LOST"
		"sabotage":
			if job.prop == null or job.prop.destroyed:
				return "done"
		"blackout":
			if job.record == null or PowerGrid.state_of(job.record) != PowerGrid.STATE_ON:
				return "done"
		"hack":
			var radar = _squads.radar_of(job.faction) if _squads != null else null
			if radar == null or not is_instance_valid(radar) or str(radar.state_name()) != "online":
				return "done"
		"demolish":
			if job.house == null or not is_instance_valid(job.house.body) or (_destruction != null \
					and _destruction.has_method("is_body_destroyed") and _destruction.is_body_destroyed(job.house.body)):
				return "done"
		"cull":
			if job.count >= job.need:
				return "done"
	return ""


## Bezahlen: sofort ins Profil (siehe Kopf)
func _pay(job: Job) -> void:
	var why := Profiles.earn(Profiles.active(), job.reward)
	if why == "":
		_post("JOB %d DONE · +%s" % [job.slot + 1, Kit.credits_text(job.reward)], COL_PAY)
		HoloSounds.play(HoloSounds.WEAPON_SOLID)
	else:
		_post("JOB %d DONE · NOT PAID" % (job.slot + 1), COL_PAY)


## Gescheitert (Frist, Ziel unmöglich, abgebrochen): FAIL_SHARE des Lohns weg (siehe Kopf)
func _fail(job: Job, why: String) -> void:
	var taken := Profiles.charge(Profiles.active(), job.penalty) if Profiles.enabled() else 0
	_post("JOB %d FAILED · %s%s" % [job.slot + 1, why, (" · −" + Kit.credits_text(taken)) if taken > 0 else ""],
		Color(1.0, 0.36, 0.3))
	HoloSounds.play(HoloSounds.WEAPON_SELL)


## Ein Angebot geht (abgelehnt, verfallen, zurückgezogen): seine Leute gehen ungesehen, der Koffer verschwindet – kostet nichts.
## Wer gerade kämpft, liegt, bekehrt ist oder tot, bleibt (sonst verschwände mitten im Gefecht jemand).
func _withdraw(job: Job) -> void:
	for person in [job.target] + job.guards:
		if person == null or not is_instance_valid(person):
			continue
		if person.is_dead or person.in_combat or person.is_down or person.persuaded_by != null:
			if person.has_meta(JOB_META):
				person.remove_meta(JOB_META)
			continue
		_crowd.remove_person(person)
	if job.tag != "" and _drops != null:
		for drop in _drops.get("drops").duplicate():
			if drop != null and drop.tag == job.tag and not drop.taken and _drops.has_method("_remove"):
				_drops._remove(drop)


## Nach dem Ende: Merkmale weg (die Leute leben weiter als gewöhnliche Figuren), Koffer bleibt liegen
func _retire(job: Job) -> void:
	for person in [job.target] + job.guards:
		if person != null and is_instance_valid(person) and person.has_meta(JOB_META):
			person.remove_meta(JOB_META)


# ==============================================================================
#  NEUE AUFTRÄGE
# ==============================================================================

func _new_job() -> Job:
	var kinds: Array = KINDS.duplicate()
	for job in _jobs:
		kinds.erase(job.kind)
	# gemischt durchprobieren: was hier nicht geht (kein Radar mehr online, kein Objekt in Reichweite), fällt weg
	for _try in 6:
		if kinds.is_empty():
			return null
		var kind: String = kinds[_rng.randi() % kinds.size()]
		kinds.erase(kind)
		var job := Job.new()
		_serial += 1
		job.id = _serial
		job.kind = kind
		job.slot = -1
		job.offered = _clock
		job.started = _clock
		if bool(call("_make_" + kind, job)):
			job.reward = _reward(job)
			job.penalty = int(roundf(float(job.reward) * FAIL_SHARE / 100.0)) * 100
			job.limit = TIME_BASE + job.distance / 100.0 * TIME_PER_100M
			if job.kind in ["demolish", "hack"]:
				job.limit += 120.0   # erst Sprengstoff finden bzw. aufs Dach
			if job.kind == "cull":
				job.limit = 420.0
			return job
		_withdraw(job)   # halb gebaut (Abgabepunkt fehlt): Leute und Koffer wieder weg
	return null


func _free_slot() -> int:
	for i in MAX_ACTIVE:
		var used := false
		for job in _jobs:
			if job.accepted and job.slot == i:
				used = true
		if not used:
			return i
	return 0


func _reward(job: Job) -> int:
	var base := int(PAY[job.kind])
	if job.kind == "cull":
		return base * job.need
	var at := _job_point(job)
	var far := _flat(at, _squad_center()) if at.is_finite() else 100.0
	if job.drop.is_finite() and at.is_finite():
		far += _flat(at, job.drop)   # Geisel bzw. Koffer muss auch noch hin
	job.distance = far
	return int(roundf((base + far / 100.0 * PAY_PER_100M) / 100.0)) * 100


func _make_assassinate(job: Job) -> bool:
	var spot := _spot()
	if not spot.is_finite():
		return false
	var vip = _spawn(Config.ROLE_CIVILIAN, spot, "", 60.0, 4.0)
	if vip == null:
		return false
	job.target = vip
	for i in 2:
		var guard = _spawn(Config.ROLE_RIVAL_AGENT, spot + Vector3(1.4 * (i * 2 - 1), 0.0, 1.0), "uzi", 90.0, 3.0)
		if guard != null:
			job.guards.append(guard)
	var id := _id_of(vip)
	job.text = "ASSASSINATE EXEC %s" % id
	job.label = "TARGET"
	job.short = "KILL EXEC %s" % id
	return true


func _make_kidnap(job: Job) -> bool:
	var spot := _spot()
	if not spot.is_finite():
		return false
	var who = _spawn(Config.ROLE_DOCTOR, spot, "", 50.0, 4.0)
	if who == null:
		return false
	job.target = who
	var guard = _spawn(Config.ROLE_POLICE, spot + Vector3(1.5, 0.0, 0.8), "uzi", 90.0, 3.0)
	if guard != null:
		job.guards.append(guard)
	job.drop = _drop_point(spot)
	if not job.drop.is_finite():
		return false
	var id := _id_of(who)
	job.text = "KIDNAP SCIENTIST %s TO %s" % [id, "YOUR HQ" if PlayerHq.hq_entry(_cur) != null else "DROP ZONE"]
	job.label = "SCIENTIST"
	job.short = "KIDNAP %s" % id
	return true


func _make_steal(job: Job) -> bool:
	if _drops == null or not _drops.has_method("place_cargo"):
		return false
	var spot := _spot()
	if not spot.is_finite():
		return false
	job.tag = "freejob_%d" % job.id
	var case = _drops.place_cargo("secure_case", spot + Vector3.UP * 0.3, job.tag)
	if case == null:
		return false
	job.at = spot
	for i in 2:
		var guard = _spawn(Config.ROLE_PUNK, spot + Vector3(1.6 * (i * 2 - 1), 0.0, -1.2), "uzi", 70.0, 3.0)
		if guard != null:
			job.guards.append(guard)
	job.drop = _drop_point(spot)
	if not job.drop.is_finite():
		return false
	job.text = "STEAL THE SECURE CASE, BRING IT TO %s" % ("YOUR HQ" if PlayerHq.hq_entry(_cur) != null else "DROP ZONE")
	job.label = "CASE"
	job.short = "STEAL CASE"
	return true


func _make_sabotage(job: Job) -> bool:
	if _props == null:
		return false
	var center := _squad_center()
	var pick = null
	var best := -1.0
	for _try in 4:
		var spot := _spot()
		if not spot.is_finite():
			continue
		for prop in _props._nearby(spot, 30.0):
			if prop.destroyed or prop.hidden or prop.aerial or prop.no_trace or prop.node == null \
					or not SABOTAGE_KINDS.has(prop.kind):
				continue
			var d := _flat(prop.position, center)
			if d < NEAR.x or d > NEAR.y * 1.3:
				continue
			var score := _rng.randf()
			if score > best:
				best = score
				pick = prop
		if pick != null:
			break
	if pick == null:
		return false
	job.prop = pick
	job.at = pick.position
	job.text = "DESTROY THE %s" % String(SABOTAGE_KINDS[pick.kind])
	job.label = String(SABOTAGE_KINDS[pick.kind])
	job.short = "DESTROY %s" % String(SABOTAGE_KINDS[pick.kind])
	return true


func _make_blackout(job: Job) -> bool:
	var center := _squad_center()
	var options: Array = []
	for record in PowerGrid.distributors():
		if PowerGrid.state_of(record) != PowerGrid.STATE_ON:
			continue
		var d := _flat(PowerGrid.position_of(record), center)
		if d >= NEAR.x * 0.7 and d <= NEAR.y * 1.4:
			options.append(record)
	if options.is_empty():
		return false
	job.record = options[_rng.randi() % options.size()]
	job.at = PowerGrid.position_of(job.record)
	job.text = "BLACK OUT %s" % String(job.record.code)
	job.label = "POWER"
	job.short = "BLACK OUT %s" % String(job.record.code)
	return true


func _make_hack(job: Job) -> bool:
	if _squads == null or not _squads.has_method("radar_of"):
		return false
	var options: Array = []
	for key: String in HQ_NAMES:
		var radar = _squads.radar_of(key)
		if radar != null and is_instance_valid(radar) and str(radar.state_name()) == "online":
			options.append(key)
	if options.is_empty():
		return false
	job.faction = options[_rng.randi() % options.size()]
	job.at = (_squads.radar_of(job.faction) as Node3D).global_position
	job.text = "HACK THE %s RADAR" % String(HQ_NAMES[job.faction])
	if job.faction == "militia":
		job.text += " (CUTS THEIR SUPPLY)"
	job.label = "RADAR"
	job.short = "HACK %s RADAR" % String(HQ_NAMES[job.faction])
	return true


func _make_demolish(job: Job) -> bool:
	if _interiors == null:
		return false
	var center := _squad_center()
	var options: Array = []
	for entry in _interiors.entries:
		if not is_instance_valid(entry.body) or str(entry.faction) != "" or not (entry.roof_spec as Dictionary).is_empty() \
				or PlayerHq.is_hq(entry) or entry.size.y > 16.0 or str(entry.type_key) in ["cyberlab", "pfandhaus", "armoury", "nudelbar"]:
			continue
		var d := _flat(entry.body.global_position, center)
		if d >= NEAR.x and d <= NEAR.y:
			options.append(entry)
	if options.is_empty():
		return false
	job.house = options[_rng.randi() % options.size()]
	job.at = CyberLabs.door_of(job.house)
	job.text = "BLOW UP RIVAL OFFICE BLDG %s" % CyberLabs.code_of(job.house)
	job.label = "BLDG %s" % CyberLabs.code_of(job.house)
	job.short = "BLOW UP BLDG %s" % CyberLabs.code_of(job.house)
	return true


func _make_cull(job: Job) -> bool:
	var roles: Array = CULL_TARGETS.keys()
	job.faction = roles[_rng.randi() % roles.size()]
	job.need = _rng.randi_range(3, 5)
	job.text = "GANG WAR: KILL %d %s" % [job.need, String(CULL_TARGETS[job.faction])]
	job.short = "KILL %d %s" % [job.need, String(CULL_TARGETS[job.faction])]
	return true


## Ein Toter: Bandenkrieg zählt, wenn der Täter zur Spielerseite gehört (Agent, Gefolge, HQ-Wache)
func _on_killed(shooter, victim) -> void:
	if _net_role != 0:
		_net_on_killed(shooter, victim)   # Multiplayer Stufe 4: zählt nur für den Besitzer des Täters (A16)
		return
	if victim == null or not is_instance_valid(victim) or shooter == null or not is_instance_valid(shooter):
		return
	if not (shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null):
		return
	for job in _jobs:
		if job.kind == "cull" and str(victim.get("role")) == job.faction and job.count < job.need:
			job.count += 1
			changed.emit()


# ==============================================================================
#  HILFEN
# ==============================================================================

## Figur eines Auftrags: steht und schlendert um ihren Platz (home), schläft fern vom Geschehen wie jeder Passant
func _spawn(role: String, at: Vector3, weapon: String, health: float, radius: float):
	if _crowd == null:
		return null
	var spot := at
	if _navigation != null:
		var snapped: Vector3 = _navigation.closest_point(at + Vector3.UP * 0.3)
		if snapped.is_finite() and Vector2(snapped.x - at.x, snapped.z - at.z).length() < 4.0:
			spot = snapped
	var person = _crowd.spawn_unit(role, spot, weapon, health)
	if person == null:
		return null
	person.controlled = false
	person.home = spot
	person.home_radius = radius
	person.set_meta(JOB_META, true)
	if person.has_meta("no_respawn"):
		person.remove_meta("no_respawn")   # darf ruhen wie jeder Passant (activity_manager)
	person.move_to(spot)
	return person


## Gehweg-Punkt NEAR.x..NEAR.y vom Trupp; INF = keiner gefunden
func _spot() -> Vector3:
	if _navigation == null or not _navigation.is_ready():
		return Vector3.INF
	var center := _squad_center()
	for _try in 24:
		var p: Vector3 = _navigation.random_point_near(center, NEAR.y)
		var d := _flat(p, center)
		if d >= NEAR.x and d <= NEAR.y:
			return p
	return Vector3.INF


## Abgabepunkt: die Tür des eigenen HQ, sonst ein Gehweg-Punkt 60..150 m vom Ziel
func _drop_point(from: Vector3) -> Vector3:
	var hq: Variant = PlayerHq.hq_entry(_cur)   # Multiplayer Stufe 4: HQ des Besitzers (_cur 0 = lokal wie bisher)
	if hq != null:
		var door := CyberLabs.door_of(hq)
		return door + Vector3(hq.door_normal) * 2.0
	if _navigation == null:
		return Vector3.INF
	for _try in 24:
		var p: Vector3 = _navigation.random_point_near(from, 150.0)
		var d := _flat(p, from)
		if d >= 60.0 and d <= 150.0:
			return p
	return Vector3.INF


## Bekehrter Wissenschaftler abgeliefert: aus dem Gefolge lösen und abholen lassen (aus der Welt)
func _deliver_person(person) -> void:
	var followers = _main.get("followers")
	if followers != null and followers.has_method("hand_over"):
		followers.hand_over(person)
	elif person.has_method("persuade"):
		person.persuade(null)
	if _interiors != null:
		_interiors.unwatch(person)
	_crowd.remove_person(person)


func _case_exists(job: Job) -> bool:
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if is_instance_valid(agent) and agent.is_alive() and agent.has_cargo_tag(job.tag):
			return true
	if _drops == null:
		return false
	for drop in _drops.get("drops"):
		if drop != null and drop.tag == job.tag:   # auch gerade beim Aufheben (taken) – danach trägt ihn der Agent
			job.at = drop.position
			return true
	return false


## Trägt ein Agent gerade den Koffer bzw. folgt die Geisel? Dann zeigt die Karte den Abgabepunkt
func _carrying(job: Job) -> bool:
	if _net_role == 2:
		return job.net_carry   # Multiplayer Stufe 4: Spiegel – der Host weiß es
	if job.kind == "kidnap":
		return job.target != null and is_instance_valid(job.target) and job.target.persuaded_by != null
	if job.kind == "steal":
		for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
			if is_instance_valid(agent) and agent.has_cargo_tag(job.tag):
				return true
	return false


## Wo die Marke des Auftrags steht (Person, Objekt, Ort); INF = keine (Bandenkrieg)
func _job_point(job: Job) -> Vector3:
	if job.target != null and is_instance_valid(job.target) and not job.target.is_dead:
		return (job.target as Node3D).global_position
	if job.kind == "steal" and _carrying(job):
		return Vector3.INF
	return job.at


func _id_of(person) -> String:
	return Names.person_id(Names.seed_of(person))   # Multiplayer Stufe 0: stabile Netz-ID (sonst wie bisher die Objekt-ID)


func _squad_center() -> Vector3:
	if _net_role != 0:
		return _net_center(_cur if _cur != 0 else Squads.LOCAL_PLAYER)   # Multiplayer Stufe 4: um den EIGENEN Trupp
	var sum := Vector3.ZERO
	var n := 0
	for agent in Squads.all_agents():   # Multiplayer Stufe 0: Agenten aller Trupps
		if is_instance_valid(agent) and agent.is_alive():
			sum += agent.global_position
			n += 1
	return sum / float(n) if n > 0 else Vector3.ZERO


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _post(text: String, color: Color) -> void:
	# Eine Stelle: Durchsage der Missionstafel (unten, danach im Protokoll) – sonst stünde dieselbe Zeile doppelt im Bild
	# kurz unten in der Bildmitte, NICHT ins Protokoll rechts (Nutzer: „das GUI ist voll überfüllt mit Text“)
	var mission_hud = _main.get("mission_hud")
	if mission_hud != null and mission_hud.has_method("post_banner"):
		mission_hud.post_banner(text)
		return
	var hud = _main.get("hud")
	var banner = hud.get("notoriety_banner") if hud != null else null
	if banner != null and is_instance_valid(banner):
		banner.post(text, color)


# ==============================================================================
#  MARKEN IM BILD
# ==============================================================================

## Über dem Ziel bzw. am Ort: Raute mit Nummer und Beschriftung samt Entfernung; außerhalb des Bilds ein Pfeil am Rand. Der
## Abgabepunkt erscheint, sobald man die Geisel bzw. den Koffer hat.
func _draw_marks() -> void:
	var hud = _main.get("hud")
	var info = hud.get("target_info") if hud != null else null
	var camera: Camera3D = info.get("_camera") if info != null else null
	if camera == null:
		return
	var scale := float(info.get("_screen_scale"))
	var font := _overlay.get_theme_default_font()
	var center := _squad_center()
	for job in _jobs:
		if not job.accepted:
			continue
		var color: Color = COLORS[job.slot % COLORS.size()]
		var at := _job_point(job)
		if at.is_finite():
			_mark(camera, scale, font, at + Vector3.UP * 2.4, color, "%d · %d M" % [job.slot + 1, roundi(_flat(at, center))])
		if job.drop.is_finite() and _carrying(job):
			_mark(camera, scale, font, job.drop + Vector3.UP * 1.0, COL_DROP, "DROP %d" % (job.slot + 1))


## Bildfläche für Marken und Randpfeile: ohne die Agentenleiste oben und ohne die linke Spalte (Minikarte, Zieltafel) – ein Pfeil
## darunter wäre unsichtbar
func _free_view() -> Rect2:
	var view := _overlay.get_rect().grow(-36.0)
	var hud = _main.get("hud")
	var map: Variant = hud.get("minimap") if hud != null else null
	if map is Control and (map as Control).visible:
		var left := (map as Control).get_global_rect().end.x + 24.0
		if left < view.end.x - 200.0:
			view = Rect2(Vector2(left, view.position.y), Vector2(view.end.x - left, view.size.y))
	var top := 150.0
	if view.position.y < top:
		view = Rect2(Vector2(view.position.x, top), Vector2(view.size.x, view.end.y - top))
	return view


func _mark(camera: Camera3D, scale: float, font: Font, world: Vector3, color: Color, label: String) -> void:
	var view := _free_view()
	var behind := camera.is_position_behind(world)
	var p := camera.unproject_position(world) * scale
	var shade := Color(0.0, 0.0, 0.0, 0.8)
	if not behind and view.has_point(p):
		var d := PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)])
		_overlay.draw_colored_polygon(d, shade)
		_overlay.draw_polyline(PackedVector2Array([d[0], d[1], d[2], d[3], d[0]]), color, 2.0)
		var at := Vector2(p.x - 110.0, p.y - 14.0)
		_overlay.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 12, 4, shade)
		_overlay.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 12, color)
		return
	# Randpfeil: Richtung vom Bildmittelpunkt zum Ziel (hinter der Kamera gespiegelt)
	var mid := view.get_center()
	var dir := p - mid
	if behind:
		dir = -dir
	if dir.length() < 0.01:
		dir = Vector2.UP
	dir = dir.normalized()
	var t := INF
	if absf(dir.x) > 0.0001:
		t = minf(t, (view.size.x * 0.5) / absf(dir.x))
	if absf(dir.y) > 0.0001:
		t = minf(t, (view.size.y * 0.5) / absf(dir.y))
	var edge := mid + dir * t
	var side := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([edge + dir * 10.0, edge - dir * 6.0 + side * 8.0, edge - dir * 6.0 - side * 8.0])
	_overlay.draw_colored_polygon(tri, color)
	var text_at := edge - dir * 30.0 + Vector2(-110.0, 4.0)
	_overlay.draw_string_outline(font, text_at, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 11, 4, shade)
	_overlay.draw_string(font, text_at, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 11, color)


# ==============================================================================
#  MEHRSPIELER: AUFTRÄGE JE SPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 Abschnitt 6, A16)
# ==============================================================================
## HOST: je Spieler eine eigene Liste (_lists; MAX_OFFERS/MAX_ACTIVE je Spieler), gewürfelt um den EIGENEN Trupp (_cur → _squad_center)
## mit dem eigenen RNG der Aufträge wie im Einzelspieler. Während eines Wurfs/Befehls zeigt _jobs auf die Liste dieses Spielers – so
## laufen accept/decline/_new_job/_free_slot/active_count wörtlich je Spieler; danach wieder auf die des lokalen Spielers (Tafel,
## Zieltafel, Marken). Lohn/Strafe über main.net_wallets.book(Besitzer, earn/charge), Meldungen nur beim Besitzer (post_for → TOAST).
## A16: „egal wie“-Ziele (töten, sabotieren, Strom, Radar, Haus) zahlen dem Besitzer, wer es auch tat; Ablieferung (kidnap/steal)
## und cull zählen nur durch die eigenen Agenten bzw. das eigene Gefolge; Abgabepunkt = eigenes HQ (PlayerHq.hq_entry(_cur)).
## MITSPIELER: Spiegel aus {"k": "jobs", "list": [...]} vom Host (bei Änderung + alle NET_REFRESH_S); ACCEPT/DECLINE/ABANDON gehen
## über den Befehl JOB (net_request). Er würfelt nie und erzeugt nie Figuren.
## ZEITPUNKT: Vor GO (main.net_wallets fehlt) entsteht nichts – kein Angebot, kein Zug aus dem RNG.

const NET_REFRESH_S := 10.0


func _net_setup(main: Node) -> void:
	_net_role = 2 if main.get("net_client") == true else 1
	if _net_role == 2:
		var net: Variant = main.call("net_session") if main.has_method("net_session") else null
		if net is Node and is_instance_valid(net) and (net as Node).has_signal("match_message"):
			(net as Node).connect("match_message", _net_on_match)


## Im Mehrspieler? (job_board fragt, ob es über den Befehl JOB gehen muss)
func net_on() -> bool:
	return _net_role != 0


## Liste des Spielers p aktiv setzen (0 = zurück zum lokalen Spieler)
func _net_use(p: int) -> void:
	if p == 0:
		_cur = 0
		if _lists.has(Squads.LOCAL_PLAYER):
			_jobs = _lists[Squads.LOCAL_PLAYER]
		return
	_cur = p
	_jobs = _lists[p]


## Mitte der lebenden Agenten des Spielers p (ZERO ohne)
func _net_center(p: int) -> Vector3:
	var squad = Squads.squad_of_player(p)
	var sum := Vector3.ZERO
	var n := 0
	if squad != null:
		for agent in squad.agents:
			if is_instance_valid(agent) and agent.is_alive():
				sum += agent.global_position
				n += 1
	return sum / float(n) if n > 0 else Vector3.ZERO


func _net_has_living(p: int) -> bool:
	var squad = Squads.squad_of_player(p)
	if squad == null:
		return false
	for agent in squad.agents:
		if is_instance_valid(agent) and agent.is_alive():
			return true
	return false


func _net_process(delta: float) -> void:
	if _main == null or not bool(_main.get("_world_ready")) or _main.get("_intro") != null:
		return
	if get_tree().paused:
		return
	if _net_role == 2:
		_net_mirror_process(delta)
		return
	if _main.get("net_wallets") == null:
		return   # ZEITPUNKT: vor GO kein Angebot
	if not _net_went:
		_net_went = true
		_net_go()
	_clock += delta
	if _overlay != null and not _jobs.is_empty():
		_overlay.queue_redraw()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	for p: Variant in _lists.keys():
		_net_tick_player(int(p))
	_net_use(0)
	changed.emit()
	_net_refresh -= TICK
	_net_send_all(_net_refresh <= 0.0)
	if _net_refresh <= 0.0:
		_net_refresh = NET_REFRESH_S


## Ab GO: je Spieler aus START eine Liste; die des lokalen Spielers IST _jobs (Tafel, Zieltafel und Marken lesen sie unverändert)
func _net_go() -> void:
	_lists[Squads.LOCAL_PLAYER] = _jobs
	_next_ats[Squads.LOCAL_PLAYER] = _clock + FIRST_DELAY
	var start: Variant = _main.get("net_start")
	var players: Variant = (start as Dictionary).get("players", []) if start is Dictionary else []
	if players is Array:
		for item: Variant in players:
			var p := int((item as Dictionary).get("player", 0)) if item is Dictionary else 0
			if p <= 0 or _lists.has(p):
				continue
			var list: Array[Job] = []
			_lists[p] = list
			_next_ats[p] = _clock + FIRST_DELAY


## Takt eines Spielers: wie _process im Einzelspieler, nur mit seiner Liste, seinem Trupp und seiner Kasse
func _net_tick_player(p: int) -> void:
	_net_use(p)
	var offers := 0
	for job in _jobs.duplicate():
		var verdict := _net_check(job)
		if not job.accepted:
			if verdict != "" or time_left(job) <= 0.0:
				_jobs.erase(job)
				_withdraw(job)
			else:
				offers += 1
			continue
		if verdict == "" and time_left(job) <= 0.0:
			verdict = "TIME UP"
		if verdict == "":
			continue
		_jobs.erase(job)
		if verdict == "done":
			_net_pay(job)
		else:
			_net_fail(job, verdict)
		_retire(job)
	if offers < MAX_OFFERS and _clock >= float(_next_ats.get(p, 0.0)) and _net_has_living(p):
		var job := _new_job()
		_next_ats[p] = _clock + (_rng.randf_range(NEXT_DELAY.x, NEXT_DELAY.y) if job != null else 10.0)
		if job != null:
			job.player = p
			_jobs.append(job)
			if p == Squads.LOCAL_PLAYER:
				_post("NEW JOB OFFER · PRESS J", COL_PAY)
				HoloSounds.play(OFFER_SOUND)


## A16: Ablieferungen zählen nur durch die eigenen Agenten / das eigene Gefolge; alles andere wie _check
func _net_check(job: Job) -> String:
	match job.kind:
		"kidnap":
			if job.target == null or not is_instance_valid(job.target) or job.target.is_dead:
				return "TARGET DEAD"
			if job.accepted and job.target.persuaded_by != null and Squads.player_of(job.target) == job.player \
					and _flat(job.target.global_position, job.drop) <= DROP_REACH:
				_deliver_person(job.target)
				return "done"
			return ""
		"steal":
			for agent in Squads.all_agents():
				if job.accepted and is_instance_valid(agent) and agent.is_alive() and int(agent.owner_player) == job.player \
						and agent.has_cargo_tag(job.tag) and _flat(agent.global_position, job.drop) <= DROP_REACH:
					agent.remove_cargo_tag(job.tag)
					return "done"
			if not _case_exists(job):
				return "CASE LOST"
			return ""
	return _check(job)


func _net_wallets() -> Object:
	var w: Variant = _main.get("net_wallets") if _main != null else null
	return w as Object if w is Object and is_instance_valid(w) else null


## Lohn beim Besitzer buchen (sofort, wie im Einzelspieler)
func _net_pay(job: Job) -> void:
	var w := _net_wallets()
	var ok := false
	if w != null and w.has_method("book"):
		var res: Variant = w.call("book", job.player, {"k": "earn", "amount": job.reward, "why": "JOB"})
		ok = res is Dictionary and bool((res as Dictionary).get("ok", false))
	if ok:
		_net_post(job.player, "JOB %d DONE · +%s" % [job.slot + 1, Kit.credits_text(job.reward)], COL_PAY)
		if job.player == Squads.LOCAL_PLAYER:
			HoloSounds.play(HoloSounds.WEAPON_SOLID)
	else:
		_net_post(job.player, "JOB %d DONE · NOT PAID" % (job.slot + 1), COL_PAY)


## Gescheitert/abgebrochen: FAIL_SHARE des Lohns beim Besitzer (höchstens sein Guthaben, wie Profiles.charge)
func _net_fail(job: Job, why: String) -> void:
	var w := _net_wallets()
	var taken := 0
	if w != null and w.has_method("book") and job.penalty > 0:
		var have := int(w.call("credits_of", job.player)) if w.has_method("credits_of") else job.penalty
		taken = mini(job.penalty, maxi(have, 0))
		if taken > 0:
			w.call("book", job.player, {"k": "charge", "amount": job.penalty, "why": "JOB"})
	_net_post(job.player, "JOB %d FAILED · %s%s" % [job.slot + 1, why, (" · −" + Kit.credits_text(taken)) if taken > 0 else ""],
		Color(1.0, 0.36, 0.3))
	if job.player == Squads.LOCAL_PLAYER:
		HoloSounds.play(HoloSounds.WEAPON_SELL)


## Meldung an den Besitzer: lokal wie _post, sonst über das Meldungsband als TOAST (post_for mit Spielernummer)
func _net_post(p: int, text: String, color: Color) -> void:
	if p == Squads.LOCAL_PLAYER:
		_post(text, color)
		return
	var hud = _main.get("hud")
	var banner = hud.get("notoriety_banner") if hud != null else null
	if banner != null and is_instance_valid(banner) and banner.has_method("post_for"):
		banner.post_for(p, text, color)


## Bandenkrieg: Täter = Agent oder Gefolgsmann (auch HQ-Wache) – zählt nur für Aufträge seines Besitzers (A16)
func _net_on_killed(shooter, victim) -> void:
	if _net_role != 1 or victim == null or not is_instance_valid(victim) or shooter == null or not is_instance_valid(shooter):
		return
	if not (shooter.has_method("set_disguised") or shooter.get("persuaded_by") != null):
		return
	var p := Squads.player_of(shooter)
	for key: Variant in _lists.keys():
		if int(key) != p:
			continue
		for job in (_lists[key] as Array):
			if job.kind == "cull" and str(victim.get("role")) == job.faction and job.count < job.need:
				job.count += 1
				changed.emit()


## Befehl JOB (verbs_agent._job, Host): what = accept | decline | abandon, id = Job.id des Spielers. {"ok", "why"}.
func net_job_command(p: int, what: String, id: int) -> Dictionary:
	if _net_role != 1 or not _lists.has(p):
		return {"ok": false, "why": "GONE"}
	var job: Job = null
	for candidate in (_lists[p] as Array):
		if candidate.id == id:
			job = candidate
	if job == null:
		return {"ok": false, "why": "GONE"}
	_net_use(p)
	var why := ""
	match what:
		"accept":
			why = accept(job)
		"decline":
			decline(job)
		"abandon":
			if _jobs.has(job) and job.accepted:
				_jobs.erase(job)
				_net_fail(job, "ABANDONED")
				_retire(job)
				changed.emit()
			else:
				why = "GONE"
		_:
			why = "GONE"
	_net_use(0)
	if p != Squads.LOCAL_PLAYER:
		_net_send(p, true)
		if why != "":
			_net_post(p, "JOB: %s" % why, Color(1.0, 0.36, 0.3))
	return {"ok": why == "", "why": why}


## Tafel: Annehmen/Ablehnen/Abbrechen über den Befehl JOB (erster Agent des eigenen Trupps). "" = erledigt bzw. beim Mitspieler
## geschickt (das Ergebnis zeigt sein Spiegel), sonst der Grund.
func net_request(action: String, job) -> String:
	var squad = Squads.squad_of_player(Squads.LOCAL_PLAYER)
	if squad == null or (squad.agents as Array).is_empty() or job == null:
		return "GONE"
	var cmd = Command.make(Squads.LOCAL_PLAYER, Command.JOB, [squad.agents[0]])
	cmd.arg = {"what": action, "job": int(job.id)}
	var res: Dictionary = VerbsAgent.run(cmd)
	if str(res.get("branch", "")) == "forwarded":
		return ""
	return "" if bool(res.get("ok", false)) else str(res.get("why", "GONE"))


## Host: Spiegel an alle Mitspieler (nur bei Änderung, force = Auffrischung)
func _net_send_all(force: bool) -> void:
	for key: Variant in _lists.keys():
		var p := int(key)
		if p != Squads.LOCAL_PLAYER:
			_net_send(p, force)


func _net_send(p: int, force: bool) -> void:
	if not _lists.has(p):
		return
	var rows: Array = []
	var sig := ""
	for job in (_lists[p] as Array):
		var at := _job_point(job)
		var carry := _carrying(job)
		rows.append({"id": job.id, "kind": job.kind, "title": title_of(job), "text": job.text, "short": job.short,
			"reward": job.reward, "penalty": job.penalty, "limit": job.limit, "left": time_left(job),
			"state": "active" if job.accepted else "offer", "distance": job.distance, "slot": job.slot, "count": job.count,
			"need": job.need, "label": job.label, "carry": carry, "at": [at.x, at.y, at.z] if at.is_finite() else [],
			"drop": [job.drop.x, job.drop.y, job.drop.z] if job.drop.is_finite() else [],
			"color": color_of(job).to_html(false) if job.slot >= 0 else ""})
		sig += "%d:%s:%d:%d:%s;" % [job.id, "a" if job.accepted else "o", job.slot, job.count, "c" if carry else ""]
	if not force and str(_net_sigs.get(p, "")) == sig:
		return
	_net_sigs[p] = sig
	var net: Variant = _main.call("net_session") if _main.has_method("net_session") else null
	if net is Node and is_instance_valid(net) and (net as Node).has_method("send_match"):
		(net as Node).call("send_match", p, {"k": "jobs", "list": rows})


# --- Spiegel beim Mitspieler ---

func _net_on_match(d: Dictionary) -> void:
	if str(d.get("k", "")) != "jobs" or not (d.get("list") is Array):
		return
	var fresh: Array[Job] = []
	for item: Variant in d["list"]:
		if not (item is Dictionary):
			continue
		var row: Dictionary = item
		var job := Job.new()
		job.id = int(row.get("id", 0))
		job.kind = str(row.get("kind", ""))
		job.text = str(row.get("text", ""))
		job.short = str(row.get("short", ""))
		job.label = str(row.get("label", ""))
		job.reward = int(row.get("reward", 0))
		job.penalty = int(row.get("penalty", 0))
		job.limit = float(row.get("limit", 0.0))
		job.distance = float(row.get("distance", 0.0))
		job.slot = int(row.get("slot", -1))
		job.count = int(row.get("count", 0))
		job.need = int(row.get("need", 0))
		job.player = Squads.LOCAL_PLAYER
		job.accepted = str(row.get("state", "")) == "active"
		job.net_carry = bool(row.get("carry", false))
		job.at = _net_vec(row.get("at", []))
		job.drop = _net_vec(row.get("drop", []))
		var left := float(row.get("left", 0.0))
		if job.accepted:
			job.started = _clock - (job.limit - left)
		else:
			job.offered = _clock - (OFFER_TIME - left)
		if not job.accepted and not _net_seen.has(job.id):
			_post("NEW JOB OFFER · PRESS J", COL_PAY)
			HoloSounds.play(OFFER_SOUND)
		_net_seen[job.id] = true
		fresh.append(job)
	_jobs.clear()
	_jobs.append_array(fresh)
	changed.emit()


static func _net_vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.INF


## Mitspieler: nur die Uhr (Restzeiten zählen bis zum nächsten Spiegel weiter), Marken und Tafel neu zeichnen
func _net_mirror_process(delta: float) -> void:
	_clock += delta
	if _overlay != null and not _jobs.is_empty():
		_overlay.queue_redraw()
	_net_beat -= delta
	if _net_beat <= 0.0:
		_net_beat = TICK
		changed.emit()
