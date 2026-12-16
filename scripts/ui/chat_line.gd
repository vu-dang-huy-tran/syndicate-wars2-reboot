extends CanvasLayer
## chat_line.gd – DIE ENTER-ZEILE (Chat + Cheats, 2026-11-22). Nutzerwünsche: „mit enter taste kann ich kurz chatten mit allen.
## überall im menu und im game“ und „im single player kann ich das chat eingabe benutzen um cheats einzugeben“. Vertrag:
## scratchpad chat/VERTRAG.md 2.1–2.3, 2.7, 2.8.
##
## EIN Knoten /root/ChatLine (kein Autoload, kein class_name): main._ready legt ihn über ensure an (verzögert – beim Programmstart
## baut die Wurzel gerade ihre Kinder auf). Direkt unter /root überlebt er jeden Szenenwechsel.
## ENTER öffnet die Zeile, ENTER sendet bzw. führt aus, ESC verwirft (öffnet KEINE Pause, bricht KEINE Sequenz ab). Mit einer
## Netz-Sitzung im Zustand ≥ LOBBY ist sie CHAT (überall: Lobby, Laden, Spiel, Pause, Endschirm, Zwischensequenz), ohne Sitzung
## CHEAT-KONSOLE (cheat_console.gd, Trupp CHEATS, erst beim ersten Befehl per load() angelegt) – im Spiel alle Befehle, im Menü
## nur die Profil-Befehle (das entscheidet die Konsole selbst über ctx).
##
## VOR DER GUI: Godot ruft _input in UMGEKEHRTER Baumreihenfolge und erst danach die GUI. Die Zeile hält sich darum immer als
## letztes Kind von /root (root.child_entered_tree → _to_back) und verbraucht bei offener Zeile JEDE Taste (auch Loslassen und
## Wiederholung) – keine andere _input-, GUI- oder _unhandled-Stelle sieht sie. Menüknöpfe hören Enter nicht mehr (Maus und
## Leertaste gehen weiter). Die Maus bleibt frei. Wer Tasten OHNE Ereignis abfragt (Input.is_key_pressed: camera_rig WASD/Q/E,
## main._follow_target), liest static var typing.
## ENTER ÖFFNET NICHT: ein LineEdit/TextEdit hat den Fokus; die Sitzung steht in HOSTING/JOINING; der Vorhang ist unten (er
## schluckte die Taste sonst selbst); Einzelspieler beim Laden – auch während des Aufdeckens, solange main._intro steht (dort springt
## Enter ans Ende, wie bisher) –, in der Editor-Szene und im Menü, wenn main_menu.chat_allowed() falsch ist (Briefing: Enter =
## ACCEPT MISSION; Startfahrt); Alt/Strg/Meta+Enter nie.
## ANZEIGE: In der Lobby dockt net_lobby einen eigenen Kasten an (set_dock) – die Zeile zeichnet im Chat dann NICHTS. Sonst
## zeichnet sie selbst unten links, rechts neben der Spalte Minikarte/Zieltafel (ohne Minikarte 16 px vom Rand): 8 Zeilen je 10 s
## voll, dann 1 s Ausblenden; offen alle 8 (Konsole 14) voll und darunter die Eingabe.
## KOSTEN: nichts je Bild, solange die Zeile zu ist und nichts ausblendet (_process aus); keine Zufallszahl, keine Netz-ID.
## LÄDT NICHTS aus scripts/net (NetSession nur über den Knotenpfad, Konstanten gespiegelt), kein main, kein camera_rig, keine Seite.
##
## ÖFFENTLICH
##   static var typing: bool                                   Zeile offen (camera_rig, main lesen es)
##   signal typing_changed(open, text, caret, mode)            mode 1 = Chat, 2 = Konsole (Lobby zeigt die Eingabe)
##   signal local_line(line)                                   lokale Zeile (Konsole/Hinweis) – die Lobby zeigt sie mit
##   static func ensure(tree) -> Node / find(tree) -> Node
##   static func sender_text(line) -> String                   „P2 NAME“ einer Chatzeile (auch net_lobby)
##   func set_dock(box) / clear_dock(box) / is_open() / add_local(text, kind)
##   func relayout()                                           neu zeichnen (mission_hud, wenn der Endschirm steht – Nacharbeit 2)
##   func plate_rect() -> Rect2                                E4a: Platte des zuletzt gezeichneten Blocks (global; leer = keine)
##   func scroll_lines(step) -> bool                           E4a: angedockte Konsole rollen (Mausrad der Lobby; + = ältere)
##   func open_line()                                          MENUE-MIX: öffnen wie Enter (Klick auf „ENTER · CONSOLE|CHAT“)
##
## MENUE-MIX (2026-11-24), Bauplan scratchpad menue_bau/PLAN.md 5: Die neue Lobby dockt NICHTS mehr an – Konsole UND Chat zeichnet die
## Zeile auch dort selbst (ungedockt mit Platte), weicht keep_out() der Seite aus (Fuß, rechte Spalte, offene Ebene → links über dem
## Fuß) und fragt die Flächen, solange ungedockte Zeilen stehen, alle KEEP_CHECK_MS neu (Seiten-/Ebenenwechsel im Menü).
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 2 (4): UNGEDOCKT zeichnet die Zeile IMMER eine Platte hinter den Block (Hintergrund
## wie die Eingabeplatte, Rahmen in der Flieder-Linie von HoloStyle) – im Spiel (Chat und Konsole, Einzel- und Mehrspieler gleich, W7)
## und im Menü; die Platte blendet mit den Zeilen aus. plate_rect() nennt ihre Fläche (Prüfung: schneidet keinen Knopf). ANGEDOCKT
## (Konsole in der VS-PC-Lobby, ConsoleBox) zeigt der Kasten den GANZEN Konsolenverlauf ohne Ausblenden, mindestens DOCK_ROWS Zeilen
## (die Schrift wird bei knappem Kasten bis DOCK_FONT_MIN kleiner), rollt über Bild hoch/runter (offen) und das Mausrad (scroll_lines,
## net_lobby) und zeigt oben „▲ MORE“, wenn ältere Zeilen darüber liegen. Angedockt wird, sobald der Kasten DOCK_MIN_ROWS Zeilen fasst
## (vorher K15: alle sichtbaren Einträge bis 6 – mit Rollen nicht mehr nötig).

signal typing_changed(open: bool, text: String, caret: int, mode: int)
signal local_line(line: Dictionary)

const PlayerFaction = preload("res://scripts/data/player_faction.gd")

const NODE_NAME := "ChatLine"
const LAYER := 210                         # über Ladeschirm (200), Menü (150), Letterbox (50), Pause/Endschirm (40);
                                           # unter Vorhang (1000) und Bildschirm-Rekorder (1001)
const MAX_LEN := 120
const HISTORY_MAX := 20                    # eigene Zeilen für Pfeil hoch/runter (je Modus)
const SHOW_LINES := 8                      # sichtbar (Chat; zu auch Konsole)
const CONSOLE_LINES := 14                  # offen als Konsole
const FADE_AFTER := 10.0                   # s voll sichtbar …
const FADE_TIME := 1.0                     # … dann so lange ausblenden
const FEED_MAX := 60                       # Anzeige-Verlauf je Modus
const CONSOLE_PATH := "res://scripts/ui/cheat_console.gd"
const NET_NODE := "NetSession"             # Spiegel net_session.NODE_NAME (Skript NIE laden)
const ST_LOBBY := 3                        # Spiegel net_session.ST_LOBBY
const CURTAIN_NODE := "TransitionCurtain"  # Spiegel transition_curtain.NODE_NAME
const MENU_NODE := "MainMenu"              # Name des Hauptmenüs unter main (main_menu._init)
const CTX_NONE := 0                        # Kontext für die Konsole (cheat_console spiegelt die Zahlen)
const CTX_MENU := 1
const CTX_LOADING := 2
const CTX_GAME := 3
const MODE_OFF := 0
const MODE_CHAT := 1
const MODE_CONSOLE := 2
# Aussehen (Leinwand-Einheiten wie das HUD)
const MARGIN := 16.0
const MAP_GAP := 16.0                      # Abstand rechts neben der Minikarte
const BOTTOM_GAP := 18.0
const BANNER_GAP := 24.0                   # Nachtrag 2026-11-22: so weit über der Oberkante der Missions-Durchsagen (Band 14 px)
const WIDTH_MAX := 560.0
const WIDTH_SHARE := 0.42
const WIDTH_MIN := 160.0
const FONT_SIZE := 14
const ROW_GAP := 3.0
const OUTLINE := 3
const OUTLINE_SMALL := 2                   # E4a (2026-11-23): Umriss der kleineren Schrift im angedockten Kasten
const INPUT_H := 26.0
const INPUT_GAP := 6.0
const PLATE_PAD := 6.0
const TOP_SHARE := 0.25                    # die Zeilen wachsen höchstens bis zum oberen Viertel
const END_GAP := 16.0                      # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Abstand zur Endschirm-Spalte
const BLINK_MS := 530
const COL_CYAN := Color(0.0, 0.988, 0.988)             # Spiegel HoloStyle.COL_CYAN
const COL_TEXT := Color(0.92, 0.92, 0.92)
const COL_SYSTEM := Color(0.0, 0.988, 0.988, 0.8)      # Systemzeilen (s 1/2): Cyan gedimmt
const COL_ECHO := Color(0.6, 0.6, 0.6)
const COL_OK := Color(0.55, 1.0, 0.7)
const COL_ERR := Color(1.0, 0.55, 0.3)
const COL_PLATE := Color(0.03, 0.02, 0.09, 0.82)
const COL_BACK := Color(0.02, 0.01, 0.06, 0.42)
const COL_SHADE := Color(0.0, 0.0, 0.0, 0.8)
const COL_FRAME := Color(0.659, 0.533, 0.988, 0.55)    # E4a (2026-11-23): Rahmen der Platte – Spiegel HoloStyle.COL_PANEL_LINE
## E4a (2026-11-23), Vertrag e4 2 (4): angedockte Konsole – so viele Zeilen soll der Kasten zeigen (Schrift notfalls bis DOCK_FONT_MIN),
## ab so vielen Zeilen (bei DOCK_FONT_MIN) dockt sie an, so viele Einträge rollt ein Mausradschritt
const DOCK_ROWS := 8
const DOCK_FONT_MIN := 10
const DOCK_MIN_ROWS := 3
const WHEEL_ENTRIES := 2
const TXT_MORE := "▲ MORE"
## MENUE-MIX (2026-11-24): so oft (ms) fragt die Zeile die Freihalte-Flächen neu, solange ungedockte Zeilen stehen (nicht je Bild)
const KEEP_CHECK_MS := 250
# Texte (englisch, Großbuchstaben)
const TXT_SAY := "SAY ▸ "
const TXT_CONSOLE := "CONSOLE ▸ "
const TXT_HINT := "CHEAT CONSOLE – TYPE HELP"
const TXT_OFFLINE := "CONSOLE OFFLINE"
const TXT_FAILED := "COMMAND FAILED"
const TXT_NOT_NOW := "NOT NOW – WAIT FOR THE GAME"
const TXT_NOT_CONNECTED := "NOT CONNECTED"

## Zeile offen – camera_rig (_process, _turn_input) und main (_follow_target) lesen das (Vertrag A3)
static var typing := false
## Instanz-ID einer angelegten, noch nicht eingehängten Zeile (ensure hängt verzögert ein) – nur eine Zahl, kein Knoten
static var _pending_id := 0

var _view: Control
var _open := false
var _mode := MODE_OFF                # Modus der offenen Zeile
var _text := ""
var _caret := 0
var _draft := ""                     # Entwurf, solange Pfeil hoch/runter blättert
var _hist := {MODE_CHAT: [], MODE_CONSOLE: []}
var _hist_pos := -1                  # -1 = Entwurf
var _scroll := 0                     # Bild hoch/runter: so viele Zeilen zurück
var _blink_ms := 0
var _blink_on := true
var _open_scene := 0                 # Instanz-ID der Szene beim Öffnen
var _swallow_key := 0                # Taste, die die Zeile schloss – ihr Loslassen wird noch geschluckt
var _chat_feed: Array = []           # Anzeige Chat: {d: Zeile, ms, rows, w, indent}
var _console_log: Array = []         # Anzeige Konsole (überlebt Szenenwechsel), gleiche Form
var _hint_shown := false
var _net_ref: WeakRef = null         # Sitzung, deren chat_line verbunden ist
var _dock: WeakRef = null            # Kasten der Lobby
var _console: Node = null
var _drawn_banner_top := -1.0        # Nachtrag 2026-11-22: Durchsagen-Oberkante beim letzten Zeichnen (-1 = keine)
var _in_key := ""                    # Eingabe-Ausschnitt: gemerkt je Text/Caret/Breite
var _in_start := 0
var _plate := Rect2()                # E4a (2026-11-23): Platte des zuletzt gezeichneten Blocks (Leinwand der Ebene; leer = keine)
var _fs := FONT_SIZE                 # E4a: Schriftgröße des laufenden Zeichnens (angedockt ggf. kleiner)
var _dock_rows := 0                  # E4a: Zeilen, die der angedockte Kasten zuletzt zeigte (Bild hoch/runter)
var _keep_drawn: Array = []          # MENUE-MIX (2026-11-24): Freihalte-Flächen beim letzten ungedockten Zeichnen
var _keep_used := false              # MENUE-MIX: das letzte Zeichnen lief ungedockt gegen _keep_drawn
var _keep_check_ms := 0              # MENUE-MIX: nächste Nachfrage (ticks ms)


func _init() -> void:
	name = NODE_NAME
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_pending_id = 0
	_view = Control.new()
	_view.name = "ChatView"
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.focus_mode = Control.FOCUS_NONE
	_view.draw.connect(_draw_view)
	add_child(_view)
	set_process(false)   # an nur, solange die Zeile offen ist oder etwas ausblendet (_kick)
	var root := get_tree().root
	if not root.child_entered_tree.is_connected(_on_root_child):
		root.child_entered_tree.connect(_on_root_child)
	var net := root.get_node_or_null(NET_NODE)
	if net != null:
		_attach_session(net)
	_to_back.call_deferred()


func _exit_tree() -> void:
	_open = false
	typing = false


# ==============================================================================
#  STATISCH
# ==============================================================================

## Die Zeile /root/ChatLine – vorhanden zurück, sonst neu (verzögert eingehängt) und zurück
static func ensure(tree: SceneTree) -> Node:
	var found := find(tree)
	if found != null or tree == null or tree.root == null:
		return found
	var node: Node = new()
	_pending_id = node.get_instance_id()
	tree.root.add_child.call_deferred(node)
	return node


## /root/ChatLine (auch eine eben angelegte, noch nicht eingehängte) oder null
static func find(tree: SceneTree) -> Node:
	if tree == null or tree.root == null:
		return null
	var node := tree.root.get_node_or_null(NODE_NAME)
	if node != null and not node.is_queued_for_deletion():
		return node
	if _pending_id != 0:
		var pending: Object = instance_from_id(_pending_id)
		if pending is Node and not (pending as Node).is_queued_for_deletion():
			return pending as Node
		_pending_id = 0
	return null


## „P2 NAME“ – Absender einer Chatzeile; der Ersatzname „PLAYER 2“ wird nicht doppelt geschrieben
static func sender_text(line: Dictionary) -> String:
	var p := int(line["p"]) if typeof(line.get("p")) == TYPE_INT else 0
	var n := str(line.get("n", "")).strip_edges()
	var who := "P%d" % p
	if n != "" and n.to_upper() != "PLAYER %d" % p:
		who += " " + n
	return who


## Steuerzeichen raus (unter 32, 127, C1-Bereich, Zeilen-/Absatztrenner)
static func _clean(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var c := raw.unicode_at(i)
		if c >= 32 and c != 127 and (c < 0x80 or c > 0x9F) and c != 0x2028 and c != 0x2029:
			out += raw[i]
	return out


static func _alpha(age_ms: int) -> float:
	var after := int(FADE_AFTER * 1000.0)
	if age_ms < after:
		return 1.0
	return clampf(1.0 - float(age_ms - after) / (FADE_TIME * 1000.0), 0.0, 1.0)


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

func is_open() -> bool:
	return _open


## MENUE-MIX (2026-11-24), Bauplan menue_bau/PLAN.md 5: die Zeile öffnen wie mit Enter – Klick auf „ENTER · CONSOLE|CHAT“ im Fuß der
## Lobby. Dieselben Sperren wie Enter (_mode_now: Eingabefeld mit Fokus, Vorhang unten, Sitzung in HOSTING/JOINING, Menü ohne
## chat_allowed, Laden, Editor); schon offen oder gesperrt: nichts.
func open_line() -> void:
	if _open or not is_inside_tree():
		return
	var mode := _mode_now()
	if mode == MODE_OFF:
		return
	_open_line(mode)


## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Lage neu abfragen – mission_hud ruft das einmal, wenn der Endschirm steht. Nur neu zeichnen.
func relayout() -> void:
	if _view != null:
		_view.queue_redraw()


## E4a (2026-11-23), Vertrag e4 2 (4)/7.6: Fläche der Platte, die der ungedockte Block zuletzt bekam – global (Leinwand mit der Ebene);
## Rect2() = keine Platte (zu, nichts sichtbar, still oder in einem angedockten Kasten). Nur gelesen, nichts je Bild.
func plate_rect() -> Rect2:
	if _view == null or not _plate.has_area():
		return Rect2()
	return _view.get_global_transform_with_canvas() * _plate


## E4a (2026-11-23), Vertrag e4 2 (4): angedockte Konsole rollen – step > 0 zeigt ältere Einträge (Mausrad hoch), < 0 neuere. true =
## gerollt bzw. am Rand angekommen (die Lobby verbraucht das Ereignis), false = nichts angedockt (Ereignis bleibt frei).
func scroll_lines(step: int) -> bool:
	if not _dock_area().has_area():
		return false
	var feed := _feed_of(MODE_CONSOLE)
	var was := _scroll
	_scroll = clampi(_scroll + step * WHEEL_ENTRIES, 0, maxi(0, feed.size() - 1))
	if _scroll != was and _view != null:
		_view.queue_redraw()
	return true


## Lobby: eigener Kasten zeigt Verlauf und Eingabe – im Chat zeichnet die Zeile dann nichts. Meldet den Stand sofort (typing_changed).
func set_dock(box: Control) -> void:
	_dock = weakref(box) if box != null else null
	if _view != null:
		_view.queue_redraw()
	typing_changed.emit(_open, _text, _caret, _mode)


## Lobby geht (Seite weg, START): wieder selbst zeichnen – die letzten Zeilen frisch (Startfahrt, Laden)
func clear_dock(box: Control) -> void:
	if _dock == null:
		return
	var held: Variant = _dock.get_ref()
	if held != null and is_instance_valid(held) and held != box:
		return   # ein neuerer Kasten hat schon angedockt
	_dock = null
	var now := Time.get_ticks_msec()
	for i in range(maxi(0, _chat_feed.size() - SHOW_LINES), _chat_feed.size()):
		var e: Dictionary = _chat_feed[i]
		e["ms"] = now
	_kick()


## Lokale Zeile (Konsolenantwort, Hinweis, Grund von send_chat). kind "ok" | "err" | "info" | "echo". Im Chat als Systemzeile
## nur hier (s = 2), sonst in den Konsolenverlauf. Meldet local_line (die Lobby zeigt sie mit).
func add_local(text: String, kind := "info") -> void:
	var now := Time.get_ticks_msec()
	var line: Dictionary
	if _feed_mode() == MODE_CHAT:
		line = {"p": 0, "n": "", "t": text, "s": 2, "f": "", "k": kind}
		_push(_chat_feed, line, now)
	else:
		line = {"t": text, "k": kind}
		_push(_console_log, line, now)
	local_line.emit(line)


# ==============================================================================
#  EINGABE
# ==============================================================================

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null:
		return
	if not _open:
		var code := _code(key)
		if not key.pressed:
			# Loslassen der Taste, die die Zeile schloss (Enter/Esc) – sonst sähe es ein Knopf oder eine Seite
			if _swallow_key != 0 and code == _swallow_key:
				_swallow_key = 0
				get_viewport().set_input_as_handled()
			return
		if code == _swallow_key:
			_swallow_key = 0
		if key.echo or (code != KEY_ENTER and code != KEY_KP_ENTER):
			return
		if key.alt_pressed or key.ctrl_pressed or key.meta_pressed:
			return
		var mode := _mode_now()
		if mode == MODE_OFF:
			return   # Ereignis unberührt weiter (Briefing, Ladeschirm, LineEdit, Editor …)
		get_viewport().set_input_as_handled()
		_open_line(mode)
		return
	# Offen: jede Taste gehört der Zeile
	get_viewport().set_input_as_handled()
	if key.pressed:
		_key(key)


## Tastencode des Ereignisses (keycode; fehlt er, der physische – manche erzeugten Ereignisse tragen nur den)
static func _code(key: InputEventKey) -> int:
	return int(key.keycode) if key.keycode != KEY_NONE else int(key.physical_keycode)


func _key(key: InputEventKey) -> void:
	var code := _code(key)
	# AltGr = Strg+Alt (deutsche Tastatur: @ € { } [ ] \ ~ |) – dann zählt das Zeichen, nicht die Strg-Taste
	var ctrl := (key.ctrl_pressed or key.meta_pressed) and not key.alt_pressed
	match code:
		KEY_ENTER, KEY_KP_ENTER:
			if not key.echo:
				_swallow_key = code
				_submit()
			return
		KEY_ESCAPE:
			if not key.echo:
				_swallow_key = code
				_close()
			return
		KEY_BACKSPACE:
			if _caret > 0:
				var from := _word_left() if ctrl else _caret - 1
				_text = _text.substr(0, from) + _text.substr(_caret)
				_caret = from
		KEY_DELETE:
			if _caret < _text.length():
				var to := _word_right() if ctrl else _caret + 1
				_text = _text.substr(0, _caret) + _text.substr(to)
		KEY_LEFT:
			_caret = _word_left() if ctrl else maxi(0, _caret - 1)
		KEY_RIGHT:
			_caret = _word_right() if ctrl else mini(_text.length(), _caret + 1)
		KEY_HOME:
			_caret = 0
		KEY_END:
			_caret = _text.length()
		KEY_UP:
			_history(-1)
		KEY_DOWN:
			_history(1)
		KEY_PAGEUP:
			_page(1)
		KEY_PAGEDOWN:
			_page(-1)
		KEY_TAB:
			_complete()
		_:
			if ctrl and code == KEY_V:
				_insert(_clip_text())
			elif key.unicode >= 32 and key.unicode != 127:
				_insert(_clean(char(key.unicode)))
			else:
				return
	_changed()


func _insert(piece: String) -> void:
	var room := MAX_LEN - _text.length()
	if room <= 0 or piece == "":
		return
	piece = piece.substr(0, room)
	_text = _text.substr(0, _caret) + piece + _text.substr(_caret)
	_caret += piece.length()


## Strg+V: erste Zeile der Zwischenablage, ohne Steuerzeichen
func _clip_text() -> String:
	var raw := DisplayServer.clipboard_get()
	if raw == "":
		return ""
	var first := raw.replace("\r", "\n").split("\n", true, 1)[0]
	return _clean(first)


func _word_left() -> int:
	var i := _caret
	while i > 0 and _text[i - 1] == " ":
		i -= 1
	while i > 0 and _text[i - 1] != " ":
		i -= 1
	return i


func _word_right() -> int:
	var i := _caret
	var n := _text.length()
	while i < n and _text[i] == " ":
		i += 1
	while i < n and _text[i] != " ":
		i += 1
	return i


## Pfeil hoch/runter: eigene letzte Zeilen dieses Modus; der Entwurf bleibt erhalten
func _history(step: int) -> void:
	var list: Array = _hist.get(_mode, [])
	if list.is_empty():
		return
	if step < 0:
		if _hist_pos == -1:
			_draft = _text
			_hist_pos = list.size() - 1
		elif _hist_pos > 0:
			_hist_pos -= 1
		else:
			return
	else:
		if _hist_pos == -1:
			return
		_hist_pos += 1
		if _hist_pos >= list.size():
			_hist_pos = -1
			_text = _draft
			_caret = _text.length()
			return
	_text = str(list[_hist_pos])
	_caret = _text.length()


func _remember(mode: int, text: String) -> void:
	var list: Array = _hist.get(mode, [])
	if list.is_empty() or str(list[-1]) != text:
		list.append(text)
	while list.size() > HISTORY_MAX:
		list.pop_front()
	_hist[mode] = list


## Bild hoch/runter: angedockt den Kasten der Lobby rollen, sonst den eigenen Verlauf
func _page(step: int) -> void:
	if _quiet():
		var box: Variant = _dock.get_ref() if _dock != null else null
		if box != null and is_instance_valid(box):
			var lines := (box as Node).find_child("ChatLines", true, false) as RichTextLabel
			if lines != null:
				var bar := lines.get_v_scroll_bar()
				bar.value = bar.value - float(step) * bar.page * 0.8
		return
	var feed := _feed_of(_mode)
	if _mode == MODE_CONSOLE and _dock_area().has_area():
		# E4a (2026-11-23): angedockte Konsole – halbe Kastenhöhe je Druck, bis zum ältesten Eintrag
		_scroll = clampi(_scroll + step * maxi(1, int(_dock_rows * 0.5)), 0, maxi(0, feed.size() - 1))
		return
	var limit := CONSOLE_LINES if _mode == MODE_CONSOLE else SHOW_LINES
	_scroll = clampi(_scroll + step * maxi(1, int(limit * 0.5)), 0, maxi(0, feed.size() - limit))


## Tab in der Konsole: Befehl/Waffe/Rolle ergänzen (console.complete, falls vorhanden)
func _complete() -> void:
	if _mode != MODE_CONSOLE:
		return
	var console := _console_node()
	if console == null or not console.has_method("complete"):
		return
	var done := _clean(str(console.call("complete", _text))).substr(0, MAX_LEN)
	if done != "" and done != _text:
		_text = done
		_caret = _text.length()


# ==============================================================================
#  ÖFFNEN, SENDEN, SCHLIESSEN
# ==============================================================================

## Was Enter jetzt öffnete: MODE_CHAT, MODE_CONSOLE oder MODE_OFF (Vertrag A4). Läuft auch je Bild, solange die Zeile offen ist –
## ändert sich das Ergebnis (Sitzung weg, Vorhang fällt, Menü wählt, Klick in ein Eingabefeld), schließt sie.
## PARTEIEN + GEFUEHL (E2) (2026-11-23): eine lokale Sitzung (VS PC) liefert _session_state -1 – wie ohne Sitzung (Konsole)
func _mode_now() -> int:
	var viewport := get_viewport()
	var focus: Control = viewport.gui_get_focus_owner() if viewport != null else null
	if focus is LineEdit or focus is TextEdit:
		return MODE_OFF
	if _curtain_down():
		return MODE_OFF
	var st := _session_state()
	if st >= ST_LOBBY:
		return MODE_CHAT
	if st > 0:
		return MODE_OFF   # HOSTING/JOINING
	match _context():
		CTX_GAME:
			return MODE_CONSOLE
		CTX_MENU:
			return MODE_CONSOLE if _menu_allows() else MODE_OFF
	return MODE_OFF


func _open_line(mode: int) -> void:
	_open = true
	_mode = mode
	_text = ""
	_caret = 0
	_draft = ""
	_hist_pos = -1
	_scroll = 0
	_open_scene = _scene_id()
	typing = true
	if mode == MODE_CONSOLE and not _hint_shown:
		_hint_shown = true
		add_local(TXT_HINT, "info")
	set_process(true)
	_changed()


## Nach jeder Änderung: Strich sichtbar, Lobby benachrichtigen, neu zeichnen
func _changed() -> void:
	_blink_ms = Time.get_ticks_msec()
	_blink_on = true
	typing_changed.emit(_open, _text, _caret, _mode)
	if _view != null:
		_view.queue_redraw()


## Zu (Entwurf verworfen). typing fällt sofort.
func _close() -> void:
	if not _open:
		return
	_open = false
	typing = false
	_text = ""
	_caret = 0
	_draft = ""
	_hist_pos = -1
	_scroll = 0
	typing_changed.emit(false, "", 0, _mode)
	_kick()


## Enter: Chat an die Sitzung (die eigene Zeile erscheint erst, wenn sie vom Host zurückkommt – eine Reihenfolge für alle) bzw.
## Befehl an die Konsole. Leer = nur schließen.
func _submit() -> void:
	var text := _clean(_text).strip_edges()
	var mode := _mode
	_close()
	if text == "":
		return
	_remember(mode, text)
	if mode == MODE_CHAT:
		var net := _session()
		if net == null or not net.has_method("send_chat"):
			add_local(TXT_NOT_CONNECTED, "err")
			return
		var why := str(net.call("send_chat", text))
		if why != "":
			add_local(why, "err")
		return
	_run_console(text)


func _run_console(text: String) -> void:
	add_local("> " + text, "echo")
	var ctx := _context()
	if ctx != CTX_MENU and ctx != CTX_GAME:
		add_local(TXT_NOT_NOW, "err")
		return
	var console := _console_node()
	if console == null:
		add_local(TXT_OFFLINE, "err")
		return
	var out: Variant = console.call("run", text, ctx, get_tree().current_scene)
	if not (out is Array):
		add_local(TXT_FAILED, "err")   # Laufzeitfehler im Befehl (steht im Log)
		return
	for item: Variant in (out as Array):
		if item is Dictionary:
			add_local(str((item as Dictionary).get("t", "")), str((item as Dictionary).get("k", "info")))
		elif item is String:
			add_local(item, "info")


## Die Konsole (Kind „CheatConsole“), beim ersten Gebrauch per load() angelegt; null = fehlt oder lässt sich nicht laden. Ein
## Fehlschlag wird nicht gemerkt – die Datei kann später kommen.
func _console_node() -> Node:
	if _console != null and is_instance_valid(_console) and not _console.is_queued_for_deletion():
		return _console
	_console = null
	if not ResourceLoader.exists(CONSOLE_PATH):
		return null
	var script: Variant = load(CONSOLE_PATH)
	if not (script is Script) or not (script as Script).can_instantiate():
		return null
	var made: Variant = (script as Script).new()
	if not (made is Node):
		if made is Object and not (made is RefCounted):
			(made as Object).free()
		return null
	var node := made as Node
	if not node.has_method("run"):
		node.free()
		return null
	node.name = "CheatConsole"
	add_child(node)
	_console = node
	return node


# ==============================================================================
#  LAGE (Sitzung, Kontext, Menü, Vorhang)
# ==============================================================================

func _session() -> Node:
	if not is_inside_tree():
		return null
	var net := get_tree().root.get_node_or_null(NET_NODE)
	if net == null or net.is_queued_for_deletion():
		return null
	return net


## Zustand der Sitzung; -1 = keine. PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 4.4: eine LOKALE Sitzung
## (VS PC, Feld local == true am Sitzungsknoten) gilt wie keine – vor jeder Prüfung st >= ST_LOBBY: _mode_now gibt im Spiel und im
## Menü (nach _menu_allows, die VS-PC-Lobby erlaubt sie) die KONSOLE, _feed_mode/_quiet zeigen den Konsolenverlauf (sonst landete
## die Antwort nach _close als Chat-Systemzeile und bliebe in der Lobby still)
func _session_state() -> int:
	var net := _session()
	if net == null:
		return -1
	if net.get("local") == true:
		return -1
	var st: Variant = net.get("state")
	return int(st) if typeof(st) == TYPE_INT else -1


## Kontext für die Konsole: NONE (Editor u. a.), MENU (main.menu_open), LOADING (Stadtbau, Aufdecken), GAME (main._world_ready)
func _context() -> int:
	if not is_inside_tree():
		return CTX_NONE
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("net_session"):
		return CTX_NONE
	if scene.get("_world_ready") == true:
		# Aufdecken läuft noch (Verbindungsschirm steht, Enter springt dort ans Ende – wie bisher)
		var intro: Variant = scene.get("_intro")
		if intro != null and is_instance_valid(intro):
			return CTX_LOADING
		return CTX_GAME
	if scene.get("menu_open") == true:
		return CTX_MENU
	return CTX_LOADING


## Hauptmenü erlaubt die Zeile (main_menu.chat_allowed: nicht im Briefing, nicht während der Startfahrt, nicht nach der Wahl)
func _menu_allows() -> bool:
	var scene := get_tree().current_scene
	var menu: Node = scene.get_node_or_null(MENU_NODE) if scene != null else null
	if menu == null or menu.is_queued_for_deletion():
		return false
	return not menu.has_method("chat_allowed") or menu.call("chat_allowed") == true


## Vorhang fällt oder deckt (transition_curtain.is_down: Knoten da und hebt sich nicht) – er schluckte die Taste sonst selbst
func _curtain_down() -> bool:
	var curtain := get_tree().root.get_node_or_null(CURTAIN_NODE) if is_inside_tree() else null
	return curtain != null and not curtain.is_queued_for_deletion() and curtain.get("_lifting") == false


func _scene_id() -> int:
	var scene := get_tree().current_scene if is_inside_tree() else null
	return scene.get_instance_id() if scene != null else 0


## Welcher Verlauf gerade gilt: offen der Modus der Zeile, sonst Chat bei aktiver Sitzung, sonst Konsole
func _feed_mode() -> int:
	if _open:
		return _mode
	return MODE_CHAT if _session_state() >= ST_LOBBY else MODE_CONSOLE


func _feed_of(mode: int) -> Array:
	return _chat_feed if mode == MODE_CHAT else _console_log


## Zeichnet die Zeile gerade nichts? Im Chat, wenn eine Seite ihren Kasten angedockt hat. MENUE-MIX (2026-11-24): die Lobby-Ausnahme
## („Sitzung in der Lobby, Seite noch nicht da – die Lobby liest den Verlauf beim Aufbau“) ist weg – die neue Lobby hat keinen
## Chatkasten mehr, der Chat steht dort ungedockt über dem Fuß (Zeilen blenden nach FADE_AFTER aus).
func _quiet() -> bool:
	if _feed_mode() != MODE_CHAT:
		return false
	if _dock != null:
		var box: Variant = _dock.get_ref()
		if box != null and is_instance_valid(box) and (box as Control).is_visible_in_tree():
			return true
	return false


# ==============================================================================
#  SITZUNG (Chat)
# ==============================================================================

func _on_root_child(node: Node) -> void:
	if node == self:
		return
	if String(node.name) == NET_NODE:
		_attach_session(node)
	if _open and node == get_tree().current_scene:
		_close()   # Szenenwechsel: Entwurf verworfen
	_to_back.call_deferred()


## Immer letztes Kind von /root: _input kommt dann vor allen anderen (umgekehrte Baumreihenfolge) und vor der GUI
func _to_back() -> void:
	var parent := get_parent()
	if parent != null and is_inside_tree() and parent.get_child(-1) != self:
		parent.move_child(self, -1)


## Neue Sitzung: chat_line verbinden, Anzeige frisch aus ihrem Verlauf (die letzten Zeilen mit voller Ausblendzeit)
func _attach_session(net: Node) -> void:
	if net == null or net.is_queued_for_deletion():
		return
	if _net_ref != null and _net_ref.get_ref() == net:
		return
	_net_ref = weakref(net)
	_chat_feed.clear()
	if net.has_signal("chat_line") and not net.is_connected("chat_line", _on_net_chat):
		net.connect("chat_line", _on_net_chat)
	var past: Variant = net.get("chat_log")
	if past is Array:
		var lines: Array = past
		var now := Time.get_ticks_msec()
		for i in range(maxi(0, lines.size() - SHOW_LINES), lines.size()):
			if lines[i] is Dictionary:
				_push(_chat_feed, lines[i], now)


func _on_net_chat(line: Dictionary) -> void:
	_push(_chat_feed, line, Time.get_ticks_msec())


func _push(feed: Array, line: Dictionary, now: int) -> void:
	feed.append({"d": line, "ms": now, "rows": PackedStringArray(), "w": -1.0, "indent": 0.0})
	while feed.size() > FEED_MAX:
		feed.pop_front()
	_kick()


## Neu zeichnen; Ausblenden über _process – nur, wenn die Zeile selbst zeichnet
func _kick() -> void:
	if _view != null:
		_view.queue_redraw()
	if _open or not _quiet():
		set_process(true)


# ==============================================================================
#  JE BILD (nur offen oder beim Ausblenden)
# ==============================================================================

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _open:
		if _scene_id() != _open_scene or _mode_now() != _mode:
			_close()
			return
		var on := int(float(now - _blink_ms) / float(BLINK_MS)) % 2 == 0
		if on != _blink_on:
			_blink_on = on
			if not _quiet():
				_view.queue_redraw()
		elif _banner_moved() and not _quiet():
			_view.queue_redraw()
		return
	if _quiet():
		set_process(false)
		return
	var feed := _feed_of(_feed_mode())
	var after := int(FADE_AFTER * 1000.0)
	var total := int((FADE_AFTER + FADE_TIME) * 1000.0)
	var alive := false
	var fading := false
	var i := feed.size() - 1
	var seen := 0
	while i >= 0 and seen < SHOW_LINES:
		var age := now - int((feed[i] as Dictionary)["ms"])
		if age >= total:
			break
		alive = true
		if age >= after:
			fading = true
		i -= 1
		seen += 1
	if not alive:
		set_process(false)
		_view.queue_redraw()
	elif fading or _banner_moved() or _keep_moved(now):
		_view.queue_redraw()


## MENUE-MIX (2026-11-24): Haben sich die Freihalte-Flächen seit dem letzten ungedockten Zeichnen geändert (Seite gewechselt, Ebene auf/zu,
## Lobby fertig aufgebaut)? Höchstens alle KEEP_CHECK_MS gefragt und nur, solange stehende Zeilen _process brauchen – dann neu platzieren.
func _keep_moved(now: int) -> bool:
	if not _keep_used or now < _keep_check_ms:
		return false
	_keep_check_ms = now + KEEP_CHECK_MS
	return _keep_out_rects() != _keep_drawn


# ==============================================================================
#  ZEICHNEN (ChatView)
# ==============================================================================

func _draw_view() -> void:
	_plate = Rect2()   # E4a (2026-11-23): neu bei jedem Zeichnen – zu/still/angedockt bleibt sie leer
	_keep_used = false   # MENUE-MIX (2026-11-24): erst der ungedockte Zweig setzt es wieder
	if _quiet():
		return
	var now := Time.get_ticks_msec()
	var mode := _feed_mode()
	# VS PC 1.0 (E3) (2026-11-23), Vertrag e3 11 (b); E4a (2026-11-23), Vertrag e4 2 (4): Konsole mit angedocktem Kasten (VS-PC-Lobby,
	# ConsoleBox) – Verlauf und Eingabe stehen IN dem Kasten (_dock_area), der ganze Verlauf ohne Ausblenden, rollbar; angedockt wird ab
	# DOCK_MIN_ROWS Zeilen (_dock_fits), sonst läuft der Block wie ungedockt über _place mit eigener Platte
	var dock_area := _dock_area()
	if dock_area.has_area() and not _dock_fits(dock_area):
		dock_area = Rect2()
	var docked := dock_area.has_area()
	var shown := _visible_entries(now, mode, docked)
	if shown.is_empty() and not _open:
		return
	var font := _view.get_theme_default_font()
	var area := _view.size
	_fs = FONT_SIZE
	var left := _left_edge()
	var width := minf(minf(WIDTH_MAX, area.x * WIDTH_SHARE), area.x - left - MARGIN)
	if width < WIDTH_MIN:
		left = MARGIN
		width = maxf(WIDTH_MIN, area.x - MARGIN * 2.0)
	# Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Steht ein Endschirm (main.mission_hud.end_rect, Spalte samt Platte), ragt der Block
	# nicht hinein: Er weicht nach links aus (rechte Kante samt Platte END_GAP vor der Spalte); wäre er dafür schmaler als WIDTH_MIN,
	# beginnen die Zeilen erst unter der Spalte. Abgefragt nur beim Zeichnen.
	# VS PC 1.0 (E3) (2026-11-23), Vertrag e3 11 (b): allgemein – Freihalte-Flächen der Seite bzw. Szene (keep_out: Zieltafel wie zuletzt
	# gezeichnet, Endschirm-Spalte, BOT REPORT; Lobby: Platzblock, E4a: dazu OPTIONS und MORE) – schneidet der Block eine, wird er davor
	# schmaler (Regel E1), rückt rechts daneben (≥ WIDTH_MIN) oder begrenzt die Zeilen auf den freien Streifen darüber.
	var top_limit := area.y * TOP_SHARE
	var bottom := area.y - BOTTOM_GAP
	if docked:
		_fs = _dock_font(dock_area)
		left = dock_area.position.x + PLATE_PAD * 2.0
		width = maxf(WIDTH_MIN * 0.5, dock_area.size.x - PLATE_PAD * 4.0)
		top_limit = dock_area.position.y + PLATE_PAD
		bottom = dock_area.end.y - PLATE_PAD
		_drawn_banner_top = -1.0
	else:
		_keep_drawn = _keep_out_rects()
		_keep_used = true
		var placed := _place(_keep_drawn, left, width, top_limit, bottom, area)
		left = float(placed[0])
		width = float(placed[1])
		top_limit = float(placed[2])
		bottom = float(placed[3])
		# Nachtrag 2026-11-22 (Test-Befund): Missions-Durchsagen (Untertitel unten in der Mitte) überdeckten die untersten
		# Zeilen – solange eine steht, rückt der ganze Block samt Eingabeplatte über sie.
		_drawn_banner_top = _banner_top()
		if _drawn_banner_top > 0.0:
			bottom = minf(bottom, _drawn_banner_top - BANNER_GAP)
	var input_bottom := bottom
	if _open:
		bottom -= INPUT_H + INPUT_GAP
	# Zeilen (umbrochen, gemerkt je Breite und Schrift) – älteste oben, neueste unten
	var rows: Array = []   # [[x, text, color] …], alpha
	for pair: Array in shown:
		var e: Dictionary = pair[0]
		var alpha: float = pair[1]
		var style := _style(e["d"])
		_layout(e, font, width, style)
		var wrapped: PackedStringArray = e["rows"]
		for r in wrapped.size():
			var segs: Array = []
			if r == 0 and str(style[0]) != "":
				segs.append([left, style[0], style[1]])
				segs.append([left + float(e["indent"]), wrapped[r], style[3]])
			else:
				segs.append([left, wrapped[r], style[3]])
			rows.append([segs, alpha])
	var row_h := float(_fs) + ROW_GAP
	var max_rows := maxi(1, int(floor((bottom - top_limit) / row_h)))
	if docked:
		_dock_rows = max_rows
	if rows.size() > max_rows:
		rows = rows.slice(rows.size() - max_rows)
		if docked:
			rows[0] = [[[left, TXT_MORE, COL_SYSTEM]], 1.0]   # E4a: ältere Zeilen liegen darüber (Mausrad / Bild hoch)
	# E4a (2026-11-23), Vertrag e4 2 (4): ungedockt IMMER eine Platte hinter dem Block (Zeilen, offen bis unter die Eingabe), so breit wie
	# der längste Text (offen: die ganze Blockbreite), Deckkraft wie die hellste Zeile – sie blendet mit aus
	if not docked and (not rows.is_empty() or _open):
		var top := (bottom - rows.size() * row_h - PLATE_PAD) if not rows.is_empty() else input_bottom - INPUT_H
		var right := left + width
		var lit := 1.0 if _open else 0.0
		if not _open:
			var reach := left
			for row: Array in rows:
				lit = maxf(lit, float(row[1]))
				for seg: Array in (row[0] as Array):
					reach = maxf(reach, float(seg[0]) + _text_w(font, str(seg[1])))
			right = minf(right, reach)
		var plate := Rect2(left - PLATE_PAD, top, right - left + PLATE_PAD * 2.0, (input_bottom if _open else bottom) - top)
		if lit > 0.0 and plate.has_area():
			_view.draw_rect(plate, Color(COL_PLATE, COL_PLATE.a * lit))
			_view.draw_rect(plate, Color(COL_FRAME, COL_FRAME.a * lit), false, 1.0)
			_plate = plate
	if _open:
		_draw_input(font, left, width, input_bottom)
	if rows.is_empty():
		return
	var y := bottom - PLATE_PAD * 0.5 - font.get_descent(_fs) - (rows.size() - 1) * row_h
	for row: Array in rows:
		var alpha: float = row[1]
		for seg: Array in (row[0] as Array):
			_text_out(font, Vector2(float(seg[0]), y), str(seg[1]), seg[2], alpha)
		y += row_h


## Eingabezeile: Platte, Vorsatz SAY ▸ / CONSOLE ▸, Text (Ausschnitt um den Strich), blinkender Strich
func _draw_input(font: Font, left: float, width: float, bottom: float) -> void:
	var plate := Rect2(left - PLATE_PAD, bottom - INPUT_H, width + PLATE_PAD * 2.0, INPUT_H)
	_view.draw_rect(plate, COL_PLATE)
	_view.draw_rect(plate, Color(COL_CYAN, 0.55), false, 1.0)
	var ascent := font.get_ascent(_fs)
	var base := plate.position.y + (INPUT_H - (ascent + font.get_descent(_fs))) * 0.5 + ascent
	var prompt := TXT_CONSOLE if _mode == MODE_CONSOLE else TXT_SAY
	_text_out(font, Vector2(left, base), prompt, COL_CYAN, 1.0)
	var x := left + _text_w(font, prompt)
	var room := maxf(20.0, left + width - x)
	var start := _input_start(font, room)
	var shown := _text.substr(start)
	_view.draw_string_outline(font, Vector2(x, base), shown, HORIZONTAL_ALIGNMENT_LEFT, room, _fs, _outline(), COL_SHADE)
	_view.draw_string(font, Vector2(x, base), shown, HORIZONTAL_ALIGNMENT_LEFT, room, _fs, COL_TEXT)
	if _blink_on:
		var cx := x + _text_w(font, _text.substr(start, _caret - start))
		_view.draw_rect(Rect2(cx, base - ascent + 1.0, 2.0, ascent + 2.0), COL_CYAN)


## Erstes sichtbares Zeichen der Eingabe, damit der Strich im Feld bleibt (gemerkt je Text, Caret, Breite)
func _input_start(font: Font, room: float) -> int:
	var cache := "%d|%d|%d|%d|%d" % [_text.hash(), _text.length(), _caret, int(room), _fs]   # E4a: dazu die Schrift
	if cache == _in_key:
		return _in_start
	_in_key = cache
	var fit := room - 4.0
	var start := 0
	while start < _caret and _text_w(font, _text.substr(start, _caret - start)) > fit:
		start += 1
	_in_start = start
	return start


## Sichtbare Einträge [Eintrag, Alpha]: zu nur junge (10 s voll, 1 s aus), offen die letzten 8 bzw. 14 voll (Bild hoch/runter).
## E4a (2026-11-23), Vertrag e4 2 (4): angedockt (Konsole im Kasten der VS-PC-Lobby) der GANZE Verlauf bis _scroll Einträge vor dem
## neuesten, ohne Ausblenden – _draw_view kürzt auf die Kastenhöhe („▲ MORE“)
func _visible_entries(now: int, mode: int, docked := false) -> Array:
	var feed := _feed_of(mode)
	if docked:
		var docked_out: Array = []
		var last := feed.size() - 1 - clampi(_scroll, 0, maxi(0, feed.size() - 1))
		for k in range(0, last + 1):
			docked_out.append([feed[k], 1.0])
		return docked_out
	var limit := CONSOLE_LINES if (_open and mode == MODE_CONSOLE) else SHOW_LINES
	var out: Array = []
	var i := feed.size() - 1 - (_scroll if _open else 0)
	while i >= 0 and out.size() < limit:
		var e: Dictionary = feed[i]
		var alpha := 1.0 if _open else _alpha(now - int(e["ms"]))
		if alpha <= 0.0:
			break
		out.push_front([e, alpha])
		i -= 1
	return out


## [Vorsatz, Vorsatzfarbe, Text, Textfarbe] einer Zeile: Chat „P2 NAME: “ in Fraktionsfarbe + Text hell; System Cyan gedimmt;
## Konsole Echo grau, ok grün, err orange, info hell
func _style(d: Dictionary) -> Array:
	var text := str(d.get("t", ""))
	if not d.has("s"):
		var col := COL_TEXT
		match str(d.get("k", "info")):
			"echo":
				col = COL_ECHO
			"ok":
				col = COL_OK
			"err":
				col = COL_ERR
		return ["", col, text, col]
	var s := int(d["s"]) if typeof(d.get("s")) == TYPE_INT else 1
	if s != 0:
		return ["", COL_SYSTEM, text, COL_SYSTEM]
	return [sender_text(d) + ": ", PlayerFaction.color(str(d.get("f", ""))), text, COL_TEXT]


## Umbruch eines Eintrags für diese Breite (erste Zeile um den Vorsatz kürzer) – nur bei neuer Breite neu
func _layout(e: Dictionary, font: Font, width: float, style: Array) -> void:
	if is_equal_approx(float(e.get("w", -1.0)), width) and int(e.get("fs", FONT_SIZE)) == _fs:
		return
	e["fs"] = _fs   # E4a (2026-11-23): Umbruch auch je Schriftgröße (angedockt ggf. kleiner)
	var prefix := str(style[0])
	var indent := _text_w(font, prefix) if prefix != "" else 0.0
	e["indent"] = indent
	e["rows"] = _wrap(font, str(style[2]), width, indent)
	e["w"] = width


## An Leerzeichen umbrechen, überlange Wörter hart teilen
func _wrap(font: Font, text: String, width: float, indent: float) -> PackedStringArray:
	var rows := PackedStringArray()
	var row := ""
	var limit := maxf(40.0, width - indent)
	for word: String in text.split(" ", false):
		var piece := word
		while piece != "":
			var candidate := piece if row == "" else row + " " + piece
			if _text_w(font, candidate) <= limit:
				row = candidate
				piece = ""
			elif row != "":
				rows.append(row)
				row = ""
				limit = maxf(40.0, width)
			else:
				var n := 1
				while n < piece.length() and _text_w(font, piece.substr(0, n + 1)) <= limit:
					n += 1
				rows.append(piece.substr(0, n))
				piece = piece.substr(n)
				limit = maxf(40.0, width)
	if row != "" or rows.is_empty():
		rows.append(row)
	return rows


## Linke Kante: rechts neben der Minikarte (main.hud.minimap, unten links verankert), sonst MARGIN
func _left_edge() -> float:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene == null or not scene.has_method("net_session"):
		return MARGIN
	var hud: Variant = scene.get("hud")
	if hud == null or not is_instance_valid(hud):
		return MARGIN
	var map: Variant = (hud as Object).get("minimap")
	if map == null or not is_instance_valid(map) or not (map is Control):
		return MARGIN
	var control := map as Control
	if not control.is_visible_in_tree():
		return MARGIN
	return control.offset_right + MAP_GAP


## Nachtrag 2026-11-22: Oberkante der Missions-Durchsagen (main.mission_hud.banner_top) oder -1 – nur im Spiel (main)
func _banner_top() -> float:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene == null or not scene.has_method("net_session"):
		return -1.0
	var hud: Variant = scene.get("mission_hud")
	if hud == null or not is_instance_valid(hud) or not (hud as Object).has_method("banner_top"):
		return -1.0
	return float((hud as Object).call("banner_top"))


## Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Fläche der stehenden Endschirm-Spalte (main.mission_hud.end_rect) oder Rect2() – nur im
## Spiel (main), nur beim Zeichnen gefragt
func _end_rect() -> Rect2:
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene == null or not scene.has_method("net_session"):
		return Rect2()
	var hud: Variant = scene.get("mission_hud")
	if hud == null or not is_instance_valid(hud) or not (hud as Object).has_method("end_rect"):
		return Rect2()
	var rect: Variant = (hud as Object).call("end_rect")
	return rect if rect is Rect2 else Rect2()


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23): FREIHALTE-FLÄCHEN UND KONSOLEN-KASTEN (Vertrag scratchpad e3/VERTRAG.md 11 (b))
# ==============================================================================
## Nur beim Zeichnen gefragt (kein Code je Bild): im Spiel main.mission_hud.keep_out() (Zieltafel, Endschirm-Spalte, BOT REPORT),
## im Menü MainMenu.keep_out() (reicht an die gezeigte Seite weiter, net_lobby: Platzblock samt Zusammenfassung). Fehlt keep_out
## (alter Stand), gilt wie in E1 nur die Endschirm-Spalte. Alle Flächen in Leinwand-Einheiten dieser Ebene.
func _keep_out_rects() -> Array:
	var out: Array = []
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene == null or not scene.has_method("net_session"):
		return out
	var asked := false
	var hud: Variant = scene.get("mission_hud")
	if hud != null and is_instance_valid(hud) and (hud as Object).has_method("keep_out"):
		asked = true
		_take_rects((hud as Object).call("keep_out"), out)
	var menu: Node = scene.get_node_or_null(MENU_NODE)
	if menu != null and not menu.is_queued_for_deletion() and menu.has_method("keep_out"):
		_take_rects(menu.call("keep_out"), out)
	if not asked:
		var end_box := _end_rect()
		if end_box.has_area():
			out.append(end_box)
	return out


static func _take_rects(got: Variant, out: Array) -> void:
	if not (got is Array):
		return
	for r: Variant in (got as Array):
		if r is Rect2 and (r as Rect2).has_area():
			out.append(r)


## Lage des Blocks gegen die Flächen: [left, width, top_limit, bottom]. 1) frei → unverändert; 2) schmaler bis vor die erste
## geschnittene Fläche (≥ WIDTH_MIN, Regel E1); 3) rechts neben eine Fläche (≥ WIDTH_MIN, bis MARGIN vor den rechten Rand); 4) sonst
## die Zeilen nur im freien Streifen darüber (Fläche in der unteren Hälfte) bzw. darunter (Fläche oben)
func _place(rects: Array, left: float, width: float, top_limit: float, bottom: float, area: Vector2) -> Array:
	var hit := _blocked(rects, left, width, top_limit, bottom)
	if hit < 0:
		return [left, width, top_limit, bottom]
	var first: Rect2 = rects[hit]
	var room := first.position.x - END_GAP - PLATE_PAD - left
	if room >= WIDTH_MIN and _blocked(rects, left, room, top_limit, bottom) < 0:
		return [left, room, top_limit, bottom]
	var order := rects.duplicate()
	order.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.end.x < b.end.x)
	for r: Rect2 in order:
		var l2 := r.end.x + END_GAP + PLATE_PAD
		var w2 := minf(width, area.x - MARGIN - l2)
		if w2 >= WIDTH_MIN and _blocked(rects, l2, w2, top_limit, bottom) < 0:
			return [l2, w2, top_limit, bottom]
	var t := top_limit
	var b := bottom
	for r: Rect2 in rects:
		if r.position.x >= left + width + PLATE_PAD or r.end.x <= left - PLATE_PAD:
			continue
		if r.get_center().y >= (top_limit + bottom) * 0.5:
			b = minf(b, r.position.y - END_GAP)
		else:
			t = maxf(t, r.end.y + END_GAP)
	var row_h := float(_fs) + ROW_GAP
	if b - t < row_h * 2.0 + INPUT_H:
		b = t + row_h * 2.0 + INPUT_H   # nie ganz ohne Zeile – lieber knapp über einer Fläche als gar nicht zu sehen
	return [left, width, t, b]


## Index der ersten Fläche, die der Block (samt Platte und END_GAP rechts) über die ganze Höhe top..bottom schneidet; -1 = frei
func _blocked(rects: Array, l: float, w: float, t: float, b: float) -> int:
	var blk := Rect2(l - PLATE_PAD, t, w + PLATE_PAD * 2.0 + END_GAP, maxf(b - t, 1.0))
	for i in rects.size():
		var r: Rect2 = rects[i]
		if blk.intersects(r):
			return i
	return -1


## Angedockter Kasten, in dem die KONSOLE zeichnet (VS-PC-Lobby: net_lobby ConsoleBox über set_dock) – nur außerhalb des Chats
## (im Chat zeichnet der Kasten der Lobby selbst, _quiet). Rect2() = keiner.
func _dock_area() -> Rect2:
	if _dock == null or _feed_mode() == MODE_CHAT:
		return Rect2()
	var box: Variant = _dock.get_ref()
	if box == null or not is_instance_valid(box) or not (box is Control) or not (box as Control).is_visible_in_tree():
		return Rect2()
	var c := box as Control
	var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
	return r if r.size.x >= WIDTH_MIN * 0.5 and r.size.y >= INPUT_H + FONT_SIZE else Rect2()


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K15 (Befund E3: der Konsolenkasten der VS-PC-Lobby zeigte von help nur 3 Zeilen) – E4a
## (2026-11-23), Vertrag e4 2 (4): der Kasten rollt jetzt und zeigt „▲ MORE“ – angedockt wird, sobald er bei der kleinsten Schrift
## (DOCK_FONT_MIN) DOCK_MIN_ROWS Zeilen fasst (offen: unter der Eingabe). Nur beim Zeichnen gefragt.
func _dock_fits(dock_area: Rect2) -> bool:
	var room := dock_area.size.y - PLATE_PAD * 2.0 - ((INPUT_H + INPUT_GAP) if _open else 0.0)
	return floori(room / (float(DOCK_FONT_MIN) + ROW_GAP)) >= DOCK_MIN_ROWS


## E4a (2026-11-23): Schrift im angedockten Kasten – so groß, dass DOCK_ROWS Zeilen in den GESCHLOSSENEN Kasten passen (offen bleibt sie
## gleich, die Eingabe nimmt dann Zeilen weg), zwischen DOCK_FONT_MIN und FONT_SIZE
func _dock_font(dock_area: Rect2) -> int:
	var per_row := floori((dock_area.size.y - PLATE_PAD * 2.0) / float(DOCK_ROWS))
	return clampi(per_row - int(ROW_GAP), DOCK_FONT_MIN, FONT_SIZE)


## E4a (2026-11-23): Umriss zur Schrift (die kleine Kastenschrift mit dünnerem Rand)
func _outline() -> int:
	return OUTLINE if _fs >= FONT_SIZE else OUTLINE_SMALL


## Hat sich die Durchsagen-Oberkante seit dem letzten Zeichnen bewegt? (dann neu zeichnen, damit der Block mitrückt)
func _banner_moved() -> bool:
	return absf(_banner_top() - _drawn_banner_top) > 0.5


func _text_out(font: Font, at: Vector2, text: String, color: Color, alpha: float) -> void:
	_view.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, _outline(),
		Color(COL_SHADE, COL_SHADE.a * alpha))
	_view.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs, Color(color, color.a * alpha))


func _text_w(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
