extends Node
## soft_coat_governor.gd – LASTREGLER FÜR DEN WEICHEN STOFF DER PASSANTEN (Leistungsumbau Stufe 1, 2026-10-26).
##
## Weicher Stoff (soft_coat.gd) kostet gemessen 3–6 ms im Gefecht. In Ruhe soll er bleiben, wie er ist (Nutzer: Röcke und
## Capes sind gewollt). Dieser Knoten misst die ECHTE Bildzeit (Time.get_ticks_usec zwischen zwei _process, geglättet) und
## senkt nur dann, wenn sie über Config.SOFT_LOAD_HIGH_MS liegt, die Zahl der weichen PASSANTEN-Stoffe (SoftCoat.npc_max)
## auf Config.SOFT_LOAD_CAP – die nächsten zur Kamera bleiben weich, ferne zeigen ihre starren Teile (derselbe Weg wie der
## Menüregler „soft_npc_max“). Die Agentenmäntel sind nie betroffen (sie sind nicht „budgeted“). Liegt die Bildzeit
## SOFT_LOAD_HOLD Sekunden lang unter SOFT_LOAD_LOW_MS, kommt der Wert des Spielers zurück. Stellt der Spieler den Regler im
## Menü um, während gedrosselt ist, gilt sein neuer Wert als Ziel. Kein Würfel, kein Eingriff in soft_coat.gd.

const Config = preload("res://scripts/config.gd")
const SoftCoat = preload("res://scripts/characters/soft_coat.gd")

var _last_us := 0
var _avg_ms := 16.0
var _throttled := false
var _user_max := -1        # Wert des Spielers, solange gedrosselt
var _set_max := -1         # was dieser Regler zuletzt gesetzt hat (Menüänderung erkennen)
var _calm := 0.0           # Sekunden unter der unteren Schwelle


func _init() -> void:
	name = "SoftCoatGovernor"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us == 0:
		_last_us = now
		return
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	if ms > 250.0:
		return   # Ladebild, Pause im Debugger, Etagenbau: kein Maß für die laufende Last
	_avg_ms = lerpf(_avg_ms, ms, 0.05)   # etwa eine Sekunde Gedächtnis bei 30–60 FPS
	if _throttled and SoftCoat.npc_max != _set_max:
		_user_max = SoftCoat.npc_max   # der Spieler hat im Menü umgestellt
		_set_max = mini(_user_max, Config.SOFT_LOAD_CAP)
		SoftCoat.npc_max = _set_max
	if not _throttled:
		if _avg_ms > Config.SOFT_LOAD_HIGH_MS and SoftCoat.enabled and SoftCoat.npc_max > Config.SOFT_LOAD_CAP:
			_throttled = true
			_user_max = SoftCoat.npc_max
			_set_max = Config.SOFT_LOAD_CAP
			SoftCoat.npc_max = _set_max
			_calm = 0.0
		return
	if _avg_ms < Config.SOFT_LOAD_LOW_MS:
		_calm += ms / 1000.0
		if _calm >= Config.SOFT_LOAD_HOLD:
			SoftCoat.npc_max = _user_max
			_throttled = false
			_user_max = -1
			_set_max = -1
	else:
		_calm = 0.0


func _exit_tree() -> void:
	if _throttled and _user_max >= 0:
		SoftCoat.npc_max = _user_max   # nie gedrosselt in den nächsten Auftrag mitnehmen
		_throttled = false
