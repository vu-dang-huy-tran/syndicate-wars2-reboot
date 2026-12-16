extends Node
## screen_recorder.gd – BILDSCHIRMAUFNAHME AUF F12 (Nutzerwunsch 2026-10-05: „mit F12 den Screen aufnehmen, mit F12
## beende ich die Aufnahme, das Video wird auf meine Festplatte gespeichert“). F12 startet, F12 beendet – überall:
## Hauptmenü, Spiel, Pause, Missionseditor. Ergebnis: <Videos>/Syndicate Wars 2/sw2_JJJJ-MM-TT_HH-MM-SS.mp4.
##
## WAS AUFGENOMMEN WIRD: das FERTIGE Bild der Wurzel – Stadt (SubViewport aus pixel_viewport.gd), HUD, Menüs, Vorhang,
## genau das, was im Spielfenster steht. Bewusst kein Desktop-Mitschnitt: Das Spiel läuft oft eingebettet im Game-Tab
## des Editors auf einem 5120er-Monitor – der hätte Editorrahmen und den halben Schirm im Bild.
##
## OHNE RUCKELN: Das Bild kommt per ASYNCHRONEM Rücklesen von der Grafikkarte (RenderingDevice.texture_get_data_async,
## angestoßen in frame_post_draw, Daten ein bis drei Bilder später im Rückruf). get_image() hielte den Hauptfaden an,
## bis die Karte fertig ist; das bleibt nur Notnagel (kein RenderingDevice, fremdes Texturformat, Rücklesen hängt).
## Kodiert wird in einem eigenen ffmpeg-Prozess (NVENC auf der Karte, sonst libx264). Die rohen Bilder laufen über
## dessen stdin, geschrieben von einem EIGENEN FADEN (Take.writer_loop) mit kleiner Warteschlange (MAX_QUEUE): Kommt
## ffmpeg nicht hinterher, fällt ein Bild weg und der Faden wiederholt das letzte – der Speicher wächst nie.
##
## FESTE 30 BILDER JE SEKUNDE NACH DER UHR: Jedes gelesene Bild bekommt seinen Platz auf der Zeitachse
## (Time.get_ticks_usec seit dem Start, nicht delta – das ist gedeckelt, gemessen 8 ms für ein 9-s-Bild). Läuft das Spiel
## schneller, wird nur jedes fällige Bild gelesen; stockt es (Stadtaufbau nach einem Szenenwechsel), füllt der
## Schreibfaden die Lücke mit dem letzten Bild. Das Video ist so lang wie die echte Zeit – und passt damit zum Ton, der in
## Echtzeit weiterläuft. Lücken über MAX_GAP_FRAMES (Fenster minimiert, dann zeichnet Godot nichts) werden gekürzt, und
## dieselbe Spanne fällt beim Zusammenführen aus dem Ton (Take.cuts) – sonst liefe der Ton danach versetzt.
##
## TON: AudioEffectCapture am ENDE des Master-Busses, nur während der Aufnahme (Start: anhängen, Ende: genau diese
## Instanz wieder entfernen – die übrige Bus-Belegung bleibt unberührt). Statt AudioEffectRecord (hält alles im
## Speicher, ~23 MB je Minute) schreibt _process den Ton laufend als 32-bit-Float-WAV auf die Platte, ohne Schleife je
## Sample: PackedVector2Array.to_byte_array() IST schon das WAV-Format (L/R als float32). Verworfene Frames (Puffer
## voll nach einem langen Stocken) werden als Stille nachgetragen, damit die Zeitachse stimmt. Aufgenommen wird VOR dem
## Master-Pegel: Das Abblenden des Vorhangs und ein leiser Master stehen nicht im Video.
##
## ABLAUF EINER AUFNAHME (Zustände, alles in _process, nichts blockiert):
##   PROBING   nur beim ersten F12 je Prozess: ein 1-Bild-Probelauf prüft NVENC (~0,25 s), sonst libx264
##   RECORDING Bilder lesen, Ton schreiben, Punkt in der Ecke
##   DRAINING  F12: auf ausstehende Rückleseaufträge warten (höchstens DRAIN_TIMEOUT_MS)
##   WRITING   Schreibfaden füllt bis zum Endzeitpunkt auf und endet
##   ENCODING  stdin zu (EOF) → ffmpeg schreibt die Teildatei fertig
##   danach    Zusammenführen Bild + Ton zur MP4 als Hintergrundauftrag (_jobs) – F12 nimmt sofort wieder auf
## Teildateien liegen als <name>.part.ts / <name>.part.wav neben dem Ziel. MPEG-TS, weil es auch abgeschnitten
## lesbar bleibt (Stop im Editor = Prozess getötet; ffmpeg bekommt dann EOF und schließt die Datei trotzdem) und
## 90-kHz-Zeitstempel hat (Matroska rundet auf ms → 29,97 statt 30). Was ein getöteter Lauf liegen lässt, führt der
## nächste Start zusammen (_recover_orphans).
##
## AUFLÖSUNG ÄNDERT SICH WÄHREND DER AUFNAHME (Fenster, Vollbild): ffmpeg bekommt immer die Startgröße. Der
## Schreibfaden passt abweichende Bilder seitenrichtig ein (Image.resize + schwarzer Rand) – einfacher und robuster als
## ein neuer Abschnitt mit eigenem ffmpeg. Szenenwechsel ändern nichts: Der Knoten hängt an der Wurzel (wie der Vorhang)
## und überlebt sie. Breiter als 3840 / höher als 2160 (H.264-Grenze 4096) skaliert ffmpeg seitenrichtig herunter.
##
## SICHTBAR: „● REC“ für BADGE_MS, danach nur ein kleiner pulsierender Punkt unten rechts; zum Schluss eine Meldung
## „RECORDING SAVED – <Pfad>“ bzw. „RECORDING FAILED – <Grund>“. Punkt und Startanzeige stehen NICHT im Video
## (ScreenBadge): Sie liegen in einem eigenen RenderingServer-Viewport OHNE Elternviewport, der direkt ans Fenster
## gehängt ist. Godot zeichnet elternlose Viewports in Anlegereihenfolge und blittet sie in dieser Reihenfolge – erst die
## Wurzel, dann das Abzeichen obendrauf. Aufgenommen wird die Textur der Wurzel, das Abzeichen kommt dort nie an. Der
## Blit aufs Fenster ist deckend; durchsichtig wirkt das Abzeichen, weil es als Hintergrund genau seinen Ausschnitt der
## Wurzeltextur DESSELBEN Bilds zeichnet. (Früher stand beides im Video – abwechselnd Ein/Aus je Bild hätte geflackert.)
##
## MAUSZEIGER IM VIDEO (Nutzerwunsch 2026-10-05: „warum wird der Mauszeiger nicht mit aufgenommen?“): Godot zeigt eigene
## Zeiger als Hardware-Zeiger des Systems – die stehen nie im gerenderten Bild. Deshalb wird je angefordertem Bild die
## Mausposition in Bildpixeln festgehalten (_cursor_sample, im selben Augenblick wie das Anfordern) samt dem Zeiger, der
## gerade steht (cursor_state.gd – target_info.gd setzt seine Zeiger darüber). Der SCHREIBFADEN mischt ihn dann ins rohe
## Bild, bevor es an ffmpeg geht (Take._blend_cursor, gemessen 0,04–0,05 ms je Bild, nur sichtbare Pixel als dünne
## Liste; das Ablösen der Bilddaten davor kostet 1,4 ms, war aber schon vorher fällig – siehe Take._detach). Ohne
## eigenen Zeiger (Menüs, Editor, Systempfeil) kommt ein eingebauter Pfeil wie der von Windows ins Bild.
## Kein Zeiger, wenn die Maus außerhalb des Fensters steht oder verborgen/gefangen ist. Der Zeiger auf dem Schirm bleibt
## unberührt.
##
## SPEICHERN HÄLT DAS SPIEL AN (Nutzerwunsch 2026-10-05: „halte das Spiel an beim Speichern“): Mit dem beendenden F12
## steht das Spiel (tree.paused) und nimmt keine Eingaben an (root.gui_disable_input – sonst öffnete Esc mitten im
## Speichern das Pausenmenü, und das Zurückstellen danach widerspräche ihm), bis die MP4 fertig zusammengeführt ist. In
## der Mitte steht „SAVING RECORDING …“ mit Schritt und vergangener Zeit. Danach gilt wieder GENAU der vorige Zustand:
## War das Pausenmenü offen, bleibt das Spiel stehen. Der Rekorder läuft über der Pause weiter (PROCESS_MODE_ALWAYS),
## F12 kommt über window_input auch bei gesperrter Eingabe an. Wechselt trotzdem die Szene (Session._change hebt die
## Pause auf), gehört der Zustand der neuen Szene: nichts zurückstellen, nur die Eingabe freigeben, unten weiter melden.
## LOSLASSEN WIRD NACHGEREICHT: Die Sperre verschluckt auch das Loslassen einer Taste/Maustaste, die beim F12 gehalten
## wurde. main.gd führt den Abzug aber über Ereignisse (combat.set_trigger) – der Trupp schösse nach dem Speichern im
## Dauerfeuer weiter, die Editor-Kamera zöge weiter (editor_camera._drag). Darum merkt sich _on_window_input jedes
## Loslassen während des Anhaltens, _release_hold reicht es in derselben Szene an die Wurzel nach.
##
## BEENDEN WÄHREND DER AUFNAHME: _exit_tree (Wurzel wird beim Beenden abgebaut) schließt die Aufnahme blockierend ab –
## Faden zu Ende, EOF, auf ffmpeg warten, zusammenführen – jede Stufe mit Frist, danach wird ffmpeg getötet. Keine
## Zombie-Prozesse, keine offenen Handles. Reißt die Frist beim Zusammenführen, bleiben .part.ts/.part.wav liegen und
## der nächste Start macht die MP4 daraus.
##
## UMGEBUNG: SW2_FFMPEG = Pfad zu ffmpeg.exe (sonst: neben der Spiel-EXE, PATH, WinGet, pip-Paket imageio_ffmpeg,
## C:/ffmpeg/bin). SW2_RECORD_DIR = anderer Zielordner (Tests); output_dir_override geht vor.
##
## ÖFFENTLICH
##   ensure_installed() -> void   statisch; Session.reset() ruft es zu Beginn jeder Szene (headless: nichts)
##   instance() -> Node           statisch; der Rekorder an der Wurzel oder null
##   toggle() -> void             wie F12
##   is_recording() -> bool       Aufnahme läuft (auch während der NVENC-Probe)
##   is_busy() -> bool            irgendetwas läuft noch (Aufnahme, Abschluss, Zusammenführen)
##   is_holding() -> bool         das Spiel steht wegen des Speicherns (siehe Kopf)
##   mouse_override               statisch; feste Mausposition in Oberflächen-Einheiten für Tests, x < 0 = echte Maus
##   signal finished(path: String, ok: bool)   nach dem Zusammenführen (ok = MP4 mit Ton); path leer bei Fehler

signal finished(path: String, ok: bool)

const CursorState = preload("res://scripts/util/cursor_state.gd")

const NODE_NAME := "ScreenRecorder"
const SCRIPT_PATH := "res://scripts/util/screen_recorder.gd"
## Über dem Vorhang (1000): Die Meldungen bleiben auch beim Szenenwechsel sichtbar
const LAYER := 1001
const FPS := 30
## Höchstens so viele Rückleseaufträge gleichzeitig unterwegs (je ~8 MB in der Staging-Ablage der Karte)
const MAX_IN_FLIGHT := 3
## Höchstens so viele Bilder warten auf den Schreibfaden (~33 MB bei 1920 x 1080) – darüber wird verworfen
const MAX_QUEUE := 4
## Längste Lücke, die mit dem letzten Bild aufgefüllt wird (30 s); längere werden gekürzt, siehe Kopf
const MAX_GAP_FRAMES := 900
## Größte Ausgabe (H.264 kann höchstens 4096 breit); der 5120er-Vollbildmodus wird seitenrichtig verkleinert
const MAX_OUT_W := 3840
const MAX_OUT_H := 2160
## Tonpuffer: überbrückt ein Stocken des Hauptfadens (Stadtaufbau ~9 s) ohne Verlust; 10 s ist das Maximum der Klasse
const AUDIO_BUFFER_S := 10.0
const DRAIN_TIMEOUT_MS := 600
const WRITE_TIMEOUT_MS := 30000
const ENCODER_TIMEOUT_MS := 15000
## Grundfrist fürs Zusammenführen; dazu kommt je Byte der Teildateien mehr (MUX_*_BYTES_PER_MS). Eine FESTE Minute
## tötete jede Aufnahme über ~45 min – gemessen: AAC schafft ~50x Echtzeit (10 min Ton in 12,1 s), dazu Kopieren und
## faststart der Bildspur. Die Frist fängt nur Hänger; die Werte sind ein Viertel bis ein Zehntel des Gemessenen.
const MUX_TIMEOUT_MS := 60000
const MUX_VIDEO_BYTES_PER_MS := 10000
const MUX_AUDIO_BYTES_PER_MS := 5000
## Beim Beenden des Spiels: so lange höchstens auf ein Zusammenführen warten. Danach bleiben .part.ts + .part.wav
## liegen, und der nächste Start führt sie zusammen (_recover_orphans)
const QUIT_MUX_TIMEOUT_MS := 20000
## Ist ffmpeg mit Fehler ausgestiegen, die Teildatei aber mindestens so groß, wird sie trotzdem zusammengeführt
const KEEP_BROKEN_BYTES := 262144
const PROBE_TIMEOUT_MS := 6000
## Kommt so lange kein Rückruf, obwohl Aufträge laufen, liest der Rekorder synchron weiter (get_image)
const STALL_FALLBACK_MS := 2000
## Teildateien eines getöteten Laufs erst anfassen, wenn sie so lange nicht mehr geschrieben wurden
const RECOVER_AGE_S := 20
const BADGE_MS := 2000
const TOAST_MS := 6000
const TOAST_FADE_MS := 600
const SUBDIR := "Syndicate Wars 2"
const ENV_DIR := "SW2_RECORD_DIR"
const ENV_FFMPEG := "SW2_FFMPEG"
const NVENC := "h264_nvenc"
const X264 := "libx264"
## Eingebauter Pfeil (wenn kein eigener Zeiger steht): Umriss wie der Windows-Pfeil bei 100 % Skalierung, Spitze im
## Ursprung = Angelpunkt, ~20 px hoch; wird mit der Bildschirmskalierung (DPI / 96) vergrößert wie der echte
const ARROW_OUTLINE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, 17.6), Vector2(4.0, 13.6), Vector2(6.6, 19.8),
	Vector2(10.1, 18.4), Vector2(7.7, 12.6), Vector2(12.6, 12.6)]
## Höchstens so viele Zeigerbilder als dünne Pixelliste gemerkt (6 Einzelbilder x 12 Arten je Mission)
const MAX_SPRITES := 256
## Schritte der Speicheranzeige (Zustand → Schritt in _save_step)
const SAVE_STEPS := ["COLLECTING FRAMES", "WRITING FRAMES", "FINISHING VIDEO", "WRITING MP4"]
## Höchstens so viele losgelassene Tasten/Knöpfe werden während des Speicherns gemerkt (siehe Kopf)
const MAX_HOLD_RELEASES := 64

const COL_RED := Color(1.0, 0.36, 0.32)          # HoloStyle.COL_RED
const COL_OK := Color(0.486, 0.988, 0.988)       # HoloStyle.COL_CYAN_LIGHT
const COL_TEXT := Color(0.86, 0.88, 1.0)         # HoloStyle.COL_TEXT
const COL_WARN := Color(1.0, 0.82, 0.3)          # HoloStyle.COL_GOLD
const COL_PANEL := Color(0.05, 0.02, 0.12, 0.86)
const COL_PANEL_LINE := Color(0.659, 0.533, 0.988, 0.9)   # HoloStyle.COL_PANEL_LINE

enum State { IDLE, PROBING, RECORDING, DRAINING, WRITING, ENCODING }

## Fester Zielordner für Skripte (Tests); "" = SW2_RECORD_DIR oder <Videos>/Syndicate Wars 2
static var output_dir_override := ""
## Feste Mausposition für Tests (Oberflächen-Einheiten wie Viewport.get_mouse_position); x < 0 = echte Maus
static var mouse_override := Vector2(-1.0, -1.0)
static var _instance: Node = null
static var _ffmpeg := ""
## Gewählter Kodierer, einmal je Prozess geprüft ("" = noch nicht; nach einem Kodiererfehler wieder "")
static var _encoder := ""
static var _recovered := false

var _state := State.IDLE
var _take: Take = null
var _rd: RenderingDevice = null
var _next_id := 1
## Laufende Zusammenführungen: {pid, stdio, stderr, video, audio, out, ms, recovered}
var _jobs: Array[Dictionary] = []
var _probe_pid := -1
var _probe_ms := 0
var _cancel_start := false
var _quitting := false
var _quit_ms := 0

var _layer: CanvasLayer
var _badge: ScreenBadge
var _toast: Label
var _overlay: SaveOverlay
var _rec_ms := 0                 # Start der laufenden Aufnahme (Anzeige)
var _toast_until := 0

# Mauszeiger im Video (siehe Kopf)
var _mouse_in_window := true     # Fenster meldet mouse_exited, sobald die Maus es verlässt
var _sprites := {}               # "Bild-ID:Angelpunkt:Kanalfolge" -> PackedInt32Array (dx, dy, Farbe, Alpha je Pixel)
var _arrow: Image = null         # eingebauter Pfeil für den Systemzeiger
var _arrow_scale := 0.0
var _arrow_hotspot := Vector2i.ZERO

# Anhalten beim Speichern (siehe Kopf)
var _hold := false
var _hold_out := ""              # Ziel-MP4, auf deren Zusammenführen gewartet wird
var _hold_ms := 0
var _hold_paused := false        # tree.paused vor dem Anhalten
var _hold_input_off := false     # root.gui_disable_input vor dem Anhalten
var _hold_scene := 0             # Instanz-ID der Szene beim Anhalten (Wechsel erkennen)
var _hold_releases: Array[InputEvent] = []   # während des Anhaltens losgelassen, wird nachgereicht (siehe Kopf)


# ==============================================================================
#  STATISCH
# ==============================================================================

static func ensure_installed() -> void:
	# Headless (Tests anderer Arbeitspakete, Parse-Prüfungen): kein Bild, keine Taste – nichts anlegen, nichts aufräumen
	if DisplayServer.get_name() == "headless":
		return
	if instance() != null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var found := tree.root.get_node_or_null(NODE_NAME)
	if found != null and not found.is_queued_for_deletion():
		_instance = found
		return
	var script: GDScript = load(SCRIPT_PATH)
	var node: Node = script.new()
	_instance = node
	# Verzögert: reset() läuft im _ready der neuen Szene, die Wurzel nimmt dann gerade keine Kinder an
	tree.root.add_child.call_deferred(node)


static func instance() -> Node:
	if _instance != null and is_instance_valid(_instance) and not _instance.is_queued_for_deletion():
		return _instance
	_instance = null
	return null


# ==============================================================================
#  KNOTEN
# ==============================================================================

func _init() -> void:
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_ALWAYS   # F12 auch im Pausenmenü; Abschluss läuft über der Pause weiter
	_build_ui()


func _ready() -> void:
	set_process(false)
	# F12 am FENSTER abgreifen, nicht in _input: Godot ruft _input in umgekehrter Baumreihenfolge, und der Vorhang
	# (transition_curtain.gd) wie jede neue Szene hängt NACH dem Rekorder an der Wurzel. Der Vorhang schluckt jede
	# gedrückte Taste – F12 kam während der Blende nie an (Testlauf), und ein Stopp-F12 beim Missionsende ginge
	# verloren, ohne dass man es merkt. window_input feuert, bevor das Fenster die Taste überhaupt verteilt.
	var window := get_window()
	if not window.window_input.is_connected(_on_window_input):
		window.window_input.connect(_on_window_input)
	# Maus außerhalb des Fensters = kein Zeiger im Video. Die Position allein reicht nicht: Liegt ein anderes Fenster
	# über dem Spiel, steht die Maus „im Rechteck“, sichtbar ist aber der fremde Zeiger.
	if not window.mouse_entered.is_connected(_on_mouse_entered):
		window.mouse_entered.connect(_on_mouse_entered)
		window.mouse_exited.connect(_on_mouse_exited)
	_recover_orphans.call_deferred()


func _exit_tree() -> void:
	# Die Wurzel wird abgebaut = das Spiel endet: Aufnahme blockierend abschließen (siehe Kopf)
	_shutdown()
	_badge.free_rids()
	CursorState.release()
	if _instance == self:
		_instance = null


func _on_mouse_entered() -> void:
	_mouse_in_window = true


func _on_mouse_exited() -> void:
	_mouse_in_window = false


func _on_window_input(event: InputEvent) -> void:
	if _is_f12_press(event):
		toggle()
	elif _hold and _hold_releases.size() < MAX_HOLD_RELEASES and _is_release(event):
		# Die gesperrte Wurzel bekommt es nicht – nach dem Speichern nachreichen (siehe Kopf, _release_hold)
		_hold_releases.append(event.duplicate() as InputEvent)


## Umschalten macht _on_window_input; hier nur schlucken (wie bisher), damit Oberfläche und _unhandled_input F12
## nicht als „irgendeine Taste“ lesen
func _input(event: InputEvent) -> void:
	if _is_f12_press(event):
		get_viewport().set_input_as_handled()


static func _is_f12_press(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	return key.keycode == KEY_F12 or key.physical_keycode == KEY_F12


## Loslassen einer Taste, Maus- oder Pad-Taste. Nicht das Mausrad (sein „Loslassen“ folgt sofort aufs Drücken, gehalten
## wird da nichts) und nicht F12 selbst.
static func _is_release(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key != null:
		return not key.pressed and key.keycode != KEY_F12 and key.physical_keycode != KEY_F12
	var button := event as InputEventMouseButton
	if button != null:
		return not button.pressed and (button.button_index < MOUSE_BUTTON_WHEEL_UP
			or button.button_index > MOUSE_BUTTON_WHEEL_RIGHT)
	var pad := event as InputEventJoypadButton
	return pad != null and not pad.pressed


func toggle() -> void:
	if _hold:
		# Das Spiel steht, bis die MP4 fertig ist (siehe Kopf) – erst danach wieder aufnehmen
		_show_toast("STILL SAVING THE LAST RECORDING …", COL_WARN)
		return
	match _state:
		State.IDLE:
			_start()
		State.PROBING:
			_cancel_start = true
		State.RECORDING:
			_stop()
		_:
			_show_toast("STILL SAVING THE LAST RECORDING …", COL_WARN)


func is_recording() -> bool:
	return _state == State.PROBING or _state == State.RECORDING


func is_busy() -> bool:
	return _state != State.IDLE or not _jobs.is_empty()


func is_holding() -> bool:
	return _hold


func _process(_delta: float) -> void:
	match _state:
		State.PROBING:
			_poll_probe()
		State.RECORDING:
			_take.pump_audio()
			if _take._is_failed():
				_stop()   # ffmpeg ist weg (Rohr gebrochen): sofort abschließen, _finish_take nennt den Grund
		State.DRAINING, State.WRITING, State.ENCODING:
			_advance_stop()
	_poll_jobs()
	_update_hold()
	_update_ui()
	if _state == State.IDLE and _jobs.is_empty() and not _layer.visible and not _hold:
		set_process(false)


# ==============================================================================
#  START
# ==============================================================================

func _start() -> void:
	var ffmpeg := _find_ffmpeg()
	if ffmpeg == "":
		_fail("ffmpeg not found (set SW2_FFMPEG to ffmpeg.exe)")
		return
	set_process(true)
	if _encoder != "":
		_begin_take()
		return
	# Erster Start in diesem Prozess: NVENC mit einem Bild ausprobieren (Treiber, Sitzungsgrenze), ohne zu blockieren
	_probe_pid = OS.create_process(ffmpeg, PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostdin",
		"-f", "lavfi", "-i", "color=c=black:s=256x256:r=30", "-frames:v", "1", "-c:v", NVENC, "-f", "null", "-"]))
	if _probe_pid <= 0:
		_encoder = X264
		_begin_take()
		return
	_probe_ms = Time.get_ticks_msec()
	_cancel_start = false
	_state = State.PROBING


func _poll_probe() -> void:
	if OS.is_process_running(_probe_pid):
		if Time.get_ticks_msec() - _probe_ms < PROBE_TIMEOUT_MS:
			return
		OS.kill(_probe_pid)
	var code := OS.get_process_exit_code(_probe_pid)
	_probe_pid = -1
	_encoder = NVENC if code == 0 else X264
	print("Aufnahme: Kodierer %s (NVENC-Probe: %d, %d ms)" % [_encoder, code, Time.get_ticks_msec() - _probe_ms])
	_state = State.IDLE
	if _cancel_start:
		_cancel_start = false
		return
	_begin_take()


func _begin_take() -> void:
	var t := Take.new()
	t.id = _next_id
	_next_id += 1
	t.encoder = _encoder
	# Größe und Format des Wurzelbilds; ohne passendes RenderingDevice-Format liest der Notnagel get_image()
	_rd = RenderingServer.get_rendering_device()
	var pix := ""
	if _rd != null:
		var rd_tex := _root_rd_texture()
		if rd_tex.is_valid():
			var format: RDTextureFormat = _rd.texture_get_format(rd_tex)
			if format != null:
				pix = _pix_fmt_of(format.format)
				t.width = format.width
				t.height = format.height
	t.async = pix != ""
	if not t.async:
		var image := get_viewport().get_texture().get_image()
		if image == null:
			_fail("cannot read the screen")
			return
		pix = "rgba"
		t.width = image.get_width()
		t.height = image.get_height()
	if t.width < 16 or t.height < 16:
		_fail("window too small (%d x %d)" % [t.width, t.height])
		return
	t.bgra = pix == "bgra"
	# Eingebauten Pfeil JETZT bauen (ein paar ms), nicht beim ersten Bild – das stünde als Ruckler im Video
	var arrow_scale := clampf(roundf(DisplayServer.screen_get_dpi(get_window().current_screen) / 96.0 * 4.0) / 4.0,
		1.0, 3.0)
	if _arrow == null or not is_equal_approx(arrow_scale, _arrow_scale):
		_build_arrow(arrow_scale)
	var dir := _output_dir()
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		_fail("cannot create folder " + dir)
		return
	var base := _unique_base(dir)
	t.out_path = base + ".mp4"
	t.video_part = base + ".part.ts"
	t.audio_part = base + ".part.wav"
	var info := OS.execute_with_pipe(_find_ffmpeg(), _encoder_args(t, pix), true)
	if info.is_empty() or int(info.get("pid", -1)) <= 0:
		_fail("cannot start ffmpeg")
		return
	t.pid = int(info["pid"])
	t.stdio = info["stdio"]
	t.stderr = info["stderr"]
	t.thread = Thread.new()
	if t.thread.start(t.writer_loop) != OK:
		t.stdio.close()
		t.stderr.close()
		OS.kill(t.pid)
		_fail("cannot start the writer thread")
		return
	t.attach_audio()
	t.start_us = Time.get_ticks_usec()
	t.last_callback_ms = Time.get_ticks_msec()
	_take = t
	_state = State.RECORDING
	RenderingServer.frame_post_draw.connect(_on_frame_post_draw)
	_rec_ms = Time.get_ticks_msec()
	_toast.visible = false   # eine alte Meldung gehört nicht ins neue Video
	print("Aufnahme läuft: %s (%d x %d %s, %s, %s)" % [t.out_path, t.width, t.height, pix, t.encoder,
		"GPU async" if t.async else "get_image"])


## ffmpeg-Aufruf des Kodierers: rohe Bilder von stdin → H.264 (BT.709, begrenzter Bereich – sonst färben Player das
## Bild um) → MPEG-TS-Teildatei
func _encoder_args(t: Take, pix: String) -> PackedStringArray:
	var scale := minf(1.0, minf(float(MAX_OUT_W) / t.width, float(MAX_OUT_H) / t.height))
	var out_w := maxi(int(t.width * scale) & ~1, 16)   # yuv420p braucht gerade Kanten
	var out_h := maxi(int(t.height * scale) & ~1, 16)
	var args := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostats", "-y",
		"-f", "rawvideo", "-pix_fmt", pix, "-s", "%dx%d" % [t.width, t.height], "-framerate", str(FPS), "-i", "-",
		"-vf", "scale=%d:%d:flags=bicubic:out_color_matrix=bt709:out_range=tv,format=yuv420p,"
			% [out_w, out_h] + "setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709"])
	if t.encoder == NVENC:
		args.append_array(["-c:v", NVENC, "-preset", "p5", "-tune", "hq", "-rc", "vbr", "-cq", "21", "-b:v", "0",
			"-g", str(FPS * 2), "-bf", "2"])
	else:
		args.append_array(["-c:v", X264, "-preset", "veryfast", "-crf", "20", "-g", str(FPS * 2)])
	args.append_array(["-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
		"-color_range", "tv", "-f", "mpegts", t.video_part])
	return args


# ==============================================================================
#  BILDER
# ==============================================================================

## Nach jedem gezeichneten Bild: ist ein neuer Platz auf der 30-Hz-Zeitachse fällig, das Wurzelbild anfordern
func _on_frame_post_draw() -> void:
	var t := _take
	if t == null or _state != State.RECORDING:
		return
	var t0 := Time.get_ticks_usec()
	var slot := _slot_at(t, t0)
	if slot <= t.last_slot:
		return
	if t.async:
		if t.in_flight >= MAX_IN_FLIGHT:
			if Time.get_ticks_msec() - t.last_callback_ms > STALL_FALLBACK_MS:
				push_warning("Aufnahme: GPU-Rücklesen antwortet nicht – lese synchron weiter")
				t.async = false
				t.in_flight = 0
			return
		var rd_tex := _root_rd_texture()
		if not rd_tex.is_valid():
			return
		var format: RDTextureFormat = _rd.texture_get_format(rd_tex)
		if format == null or format.width < 2 or format.height < 2 or _pix_fmt_of(format.format) == "":
			return   # minimiert oder fremdes Format: der Schreibfaden füllt mit dem letzten Bild
		# Maus JETZT festhalten, nicht im Rückruf: Der kommt ein bis drei Bilder später, der Zeiger hinkte sonst nach
		var cursor := _cursor_sample(format.width, format.height)
		if _rd.texture_get_data_async(rd_tex, 0,
				_on_readback.bind(t.id, slot, format.width, format.height, cursor)) != OK:
			return
		t.in_flight += 1
	else:
		var image := get_viewport().get_texture().get_image()
		if image == null or image.get_width() < 2 or image.get_height() < 2:
			return
		if image.get_format() != Image.FORMAT_RGBA8:
			image.convert(Image.FORMAT_RGBA8)
		var cursor := _cursor_sample(image.get_width(), image.get_height())
		if not t.push(slot, image.get_data(), image.get_width(), image.get_height(), cursor):
			t.dropped += 1
	t.last_slot = slot
	t.requested += 1
	t.cost_us += Time.get_ticks_usec() - t0


## Rückruf des RenderingDevice (Hauptfaden, ein bis drei Bilder später). Gebunden an die Aufnahme-Nummer: Ein später
## Rückruf einer beendeten Aufnahme landet nie in der nächsten.
func _on_readback(data: PackedByteArray, take_id: int, slot: int, w: int, h: int, cursor: Array) -> void:
	var t := _take
	if t == null or t.id != take_id:
		return
	var t0 := Time.get_ticks_usec()
	t.in_flight = maxi(t.in_flight - 1, 0)
	t.last_callback_ms = Time.get_ticks_msec()
	if not t.push(slot, data, w, h, cursor):
		t.dropped += 1
	t.cost_us += Time.get_ticks_usec() - t0


func _root_rd_texture() -> RID:
	var texture := RenderingServer.viewport_get_texture(get_viewport().get_viewport_rid())
	if not texture.is_valid():
		return RID()
	return RenderingServer.texture_get_rd_texture(texture)


static func _pix_fmt_of(format: int) -> String:
	match format:
		RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB:
			return "rgba"
		RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM, RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB:
			return "bgra"
	return ""


static func _slot_at(t: Take, usec: int) -> int:
	return int((usec - t.start_us) * FPS / 1000000)


# ==============================================================================
#  MAUSZEIGER IM VIDEO
# ==============================================================================

## Hauptfaden, beim Anfordern eines Bilds (frame_w x frame_h = Wurzeltextur): Mausspitze in Bildpixeln und der Zeiger,
## der gerade auf dem Schirm steht – [x, y, Pixelliste] oder [] (Maus außerhalb, verborgen oder gefangen)
func _cursor_sample(frame_w: int, frame_h: int) -> Array:
	var mouse := mouse_override
	if mouse.x < 0.0:
		var mode := Input.mouse_mode
		if not _mouse_in_window or (mode != Input.MOUSE_MODE_VISIBLE and mode != Input.MOUSE_MODE_CONFINED):
			return []
		mouse = get_viewport().get_mouse_position()
	# get_mouse_position zählt in Oberflächen-Einheiten (canvas_items: 1152er Basis, gestreckt). Die sichtbare Fläche
	# deckt die Wurzeltextur in jedem Streckmodus genau – das Verhältnis ergibt die Bildpixel, auch die Inhaltsskalierung
	var area := get_viewport().get_visible_rect().size
	if area.x <= 0.0 or area.y <= 0.0:
		return []
	var x := floori(mouse.x * frame_w / area.x)
	var y := floori(mouse.y * frame_h / area.y)
	if x < 0 or y < 0 or x >= frame_w or y >= frame_h:
		return []
	var sprite := _cursor_sprite()
	if sprite.is_empty():
		return []
	return [x, y, sprite]


## Pixelliste des Zeigers, der gerade steht: eigener (cursor_state.gd) oder der eingebaute Pfeil. Je Bild nur einmal
## umgewandelt – danach ein Nachschlagen je aufgenommenem Bild.
func _cursor_sprite() -> PackedInt32Array:
	var current := CursorState.current()
	var image: Image = current.get("image")
	var spot: Vector2 = current.get("hotspot", Vector2.ZERO)
	var hotspot := Vector2i(spot)
	if image == null:
		if _arrow == null:
			_build_arrow(1.0)
		image = _arrow
		hotspot = _arrow_hotspot
	var bgra := _take != null and _take.bgra
	var key := "%d:%d:%d:%d" % [image.get_instance_id(), hotspot.x, hotspot.y, int(bgra)]
	if _sprites.has(key):
		return _sprites[key]
	if _sprites.size() >= MAX_SPRITES:
		_sprites.clear()
	var sprite := _sprite_of(image, hotspot, bgra)
	_sprites[key] = sprite
	return sprite


## Zeigerbild → dünne Liste NUR der sichtbaren Pixel (je 4 Werte: dx, dy ab Angelpunkt, Farbe in der Kanalfolge des
## Videobilds, Alpha). Der Schreibfaden mischt damit ~150–400 Pixel statt 1024 und braucht kein Image.
static func _sprite_of(image: Image, hotspot: Vector2i, bgra: bool) -> PackedInt32Array:
	var data := image.get_data()
	var w := image.get_width()
	var h := image.get_height()
	var sprite := PackedInt32Array()
	if data.size() < w * h * 4:
		return sprite
	for y: int in h:
		for x: int in w:
			var at := (y * w + x) * 4
			var a := data[at + 3]
			if a == 0:
				continue
			var r := data[at]
			var g := data[at + 1]
			var b := data[at + 2]
			var color := (b | g << 8 | r << 16) if bgra else (r | g << 8 | b << 16)
			sprite.append_array([x - hotspot.x, y - hotspot.y, color, a])
	return sprite


## Eingebauter Pfeil wie der von Windows (weiß, schwarzer Rand), für den Systemzeiger. Umriss ARROW_OUTLINE, die weiße
## Fläche ist derselbe Umriss um eine Randbreite eingerückt; 4x4-fach abgetastet, damit die Schrägen weich sind.
func _build_arrow(scale: float) -> void:
	var outer := PackedVector2Array()
	for point: Vector2 in ARROW_OUTLINE:
		outer.append(point * scale)
	var inner := Geometry2D.offset_polygon(outer, -maxf(1.0, roundf(scale)), Geometry2D.JOIN_MITER)
	const PAD := 1
	const SUB := 4
	var w := ceili(12.6 * scale) + PAD * 2
	var h := ceili(19.8 * scale) + PAD * 2
	var image := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var outside := 0
			var white := 0
			for sy: int in SUB:
				for sx: int in SUB:
					var p := Vector2(x - PAD + (sx + 0.5) / SUB, y - PAD + (sy + 0.5) / SUB)
					if not Geometry2D.is_point_in_polygon(p, outer):
						outside += 1
						continue
					for part: PackedVector2Array in inner:
						if Geometry2D.is_point_in_polygon(p, part):
							white += 1
							break
			var covered := SUB * SUB - outside
			if covered > 0:
				var gray := float(white) / covered
				image.set_pixel(x, y, Color(gray, gray, gray, float(covered) / (SUB * SUB)))
	_arrow = image
	_arrow_scale = scale
	_arrow_hotspot = Vector2i(PAD, PAD)


# ==============================================================================
#  STOPP UND ABSCHLUSS
# ==============================================================================

func _stop() -> void:
	var t := _take
	t.stop_us = Time.get_ticks_usec()
	if RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)
	t.pump_audio()
	t.detach_audio()
	t.phase_ms = Time.get_ticks_msec()
	_state = State.DRAINING
	_badge.hide_badge()
	if not _quitting:
		_begin_hold(t.out_path)   # beim Beenden des Spiels gibt es nichts mehr anzuhalten
	_show_saving()


## Eine Stufe weiter, so weit es ohne Warten geht (siehe Kopf). _shutdown ruft das in einer Schleife.
func _advance_stop() -> void:
	var t := _take
	var now := Time.get_ticks_msec()
	if _state == State.DRAINING:
		if t.in_flight > 0 and not _quitting and now - t.phase_ms < DRAIN_TIMEOUT_MS:
			return
		t.push_end(_slot_at(t, t.stop_us))
		t.phase_ms = now
		_state = State.WRITING
	if _state == State.WRITING:
		if not t.is_finished():
			if now - t.phase_ms > WRITE_TIMEOUT_MS and not t.killed:
				# ffmpeg liest nicht mehr: töten löst den Schreibfaden aus dem blockierten Rohr
				push_warning("Aufnahme: ffmpeg hängt – wird beendet")
				t.killed = true
				OS.kill(t.pid)
			return
		t.thread.wait_to_finish()
		t.stdio.close()   # EOF: ffmpeg schreibt die Teildatei zu Ende
		t.phase_ms = now
		_state = State.ENCODING
	if _state == State.ENCODING:
		if OS.is_process_running(t.pid):
			if now - t.phase_ms < ENCODER_TIMEOUT_MS:
				return
			OS.kill(t.pid)
		var code := OS.get_process_exit_code(t.pid)
		var error := _read_text(t.stderr)
		t.stderr.close()
		_take = null
		_state = State.IDLE
		_finish_take(t, code, error)


func _finish_take(t: Take, code: int, error: String) -> void:
	var seconds := (t.stop_us - t.start_us) / 1000000.0
	print("Aufnahme beendet: %.1f s, %d Bilder angefordert, %d geschrieben (%d aufgefüllt, %d zu spät, %d verworfen),"
		% [seconds, t.requested, t.written, t.duplicated, t.late, t.dropped]
		+ " Hauptfaden %.2f ms je angefordertem Bild, Ton %.1f s, ffmpeg %d,"
		% [t.cost_us / 1000.0 / maxi(t.requested, 1), t.audio_bytes / 8.0 / maxi(t.mix_rate, 1), code]
		+ " Mauszeiger in %d Bildern (%.3f ms je Bild), Ablösen %.2f ms je Bild (beides Schreibfaden)"
		% [t.cursors, t.cursor_us / 1000.0 / maxi(t.cursors, 1), t.detach_us / 1000.0 / maxi(t.detached, 1)])
	var size := _file_size(t.video_part)
	var reason := error.get_slice("\n", 0) if error != "" else ("no frames" if t.written <= 0 else "exit %d" % code)
	if code != 0 and t.encoder == NVENC:
		_encoder = ""   # nächstes F12 prüft neu (Treiberwechsel, NVENC-Sitzungen belegt)
	# Wegwerfen nur, wenn wirklich nichts da ist. Brach ffmpeg mittendrin ab (getötet nach WRITE_TIMEOUT_MS oder
	# ENCODER_TIMEOUT_MS, Treiber, Platte voll), ist die MPEG-TS-Teildatei bis dahin lesbar (siehe Kopf) – vorher
	# löschte jeder Fehlercode die ganze Aufnahme, auch nach einer Stunde
	if t.written <= 0 or size <= 0 or (code != 0 and size < KEEP_BROKEN_BYTES):
		push_warning("Aufnahme fehlgeschlagen: %s\n%s" % [reason, error])
		DirAccess.remove_absolute(t.video_part)
		DirAccess.remove_absolute(t.audio_part)
		_fail("encoder error – " + reason)
		return
	if code != 0:
		push_warning("Aufnahme: ffmpeg endete mit Fehler (%s) – führe das Aufgenommene trotzdem zusammen\n%s"
			% [reason, error])
	var audio := t.audio_part if t.audio_bytes > 0 else ""
	if audio == "":
		DirAccess.remove_absolute(t.audio_part)
	_start_mux(t.video_part, audio, t.out_path, t.cuts, t.written / float(FPS), false)


## Bild (kopiert) und Ton (AAC) zur MP4 zusammenführen – Hintergrundprozess, _poll_jobs wartet darauf.
## duration: Bildlänge in s (geschriebene Bilder / FPS); 0 = unbekannt (liegengebliebene Teile).
## NICHT „-af apad -shortest“: Mit kopiertem Bild endet ffmpeg dann nie (gemessen: hing > 2 min und schrieb endlos
## Ton) – das Bild läuft nicht durch den Filtergraphen, -shortest greift nicht. Stattdessen Ton bis zur bekannten
## Länge auffüllen (apad=whole_dur) und beide Spuren dort schneiden (-t).
func _start_mux(video: String, audio: String, out: String, cuts: PackedVector2Array, duration: float,
		recovered: bool) -> void:
	var args := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostats", "-nostdin", "-y", "-i", video])
	if audio != "":
		var filters := PackedStringArray()
		if not cuts.is_empty():
			var parts := PackedStringArray()
			for cut: Vector2 in cuts:
				parts.append("between(t,%.3f,%.3f)" % [cut.x, cut.y])
			filters.append("aselect='not(%s)',asetpts=N/SR/TB" % "+".join(parts))
		if duration > 0.0:
			filters.append("apad=whole_dur=%.6f" % duration)
		args.append_array(["-i", audio, "-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy"])
		if not filters.is_empty():
			args.append_array(["-af", ",".join(filters)])
		args.append_array(["-c:a", "aac", "-b:a", "192k"])
		args.append_array(["-t", "%.6f" % duration] if duration > 0.0 else ["-shortest"])
	else:
		args.append_array(["-map", "0:v:0", "-c:v", "copy"])
	args.append_array(["-movflags", "+faststart", out])
	var info := OS.execute_with_pipe(_find_ffmpeg(), args, false)
	if info.is_empty() or int(info.get("pid", -1)) <= 0:
		_keep_video_only(video, audio, out, "cannot start ffmpeg")
		return
	# Frist nach Größe der Teile (siehe MUX_TIMEOUT_MS)
	var limit := MUX_TIMEOUT_MS + _file_size(video) / MUX_VIDEO_BYTES_PER_MS
	if audio != "":
		limit += _file_size(audio) / MUX_AUDIO_BYTES_PER_MS
	_jobs.append({"pid": int(info["pid"]), "stdio": info["stdio"], "stderr": info["stderr"], "video": video,
		"audio": audio, "out": out, "ms": Time.get_ticks_msec(), "limit": limit, "recovered": recovered})
	if _state != State.RECORDING:
		_show_saving()
	set_process(true)


func _poll_jobs() -> void:
	var now := Time.get_ticks_msec()
	for i: int in range(_jobs.size() - 1, -1, -1):
		var job: Dictionary = _jobs[i]
		var pid: int = job["pid"]
		var cut_by_quit := false
		if OS.is_process_running(pid):
			cut_by_quit = _quitting and now - maxi(int(job["ms"]), _quit_ms) >= QUIT_MUX_TIMEOUT_MS
			if now - int(job["ms"]) < int(job["limit"]) and not cut_by_quit:
				continue
			OS.kill(pid)
		var code := OS.get_process_exit_code(pid)
		var stdio: FileAccess = job["stdio"]
		var stderr: FileAccess = job["stderr"]
		var error := _read_text(stderr)
		stdio.close()
		stderr.close()
		_jobs.remove_at(i)
		var out: String = job["out"]
		var video: String = job["video"]
		var audio: String = job["audio"]
		if cut_by_quit:
			# Spielende mitten im Zusammenführen: halbe MP4 weg, .part.ts/.part.wav bleiben – der nächste Start macht
			# daraus die MP4 mit Ton. Umbenennen in .ts/.wav (_keep_video_only) hieße: nie mehr eine MP4 mit Ton.
			DirAccess.remove_absolute(out)
			print("Aufnahme: Zusammenführen beim Beenden abgebrochen, der nächste Start holt es nach – ", video)
			continue
		if code == 0 and _file_size(out) > 0:
			DirAccess.remove_absolute(video)
			if audio != "":
				DirAccess.remove_absolute(audio)
			var label := "RECOVERED RECORDING SAVED" if bool(job["recovered"]) else "RECORDING SAVED"
			print("Aufnahme gespeichert: ", out)
			_show_toast("%s – %s" % [label, out], COL_OK)
			finished.emit(out, true)
		else:
			_keep_video_only(video, audio, out, error.get_slice("\n", 0) if error != "" else "exit %d" % code)


## Zusammenführen ging schief: Das Bild allein ist besser als nichts – Teildateien unter dem Zielnamen behalten
func _keep_video_only(video: String, audio: String, out: String, reason: String) -> void:
	push_warning("Aufnahme: Zusammenführen fehlgeschlagen (%s) – Bild bleibt ohne Ton" % reason)
	if FileAccess.file_exists(out):
		DirAccess.remove_absolute(out)
	var kept := out.get_basename() + ".ts"
	if DirAccess.rename_absolute(video, kept) != OK:
		kept = video
	if audio != "":
		DirAccess.rename_absolute(audio, out.get_basename() + ".wav")
	_show_toast("RECORDING SAVED WITHOUT AUDIO – %s" % kept, COL_WARN)
	finished.emit(kept, false)


## Spielende während einer Aufnahme oder Zusammenführung: dieselben Stufen, aber hier abwarten (je mit Frist)
func _shutdown() -> void:
	_quitting = true
	_quit_ms = Time.get_ticks_msec()
	if _state == State.PROBING:
		if OS.is_process_running(_probe_pid):
			OS.kill(_probe_pid)
		_state = State.IDLE
	if _state == State.RECORDING:
		_stop()
	while _state != State.IDLE:
		_advance_stop()
		if _state != State.IDLE:
			OS.delay_msec(5)
	while not _jobs.is_empty():
		_poll_jobs()
		if not _jobs.is_empty():
			OS.delay_msec(10)
	_release_hold(true)


# ==============================================================================
#  ANHALTEN BEIM SPEICHERN (siehe Kopf)
# ==============================================================================

func _begin_hold(out: String) -> void:
	var tree := get_tree()
	if tree == null or _hold:
		return
	_hold = true
	_hold_out = out
	_hold_ms = Time.get_ticks_msec()
	_hold_paused = tree.paused
	_hold_input_off = tree.root.gui_disable_input
	_hold_scene = _scene_id()
	_hold_releases.clear()
	tree.paused = true
	tree.root.gui_disable_input = true


## Jedes Bild: Ist die MP4 fertig (Zustand IDLE, kein Zusammenführen dieser Aufnahme mehr), gilt wieder der vorige
## Zustand. Hat jemand anders die Pause aufgehoben oder die Szene gewechselt, gehört der Zustand ihm.
func _update_hold() -> void:
	if not _hold:
		return
	var tree := get_tree()
	if tree == null:
		_release_hold(false)
		return
	if not tree.paused or _scene_id() != _hold_scene:
		_release_hold(false)
		return
	if _state != State.IDLE:
		return
	for job: Dictionary in _jobs:
		if str(job["out"]) == _hold_out:
			return
	_release_hold(true)


func _release_hold(restore_pause: bool) -> void:
	if not _hold:
		return
	_hold = false
	var releases := _hold_releases
	_hold_releases = []
	var tree := get_tree()
	if tree != null:
		tree.root.gui_disable_input = _hold_input_off
		if restore_pause:
			tree.paused = _hold_paused
		# Verschlucktes Loslassen nachreichen (siehe Kopf) – NACH dem Fortsetzen, sonst erreichte es das pausierte main
		# nicht. Nur in derselben Szene (der alten gehörte das Halten) und nicht beim Beenden (die Szene wird abgebaut).
		if not _quitting and not tree.root.gui_disable_input and _scene_id() == _hold_scene:
			for event: InputEvent in releases:
				tree.root.push_input(event)
	print("Aufnahme: Spiel läuft wieder nach %.2f s Speichern (%s)" % [(Time.get_ticks_msec() - _hold_ms) / 1000.0,
		"voriger Zustand paused=%s" % _hold_paused if restore_pause else "Szenenwechsel – Zustand unberührt"])
	if _saving_now():
		_show_toast("SAVING RECORDING …", COL_TEXT, true)   # läuft im Hintergrund weiter, Meldung unten


func _scene_id() -> int:
	var scene := get_tree().current_scene
	return scene.get_instance_id() if scene != null else 0


# ==============================================================================
#  LIEGENGEBLIEBENES (Prozess getötet, z. B. Stop im Editor)
# ==============================================================================

func _recover_orphans() -> void:
	if _recovered:
		return
	_recovered = true
	_scan_orphans()


## Zu junge Teile werden RECOVER_AGE_S später noch einmal angesehen: Stop im Editor und gleich wieder F5 ist der
## Normalfall – sonst blieben die Teile bis zum übernächsten Start liegen
func _scan_orphans() -> void:
	var dir := _output_dir()
	if not is_inside_tree() or not DirAccess.dir_exists_absolute(dir) or _find_ffmpeg() == "":
		return
	# Eigene Dateien nie anfassen: die laufende Aufnahme und was schon zusammengeführt wird
	var own := {}
	if _take != null:
		own[_take.video_part] = true
	for job: Dictionary in _jobs:
		own[job["video"]] = true
	var now := int(Time.get_unix_time_from_system())
	var young := false
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".part.ts"):
			continue
		var video := dir.path_join(file)
		if own.has(video):
			continue
		if now - int(FileAccess.get_modified_time(video)) < RECOVER_AGE_S:
			young = true   # schreibt vielleicht noch (zweite Instanz, ffmpeg schließt gerade ab)
			continue
		var base := video.trim_suffix(".part.ts")
		var audio := base + ".part.wav"
		if not FileAccess.file_exists(audio) or not _repair_wav(audio):
			audio = ""
		print("Aufnahme: führe liegengebliebene Teile zusammen – ", base)
		_start_mux(video, audio, base + ".mp4", PackedVector2Array(), 0.0, true)
	if young:
		get_tree().create_timer(RECOVER_AGE_S + 1.0, true, false, true).timeout.connect(_scan_orphans)


## Kopf einer abgebrochenen WAV nachtragen (die Längen stehen erst beim sauberen Ende drin)
static func _repair_wav(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	if f == null:
		return false
	var length := f.get_length()
	var ok := length > 44 and f.get_buffer(4).get_string_from_ascii() == "RIFF"
	if ok:
		f.seek(4)
		f.store_32(length - 8)
		f.seek(40)
		f.store_32(length - 44)
	f.close()
	return ok


# ==============================================================================
#  HILFEN
# ==============================================================================

static func _output_dir() -> String:
	if output_dir_override != "":
		return output_dir_override
	var env := OS.get_environment(ENV_DIR)
	if env != "":
		return env.replace("\\", "/")
	var movies := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if movies == "":
		movies = ProjectSettings.globalize_path("user://")
	return movies.replace("\\", "/").path_join(SUBDIR)


static func _unique_base(dir: String) -> String:
	var d := Time.get_datetime_dict_from_system()
	var stamp := "sw2_%04d-%02d-%02d_%02d-%02d-%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"],
		d["second"]]
	var base := dir.path_join(stamp)
	var n := 2
	while FileAccess.file_exists(base + ".mp4") or FileAccess.file_exists(base + ".part.ts"):
		base = dir.path_join("%s_%d" % [stamp, n])
		n += 1
	return base


## ffmpeg suchen (siehe Kopf, UMGEBUNG). Nicht gefunden = jedes F12 sucht neu (nachinstalliert, ohne Neustart).
static func _find_ffmpeg() -> String:
	if _ffmpeg != "" and FileAccess.file_exists(_ffmpeg):
		return _ffmpeg
	_ffmpeg = ""
	var windows := OS.get_name() == "Windows"
	var exe := "ffmpeg.exe" if windows else "ffmpeg"
	var candidates := PackedStringArray()
	candidates.append(OS.get_environment(ENV_FFMPEG))
	candidates.append(OS.get_executable_path().get_base_dir().path_join(exe))
	for dir: String in OS.get_environment("PATH").split(";" if windows else ":", false):
		candidates.append(dir.strip_edges().trim_prefix("\"").trim_suffix("\"").path_join(exe))
	if windows:
		var local := OS.get_environment("LOCALAPPDATA").replace("\\", "/")
		var roaming := OS.get_environment("APPDATA").replace("\\", "/")
		candidates.append(local.path_join("Microsoft/WinGet/Links/ffmpeg.exe"))
		# pip install imageio-ffmpeg bringt eine vollständige ffmpeg mit (NVENC inklusive)
		for root: String in [local.path_join("Programs/Python"), roaming.path_join("Python")]:
			if not DirAccess.dir_exists_absolute(root):
				continue
			for version: String in DirAccess.get_directories_at(root):
				for site: String in ["Lib/site-packages", "site-packages"]:
					var bin := root.path_join(version).path_join(site).path_join("imageio_ffmpeg/binaries")
					if not DirAccess.dir_exists_absolute(bin):
						continue
					for file: String in DirAccess.get_files_at(bin):
						if file.begins_with("ffmpeg") and file.ends_with(".exe"):
							candidates.append(bin.path_join(file))
		candidates.append("C:/ffmpeg/bin/ffmpeg.exe")
		candidates.append(OS.get_environment("ProgramFiles").replace("\\", "/").path_join("ffmpeg/bin/ffmpeg.exe"))
	for candidate: String in candidates:
		var path := candidate.strip_edges().replace("\\", "/")
		if not path.is_absolute_path():
			continue
		if DirAccess.dir_exists_absolute(path):
			path = path.path_join(exe)
		if FileAccess.file_exists(path):
			_ffmpeg = path
			return path
	return ""


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var size := f.get_length()
	f.close()
	return size


## Fehlertext eines BEENDETEN ffmpeg (dann liefert das Rohr nur noch Gepuffertes und endet)
static func _read_text(pipe: FileAccess) -> String:
	if pipe == null:
		return ""
	var bytes := PackedByteArray()
	while bytes.size() < 16384:
		var chunk := pipe.get_buffer(4096)
		if chunk.is_empty():
			break
		bytes.append_array(chunk)
	return bytes.get_string_from_utf8().strip_edges()


func _fail(reason: String) -> void:
	push_warning("Aufnahme fehlgeschlagen: " + reason)
	_state = State.IDLE
	_show_toast("RECORDING FAILED – " + reason, COL_RED)
	set_process(true)
	finished.emit("", false)


# ==============================================================================
#  ANZEIGE
# ==============================================================================

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "RecorderOverlay"
	_layer.layer = LAYER
	_layer.visible = false
	add_child(_layer)
	# Schrift wie HoloStyle.font("title"): Standardschrift, kräftig und gesperrt
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.5
	font.spacing_glyph = 2
	# Nicht im CanvasLayer: Das Abzeichen hat seinen eigenen Viewport, damit es nie im Video steht (siehe Kopf)
	_badge = ScreenBadge.new()
	_badge.font = font
	_overlay = SaveOverlay.new()
	_overlay.font = font
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	_layer.add_child(_overlay)
	_toast = Label.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_override("font", font)
	_toast.add_theme_font_size_override("font_size", 13)
	var box := StyleBoxFlat.new()
	box.bg_color = COL_PANEL
	box.border_color = COL_PANEL_LINE
	box.set_border_width_all(1)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 7.0
	box.content_margin_bottom = 7.0
	_toast.add_theme_stylebox_override("normal", box)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast.offset_left = 0.0
	_toast.offset_right = 0.0
	_toast.offset_top = -44.0
	_toast.offset_bottom = -44.0
	_toast.visible = false
	_layer.add_child(_toast)


func _saving_now() -> bool:
	return _state == State.DRAINING or _state == State.WRITING or _state == State.ENCODING or not _jobs.is_empty()


## „SAVING RECORDING …“: steht das Spiel, sagt es die Mitte (SaveOverlay) – sonst die Meldung unten
func _show_saving() -> void:
	if _hold:
		if _toast_until < 0:
			_toast.visible = false   # nur die stehende Meldung; eine Zwischenmeldung (STILL SAVING …) läuft ab
		_layer.visible = true
		set_process(true)
	else:
		_show_toast("SAVING RECORDING …", COL_TEXT, true)


## sticky: bleibt stehen, bis die nächste Meldung kommt (SAVING …)
func _show_toast(text: String, color: Color, sticky := false) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.modulate.a = 1.0
	_toast.visible = true
	_toast_until = -1 if sticky else Time.get_ticks_msec() + TOAST_MS
	_layer.visible = true
	set_process(true)


func _update_ui() -> void:
	var now := Time.get_ticks_msec()
	var recording := _state == State.RECORDING
	if recording:
		var big := now - _rec_ms < BADGE_MS
		_badge.show_badge(get_window(), big, 1.0 if big else 0.5 + 0.35 * sin(now * 0.005))
	else:
		_badge.hide_badge()
	_overlay.visible = _hold
	if _hold:
		var step := 3
		match _state:
			State.DRAINING:
				step = 0
			State.WRITING:
				step = 1
			State.ENCODING:
				step = 2
		_overlay.step = step
		_overlay.seconds = (now - _hold_ms) / 1000.0
		_overlay.queue_redraw()
	if _toast.visible and _toast_until >= 0:
		var left := _toast_until - now
		if left > 0:
			_toast.modulate.a = clampf(float(left) / TOAST_FADE_MS, 0.0, 1.0)
		elif _saving_now() and not recording and not _hold:
			_show_toast("SAVING RECORDING …", COL_TEXT, true)   # eine Zwischenmeldung lief ab, gespeichert wird noch
		else:
			_toast.visible = false
	_layer.visible = _overlay.visible or _toast.visible


## „● REC“ beim Start, danach ein kleiner Punkt unten rechts (oben rechts liegt der Lebensbalken von Agent 4 – der
## Punkt verschwand darin) – NUR AUF DEM BILDSCHIRM, nie im Video (siehe Kopf, SICHTBAR): eigener RenderingServer-
## Viewport ohne Elternviewport, ans Fenster gehängt, Hintergrund = derselbe Ausschnitt der Wurzeltextur.
## Maße in Oberflächen-Einheiten wie die übrige Oberfläche, gezeichnet in Fensterpixeln.
class ScreenBadge extends RefCounted:
	const SIZE := Vector2(70.0, 22.0)
	const MARGIN := 8.0
	var font: Font
	var active := false
	var _viewport := RID()
	var _canvas := RID()
	var _back := RID()               # Wurzelausschnitt (nächster Nachbar: pixelgenau)
	var _front := RID()              # Punkt und Schrift (Kind von _back, also darüber)
	var _rect := Rect2i()

	func show_badge(window: Window, big: bool, alpha: float) -> void:
		var win := window.size
		var area := window.get_visible_rect().size
		if win.x < 32 or win.y < 32 or area.y <= 0.0:
			hide_badge()   # minimiert
			return
		var s := float(win.y) / area.y
		var w := ceili(SIZE.x * s)
		var h := ceili(SIZE.y * s)
		var rect := Rect2i(win.x - roundi(MARGIN * s) - w, win.y - roundi(MARGIN * s) - h, w, h)
		if not _viewport.is_valid():
			_create(window)
		if rect != _rect:
			_rect = rect
			RenderingServer.viewport_set_size(_viewport, w, h)
			RenderingServer.viewport_attach_to_screen(_viewport, Rect2(rect), window.get_window_id())
		if not active:
			active = true
			RenderingServer.viewport_set_active(_viewport, true)
		_redraw(window, big, alpha, s)

	func hide_badge() -> void:
		if active:
			active = false
			RenderingServer.viewport_set_active(_viewport, false)

	func free_rids() -> void:
		hide_badge()
		for rid: RID in [_front, _back, _canvas, _viewport]:
			if rid.is_valid():
				RenderingServer.free_rid(rid)
		_front = RID()
		_back = RID()
		_canvas = RID()
		_viewport = RID()

	func _create(window: Window) -> void:
		_viewport = RenderingServer.viewport_create()
		RenderingServer.viewport_set_disable_3d(_viewport, true)
		RenderingServer.viewport_set_update_mode(_viewport, RenderingServer.VIEWPORT_UPDATE_ALWAYS)
		RenderingServer.viewport_set_use_hdr_2d(_viewport, window.use_hdr_2d)
		_canvas = RenderingServer.canvas_create()
		RenderingServer.viewport_attach_canvas(_viewport, _canvas)
		_back = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_back, _canvas)
		RenderingServer.canvas_item_set_default_texture_filter(_back,
			RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
		_front = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_front, _back)
		RenderingServer.canvas_item_set_default_texture_filter(_front,
			RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR)
		_rect = Rect2i()

	func _redraw(window: Window, big: bool, alpha: float, s: float) -> void:
		RenderingServer.canvas_item_clear(_back)
		RenderingServer.canvas_item_clear(_front)
		# Hintergrund: dieselbe Stelle der Wurzeltextur, die in diesem Bild schon fertig ist (Wurzel wird vorher
		# gezeichnet). Wurzeltextur und Fenster sind bei canvas_items gleich groß; sonst umrechnen.
		var root_texture := RenderingServer.viewport_get_texture(window.get_viewport_rid())
		var texture_size := Vector2(window.get_texture().get_size())
		var k := texture_size / Vector2(window.size)
		RenderingServer.canvas_item_add_texture_rect_region(_back, Rect2(Vector2.ZERO, _rect.size), root_texture,
			Rect2(Vector2(_rect.position) * k, Vector2(_rect.size) * k))
		var color := Color(COL_RED, alpha)
		var size := Vector2(_rect.size)
		if big:
			var at := Vector2(size.x - 50.0 * s, size.y * 0.5)
			RenderingServer.canvas_item_add_circle(_front, at, 6.5 * s, Color(0.0, 0.0, 0.0, 0.55 * alpha), true)
			RenderingServer.canvas_item_add_circle(_front, at, 5.5 * s, color, true)
			var baseline := Vector2(at.x + 11.0 * s, at.y + 6.0 * s)
			var font_size := roundi(16.0 * s)
			font.draw_string_outline(_front, baseline, "REC", HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
				roundi(4.0 * s), Color(0.0, 0.0, 0.0, 0.6 * alpha))
			font.draw_string(_front, baseline, "REC", HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
		else:
			var at := Vector2(size.x - 6.0 * s, size.y - 6.0 * s)
			RenderingServer.canvas_item_add_circle(_front, at, 3.6 * s, Color(0.0, 0.0, 0.0, 0.5 * alpha), true)
			RenderingServer.canvas_item_add_circle(_front, at, 2.8 * s, color, true)


## „SAVING RECORDING …“ in der Mitte, solange das Spiel fürs Speichern steht: Schritt als Balken in vier Teilen
## (fertig = hell, laufend = pulsierend), darunter Schritt, Name und vergangene Zeit. Dunkelt das Bild leicht ab,
## damit klar ist, dass gerade nichts angenommen wird.
class SaveOverlay extends Control:
	const PANEL := Vector2(440.0, 128.0)
	const BAR_W := 380.0
	const BAR_GAP := 6.0
	var font: Font
	var step := 0                    # 0..3, Index in SAVE_STEPS
	var seconds := 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.35))
		var panel := Rect2((size - PANEL) * 0.5, PANEL)
		draw_rect(panel, COL_PANEL)
		draw_rect(panel, COL_PANEL_LINE, false, 1.0)
		var left := panel.position.x
		draw_string(font, Vector2(left, panel.position.y + 40.0), "SAVING RECORDING …", HORIZONTAL_ALIGNMENT_CENTER,
			PANEL.x, 22, COL_TEXT)
		var count := SAVE_STEPS.size()
		var part := (BAR_W - BAR_GAP * (count - 1)) / count
		var bar := Vector2(panel.position.x + (PANEL.x - BAR_W) * 0.5, panel.position.y + 58.0)
		var pulse := 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
		for i: int in count:
			var color := Color(COL_TEXT, 0.14)
			if i < step:
				color = COL_OK
			elif i == step:
				color = Color(COL_OK, pulse)
			draw_rect(Rect2(bar + Vector2(i * (part + BAR_GAP), 0.0), Vector2(part, 6.0)), color)
		var line := "STEP %d OF %d  ·  %s  ·  %.1f s" % [step + 1, count, SAVE_STEPS[step], seconds]
		draw_string(font, Vector2(left, bar.y + 32.0), line, HORIZONTAL_ALIGNMENT_CENTER, PANEL.x, 13,
			Color(COL_TEXT, 0.85))
		draw_string(font, Vector2(left, bar.y + 52.0), "GAME PAUSED", HORIZONTAL_ALIGNMENT_CENTER, PANEL.x, 11,
			Color(COL_WARN, 0.8))


# ==============================================================================
#  EINE AUFNAHME (Daten des Hauptfadens und des Schreibfadens)
# ==============================================================================

class Take extends RefCounted:
	var id := 0
	var out_path := ""
	var video_part := ""
	var audio_part := ""
	var width := 0                   # Startgröße = was ffmpeg erwartet
	var height := 0
	var bgra := false                # Kanalfolge der rohen Bilder (für die Zeigerfarben)
	var async := true
	var encoder := ""
	var pid := -1
	var stdio: FileAccess
	var stderr: FileAccess
	var thread: Thread
	var killed := false
	var start_us := 0
	var stop_us := 0
	var phase_ms := 0
	# Hauptfaden
	var last_slot := -1
	var in_flight := 0
	var last_callback_ms := 0
	var requested := 0
	var dropped := 0
	var cost_us := 0
	# zwischen den Fäden (nur unter mutex)
	var mutex := Mutex.new()
	var semaphore := Semaphore.new()
	var queue: Array[Array] = []
	var failed := false
	var finished := false
	# Schreibfaden (der Hauptfaden liest sie erst nach wait_to_finish)
	var written := 0
	var duplicated := 0
	var late := 0
	var shift := 0
	var last_frame := PackedByteArray()
	var cuts := PackedVector2Array()  # gekürzte Lücken in Sekunden der echten Zeit (fallen auch aus dem Ton)
	var cursors := 0                  # Bilder mit eingemischtem Mauszeiger
	var cursor_us := 0                # ... und die Zeit dafür (Schreibfaden)
	var detach_us := 0                # Ablösen vom Puffer des RenderingDevice (_detach), alle Bilder
	var detached := 0
	# Ton
	var capture: AudioEffectCapture
	var wav: FileAccess
	var mix_rate := 0
	var audio_bytes := 0
	var discarded_seen := 0

	## Hauptfaden: Bild einreihen; false = Warteschlange voll (verworfen, der Faden füllt die Lücke).
	## cursor: [x, y, Pixelliste] aus _cursor_sample oder [] (kein Zeiger)
	func push(slot: int, data: PackedByteArray, w: int, h: int, cursor: Array) -> bool:
		if data.is_empty():
			return false
		mutex.lock()
		var ok := queue.size() < MAX_QUEUE
		if ok:
			queue.append([slot, data, w, h, cursor])
		mutex.unlock()
		if ok:
			semaphore.post()   # sofort: der Faden soll die Daten ablösen, bevor das RenderingDevice sie wieder braucht
		return ok

	## Hauptfaden: Ende – der Faden füllt bis end_slot auf und hört auf (immer angenommen, auch bei voller Schlange)
	func push_end(end_slot: int) -> void:
		mutex.lock()
		queue.append([-1, PackedByteArray(), end_slot, 0, []])
		mutex.unlock()
		semaphore.post()

	func is_finished() -> bool:
		mutex.lock()
		var done := finished
		mutex.unlock()
		return done

	func writer_loop() -> void:
		while true:
			semaphore.wait()
			mutex.lock()
			if queue.is_empty():
				mutex.unlock()
				continue
			var item: Array = queue.pop_front()
			var broken := failed
			mutex.unlock()
			var slot: int = item[0]
			if slot < 0:
				var end_slot: int = item[2]
				# Die Lücke bis zum Ende genauso kürzen wie in _place: Nach langem Stocken oder Beenden aus dem
				# minimierten Fenster schriebe der Faden sonst 30 Kopien je Sekunde Pause (1 h = 108.000 Bilder) –
				# weit über WRITE_TIMEOUT_MS, dann würde ffmpeg getötet
				var gap := end_slot - shift - written
				if gap > MAX_GAP_FRAMES and not last_frame.is_empty():
					var excess := gap - MAX_GAP_FRAMES
					cuts.append(Vector2(float(end_slot - excess) / FPS, float(end_slot) / FPS))
					shift += excess
				while not _is_failed() and not last_frame.is_empty() and written < end_slot - shift:
					_write(last_frame)
					duplicated += 1
				break
			if broken:
				continue   # Rohr kaputt: nur noch bis zum Ende-Eintrag leeren
			var frame := _fit(item[1], item[2], item[3])
			if not frame.is_empty():
				_detach(frame)
				var cursor: Array = item[4]
				if not cursor.is_empty():
					_blend_cursor(frame, cursor, item[2], item[3])
				_place(slot, frame)
		mutex.lock()
		finished = true
		mutex.unlock()

	## Bild auf seinen Platz der Zeitachse: Lücke davor mit dem letzten Bild füllen, Verspätete verwerfen
	func _place(slot: int, frame: PackedByteArray) -> void:
		var target := slot - shift
		if target < written:
			late += 1
			return
		var gap := target - written
		if gap > MAX_GAP_FRAMES:
			var excess := gap - MAX_GAP_FRAMES
			cuts.append(Vector2(float(slot - excess) / FPS, float(slot) / FPS))
			shift += excess
			target -= excess
		var filler := last_frame if not last_frame.is_empty() else frame
		while written < target and not _is_failed():
			_write(filler)
			duplicated += 1
		if not _is_failed():
			_write(frame)
		last_frame = frame

	func _write(frame: PackedByteArray) -> void:
		if stdio.store_buffer(frame):
			written += 1
		else:
			mutex.lock()
			failed = true
			mutex.unlock()

	func _is_failed() -> bool:
		mutex.lock()
		var broken := failed
		mutex.unlock()
		return broken

	## Schreibfaden: dicht packen (Zeilenpolster des Treibers) und auf die Startgröße einpassen (siehe Kopf)
	func _fit(data: PackedByteArray, w: int, h: int) -> PackedByteArray:
		var row := w * 4
		var need := row * h
		if data.size() < need or w <= 0 or h <= 0:
			return PackedByteArray()
		if data.size() > need:
			if data.size() % h != 0:
				return PackedByteArray()
			var pitch := data.size() / h
			var tight := PackedByteArray()
			for y: int in h:
				tight.append_array(data.slice(y * pitch, y * pitch + row))
			data = tight
		if w == width and h == height:
			return data
		var image := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
		var scale := minf(float(width) / w, float(height) / h)
		var fit_w := clampi(roundi(w * scale), 1, width)
		var fit_h := clampi(roundi(h * scale), 1, height)
		image.resize(fit_w, fit_h, Image.INTERPOLATE_BILINEAR)
		if fit_w == width and fit_h == height:
			return image.get_data()
		var canvas := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
		canvas.fill(Color.BLACK)
		canvas.blit_rect(image, Rect2i(0, 0, fit_w, fit_h), Vector2i((width - fit_w) >> 1, (height - fit_h) >> 1))
		return canvas.get_data()

	## Schreibfaden: Bilddaten vom RenderingDevice ablösen. texture_get_data_async reicht ein Array weiter, das sich
	## seine Daten mit einem DAUERHAFT wiederverwendeten Puffer des RenderingDevice teilt (thread_local in
	## RenderingDevice::_stall_for_frame, Godot-Quelle). Der erste Schreibzugriff kopiert deshalb alle 8 MB
	## (Copy-on-Write, gemessen ~1,4 ms bei 1920 x 1080). Geschieht das nicht hier, kopiert das RenderingDevice beim
	## NÄCHSTEN Rücklesen – auf dem Hauptfaden, denn der Faden hält das letzte Bild (last_frame) noch fest. Ein Byte
	## schreiben verlagert die Kopie in den Schreibfaden; danach gehört das Array ihm allein, und der Mauszeiger kostet
	## nur noch das Mischen selbst. Eigene Arrays (_fit hat umgepackt, get_image-Notnagel) kopieren dabei nichts.
	func _detach(frame: PackedByteArray) -> void:
		var t0 := Time.get_ticks_usec()
		frame.encode_u8(0, frame.decode_u8(0))
		detach_us += Time.get_ticks_usec() - t0
		detached += 1

	## Schreibfaden: Mauszeiger ins fertige Bild (width x height) mischen, bevor es an ffmpeg geht (siehe Kopf).
	## Packed-Arrays sind Referenzen – das Bild wird an Ort und Stelle geändert (nach _detach ohne Kopie). Die Position
	## stammt aus dem gelesenen Bild (w x h); wurde es eingepasst (Fenstergröße geändert), dieselbe Rechnung wie in
	## _fit. Der Zeiger bleibt dabei in Originalgröße. Am Rand wird abgeschnitten.
	func _blend_cursor(frame: PackedByteArray, cursor: Array, w: int, h: int) -> void:
		var t0 := Time.get_ticks_usec()
		var x: int = cursor[0]
		var y: int = cursor[1]
		if w != width or h != height:
			var scale := minf(float(width) / w, float(height) / h)
			x = roundi(x * scale) + ((width - clampi(roundi(w * scale), 1, width)) >> 1)
			y = roundi(y * scale) + ((height - clampi(roundi(h * scale), 1, height)) >> 1)
		var sprite: PackedInt32Array = cursor[2]
		var n := sprite.size()
		var i := 0
		while i < n:
			var px := x + sprite[i]
			var py := y + sprite[i + 1]
			if px >= 0 and py >= 0 and px < width and py < height:
				var at := (py * width + px) * 4
				var color := sprite[i + 2]
				var a := sprite[i + 3]
				if a >= 255:
					frame.encode_u32(at, color | 0xff000000)
				else:
					# Gerundetes Überblenden in einem Schritt: (alt·(255−a) + neu·a) / 255 bleibt sicher ≤ 255
					var inv := 255 - a
					var old := frame.decode_u32(at)
					var c0 := ((old & 0xff) * inv + (color & 0xff) * a + 127) / 255
					var c1 := (((old >> 8) & 0xff) * inv + ((color >> 8) & 0xff) * a + 127) / 255
					var c2 := (((old >> 16) & 0xff) * inv + ((color >> 16) & 0xff) * a + 127) / 255
					frame.encode_u32(at, c0 | c1 << 8 | c2 << 16 | 0xff000000)
			i += 4
		cursors += 1
		cursor_us += Time.get_ticks_usec() - t0

	# --- Ton ------------------------------------------------------------------------------------------------

	func attach_audio() -> void:
		mix_rate = int(AudioServer.get_mix_rate())
		wav = FileAccess.open(audio_part, FileAccess.WRITE)
		if wav == null:
			return
		_wav_header(0)
		capture = AudioEffectCapture.new()
		capture.buffer_length = AUDIO_BUFFER_S
		AudioServer.add_bus_effect(0, capture)   # ans Ende: hinter allen vorhandenen Effekten

	## Hauptfaden, jedes Bild: Neues aus dem Puffer in die Datei (float32 L/R = WAV-Format, siehe Kopf)
	func pump_audio() -> void:
		if capture == null or wav == null:
			return
		var available := capture.get_frames_available()
		if available > 0:
			var bytes := capture.get_buffer(available).to_byte_array()
			wav.store_buffer(bytes)
			audio_bytes += bytes.size()
		var lost := capture.get_discarded_frames() - discarded_seen
		if lost > 0:
			discarded_seen += lost
			var silence := PackedByteArray()
			silence.resize(lost * 8)
			silence.fill(0)
			wav.store_buffer(silence)
			audio_bytes += silence.size()

	func detach_audio() -> void:
		if capture != null:
			for i: int in AudioServer.get_bus_effect_count(0):
				if AudioServer.get_bus_effect(0, i) == capture:
					AudioServer.remove_bus_effect(0, i)
					break
			capture = null
		if wav != null:
			wav.seek(0)
			_wav_header(audio_bytes)
			wav.close()
			wav = null

	func _wav_header(data_bytes: int) -> void:
		wav.store_buffer("RIFF".to_ascii_buffer())
		wav.store_32(36 + data_bytes)
		wav.store_buffer("WAVEfmt ".to_ascii_buffer())
		wav.store_32(16)
		wav.store_16(3)               # IEEE-Float
		wav.store_16(2)
		wav.store_32(mix_rate)
		wav.store_32(mix_rate * 8)
		wav.store_16(8)
		wav.store_16(32)
		wav.store_buffer("data".to_ascii_buffer())
		wav.store_32(data_bytes)
