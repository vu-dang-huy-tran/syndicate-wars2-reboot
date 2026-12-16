extends CanvasLayer
## scope_overlay.gd – ZIELFERNROHR (2026-11-25): das Okular des Zielfernrohrs (Vertrag S/zielfernrohr/VERTRAG.md §4.1–§4.6, §4.9).
##
## CanvasLayer 35 unter main, HINTER der Palette: Das 3D-Bild ist schon gedithert und getönt, Absehen und Schrift bleiben scharf.
## Darüber liegen nur noch hud (36 im Visier: das Warnbanner), net_hud 39, mission_hud 40 und die Grafik-Werkstatt 41.
##   * Linse: Vollbild-ColorRect mit shaders/scope_lens.gdshader (liest den Bildschirm): Iris/Lamellen im Flug, Okular mit Tonne,
##     Farbsaum, Randabfall, Glasrand, Schattensichel, Gehäuse, Tropfen, Schlieren, Mündungsblüte, Rauch, Hitzeflimmern,
##     Richtungsunschärfe, Fokuszug, Leuchtpunkt (Helligkeit nach dem Bild).
##   * Absehen und Anzeigen: _draw eines Controls darüber, kantengeglättet, alle Maße × Bildhöhe/1080 (zweite Bildebene: fest).
##   * Rückmeldung: aus BEOBACHTBAREN Folgen (Lebenspunkte und Tod der Figuren aus der Durchschlag-Vorschau zum Schusszeitpunkt),
##     auf Host und Mitspieler gleich, keine Zeitlupe.
##   * ALLE Fernrohr-Töne (Tabelle §4.9, nur vorhandene Dateien) – auch play_reject() für sniper_scope.
## Keine Tastenhinweise, keine Zähler (Nutzerregel aufgeräumtes HUD). Spieltexte englisch, Kennungen hex.
## Liest nur: ScopeState (Werte), combat (local_aim, aim_point, pierce_preview, weapon_state; muzzle_point/gun_cooldown/scope_shot
## von Trupp KAMERA nur über has_method/has_signal), weather.rain_intensity, den Schützen. Schreibt nichts außerhalb dieses Knotens.
## Iso (phase OFF): _process kehrt sofort zurück, der Knoten ist unsichtbar – nichts gezeichnet, nichts gerechnet.

const ScopeState = preload("res://scripts/camera/scope_state.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Names = preload("res://scripts/data/names.gd")
const Roles = preload("res://scripts/data/roles.gd")
const SubtitleStyle = preload("res://scripts/ui/subtitle_style.gd")
const AudioBuses = preload("res://scripts/audio/audio_buses.gd")
const Config = preload("res://scripts/config.gd")
const LENS_SHADER := preload("res://shaders/scope_lens.gdshader")

const LAYER := 35
# --- Okular und Absehen (Bildpunkte bei 1080 Zeilen; skaliert mit Bildhöhe/1080) ---
const R_FRAC := 0.47               # Okularradius als Anteil der Bildhöhe
const BAR_W := 11.0                # Duplex-Balken links/rechts/unten
const BAR_W_TOP := 5.0             # oben dünn
const BAR_INNER := 0.30            # Balken enden bei 0,30 R
const CROSS_W := 1.5               # feines Kreuz
const CROSS_HALO := 2.0            # heller Hof je Seite (25 %)
const CROSS_GAP := 18.0            # Mitte bleibt offen
const MIL_STEP := 14.8             # 1 mrad bei 10x (zweite Bildebene)
const MIL_DOT := 1.6
const MIL_TICK := 7.0
const DOT_STROKE := Vector2(7.0, 15.0)   # rote Innenstriche
const SPREAD_MIN := 6.0            # Streu-Ellipse erst ab dieser Halbachse
const BRACKET := 16.0              # Ziel-Klammern
const RANGE_SIZE := 30
const SMALL_SIZE := 14
const LABEL_SIZE := 11
const HEADER_SIZE := 15
const LADDER_GAP := 30.0           # Zoom-Leiter außen am Ring
const LADDER_FROM := -14.0         # Grad (mathematisch, oben positiv)
const LADDER_TO := 34.0
const LADDER_LABELS := {0: "1", 2: "2", 4: "4", 6: "6.5", 8: "10"}
# --- Farben ---
const COL_RED := Color(0.95, 0.20, 0.16)          # = laser_sight.COL_NUMBER
const COL_AMBER := Color(1.0, 0.58, 0.14)         # Leuchtband der Kartenmauer
const COL_CYAN := Color(0.25, 0.88, 1.0)          # = sw_chrome.COL_CYAN
const COL_CYAN_DIM := Color(0.16, 0.45, 0.60)     # = sw_chrome.COL_CYAN_DIM
const COL_HEALTH := Color(0.93, 0.16, 0.10)       # = sw_chrome.COL_HEALTH
const COL_ETCH := Color(0.012, 0.012, 0.018, 0.94)
const COL_ETCH_EDGE := Color(0.24, 0.27, 0.39, 0.9)
const COL_HALO := Color(0.78, 0.82, 0.95, 0.25)
const COL_SPREAD := Color(0.80, 0.95, 1.0, 0.35)
const COL_SHADE := Color(0.0, 0.0, 0.0, 0.55)
# --- Zeiten (s, Echtzeit) ---
const OPEN_TIME := 0.10            # Okular öffnet: Tonne 0,30 -> 0, Farbsaum ×3 -> ×1, Belichtung −30 % -> 0
const FOCUS_OPEN := 0.15           # Fokuszug beim Eintritt 6 -> 0 px
const FOCUS_OPEN_PX := 6.0
const FOCUS_RAST := 0.18           # Fokuszug je Raste 2,5 -> 0 px mit 3 % Überschwingen
const FOCUS_RAST_PX := 2.5
const BOOT_DELAY := 0.04           # Absehen bootet 0,04 s nach dem Öffnen (0,50 s nach dem Klick)
const BOOT_LINES := 0.06
const BOOT_TEXT := 0.15
const BOOT_TICK := 0.02
const MAG_ROLL := 0.10
const SHOT_BLOOM := 0.07
const SHOT_EXPOSE := 0.12
const SHOT_EXPOSE_GAIN := 0.35
const SHOT_LINE := 0.08
const SHOT_SMOKE := 1.0
const SHOT_HEAT := 0.5
const SHOT_KICK := 0.05
const SHOT_KICK_PX := 14.0
const BOLT_BACK := 0.45
const BOLT_FWD := 0.72
const DOT_BLINK := 0.85
const EVAL_DELAY := 0.35           # Treffer-Rückmeldung nach dem Schuss
const HIT_MARK := 0.22
const FEEDBACK_TEXT := 0.9
const FLASH_BRACKETS := 0.8
const HURT_TIME := 0.6
const LOCK_GAP := 0.4
const RAST_GAP := 0.04
const SIGNAL_GLITCH := 0.25        # Störrauschen nach einem Sprung
const JUMP_OPEN := 0.30            # öffnet die Iris früher als so lange nach dem Eintritt, war es ein Sprung (Flug: 0,46 s)
# --- Schattensichel (Feder ω 9) ---
const SHADOW_REST := Vector2(-6.0, -8.0)
const SHADOW_OMEGA := 9.0
const SHADOW_ZETA := 0.55
const SHADOW_MOUSE := 0.06         # Anteil R bei schneller Maus
const SHADOW_KICK := 0.08          # Anteil R beim Rückstoß (zur Gegenseite)
# --- Tropfen ---
const DROP_MAX := 16
const DROP_RATE := 1.5             # je Sekunde × rain_intensity (Blick > 20° nach oben × 2)
const DROP_R := Vector2(18.0, 60.0)
const DROP_SLIDE := 8.0            # px/s
const DROP_LIFE := Vector2(6.0, 12.0)
# --- Trefferzonen wie combat.gd (HEAD_HEIGHT, HEAD_RADIUS, ZONE_HEAD, ZONE_CHEST) ---
const HEAD_HEIGHT := 0.86
const HEAD_RADIUS := 0.22
const ZONE_HEAD := 0.80
const ZONE_CHEST := 0.52
const SCRAMBLE := "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789#%/<>=+"   # wie subtitle_style
# --- Töne §4.9: Datei, Pegel dB, Tonhöhe ---
const SND := {
	"enter": ["res://audio/sfx/weapon_draw.wav", -8.0, 0.85],
	"open": ["res://audio/menu/cyro_in.wav", -12.0, 1.0],
	"rast": ["res://audio/menu/scroll_bar.wav", -16.0, 0.85],
	"lock": ["res://audio/menu/map_lock.wav", -18.0, 1.0],
	"bolt_back": ["res://audio/sfx/weapon_holster.wav", -14.0, 1.5],
	"bolt_fwd": ["res://audio/sfx/weapon_draw.wav", -14.0, 1.7],
	"hit": ["res://audio/menu/button.wav", -14.0, 1.4],
	"kill": ["res://audio/menu/map_lock.wav", -14.0, 0.7],
	"exit": ["res://audio/menu/cyro_out.wav", -12.0, 1.0],
	"reject": ["res://audio/menu/cancel.wav", -10.0, 1.0],
	"glitch": ["res://audio/sfx/vision_switch.wav", -8.0, 1.0],
}
const PLAYERS := 5

var _main: Node = null
var _rig: Node3D = null
var _cam: Camera3D = null
var _combat: Object = null
var _weather: Node = null
var _lens: ColorRect
var _mat: ShaderMaterial
var _ret: Control
var _font_b: Font = null           # kräftig, gesperrt (subtitle_style "name")
var _font_t: Font = null           # schlank (subtitle_style "text")
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _warm := 0
var _warming := false
var _ready_setup := false
var _canvas := Vector2(1152.0, 648.0)

# Flanken und Zeitmarken (Echtzeit)
var _phase_prev := 0
var _world_prev := false
var _serial := -1
var _exit_kind_prev := 0
var _mag_prev := -1
var _last_now := 0.0
var _t_enter := -100.0
var _jump := false
var _t_open := -100.0
var _boot_t0 := -100.0
var _boot_frames := 0
var _t_rast := -100.0
var _t_rast_snd := -100.0
var _t_mag := -100.0
var _mag_old := ""
var _t_shot := -100.0
var _kick_dir := Vector2(0.0, 1.0)
var _smoke_seed := 0.0
var _sched: Array = []             # [Zeit, Tonschlüssel]
# Schattensichel
var _sh := SHADOW_REST
var _sh_v := Vector2.ZERO
var _look_prev := Vector3.FORWARD
# Messwerte je Bild
var _agent: Node3D = null
var _stats: Dictionary = {}
var _muzzle := Vector3.ZERO
var _aim := Vector3.ZERO
var _reach := 0.0
var _in_range := true
var _blocked := false
var _victims: Array = []           # Durchschlag-Vorschau: [{"id": int, "point": Vector3}]
var _target_id := 0
var _lock_id := 0
var _t_lock := -100.0
var _range_shown := 0.0
var _range_int := -1
var _t_digit := -100.0
var _spread_px := 0.0
var _hp_prev := -1.0
# Rückmeldung
var _pending: Array = []           # [{"t": float, "victims": [{"id", "hp", "dead", "head"}]}]
var _t_hit := -100.0
var _hit_kill := false
var _fb_text := ""
var _fb_pierce := ""
var _t_fb := -100.0
var _flash_ids: Array = []
var _t_flash_ids := -100.0
var _t_dot_blink := -100.0
var _t_kill_blink := -100.0
var _t_hurt := -100.0
var _hurt_known := false
var _hurt_angle := 0.0             # Bildwinkel (rad) des Angreifers am Ring
# Tropfen
var _drops: Array = []             # [{"p": Vector2, "r": float, "age": float, "life": float}] in Anteilen der Bildhöhe
var _drop_acc := 0.0
var _open_sky := true
var _t_sky := -100.0
var _drop_buf := PackedVector4Array()


func _init() -> void:
	name = "ScopeOverlay"
	layer = LAYER
	process_priority = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # Pause = sofortiger Austritt: das Okular muss trotzdem verschwinden


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = LENS_SHADER
	_lens = ColorRect.new()
	_lens.name = "Lens"
	_lens.color = Color.WHITE
	_lens.material = _mat
	_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_lens)
	_ret = Control.new()
	_ret.name = "Reticle"
	_ret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ret.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ret)
	_ret.draw.connect(_draw_reticle)
	for i in PLAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "Sound%d" % i
		p.bus = AudioBuses.bus(AudioBuses.SFX)
		add_child(p)
		_players.append(p)
	_drop_buf.resize(DROP_MAX)
	visible = false
	_lens.visible = false
	_ret.visible = false


## §2.3: einmal nach world_ready (sniper_scope). Fehlt etwas, bleibt das Modul still.
func setup(main: Node, rig: Node3D) -> void:
	_main = main
	_rig = rig
	if rig != null:
		_cam = rig.get("camera") as Camera3D
	if main != null:
		_combat = main.get("combat")
		_weather = main.get("weather") as Node
	_load_sounds()
	if _combat != null:
		if _combat.has_signal("scope_shot"):
			var cb := Callable(self, "_on_scope_shot")
			if not _combat.is_connected("scope_shot", cb):
				_combat.connect("scope_shot", cb)
		if _combat.has_signal("person_hurt"):
			var cb2 := Callable(self, "_on_person_hurt")
			if not _combat.is_connected("person_hurt", cb2):
				_combat.connect("person_hurt", cb2)
	_font_b = SubtitleStyle.font("name")
	_font_t = SubtitleStyle.font("text")
	if _font_b == null:
		_font_b = _ret.get_theme_default_font()
	if _font_t == null:
		_font_t = _font_b
	_ready_setup = true
	_warm = 4   # §4.1: 3 Bilder fast unsichtbar zeichnen (Canvas-Pipeline und Schriftzeichen vorab übersetzen), das 4. räumt auf


## Ablehnton für sniper_scope (Eintritt nicht möglich). Geht auch vor setup.
func play_reject() -> void:
	if _streams.is_empty():
		_load_sounds()
	_play("reject")


# ==============================================================================
#  TAKT
# ==============================================================================

func _process(_delta: float) -> void:
	if _warm > 0:
		_warm_step()
		return
	var phase := ScopeState.phase
	if phase == ScopeState.OFF and _phase_prev == ScopeState.OFF:
		if visible:
			_hide_all()
		return
	var now := _now()
	var dt := clampf(now - _last_now, 0.0, 0.1)
	_last_now = now
	_canvas = get_viewport().get_visible_rect().size
	_edges(now, phase)
	_phase_prev = phase
	if phase == ScopeState.OFF:
		_hide_all()
		return
	if ScopeState.world:
		_measure(now, dt)
	_evaluate_shots(now)
	_drops_step(now, dt)
	var show_ret := ScopeState.world and (phase == ScopeState.IN or phase == ScopeState.ON \
		or (phase == ScopeState.OUT and ScopeState.exit_kind == 1))
	var lens_on := _apply_lens(now, dt, phase)
	_ret.visible = show_ret
	visible = lens_on or show_ret
	if show_ret:
		if _boot_t0 > 0.0 and now >= _boot_t0:
			_boot_frames += 1
		_ret.queue_redraw()
	_run_schedule(now)


func _edges(now: float, phase: int) -> void:
	if phase != ScopeState.OFF and ScopeState.serial != _serial:
		_serial = ScopeState.serial
		_on_enter(now)
	if phase == ScopeState.OUT and _phase_prev != ScopeState.OUT:
		_sched.clear()
		if ScopeState.exit_kind != 2:
			_play("exit")
		if ScopeState.exit_kind == 1:
			_play("glitch")
	elif phase == ScopeState.IN and ScopeState.exit_kind == 1 and _exit_kind_prev != 1:
		_play("glitch")   # Sprung statt Flug
	_exit_kind_prev = ScopeState.exit_kind
	var world := ScopeState.world
	if world != _world_prev:
		_world_prev = world
		_t_open = -100.0
		_boot_t0 = -100.0
	if world and _t_open < 0.0 and ScopeState.iris > 0.001 and phase == ScopeState.IN:
		_t_open = now
		_boot_t0 = now + BOOT_DELAY
		_boot_frames = 0
		_range_shown = ScopeState.range_m
		_play("open")
		# SPRUNG statt Flug (Auge > 120 m von der Iso-Kamera, §3.3): die Iris öffnet schon nach ~0,15 s statt nach 0,46 s –
		# dann öffnet sie mit Störrauschen, auch wenn camera_rig dafür kein exit_kind setzt
		_jump = now - _t_enter < JUMP_OPEN
		if _jump and ScopeState.exit_kind != 1:
			_play("glitch")
	if world and _t_open < 0.0 and phase == ScopeState.ON:
		# kein Öffnen gesehen (Bildsprung): sofort fertig gebootet
		_t_open = now - 1.0
		_boot_t0 = now - 1.0
		_boot_frames = 10
	var mi := ScopeState.mag_index
	if mi != _mag_prev:
		if phase == ScopeState.ON and _mag_prev >= 0:
			_t_rast = now
			_t_mag = now
			_mag_old = _mag_text(_mag_prev)
			if now - _t_rast_snd >= RAST_GAP:
				_t_rast_snd = now
				_play("rast", 0.85 + 0.05 * float(mi))
		_mag_prev = mi


func _on_enter(now: float) -> void:
	_t_enter = now
	_jump = false
	_t_open = -100.0
	_boot_t0 = -100.0
	_boot_frames = 0
	_t_shot = -100.0
	_t_rast = -100.0
	_t_mag = -100.0
	_t_hit = -100.0
	_t_fb = -100.0
	_t_flash_ids = -100.0
	_t_dot_blink = -100.0
	_t_kill_blink = -100.0
	_t_hurt = -100.0
	_pending.clear()
	_drops.clear()
	_sched.clear()
	_victims.clear()
	_flash_ids.clear()
	_fb_text = ""
	_fb_pierce = ""
	_target_id = 0
	_lock_id = 0
	_range_shown = 0.0
	_range_int = -1
	_hp_prev = -1.0
	_sh = SHADOW_REST
	_sh_v = Vector2.ZERO
	_look_prev = ScopeState.look
	_mag_prev = ScopeState.mag_index
	_world_prev = ScopeState.world
	_last_now = now
	_play("enter")


func _hide_all() -> void:
	visible = false
	_lens.visible = false
	_ret.visible = false
	_sched.clear()
	_pending.clear()


## §4.1 Vorwärmen: drei Bilder mit modulate.a 0,003 (unter dem Ladeschirm) – Okular-Zweig der Linse und alle Schriftgrößen.
## _warm beginnt bei 4: drei Aufrufe zeigen, der vierte räumt auf.
func _warm_step() -> void:
	_warm -= 1
	if _warm <= 0:
		_warming = false
		_lens.modulate.a = 1.0
		_ret.modulate.a = 1.0
		_mat.set_shader_parameter("near_rain", 0.0)
		_mat.set_shader_parameter("flash", 0.0)
		_mat.set_shader_parameter("dot_on", 0.0)
		_hide_all()
		return
	_canvas = get_viewport().get_visible_rect().size
	visible = true
	_lens.visible = true
	_ret.visible = true
	_lens.modulate.a = 0.003
	_ret.modulate.a = 0.003
	_mat.set_shader_parameter("scope_on", 1.0)
	_mat.set_shader_parameter("iris", 1.0)
	_mat.set_shader_parameter("near_rain", 1.0)
	_mat.set_shader_parameter("flash", 0.5)
	_mat.set_shader_parameter("dot_on", 1.0)
	_warming = true
	_ret.queue_redraw()


# ==============================================================================
#  MESSEN (je Bild im Visier)
# ==============================================================================

func _measure(now: float, dt: float) -> void:
	_agent = null
	var a = instance_from_id(ScopeState.agent_id) if ScopeState.agent_id != 0 else null
	if a == null or not is_instance_valid(a) or not (a is Node3D) or _combat == null:
		return
	_agent = a as Node3D
	_stats = WeaponStats.of(String(_agent.get("weapon_name")))
	if _combat.has_method("muzzle_point"):
		var mp = _combat.call("muzzle_point", _agent)
		_muzzle = mp if mp is Vector3 and mp != Vector3.ZERO else ScopeState.eye - Vector3.UP * 0.35
	else:
		_muzzle = ScopeState.eye - Vector3.UP * 0.35
	var la = _combat.get("local_aim")
	var ap = _combat.call("aim_point", true, la)
	_aim = ap if ap is Vector3 else ScopeState.eye + ScopeState.look * 80.0
	var dir := _aim - _muzzle
	if dir.length_squared() < 0.01:
		dir = ScopeState.look
	dir = dir.normalized()
	_reach = WeaponStats.range_with_height(_stats, _muzzle, _aim)
	_in_range = ScopeState.range_m <= 0.0 or _muzzle.distance_to(_aim) <= _reach + 0.05
	# Durchschlag-Vorschau: dieselbe Rechnung wie Laservisier und Schuss (im Mehrspieler ohne Nebel-Figuren)
	_victims.clear()
	_blocked = false
	if _combat.has_method("pierce_preview"):
		var prev = _combat.call("pierce_preview", _muzzle, dir, _reach, _agent, _stats)
		if prev is Array:
			for i in (prev as Array).size():
				var h = (prev as Array)[i]
				if not (h is Dictionary):
					continue
				var w = (h as Dictionary).get("walker")
				if i == 0 and w == null and bool((h as Dictionary).get("hit", false)) \
						and float((h as Dictionary).get("distance", 999.0)) < 2.0 and _muzzle.distance_to(_aim) > 2.5:
					_blocked = true   # Brüstung, Fensterbank: die Kugel bliebe vor der Mündung stecken
				if w != null and is_instance_valid(w) and _shown_figure(w) and _victims.size() < 3:
					_victims.append({"id": (w as Object).get_instance_id(), "point": (h as Dictionary).get("point", Vector3.ZERO)})
	# gegriffene Figur unter dem Fadenkreuz
	var tw = la.get("walker") if la != null else null
	var tid := 0
	if tw != null and is_instance_valid(tw) and _shown_figure(tw):
		tid = (tw as Object).get_instance_id()
	if tid != 0 and tid != _lock_id and now - _t_lock >= LOCK_GAP:
		_lock_id = tid
		_t_lock = now
		_play("lock")
	_target_id = tid
	# Entfernung weich zählen (12/s), letzte Ziffer flackert beim Ändern
	var target := ScopeState.range_m
	if target <= 0.0:
		_range_shown = 0.0
	elif _range_shown <= 0.0:
		_range_shown = target
	else:
		_range_shown += (target - _range_shown) * (1.0 - exp(-12.0 * dt))
	var ri := roundi(_range_shown)
	if ri != _range_int:
		_range_int = ri
		_t_digit = now
	# Streu-Ellipse: dieselbe Quelle wie combat._aimed_dir
	_spread_px = 0.0
	if _agent.has_method("aim_spread"):
		var s := float(_agent.call("aim_spread", float(_stats.get("spread", 0.0))))
		var half_fov := deg_to_rad(maxf(ScopeState.fov, 0.5)) * 0.5
		_spread_px = tan(deg_to_rad(s)) / tan(half_fov) * _canvas.y * 0.5
	# selbst getroffen? Ohne Meldung mit Richtung (person_hurt) gibt es den roten Randpuls
	var hp = _agent.get("health")
	if hp != null:
		var hpf := float(hp)
		if _hp_prev >= 0.0 and hpf < _hp_prev - 0.01 and now - _t_hurt > 0.15:
			_t_hurt = now
			_hurt_known = false
		_hp_prev = hpf


## Figur darf angezeigt werden: sichtbar im Baum, nicht im Teamnebel verborgen
func _shown_figure(w) -> bool:
	if not (w is Node3D):
		return false
	var n := w as Node3D
	return n.is_visible_in_tree() and not n.has_meta(&"net_fog")


func _on_person_hurt(shooter, victim) -> void:
	if _agent == null or not is_instance_valid(_agent) or victim != _agent or not ScopeState.world:
		return
	_t_hurt = _now()
	_hurt_known = false
	if shooter != null and is_instance_valid(shooter) and shooter is Node3D and _cam != null and is_instance_valid(_cam):
		var rel: Vector3 = _cam.global_transform.basis.inverse() * ((shooter as Node3D).global_position - _cam.global_position)
		_hurt_angle = -PI * 0.5 + atan2(rel.x, -rel.z)
		_hurt_known = true


# ==============================================================================
#  SCHUSS UND RÜCKMELDUNG
# ==============================================================================

## Parameter bewusst ungetypt (combat meldet den Weg als PackedVector3Array oder Array) – hier zählt nur der Zeitpunkt
func _on_scope_shot(_muzzle_pos, _path, _shot_stats) -> void:
	if not ScopeState.world:
		return
	var now := _now()
	_t_shot = now
	_kick_dir = Vector2(randf_range(-0.25, 0.25), 1.0).normalized()
	_smoke_seed = randf() * 50.0
	# Schattensichel springt zur Gegenseite des Rückstoßes (Feder schwingt zurück)
	_sh_v += Vector2(randf_range(-0.3, 0.3), 1.0).normalized() * SHADOW_KICK * R_FRAC * 1080.0 * SHADOW_OMEGA
	_sched.append([now + BOLT_BACK, "bolt_back"])
	_sched.append([now + BOLT_FWD, "bolt_fwd"])
	_t_dot_blink = now + DOT_BLINK
	# Figuren der Vorschau zum Schusszeitpunkt (höchstens 3) mit Lebenspunkten und Tod merken
	var vics: Array = []
	for v in _victims:
		var w = instance_from_id(int(v["id"]))
		if w == null or not is_instance_valid(w) or not (w is Node3D):
			continue
		var hp = (w as Node3D).get("health")
		var dead = (w as Node3D).get("is_dead")
		vics.append({"id": int(v["id"]), "hp": float(hp) if hp != null else 0.0, "dead": bool(dead) if dead != null else false,
			"head": _is_head(w as Node3D, v["point"])})
	_pending.append({"t": now, "victims": vics})


func _is_head(w: Node3D, point) -> bool:
	if not (point is Vector3):
		return false
	var bh = w.get("body_height")
	var hgt := float(bh) if bh != null else 1.8
	var head := w.global_position + Vector3.UP * hgt * HEAD_HEIGHT
	if (point as Vector3).distance_to(head) <= HEAD_RADIUS:
		return true
	return ((point as Vector3).y - w.global_position.y) / maxf(hgt, 0.01) >= ZONE_HEAD


## §4.6: nach 0,35 s vergleichen – Treffer, Kill, Kopf, Durchschlag. Nur aus dem, was beobachtbar ist.
func _evaluate_shots(now: float) -> void:
	if _pending.is_empty():
		return
	var keep: Array = []
	for shot in _pending:
		if now - float(shot["t"]) < EVAL_DELAY:
			keep.append(shot)
			continue
		var hits := 0
		var kills := 0
		var head_kill := false
		var hit_ids: Array = []
		for v in shot["victims"]:
			if bool(v["dead"]):
				continue
			var w = instance_from_id(int(v["id"]))
			var gone: bool = w == null or not is_instance_valid(w)
			var dead_now := gone
			var hp_now := 0.0
			if not gone:
				var d = (w as Object).get("is_dead")
				dead_now = bool(d) if d != null else false
				var hp = (w as Object).get("health")
				hp_now = float(hp) if hp != null else 0.0
			if dead_now or hp_now < float(v["hp"]) - 0.01:
				hits += 1
				hit_ids.append(int(v["id"]))
				if dead_now:
					kills += 1
					if bool(v["head"]):
						head_kill = true
		if hits > 0:
			_t_hit = now
			_hit_kill = kills > 0
			_play("kill" if kills > 0 else "hit")
			_fb_text = ("HEADSHOT" if head_kill else "KILL") if kills > 0 else ""
			_fb_pierce = ("PIERCE ×%d" % hits) if hits >= 2 else ""
			_t_fb = now
			if kills > 0:
				_t_kill_blink = now
			_flash_ids = hit_ids
			_t_flash_ids = now
	_pending = keep


func _run_schedule(now: float) -> void:
	if _sched.is_empty():
		return
	var keep: Array = []
	for item in _sched:
		if now >= float(item[0]):
			_play(String(item[1]))
		else:
			keep.append(item)
	_sched = keep


# ==============================================================================
#  TROPFEN AUF DER OBJEKTIVLINSE
# ==============================================================================

func _drops_step(now: float, dt: float) -> void:
	var rain := 0.0
	if _weather != null and is_instance_valid(_weather):
		var ri = _weather.get("rain_intensity")
		if ri != null:
			rain = clampf(float(ri), 0.0, 1.0)
	var world := ScopeState.world
	if world and rain > 0.01 and now - _t_sky > 0.5:
		_t_sky = now
		_open_sky = _sky_free()
	# neue Tropfen nur unter freiem Himmel (Vordach/Dach: keine), beim Blick nach oben doppelt so viele
	var rate := 0.0
	if world and _open_sky and ScopeState.phase == ScopeState.ON:
		rate = DROP_RATE * rain * (2.0 if ScopeState.look.y > sin(deg_to_rad(20.0)) else 1.0)
	_drop_acc = minf(_drop_acc + rate * dt, 2.0)
	while _drop_acc >= 1.0:
		_drop_acc -= 1.0
		if _drops.size() >= DROP_MAX:
			break
		var ang := randf() * TAU
		var rad := sqrt(randf()) * R_FRAC * 0.85
		_drops.append({"p": Vector2(cos(ang), sin(ang)) * rad, "r": randf_range(DROP_R.x, DROP_R.y) / 1080.0, "age": 0.0,
			"life": randf_range(DROP_LIFE.x, DROP_LIFE.y)})
	# rutschen, verschmelzen, trocknen
	var alive: Array = []
	for d in _drops:
		d["age"] = float(d["age"]) + dt
		if float(d["age"]) >= float(d["life"]):
			continue
		var slide: float = DROP_SLIDE / 1080.0 * dt * (0.6 + float(d["r"]) * 1080.0 / DROP_R.y)
		d["p"] = (d["p"] as Vector2) + Vector2(0.0, slide)
		alive.append(d)
	for i in alive.size():
		var a: Dictionary = alive[i]
		if float(a["r"]) <= 0.0:
			continue
		for j in range(i + 1, alive.size()):
			var b: Dictionary = alive[j]
			if float(b["r"]) <= 0.0:
				continue
			var ra := float(a["r"])
			var rb := float(b["r"])
			if (a["p"] as Vector2).distance_to(b["p"] as Vector2) < (ra + rb) * 0.6:
				var big: Dictionary = a if ra >= rb else b
				var small: Dictionary = b if ra >= rb else a
				big["r"] = minf(sqrt(ra * ra + rb * rb), DROP_R.y * 1.3 / 1080.0)
				big["life"] = maxf(float(big["life"]), float(small["life"]))
				small["r"] = 0.0
	_drops.clear()
	for d in alive:
		if float(d["r"]) > 0.0:
			_drops.append(d)


## Freier Himmel über dem Auge? Strahl 60 m nach oben gegen Häuser und feste Requisiten (Vordächer)
func _sky_free() -> bool:
	if _rig == null or not is_instance_valid(_rig) or not _rig.is_inside_tree():
		return true
	var space := _rig.get_world_3d().direct_space_state
	if space == null:
		return true
	var from := ScopeState.eye + Vector3.UP * 0.3
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 60.0, Config.LAYER_BUILDINGS | Config.LAYER_WALL_UPPER)
	return space.intersect_ray(q).is_empty()


# ==============================================================================
#  LINSE (Uniforms je Bild)
# ==============================================================================

## Liefert, ob die Linse gezeichnet wird
func _apply_lens(now: float, dt: float, phase: int) -> bool:
	var world := ScopeState.world
	var iris := ScopeState.iris
	var gl := 0.0
	if ScopeState.exit_kind == 1 and phase == ScopeState.OUT and world:
		gl = 0.85
	elif (ScopeState.exit_kind == 1 or _jump) and phase != ScopeState.OUT and _t_open > 0.0:
		gl = clampf(1.0 - (now - _t_open) / SIGNAL_GLITCH, 0.0, 1.0)
	var on := world or iris < 0.999 or gl > 0.0
	_lens.visible = on
	if not on:
		return false
	var m := _mat
	m.set_shader_parameter("scope_on", 1.0 if world else 0.0)
	m.set_shader_parameter("iris", iris)
	m.set_shader_parameter("blades", 1.0 if phase == ScopeState.IN else 0.0)
	m.set_shader_parameter("glitch", gl)
	if not world:
		return true
	# Okular öffnet: Tonne 0,30 -> 0, Farbsaum ×3 -> ×1, Fokus 6 -> 0 px, Belichtung −30 % -> 0
	var ko := 0.0
	var kf := 0.0
	if _t_open > 0.0:
		ko = clampf((now - _t_open) / OPEN_TIME, 0.0, 1.0)
		kf = clampf((now - _t_open) / FOCUS_OPEN, 0.0, 1.0)
	var eo := 1.0 - (1.0 - ko) * (1.0 - ko)
	var focus := FOCUS_OPEN_PX * (1.0 - kf)
	# Fokuszug je Raste mit 3 % Überschwingen am Ende
	var kr := (now - _t_rast) / FOCUS_RAST
	if kr >= 0.0 and kr < 1.0:
		var fr := FOCUS_RAST_PX * (1.0 - kr) * (1.0 - kr)
		fr += FOCUS_RAST_PX * 0.03 * 4.0 * sin(PI * clampf((kr - 0.55) / 0.45, 0.0, 1.0))
		focus = maxf(focus, fr)
	# eigener Schuss
	var sa := now - _t_shot
	var bloom := 0.0
	var expo_flash := 0.0
	var line := 0.0
	var smoke := 0.0
	var heat := 0.0
	var kick := 0.0
	if sa >= 0.0 and sa < SHOT_SMOKE:
		bloom = clampf(1.0 - sa / SHOT_BLOOM, 0.0, 1.0)
		expo_flash = SHOT_EXPOSE_GAIN * clampf(1.0 - sa / SHOT_EXPOSE, 0.0, 1.0)
		line = clampf(1.0 - sa / SHOT_LINE, 0.0, 1.0)
		smoke = clampf(1.0 - sa / SHOT_SMOKE, 0.0, 1.0)
		heat = clampf(1.0 - sa / SHOT_HEAT, 0.0, 1.0)
		kick = SHOT_KICK_PX if sa < SHOT_KICK else 0.0
	m.set_shader_parameter("warp_boost", 0.30 * (1.0 - eo))
	m.set_shader_parameter("ca_boost", 3.0 - 2.0 * eo)
	m.set_shader_parameter("focus_blur", focus)
	m.set_shader_parameter("exposure", (0.7 + 0.3 * eo) * (1.0 + expo_flash))
	m.set_shader_parameter("flash", bloom)
	m.set_shader_parameter("line_flash", line)
	m.set_shader_parameter("smoke", smoke)
	m.set_shader_parameter("smoke_age", maxf(sa, 0.0))
	m.set_shader_parameter("smoke_seed", _smoke_seed)
	m.set_shader_parameter("heat", heat)
	m.set_shader_parameter("kick_blur", kick)
	m.set_shader_parameter("kick_dir", _kick_dir)
	m.set_shader_parameter("zoom_blur", clampf(1.0 - iris, 0.0, 1.0) if phase == ScopeState.OUT else 0.0)
	m.set_shader_parameter("steady", ScopeState.steady)
	# Schattensichel: Ruhelage, schnelle Maus schiebt sie bis 6 % R, Rückstoß bis 8 % R (Feder ω 9)
	var target := SHADOW_REST
	var look := ScopeState.look
	if _cam != null and is_instance_valid(_cam) and dt > 0.0001:
		var dl := look - _look_prev
		var b := _cam.global_transform.basis
		var fov_rad := deg_to_rad(maxf(ScopeState.fov, 0.5))
		var v := Vector2(dl.dot(b.x), -dl.dot(b.y)) / dt / fov_rad   # Bildhöhen je Sekunde
		var vl := v.length()
		if vl > 0.01:
			target -= v / vl * clampf(vl / 2.5, 0.0, 1.0) * SHADOW_MOUSE * R_FRAC * 1080.0
	_look_prev = look
	var acc := (target - _sh) * SHADOW_OMEGA * SHADOW_OMEGA - _sh_v * 2.0 * SHADOW_ZETA * SHADOW_OMEGA
	_sh_v += acc * dt
	_sh += _sh_v * dt
	m.set_shader_parameter("shadow_offset", _sh)
	# Tropfen und Schlieren
	var n := mini(_drops.size(), DROP_MAX)
	for i in DROP_MAX:
		if i < n:
			var d: Dictionary = _drops[i]
			var age := float(d["age"])
			var life := float(d["life"])
			var alpha := clampf(age / 0.15, 0.0, 1.0) * clampf((life - age) / 1.5, 0.0, 1.0)
			var p: Vector2 = d["p"]
			_drop_buf[i] = Vector4(p.x, p.y, float(d["r"]), alpha)
		else:
			_drop_buf[i] = Vector4.ZERO
	m.set_shader_parameter("drops", _drop_buf)
	m.set_shader_parameter("drop_count", n)
	var rain := 0.0
	if _weather != null and is_instance_valid(_weather):
		var ri = _weather.get("rain_intensity")
		if ri != null:
			rain = clampf(float(ri), 0.0, 1.0)
	m.set_shader_parameter("near_rain", rain * (1.0 if _open_sky else 0.25))
	# getroffen, Richtung unbekannt: roter Randpuls
	var hurt := 0.0
	if not _hurt_known:
		hurt = clampf(1.0 - (now - _t_hurt) / HURT_TIME, 0.0, 1.0)
	m.set_shader_parameter("hit_pulse", hurt)
	m.set_shader_parameter("dot_on", _dot_level(now, phase))
	return true


## Leuchtpunkt: bootet an-aus-an (3 Bilder), außer Reichweite 50 %, blinkt nach dem Repetieren, Doppelblitz beim Kill
func _dot_level(now: float, phase: int) -> float:
	if phase == ScopeState.OUT or _boot_t0 < 0.0 or now < _boot_t0:
		return 0.0
	if _boot_frames == 1:
		return 0.0
	var lv := 1.0 if _in_range else 0.5
	if now >= _t_dot_blink and now < _t_dot_blink + 0.07:
		lv = 0.0
	var kb := now - _t_kill_blink
	if (kb >= 0.0 and kb < 0.06) or (kb >= 0.12 and kb < 0.18):
		lv = 0.0
	return lv


# ==============================================================================
#  ABSEHEN UND ANZEIGEN (_draw des Controls)
# ==============================================================================

func _draw_reticle() -> void:
	if _warming:
		_draw_warm_texts()
		return
	if not ScopeState.world or _font_b == null or _font_t == null:
		return
	var now := _now()
	var size := _canvas
	var u := size.y / 1080.0
	var c := size * 0.5
	var iris := clampf(ScopeState.iris, 0.0, 1.03)
	var R := R_FRAC * size.y * (1.0 - 0.025 * ScopeState.steady) * iris
	if R < 4.0:
		return
	if ScopeState.phase == ScopeState.OUT:
		if ScopeState.exit_kind == 1:
			var t := "SIGNAL LOST"
			var fs := int(round(SMALL_SIZE * 1.2 * u))
			var w := _font_b.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_ret.draw_string(_font_b, Vector2(c.x - w * 0.5, c.y + 6.0 * u), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
				Color(COL_AMBER, 0.9 if fmod(now, 0.2) < 0.13 else 0.35))
		return
	var tb := now - _boot_t0
	if _boot_t0 < 0.0 or tb < 0.0:
		return
	var la := clampf(tb / BOOT_LINES, 0.0, 1.0)
	_draw_duplex(c, R, u, la)
	_draw_fine(c, R, u, la)
	_draw_spread(c, u, la)
	_draw_dot_strokes(c, u, la, now)
	_draw_bolt(c, u, la)
	_draw_target(c, R, u, tb, now)
	_draw_pierce(c, R, u, la)
	_draw_range(c, R, u, tb, now)
	_draw_ladder(c, R, u, tb, now)
	_draw_ammo(c, R, u, tb)
	_draw_steady(c, R, u)
	_draw_header(u, tb)
	_draw_hit_marker(c, u, now)
	_draw_hurt(c, R, u, now)


func _draw_duplex(c: Vector2, R: float, u: float, a: float) -> void:
	var inner := R * BAR_INNER
	var edge_end := R * 0.985
	var etch := Color(COL_ETCH, COL_ETCH.a * a)
	var lite := Color(COL_ETCH_EDGE, COL_ETCH_EDGE.a * a)
	# links, rechts, unten 11 px; oben 5 px – schwarz geätzt mit 1 px Lichtkante
	for side in [-1.0, 1.0]:
		var x0: float = c.x + side * inner
		var x1: float = c.x + side * R
		var hw := BAR_W * 0.5 * u
		_ret.draw_rect(Rect2(minf(x0, x1), c.y - hw, absf(x1 - x0), hw * 2.0), etch)
		var xe: float = c.x + side * edge_end
		_ret.draw_line(Vector2(x0, c.y - hw), Vector2(xe, c.y - hw), lite, maxf(1.0 * u, 0.6), true)
		_ret.draw_line(Vector2(x0, c.y + hw), Vector2(xe, c.y + hw), lite, maxf(1.0 * u, 0.6), true)
		_ret.draw_line(Vector2(x0, c.y - hw), Vector2(x0, c.y + hw), lite, maxf(1.0 * u, 0.6), true)
	for side in [-1.0, 1.0]:
		var hw: float = (BAR_W if side > 0.0 else BAR_W_TOP) * 0.5 * u
		var y0: float = c.y + side * inner
		var y1: float = c.y + side * R
		_ret.draw_rect(Rect2(c.x - hw, minf(y0, y1), hw * 2.0, absf(y1 - y0)), etch)
		var ye: float = c.y + side * edge_end
		_ret.draw_line(Vector2(c.x - hw, y0), Vector2(c.x - hw, ye), lite, maxf(1.0 * u, 0.6), true)
		_ret.draw_line(Vector2(c.x + hw, y0), Vector2(c.x + hw, ye), lite, maxf(1.0 * u, 0.6), true)
		_ret.draw_line(Vector2(c.x - hw, y0), Vector2(c.x + hw, y0), lite, maxf(1.0 * u, 0.6), true)


func _draw_fine(c: Vector2, R: float, u: float, a: float) -> void:
	var from := R * BAR_INNER
	var gap := CROSS_GAP * u
	var halo := Color(COL_HALO, COL_HALO.a * a)
	var dark := Color(0.02, 0.02, 0.03, 0.95 * a)
	var hw := (CROSS_W + CROSS_HALO * 2.0) * u
	var w := CROSS_W * u
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_ret.draw_line(c + d * gap, c + d * from, halo, hw, true)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_ret.draw_line(c + d * gap, c + d * from, dark, w, true)
	# Mil-Punkte 1–10 je Seite, jeder 5. ein Strich mit "5"/"10" (waagerecht beschriftet)
	var fs := int(round(LABEL_SIZE * u))
	for k in range(1, 11):
		var dd := float(k) * MIL_STEP * u
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var p := c + d * dd
			if k % 5 == 0:
				var perp := Vector2(-d.y, d.x) * MIL_TICK * 0.5 * u
				_ret.draw_line(p - perp, p + perp, halo, hw, true)
				_ret.draw_line(p - perp, p + perp, dark, w, true)
				if d.y == 0.0:
					var t := str(k)
					var tw := _font_t.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					_ret.draw_string(_font_t, p + Vector2(-tw * 0.5, MIL_TICK * u + fs), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
						Color(0.85, 0.88, 0.95, 0.65 * a))
			else:
				_ret.draw_circle(p, (MIL_DOT * 0.5 + CROSS_HALO * 0.6) * u, halo, true, -1.0, true)
				_ret.draw_circle(p, maxf(MIL_DOT * 0.5 * u, 0.6), dark, true, -1.0, true)


## Vier rote Innenstriche 7–15 px um den Leuchtpunkt (der Punkt selbst sitzt im Linsen-Shader, nach der Bildhelligkeit geregelt)
func _draw_dot_strokes(c: Vector2, u: float, a: float, now: float) -> void:
	var lv := _dot_level(now, ScopeState.phase)
	if lv <= 0.0:
		return
	var col := Color(COL_RED, 0.9 * a * lv)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_ret.draw_line(c + d * DOT_STROKE.x * u, c + d * DOT_STROKE.y * u, col, 1.5 * u, true)


## Streu-Ellipse (Befund 10): halbe Achsen a = tan(s)/tan(fov/2)·H/2 waagerecht, a/2 senkrecht; erst ab 6 px
func _draw_spread(c: Vector2, u: float, a: float) -> void:
	if _spread_px < SPREAD_MIN * u:
		return
	var pts := PackedVector2Array()
	var n := 48
	for i in n + 1:
		var t := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(t) * _spread_px, sin(t) * _spread_px * 0.5))
	_ret.draw_polyline(pts, Color(COL_SPREAD, COL_SPREAD.a * a), 1.5 * u, true)


## Nachladen/Repetieren: dünner Bogen um die Mitte (combat.gun_cooldown), RELOADING; leer EMPTY
func _draw_bolt(c: Vector2, u: float, a: float) -> void:
	if _agent == null or not is_instance_valid(_agent) or _combat == null:
		return
	var st = _combat.call("weapon_state", _agent) if _combat.has_method("weapon_state") else null
	if not (st is Dictionary):
		return
	var s := st as Dictionary
	var reloading := float(s.get("reloading", 0.0))
	var fs := int(round(LABEL_SIZE * u))
	if int(s.get("mag", 1)) <= 0 and int(s.get("reserve", 1)) <= 0:
		var t := "EMPTY"
		var tw := _font_b.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_ret.draw_string(_font_b, c + Vector2(-tw * 0.5, 64.0 * u), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(COL_AMBER, 0.9 * a))
		return
	var cd := reloading   # Nachladen läuft über reload_ms, das Repetieren über gun.cooldown – der längere Rest zählt
	if _combat.has_method("gun_cooldown"):
		cd = maxf(cd, float(_combat.call("gun_cooldown", _agent)))
	if cd <= 0.02:
		return
	var total := float(_stats.get("reload", 2.4)) if reloading > 0.0 else float(_stats.get("interval", 1.6))
	var frac := clampf(1.0 - cd / maxf(total, 0.05), 0.0, 1.0)
	var r := 46.0 * u
	_ret.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU, 64, Color(COL_CYAN_DIM, 0.25 * a), 1.0 * u, true)
	_ret.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * frac, 64, Color(COL_CYAN, 0.75 * a), 2.0 * u, true)
	if reloading > 0.0:
		var t := "RELOADING"
		var tw := _font_b.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_ret.draw_string(_font_b, c + Vector2(-tw * 0.5, r + 16.0 * u), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(COL_CYAN, 0.85 * a))


## Ziel-Klammern + Kennung + Status + Zone an der gegriffenen Figur (nie an verborgenen)
func _draw_target(c: Vector2, R: float, u: float, tb: float, now: float) -> void:
	if _target_id == 0 or _cam == null or not is_instance_valid(_cam):
		return
	var w = instance_from_id(_target_id)
	if w == null or not is_instance_valid(w) or not _shown_figure(w):
		return
	var n := w as Node3D
	var rect := _figure_rect(n, u)
	if rect.size == Vector2.ZERO:
		return
	_brackets(rect, c, R, u, Color(COL_RED, 0.95))
	# Kennung wie target_info: Agent = Names.agent_id, sonst Meta mission_unit oder Names.person_id(Names.seed_of(w))
	var ident := ""
	var status := ""
	var num = n.get("number")
	if n.has_method("set_disguised") and num != null:
		var own_p = n.get("owner_player")
		ident = Names.agent_id(int(num), int(own_p) if own_p != null else 1)
		status = "AGENT"
	else:
		ident = String(n.get_meta("mission_unit")) if n.has_meta("mission_unit") else Names.person_id(Names.seed_of(n))
		var role = n.get("role")
		status = Roles.short_name(String(role)) if role != null and String(role) != "" else "PERSON"
	var drawn = n.get("weapon_drawn")
	var wname = n.get("weapon_name")
	if drawn != null and bool(drawn) and wname != null and String(wname) != "":
		status += " · ARMED"
	var zone := _zone_of(n, _aim)
	var x := minf(rect.end.x, c.x + R * 0.9) + 6.0 * u
	var y := maxf(rect.position.y, c.y - R * 0.9) + 2.0 * u
	var fs := int(round(13.0 * u))
	var fs2 := int(round(10.0 * u))
	_text(_font_b, Vector2(x, y + fs), _scr(ident, tb), fs, COL_RED, true)
	_text(_font_t, Vector2(x, y + fs + fs2 + 3.0 * u), _scr(status, tb), fs2, Color(COL_RED, 0.8), false)
	if zone != "":
		_text(_font_b, Vector2(x, y + fs + fs2 * 2.0 + 6.0 * u), _scr(zone, tb), fs2, Color(COL_RED, 0.95), false)


## Bildrechteck einer Figur aus Fuß und Scheitel (Projektion der Fernrohr-Kamera)
func _figure_rect(n: Node3D, u: float) -> Rect2:
	var bh = n.get("body_height")
	var hgt := float(bh) if bh != null else 1.8
	var foot := n.global_position
	var top := foot + Vector3.UP * hgt * 1.02
	if _cam.is_position_behind(foot) or _cam.is_position_behind(top):
		return Rect2()
	var a := _cam.unproject_position(foot)
	var b := _cam.unproject_position(top)
	var h := maxf(absf(a.y - b.y), 12.0 * u)
	var w := maxf(h * 0.42, 10.0 * u)
	var mid := (a + b) * 0.5
	return Rect2(mid.x - w * 0.5, mid.y - h * 0.5, w, h)


func _brackets(rect: Rect2, c: Vector2, R: float, u: float, col: Color) -> void:
	var lo := Vector2(maxf(rect.position.x, c.x - R * 0.92), maxf(rect.position.y, c.y - R * 0.92))
	var hi := Vector2(minf(rect.end.x, c.x + R * 0.92), minf(rect.end.y, c.y + R * 0.92))
	if hi.x <= lo.x or hi.y <= lo.y:
		return
	var k := minf(BRACKET * u, minf(hi.x - lo.x, hi.y - lo.y) * 0.45)
	var w := 1.6 * u
	var shade := Color(0.0, 0.0, 0.0, 0.45 * col.a)
	for pass_i in 2:
		var cc := shade if pass_i == 0 else col
		var ww := w + 2.0 * u if pass_i == 0 else w
		_ret.draw_polyline(PackedVector2Array([Vector2(lo.x, lo.y + k), lo, Vector2(lo.x + k, lo.y)]), cc, ww, true)
		_ret.draw_polyline(PackedVector2Array([Vector2(hi.x - k, lo.y), Vector2(hi.x, lo.y), Vector2(hi.x, lo.y + k)]), cc, ww, true)
		_ret.draw_polyline(PackedVector2Array([Vector2(lo.x, hi.y - k), Vector2(lo.x, hi.y), Vector2(lo.x + k, hi.y)]), cc, ww, true)
		_ret.draw_polyline(PackedVector2Array([Vector2(hi.x - k, hi.y), hi, Vector2(hi.x, hi.y - k)]), cc, ww, true)


## Zone aus der Präzisionshöhe (wie combat._hit_zone): HEAD / CHEST / LEGS
func _zone_of(n: Node3D, point: Vector3) -> String:
	var bh = n.get("body_height")
	var hgt := float(bh) if bh != null else 1.8
	var head := n.global_position + Vector3.UP * hgt * HEAD_HEIGHT
	if point.distance_to(head) <= HEAD_RADIUS:
		return "HEAD"
	var share := (point.y - n.global_position.y) / maxf(hgt, 0.01)
	if share >= ZONE_HEAD:
		return "HEAD"
	return "CHEST" if share >= ZONE_CHEST else "LEGS"


## Durchschlag 1/2/3 über den Köpfen (combat.pierce_preview), mit kleinem Fernrohr-Symbol wie das Laservisier
func _draw_pierce(c: Vector2, R: float, u: float, a: float) -> void:
	if _victims.is_empty() or int(_stats.get("pierce", 1)) <= 1 or _cam == null or not is_instance_valid(_cam):
		return
	var fs := int(round(13.0 * u))
	for i in _victims.size():
		var w = instance_from_id(int(_victims[i]["id"]))
		if w == null or not is_instance_valid(w) or not (w is Node3D):
			continue
		var n := w as Node3D
		var bh = n.get("body_height")
		var top := n.global_position + Vector3.UP * ((float(bh) if bh != null else 1.8) + 0.3)
		if _cam.is_position_behind(top):
			continue
		var p := _cam.unproject_position(top)
		if p.distance_to(c) > R * 0.95:
			continue
		var icon := p + Vector2(-14.0 * u, -6.0 * u)
		var col := Color(COL_RED, 0.95 * a)
		_ret.draw_arc(icon, 5.0 * u, 0.0, TAU, 20, col, 1.3 * u, true)
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			_ret.draw_line(icon + d * 2.0 * u, icon + d * 7.5 * u, col, 1.1 * u, true)
		_text(_font_b, p + Vector2(-4.0 * u, -1.0 * u), str(i + 1), fs, col, true)


## Entfernung "68 M" links neben dem unteren Balken (0,46 R unter der Mitte), darunter ELV/IN RANGE, KILL/HEADSHOT/PIERCE
func _draw_range(c: Vector2, R: float, u: float, tb: float, now: float) -> void:
	var right := c.x - (BAR_W * 0.5 + 14.0) * u
	var y := c.y + R * 0.46
	var fs := int(round(RANGE_SIZE * u))
	var txt := "---- M"
	if ScopeState.range_m > 0.0 and _range_shown > 0.0:
		var digits := str(roundi(_range_shown))
		if now - _t_digit < 0.08 and digits.length() > 0:
			# letzte Ziffer flackert beim Ändern
			digits = digits.substr(0, digits.length() - 1) + str(int(now * 60.0) % 10)
		txt = digits + " M"
	txt = _scr(txt, tb)
	var col := COL_RED if _in_range else COL_AMBER
	var tw := _font_b.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(_font_b, Vector2(right - tw, y), txt, fs, col, true)
	# ELV und Reichweite
	var fs2 := int(round(SMALL_SIZE * u))
	var line2 := ""
	var col2 := Color(COL_RED, 0.8)
	if _blocked:
		line2 = "MUZZLE BLOCKED"
		col2 = COL_AMBER
	elif ScopeState.range_m > 0.0:
		var hit := ScopeState.eye + ScopeState.look.normalized() * ScopeState.range_m
		var elv := roundi(hit.y - ScopeState.eye.y)
		if _in_range:
			line2 = "ELV %d M · IN RANGE" % elv
		else:
			line2 = "ELV %d M · OUT OF RANGE" % elv
			col2 = COL_AMBER
	if line2 != "":
		line2 = _scr(line2, tb)
		var tw2 := _font_t.get_string_size(line2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		_text(_font_t, Vector2(right - tw2, y + fs2 + 8.0 * u), line2, fs2, col2, false)
	# Rückmeldung unter der Entfernung
	var fa := now - _t_fb
	if fa >= 0.0 and fa < FEEDBACK_TEXT:
		var alpha := clampf((FEEDBACK_TEXT - fa) / 0.25, 0.0, 1.0)
		var yy := y + fs2 * 2.0 + 18.0 * u
		var fs3 := int(round(16.0 * u))
		if _fb_text != "":
			var t3w := _font_b.get_string_size(_fb_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
			_text(_font_b, Vector2(right - t3w, yy), _fb_text, fs3, Color(COL_RED, alpha), true)
			yy += fs3 + 4.0 * u
		if _fb_pierce != "":
			var t4w := _font_b.get_string_size(_fb_pierce, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x
			_text(_font_b, Vector2(right - t4w, yy + fs3 * 0.0), _fb_pierce, fs3, Color(COL_AMBER, alpha), true)
	# Klammern blitzen an den Getroffenen (folgen auch der Ragdoll)
	var fl := now - _t_flash_ids
	if fl >= 0.0 and fl < FLASH_BRACKETS and _cam != null and is_instance_valid(_cam):
		var blink := 1.0 if fmod(fl, 0.16) < 0.09 else 0.25
		for id in _flash_ids:
			var w = instance_from_id(int(id))
			if w == null or not is_instance_valid(w) or not _shown_figure(w):
				continue
			var rect := _figure_rect(w as Node3D, u)
			if rect.size != Vector2.ZERO:
				_brackets(rect.grow(4.0 * u), c, R, u, Color(COL_AMBER, blink * (1.0 - fl / FLASH_BRACKETS * 0.5)))


## Zoom-Leiter außen rechts am Ring (Bogen −14° … +34°), Striche je Raste, Zahlen 1·2·4·6,5·10, Pfeil und "6.0×"
func _draw_ladder(c: Vector2, R: float, u: float, tb: float, now: float) -> void:
	var rad := R + LADDER_GAP * u
	var n := ScopeState.MAGS.size()
	var col := COL_CYAN
	var shown := clampi(int(tb / BOOT_TICK), 0, n)
	if shown <= 0:
		return
	var a0 := deg_to_rad(-LADDER_TO)     # Bildwinkel (y nach unten): oben = negativ
	var a1 := deg_to_rad(-LADDER_FROM)
	_ret.draw_arc(c, rad, a0, a1, 40, Color(col, 0.45), 1.5 * u, true)
	var fs := int(round(LABEL_SIZE * u))
	for i in shown:
		var ang := deg_to_rad(-(LADDER_FROM + (LADDER_TO - LADDER_FROM) * float(i) / float(n - 1)))
		var d := Vector2(cos(ang), sin(ang))
		var labeled := LADDER_LABELS.has(i)
		var ln := (10.0 if labeled else 6.0) * u
		_ret.draw_line(c + d * rad, c + d * (rad + ln), Color(col, 0.85), 1.5 * u, true)
		if labeled:
			_text(_font_t, c + d * (rad + ln + 6.0 * u) + Vector2(0.0, fs * 0.4), String(LADDER_LABELS[i]), fs, Color(col, 0.7), false)
	if shown < n:
		return
	# Pfeil springt je Raste (Zielwert), innen am Bogen nach außen zeigend
	var mi := clampi(ScopeState.mag_index, 0, n - 1)
	var pa := deg_to_rad(-(LADDER_FROM + (LADDER_TO - LADDER_FROM) * float(mi) / float(n - 1)))
	var pd := Vector2(cos(pa), sin(pa))
	var pt := Vector2(-pd.y, pd.x)
	var tip := c + pd * (rad - 2.0 * u)
	var base := c + pd * (rad - 13.0 * u)
	_ret.draw_colored_polygon(PackedVector2Array([tip, base + pt * 6.0 * u, base - pt * 6.0 * u]), col)
	# Zahl "6.0×" rollt 0,1 s beim Wechsel
	var fs2 := int(round(26.0 * u))
	var pos := c + pd * (rad + 30.0 * u) + Vector2(4.0 * u, fs2 * 0.35)
	var txt := _scr(_mag_text(mi), tb)
	var k := clampf((now - _t_mag) / MAG_ROLL, 0.0, 1.0)
	if k < 1.0 and _mag_old != "":
		_text(_font_b, pos - Vector2(0.0, 14.0 * u * k), _mag_old, fs2, Color(col, 1.0 - k), true)
		_text(_font_b, pos + Vector2(0.0, 14.0 * u * (1.0 - k)), txt, fs2, Color(col, k), true)
	else:
		_text(_font_b, pos, txt, fs2, col, true)


func _mag_text(i: int) -> String:
	if i < 0 or i >= ScopeState.MAGS.size():
		return ""
	return "%.1f×" % float(ScopeState.MAGS[i])


## Munition außen links unten: Patronen im Magazin als Felder (leer = Umriss) + Vorrat als Zahl
func _draw_ammo(c: Vector2, R: float, u: float, tb: float) -> void:
	if _agent == null or not is_instance_valid(_agent) or _combat == null or not _combat.has_method("weapon_state"):
		return
	var st = _combat.call("weapon_state", _agent)
	if not (st is Dictionary):
		return
	var s := st as Dictionary
	var mag := int(s.get("mag", 0))
	var size := maxi(int(s.get("mag_size", 0)), 1)
	var rad := R + 24.0 * u
	for i in size:
		var ang := deg_to_rad(130.0 + 5.2 * float(i))
		var d := Vector2(cos(ang), sin(ang))
		var t := Vector2(-d.y, d.x)
		var p0 := c + d * rad
		var p1 := c + d * (rad + 13.0 * u)
		var hw := 2.4 * u
		var quad := PackedVector2Array([p0 - t * hw, p1 - t * hw, p1 + t * hw, p0 + t * hw])
		if i < mag:
			_ret.draw_colored_polygon(quad, Color(COL_CYAN, 0.9))
		else:
			quad.append(quad[0])
			_ret.draw_polyline(quad, Color(COL_CYAN, 0.5), 1.0 * u, true)
	var ang_n := deg_to_rad(121.0)
	var pn := c + Vector2(cos(ang_n), sin(ang_n)) * (rad + 22.0 * u)
	var fs := int(round(16.0 * u))
	var t_res := _scr(str(int(s.get("reserve", 0))), tb)
	var tw := _font_b.get_string_size(t_res, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(_font_b, pn - Vector2(tw, 0.0), t_res, fs, Color(COL_CYAN, 0.9), false)


## STEADY-Bogen außen rechts unten – nur beim Luftanhalten und Erholen; unter 25 % Bernstein
func _draw_steady(c: Vector2, R: float, u: float) -> void:
	var breath := clampf(ScopeState.breath, 0.0, 1.0)
	if ScopeState.steady <= 0.01 and breath >= 0.999:
		return
	var rad := R + 18.0 * u
	var a_end := deg_to_rad(28.0)
	var a_full := deg_to_rad(72.0)
	var col := COL_CYAN if breath >= 0.25 else COL_AMBER
	_ret.draw_arc(c, rad, a_end, a_full, 32, Color(col, 0.18), 3.0 * u, true)
	_ret.draw_arc(c, rad, a_full - (a_full - a_end) * breath, a_full, 32, Color(col, 0.85), 3.0 * u, true)
	var fs := int(round(12.0 * u))
	var mid := deg_to_rad(44.0)
	_text(_font_b, c + Vector2(cos(mid), sin(mid)) * (rad + 14.0 * u), "STEADY", fs, Color(col, 0.9), false)


## Kopfzeile im Gehäuse oben links: Waffe, Agent + Kennung, dünner Lebensbalken
func _draw_header(u: float, tb: float) -> void:
	var x := 60.0 * u
	var y := 64.0 * u
	var fs := int(round(HEADER_SIZE * u))
	_text(_font_b, Vector2(x, y), _scr("LONG RANGE RIFLE", tb), fs, Color(COL_CYAN, 0.62), false)
	if _agent == null or not is_instance_valid(_agent):
		return
	var num = _agent.get("number")
	var own_p = _agent.get("owner_player")
	var n := int(num) if num != null else 1
	var line := "AGENT %d · %s" % [n, Names.agent_id(n, int(own_p) if own_p != null else 1)]
	var fs2 := int(round(12.0 * u))
	_text(_font_t, Vector2(x, y + fs2 + 8.0 * u), _scr(line, tb), fs2, Color(COL_CYAN_DIM, 0.95), false)
	var hp = _agent.get("health")
	var mhp = _agent.get("max_health")
	if hp != null and mhp != null and float(mhp) > 0.0:
		var frac := clampf(float(hp) / float(mhp), 0.0, 1.0)
		var r := Rect2(x, y + fs2 + 16.0 * u, 150.0 * u, 3.0 * u)
		_ret.draw_rect(r, Color(0.25, 0.06, 0.06, 0.55))
		_ret.draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), Color(COL_HEALTH, 0.9))


## Treffer-Striche: vier Schrägstriche 26–40 px um die Mitte, 0,22 s, 1,25 -> 1,0; Kill in Rot
func _draw_hit_marker(c: Vector2, u: float, now: float) -> void:
	var a := now - _t_hit
	if a < 0.0 or a >= HIT_MARK:
		return
	var k := a / HIT_MARK
	var sc := lerpf(1.25, 1.0, 1.0 - (1.0 - k) * (1.0 - k))
	var col := Color(COL_RED if _hit_kill else Color(1.0, 1.0, 1.0), 1.0 - k * k)
	for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var dn := d.normalized()
		_ret.draw_line(c + dn * 26.0 * u * sc, c + dn * 40.0 * u * sc, Color(0.0, 0.0, 0.0, col.a * 0.4), 4.0 * u, true)
		_ret.draw_line(c + dn * 26.0 * u * sc, c + dn * 40.0 * u * sc, col, 2.0 * u, true)


## Getroffen: Bogen am Ring in Richtung des Angreifers (0,6 s); ohne Richtung macht die Linse den roten Randpuls
func _draw_hurt(c: Vector2, R: float, u: float, now: float) -> void:
	var a := now - _t_hurt
	if not _hurt_known or a < 0.0 or a >= HURT_TIME:
		return
	var alpha := 1.0 - a / HURT_TIME
	var span := deg_to_rad(22.0)
	_ret.draw_arc(c, R - 6.0 * u, _hurt_angle - span, _hurt_angle + span, 24, Color(COL_RED, 0.85 * alpha), 5.0 * u, true)


## Text mit dunklem Hof (und bei glow mit rotem/cyanem Glühen)
func _text(font: Font, pos: Vector2, t: String, fs: int, col: Color, glow: bool) -> void:
	if font == null or t == "":
		return
	var u := _canvas.y / 1080.0
	_ret.draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(int(round(5.0 * u)), 2),
		Color(0.0, 0.0, 0.0, 0.5 * col.a))
	if glow:
		var g := Color(col, 0.16 * col.a)
		for o: Vector2 in [Vector2(1.5, 0.0), Vector2(-1.5, 0.0), Vector2(0.0, 1.5), Vector2(0.0, -1.5)]:
			_ret.draw_string(font, pos + o * u, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, g)
	_ret.draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Texte entschlüsseln sich beim Booten wie die Untertitel: Zeichen rasten in BOOT_TEXT von links nach rechts ein
func _scr(t: String, tb: float) -> String:
	if tb >= BOOT_TEXT or t == "":
		return t
	var n := t.length()
	var out := ""
	for i in n:
		var ch := t[i]
		var settle := BOOT_TEXT * float(i + 1) / float(n)
		if ch == " " or tb >= settle:
			out += ch
		else:
			out += SCRAMBLE[(i * 7 + int(tb * 90.0)) % SCRAMBLE.length()]
	return out


## Vorwärmen: jede benutzte Schrift in jeder Größe einmal zeichnen (Zeichen landen im Schriftcache)
func _draw_warm_texts() -> void:
	if _font_b == null:
		return
	var u := _canvas.y / 1080.0
	var sample := "0123456789 M×.·-ELVINRAGOUTFBLCKDHSPYZW " + SCRAMBLE
	var y := 40.0
	for fs_base in [RANGE_SIZE, 26, 16, SMALL_SIZE, 13, 12, LABEL_SIZE, 10, HEADER_SIZE]:
		var fs := int(round(float(fs_base) * u))
		_text(_font_b, Vector2(20.0, y), sample, fs, COL_RED, true)
		_text(_font_t, Vector2(20.0, y + 4.0), sample, fs, COL_CYAN, false)
		y += 12.0


# ==============================================================================
#  TON
# ==============================================================================

func _load_sounds() -> void:
	for key in SND.keys():
		if _streams.has(key):
			continue
		var path := String(SND[key][0])
		if ResourceLoader.exists(path):
			var s = load(path)
			if s is AudioStream:
				_streams[key] = s


func _play(key: String, pitch := -1.0) -> void:
	if not _streams.has(key) or _players.is_empty():
		return
	var p := _players[_next_player % _players.size()]
	_next_player += 1
	p.stream = _streams[key]
	p.volume_db = float(SND[key][1])
	p.pitch_scale = pitch if pitch > 0.0 else float(SND[key][2])
	p.play()


static func _now() -> float:
	return float(Time.get_ticks_usec()) / 1000000.0
