extends RefCounted
## team_board.gd – TEAMTAFEL der Computerplätze EINES Teams. VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 7.4,
## KONZEPT mp_ki 2.1 („Teamtafel statt Telepathie“). RefCounted je Team, CPU-intern: angelegt vom Director (bot_director.gd), gehalten
## vom Kommandanten des Teams und von dessen Truppführern. Kein Knoten, kein class_name, keine Zufallszahl, kein Zugriff auf Figuren.
##
## Einträge {from, kind, data, t_ms, until_ms}: kind INTENT | ROLE | INFO | NEED | DANGER. Sie tragen NUR Ids (Spielernummern),
## Graphknoten und Lagen (Vertrag 1.6) – Objekte (Knoten, Figuren) werden beim Anschlagen verworfen. ROLE-Einträge schreibt der
## Kommandant mit from = Platz, dem die Rolle gilt (data.seat derselbe Platz); jeder Platz liest sie mit dem Leseverzug SEINER Stufe
## (board_delay_s: EASY < 0 = „jeder für sich“, nur eigene Einträge ohne Verzug; MEDIUM 2 s, HARD 1 s, IMPOSSIBLE 0,5 s).
## Zeitstempel sind die Bot-Uhr (director.now_ms(), steht in der Pause).
## Planprotokoll (log_plan → plan_log, nur der Director liest es) und Ereignisse für den BOT REPORT (note_event → event_log).

const KINDS := ["INTENT", "ROLE", "INFO", "NEED", "DANGER"]
const ENTRIES_MAX := 160             # Tafel höchstens so viele Einträge (älteste fallen zuerst)
const ROLE_KEEP_MS := 3000           # ältere ROLE-Einträge eines Platzes fallen, sobald ein neuerer so alt ist (> größter Leseverzug)
const LOG_MAX := 400
const EVENTS_MAX := 240

var _entries: Array = []             # {"from", "kind", "data", "t_ms", "until_ms"} in Anschlag-Reihenfolge
var _log: Array = []                 # {"t", "p", "m", "role", "why", "sec"}
var _events: Array = []              # {"t", "p", "key", "data"}
var _st := {"posts": 0, "reads": 0, "pruned": 0, "dropped_objects": 0, "logs": 0, "events": 0}


## Eintrag anschlagen (Kopie ohne Objekte). ttl_s ≤ 0 = 1 Stunde (gilt bis zum nächsten Eintrag derselben Art).
func post(from: int, kind: String, data: Dictionary, ttl_s: float, now_ms: int) -> void:
	var ttl := ttl_s if ttl_s > 0.0 else 3600.0
	_entries.append({"from": from, "kind": kind, "data": _clean(data), "t_ms": now_ms, "until_ms": now_ms + int(ttl * 1000.0)})
	_st["posts"] += 1
	_prune(now_ms)


## Einträge, die mindestens delay_s alt und nicht abgelaufen sind (Kopien, älteste zuerst); delay_s < 0 → nur eigene (from = seat)
## ohne Verzug
func read(seat: int, now_ms: int, delay_s: float) -> Array:
	_st["reads"] += 1
	var out: Array = []
	var dms := int(delay_s * 1000.0)
	for e in _entries:
		var ed: Dictionary = e
		if now_ms >= int(ed["until_ms"]):
			continue
		if delay_s < 0.0:
			if int(ed["from"]) != seat:
				continue
		elif now_ms - int(ed["t_ms"]) < dms:
			continue
		out.append(ed.duplicate())
	return out


## Jüngste ROLE des Platzes, die mindestens delay_s alt ist (delay_s < 0: ohne Verzug); {} = keine. Die Kopie trägt dazu "t_ms".
func role_of(seat: int, now_ms: int, delay_s: float) -> Dictionary:
	var dms := maxi(0, int(delay_s * 1000.0))
	for i in range(_entries.size() - 1, -1, -1):
		var ed: Dictionary = _entries[i]
		if str(ed["kind"]) != "ROLE" or int(ed["from"]) != seat:
			continue
		if now_ms >= int(ed["until_ms"]):
			continue
		if now_ms - int(ed["t_ms"]) < dms:
			continue
		var out: Dictionary = (ed["data"] as Dictionary).duplicate()
		out["t_ms"] = int(ed["t_ms"])
		return out
	return {}


## Jüngster Eintrag einer Art von einem Platz, ohne Verzug (nur der Kommandant für seine eigenen Rollen, Vergleich vor dem Anschlag)
func last_of(from: int, kind: String) -> Dictionary:
	for i in range(_entries.size() - 1, -1, -1):
		var ed: Dictionary = _entries[i]
		if int(ed["from"]) == from and str(ed["kind"]) == kind:
			return ed.duplicate()
	return {}


## Planprotokoll: ein Wechsel (Zeit s ab GO, Platz, Methode, Rolle, Grund, Sektor)
func log_plan(t_s: float, seat: int, method: String, role: String, why: String, sector: String) -> void:
	_log.append({"t": snappedf(t_s, 0.1), "p": seat, "m": method, "role": role, "why": why, "sec": sector})
	_st["logs"] += 1
	if _log.size() > LOG_MAX:
		_log.remove_at(0)


## Planprotokoll (Kopie) – NUR der Director ruft es (BOT REPORT, Vertrag 1.13)
func plan_log() -> Array:
	return _log.duplicate(true)


## Ereignis für den BOT REPORT (REGROUPED, RETREATED, HUNTED, FLANKED, HELD, OPENED, SCOUTED, MISTAKE …); data nur Ids/Knoten/Lagen/Texte
func note_event(t_s: float, seat: int, text_key: String, data: Dictionary) -> void:
	_events.append({"t": snappedf(t_s, 0.1), "p": seat, "key": text_key, "data": _clean(data)})
	_st["events"] += 1
	if _events.size() > EVENTS_MAX:
		_events.remove_at(0)


## Ereignisse (Kopie) – NUR der Director ruft es (BOT REPORT)
func event_log() -> Array:
	return _events.duplicate(true)


## Prüfstand (debug_reset): Einträge eines Platzes entfernen (Protokoll und Ereignisse bleiben)
func reset_seat(seat: int) -> void:
	var keep: Array = []
	for e in _entries:
		if int((e as Dictionary)["from"]) != seat:
			keep.append(e)
	_st["pruned"] += _entries.size() - keep.size()
	_entries = keep


func stats() -> Dictionary:
	var out := _st.duplicate()
	out["entries"] = _entries.size()
	out["log"] = _log.size()
	return out


# ==============================================================================
#  INTERN
# ==============================================================================

## Abgelaufene Einträge weg, überholte ROLE-Einträge je Platz weg, Obergrenze
func _prune(now_ms: int) -> void:
	var newest_old := {}             # Platz -> Index der jüngsten ROLE, die älter als ROLE_KEEP_MS ist
	for i in _entries.size():
		var ed: Dictionary = _entries[i]
		if str(ed["kind"]) == "ROLE" and now_ms - int(ed["t_ms"]) >= ROLE_KEEP_MS:
			newest_old[int(ed["from"])] = i
	var keep: Array = []
	for i in _entries.size():
		var ed: Dictionary = _entries[i]
		if now_ms >= int(ed["until_ms"]):
			continue
		if str(ed["kind"]) == "ROLE" and now_ms - int(ed["t_ms"]) >= ROLE_KEEP_MS:
			var f := int(ed["from"])
			if newest_old.has(f) and int(newest_old[f]) != i:
				continue
		keep.append(ed)
	while keep.size() > ENTRIES_MAX:
		keep.remove_at(0)
	_st["pruned"] += _entries.size() - keep.size()
	_entries = keep


## Kopie nur mit einfachen Werten: Objekte fallen weg (Vertrag 1.6), Arrays/Dictionaries rekursiv geprüft
func _clean(data: Dictionary) -> Dictionary:
	var out := {}
	for k in data.keys():
		var v: Variant = data[k]
		if v is Object:
			_st["dropped_objects"] += 1
			continue
		if v is Dictionary:
			out[k] = _clean(v)
		elif v is Array:
			var arr: Array = []
			for x in (v as Array):
				if x is Object:
					_st["dropped_objects"] += 1
					continue
				arr.append(_clean(x) if x is Dictionary else x)
			out[k] = arr
		else:
			out[k] = v
	return out
