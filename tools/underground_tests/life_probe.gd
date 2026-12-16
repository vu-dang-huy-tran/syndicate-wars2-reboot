extends Node
## life_probe.gd – ABNAHME-SONDE „Lebendige Stadt“ (Plan life_final.md, Integration 2026-10-20). Treiber für ug_boot.gd:
##   SW2_LIFE_REG=0 UG_MODE=free SW2_CITY_HALF=2 UG_FRAMES=40000000 UG_DRIVER=res://tools/underground_tests/life_probe.gd \
##       python -I <scratch>/godot_run.py --timeout 900 --log L -- --headless --path . \
##       --script res://tools/underground_tests/ug_boot.gd
## Nutzer: „achte drauf dass bürger nicht statisch die ganze zeit rumstehen … das muss lebendig sein die stadt“ und „arbeite mit
## seeds“. Die Sonde lässt das freie Spiel laufen (Kamera am Startbild, keine Befehle) und misst LP_SECONDS Spielzeit (Vorgabe 180,
## gezählt in Physikbildern – das _process-delta ist gedeckelt und taugt nicht als Uhr). Alle 10 s eine Zeile „LIFE_PROBE t=…“:
##   awake/in_view    activity_manager.stats people_awake / people_in_view (Mittel der Stichproben, alle 0,5 s)
##   cit              Bürger im Bild (Zivilist/Arzt ohne Stammplatz, sichtbar, lebend) – EIGENE Zählung, gleich in Lauf A und B
##   free             davon FREI (Plan Abschnitt 1: „8 bis 11 freie Bürger mit Ziel unterwegs … dazu kommen Gruppen und Pausen“):
##                    nicht in einem Grüppchen (Meta life_group), nicht in Pause – darauf beziehen sich die Abnahmepunkte
##                    Dichte (≥ 8), in Bewegung (≥ 60 %) und ziellos (≤ 10 %)
##   moving / idle    in Bewegung (≥ 0,25 m in 0,5 s) bzw. ziellos stehend (steht, ohne Pause, Gruppe, Verweilen
##                    (resting), Bindung (life_busy/life_hold), Skriptbahn, Kontrolle, Gefecht, Panik) – je frei und insgesamt
##   life             CityLife.stats (in_view, moving_in_view, idle_in_view, stash, entered/emerged im Fenster)
##   doors_view       Tür-Übergänge IM BILD (person_stashed "door" + person_emerged "door" an einer Stelle im Bild)
##   groups / g3      LifeGroups.active_count, Anteil Stichproben mit einer Gruppe von ≥ 3 Mitgliedern im Bild
##   kiosk            LifeKiosks.stats descents/emerges (sichtbare Treppe) und direct (außer Sicht), kview = Kiosk im Bild
##   cars             street_crime.stats owners (Abfahrten) / arrivals (Ankunft mit Aussteiger)
##   breaks           Leute in Pause im Bild (Mittel) und verschiedene insgesamt
##   tok/s, tok/f     Wegsuch-Marken (walker.path_tokens_used) je Sekunde und höchstens je Physikbild
##   tick             CityLife-Takt: größte Dauer im Fenster (stats.tick_usec_max wird je Fenster zurückgesetzt)
## Dazu einmal „LIFE_PROBE SPAWNS seed=N first10=…“ (die ersten zehn Startplätze, Saatprüfung); LP_SEED_ONLY=1 beendet danach.
## Am Ende „LIFE_PROBE CHECK …“ je Abnahmepunkt aus Abschnitt 4 (headless prüfbar) und „LIFE_PROBE PASS“ bzw. „LIFE_PROBE FAIL n“.
## Lauf A (SW2_LIFE=0 SW2_FRUSTUM=0) druckt dieselben Zahlen (MODE A) – Vergleich (Dichte ≥ 2× A, awake ≤ A) macht der Aufrufer.
## LP_VIEW (Vorgabe 1920x1080, „0“ = aus): Bildgröße des 3D-Viewports – headless ist er sonst quadratisch, der Bildausschnitt am
## Boden (activity_manager.view_poly) hätte nicht die Form des echten 16:9-Fensters.
## SW2_LIFE_REG=0 schaltet den Regler des Stadtlebens ab: headless sagt die Bildzeit nichts (Dummy-Renderer, ungebremst), der Regler
## senkte sonst view_target zufällig je Lauf. Im Fenster bleibt er an.
## SCRIPT ERROR im Log zählt der Aufrufer (Shell).

const Walker = preload("res://scripts/characters/walker.gd")
const LifeSeed = preload("res://scripts/world/life_seed.gd")
const BreakRoles = preload("res://scripts/characters/break_roles.gd")

const WINDOW := 10.0
const SAMPLE := 0.5
const WARMUP := 10.0
const MOVE_MIN := 0.25           # m in SAMPLE Sekunden = 0,5 m/s
const ROLES := ["civilian", "doctor"]
const PURPOSE_METAS := ["life_busy", "life_group", "inspecting", "sweep_scanning", "hauled_by", "storming"]

var _main: Node = null
var _crowd: Node = null
var _activity: Node = null
var _life: Node = null
var _groups: Node = null
var _kiosks: Node = null
var _street: Node = null
var _passages: Node = null
var _mode_b := false
var _limit := 180.0
var _seed_only := false
var _spots: Array[String] = []
var _spawns_printed := false
var _started := false
var _done := false
var _t := 0.0
var _sample_at := 0.0
var _window_at := WINDOW
var _last_pos := {}              # instance_id -> Vector3 (Stichprobe davor)
var _tok_last := 0
var _tok_frame_max := 0
var _tok_win0 := 0
var _view_set := false
# Fenster-Summen
var _w := {}
# Lauf-Summen (ab WARMUP)
var _all := {}
var _break_ids := {}
var _windows: Array[Dictionary] = []
var _doors_view := 0
var _kiosk_view_events := 0
var _base := {}                  # Zählerstände am Fensteranfang (life, kiosks, street)


func _say(text: String) -> void:
	print("LIFE_PROBE " + text)


func _ready() -> void:
	var s := OS.get_environment("LP_SECONDS").strip_edges()
	if s.is_valid_float():
		_limit = maxf(20.0, s.to_float())
	_seed_only = OS.get_environment("LP_SEED_ONLY").strip_edges() == "1"
	_reset_window()
	_all = _empty_sums()


func _process(_delta: float) -> void:
	if _done:
		return
	if _main == null:
		var scene := get_tree().current_scene
		if scene == null or not ("crowd" in scene):
			return
		_main = scene
	if _crowd == null:
		var c: Variant = _main.get("crowd")
		if c is Node and is_instance_valid(c):
			_crowd = c
			_crowd.connect("spawned", _on_spawned)
		return
	if not _spawns_printed and _spots.size() >= 10:
		_spawns_printed = true
		_say("SPAWNS seed=%d first10=%s" % [LifeSeed.value, " | ".join(_spots)])
		if _seed_only:
			_done = true
			get_tree().quit()
			return
	if not _started:
		_try_start()


func _try_start() -> void:
	if (_crowd.get("pedestrians") as Array).is_empty() or _main.get("_intro") != null:
		return
	var act: Variant = _main.get("activity")
	if not (act is Node) or not is_instance_valid(act):
		return
	_activity = act
	_set_view()
	_life = _main.get_node_or_null("CityLife")
	_mode_b = _life != null and bool(_life.get_script().get("enabled"))
	if _mode_b:
		_groups = _life.get_node_or_null("LifeGroups")
		_kiosks = _life.get_node_or_null("LifeKiosks")
		_life.connect("person_stashed", _on_stashed)
		_life.connect("person_emerged", _on_emerged)
	var sc: Variant = _main.get("street_crime")
	_street = sc if sc is Node and is_instance_valid(sc) else null
	var pa: Variant = _main.get("passages")
	_passages = pa if pa is Node and is_instance_valid(pa) else null
	_tok_last = Walker.path_tokens_used
	_tok_win0 = _tok_last
	_snapshot_base()
	_started = true
	var kiosk_n: int = (_passages.call("entrance_ids") as Array).size() if _passages != null else 0
	_say("START mode=%s seed=%d frustum=%s pop=%d kiosks=%d view_poly=%s view_size=%s" % ["B" if _mode_b else "A",
		LifeSeed.value, str(_activity.get_script().get("frustum_wake")), (_crowd.get("pedestrians") as Array).size(), kiosk_n,
		str(_activity.get_script().get("view_poly")), str(_view_size())])


## Bildgröße wie im Fenster (LP_VIEW): der SubViewport der Kamera (pixel_viewport.gd) in echten Pixeln und Oberflächen-Einheiten.
func _set_view() -> void:
	if _view_set:
		return
	_view_set = true
	var spec := OS.get_environment("LP_VIEW").strip_edges()
	if spec == "":
		spec = "1920x1080"
	if spec == "0":
		return
	var parts := spec.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return
	var size := Vector2i(parts[0].to_int(), parts[1].to_int())
	var rig: Variant = _main.get("camera_rig")
	if not (rig is Node) or rig.get("camera") == null:
		return
	var vp: Viewport = (rig.get("camera") as Camera3D).get_viewport()
	if vp is SubViewport:
		(vp as SubViewport).size = size
		(vp as SubViewport).size_2d_override = size
		(vp as SubViewport).size_2d_override_stretch = true
	if _activity.has_method("update_now"):
		_activity.call("update_now")


func _view_size() -> Vector2:
	var rig: Variant = _main.get("camera_rig")
	if not (rig is Node) or rig.get("camera") == null:
		return Vector2.ZERO
	return (rig.get("camera") as Camera3D).get_viewport().get_visible_rect().size


func _on_spawned(person: Node) -> void:
	if _spots.size() >= 10 or not (person is Node3D):
		return
	var p: Vector3 = (person as Node3D).global_position
	_spots.append("%s(%.2f,%.2f,%.2f)" % [String(person.name), p.x, p.y, p.z])


func _on_stashed(person: Variant, kind: String) -> void:
	if not _started or not is_instance_valid(person):
		return
	var at: Vector3 = (person as Node3D).global_position
	if kind == "door" and _in_view(at, 2.0):
		_doors_view += 1
	elif kind == "kiosk" and _in_view(at, 2.0):
		_kiosk_view_events += 1


func _on_emerged(person: Variant, kind: String) -> void:
	if not _started or not is_instance_valid(person):
		return
	var at: Vector3 = (person as Node3D).global_position
	if kind == "door" and _in_view(at, 2.0):   # CityLife meldet den Weg hinaus (door/kiosk/car)
		_doors_view += 1
	elif kind == "kiosk" and _in_view(at, 2.0):
		_kiosk_view_events += 1


func _physics_process(delta: float) -> void:
	if _done or not _started:
		return
	var tok := Walker.path_tokens_used
	_tok_frame_max = maxi(_tok_frame_max, tok - _tok_last)
	_tok_last = tok
	_t += delta
	if _t >= _sample_at:
		_sample_at += SAMPLE
		_sample()
	if _t >= _window_at:
		_end_window()
		_window_at += WINDOW
	if _t >= _limit:
		_finish()


func _in_view(pos: Vector3, margin: float) -> bool:
	return bool(_activity.call("in_view_i", pos, margin))


func _empty_sums() -> Dictionary:
	return {"n": 0, "awake": 0.0, "in_view": 0.0, "cit": 0.0, "moving": 0.0, "idle": 0.0, "groups": 0.0, "g3": 0, "breaks": 0.0,
		"kview": 0, "l_in": 0.0, "l_mov": 0.0, "l_idle": 0.0, "panic": 0.0, "c_break": 0.0, "c_group": 0.0, "c_rest": 0.0,
		"free": 0.0, "f_mov": 0.0, "f_idle": 0.0, "l_free": 0.0}


func _reset_window() -> void:
	_w = _empty_sums()


func _sample() -> void:
	var stats: Dictionary = _activity.get("stats")
	var cit := 0
	var moving := 0
	var idle := 0
	var breaks := 0
	var panic := 0
	var c_break := 0
	var c_group := 0
	var c_rest := 0
	var free := 0
	var f_mov := 0
	var f_idle := 0
	var group_view := {}
	var seen := {}
	for p: Variant in (_crowd.get("awake") as Array):
		if not is_instance_valid(p):
			continue
		var n := p as Node3D
		var id := n.get_instance_id()
		var pos := n.global_position
		var last: Variant = _last_pos.get(id)
		seen[id] = pos
		if not n.visible or bool(n.get("is_dead")):
			continue
		if not _in_view(pos, 0.0):
			continue
		if n.has_meta("life_group"):
			var gid := int(n.get_meta("life_group"))
			group_view[gid] = int(group_view.get(gid, 0)) + 1
		var on_break := BreakRoles.on_break(n)
		if on_break:
			breaks += 1
			_break_ids[id] = true
		if not (String(n.get("role")) in ROLES):
			continue
		var home: Variant = n.get("home")
		if home is Vector3 and (home as Vector3).is_finite():
			continue
		if n.get("persuaded_by") != null or n.has_meta("mission_unit") or n.has_meta("no_respawn"):
			continue
		cit += 1
		if float(n.get("panic_time")) > 0.0:
			panic += 1
		var moved := last is Vector3 and Vector2(pos.x - (last as Vector3).x, pos.z - (last as Vector3).z).length() >= MOVE_MIN
		var is_free := not on_break and not n.has_meta("life_group")
		if is_free:
			free += 1
		if moved:
			moving += 1
			if is_free:
				f_mov += 1
		elif not _purposeful(n, on_break):
			idle += 1
			if is_free:
				f_idle += 1
		elif on_break:
			c_break += 1
		elif n.has_meta("life_group"):
			c_group += 1
		elif bool(n.get("resting")):
			c_rest += 1
	_last_pos = seen
	var g3 := false
	for gid: Variant in group_view:
		if int(group_view[gid]) >= 3:
			g3 = true
	var kview := false
	if _passages != null:
		for id: String in _passages.call("entrance_ids"):
			var info: Dictionary = _passages.call("entrance_info", id)
			if bool(info.get("usable", false)) and info.get("stand") is Vector3 and _in_view(info["stand"], -3.0):
				kview = true
				break
	var row := {"awake": float(stats.get("people_awake", 0)), "in_view": float(stats.get("people_in_view", 0)), "cit": float(cit),
		"moving": float(moving), "idle": float(idle), "groups": 0.0, "g3": 1 if g3 else 0, "breaks": float(breaks),
		"kview": 1 if kview else 0, "l_in": 0.0, "l_mov": 0.0, "l_idle": 0.0, "panic": float(panic), "c_break": float(c_break),
		"c_group": float(c_group), "c_rest": float(c_rest), "free": float(free), "f_mov": float(f_mov), "f_idle": float(f_idle)}
	if _mode_b:
		var ls: Dictionary = _life.get("stats")
		row["l_in"] = float(ls.get("in_view", 0))
		row["l_mov"] = float(ls.get("moving_in_view", 0))
		row["l_idle"] = float(ls.get("idle_in_view", 0))
		row["l_free"] = float(ls.get("in_view_free", 0))
		if _groups != null:
			row["groups"] = float(_groups.call("active_count"))
	_add(_w, row)
	if _t >= WARMUP:
		_add(_all, row)


func _add(sums: Dictionary, row: Dictionary) -> void:
	sums["n"] = int(sums["n"]) + 1
	for k: String in row:
		if sums[k] is int:
			sums[k] = int(sums[k]) + int(row[k])
		else:
			sums[k] = float(sums[k]) + float(row[k])


## Ziellos? Wer steht, aber etwas tut (Pause, Gruppe, Verweilen, Bindung, Skriptbahn, Kontrolle, Gefecht, Panik), zählt nicht.
func _purposeful(n: Node3D, on_break: bool) -> bool:
	if on_break or bool(n.get("resting")) or bool(n.get("life_hold")) or bool(n.get("controlled")):
		return true
	if bool(n.get("hold_still")) or bool(n.get("hands_up")) or bool(n.get("in_combat")) or float(n.get("panic_time")) > 0.0:
		return true
	if n.get("in_vehicle") != null or n.get("boarding") != null or bool(n.get("displaced")):
		return true
	if n.has_method("is_on_script_path") and bool(n.call("is_on_script_path")):
		return true
	for meta: String in PURPOSE_METAS:
		if n.has_meta(meta):
			return true
	return false


func _snapshot_base() -> void:
	_base = {"entered": 0, "emerged": 0, "descents": 0, "emerges": 0, "direct": 0, "owners": 0, "arrivals": 0, "doors_view": _doors_view,
		"kiosk_view": _kiosk_view_events, "tok": Walker.path_tokens_used, "formed": 0}
	if _mode_b:
		var ls: Dictionary = _life.get("stats")
		_base["entered"] = int(ls.get("entered", 0))
		_base["emerged"] = int(ls.get("emerged", 0))
		ls["tick_usec_max"] = 0   # je Fenster neu (Probe: geteiltes Dictionary)
		for key: String in ["supervise_usec_max", "feed_usec_max", "groups_usec_max"]:
			ls[key] = 0
		if _kiosks != null:
			var ks: Dictionary = _kiosks.get("stats")
			_base["descents"] = int(ks.get("descents", 0))
			_base["emerges"] = int(ks.get("emerges", 0))
			_base["direct"] = int(ks.get("direct", 0))
		if _groups != null:
			_base["formed"] = int((_groups.get("stats") as Dictionary).get("formed", 0))
	if _street != null:
		var ss: Dictionary = _street.get("stats")
		_base["owners"] = int(ss.get("owners", 0))
		_base["arrivals"] = int(ss.get("arrivals", 0))
	_tok_frame_max = 0


func _end_window() -> void:
	var n := maxf(float(_w["n"]), 1.0)
	var rec := {"t": _window_at, "awake": float(_w["awake"]) / n, "in_view": float(_w["in_view"]) / n, "cit": float(_w["cit"]) / n,
		"moving": float(_w["moving"]) / n, "idle": float(_w["idle"]) / n, "groups": float(_w["groups"]) / n,
		"g3": float(_w["g3"]) / n, "breaks": float(_w["breaks"]) / n, "kview": float(_w["kview"]) / n,
		"tok_s": float(Walker.path_tokens_used - int(_base["tok"])) / WINDOW, "tok_f": _tok_frame_max,
		"doors_view": _doors_view - int(_base["doors_view"]), "kiosk_view": _kiosk_view_events - int(_base["kiosk_view"]),
		"entered": 0, "emerged": 0, "desc": 0, "emer": 0, "direct": 0, "dep": 0, "arr": 0, "tick": 0, "stash": 0, "formed": 0,
		"l_in": float(_w["l_in"]) / n, "l_mov": float(_w["l_mov"]) / n, "l_idle": float(_w["l_idle"]) / n,
		"panic": float(_w["panic"]) / n, "c_break": float(_w["c_break"]) / n, "c_group": float(_w["c_group"]) / n,
		"c_rest": float(_w["c_rest"]) / n, "free": float(_w["free"]) / n, "f_mov": float(_w["f_mov"]) / n,
		"f_idle": float(_w["f_idle"]) / n, "l_free": float(_w["l_free"]) / n}
	if _mode_b:
		var ls: Dictionary = _life.get("stats")
		rec["entered"] = int(ls.get("entered", 0)) - int(_base["entered"])
		rec["emerged"] = int(ls.get("emerged", 0)) - int(_base["emerged"])
		rec["tick"] = int(ls.get("tick_usec_max", 0))
		rec["tick_parts"] = "%d/%d/%d" % [int(ls.get("supervise_usec_max", 0)), int(ls.get("feed_usec_max", 0)),
			int(ls.get("groups_usec_max", 0))]
		rec["stash"] = int(_life.call("away_count"))
		rec["vt"] = int(ls.get("view_target", 0))
		if _kiosks != null:
			var ks: Dictionary = _kiosks.get("stats")
			rec["desc"] = int(ks.get("descents", 0)) - int(_base["descents"])
			rec["emer"] = int(ks.get("emerges", 0)) - int(_base["emerges"])
			rec["direct"] = int(ks.get("direct", 0)) - int(_base["direct"])
		if _groups != null:
			rec["formed"] = int((_groups.get("stats") as Dictionary).get("formed", 0)) - int(_base["formed"])
	if _street != null:
		var ss: Dictionary = _street.get("stats")
		rec["dep"] = int(ss.get("owners", 0)) - int(_base["owners"])
		rec["arr"] = int(ss.get("arrivals", 0)) - int(_base["arrivals"])
	_windows.append(rec)
	var cit := maxf(float(rec["cit"]), 0.001)
	var fr := maxf(float(rec["free"]), 0.001)
	_say(("t=%3.0f awake=%.0f in_view=%.1f free=%.1f mov=%.0f%% idle=%.0f%% | cit=%.1f moving=%.1f(%.0f%%) idle=%.1f(%.0f%%) panic=%.1f stand:break=%.1f group=%.1f rest=%.1f | life in=%.1f free=%.1f mov=%.1f idle=%.1f" +
		" stash=%d entered=%d emerged=%d doors_view=%d | groups=%.1f formed=%d g3=%.0f%% | kiosk desc=%d em=%d direct=%d view_ev=%d" +
		" kview=%.0f%% | cars dep=%d arr=%d | breaks_view=%.1f uniq=%d | tok/s=%.1f tok/f=%d | tick=%dus (sup/feed/grp %s) vt=%d pop=%d") % [
		float(rec["t"]), float(rec["awake"]), float(rec["in_view"]), float(rec["free"]), 100.0 * float(rec["f_mov"]) / fr,
		100.0 * float(rec["f_idle"]) / fr, float(rec["cit"]), float(rec["moving"]),
		100.0 * float(rec["moving"]) / cit, float(rec["idle"]), 100.0 * float(rec["idle"]) / cit, float(rec["panic"]),
		float(rec["c_break"]), float(rec["c_group"]), float(rec["c_rest"]),
		float(rec["l_in"]), float(rec["l_free"]), float(rec["l_mov"]), float(rec["l_idle"]), int(rec["stash"]), int(rec["entered"]), int(rec["emerged"]),
		int(rec["doors_view"]), float(rec["groups"]), int(rec["formed"]), 100.0 * float(rec["g3"]), int(rec["desc"]),
		int(rec["emer"]), int(rec["direct"]), int(rec["kiosk_view"]), 100.0 * float(rec["kview"]), int(rec["dep"]), int(rec["arr"]),
		float(rec["breaks"]), _break_ids.size(), float(rec["tok_s"]), int(rec["tok_f"]), int(rec["tick"]), String(rec.get("tick_parts", "-")), int(rec.get("vt", 0)), _population()])
	_reset_window()
	_snapshot_base()


func _population() -> int:
	if _crowd.has_method("stats"):
		return int((_crowd.call("stats") as Dictionary).get("population", -1))
	return -1


func _finish() -> void:
	_done = true
	var n := maxf(float(_all["n"]), 1.0)
	var minutes := maxf((_limit - WARMUP) / 60.0, 0.01)
	var cit := float(_all["cit"]) / n
	var moving := float(_all["moving"]) / n
	var idle := float(_all["idle"]) / n
	var free := float(_all["free"]) / n
	var f_mov := float(_all["f_mov"]) / n
	var f_idle := float(_all["f_idle"]) / n
	var measured: Array[Dictionary] = []
	for rec: Dictionary in _windows:
		if float(rec["t"]) > WARMUP:
			measured.append(rec)
	var doors := 0
	var dep := 0
	var arr := 0
	var kiosk_uses := 0
	var tok_total := 0.0
	var tok_f := 0
	var tick_ok := 0
	var tick_max := 0
	for rec: Dictionary in measured:
		doors += int(rec["doors_view"])
		dep += int(rec["dep"])
		arr += int(rec["arr"])
		kiosk_uses += int(rec["desc"]) + int(rec["emer"])
		tok_total += float(rec["tok_s"]) * WINDOW
		tok_f = maxi(tok_f, int(rec["tok_f"]))
		tick_max = maxi(tick_max, int(rec["tick"]))
		if int(rec["tick"]) < 2000:
			tick_ok += 1
	var secs := maxf(float(measured.size()) * WINDOW, 1.0)
	_say("SUMMARY mode=%s seed=%d awake=%.1f in_view=%.1f free=%.1f free_moving=%.1f free_idle=%.1f cit=%.1f moving=%.1f idle=%.1f groups=%.2f g3=%.0f%% breaks_view=%.2f breaks_uniq=%d kview=%.0f%% doors_view=%d (%.1f/min) kiosk_uses=%d dep=%d arr=%d tok/s=%.2f tok/f_max=%d tick_max=%dus tick<2ms=%d/%d" % [
		"B" if _mode_b else "A", LifeSeed.value, float(_all["awake"]) / n, float(_all["in_view"]) / n, free, f_mov, f_idle, cit,
		moving, idle,
		float(_all["groups"]) / n, 100.0 * float(_all["g3"]) / n, float(_all["breaks"]) / n, _break_ids.size(),
		100.0 * float(_all["kview"]) / n, doors, float(doors) / minutes, kiosk_uses, dep, arr, tok_total / secs, tok_f, tick_max,
		tick_ok, measured.size()])
	_diag()
	if not _mode_b:
		_say("MODE A – keine Abnahme (Vergleichswerte für B)")
		get_tree().quit()
		return
	var fails := 0
	fails += _check("density free>=8", free >= 8.0, "%.1f (all citizens %.1f)" % [free, cit])
	fails += _check("free moving>=60%", f_mov >= 0.6 * free, "%.0f%% (all citizens %.0f%%)" % [100.0 * f_mov / maxf(free, 0.001),
		100.0 * moving / maxf(cit, 0.001)])
	fails += _check("free idle<=10%", f_idle <= 0.1 * free, "%.0f%%" % (100.0 * f_idle / maxf(free, 0.001)))
	fails += _check("group>=3 visible in >=40% samples", float(_all["g3"]) / n >= 0.4, "%.0f%%" % (100.0 * float(_all["g3"]) / n))
	fails += _check("doors>=6/min in view", float(doors) / minutes >= 6.0, "%.1f/min" % (float(doors) / minutes))
	fails += _check("car departure>=1", dep >= 1, str(dep))
	fails += _check("car arrival with exit>=1", arr >= 1, str(arr))
	if float(_all["kview"]) > 0.0:
		fails += _check("kiosk use>=1 (kiosk in view)", kiosk_uses >= 1, "%d (in view %.0f%%)" % [kiosk_uses,
			100.0 * float(_all["kview"]) / n])
	else:
		_say("CHECK kiosk use: SKIP (no kiosk in view)")
	fails += _check("visible breaks>=2", _break_ids.size() >= 2, str(_break_ids.size()))
	fails += _check("path tokens mean<=5/s", tok_total / secs <= 5.0, "%.2f/s" % (tok_total / secs))
	fails += _check("path tokens <=1 per physics frame", tok_f <= 1, str(tok_f))
	fails += _check("CityLife tick<2ms in >=90% windows", float(tick_ok) >= 0.9 * float(measured.size()),
		"%d/%d (max %dus)" % [tick_ok, measured.size(), tick_max])
	_say("PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit()


## Zählerstände der Systeme (Fehlersuche): Besorgungen je Art und Gründe (CityLife), Gruppen, Kiosks, Autos, Pausen
func _diag() -> void:
	if _mode_b:
		var ls: Dictionary = _life.get("stats")
		_say("DIAG life errands=%d aborted=%d relocated=%d buried=%d pois=%d view_target=%d kinds=%s" % [int(ls.get("errands", 0)),
			int(ls.get("aborted", 0)), int(ls.get("relocated", 0)), int(ls.get("buried", 0)), int(ls.get("pois", 0)),
			int(ls.get("view_target", 0)), str(ls.get("kinds", {}))])
		_say("DIAG life why=%s" % str(ls.get("why", {})))
		var parts := {}
		for key: Variant in ls:
			if String(key).begins_with("P_") or String(key).ends_with("_usec_max"):
				parts[key] = ls[key]
		_say("DIAG life parts=%s" % str(parts))
		if _groups != null:
			_say("DIAG groups=%s" % str(_groups.get("stats")))
		if _kiosks != null:
			_say("DIAG kiosks=%s" % str(_kiosks.get("stats")))
	if _street != null:
		_say("DIAG street=%s last_abort=%s" % [str(_street.get("stats")), str(_street.get("last_abort"))])
	var br: Variant = _main.get("breaks")
	if br is Object and is_instance_valid(br):
		_say("DIAG breaks=%s" % str((br as Object).get("stats")))
	_say("DIAG crowd=%s activity=%s" % [str(_crowd.call("stats")) if _crowd.has_method("stats") else "-",
		str(_activity.get("stats"))])


func _check(name: String, ok: bool, value: String) -> int:
	_say("CHECK %s: %s %s" % [name, "PASS" if ok else "FAIL", value])
	return 0 if ok else 1
