extends CanvasLayer
## net_hud.gd – KLEINE NETZANZEIGE IM MEHRSPIELER (Multiplayer Stufe 1, 2026-11-17). Nur im Mehrspieler angelegt: main._net_prepare
## lädt das Skript per load() – im Einzelspieler wird es nie geladen. Regel „aufgeräumtes HUD“: genau zwei Zeilen, keine Legende,
## keine Steuerungszeile.
##   PingLabel  UNTEN RECHTS, Schrift 12. Mitspieler: „HOST · 12 MS“. Host: je Mitspieler eine Zeile „P2 · 12 MS“, nach dem
##              Weggang „P2 LEFT“. Farbe grün unter 80 ms, gelb unter 160 ms, sonst rot; unbekannt (-1) = „NO SIGNAL“ rot. Mehrere
##              Zeilen tragen die Farbe der schlechtesten (ein Label – Treiber lesen PingLabel.text), nur Gegangene = grau.
##              ABWEICHUNG VOM VERTRAG 2.7 (oben rechts, y 96): Dort beginnt das Protokoll der Mission (mission_hud.PANEL_TOP 98,
##              rechts, 310 px breit) – die erste Meldung läge genau auf der Pingzeile. Unten rechts ist frei (Karte und Ziele
##              stehen links, Durchsagen in der Mitte).
##   WaitLabel  UNTEN MITTE, Schrift 16: „WAITING FOR PLAYER 2 …“ (net.waiting_for()) zwischen dem eigenen world_ready und GO
##              (set_waiting); atmet leise (Tween), damit klar ist, dass etwas läuft.
## Kein _process: ein Timer (0,5 s) frischt beides auf. Die Sitzung nur als WeakRef (sie lebt unter /root und kann jederzeit
## gehen – dann verschwindet die Anzeige). Die Ebene liegt unter MissionHud (40): Pause und Abschalten decken sie zu.
## Multiplayer Stufe 4 (2026-11-18), Vertrag scratchpad mp4/VERTRAG.md 4.3: VersusLabel OBEN MITTE, Schrift 16, nur im VERSUS (main.net_match
## mit score()): „P1 3 · P2 1“ (Abschüsse) und mit Zeitlimit „· 08:12“; die eigene Zahl in der Fraktionsfarbe, Ausgeschiedene grau.
## Dieselbe Auffrischung (Timer 0,5 s), keine weitere Zeile.
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 7: Wertungszeile ELIMINATION (lebende Agenten, Restzeit, NEXT PING/
## SWEEP, darunter klein die Serie), Regelkarte, KILL FEED, Todes-Rückblick, Richtungsmarke R10, Banner und Ping-Weitergabe an die
## Minikarte – alles erst ab vs_attach (main.net_match steht), also nie im Koop. Einzelheiten im Abschnitt am Dateiende.
## ONSLAUGHT (2026-11-24), Vertrag scratchpad onslaught/VERTRAG.md 7: Wertungszeile der Wellen, Splash, Kistenzeile, Kisten-/Nachzügler-
## marken, Toasts und Banner aus dem Knoten „MatchOnslaught“ (solo als lokale Sitzung wie VS PC, online CO-OP) – Abschnitt am Dateiende.

const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")   # Multiplayer Stufe 4: eigene Fraktionsfarbe
const VERSUS_SIZE := 16             # Multiplayer Stufe 4
const VERSUS_TOP := 96.0           # Test-Trupp Stufe 4 (2026-11-18): unter der Agentenleiste (bei 10 lag die Zeile auf den Lebensbalken)

const REFRESH := 0.5
const MARGIN := 12.0
const PING_SIZE := 12
const WAIT_SIZE := 16
const WAIT_BOTTOM := 96.0          # Abstand der Wartezeile vom unteren Rand (über den Durchsagen, mission_hud.BANNER_BOTTOM 58)
const PING_GOOD := 80
const PING_FAIR := 160
const COL_GOOD := HoloStyle.COL_GREEN
const COL_FAIR := HoloStyle.COL_GOLD
const COL_BAD := HoloStyle.COL_RED
const COL_GONE := HoloStyle.COL_DISABLED
const SESSION_NAME := "NetSession"   # Spiegel von net_session.NODE_NAME
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 6.1 (G6, G9) – Einzelheiten im Abschnitt am Dateiende.
## G6 Oberflächentöne des KILL FEED (*Startwerte*, Nutzer tauschen): eigenes Team tötet / eigenes Team verliert / fremd. Bus SFX, nicht
## positional, in setup geladen (nur vorhandene Dateien – fehlt eine, bleibt diese Zeile still).
const KILL_TONE_OWN := "res://audio/menu/new_mail_02.wav"
const KILL_TONE_OWN_DB := -4.0
const KILL_TONE_LOSS := "res://audio/menu/cancel.wav"
const KILL_TONE_LOSS_DB := -4.0
const KILL_TONE_OTHER := "res://audio/menu/highlight_option.wav"
const KILL_TONE_OTHER_DB := -14.0
const UNSTABLE_MS := 1500          # G9: so lange ohne Schnappschuss → „CONNECTION UNSTABLE“ (Mitspieler im Spiel)
const TXT_UNSTABLE := "CONNECTION UNSTABLE"
const TXT_SPECTATING := "SPECTATING P%d"
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 3.4/3.6/4/6 (Trupp PARTIE): H-Marke hinter Seiten mit HANDICAP (aus START
## players[i].handicap – reine Anzeige), LAST-TWO-Restzeit statt der Uhr (score().last_two), Zuschauerzeile mit der gezeigten Seite
const TXT_HCP_MARK := "H"
const TXT_LAST_TWO_CLOCK := "LAST TWO %d:%02d"
const TXT_SPECTATING_SIDE := "SPECTATING P%d · %s VIEW · 6 / TAB NEXT"
const COL_LAST_TWO := Color(1.0, 0.78, 0.25)

var _net: WeakRef = null
var _ping: Label
var _wait: Label
var _timer: Timer
var _waiting := false
var _breath: Tween = null
var _main_ref: WeakRef = null       # Multiplayer Stufe 4: main (net_match bei GO)
var _versus: RichTextLabel = null   # Multiplayer Stufe 4: Versus-Zeile, angelegt beim ersten score()
var _tones := {}                    # PARTEIEN + GEFUEHL (E2): "own_kill"/"own_loss"/"other" -> AudioStreamPlayer (nur vorhandene)
var _unstable: Label = null         # E2 (G9): „CONNECTION UNSTABLE“ unter dem Ping (Mitspieler), angelegt beim ersten Mal
var _e2_st := {"kill_tones": {"own_kill": 0, "own_loss": 0, "other": 0}, "unstable_shown": 0, "spectating_shown": 0}
var _spectating := 0                # E2 (G11): zuletzt gezeigter Zuschau-Spieler (0 = keiner)


func _init() -> void:
	name = "NetHud"
	layer = 39                   # unter MissionHud (40): Pause, Endschirm und SIGNAL LOST liegen darüber
	process_mode = Node.PROCESS_MODE_ALWAYS


## main: das Spiel (für spätere Stufen), net: die Sitzung (/root/NetSession, untypisiert)
func setup(_main: Node, net) -> void:
	_net = weakref(net) if net != null else null
	_main_ref = weakref(_main) if _main != null else null   # Multiplayer Stufe 4
	_ping = _label("PingLabel", PING_SIZE)
	_ping.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ping.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_ping.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_ping.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ping.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ping.offset_right = -MARGIN
	_ping.offset_bottom = -MARGIN
	_ping.offset_left = -MARGIN - 220.0
	_ping.offset_top = -MARGIN - 80.0
	_wait = _label("WaitLabel", WAIT_SIZE)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_wait.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_wait.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_wait.offset_left = -360.0
	_wait.offset_right = 360.0
	_wait.offset_bottom = -WAIT_BOTTOM
	_wait.offset_top = -WAIT_BOTTOM - 28.0
	_wait.add_theme_color_override("font_color", HoloStyle.COL_CYAN)
	_wait.visible = false
	_timer = Timer.new()
	_timer.name = "Refresh"
	_timer.wait_time = REFRESH
	_timer.one_shot = false
	_timer.autostart = true
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_load_kill_tones()   # PARTEIEN + GEFUEHL (E2) (2026-11-23): G6-Töne vorladen
	_ons_watch(_main)    # ONSLAUGHT (2026-11-24): Partie-Knoten anbinden, sobald er unter main erscheint
	_refresh()


## Wartezeile ein/aus (main._net_barrier: an nach world_ready, aus bei GO oder Abbruch)
func set_waiting(on: bool) -> void:
	_waiting = on
	if _wait == null:
		return
	_wait.visible = on
	if _breath != null and _breath.is_valid():
		_breath.kill()
	_breath = null
	_wait.modulate = Color.WHITE
	if on:
		_breath = create_tween().set_loops()
		_breath.tween_property(_wait, "modulate:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_breath.tween_property(_wait, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_refresh()


func _label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", HoloStyle.font("tracked"))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)
	return label


func _session():
	if _net == null:
		return null
	var net: Variant = _net.get_ref()
	if net == null or not is_instance_valid(net) or (net as Node).is_queued_for_deletion():
		return null
	# Verlassene Sitzung: benennt sich sofort um (net_session.leave) und ist erst am Bildende frei – zählt nicht mehr
	if String((net as Node).name) != SESSION_NAME:
		return null
	return net


## Alle REFRESH Sekunden (Timer): Ping-Zeilen und Wartezeile
func _refresh() -> void:
	var net = _session()
	if net == null:
		_ping.visible = false
		_show_unstable(false)   # PARTEIEN + GEFUEHL (E2)
		if _wait != null:
			_wait.visible = false
		if _versus != null:
			_versus.visible = false   # Multiplayer Stufe 4
		_vs_hide()   # Versus 0.9 (E1)
		_ons_hide()  # ONSLAUGHT (2026-11-24)
		return
	_refresh_ping(net)
	if _waiting:
		_wait.text = _wait_text(net)
	_refresh_versus(net)   # Multiplayer Stufe 4 (2026-11-18)
	_refresh_ons()         # ONSLAUGHT (2026-11-24): Wertung, Kistenzeile, Kistenmarke (Abschnitt am Dateiende)


## PARTEIEN + GEFUEHL (E2) (2026-11-23), G9 / Befund C5: Host listet lebende Mitspieler NUR aus net.remote_players() (Peers – CPU-Plätze
## haben keinen und erscheinen nie) und Gegangene aus players[i].left („P3 LEFT“), aufsteigend nach Spieler. Lokale Sitzung (VS PC,
## net.local): keine Pingtafel. Mitspieler: „HOST · RTT 49 MS“, im Spiel darunter gold „CONNECTION UNSTABLE“, solange der letzte
## Schnappschuss (net_replicator.last_packet_ms) älter als UNSTABLE_MS ist.
func _refresh_ping(net) -> void:
	if net.get("local") == true:
		_ping.visible = false
		_show_unstable(false)
		return
	var lines: PackedStringArray = []
	var worst := -2                     # -2 = nur Gegangene, sonst die schlechteste Stufe 0/1/2
	if bool(net.get("is_host")):
		var own := int(net.get("local_player"))
		var rows := {}                  # Spieler -> [Zeile, Stufe (-2 = gegangen)]
		var live: Variant = net.call("remote_players") if net.has_method("remote_players") else []
		for v: Variant in (live as Array if live is Array else []):
			var p := int(v)
			if p == own or p <= 0:
				continue
			var ms := int(net.call("ping_ms", p))
			rows[p] = ["P%d · %s" % [p, _ms_text(ms)], _grade(ms)]
		var players: Variant = net.get("players")
		for e: Variant in (players as Array if players is Array else []):
			if not (e is Dictionary) or not bool((e as Dictionary).get("left", false)):
				continue
			var p := int((e as Dictionary).get("player", 0))
			if p != own and p > 0:
				rows[p] = ["P%d LEFT" % p, -2]
		var order: Array = rows.keys()
		order.sort()
		for p in order:
			lines.append(str(rows[p][0]))
			worst = maxi(worst, int(rows[p][1]))
		_show_unstable(false)
	else:
		var ms := int(net.call("ping_ms"))
		lines.append("HOST · %s" % _ms_text(ms))
		worst = _grade(ms)
		_show_unstable(_stale_packets())
	_ping.visible = not lines.is_empty()
	_ping.text = "\n".join(lines)
	var colors := [COL_GOOD, COL_FAIR, COL_BAD]
	_ping.add_theme_color_override("font_color", COL_GONE if worst < 0 else colors[worst])


## PARTEIEN + GEFUEHL (E2) (G9): Ping als Umlaufzeit „RTT 49 MS“
func _ms_text(ms: int) -> String:
	return "NO SIGNAL" if ms < 0 else "RTT %d MS" % ms


## 0 gut, 1 mäßig, 2 schlecht (auch unbekannt)
func _grade(ms: int) -> int:
	if ms < 0:
		return 2
	if ms < PING_GOOD:
		return 0
	if ms < PING_FAIR:
		return 1
	return 2


## „WAITING FOR PLAYER 2 …“ / „WAITING FOR PLAYERS 2, 3 …“. Der Mitspieler kennt den Stand des Hosts nicht (waiting_for nennt
## ihm alle anderen): fehlt nur Spieler 1, heißt es „WAITING FOR THE HOST …“. Leer: beim Host „STARTING …“.
func _wait_text(net) -> String:
	var missing: Array = []
	var list: Variant = net.call("waiting_for") if net.has_method("waiting_for") else []
	for p: Variant in (list as Array if list is Array else []):
		missing.append(str(int(p)))
	if missing.is_empty():
		return "STARTING …" if bool(net.get("is_host")) else "WAITING FOR THE HOST …"
	if missing.size() == 1 and missing[0] == "1":
		return "WAITING FOR THE HOST …"
	if missing.size() == 1:
		return "WAITING FOR PLAYER %s …" % missing[0]
	return "WAITING FOR PLAYERS %s …" % ", ".join(PackedStringArray(missing))


# ==============================================================================
#  Multiplayer Stufe 4 (2026-11-18): VERSUS-ZEILE (VERTRAG mp4 4.3)
# ==============================================================================

## „P1 3 · P2 1 · 08:12“ aus main.net_match.score(); ohne MatchVersus (Koop, vor GO) unsichtbar
func _refresh_versus(net) -> void:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var m: Variant = (main as Object).get("net_match") if main != null and is_instance_valid(main) else null
	if not is_instance_valid(m) or not (m as Object).has_method("score"):
		if _versus != null:
			_versus.visible = false
		_vs_hide()   # Versus 0.9 (E1)
		return
	# VS PC 1.0 (E3) (2026-11-23), Vertrag e3 11 (c): solange der Endschirm steht (mission_hud.end_rect() hat Fläche), sind Wertung,
	# Serienzeile, KILL FEED und Regelzeilen aus – der Endschirm zeigt die Serie selbst, der große Titel lag sonst über der Serienzeile
	if _end_up(main):
		if _versus != null:
			_versus.visible = false
		_vs_hide()
		return
	vs_attach(m)   # Versus 0.9 (E1): einmal je Partie-Knoten (meist schon aus combat_marks.attach_match), dann nur ein Vergleich
	_vs_expire()
	var s: Variant = (m as Object).call("score")
	var ps: Variant = (s as Dictionary).get("players") if s is Dictionary else null
	if not (ps is Dictionary) or (ps as Dictionary).is_empty():
		if _versus != null:
			_versus.visible = false
		_vs_place_toasts()   # Versus 0.9 (E1) Nacharbeit (B2): ohne Wertung stehen die Meldungen wieder an ihrem Platz
		return
	if _versus == null:
		_versus = _make_versus()
	var own := int(net.get("local_player")) if net != null else 0
	if (s as Dictionary).has("mode"):   # Versus 0.9 (E1): ELIMINATION-Zeile (A11); ohne "mode" die Zeile von Stufe 4
		_versus.text = "[center]%s%s[/center]" % [_vs_score_text(s, own), _spectating_line()]   # E2: + SPECTATING
		_versus.visible = true
		_vs_place_toasts()   # Versus 0.9 (E1) Nacharbeit (B2): Meldungen unter Wertung/Serie
		return
	var keys: Array = (ps as Dictionary).keys()
	keys.sort()
	var parts: PackedStringArray = []
	for p in keys:
		var e: Variant = (ps as Dictionary)[p]
		if not (e is Dictionary):
			continue
		var txt := "P%d %d" % [int(p), int((e as Dictionary).get("kills", 0))]
		if int(p) == own:
			parts.append("[color=#%s]%s[/color]" % [PlayerFaction.color(PlayerFaction.current).to_html(false), txt])
		elif bool((e as Dictionary).get("out", false)):
			parts.append("[color=#%s]%s[/color]" % [COL_GONE.to_html(false), txt])
		else:
			parts.append(txt)
	var text := " · ".join(parts)
	var tl := int((s as Dictionary).get("time_left", -1))
	if tl >= 0:
		text += " · %02d:%02d" % [tl / 60, tl % 60]
	_versus.text = "[center]%s[/center]" % text
	_versus.visible = true
	_vs_place_toasts()   # Versus 0.9 (E1) Nacharbeit (B2)


## VS PC 1.0 (E3) (2026-11-23), 11 (c): steht der Endschirm? (main.mission_hud.end_rect() hat Fläche – 2-Hz-Prüfung aus _refresh)
func _end_up(main: Variant) -> bool:
	if main == null or not is_instance_valid(main):
		return false
	var hud: Variant = (main as Object).get("mission_hud")
	if hud == null or not is_instance_valid(hud) or not (hud as Object).has_method("end_rect"):
		return false
	var r: Variant = (hud as Object).call("end_rect")
	return r is Rect2 and (r as Rect2).has_area()


func _make_versus() -> RichTextLabel:
	var label := RichTextLabel.new()
	label.name = "VersusLabel"
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", HoloStyle.font("tracked"))
	label.add_theme_font_size_override("normal_font_size", VERSUS_SIZE)
	label.add_theme_color_override("default_color", Color(0.92, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.offset_left = -260.0
	label.offset_right = 260.0
	label.offset_top = VERSUS_TOP
	label.offset_bottom = VERSUS_TOP + 26.0
	add_child(label)
	return label


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): WERTUNG, REGELKARTE, KILL FEED, TODES-RÜCKBLICK, RICHTUNGSMARKE (VERTRAG e1 7)
# ==============================================================================
## ANBINDUNG: vs_attach(main.net_match) – von combat_marks.attach_match bei GO (EIN REGELWERK (E-R) (2026-11-23); vorher
## versus_marks.setup), also vor der Regelkarte, sonst aus _refresh_versus im 2-Hz-Takt. Verbunden: kill_feed, hit_shown, ping_shown,
## rules_shown, banner (warn_shown hört combat_marks.gd). Zeiten aus mp_tuning (RULE_CARD_S, PING_SHOW_S, SWEEP_SHOW_S, PING_CIRCLE_M)
## und game_rules (REVEAL_HIT_S), beide per load() erst hier – also nur im Versus. Fehlt ein Wert, bleibt das Element aus (Warnung
## einmal); nichts ist gespiegelt. EIN REGELWERK (E-R) (2026-11-23): der Text des Rückblicks kommt aus CombatMarks.recap_text (eine
## Textquelle für Einzelspieler, Koop und Versus; Skript per load() über COMBAT_MARKS_PATH).
##   WERTUNG     VersusLabel oben Mitte: „P1 3 – 4 P2 · 04:51 · NEXT PING 0:12“ (lebende Agenten, Restzeit, nächster Ping bzw. NEXT
##               SWEEP), darunter klein „SERIES 1 – 1 · GAME 3“ (nur in einer Serie), OPEN CITY davor „OPEN CITY · “; die eigene Seite
##               in der Fraktionsfarbe, Ausgeschiedene grau. Steht der Ping beim Mitspieler zwischen zwei v_score still, zählt die
##               Zeile selbst herunter (_next_ping).
##   REGELKARTE  RuleCard unter der Wertung (RULE_TOP), zwei Zeilen, RULE_CARD_S lang, blendet weich ein und aus.
##   KILL FEED   KillFeed oben rechts (FEED_TOP, unter Agentenleiste und Wertung), höchstens FEED_MAX Zeilen je FEED_S: „P1·3F9A ▸
##               PULSE LASER ▸ P2·7C21“ (+ „ · HEAD“); verborgener oder anonymer Schütze „P1·????“, Gefolge „P1 FOLLOWER ▸ UZI ▸ …“,
##               NPC „POLICE ▸ …“, ohne Täter „THE CITY ▸ …“. Seiten in ihrer Farbe (eigene Fraktionsfarbe, Gegner rot, Stadt grau).
##               Nie im Chat.
##   RÜCKBLICK   DeathRecap nur beim Besitzer des Opfers, RECAP_S, waagerecht mittig, Unterkante = Bildhöhe − RECAP_BOTTOM (über den
##               8 Chatzeilen von chat_line und den Durchsagen): „AGENT 7C21 DOWN – P1·3F9A · PULSE LASER · 23 M · 3 HITS IN 2.9 S“
##               (E-R: Text aus CombatMarks.recap_text – NPC-Täter mit Hex und Waffe: „… DOWN – ZEALOT 2B11 · UZI · 8 M …“);
##               dazu die Schützenmarke auf der Minikarte (minimap.vs_shooter, SHOOTER_MARK_S; nicht bei anonym oder ohne Täter).
##   RICHTUNG    HitMarks (R10, hit_shown kommt nur beim Besitzer des Opfers): REVEAL_HIT_S lang ein roter Pfeil am Bildrand zum
##               Schützen (Projektion über main.camera_rig.camera); steht er im Bild, ein roter Ring um ihn. Zeichnet nur, solange
##               eine Marke steht – sonst kein _process.
##   BANNER      banner → main.mission_hud.post_banner (PING, SUDDEN DEATH, FORFEIT – MatchVersus meldet jeden Anlass genau einmal).
##   PING        ping_shown → minimap.vs_ping (Kreise r PING_CIRCLE_M bzw. Sweep-Punkte, d.s Sekunden).

const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Names = preload("res://scripts/data/names.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"         # nur per load() (A22)
const GAME_RULES_PATH := "res://scripts/data/game_rules.gd"      # EIN REGELWERK (E-R) (2026-11-23): statt versus_rules (REVEAL_HIT_S)
const COMBAT_MARKS_PATH := "res://scripts/ui/combat_marks.gd"    # EIN REGELWERK (E-R) (2026-11-23): recap_text, per load()
const VS_SIGNALS := ["kill_feed", "hit_shown", "ping_shown", "rules_shown", "banner"]
const TXT_CITY := "THE CITY"
const FEED_MAX := 4
const FEED_S := 6.0
const FEED_SIZE := 13
const FEED_WIDTH := 470.0
const FEED_TOP := 140.0            # unter der zweizeiligen Wertung (VERSUS_TOP 96): bei 960 px Breite berührte Höhe 96 die Mittelzeile
const RECAP_S := 4.0
const RECAP_BOTTOM := 200.0        # VERTRAG 7: Unterkante des Rückblicks über dem unteren Bildrand
const RECAP_SIZE := 15
const RULE_TOP := 142.0            # unter Wertungszeile (VERSUS_TOP 96) und Serienzeile
const RULE_SMALL := 13
const SERIES_SIZE := 12
const SHOOTER_MARK_S := 3.0        # VERTRAG 7: Schützenmarke des Rückblicks auf der Minikarte
const FADE_S := 0.3
const MARK_EDGE := 34.0            # Richtungsmarke: Abstand vom Bildrand …
const MARK_TOP := 104.0            # … oben unter der Agentenleiste (agent_bar.BAR_HEIGHT 90)
const MARK_MAX := 6
const COL_ENEMY := HoloStyle.COL_RED
const COL_NEUTRAL := Color(0.72, 0.74, 0.8)
const COL_ARROW := Color(0.55, 0.57, 0.64)
const COL_RECAP := Color(1.0, 0.66, 0.6)
const COL_HIT := Color(1.0, 0.16, 0.1)

var _vs_match: WeakRef = null
var _vs_tune := {}                 # Konstanten aus mp_tuning (get_script_constant_map)
var _vs_rules := {}                # Konstanten aus game_rules (EIN REGELWERK (E-R) (2026-11-23))
var _marks_script: Script = null   # EIN REGELWERK (E-R) (2026-11-23): combat_marks.gd (load beim ersten Rückblick)
var _vs_missing := {}              # fehlende Werte/Signale: Warnung nur einmal
var _feed: RichTextLabel = null
var _feed_lines: Array = []        # {"text": BBCode, "until": ms}
var _rules: RichTextLabel = null
var _rules_tween: Tween = null
var _recap: Label = null
var _recap_tween: Tween = null
var _marks: HitMarks = null
var _np_raw := -1.0                # NEXT PING: zuletzt gelesener Rohwert (s) …
var _np_ms := 0                    # … und wann er sich zuletzt änderte
var _vs_st := {"attached": 0, "kills": 0, "recaps": 0, "hits": 0, "pings": 0, "rules": 0, "banners": 0}


## Richtungsmarken R10 als eigene Fläche: zeichnet je Bild nur, solange eine Marke steht (danach set_process(false))
class HitMarks extends Control:
	var hud = null
	var marks: Array = []          # {"pos": Vector3, "until": ms, "s": ms}

	func _process(_delta: float) -> void:
		queue_redraw()
		if marks.is_empty():
			set_process(false)

	func _draw() -> void:
		if hud != null:
			hud._draw_hit_marks(self)


## Versus 0.9 (E1): an MatchVersus hängen – einmal je Partie-Knoten (combat_marks.attach_match bzw. _refresh_versus); Minikarte einschalten
func vs_attach(m) -> void:
	if m == null or not is_instance_valid(m):
		return
	if _vs_match != null and _vs_match.get_ref() == m:
		return
	_vs_match = weakref(m)
	_vs_tune = _consts(MP_TUNING_PATH)
	_vs_rules = _consts(GAME_RULES_PATH)
	_start_team = {}   # PARTEIEN + GEFUEHL (E2): Teams der Spieler neu aus START (je Partie-Knoten)
	_start_hcp = {}    # E4a (2026-11-23): HANDICAP-Plätze neu aus START
	_hcp_read = false
	_vs_build()
	var calls := {"kill_feed": _on_vs_kill, "hit_shown": _on_vs_hit, "ping_shown": _on_vs_ping, "rules_shown": _on_vs_rules,
			"banner": _on_vs_banner}
	for sig: String in VS_SIGNALS:
		if not (m as Object).has_signal(sig):
			_vs_missing_once("signal " + sig)
		elif not (m as Object).is_connected(sig, calls[sig]):
			(m as Object).connect(sig, calls[sig])
	var mm: Variant = _vs_minimap()
	if mm != null and (mm as Object).has_method("vs_attach"):
		(mm as Object).call("vs_attach", _main_ref.get_ref() if _main_ref != null else null)
	_vs_st["attached"] += 1


## Zähler (Test): Anbindungen, empfangene Meldungen
func vs_stats() -> Dictionary:
	var out := _vs_st.duplicate()
	out["feed_lines"] = _feed_lines.size()
	out["feed_text"] = _feed.text if _feed != null else ""
	out["recap_text"] = _recap.text if _recap != null and _recap.visible else ""
	out["marks"] = _marks.marks.size() if _marks != null else 0
	out["attached_now"] = _vs_match != null and _vs_match.get_ref() != null
	return out


## Konstanten eines Skripts ({} ohne Datei) – gelesen, nie gespiegelt
static func _consts(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var script: Variant = load(path)
	return (script as Script).get_script_constant_map() if script is Script else {}


func _tune(key: String) -> float:
	if not _vs_tune.has(key):
		_vs_missing_once("mp_tuning." + key)
		return 0.0
	return float(_vs_tune[key])


func _rule(key: String) -> float:
	if not _vs_rules.has(key):
		_vs_missing_once("game_rules." + key)
		return 0.0
	return float(_vs_rules[key])


func _vs_missing_once(what: String) -> void:
	if _vs_missing.has(what):
		return
	_vs_missing[what] = true
	push_warning("Versus: %s fehlt – die Anzeige dazu bleibt aus" % what)


## Die Elemente (einmal, erst im Versus)
func _vs_build() -> void:
	if _feed != null:
		return
	_feed = _rich("KillFeed", FEED_SIZE)
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.offset_right = -MARGIN
	_feed.offset_left = -MARGIN - FEED_WIDTH
	_feed.offset_top = FEED_TOP
	_feed.offset_bottom = FEED_TOP + 20.0
	_rules = _rich("RuleCard", VERSUS_SIZE)
	_rules.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rules.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_rules.offset_left = -380.0
	_rules.offset_right = 380.0
	_rules.offset_top = RULE_TOP
	_rules.offset_bottom = RULE_TOP + 44.0
	_recap = _label("DeathRecap", RECAP_SIZE)
	_recap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recap.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_recap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_recap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_recap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_recap.offset_left = -470.0
	_recap.offset_right = 470.0
	_recap.offset_bottom = -RECAP_BOTTOM
	_recap.offset_top = -RECAP_BOTTOM - 26.0
	_recap.add_theme_color_override("font_color", COL_RECAP)
	_recap.visible = false
	_marks = HitMarks.new()
	_marks.name = "HitMarks"
	_marks.hud = self
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.set_process(false)
	add_child(_marks)


func _rich(node_name: String, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.name = node_name
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", HoloStyle.font("tracked"))
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_color_override("default_color", Color(0.92, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.visible = false
	add_child(label)
	return label


## Ohne Partie (Sitzung weg, Koop, nach dem Ende): alles aus – billig, solange nichts angelegt ist
func _vs_hide() -> void:
	if _feed == null:
		return
	_feed_lines.clear()
	_feed.visible = false
	_rules.visible = false
	_recap.visible = false
	_marks.marks.clear()
	_vs_toasts_to(-1.0)   # Versus 0.9 (E1) Nacharbeit (B2): Meldungen zurück an ihren Platz (einmal)


## 2 Hz: abgelaufene KILL-FEED-Zeilen weg
func _vs_expire() -> void:
	if _feed == null or _feed_lines.is_empty():
		return
	var now := Time.get_ticks_msec()
	var n := _feed_lines.size()
	for i in range(n - 1, -1, -1):
		if now >= int(_feed_lines[i]["until"]):
			_feed_lines.remove_at(i)
	if _feed_lines.size() != n:
		_show_feed()


func _show_feed() -> void:
	var rows: PackedStringArray = []
	for e: Dictionary in _feed_lines:
		rows.append(str(e["text"]))
	_feed.text = "[right]%s[/right]" % "\n".join(rows)
	_feed.visible = not rows.is_empty()


## Wertungszeile ELIMINATION (A11) aus score(): „P1 3 – 4 P2 · 04:51 · NEXT PING 0:12“, darunter klein die Serie.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 6.1: mit score().teams je TEAM – 2 Teams „A 3 – 4 B“, 1v1 „P1 3 – 4 P2“, FFA
## „P1 4 · P2 3 · P3 OUT · P4 2“, Serie „SERIES A 1 – 0 B · GAME 2“ / „SERIES 1 – 0 · GAME 2“ / „FIRST TO 2 · P1 1 · P3 1“
## (_vs_team_sides/_vs_series_line am Dateiende); ohne "teams" (älterer Host) wie E1 je Spieler.
func _vs_score_text(s: Dictionary, own: int) -> String:
	var teams: Variant = s.get("teams")
	var by_team: bool = teams is Dictionary and not (teams as Dictionary).is_empty()
	var ps: Variant = s.get("players", {})
	var order: Array = []
	for k in (ps as Dictionary).keys():
		order.append(int(k))
	order.sort()
	var sides: PackedStringArray = []
	for i in order.size():
		if by_team:
			break
		var p: int = order[i]
		var e: Variant = (ps as Dictionary).get(p, (ps as Dictionary).get(str(p), {}))
		var alive := int((e as Dictionary).get("alive", 0)) if e is Dictionary else 0
		var txt := ("P%d %d" % [p, alive]) if i == 0 else ("%d P%d" % [alive, p])
		if p == own:
			txt = "[color=#%s]%s[/color]" % [PlayerFaction.color(PlayerFaction.current).to_html(false), txt]
		elif e is Dictionary and bool((e as Dictionary).get("out", false)):
			txt = "[color=#%s]%s[/color]" % [COL_GONE.to_html(false), txt]
		sides.append(txt)
	var text := _vs_team_sides(s, teams, own) if by_team else " – ".join(sides)
	if bool(s.get("open_city", false)):
		text = "OPEN CITY · " + text
	var tl := int(s.get("time_left", -1))
	if tl >= 0 and bool(s.get("last_two", false)):
		# E4a (2026-11-23), 3.1/3.6: LAST TWO – die Restzeit (≤ 90 s) in Gold statt der Uhr
		text += " · [color=#%s]%s[/color]" % [COL_LAST_TWO.to_html(false), TXT_LAST_TWO_CLOCK % [tl / 60, tl % 60]]
	elif tl >= 0:
		text += " · %02d:%02d" % [tl / 60, tl % 60]
	var np := _next_ping(float(s.get("next_ping", -1.0)))
	if np >= 0:
		text += " · %s %d:%02d" % ["NEXT SWEEP" if str(s.get("next_kind", "ping")) == "sweep" else "NEXT PING", np / 60, np % 60]
	var series: Variant = s.get("series")
	if series is Dictionary and not (series as Dictionary).is_empty():
		var wins: Variant = (series as Dictionary).get("wins", {})
		if by_team:   # E2: Serie je Team
			text += "\n[font_size=%d]%s[/font_size]" % [SERIES_SIZE, _vs_series_line(s, series, teams)]
		else:
			text += "\n[font_size=%d]SERIES %d – %d · GAME %d[/font_size]" % [SERIES_SIZE, _wins(wins, 1), _wins(wins, 2),
					int((series as Dictionary).get("game", 1))]
	return text


## Sekunden bis zum nächsten Ping (-1 = keiner): ändert sich der Rohwert nicht (Mitspieler zwischen zwei v_score), zählt die Zeile selbst
func _next_ping(raw: float) -> int:
	if raw < 0.0:
		_np_raw = raw
		return -1
	var now := Time.get_ticks_msec()
	if absf(raw - _np_raw) > 0.001:
		_np_raw = raw
		_np_ms = now
	return maxi(0, ceili(raw - float(now - _np_ms) / 1000.0))


static func _wins(wins: Variant, p: int) -> int:
	if not (wins is Dictionary):
		return 0
	return int((wins as Dictionary).get(str(p), (wins as Dictionary).get(p, 0)))


# --- Signale von MatchVersus ---------------------------------------------------------------

## kill_feed (beide Rollen, d wie v_kill 8.2): Zeile in den KILL FEED; beim Besitzer des Opfers Rückblick + Schützenmarke
func _on_vs_kill(d: Dictionary) -> void:
	_vs_build()
	_feed_lines.append({"text": _kill_bb(d), "until": Time.get_ticks_msec() + int(FEED_S * 1000.0)})
	while _feed_lines.size() > FEED_MAX:
		_feed_lines.pop_front()
	_show_feed()
	_vs_st["kills"] += 1
	_kill_tone(d)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): G6-Ton je Zeile
	if int(d.get("vp", 0)) != Squads.LOCAL_PLAYER:
		return
	_show_recap(d)
	var cause := str(d.get("cause", ""))
	if bool(d.get("anon", false)) or cause == "city" or cause == "" or not d.has("kx") or not d.has("kz"):
		return
	var mm: Variant = _vs_minimap()
	if mm != null and (mm as Object).has_method("vs_shooter"):
		(mm as Object).call("vs_shooter", Vector3(float(d["kx"]), 0.0, float(d["kz"])), SHOOTER_MARK_S)


## Zeile des KILL FEED als BBCode: Täter ▸ Waffe ▸ Opfer (+ · HEAD); NPC und Stadt ohne Waffe
func _kill_bb(d: Dictionary) -> String:
	var cause := str(d.get("cause", ""))
	var parts: PackedStringArray = ["[color=#%s]%s[/color]" % [_side_color(_killer_side(d)).to_html(false), _killer_text(d)]]
	var w := str(d.get("w", ""))
	if (cause == "agent" or cause == "follower") and w != "":
		parts.append(_weapon_text(w))
	var vp := int(d.get("vp", 0))
	parts.append("[color=#%s]P%d·%s[/color]" % [_side_color(vp).to_html(false), vp, _hex(int(d.get("victim", 0)))])
	var text := (" [color=#%s]▸[/color] " % COL_ARROW.to_html(false)).join(parts)
	if bool(d.get("head", false)):
		text += " · HEAD"
	return text


## Täter als Text: „P1·3F9A“, verborgen oder anonym „P1·????“, Gefolge „P1 FOLLOWER“, NPC-Rolle („POLICE“), sonst „THE CITY“
func _killer_text(d: Dictionary) -> String:
	var kp := int(d.get("kp", 0))
	match str(d.get("cause", "")):
		"agent":
			if kp > 0:
				return "P%d·%s" % [kp, "????" if bool(d.get("anon", false)) else _hex(int(d.get("killer", 0)))]
		"follower":
			if kp > 0:
				return "P%d FOLLOWER" % kp
		"npc":
			var role := str(d.get("role", "")).strip_edges()
			if role != "":
				return role.to_upper().replace("_", " ")
	return TXT_CITY


## Spieler des Täters für die Farbe (0 = NPC/Stadt)
static func _killer_side(d: Dictionary) -> int:
	var cause := str(d.get("cause", ""))
	return int(d.get("kp", 0)) if cause == "agent" or cause == "follower" else 0


## PARTEIEN + GEFUEHL (E2) (2026-11-23): Täter und Opfer in ihrer TEAMFARBE (Team aus START players, mp_tuning.TEAM_COLORS); ohne
## Farbtafel wie E1 (eigene Fraktionsfarbe, Gegner rot)
func _side_color(p: int) -> Color:
	if p <= 0:
		return COL_NEUTRAL
	if _has_team_colors():
		return _team_color(_team_of(p))
	if p == Squads.LOCAL_PLAYER:
		return PlayerFaction.color(PlayerFaction.current)
	return COL_ENEMY


static func _weapon_text(w: String) -> String:
	return str(Weapons.display_name(w)).to_upper()


## Hex-Kennung des Agenten zur Netz-ID (Names.agent_id wie die Zielanzeige) – unbekannt „????“
static func _hex(id: int) -> String:
	var obj: Object = NetIds.find(id) if id != 0 else null
	if obj == null or not is_instance_valid(obj) or obj.get("number") == null:
		return "????"
	var owner: Variant = obj.get("owner_player")
	return Names.agent_id(int(obj.get("number")), int(owner) if owner != null else 1)


## Todes-Rückblick (nur Besitzer des Opfers): „AGENT 7C21 DOWN – P1·3F9A · PULSE LASER · 23 M · 3 HITS IN 2.9 S“. EIN REGELWERK (E-R)
## (2026-11-23): Text aus CombatMarks.recap_text(d) – dieselbe Quelle wie die Rückblick-Zeile im Einzelspieler und im Koop
func _show_recap(d: Dictionary) -> void:
	var text := _recap_text(d)
	if text == "":
		return
	_recap.text = text
	_recap_tween = _fade(_recap, _recap_tween, RECAP_S)
	_vs_recap_show()   # Versus 0.9 (E1) Nacharbeit: über Chat und Durchsagen halten
	_vs_st["recaps"] += 1


## EIN REGELWERK (E-R) (2026-11-23): CombatMarks.recap_text(d) über das per load() geholte Skript (statisch); fehlt es: "" + Warnung
func _recap_text(d: Dictionary) -> String:
	if _marks_script == null and ResourceLoader.exists(COMBAT_MARKS_PATH):
		var s: Variant = load(COMBAT_MARKS_PATH)
		_marks_script = s as Script if s is Script else null
	if _marks_script == null:
		_vs_missing_once("combat_marks.recap_text")
		return ""
	return str(_marks_script.call("recap_text", d))


## hit_shown (nur beim Besitzer des Opfers, d wie v_hit): Richtungsmarke zum Schützen, REVEAL_HIT_S; derselbe Schütze frischt auf
func _on_vs_hit(d: Dictionary) -> void:
	var s := _rule("REVEAL_HIT_S")
	if s <= 0.0 or not d.has("sx") or not d.has("sz"):
		return
	_vs_build()
	var pos := Vector3(float(d["sx"]), float(d.get("sy", 0.0)), float(d["sz"]))
	var until := Time.get_ticks_msec() + int(s * 1000.0)
	var merged := false
	for m: Dictionary in _marks.marks:
		var at: Vector3 = m["pos"]
		if at.distance_squared_to(pos) < 4.0:
			m["pos"] = pos
			m["until"] = until
			merged = true
			break
	if not merged:
		_marks.marks.append({"pos": pos, "until": until, "s": int(s * 1000.0)})
		while _marks.marks.size() > MARK_MAX:
			_marks.marks.pop_front()
	_marks.set_process(true)
	_vs_st["hits"] += 1


## ping_shown (beide): an die Minikarte – Kreise r PING_CIRCLE_M (kind ping) bzw. Sweep-Punkte, d.s Sekunden (sonst mp_tuning)
func _on_vs_ping(d: Dictionary) -> void:
	_vs_st["pings"] += 1
	var mm: Variant = _vs_minimap()
	if mm == null or not (mm as Object).has_method("vs_ping"):
		return
	var sweep := str(d.get("kind", "ping")) == "sweep"
	var s := float(d.get("s", 0.0))
	if s <= 0.0:
		s = _tune("SWEEP_SHOW_S" if sweep else "PING_SHOW_S")
	(mm as Object).call("vs_ping", d, _tune("PING_CIRCLE_M"), s)


## rules_shown (beide, einmal bei GO): Regelkarte, zwei Zeilen, RULE_CARD_S. Untypisiert: Array oder PackedStringArray.
## PAKET BTS (2026-11-24), Vertrag paket_bts 3.4: jede weitere Zeile (Regel, Stadtzeile, Aufstellung) als eigene kleine Zeile – mit
## „ · “ verbunden liefe die Stadtzeile über die 760 px der Karte.
func _on_vs_rules(lines) -> void:
	var list: Array = []
	if lines is Array or lines is PackedStringArray:
		for v: Variant in lines:
			list.append(str(v))
	var s := _tune("RULE_CARD_S")
	if list.is_empty() or s <= 0.0:
		return
	_vs_build()
	var text := "[color=#%s]%s[/color]" % [HoloStyle.COL_CYAN.to_html(false), str(list[0])]
	var rest: PackedStringArray = []
	for i in range(1, list.size()):
		rest.append(str(list[i]))
	if not rest.is_empty():
		text += "\n[font_size=%d]%s[/font_size]" % [RULE_SMALL, "\n".join(rest)]   # PAKET BTS (2026-11-24): je Zeile eine Zeile
	_rules.text = "[center]%s[/center]" % text
	_rules_tween = _fade(_rules, _rules_tween, s)
	_vs_place_toasts()   # Versus 0.9 (E1) Nacharbeit (B2): Meldungen gleich unter die Regelkarte
	_vs_st["rules"] += 1


## banner (beide): Durchsage über das vorhandene Banner der Mission
func _on_vs_banner(text: String) -> void:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var mh: Variant = (main as Object).get("mission_hud") if main != null and is_instance_valid(main) else null
	if mh != null and is_instance_valid(mh) and (mh as Object).has_method("post_banner"):
		(mh as Object).call("post_banner", text)
		_vs_st["banners"] += 1


## Einblenden, seconds stehen lassen, ausblenden (die alte Blende wird abgelöst)
func _fade(node: CanvasItem, old: Tween, seconds: float) -> Tween:
	if old != null and old.is_valid():
		old.kill()
	node.visible = true
	node.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(node, "modulate:a", 1.0, FADE_S)
	tween.tween_interval(maxf(seconds - FADE_S * 2.0, 0.1))
	tween.tween_property(node, "modulate:a", 0.0, FADE_S)
	tween.tween_callback(node.hide)
	return tween


# --- Richtungsmarke R10 ------------------------------------------------------------------

## Je Bild, solange Marken stehen (HitMarks._draw): Schütze im Bild → Ring um ihn, sonst roter Pfeil am Bildrand in seine Richtung
func _draw_hit_marks(c: Control) -> void:
	var now := Time.get_ticks_msec()
	var list: Array = _marks.marks
	for i in range(list.size() - 1, -1, -1):
		if now >= int(list[i]["until"]):
			list.remove_at(i)
	var cam := _vs_camera()
	if list.is_empty() or cam == null:
		return
	var area := c.size
	var sub := cam.get_viewport().get_visible_rect().size
	var k := Vector2(area.x / sub.x, area.y / sub.y) if sub.x > 0.0 and sub.y > 0.0 else Vector2.ONE
	var inner := Rect2(Vector2(MARK_EDGE, MARK_TOP), Vector2(area.x - MARK_EDGE * 2.0, area.y - MARK_TOP - MARK_EDGE))
	if inner.size.x <= 10.0 or inner.size.y <= 10.0:
		return
	var mid := inner.get_center()
	for m: Dictionary in list:
		var pos: Vector3 = m["pos"]
		var alpha := clampf(float(int(m["until"]) - now) / 400.0, 0.0, 1.0)
		var behind := cam.is_position_behind(pos)
		var p := cam.unproject_position(pos) * k
		if not behind and inner.has_point(p):
			c.draw_arc(p, 16.0, 0.0, TAU, 24, Color(0.0, 0.0, 0.0, 0.7 * alpha), 4.0)
			c.draw_arc(p, 16.0, 0.0, TAU, 24, Color(COL_HIT, alpha), 2.0)
			continue
		var dir := p - mid
		if behind:
			dir = -dir
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		dir = dir.normalized()
		var tx := (inner.size.x * 0.5) / absf(dir.x) if absf(dir.x) > 0.0001 else INF
		var ty := (inner.size.y * 0.5) / absf(dir.y) if absf(dir.y) > 0.0001 else INF
		var tip := mid + dir * minf(tx, ty)
		var across := Vector2(-dir.y, dir.x)
		var outline := PackedVector2Array([tip + dir * 3.0, tip - dir * 17.0 + across * 12.0, tip - dir * 17.0 - across * 12.0])
		var arrow := PackedVector2Array([tip, tip - dir * 14.0 + across * 9.0, tip - dir * 14.0 - across * 9.0])
		c.draw_colored_polygon(outline, Color(0.0, 0.0, 0.0, 0.7 * alpha))
		c.draw_colored_polygon(arrow, Color(COL_HIT, alpha))


func _vs_camera() -> Camera3D:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var rig: Variant = (main as Object).get("camera_rig") if main != null and is_instance_valid(main) else null
	if rig == null or not is_instance_valid(rig):
		return null
	var cam: Variant = (rig as Object).get("camera")
	if cam is Camera3D and is_instance_valid(cam):
		return cam as Camera3D
	return null


func _vs_minimap() -> Variant:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var hud: Variant = (main as Object).get("hud") if main != null and is_instance_valid(main) else null
	if hud == null or not is_instance_valid(hud):
		return null
	var mm: Variant = (hud as Object).get("minimap")
	return mm if mm != null and is_instance_valid(mm) else null


# ==============================================================================
#  Versus 0.9 (E1) Nacharbeit (2026-11-22): LAGE OBEN IN DER MITTE (B2) UND RÜCKBLICK ÜBER DEM CHAT
# ==============================================================================
## Bildkoordinaten sind bei 960x540 und 1920x1080 dieselben: project.godot streckt canvas_items mit aspect expand auf die Grundgröße
## 1152x648 (beide Fenster 16:9) – nur der Maßstab ändert sich (0,83 bzw. 1,67).
##   MELDUNGEN   notoriety_banner (HUD, Ebene 1) schrieb ab y 86 genau über Wertungs- und Serienzeile (VersusLabel ab 96, Ebene 39).
##               _vs_place_toasts meldet die Unterkante von VersusLabel – und solange sie steht, der Regelkarte – plus TOAST_GAP an
##               notoriety_banner.vs_below; die Meldungen gleiten darunter. Ohne Wertung (Ende, Sitzung weg) zurück (-1). Aufgerufen
##               nur aus Versus-Zweigen (_refresh_versus mit score(), _on_vs_rules, _vs_hide nach angelegtem KILL FEED).
##   RÜCKBLICK   Der Chat (chat_line, Ebene 210) steht unten links ab x ≈ 246 bis ≈ 730 und rückt über die Durchsagen unten in der Mitte
##               (mission_hud.banner_top − BANNER_GAP). Mit einer Durchsage (UPLINK PING …) und ≥ 6 Chatzeilen bzw. offener Zeile lag er
##               auf dem Rückblick (y 422–448). Jetzt rückt der Rückblick um denselben Betrag mit (_vs_recap_lift) – er hält zum Chat
##               denselben Abstand wie ohne Durchsage (8 Zeilen offen: ≥ 8 px). Je Bild nur, solange der Rückblick steht (process_frame).
const TOAST_GAP := 6.0             # Luft zwischen Wertung/Regelkarte und der ersten Meldung darunter
const CHAT_BOTTOM_GAP := 18.0      # Spiegel chat_line.BOTTOM_GAP (Unterkante des Chats ohne Durchsage)
const CHAT_BANNER_GAP := 24.0      # Spiegel chat_line.BANNER_GAP (so weit steht der Chat über der Oberkante der Durchsagen)
const RECAP_FOLLOW := 12.0         # so schnell gleitet der Rückblick nach, wenn eine Durchsage kommt oder geht (1/s)
var _toast_y := -1.0               # zuletzt an notoriety_banner.vs_below gemeldete Kante (-1 = Lage des Einzelspielers)
var _recap_lift := 0.0             # so weit steht der Rückblick gerade über RECAP_BOTTOM


## B2: Unterkante von Wertungs-/Serienzeile und (solange sie steht) Regelkarte → Meldungen darunter; ohne beides zurück
func _vs_place_toasts() -> void:
	var bottom := -1.0
	if _versus != null and _versus.visible:
		bottom = maxf(_versus.get_rect().end.y, _versus.position.y + float(_versus.get_content_height()))
	if _rules != null and _rules.visible:
		bottom = maxf(bottom, _rules.get_rect().end.y)
	_vs_toasts_to(bottom + TOAST_GAP if bottom >= 0.0 else -1.0)


## Nur bei Änderung an notoriety_banner.vs_below (ohne Banner bleibt der Merker – nächster Takt versucht es wieder)
func _vs_toasts_to(y: float) -> void:
	if absf(y - _toast_y) < 0.5:
		return
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var hud: Variant = (main as Object).get("hud") if main != null and is_instance_valid(main) else null
	var banner: Variant = (hud as Object).get("notoriety_banner") if hud != null and is_instance_valid(hud) else null
	if banner == null or not is_instance_valid(banner) or not (banner as Object).has_method("vs_below"):
		return
	_toast_y = y
	(banner as Object).call("vs_below", y)


## Rückblick erscheint (aus _show_recap): gleich an der richtigen Höhe, danach je Bild nachführen, bis er wieder aus ist
func _vs_recap_show() -> void:
	_vs_recap_place(_vs_recap_lift())
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(_vs_recap_follow):
		tree.process_frame.connect(_vs_recap_follow)


## So weit rückt der Chat gerade über seine Lage ohne Durchsage (0 = keine Durchsage) – derselbe Betrag hebt den Rückblick
func _vs_recap_lift() -> float:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var mh: Variant = (main as Object).get("mission_hud") if main != null and is_instance_valid(main) else null
	if mh == null or not is_instance_valid(mh) or not (mh as Object).has_method("banner_top"):
		return 0.0
	var top := float((mh as Object).call("banner_top"))
	if top <= 0.0:
		return 0.0
	return maxf(0.0, (_recap.get_parent_area_size().y - CHAT_BOTTOM_GAP) - (top - CHAT_BANNER_GAP))


func _vs_recap_place(lift: float) -> void:
	_recap_lift = lift
	_recap.offset_bottom = -RECAP_BOTTOM - lift
	_recap.offset_top = -RECAP_BOTTOM - 26.0 - lift


## process_frame, solange der Rückblick steht: weich zur Höhe über Chat und Durchsagen; danach abmelden
func _vs_recap_follow() -> void:
	if _recap == null or not _recap.visible or not is_inside_tree():
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.process_frame.is_connected(_vs_recap_follow):
			tree.process_frame.disconnect(_vs_recap_follow)
		return
	var want := _vs_recap_lift()
	if absf(want - _recap_lift) < 0.5:
		if want != _recap_lift:
			_vs_recap_place(want)
		return
	_vs_recap_place(lerpf(_recap_lift, want, 1.0 - exp(-RECAP_FOLLOW * get_process_delta_time())))


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): TEAMS, G6-TÖNE, PINGTAFEL, ZUSCHAUEN (Vertrag scratchpad e2/VERTRAG.md 6.1)
# ==============================================================================
## Je Element höchstens eine neue Zeile (aufgeräumtes HUD):
##   WERTUNG     _vs_score_text liest score().teams {t: {"alive", "out", "players": [p…]}} (MatchVersus 5.4); Teamfarben und -buchstaben
##               aus mp_tuning (TEAM_COLORS/TEAM_LETTERS, gelesen in vs_attach, sonst beim ersten Bedarf) – nichts gespiegelt.
##   KILL FEED   Täter/Opfer in Teamfarbe; je Zeile ein G6-Ton: Opfer im eigenen Team → own_loss, Täter im eigenen Team → own_kill,
##               sonst other (Zähler in stats().kill_tones, auch ohne Datei).
##   PINGTAFEL   _refresh_ping (oben); CONNECTION UNSTABLE als eigene goldene Zeile UNTER dem Ping (der Ping rückt um eine Zeile).
##   ZUSCHAUEN   main.spectate_player > 0 → kleine Zeile „SPECTATING P3“ unter Wertung und Serie (G11).
## Kein print je Bild; alles im 2-Hz-Takt bzw. je Meldung. stats() für den Test.
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")
const UNSTABLE_LIFT := 18.0         # so weit rückt die Pingtafel über die Zeile CONNECTION UNSTABLE
var _start_team := {}               # Spieler -> Team aus START players (main.net_start), je Partie-Knoten neu
var _start_hcp := {}                # E4a (2026-11-23): Spieler -> true, wenn START players[i].handicap ≠ {100, 0} (je Partie-Knoten neu)
var _hcp_read := false              # E4a: _start_hcp schon gelesen


## Zähler (Test, Vertrag e2 6.1/14.3)
func stats() -> Dictionary:
	var out := _e2_st.duplicate(true)
	out["tones_loaded"] = _tones.size()
	out["unstable_now"] = _unstable != null and _unstable.visible
	out["spectating_now"] = _spectating
	return out


## setup: drei G6-Töne vorladen (Bus SFX) – nur vorhandene Dateien
func _load_kill_tones() -> void:
	for row: Array in [["own_kill", KILL_TONE_OWN, KILL_TONE_OWN_DB], ["own_loss", KILL_TONE_LOSS, KILL_TONE_LOSS_DB],
			["other", KILL_TONE_OTHER, KILL_TONE_OTHER_DB]]:
		var stream := AudioLoader.load_stream(str(row[1]))
		if stream == null:
			continue
		var player := AudioStreamPlayer.new()
		player.name = "KillTone_" + str(row[0])
		player.stream = stream
		player.volume_db = float(row[2])
		player.bus = AudioBuses.bus(AudioBuses.SFX)
		add_child(player)
		_tones[str(row[0])] = player


## G6: Ton zur KILL-FEED-Zeile d (v_kill)
func _kill_tone(d: Dictionary) -> void:
	var mine := _team_of(_own_player())
	var victim_team := _team_of(int(d.get("vp", 0)))
	var kp := _killer_side(d)
	var key := "other"
	if victim_team != 0 and victim_team == mine:
		key = "own_loss"
	elif kp > 0 and _team_of(kp) == mine:
		key = "own_kill"
	var count: Dictionary = _e2_st["kill_tones"]
	count[key] = int(count.get(key, 0)) + 1
	var player: Variant = _tones.get(key)
	if player != null and is_instance_valid(player):
		(player as AudioStreamPlayer).play()


## Lokaler Spieler für die neuen E2-Stellen: net.local_player, sonst der Spieler von main.squad (Vertrag e2 1.3: kein neuer
## LOCAL_PLAYER-Leser)
func _own_player() -> int:
	var net = _session()
	var lp: Variant = net.get("local_player") if net != null else null
	if lp != null and int(lp) > 0:
		return int(lp)
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var sq: Variant = (main as Object).get("squad") if main != null and is_instance_valid(main) else null
	return int(sq.player) if sq != null and is_instance_valid(sq) else 1


## Team eines Spielers: START players[i].team, sonst sein Trupp, sonst die Spielernummer selbst (E1: jeder Spieler eine Seite)
func _team_of(p: int) -> int:
	if p <= 0:
		return 0
	if _start_team.is_empty():
		var main: Variant = _main_ref.get_ref() if _main_ref != null else null
		var start: Variant = (main as Object).get("net_start") if main != null and is_instance_valid(main) else null
		var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
		for e: Variant in (list as Array if list is Array else []):
			if e is Dictionary and (e as Dictionary).has("team"):
				_start_team[int((e as Dictionary).get("player", 0))] = int((e as Dictionary)["team"])
	if _start_team.has(p):
		return int(_start_team[p])
	var sq: Variant = Squads.squad_of_player(p)
	return int(sq.team) if sq != null else p


func _has_team_colors() -> bool:
	if _vs_tune.is_empty():
		_vs_tune = _consts(MP_TUNING_PATH)
	var cols: Variant = _vs_tune.get("TEAM_COLORS")
	return cols is Array and not (cols as Array).is_empty()


## Teamfarbe (mp_tuning.TEAM_COLORS; Team ≤ 0 bzw. unbekannt grau wie mp_tuning.team_color)
func _team_color(t: int) -> Color:
	if not _has_team_colors():
		return COL_NEUTRAL
	var cols: Array = _vs_tune["TEAM_COLORS"]
	if t < 1 or t > cols.size() or not (cols[t - 1] is Color):
		return COL_NEUTRAL
	return cols[t - 1]


## Teambuchstabe A–D (mp_tuning.TEAM_LETTERS; sonst A, B, C … aus der Nummer)
func _team_letter(t: int) -> String:
	if _vs_tune.is_empty():
		_vs_tune = _consts(MP_TUNING_PATH)
	var letters: Variant = _vs_tune.get("TEAM_LETTERS")
	if letters is Array and t >= 1 and t <= (letters as Array).size():
		return str((letters as Array)[t - 1])
	return String.chr(64 + clampi(t, 1, 26))


static func _team_entry(teams: Dictionary, t: int) -> Dictionary:
	var e: Variant = teams.get(t, teams.get(str(t), {}))
	return e if e is Dictionary else {}


static func _team_players(teams: Dictionary, t: int) -> Array:
	var list: Variant = _team_entry(teams, t).get("players", [])
	var out: Array = []
	for v: Variant in (list as Array if list is Array else []):
		out.append(int(v))
	out.sort()
	return out


static func _int_keys(d: Dictionary) -> Array:
	var out: Array = []
	for k in d.keys():
		out.append(int(k))
	out.sort()
	return out


## Eigenes Team: score().players[own].team, sonst START/Trupp
func _vs_own_team(s: Dictionary, own: int) -> int:
	var ps: Variant = s.get("players", {})
	if ps is Dictionary:
		var e: Variant = (ps as Dictionary).get(own, (ps as Dictionary).get(str(own), {}))
		if e is Dictionary and (e as Dictionary).has("team"):
			return int((e as Dictionary)["team"])
	return _team_of(own)


## Name einer Seite: „P<n>“, wenn by_player und das Team genau einen Spieler hat, sonst der Teambuchstabe
func _team_label(teams: Dictionary, t: int, by_player: bool) -> String:
	var players := _team_players(teams, t)
	if by_player and players.size() == 1:
		return "P%d" % int(players[0])
	return _team_letter(t)


## Seiten der Wertung nach Team (siehe _vs_score_text); eigene Seite voll, fremde Alpha 0,8, ausgeschiedene grau
func _vs_team_sides(s: Dictionary, teams: Dictionary, own: int) -> String:
	var order := _int_keys(teams)
	var mine := _vs_own_team(s, own)
	var ffa := bool(s.get("ffa", false)) or order.size() > 2
	var duel := order.size() == 2 and _team_players(teams, order[0]).size() == 1 and _team_players(teams, order[1]).size() == 1
	var parts: PackedStringArray = []
	for i in order.size():
		var t: int = order[i]
		var e := _team_entry(teams, t)
		var out := bool(e.get("out", false))
		var alive := int(e.get("alive", 0))
		var label := _team_label(teams, t, duel or ffa)
		if _team_has_hcp(teams, t):
			label += "[font_size=%d]%s[/font_size]" % [SERIES_SIZE, TXT_HCP_MARK]   # E4a (2026-11-23), 3.6: kleines „H“
		var txt := ""
		if ffa:
			txt = "%s %s" % [label, "OUT" if out else str(alive)]
		elif i == 0:
			txt = "%s %d" % [label, alive]
		else:
			txt = "%d %s" % [alive, label]
		var col: Color = COL_GONE if out else Color(_team_color(t), 1.0 if t == mine else 0.8)
		parts.append("[color=#%s]%s[/color]" % [col.to_html(col.a < 1.0), txt])
	return (" · " if ffa else " – ").join(parts)


## Serienzeile nach Team: „SERIES A 1 – 0 B · GAME 2“, 1v1 „SERIES 1 – 0 · GAME 2“ (E1), FFA „FIRST TO 2 · P1 1 · P3 1“
func _vs_series_line(s: Dictionary, series: Dictionary, teams: Dictionary) -> String:
	var order := _int_keys(teams)
	var wins: Variant = series.get("wins", {})
	var game := int(series.get("game", 1))
	if bool(s.get("ffa", false)) or order.size() > 2:
		var target := int(series.get("target", _vs_tune.get("SERIES_WINS", 2)))
		var parts: PackedStringArray = ["FIRST TO %d" % target]
		for t: int in order:
			var w := _wins(wins, t)
			if w > 0:
				parts.append("%s %d" % [_team_label(teams, t, true), w])
		return " · ".join(parts)
	if order.size() < 2:
		return "GAME %d" % game
	var a: int = order[0]
	var b: int = order[1]
	if _team_players(teams, a).size() == 1 and _team_players(teams, b).size() == 1:
		return "SERIES %d – %d · GAME %d" % [_wins(wins, a), _wins(wins, b), game]
	return "SERIES %s %d – %d %s · GAME %d" % [_team_letter(a), _wins(wins, a), _wins(wins, b), _team_letter(b), game]


## G11: kleine Zeile „SPECTATING P3“ unter der Wertung, solange main.spectate_player > 0 (leer sonst)
func _spectating_line() -> String:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var raw: Variant = (main as Object).get("spectate_player") if main != null and is_instance_valid(main) else null
	var p := int(raw) if raw != null else 0
	if p != _spectating:
		if p > 0:
			_e2_st["spectating_shown"] += 1
		_spectating = p
	if p <= 0:
		return ""
	# E4a (2026-11-23), 3.4: zeigt die Zeile eine FREMDE Seite (eigene Seite aus), dann mit ihrem Teambuchstaben in ihrer Farbe
	var own := _own_player()
	var tp := _team_of(p)
	if tp > 0 and tp != _team_of(own):
		return "\n[font_size=%d][color=#%s]%s[/color][/font_size]" % [SERIES_SIZE, _team_color(tp).to_html(false),
				TXT_SPECTATING_SIDE % [p, "TEAM " + _team_letter(tp)]]
	return "\n[font_size=%d][color=#%s]%s[/color][/font_size]" % [SERIES_SIZE, HoloStyle.COL_CYAN.to_html(false), TXT_SPECTATING % p]


## G9: Mitspieler im Spiel – letzter Schnappschuss älter als UNSTABLE_MS? (vor dem ersten Paket nie)
func _stale_packets() -> bool:
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var rep: Variant = (main as Object).get("net_replicator") if main != null and is_instance_valid(main) else null
	if rep == null or not is_instance_valid(rep):
		return false
	var last: Variant = (rep as Object).get("last_packet_ms")
	if last == null or int(last) <= 0:
		return false
	return Time.get_ticks_msec() - int(last) > UNSTABLE_MS


## CONNECTION UNSTABLE an/aus: eigene goldene Zeile unten rechts, die Pingtafel steht so lange eine Zeile höher
func _show_unstable(on: bool) -> void:
	if not on:
		if _unstable != null and _unstable.visible:
			_unstable.visible = false
			_ping.offset_bottom = -MARGIN
			_ping.offset_top = -MARGIN - 80.0
		return
	if _unstable == null:
		_unstable = _label("UnstableLabel", PING_SIZE)
		_unstable.text = TXT_UNSTABLE
		_unstable.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_unstable.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_unstable.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_unstable.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_unstable.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_unstable.offset_right = -MARGIN
		_unstable.offset_bottom = -MARGIN
		_unstable.offset_left = -MARGIN - 220.0
		_unstable.offset_top = -MARGIN - UNSTABLE_LIFT
		_unstable.add_theme_color_override("font_color", COL_FAIR)
		_unstable.visible = false
	if not _unstable.visible:
		_unstable.visible = true
		_e2_st["unstable_shown"] += 1
		_ping.offset_bottom = -MARGIN - UNSTABLE_LIFT
		_ping.offset_top = -MARGIN - 80.0 - UNSTABLE_LIFT


## E4a (2026-11-23), 3.6/4: hat ein Spieler des Teams t ein HANDICAP? (START players[i].handicap ≠ {100, 0}; nur Anzeige – einmal je
## Partie-Knoten gelesen, die Spieler des Teams aus score().teams[t].players)
func _team_has_hcp(teams: Dictionary, t: int) -> bool:
	if not _hcp_read:
		_hcp_read = true
		var main: Variant = _main_ref.get_ref() if _main_ref != null else null
		var start: Variant = (main as Object).get("net_start") if main != null and is_instance_valid(main) else null
		var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
		for e: Variant in (list as Array if list is Array else []):
			if not (e is Dictionary) or not ((e as Dictionary).get("handicap") is Dictionary):
				continue
			var h: Dictionary = (e as Dictionary)["handicap"]
			if int(h.get("health", 100)) != 100 or int(h.get("agents", 0)) != 0:
				_start_hcp[int((e as Dictionary).get("player", 0))] = true
	if _start_hcp.is_empty():
		return false
	for p: int in _team_players(teams, t):
		if _start_hcp.has(p):
			return true
	return false


# ==============================================================================
#  ONSLAUGHT (2026-11-24): WERTUNG, SPLASH, KISTE, MARKEN, TOASTS, BANNER (Vertrag scratchpad onslaught/VERTRAG.md 7, S4, S7)
# ==============================================================================
## QUELLE     der Partie-Knoten „MatchOnslaught“ (main.get_node_or_null, has_method/has_signal – nie preload). Angebunden, sobald er unter
##            main erscheint (main.child_entered_tree: _net_make_node setzt den Namen, hängt ein und ruft erst danach setup – so geht kein
##            Signal bei GO verloren), sonst im 2-Hz-Takt (_refresh_ons). Kein Versus-Weg: der Knoten hat kein score()/fog_hidden.
## WERTUNG    OnsScore oben Mitte (Platz VERSUS_TOP), aus ons_score() im 2-Hz-Takt: prep „ONSLAUGHT · WAVE 1 IN 0:12“, wave „WAVE 4 ·
##            6 LEFT · KILLS 37“ (Bosswelle: rot „BOSS · WAVE 5“), break „WAVE 4 CLEARED · NEXT 0:14 · KILLS 37“ (vor einer Bosswelle rot
##            „BOSS IN 0:24“), rechts klein grau „BEST 112“. Darunter EINE kleine Zeile: Koop „P1 21 · P2 16“ (eigene Zahl in der
##            Fraktionsfarbe, der alleinige Führende mit ★, Gegangene grau) und gold „SUPPLY DROP INBOUND“ (Bereich) bzw. „SUPPLY DROP ·
##            0:58“ (Bake steht); ist der eigene Trupp tot und das Team spielt weiter, zusätzlich „YOUR SQUAD IS DOWN – PRESS 6 TO WATCH A
##            PARTNER“. Uhren zählen beim Mitspieler zwischen zwei o_state selbst herunter (_ons_left) und stehen in der Pause still.
## SPLASH     OnsSplash Bildmitte (ONS_SPLASH_TOP), ONS_SPLASH_S lang (Signal splash, beide Rollen): groß „WAVE 5“, darunter die Ansage;
##            Bosswelle rot, sonst cyan; kurzer Zoom beim Erscheinen.
## KISTE      Minikarte über minimap.ons_mark: goldener Bereichsring r CRATE_AREA_M bis zur Landung, dann blinkendes Quadrat am Beampunkt –
##            Quelle der Wahrheit ist ons_score().crate (2 Hz, Wechsel löst ab, leer räumt weg); das Signal marks setzt dieselben Marken
##            sofort, dazu die Nachzügler ("straggler", rote Ringe). Leere Punktliste = Marken dieser Art weg.
## TOASTS     Signal toast (nur beim Besitzer: DOUBLE/TRIPLE KILL gold; AMMO RESTOCKED gibt es seit 2026-11-25 nicht mehr) → hud.notoriety_banner.post; diese Meldungen
##            gleiten unter die Wertung (_vs_toasts_to wie im Versus).
## BANNER     Signal banner → mission_hud.post_banner (_on_vs_banner; u. a. „P2 WANTS TO END THE RUN (1/2)“).
## Der Endschirm (over.kind "onslaught") steht in mission_hud._ons_end (eine Stelle) – solange er steht, ist hier alles aus. Kein print je
## Bild; Zähler in ons_stats().
const ONS_NODE := "MatchOnslaught"
const ONS_NAME := &"MatchOnslaught"   # derselbe Name als StringName (Vergleich je neuem Kind von main)
const ONS_PLAN_PATH := "res://scripts/data/onslaught_plan.gd"   # CRATE_AREA_M (BOSS_EVERY, falls vorhanden) – per load(), nur gelesen
const ONS_AREA_M := 17.0              # Rückfall für onslaught_plan.CRATE_AREA_M
const ONS_BOSS_EVERY := 5             # Rückfall: jede fünfte Welle ist eine Bosswelle (Regelkarte)
const ONS_AREA_MARK_S := 120.0        # so lange steht ein Bereichsring höchstens (die Landung löst ihn vorher ab)
const ONS_SMALL := 12
const ONS_SPLASH_S := 2.0
const ONS_SPLASH_TOP := 0.36          # Anteil der Bildhöhe für die Mitte des Splash (unter den Meldungen, über den Agenten der Bildmitte)
const ONS_SPLASH_SIZE := 46
const ONS_SPLASH_SUB := 18
const ONS_TOAST_S := 2.5
const COL_ONS_BOSS := Color(1.0, 0.28, 0.22)
const COL_ONS_BEST := Color(0.62, 0.64, 0.72)
const COL_ONS_AMMO := Color(0.45, 1.0, 0.6)
const TXT_ONS_PREP := "ONSLAUGHT · WAVE %d IN %s"
const TXT_ONS_WAVE := "%s · %d LEFT · KILLS %d"
const TXT_ONS_WAVE_HEAD := "WAVE %d"
const TXT_ONS_BOSS_HEAD := "BOSS · WAVE %d"
const TXT_ONS_BREAK := "WAVE %d CLEARED · %s · KILLS %d"
const TXT_ONS_NEXT := "NEXT %s"
const TXT_ONS_BOSS_NEXT := "BOSS IN %s"
const TXT_ONS_OVER := "WAVE %d · KILLS %d"
const TXT_ONS_BEST := "BEST %d"
const TXT_ONS_INBOUND := "SUPPLY DROP INBOUND"
const TXT_ONS_DROP := "SUPPLY DROP · %s"
const TXT_ONS_DOWN := "YOUR SQUAD IS DOWN – PRESS 6 TO WATCH A PARTNER"
const TXT_ONS_LEAD := "★"
var _ons: WeakRef = null
var _ons_label: RichTextLabel = null
var _ons_splash: VBoxContainer = null
var _ons_splash_title: Label = null
var _ons_splash_sub: Label = null
var _ons_splash_tween: Tween = null
var _ons_clock := {}                  # Uhr ("next"/"crate") -> [Rohwert, gezeigt, ms] (_ons_left)
var _ons_crate_key := ""              # Kiste beim letzten Abgleich mit der Minikarte ("" = keine)
var _ons_plan := {}                   # Konstanten von onslaught_plan.gd (einmal gelesen; {"-": true} = Datei fehlt)
var _ons_st := {"attached": 0, "splashes": 0, "toasts": 0, "marks": 0, "crate_syncs": 0}


## setup: auf neue Kinder von main hören (siehe QUELLE); steht der Knoten schon, gleich anbinden
func _ons_watch(main: Node) -> void:
	if main == null or not is_instance_valid(main):
		return
	if not main.child_entered_tree.is_connected(_on_main_child):
		main.child_entered_tree.connect(_on_main_child)
	var m: Node = main.get_node_or_null(ONS_NODE)
	if m != null:
		_ons_attach(m)


func _on_main_child(node: Node) -> void:
	if node.name == ONS_NAME:
		_ons_attach(node)


## Signale des Partie-Knotens verbinden – einmal je Knoten
func _ons_attach(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if _ons != null and _ons.get_ref() == node:
		return
	_ons = weakref(node)
	_ons_crate_key = ""
	_ons_clock.clear()
	var calls := {"banner": _on_vs_banner, "splash": _on_ons_splash, "toast": _on_ons_toast, "marks": _on_ons_marks}
	for sig: String in calls.keys():
		if node.has_signal(sig) and not node.is_connected(sig, calls[sig]):
			node.connect(sig, calls[sig])
	_ons_st["attached"] += 1


## Zähler (Test): Anbindungen, Splashes, Toasts, Marken, Kistenabgleiche; dazu die gezeigte Zeile und der Splash
func ons_stats() -> Dictionary:
	var out := _ons_st.duplicate()
	out["attached_now"] = _ons != null and _ons.get_ref() != null
	out["line"] = _ons_label.text if _ons_label != null and _ons_label.visible else ""
	out["splash"] = _ons_splash_title.text if _ons_splash != null and _ons_splash.visible else ""
	return out


func _ons_node() -> Node:
	var w: Variant = _ons.get_ref() if _ons != null else null
	if w != null and is_instance_valid(w) and not (w as Node).is_queued_for_deletion():
		return w as Node
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	if main == null or not is_instance_valid(main):
		return null
	return (main as Node).get_node_or_null(ONS_NODE)


func _ons_score_now() -> Dictionary:
	var m := _ons_node()
	if m == null or not m.has_method("ons_score"):
		return {}
	var s: Variant = m.call("ons_score")
	return s if s is Dictionary else {}


## 2 Hz (aus _refresh): Wertungszeile samt kleiner Zeile, Kistenmarke, Lage der Meldungen; ohne Knoten bzw. mit Endschirm aus
func _refresh_ons() -> void:
	var m := _ons_node()
	if m == null or not m.has_method("ons_score"):
		_ons_hide()
		return
	_ons_attach(m)
	if _end_up(_main_ref.get_ref() if _main_ref != null else null):
		_ons_hide()
		return
	var s := _ons_score_now()
	if s.is_empty():
		_ons_hide()
		return
	if _ons_label == null:
		_ons_label = _rich("OnsScore", VERSUS_SIZE)
		_ons_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_ons_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_ons_label.offset_left = -340.0
		_ons_label.offset_right = 340.0
		_ons_label.offset_top = VERSUS_TOP
		_ons_label.offset_bottom = VERSUS_TOP + 26.0
	_ons_label.text = "[center]%s%s[/center]" % [_ons_main_text(s), _ons_small_text(s, _own_player())]
	_ons_label.visible = true
	_ons_sync_crate(s)
	_ons_place_toasts()


func _ons_hide() -> void:
	if _ons_label == null or not _ons_label.visible:
		return
	_ons_label.visible = false
	_vs_toasts_to(-1.0)


## Meldungen (notoriety_banner) unter die Wertung – wie _vs_place_toasts
func _ons_place_toasts() -> void:
	if _ons_label == null or not _ons_label.visible:
		return
	var bottom := maxf(_ons_label.get_rect().end.y, _ons_label.position.y + float(_ons_label.get_content_height()))
	_vs_toasts_to(bottom + TOAST_GAP)


## Hauptzeile nach Phase (siehe Abschnittskopf), rechts klein der Bestwert
func _ons_main_text(s: Dictionary) -> String:
	var wave := int(s.get("wave", 0))
	var kills := int(s.get("kills", 0))
	var text := ""
	match str(s.get("phase", "")):
		"prep":
			text = TXT_ONS_PREP % [maxi(wave, 1), _ons_mmss(_ons_left("next", float(s.get("next_in", 0.0))))]
		"wave":
			var head := TXT_ONS_WAVE_HEAD % wave
			if bool(s.get("boss", false)):
				head = "[color=#%s]%s[/color]" % [COL_ONS_BOSS.to_html(false), TXT_ONS_BOSS_HEAD % wave]
			text = TXT_ONS_WAVE % [head, int(s.get("left", 0)), kills]
		"break":
			var clock := _ons_mmss(_ons_left("next", float(s.get("next_in", 0.0))))
			var nxt := TXT_ONS_NEXT % clock
			if _ons_boss_wave(wave + 1):
				nxt = "[color=#%s]%s[/color]" % [COL_ONS_BOSS.to_html(false), TXT_ONS_BOSS_NEXT % clock]
			text = TXT_ONS_BREAK % [wave, nxt, kills]
		_:
			text = TXT_ONS_OVER % [maxi(wave, 1), kills]
	var best: Variant = s.get("best")
	if best is Dictionary and not (best as Dictionary).is_empty():
		text += "   [font_size=%d][color=#%s]%s[/color][/font_size]" % [ONS_SMALL, COL_ONS_BEST.to_html(false),
				TXT_ONS_BEST % int((best as Dictionary).get("kills", 0))]
	return text


## Kleine Zeile(n): Koop-Stand und Kiste (eine Zeile), darunter nur bei eigenem Ausfall „YOUR SQUAD IS DOWN …“
func _ons_small_text(s: Dictionary, own: int) -> String:
	var raw: Variant = s.get("players")
	var players: Dictionary = raw if raw is Dictionary else {}
	var parts: PackedStringArray = []
	if not bool(s.get("solo", players.size() <= 1)) and players.size() > 1:
		parts.append(_ons_coop_text(players, own))
	var crate := _ons_crate_text(s)
	if crate != "":
		parts.append(crate)
	var lines: PackedStringArray = []
	if not parts.is_empty():
		lines.append("   ·   ".join(parts))
	if str(s.get("phase", "")) != "over" and _ons_squad_down(players, own):
		lines.append("[color=#%s]%s[/color]" % [COL_RECAP.to_html(false), TXT_ONS_DOWN])
	if lines.is_empty():
		return ""
	return "\n[font_size=%d]%s[/font_size]" % [ONS_SMALL, "\n".join(lines)]


## „P1 21 · P2 16“ nach Spielernummer; eigene Zahl in der Fraktionsfarbe, Gegangene grau, der alleinige Führende mit ★
func _ons_coop_text(players: Dictionary, own: int) -> String:
	var order := _int_keys(players)
	var top := 0
	var tops := 0
	for p: int in order:
		var k := int(_ons_entry(players, p).get("kills", 0))
		if k > top:
			top = k
			tops = 1
		elif k == top and k > 0:
			tops += 1
	var parts: PackedStringArray = []
	for p: int in order:
		var e := _ons_entry(players, p)
		var k := int(e.get("kills", 0))
		var txt := "P%d %d" % [p, k]
		if top > 0 and tops == 1 and k == top:
			txt = TXT_ONS_LEAD + txt
		if p == own:
			txt = "[color=#%s]%s[/color]" % [PlayerFaction.color(PlayerFaction.current).to_html(false), txt]
		elif bool(e.get("left", false)):
			txt = "[color=#%s]%s[/color]" % [COL_GONE.to_html(false), txt]
		parts.append(txt)
	return " · ".join(parts)


static func _ons_entry(players: Dictionary, p: int) -> Dictionary:
	var e: Variant = players.get(str(p), players.get(p, {}))
	return e if e is Dictionary else {}


## Kistenzeile: Bereich → „SUPPLY DROP INBOUND“, Bake steht → „SUPPLY DROP · 0:58“ (gold); keine Kiste → ""
func _ons_crate_text(s: Dictionary) -> String:
	var c: Variant = s.get("crate")
	if not (c is Dictionary) or (c as Dictionary).is_empty():
		_ons_clock.erase("crate")
		return ""
	var text := TXT_ONS_INBOUND
	if not bool((c as Dictionary).get("area", false)):
		text = TXT_ONS_DROP % _ons_mmss(_ons_left("crate", float((c as Dictionary).get("left_s", 0.0))))
	return "[color=#%s]%s[/color]" % [HoloStyle.COL_GOLD.to_html(false), text]


## Eigener Trupp ohne Lebende, ein anderer Spieler hat noch welche (ons_score().players[p].alive)
func _ons_squad_down(players: Dictionary, own: int) -> bool:
	if players.size() < 2:
		return false
	var mine := _ons_entry(players, own)
	if mine.is_empty() or int(mine.get("alive", 1)) > 0:
		return false
	for p: int in _int_keys(players):
		if p != own and int(_ons_entry(players, p).get("alive", 0)) > 0:
			return true
	return false


## Restzeit einer Uhr: ändert sich der Rohwert nicht (Mitspieler zwischen zwei o_state), zählt sie selbst herunter – nicht in der Pause
func _ons_left(key: String, raw: float) -> float:
	var now := Time.get_ticks_msec()
	var e: Variant = _ons_clock.get(key)
	if not (e is Array) or absf(raw - float((e as Array)[0])) > 0.001:
		_ons_clock[key] = [raw, raw, now]
		return raw
	var shown := float((e as Array)[1])
	if not get_tree().paused:
		shown = maxf(0.0, shown - float(now - int((e as Array)[2])) / 1000.0)
	_ons_clock[key] = [raw, shown, now]
	return shown


static func _ons_mmss(seconds: float) -> String:
	var t := maxi(0, ceili(seconds))
	return "%d:%02d" % [t / 60, t % 60]


## Konstanten von onslaught_plan.gd einmal lesen (fehlt die Datei: Rückfallwerte, kein zweiter Versuch)
func _ons_plan_read() -> void:
	if not _ons_plan.is_empty():
		return
	_ons_plan = _consts(ONS_PLAN_PATH)
	if _ons_plan.is_empty():
		_ons_plan = {"-": true}


func _ons_area() -> float:
	_ons_plan_read()
	return float(_ons_plan.get("CRATE_AREA_M", ONS_AREA_M))


func _ons_boss_wave(n: int) -> bool:
	_ons_plan_read()
	var every := int(_ons_plan.get("BOSS_EVERY", ONS_BOSS_EVERY))
	return every > 0 and n > 0 and n % every == 0


## Weltpunkt aus Vector3, Vector2 (x|z) oder [x, z] / [x, y, z]; sonst Vector3.INF
static func _ons_vec(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v is Vector2:
		return Vector3((v as Vector2).x, 0.0, (v as Vector2).y)
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v
		if a.size() == 2:
			return Vector3(float(a[0]), 0.0, float(a[1]))
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.INF


## Kiste aus ons_score() an die Minikarte – nur bei Wechsel (Bereich ↔ Beampunkt, anderer Ort, weg)
func _ons_sync_crate(s: Dictionary) -> void:
	var c: Variant = s.get("crate")
	var cd: Dictionary = c if c is Dictionary else {}
	var at := _ons_vec(cd.get("pos")) if not cd.is_empty() else Vector3.INF
	var area := bool(cd.get("area", false))
	var key := ""
	if at != Vector3.INF:
		key = "%s %d %d" % ["A" if area else "B", roundi(at.x * 2.0), roundi(at.z * 2.0)]
	if key == _ons_crate_key:
		return
	var mm: Variant = _vs_minimap()
	if mm == null or not (mm as Object).has_method("ons_mark"):
		return
	_ons_crate_key = key
	_ons_st["crate_syncs"] += 1
	if key == "":
		(mm as Object).call("ons_mark", "crate", Vector3.ZERO, 0.0)   # 0 s = Kistenmarken weg
	elif area:
		(mm as Object).call("ons_mark", "crate_area", at, ONS_AREA_MARK_S, _ons_area())
	else:
		(mm as Object).call("ons_mark", "crate", at, maxf(float(cd.get("left_s", 0.0)), 5.0) + 1.0)


## Signal marks(kind, points, seconds) – "crate_area" als Ring r CRATE_AREA_M, sonst Marken; keine Punkte = diese Art weg
func _on_ons_marks(kind, points, seconds) -> void:
	var mm: Variant = _vs_minimap()
	if mm == null or not (mm as Object).has_method("ons_mark"):
		return
	var k := str(kind)
	var secs := float(seconds) if seconds is float or seconds is int else 0.0
	var list: Array = []
	if points is Array or points is PackedVector3Array or points is PackedVector2Array:
		for v: Variant in points:
			var at := _ons_vec(v)
			if at != Vector3.INF:
				list.append(at)
	if list.is_empty() or secs <= 0.0:
		(mm as Object).call("ons_mark", k, Vector3.ZERO, 0.0)
		return
	var r := _ons_area() if k == "crate_area" else 0.0
	for at: Vector3 in list:
		(mm as Object).call("ons_mark", k, at, secs, r)
	_ons_st["marks"] += list.size()


## Signal splash(title, sub) – Wellenbeginn, beide Rollen
func _on_ons_splash(title, sub) -> void:
	if _ons_splash == null:
		_make_ons_splash()
	var head := str(title)
	var boss := bool(_ons_score_now().get("boss", false)) or _ons_boss_wave(head.to_int())
	_ons_splash_title.text = head
	_ons_splash_title.add_theme_color_override("font_color", COL_ONS_BOSS if boss else HoloStyle.COL_CYAN)
	_ons_splash_sub.text = str(sub) if sub != null else ""
	_ons_splash_sub.visible = _ons_splash_sub.text != ""
	_ons_splash_tween = _fade(_ons_splash, _ons_splash_tween, ONS_SPLASH_S)
	_ons_splash.pivot_offset = _ons_splash.size * 0.5
	_ons_splash.scale = Vector2(1.1, 1.1)
	var pop := create_tween()
	pop.tween_property(_ons_splash, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ons_st["splashes"] += 1


func _make_ons_splash() -> void:
	_ons_splash = VBoxContainer.new()
	_ons_splash.name = "OnsSplash"
	_ons_splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ons_splash.alignment = BoxContainer.ALIGNMENT_CENTER
	_ons_splash.add_theme_constant_override("separation", 0)
	_ons_splash.anchor_left = 0.0
	_ons_splash.anchor_right = 1.0
	_ons_splash.anchor_top = ONS_SPLASH_TOP
	_ons_splash.anchor_bottom = ONS_SPLASH_TOP
	_ons_splash.offset_left = 0.0
	_ons_splash.offset_right = 0.0
	_ons_splash.offset_top = -50.0
	_ons_splash.offset_bottom = 50.0
	_ons_splash.visible = false
	add_child(_ons_splash)
	_ons_splash_title = _ons_splash_label("OnsSplashTitle", "title", ONS_SPLASH_SIZE, 8)
	_ons_splash_sub = _ons_splash_label("OnsSplashSub", "tracked", ONS_SPLASH_SUB, 5)
	_ons_splash_sub.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))


func _ons_splash_label(node_name: String, font_kind: String, font_size: int, outline: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", HoloStyle.font(font_kind))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override("outline_size", outline)
	_ons_splash.add_child(label)
	return label


## Signal toast(text) – nur beim Besitzer: DOUBLE/TRIPLE KILL gold (andere Texte grün), als Meldung unter der Wertung
func _on_ons_toast(text) -> void:
	var t := str(text)
	if t == "":
		return
	var main: Variant = _main_ref.get_ref() if _main_ref != null else null
	var hud: Variant = (main as Object).get("hud") if main != null and is_instance_valid(main) else null
	var banner: Variant = (hud as Object).get("notoriety_banner") if hud != null and is_instance_valid(hud) else null
	if banner == null or not is_instance_valid(banner) or not (banner as Object).has_method("post"):
		return
	var col: Color = HoloStyle.COL_GOLD if t.contains("KILL") else COL_ONS_AMMO
	(banner as Object).call("post", t, col, ONS_TOAST_S)
	_ons_st["toasts"] += 1
