extends Node
## break_roles.gd – WER MACHT PAUSE, und wie übernimmt seine Rolle ihn danach wieder.
##
## Nutzer 2026-10-13: „Wissenschaftler müssen gehen aus dem Lab und essen in der Noodle Bar und kehren wieder ins Labor.“ und
## gleich danach: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“
##
## ARBEITSTEILUNG: breaks.gd (Planer) entscheidet WANN (gestaffelt, Gruppenanteile, nie im Alarm), WOHIN (Noodle Bar, Automat,
## Zigarette vor der Tür) und führt die Figur hin und zurück – samt der Merker, die es dafür setzt (controlled, hold_still,
## facing_override, post_sway, speed_factor; zurück gibt es nur, was noch sein Wert ist). Hier und in den Rollendateien steht
## nur, WER sich anmeldet und was seine Rolle dazu sagt:
##   can_leave(person) -> bool   darf er JETZT gehen (zusätzlich zu breaks.is_alert) – etwa nicht während einer OP im Labor,
##   alert(person) -> bool       muss eine laufende Pause abbrechen (Rollen-Alarm, etwa: die Zentrale rückt aus),
##   detach(person)              die Rolle lässt ihn los (Posten, Runde, Arbeit am Platz ruhen; ihr Zustand bleibt stehen),
##   resume(person)              die Rolle übernimmt wieder – aus genau dem gemerkten Zustand.
## Diese Datei meldet selbst an, was keinem anderen System gehört: Passanten, Polizei zu Fuß und Hostessen (über crowd.spawned).
## Laborpersonal, Bewohner und Gewimmel (floor_life, floor_crowd), Wachen der Zentralen (faction_squads), Posten auf Sims und
## Dach (lookouts), Missionsfiguren (mission_runner) und Wartungstechniker (power_maintenance) melden sich in ihren Dateien über
## register() bzw. register_in_place() an. Wer nicht laufen kann (Posten auf Sims und Dach), raucht an seinem Platz ("stay").
##
## SCHWACHE KOPPLUNG: breaks.gd entsteht in einem eigenen Arbeitsgang und wird zur LAUFZEIT geladen (ResourceLoader.exists +
## load, wie cyber_labs mit power_grid) – fehlt es, macht eben niemand Pause, und keine Rolle bricht. Alle Rollendateien fragen
## über die Fassade dieser Datei (on_break, activity_of, …), nie direkt bei breaks.gd.
##
## NIE ANGEMELDET: die Agenten des Spielers (auch als Klon), ihr Gefolge (persuaded_by, Gruppe "followers"), Tote, Maschinen
## (Spinnen und Drohnen sind keine Fußgänger und laufen nicht über crowd.spawned). Vorschau-Leute (Meta "peek") lehnt breaks.gd
## selbst ab; floor_life meldet sie an, sobald ein Agent das Haus betritt und sie gewöhnliche Bewohner werden.

const Config = preload("res://scripts/config.gd")

const BREAKS_PATH := "res://scripts/world/breaks.gd"
## Stadtleben (city_life.gd, Knoten unter main): Wer dort gerade eine Besorgung mit Bindung hat (Tür, Kiosk, Gruppe, Wagen),
## geht nicht in die Pause (_street_ok). Per Knotenname – city_life lädt main zur Laufzeit.
const CITY_LIFE_NODE := "CityLife"

static var _instance: Node = null
static var _breaks: Script = null
static var _breaks_tried := false

var _main = null
var _crowd = null
var _groups := {}       # Gruppe -> Array der angemeldeten Figuren (für die Zählung „1 AT LUNCH · 1 ON BREAK“)


func _init() -> void:
	name = "BreakRoles"
	_instance = self


## main.gd ruft das nach dem Stadtbau. Passanten entstehen erst, wenn die Navigation steht (crowd._physics_process) – die
## Verbindung steht dann längst.
func setup(main) -> void:
	_main = main
	_crowd = main.get("crowd") if main != null else null
	if _crowd != null and _crowd.has_signal("spawned"):
		# deferred: crowd_spawner sendet aus spawn_unit/_spawn, BEVOR der Aufrufer Metas wie no_respawn, home oder lab_staff
		# setzt (floor_crowd setzt no_respawn vorher, faction_squads Metas danach) – erst am Ende des Bildes steht fest, wer er ist
		_crowd.spawned.connect(_on_spawned, CONNECT_DEFERRED)
		# Wer schon steht (der Aufbau lässt zwischen seinen Stufen Bilder durchlaufen – stand die Navigation da schon, kam der
		# Startspawn vor dieser Verbindung), wird nachgemeldet
		var known: Array = _crowd.get("pedestrians") if _crowd.get("pedestrians") != null else []
		for person in known:
			_on_spawned.call_deferred(person)


func _exit_tree() -> void:
	_groups.clear()
	if _instance == self:
		_instance = null


# ==============================================================================
#  FASSADE (statisch – sicher vor dem Stadtbau, im Editor und ohne breaks.gd)
# ==============================================================================

static func instance() -> Node:
	if _instance != null and is_instance_valid(_instance) and _instance.is_inside_tree():
		return _instance
	return null


## breaks.gd, falls vorhanden UND für diese Szene angelegt (main.gd) – sonst null
static func breaks() -> Script:
	if _breaks == null and not _breaks_tried:
		_breaks_tried = true
		if ResourceLoader.exists(BREAKS_PATH):
			_breaks = load(BREAKS_PATH) as Script
	if _breaks == null:
		return null
	return _breaks if _breaks.call("instance") != null else null


## Anmelden. Vertrag von breaks.gd: kind, opts "group", "cap", "home", "facing", "entry", "floor", "activities", "can_leave",
## "detach", "resume"; dazu "key" (fester Zeitplan über Besuche hinweg), "alert" (Rollen-Alarm während der Pause), "stay" (am
## Platz rauchen) und "return" = false für Leute ohne festen Platz, die nach der Pause einfach weitergehen.
static func register(person: Node3D, kind: String, opts := {}) -> void:
	if not eligible(person):
		return
	var k := breaks()
	if k == null:
		return
	var me = instance()
	if me != null:
		me._note_group(person, String(opts.get("group", "")))
	k.call("register", person, kind, opts)


## PAUSE AM PLATZ: Posten, die nicht weg können (Sims, Dach, Missionsposten ohne Boden) – sie rauchen, wo sie stehen. Jeder
## Posten seine eigene Gruppe oder eine gemeinsame mit cap.
static func register_in_place(person: Node3D, kind: String, group: String, key: String, can_leave: Callable, cap := 1.0) -> void:
	register(person, kind, {
		"stay": true,
		"activities": ["smoke"],
		"group": group,
		"cap": cap,
		"key": key,
		"can_leave": can_leave,
	})


static func unregister(person) -> void:
	if person == null:
		return
	var k := breaks()
	if k != null:
		k.call("unregister", person)


## Ist er gerade in der Pause (auf dem Weg, dort, auf dem Rückweg, ungesehen)? Billig – Rollen fragen das je Takt.
static func on_break(person) -> bool:
	if person == null or not is_instance_valid(person):
		return false
	var k := breaks()
	return k != null and bool(k.call("on_break", person))


## "lunch", "snack", "smoke" – "" ohne Pause
static func activity_of(person) -> String:
	if person == null or not is_instance_valid(person):
		return ""
	var k := breaks()
	return String(k.call("activity_of", person)) if k != null else ""


## Geschätzte Sekunden, bis er zurück ist (<= 0: unbekannt oder keine Pause)
static func seconds_left(person) -> float:
	if person == null or not is_instance_valid(person):
		return 0.0
	var k := breaks()
	return float(k.call("seconds_left", person)) if k != null else 0.0


## Wie viele aus dieser Gruppe sind gerade weg (vom Gehen bis zum Zurück)?
static func away_in(group: String) -> int:
	var k := breaks()
	return int(k.call("away_in", group)) if k != null else 0


## Abwesende einer Gruppe nach Art: {"lunch": n, "other": m} – für „NEEDS 2 SCIENTISTS (1 HERE · 1 AT LUNCH)“ (cyber_labs).
## Gezählt über die Anmeldungen der Gruppe, die hier vorbeikamen; wen breaks.gd darüber hinaus als weg zählt (Rest einer
## aufgeräumten Pause, die Figur steht gerade nicht in der Welt), war beim Essen – das ist der Grund für den Rest.
static func away_by_activity(group: String) -> Dictionary:
	var out := {"lunch": 0, "other": 0}
	var me = instance()
	var listed := 0
	if me != null and me._groups.has(group):
		var list: Array = me._groups[group]
		for i in range(list.size() - 1, -1, -1):
			var person = list[i]
			if not is_instance_valid(person) or person.is_dead:
				list.remove_at(i)
				continue
			if not on_break(person):
				continue
			listed += 1
			if activity_of(person) == "lunch":
				out["lunch"] = int(out["lunch"]) + 1
			else:
				out["other"] = int(out["other"]) + 1
	var total := away_in(group)
	if total > listed:
		out["lunch"] = int(out["lunch"]) + total - listed
	return out


## Die zentrale „jetzt keine Pause“-Prüfung von breaks.gd (true ohne breaks.gd: dann gibt es keine Pausen)
static func is_alert(person) -> bool:
	if person == null or not is_instance_valid(person):
		return true
	var k := breaks()
	return bool(k.call("is_alert", person)) if k != null else true


## Darf diese Figur überhaupt angemeldet werden? (siehe Kopf, NIE ANGEMELDET)
static func eligible(person) -> bool:
	if person == null or not is_instance_valid(person) or not (person is Node3D):
		return false
	if person.has_method("set_disguised") or bool(person.get("is_dead")):
		return false
	if person.get("persuaded_by") != null or (person as Node).is_in_group("followers"):
		return false
	return person.get("controlled") != null   # nur Fußgänger (walker): keine Spinne, keine Drohne, kein Wagen


## Zeile für den Info-Kasten (target_info): "lunch break · back in 0:45", "" ohne Pause. Kleinbuchstaben wie die übrigen Zustände.
static func status_text(person) -> String:
	if not on_break(person):
		return ""
	var label := "on break"
	match activity_of(person):
		"lunch":
			label = "lunch break"
		"smoke":
			label = "smoke break"
		"snack":
			label = "snack break"
	var left := seconds_left(person)
	if left <= 0.0:
		return label
	var whole := ceili(left)
	return "%s · back in %d:%02d" % [label, floori(whole / 60.0), whole % 60]


func _note_group(person, group: String) -> void:
	if group == "":
		return
	if not _groups.has(group):
		_groups[group] = []
	var list: Array = _groups[group]
	if not list.has(person):
		list.append(person)


# ==============================================================================
#  STRASSE: Passanten, Polizei zu Fuß, Hostessen (über crowd.spawned)
# ==============================================================================

## Wer ist das? Gewöhnliche Passanten tragen kein no_respawn (das tragen alle, die ein anderes System führt: Bewohner, Gewimmel,
## Wachen, Missionsfiguren, Techniker – die melden sich selbst an). Ihre Merker (controlled, Tempo) nimmt und gibt breaks.gd;
## danach sucht sich das Umherlaufen von selbst ein neues Ziel (pedestrian: Weg zu Ende -> _pick_new_target; die Hostess geht
## zurück auf ihren Stammplatz). Darum ohne detach/resume.
func _on_spawned(person) -> void:
	if not eligible(person) or person.has_meta("no_respawn") or person.has_meta("peek"):
		return
	var role := str(person.get("role"))
	if role == Config.ROLE_HOSTESS:
		var home: Vector3 = person.home
		var opts := {
			"home": home,
			"facing": person.home_facing,
			"activities": ["lunch", "snack", "smoke"],
			"can_leave": _street_ok,
		}
		if home.is_finite():
			opts["group"] = "hostess:%d,%d" % [roundi(home.x / Config.BLOCK_SPACING), roundi(home.z / Config.BLOCK_SPACING)]
			opts["cap"] = 1.0 / 3.0
		register(person, "hostess", opts)
		return
	_register_street(person, role)


## Ohne festen Platz: Die Pause ist ein Laufziel statt des nächsten zufälligen – danach geht er einfach weiter (kein Rückweg).
## Passanten rauchen seit dem Stadtleben auch (vor einer Tür, an einer Wand – breaks.WEIGHTS), die Streife nicht.
func _register_street(person, role: String) -> void:
	var police := role == Config.ROLE_POLICE
	register(person, "police" if police else "pedestrian", {
		"activities": ["lunch", "snack"] if police else ["lunch", "snack", "smoke"],
		"return": false,
		"can_leave": _street_ok,
	})


## Einen Passanten (wieder) als Straßenvolk anmelden – city_life.gd, wenn jemand aus einer Tür, einem Kiosk oder einem Wagen
## zurück auf die Straße kommt (beim Verstecken meldet es ihn ab). Dieselben Regeln wie beim Erscheinen (crowd.spawned).
static func register_street(person) -> void:
	var me = instance()
	if me == null or not eligible(person) or person.has_meta("no_respawn") or person.has_meta("peek"):
		return
	me._register_street(person, str(person.get("role")))


## Darf ein Straßenpassant jetzt gehen? Frei (kein anderes System führt ihn: Kontrolle, Straßentat, Einsatz, Leichenfund) und –
## als Polizist – ohne Einsatz und ohne Gefecht in der Nähe. Wach und im Bild prüft breaks.gd selbst.
func _street_ok(person) -> bool:
	if person == null or not is_instance_valid(person) or person.is_dead:
		return false
	if on_break(person):
		return true
	if person.controlled or person.hold_still or person.hands_up or person.in_combat or person.panic_time > 0.0:
		return false
	if person.persuaded_by != null or person.in_vehicle != null or person.boarding != null or person.displaced:
		return false
	if _main != null and is_instance_valid(_main):
		var life := (_main as Node).get_node_or_null(CITY_LIFE_NODE)
		if life != null and life.has_method("busy") and bool(life.busy(person)):
			return false   # Stadtleben: unterwegs in eine Tür, zum Kiosk, in eine Gruppe, zum Wagen
	if str(person.role) != Config.ROLE_POLICE or _main == null:
		return true
	var response = _main.get("police_response")
	if response != null and is_instance_valid(response) and response.process_mode != Node.PROCESS_MODE_DISABLED:
		if response.has_method("on_duty") and bool(response.on_duty(person)):
			return false
		if response.has_method("fight_near") and bool(response.fight_near((person as Node3D).global_position)):
			return false
	return true
