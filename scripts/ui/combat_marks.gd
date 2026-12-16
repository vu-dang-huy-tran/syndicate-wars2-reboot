extends Node3D
## combat_marks.gd – WARNUNGEN, ZÜNDERRINGE, UNDER FIRE UND TODES-RÜCKBLICK IN JEDEM SPIEL. EIN REGELWERK (E-R) (2026-11-23), Vertrag
## scratchpad er/VERTRAG.md 2.4 (W1–W7), 4.5, 7. Entstanden aus versus_marks.gd (Versus 0.9 (E1) (2026-11-22), e1 7/A1/A5/A16) – die
## Datei ist gelöscht. Knoten „CombatMarks“ unter main, in JEDEM Spiel und in beiden Rollen: main._build_world legt ihn an und ruft
## setup(main, net). Regeln rechnet er nie (das tut CombatRules dort, wo main.combat_rules steht) – er ZEIGT nur, und nur für den
## LOKALEN Spieler.
## QUELLEN
##   Einzelspieler/Host   CombatRules (main.combat_rules) direkt: lock_changed, warned, hit_recorded, agent_down. Gehört Ziel bzw.
##                        Opfer dem lokalen Spieler, wird hier gezeigt; gehört es einem anderen Spieler (Koop-Host), gehen LOCK und
##                        Rakete über event_host.vs_lock/vs_warn (Typen 86/87, Suche wie match_versus._event_host) an seinen Besitzer
##                        und der Rückblick als TOAST mit dem Tonschlüssel RECAP_SOUND (notoriety_banner.post_for) – kein neuer Typ.
##   Versus ab GO         attach_match(MatchVersus) trennt lock_changed/warned/agent_down (MatchVersus verteilt sie nebelgerecht als
##                        warn_shown, den Rückblick zeigt net_hud aus kill_feed – Text aus recap_text) und hört warn_shown/ping_shown/
##                        hit_shown wie VersusMarks; ruft net_hud.vs_attach. hit_recorded bleibt beim Host (UNDER FIRE).
##   Koop-Mitspieler      ohne CombatRules und ohne MatchVersus: net_on_event(type, d) aus event_client (VS_LOCK/VS_WARN) und
##                        net_recap(text) aus event_client._toast (RECAP_SOUND) – dieselbe Rückblick-Zeile wie beim Host.
## ZEICHNEN
##   SNIPER LOCK      rote Laserlinie von der Mündung des Schützen zur Brust des eigenen Agenten, solange der LOCK besteht (on/off;
##                    eine neue Meldung mit on rückt die Mündung nach). Gezeichnet wie das Laservisier (effects/laser_sight.gd): ein zur
##                    Kamera gedrehtes Band mit dem Shader scan_laser, additiv, HDR – es leuchtet im Glow. Breite LOCK_WIDTH 0,03 m, nie
##                    schmaler als LOCK_MIN_PX Bildpunkte des 3D-Bildes (die Stadt rendert in halber Auflösung, bei Zoom 36 und 1080p
##                    wären 0,03 m nur 0,6 Bildpunkte – die Linie zerfiele zu Punkten).
##   KACHEL-WARNUNG   Meta vs_warn {"t": Text, "until": ms} am eigenen Agenten: TXT_LOCK bis zum off, TXT_MISSILE „s“ Sekunden
##                    (mindestens GameRules.MISSILE_WARN_MIN_S); laufen beide, steht die Rakete vorn. agent_panel.gd zeichnet daraus
##                    den roten Streifen (über seine Änderungsmarke, kein Bild-für-Bild-Zeichnen).
##   ZÜNDERRINGE      TICK_HZ aus main.combat.vs_fuse_points(out) – die Liste ist schon nebelgefiltert (feindliche Ladungen erst bei
##                    Sicht): roter Bodenring r GameRules.FUSE_RING_M je scharfer HE/Ion/Remote (eigene und NPC-Ladungen immer). Die Remote
##                    eines FEINDES (andere Seite, _players_hostile – nie die des Koop-Partners) blinkt mit BLINK_HZ, solange ein eigener
##                    lebender Agent höchstens GameRules.REMOTE_BLINK_M entfernt steht.
##   UNDER FIRE       Meta &"under_fire" = bis ms (int) am eigenen Agenten, solange ihn in den letzten GameRules.UNDER_FIRE_MS ein Agent
##                    oder Gefolgsmann einer FREMDEN Seite mit Schaden getroffen hat (G5): Host/Einzelspieler aus hit_recorded,
##                    Mitspieler aus hit_shown. agent_panel.gd zeigt daraus am Medikit-Knopf „UNDER FIRE – 40“; der 5-Hz-Takt räumt
##                    abgelaufene Metas ab (ohne Meta kostet die Kachel ein has_meta).
##   RÜCKBLICK        net_recap(text): eigenes Label „DeathRecap“ in einer CanvasLayer (Ebene RECAP_LAYER wie net_hud), unten mittig,
##                    Unterkante RECAP_BOTTOM über dem Rand – steht eine Durchsage, rückt er wie in net_hud über Chat und Durchsagen –,
##                    RECAP_S lang. Der Text kommt NUR aus recap_text(d); auch net_hud nimmt ihn von hier (eine Textquelle).
##   PING             ping_shown wird nur gezählt (Kreise und Sweep-Punkte zeichnet die Minikarte über net_hud).
## KOSTEN (≤ 0,05 ms/Bild): ohne Warnung, Ladung und Rückblick nur der Uhrvergleich je Bild und die 5-Hz-Abfrage; die Linie wird nur
## gebaut, solange ein LOCK besteht, die Ringe sind feste Netze aus einem Vorrat (nur Lage/Material ändern sich), der Rückblick folgt
## Chat/Durchsagen nur, solange er steht. stats() für den Test. Kein print je Bild, keine Zufallszahl, keine neue ID, Dictionaries nur
## mit int-/String-Schlüsseln.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 6.5 (G4, G11) – Abschnitt am Dateiende:
##   TREFFER-QUITTUNG  confirm_hit(victim_id, head): kurzer Ton (Kopf eigener Ton, höchstens einer je CONFIRM_GAP_MS) und ein
##                     FLASH_MS kurzes Aufblitzen auf Brusthöhe des Opfers. Host/Einzelspieler aus hit_recorded (Schütze = lokaler
##                     Spieler, Opfer ein FEINDLICHER Agent, Schaden > 0 – im Einzelspieler gibt es keinen, also nie), Mitspieler aus
##                     event_client. Blitz = kleine Kugel mit materials.emissive (dieselbe Shader-Art wie die Auswahlringe, nicht
##                     additiv, kein Schatten), einmal in setup angelegt und versteckt; Töne in setup geladen (fehlt eine Datei: still).
##   LETZTER ALARM     last_alarm() = {"pos", "ms"} des letzten Treffers auf einen eigenen Agenten durch eine fremde Seite oder einen
##                     NPC, einer eigenen Warnung (LOCK/MISSILE an) oder eines eigenen Verlusts; älter als ALARM_MAX_MS → {}. main
##                     springt mit zweimal Leertaste dorthin (G11) – auch im Einzelspieler.

const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")
const Names = preload("res://scripts/data/names.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const GameRules = preload("res://scripts/data/game_rules.gd")   # EIN REGELWERK (E-R): Werte per preload (VERTRAG 1)
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const SHADER := preload("res://shaders/scan_laser.gdshader")   # derselbe Shader wie Laservisier und Polizei-Scanner

const TICK_HZ := 5.0
const TXT_LOCK := "SNIPER LOCK"
const TXT_MISSILE := "MISSILE INBOUND"
const TXT_CITY := "THE CITY"
const TXT_UNKNOWN := "????"
const KIND_LOCK := "lock"
const KIND_MISSILE := "missile"
const META := &"vs_warn"
const META_FIRE := &"under_fire"
## TOAST-Tonschlüssel „Rückblick-Zeile“: kein Ton – event_client reicht den Text an net_recap (VERTRAG 7)
const RECAP_SOUND := "#recap"
## Spiegel von net_events.gd (VS_LOCK, VS_WARN, WK_MISSILE) – die Datei bleibt im Einzelspieler ungeladen
const EV_VS_LOCK := 86
const EV_VS_WARN := 87
const EV_WK_MISSILE := 1
## Laserlinie: Farbe wie das Laservisier (tiefes Laserrot), warmweißer Kern; die Vertex-Farbe trägt nur 0..1, die Helligkeit steckt
## im Uniform intensity (siehe laser_sight.gd, ACHTUNG-Notiz). Dünne Neonlinie: Energie 2–4 (look-lighting-pipeline), darüber wird sie weiß.
const LOCK_COLOR := Color(1.0, 0.07, 0.05)
const LOCK_CORE := Color(1.0, 0.82, 0.75)
const LOCK_GAIN := 2.6
const LOCK_WIDTH := 0.03         # Breite der Laserlinie (Meter) …
const LOCK_MIN_PX := 2.0         # … aber mindestens so viele Bildpunkte des 3D-Bildes (siehe Kopf)
const LOCK_HOLD_MS := 600000     # LOCK ohne Ende in der Meldung: Kachel-Warnung bis zum off (Notbremse 10 min)
const CHEST_UP := 1.3            # Brust über den Füßen (stehend) …
const CHEST_DOWN := 0.35         # … und liegend
const RING_WIDTH := 0.18         # Bandbreite des Zünderrings (Meter) – bei Zoom 70 und 960×540 noch knapp 2 Bildpunkte
const RING_SIDES := 48
const RING_LIFT := 0.06          # über dem Boden, sonst steckt der Ring im Pflaster
const RING_GAIN := 2.2
const RING_DIM := 0.25           # Blinken: dunkle Phase als Anteil der Helligkeit (der Ring bleibt als Ring lesbar)
const BLINK_HZ := 2.0
## Rückblick – Werte wie net_hud (RECAP_S, RECAP_BOTTOM, RECAP_SIZE, COL_RECAP, FADE_S, Ebene 39 unter MissionHud 40)
const RECAP_S := 4.0
const RECAP_BOTTOM := 200.0
const RECAP_SIZE := 15
const RECAP_LAYER := 39
const RECAP_HALF_W := 470.0
const COL_RECAP := Color(1.0, 0.66, 0.6)
const FADE_S := 0.3
const CHAT_BOTTOM_GAP := 18.0    # Spiegel chat_line.BOTTOM_GAP (wie net_hud)
const CHAT_BANNER_GAP := 24.0    # Spiegel chat_line.BANNER_GAP (wie net_hud)
const RECAP_FOLLOW := 12.0       # so schnell gleitet der Rückblick nach, wenn eine Durchsage kommt oder geht (1/s)

var _main: Node = null
var _rules = null                # main.combat_rules (Einzelspieler/Host), untypisiert; beim Mitspieler null
var _match: WeakRef = null       # MatchVersus nach attach_match (nur Versus)
var _local := 1
var _fuse_r := 0.0               # GameRules.FUSE_RING_M (0 = keine Ringe)
var _blink_m := 0.0              # GameRules.REMOTE_BLINK_M
var _missile_min_s := 0.0        # GameRules.MISSILE_WARN_MIN_S
var _fire_ms := 0                # GameRules.UNDER_FIRE_MS
var _locks := {}                 # Agent-NetId -> {"from": Mündung (Vector3), "shooter": NetId|0}
var _warns := {}                 # Agent-NetId -> {"lock": bis ms, "missile": bis ms}
var _locks_out := {}             # Schützen-NetId -> {"t": Ziel-NetId, "p": Spieler} (LOCK „aus“ an einen anderen Spieler)
var _fire := {}                  # Agent-NetId -> bis ms (Meta under_fire gesetzt)
var _missing := {}               # fehlende Signale: Warnung nur einmal
var _next_tick := 0
var _points: Array = []          # Ausgabe von combat.vs_fuse_points (wiederverwendet)
var _line_mesh := ImmediateMesh.new()
var _line_node: MeshInstance3D = null
var _line_drawn := false
var _line_mat := ShaderMaterial.new()
var _ring_mat := ShaderMaterial.new()
var _ring_dim_mat := ShaderMaterial.new()
var _ring_mesh: ArrayMesh = null
var _ring_pool: Array[MeshInstance3D] = []
var _ring_near: Array[bool] = []  # je Vorratsplatz: blinkende feindliche Remote?
var _ring_used := 0
var _ring_key := ""              # Kennung der gezeigten Ringmenge (Änderung → Vorrat neu belegen)
var _blinking := false
var _blink_on := true
var _recap_layer: CanvasLayer = null
var _recap: Label = null
var _recap_tween: Tween = null
var _recap_lift := 0.0           # so weit steht der Rückblick gerade über RECAP_BOTTOM
var _us_total := 0
var _us_max := 0
var _frames := 0
var _st := {"lock_lines": 0, "missiles": 0, "warn_rx": 0, "warn_skipped": 0, "pings": 0, "sweeps": 0, "ring_sets": 0,
		"meta_writes": 0, "us_signals": 0, "recaps": 0, "recaps_sent": 0, "downs_rx": 0, "under_fire_sets": 0, "hits_rx": 0,
		"locks_fwd": 0, "warns_fwd": 0, "net_events_rx": 0, "attached": 0,
		"confirms": 0, "confirms_head": 0, "confirm_sounds": 0, "flashes": 0, "alarms": 0}   # PARTEIEN + GEFUEHL (E2)


func _init() -> void:
	name = "CombatMarks"


## main._build_world (jedes Spiel, beide Rollen; nach CombatRules): Werte aus game_rules, Netze, direkte Verbindung zu CombatRules,
## falls es hier rechnet. net bleibt ungenutzt (Signatur wie VersusMarks).
func setup(main: Node, _net = null) -> void:
	_main = main
	_local = Squads.LOCAL_PLAYER
	_fuse_r = float(GameRules.FUSE_RING_M)
	_blink_m = float(GameRules.REMOTE_BLINK_M)
	_missile_min_s = float(GameRules.MISSILE_WARN_MIN_S)
	_fire_ms = int(GameRules.UNDER_FIRE_MS)
	_style(_line_mat, LOCK_GAIN)
	_style(_ring_mat, RING_GAIN)
	_style(_ring_dim_mat, RING_GAIN * RING_DIM)
	_line_node = MeshInstance3D.new()
	_line_node.name = "LockLines"
	_line_node.top_level = true   # Eckpunkte in Weltkoordinaten
	_line_node.mesh = _line_mesh
	_line_node.material_override = _line_mat
	_line_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_line_node.extra_cull_margin = 64.0
	add_child(_line_node)
	if _fuse_r > 0.0:
		_ring_mesh = _make_ring_mesh(_fuse_r)
	else:
		push_warning("CombatMarks: GameRules.FUSE_RING_M ≤ 0 – keine Zünderringe")
	_build_confirm()   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Quittungstöne und Treffer-Blitz (versteckt)
	_try_rules()
	_next_tick = Time.get_ticks_msec()


## main bei GO im Versus (VERTRAG 4.5): ab jetzt verteilt MatchVersus LOCK, Raketen und Tod nebelgerecht – die direkten Verbindungen
## zu lock_changed/warned/agent_down gehen, warn_shown/ping_shown/hit_shown kommen wie bei VersusMarks; net_hud hängt sich an, bevor
## die erste Meldung (Regelkarte bei GO) kommt. hit_recorded bleibt (UNDER FIRE der eigenen Agenten beim Host).
func attach_match(m) -> void:
	if m == null or not is_instance_valid(m):
		return
	if _match != null and _match.get_ref() == m:
		return
	_match = weakref(m)
	_locks_out.clear()
	if _rules != null and is_instance_valid(_rules):
		_link_direct(false)
	for pair: Array in [["warn_shown", _on_warn], ["ping_shown", _on_ping], ["hit_shown", _on_hit_shown],
			["kill_feed", _on_kill_feed]]:   # PARTEIEN + GEFUEHL (E2): kill_feed nur für den letzten Alarm (eigener Verlust)
		_link(m, pair[0], pair[1], true)
	var hud: Variant = _main.get("net_hud") if _main != null and is_instance_valid(_main) else null
	if hud != null and is_instance_valid(hud) and (hud as Object).has_method("vs_attach"):
		(hud as Object).call("vs_attach", m)
	_st["attached"] += 1


## Koop-Mitspieler: event_client reicht VS_LOCK (86) / VS_WARN (87) hierher, wenn keine MatchVersus läuft (wie
## match_versus.net_on_event → warn_shown)
func net_on_event(type: int, d: Dictionary) -> void:
	_st["net_events_rx"] += 1
	if type == EV_VS_LOCK:
		_on_warn({"kind": KIND_LOCK, "agent": int(d.get("target", 0)), "on": bool(d.get("on", false)),
				"shooter": int(d.get("shooter", 0)), "from": d.get("muzzle", Vector3.ZERO), "s": 0.0})
	elif type == EV_VS_WARN:
		_on_warn({"kind": KIND_MISSILE if int(d.get("kind", 0)) == EV_WK_MISSILE else "warn", "agent": int(d.get("agent", 0)),
				"on": bool(d.get("on", false)), "shooter": 0, "from": d.get("at", Vector3.ZERO), "s": float(d.get("seconds", 0.0))})


## Rückblick-Zeile zeigen (eigener Verlust; beim Mitspieler aus dem TOAST RECAP_SOUND): RECAP_S lang unten mittig
func net_recap(text: String) -> void:
	if text == "":
		return
	if _recap == null:
		_build_recap()
	_recap.text = text
	_recap_tween = _fade(_recap, _recap_tween, RECAP_S)
	_recap_show()
	_st["recaps"] += 1


## EINE Textquelle des Todes-Rückblicks (auch net_hud._show_recap). d wie CombatRules.agent_down bzw. MatchVersus v_kill:
## "AGENT 3F9A DOWN – P1·2B11 · PULSE LASER · 23 M · 3 HITS IN 2.9 S", NPC "AGENT 3F9A DOWN – ZEALOT 2B11 · UZI · 8 M · 4 HITS IN 2.1 S",
## ohne Täter "AGENT 3F9A DOWN – THE CITY". Hex des Opfers über Names.agent_id (wie die Zielanzeige).
static func recap_text(d: Dictionary) -> String:
	var killer := _killer_text(d)
	var text := "AGENT %s DOWN – %s" % [_hex(int(d.get("victim", 0))), killer]
	if killer == TXT_CITY:
		return text
	# VS PC 1.0 (E3) (2026-11-23), Vertrag e3 10.6: Täter-Platz als Computer gekennzeichnet – „P3·4E10 (CPU)“; das Wort liefert NUR die
	# Sitzung (seat_tag, auch für übernommene Plätze), ohne Sitzung (Einzelspieler) bleibt der Text wie bisher
	var tag := _seat_word(int(d.get("kp", 0)))
	if tag != "":
		text += " (%s)" % tag
	var w := str(d.get("w", ""))
	if w != "":
		text += " · " + _weapon_text(w)
	var dist := float(d.get("dist", 0.0))
	if dist > 0.0:
		text += " · %d M" % roundi(dist)
	var hits := int(d.get("hits", 0))
	if hits >= 2:
		text += " · %d HITS IN %.1f S" % [hits, float(d.get("span", 0.0))]
	elif hits == 1:
		text += " · 1 HIT"
	return text


func _exit_tree() -> void:
	var m: Variant = _match.get_ref() if _match != null else null
	if m != null and is_instance_valid(m):
		for pair: Array in [["warn_shown", _on_warn], ["ping_shown", _on_ping], ["hit_shown", _on_hit_shown],
				["kill_feed", _on_kill_feed]]:
			_link(m, pair[0], pair[1], false)
	if _rules != null and is_instance_valid(_rules):
		_link(_rules, "hit_recorded", _on_rules_hit, false)
		_link_direct(false)
	_rules = null
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.process_frame.is_connected(_recap_follow):
		tree.process_frame.disconnect(_recap_follow)
	for id in _warns.keys():
		var agent = _agent(int(id))
		if agent != null and agent.has_meta(META):
			agent.remove_meta(META)
	for id in _fire.keys():
		var agent = _agent(int(id))
		if agent != null and agent.has_meta(META_FIRE):
			agent.remove_meta(META_FIRE)
	_warns.clear()
	_locks.clear()
	_fire.clear()
	_locks_out.clear()


## Zähler für den Test (VERTRAG 4.5, 11): us_total/us_max/frames (_process), ring_sets, missiles, locks (LOCK-Beginne = lock_lines),
## recaps (gezeigte Rückblicke), recaps_sent (als TOAST an andere Spieler), under_fire_sets, Weiterleitungen und mehr
func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_total"] = _us_total
	out["us_max"] = _us_max
	out["frames"] = _frames
	out["us_frame_avg"] = float(_us_total) / float(maxi(_frames, 1))
	out["locks"] = int(_st["lock_lines"])
	out["fuse_rings"] = _ring_used
	out["locks_now"] = _locks.size()
	out["warn_agents"] = _warns.size()
	out["fire_agents"] = _fire.size()
	out["blinking"] = _blinking
	out["fuse_r"] = _fuse_r
	out["rules"] = _rules != null and is_instance_valid(_rules)
	out["direct"] = _direct_on()
	out["connected"] = _match != null and _match.get_ref() != null
	out["recap_text"] = _recap.text if _recap != null and _recap.visible else ""
	out["confirm_tones"] = int(_confirm_body != null) + int(_confirm_head != null)   # PARTEIEN + GEFUEHL (E2): geladene Töne
	out["flash_ready"] = _flash != null
	out["alarm"] = last_alarm()
	return out


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	if now >= _next_tick:
		_next_tick = now + int(1000.0 / TICK_HZ)
		_tick(now)
	if not _locks.is_empty():
		_draw_locks()
	elif _line_drawn:
		_line_mesh.clear_surfaces()
		_line_drawn = false
	if _blinking:
		var on := fmod(float(now) / 1000.0 * BLINK_HZ, 1.0) < 0.5
		if on != _blink_on:
			_blink_on = on
			for i in _ring_used:
				if _ring_near[i]:
					_ring_pool[i].material_override = _ring_mat if on else _ring_dim_mat
	if _flash_until > 0:
		_tick_flash(now)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Treffer-Blitz, nur solange er steht
	var us := Time.get_ticks_usec() - t0
	_frames += 1
	_us_total += us
	if us > _us_max:
		_us_max = us


## TICK_HZ: abgelaufene Warnungen, Ziele ohne Leben, UNDER FIRE, Zünderringe; CombatRules nachträglich finden (legt main es nach
## diesem Knoten an, verbindet der erste Takt)
func _tick(now: int) -> void:
	if _rules == null and _match == null:
		_try_rules()
	for id in _warns.keys():
		var w: Dictionary = _warns[id]
		for kind in w.keys():
			if now >= int(w[kind]):
				w.erase(kind)
		var agent = _agent(int(id))
		if agent == null or agent.is_dead:
			w.clear()
			_locks.erase(id)
		if not w.has(KIND_LOCK):
			_locks.erase(id)
		_apply_meta(int(id), agent, now)
		if w.is_empty():
			_warns.erase(id)
	if not _fire.is_empty():
		for id in _fire.keys():
			if now < int(_fire[id]):
				continue
			_fire.erase(id)
			var agent = _agent(int(id))
			if agent != null and agent.has_meta(META_FIRE):
				agent.remove_meta(META_FIRE)
	_tick_rings()


# ==============================================================================
#  QUELLEN: CombatRules direkt (Einzelspieler/Host), MatchVersus (Versus)
# ==============================================================================

## main.combat_rules suchen und verbinden: hit_recorded immer, lock_changed/warned/agent_down nur ohne MatchVersus
func _try_rules() -> void:
	if _rules != null and is_instance_valid(_rules):
		return
	_rules = null
	var r: Variant = _main.get("combat_rules") if _main != null and is_instance_valid(_main) else null
	if r == null or not is_instance_valid(r):
		return
	_rules = r
	_link(_rules, "hit_recorded", _on_rules_hit, true)
	_link_direct(_match == null or _match.get_ref() == null)


func _link_direct(on: bool) -> void:
	_link(_rules, "lock_changed", _on_rules_lock, on)
	_link(_rules, "warned", _on_rules_warned, on)
	_link(_rules, "agent_down", _on_rules_down, on)


func _direct_on() -> bool:
	return _rules != null and is_instance_valid(_rules) and (_rules as Object).has_signal("agent_down") \
			and (_rules as Object).is_connected("agent_down", _on_rules_down)


## Signal sig von obj an/ab; fehlt es, eine Warnung (je Name einmal)
func _link(obj, sig: String, fn: Callable, on: bool) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	if not (obj as Object).has_signal(sig):
		if on and not _missing.has(sig):
			_missing[sig] = true
			push_warning("CombatMarks: Signal %s fehlt – die Anzeige dazu bleibt aus" % sig)
		return
	if on and not (obj as Object).is_connected(sig, fn):
		(obj as Object).connect(sig, fn)
	elif not on and (obj as Object).is_connected(sig, fn):
		(obj as Object).disconnect(sig, fn)


## CombatRules.lock_changed (nicht angehängt): Ziel des lokalen Spielers → zeigen wie warn_shown; Ziel eines anderen Spielers
## (Koop-Host) → event_host.vs_lock an dessen Besitzer. „aus“ ohne gültiges Ziel: über den gemerkten LOCK des Schützen.
func _on_rules_lock(shooter, target, on: bool, muzzle: Vector3) -> void:
	var sid := _nid(shooter)
	var tid := _nid(target)
	var tp := Squads.player_of(target) if target != null and is_instance_valid(target) else 0
	if on:
		_locks_out[sid] = {"t": tid, "p": tp}
	else:
		var was: Variant = _locks_out.get(sid)
		_locks_out.erase(sid)
		if (tid == 0 or tp == 0) and was is Dictionary:
			tid = int((was as Dictionary).get("t", 0))
			tp = int((was as Dictionary).get("p", 0))
	if tp < 1 or tid == 0:
		return
	if tp == _local:
		_on_warn({"kind": KIND_LOCK, "agent": tid, "on": on, "shooter": sid, "from": muzzle, "s": 0.0})
		return
	var ev: Variant = _event_host()
	if ev != null:
		(ev as Object).call("vs_lock", shooter if shooter != null and is_instance_valid(shooter) else sid,
				target if target != null and is_instance_valid(target) else tid, on, muzzle)
		_st["locks_fwd"] += 1


## CombatRules.warned (nicht angehängt; kind "missile", nur „an“ mit Dauer): eigener Agent → zeigen, sonst VS_WARN an seinen Besitzer
func _on_rules_warned(agent, kind: String, on: bool, seconds: float, from: Vector3) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	var ap := Squads.player_of(agent)
	var aid := _nid(agent)
	if ap < 1 or aid == 0:
		return
	if ap == _local:
		_on_warn({"kind": kind, "agent": aid, "on": on, "shooter": 0, "from": from, "s": seconds})
		return
	var ev: Variant = _event_host()
	if ev != null:
		(ev as Object).call("vs_warn", agent, EV_WK_MISSILE if kind == KIND_MISSILE else 0, on, seconds, from)
		_st["warns_fwd"] += 1


## CombatRules.hit_recorded (Einzelspieler/Host, auch im Versus): Treffer mit Schaden eines Schützen einer FREMDEN Seite auf einen
## eigenen Agenten → UNDER FIRE bis Treffer + UNDER_FIRE_MS (dieselbe Regel wie CombatRules.under_fire, G5)
func _on_rules_hit(rec: Dictionary) -> void:
	_st["hits_rx"] += 1
	if maxf(float(rec.get("raw", 0.0)), float(rec.get("dmg", 0.0))) <= 0.0:
		return
	var vp := int(rec.get("vp", 0))
	var sp := int(rec.get("sp", 0))
	# PARTEIEN + GEFUEHL (E2) (2026-11-23), G4: eigener Schuss mit Schaden auf einen FEINDLICHEN Agenten → Quittung (Einzelspieler: nie)
	if sp == _local and vp != _local and float(rec.get("dmg", 0.0)) > 0.0 and _players_hostile(sp, vp):
		confirm_hit(int(rec.get("victim", 0)), bool(rec.get("head", false)))
		return
	if vp != _local:
		return
	# E2, G11: Treffer durch eine fremde Seite oder einen NPC (Schütze ohne Spielerseite, aber mit Täter: ID, Rolle oder Abstand) =
	# letzter Alarm
	var npc := sp == 0 and (int(rec.get("shooter", 0)) != 0 or str(rec.get("role", "")) != "" or float(rec.get("dist", 0.0)) > 0.0)
	if npc or _players_hostile(sp, vp):
		_note_alarm(int(rec.get("victim", 0)))
	if not _players_hostile(sp, vp):
		return
	_mark_fire(int(rec.get("victim", 0)), int(rec.get("t", Time.get_ticks_msec())) + _fire_ms)


## MatchVersus.hit_shown (nur beim Besitzer des Opfers, feindlicher Schütze): beim Mitspieler UNDER FIRE (der Host hat hit_recorded)
func _on_hit_shown(d: Dictionary) -> void:
	if _rules != null and is_instance_valid(_rules):
		return
	if float(d.get("dmg", 0.0)) <= 0.0:
		return
	var id := int(d.get("victim", 0))
	var agent = _agent(id)
	if agent == null or Squads.player_of(agent) != _local:
		return
	_note_alarm(id)   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G11: Mitspieler – Treffer eines Feindes auf einen eigenen Agenten
	_mark_fire(id, Time.get_ticks_msec() + _fire_ms)


func _mark_fire(id: int, until: int) -> void:
	var agent = _agent(id)
	if agent == null or agent.is_dead or until <= Time.get_ticks_msec():
		return
	_fire[id] = until
	agent.set_meta(META_FIRE, until)
	_st["under_fire_sets"] += 1


## CombatRules.agent_down (nicht angehängt): eigener Agent → Rückblick hier; Agent eines anderen Spielers (Koop-Host) → TOAST mit
## RECAP_SOUND an seinen Besitzer (notoriety_banner.post_for, Ziel = Spielernummer) – dort zeigt ihn dieselbe Zeile
func _on_rules_down(d: Dictionary) -> void:
	_st["downs_rx"] += 1
	var vp := int(d.get("vp", 0))
	if vp < 1:
		return
	var text := recap_text(d)
	if vp == _local:
		_note_alarm(int(d.get("victim", 0)))   # PARTEIEN + GEFUEHL (E2), G11: eigener Verlust
		net_recap(text)
		return
	var banner: Variant = _banner()
	if banner != null and (banner as Object).has_method("post_for"):
		(banner as Object).call("post_for", vp, text, COL_RECAP, RECAP_S, RECAP_SOUND)
		_st["recaps_sent"] += 1


# ==============================================================================
#  WARNUNGEN (warn_shown bzw. dieselbe Form aus den direkten Quellen)
# ==============================================================================

## {"kind": "lock"|"missile", "agent": NetId, "on": bool, "shooter": NetId|0, "from": Vector3, "s": float} – nur eigene lebende Ziele
func _on_warn(d: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	_st["warn_rx"] += 1
	var id := int(d.get("agent", 0))
	var agent = _agent(id)
	if agent == null or agent.is_dead or Squads.player_of(agent) != _local:
		_st["warn_skipped"] += 1
		return
	var now := Time.get_ticks_msec()
	var on := bool(d.get("on", false))
	var w: Dictionary = _warns.get(id, {})
	match str(d.get("kind", "")):
		KIND_LOCK:
			if on:
				if not _locks.has(id):
					_st["lock_lines"] += 1
				_locks[id] = {"from": _vec(d.get("from"), _chest(agent)), "shooter": int(d.get("shooter", 0))}
				w[KIND_LOCK] = now + LOCK_HOLD_MS
			else:
				_locks.erase(id)
				w.erase(KIND_LOCK)
		KIND_MISSILE:
			if on:
				w[KIND_MISSILE] = now + int(maxf(float(d.get("s", 0.0)), _missile_min_s) * 1000.0)
				_st["missiles"] += 1
			else:
				w.erase(KIND_MISSILE)
		_:
			_st["warn_skipped"] += 1
			return
	if w.is_empty():
		_warns.erase(id)
	else:
		_warns[id] = w
	_apply_meta(id, agent, now)
	if on:
		_note_alarm(id)   # PARTEIEN + GEFUEHL (E2) (2026-11-23), G11: eigene Warnung (LOCK/MISSILE an)
	_st["us_signals"] += Time.get_ticks_usec() - t0


## Meta vs_warn des Agenten nach seinen laufenden Warnungen (Rakete vor LOCK); nur schreiben, wenn sich Text oder Ende ändern –
## agent_panel zeichnet bei jeder Änderung neu
func _apply_meta(id: int, agent, now: int) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	var w: Dictionary = _warns.get(id, {})
	var text := ""
	var until := 0
	if w.has(KIND_MISSILE) and now < int(w[KIND_MISSILE]):
		text = TXT_MISSILE
		until = int(w[KIND_MISSILE])
	elif w.has(KIND_LOCK) and now < int(w[KIND_LOCK]) and not agent.is_dead:
		text = TXT_LOCK
		until = int(w[KIND_LOCK])
	if text == "":
		if agent.has_meta(META):
			agent.remove_meta(META)
			_st["meta_writes"] += 1
		return
	if agent.has_meta(META):
		var cur: Variant = agent.get_meta(META)
		if cur is Dictionary and str((cur as Dictionary).get("t", "")) == text and int((cur as Dictionary).get("until", 0)) == until:
			return
	agent.set_meta(META, {"t": text, "until": until})
	_st["meta_writes"] += 1


## ping_shown: nur gezählt (die Kreise stehen auf der Minikarte)
func _on_ping(d: Dictionary) -> void:
	if str(d.get("kind", "ping")) == "sweep":
		_st["sweeps"] += 1
	else:
		_st["pings"] += 1


# ==============================================================================
#  LASERLINIE (SNIPER LOCK)
# ==============================================================================

## Je Bild, solange ein LOCK besteht: ein Band je LOCK von der Mündung zur Brust des Ziels, zur Kamera gedreht
func _draw_locks() -> void:
	_line_mesh.clear_surfaces()
	_line_drawn = false
	var cam := _camera()
	if cam == null:
		return
	var eye := cam.global_position
	for id in _locks.keys():
		var agent = _agent(int(id))
		if agent == null or agent.is_dead:
			continue
		var a: Vector3 = _locks[id]["from"]
		var b := _chest(agent)
		if a.distance_squared_to(b) < 0.04:
			continue
		if not _line_drawn:
			_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			_line_drawn = true
		_band(a, b, eye, cam)
	if _line_drawn:
		_line_mesh.surface_end()


## Band a → b, quer zur Blickrichtung (aus jeder Richtung gleich dünn, wie laser_sight._beam); UV.x quer, UV.y entlang
func _band(a: Vector3, b: Vector3, eye: Vector3, cam: Camera3D) -> void:
	var mid := (a + b) * 0.5
	var side := (b - a).cross(eye - mid)
	if side.length_squared() < 0.000001:
		side = (b - a).cross(Vector3.UP)
		if side.length_squared() < 0.000001:
			return
	var width := maxf(LOCK_WIDTH, LOCK_MIN_PX * _pixel_m(cam, eye.distance_to(mid)))
	side = side.normalized() * width * 0.5
	var c := Color(1.0, 0.0, 0.37, 0.0)   # r Helligkeit, g 0 = Strahl, b Flacker-Saat, a 0 = kein Punkt
	_lv(a - side, Vector2(0.0, 0.0), c)
	_lv(b - side, Vector2(0.0, 1.0), c)
	_lv(b + side, Vector2(1.0, 1.0), c)
	_lv(a - side, Vector2(0.0, 0.0), c)
	_lv(b + side, Vector2(1.0, 1.0), c)
	_lv(a + side, Vector2(1.0, 0.0), c)


func _lv(pos: Vector3, uv: Vector2, color: Color) -> void:
	_line_mesh.surface_set_color(color)
	_line_mesh.surface_set_uv(uv)
	_line_mesh.surface_add_vertex(pos)


## Meter je Bildpunkt des 3D-Bildes in der Entfernung dist (Kamera im halb aufgelösten SubViewport)
static func _pixel_m(cam: Camera3D, dist: float) -> float:
	var h := cam.get_viewport().get_visible_rect().size.y
	if h <= 0.0:
		return 0.0
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return cam.size / h
	return 2.0 * dist * tan(deg_to_rad(cam.fov) * 0.5) / h


# ==============================================================================
#  ZÜNDERRINGE
# ==============================================================================

## TICK_HZ: Liste aus combat.vs_fuse_points (schon nebelgefiltert) → Vorrat belegen, wenn sich Menge, Lage (0,5 m) oder Blinken
## ändern; sonst nichts. Blinken nur bei der Remote eines FEINDES (andere Seite) – die des Koop-Partners blinkt nicht (W4).
func _tick_rings() -> void:
	if _ring_mesh == null:
		return
	_points.clear()
	var combat: Variant = _main.get("combat") if _main != null and is_instance_valid(_main) else null
	if combat != null and is_instance_valid(combat) and (combat as Object).has_method("vs_fuse_points"):
		(combat as Object).call("vs_fuse_points", _points)
	var list: Array = []
	var key := ""
	var own: Array = []
	var own_read := false
	var blink2 := _blink_m * _blink_m
	for e: Variant in _points:
		if not (e is Dictionary):
			continue
		var raw: Variant = (e as Dictionary).get("pos")
		var kind := str((e as Dictionary).get("kind", ""))
		if not (raw is Vector3) or not (kind == "he" or kind == "ion" or kind == "remote"):
			continue
		var pos: Vector3 = raw
		var owner := int((e as Dictionary).get("player", 0))
		var near := false
		if kind == "remote" and owner != 0 and _players_hostile(owner, _local):
			if not own_read:
				own = _own_alive()
				own_read = true
			for q: Vector3 in own:
				if q.distance_squared_to(pos) <= blink2:
					near = true
					break
		list.append([pos, near])
		key += "%d:%d:%d:%d;" % [int((e as Dictionary).get("id", 0)), roundi(pos.x * 2.0), roundi(pos.z * 2.0), 1 if near else 0]
	if key == _ring_key:
		return
	_ring_key = key
	_st["ring_sets"] += 1
	_blinking = false
	for i in list.size():
		var node := _ring_node(i)
		var p: Vector3 = list[i][0]
		node.global_position = p + Vector3.UP * RING_LIFT
		node.material_override = _ring_mat
		node.visible = true
		_ring_near[i] = bool(list[i][1])
		_blinking = _blinking or _ring_near[i]
	for i in range(list.size(), _ring_used):
		_ring_pool[i].visible = false
		_ring_near[i] = false
	_ring_used = list.size()
	_blink_on = true


## Platz i des Ringvorrats (bei Bedarf angelegt)
func _ring_node(i: int) -> MeshInstance3D:
	while _ring_pool.size() <= i:
		var node := MeshInstance3D.new()
		node.name = "FuseRing%d" % _ring_pool.size()
		node.top_level = true
		node.mesh = _ring_mesh
		node.material_override = _ring_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.visible = false
		add_child(node)
		_ring_pool.append(node)
		_ring_near.append(false)
	return _ring_pool[i]


## Flacher Ring um den Ursprung (Radius r, Bandbreite RING_WIDTH) für den Shader scan_laser: UV.x quer über das Band (weicher Rand,
## heller Kern in der Mitte), Vertex-Farbe r = Helligkeit, g 0 = Strahl, b Flacker-Saat, a 0
static func _make_ring_mesh(r: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var r0 := maxf(r - RING_WIDTH * 0.5, 0.0)
	var r1 := r + RING_WIDTH * 0.5
	var c := Color(1.0, 0.0, 0.61, 0.0)
	for i in RING_SIDES + 1:
		var a := TAU * float(i) / float(RING_SIDES)
		var u := Vector3(cos(a), 0.0, sin(a))
		verts.append(u * r0)
		uvs.append(Vector2(0.0, 0.5))
		cols.append(c)
		verts.append(u * r1)
		uvs.append(Vector2(1.0, 0.5))
		cols.append(c)
	for i in RING_SIDES:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 1, k + 3, k, k + 3, k + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ==============================================================================
#  TODES-RÜCKBLICK (Label wie net_hud DeathRecap)
# ==============================================================================

## CanvasLayer + Label, erst beim ersten Rückblick (ohne Verlust entsteht nichts)
func _build_recap() -> void:
	if _recap != null:
		return
	_recap_layer = CanvasLayer.new()
	_recap_layer.name = "RecapLayer"
	_recap_layer.layer = RECAP_LAYER
	add_child(_recap_layer)
	_recap = Label.new()
	_recap.name = "DeathRecap"
	_recap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recap.add_theme_font_override("font", HoloStyle.font("tracked"))
	_recap.add_theme_font_size_override("font_size", RECAP_SIZE)
	_recap.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_recap.add_theme_constant_override("outline_size", 4)
	_recap.add_theme_color_override("font_color", COL_RECAP)
	_recap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recap.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_recap_layer.add_child(_recap)
	_recap.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_recap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_recap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_recap.offset_left = -RECAP_HALF_W
	_recap.offset_right = RECAP_HALF_W
	_recap_place(0.0)
	_recap.visible = false


## Einblenden, seconds stehen lassen, ausblenden (die alte Blende wird abgelöst) – wie net_hud._fade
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


## Rückblick erscheint: gleich an der richtigen Höhe, danach je Bild nachführen, bis er wieder aus ist (wie net_hud)
func _recap_show() -> void:
	_recap_place(_recap_lift_now())
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(_recap_follow):
		tree.process_frame.connect(_recap_follow)


## So weit rückt der Chat gerade über seine Lage ohne Durchsage (0 = keine Durchsage) – derselbe Betrag hebt den Rückblick
func _recap_lift_now() -> float:
	var mh: Variant = _main.get("mission_hud") if _main != null and is_instance_valid(_main) else null
	if mh == null or not is_instance_valid(mh) or not (mh as Object).has_method("banner_top"):
		return 0.0
	var top := float((mh as Object).call("banner_top"))
	if top <= 0.0:
		return 0.0
	return maxf(0.0, (_recap.get_parent_area_size().y - CHAT_BOTTOM_GAP) - (top - CHAT_BANNER_GAP))


func _recap_place(lift: float) -> void:
	_recap_lift = lift
	_recap.offset_bottom = -RECAP_BOTTOM - lift
	_recap.offset_top = -RECAP_BOTTOM - 26.0 - lift


## process_frame, solange der Rückblick steht: weich zur Höhe über Chat und Durchsagen; danach abmelden
func _recap_follow() -> void:
	if _recap == null or not _recap.visible or not is_inside_tree():
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.process_frame.is_connected(_recap_follow):
			tree.process_frame.disconnect(_recap_follow)
		return
	var want := _recap_lift_now()
	if absf(want - _recap_lift) < 0.5:
		if want != _recap_lift:
			_recap_place(want)
		return
	_recap_place(lerpf(_recap_lift, want, 1.0 - exp(-RECAP_FOLLOW * get_process_delta_time())))


## Täter als Text: „P1·3F9A“, anonym „P1·????“, Gefolge „P1 FOLLOWER“, NPC „ZEALOT 2B11“ (Rolle groß + Hex), sonst „THE CITY“
static func _killer_text(d: Dictionary) -> String:
	var kp := int(d.get("kp", 0))
	match str(d.get("cause", "")):
		"agent":
			if kp > 0:
				return "P%d·%s" % [kp, TXT_UNKNOWN if bool(d.get("anon", false)) else _hex(int(d.get("killer", 0)))]
		"follower":
			if kp > 0:
				return "P%d FOLLOWER" % kp
		"npc":
			var role := str(d.get("role", "")).strip_edges()
			if role != "":
				var who := role.to_upper().replace("_", " ")
				var kid := _npc_id(d)
				return who + " " + kid if kid != "" else who
	return TXT_CITY


## VS PC 1.0 (E3) (2026-11-23): Wort des Täter-Platzes kp aus der Sitzung /root/NetSession (seat_tag, has_method) – "" ohne Sitzung,
## ohne Platz (kp ≤ 0) oder für einen Menschen. Nur der Knotenpfad, das Sitzungsskript wird hier nie geladen.
const SESSION_NODE := "NetSession"


static func _seat_word(kp: int) -> String:
	if kp <= 0:
		return ""
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return ""
	var net := tree.root.get_node_or_null(SESSION_NODE)
	if net == null or net.is_queued_for_deletion() or not net.has_method("seat_tag"):
		return ""
	return str(net.call("seat_tag", kp))


## Hex eines NPC-Täters: "kid" (CombatRules: mission_unit bzw. Names.person_id); fehlt es (MatchVersus v_kill), wie die Zielanzeige:
## mission_unit-Meta des noch vorhandenen Täters, sonst Names.person_id(Netz-ID) (= person_id(seed_of)); ohne Täter-ID leer
static func _npc_id(d: Dictionary) -> String:
	var kid := str(d.get("kid", "")).strip_edges()
	if kid != "":
		return kid
	var killer := int(d.get("killer", 0))
	if killer == 0:
		return ""
	var obj: Object = NetIds.find(killer)
	if obj != null and is_instance_valid(obj) and obj.has_meta("mission_unit"):
		return str(obj.get_meta("mission_unit"))
	return Names.person_id(killer)


static func _weapon_text(w: String) -> String:
	return str(Weapons.display_name(w)).to_upper()


## Hex-Kennung des Agenten zur Netz-ID (Names.agent_id wie die Zielanzeige) – unbekannt „????“
static func _hex(id: int) -> String:
	var obj: Object = NetIds.find(id) if id != 0 else null
	if obj == null or not is_instance_valid(obj) or obj.get("number") == null:
		return TXT_UNKNOWN
	var owner: Variant = obj.get("owner_player")
	return Names.agent_id(int(obj.get("number")), int(owner) if owner != null else 1)


# ==============================================================================
#  HILFEN
# ==============================================================================

static func _style(mat: ShaderMaterial, gain: float) -> void:
	mat.shader = SHADER
	mat.set_shader_parameter("laser_color", Vector3(LOCK_COLOR.r, LOCK_COLOR.g, LOCK_COLOR.b))
	mat.set_shader_parameter("core_color", Vector3(LOCK_CORE.r, LOCK_CORE.g, LOCK_CORE.b))
	mat.set_shader_parameter("pulse_strength", 0.0)   # durchgehende Linie, kein abtastender Scanner
	mat.set_shader_parameter("intensity", gain)


## Agent zur Netz-ID (nur Agenten: set_disguised) oder null
static func _agent(id: int):
	if id == 0:
		return null
	var obj: Object = NetIds.find(id)
	if obj == null or not is_instance_valid(obj) or not obj.has_method("set_disguised"):
		return null
	return obj


static func _nid(o) -> int:
	if o == null or not is_instance_valid(o):
		return 0
	var v: Variant = (o as Object).get("net_id")
	return int(v) if v != null else 0


static func _chest(agent) -> Vector3:
	var at: Vector3 = (agent as Node3D).global_position
	if agent.in_vehicle != null and agent.has_method("presence_point"):
		at = agent.presence_point()
	return at + Vector3.UP * (CHEST_DOWN if agent.is_down else CHEST_UP)


## Mündung aus der Meldung: Vector3 oder [x, y, z]; sonst fallback
static func _vec(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


## Sind diese beiden Spieler verfeindet (verschiedene Teams)? 0 = keine Spielerseite (wie CombatRules/MatchVersus)
static func _players_hostile(a: int, b: int) -> bool:
	if a <= 0 or b <= 0 or a == b:
		return false
	var sa: Variant = Squads.squad_of_player(a)
	var sb: Variant = Squads.squad_of_player(b)
	if sa == null or sb == null:
		return true
	return int(sa.team) != int(sb.team)


func _own_alive() -> Array:
	var out: Array = []
	var sq: Variant = Squads.squad_of_player(_local)
	if sq == null:
		return out
	for a in sq.agents:
		if is_instance_valid(a) and not a.is_dead:
			out.append((a as Node3D).global_position)
	return out


## event_host (Kind des ReplicationHost, nur beim Host im Mehrspieler) oder null – Suche wie match_versus._event_host
func _event_host() -> Variant:
	if _main == null or not is_instance_valid(_main):
		return null
	var rep: Variant = _main.get("net_replicator")
	if rep == null or not is_instance_valid(rep) or not (rep as Object).has_method("event_host"):
		return null
	var ev: Variant = (rep as Object).call("event_host")
	return ev if ev != null and is_instance_valid(ev) and (ev as Object).has_method("vs_lock") else null


## notoriety_banner (combat.banner, sonst hud.notoriety_banner) oder null
func _banner() -> Variant:
	if _main == null or not is_instance_valid(_main):
		return null
	var c: Variant = _main.get("combat")
	var b: Variant = (c as Object).get("banner") if c != null and is_instance_valid(c) else null
	if b != null and is_instance_valid(b):
		return b
	var hud: Variant = _main.get("hud")
	b = (hud as Object).get("notoriety_banner") if hud != null and is_instance_valid(hud) else null
	return b if b != null and is_instance_valid(b) else null


func _camera() -> Camera3D:
	var rig: Variant = _main.get("camera_rig") if _main != null and is_instance_valid(_main) else null
	if rig == null or not is_instance_valid(rig):
		return null
	var cam: Variant = (rig as Object).get("camera")
	if cam is Camera3D and is_instance_valid(cam):
		return cam as Camera3D
	return null


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): TREFFER-QUITTUNG (G4) UND LETZTER ALARM (G11) – Vertrag e2 6.5 (siehe Kopf)
# ==============================================================================
## Töne *Startwerte* (Nutzer tauschen): Treffer letter_enter (−8 dB, Tonhöhe 1,25), Kopftreffer map_lock (−6 dB) – Bus SFX, nicht
## positional. Der Blitz zeigt sich nie an einem Opfer im Nebel (Meta net_fog): sonst verriete er dessen Lage – der Ton bleibt.
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")
const CONFIRM_SOUND := "res://audio/menu/letter_enter.wav"
const CONFIRM_DB := -8.0
const CONFIRM_PITCH := 1.25
const CONFIRM_HEAD_SOUND := "res://audio/menu/map_lock.wav"
const CONFIRM_HEAD_DB := -6.0
const CONFIRM_GAP_MS := 70        # höchstens ein Quittungston je 70 ms
const FLASH_MS := 200             # Aufblitzen am Ziel
const FLASH_R := 0.13             # Kugel auf Brusthöhe (CHEST_UP/CHEST_DOWN)
const FLASH_COLOR := Color(1.0, 0.52, 0.45)   # weiß-rot
const FLASH_ENERGY := 2.5
const FLASH_SCALE_FROM := 1.25
const FLASH_SCALE_TO := 0.45
const ALARM_MAX_MS := 30000       # last_alarm älter → {}
var _confirm_body: AudioStreamPlayer = null
var _confirm_head: AudioStreamPlayer = null
var _confirm_ms := -100000        # Uhrzeit des letzten Quittungstons
var _flash: MeshInstance3D = null
var _flash_id := 0
var _flash_until := 0             # ms; 0 = kein Blitz
var _alarm := {}                  # {"pos": Vector3, "ms": int} – letzter Alarm des lokalen Spielers


## setup: beide Töne (nur vorhandene Dateien) und die Blitz-Kugel (versteckt) aus der Materialbibliothek von main (emissive wie die
## Auswahlringe der Agenten: dieselbe Shader-Art, also keine neue Pipeline beim ersten Treffer)
func _build_confirm() -> void:
	_confirm_body = _tone_player("ConfirmTone", CONFIRM_SOUND, CONFIRM_DB, CONFIRM_PITCH)
	_confirm_head = _tone_player("ConfirmHeadTone", CONFIRM_HEAD_SOUND, CONFIRM_HEAD_DB, 1.0)
	var lib: Variant = _main.get("materials") if _main != null and is_instance_valid(_main) else null
	if lib == null or not (lib as Object).has_method("emissive"):
		return
	var sphere := SphereMesh.new()
	sphere.radius = FLASH_R
	sphere.height = FLASH_R * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	_flash = MeshInstance3D.new()
	_flash.name = "HitFlash"
	_flash.top_level = true
	_flash.mesh = sphere
	_flash.material_override = (lib as Object).call("emissive", FLASH_COLOR, FLASH_ENERGY)
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_flash.visible = false
	add_child(_flash)


func _tone_player(node_name: String, path: String, db: float, pitch: float) -> AudioStreamPlayer:
	var stream := AudioLoader.load_stream(path)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.stream = stream
	player.volume_db = db
	player.pitch_scale = pitch
	player.bus = AudioBuses.bus(AudioBuses.SFX)
	add_child(player)
	return player


## G4: Treffer des lokalen Spielers auf einen feindlichen Agenten bestätigen (victim_id = NetId wie rec.victim). Host/Einzelspieler
## aus _on_rules_hit, Mitspieler aus event_client (dort ohne Kopfzone: head false).
func confirm_hit(victim_id: int, head: bool) -> void:
	var now := Time.get_ticks_msec()
	_st["confirms"] += 1
	if head:
		_st["confirms_head"] += 1
	if now - _confirm_ms >= CONFIRM_GAP_MS:
		var player := _confirm_head if head and _confirm_head != null else _confirm_body
		if player != null:
			_confirm_ms = now
			player.play()
			_st["confirm_sounds"] += 1
	var agent = _agent(victim_id)
	if _flash == null or agent == null or agent.has_meta(&"net_fog"):
		return
	_flash_id = victim_id
	_flash_until = now + FLASH_MS
	_flash.global_position = _chest(agent)
	_flash.scale = Vector3.ONE * FLASH_SCALE_FROM
	_flash.visible = true
	_st["flashes"] += 1


## Je Bild, solange der Blitz steht: am Ziel bleiben, zusammenziehen, nach FLASH_MS aus
func _tick_flash(now: int) -> void:
	if _flash == null or now >= _flash_until:
		_flash_until = 0
		if _flash != null:
			_flash.visible = false
		return
	var agent = _agent(_flash_id)
	if agent == null or agent.has_meta(&"net_fog"):
		_flash_until = 0
		_flash.visible = false
		return
	_flash.global_position = _chest(agent)
	var k := 1.0 - float(_flash_until - now) / float(FLASH_MS)
	_flash.scale = Vector3.ONE * lerpf(FLASH_SCALE_FROM, FLASH_SCALE_TO, clampf(k, 0.0, 1.0))


## G11: letzter Alarm {"pos": Vector3, "ms": int} oder {} (keiner bzw. älter als ALARM_MAX_MS)
func last_alarm() -> Dictionary:
	if _alarm.is_empty() or Time.get_ticks_msec() - int(_alarm["ms"]) > ALARM_MAX_MS:
		return {}
	return _alarm.duplicate()


## Alarm an der Lage des betroffenen eigenen Agenten (NetId); unbekannte ID: nichts
func _note_alarm(id: int) -> void:
	var agent = _agent(id)
	if agent == null:
		return
	_alarm = {"pos": (agent as Node3D).global_position, "ms": Time.get_ticks_msec()}
	_st["alarms"] += 1


## MatchVersus.kill_feed (Versus, beide Rollen): eigener Verlust = letzter Alarm (den Rückblick zeigt net_hud)
func _on_kill_feed(d: Dictionary) -> void:
	if int(d.get("vp", 0)) == _local:
		_note_alarm(int(d.get("victim", 0)))
