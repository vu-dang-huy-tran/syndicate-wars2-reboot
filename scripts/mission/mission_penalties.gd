extends Node
## mission_penalties.gd – STRAFGELD EINER MISSION (Nutzerwunsch 2026-10-05: „Wenn ich in einer Mission Zivilisten oder
## Gebäuden von Zivilisten schade, wird ein Teil des Geldes abgezogen – vom Lohn“). Kind des mission_runner, entsteht nur,
## wenn ein Profil wirkt (Profiles.enabled, kein Editor-Testlauf) – ohne Profil läuft eine Mission genau wie bisher.
## Gezählt wird zwischen begin() und _end() des Runners; mission_runner._end rechnet totals mit den Sätzen der Mission
## (reward.penalties) zum Abzug vom Lohn, mission_hud zeigt die Zeilen.
##
## WAS ZÄHLT (nur, was der TRUPP verursacht – ein Agent selbst oder ein Gefolgsmann, den einer von ihnen bekehrt hat):
##   civilian_killed  Zivilist getötet. ZIVILIST = Rolle civilian / doctor / hostess (Config.CIVIL_ROLES) oder eine Figur
##                    der Mission mit Team "civilian"; nie ein Agent, nie eine Figur mit Team "hostile" (auch wenn sie
##                    als Wissenschaftler gesetzt ist). Bekehrte Zivilisten bleiben Zivilisten. Ziele der Mission (DEAD in
##                    einem Ziel, Aktion KILL) zählen nicht – wer den Auftrag erfüllt, zahlt dafür nicht.
##   civilian_hurt    Zivilist verletzt: höchstens einmal je Person je HURT_REPEAT Sekunden (Missionsuhr), nicht je Kugel.
##                    Stirbt die Person später durch den Trupp, zählt NUR der Tod – ihre Verletzungen werden zurückgebucht.
##   building         ein Haus der Stadt stürzt ein, das KEINE Zentrale einer Fraktion ist (faction_squads.headquarters,
##                    landmark_bodies: Polizeizentrale, Tempel, Kaserne, Versteck, Turm). Häuser verlieren keine einzelnen
##                    Etagen – destruction kennt als Ereignis nur den Einsturz (Rußspuren und Scheiben zählen nicht).
##   property         Autos (außer Polizeiwagen und Polizeitransporter), Straßenmöbel (props.gd: Laternen, Bänke, Säulen,
##                    Automaten, Bäume …; loser Müll – Kiste, Tonne, Sack – und das HQ-Radar nicht), Strukturen (Mauern, Masten, große
##                    Original-Objekte; nicht auf dem Grund einer Zentrale) und gesetzte Original-Objekte. AUSGENOMMEN die
##                    Objekte, die das Missionsskript nennt (Bedingungen DESTROYED/DAMAGED, Aktion DESTROY): Das sind
##                    Ziele – jedes davon entschuldigt genau ein Zerstörungsereignis an seiner Stelle (TARGET_MATCH).
##
## WOHER DER TÄTER KOMMT (gelesen, keine Änderung an combat/destruction/props/traffic):
##   - combat.person_hurt / person_killed (shooter, victim): der Schütze steht im Signal – auch bei Explosionen (Täter der
##     Sprengung), Feuer (wer angezündet hat), Dissolver, Draht. combat meldet nur MIT Schütze.
##   - traffic.person_run_over (car, walker): car.driver ist der Agent am Steuer.
##   - traffic.car_wrecked (node): Merker "last_attacker" am Wagen (combat._damage_car).
##   - props.prop_destroyed / destruction.structure_destroyed (pos): combat.culprit_for(pos) – letzter Schuss auf ein Objekt
##     in der Nähe (6 m, 1,5 s); sonst ein Wagen mit einem Agenten am Steuer direkt daneben (RAM_REACH, props.ram meldet
##     keinen Täter).
##   - building_interiors.building_removed (body): einige Bilder nach dem Beginn eines Einsturzes, der Körper lebt noch.
## OHNE TÄTER IM SIGNAL gilt das KURZZEITGEDÄCHTNIS (_memory): Explosionen (combat.explosion_caused – auch fremde),
## Flammenwerferstöße des Trupps (shots_fired eines Agenten mit dem Flamer), vom Trupp zerstörte Autos (ihr Wrack explodiert
## gleich darauf ohne Täter) und vom Trupp verursachte Einstürze (reißen Nachbarn mit), jeweils mit Ort, Radius und Zeit.
## Ein Ereignis ohne Täter gehört dem JÜNGSTEN Eintrag der letzten MEMORY_TIME Sekunden, in dessen Reichweite es liegt –
## nur wenn der vom Trupp stammt, wird es angerechnet. Reichweite: Radius + NEAR_MARGIN für Dinge (höchstens NEAR_MAX),
## Radius + PERSON_MARGIN für Tote ohne Schützen (eingestürzte Häuser, explodierende Wracks), BUILDING_REACH waagerecht um
## die Grundflächenmitte für Häuser (wie notoriety._on_building_collapsed: Ein Haus fällt Sekunden nach der Sprengung, und
## seine Mitte liegt bis zu einer halben Hausbreite von der getroffenen Fassade weg). Eine Explosion der Mission selbst
## (Aktion EXPLODE, note_script_blast) ist ein fremder Eintrag: Was sie zerstört, zahlt niemand – ihr eigenes
## explosion_caused erbt nie einen Eintrag des Trupps, und SCRIPT_GRACE lang überstimmt sie auch den letzten Schuss auf die
## Stelle (culprit_for) und einen Rammer (der Trupp hat das Ziel meist eben erst zerschossen, dann sprengt die Regie).
## Eine Explosion ohne Täter direkt an einem frischen WRACK-Eintrag des Trupps (CHAIN_GAP, aus _on_car_wrecked) ist dessen
## Folge (das Wrack des eben zerschossenen Wagens) und erbt ihn.
## Verletzte ohne Schützen (Splitter eines Wracks) werden nicht geschätzt – nur Tote.

signal penalized(kind: String, amount: int, total: int)

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const HqRadar = preload("res://scripts/world/hq_radar.gd")

const KINDS := ["civilian_killed", "civilian_hurt", "building", "property"]
## Verletzung derselben Person zählt höchstens so oft (Sekunden Missionsuhr)
const HURT_REPEAT := 5.0
## Kurzzeitgedächtnis: so lange (s) zählt eine Explosion / ein Feuerstoß als mögliche Ursache
const MEMORY_TIME := 8.0
const MEMORY_MAX := 48
## Reichweiten des Gedächtnisses (siehe Kopf)
const NEAR_MARGIN := 6.0
const NEAR_MAX := 25.0
const PERSON_MARGIN := 3.0
const BUILDING_REACH := 30.0
## Ein Wrack explodiert mit diesem Radius (combat._on_car_destroyed: _explode(pos, 5.0, …))
const WRECK_RADIUS := 5.0
## Ein eingestürztes Haus reißt in diesem Umkreis mit (Trümmer, Staub, Nachbarn – grob, die Hausgröße ist hier unbekannt)
const COLLAPSE_RADIUS := 12.0
## Flammenwerfer: Reichweite (weapon_stats "flamer" range 8) – was in dem Kegel Feuer fängt, brennt danach ab
const FLAME_RADIUS := 8.0
const FLAME_WEAPONS := ["flamer"]
## Zwei Einträge desselben Ursprungs (Feuerstoß auf Feuerstoß) so nah beieinander werden einer
const MERGE_DISTANCE := 1.5
## Explosion ohne Täter direkt an einem frischen Eintrag des Trupps: dessen Folge (Wrack-Explosion)
const CHAIN_GAP := 1.0
const CHAIN_DISTANCE := 2.5
## Sprengung der Regie (EXPLODE): so lange (s Missionsuhr) geht, was in ihrer Reichweite zerbricht, nicht auf den letzten
## Schuss dorthin (combat.PROPERTY_BLAME_MS 1,5 s) oder einen rammenden Agenten
const SCRIPT_GRACE := 1.5
## Art eines Gedächtnis-Eintrags ("kind"): "" = Explosion/Feuerstoß/Einsturz, sonst eine dieser beiden
const KIND_SCRIPT := "script"
const KIND_WRECK := "wreck"
## Ein Agent am Steuer rammt: Straßenmöbel bis so weit von seinem Wagen gehen auf sein Konto
const RAM_REACH := 6.0
## Ziel der Mission: so weit (waagerecht) darf der gemeldete Ort von der letzten Mitte des Objekts liegen
const TARGET_MATCH := 3.0
## Grund einer Zentrale: Strukturen bis so weit über ihre Grundfläche hinaus gehören zur Zentrale
const HQ_MARGIN := 2.0
## Fahrzeugtypen der Polizei (vehicle_builder.TYPES; der Knoten heißt "Car_<typ>_<n>", "Parked_<typ>_<n>", "Flyer_<typ>_<n>")
const OFFICIAL_CARS := ["police", "van"]
## Loser Müll (props.gd, Jolt-Körper) – fliegt bei jedem Feuergefecht herum, keine Sachbeschädigung
const TRASH_KINDS := ["crate", "bin", "bag"]

## Zähler je Art (siehe Kopf)
var totals := {"civilian_killed": 0, "civilian_hurt": 0, "building": 0, "property": 0}
## Credits je Fall (reward.penalties der Mission); 0 = diese Art kostet nichts (gezählt wird trotzdem – Statistik)
var rates := {}

var _runner                       # mission_runner.gd (Uhr, started/ended, Objekte, Daten)
var _main
var _agents := {}                 # Instanz-ID -> Agent (Wörterbuch: Array[Agent].has() meckert bei fremden Typen)
var _memory: Array[Dictionary] = []   # {"pos", "radius", "time", "squad", "kind"} – siehe Kopf
var _script_blast := {}           # {"pos", "time"}: angekündigte Sprengung der Regie, bis ihr explosion_caused kommt
## ANONYME EXPLOSION (combat.anonymous_blast, Nutzer 2026-10-19 zur ferngezündeten Remote Explosive: „das kann man nicht
## nachvolziehen wer das war“): Sie meldet sich ohne Täter (explosion_caused null, kein person_killed) – Notorität und Fahndung
## erfahren nichts, die STATISTIK schon: Die Bombe des Trupps bleibt sein Eintrag im Gedächtnis. {"pos", "time", "radius",
## "squad"}; gilt für jedes täterlose explosion_caused im selben Takt in ihrer Reichweite (Wrack der Autobombe, die Bombe selbst).
var _anon_blast := {}
var _hurt_at := {}                # Opfer-ID -> Missionszeit der zuletzt gezählten Verletzung
var _hurt_count := {}             # Opfer-ID -> gezählte Verletzungen (Rückbuchung beim Tod)
var _dead := {}                   # Opfer-ID -> true: Tod schon mit Schütze gemeldet (gezählt oder nicht)
var _counted := {}                # Opfer-ID -> true: Tod gezählt
var _excused := {}                # Opfer-ID -> true: Tod durch die Regie (KILL)
var _target_units := {}           # Kennungen der Figuren, deren Tod ein Ziel ist
var _target_objects: Array[String] = []   # Kennungen der Objekte, die das Skript zerstören lässt (siehe Kopf)
var _target_used := {}            # Objekt-Kennung -> true: hat sein eines Ereignis schon entschuldigt


func _init() -> void:
	name = "MissionPenalties"


## Anschließen. p_rates: reward.penalties der Mission ({Art: Credits je Fall}).
func setup(p_runner, p_main, p_rates: Dictionary) -> void:
	_runner = p_runner
	_main = p_main
	for kind: String in KINDS:
		rates[kind] = maxi(int(p_rates.get(kind, 0)), 0)
	var squad = _main.get("squad")
	if squad != null:
		for agent in squad.agents:
			_agents[agent.get_instance_id()] = agent
	_collect_targets(_runner.data)
	var combat = _main.get("combat")
	if combat != null:
		_link(combat, "person_hurt", _on_person_hurt)
		_link(combat, "person_killed", _on_person_killed)
		_link(combat, "explosion_caused", _on_explosion)
		_link(combat, "anonymous_blast", _on_anonymous_blast)
		_link(combat, "shots_fired", _on_shots_fired)
		var destruction = combat.get("destruction")
		if destruction != null:
			_link(destruction, "structure_destroyed", _on_structure_destroyed)
			var props = destruction.get("props")
			if props != null:
				_link(props, "prop_destroyed", _on_prop_destroyed)
	var traffic = _main.get("traffic")
	if traffic != null:
		_link(traffic, "car_wrecked", _on_car_wrecked)
		_link(traffic, "person_run_over", _on_person_run_over)
	var interiors = _main.get("interiors")
	if interiors != null:
		_link(interiors, "building_removed", _on_building_removed)
	# Tote OHNE Schützen (Wrack, Einsturz) meldet combat nicht – dafür am died jeder Figur hören, wie combat selbst
	var crowd = _main.get("crowd")
	if crowd != null:
		for person in crowd.pedestrians:
			_watch_person(person)
		_link(crowd, "spawned", _watch_person)


## Strafe in Credits bisher (Zähler mal Satz)
func total_credits() -> int:
	var sum := 0
	for kind: String in KINDS:
		sum += int(totals[kind]) * int(rates.get(kind, 0))
	return sum


## Satz einer Art (Credits je Fall)
func rate(kind: String) -> int:
	return int(rates.get(kind, 0))


## Aktion KILL: Diese Figur stirbt durch die Regie – ihr Tod geht nie aufs Konto des Trupps.
func excuse(person) -> void:
	if person != null and is_instance_valid(person):
		_excused[person.get_instance_id()] = true


## Aktion EXPLODE: Was diese Explosion zerstört, verursacht die Mission selbst (fremder Eintrag im Gedächtnis).
func note_script_blast(pos: Vector3, radius: float) -> void:
	_remember(pos, radius, false, KIND_SCRIPT)
	_script_blast = {"pos": pos, "time": _now()}


# ==============================================================================
#  PERSONEN
# ==============================================================================

func _on_person_hurt(shooter, victim) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_person_hurt(shooter, victim)
		return
	if not _counting() or _squad_agent(shooter) == null or not _is_civilian(victim):
		return
	_count_hurt(victim)


func _on_person_killed(shooter, victim) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_person_killed(shooter, victim)
		return
	if victim == null or not is_instance_valid(victim):
		return
	_dead[victim.get_instance_id()] = true   # auch fremde Schützen: dann schätzt _check_death nichts mehr
	if not _counting() or _squad_agent(shooter) == null or not _is_civilian(victim):
		return
	_count_kill(victim)


## Überfahren: traffic stößt direkt um (take_hit), combat meldet nichts. Am Steuer ein Agent -> sein Konto.
func _on_person_run_over(car, walker) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_person_run_over(car, walker)
		return
	if walker == null or not is_instance_valid(walker):
		return
	var driver = car.get("driver") if car != null else null
	var dead: bool = bool(walker.get("is_dead"))
	if dead:
		_dead[walker.get_instance_id()] = true
	if not _counting() or _squad_agent(driver) == null or not _is_civilian(walker):
		return
	if dead:
		_count_kill(walker)
	else:
		_count_hurt(walker)


func _watch_person(person) -> void:
	if person == null or not is_instance_valid(person) or not person.has_signal("died"):
		return
	var on_died := _on_died.bind(person)
	if not person.is_connected("died", on_died):
		person.connect("died", on_died)


## died kommt MITTEN im Schaden (take_hit), person_killed erst danach – also erst am Ende des Bildes nachsehen, ob schon
## ein Schütze gemeldet wurde.
func _on_died(person) -> void:
	if _counting():
		_check_death.call_deferred(person)


func _check_death(person) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_check_death(person)
		return
	if not _counting() or person == null or not is_instance_valid(person):
		return
	var id: int = person.get_instance_id()
	if _dead.has(id) or _counted.has(id) or _excused.has(id) or not _is_civilian(person):
		return
	var at: Vector3 = person.global_position
	if _blamed(at, PERSON_MARGIN, NEAR_MAX, false):
		_count_kill(person)


func _count_hurt(victim) -> void:
	var id: int = victim.get_instance_id()
	if _counted.has(id) or bool(victim.get("is_dead")):
		return
	var now := _now()
	if _hurt_at.has(id) and now - float(_hurt_at[id]) < HURT_REPEAT:
		return
	_hurt_at[id] = now
	_hurt_count[id] = int(_hurt_count.get(id, 0)) + 1
	_add("civilian_hurt")


## Tod zählen – seine Verletzungen vorher zurückbuchen (ein Tod nach Treffern ist nur ein Tod).
func _count_kill(victim) -> void:
	var id: int = victim.get_instance_id()
	if _counted.has(id) or _excused.has(id):
		return
	_counted[id] = true
	var hurts := int(_hurt_count.get(id, 0))
	if hurts > 0:
		totals["civilian_hurt"] = maxi(int(totals["civilian_hurt"]) - hurts, 0)
		_hurt_count.erase(id)
	_add("civilian_killed")


## Zivilist im Sinne des Strafgelds (siehe Kopf). Die Rolle steht am Fußgänger (Agenten haben keine).
func _is_civilian(victim) -> bool:
	if victim == null or not is_instance_valid(victim) or victim.has_method("set_disguised"):
		return false
	if victim.has_meta("mission_unit") and _target_units.has(str(victim.get_meta("mission_unit"))):
		return false
	if victim.has_meta("mission_team"):
		var team := str(victim.get_meta("mission_team"))
		if team == MissionData.TEAM_CIVILIAN:
			return true
		if team == MissionData.TEAM_HOSTILE:
			return false
	var role: Variant = victim.get("role")
	return role is String and Config.CIVIL_ROLES.has(role)


# ==============================================================================
#  DINGE
# ==============================================================================

func _on_explosion(shooter, pos: Vector3, radius: float) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_explosion(shooter, pos, radius)
		return
	if _take_script_blast(shooter, pos):
		return   # die eben angekündigte Sprengung der Regie: schon als ihr Eintrag gemerkt, erbt nie den Trupp
	var squad := _squad_agent(shooter) != null
	if not squad and (shooter == null or not is_instance_valid(shooter)):
		squad = _fresh_squad_entry(pos) or _anon_squad(pos)   # Wrack eines eben vom Trupp zerstörten Wagens / seine anonyme Bombe
	_remember(pos, radius, squad)


## combat.anonymous_blast (siehe _anon_blast): kommt VOR dem Schaden der Bombe – ein im selben Takt zerstörter Wagen
## (car_wrecked ohne last_attacker) findet so schon den Eintrag des Trupps.
func _on_anonymous_blast(bomb_owner, pos: Vector3, radius: float) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_anonymous_blast(bomb_owner, pos, radius)
		return
	var squad := _squad_agent(bomb_owner) != null
	_anon_blast = {"pos": pos, "time": _now(), "radius": radius, "squad": squad}
	_remember(pos, radius, squad)


## Gehört dieses täterlose explosion_caused zur anonymen Explosion desselben Takts (gleiche Missionszeit, in ihrer Reichweite)?
func _anon_squad(pos: Vector3) -> bool:
	if _anon_blast.is_empty() or not is_equal_approx(float(_anon_blast["time"]), _now()):
		return false
	return bool(_anon_blast["squad"]) and _flat(_anon_blast["pos"], pos) <= float(_anon_blast["radius"]) + NEAR_MARGIN


## Feuerstoß des Trupps: Was dort Feuer fängt, brennt später ohne Täter ab.
func _on_shots_fired(shooter, pos: Vector3) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_shots_fired(shooter, pos)
		return
	if _squad_agent(shooter) == null:
		return
	var weapon: Variant = shooter.get("weapon_name")
	if weapon is String and FLAME_WEAPONS.has(weapon):
		_remember(pos, FLAME_RADIUS, true)


func _on_car_wrecked(node: Node3D) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_car_wrecked(node)
		return
	if node == null or not is_instance_valid(node):
		return
	var pos := node.global_position
	var attacker = node.get_meta("last_attacker") if node.has_meta("last_attacker") else null
	var squad := false
	if attacker != null and is_instance_valid(attacker):
		squad = _squad_agent(attacker) != null
	else:
		squad = _blamed(pos, NEAR_MARGIN, NEAR_MAX, false)
	if not squad:
		return
	_remember(pos, WRECK_RADIUS, true, KIND_WRECK)   # das Wrack explodiert gleich ohne Täter (combat._on_car_destroyed)
	if not _counting() or _official_car(node):
		return
	_add("property")


func _on_prop_destroyed(pos: Vector3, kind: String) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_prop_destroyed(pos, kind)
		return
	if not _counting() or TRASH_KINDS.has(kind) or _excuse_target(pos):
		return
	if kind == HqRadar.KIND:
		return   # das HQ-Radar gehört der Fraktion, wie der Grund einer Zentrale (_on_structure_destroyed) – kein Strafgeld
	if _caused_here(pos):
		_add("property")


func _on_structure_destroyed(pos: Vector3) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_structure_destroyed(pos)
		return
	if not _counting() or _excuse_target(pos) or _on_hq_ground(pos):
		return
	if _caused_here(pos):
		_add("property")


func _on_building_removed(body: Node3D) -> void:
	if net_mode != "":   # Multiplayer Stufe 4 (2026-11-18): Täter je Spieler, siehe Dateiende
		_net_on_building_removed(body)
		return
	if not _counting() or body == null or not is_instance_valid(body):
		return
	var pos := body.global_position
	if not _blamed(pos, 0.0, BUILDING_REACH, true):
		return
	_remember(pos, COLLAPSE_RADIUS, true)   # ein Einsturz reißt Nachbarn mit – die gehen ebenso aufs Konto
	if _is_hq_body(body):
		return
	_add("building")


## Ein Ding ist ohne Täter im Signal zerstört: erst der letzte Schuss darauf (combat.culprit_for), dann ein rammender
## Agent am Steuer, dann das Gedächtnis. Ist der jüngste Eintrag hier eine eben gezündete Sprengung der Regie
## (SCRIPT_GRACE), zahlt niemand – auch wenn der Trupp gerade auf das Ziel daneben geschossen hat.
func _caused_here(pos: Vector3) -> bool:
	var last := _youngest(pos, NEAR_MARGIN, NEAR_MAX, false)
	if str(last.get("kind", "")) == KIND_SCRIPT and _now() - float(last["time"]) <= SCRIPT_GRACE:
		return false
	var combat = _main.get("combat")
	if combat != null and combat.has_method("culprit_for"):
		var shooter = combat.culprit_for(pos)
		if shooter != null and is_instance_valid(shooter):
			return _squad_agent(shooter) != null
	if _rammed(pos):
		return true
	return _blamed(pos, NEAR_MARGIN, NEAR_MAX, false)


## Fährt ein Agent gerade einen Wagen direkt neben pos? (presence_point: im Wagen = am Wagen)
func _rammed(pos: Vector3) -> bool:
	for agent in _agents.values():
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		var car = agent.get("in_vehicle")
		if car == null or car.get("driver") != agent:
			continue
		var at: Vector3 = agent.presence_point()
		if _flat(at, pos) <= RAM_REACH:
			return true
	return false


## Polizeiwagen / Polizeitransporter? Der Typ steht im Knotennamen (traffic.gd, siehe OFFICIAL_CARS).
static func _official_car(node: Node3D) -> bool:
	for part: String in str(node.name).split("_"):
		if OFFICIAL_CARS.has(part.to_lower()):
			return true
	return false


# ==============================================================================
#  ZIELE UND ZENTRALEN
# ==============================================================================

## Ziele der Mission einmal aus den Daten: Objekte aus DESTROYED/DAMAGED (Ziele, Niederlagen, Regeln) und DESTROY-Aktionen,
## Figuren aus DEAD in den Zielen (nicht verneint).
func _collect_targets(data: Dictionary) -> void:
	var conditions: Array = []
	var goals: Variant = data.get("objectives", [])
	for goal: Variant in (goals if goals is Array else []):
		if not (goal is Dictionary):
			continue
		var when: Variant = (goal as Dictionary).get("when", [])
		for cond: Variant in (when if when is Array else []):
			if cond is Dictionary:
				conditions.append(cond)
				if str((cond as Dictionary).get("if", "")) == MissionData.COND_DEAD \
						and not bool((cond as Dictionary).get("not", false)):
					_target_units[str((cond as Dictionary).get("unit", ""))] = true
	var fails: Variant = data.get("fail", [])
	for cond: Variant in (fails if fails is Array else []):
		if cond is Dictionary:
			conditions.append(cond)
	var rules: Variant = data.get("rules", [])
	for rule: Variant in (rules if rules is Array else []):
		if not (rule is Dictionary):
			continue
		var when: Variant = (rule as Dictionary).get("when", [])
		for cond: Variant in (when if when is Array else []):
			if cond is Dictionary:
				conditions.append(cond)
		var actions: Variant = (rule as Dictionary).get("do", [])
		for action: Variant in (actions if actions is Array else []):
			if action is Dictionary and str((action as Dictionary).get("do", "")) == MissionData.ACT_DESTROY:
				var ids: Variant = (action as Dictionary).get("objects", [])
				for id: Variant in (ids if ids is Array else []):
					_add_target(str(id))
	for cond: Dictionary in conditions:
		var kind := str(cond.get("if", ""))
		if kind == MissionData.COND_DESTROYED or kind == MissionData.COND_DAMAGED:
			_add_target(str(cond.get("object", "")))


func _add_target(id: String) -> void:
	if id != "" and not _target_objects.has(id):
		_target_objects.append(id)


## Ist das gemeldete Ding ein Ziel der Mission, das gerade zerstört ist? Dann entschuldigt es dieses eine Ereignis.
func _excuse_target(pos: Vector3) -> bool:
	if _target_objects.is_empty():
		return false
	var objects = _runner.get("objects")
	if objects == null:
		return false
	for id: String in _target_objects:
		if _target_used.has(id) or not objects.has_object(id) or not objects.is_destroyed(id):
			continue
		var at: Vector3 = objects.position_of(id)
		if _flat(at, pos) <= TARGET_MATCH:
			_target_used[id] = true
			return true
	return false


## Körper einer Zentrale (Polizeizentrale, Tempel, Kaserne, Versteck, fremdes Syndikat)?
func _is_hq_body(body: Node3D) -> bool:
	var squads = _main.get("faction_squads")
	if squads == null:
		return false
	var landmarks: Variant = squads.get("landmark_bodies")
	if landmarks is Dictionary and (landmarks as Dictionary).values().has(body):
		return true
	for hq in squads.headquarters:
		var entry = hq.entry
		if entry != null and entry.body == body:
			return true
	return false


## Liegt pos auf der Grundfläche einer Zentrale (plus HQ_MARGIN)? Strukturen dort (Mauern, Teile eines Wahrzeichens)
## gehören der Fraktion, nicht Zivilisten.
func _on_hq_ground(pos: Vector3) -> bool:
	var squads = _main.get("faction_squads")
	if squads == null:
		return false
	for hq in squads.headquarters:
		var entry = hq.entry
		if entry == null or entry.body == null or not is_instance_valid(entry.body):
			continue
		var center: Vector3 = entry.body.global_position
		var size: Vector3 = entry.size
		if absf(pos.x - center.x) <= size.x / 2.0 + HQ_MARGIN and absf(pos.z - center.z) <= size.z / 2.0 + HQ_MARGIN:
			return true
	return false


# ==============================================================================
#  GEDÄCHTNIS UND HILFEN
# ==============================================================================

## Eintrag ins Kurzzeitgedächtnis. Derselbe Ursprung an fast derselben Stelle (Feuerstoß auf Feuerstoß) frischt nur auf.
## kind: "" oder KIND_SCRIPT / KIND_WRECK – Einträge verschiedener Art verschmelzen nie (die Art ginge sonst verloren).
func _remember(pos: Vector3, radius: float, squad: bool, kind := "") -> void:
	var now := _now()
	for i in range(_memory.size() - 1, -1, -1):
		if now - float(_memory[i]["time"]) > MEMORY_TIME:
			_memory.remove_at(i)
	for entry: Dictionary in _memory:
		if bool(entry["squad"]) == squad and str(entry.get("kind", "")) == kind \
				and is_equal_approx(float(entry["radius"]), radius) \
				and (entry["pos"] as Vector3).distance_to(pos) <= MERGE_DISTANCE:
			entry["time"] = now
			entry["pos"] = pos
			return
	_memory.append({"pos": pos, "radius": maxf(radius, 0.0), "time": now, "squad": squad, "kind": kind})
	while _memory.size() > MEMORY_MAX:
		_memory.pop_front()


## Wem gehört ein Ereignis ohne Täter bei pos? Dem jüngsten Eintrag in Reichweite (siehe Kopf) – true, wenn er vom Trupp ist.
## building: Reichweite cap waagerecht um die Grundflächenmitte, sonst Radius + margin (höchstens cap).
func _blamed(pos: Vector3, margin: float, cap: float, building: bool) -> bool:
	var entry := _youngest(pos, margin, cap, building)
	return not entry.is_empty() and bool(entry["squad"])


## Jüngster Eintrag in Reichweite von pos (bei gleicher Zeit der spätere), {} = keiner. Reichweite wie _blamed.
func _youngest(pos: Vector3, margin: float, cap: float, building: bool) -> Dictionary:
	var now := _now()
	var best_time := -INF
	var best := {}
	for entry: Dictionary in _memory:
		var time := float(entry["time"])
		if now - time > MEMORY_TIME or time < best_time:
			continue
		var reach := cap if building else minf(float(entry["radius"]) + margin, cap)
		if _flat(entry["pos"], pos) > reach:
			continue
		best_time = time
		best = entry
	return best


## Gibt es einen frischen WRACK-Eintrag des Trupps genau hier (die Wrack-Explosion folgt im selben Bild auf car_wrecked)?
## Nur Wracks: Sonst erbte z. B. ein Wagen, den die Sprengung der Regie neben dem eben beschossenen Ziel zerlegt, mit seiner
## Wrack-Explosion die Rakete des Trupps.
func _fresh_squad_entry(pos: Vector3) -> bool:
	var now := _now()
	for entry: Dictionary in _memory:
		if bool(entry["squad"]) and str(entry.get("kind", "")) == KIND_WRECK \
				and now - float(entry["time"]) <= CHAIN_GAP and _flat(entry["pos"], pos) <= CHAIN_DISTANCE:
			return true
	return false


## Ist diese Explosion die eben angekündigte Sprengung der Regie (note_script_blast: ohne Täter, gleiche Stelle, gleicher
## Takt)? Die Ankündigung gilt genau einmal: combat._explode meldet explosion_caused als Erstes, gleich nach ihr.
func _take_script_blast(shooter, pos: Vector3) -> bool:
	if _script_blast.is_empty():
		return false
	var mark := _script_blast
	_script_blast = {}
	return shooter == null and is_equal_approx(float(mark["time"]), _now()) \
			and (mark["pos"] as Vector3).distance_to(pos) <= 0.1


## Agent des Trupps, auf dessen Konto node geht: der Agent selbst oder der, dem ein Bekehrter folgt. null = niemand.
func _squad_agent(node):
	if node == null or not is_instance_valid(node):
		return null
	if _agents.has(node.get_instance_id()):
		return node
	var leader: Variant = node.get("persuaded_by")
	if leader != null and is_instance_valid(leader) and _agents.has((leader as Object).get_instance_id()):
		return leader
	return null


## Gezählt wird nur in der laufenden Mission (nach begin, vor dem Ende)
func _counting() -> bool:
	return _runner != null and bool(_runner.started) and not bool(_runner.ended)


func _add(kind: String) -> void:
	totals[kind] = int(totals[kind]) + 1
	var amount := int(rates.get(kind, 0))
	if amount > 0:
		penalized.emit(kind, amount, total_credits())


## Missionsuhr (steht in der Pause) – Gedächtnis und Verletzungstakt laufen mit dem Spiel, nicht mit der Wanduhr
func _now() -> float:
	if _runner != null:
		return float(_runner.clock)
	return Time.get_ticks_msec() / 1000.0


static func _link(source: Object, signal_name: String, target: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, target):
		source.connect(signal_name, target)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ==============================================================================
#  MEHRSPIELER: STRAFGELD JE SPIELER (Multiplayer Stufe 4, 2026-11-18 – VERTRAG mp4 5.5)
# ==============================================================================
## Mit net_mode ("coop"/"versus", setzt der Runner; ohne ihn erkennt _ready die Netzpartie an main.net_game) laufen die Haken
## oben über die _net_*-Fassungen hier: TÄTER → SPIELER (Agent → owner_player, Gefolgsmann → Besitzer seines persuaded_by –
## _agents kennt dann die Agenten ALLER Trupps), Gedächtnis-Einträge tragen "player" (0 = niemand) statt nur "squad", gezählt
## wird je Spieler (_net_totals). totals/total_credits() sind dann die des LOKALEN Spielers (der Host ist Spieler 1),
## penalized nur für ihn; ein Mitspieler bekommt {"k": "pen", "kind", "amount", "total"} über den Partie-Kanal und zeigt es mit
## net_show. Beim Mitspieler (main.net_client) zählt diese Datei NIE selbst – die Welt rechnet der Host.
## Einzelspieler: net_mode bleibt "" – jeder Haken nimmt seinen alten Weg, totals/total_credits wörtlich wie bisher.

const Squads = preload("res://scripts/net/squads.gd")   # ohnehin geladen (squad.gd) – kein neues Skript im Einzelspieler
## Name der Netz-Sitzung unter /root (net_session.NODE_NAME)
const NET_NODE_NAME := "NetSession"
const NET_PEN := "pen"

## "" = Einzelspieler; "coop"/"versus" = Mehrspieler (der Runner setzt es, siehe Kopf dieses Abschnitts)
var net_mode := "":
	set(value):
		net_mode = value
		if value != "":
			_net_ready = false
			call_deferred("_net_link")

var _net_totals := {}             # Spieler -> {Art: Zähler}
var _net_hurt := {}               # Opfer-ID -> {Spieler: gezählte Verletzungen} (Rückbuchung beim Tod durch denselben Spieler)
var _net_client := false          # Mitspieler-Rechner: nie selbst zählen
var _net_local := 1               # lokaler Spieler (Squads.LOCAL_PLAYER)
var _net_ready := false           # Rolle/Spieler gelesen (sobald main bekannt ist)
var _net_seen := -1               # Größe von Squads.all_agents() beim letzten Einsammeln


## Netzpartie ohne gesetztes net_mode (Runner noch ohne Haken): an main.net_game erkennen. Einzelspieler: ein Vergleich, sonst nichts.
func _ready() -> void:
	if net_mode != "":
		return
	var runner := get_parent()
	var m: Variant = runner.get("main") if runner != null else null
	if not (m is Node) or not is_instance_valid(m) or (m as Node).get("net_game") != true:
		return
	var mode: Variant = (m as Node).get("net_mode")
	net_mode = str(mode) if mode is String and str(mode) != "" else "coop"


## Zähler eines Spielers (Kopie, alle KINDS; im Einzelspieler immer 0 – dort gilt totals)
func totals_of(player: int) -> Dictionary:
	var out := {}
	for kind: String in KINDS:
		out[kind] = 0
	if net_mode == "":
		return out
	var t: Variant = _net_totals.get(player)
	if t is Dictionary:
		for kind: String in KINDS:
			out[kind] = int((t as Dictionary).get(kind, 0))
	return out


## Strafe eines Spielers in Credits (Zähler mal Satz; im Einzelspieler 0 – dort gilt total_credits)
func total_credits_of(player: int) -> int:
	var t := totals_of(player)
	var sum := 0
	for kind: String in KINDS:
		sum += int(t[kind]) * int(rates.get(kind, 0))
	return sum


## Mitspieler: Strafe vom Host ({"k": "pen"}) anzeigen – zählt sie lokal mit und meldet penalized wie beim Host
func net_show(kind: String, amount: int, total: int) -> void:
	_net_local = Squads.LOCAL_PLAYER
	if KINDS.has(kind):
		totals[kind] = int(totals[kind]) + 1
		var t := _net_totals_of(_net_local)
		t[kind] = int(t[kind]) + 1
	penalized.emit(kind, amount, total)


# --- Rolle, Agenten, Kanal -------------------------------------------------------

## Rolle und Spieler lesen (sobald main bekannt ist) und die Agenten ALLER Trupps einsammeln (neu, wenn sich die Zahl ändert)
func _net_prepare() -> void:
	if not _net_ready:
		var m: Variant = _net_main()
		if m != null:
			_net_client = (m as Node).get("net_client") == true
			_net_local = Squads.LOCAL_PLAYER
			_net_ready = true
	var all: Array = Squads.all_agents()
	if all.size() == _net_seen:
		return
	_net_seen = all.size()
	for agent in all:
		if agent != null and is_instance_valid(agent):
			_agents[agent.get_instance_id()] = agent


func _net_main() -> Variant:
	if _main != null and is_instance_valid(_main):
		return _main
	var runner := get_parent()
	var m: Variant = runner.get("main") if runner != null else null
	return m if m is Node and is_instance_valid(m) else null


func _net_session() -> Node:
	var m: Variant = _net_main()
	if m != null and (m as Node).has_method("net_session"):
		var n: Variant = (m as Node).call("net_session")
		return n as Node if n is Node and is_instance_valid(n) else null
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(NET_NODE_NAME)


## Mitspieler: auf die Strafen des Hosts hören (Partie-Kanal match_message, Art "pen")
func _net_link() -> void:
	_net_prepare()
	if not _net_client:
		return
	var net := _net_session()
	if net != null and net.has_signal("match_message") and not net.is_connected("match_message", _net_on_match):
		net.connect("match_message", _net_on_match)


func _net_on_match(d: Dictionary) -> void:
	if str(d.get("k", "")) != NET_PEN:
		return
	net_show(str(d.get("kind", "")), _net_int(d.get("amount")), _net_int(d.get("total")))


## Gezählt wird nur beim Host, in der laufenden Mission
func _net_counting() -> bool:
	_net_prepare()
	return not _net_client and _counting()


## Spieler, auf dessen Konto node geht: Agent → owner_player, Gefolgsmann → Besitzer seines persuaded_by; 0 = niemand
func _net_player(node) -> int:
	var agent = _squad_agent(node)
	if agent == null:
		return 0
	var owner: Variant = (agent as Object).get("owner_player")
	return maxi(int(owner), 1) if owner is int else 1


func _net_totals_of(player: int) -> Dictionary:
	var t: Variant = _net_totals.get(player)
	if t is Dictionary:
		return t
	var fresh := {}
	for kind: String in KINDS:
		fresh[kind] = 0
	_net_totals[player] = fresh
	return fresh


## Ein Fall für player: Zähler je Spieler (und totals, wenn er der lokale ist); kostet die Art etwas, penalized beim lokalen
## Spieler bzw. "pen" an den Mitspieler
func _net_add(kind: String, player: int) -> void:
	if player <= 0:
		return
	var t := _net_totals_of(player)
	t[kind] = int(t[kind]) + 1
	if player == _net_local:
		totals[kind] = int(totals[kind]) + 1
	var amount := int(rates.get(kind, 0))
	if amount <= 0:
		return
	var total := total_credits_of(player)
	if player == _net_local:
		penalized.emit(kind, amount, total)
		return
	var net := _net_session()
	if net != null and net.has_method("send_match"):
		net.call("send_match", player, {"k": NET_PEN, "kind": kind, "amount": amount, "total": total})


static func _net_int(v: Variant) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	return 0


# --- Personen ------------------------------------------------------------------

func _net_on_person_hurt(shooter, victim) -> void:
	if not _net_counting():
		return
	var player := _net_player(shooter)
	if player == 0 or not _is_civilian(victim):
		return
	_net_count_hurt(victim, player)


func _net_on_person_killed(shooter, victim) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	_dead[victim.get_instance_id()] = true
	if not _net_counting():
		return
	var player := _net_player(shooter)
	if player == 0 or not _is_civilian(victim):
		return
	_net_count_kill(victim, player)


func _net_on_person_run_over(car, walker) -> void:
	if walker == null or not is_instance_valid(walker):
		return
	var driver = car.get("driver") if car != null else null
	var dead: bool = bool(walker.get("is_dead"))
	if dead:
		_dead[walker.get_instance_id()] = true
	if not _net_counting():
		return
	var player := _net_player(driver)
	if player == 0 or not _is_civilian(walker):
		return
	if dead:
		_net_count_kill(walker, player)
	else:
		_net_count_hurt(walker, player)


func _net_check_death(person) -> void:
	if not _net_counting() or person == null or not is_instance_valid(person):
		return
	var id: int = person.get_instance_id()
	if _dead.has(id) or _counted.has(id) or _excused.has(id) or not _is_civilian(person):
		return
	var player := _net_blamed(person.global_position, PERSON_MARGIN, NEAR_MAX, false)
	if player > 0:
		_net_count_kill(person, player)


func _net_count_hurt(victim, player: int) -> void:
	var id: int = victim.get_instance_id()
	if _counted.has(id) or bool(victim.get("is_dead")):
		return
	var now := _now()
	if _hurt_at.has(id) and now - float(_hurt_at[id]) < HURT_REPEAT:
		return
	_hurt_at[id] = now
	var by: Dictionary = _net_hurt.get(id, {})
	by[player] = int(by.get(player, 0)) + 1
	_net_hurt[id] = by
	_net_add("civilian_hurt", player)


## Tod zählen – die Verletzungen DESSELBEN Spielers vorher zurückbuchen (sein Tod nach Treffern ist nur ein Tod; was ein anderer
## Spieler dem Opfer vorher antat, bleibt bei dem)
func _net_count_kill(victim, player: int) -> void:
	var id: int = victim.get_instance_id()
	if _counted.has(id) or _excused.has(id):
		return
	_counted[id] = true
	var by: Variant = _net_hurt.get(id)
	if by is Dictionary and int((by as Dictionary).get(player, 0)) > 0:
		var hurts := int((by as Dictionary)[player])
		var t := _net_totals_of(player)
		t["civilian_hurt"] = maxi(int(t["civilian_hurt"]) - hurts, 0)
		if player == _net_local:
			totals["civilian_hurt"] = maxi(int(totals["civilian_hurt"]) - hurts, 0)
	_net_hurt.erase(id)
	_net_add("civilian_killed", player)


# --- Dinge ---------------------------------------------------------------------

func _net_on_explosion(shooter, pos: Vector3, radius: float) -> void:
	if not _net_counting_world():
		return
	if _take_script_blast(shooter, pos):
		return
	var player := _net_player(shooter)
	if player == 0 and (shooter == null or not is_instance_valid(shooter)):
		player = _net_fresh_entry(pos)
		if player == 0:
			player = _net_anon(pos)
	_net_remember(pos, radius, player)


func _net_on_anonymous_blast(bomb_owner, pos: Vector3, radius: float) -> void:
	if not _net_counting_world():
		return
	var player := _net_player(bomb_owner)
	_anon_blast = {"pos": pos, "time": _now(), "radius": radius, "squad": player > 0, "player": player}
	_net_remember(pos, radius, player)


func _net_anon(pos: Vector3) -> int:
	if _anon_blast.is_empty() or not is_equal_approx(float(_anon_blast["time"]), _now()):
		return 0
	if _flat(_anon_blast["pos"], pos) > float(_anon_blast["radius"]) + NEAR_MARGIN:
		return 0
	return int(_anon_blast.get("player", 0))


func _net_on_shots_fired(shooter, pos: Vector3) -> void:
	if not _net_counting_world():
		return
	var player := _net_player(shooter)
	if player == 0:
		return
	var weapon: Variant = shooter.get("weapon_name")
	if weapon is String and FLAME_WEAPONS.has(weapon):
		_net_remember(pos, FLAME_RADIUS, player)


func _net_on_car_wrecked(node: Node3D) -> void:
	if not _net_counting_world() or node == null or not is_instance_valid(node):
		return
	var pos := node.global_position
	var attacker = node.get_meta("last_attacker") if node.has_meta("last_attacker") else null
	var player := 0
	if attacker != null and is_instance_valid(attacker):
		player = _net_player(attacker)
	else:
		player = _net_blamed(pos, NEAR_MARGIN, NEAR_MAX, false)
	if player == 0:
		return
	_net_remember(pos, WRECK_RADIUS, player, KIND_WRECK)
	if not _counting() or _official_car(node):
		return
	_net_add("property", player)


func _net_on_prop_destroyed(pos: Vector3, kind: String) -> void:
	if not _net_counting() or TRASH_KINDS.has(kind) or _excuse_target(pos):
		return
	if kind == HqRadar.KIND:
		return
	var player := _net_caused_here(pos)
	if player > 0:
		_net_add("property", player)


func _net_on_structure_destroyed(pos: Vector3) -> void:
	if not _net_counting() or _excuse_target(pos) or _on_hq_ground(pos):
		return
	var player := _net_caused_here(pos)
	if player > 0:
		_net_add("property", player)


func _net_on_building_removed(body: Node3D) -> void:
	if not _net_counting() or body == null or not is_instance_valid(body):
		return
	var pos := body.global_position
	var player := _net_blamed(pos, 0.0, BUILDING_REACH, true)
	if player == 0:
		return
	_net_remember(pos, COLLAPSE_RADIUS, player)
	if _is_hq_body(body):
		return
	_net_add("building", player)


## Gedächtnis führt der Host auch vor begin() (wie der Einzelspieler) – nur der Mitspieler nie
func _net_counting_world() -> bool:
	_net_prepare()
	return not _net_client


## _caused_here je Spieler: letzter Schuss auf die Stelle, rammender Agent, Gedächtnis – 0 = niemand bzw. Sprengung der Regie
func _net_caused_here(pos: Vector3) -> int:
	var last := _youngest(pos, NEAR_MARGIN, NEAR_MAX, false)
	if str(last.get("kind", "")) == KIND_SCRIPT and _now() - float(last["time"]) <= SCRIPT_GRACE:
		return 0
	var combat = _main.get("combat") if _main != null else null
	if combat != null and combat.has_method("culprit_for"):
		var shooter = combat.culprit_for(pos)
		if shooter != null and is_instance_valid(shooter):
			return _net_player(shooter)
	var rammer := _net_rammed(pos)
	if rammer > 0:
		return rammer
	return _net_blamed(pos, NEAR_MARGIN, NEAR_MAX, false)


func _net_rammed(pos: Vector3) -> int:
	for agent in _agents.values():
		if not is_instance_valid(agent) or not agent.is_alive():
			continue
		var car = agent.get("in_vehicle")
		if car == null or car.get("driver") != agent:
			continue
		var at: Vector3 = agent.presence_point()
		if _flat(at, pos) <= RAM_REACH:
			return _net_player(agent)
	return 0


## _blamed je Spieler: Spieler des jüngsten Eintrags in Reichweite (0 = keiner oder fremd – auch Einträge ohne "player")
func _net_blamed(pos: Vector3, margin: float, cap: float, building: bool) -> int:
	var entry := _youngest(pos, margin, cap, building)
	if entry.is_empty() or not bool(entry["squad"]):
		return 0
	return int(entry.get("player", 0))


func _net_fresh_entry(pos: Vector3) -> int:
	var now := _now()
	for entry: Dictionary in _memory:
		if bool(entry["squad"]) and str(entry.get("kind", "")) == KIND_WRECK \
				and now - float(entry["time"]) <= CHAIN_GAP and _flat(entry["pos"], pos) <= CHAIN_DISTANCE:
			return int(entry.get("player", 0))
	return 0


## _remember mit Spieler: Einträge verschmelzen nur bei gleichem Spieler und gleicher Art
func _net_remember(pos: Vector3, radius: float, player: int, kind := "") -> void:
	var now := _now()
	for i in range(_memory.size() - 1, -1, -1):
		if now - float(_memory[i]["time"]) > MEMORY_TIME:
			_memory.remove_at(i)
	for entry: Dictionary in _memory:
		if int(entry.get("player", 0)) == player and bool(entry["squad"]) == (player > 0) \
				and str(entry.get("kind", "")) == kind and is_equal_approx(float(entry["radius"]), radius) \
				and (entry["pos"] as Vector3).distance_to(pos) <= MERGE_DISTANCE:
			entry["time"] = now
			entry["pos"] = pos
			return
	_memory.append({"pos": pos, "radius": maxf(radius, 0.0), "time": now, "squad": player > 0, "kind": kind, "player": player})
	while _memory.size() > MEMORY_MAX:
		_memory.pop_front()
