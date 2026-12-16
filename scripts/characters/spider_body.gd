extends Node3D
## spider_body.gd – Skript auf der WURZEL einer Miliz-Spinne (spiders.gd setzt es per set_script auf den Wurzelknoten,
## den spider_model.gd baut). Dieser Knoten ist das, was andere Systeme als „die Spinne“ sehen: Der Missionsablauf
## (mission_runner.gd) hält ihn als u.person und fragt is_dead, persuaded_by, body_height, visible und global_position ab,
## combat.gd erkennt an ihm (und an jedem Kind) den Schützen.
## BEWUSST SCHLANK: Alles Verhalten lebt im Verwalter (spiders.gd, class Spider) – hier stehen nur die Felder, die fremde
## Systeme ohne Kenntnis der Spinne lesen, und drei Weiterleitungen an den Verwalter.
## role = Miliz: npc_combat._faction_of / _same_faction rechnen sie damit zur Miliz (kein Schuss durch eigene Leute).
## KEIN weapon_name: Damit hielte npc_combat._is_npc sie für einen Fußkämpfer – Vergeltung, Sammeln, Deckung, lauter
## Walker-Schnittstellen, die eine Spinne nicht hat.

const Config = preload("res://scripts/config.gd")

## Fallback für presence_point, falls der Verwalter fehlt: halbe Rumpfhöhe (= spider_model.BODY_HALF.y). Bewusst KEIN
## preload von spider_model.gd – dieser Knoten soll auch dann noch antworten, wenn der Verwalter schon abgebaut ist.
const BELLY_DROP := 0.88

var spider = null               # Rückverweis auf spiders.gd Spider (RefCounted)
var is_dead := false            # tot (ab dem Zusammenbrechen) – Missionsziel "dead"
var persuaded_by = null         # nie bekehrbar – der Missionsablauf liest das Feld
var body_height := 3.0          # Hub der Zielmarkierung über dem Knoten (Missions-HUD)
var role := Config.ROLE_SOLDIER # Miliz (Fraktionsprüfungen). Absichtlich KEIN weapon_name (siehe oben)
var alarmed := false            # hat das Feuer auf den Trupp eröffnet (Missionsalarm)


## Der Missionsablauf weckt Figuren mit wake(Sekunden): Die Spinne bleibt so lange wach und jagt den Trupp.
func wake(seconds: float) -> void:
	var manager = _manager()
	if manager != null:
		manager.wake_spider(spider, seconds)


## Missionsaktion ALARM: ab jetzt feindlich (auch neutral gesetzt) und den Trupp jagen, gleich wie weit er weg ist
## (Alarmradius gilt nicht mehr; spiders.alarm_spider, Jagd ohne Sicht in spiders._think).
func raise_alarm() -> void:
	var manager = _manager()
	if manager != null:
		manager.alarm_spider(spider)


## Wo die Spinne für Sicht, Abstand und Zielen „steht“: am Bauch, nicht an den Füßen – sie hat keine.
func presence_point() -> Vector3:
	var manager = _manager()
	if manager != null:
		var at: Vector3 = manager.belly_point(spider)
		return at
	return global_transform * Vector3(0.0, -BELLY_DROP, 0.0)


func _manager():
	if spider == null:
		return null
	var manager = spider.manager
	if manager == null or not is_instance_valid(manager):
		return null
	return manager
