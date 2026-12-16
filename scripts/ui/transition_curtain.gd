extends CanvasLayer
## transition_curtain.gd – DER VORHANG ZWISCHEN DEN SZENEN (Nutzerwunsch 2026-10-05: „alles muss super smooth
## ineinander laufen“). Ein CanvasLayer (Ebene 1000) direkt unter der Wurzel des Baums – change_scene_to_file tauscht
## nur current_scene aus, der Vorhang hängt daneben und ÜBERLEBT den Wechsel. Die alte Szene blendet in ein tiefes
## Violett-Schwarz (die Grundfarbe der Holo-Bühne) ab, Abbau der Stadt, Laden und _ready der neuen Szene passieren
## verdeckt, und die neue Szene hebt den Vorhang, wenn sie steht – statt eines harten Schnitts mit eingefrorenem Bild.
##
## WER HEBT: das Hauptmenü, sobald seine Bühne steht (main_menu.gd), der Verbindungsschirm, sobald er sichtbar ist
## (intro_screen.gd), der Missionseditor über seinem Ladeschirm, bevor der Stadtbau blockiert (mission_editor.gd – das
## Selbst-Heben käme dort zu spät). Szenen, die nichts davon wissen, hebt der Vorhang SELBST: Nach einem Wechsel
## über change_scene() wartet er, bis die neue Szene current ist, zählt dann AUTO_LIFT Sekunden RUHIGER Bilder und hebt
## sich. Wer ihn ohne Wechsel fallen lässt und das Heben vergisst, dem hebt ihn WATCHDOG – kein Weg bleibt schwarz.
## Wer selbst hebt, aber erst später (das Menü wartet, bis seine Bühne steht), meldet das mit hold(): Dann hebt ihn
## nicht schon das Selbst-Heben über einer halb gebauten Bühne, nur der Watchdog bleibt als Netz.
##
## SOLANGE EIN WECHSEL UNTERWEGS IST, GILT lift() NICHT: Die alte Szene läuft während des Abblendens noch ein paar
## Bilder weiter. Höbe sie den Vorhang (ihr Menü, ihr Ladeschirm), sähe man den Abbau doch. Erst wenn die neue Szene
## current ist, nimmt er ein Heben an.
##
## ZEIT NACH DER UHR, NICHT NACH DELTA (wie intro_screen.gd): Godot deckelt das delta – das Bild, in dem die Shader
## einer Stadt übersetzt werden, dauerte gemessen 9 s und meldete 8 ms. Ruhige Bilder misst der Vorhang deshalb selbst
## (Time.get_ticks_usec); jedes zählt höchstens FRAME_CAP, ein Riesenbild also nicht als „schon lange ruhig“.
## Auch die Blende selbst läuft so (kein Tween): Ein Tween mit ignore_time_scale bekommt die UNGEDECKELTE Bildzeit –
## gemessen sprang der Vorhang im ersten Bild nach einem Ladehänger in einem Schritt von 0 auf deckend. Mit höchstens
## FRAME_CAP je Bild bleibt jede Blende sichtbar weich, auch wenn direkt danach ein langes Bild kommt.
##
## TON: Beim Fallen sinkt der Master-Bus mit dem Bild (kein harter Tonschnitt, wenn die alte Stadt verschwindet).
## change_scene() stellt ihn wieder her, NACHDEM die alte Szene den Baum verlassen hat (ihre Spieler sind dann still) –
## die neue Szene beginnt mit vollem Ton (der Ruf des Ladeschirms). Ohne Wechsel kommt der Ton beim Heben zurück.
##
## EINGABE: Solange er steht oder fällt, schluckt er Klicks (Fläche mit MOUSE_FILTER_STOP) und gedrückte Tasten
## (_input) – kein zweiter Knopfdruck in der sterbenden Szene. Loslassen geht durch (gehaltene Ladungen, Ziehen).
##
## ÖFFENTLICH (statisch, ohne Autoload – der Knoten wird bei Bedarf angelegt)
##   drop(tree, seconds := 0.35, color := COLOR) -> void   fallen lassen (0 = sofort deckend); kehrt ein Heben um
##   lift(tree, seconds := 0.45) -> void                    heben und freigeben; ohne Vorhang und während eines
##                                                           Wechsels: nichts
##   is_down(tree) -> bool                                  steht oder fällt (hebt sich nicht gerade)
##   is_covered(tree) -> bool                               steht ganz deckend
##   is_present(tree) -> bool                               liegt noch (auch beim Heben) – false erst, wenn er weg ist
##   hold(tree) -> void                                    „ich hebe selbst“: kein Selbst-Heben nach dem Wechsel
##                                                           (nur der Watchdog); gilt bis zum nächsten Wechsel
##   when_covered(tree, action: Callable) -> void           action, sobald er ganz deckt – nie im Aufrufer selbst;
##                                                           es gilt der LETZTE Auftrag (Doppelklick = ein Wechsel)
##   change_scene(tree, path: String) -> Error              Szene wechseln, Selbst-Heben scharf machen, Ton zurück
##                                                           (session.gd ruft das, wenn der Vorhang deckt)

const COLOR := Color(0.03, 0.02, 0.07)
const LAYER := 1000
const NODE_NAME := "TransitionCurtain"
const SCRIPT_PATH := "res://scripts/ui/transition_curtain.gd"
const DROP_TIME := 0.35
const LIFT_TIME := 0.45
## Selbst-Heben nach einem Wechsel: so viele Sekunden ruhiger Bilder der neuen Szene (siehe Kopf) …
const AUTO_LIFT := 0.3
## … ab dieser echten Bilddauer gilt ein Bild als ruhig …
const SMOOTH_FRAME_MS := 100.0
## … und spätestens nach so vielen Bildern hebt er sich trotzdem (eine Maschine, die nie ruhig wird)
const AUTO_LIFT_MAX_FRAMES := 90
## Gefallen ohne Wechsel und ohne Auftrag: nach so vielen Sekunden (gedeckelte Bildzeit) hebt er sich selbst
const WATCHDOG := 4.0
const FRAME_CAP := 0.05
## Tiefster Pegel des Master-Busses beim Fallen (linear; 0,001 = −60 dB)
const AUDIO_FLOOR := 0.001
const MASTER_BUS := 0

## Der lebende Vorhang (auch schon vor dem Einhängen – das geschieht verzögert, siehe _find_or_make)
static var _instance: Node = null

var _shade: ColorRect
var _color := COLOR
var _amount := 0.0              # 0 = durchsichtig, 1 = deckend
var _fade_from := 0.0           # laufende Blende: von, nach, Dauer (s), verstrichen (s; -1 = keine)
var _fade_to := 0.0
var _fade_time := 0.0
var _fade_t := -1.0
var _lifting := false
var _action := Callable()       # wartet aufs Decken (when_covered)
var _action_armed := false
var _old_scene_id := 0          # Instanz der Szene, die change_scene() verlassen hat
var _awaiting_scene := false    # Wechsel angestoßen, die neue Szene ist noch nicht current
var _arrived := false           # die neue Szene ist da: das Selbst-Heben zählt
var _held := false              # die neue Szene hebt selbst (hold) – kein Selbst-Heben, nur der Watchdog
var _calm := 0.0                # ruhige Zeit der neuen Szene (s, gedeckelt)
var _frames := 0
var _idle := 0.0                # Zeit „gefallen, aber niemand will etwas“ (Watchdog)
var _tick_us := 0               # Uhrzeit des letzten _process
var _audio_down := false        # der Master-Bus folgt gerade dem Vorhang
var _bus_base_db := 0.0         # sein Pegel vor dem Fallen


# ==============================================================================
#  STATISCH
# ==============================================================================

static func drop(tree: SceneTree, seconds := DROP_TIME, color := COLOR) -> void:
	var curtain := _find_or_make(tree)
	if curtain != null:
		curtain.call("_fall", seconds, color)


static func lift(tree: SceneTree, seconds := LIFT_TIME) -> void:
	var curtain := _find(tree)
	if curtain != null:
		curtain.call("_lift_request", seconds)


static func is_down(tree: SceneTree) -> bool:
	var curtain := _find(tree)
	return curtain != null and not bool(curtain.get("_lifting"))


static func is_covered(tree: SceneTree) -> bool:
	var curtain := _find(tree)
	return curtain != null and not bool(curtain.get("_lifting")) and float(curtain.get("_amount")) >= 1.0


## Wer vor einem blockierenden Stück wartet, bis der Vorhang ganz weg ist (Missionseditor vor dem Stadtbau): über die
## Instanz, nicht über den Namen – ein eben angelegter Vorhang hängt erst verzögert (call_deferred) an der Wurzel
static func is_present(tree: SceneTree) -> bool:
	return _find(tree) != null


static func hold(tree: SceneTree) -> void:
	var curtain := _find(tree)
	if curtain != null:
		curtain.call("_hold")


static func when_covered(tree: SceneTree, action: Callable) -> void:
	var curtain := _find_or_make(tree)
	if curtain != null:
		curtain.call("_arm", action)
	elif action.is_valid():
		action.call_deferred()   # kein Baum (sollte nie sein): wenigstens den Auftrag nicht verlieren


static func change_scene(tree: SceneTree, path: String) -> Error:
	var curtain := _find(tree)
	if curtain != null:
		curtain.call("_expect_scene", tree)
	var error := tree.change_scene_to_file(path)
	if curtain != null:
		# Die alte Szene hat den Baum in change_scene_to_file schon verlassen – ihre Spieler schweigen, der Pegel darf zurück
		curtain.call("_restore_audio")
		if error != OK:
			push_warning("Vorhang: Szene %s ließ sich nicht laden (%s) – Vorhang hebt sich über der alten" % [path,
				error_string(error)])
			curtain.call("_abort_switch")
	return error


static func _find(tree: SceneTree) -> Node:
	if _instance != null and is_instance_valid(_instance) and not _instance.is_queued_for_deletion():
		return _instance
	_instance = null
	if tree != null and tree.root != null:
		var found := tree.root.get_node_or_null(NODE_NAME)
		if found != null and not found.is_queued_for_deletion() and found.has_method("_fall"):
			_instance = found
			return found
	return null


static func _find_or_make(tree: SceneTree) -> Node:
	var curtain := _find(tree)
	if curtain != null or tree == null or tree.root == null:
		return curtain
	var script: GDScript = load(SCRIPT_PATH)
	curtain = script.new()
	_instance = curtain
	# Verzögert einhängen: drop() kommt oft aus einem _ready (die Wurzel baut dann gerade ihre Kinder auf und nähme
	# kein weiteres an). Bis dahin wartet die Blende – sie läuft in _process, also erst im Baum.
	tree.root.add_child.call_deferred(curtain)
	return curtain


# ==============================================================================
#  KNOTEN
# ==============================================================================

func _init() -> void:
	name = NODE_NAME
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS   # fällt auch über einem pausierten Spiel (Pausenmenü → MAIN MENU)
	_shade = ColorRect.new()
	_shade.name = "Shade"
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.color = Color(_color, 0.0)
	add_child(_shade)


func _enter_tree() -> void:
	_tick_us = Time.get_ticks_usec()


func _exit_tree() -> void:
	_restore_audio()
	if _instance == self:
		_instance = null


func _fall(seconds: float, color: Color) -> void:
	_lifting = false
	_idle = 0.0
	_arrived = false   # wer nach der Ankunft neu fallen lässt, hebt selbst (sonst der Watchdog)
	_color = color
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	if not _audio_down:
		_bus_base_db = AudioServer.get_bus_volume_db(MASTER_BUS)
		_audio_down = true
	_kill()
	var left := (1.0 - _amount) * maxf(seconds, 0.0)
	if left <= 0.0:
		_set_amount(1.0)
		_run_action.call_deferred()
		return
	_fade(1.0, left)


func _arm(action: Callable) -> void:
	_action = action
	_action_armed = true
	if _lifting:
		_fall(DROP_TIME, _color)   # ein Auftrag über einem sich hebenden Vorhang: erst wieder zuziehen
	elif _amount >= 1.0 and _fade_t < 0.0:
		_run_action.call_deferred()


func _run_action() -> void:
	if not _action_armed or _lifting or _amount < 1.0:
		return
	var action := _action
	_action = Callable()
	_action_armed = false
	if action.is_valid():
		action.call()


func _expect_scene(tree: SceneTree) -> void:
	var scene := tree.current_scene
	_old_scene_id = scene.get_instance_id() if scene != null else 0
	_awaiting_scene = true
	_arrived = false
	_held = false   # hold() gilt nur für die Szene, die es gesagt hat
	_calm = 0.0
	_frames = 0


## Die Szene hebt selbst (siehe Kopf): Selbst-Heben aus, der Watchdog zählt ab jetzt neu
func _hold() -> void:
	_held = true
	_arrived = false
	_idle = 0.0


## Der Wechsel kam nicht zustande: die alte Szene steht noch – nicht schwarz lassen
func _abort_switch() -> void:
	_awaiting_scene = false
	_arrived = false
	_rise(LIFT_TIME)


func _scene_arrived() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var scene := tree.current_scene
	return scene != null and scene.get_instance_id() != _old_scene_id and scene.is_inside_tree()


func _lift_request(seconds: float) -> void:
	if _action_armed:
		return   # ein Wechsel wartet aufs Decken
	if _awaiting_scene:
		if not _scene_arrived():
			return   # die alte Szene darf ihn nicht heben (siehe Kopf)
		_awaiting_scene = false
	_arrived = false
	_rise(seconds)


func _rise(seconds: float) -> void:
	if _lifting:
		return
	_lifting = true
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill()
	var left := _amount * maxf(seconds, 0.0)
	if left <= 0.0:
		_gone()
		return
	_fade(0.0, left)


func _gone() -> void:
	_set_amount(0.0)
	_restore_audio()
	if _instance == self:
		_instance = null
	# Namen sofort freigeben: Fällt im selben Bild ein neuer Vorhang (drop gleich nach dem Heben), hinge er sich neben
	# diesen sterbenden und bekäme einen Ersatznamen – main._await_screen_up und intro_screen suchen ihn per NODE_NAME,
	# sähen ihn nicht und bauten unter einem deckenden Vorhang
	name = NODE_NAME + "Gone"
	queue_free()


func _kill() -> void:
	_fade_t = -1.0


## Blende vom jetzigen Stand nach target über seconds (Sinus rein/raus); Schritt in _process nach der Uhr (siehe Kopf)
func _fade(target: float, seconds: float) -> void:
	_fade_from = _amount
	_fade_to = target
	_fade_time = seconds
	_fade_t = 0.0


func _fade_step(step: float) -> void:
	_fade_t += step
	var k := clampf(_fade_t / _fade_time, 0.0, 1.0) if _fade_time > 0.0 else 1.0
	_set_amount(lerpf(_fade_from, _fade_to, (1.0 - cos(PI * k)) * 0.5))
	if k < 1.0:
		return
	_fade_t = -1.0
	if _fade_to >= 1.0:
		# Verzögert: Der Auftrag wechselt meist die Szene – nicht mitten aus der Bildverarbeitung heraus
		_run_action.call_deferred()
	else:
		_gone()


func _set_amount(value: float) -> void:
	_amount = clampf(value, 0.0, 1.0)
	_shade.color = Color(_color, _amount)
	if _audio_down:
		AudioServer.set_bus_volume_db(MASTER_BUS, _bus_base_db + linear_to_db(maxf(1.0 - _amount, AUDIO_FLOOR)))


func _restore_audio() -> void:
	if not _audio_down:
		return
	_audio_down = false
	AudioServer.set_bus_volume_db(MASTER_BUS, _bus_base_db)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _tick_us) / 1000.0
	_tick_us = now
	if _fade_t >= 0.0:
		_fade_step(minf(frame_ms / 1000.0, FRAME_CAP))
	if _lifting or _action_armed or is_queued_for_deletion():
		return
	if _awaiting_scene:
		if not _scene_arrived():
			return
		_awaiting_scene = false
		_arrived = not _held   # hold() kam schon aus ihrem _ready: gleich in den Watchdog
		_idle = 0.0
		return   # das Bild, in dem die Szene ankam, zählt nicht (ihr _ready lief gerade)
	if _arrived:
		_frames += 1
		if frame_ms < SMOOTH_FRAME_MS:
			_calm += minf(frame_ms / 1000.0, FRAME_CAP)
		if _calm >= AUTO_LIFT or _frames >= AUTO_LIFT_MAX_FRAMES:
			_arrived = false
			_rise(LIFT_TIME)
		return
	if _amount >= 1.0 and not _action_armed:
		_idle += minf(frame_ms / 1000.0, FRAME_CAP)
		if _idle >= WATCHDOG:
			push_warning("Vorhang: gefallen ohne Szenenwechsel, niemand hebt ihn – hebt sich selbst")
			_rise(LIFT_TIME)


func _input(event: InputEvent) -> void:
	if _lifting:
		return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) \
			and event.is_pressed():
		get_viewport().set_input_as_handled()
