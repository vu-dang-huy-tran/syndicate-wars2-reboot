extends CanvasLayer
## mission_hud.gd – Was eine Mission zusätzlich auf den Schirm bringt, und das Pausenmenü (auch im freien Spiel).
##   ZIELE      Tafel UNTEN LINKS UNTER DER MINIKARTE (Wunsch des Nutzers 2026-09-27), so breit wie die Karte:
##              erledigte abgehakt und gedimmt, das aktuelle hell, die kommenden blass. Karte und linke Säule rücken um
##              die Höhe der Tafel nach oben (_make_room). Die letzten Meldungen der Mission stehen oben rechts unter
##              der Agentenleiste als PROTOKOLL (der Verlauf) und verblassen nach MESSAGE_TIME.
##              Sonst nichts – keine Tastenhilfe, keine Legende (Wunsch des Nutzers: aufgeräumtes HUD).
##   DURCHSAGE  Meldungen der Mission und das neue Ziel stehen kurz unten in der Bildmitte – wie der Text einer
##              Zwischensequenz, also als Stimme der Mission erkennbar und getrennt von den Fahndungsmeldungen unter
##              der Agentenleiste (deren lange Zeilen liefen sonst in die Zieltafel).
##              Eine Meldung (runner.message_posted) steht ZUERST NUR hier; erst wenn die Durchsage ausblendet, gleitet
##              sie ins Protokoll oben rechts (_log_line). Vorher stand sie an beiden Stellen zugleich (Nutzer
##              2026-10-05: die Startmeldung doppelt) – das Protokoll ist der Verlauf, kein zweites Exemplar.
##              NEW OBJECTIVE (banner_posted) bleibt nur Durchsage: Das Ziel steht ja in der Tafel.
##   EINBLENDEN Tafel, Protokoll und Durchsagen erscheinen erst ab runner.begin() – also NACH dem Aufdecken des
##              Ladeschirms – und blenden weich ein (PANEL_FADE), in einer Zwischensequenz weich aus. Vorher blendete der
##              Ladeschirm die Tafel mit dem HUD ein, und die Eröffnungssequenz riss sie gleich danach wieder weg.
##              Solange die Tafel nicht steht, altert nichts: Eine Meldung aus der Eröffnungssequenz wartet und kommt
##              danach als Durchsage, statt ungesehen abzulaufen.
##   COUNTDOWN  Laufende Countdowns der Mission (Aktion TIMER mit "show") oben in der Bildmitte unter der Agentenleiste:
##              "TEXT  M:SS", unter TIMER_WARN Sekunden rot. Die Fahndungsmeldungen stehen ebenfalls dort – der Countdown
##              rückt weich unter sie, statt sie zu verdecken (_timer_target).
##   PAUSE     ESC: Spiel angehalten (get_tree().paused), Menü mit RESUME, SETTINGS, RESTART, BACK TO EDITOR (nur aus
##              dem Editor gestartet), MAIN MENU, QUIT GAME – auch im freien Spiel (dort startet RESTART ein neues freies
##              Spiel derselben Fraktion, _retry). ESC gehört zuerst den offenen Auswahlfenstern (Waffe, Etage – sie
##              schließen sich in _input und verbrauchen die Taste) und der offenen F10-Tafel (graphics_panel._input); hier
##              kommt ESC erst in _unhandled_input an, also nur, wenn keins offen ist. In einer Zwischensequenz überspringt
##              ESC die Sequenz (cutscene_player verbraucht sie in _input).
##              Menü-Prüfung 2026-11-16:
##              SETTINGS  zeigt die Menüseite settings_screen.gd ohne Bühne über der Pause (eigener dunkler Grund); Esc
##                        und BACK führen zurück ins Pausenmenü. Die Seite setzt und speichert nur Werte – beim Zurück
##                        gibt graphics_panel.apply_settings die geänderten auf die laufende Stadt.
##              F10       geht auch in der Pause: main steht still und hört die Taste nicht, also fängt _unhandled_input
##                        sie hier ab; die Tafel liegt auf eigener Ebene über der Pausenfläche.
##              RÜCKFRAGE RESTART, MAIN MENU und QUIT GAME lösen erst beim ZWEITEN Druck aus – der erste macht aus dem
##                        Knopf rot CONFIRM_TEXT (wie RESET TO DEFAULTS in den Einstellungen): Vorläufige Käufe, Einbauten
##                        und Funde der Runde verfallen sonst still. Ein anderer Knopf unter Maus oder Fokus, Esc oder das
##                        Schließen der Pause nehmen die Rückfrage zurück. Auf dem Endschirm keine Rückfrage.
##   STRAFGELD  nur mit wirkendem Profil (runner.penalties, nie im Editor-Testlauf): jede Strafe als rote Zeile im
##              Protokoll oben rechts – gleiche Art in PENALTY_MERGE_MS zu EINER Zeile zusammengefasst ("3 CIVILIANS HURT
##              −150 CR"), sonst schöbe ein Feuergefecht jede Missionsmeldung hinaus – und unten in der Zieltafel die
##              laufende Summe "PENALTIES −750 CR".
##   ENDE       groß MISSION COMPLETE / MISSION FAILED, Missionszeit, mit Profil die Abrechnung (REWARDS: Lohn, Strafen,
##              ausgezahlt, Guthaben, neue Waffen, CARRIED OVER, IMPLANTS SAVED, WEAPONS SOLD, CAMPAIGN COMPLETE; bei
##              Niederlage NO PAYMENT, IMPLANTS LOST und SALES LOST), dann RETRY, BACK TO EDITOR, MAIN MENU und nach einem Sieg in einer Kampagne
##              NEXT MISSION ▶ (öffnet das Briefing der nächsten).
##   F5         in einer aus dem Editor gestarteten Mission: sofort zurück in den Editor (schnelle Testschleife).
##   ÜBERGÄNGE  (Nutzerwunsch 2026-10-05: „alles muss super smooth ineinander laufen“) Der Endschirm schaltet sich ein wie
##              ein Holo-Bild: erst dunkelt die Stadt ab, dann wächst der Kasten aus einer hellen Linie auf (_set_end_power);
##              Knöpfe nehmen erst danach Klicks an. RETRY, NEXT MISSION, MAIN MENU, BACK TO EDITOR (auch RESTART & Co. im
##              Pausenmenü) schalten das Bild ab: SIGNAL LOST flackert, der Kasten fällt wie eine Bildröhre zur Linie und
##              zum Punkt zusammen (LOST_TIME); in dessen letztem Viertel geht es schon an session.gd – dort fällt der
##              Vorhang (transition_curtain.gd) über das Zusammenfallen, und der Wechsel passiert verdeckt. Kein harter
##              Schnitt, kein zweiter Klick.
##   MEHRSPIELER (Multiplayer Stufe 1, 2026-11-17; main.net_game, _is_net – alle Zweige NUR dort, der Einzelspieler bleibt):
##              ESC hält NICHTS an (die Partie der anderen läuft weiter): Das Menü liegt als Überlagerung über der Stadt,
##              Titel CO-OP · FREE ROAM bzw. VERSUS · FREE ROAM, darunter THE GAME KEEPS RUNNING; solange es offen ist, ist die
##              Eingabe des Spiels gesperrt (sonst wählten Zifferntasten hinter dem Menü Agenten). Knöpfe RESUME, SETTINGS,
##              MAIN MENU, QUIT GAME – KEIN RESTART und kein RETRY (VERTRAG 1.2: ein Neustart für alle ist die Rückkehr in die
##              Lobby, Stufe 4), am Endschirm nur MAIN MENU. MAIN MENU und QUIT verlassen zuerst die Sitzung, MAIN MENU führt
##              auf die Seite MULTIPLAYER. Verbindung weg (net_lost): dasselbe Abschalten, der Grund (CONNECTION LOST …) als
##              Schriftzug statt SIGNAL LOST, danach die Seite MULTIPLAYER mit dem Grund als Hinweis.
## Die Ebene läuft immer (PROCESS_MODE_ALWAYS) – sonst ließe sich das Pausenmenü im angehaltenen Spiel nicht bedienen.

const Chrome = preload("res://scripts/ui/sw_chrome.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Session = preload("res://scripts/mission/session.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const Command = preload("res://scripts/net/command.gd")     # MP-PRÜFUNG (2026-11-30): CANCEL_TRIGGER in _open_pause
const Commands = preload("res://scripts/net/commands.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")
## Kassenbuch der Mission: Verkäufe im Pfandhaus (Nutzer 2026-10-13) stehen zwischen den Implantaten (is_sale, sale_credit)
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")

const PANEL_WIDTH := 310.0
const PANEL_TOP := 98.0        # unter der Agentenleiste (agent_bar.BAR_HEIGHT 90)
const PANEL_MARGIN := 12.0
const PAD := 10.0
const TITLE_SIZE := 13
const LINE_SIZE := 14
const LINE_GAP := 4.0
const MESSAGE_SIZE := 13
const PANEL_BOTTOM_GAP := 10.0   # Abstand der Zieltafel vom unteren Rand (wie die Minikarte vorher)
const ROOM_GAP := 6.0            # Luft zwischen Zieltafel und Karte darüber
const MESSAGE_TIME := 12.0
const MAX_MESSAGES := 3
## PROTOKOLL (siehe Kopf): Eine neue Zeile öffnet erst ihren Platz (LOG_OPEN) – die Zeilen darunter rücken weich nach,
## statt zu springen –, dann gleitet sie LOG_SLIDE_PX von links herein, aus der Richtung der Durchsage (LOG_SLIDE), und
## leuchtet kurz weiß nach (LOG_GLOW), damit das Auge den Umzug mitbekommt. Am Ende verblasst sie (LOG_FADE) und
## schließt danach ihren Platz (LOG_CLOSE); schiebt eine neuere sie hinaus, verblasst sie rasch (LOG_DROP).
const LOG_OPEN := 0.22
const LOG_SLIDE := 0.4
const LOG_SLIDE_PX := 34.0
const LOG_GLOW := 1.2
const LOG_FADE := 1.5
const LOG_CLOSE := 0.25
const LOG_DROP := 0.35
const BANNER_TIME := 6.0
## Durchsage: so lange wächst sie herein und blendet sie am Ende aus – zu Beginn des Ausblendens zieht eine Meldung
## ins Protokoll um (beides läuft ineinander: unten verblasst sie, oben gleitet sie hinein)
const BANNER_RISE := 0.25
const BANNER_FADE := 0.6
## EINBLENDEN (siehe Kopf): so lange blendet die Tafel samt Protokoll und Durchsagen ein bzw. aus – etwa so lange, wie die
## Balken einer Zwischensequenz fahren (cutscene_player.BAR_TIME 0,45)
const PANEL_FADE := 0.45
const BANNER_SIZE := 17
const BANNER_BOTTOM := 58.0    # Abstand der unteren Durchsage vom unteren Rand
const MAX_BANNERS := 2
## Breiteste Zeile einer Durchsage: Links unten steht die Karte, rechts unten die Zielanzeige – dazwischen bleibt sie.
const BANNER_WIDTH := 600.0
const SubtitleStyle = preload("res://scripts/ui/subtitle_style.gd")
const COL_DONE := Color(0.35, 1.0, 0.5)
const COL_WIN := Color(0.35, 1.0, 0.55)
const COL_FAIL := Color(1.0, 0.3, 0.22)
const TIMER_LABEL_SIZE := 13
const TIMER_SIZE := 22
const TIMER_HEIGHT := 34.0       # Höhe einer Countdown-Tafel
const TIMER_GAP := 6.0           # zwischen zwei Countdowns
const TIMER_SPACE := 12.0        # zwischen Text und Ziffern
const TIMER_WARN := 10.0         # darunter wird der Countdown rot
const TIMER_SLIDE := 10.0        # wie schnell die Tafel unter neue Fahndungszeilen rückt (1/s)
## Fahndungsmeldungen (notoriety_banner.gd) stehen ebenfalls oben in der Mitte: ab NOTORIETY_TOP je NOTORIETY_LINE,
## davor bei HÖCHSTER FAHNDUNG eine Dauerwarnung von NOTORIETY_WARN. Diese Ebene liegt über dem HUD – ohne Ausweichen
## verdeckte der Countdown genau die Zeile, die sagt, dass jetzt alle schießen.
const NOTORIETY_TOP := 74.0
const NOTORIETY_LINE := 22.0
const NOTORIETY_WARN := 26.0
## STRAFGELD (siehe Kopf): Farbe der Zeilen, Fenster zum Zusammenfassen gleicher Strafen, Wörter je Art (einmal / n-mal)
const COL_PENALTY := Color(1.0, 0.36, 0.3)
const COL_GOLD := Color(1.0, 0.82, 0.3)
const PENALTY_MERGE_MS := 3000
const PENALTY_WORDS := {
	"civilian_killed": ["CIVILIAN CASUALTY", "%d CIVILIAN CASUALTIES"],
	"civilian_hurt": ["CIVILIAN HURT", "%d CIVILIANS HURT"],
	"building": ["BUILDING DESTROYED", "%d BUILDINGS DESTROYED"],
	"property": ["PROPERTY DAMAGE", "PROPERTY DAMAGE ×%d"],
}
## Abrechnung auf dem Endschirm: dieselbe Art als Zählzeile ("2 CIVILIANS KILLED")
const PENALTY_COUNT_WORDS := {
	"civilian_killed": ["1 CIVILIAN KILLED", "%d CIVILIANS KILLED"],
	"civilian_hurt": ["1 CIVILIAN HURT", "%d CIVILIANS HURT"],
	"building": ["1 BUILDING", "%d BUILDINGS"],
	"property": ["PROPERTY DAMAGE", "PROPERTY DAMAGE ×%d"],
}
const PENALTY_ORDER := ["civilian_killed", "civilian_hurt", "building", "property"]
const REWARD_WIDTH := 420.0
const REWARD_SIZE := 16
## ÜBERGÄNGE (siehe Kopf): Endschirm – Abdunkeln (Beginn, Dauer, Deckkraft), dann der Kasten aus der Linie
const END_DIM_DELAY := 0.3
const END_DIM_TIME := 1.0
const END_DIM_ALPHA := 0.55
const END_DELAY := 0.8           # der letzte Schuss, der Sprung in die Zone soll noch zu sehen sein
const END_POWER_TIME := 0.45
## SIGNAL LOST: so lange flackert und fällt das Bild zusammen …
const LOST_TIME := 0.42
## … und ab diesem Anteil davon fällt schon der Vorhang darüber: Das Zusammenfallen zum Punkt läuft ineinander mit dem
## Abblenden, statt dass erst alles steht und dann schwarz wird (zusammen ≈ 0,65 s bis zum Wechsel)
const LOST_HANDOFF := 0.72
const LOST_SIZE := 44
## PAUSE (Menü-Prüfung 2026-11-16, siehe Kopf): so steht ein Knopf da, der nachfragt …
const CONFIRM_TEXT := "CONFIRM – UNSAVED PROGRESS IS LOST"
## Multiplayer Stufe 1 (2026-11-17): Rückfrage, Unterzeile der Pause und Schriftzug des Abschaltens
const NET_CONFIRM_TEXT := "CONFIRM – YOU LEAVE THE GAME"
const NET_RUNNING_TEXT := "THE GAME KEEPS RUNNING"
const LOST_TEXT := "SIGNAL LOST"
const NET_LOST_TEXT := "CONNECTION LOST"   # Spiegel von net_session.TXT_LOST (Vorgabe, wenn kein Grund kommt)
## Multiplayer Stufe 4 (2026-11-18): Endschirm mit BACK TO LOBBY, RESTART des Hosts = alle zurück in die Lobby
const NET_LOBBY_TEXT := "RETURNING TO LOBBY"
const NET_RESTART_TEXT := "ALL PLAYERS RETURN TO THE LOBBY"
const NET_WAIT_HOST_TEXT := "WAITING FOR HOST …"
const NET_WANTS_TEXT := "PLAYER %d WANTS TO RETURN TO THE LOBBY"
const NET_COUNTED_TEXT := "MISSION COUNTED FOR YOUR CAMPAIGN"
const COL_DRAW := Color(0.95, 0.97, 1.0)
const CONFIRM_COLOR_SLOTS := ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]
## … und die Menüseite SETTINGS. Erst beim Öffnen geladen (load statt preload): Ein Umbau an der Seite darf das
## Pausenmenü nicht mitreißen.
const SETTINGS_SCREEN_PATH := "res://scripts/ui/settings_screen.gd"
const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")

var main
var runner                       # mission_runner.gd, null im freien Spiel
var _objectives: Control
var _pause: Control
var _pause_title: Label
var _pause_first: Button
var _end: Control
var _end_title: Label
var _end_text: Label
var _end_time: Label
var _end_first: Button
var _end_rewards: PanelContainer          # Abrechnung (nur mit Profil, runner.result)
var _end_rewards_rows: VBoxContainer
var _penalty_lines := {}                  # Art -> die Protokollzeile, in die gleiche Strafen gerade zusammenlaufen
var _penalty_total := 0                   # laufende Summe des Strafgelds (Zieltafel)
var _messages: Array[Dictionary] = []   # {"text", "time", "age", "color"[, "drop", "fade"]} – Protokoll, die jüngste oben
var _banners: Array[Dictionary] = []    # {"text", "time", "log"} – Durchsagen unten in der Bildmitte, die jüngste unten
var _banner_top := -1.0                 # Chat + Cheats (2026-11-22): Oberkante der Durchsagen beim letzten Zeichnen, -1 = keine
var _cinematic := false
var _panel_alpha := 0.0          # EINBLENDEN: Stand der Tafel 0..1 (gleitet zu _panel_wanted)
var _theme: Theme
var _room := -1.0                # Höhe, um die Karte und Säule gerade nach oben gerückt sind (-1 = noch nie)
var _map_base := Vector2.ZERO    # ursprüngliche offset_top / offset_bottom der Minikarte

var _timer_top := -1.0           # Oberkante der Countdowns (gleitet, -1 = noch nie gezeigt)
var _timers_drawn := false       # im letzten Bild stand ein Countdown – einmal neu zeichnen, wenn er verschwindet
var _end_dim: ColorRect
var _end_column: Control
var _pause_panel: Control
var _end_live := false           # Endschirm steht ganz – erst jetzt zählen seine Knöpfe
var _leaving := false            # SIGNAL LOST läuft, der Wechsel ist unterwegs: nichts nimmt mehr Eingaben an
var _lost: Control               # Störbild und Schriftzug über allem
var _lost_panel: Control         # der Kasten, der zusammenfällt (Endschirm oder Pause)
var _lost_since := 0             # Uhrzeit des Abschaltens (µs)
var _lost_t := -1.0              # Sekunden seit dem Abschalten (-1 = aus)
var _lost_text := LOST_TEXT      # Schriftzug des Abschaltens (Mehrspieler: der Trennungsgrund, net_lost)
var _pause_sub: Label            # Mehrspieler: THE GAME KEEPS RUNNING unter dem Titel (sonst ausgeblendet)
var _net_pause_lock := false     # Mehrspieler: die offene Pause hat die Eingabe gesperrt und gibt sie beim Schließen frei
var _net_rows: VBoxContainer = null   # Multiplayer Stufe 4: Zeilen des Endschirms (Wertung, Hinweise) – erst im Mehrspieler angelegt
var _net_lobby_button: Button = null
var _net_wants := {}                  # Host: Spieler, die schon BACK TO LOBBY gedrückt haben (Zeile einmal)
## PAUSE (Menü-Prüfung 2026-11-16): Seite SETTINGS über der Pause (null = zu), die Werte beim Öffnen (Schlüssel -> Wert;
## beim Zurück wirken nur die geänderten), ihr Knopf und der Knopf, der gerade nachfragt (RÜCKFRAGE)
var _settings: Control = null
var _settings_before := {}
var _settings_button: Button
var _armed: Button = null
## Zufallsaufträge des freien Spiels (mission/free_jobs.gd): ihre Zeilen stehen unter den Zielen der Karte, darunter das Guthaben
var jobs = null


func _init() -> void:
	name = "MissionHud"
	layer = 40                   # über dem HUD, unter Letterbox (50) und Verbindungsschirm (200)
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_main) -> void:
	main = p_main
	_theme = EditorTheme.build()
	# Tastaturfokus sichtbar machen (der Editor blendet ihn aus – im Menü ist er die einzige Anzeige der Auswahl)
	var focus := EditorTheme.box(Color(0, 0, 0, 0), Chrome.COL_CYAN, 6, 2)
	for kind: String in ["Button"]:
		_theme.set_stylebox("focus", kind, focus)
	_objectives = Control.new()
	_objectives.name = "Objectives"
	_objectives.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objectives.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_objectives.draw.connect(_draw_objectives)
	_objectives.visible = false
	add_child(_objectives)
	_build_pause()
	_build_end()
	# Zuletzt eingehängt = über Pause und Endschirm; schluckt Klicks, solange es steht
	_lost = Control.new()
	_lost.name = "SignalLost"
	_lost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lost.mouse_filter = Control.MOUSE_FILTER_STOP
	_lost.visible = false
	_lost.draw.connect(_draw_lost)
	add_child(_lost)


## Die laufende Mission anhängen: Ziele und Meldungen zeigen, auf ihr Ende hören.
func attach(p_runner) -> void:
	runner = p_runner
	var map := _minimap()
	if map != null and "mission_location" in map and "data" in runner:
		var info: Dictionary = runner.data
		if str(info.get("campaign","")) != "":
			map.set("mission_location", str(info.get("brief",{}).get("location","")).strip_edges())
			map.queue_redraw()
	# Sichtbar, aber durchsichtig, bis die Mission beginnt (EINBLENDEN): Gezeichnet werden muss sie trotzdem schon hinter
	# dem Ladeschirm – erst das Zeichnen rückt die Minikarte über die Tafel (_make_room), sonst spränge sie danach.
	_objectives.visible = true
	_panel_alpha = 0.0
	_objectives.modulate.a = 0.0
	runner.objectives_changed.connect(_objectives.queue_redraw)
	runner.message_posted.connect(_on_message)
	runner.banner_posted.connect(_on_banner)
	runner.mission_ended.connect(_on_mission_ended)
	# Strafgeld gibt es nur mit wirkendem Profil (sonst ist runner.penalties null – Anzeige wie bisher)
	if runner.get("penalties") != null:
		runner.penalties.penalized.connect(_on_penalized)
	_rebuild_pause_buttons()


## ZWISCHENSEQUENZ (main.set_cinematic): Die Tafel blendet weich aus bzw. danach wieder ein (_fade_panel) – nicht mehr
## hart über visible, und solange sie aus ist, altern Durchsagen und Protokoll nicht (siehe EINBLENDEN im Kopf).
func set_cinematic(on: bool) -> void:
	_cinematic = on


## EINBLENDEN: Die Tafel soll stehen, sobald die Mission läuft (runner.started setzt erst begin(), nach dem Aufdecken des
## Ladeschirms) und keine Zwischensequenz spielt. Eine Eröffnungssequenz setzt cinematic noch im selben Aufruf von begin()
## (Regel „start“ → cutscene_player._begin) – die Tafel blendet dann gar nicht erst ein.
func _panel_wanted() -> bool:
	return runner != null and runner.get("started") == true and not _cinematic


func _fade_panel(delta: float) -> void:
	if runner == null:
		return
	var target := 1.0 if _panel_wanted() else 0.0
	if _panel_alpha == target:
		return
	_panel_alpha = move_toward(_panel_alpha, target, delta / PANEL_FADE)
	_objectives.modulate.a = smoothstep(0.0, 1.0, _panel_alpha)


func _process(delta: float) -> void:
	if _lost_t >= 0.0:
		_animate_lost()
	_fade_panel(delta)
	# Ein laufender Countdown braucht jedes Bild eine neue Zeichnung (die Ziffern) – sonst zeichnet die Tafel nur, solange
	# Meldungen oder Durchsagen stehen
	var counting := runner != null and not (runner.visible_timers() as Array).is_empty()
	if counting:
		var target := _timer_target()
		_timer_top = target if _timer_top < 0.0 else lerpf(_timer_top, target, 1.0 - exp(-TIMER_SLIDE * delta))
	else:
		_timer_top = -1.0   # der nächste Countdown erscheint gleich an seinem Platz, statt vom alten herzugleiten
	if _messages.is_empty() and _banners.is_empty() and not counting and not _timers_drawn:
		return
	# Nur eine stehende Tafel lässt die Zeit laufen (EINBLENDEN) – im Pausenmenü, vor dem Missionsbeginn und in einer
	# Zwischensequenz hält alles an
	if not get_tree().paused and _panel_wanted():
		for message: Dictionary in _messages:
			message["time"] = float(message["time"]) - delta
			message["age"] = float(message.get("age", 0.0)) + delta
		for banner: Dictionary in _banners:
			banner["time"] = float(banner["time"]) - delta
			if float(banner["time"]) <= BANNER_FADE:
				_retire_banner(banner)   # beginnt auszublenden: jetzt ins Protokoll
	# Abgelaufene Zeilen an jeder Stelle (eine aufgefrischte Strafzeile kann länger stehen als die neuere darüber) –
	# ihr Platz ist dann schon geschlossen (_log_shape), es springt nichts
	for i in range(_messages.size() - 1, -1, -1):
		if float(_messages[i]["time"]) <= 0.0:
			_messages.remove_at(i)
	while not _banners.is_empty() and float(_banners[0]["time"]) <= 0.0:
		_retire_banner(_banners.pop_front())
	_objectives.queue_redraw()


## Meldung der Mission (runner.message_posted): ZUERST NUR als Durchsage, ins Protokoll erst beim Ausblenden (siehe Kopf).
func _on_message(text: String) -> void:
	_add_banner(text, true)


## AUFTRÄGE DES FREIEN SPIELS anhängen (free_jobs.gd): Die Tafel zeigt ihre Zeilen und zeichnet bei jeder Änderung neu.
func attach_jobs(node) -> void:
	jobs = node
	if node != null and node.has_signal("changed"):
		node.changed.connect(_objectives.queue_redraw)
	_objectives.queue_redraw()


## Kurze Durchsage ohne Protokoll von außerhalb der Mission (free_jobs.gd: „JOB 1 DONE · +2,600 CR“)
func post_banner(text: String) -> void:
	_add_banner(text, false)


## Meldung von außerhalb der Mission (free_jobs.gd): wie eine Meldung der Mission – Durchsage, danach im Protokoll
func post_message(text: String) -> void:
	_on_message(text)


## Durchsage ohne Protokoll (runner.banner_posted: NEW OBJECTIVE – das neue Ziel steht ohnehin in der Tafel).
func _on_banner(text: String) -> void:
	_add_banner(text, false)


func _add_banner(text: String, to_log: bool) -> void:
	# Normale Schreibung behalten – die Durchsage zeichnet subtitle_style (Sprecher abgesetzt), das Protokoll setzt Versalien
	_banners.append({"text": text.strip_edges(), "time": BANNER_TIME, "log": to_log})
	while _banners.size() > MAX_BANNERS:
		_retire_banner(_banners.pop_front())   # hinausgeschoben: die Meldung geht nicht verloren, sie steht im Verlauf
	_objectives.queue_redraw()


## Eine Durchsage geht (blendet aus oder wird hinausgeschoben): Stammt sie von einer Meldung, zieht die Zeile jetzt ins
## Protokoll um – genau einmal.
func _retire_banner(banner: Dictionary) -> void:
	if banner.get("log", false) == true:
		banner["log"] = false
		_log_line(str(banner["text"]).to_upper())


## Neue Zeile oben im Protokoll; sie gleitet herein (_log_shape). Gibt die Zeile zurück (Strafzeilen zählen in ihr hoch).
func _log_line(text: String, color: Color = Chrome.COL_CYAN) -> Dictionary:
	var line := {"text": text, "time": MESSAGE_TIME, "age": 0.0, "color": color}
	_messages.push_front(line)
	_trim_log()
	_objectives.queue_redraw()
	return line


## Mehr als MAX_MESSAGES stehende Zeilen: Die ältesten verblassen rasch (LOG_DROP), statt hart zu verschwinden. Die
## Deckkraft läuft dabei ohne Sprung weiter. Notbremse gegen einen Schwall: höchstens drei verblassende dazu.
func _trim_log() -> void:
	var kept := 0
	for message: Dictionary in _messages:
		if message.get("drop", false) == true:
			continue
		kept += 1
		if kept > MAX_MESSAGES:
			var shown := _log_text_out(message)
			message["drop"] = true
			message["fade"] = LOG_DROP
			message["time"] = LOG_CLOSE + LOG_DROP * shown
	while _messages.size() > MAX_MESSAGES + 3:
		_messages.pop_back()


## Deckkraft einer Zeile am Ende ihrer Zeit (1 = steht noch voll): Sie verblasst über "fade" Sekunden und ist schon
## LOG_CLOSE vor ihrem Ablauf ganz weg – dann schließt sich nur noch ihr Platz.
func _log_text_out(message: Dictionary) -> float:
	return clampf((float(message["time"]) - LOG_CLOSE) / float(message.get("fade", LOG_FADE)), 0.0, 1.0)


## Gestalt einer Protokollzeile in diesem Bild: x = Deckkraft, y = Anteil ihrer Höhe (so weit tiefer stehen die Zeilen
## darunter), z = Versatz nach links beim Hereingleiten. Der Text kommt erst, wenn sein Platz fast offen ist – sonst
## lägen zwei Zeilen kurz übereinander.
func _log_shape(message: Dictionary) -> Vector3:
	var age := float(message.get("age", LOG_OPEN + LOG_SLIDE))
	var slide := clampf((age - LOG_OPEN * 0.7) / LOG_SLIDE, 0.0, 1.0)
	slide = 1.0 - pow(1.0 - slide, 3.0)   # schnell an, weich aus
	var slot := smoothstep(0.0, LOG_OPEN, age) * smoothstep(0.0, LOG_CLOSE, float(message["time"]))
	return Vector3(slide * _log_text_out(message), slot, -LOG_SLIDE_PX * (1.0 - slide))


## STRAFE (mission_penalties.penalized): rote Zeile im Protokoll, keine Durchsage (die Bildmitte gehört der Mission).
## Dieselbe Art innerhalb von PENALTY_MERGE_MS läuft in die schon stehende Zeile – sie zählt hoch und bleibt stehen.
func _on_penalized(kind: String, amount: int, total: int) -> void:
	_penalty_total = total
	var now := Time.get_ticks_msec()
	var line: Dictionary = _penalty_lines.get(kind, {})
	if line.is_empty() or now - int(line["born"]) > PENALTY_MERGE_MS or not _has_message(line):
		line = _log_line("", COL_PENALTY)
		line["born"] = now
		line["count"] = 0
		line["credits"] = 0
		_penalty_lines[kind] = line
	line["count"] = int(line["count"]) + 1
	line["credits"] = int(line["credits"]) + amount
	line["time"] = MESSAGE_TIME
	var words: Array = PENALTY_WORDS.get(kind, [kind.to_upper(), kind.to_upper() + " ×%d"])
	var count := int(line["count"])
	var head := str(words[0]) if count == 1 else str(words[1]) % count
	line["text"] = "%s  −%d CR" % [head, int(line["credits"])]
	_objectives.queue_redraw()


## Steht genau diese Zeile (nicht nur eine gleichlautende) noch im Protokoll? Eine schon hinausgeschobene, verblassende
## zählt nicht – in sie hinein zu zählen ließe die neue Strafe mit ihr verschwinden.
func _has_message(line: Dictionary) -> bool:
	for message: Dictionary in _messages:
		if is_same(message, line):
			return message.get("drop", false) != true
	return false


# ==============================================================================
#  EINGABE
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if main == null or not main.get("_world_ready"):
		return
	if _leaving:
		get_viewport().set_input_as_handled()
		return
	var intro = main.get("_intro")
	if intro != null and is_instance_valid(intro):
		return   # der Verbindungsschirm blendet noch ab – ein Pausenmenü läge unsichtbar darunter
	match event.keycode:
		KEY_ESCAPE:
			if _end.visible or _cinematic:
				return
			if _pause.visible:
				if _armed != null:
					_disarm()   # RÜCKFRAGE zurücknehmen, die Pause bleibt offen
				else:
					_resume()
			else:
				_open_pause()
			get_viewport().set_input_as_handled()
		KEY_F10:
			# Menü-Prüfung 2026-11-16: In der Pause steht main still und hört F10 nicht – die Tafel hier umschalten (sie liegt
			# auf eigener Ebene über der Pausenfläche). Ohne Pause bleibt die Taste bei main.
			if _pause.visible and _settings == null:
				var panel := _graphics_panel()
				if panel != null:
					get_viewport().set_input_as_handled()
					panel.call("toggle")
		KEY_F5:
			if runner != null and runner.from_editor:
				get_viewport().set_input_as_handled()
				Session.open_editor(get_tree(), runner.path)


func _open_pause() -> void:
	# Das Loslassen der Maustaste erreicht ein pausiertes main nicht: Abzug lösen und Ladungen verwerfen (combat.cancel_charges),
	# sonst wüchse eine gehaltene Ladung nach dem Fortsetzen mit längst losgelassener Taste weiter
	# Multiplayer Stufe 1: die Ladungen des LOKALEN Spielers (main.squad.player; im Einzelspieler 1 wie bisher)
	if main.combat != null:
		# MP-PRÜFUNG (2026-11-30): auch als Befehl – beim Mitspieler hielt der Host sonst Abzug und Ladung (Dauerfeuer/Ladeschuss)
		Commands.execute(Command.make(int(main.squad.player) if main.squad != null else 1, Command.CANCEL_TRIGGER))
		main.combat.cancel_charges(int(main.squad.player) if main.squad != null else 1)
	main.hud.weapon_picker.close()
	if main.hud.floor_picker != null:
		main.hud.floor_picker.close()
	_ons_pause_check()   # ONSLAUGHT (2026-11-24): END RUN nachtragen (der Partie-Knoten entsteht erst bei GO) und Stimmenstand zeigen
	if _is_net():
		if _net_local():
			# PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 6.2: VS PC (lokale Sitzung, niemand sonst spielt mit) hält den Baum an wie
			# der Einzelspieler – MatchVersus verschiebt seine Uhren um die Pausendauer (Uhr, Ping, SD stehen still)
			_pause_title.text = _net_title()
			_pause_sub.visible = false
			_pause.visible = true
			get_tree().paused = true
			_pause_first.grab_focus()
			return
		# MEHRSPIELER (Kopf): nichts anhalten – nur Überlagerung, Eingabe des Spiels gesperrt, solange sie offen ist
		_pause_title.text = _net_title()
		_pause_sub.visible = true
		_pause.visible = true
		if not bool(main.input_locked):
			main.set_input_locked(true)
			_net_pause_lock = true
		_pause_first.grab_focus()
		return
	_pause_title.text = "PAUSED" if runner == null else str(runner.title()).to_upper()
	_pause.visible = true
	get_tree().paused = true
	_pause_first.grab_focus()


func _resume() -> void:
	_close_settings(false)
	_disarm()
	_pause.visible = false
	get_tree().paused = false
	if _net_pause_lock:
		# Mehrspieler: die Sperre der Pause zurückgeben – nie mitten in einer Zwischensequenz (deren Sperre gehört ihr)
		_net_pause_lock = false
		if main != null and bool(main.input_locked) and not _cinematic:
			main.set_input_locked(false)


## RETRY ohne Briefing, aber mit der Ausrüstung, mit der diese Runde begann (main._apply_loadout hat sie in
## runner.data.squad geschrieben) – wer im Briefing umgerüstet hat, will beim Neustart nicht wieder die Vorgabe.
func _retry() -> void:
	if _is_net():
		return   # Multiplayer Stufe 1: kein Neustart im Mehrspieler (Knopf gibt es dort nicht – nur Sicherung)
	# Freies Spiel (free_roam_goal.gd): kein Missionsdatei-Neustart, sondern ein neues freies Spiel derselben Fraktion
	if runner != null and runner.get("free_roam") == true:
		Session.play_free(get_tree(), str(runner.get("faction")))
		return
	if runner != null:
		var loadout: Array = []
		var slots: Array = runner.data.get("squad", []) if runner.data.get("squad") is Array else []
		for slot: Variant in slots:
			var weapons: Variant = (slot as Dictionary).get("weapons", []) if slot is Dictionary else []
			loadout.append((weapons as Array).duplicate() if weapons is Array else [])
		Session.play_mission(get_tree(), runner.path, runner.from_editor, loadout if loadout.size() == 4 else [])


func _to_editor() -> void:
	if runner != null:
		Session.open_editor(get_tree(), runner.path)


func _to_menu() -> void:
	if _is_net():
		# Multiplayer Stufe 1: erst die Sitzung sauber verlassen, dann auf die Seite MULTIPLAYER (neues HOST/JOIN von dort)
		# PARTEIEN + GEFUEHL (E2) (2026-11-23), Befund C10: aus VS PC (lokale Sitzung) auf die Hauptseite – ohne Auftrag
		var local := _net_local()
		_leave_net()
		if local:
			Session.main_menu(get_tree())
		else:
			Session.main_menu(get_tree(), {"open": "multiplayer"})
		return
	Session.main_menu(get_tree())


## QUIT GAME (Menü-Prüfung 2026-11-16): Vorhang zu, dahinter beenden – wie QUIT im Hauptmenü (main_menu._choose).
func _quit_game() -> void:
	if _is_net():
		_leave_net()   # Multiplayer Stufe 1: die anderen sehen sofort „PLAYER n LEFT“ statt einer Zeitüberschreitung
	GraphicsSettings.flush()
	var tree := get_tree()
	TransitionCurtain.drop(tree)
	TransitionCurtain.when_covered(tree, func() -> void: tree.quit())


# ==============================================================================
#  ZIELE
# ==============================================================================

func _draw_objectives() -> void:
	_obj_rect = Rect2()   # VS PC 1.0 (E3) (2026-11-23): Zieltafel wie zuletzt gezeichnet (keep_out, 11 b) – nur Anzeige
	if runner == null:
		return
	var canvas := _objectives
	var font := canvas.get_theme_default_font()
	var lines: Array[Dictionary] = runner.objective_lines()
	var credits := -1
	if jobs != null and is_instance_valid(jobs):
		lines.append_array(jobs.objective_lines())
		credits = int(jobs.credits())
	# Breite und linke Kante wie die Minikarte (unten links), die Tafel sitzt unter ihr am unteren Rand
	var width := PANEL_WIDTH
	var x := canvas.size.x - PANEL_WIDTH - PANEL_MARGIN
	var map: Control = _minimap()
	if map != null:
		width = map.offset_right - map.offset_left
		x = map.offset_left
	var text_x := x + PAD + 18.0
	var text_width := width - PAD * 2.0 - 18.0
	# Die aktuelle Aufgabe bleibt im Zentrum. Spätere Schritte sind kleiner.
	var current := -1
	for i in lines.size():
		if lines[i].state == "current":
			current = i
			break
	var sizes: Array[int] = []
	# Höhe vorab aus den umbrochenen Zeilen
	var wrapped: Array = []
	var height := PAD + TITLE_SIZE + 8.0
	for line: Dictionary in lines:
		var fs := LINE_SIZE if line.state == "current" or line.has("color") else 12
		sizes.append(fs)
		var rows := _wrap(font, str(line["text"]).to_upper(), text_width, fs)
		wrapped.append(rows)
		height += rows.size() * (fs + 3.0) + LINE_GAP
	height += PAD - LINE_GAP
	if lines.is_empty():
		height = PAD * 2.0 + TITLE_SIZE
	# Laufende Strafsumme als letzte, gedimmte Zeile der Tafel (nur mit Profil und erst, wenn es etwas kostet)
	var penalty_row := _penalty_total > 0 and runner.get("penalties") != null
	if penalty_row:
		height += LINE_SIZE + 8.0
	if credits >= 0:
		height += LINE_SIZE + 8.0
	# Raum für Agentenleiste, Kampfstatus, Sichtleiste und Karte reservieren.
	var total := lines.size()
	var first_visible := 0
	if map != null and current >= 0 and jobs == null:
		var limit := canvas.size.y - map.size.y - PANEL_BOTTOM_GAP - ROOM_GAP - 164.0
		while height > limit and wrapped.size() > 1:
			var drop := 0 if first_visible < current else wrapped.size() - 1
			height -= wrapped[drop].size() * (sizes[drop] + 3.0) + LINE_GAP
			if drop == 0:
				first_visible += 1
			wrapped.remove_at(drop)
			sizes.remove_at(drop)
	var top := canvas.size.y - PANEL_BOTTOM_GAP - height
	var rect := Rect2(x, top, width, height)
	_obj_rect = rect
	_make_room(height + PANEL_BOTTOM_GAP + ROOM_GAP)
	Chrome.plate(canvas, rect, 5.0, Chrome.COL_RIM, 1.0,
		Color(0.068, 0.094, 0.19, 0.95), Color(0.024, 0.032, 0.079, 0.93))
	var y := top + PAD + TITLE_SIZE
	var title := str(runner.title()).to_upper()
	var budget := width - PAD * 2.0
	if total > 1 and current >= 0 and jobs == null:
		var count := "%d/%d" % [current + 1, total]
		canvas.draw_string(font, Vector2(x + PAD, y), count, HORIZONTAL_ALIGNMENT_RIGHT, budget, 12, Chrome.COL_TEXT)
		budget -= font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0
	var fs_title := TITLE_SIZE
	while fs_title > 10 and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_title).x > budget:
		fs_title -= 1
	canvas.draw_string(font, Vector2(x + PAD, y), title, HORIZONTAL_ALIGNMENT_LEFT, budget, fs_title, Chrome.COL_CYAN)
	y += 8.0
	for i in wrapped.size():
		var entry: Dictionary = lines[first_visible + i]
		var state := str(entry["state"])
		var color := Chrome.COL_TEXT
		match state:
			"done":
				color = Color(0.53, 0.66, 0.72)
			"current":
				color = Color(0.95, 0.98, 1.0)
			_:
				color = Color(0.67, 0.73, 0.85)
		if entry.has("color"):
			color = entry["color"]   # Auftrag des freien Spiels: seine Farbe (wie Marke und Minikarte)
		var rows: PackedStringArray = wrapped[i]
		var first := y + sizes[i] + 2.0
		_draw_state_mark(canvas, Vector2(x + PAD + 6.0, first - sizes[i] * 0.35), state)
		for row: String in rows:
			y += sizes[i] + 3.0
			canvas.draw_string_outline(font, Vector2(text_x, y), row, HORIZONTAL_ALIGNMENT_LEFT, -1, sizes[i], 3,
				Color(0, 0, 0, 0.7))
			canvas.draw_string(font, Vector2(text_x, y), row, HORIZONTAL_ALIGNMENT_LEFT, -1, sizes[i], color)
		y += LINE_GAP
	if credits >= 0:
		var cash := "CREDITS  %s" % _credits_text(credits, false)
		var cash_y := rect.end.y - PAD - 2.0 - (LINE_SIZE + 8.0 if penalty_row else 0.0)
		canvas.draw_string_outline(font, Vector2(x + PAD, cash_y), cash, HORIZONTAL_ALIGNMENT_LEFT, width - PAD * 2.0,
			LINE_SIZE - 1, 3, Color(0, 0, 0, 0.7))
		canvas.draw_string(font, Vector2(x + PAD, cash_y), cash, HORIZONTAL_ALIGNMENT_LEFT, width - PAD * 2.0, LINE_SIZE - 1,
			COL_GOLD)
	if penalty_row:
		y = rect.end.y - PAD - 2.0
		var sum := "PENALTIES  −%d CR" % _penalty_total
		canvas.draw_string_outline(font, Vector2(x + PAD, y), sum, HORIZONTAL_ALIGNMENT_LEFT, width - PAD * 2.0,
			LINE_SIZE - 1, 3, Color(0, 0, 0, 0.7))
		canvas.draw_string(font, Vector2(x + PAD, y), sum, HORIZONTAL_ALIGNMENT_LEFT, width - PAD * 2.0, LINE_SIZE - 1,
			Color(COL_PENALTY, 0.72))
	# PROTOKOLL oben rechts unter der Agentenleiste, die jüngste oben: gleitet herein, verblasst am Ende ihrer Zeit, ihr
	# Platz öffnet und schließt sich weich (_log_shape). Strafzeilen tragen ihre eigene Farbe.
	var graphics: Control = main.hud.get("graphics_panel") if main != null and main.get("hud") != null else null
	var editing := graphics != null and graphics.is_visible_in_tree()
	var right := graphics.position.x if editing else canvas.size.x
	var mx := right - PANEL_WIDTH - PANEL_MARGIN
	y = PANEL_TOP
	for message: Dictionary in _messages:
		# Bei geöffneter Grafiktafel haben Countdowns Vorrang vor dem Protokoll.
		if editing and not (runner.visible_timers() as Array).is_empty():
			break
		var shape := _log_shape(message)
		var alpha := shape.x
		var tint: Color = message.get("color", Chrome.COL_CYAN)
		var glow := 0.65 * (1.0 - smoothstep(LOG_OPEN, LOG_OPEN + LOG_GLOW, float(message.get("age", 99.0))))
		var ink := Color(tint.lerp(Color(0.95, 0.98, 1.0), glow), alpha)
		var rows := _wrap(font, str(message["text"]), PANEL_WIDTH - PAD, MESSAGE_SIZE)
		var row_y := y
		for row: String in rows:
			row_y += MESSAGE_SIZE + 3.0
			if alpha <= 0.004:
				continue
			var at := Vector2(mx + 4.0 + shape.z, row_y)
			canvas.draw_string_outline(font, at, row, HORIZONTAL_ALIGNMENT_LEFT, -1, MESSAGE_SIZE, 4,
				Color(0, 0, 0, 0.8 * alpha))
			canvas.draw_string(font, at, row, HORIZONTAL_ALIGNMENT_LEFT, -1, MESSAGE_SIZE, ink)
		y += (rows.size() * (MESSAGE_SIZE + 3.0) + 2.0) * shape.y
	_draw_timers(canvas, font)
	var center := canvas.size.x * 0.5
	var span := minf(BANNER_WIDTH, canvas.size.x * 0.52)
	if editing:
		var left := _obj_rect.end.x if map != null else 0.0
		center = (left + right) * 0.5
		span = clampf(right - left - 48.0, 120.0, BANNER_WIDTH)
	_draw_banners(canvas, font, center, span)


## Minikarte des HUD (oder null, etwa vor dem Aufbau)
func _minimap() -> Control:
	if main == null or main.get("hud") == null:
		return null
	var map: Variant = main.hud.get("minimap")
	return map as Control


## Karte samt Sichtleiste um room nach oben rücken, damit die Zieltafel darunter Platz hat. Nur bei Änderung.
func _make_room(room: float) -> void:
	if absf(room - _room) < 0.5:
		return
	var map := _minimap()
	if map == null:
		return
	if _room < 0.0:
		_map_base = Vector2(map.offset_top, map.offset_bottom)
	_room = room
	# die Karte stand MARGIN über dem unteren Rand – jetzt steht sie über der Tafel
	var shift := room - (-_map_base.y)
	map.offset_top = _map_base.x - shift
	map.offset_bottom = _map_base.y - shift


## Durchsagen unten in der Bildmitte: die jüngste unten, darüber die vorige; lange werden umbrochen, beide blenden
## am Ende aus.
func _draw_banners(canvas: Control, _font: Font, center: float, span: float) -> void:
	# Im Stil der Untertitel (subtitle_style.gd, Nutzerwunsch 2026-10-28 „elegant“): Sprecher in seiner Farbe, Satz in
	# normaler Schreibung, weiches Band statt Kasten; der Satz läuft Zeichen für Zeichen ein und hebt sich dabei leicht.
	var bottom := canvas.size.y - BANNER_BOTTOM
	_banner_top = -1.0
	for i in range(_banners.size() - 1, -1, -1):
		var banner: Dictionary = _banners[i]
		var age := BANNER_TIME - float(banner["time"])
		var alpha := clampf(float(banner["time"]) / BANNER_FADE, 0.0, 1.0)
		var parts := SubtitleStyle.split(str(banner["text"]))
		# Ausblenden: sinkt dabei leicht ab; die Einblend-Animation (age) macht subtitle_style
		var rise := 8.0 * (1.0 - clampf(float(banner["time"]) / BANNER_FADE, 0.0, 1.0))
		var top: float = SubtitleStyle.draw(canvas, center, bottom, span,
			parts[0], parts[1], alpha, age, rise)
		_banner_top = top
		bottom = top - 26.0


## Chat + Cheats (2026-11-22): Oberkante der Durchsagen unten in der Bildmitte (Leinwand-Y) oder -1, wenn keine steht.
## Die Enter-Zeile (chat_line.gd) rückt darüber, statt dass Untertitel ihre untersten Zeilen überdecken.
func banner_top() -> float:
	return _banner_top if not _banners.is_empty() else -1.0


## COUNTDOWNS oben in der Bildmitte, untereinander: Text in Cyan, Ziffern groß in Weiß – unter TIMER_WARN Sekunden Ziffern
## und Rahmen rot. Die Ziffern stehen rechtsbündig in einer festen Spalte (gemessen an "8:88" bzw. "88:88"): Ziffern der
## Schrift sind verschieden breit, und die Tafel zuckte sonst jede Sekunde in der Breite. Angezeigt wird aufgerundet –
## "0:00" erscheint erst, wenn er wirklich abgelaufen ist (dann ist er weg).
func _draw_timers(canvas: Control, font: Font) -> void:
	var list: Array = runner.visible_timers()
	_timers_drawn = not list.is_empty()
	var y := _timer_top if _timer_top >= 0.0 else _timer_target()
	for timer: Dictionary in list:
		var left := maxf(float(timer.get("left", 0.0)), 0.0)
		var seconds := ceili(left)
		var digits := "%d:%02d" % [seconds / 60, seconds % 60]
		var label := str(timer.get("text", ""))
		var warn := left < TIMER_WARN
		var column := font.get_string_size("88:88" if seconds >= 600 else "8:88", HORIZONTAL_ALIGNMENT_LEFT, -1,
			TIMER_SIZE).x
		var label_width := 0.0
		if label != "":
			label_width = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, TIMER_LABEL_SIZE).x + TIMER_SPACE
		var width := PAD * 2.0 + label_width + column
		var rect := Rect2(roundf((canvas.size.x - width) / 2.0), roundf(y), width, TIMER_HEIGHT)
		Chrome.plate(canvas, rect, 7.0, Color(COL_FAIL if warn else Chrome.COL_RIM, 0.85), 1.5,
			Color(Chrome.COL_PLATE_TOP, 0.7), Color(Chrome.COL_PLATE_BOTTOM, 0.82))
		var base := rect.position.y + TIMER_HEIGHT / 2.0 + TIMER_SIZE * 0.36   # gemeinsame Grundlinie
		if label != "":
			var at := Vector2(rect.position.x + PAD, base)
			canvas.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, TIMER_LABEL_SIZE, 3,
				Color(0, 0, 0, 0.7))
			canvas.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, TIMER_LABEL_SIZE, Chrome.COL_CYAN)
		var digits_at := Vector2(rect.end.x - PAD - font.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1,
			TIMER_SIZE).x, base)
		canvas.draw_string_outline(font, digits_at, digits, HORIZONTAL_ALIGNMENT_LEFT, -1, TIMER_SIZE, 4,
			Color(0, 0, 0, 0.8))
		canvas.draw_string(font, digits_at, digits, HORIZONTAL_ALIGNMENT_LEFT, -1, TIMER_SIZE,
			COL_FAIL if warn else Color(0.95, 0.98, 1.0))
		y += TIMER_HEIGHT + TIMER_GAP


## Oberkante der Countdowns: unter der Agentenleiste (PANEL_TOP) – oder unter den Fahndungszeilen, solange welche stehen.
## Deren Zahl liest nur notoriety_banner selbst (_messages, kein öffentlicher Zugriff); fehlt das Feld (umgebaut), gilt
## eben nur die Dauerwarnung, und schlimmstenfalls überdeckt der Countdown eine Meldung.
func _timer_target() -> float:
	if main == null or main.get("hud") == null:
		return PANEL_TOP
	var banner := main.hud.get("notoriety_banner") as Control
	if banner == null or not banner.is_visible_in_tree():
		return PANEL_TOP
	var bottom := NOTORIETY_TOP
	var notoriety: Variant = main.get("notoriety")
	if notoriety != null and int(notoriety.top_stage()) >= 3:
		bottom += NOTORIETY_WARN + 4.0
	var rows: Variant = banner.get("_messages")
	if rows is Array:
		bottom += (rows as Array).size() * NOTORIETY_LINE
	return maxf(PANEL_TOP, bottom + 6.0) if bottom > NOTORIETY_TOP else PANEL_TOP


## Häkchen (erledigt), leuchtende Raute (aktuell), leeres Kästchen (kommt noch).
static func _draw_state_mark(canvas: CanvasItem, center: Vector2, state: String) -> void:
	match state:
		"done":
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-5, 0), center + Vector2(-1.5, 4),
				center + Vector2(5.5, -4.5)]), COL_DONE, 2.0, true)
		"current":
			var r := 5.0
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0),
				center + Vector2(0, r), center + Vector2(-r, 0)]), Chrome.COL_CYAN)
		_:
			canvas.draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), Color(Chrome.COL_TEXT_DIM, 0.6), false, 1.0)


## Zeilenumbruch nach Wörtern auf width Pixel.
static func _wrap(font: Font, text: String, width: float, size: int) -> PackedStringArray:
	var rows := PackedStringArray()
	var row := ""
	for word: String in text.split(" ", false):
		var candidate := word if row == "" else row + " " + word
		if row != "" and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			rows.append(row)
			row = word
		else:
			row = candidate
	if row != "":
		rows.append(row)
	return rows


# ==============================================================================
#  PAUSE
# ==============================================================================

func _build_pause() -> void:
	_pause = Control.new()
	_pause.name = "Pause"
	_pause.theme = _theme
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause.visible = false
	add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.03, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380.0, 0.0)
	center.add_child(panel)
	_pause_panel = panel
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	_pause_title = Label.new()
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title.add_theme_font_size_override("font_size", 22)
	_pause_title.add_theme_color_override("font_color", Chrome.COL_CYAN)
	column.add_child(_pause_title)
	# Multiplayer Stufe 1: Unterzeile nur im Mehrspieler (ausgeblendet nimmt sie im Kasten keinen Platz)
	_pause_sub = Label.new()
	_pause_sub.name = "PauseSub"
	_pause_sub.text = NET_RUNNING_TEXT
	_pause_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_sub.add_theme_font_size_override("font_size", 12)
	_pause_sub.add_theme_color_override("font_color", Color(Chrome.COL_CYAN, 0.6))
	_pause_sub.visible = false
	column.add_child(_pause_sub)
	column.add_child(HSeparator.new())
	_rebuild_pause_buttons()


func _rebuild_pause_buttons() -> void:
	var column: VBoxContainer = _pause.find_child("Column", true, false)
	_armed = null
	for child in column.get_children():
		if child is Button:
			column.remove_child(child)
			child.queue_free()
	_pause_first = _menu_button(column, "RESUME", _resume)
	_settings_button = _menu_button(column, "SETTINGS", _open_settings)
	if _is_net():
		# Multiplayer Stufe 1: kein BACK TO EDITOR; die Rückfrage sagt, was passiert. Stufe 4 (2026-11-18): der Host hat RESTART –
		# alle zurück in die Lobby derselben Sitzung, nichts gebucht
		# PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 6.2/14.3: feste Knotennamen (online und VS PC); VS PC: RESTART = zurück in
		# die Aufstellung (net.return_to_lobby wie online)
		_pause_first.name = "PauseResume"
		_settings_button.name = "PauseSettings"
		_add_end_run(column)   # ONSLAUGHT (2026-11-24): END RUN unter SETTINGS, nur mit Onslaught-Partie (Abschnitt am Dateiende)
		if _net_is_host():
			var restart := _confirm_button(column, "RESTART", _net_restart, VS_PC_RESTART_TEXT if _net_local() else NET_RESTART_TEXT)
			restart.name = "PauseRestart"
		var menu := _confirm_button(column, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL), NET_CONFIRM_TEXT)
		menu.name = "PauseMenu"
		var quit := _confirm_button(column, "QUIT GAME", _leave.bind(_quit_game, HoloSounds.CANCEL), NET_CONFIRM_TEXT)
		quit.name = "PauseQuit"
		return
	if runner != null:
		_confirm_button(column, "RESTART", _leave.bind(_retry))
		if runner.from_editor:
			_menu_button(column, "BACK TO EDITOR", _leave.bind(_to_editor, HoloSounds.CANCEL))
	_confirm_button(column, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
	_confirm_button(column, "QUIT GAME", _leave.bind(_quit_game, HoloSounds.CANCEL))


func _menu_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 40.0)
	button.add_theme_font_size_override("font_size", 16)
	if action.is_valid():
		button.pressed.connect(action)
	button.mouse_entered.connect(button.grab_focus)
	# RÜCKFRAGE: Ein anderer Knopf unter Maus (holt den Fokus) oder Tastatur nimmt sie zurück
	button.focus_entered.connect(_on_pause_focus.bind(button))
	parent.add_child(button)
	return button


## RÜCKFRAGE (siehe Kopf): Knopf, der erst beim zweiten Druck action ausführt. confirm: Text der Rückfrage (Multiplayer
## Stufe 1: im Mehrspieler NET_CONFIRM_TEXT, sonst wie bisher)
func _confirm_button(parent: Control, text: String, action: Callable, confirm := CONFIRM_TEXT) -> Button:
	var button := _menu_button(parent, text, Callable())
	button.set_meta("label", text)
	button.set_meta("confirm", confirm)
	button.pressed.connect(_press_confirm.bind(button, action))
	return button


func _press_confirm(button: Button, action: Callable) -> void:
	if _leaving:
		return
	if _armed == button:
		action.call()   # zweiter Druck: ausführen (die Beschriftung bleibt rot stehen, während das Bild zusammenfällt)
		return
	_disarm()
	_armed = button
	button.text = str(button.get_meta("confirm")) if button.has_meta("confirm") else CONFIRM_TEXT
	for slot: String in CONFIRM_COLOR_SLOTS:
		button.add_theme_color_override(slot, COL_FAIL)
	HoloSounds.play(HoloSounds.WEAPON_SELL)


func _disarm() -> void:
	if _armed == null:
		return
	var button := _armed
	_armed = null
	if not is_instance_valid(button):
		return
	if button.has_meta("label"):
		button.text = str(button.get_meta("label"))
	for slot: String in CONFIRM_COLOR_SLOTS:
		button.remove_theme_color_override(slot)


func _on_pause_focus(button: Button) -> void:
	if _armed != null and _armed != button and not _leaving:
		_disarm()


# ==============================================================================
#  PAUSE: SETTINGS (Menü-Prüfung 2026-11-16, siehe Kopf)
# ==============================================================================

## Die Menüseite ohne Bühne über der Pause: über _pause, unter Endschirm und SIGNAL LOST. Der Kasten der Pause verschwindet
## solange – sonst fände der Tastaturfokus unter dem dunklen Grund der Seite noch ihre Knöpfe.
func _open_settings() -> void:
	if _leaving or _settings != null:
		return
	var script := load(SETTINGS_SCREEN_PATH) as Script
	if script == null or not script.can_instantiate():
		push_warning("Pausenmenü: %s nicht ladbar – SETTINGS bleibt zu" % SETTINGS_SCREEN_PATH)
		return
	var page := script.new() as Control
	if page == null or not page.has_signal("back"):
		push_warning("Pausenmenü: %s ist keine Seite mit Signal back" % SETTINGS_SCREEN_PATH)
		if page != null:
			page.free()
		return
	_disarm()
	var panel := _graphics_panel()
	if panel != null:
		panel.call("close")   # läge auf ihrer eigenen Ebene sonst über der Seite
	_settings_before = {}
	for e: Dictionary in GraphicsSettings.schema():
		var key := str(e["key"])
		_settings_before[key] = GraphicsSettings.get_value(key)
	HoloSounds.play(HoloSounds.BUTTON)
	page.connect("back", _close_settings)
	_settings = page
	_pause_panel.visible = false
	add_child(page)
	move_child(page, _pause.get_index() + 1)


## Zurück (Esc / BACK der Seite, oder die Pause schließt). Die Seite fasst die Welt nie an – die geänderten Werte hier auf
## die laufende Stadt geben (graphics_panel.apply_settings); gespeichert hat die Seite selbst.
func _close_settings(refocus := true) -> void:
	if _settings == null:
		return
	var page := _settings
	_settings = null
	if is_instance_valid(page):
		page.queue_free()
	_pause_panel.visible = true
	var changed: Array[String] = []
	for key: String in _settings_before.keys():
		var now: Variant = GraphicsSettings.get_value(key)
		var before: Variant = _settings_before[key]
		if typeof(now) != typeof(before) or now != before:
			changed.append(key)
	_settings_before = {}
	var panel := _graphics_panel()
	if panel != null and not changed.is_empty() and panel.has_method("apply_settings"):
		panel.call("apply_settings", changed)
	if refocus and _pause.visible and _settings_button != null and is_instance_valid(_settings_button):
		_settings_button.grab_focus()


## Die F10-Tafel (hud.graphics_panel) oder null.
func _graphics_panel() -> Node:
	if main == null:
		return null
	var hud: Variant = main.get("hud")
	if not is_instance_valid(hud):
		return null
	var panel: Variant = (hud as Object).get("graphics_panel")
	if not is_instance_valid(panel):
		return null
	return panel as Node


# ==============================================================================
#  ENDE
# ==============================================================================

func _build_end() -> void:
	_end = Control.new()
	_end.name = "MissionEnd"
	_end.theme = _theme
	_end.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.mouse_filter = Control.MOUSE_FILTER_STOP
	_end.visible = false
	add_child(_end)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, END_DIM_ALPHA)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end.add_child(dim)
	_end_dim = dim
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end.add_child(center)
	var column := VBoxContainer.new()
	column.name = "EndColumn"
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	_end_column = column
	_end_title = _end_label(column, 58, 12)
	_end_text = _end_label(column, 20, 6)
	_end_time = _end_label(column, 15, 4)
	_end_time.add_theme_color_override("font_color", Chrome.COL_TEXT_DIM)
	_build_rewards(column)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 14.0)
	column.add_child(gap)
	var row := HBoxContainer.new()
	row.name = "EndButtons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)


func _end_label(parent: Control, size: int, outline: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", outline)
	parent.add_child(label)
	return label


func _on_mission_ended(won: bool, text: String) -> void:
	_resume()
	main.set_input_locked(true)
	# Nachbesprechung statt Spielbild: Agentenleiste, Karte und Zielanzeige unter der Maus weg, auch Protokoll und
	# Durchsagen – die Zieltafel mit ihren Haken bleibt als Bilanz stehen.
	main.hud.visible = false
	_messages.clear()
	_banners.clear()
	if _is_net():
		_net_on_ended(won, text)   # Multiplayer Stufe 4 (2026-11-18): Koop/Versus-Endschirm mit BACK TO LOBBY
		return
	var title := "MISSION COMPLETE" if won else "MISSION FAILED"
	_end_title.text = title
	_end_title.add_theme_color_override("font_color", COL_WIN if won else COL_FAIL)
	var line := text.to_upper()
	_end_text.text = line if line != title else ""
	_end_text.visible = _end_text.text != ""
	var seconds := int(runner.clock)
	_end_time.text = "MISSION TIME %02d:%02d" % [seconds / 60, seconds % 60]
	var outcome: Dictionary = _result()
	_fill_rewards(outcome, won)
	var row: HBoxContainer = _end.find_child("EndButtons", true, false)
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	_end_first = _end_button(row, "RETRY", _leave.bind(_retry))
	if runner.from_editor:
		_end_button(row, "BACK TO EDITOR", _leave.bind(_to_editor, HoloSounds.CANCEL))
	_end_button(row, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
	# Sieg in einer Kampagne mit einer nächsten Mission: rechts der Hauptknopf (wie ACCEPT im Briefing) und gleich im Fokus –
	# Enter führt weiter. Das Ergebnis gibt es nur mit Profil, also nie im Editor-Testlauf.
	if won and str(outcome.get("next_path", "")) != "" and not runner.from_editor:
		var next := _end_button(row, "NEXT MISSION  ▶", _leave.bind(_next_mission))
		next.tooltip_text = str(outcome.get("next_title", "")).to_upper()
		_primary(next)
		_end_first = next
	_show_end()


## Endschirm einschalten (aus _on_mission_ended; Multiplayer Stufe 1 herausgelöst, damit der Mehrspieler-Zweig mit nur
## MAIN MENU denselben Auftritt hat)
func _show_end() -> void:
	_objectives.queue_redraw()
	# Kurz nachwirken lassen, dann einschalten (siehe Kopf): Die Stadt dunkelt weich ab, der Kasten wächst aus einer Linie.
	# Bis er ganz steht, zählen seine Knöpfe nicht (_end_live) – ein Klick ins noch unsichtbare Bild startete sonst neu.
	_end_live = false
	_end.modulate = Color.WHITE
	_end_dim.color = Color(_end_dim.color, 0.0)
	_set_end_power(0.0)
	_end.visible = true
	var tween := create_tween().set_parallel(true)
	tween.set_ignore_time_scale(true)
	tween.tween_property(_end_dim, "color:a", END_DIM_ALPHA, END_DIM_TIME).set_delay(END_DIM_DELAY) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_end_power, 0.0, 1.0, END_POWER_TIME).set_delay(END_DELAY)
	tween.tween_callback(_on_end_shown).set_delay(END_DELAY + END_POWER_TIME)


## Einschalten des Endkastens, p 0..1: erst eine helle Linie, die in die Breite wächst, dann öffnet sie sich zum Bild –
## das Gegenstück zum Zusammenfallen bei SIGNAL LOST. Leichtes Flackern, bis er steht.
func _set_end_power(p: float) -> void:
	if _end_column == null:
		return
	_end_column.pivot_offset = _end_column.size / 2.0
	var wide := smoothstep(0.0, 0.35, p)
	var tall := lerpf(0.012, 1.0, smoothstep(0.35, 1.0, p))
	_end_column.scale = Vector2(maxf(wide, 0.001), tall)
	var flick := 1.0 if p >= 1.0 or randf() > 0.18 else 0.55
	var glow := lerpf(1.8, 1.0, smoothstep(0.35, 1.0, p))
	_end_column.modulate = Color(glow, glow, glow, clampf(p * 4.0, 0.0, 1.0) * flick)
	if _bot_report != null and is_instance_valid(_bot_report):
		_bot_report.modulate.a = smoothstep(0.35, 1.0, p)   # VS PC 1.0 (E3) (2026-11-23): BOT REPORT blendet mit dem Kasten ein


func _on_end_shown() -> void:
	_set_end_power(1.0)
	_end_live = true
	if _end_first != null and is_instance_valid(_end_first) and not _leaving:
		_end_first.grab_focus()
	_chat_relayout()   # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): Enter-Zeile weicht der stehenden Spalte aus (nur Anzeige)


# ==============================================================================
#  SIGNAL LOST (Endschirm und Pause verlassen)
# ==============================================================================

## RETRY, NEXT MISSION, MAIN MENU, BACK TO EDITOR, RESTART: erst das Bild abschalten (SIGNAL LOST, LOST_TIME), ab
## LOST_HANDOFF action – die ruft session.gd, und dort fällt der Vorhang über das letzte Zusammenfallen. Einmal;
## Klicks auf einen noch nicht stehenden Endschirm zählen nicht.
func _leave(action: Callable, sound := HoloSounds.BUTTON) -> void:
	if _leaving or (_end.visible and not _end_live):
		return
	_leaving = true
	HoloSounds.play(sound)
	# Die F10-Tafel liegt auf eigener Ebene über SIGNAL LOST – mit abschalten (Menü-Prüfung 2026-11-16)
	var panel := _graphics_panel()
	if panel != null:
		panel.call("close")
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	_lost_panel = _end_column if _end.visible else (_pause_panel if _pause.visible else null)
	if _bot_report != null and is_instance_valid(_bot_report):
		_bot_report.visible = false   # VS PC 1.0 (E3) (2026-11-23): die Seitentafel geht mit dem Abschalten
	_lost_since = Time.get_ticks_usec()
	_lost_t = 0.0
	_lost.visible = true
	_lost.queue_redraw()
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_interval(LOST_TIME * LOST_HANDOFF)
	tween.tween_callback(_left.bind(action))


func _left(action: Callable) -> void:
	action.call()
	# Kein Wechsel unterwegs (die Aktion hatte nichts zu tun): Bild wieder einschalten statt stehen zu bleiben
	if not TransitionCurtain.is_down(get_tree()):
		_cancel_leave()


func _cancel_leave() -> void:
	_leaving = false
	_disarm()
	_lost_t = -1.0
	_lost.visible = false
	if _lost_panel != null and is_instance_valid(_lost_panel):
		_lost_panel.scale = Vector2.ONE
		_lost_panel.modulate = Color.WHITE
	_lost_panel = null
	if _bot_report != null and is_instance_valid(_bot_report) and _report_on and _end.visible:
		_bot_report.visible = true   # VS PC 1.0 (E3) (2026-11-23): kein Wechsel unterwegs – Seitentafel wieder da


# ==============================================================================
#  MEHRSPIELER (Multiplayer Stufe 1, 2026-11-17 – siehe Kopf)
# ==============================================================================

## Mehrspieler-Partie? (main.net_game; ohne main nie)
func _is_net() -> bool:
	return main != null and main.get("net_game") == true


## Titel des Pausenmenüs im Mehrspieler: CO-OP · FREE ROAM / VERSUS · FREE ROAM (Modus aus START, Karte aus dem Runner)
func _net_title() -> String:
	var start: Variant = main.get("net_start") if main != null else null
	var mode := str((start as Dictionary).get("mode", "coop")) if start is Dictionary else "coop"
	var map := str(runner.title()).to_upper() if runner != null else "FREE ROAM"
	if start is Dictionary and str((start as Dictionary).get("rule", "")) == "onslaught":
		return "ONSLAUGHT · %s" % map   # ONSLAUGHT (2026-11-24): solo wie online – nicht „CO-OP“ (START.rule)
	return "%s · %s" % ["VERSUS" if mode == "versus" else "CO-OP", map]


## Sitzung sauber verlassen (MAIN MENU, QUIT, Verbindungsende) – harmlos, wenn sie schon weg ist (main.net_session = null)
func _leave_net() -> void:
	if main == null or not main.has_method("net_session"):
		return
	var net = main.call("net_session")
	if net != null and is_instance_valid(net) and net.has_method("leave"):
		net.call("leave", "")


## VERBINDUNG WEG (main: session_ended nach GO, oder die Bereit-Schranke endet ohne GO): offenes Fenster (Pause, Einstellungen,
## ein noch nicht stehender Endschirm) abbrechen und das Bild abschalten wie bei MAIN MENU – mit reason als Schriftzug statt
## SIGNAL LOST –, danach die Seite MULTIPLAYER mit reason als Hinweis. Läuft schon ein Abschalten (der Spieler hat selbst
## MAIN MENU gedrückt), wird nur der Schriftzug getauscht.
func net_lost(reason: String) -> void:
	var text := reason if reason != "" else NET_LOST_TEXT
	if _leaving:
		if reason != "":   # ohne Grund (eigenes Verlassen) bleibt der Schriftzug, wie er ist
			_lost_text = text
			_lost.queue_redraw()
		return
	print("[NET] Verbindung weg: %s" % text)
	_close_settings(false)
	_disarm()
	if main != null:
		main.set_input_locked(true)
	_net_pause_lock = false
	if _end.visible and not _end_live:
		_end_live = true   # sonst nähme _leave das Abschalten nicht an, solange der Endschirm noch aufbaut
	_lost_text = text
	_leave(_to_menu_lost.bind(text), HoloSounds.CANCEL)


func _to_menu_lost(text: String) -> void:
	_leave_net()   # meist schon gegangen (die Sitzung trennt selbst) – dann nichts
	Session.main_menu(get_tree(), {"open": "multiplayer", "notice": text})


## Bereit-Schranke (main._net_barrier) bei GO: Steht gerade das Pausenmenü, übernimmt es die Eingabesperre und gibt sie beim
## Schließen frei (true); sonst gibt main sie gleich frei (false).
func net_hold_lock() -> bool:
	if _pause != null and _pause.visible and not _leaving:
		_net_pause_lock = true
		return true
	return false


## Je Bild (aus _process, auch pausiert): Kasten flackert und zittert, fällt ab der Hälfte zur hellen Linie zusammen und
## die Linie zum Punkt. Zeit nach der Uhr – Zeitlupe oder ein langes Bild ändern den Ablauf nicht.
func _animate_lost() -> void:
	_lost_t = (Time.get_ticks_usec() - _lost_since) / 1000000.0
	var t := clampf(_lost_t / LOST_TIME, 0.0, 1.0)
	var panel := _lost_panel
	if panel != null and is_instance_valid(panel):
		panel.pivot_offset = panel.size / 2.0
		var wide := 1.0 + randf_range(-0.015, 0.015) * (1.0 - t)
		var tall := 1.0
		if t > 0.5:
			tall = lerpf(1.0, 0.012, smoothstep(0.5, 0.78, t))
		if t > 0.78:
			wide = lerpf(1.0, 0.0, smoothstep(0.78, 1.0, t))
		panel.scale = Vector2(maxf(wide, 0.001), maxf(tall, 0.001))
		var flick := 1.0 if t > 0.5 or randf() > 0.4 else randf_range(0.2, 0.7)
		var glow := 1.0 + smoothstep(0.45, 0.8, t) * 0.9
		panel.modulate = Color(glow, glow, glow, flick * (1.0 - smoothstep(0.92, 1.0, t)))
	_lost.queue_redraw()


## Störbild: ein paar waagrechte Bänder in Cyan und Rot (30 neue Lagen je Sekunde, nicht jedes Bild – ruhiger), ein
## dichter werdendes Zeilenraster und der Schriftzug mit Farbversatz wie ein gestörtes Hologramm
func _draw_lost() -> void:
	var canvas := _lost
	var area := canvas.size
	var t := clampf(_lost_t / LOST_TIME, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_lost_t * 30.0) * 7919 + 17
	for i in 6:
		var band: Color = COL_FAIL if rng.randf() < 0.35 else Chrome.COL_CYAN
		canvas.draw_rect(Rect2(0.0, rng.randf() * area.y, area.x, rng.randf_range(1.0, 5.0)),
			Color(band, rng.randf_range(0.04, 0.14)))
	var scan := 0.22 * smoothstep(0.0, 0.4, t)
	if scan > 0.0:
		var y := 0.0
		while y < area.y:
			canvas.draw_rect(Rect2(0.0, y, area.x, 1.0), Color(0.0, 0.0, 0.0, scan))
			y += 3.0
	if t < 0.12:
		return
	var font := HoloStyle.font("title")
	# Multiplayer Stufe 1: der Schriftzug ist _lost_text (Mehrspieler: der Trennungsgrund); ein langer schrumpft, bis er passt
	var text := _lost_text
	var size := LOST_SIZE
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > area.x * 0.9 and width > 0.0:
		size = maxi(16, int(float(LOST_SIZE) * area.x * 0.9 / width))
		width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(roundf((area.x - width) / 2.0 + rng.randf_range(-3.0, 3.0)), roundf(area.y * 0.5 - 22.0))
	var alpha := 1.0 if rng.randf() > 0.25 else 0.45
	var split := 2.0 + 4.0 * rng.randf()
	canvas.draw_string(font, at + Vector2(-split, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color(1.0, 0.15, 0.25, 0.55 * alpha))
	canvas.draw_string(font, at + Vector2(split, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		Color(0.1, 0.9, 1.0, 0.55 * alpha))
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.0, 0.0, 0.0, 0.6 * alpha))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1.0, 0.93, 0.95, alpha))
	var small := HoloStyle.font("tracked")
	var note := "UPLINK TERMINATED"
	var note_w := small.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	canvas.draw_string(small, Vector2(roundf((area.x - note_w) / 2.0), roundf(area.y * 0.5 + 30.0)), note,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Chrome.COL_CYAN, 0.75 * alpha))


func _end_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(190.0, 44.0)
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(action)
	button.mouse_entered.connect(button.grab_focus)
	parent.add_child(button)
	return button


## Hauptknopf: cyan gerahmt und hell beschriftet – wie ACCEPT MISSION im Briefing
func _primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", EditorTheme.box(EditorTheme.COL_BUTTON, Chrome.COL_CYAN, 6, 2))
	button.add_theme_stylebox_override("hover", EditorTheme.box(EditorTheme.COL_BUTTON_HOVER, Chrome.COL_CYAN, 6, 2))
	button.add_theme_stylebox_override("pressed", EditorTheme.box(EditorTheme.COL_BUTTON_PRESSED, Chrome.COL_CYAN, 6, 2))
	button.add_theme_color_override("font_color", Color(0.9, 0.98, 1.0))


## Ergebnis des Runners ({} = keins: kein Profil, Editor-Testlauf, alter Runner ohne das Feld)
func _result() -> Dictionary:
	if runner == null:
		return {}
	var value: Variant = runner.get("result")
	return value if value is Dictionary else {}


## NEXT MISSION: ins Hauptmenü, das gleich das Briefing der nächsten Mission öffnet (Session.main_menu mit open).
func _next_mission() -> void:
	var next_path := str(_result().get("next_path", ""))
	if next_path != "":
		_open_menu(get_tree(), {"open": "briefing", "path": next_path})


## Session.main_menu(tree, open) – das Menü (main_menu.gd open_hint) öffnet gleich das Briefing; eine gesperrte oder
## verschwundene Mission endet dort bei ihrer Liste mit einem Hinweis.
static func _open_menu(tree: SceneTree, open: Dictionary) -> void:
	Session.main_menu(tree, open)


# ==============================================================================
#  ABRECHNUNG (Endschirm, nur mit Profil)
# ==============================================================================

## Kasten zwischen Missionszeit und Knöpfen; Zeilen erst in _fill_rewards. Schmal und kompakt: Bei 1152x648 stehen Titel,
## Zeit, bis zu zehn Zeilen und die Knöpfe untereinander.
func _build_rewards(column: VBoxContainer) -> void:
	_end_rewards = PanelContainer.new()
	_end_rewards.name = "EndRewards"
	_end_rewards.custom_minimum_size = Vector2(REWARD_WIDTH, 0.0)
	_end_rewards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_end_rewards.add_theme_stylebox_override("panel", EditorTheme.box(Color(EditorTheme.COL_PANEL, 0.82),
		Color(EditorTheme.COL_PANEL_EDGE, 0.85), 6, 1, 12.0))
	_end_rewards.visible = false
	column.add_child(_end_rewards)
	_end_rewards_rows = VBoxContainer.new()
	_end_rewards_rows.add_theme_constant_override("separation", 4)
	_end_rewards.add_child(_end_rewards_rows)


## Abrechnung aus runner.result: Lohn (FIRST CLEAR / REPLAY n %), je Strafart mit Kosten eine Zeile, Trennstrich, PAID,
## Guthaben, neue Waffen (grün), CAMPAIGN COMPLETE (gold). Niederlage: NO PAYMENT. Ohne Ergebnis kein Kasten.
func _fill_rewards(outcome: Dictionary, won: bool) -> void:
	for child in _end_rewards_rows.get_children():
		_end_rewards_rows.remove_child(child)
		child.queue_free()
	_end_rewards.visible = not outcome.is_empty()
	if outcome.is_empty():
		return
	var heading := _reward_label("REWARDS", 13, Chrome.COL_CYAN_DIM)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bool(outcome.get("save_failed", false)):
		var warning := _reward_label("SAVE FAILED – PROGRESS NOT SAVED", 18, COL_FAIL)
		warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	if not won:
		var none := _reward_label("NO PAYMENT", 20, COL_FAIL)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_fill_implants_lost(outcome)
		return
	var tag := "(FIRST CLEAR)" if bool(outcome.get("first_win", false)) \
		else "(REPLAY %d %%)" % int(outcome.get("replay_percent", 0))
	_reward_row("PAYMENT  " + tag, "%d CR" % int(outcome.get("base", 0)), Chrome.COL_TEXT, REWARD_SIZE)
	var counts: Dictionary = outcome.get("penalties", {}) if outcome.get("penalties") is Dictionary else {}
	var rates: Dictionary = outcome.get("rates", {}) if outcome.get("rates") is Dictionary else {}
	for kind: String in PENALTY_ORDER:
		var count := int(counts.get(kind, 0))
		var cost := count * int(rates.get(kind, 0))
		if count <= 0 or cost <= 0:
			continue
		var words: Array = PENALTY_COUNT_WORDS[kind]
		_reward_row(str(words[0]) if count == 1 else str(words[1]) % count, "−%d" % cost, COL_PENALTY, REWARD_SIZE - 1)
	var line := HSeparator.new()
	line.add_theme_constant_override("separation", 6)
	_end_rewards_rows.add_child(line)
	_reward_row("PAID", "+%d CR" % int(outcome.get("payout", 0)), COL_GOLD, REWARD_SIZE + 3)
	if outcome.has("credits"):
		_reward_row("CREDITS", "%d CR" % int(outcome["credits"]), Chrome.COL_TEXT_DIM, REWARD_SIZE - 3)
	var names: Array[String] = []
	for list_key: String in ["reward_weapons", "kept"]:
		var ids: Variant = outcome.get(list_key, [])
		for value: Variant in (ids if ids is Array else []):
			var label := Weapons.display_name(str(value)).to_upper()
			if not names.has(label):
				names.append(label)
	if not names.is_empty():
		var gained := _reward_label("NEW WEAPONS: " + ", ".join(names), REWARD_SIZE - 1, COL_WIN)
		gained.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gained.custom_minimum_size = Vector2(REWARD_WIDTH - 24.0, 0.0)
	_fill_carry(outcome)
	if bool(outcome.get("campaign_complete", false)):
		var done := _reward_label("CAMPAIGN COMPLETE", 22, COL_GOLD)
		done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## MITGEBRACHT UND EINGEBAUT (Nutzer 2026-10-12: „Wenn eine Mission erfolgreich abgeschlossen wurde, werden die
## Körpermodifikationen und die erbeuteten Waffen ins Menü übernommen, so dass man das nächste Level der Kampagne damit
## startet“) – nach einem Sieg unter den neuen Waffen:
##   CARRIED OVER: AGENT 1 MINIGUN, UZI, MEDIKIT ×2 · AGENT 3 LAUNCHER   (result.carried – was die Überlebenden heimtragen;
##                                                                       damit startet die nächste Kampagnenmission)
##   IMPLANTS SAVED: AGENT 2 CHEST 1                                    (result.implants_saved – im Einsatz im Cyber-Labor
##                                                                       gekauft, erst der Sieg bucht sie)
##   IMPLANTS NOT INSTALLED: … (NOT PAID)                              (result.implants_dropped trotz Sieg: Buchung ging
##                                                                       nicht, z. B. Profil gewechselt – nichts bezahlt)
##   WEAPONS SOLD: +3,500 CR                                            (Verkäufe im Pfandhaus aus result.implants_saved – Nutzer
##                                                                       2026-10-13; erst der Sieg zahlt sie aus, CyberLabs.is_sale)
## Alle Felder freiwillig: Ein Runner ohne sie zeigt die Abrechnung wie bisher.
func _fill_carry(outcome: Dictionary) -> void:
	var kits := PackedStringArray()
	for value: Variant in _list(outcome.get("carried")):
		if not (value is Dictionary):
			continue
		var kit: Dictionary = value
		var parts := PackedStringArray()
		for weapon: Variant in _list(kit.get("weapons")):
			parts.append(Weapons.short_name(str(weapon)).to_upper())
		var belt: Variant = kit.get("belt")
		if belt is Dictionary:
			for id: Variant in (belt as Dictionary):
				var charges := int((belt as Dictionary)[id])
				if charges > 0:
					parts.append("%s ×%d" % [Weapons.short_name(str(id)).to_upper(), charges])
		if not parts.is_empty():
			kits.append("AGENT %d %s" % [int(kit.get("slot", 0)) + 1, ", ".join(parts)])
	if not kits.is_empty():
		_wrapped_line("CARRIED OVER: " + " · ".join(kits), REWARD_SIZE - 2, Chrome.COL_CYAN)
	var saved := _implant_text(outcome.get("implants_saved"))
	if saved != "":
		_wrapped_line("IMPLANTS SAVED: " + saved, REWARD_SIZE - 2, COL_DONE)
	var failed := _implant_text(outcome.get("implants_dropped"))
	if failed != "":
		_wrapped_line("IMPLANTS NOT INSTALLED: %s (NOT PAID)" % failed, REWARD_SIZE - 3, COL_PENALTY)
	# VERKÄUFE IM PFANDHAUS (Nutzer 2026-10-13): Der Sieg hat sie eben ausgezahlt (Profiles.commit_mods)
	var sold := _sales_total(outcome.get("implants_saved"))
	if sold > 0:
		_wrapped_line("WEAPONS SOLD: " + _credits_text(sold, true), REWARD_SIZE - 2, COL_GOLD)
	var unpaid := _sales_total(outcome.get("implants_dropped"))
	if unpaid > 0:
		_wrapped_line("SALES NOT BOOKED: %s" % _credits_text(unpaid, false), REWARD_SIZE - 3, COL_PENALTY)
	# EIGENES HQ (player_hq.gd): Gründung, Ausbau, Agenten, Waffenkammer dieser Mission – erst der Sieg hat sie bezahlt
	var hq_paid := _hq_total(outcome.get("implants_saved"))
	if hq_paid > 0:
		_wrapped_line("HQ INVESTMENTS BOOKED: " + _credits_text(-hq_paid, true), REWARD_SIZE - 2, COL_GOLD)
	var hq_unpaid := _hq_total(outcome.get("implants_dropped"))
	if hq_unpaid > 0:
		_wrapped_line("HQ CHANGES NOT BOOKED: %s" % _credits_text(hq_unpaid, false), REWARD_SIZE - 3, COL_PENALTY)


## Niederlage mit Implantaten, die im Einsatz gekauft wurden (result.implants_dropped): Sie verfallen – bezahlt war nie etwas
## (erst ein Sieg bucht sie, cyber_labs), also kein Geld zurück, sondern NOT PAID mit der Summe.
## VERKÄUFE IM PFANDHAUS (Nutzer 2026-10-13) verfallen ebenso: „SALES LOST – MISSION FAILED“ mit dem Erlös, der nie ausgezahlt
## wird – die Waffen sind trotzdem weg. mission_runner reicht dafür nur slot/part/level/cost weiter; CyberLabs.is_sale erkennt den
## Verkauf am "part" "sale:<Waffe>", sale_credit den Erlös an der negativen "cost".
func _fill_implants_lost(outcome: Dictionary) -> void:
	var dropped := _list(outcome.get("implants_dropped"))
	var which := _implant_text(dropped)
	if which != "":
		var cost := 0
		for value: Variant in dropped:
			if value is Dictionary and not CyberLabs.is_sale(value) and not CyberLabs.is_hq(value):
				cost += maxi(int((value as Dictionary).get("cost", 0)), 0)
		_wrapped_line("IMPLANTS LOST – MISSION FAILED (NOT PAID: %d CR)" % cost, REWARD_SIZE - 1, COL_FAIL)
		_wrapped_line(which, REWARD_SIZE - 3, Chrome.COL_TEXT_DIM)
	var lost := _sales_total(dropped)
	if lost > 0:
		_wrapped_line("SALES LOST – MISSION FAILED (NOT PAID: %s)" % _credits_text(lost, false), REWARD_SIZE - 1, COL_FAIL)
	# EIGENES HQ (player_hq.gd): Ausbau dieser Mission verfällt ungebucht – das HQ bleibt, wie es vorher im Profil stand
	var hq_lost := _hq_total(dropped)
	if hq_lost > 0:
		_wrapped_line("HQ CHANGES LOST – MISSION FAILED (NOT PAID: %s)" % _credits_text(hq_lost, false), REWARD_SIZE - 1, COL_FAIL)


## Summe der HQ-Posten (player_hq.gd) in einer Liste des Ergebnisses (0 = keine)
static func _hq_total(entries: Variant) -> int:
	var total := 0
	for value: Variant in _list(entries):
		if CyberLabs.is_hq(value):
			total += maxi(int((value as Dictionary).get("cost", 0)), 0)
	return total


## Summe der Pfandhaus-Verkäufe in einer Liste des Ergebnisses (0 = keine)
static func _sales_total(entries: Variant) -> int:
	var total := 0
	for value: Variant in _list(entries):
		if CyberLabs.is_sale(value):
			total += CyberLabs.sale_credit(value)
	return total


## Credits mit Tausenderkomma: "3,500 CR" bzw. mit Vorzeichen "+3,500 CR"
static func _credits_text(credits: int, signed: bool) -> String:
	var digits := str(absi(credits))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("+" if signed and credits >= 0 else ("-" if credits < 0 else "")) + digits + out + " CR"


## Implantate je Agent: "AGENT 2 CHEST 1, ARMS 1 · AGENT 3 LEGS 2" ("" = keine). entries = [{slot, part, level}]. Verkäufe im
## Pfandhaus stehen in denselben Listen und zählen hier nicht (CyberLabs.is_sale).
static func _implant_text(entries: Variant) -> String:
	var by_slot := {}
	for value: Variant in _list(entries):
		if not (value is Dictionary) or CyberLabs.is_sale(value) or CyberLabs.is_hq(value):
			continue
		var entry: Dictionary = value
		var slot := int(entry.get("slot", 0))
		if not by_slot.has(slot):
			by_slot[slot] = PackedStringArray()
		var parts: PackedStringArray = by_slot[slot]
		parts.append("%s %d" % [str(entry.get("part", "")).to_upper(), int(entry.get("level", 0))])
		by_slot[slot] = parts   # PackedStringArray ist ein Wert – zurückschreiben
	var slots: Array = by_slot.keys()
	slots.sort()
	var out := PackedStringArray()
	for slot: Variant in slots:
		var parts: PackedStringArray = by_slot[slot]
		out.append("AGENT %d %s" % [int(slot) + 1, ", ".join(parts)])
	return " · ".join(out)


static func _list(value: Variant) -> Array:
	return value if value is Array else []


## Zeile der Abrechnung, die umbrechen darf (so breit wie der Kasten)
func _wrapped_line(text: String, size: int, color: Color) -> Label:
	var label := _reward_label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(REWARD_WIDTH - 24.0, 0.0)
	return label


## Eine Zeile der Abrechnung: Text links, Betrag rechtsbündig, beide in color
func _reward_row(text: String, amount: String, color: Color, size: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_end_rewards_rows.add_child(row)
	for part: Array in [[text, HORIZONTAL_ALIGNMENT_LEFT, true], [amount, HORIZONTAL_ALIGNMENT_RIGHT, false]]:
		var label := Label.new()
		label.text = str(part[0])
		label.horizontal_alignment = part[1]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if bool(part[2]) else Control.SIZE_SHRINK_END
		label.add_theme_font_size_override("font_size", size)
		label.add_theme_color_override("font_color", color)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		label.add_theme_constant_override("outline_size", 3)
		row.add_child(label)


func _reward_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 3)
	_end_rewards_rows.add_child(label)
	return label


# ==============================================================================
#  MULTIPLAYER STUFE 4 (2026-11-18): Endschirm, BACK TO LOBBY, RESTART (VERTRAG mp4 3.7)
# ==============================================================================

## Host dieser Partie? (main.net_client = false)
func _net_is_host() -> bool:
	return _is_net() and main.get("net_client") == false


func _net():
	if main == null or not main.has_method("net_session"):
		return null
	return main.call("net_session")


## Lokaler Spieler (main.squad.player; 1 = Host)
func _net_me() -> int:
	return int(main.squad.player) if main != null and main.squad != null else 1


## ENDSCHIRM IM MEHRSPIELER: Titel/Zeile/Zeit aus runner.net_end (das over-Dict). KOOP wie im Einzelspieler (MISSION COMPLETE/FAILED,
## eigene Abrechnung aus runner.result) plus MISSION COUNTED FOR YOUR CAMPAIGN, wenn der Sieg eine noch gesperrte Mission zählte.
## VERSUS: VICTORY (grün) / DEFEAT (rot) / DRAW (weiß), ELIMINATION bzw. TIME UP, MATCH TIME und je Spieler KILLS/LOSSES.
## Knöpfe BACK TO LOBBY (EndLobbyButton) und MAIN MENU (EndMenuButton). Keine Namen – PLAYER n (YOU).
func _net_on_ended(won: bool, text: String) -> void:
	var t_build := Time.get_ticks_usec()   # VS PC 1.0 (E3) (2026-11-23): us_end_build = Aufbau des Endschirms (11 a, nur gemessen)
	var over: Dictionary = {}
	if runner != null and runner.get("net_end") is Dictionary:
		over = runner.get("net_end")
	var kind := str(over.get("kind", "coop"))
	var seconds := int(float(over.get("time", runner.clock if runner != null else 0.0)))
	var rows := _net_end_rows()
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_net_wants = {}
	if kind == "onslaught":   # ONSLAUGHT (2026-11-24): eigener Endschirm (Wertung, Bestwert, Rangliste, Knöpfe der Serie) – _ons_end
		_ons_end(over, seconds)
		us_end_build = Time.get_ticks_usec() - t_build
		return
	var vs := kind == "versus"   # PARTEIEN + GEFUEHL (E2) (2026-11-23): EINMAL gefragt (Freiliste _net_on_ended|=="versus"|1)
	if vs:
		var me := _net_me()
		_end_fonts_reset()    # VS PC 1.0 (E3) (2026-11-23): Titel 58 (11 c kappt danach wieder)
		_vs_title(over, me)   # E2: Kopf nach Team (VICTORY/DEFEAT/DRAW) bzw. Platz (FFA „2ND PLACE“)
		_end_text.text = str(over.get("why", "ELIMINATION")).to_upper()
		_end_text.visible = _end_text.text != ""
		_end_time.text = "MATCH TIME %02d:%02d" % [seconds / 60, seconds % 60]
		_fill_rewards({}, false)
		_vs_rows(over, me)    # E2: Zeilen nach Team gruppiert bzw. nach Platz (FFA), CPU mit Name und Stufe
		_vs_end(over, me)   # Versus 0.9 (E1) (2026-11-22): Auszahlung, RANKED/UNRANKED, Serie, Auto-REMATCH (A7–A10, A13)
		_vs_felt(over)        # VS PC 1.0 (E3) (2026-11-23): BOT FELT (nur VS PC, 10.4)
		_vs_report(over, me)  # VS PC 1.0 (E3) (2026-11-23): Seitentafel BOT REPORT (10.2)
	else:
		var title := "MISSION COMPLETE" if won else "MISSION FAILED"
		_end_title.text = title
		_end_title.add_theme_color_override("font_color", COL_WIN if won else COL_FAIL)
		var line := text.to_upper()
		_end_text.text = line if line != title else ""
		_end_text.visible = _end_text.text != ""
		_end_time.text = "MISSION TIME %02d:%02d" % [seconds / 60, seconds % 60]
		var outcome: Dictionary = _result()
		_fill_rewards(outcome, won)
		if won and outcome.has("counted_unlocked") and outcome.get("counted_unlocked") == false:
			_net_row_line(NET_COUNTED_TEXT, COL_GOLD, 15)
		_vs_plate_on()   # Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): dieselbe dunkle Platte auch im Koop-Endschirm (nur Anzeige)
	rows.visible = rows.get_child_count() > 0
	var buttons: HBoxContainer = _end.find_child("EndButtons", true, false)
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	if vs:
		_vs_buttons(buttons, over)   # PARTEIEN + GEFUEHL (E2): REMATCH/CHANGE SETUP (VS PC) bzw. READY FOR NEXT/SHUFFLE/BACK TO LOBBY
		_vs_fit_column(buttons)      # VS PC 1.0 (E3) (2026-11-23): 11 (c) – Spalte höher als das Bild − 32 px → Titel 42, Zeilen − 2
		_show_end()
		us_end_build = Time.get_ticks_usec() - t_build
		return
	_net_lobby_button = _end_button(buttons, "BACK TO LOBBY", _net_lobby_pressed)
	_net_lobby_button.name = "EndLobbyButton"
	_primary(_net_lobby_button)
	var menu := _end_button(buttons, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
	menu.name = "EndMenuButton"
	_end_first = _net_lobby_button
	_show_end()
	us_end_build = Time.get_ticks_usec() - t_build


## Zeilen des Mehrspieler-Endschirms (EndRows): einmal angelegt, unter der Abrechnung
func _net_end_rows() -> VBoxContainer:
	if _net_rows != null and is_instance_valid(_net_rows):
		return _net_rows
	_net_rows = VBoxContainer.new()
	_net_rows.name = "EndRows"
	_net_rows.add_theme_constant_override("separation", 6)
	_net_rows.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_end_column.add_child(_net_rows)
	_end_column.move_child(_net_rows, _end_rewards.get_index() + 1)
	return _net_rows


func _net_row_line(text: String, color: Color, size: int) -> Label:
	var label := _end_label(_net_end_rows(), size, 4)
	label.text = text
	label.add_theme_color_override("font_color", color)
	_net_rows.visible = true
	return label


## BACK TO LOBBY: Host bringt alle zurück (net.return_to_lobby → Signal to_lobby → net_to_lobby); Mitspieler meldet den Wunsch
## (net.request_lobby) und wartet.
func _net_lobby_pressed() -> void:
	if _leaving or (_end.visible and not _end_live):
		return
	var net = _net()
	if net == null:
		return
	if _net_is_host():
		if main.get("net_mode") == "versus" and net.has_method("abort_series"): net.call("abort_series")   # Versus 0.9 (E1): Serie ab (A8)
		var ok: Variant = net.call("return_to_lobby") if net.has_method("return_to_lobby") else false
		if ok == true and not _leaving:
			net_to_lobby()   # falls niemand das Signal to_lobby an main gehängt hat
		return
	if net.has_method("request_lobby"):
		net.call("request_lobby")
	HoloSounds.play(HoloSounds.BUTTON)
	if _net_lobby_button != null and is_instance_valid(_net_lobby_button):
		_net_lobby_button.text = NET_WAIT_HOST_TEXT
		_net_lobby_button.disabled = true


## RESTART des Hosts (Pause, zweiter Druck): alle zurück in die Lobby, nichts gebucht (die Mission endet nicht – sie wird verlassen)
func _net_restart() -> void:
	var net = _net()
	var ok: Variant = net.call("return_to_lobby") if net != null and net.has_method("return_to_lobby") else false
	if ok != true:
		_disarm()
		return
	if not _leaving:
		net_to_lobby()


## main (Signal to_lobby der Sitzung, beide Rollen): Bild abschalten wie bei MAIN MENU, Schriftzug RETURNING TO LOBBY, dann das
## Menü mit der Lobby (main._ready lässt die Sitzung dann stehen). Läuft schon ein Abschalten (MAIN MENU gedrückt): nichts.
func net_to_lobby() -> void:
	if _leaving:
		return
	_close_settings(false)
	_disarm()
	if main != null:
		main.set_input_locked(true)
	_net_pause_lock = false
	if _end.visible and not _end_live:
		_end_live = true   # sonst nähme _leave das Abschalten nicht an, solange der Endschirm noch aufbaut
	_lost_text = NET_LOBBY_TEXT
	_leave(_to_lobby_menu, HoloSounds.BUTTON)


func _to_lobby_menu() -> void:
	Session.main_menu(get_tree(), {"open": "lobby"})


## Host: ein Mitspieler will zurück in die Lobby (Signal want_lobby) – eine Zeile am Endschirm (vorher als Durchsage)
func net_want_lobby(player: int) -> void:
	if _net_wants.has(player):
		return
	_net_wants[player] = true
	var text := NET_WANTS_TEXT % player
	if _end.visible:
		_net_row_line(text, Chrome.COL_CYAN, 15)
	else:
		post_banner(text)


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): ENDSCHIRM DER SERIE (VERTRAG e1 7, A7–A10, A13)
# ==============================================================================
## Aus _net_on_ended (nur VERSUS, nach den Spielerzeilen von Stufe 4). over kommt vom Host (MatchVersus._finish über den Runner):
##   AUSZAHLUNG  eigene Zeile „VERSUS PAYOUT +2,050 CR“ aus over.rows[i][3] (A7; wer gegangen ist, hat keine Zeile)
##   RANKED      „ · RANKED“ bzw. „ · UNRANKED“ an der Zeitzeile (over.ranked, sonst START.ranked – A13)
##   SERIE       over.series {"game", "wins": {"1", "2"}, "over", "winner", "next_in"}: läuft sie noch, „SERIES 1 – 0 · GAME 2 IN 10 S“
##               (Stand in Spielerreihenfolge P1 – P2 wie die Wertungszeile, Sekunden zählen herunter), vor Spiel 3 dazu „GAME 3 – LOSER
##               OF GAME 2 TAKES THE WINNING SIDE“ (A9); vorbei: „SERIES WON 2 – 1“ / „SERIES LOST 1 – 2“ (eigene Siege zuerst) /
##               „SERIES DRAW“ (A10). Nach next_in Sekunden ruft der HOST net.rematch() (A8) und geht mit allen in die Lobby (die
##               Sitzung startet dort selbst); der Mitspieler zählt nur mit. Nach FORFEIT kein Countdown (der Gegner ist weg).
##   BACK TO LOBBY des Hosts bricht die Serie ab (net.abort_series, Haken in _net_lobby_pressed); MAIN MENU verlässt die Sitzung.
## Die nächste Spielnummer = START.series.game + 1 (das START des laufenden Spiels); ohne Serie im START over.series.game + 1.
## mp_tuning (REMATCH_DELAY_S, nur falls next_in fehlt) wird erst hier per load() gelesen – also nur im Versus (A22).

const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const VS_PAYOUT_TEXT := "VERSUS PAYOUT %s"
const VS_SERIES_TEXT := "SERIES %d – %d"
const VS_NEXT_TEXT := " · GAME %d IN %d S"
const VS_WON_TEXT := "SERIES WON %d – %d"
const VS_LOST_TEXT := "SERIES LOST %d – %d"
const VS_DRAW_TEXT := "SERIES DRAW"
const VS_GAME3_TEXT := "GAME 3 – LOSER OF GAME 2 TAKES THE WINNING SIDE"
const VS_FORFEIT := "FORFEIT"
var _vs_line: Label = null       # Serienzeile mit Countdown
var _vs_timer: Timer = null
var _vs_head := ""               # „SERIES 1 – 0“
var _vs_next := 0                # Nummer des nächsten Spiels
var _vs_left := 0                # Sekunden bis zum REMATCH (0 = kein Countdown)


func _vs_end(over: Dictionary, me: int) -> void:
	_vs_stop()
	_vs_plate_on()   # Versus 0.9 (E1) Nacharbeit (2026-11-22): dunkle Platte hinter den Zeilen
	_vs_payout_lines(over, me)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Auszahlung bzw. PRACTICE / CHEATS / Faktor
	_vs_elo_line(over, me)       # VS PC 1.0 (E3) (2026-11-23): „CPU HARD 1200 · YOU 1012“ (nur VS PC, 10.5)
	var ranked: Variant = over.get("ranked")
	if ranked == null:
		var start: Variant = main.get("net_start") if main != null else null
		ranked = (start as Dictionary).get("ranked") if start is Dictionary else null
	if ranked != null:
		_end_time.text += "  ·  " + ("RANKED" if bool(ranked) else "UNRANKED")
	var series: Variant = over.get("series")
	if not (series is Dictionary) or (series as Dictionary).is_empty():
		return
	var s: Dictionary = series
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Serie je TEAM (wins {"<team>": n}); ohne Teamangaben (E1-over) sind die Spieler die Seiten
	var order := _vs_team_order(over)
	var mine_t := _vs_my_team(over, me)
	var mine := _vs_wins(s.get("wins"), mine_t)
	var theirs := 0
	for t: int in order:
		if t != mine_t:
			theirs = maxi(theirs, _vs_wins(s.get("wins"), t))
	if bool(s.get("over", false)):
		var winner := int(s.get("winner", 0))
		if winner == 0:
			_net_row_line(VS_DRAW_TEXT, COL_DRAW, 18)
		elif winner == mine_t:
			_net_row_line(VS_WON_TEXT % [mine, theirs], COL_WIN, 18)
		else:
			_net_row_line(VS_LOST_TEXT % [mine, theirs], COL_FAIL, 18)
		return
	_vs_head = _vs_series_head(over, s, order)
	_vs_next = _vs_next_game(s)
	var wait := float(s.get("next_in", 0.0))
	if wait <= 0.0:
		wait = _vs_rematch_delay()
	_vs_left = 0 if str(over.get("why", "")) == VS_FORFEIT else maxi(ceili(wait), 0)
	_vs_line = _net_row_line(_vs_series_text(), Chrome.COL_CYAN, 16)
	if _vs_next == 3 and order.size() == 2:
		_net_row_line(VS_GAME3_TEXT, Chrome.COL_TEXT_DIM, 14)
	if _vs_left > 0:
		_vs_timer = Timer.new()
		_vs_timer.name = "VsRematch"
		_vs_timer.wait_time = 1.0
		_vs_timer.one_shot = false
		_vs_timer.timeout.connect(_vs_tick)
		add_child(_vs_timer)
		_vs_timer.start()


func _vs_series_text() -> String:
	return _vs_head + (VS_NEXT_TEXT % [_vs_next, _vs_left] if _vs_left > 0 else "")


## Jede Sekunde: Countdown; bei 0 ruft der Host net.rematch() – abgebrochen, sobald der Endschirm geht (Lobby, Menü, Trennung)
func _vs_tick() -> void:
	if _leaving or not _end.visible:
		_vs_stop()
		return
	_vs_left = maxi(_vs_left - 1, 0)
	if _vs_left > 0:
		if _vs_line != null and is_instance_valid(_vs_line):
			_vs_line.text = _vs_series_text()
		return
	_vs_stop()
	if _net_is_host():
		_vs_rematch()


## Host: nächstes Spiel der Serie (net.rematch = zurück in die Lobby mit Merker, die Sitzung startet dort selbst – A8)
func _vs_rematch() -> void:
	var net = _net()
	if net == null or not net.has_method("rematch"):
		return
	if net.has_method("rematch_pending") and net.call("rematch_pending") == true:
		return
	var ok: Variant = net.call("rematch")
	if ok == true and not _leaving:
		net_to_lobby()   # falls niemand das Signal to_lobby an main gehängt hat (wie BACK TO LOBBY)


func _vs_stop() -> void:
	if _vs_timer != null and is_instance_valid(_vs_timer):
		_vs_timer.stop()
		_vs_timer.queue_free()
	_vs_timer = null


static func _vs_wins(wins: Variant, p: int) -> int:
	if not (wins is Dictionary):
		return 0
	return int((wins as Dictionary).get(str(p), (wins as Dictionary).get(p, 0)))


func _vs_next_game(s: Dictionary) -> int:
	var start: Variant = main.get("net_start") if main != null else null
	var cur: Variant = (start as Dictionary).get("series") if start is Dictionary else null
	if cur is Dictionary and int((cur as Dictionary).get("game", 0)) > 0:
		return int((cur as Dictionary)["game"]) + 1
	return int(s.get("game", 0)) + 1


## REMATCH_DELAY_S aus mp_tuning (0, wenn die Datei fehlt – dann kein Countdown, BACK TO LOBBY bleibt)
static func _vs_rematch_delay() -> float:
	if not ResourceLoader.exists(MP_TUNING_PATH):
		return 0.0
	var script: Variant = load(MP_TUNING_PATH)
	if not (script is Script):
		return 0.0
	return float((script as Script).get_script_constant_map().get("REMATCH_DELAY_S", 0.0))


# ==============================================================================
#  Versus 0.9 (E1) Nacharbeit (2026-11-22): PLATTE HINTER DEN ZEILEN DES VERSUS-ENDSCHIRMS
# ==============================================================================
## Auswahlringe und Kopfnummern der Agenten (3D, unter der Abdunklung END_DIM_ALPHA 0,55) schienen durch die kleinen Zeilen (Bild
## e1/endschirm_serie.png: „MATCH TIME“, „PLAYER 1 (YOU) KILLS 1“). Jetzt liegt hinter Grund, Zeit, Abrechnung und EndRows eine dezente
## dunkle Platte im Stil des Abrechnungskastens (EditorTheme.box, Rand fein). Gezeichnet im draw der Spalte (_end_column) VOR ihren
## Kindern: Sie wächst und flackert beim Einschalten (_set_end_power) mit und folgt jeder neuen Zeile (sort_children → Neuzeichnen).
## Angehängt aus _vs_end (Versus) und – Nacharbeit 2 (2026-11-22) – aus dem Koop-Zweig von _net_on_ended; der Einzelspieler-Endschirm
## bleibt unverändert. Einmal je MissionHud.
const VS_PLATE_PAD := Vector2(28.0, 10.0)
var _vs_plate: StyleBoxFlat = null


func _vs_plate_on() -> void:
	if _vs_plate != null or _end_column == null:
		return
	_vs_plate = EditorTheme.box(Color(EditorTheme.COL_PANEL, 0.74), Color(EditorTheme.COL_PANEL_EDGE, 0.55), 8, 1, 12.0)
	_end_column.draw.connect(_vs_draw_plate)
	if _end_column is Container:
		(_end_column as Container).sort_children.connect(_end_column.queue_redraw)
	_end_column.queue_redraw()


## Vom ersten bis zum letzten sichtbaren Textblock unter dem Titel (Grund, Zeit, Abrechnung, EndRows), so breit wie die Spalte + Rand
func _vs_draw_plate() -> void:
	var first: Control = null
	var last: Control = null
	for c: Control in [_end_text, _end_time, _end_rewards, _net_rows]:
		if c != null and is_instance_valid(c) and c.visible:
			if first == null:
				first = c
			last = c
	if first == null:
		return
	var top := first.position.y - VS_PLATE_PAD.y
	var bottom := last.position.y + last.size.y + VS_PLATE_PAD.y
	_end_column.draw_style_box(_vs_plate, Rect2(-VS_PLATE_PAD.x, top, _end_column.size.x + VS_PLATE_PAD.x * 2.0, bottom - top))


# ==============================================================================
#  Versus 0.9 (E1) Nacharbeit 2 (2026-11-22): LAGE DES ENDSCHIRMS FÜR DIE ENTER-ZEILE (chat_line.gd)
# ==============================================================================
## Die Enter-Zeile liegt auf Ebene 210 über dieser Ebene (40) und reichte ab ~7 Zeilen in die Knöpfe. Sie fragt beim Zeichnen
## end_rect() ab und weicht der Spalte aus. Einmal, wenn der Kasten steht (_on_end_shown), lässt _chat_relayout sie neu zeichnen –
## zu stehende Zeilen zeichnet sie sonst erst beim Ausblenden neu. Kein Code je Bild, keine Zufallszahl.
const CHAT_NODE := "ChatLine"   # Spiegel chat_line.NODE_NAME (Skript nicht laden)


## Fläche der Endschirm-Spalte samt Rand der Platte (VS_PLATE_PAD) in Leinwand-Einheiten – nach dem Layout, ohne die Skalierung des
## Einschaltens (_set_end_power). Rect2() = kein Endschirm.
func end_rect() -> Rect2:
	if _end == null or not _end.visible or _end_column == null or not is_instance_valid(_end_column):
		return Rect2()
	var parent := _end_column.get_parent_control()
	var origin: Vector2 = _end_column.position + (parent.global_position if parent != null else Vector2.ZERO)
	var column := Rect2(origin, _end_column.size).grow_individual(VS_PLATE_PAD.x, VS_PLATE_PAD.y, VS_PLATE_PAD.x, VS_PLATE_PAD.y)
	var report := _report_rect()   # VS PC 1.0 (E3) (2026-11-23): die Seitentafel BOT REPORT gehört dazu (10.2)
	return column.merge(report) if report.has_area() else column


func _chat_relayout() -> void:
	var chat := get_tree().root.get_node_or_null(CHAT_NODE) if is_inside_tree() else null
	if chat != null and chat.has_method("relayout"):
		chat.call("relayout")


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): ENDSCHIRM NACH TEAMS, KNÖPFE, VS PC (Vertrag scratchpad e2/VERTRAG.md 6.2, G10, G12)
# ==============================================================================
## over (MatchVersus._finish 5.6) trägt neu "winner_team" (0 = DRAW), "places" {"<team>": Platz}, "teams" {"<team>": [p…]}, "ffa",
## "sides", "cheats", "practice", "pay_factor" {"<p>": f}, "ranked"; rows[i] = [p, kills, losses, pay, team, place, cpu]. Fehlen die
## Felder (älterer Host), gilt der E1-Weg (jeder Spieler eine Seite, "winner" = Spieler).
##   KOPF     2 Teams VICTORY / DEFEAT / DRAW (Team-Vergleich), FFA „1ST PLACE“ … „4TH PLACE“; Grund wie bisher.
##   ZEILEN   2 Teams nach Team gruppiert (Kopf „TEAM A“ in Teamfarbe), FFA nach Platz („1ST · P3 …“); je Zeile „P1 (YOU) · 3 KILLS ·
##            1 LOSS“, CPU-Platz „P3 · CPU 7C21 · HARD · 2 KILLS · 2 LOSSES“ (Name und Stufe aus START – der einzige "bot"-Leser hier).
##   GELD     eigene „VERSUS PAYOUT +850 CR“; Faktor 0 / over.practice → „PRACTICE – NO PAYOUT“, over.cheats → „CHEATS USED – NO
##            PAYOUT“, 0 < f < 1 → „COMPUTER OPPONENTS · PAYOUT × 50 %“.
##   KNÖPFE   VS PC (_net_local): REMATCH (EndRematchButton, sofort, auch während der Serien-Uhr), CHANGE SETUP (EndSetupButton, wie
##            BACK TO LOBBY des Hosts), MAIN MENU (EndMenuButton → Hauptseite). Online: READY FOR NEXT (EndReadyButton, net.ready_next,
##            danach „READY 1/2“ aus next_changed – sind alle bereit, startet die Sitzung sofort), SHUFFLE TEAMS (EndShuffleButton, nur
##            Host, nur nach Serienende), BACK TO LOBBY (EndLobbyButton), MAIN MENU (EndMenuButton).
## mp_tuning (TEAM_COLORS, TEAM_LETTERS, LEVEL_WORDS, SERIES_WINS) erst hier per load() – also nur im Versus.
const VS_PC_RESTART_TEXT := "CONFIRM – BACK TO THE MATCH SETUP"
const VS_PRACTICE_TEXT := "PRACTICE – NO PAYOUT"
const VS_CHEATS_TEXT := "CHEATS USED – NO PAYOUT"
const VS_FACTOR_TEXT := "COMPUTER OPPONENTS · PAYOUT × %d %%"
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 3.3/3.6/4/6 (Trupp PARTIE): Platzbonus (FFA), HANDICAP je Platz in der Zeile,
## eigener HANDICAP-Faktor (MpTuning.TXT_PAY), IMPOSSIBLE+ als Stufenwort, TRY IMPOSSIBLE+? nach VSPC_TRY_WINS Siegen gegen IMPOSSIBLE
const VS_PLACE_BONUS_TEXT := "PLACE BONUS %s"
const VS_HCP_HEALTH_TEXT := "H %d %%"
const VS_HCP_AGENTS_TEXT := "+%d AGENTS"
const VS_PAY_TEXT := "PAY ×%.2f"          # Rückfall, wenn mp_tuning.TXT_PAY fehlt
const VS_LEVEL_PLUS := "impossible+"      # Rückfall, wenn mp_tuning.LEVEL_PLUS fehlt (nur Anzeige-/Kreisschlüssel)
const VS_LEVEL_PLUS_WORD := "IMPOSSIBLE+"
const VS_FIRST_TO_TEXT := "FIRST TO %d"
const VS_READY_TEXT := "READY %d/%d"
const VS_READY_WAIT_TEXT := "READY FOR NEXT  %d/%d"
const COL_TEAM_NONE := Color(0.55, 0.58, 0.62)
var _vs_tc := {}                  # Konstanten von mp_tuning (einmal gelesen)
var _vs_over: Dictionary = {}     # over des gezeigten Endschirms (Bereit-Zähler)
var _vs_ready_button: Button = null
var _vs_ready_me := false


## Lokale Sitzung VS PC? (main.net_local – die EINE Stelle mit diesem Wort in mission_hud, Freiliste _net_local|net_local|1)
func _net_local() -> bool:
	return main != null and main.get("net_local") == true


func _vs_const(key: String, fallback: Variant) -> Variant:
	if _vs_tc.is_empty() and ResourceLoader.exists(MP_TUNING_PATH):
		var script: Variant = load(MP_TUNING_PATH)
		if script is Script:
			_vs_tc = (script as Script).get_script_constant_map()
	return _vs_tc.get(key, fallback)


func _vs_team_color(t: int) -> Color:
	var cols: Variant = _vs_const("TEAM_COLORS", [])
	if cols is Array and t >= 1 and t <= (cols as Array).size() and (cols as Array)[t - 1] is Color:
		return (cols as Array)[t - 1]
	var grey: Variant = _vs_const("TEAM_GREY", COL_TEAM_NONE)
	return grey if grey is Color else COL_TEAM_NONE


func _vs_team_letter(t: int) -> String:
	var letters: Variant = _vs_const("TEAM_LETTERS", [])
	if letters is Array and t >= 1 and t <= (letters as Array).size():
		return str((letters as Array)[t - 1])
	return String.chr(64 + clampi(t, 1, 26))


static func _ordinal(n: int) -> String:
	match n:
		1:
			return "1ST"
		2:
			return "2ND"
		3:
			return "3RD"
	return "%dTH" % n


## Spieler eines Teams aus over.teams (aufsteigend); ohne Teamangaben die Spieler der Zeilen mit diesem Team, E1: [t]
func _vs_team_players(over: Dictionary, t: int) -> Array:
	var out: Array = []
	var teams: Variant = over.get("teams")
	if teams is Dictionary and not (teams as Dictionary).is_empty():
		var list: Variant = (teams as Dictionary).get(str(t), (teams as Dictionary).get(t, []))
		for v: Variant in (list as Array if list is Array else []):
			out.append(int(v))
	else:
		for value: Variant in _list(over.get("rows")):
			if value is Array and (value as Array).size() >= 1 and _vs_row_team(over, value) == t:
				out.append(int((value as Array)[0]))
	out.sort()
	return out


## Teams der Partie aufsteigend: over.teams, sonst Spalte 4 der Zeilen, sonst (E1) die Spieler selbst
func _vs_team_order(over: Dictionary) -> Array:
	var seen := {}
	var teams: Variant = over.get("teams")
	if teams is Dictionary and not (teams as Dictionary).is_empty():
		for k in (teams as Dictionary).keys():
			seen[int(k)] = true
	else:
		for value: Variant in _list(over.get("rows")):
			if value is Array and (value as Array).size() >= 1:
				seen[_vs_row_team(over, value)] = true
	var out: Array = seen.keys()
	out.sort()
	return out


## Team einer Zeile: rows[i][4], sonst aus over.teams, sonst (E1) der Spieler
func _vs_row_team(over: Dictionary, row: Array) -> int:
	if row.size() > 4:
		return int(row[4])
	var p := int(row[0])
	var teams: Variant = over.get("teams")
	if teams is Dictionary:
		for k in (teams as Dictionary).keys():
			var list: Variant = (teams as Dictionary)[k]
			for v: Variant in (list as Array if list is Array else []):
				if int(v) == p:
					return int(k)
	return p


## Eigenes Team: aus over (Teams/Zeilen), sonst der eigene Trupp, sonst (E1) die eigene Spielernummer
func _vs_my_team(over: Dictionary, me: int) -> int:
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() >= 1 and int((value as Array)[0]) == me:
			if (value as Array).size() > 4 or over.get("teams") is Dictionary:
				return _vs_row_team(over, value)
	if main != null and main.squad != null and main.squad.get("team") != null and over.has("winner_team"):
		return int(main.squad.team)
	return me


static func _vs_place_of(over: Dictionary, t: int) -> int:
	var places: Variant = over.get("places")
	if not (places is Dictionary):
		return 0
	return int((places as Dictionary).get(str(t), (places as Dictionary).get(t, 0)))


## Eigener Auszahlungsfaktor aus over.pay_factor (-1 = nicht angegeben, E1)
static func _vs_factor(over: Dictionary, me: int) -> float:
	var pf: Variant = over.get("pay_factor")
	if not (pf is Dictionary):
		return -1.0
	return float((pf as Dictionary).get(str(me), (pf as Dictionary).get(me, -1.0)))


## KOPF: 2 Teams VICTORY/DEFEAT/DRAW nach over.winner_team, FFA Platz; E1-over: Spielervergleich wie bisher
func _vs_title(over: Dictionary, me: int) -> void:
	var title := ""
	var col := COL_DRAW
	if over.has("winner_team"):
		var mine := _vs_my_team(over, me)
		var wt := int(over.get("winner_team", 0))
		if bool(over.get("ffa", false)):
			var place := _vs_place_of(over, mine)
			var sides := maxi(int(over.get("sides", _vs_team_order(over).size())), 2)
			if wt == 0 and place <= 1:   # MP-PRÜFUNG (2026-11-30): geteilter 1. Platz = DRAW wie in der Buchung (kein grüner Sieg)
				title = "DRAW"
			else:
				title = "%s PLACE" % _ordinal(maxi(place, 1))
				col = COL_WIN if place == 1 else (COL_FAIL if place >= sides else COL_DRAW)
		else:
			title = "DRAW" if wt == 0 else ("VICTORY" if wt == mine else "DEFEAT")
			col = COL_DRAW if wt == 0 else (COL_WIN if wt == mine else COL_FAIL)
	else:
		var winner := int(over.get("winner", 0))
		title = "DRAW" if winner == 0 else ("VICTORY" if winner == me else "DEFEAT")
		col = COL_DRAW if winner == 0 else (COL_WIN if winner == me else COL_FAIL)
	_end_title.text = title
	_end_title.add_theme_color_override("font_color", col)


## ZEILEN: 2 Teams nach Team gruppiert, FFA nach Platz
func _vs_rows(over: Dictionary, me: int) -> void:
	var rows: Array = []
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() >= 3:
			rows.append(value)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	if bool(over.get("ffa", false)):
		var ranked_rows: Array = []
		for r: Array in rows:
			var place := _vs_place_of(over, _vs_row_team(over, r))
			ranked_rows.append([place if place > 0 else 99, r])
		ranked_rows.sort_custom(func(a: Array, b: Array) -> bool:
			return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1][0]) < int(b[1][0])))
		for e: Array in ranked_rows:
			var r: Array = e[1]
			var head := _ordinal(int(e[0])) if int(e[0]) < 99 else "–"
			_net_row_line("%s · %s" % [head, _vs_row_text(r, me)], Chrome.COL_CYAN if int(r[0]) == me else Chrome.COL_TEXT, 17)
		return
	for t: int in _vs_team_order(over):
		var head := _net_row_line("TEAM %s" % _vs_team_letter(t), _vs_team_color(t), 15)
		head.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		for r: Array in rows:
			if _vs_row_team(over, r) == t:
				_net_row_line(_vs_row_text(r, me), Chrome.COL_CYAN if int(r[0]) == me else Chrome.COL_TEXT, 17)


## „P1 (YOU) · 3 KILLS · 1 LOSS“ bzw. CPU „P3 · CPU 7C21 · HARD · 2 KILLS · 2 LOSSES“
func _vs_row_text(r: Array, me: int) -> String:
	var p := int(r[0])
	var kills := int(r[1])
	var losses := int(r[2])
	var who := "P%d" % p
	var since := _vs_taken_text(p)   # VS PC 1.0 (E3) (2026-11-23): übernommener Platz „P2 (CPU SINCE 01:05)“ (10.5, Wort aus seat_tag)
	if since != "":
		who = since
	if p == me:
		who += " (YOU)"
	var cpu := _vs_cpu_info(p)
	if cpu != "":
		who += " · " + cpu
	var hcp := _vs_hcp_text(p)   # E4a (2026-11-23), 4: „H 125 %“, „+2 AGENTS“ (IMPOSSIBLE+ steht schon als Stufenwort da)
	if hcp != "":
		who += " · " + hcp
	return "%s · %d %s · %d %s" % [who, kills, "KILL" if kills == 1 else "KILLS", losses, "LOSS" if losses == 1 else "LOSSES"]


## CPU-Platz aus START: „CPU 7C21 · HARD“ (Name fertig aus START, Stufe aus "bot".level über mp_tuning.LEVEL_WORDS); Mensch ""
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K12: die Stufe zuerst aus dem Bericht im over (runner.net_end.bots.seats["<p>"].level =
## die GESPIELTE Stufe, nach einer Übernahme die des Computers), sonst wie bisher aus START. Ein übernommener Menschenplatz (kein "bot"
## im START, aber ein Platz im Bericht) bekommt nur das Stufenwort („P2 (CPU SINCE 01:00) · MEDIUM“). Der Name kommt weiter aus START.
func _vs_cpu_info(p: int) -> String:
	var played := _vs_played_level(p)
	var start: Variant = main.get("net_start") if main != null else null
	var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
	for e: Variant in (list as Array if list is Array else []):
		if not (e is Dictionary) or int((e as Dictionary).get("player", 0)) != p:
			continue
		if not (e as Dictionary).has("bot"):
			if played != "":
				return _vs_level_word(played)   # K12: übernommener Menschenplatz – nur das Stufenwort
			continue
		var bot: Variant = (e as Dictionary)["bot"]
		var level := played
		if level == "":
			level = str((bot as Dictionary).get("level", "")) if bot is Dictionary else ""
		if _vs_seat_plus(e as Dictionary, level):
			level = str(_vs_const("LEVEL_PLUS", VS_LEVEL_PLUS))   # E4a (2026-11-23), 4: „P2 · CPU 7C21 · IMPOSSIBLE+“
		var word := _vs_level_word(level)
		var name := str((e as Dictionary).get("name", "")).strip_edges().to_upper()
		return name + (" · " + word if word != "" else "")
	return ""


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K12: gespielte Stufe des Platzes aus runner.net_end → "bots" → "seats" → "<p>" → "level"
## (jede Stufe geprüft) – "" ohne Bericht bzw. ohne Eintrag
func _vs_played_level(p: int) -> String:
	var over: Variant = runner.get("net_end") if runner != null else null
	var bots: Variant = (over as Dictionary).get("bots") if over is Dictionary else null
	var seats: Variant = (bots as Dictionary).get("seats") if bots is Dictionary else null
	var seat: Variant = (seats as Dictionary).get(str(p)) if seats is Dictionary else null
	var level: Variant = (seat as Dictionary).get("level") if seat is Dictionary else null
	if level is String or level is StringName:
		return str(level)
	return ""


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K12: Stufenwort über mp_tuning.LEVEL_WORDS (sonst die Stufe in Großbuchstaben); "" bleibt ""
func _vs_level_word(level: String) -> String:
	if level == str(_vs_const("LEVEL_PLUS", VS_LEVEL_PLUS)):
		return str(_vs_const("LEVEL_PLUS_WORD", VS_LEVEL_PLUS_WORD))   # E4a (2026-11-23), 4
	var words: Variant = _vs_const("LEVEL_WORDS", {})
	return str((words as Dictionary).get(level, level.to_upper())) if words is Dictionary else level.to_upper()


## GELD: eigene Auszahlung bzw. die Gründe ohne Auszahlung (Vertrag e2 5.6/6.2)
func _vs_payout_lines(over: Dictionary, me: int) -> void:
	var pay := 0
	var have_row := false
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() >= 4 and int((value as Array)[0]) == me:
			pay = int((value as Array)[3])
			have_row = true
	var factor := _vs_factor(over, me)
	var cheats := bool(over.get("cheats", false))
	var practice := bool(over.get("practice", false)) or factor == 0.0
	if not cheats and not practice:
		if have_row:
			_net_row_line(VS_PAYOUT_TEXT % _credits_text(pay, true), COL_GOLD, 17)
			_vs_pay_parts_lines(over, me)   # E4a (2026-11-23), 3.3/6: „PLACE BONUS +600 CR“, „PAY ×0.67“
		# VS PC 1.0 (E3) (2026-11-23), 10.5: Faktorzeile, sobald ein Gegner Computer ist (25/50/100/150 %, gewichtet wie settle);
		# ohne Kennzeichen in den Zeilen (älterer Host) wie E2 nur bei 0 < f < 1
		if factor > 0.0 and (_vs_computer_foe(over, me) or factor < 1.0):
			_net_row_line(VS_FACTOR_TEXT % roundi(factor * 100.0), Chrome.COL_TEXT_DIM, 14)
	if practice:
		_net_row_line(VS_PRACTICE_TEXT, COL_GOLD, 16)
	if cheats:
		_net_row_line(VS_CHEATS_TEXT, COL_FAIL, 16)


## Serienkopf je Team: 1v1 „SERIES 1 – 0“ (E1), 2 Teams „SERIES A 1 – 0 B“, FFA „FIRST TO 2 · P1 1 · P3 1“
func _vs_series_head(over: Dictionary, s: Dictionary, order: Array) -> String:
	var wins: Variant = s.get("wins")
	if bool(over.get("ffa", false)) or order.size() > 2:
		var parts: PackedStringArray = [VS_FIRST_TO_TEXT % int(s.get("target", _vs_const("SERIES_WINS", 2)))]
		for t: int in order:
			var w := _vs_wins(wins, t)
			if w > 0:
				var players := _vs_team_players(over, t)
				parts.append("%s %d" % ["P%d" % int(players[0]) if players.size() == 1 else _vs_team_letter(t), w])
		return " · ".join(parts)
	if order.size() < 2:
		return VS_SERIES_TEXT % [_vs_wins(wins, 1), _vs_wins(wins, 2)]
	var a: int = order[0]
	var b: int = order[1]
	if not over.has("teams") or (_vs_team_players(over, a).size() <= 1 and _vs_team_players(over, b).size() <= 1):
		return VS_SERIES_TEXT % [_vs_wins(wins, a), _vs_wins(wins, b)]
	return "SERIES %s %d – %d %s" % [_vs_team_letter(a), _vs_wins(wins, a), _vs_wins(wins, b), _vs_team_letter(b)]


## Serie vorbei (oder keine)? – SHUFFLE TEAMS nur dann
static func _vs_series_done(over: Dictionary) -> bool:
	var series: Variant = over.get("series")
	if not (series is Dictionary) or (series as Dictionary).is_empty():
		return true
	return bool((series as Dictionary).get("over", false))


## KNÖPFE des Versus-Endschirms (siehe Abschnittskopf)
func _vs_buttons(row: HBoxContainer, over: Dictionary) -> void:
	_vs_over = over
	_vs_ready_me = false
	_vs_ready_button = null
	if _net_local():
		var rematch := _end_button(row, "REMATCH", _vs_rematch_now)
		rematch.name = "EndRematchButton"
		_primary(rematch)
		_vs_try_button(row)   # VS PC 1.0 (E3) (2026-11-23): TRY <STUFE>? nach der Serie gegen CPU (10.3)
		_net_lobby_button = _end_button(row, "CHANGE SETUP", _net_lobby_pressed)
		_net_lobby_button.name = "EndSetupButton"
		var menu := _end_button(row, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
		menu.name = "EndMenuButton"
		_end_first = rematch
		return
	_vs_ready_button = _end_button(row, "READY FOR NEXT", _vs_ready_pressed)
	_vs_ready_button.name = "EndReadyButton"
	_primary(_vs_ready_button)
	if _net_is_host() and _vs_series_done(over):
		var shuffle := _end_button(row, "SHUFFLE TEAMS", _vs_shuffle_pressed)
		shuffle.name = "EndShuffleButton"
	_net_lobby_button = _end_button(row, "BACK TO LOBBY", _net_lobby_pressed)
	_net_lobby_button.name = "EndLobbyButton"
	var menu := _end_button(row, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
	menu.name = "EndMenuButton"
	_end_first = _vs_ready_button
	var net = _net()
	if net != null and (net as Object).has_signal("next_changed") and not (net as Object).is_connected("next_changed", _vs_on_next):
		(net as Object).connect("next_changed", _vs_on_next)
	var now: Variant = (net as Object).get("next_ready") if net != null else null
	if now is Array and not (now as Array).is_empty():
		_vs_on_next(now)


## VS PC: REMATCH sofort (auch während der Serien-Uhr)
func _vs_rematch_now() -> void:
	if _leaving or (_end.visible and not _end_live):
		return
	_vs_stop()
	HoloSounds.play(HoloSounds.BUTTON)
	_vs_rematch()


## Online: READY FOR NEXT – die Sitzung sammelt (Host) bzw. meldet an den Host; sind alle nicht gegangenen Menschen bereit, startet sie
func _vs_ready_pressed() -> void:
	if _leaving or (_end.visible and not _end_live) or _vs_ready_me:
		return
	var net = _net()
	if net == null or not (net as Object).has_method("ready_next"):
		return
	_vs_ready_me = true
	HoloSounds.play(HoloSounds.BUTTON)
	(net as Object).call("ready_next")
	if _vs_ready_button != null and is_instance_valid(_vs_ready_button):
		_vs_ready_button.disabled = true
		_vs_ready_button.text = VS_READY_TEXT % [1, _vs_humans()]


## next_changed(ready) der Sitzung (beide Rollen): „READY 1/2“ – ready = Spielernummern, die bereit sind
func _vs_on_next(ready) -> void:
	if _vs_ready_button == null or not is_instance_valid(_vs_ready_button):
		return
	var n := (ready as Array).size() if ready is Array else 0
	var me := _net_me()
	if ready is Array:
		for v: Variant in ready:
			if int(v) == me:
				_vs_ready_me = true
	if _vs_ready_me:
		_vs_ready_button.disabled = true
		_vs_ready_button.text = VS_READY_TEXT % [maxi(n, 1), _vs_humans()]
	elif n > 0:
		_vs_ready_button.text = VS_READY_WAIT_TEXT % [n, _vs_humans()]


## Zahl der nicht gegangenen Menschen (Nenner von READY n/m): Zeilen ohne CPU-Kennzeichen (rows[i][6], nur Anzeige) minus Gegangene
func _vs_humans() -> int:
	var left := {}
	var net = _net()
	var players: Variant = (net as Object).get("players") if net != null else null
	for e: Variant in (players as Array if players is Array else []):
		if e is Dictionary and bool((e as Dictionary).get("left", false)):
			left[int((e as Dictionary).get("player", 0))] = true
	var n := 0
	for value: Variant in _list(_vs_over.get("rows")):
		if not (value is Array) or (value as Array).is_empty():
			continue
		var r: Array = value
		if (r.size() > 6 and bool(r[6])) or left.has(int(r[0])):
			continue
		n += 1
	return maxi(n, 1)


## Host, nach Serienende: Teams der Plätze 2–4 drehen und neue Serie (net.shuffle_rematch → zurück in die Lobby, Auto-START)
func _vs_shuffle_pressed() -> void:
	if _leaving or (_end.visible and not _end_live):
		return
	var net = _net()
	if net == null or not (net as Object).has_method("shuffle_rematch"):
		return
	HoloSounds.play(HoloSounds.BUTTON)
	_vs_stop()
	var ok: Variant = (net as Object).call("shuffle_rematch")
	if ok == true and not _leaving:
		net_to_lobby()   # falls niemand das Signal to_lobby an main gehängt hat (wie REMATCH)


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23): BOT REPORT, TRY HARD?, BOT FELT, ÜBERNAHME, ELO, FREIHALTE-FLÄCHEN, SPALTENKAPPUNG
#  (Vertrag scratchpad e3/VERTRAG.md 10.2–10.5, 11 (b) (c))
# ==============================================================================
## BOT REPORT   Seitentafel EndBotReport rechts neben der Endschirm-Spalte: Kopf „BOT REPORT“, Schrift 12, höchstens 14 Zeilen aus
##              over.bots.lines (MatchVersus legt den Bericht des Directors dort ab), am Zeilenanfang ein Streifen in der Teamfarbe des
##              erstgenannten Platzes, „P<eigene Nummer>“ → „YOU“. Die Spalte rückt dafür nach links (CenterContainer rechts kürzer);
##              stehen ≥ 4 Knöpfe in der Reihe, werden sie schmaler (COMPACT_BUTTON_W). Gehört zu end_rect() und keep_out().
## TRY HARD?    nur VS PC (_net_local): EndTryButton „TRY <STUFE>?“ nach net.vspc_trend() – wins ≥ VSPC_TRY_WINS → nächsthöhere Stufe,
##              losses ≥ VSPC_TRY_LOSSES → nächstniedrigere (MpTuning.next_level; an den Enden "" = kein Knopf, nach IMPOSSIBLE erst mit
##              HANDICAP in E4). Klick: net.set_cpu_levels(stufe) (neue Serie) → net.rematch() wie REMATCH.
## BOT FELT     nur VS PC, einmal je Endschirm, nur mit Computer in den Zeilen: Zeile EndFelt „BOT FELT:“ + EndFelt_too_easy/right/too_hard
##              → main.match_log.note_felt(v) (has_method), danach „THANKS“.
## ÜBERNAHME    over.takeover {"<p>": Sekunde ab GO}: die Zeile des Platzes beginnt mit „P2 (CPU SINCE 01:05)“ – das Wort liefert
##              net.seat_tag(p) (kein Text-Literal hier, Vertrag 1.2).
## ELO          nur VS PC: „CPU HARD 1200 · YOU 1012“ = seat_tag des stärksten Computer-Gegners, LEVEL_WORDS, LEVEL_ELO und die
##              vspc_elo des Profils NACH der Buchung (MatchVersus bucht vor dem Endschirm).
## 11 (c)       Ist die Spalte höher als Bildhöhe − 32 px: Titel 58 → 42, Schrift der Zeilen − 2 (nur im Versus).
## Kein Code je Bild, keine Zufallszahl; mp_tuning nur per load() (_vs_const/_vs_tuning) – also nur im Versus.
const Profiles = preload("res://scripts/mission/profiles.gd")
const END_TITLE_SIZE := 58
const END_TITLE_SMALL := 42
const END_FIT_MARGIN := 32.0
const REPORT_W := 330.0
const REPORT_MARGIN := 18.0
const REPORT_GAP := 16.0
const REPORT_SIZE := 12
const REPORT_MAX := 14
const REPORT_STRIP := Vector2(3.0, 13.0)
const COMPACT_BUTTON_W := 160.0
const FELT_CHOICES := [["too_easy", "TOO EASY"], ["right", "RIGHT"], ["too_hard", "TOO HARD"]]
const LEVELS_ORDER := ["easy", "medium", "hard", "impossible"]   # Spiegel MpTuning.LEVELS (nur Rückfall ohne mp_tuning)
const TXT_REPORT := "BOT REPORT"
const TXT_FELT := "BOT FELT:"
const TXT_THANKS := "THANKS"
const TXT_TRY := "TRY %s?"
const TXT_SINCE := "P%d (%s SINCE %02d:%02d)"
const TXT_ELO := "%s %s %d · YOU %d"
var us_end_build := 0                  # µs des letzten Endschirm-Aufbaus im Mehrspieler/VS PC (11 a – der Treiber liest es)
var _obj_rect := Rect2()               # Zieltafel wie zuletzt gezeichnet (Leinwand), Rect2() = keine
var _bot_report: PanelContainer = null
var _report_rows: VBoxContainer = null
var _report_on := false                # die Seitentafel gehört zum gezeigten Endschirm
var _vs_try_level := ""                # Stufe des TRY-Knopfs ("" = kein Knopf)
var _vs_felt_label: Label = null
var _vs_felt_done := false
var _vs_tscript: Script = null         # mp_tuning.gd (per load, für next_level)


## Freihalte-Flächen für die Enter-Zeile (chat_line, 11 b) in Leinwand-Einheiten: die Zieltafel wie zuletzt gezeichnet (nur, solange
## sie zu sehen ist), die Endschirm-Spalte samt Platte und die Seitentafel BOT REPORT. [] = nichts frei zu halten.
func keep_out() -> Array:
	var out: Array = []
	if _objectives != null and _objectives.visible and _objectives.modulate.a > 0.01 and _obj_rect.has_area():
		out.append(_obj_rect)
	if _end != null and _end.visible and _end_column != null and is_instance_valid(_end_column):
		var parent := _end_column.get_parent_control()
		var origin: Vector2 = _end_column.position + (parent.global_position if parent != null else Vector2.ZERO)
		var column := Rect2(origin, _end_column.size).grow_individual(VS_PLATE_PAD.x, VS_PLATE_PAD.y, VS_PLATE_PAD.x, VS_PLATE_PAD.y)
		if column.has_area():
			out.append(column)
	var report := _report_rect()
	if report.has_area():
		out.append(report)
	return out


## Fläche der Seitentafel (Leinwand) oder Rect2(), wenn sie nicht steht
func _report_rect() -> Rect2:
	if _bot_report == null or not is_instance_valid(_bot_report) or not _bot_report.visible:
		return Rect2()
	if _end == null or not _end.visible:
		return Rect2()
	return _bot_report.get_global_rect()


func _end_fonts_reset() -> void:
	if _end_title != null:
		_end_title.add_theme_font_size_override("font_size", END_TITLE_SIZE)


## 11 (c) und Knopfbreite: nach dem Aufbau (Spalte samt Knöpfen) – Mindesthöhe der Spalte gegen das Bild
func _vs_fit_column(buttons: HBoxContainer) -> void:
	if _end_column == null or not is_instance_valid(_end_column):
		return
	if _report_on and buttons != null and buttons.get_child_count() >= 4:
		for child: Node in buttons.get_children():
			if child is Button:
				(child as Button).custom_minimum_size.x = COMPACT_BUTTON_W
	var view_h := _end.size.y if _end != null and _end.size.y > 0.0 else get_viewport().get_visible_rect().size.y
	if _end_column.get_combined_minimum_size().y <= view_h - END_FIT_MARGIN:
		return
	_end_title.add_theme_font_size_override("font_size", END_TITLE_SMALL)
	if _net_rows == null or not is_instance_valid(_net_rows):
		return
	for child: Node in _net_rows.get_children():
		if child is Label:
			var label := child as Label
			label.add_theme_font_size_override("font_size", maxi(label.get_theme_font_size("font_size") - 2, 9))


## Wort des Platzes aus der Sitzung (net.seat_tag: das Computer-Wort für Computer- und übernommene Plätze, sonst leer)
func _vs_seat_tag(p: int) -> String:
	var net = _net()
	if net == null or not (net as Object).has_method("seat_tag"):
		return ""
	return str((net as Object).call("seat_tag", p))


## „P2 (CPU SINCE 01:05)“ für einen übernommenen Platz (over.takeover des gezeigten Endschirms), sonst ""
func _vs_taken_text(p: int) -> String:
	var over: Variant = runner.get("net_end") if runner != null else null
	var taken: Variant = (over as Dictionary).get("takeover") if over is Dictionary else null
	if not (taken is Dictionary):
		return ""
	var at: Variant = (taken as Dictionary).get(str(p), (taken as Dictionary).get(p))
	if at == null or not (at is int or at is float):
		return ""
	var tag := _vs_seat_tag(p)
	if tag == "":
		return ""
	var s := maxi(int(at), 0)
	return TXT_SINCE % [p, tag, s / 60, s % 60]


## Zeilen mit Computer-Kennzeichen (rows[i][6]) oder ein Bericht des Directors?
static func _vs_has_computer(over: Dictionary) -> bool:
	if over.get("bots") is Dictionary:
		return true
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() > 6 and bool((value as Array)[6]):
			return true
	return false


## Ein GEGNER-Platz mit Computer-Kennzeichen (rows[i][6], aus START wie settle)?
func _vs_computer_foe(over: Dictionary, me: int) -> bool:
	var mine := _vs_my_team(over, me)
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() > 6 and bool((value as Array)[6]) and _vs_row_team(over, value) != mine:
			return true
	return false


## Team eines Spielers aus over.teams (0 = unbekannt)
static func _vs_team_of(over: Dictionary, p: int) -> int:
	var teams: Variant = over.get("teams")
	if teams is Dictionary:
		for k in (teams as Dictionary).keys():
			for v: Variant in _list((teams as Dictionary)[k]):
				if int(v) == p:
					return int(k)
	return 0


## Stärkster Computer-Gegner aus START: [Platz, Stufe] oder [] (Endschirm-Zeile – "bot" liest mission_hud nur hier und in _vs_cpu_info)
func _vs_strongest_foe(over: Dictionary, me: int) -> Array:
	var start: Variant = main.get("net_start") if main != null else null
	var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
	var mine := _vs_my_team(over, me)
	var order: Variant = _vs_const("LEVELS", LEVELS_ORDER)
	var levels: Array = order if order is Array else LEVELS_ORDER
	var best: Array = []
	var best_rank := -2
	for e: Variant in (list as Array if list is Array else []):
		if not (e is Dictionary) or not (e as Dictionary).has("bot"):
			continue
		var d: Dictionary = e
		var p := int(d.get("player", 0))
		if int(d.get("team", p)) == mine:
			continue
		var info: Variant = d["bot"]
		var level := str((info as Dictionary).get("level", "")) if info is Dictionary else ""
		var rank := levels.find(level)
		if rank > best_rank:
			best_rank = rank
			best = [p, level]
	return best


## ELO-ZEILE (nur VS PC): „CPU HARD 1200 · YOU 1012“
func _vs_elo_line(over: Dictionary, me: int) -> void:
	if not _net_local():
		return
	var strongest := _vs_strongest_foe(over, me)
	if strongest.is_empty():
		return
	var p := int(strongest[0])
	var level := str(strongest[1])
	var tag := _vs_seat_tag(p)
	if tag == "":
		return
	var words: Variant = _vs_const("LEVEL_WORDS", {})
	var word := str((words as Dictionary).get(level, level.to_upper())) if words is Dictionary else level.to_upper()
	var elos: Variant = _vs_const("LEVEL_ELO", {})
	var their := int((elos as Dictionary).get(level, 0)) if elos is Dictionary else 0
	var rec := Profiles.vspc_record(Profiles.active())
	_net_row_line(TXT_ELO % [tag, word, their, int(rec.get("elo", 0))], Chrome.COL_TEXT_DIM, 14)


## mp_tuning.gd per load() (einmal) oder null
func _vs_tuning() -> Script:
	if _vs_tscript == null and ResourceLoader.exists(MP_TUNING_PATH):
		var s: Variant = load(MP_TUNING_PATH)
		_vs_tscript = s if s is Script else null
	return _vs_tscript


static func _vs_script_has(s: Script, fname: String) -> bool:
	if s == null:
		return false
	for m: Dictionary in s.get_script_method_list():
		if str(m.get("name", "")) == fname:
			return true
	return false


## Nächste Stufe auf- bzw. abwärts: MpTuning.next_level, sonst die Reihenfolge LEVELS; "" an den Enden
func _vs_next_level(level: String, up: bool) -> String:
	var script := _vs_tuning()
	if _vs_script_has(script, "next_level"):
		return str(script.call("next_level", level, up))
	var order: Variant = _vs_const("LEVELS", LEVELS_ORDER)
	var levels: Array = order if order is Array else LEVELS_ORDER
	var i := levels.find(level)
	if i < 0:
		return ""
	var j := i + (1 if up else -1)
	return str(levels[j]) if j >= 0 and j < levels.size() else ""


## TRY HARD? (nur VS PC, aus _vs_buttons nach REMATCH)
func _vs_try_button(row: HBoxContainer) -> void:
	_vs_try_level = ""
	var net = _net()
	if net == null or not (net as Object).has_method("vspc_trend") or not (net as Object).has_method("set_cpu_levels"):
		return
	var trend: Variant = (net as Object).call("vspc_trend")
	if not (trend is Dictionary):
		return
	var d: Dictionary = trend
	var level := str(d.get("level", ""))
	if level == "":
		return
	var pick := ""
	if int(d.get("wins", 0)) >= int(_vs_const("VSPC_TRY_WINS", 2)):
		pick = _vs_next_level(level, true)
		# E4a (2026-11-23), 4: über IMPOSSIBLE gibt es nur noch „IMPOSSIBLE+“ (sichtbar 125 % Gesundheit, UNRANKED) – nicht, wenn die
		# Gegner es schon spielen
		if pick == "" and level == "impossible" and not _vs_foes_plus():
			pick = str(_vs_const("LEVEL_PLUS", VS_LEVEL_PLUS))
	elif int(d.get("losses", 0)) >= int(_vs_const("VSPC_TRY_LOSSES", 3)):
		pick = _vs_next_level(level, false)
	if pick == "":
		return
	_vs_try_level = pick
	var word := _vs_level_word(pick)   # E4a (2026-11-23): auch „IMPOSSIBLE+“
	var button := _end_button(row, TXT_TRY % word, _vs_try_pressed)
	button.name = "EndTryButton"


## Klick auf TRY <STUFE>?: alle Computer-Gegner auf die Stufe (neue Serie), dann wie REMATCH
func _vs_try_pressed() -> void:
	if _leaving or (_end.visible and not _end_live) or _vs_try_level == "":
		return
	var net = _net()
	if net == null or not (net as Object).has_method("set_cpu_levels"):
		return
	_vs_stop()
	HoloSounds.play(HoloSounds.BUTTON)
	if (net as Object).call("set_cpu_levels", _vs_try_level) != true:
		return
	_vs_rematch()


## BOT FELT (nur VS PC, einmal je Endschirm) – letzte Zeile in EndRows
func _vs_felt(over: Dictionary) -> void:
	_vs_felt_label = null
	_vs_felt_done = false
	if not _net_local() or not _vs_has_computer(over):
		return
	var row := HBoxContainer.new()
	row.name = "EndFelt"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_net_end_rows().add_child(row)
	_net_rows.visible = true
	_vs_felt_label = _report_label(TXT_FELT, 13, Chrome.COL_TEXT_DIM)
	_vs_felt_label.name = "EndFeltLabel"
	_vs_felt_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_vs_felt_label)
	for item: Array in FELT_CHOICES:
		var button := Button.new()
		button.name = "EndFelt_" + str(item[0])
		button.text = str(item[1])
		button.custom_minimum_size = Vector2(88.0, 28.0)
		button.add_theme_font_size_override("font_size", 12)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_vs_felt_pressed.bind(str(item[0])))
		row.add_child(button)


func _vs_felt_pressed(v: String) -> void:
	if _leaving or (_end.visible and not _end_live) or _vs_felt_done:
		return
	_vs_felt_done = true
	var mlog: Variant = main.get("match_log") if main != null else null
	if mlog != null and is_instance_valid(mlog) and (mlog as Object).has_method("note_felt"):
		(mlog as Object).call("note_felt", v)
	HoloSounds.play(HoloSounds.BUTTON)
	if _vs_felt_label == null or not is_instance_valid(_vs_felt_label):
		return
	_vs_felt_label.text = TXT_THANKS
	var row := _vs_felt_label.get_parent()
	if row == null:
		return
	for child: Node in row.get_children():
		if child is Button:
			(child as Button).disabled = true
			(child as Button).visible = false


## BOT REPORT – Seitentafel rechts neben der Spalte (siehe Abschnittskopf); ohne Zeilen weg und die Spalte wieder mittig
func _vs_report(over: Dictionary, me: int) -> void:
	_report_on = false
	var center: Control = _end_column.get_parent() as Control if _end_column != null else null
	var lines: Array = []
	var bots: Variant = over.get("bots")
	if bots is Dictionary:
		for v: Variant in _list((bots as Dictionary).get("lines")):
			var t := str(v).strip_edges()
			if t != "":
				lines.append(t)
	if lines.is_empty():
		if _bot_report != null and is_instance_valid(_bot_report):
			_bot_report.visible = false
		if center != null:
			center.offset_right = 0.0
		return
	if lines.size() > REPORT_MAX:
		lines.resize(REPORT_MAX)
	_report_build()
	for child: Node in _report_rows.get_children():
		_report_rows.remove_child(child)
		child.queue_free()
	var view: Vector2 = _end.size if _end.size.x > 0.0 else get_viewport().get_visible_rect().size
	var width := minf(REPORT_W, view.x * 0.3)
	var font: Font = _bot_report.get_theme_font("font", "Label")
	var you: RegEx = RegEx.create_from_string("\\bP%d\\b" % me) if me >= 1 else null
	var who: RegEx = RegEx.create_from_string("\\bP(\\d)\\b")
	_report_rows.add_child(_report_label(TXT_REPORT, 13, Chrome.COL_CYAN_DIM))
	var text_w := width - 24.0 - REPORT_STRIP.x - 6.0
	var row_h := (font.get_height(REPORT_SIZE) if font != null else 15.0) + 2.0
	var room := view.y - END_FIT_MARGIN - 48.0
	var used := 0.0
	for line: Variant in lines:
		var text := str(line)
		var found: RegExMatch = who.search(text)
		var p := int(found.get_string(1)) if found != null else 0
		if you != null:
			text = you.sub(text, "YOU", true)
		var parts: PackedStringArray = _wrap(font, text, text_w, REPORT_SIZE) if font != null else PackedStringArray([text])
		if used + parts.size() * row_h > room:
			break
		used += parts.size() * row_h
		_report_rows.add_child(_report_line(parts, _vs_team_color(_vs_team_of(over, p))))
	_bot_report.custom_minimum_size = Vector2(width, 0.0)
	_bot_report.offset_left = -(width + REPORT_MARGIN)
	_bot_report.offset_right = -REPORT_MARGIN
	_bot_report.offset_top = 0.0
	_bot_report.offset_bottom = 0.0
	_bot_report.visible = true
	_report_on = true
	if center != null:
		center.offset_right = -(width + REPORT_MARGIN + REPORT_GAP)


## Seitentafel einmal anlegen: rechts verankert, senkrecht mittig, wächst nach links und nach oben/unten
func _report_build() -> void:
	if _bot_report != null and is_instance_valid(_bot_report):
		return
	_bot_report = PanelContainer.new()
	_bot_report.name = "EndBotReport"
	_bot_report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_report.add_theme_stylebox_override("panel", EditorTheme.box(Color(EditorTheme.COL_PANEL, 0.74),
		Color(EditorTheme.COL_PANEL_EDGE, 0.55), 8, 1, 12.0))
	_bot_report.anchor_left = 1.0
	_bot_report.anchor_right = 1.0
	_bot_report.anchor_top = 0.5
	_bot_report.anchor_bottom = 0.5
	_bot_report.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_bot_report.grow_vertical = Control.GROW_DIRECTION_BOTH
	_bot_report.visible = false
	_end.add_child(_bot_report)
	_report_rows = VBoxContainer.new()
	_report_rows.name = "EndBotReportRows"
	_report_rows.add_theme_constant_override("separation", 3)
	_report_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_report.add_child(_report_rows)


func _report_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 3)
	return label


## Eine Berichtszeile: Streifen in Teamfarbe, daneben der (umbrochene) Text
func _report_line(parts: PackedStringArray, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip := ColorRect.new()
	strip.color = color
	strip.custom_minimum_size = REPORT_STRIP
	strip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(strip)
	row.add_child(_report_label("\n".join(parts), REPORT_SIZE, Chrome.COL_TEXT))
	return row


# ==============================================================================
#  E4a (2026-11-23): HANDICAP, IMPOSSIBLE+, PLATZBONUS (Vertrag scratchpad e4/VERTRAG.md 3.3, 3.6, 4, 6) – reine Anzeige
# ==============================================================================

## HANDICAP eines Platzes aus START players[i].handicap {health, agents} ({} ohne HANDICAP bzw. ohne Eintrag)
func _vs_seat_hcp(p: int) -> Dictionary:
	var start: Variant = main.get("net_start") if main != null else null
	var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
	for e: Variant in (list as Array if list is Array else []):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == p:
			var h: Variant = (e as Dictionary).get("handicap")
			return (h as Dictionary) if h is Dictionary else {}
	return {}


## Spielt dieser START-Platz „IMPOSSIBLE+“? (Stufe impossible + 125 % ohne Zusatzagenten; mp_tuning.is_plus, sonst dieselbe Regel)
func _vs_seat_plus(e: Dictionary, level: String) -> bool:
	if level != "impossible":
		return false
	var h: Variant = e.get("handicap")
	var hd: Dictionary = h if h is Dictionary else {}
	var health := int(hd.get("health", 100))
	var agents := int(hd.get("agents", 0))
	var script := _vs_tuning()
	if _vs_script_has(script, "is_plus"):
		return bool(script.call("is_plus", level, health, agents))
	return health == 125 and agents == 0


## „H 125 %“ und/oder „+2 AGENTS“ für einen Platz mit HANDICAP; "" ohne – und ohne „H“ für IMPOSSIBLE+ (das Stufenwort sagt es)
func _vs_hcp_text(p: int) -> String:
	var hd := _vs_seat_hcp(p)
	if hd.is_empty():
		return ""
	var health := int(hd.get("health", 100))
	var agents := int(hd.get("agents", 0))
	var out: PackedStringArray = []
	var plus := false
	var start: Variant = main.get("net_start") if main != null else null
	var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
	for e: Variant in (list as Array if list is Array else []):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == p and (e as Dictionary).get("bot") is Dictionary:
			plus = _vs_seat_plus(e as Dictionary, str(((e as Dictionary)["bot"] as Dictionary).get("level", "")))
	if health != 100 and not plus:
		out.append(VS_HCP_HEALTH_TEXT % health)
	if agents > 0:
		out.append(VS_HCP_AGENTS_TEXT % agents)
	return " · ".join(out)


## Spielt ein Gegner des lokalen Spielers schon „IMPOSSIBLE+“? (START – dann kein TRY IMPOSSIBLE+?)
func _vs_foes_plus() -> bool:
	var start: Variant = main.get("net_start") if main != null else null
	var list: Variant = (start as Dictionary).get("players") if start is Dictionary else null
	var me := _vs_local_player()
	var mine := 0
	for e: Variant in (list as Array if list is Array else []):
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == me:
			mine = int((e as Dictionary).get("team", me))
	for e: Variant in (list as Array if list is Array else []):
		if not (e is Dictionary) or not ((e as Dictionary).get("bot") is Dictionary):
			continue
		var d: Dictionary = e
		if int(d.get("team", int(d.get("player", 0)))) == mine:
			continue
		if _vs_seat_plus(d, str((d["bot"] as Dictionary).get("level", ""))):
			return true
	return false


## Eigener Platz (Sitzung local_player, sonst der eigene Trupp, sonst 1)
func _vs_local_player() -> int:
	var net = _net()
	var lp: Variant = (net as Object).get("local_player") if net != null else null
	if lp != null and int(lp) > 0:
		return int(lp)
	var sq: Variant = main.get("squad") if main != null else null
	return int(sq.player) if sq != null and is_instance_valid(sq) else 1


## Teile der eigenen Auszahlung (over.pay_parts["<me>"] von MatchVersus.settle): „PLACE BONUS +600 CR“ (nur mit Platzbonus, ab 3 Seiten)
## und der eigene HANDICAP-Faktor „PAY ×0.67“ (nur < 1)
func _vs_pay_parts_lines(over: Dictionary, me: int) -> void:
	var parts: Variant = over.get("pay_parts")
	var mine: Variant = (parts as Dictionary).get(str(me), (parts as Dictionary).get(me)) if parts is Dictionary else null
	if not (mine is Dictionary):
		return
	var bonus := int((mine as Dictionary).get("place_bonus", 0))
	if bonus > 0:
		_net_row_line(VS_PLACE_BONUS_TEXT % _credits_text(bonus, true), COL_GOLD, 15)
	var hf := float((mine as Dictionary).get("hcp", 1.0))
	if hf < 0.995:
		_net_row_line(str(_vs_const("TXT_PAY", VS_PAY_TEXT)) % hf, Chrome.COL_TEXT_DIM, 14)


# ==============================================================================
#  ONSLAUGHT (2026-11-24): END RUN IM PAUSENMENÜ UND ENDSCHIRM (Vertrag scratchpad onslaught/VERTRAG.md 5, 6, 7, S4)
# ==============================================================================
## END RUN    _add_end_run (EIN Aufruf aus _rebuild_pause_buttons, Netz-Zweig nach SETTINGS – gilt lokal wie online): Knopf PauseEndRun nur,
##            wenn der Partie-Knoten „MatchOnslaught“ (main.get_node_or_null) request_end hat; Rückfrage ONS_END_CONFIRM (zweiter Druck),
##            dann request_end() und die Pause zu (lokal läuft der Baum weiter). Der Knoten entsteht erst bei GO, die Knöpfe schon beim
##            attach – _ons_pause_check (aus _open_pause) baut sie darum einmal neu, sobald er steht, und zeigt eine laufende Stimmrunde
##            als „END RUN · 1/2“ (ons_score().end_votes). Die Regel (alle verbliebenen Menschen) zählt MatchOnslaught.
## ENDSCHIRM  _ons_end aus _net_on_ended bei over.kind "onslaught" (beide Rollen): Titel OVERRUN (rot) bzw. RUN ENDED (cyan), Zeile
##            „WAVE 9 · 112 KILLS · 14:32“, darunter der Bestwert – gold NEW BEST! bzw. FIRST RECORD, sonst grau „BEST 130 KILLS ·
##            WAVE 10“ (Vergleich mit ons_score().best, den MatchOnslaught bei GO aus dem EIGENEN Profil las; mit Cheats nie ein neuer).
##            Zeilen: Abschüsse nach Art („PUNKS 41 · POLICE 30 · MILITIA 28 · CHURCH 11 · RIVALS 3 · SPIDERS 1“, Nullen weg), im Koop
##            die Rangliste aus over.rows („#1 P2 (YOU) · 61 KILLS · 1 LOST  TOP GUN“, eigene Zeile cyan, Gegangene grau mit LEFT), die
##            eigene Auszahlung „ONSLAUGHT PAYOUT +1,920 CR“ bzw. rot „CHEATS – NO RECORD, NO PAYOUT“. Knöpfe wie die Serie: lokal PLAY
##            AGAIN (EndRematchButton, primär = _vs_rematch_now) · CHANGE SETUP (EndSetupButton) · MAIN MENU (EndMenuButton); online
##            READY FOR NEXT (EndReadyButton) · BACK TO LOBBY (EndLobbyButton) · MAIN MENU. Keine Zufallszahl, kein Code je Bild.
const ONS_NODE := "MatchOnslaught"
const ONS_END_RUN_TEXT := "END RUN"
const ONS_END_CONFIRM := "END THE RUN AND KEEP YOUR SCORE?"
const ONS_VOTES_TEXT := "END RUN · %d/%d"
const ONS_OVERRUN_TEXT := "OVERRUN"
const ONS_ENDED_TEXT := "RUN ENDED"
const ONS_LINE_TEXT := "WAVE %d · %d %s · %s"
const ONS_NEW_BEST_TEXT := "NEW BEST!"
const ONS_FIRST_TEXT := "FIRST RECORD"
const ONS_BEST_TEXT := "BEST %d %s · WAVE %d"
const ONS_PAYOUT_TEXT := "ONSLAUGHT PAYOUT %s"
const ONS_CHEATS_TEXT := "CHEATS – NO RECORD, NO PAYOUT"
const ONS_ROW_TEXT := "#%d P%d%s · %d %s · %d LOST"
const ONS_TOP_GUN := "TOP GUN"
const ONS_LEFT := "LEFT"
## Abschussliste: Anzeigewort und die Arten aus over.by_kind (Reihenfolge wie im Vertrag 7)
const ONS_KIND_ROWS := [["PUNKS", ["punk"]], ["POLICE", ["police"]], ["MILITIA", ["soldier"]], ["CHURCH", ["zealot", "priest"]],
		["RIVALS", ["rival_agent"]], ["SPIDERS", ["spider"]]]
const ONS_RECORD_SIZE := 20


## Partie-Knoten „MatchOnslaught“ unter main (null ohne Onslaught-Partie)
func _ons_node() -> Node:
	if main == null or not is_instance_valid(main) or not (main is Node):
		return null
	var n: Node = (main as Node).get_node_or_null(ONS_NODE)
	return n if n != null and is_instance_valid(n) else null


func _ons_score() -> Dictionary:
	var ons := _ons_node()
	if ons == null or not ons.has_method("ons_score"):
		return {}
	var s: Variant = ons.call("ons_score")
	return s if s is Dictionary else {}


## Pausenmenü (aus _rebuild_pause_buttons, Netz-Zweig): END RUN unter SETTINGS – nur mit Onslaught-Partie
func _add_end_run(column: VBoxContainer) -> void:
	var ons := _ons_node()
	if ons == null or not ons.has_method("request_end"):
		return
	var button := _confirm_button(column, ONS_END_RUN_TEXT, _ons_end_run, ONS_END_CONFIRM)
	button.name = "PauseEndRun"
	_ons_votes_label(button)


## Zweiter Druck auf END RUN: Stimme abgeben (solo endet der Lauf sofort), Pause zu – lokal läuft der Baum weiter
func _ons_end_run() -> void:
	if _leaving:
		return
	var ons := _ons_node()
	if ons != null and ons.has_method("request_end"):
		ons.call("request_end")
	HoloSounds.play(HoloSounds.BUTTON)
	_resume()


## Beim Öffnen der Pause: steht die Onslaught-Partie, aber noch kein END RUN (Knöpfe vor GO gebaut) → einmal neu bauen; Stimmenstand
func _ons_pause_check() -> void:
	if not _is_net() or _pause == null:
		return
	var ons := _ons_node()
	if ons == null or not ons.has_method("request_end"):
		return
	var button := _pause.find_child("PauseEndRun", true, false) as Button
	if button == null:
		_rebuild_pause_buttons()
		button = _pause.find_child("PauseEndRun", true, false) as Button
	if button != null:
		_ons_votes_label(button)


## „END RUN“ bzw. während einer Stimmrunde „END RUN · 1/2“ (ons_score().end_votes {have, need}); die Rückfrage stellt diesen Text wieder her
func _ons_votes_label(button: Button) -> void:
	var text := ONS_END_RUN_TEXT
	var votes: Variant = _ons_score().get("end_votes")
	if votes is Dictionary:
		var have := int((votes as Dictionary).get("have", 0))
		var need := int((votes as Dictionary).get("need", 0))
		if have > 0 and need > 1:
			text = ONS_VOTES_TEXT % [have, need]
	button.set_meta("label", text)
	if _armed != button:
		button.text = text


## ENDSCHIRM (aus _net_on_ended, beide Rollen; Zeilen sind dort schon geleert)
func _ons_end(over: Dictionary, seconds: int) -> void:
	var me := _net_me()
	_end_fonts_reset()
	var overrun := str(over.get("why", "")) == "OVERRUN"
	_end_title.text = ONS_OVERRUN_TEXT if overrun else ONS_ENDED_TEXT
	_end_title.add_theme_color_override("font_color", COL_FAIL if overrun else Chrome.COL_CYAN)
	var kills := int(over.get("team_kills", 0))
	var clock := "%d:%02d" % [seconds / 60, seconds % 60]
	_end_text.text = ONS_LINE_TEXT % [maxi(int(over.get("wave", 0)), 1), kills, "KILL" if kills == 1 else "KILLS", clock]
	_end_text.visible = true
	_ons_record_line(over)
	_fill_rewards({}, false)
	_ons_kind_line(over)
	_ons_rank_lines(over, me)
	_ons_payout_line(over, me)
	_vs_plate_on()
	var rows := _net_end_rows()
	rows.visible = rows.get_child_count() > 0
	var buttons: HBoxContainer = _end.find_child("EndButtons", true, false)
	for child in buttons.get_children():
		buttons.remove_child(child)
		child.queue_free()
	_ons_buttons(buttons, over)
	_vs_fit_column(buttons)
	_show_end()


## Bestwert unter der Zeile (_end_time): gold NEW BEST!/FIRST RECORD, sonst grau der alte Bestwert; ohne Angabe (kein Knoten) leer
func _ons_record_line(over: Dictionary) -> void:
	var s := _ons_score()
	var text := ""
	var gold := false
	if s.has("best"):
		var raw: Variant = s["best"]
		var best: Dictionary = raw if raw is Dictionary else {}
		var cheats := bool(over.get("cheats", false))
		if not cheats and best.is_empty():
			text = ONS_FIRST_TEXT
			gold = true
		elif not cheats and _ons_beats(over, best):
			text = ONS_NEW_BEST_TEXT
			gold = true
		elif not best.is_empty():
			var bk := int(best.get("kills", 0))
			text = ONS_BEST_TEXT % [bk, "KILL" if bk == 1 else "KILLS", int(best.get("wave", 0))]
	_end_time.text = text
	_end_time.visible = text != ""
	_end_time.add_theme_color_override("font_color", COL_GOLD if gold else Chrome.COL_TEXT_DIM)
	_end_time.add_theme_font_size_override("font_size", ONS_RECORD_SIZE if gold else 15)


## Besser als der Bestwert: mehr Team-Abschüsse, bei Gleichstand die höhere Welle (Vertrag 5)
static func _ons_beats(over: Dictionary, best: Dictionary) -> bool:
	var kills := int(over.get("team_kills", 0))
	var bk := int(best.get("kills", 0))
	return kills > bk or (kills == bk and int(over.get("wave", 0)) > int(best.get("wave", 0)))


## Abschüsse nach Art aus over.by_kind (Zeloten und Priester = CHURCH), Nullen weg
func _ons_kind_line(over: Dictionary) -> void:
	var raw: Variant = over.get("by_kind")
	if not (raw is Dictionary):
		return
	var by: Dictionary = raw
	var parts: PackedStringArray = []
	for row: Array in ONS_KIND_ROWS:
		var n := 0
		for k: String in row[1]:
			n += int(by.get(k, 0))
		if n > 0:
			parts.append("%s %d" % [row[0], n])
	if not parts.is_empty():
		_net_row_line(" · ".join(parts), Chrome.COL_TEXT, 15)


## Koop-Rangliste aus over.rows [[p, name, kills, losses, pay, rank, left]] (nach Rang) – solo keine
func _ons_rank_lines(over: Dictionary, me: int) -> void:
	var rows: Array = []
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() >= 4:
			rows.append(value)
	if rows.size() < 2:
		return
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var ra := int(a[5]) if a.size() > 5 and int(a[5]) > 0 else 99
		var rb := int(b[5]) if b.size() > 5 and int(b[5]) > 0 else 99
		return ra < rb or (ra == rb and int(a[0]) < int(b[0])))
	for i in rows.size():
		var r: Array = rows[i]
		var p := int(r[0])
		var kills := int(r[2])
		var rank := int(r[5]) if r.size() > 5 and int(r[5]) > 0 else i + 1
		var left := r.size() > 6 and bool(r[6])
		var text := ONS_ROW_TEXT % [rank, p, " (YOU)" if p == me else "", kills, "KILL" if kills == 1 else "KILLS", int(r[3])]
		if left:
			text += "  " + ONS_LEFT
		elif rank == 1 and kills > 0:
			text += "  " + ONS_TOP_GUN
		var col: Color = Chrome.COL_TEXT_DIM if left else (Chrome.COL_CYAN if p == me else Chrome.COL_TEXT)
		_net_row_line(text, col, 16)


## Eigene Auszahlung (over.rows[i][4]) bzw. CHEATS – NO RECORD, NO PAYOUT
func _ons_payout_line(over: Dictionary, me: int) -> void:
	if bool(over.get("cheats", false)):
		_net_row_line(ONS_CHEATS_TEXT, COL_FAIL, 16)
		return
	for value: Variant in _list(over.get("rows")):
		if value is Array and (value as Array).size() >= 5 and int((value as Array)[0]) == me:
			_net_row_line(ONS_PAYOUT_TEXT % _credits_text(int((value as Array)[4]), true), COL_GOLD, 17)
			return


## Knöpfe wie die Serie (_vs_rematch_now, _vs_ready_pressed/_vs_on_next, _net_lobby_pressed): lokal PLAY AGAIN · CHANGE SETUP · MAIN MENU,
## online READY FOR NEXT · BACK TO LOBBY · MAIN MENU
func _ons_buttons(row: HBoxContainer, over: Dictionary) -> void:
	_vs_over = over
	_vs_ready_me = false
	_vs_ready_button = null
	var menu: Button = null
	if _net_local():
		var again := _end_button(row, "PLAY AGAIN", _vs_rematch_now)
		again.name = "EndRematchButton"
		_primary(again)
		_net_lobby_button = _end_button(row, "CHANGE SETUP", _net_lobby_pressed)
		_net_lobby_button.name = "EndSetupButton"
		menu = _end_button(row, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
		menu.name = "EndMenuButton"
		_end_first = again
		return
	_vs_ready_button = _end_button(row, "READY FOR NEXT", _vs_ready_pressed)
	_vs_ready_button.name = "EndReadyButton"
	_primary(_vs_ready_button)
	_net_lobby_button = _end_button(row, "BACK TO LOBBY", _net_lobby_pressed)
	_net_lobby_button.name = "EndLobbyButton"
	menu = _end_button(row, "MAIN MENU", _leave.bind(_to_menu, HoloSounds.CANCEL))
	menu.name = "EndMenuButton"
	_end_first = _vs_ready_button
	var session = _net()
	if session != null and (session as Object).has_signal("next_changed") \
			and not (session as Object).is_connected("next_changed", _vs_on_next):
		(session as Object).connect("next_changed", _vs_on_next)
	var now: Variant = (session as Object).get("next_ready") if session != null else null
	if now is Array and not (now as Array).is_empty():
		_vs_on_next(now)
