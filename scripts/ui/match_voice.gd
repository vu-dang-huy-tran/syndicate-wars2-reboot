extends Node
## match_voice.gd – ANSAGER UND MUSIK DER PARTIE. PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 6.6 und 8
## (G5, G7). Knoten „MatchVoice“ unter main, nur im VERSUS und in beiden Rollen: main._net_make_match_nodes legt ihn per load() an
## (nie preload, kein class_name) – direkt NACH MatchVersus – und ruft setup(main, net).
## QUELLE   MatchVersus über den festen Knotennamen (main.get_node_or_null("MatchVersus")), einmal in setup geholt; Signale nur per
##          has_signal verbunden: ping_shown (erster Ping = pinged, weitere = uplink; erster Sweep = sudden_death), kill_feed (Opfer im
##          eigenen Team = agent_lost, Opfer feindlich und Täter im eigenen Team = enemy_down), warn_shown (eigener Agent, LOCK/MISSILE an),
##          player_gone (left_2 … left_4), side_out (feindliches Team aus, die Partie läuft weiter = enemy_out); dazu eine eigene 2-Hz-
##          Prüfung (eigener Trupp ohne Lebende, das Team spielt weiter = squad_out), mission_runner.mission_ended + runner.net_end
##          (Endzeile und Serienzeile) und die Serie aus START bei setup (final_game, wenn game == max_games).
## ABSPIELEN über runner.audio.voice (Bus Voice, die Welt duckt sich wie bei den Sprachzeilen) – NUR wenn ResourceLoader.exists(path):
##          fehlt die Datei, bleibt die Ansage still und ohne Warnung (STILLER PLATZHALTER, Zähler missing). In setup werden nur
##          vorhandene Dateien vorgeladen (prefetch warnt sonst). Eine Zeile zugleich, Warteschlange ≤ QUEUE_MAX, Vorrang 0 vor 1 vor …,
##          Zeilen älter als STALE_MS verworfen (außer Vorrang 0), sniper_lock ≤ 1 je 6 s, missile ≤ 1 je 4 s; nach der Endzeile nur
##          noch die Serienzeile. Untertitel gibt es nicht (Ton genügt, die Banner bleiben).
## MUSIK (G7) erster Sweep (SUDDEN DEATH) → runner.audio.set_music(SD_TRACK), Ende → set_music("") (zurück zur Playlist) und ein Stich
##          über runner.audio.play (STING_VICTORY bei Sieg/Platz 1, STING_DEFEAT bei Niederlage/letztem Platz) – ebenfalls still, solange
##          die Datei fehlt. Aufnahme der 21 Zeilen und der Stiche ist ein eigener Schritt mit den Nutzern (Notiz agent-voice).
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 3.6/6: Zeile last_two („[urgent] Last two. [pause]“, last_two.wav, stiller
##          Platzhalter) – Auslöser ist der Sweep von LAST TWO (ping_shown mit last_two, beide Rollen); er zählt NICHT als erster Sweep
##          (kein sudden_death, keine SD-Musik). Alle MP-Zeilen mit Text stehen in docs/SPRECHTEXTE_MP.md.
##          PAKET BTS (2026-11-24), Vertrag scratchpad paket_bts/VERTRAG.md 3.6: ebenso der LAST-AGENT-Sweep (last_agent) – er bleibt
##          still (keine eigene Stimme), ist kein SD-Beginn und zählt nicht als erster Sweep.
## Wörterfrei (kein Netz-/Rollenwort, kein Mensch/CPU), keine Zufallszahl, kein print je Bild. stats() {"requested", "played",
## "missing", "dropped", "by_key", "music_sd", "sting"} + Kosten.
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 7 und S8: main legt MatchVoice auch im Modus ONSLAUGHT an (nach dem
##          Partie-Knoten). Zusätzliche QUELLE ist der Knoten „MatchOnslaught“ (main.get_node_or_null, in setup, sonst im 2-Hz-Takt
##          nachgesehen; kein preload): sein Signal voice(key) spricht die Schlüssel ons_* aus LINES (Dateien und Vorrang wie Vertrag 7;
##          KEINE Platzhalter-Dateien – fehlt eine, bleibt die Zeile still). agent_lost kommt hier aus einer eigenen 2-Hz-Prüfung (weniger
##          lebende Agenten im eigenen Trupp) – dieselbe Zeile über voice wird übergangen, sonst doppelt. Musik: ons_boss → SD_TRACK an,
##          ons_cleared → zurück zur Playlist. ENDE: over.kind "onslaught" → ons_overrun (why OVERRUN) bzw. ons_ended, danach ons_record
##          bei NEW BEST (Vergleich mit ons_score().best, den MatchOnslaught bei GO aus dem eigenen Profil las; mit Cheats nie). Die
##          Endzeilen gelten je Partie einmal (kommt OVERRUN schon END_DELAY_S vor dem Ende über voice, bleibt sie in der Warteschlange).

const Squads = preload("res://scripts/net/squads.gd")
const DIR := "res://audio/sfx/announcer/"
## Schlüssel -> [Datei, Vorrang] (Vertrag 8; takeover = E3, in E2 ohne Auslöser)
const LINES := {
	"pinged": ["pinged.wav", 3],
	"uplink": ["uplink_ping.wav", 4],
	"sudden_death": ["sudden_death.wav", 1],
	"enemy_down": ["enemy_agent_down.wav", 2],
	"agent_lost": ["agent_lost.wav", 1],
	"enemy_out": ["enemy_squad_eliminated.wav", 1],
	"squad_out": ["squad_eliminated.wav", 1],
	"sniper_lock": ["sniper_lock.wav", 0],
	"missile": ["missile_inbound.wav", 0],
	"left_2": ["player_2_left.wav", 2],
	"left_3": ["player_3_left.wav", 2],
	"left_4": ["player_4_left.wav", 2],
	"takeover": ["computer_takes_over.wav", 2],
	"victory": ["victory.wav", 0],
	"defeat": ["defeat.wav", 0],
	"draw": ["draw.wav", 0],
	"second": ["second_place.wav", 0],
	"third": ["third_place.wav", 0],
	"series_won": ["series_won.wav", 0],
	"series_lost": ["series_lost.wav", 0],
	"final_game": ["final_game.wav", 2],
	"last_two": ["last_two.wav", 1],   # E4a (2026-11-23): LAST TWO (FFA, 2 von ≥ 3 Seiten übrig)
	# ONSLAUGHT (2026-11-24), Vertrag onslaught 7: Wellenmodus (Auslöser MatchOnslaught.voice; Texte in docs/SPRECHTEXTE_MP.md)
	"ons_hold": ["ons_hold_the_line.wav", 2],
	"ons_wave": ["ons_wave_incoming.wav", 2],
	"ons_boss": ["ons_spider_inbound.wav", 1],
	"ons_rivals": ["ons_rival_agents.wav", 1],
	"ons_cleared": ["ons_wave_cleared.wav", 2],
	"ons_supply": ["ons_supply_drop.wav", 3],
	"ons_marked": ["ons_last_hostiles.wav", 3],
	"ons_last_agent": ["ons_last_agent.wav", 1],
	"ons_triple": ["ons_triple_kill.wav", 2],
	"ons_overrun": ["ons_overrun.wav", 0],
	"ons_ended": ["ons_run_ended.wav", 0],
	"ons_record": ["ons_new_record.wav", 0],
}
const END_KEYS := ["victory", "defeat", "draw", "second", "third"]
const ONS_NODE := "MatchOnslaught"   # ONSLAUGHT (2026-11-24): fester Knotenname des Partie-Knotens
const ONS_END_KEYS := ["ons_overrun", "ons_ended", "ons_record"]   # ONSLAUGHT: Endzeilen (je Partie einmal, auch nach dem Ende)
const ONS_ONCE_KEYS := ["ons_hold", "ons_overrun", "ons_ended", "ons_record"]   # ONSLAUGHT: je Partie höchstens einmal
const SERIES_KEYS := ["series_won", "series_lost"]
const SD_TRACK := "res://audio/music/swars_audio_track_04_mq.mp3"   # *Startwert* – Nutzer tauschen
const STING_VICTORY := "res://audio/music/sting_victory.wav"
const STING_DEFEAT := "res://audio/music/sting_defeat.wav"
const MATCH_NODE := "MatchVersus"   # fester Knotenname aus main._net_make_match_nodes
const QUEUE_MAX := 2
const STALE_MS := 3000
const SNIPER_GAP_MS := 6000
const MISSILE_GAP_MS := 4000
const LINE_GAP_MS := 150            # Luft nach einer Zeile
const TICK_MS := 500                # eigene Prüfung squad_out (2 Hz)

var _main: Node = null
var _runner: Object = null
var _audio: Object = null
var _mv: WeakRef = null
var _local := 0
var _my_team := 0
var _teams: Array = []              # Teams der Partie aufsteigend (START)
var _team_of := {}                  # Spieler -> Team (START)
var _out := {}                      # Team -> true: ausgeschieden (side_out)
var _queue: Array = []              # {"key", "path", "prio", "ms"} – nach Vorrang, dann Zeit
var _busy_until := 0
var _pings := 0
var _sweeps := 0
var _ended := false
var _squad_out_said := false
var _last := {}                     # Schlüssel -> ms der letzten Anforderung (Sperren)
var _music_sd := false
var _sting := ""
var _next_tick := 0
var _us_total := 0
var _us_max := 0
var _frames := 0
var _st := {"requested": 0, "played": 0, "missing": 0, "dropped": 0, "by_key": {}}
var _ons: WeakRef = null            # ONSLAUGHT (2026-11-24): MatchOnslaught (null = keiner, z. B. im Versus)
var _ons_alive := -1                # ONSLAUGHT: lebende Agenten des eigenen Trupps beim letzten Takt (agent_lost)
var _ons_once := {}                 # ONSLAUGHT: schon angeforderte Endzeilen (ONS_END_KEYS)


func _init() -> void:
	name = "MatchVoice"


## main._net_make_match_nodes (beide Rollen; Versus: MatchVersus steht schon; ONSLAUGHT (2026-11-24): MatchOnslaught steht schon)
func setup(main: Node, net) -> void:
	_main = main
	var lp: Variant = (net as Object).get("local_player") if net != null and is_instance_valid(net) else null
	if lp != null and int(lp) > 0:
		_local = int(lp)
	else:
		var sq: Variant = main.get("squad") if main != null else null
		_local = int(sq.player) if sq != null and is_instance_valid(sq) else 1
	var start: Variant = main.get("net_start") if main != null else null
	var start_d: Dictionary = start if start is Dictionary else {}
	_read_teams(start_d)
	var mv: Variant = main.get_node_or_null(MATCH_NODE) if main != null else null
	if mv != null and is_instance_valid(mv):
		_mv = weakref(mv)
		for pair: Array in [["ping_shown", _on_ping], ["kill_feed", _on_kill], ["warn_shown", _on_warn],
				["player_gone", _on_gone], ["side_out", _on_side_out], ["computer_takes_over", _on_takeover]]:
			if (mv as Object).has_signal(pair[0]) and not (mv as Object).is_connected(pair[0], pair[1]):
				(mv as Object).connect(pair[0], pair[1])
	var r: Variant = main.get("mission_runner") if main != null else null
	if r != null and is_instance_valid(r):
		_runner = r
		if (r as Object).has_signal("mission_ended") and not (r as Object).is_connected("mission_ended", _on_ended):
			(r as Object).connect("mission_ended", _on_ended)
		var a: Variant = (r as Object).get("audio")
		_audio = a if a != null and is_instance_valid(a) else null
	# Nur vorhandene Dateien vorladen – fehlende nie (prefetch warnt sonst)
	var paths: Array = []
	for key in LINES.keys():
		var path := DIR + str(LINES[key][0])
		if ResourceLoader.exists(path):
			paths.append(path)
	for path: String in [SD_TRACK, STING_VICTORY, STING_DEFEAT]:
		if ResourceLoader.exists(path):
			paths.append(path)
	if _audio != null and _audio.has_method("prefetch") and not paths.is_empty():
		_audio.call("prefetch", paths)
	_next_tick = Time.get_ticks_msec() + TICK_MS
	_find_ons()   # ONSLAUGHT (2026-11-24): zweite Quelle (nur, wenn der Knoten steht) – nach _audio, ons_hold kann gleich fallen
	# Letztes Spiel der Serie (START.series.game == max_games)
	var series: Variant = start_d.get("series")
	if series is Dictionary:
		var game := int((series as Dictionary).get("game", 0))
		var last := int((series as Dictionary).get("max_games", (series as Dictionary).get("best_of", 0)))
		if game >= 2 and game == last:
			_say("final_game")


func _exit_tree() -> void:
	var mv: Variant = _mv.get_ref() if _mv != null else null
	if mv != null and is_instance_valid(mv):
		for pair: Array in [["ping_shown", _on_ping], ["kill_feed", _on_kill], ["warn_shown", _on_warn],
				["player_gone", _on_gone], ["side_out", _on_side_out], ["computer_takes_over", _on_takeover]]:
			if (mv as Object).has_signal(pair[0]) and (mv as Object).is_connected(pair[0], pair[1]):
				(mv as Object).disconnect(pair[0], pair[1])
	if _runner != null and is_instance_valid(_runner) and _runner.has_signal("mission_ended") \
			and _runner.is_connected("mission_ended", _on_ended):
		_runner.disconnect("mission_ended", _on_ended)
	# ONSLAUGHT (2026-11-24)
	var ons: Variant = _ons.get_ref() if _ons != null else null
	if ons != null and is_instance_valid(ons) and (ons as Object).has_signal("voice") \
			and (ons as Object).is_connected("voice", _on_ons_voice):
		(ons as Object).disconnect("voice", _on_ons_voice)
	_queue.clear()


## Zähler (Test, Vertrag e2 6.6/11)
func stats() -> Dictionary:
	var out := _st.duplicate(true)
	out["music_sd"] = _music_sd
	out["sting"] = _sting
	out["queue"] = _queue.size()
	out["connected"] = _mv != null and _mv.get_ref() != null
	out["ons"] = _ons != null and _ons.get_ref() != null   # ONSLAUGHT (2026-11-24): an MatchOnslaught angebunden
	out["us_total"] = _us_total
	out["us_max"] = _us_max
	out["frames"] = _frames
	return out


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _queue.is_empty() and now < _next_tick:
		return
	var t0 := Time.get_ticks_usec()
	if not _queue.is_empty() and now >= _busy_until:
		_pump(now)
	if now >= _next_tick:
		_next_tick = now + TICK_MS
		_check_squad_out()
		_check_ons()   # ONSLAUGHT (2026-11-24): Knoten nachsehen, eigener Agent verloren
	var us := Time.get_ticks_usec() - t0
	_frames += 1
	_us_total += us
	if us > _us_max:
		_us_max = us


# ==============================================================================
#  AUSLÖSER
# ==============================================================================

## ping_shown {"kind": "ping"|"sweep", …}: erster Ping pinged, weitere uplink; erster Sweep = SUDDEN DEATH (+ Musik G7)
func _on_ping(d: Dictionary) -> void:
	if str(d.get("kind", "ping")) == "sweep":
		if d.has("last_agent"):
			return   # PAKET BTS (2026-11-24): der Sweep von LAST AGENT ist kein SD-Beginn und zählt nicht als erster Sweep (_sweeps)
		if d.get("last_two") == true:
			_say("last_two")   # E4a (2026-11-23): der Sweep von LAST TWO ist kein SD-Beginn
			return
		_sweeps += 1
		if _sweeps == 1:
			_say("sudden_death")
			_sd_music()
		return
	_pings += 1
	_say("pinged" if _pings == 1 else "uplink")


## kill_feed (v_kill): Opfer im eigenen Team → agent_lost; Opfer feindlich, Täter im eigenen Team → enemy_down
func _on_kill(d: Dictionary) -> void:
	var victim_team := _team_of_player(int(d.get("vp", 0)))
	var cause := str(d.get("cause", ""))
	var kp := int(d.get("kp", 0)) if cause == "agent" or cause == "follower" else 0
	if victim_team != 0 and victim_team == _my_team:
		_say("agent_lost")
	elif kp > 0 and _team_of_player(kp) == _my_team and victim_team != _my_team:
		_say("enemy_down")


## warn_shown (nur beim Besitzer des Ziels): LOCK an → sniper_lock, MISSILE an → missile
func _on_warn(d: Dictionary) -> void:
	if not bool(d.get("on", false)):
		return
	match str(d.get("kind", "")):
		"lock":
			_say("sniper_lock")
		"missile":
			_say("missile")


## player_gone(p): „Player two left.“ … (Spieler 2–4)
func _on_gone(player: int) -> void:
	if player >= 2 and player <= 4:
		_say("left_%d" % player)


## VS PC 1.0 (E3) (2026-11-23), Vertrag e3 10.10: computer_takes_over(p) – ein Computer spielt den Platz eines Gegangenen weiter →
## Zeile 13 „takeover“ (computer_takes_over.wav, stiller Platzhalter bis zur Aufnahme)
func _on_takeover(_player: int) -> void:
	_say("takeover")


## side_out(team, place): feindliches Team aus und es bleiben mindestens zwei Teams → enemy_out (bei 2 Teams entscheidet das Ende)
func _on_side_out(team: int, _place: int) -> void:
	_out[team] = true
	if team == _my_team or _ended:
		return
	var left := 0
	for t: int in _teams:
		if not _out.has(t):
			left += 1
	if left >= 2:
		_say("enemy_out")


## 2 Hz: eigener Trupp ohne Lebende, ein Teamkamerad lebt → squad_out (einmal)
func _check_squad_out() -> void:
	if _squad_out_said or _ended:
		return
	var own: Variant = Squads.squad_of_player(_local)
	if own == null or not is_instance_valid(own):
		return
	for a in own.agents:
		if is_instance_valid(a) and not bool(a.get("is_dead")):
			return
	for a in Squads.team_agents(_my_team):
		if is_instance_valid(a) and not bool(a.get("is_dead")):
			_squad_out_said = true
			_say("squad_out")
			return


## mission_runner.mission_ended: Endzeile aus runner.net_end, danach die Serienzeile; Musik zurück, Stich (G7)
func _on_ended(_won: bool, _text: String) -> void:
	if _ended:
		return
	_ended = true
	# ONSLAUGHT (2026-11-24): eine schon angeforderte Endzeile (OVERRUN kommt END_DELAY_S vor dem Ende über voice) bleibt stehen
	var kept: Array = []
	for item: Dictionary in _queue:
		if ONS_END_KEYS.has(str(item["key"])):
			kept.append(item)
	_st["dropped"] += _queue.size() - kept.size()
	_queue = kept
	var raw: Variant = _runner.get("net_end") if _runner != null and is_instance_valid(_runner) else null
	var over: Dictionary = raw if raw is Dictionary else {}
	var key := _end_key(over)
	if ONS_END_KEYS.has(key):
		_say_once(key)   # ONSLAUGHT: ons_overrun/ons_ended (je Partie einmal), danach NEW BEST
		if _ons_new_best(over):
			_say_once("ons_record")
	elif key != "":
		_say(key)
	var series: Variant = over.get("series")
	if series is Dictionary and bool((series as Dictionary).get("over", false)):
		var winner := int((series as Dictionary).get("winner", 0))
		if winner != 0:
			_say("series_won" if winner == _series_side(over) else "series_lost")
	if _audio != null and is_instance_valid(_audio):
		if _music_sd and _audio.has_method("set_music"):
			_audio.call("set_music", "")
		var sting := STING_VICTORY if key == "victory" else (STING_DEFEAT if key == "defeat" else "")
		_sting = sting
		if sting != "" and ResourceLoader.exists(sting) and _audio.has_method("play"):
			_audio.call("play", sting)


## Endzeile: 2 Teams victory/defeat/draw (winner_team), FFA nach Platz (1 victory, letzter defeat, 2 second, 3 third); E1-over: Spieler
func _end_key(over: Dictionary) -> String:
	if over.is_empty():
		return ""
	if str(over.get("kind", "")) == "onslaught":   # ONSLAUGHT (2026-11-24): kein Sieger – OVERRUN oder END RUN
		return "ons_overrun" if str(over.get("why", "")) == "OVERRUN" else "ons_ended"
	if over.has("winner_team"):
		var wt := int(over.get("winner_team", 0))
		if bool(over.get("ffa", false)):
			var places: Variant = over.get("places")
			var place := int((places as Dictionary).get(str(_my_team), (places as Dictionary).get(_my_team, 0))) \
					if places is Dictionary else 0
			var sides := maxi(int(over.get("sides", _teams.size())), 2)
			if wt == 0 and place <= 1:
				return "draw"
			if place == 1:
				return "victory"
			if place >= sides or place <= 0:
				return "defeat"
			return "second" if place == 2 else ("third" if place == 3 else "defeat")
		if wt == 0:
			return "draw"
		return "victory" if wt == _my_team else "defeat"
	var winner := int(over.get("winner", 0))
	if winner == 0:
		return "draw"
	return "victory" if winner == _local else "defeat"


## Seite der Serie: das eigene Team (mit winner_team), sonst (E1) der eigene Spieler
func _series_side(over: Dictionary) -> int:
	return _my_team if over.has("winner_team") else _local


func _sd_music() -> void:
	if _music_sd or _audio == null or not is_instance_valid(_audio) or not _audio.has_method("set_music"):
		return
	if not ResourceLoader.exists(SD_TRACK):
		return
	_audio.call("set_music", SD_TRACK)
	_music_sd = true


# ==============================================================================
#  WARTESCHLANGE
# ==============================================================================

## Eine Ansage anfordern: Sperren, stiller Platzhalter, Warteschlange nach Vorrang
func _say(key: String) -> void:
	var now := Time.get_ticks_msec()
	_st["requested"] += 1
	var by: Dictionary = _st["by_key"]
	by[key] = int(by.get(key, 0)) + 1
	if not LINES.has(key):
		_st["dropped"] += 1
		return
	if _ended and not (END_KEYS.has(key) or SERIES_KEYS.has(key) or ONS_END_KEYS.has(key)):   # ONSLAUGHT (2026-11-24): + ons-Ende
		_st["dropped"] += 1
		return
	var gap := SNIPER_GAP_MS if key == "sniper_lock" else (MISSILE_GAP_MS if key == "missile" else 0)
	if gap > 0 and _last.has(key) and now - int(_last[key]) < gap:
		_st["dropped"] += 1
		return
	_last[key] = now
	var path := DIR + str(LINES[key][0])
	if not ResourceLoader.exists(path) or _audio == null or not is_instance_valid(_audio) or not _audio.has_method("voice"):
		_st["missing"] += 1
		return
	_queue.append({"key": key, "path": path, "prio": int(LINES[key][1]), "ms": now})
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["prio"]) < int(b["prio"]) or (int(a["prio"]) == int(b["prio"]) and int(a["ms"]) < int(b["ms"])))
	while _queue.size() > QUEUE_MAX:
		_queue.pop_back()
		_st["dropped"] += 1
	if now >= _busy_until:
		_pump(now)


## Nächste Zeile spielen, sobald keine läuft; zu alte (außer Vorrang 0) fallen weg
func _pump(now: int) -> void:
	while not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		if int(item["prio"]) > 0 and now - int(item["ms"]) > STALE_MS:
			_st["dropped"] += 1
			continue
		var seconds := float(_audio.call("voice", str(item["path"]))) if _audio != null and is_instance_valid(_audio) else 0.0
		if seconds <= 0.0:
			_st["missing"] += 1
			continue
		_busy_until = now + int(seconds * 1000.0) + LINE_GAP_MS
		_st["played"] += 1
		return


# ==============================================================================
#  TEAMS (aus START)
# ==============================================================================

func _read_teams(start: Dictionary) -> void:
	var seen := {}
	var list: Variant = start.get("players")
	for e: Variant in (list as Array if list is Array else []):
		if e is Dictionary and (e as Dictionary).has("team"):
			var p := int((e as Dictionary).get("player", 0))
			var t := int((e as Dictionary)["team"])
			_team_of[p] = t
			seen[t] = true
	if seen.is_empty():
		for sq in Squads.squads():
			seen[int(sq.team)] = true
	_teams = seen.keys()
	_teams.sort()
	_my_team = _team_of_player(_local)


func _team_of_player(p: int) -> int:
	if p <= 0:
		return 0
	if _team_of.has(p):
		return int(_team_of[p])
	var sq: Variant = Squads.squad_of_player(p)
	return int(sq.team) if sq != null else p


# ==============================================================================
#  ONSLAUGHT (2026-11-24): ZWEITE QUELLE MatchOnslaught (Vertrag scratchpad onslaught/VERTRAG.md 7, S8 – siehe Kopf)
# ==============================================================================

## Knoten „MatchOnslaught“ unter main holen und sein Signal voice verbinden (einmal; ohne Knoten nichts)
func _find_ons() -> void:
	if _ons != null and _ons.get_ref() != null:
		return
	var ons: Variant = _main.get_node_or_null(ONS_NODE) if _main != null and is_instance_valid(_main) else null
	if ons == null or not is_instance_valid(ons):
		return
	_ons = weakref(ons)
	if (ons as Object).has_signal("voice") and not (ons as Object).is_connected("voice", _on_ons_voice):
		(ons as Object).connect("voice", _on_ons_voice)
	_ons_alive = _own_alive()
	# MatchVoice entsteht NACH dem Partie-Knoten: ein ons_hold aus dessen setup (GO) käme hier nie an – steht die Vorbereitung, selbst
	# sagen (einmal; ein späteres voice("ons_hold") fällt dann weg)
	var s: Variant = (ons as Object).call("ons_score") if (ons as Object).has_method("ons_score") else null
	if s is Dictionary and str((s as Dictionary).get("phase", "")) == "prep":
		_say_once("ons_hold")


## 2 Hz: ohne Partie-Knoten (und ohne Versus-Partie) noch einmal nachsehen; mit Knoten: weniger lebende eigene Agenten → agent_lost
func _check_ons() -> void:
	if _ons == null:
		if _mv == null:
			_find_ons()
		return
	if _ons.get_ref() == null or _ended:
		return
	var n := _own_alive()
	if _ons_alive >= 0 and n < _ons_alive:
		_say("agent_lost")
	_ons_alive = n


## voice(key) des Partie-Knotens (beide Rollen): Musik der Bosswelle, dann die Zeile (Endzeilen je Partie einmal)
func _on_ons_voice(key) -> void:
	var k := str(key)
	if k == "agent_lost":
		return   # kommt aus der eigenen 2-Hz-Prüfung (_check_ons) – sonst doppelt
	match k:
		"ons_boss":
			_sd_music()
		"ons_cleared":
			_music_off()
	if ONS_ONCE_KEYS.has(k):
		_say_once(k)
	else:
		_say(k)


func _say_once(key: String) -> void:
	if _ons_once.has(key):
		return
	_ons_once[key] = true
	_say(key)


## Wellenende: SD-Musik aus, zurück zur Playlist (nur, wenn sie läuft)
func _music_off() -> void:
	if not _music_sd or _audio == null or not is_instance_valid(_audio) or not _audio.has_method("set_music"):
		return
	_audio.call("set_music", "")
	_music_sd = false


## Lebende Agenten des eigenen Trupps
func _own_alive() -> int:
	var own: Variant = Squads.squad_of_player(_local)
	if own == null or not is_instance_valid(own):
		return 0
	var n := 0
	for a in own.agents:
		if is_instance_valid(a) and not bool(a.get("is_dead")):
			n += 1
	return n


## NEW BEST? Team-Abschüsse und Welle aus over gegen ons_score().best (bei GO aus dem eigenen Profil gelesen): mehr Abschüsse, bei
## Gleichstand höhere Welle; ohne früheren Lauf ein Rekord, sobald etwas erlegt wurde; mit Cheats nie
func _ons_new_best(over: Dictionary) -> bool:
	if bool(over.get("cheats", false)):
		return false
	var ons: Variant = _ons.get_ref() if _ons != null else null
	if ons == null or not is_instance_valid(ons) or not (ons as Object).has_method("ons_score"):
		return false
	var s: Variant = (ons as Object).call("ons_score")
	if not (s is Dictionary) or not (s as Dictionary).has("best"):
		return false
	var best: Variant = (s as Dictionary)["best"]
	var kills := int(over.get("team_kills", 0))
	if not (best is Dictionary) or (best as Dictionary).is_empty():
		return kills > 0
	var bk := int((best as Dictionary).get("kills", 0))
	return kills > bk or (kills == bk and int(over.get("wave", 0)) > int((best as Dictionary).get("wave", 0)))
