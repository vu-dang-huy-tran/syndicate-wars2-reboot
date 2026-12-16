extends Node
## sniper_scope.gd – ZIELFERNROHR (2026-11-25): Steuerknoten des Fernrohrs der Long Range Rifle (Vertrag S/zielfernrohr/VERTRAG.md §1,
## §2.1, §3.5, §8.2). Nutzer 24.11.: „beim sniper, wenn ich auf die mittlere maustaste drücke wechselt er die sicht und die kamera sieht
## aus der ego perspektive des schützen ich sehe in das fernglass und kann bis 10 fach reinzoomen. wenn ich mit dem mouse rad bis zum ende
## rauszoome wechsel ich wieder in die iso sicht.“
##
## WER HÄNGT MICH EIN: camera_rig._ready per call_deferred (_scope_spawn) an get_tree().current_scene (= main), genau einmal, rig = die
## Spielkamera. main.gd bleibt unberührt. Kein Autoload, kein statischer Knotenverweis (Exit 139): Knoten nur in Instanzfeldern, der
## gemeinsame Zustand liegt als Werte in scope_state.gd.
## TAKT: process_priority −20, PROCESS_MODE_ALWAYS – Eingabe in _input, je Bild rig.scope_step (Pose, Fokus, ScopeState), danach im
## Visier combat.local_aim auf die Bildmitte (dirty): combat (0) löst im selben Bild mit der neuen Kameralage auf, die Module (+10) lesen
## danach. Ohne die −20 hinge das Ziel ein Bild hinterher.
## EINGABE: _input kommt vor main._input/_unhandled_input und vor der GUI. In Iso wird nur die Mitteltaste verbraucht. Im Visier: die
## ganze Maus, Esc (keine Pause), X und I (Röntgen/Sichtkegel gesperrt). Die Austrittstasten (§1.3: Ziffern 1–6, Leertaste, Tab, Strg+Tab,
## Strg+Ziffer, F, J, H, F10) beenden das Visier und laufen weiter – die Ziffer wählt danach wie gewohnt. Beim Tippen (ChatLine.typing)
## läuft alles durch, das Visier bleibt offen. KEINE Tastenhinweise (Nutzerregel aufgeräumtes HUD).
## HUD: Iso-Teile blenden weich aus (gemerkt, beim Ende exakt zurück), hud.layer 36 (nur notoriety_banner bleibt sichtbar, über der
## Linse 35), Laser/Wege/Kegel/Zielmarke aus, Wähler zu. Eigener Körper auf Sichtebene 20 (Kamera ohne Bit 19, Schatten bleiben).
## MODULE: _ready legt die sieben Module der Trupps BILD und AUGENHOEHE per load() an (fehlt eins, fehlt nur dieses Stück), an die Eltern
## aus Vertrag §2.1, unsichtbar – ihre Sichtbarkeit führen sie danach selbst; nach main._world_ready je Modul einmal setup(main, rig).
## KEINE REGEL: Schaden, Streuung, Reichweite, Durchschlag, Zeugen, Polizei und Teamnebel bleiben (EIN Regelwerk) – Sicht und Eingabe.
## Geschossen wird über den Befehlsweg (combat.set_trigger -> FIRE_PRESS mit dem Weltzielzustand).

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const Config = preload("res://scripts/config.gd")
const ChatLine = preload("res://scripts/ui/chat_line.gd")
const Command = preload("res://scripts/net/command.gd")
const Commands = preload("res://scripts/net/commands.gd")
const VisionModes = preload("res://scripts/render/vision_modes.gd")

## Waffen mit Fernrohr und ihre höchste Vergrößerung (datengetrieben – die Repulsor Rifle wäre eine Zeile, Stufe 2)
const SCOPE_WEAPONS := {"long_range_rifle": 10.0}
const SENS_DEG_PER_PX := 0.07       # Maus im Visier: Grad je Pixel bei 1×, × (fov / 40°)
const HIDE_LAYER := 1 << 19         # Sichtebene 20: eigener Körper (Kamera sieht sie im Visier nicht)
const BODY_REFRESH := 0.5           # so oft (s) die Sichtebene nachziehen (Klon-Körper, neuer Mantel)
const RUN_EXIT := 0.25              # so lange (s) über Config.AIM_RUN_SPEED: Austritt
const DOWN_HOLD := 0.3              # Tod/Liegen: so lange Störung bei stehender Kamera, dann hinaus
const DRAW_GRACE := 1.0             # eben gezogen: so lange (s) darf weapon_drawn noch nachkommen (Mehrspieler-Echo)
const MAG_DWELL := 0.75             # eine Raste gilt als „benutzt“, wenn sie so lange stand (oder bei einem Schuss)
const HUD_LAYER := 36               # hud.layer im Visier (Linse 35, net_hud 39, mission_hud 40, Grafik-Werkstatt 41)
const HUD_KEYS := ["agent_bar", "minimap", "side_column", "target_info", "combat_mode", "hq_window"]
const AUX_KEYS := ["laser_sight", "agent_paths", "vision_cones", "target_marker"]
const PICKER_KEYS := ["weapon_picker", "floor_picker"]
const DISTRICT_BANNER_PATH := "res://scripts/ui/district_banner.gd"
const TXT_NEEDS_RIFLE := "NEEDS LONG RANGE RIFLE"
## Module (Vertrag §2.1): Pfad, Knotenname, Eltern ("main" = Szene, "camera" = Spielkamera, "world" = Eltern des Pivots)
const MODULES := [
	["res://scripts/ui/scope_overlay.gd", "ScopeOverlay", "main"],
	["res://scripts/render/scope_world.gd", "ScopeWorld", "main"],
	["res://scripts/world/scope_detail.gd", "ScopeDetail", "main"],
	["res://scripts/effects/scope_sky.gd", "ScopeSky", "camera"],
	["res://scripts/effects/scope_trace.gd", "ScopeTrace", "world"],
	["res://scripts/effects/scope_glint.gd", "ScopeGlint", "world"],
	["res://scripts/world/scope_occluders.gd", "ScopeOccluders", "world"],
]

## Zuletzt benutzte Raste (Index in ScopeState.MAGS), je Sitzung, Vorgabe 2×. Eine Zahl, kein Knoten.
static var _last_mag := 2

var rig = null                      # camera_rig (setzt camera_rig._scope_spawn vor dem Einhängen)
var _main: Node = null
var _combat = null
var _interiors = null
var _modules: Array = []
var _setup_done := false
var _agent: Node3D = null           # der Schütze dieses Visiers
var _drawn_seen := false
var _age := 0.0
var _run_t := 0.0
var _held_l := false
var _held_r := false
var _hud_off := false               # eine Sitzung läuft: HUD gemerkt und ausgeblendet
var _capture_on := false            # Maus gefangen, combat.scope_agent gesetzt
var _body_on := false               # eigener Körper auf Sichtebene 20, Röntgen aus
var _hud_items: Array = []          # [Instanz-ID, visible, modulate.a]
var _aux_items: Array = []          # [Instanz-ID, visible]
var _hud_layer := -1
var _hud_alpha := 1.0
var _district = null
var _body_layers := {}              # Instanz-ID (int) -> alte layers
var _body_t := 0.0
var _cull_saved := 0
var _vision_saved := -1
var _dwell_index := -1
var _dwell_t := 0.0
var _frame_us := 0
var _last_phase := 0
# Testschnittstelle (stats)
var _entries := 0
var _exits := 0
var _rejects := 0
var _last_reject := ""
var _entry_ms := 0.0
var _entry_list: Array = []


func _init() -> void:
	name = "SniperScope"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -20
	_main = get_parent()
	ScopeState.reset()
	_spawn_modules()


## Die sieben Module per load() anlegen (fehlende Datei = Modul fehlt, kein Fehler), an ihre Eltern hängen, unsichtbar. Die 3D-Module
## bauen Netz und Material in ihrem _ready – so stehen sie beim Vorwärmen (pipeline_warmup) schon im Baum.
func _spawn_modules() -> void:
	var cam: Node = null
	var world: Node = null
	if rig != null and is_instance_valid(rig):
		cam = rig.get("camera")
		world = (rig as Node).get_parent()
	for spec in MODULES:
		var path := String(spec[0])
		if not ResourceLoader.exists(path):
			continue
		var parent: Node = _main
		if String(spec[2]) == "camera":
			parent = cam
		elif String(spec[2]) == "world":
			parent = world
		if parent == null or not is_instance_valid(parent) or parent.get_node_or_null(NodePath(String(spec[1]))) != null:
			continue
		var script: Variant = load(path)
		if not (script is GDScript) or not (script as GDScript).can_instantiate():
			continue
		var node: Variant = (script as GDScript).new()
		if not (node is Node):
			continue
		(node as Node).name = String(spec[1])
		parent.add_child(node as Node)
		_set_visible(node as Node, false)
		_modules.append(node)


## Nach dem Aufbau (main._world_ready): Verweise holen, Signale verbinden, je Modul einmal setup(main, rig)
func _try_setup() -> void:
	if not _world_ok():
		return
	_setup_done = true
	_combat = _main.get("combat")
	_interiors = _main.get("interiors")
	rig.set("scope_combat", _combat)
	if _combat != null and is_instance_valid(_combat) and _combat.has_signal("scope_shot"):
		_combat.connect("scope_shot", _on_scope_shot)
	if rig.has_signal("scope_state_changed"):
		rig.connect("scope_state_changed", _on_scope_state)
	_find_district()
	for m in _modules:
		if m != null and is_instance_valid(m) and (m as Node).has_method("setup"):
			(m as Node).call("setup", _main, rig)
	print("[SCOPE] Fernrohr bereit: %d/%d Module" % [_modules.size(), MODULES.size()])


func _process(delta: float) -> void:
	if not _setup_done:
		_try_setup()
		return
	var ph := ScopeState.phase
	if ph == ScopeState.OFF:
		if _hud_off or _capture_on or _body_on:
			_sync()   # jemand anderes hat beendet (Zwischensequenz, Rückfall im Rig): aufräumen
		_last_phase = ph
		return
	var now := Time.get_ticks_usec()
	if ph == ScopeState.IN:
		_entry_ms = maxf(_entry_ms, float(now - _frame_us) / 1000.0)
	_frame_us = now
	if _must_cut():
		exit(true)
		return
	if ph == ScopeState.IN or ph == ScopeState.ON:
		_check_rules(delta)
	rig.set("scope_breath_held", ScopeState.phase == ScopeState.ON and Input.is_key_pressed(KEY_SHIFT) and not ChatLine.typing)
	rig.scope_step(delta)
	_sync()
	ph = ScopeState.phase
	if _last_phase == ScopeState.IN and ph != ScopeState.IN:
		_entry_list.append(snappedf(_entry_ms, 0.1))   # längstes Bild dieses Eintritts
	_last_phase = ph
	if ph == ScopeState.OFF:
		return
	if _body_on:
		_body_t += delta
		if _body_t >= BODY_REFRESH:
			_body_t = 0.0
			_body_apply()
	_hud_fade(float(rig.scope_hud_alpha()))
	if ph == ScopeState.ON:
		_feed_combat()
		_track_mag(delta)
	else:
		_hold_aim()


# ==============================================================================
#  EINGABE (Vertrag §1.2, §1.3)
# ==============================================================================

func _input(event: InputEvent) -> void:
	if not _setup_done or ChatLine.typing or not _world_ok() or get_tree().paused:
		return   # Tippen, Pause (Menü): alles läuft durch – ein offenes Visier schließt _process sofort
	var ph := ScopeState.phase
	if ph == ScopeState.OFF:
		var middle := event as InputEventMouseButton
		if middle != null and middle.button_index == MOUSE_BUTTON_MIDDLE:
			get_viewport().set_input_as_handled()
			if middle.pressed:
				try_enter()
		return
	if event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
		if ph == ScopeState.ON and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
			var s := SENS_DEG_PER_PX * ScopeState.fov / ScopeState.BASE_FOV
			rig.scope_look(-rel.x * s, -rel.y * s)
		return
	if event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_trigger(mb.button_index == MOUSE_BUTTON_LEFT, mb.pressed)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed and ph == ScopeState.ON:
					_step_mag(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and ph == ScopeState.ON:
					_step_mag(-1)   # bei 1× hinaus (Wunsch Nutzer)
			MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					exit()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()   # verbraucht: keine Pause
		exit()
	elif key.keycode == KEY_X or key.keycode == KEY_I:
		get_viewport().set_input_as_handled()   # Röntgen/Sichtkegel im Fernrohr gesperrt
	elif _is_exit_key(key):
		exit()   # NICHT verbraucht: die Taste wirkt danach wie gewohnt


## Austrittstasten, die danach normal weiterlaufen
static func _is_exit_key(key: InputEventKey) -> bool:
	var k := key.keycode
	if key.ctrl_pressed and k >= KEY_0 and k <= KEY_9:
		return true   # Strg+Ziffer (Schnellwahl der Waffe)
	if k >= KEY_1 and k <= KEY_6:
		return true
	return k == KEY_SPACE or k == KEY_TAB or k == KEY_F or k == KEY_J or k == KEY_H or k == KEY_F10


## Links ODER Rechts: Abzug auf die Bildmitte – Drücken nur im Visier, Loslassen immer (beide los = Abzug los)
func _trigger(left: bool, pressed: bool) -> void:
	if _combat == null or not is_instance_valid(_combat):
		return
	var was := _held_l or _held_r
	if pressed:
		if ScopeState.phase != ScopeState.ON:
			return
		if left:
			_held_l = true
		else:
			_held_r = true
		if not was:
			_combat.set_trigger(true, _center())
		return
	if left:
		_held_l = false
	else:
		_held_r = false
	if not (_held_l or _held_r):
		_combat.set_trigger(false, _center())


## Mausrad: Raste ±1; unter 1× = Austritt
func _step_mag(d: int) -> void:
	var i := ScopeState.mag_index + d
	if i < 0:
		exit()
		return
	rig.scope_set_mag_index(mini(i, ScopeState.MAGS.size() - 1))


# ==============================================================================
#  EINTRITT (Vertrag §1.1)
# ==============================================================================

## Mittlere Maustaste (auch für den Testtreiber): Schützen wählen, Gewehr ziehen, ersten Blick bestimmen, Visier starten.
## false = abgelehnt (Ton; ohne Gewehr in der Auswahl zusätzlich das Banner) oder schon offen.
func try_enter() -> bool:
	if ScopeState.phase != ScopeState.OFF or not _setup_done or not _world_ok():
		return false
	if _blocked():
		_reject("blocked", false, false)   # Sperre, Zwischensequenz, Ladeschirm, Zuschauen: still (kein Ton)
		return false
	var squad = _main.get("squad")
	if squad == null or not is_instance_valid(squad) or not squad.has_method("selected_agents"):
		_reject("no squad", false)
		return false
	var cam: Camera3D = rig.get("camera")
	var mouse := get_viewport().get_mouse_position()
	var scale := _screen_scale()
	var armed := 0
	var best: Node3D = null
	var best_d := INF
	for agent in squad.selected_agents():
		if not SCOPE_WEAPONS.has(String(agent.weapon_name)):
			continue
		armed += 1
		if not _can_scope(agent):
			continue
		# Kopf im Bild am nächsten am Zeiger; Gleichstand: kleinste Nummer (Reihenfolge der Auswahl)
		var head: Vector3 = agent.global_position + Vector3.UP * float(agent.body_height) * 0.93
		var d := INF
		if cam != null and not cam.is_position_behind(head):
			d = (cam.unproject_position(head) * scale).distance_to(mouse)
		if best == null or d < best_d:
			best = agent
			best_d = d
	if best == null:
		_reject("no rifle" if armed == 0 else "position", armed == 0)
		return false
	if not bool(best.get("weapon_drawn")):
		# Nur eingesteckt: ziehen wie Tab (ECHO-Befehl, im Mehrspieler richtig), Ziehton wie main._toggle_selected_weapons
		Commands.execute(Command.make(_player(), Command.TOGGLE_DRAW, [best]))
		var hud = _main.get("hud")
		var picker = hud.get("weapon_picker") if hud != null and is_instance_valid(hud) else null
		if picker != null and is_instance_valid(picker) and picker.has_method("play_handling_sound"):
			picker.call("play_handling_sound", true)
	_agent = best
	_drawn_seen = bool(best.get("weapon_drawn"))
	_age = 0.0
	_run_t = 0.0
	_entry_ms = 0.0
	_frame_us = Time.get_ticks_usec()
	if not rig.scope_enter(best, _first_look(), _last_mag):
		_agent = null
		_reject("camera", false)
		return false
	_entries += 1
	_dwell_index = ScopeState.mag_index
	_dwell_t = 0.0
	_last_phase = ScopeState.phase
	_sync()
	return true


## Darf dieser Agent jetzt durchs Fernrohr? Lebend, steht, zu Fuß, sichtbar im Spiel, draußen (Straße, Deck, Brücke) oder auf dem Dach,
## nicht unter der Erde, nicht auf der Kiosktreppe, nicht im OP, rennt nicht (Befund 8: keine Innenetage).
func _can_scope(agent) -> bool:
	if not agent.is_alive() or bool(agent.is_down) or agent.in_vehicle != null or bool(agent.displaced):
		return false
	if agent.has_method("is_on_script_path") and bool(agent.call("is_on_script_path")):
		return false
	if agent.has_method("in_surgery") and bool(agent.call("in_surgery")):
		return false
	if _interiors != null and is_instance_valid(_interiors):
		if bool(_interiors.is_underground(agent)):
			return false
		if int(_interiors.level_of(agent)) != -1 and not bool(_interiors.is_rooftop(agent)):
			return false
	return not agent.has_method("aim_speed") or float(agent.call("aim_speed")) < Config.AIM_RUN_SPEED


## Erster Blick: dorthin, wo die Maus in Iso gerade zeigt (combat.aim_point(true) nach frischer Auflösung am Zeiger)
func _first_look() -> Vector3:
	if _combat == null or not is_instance_valid(_combat):
		return Vector3.INF
	var la = _combat.get("local_aim")
	if la == null:
		return Vector3.INF
	la.screen = get_viewport().get_mouse_position()
	if _combat.has_method("_resolve_aim"):
		_combat.call("_resolve_aim")
	return _combat.aim_point(true, la)


func _blocked() -> bool:
	if bool(_main.get("input_locked")) or get_tree().paused or bool(rig.get("cinematic")) or ChatLine.typing:
		return true
	var intro: Variant = _main.get("_intro")
	if intro != null and is_instance_valid(intro):
		return true
	var spect: Variant = _main.get("spectate_player")
	return spect != null and int(spect) > 0


## Ablehnung: Ton über das Overlay (play_reject, falls vorhanden); Banner nur, wenn kein Gewählter ein Gewehr hat. Kein Waffenwechsel.
func _reject(why: String, banner: bool, sound := true) -> void:
	_rejects += 1
	_last_reject = why
	var overlay := _module("ScopeOverlay")
	if sound and overlay != null and overlay.has_method("play_reject"):
		overlay.call("play_reject")
	if banner:
		var mh = _main.get("mission_hud")
		if mh != null and is_instance_valid(mh) and mh.has_method("post_banner"):
			mh.call("post_banner", TXT_NEEDS_RIFLE)


# ==============================================================================
#  AUSTRITT (Vertrag §1.3)
# ==============================================================================

## Visier beenden: animiert (instant = false) oder sofort im selben Bild (exit_kind 2). Auch für den Testtreiber.
func exit(instant := false) -> void:
	if rig == null or not is_instance_valid(rig):
		if ScopeState.phase != ScopeState.OFF:
			ScopeState.reset()   # ohne Kamera gibt es nichts zurückzustellen außer dem eigenen Teil (_sync)
		_sync()
		return
	if ScopeState.phase != ScopeState.OFF:
		rig.scope_exit(instant)
	_sync()


func is_active() -> bool:
	return ScopeState.phase != ScopeState.OFF


## Testschnittstelle (Vertrag §8.2): Ein-/Austritte, Ablehnungen, längstes Bild je Eintritt (ms), Phase, Zahl der Module
func stats() -> Dictionary:
	return {"entries": _entries, "exits": _exits, "rejects": _rejects, "last_reject": _last_reject,
		"longest_entry_ms": float(_entry_list.back()) if not _entry_list.is_empty() else snappedf(_entry_ms, 0.1),
		"entry_ms": _entry_list.duplicate(), "phase": ScopeState.phase, "modules": _modules.size()}


## Sofort-Austritt: Eingabe gesperrt (Zwischensequenz, Missionsende), Pause, Zuschauen, Kamera weg
func _must_cut() -> bool:
	if not _world_ok():
		return true
	if bool(_main.get("input_locked")) or get_tree().paused or bool(rig.get("cinematic")):
		return true
	var spect: Variant = _main.get("spectate_player")
	return spect != null and int(spect) > 0


## Austrittsregeln je Bild (hinein und im Visier). true = Austritt ausgelöst.
func _check_rules(dt: float) -> bool:
	var a := _agent
	if a == null or not is_instance_valid(a) or a.is_queued_for_deletion():
		exit(true)
		return true
	_age += dt
	if bool(a.get("is_dead")) or bool(a.get("is_down")):
		_exit_with(1, DOWN_HOLD)   # Störung, Kamera steht 0,3 s (kein Ritt auf dem Ragdoll), dann hinaus
		return true
	var psycho: Variant = a.get("psycho_time")
	var lost: bool = a.get("in_vehicle") != null or bool(a.get("displaced")) or not bool(a.get("selected")) \
		or (psycho != null and float(psycho) > 0.0)
	if not lost and a.has_method("is_on_script_path"):
		lost = bool(a.call("is_on_script_path"))
	if not lost and a.has_method("in_surgery"):
		lost = bool(a.call("in_surgery"))
	if not lost and _interiors != null and is_instance_valid(_interiors):
		lost = bool(_interiors.is_underground(a)) or (int(_interiors.level_of(a)) != -1 and not bool(_interiors.is_rooftop(a)))
	if not lost:
		var running: bool = a.has_method("aim_speed") and float(a.call("aim_speed")) >= Config.AIM_RUN_SPEED
		_run_t = _run_t + dt if running else 0.0
		lost = _run_t >= RUN_EXIT
	if lost:
		_exit_with(1, 0.0)   # „SIGNAL LOST“
		return true
	var weapon := String(a.get("weapon_name"))
	var drawn := bool(a.get("weapon_drawn"))
	if drawn:
		_drawn_seen = true
	if not SCOPE_WEAPONS.has(weapon) or (not drawn and (_drawn_seen or _age > DRAW_GRACE)):
		_exit_with(0, 0.0)   # Waffe weg, gewechselt oder abgelegt (ein leeres Magazin bleibt offen)
		return true
	return false


func _exit_with(kind: int, hold: float) -> void:
	if rig != null and is_instance_valid(rig):
		rig.scope_exit(false, kind, hold)
	_sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ScopeState.phase != ScopeState.OFF:
		exit(true)   # Fensterfokus weg: sofort zurück, Maus frei


func _exit_tree() -> void:
	if ScopeState.phase != ScopeState.OFF and rig != null and is_instance_valid(rig):
		rig.scope_exit(true)
	_sync()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ScopeState.reset()


func _on_scope_state(_phase: int) -> void:
	_sync()


## Eigener Visier-Schuss (combat.scope_shot): Rückstoß an der Kamera, die Raste gilt als benutzt
func _on_scope_shot(_muzzle: Vector3, _path: PackedVector3Array, _stats: Dictionary) -> void:
	if rig != null and is_instance_valid(rig):
		rig.scope_kick()
	_last_mag = ScopeState.mag_index


# ==============================================================================
#  FLANKEN: HUD, Maus/Abzug, eigener Körper (idempotent – je Bild und bei jedem Phasenwechsel)
# ==============================================================================

func _sync() -> void:
	var ph := ScopeState.phase
	var live := ph == ScopeState.IN or ph == ScopeState.ON
	if ph != ScopeState.OFF and not _hud_off:
		_hud_begin()
	if ScopeState.world and live and not _capture_on:
		_capture_begin()
	if not live and _capture_on:
		_capture_end()
	if ScopeState.world and live and not _body_on:
		_body_begin()
	if not ScopeState.world and _body_on:
		_body_end()
	if ph == ScopeState.OFF and _hud_off:
		_hud_end()
		_closed()


## Umschalten im Schwarz: combat.scope_agent (Gruppe am Abzug = er, enger Griff), Maus gefangen
func _capture_begin() -> void:
	_capture_on = true
	_held_l = false
	_held_r = false
	if _combat != null and is_instance_valid(_combat) and _agent != null and is_instance_valid(_agent):
		_combat.set("scope_agent", _agent)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Beginn des Hinaus (und jeder Austrittsweg): Abzug los, scope_agent weg, Maus sichtbar
func _capture_end() -> void:
	_capture_on = false
	if _combat != null and is_instance_valid(_combat):
		_combat.set_trigger(false, _center())
		_combat.set("scope_agent", null)
		var la = _combat.get("local_aim")
		if la != null:
			la.scope = false
	_held_l = false
	_held_r = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Eigener Körper unsichtbar (Sichtebene 20, Schatten bleiben), Röntgen/Sichtkegel auf NORMAL
func _body_begin() -> void:
	_body_on = true
	_body_t = 0.0
	var cam: Camera3D = rig.get("camera") if rig != null and is_instance_valid(rig) else null
	if cam != null:
		_cull_saved = cam.cull_mask
		cam.cull_mask = _cull_saved & ~HIDE_LAYER
	_body_apply()
	_vision_saved = -1
	var vision = _main.get("vision")
	if vision != null and is_instance_valid(vision) and int(vision.get("mode")) != VisionModes.NORMAL:
		_vision_saved = int(vision.get("mode"))
		vision.call("set_mode", VisionModes.NORMAL)


## Alle GeometryInstance3D im Teilbaum des Schützen auf Sichtebene 20 (alte Werte je Instanz-ID, nur beim ersten Mal gemerkt)
func _body_apply() -> void:
	if _agent == null or not is_instance_valid(_agent):
		return
	var stack: Array[Node] = [_agent]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			var id := g.get_instance_id()
			if not _body_layers.has(id):
				_body_layers[id] = g.layers
			if g.layers != HIDE_LAYER:
				g.layers = HIDE_LAYER
		for c in n.get_children():
			stack.append(c)


## Zurück im Schwarz des Hinaus: Sichtebenen exakt, Kameramaske, Röntgenmodus wie vorher
func _body_end() -> void:
	_body_on = false
	for id in _body_layers.keys():
		var o := instance_from_id(int(id))
		if o != null and is_instance_valid(o) and o is GeometryInstance3D:
			(o as GeometryInstance3D).layers = int(_body_layers[id])
	_body_layers.clear()
	var cam: Camera3D = rig.get("camera") if rig != null and is_instance_valid(rig) else null
	if cam != null:
		cam.cull_mask = _cull_saved
	var vision = _main.get("vision") if _main != null and is_instance_valid(_main) else null
	if _vision_saved >= 0 and vision != null and is_instance_valid(vision) and int(vision.get("mode")) == VisionModes.NORMAL:
		vision.call("set_mode", _vision_saved)
	_vision_saved = -1


## Beginn (Phase IN): HUD-Teile merken (blenden über rig.scope_hud_alpha aus), hud.layer 36, Laser/Wege/Kegel/Zielmarke sofort aus,
## Wähler zu, ein gehaltener Iso-Abzug endet
func _hud_begin() -> void:
	_hud_off = true
	_hud_alpha = 1.0
	_hud_items.clear()
	_aux_items.clear()
	_hud_layer = -1
	var hud = _main.get("hud") if _main != null and is_instance_valid(_main) else null
	if hud != null and is_instance_valid(hud):
		for key in HUD_KEYS:
			_hud_track(hud.get(key))
		if _district != null and is_instance_valid(_district):
			_hud_track(_district)
		for key in PICKER_KEYS:
			var picker = hud.get(key)
			if picker != null and is_instance_valid(picker) and picker.has_method("close"):
				picker.call("close")
		if hud is CanvasLayer:
			_hud_layer = (hud as CanvasLayer).layer
			(hud as CanvasLayer).layer = HUD_LAYER
	if _main != null and is_instance_valid(_main):
		for key in AUX_KEYS:
			var n = _main.get(key)
			if n != null and is_instance_valid(n) and (n is Node3D or n is CanvasItem):
				_aux_items.append([(n as Object).get_instance_id(), bool(n.get("visible"))])
				n.set("visible", false)
	if _combat != null and is_instance_valid(_combat):
		_combat.set_trigger(false, get_viewport().get_mouse_position())


func _hud_track(c) -> void:
	if c == null or not is_instance_valid(c) or not (c is CanvasItem):
		return
	var ci := c as CanvasItem
	_hud_items.append([ci.get_instance_id(), ci.visible, ci.modulate.a])


## Deckkraft der gemerkten HUD-Teile (modulate, bei 0 auch visible = false)
func _hud_fade(alpha: float) -> void:
	if not _hud_off or is_equal_approx(alpha, _hud_alpha):
		return
	_hud_alpha = alpha
	for item in _hud_items:
		var o := instance_from_id(int(item[0]))
		if o == null or not is_instance_valid(o) or not (o is CanvasItem):
			continue
		var ci := o as CanvasItem
		var col := ci.modulate
		col.a = float(item[2]) * alpha
		ci.modulate = col
		var want: bool = bool(item[1]) and alpha > 0.001
		if ci.visible != want:
			ci.visible = want


## Ende: alles exakt auf den gemerkten Stand
func _hud_end() -> void:
	_hud_off = false
	for item in _hud_items:
		var o := instance_from_id(int(item[0]))
		if o == null or not is_instance_valid(o) or not (o is CanvasItem):
			continue
		var ci := o as CanvasItem
		var col := ci.modulate
		col.a = float(item[2])
		ci.modulate = col
		ci.visible = bool(item[1])
	_hud_items.clear()
	for item in _aux_items:
		var o := instance_from_id(int(item[0]))
		if o != null and is_instance_valid(o):
			o.set("visible", bool(item[1]))
	_aux_items.clear()
	var hud = _main.get("hud") if _main != null and is_instance_valid(_main) else null
	if _hud_layer >= 0 and hud != null and is_instance_valid(hud) and hud is CanvasLayer:
		(hud as CanvasLayer).layer = _hud_layer
	_hud_layer = -1
	_hud_alpha = 1.0


## Sitzung zu Ende: zählen, Maus frei; animiert beendet -> Maus auf den Bildpunkt des letzten Zielpunkts (Iso zielt weiter dorthin)
func _closed() -> void:
	_exits += 1
	_held_l = false
	_held_r = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if ScopeState.exit_kind != 2 and not _warp_to_aim() and _combat != null and is_instance_valid(_combat):
		_combat.set_aim(get_viewport().get_mouse_position())   # Punkt nicht im Bild: Iso zielt wieder unter die Maus
	_agent = null


## true = Maus steht auf dem Bildpunkt des letzten Zielpunkts (und combat zielt dorthin)
func _warp_to_aim() -> bool:
	if rig == null or not is_instance_valid(rig) or not rig.has_method("scope_aim_point"):
		return false
	var p: Vector3 = rig.scope_aim_point()
	var cam: Camera3D = rig.get("camera")
	if not p.is_finite() or cam == null or not cam.is_inside_tree() or cam.is_position_behind(p):
		return false
	var sp := cam.unproject_position(p) * _screen_scale()
	var vp := get_viewport()
	if not vp.get_visible_rect().has_point(sp):
		return false
	vp.warp_mouse(sp)
	if _combat != null and is_instance_valid(_combat):
		_combat.set_aim(sp)
	return true


# ==============================================================================
#  HILFEN
# ==============================================================================

## Im Visier jedes Bild: Ziel aus der Bildmitte (Drehung ändert den Strahl, ohne dass sich die Mausposition ändert)
func _feed_combat() -> void:
	if _combat == null or not is_instance_valid(_combat):
		return
	var la = _combat.get("local_aim")
	if la == null:
		return
	la.screen = _center()
	la.dirty = true


## Im Übergang (Flug, Iris) NICHT füttern und combat auch nicht selbst nachführen lassen (Takt AIM_IDLE_TICK): Es löste sonst den alten
## Bildpunkt mit der fliegenden Kamera auf, und der Agent drehte sich im Tauchflug mit. Das Ziel bleibt auf dem ersten Blick stehen.
func _hold_aim() -> void:
	if _combat == null or not is_instance_valid(_combat):
		return
	var la = _combat.get("local_aim")
	if la == null:
		return
	la.dirty = false
	la.idle = maxf(float(la.idle), 0.1)


## Zuletzt benutzte Raste merken: was MAG_DWELL lang stand (Durchscrollen zum Austritt zählt nicht)
func _track_mag(dt: float) -> void:
	var i := ScopeState.mag_index
	if i != _dwell_index:
		_dwell_index = i
		_dwell_t = 0.0
		return
	_dwell_t += dt
	if _dwell_t >= MAG_DWELL:
		_last_mag = i


func _world_ok() -> bool:
	return _main != null and is_instance_valid(_main) and rig != null and is_instance_valid(rig) and _main.get("_world_ready") == true


func _center() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5


## Bildschirm (Fenster) -> Pixel-Viewport wie combat (_screen_scale: Config.PIXEL_SCALE im Pixel-Look, sonst 1)
func _screen_scale() -> float:
	if _combat != null and is_instance_valid(_combat):
		var s: Variant = _combat.get("_screen_scale")
		if s != null and float(s) > 0.0:
			return float(s)
	return 1.0


## Spieler dieses Rechners (sein Zielzustand in combat)
func _player() -> int:
	if _combat != null and is_instance_valid(_combat):
		var la = _combat.get("local_aim")
		if la != null:
			return int(la.player)
	return 1


func _module(module_name: String) -> Node:
	for m in _modules:
		if m != null and is_instance_valid(m) and String((m as Node).name) == module_name:
			return m as Node
	return null


func _find_district() -> void:
	_district = null
	var hud = _main.get("hud") if _main != null and is_instance_valid(_main) else null
	if hud == null or not is_instance_valid(hud):
		return
	for c in (hud as Node).get_children():
		var s: Variant = c.get_script()
		if s is Script and (s as Script).resource_path == DISTRICT_BANNER_PATH:
			_district = c
			return


static func _set_visible(n: Node, on: bool) -> void:
	if n is CanvasLayer:
		(n as CanvasLayer).visible = on
	elif n is Node3D:
		(n as Node3D).visible = on
	elif n is CanvasItem:
		(n as CanvasItem).visible = on
