extends CanvasLayer
## intro_screen.gd – DER VERBINDUNGSAUFBAU VOR DEM SPIEL: „INITIATING DRONE CONNECTION“ und der dazugehörige Ton,
## während main.gd die Stadt baut. Seit 2026-10-05 im Look des Holo-Projektormenüs (Nutzerwunsch: „alles muss super
## smooth ineinander laufen, das Laden muss optisch passen“ – das grüne Brückenfoto davor war ein Stilbruch). Das Bild
## selbst ist scripts/ui/loading/loading_view.gd (Holo-Weltkugel mit der Missionsstadt, Titel in Holo-Schrift, Kasten
## mit den Verbindungsschritten); dieser Knoten führt den Ablauf, den Ton, den Vorhang und das Aufdecken ins Spiel.
##
## Warum das überhaupt nötig ist: main._build_world() blockiert den Hauptfaden in großen Stufen, in denen Godot kein
## Bild zeichnet. Ohne diesen Schirm sähe man in dieser Zeit Schwarz bzw. ein eingefrorenes Bild.
##
## ABLAUF (main.gd)
##   begin()            Bild einhängen. Kam der Start aus dem Menü, ist das erste Bild genau das letzte der Kamerafahrt
##                      (launch_sequence.gd baut dasselbe LoadingView, die Kugel übernimmt deren Uhr). Ton an.
##   run_connection()   Vorhang heben (RETRY, Editor – siehe VORHANG) und abwarten, Titel und Missionszeile eintippen,
##                      Stadt aufschalten. Erst danach baut main – alles, was sich hier ohne Uhr bewegt, ist dann fertig.
##   set_stage()        Schritt und Balken (main.gd zwischen den Baustufen)
##   finish(ctx)        alles erledigt, kurz stehen, ruhige Bilder abwarten, dann ZOOM INS SPIEL (siehe unten, ~6,5 s) –
##                      oder mit ctx.skip_zoom das schlichte AUFDECKEN (~0,8 s): Schrift und Kasten klappen zur
##                      Mittellinie, die Kugel blitzt, eine Blende öffnet sich von der Kugelmitte ins Spiel. Danach Ton
##                      aus, alles frei, Signal finished; main ruft erst dann mission_runner.begin().
##
## ZOOM INS SPIEL (Nutzerwunsch 2026-10-05: „'INITIATING DRONE CONNECTION' zeigt im Hintergrund eine Weltkugel. Nach dem
## Laden reinzoomen bis zur Stadt“). Das Bild (loading_view.set_zoom) zentriert die Kugel, rastet die Stadt ein und
## stürzt senkrecht auf sie zu, durch Dunst und Wolken; ein Holo-Raster landet. Unter den Wolken blendet das ECHTE Spiel
## ein, das längst dahinter gezeichnet wird: Die Spielkamera steht schon seit Beginn von finish im Regie-Modus
## (camera_rig.begin_cinematic, wie cutscene_player.gd) DESCENT_FROM Meter senkrecht über dem KERN DER KARTE (RAHMUNG:
## steht der Trupp am Kartenrand, zeigte das Bild sonst halb leeren Boden) – die Kosten der neuen Lage (Pipelines,
## Sichtweiten) fallen so unter das stehende Ladebild. Ab dem Übergang sinkt sie in DESCENT_TIME auf genau den Spielblick
## (Pivot auf der Etage des Trupps, Zoom/Drehung von vorher, Neigung des Spiels) und gibt ab (end_cinematic); der Pivot
## wandert dabei mit der Höhe zum Trupp. Tempo von Höhe und Drehung hängen am Übergang aneinander (LoadingView.
## dive_log_rate/dive_roll_rate; das Tempo der Höhe geht als ground.rate mit, danach rast der Staub im Bild). Das
## Raster liegt auf den Straßen: Rasterstadt = Blockraster (Straßenmitten), freie Karte = die echten Mittellinien,
## Häuser und der Feldrand (_map_info/_pick_map). In der Höhe ist der Nebel ausgedünnt
## (sonst sähe man aus 200 m nur Dunst) und das Sichtfeld weiter; beides kommt beim Landen genau zurück.
## Klick, Enter, Esc oder Leertaste springen ans Ende. Alles läuft nach der Uhr, aber höchstens MAX_STEP je Bild: Ein
## Ruckler verlangsamt kurz, statt die Kamera springen zu lassen.
## NACHZÜGLER DES SPRUNGS: Der Sprung ist nach einem Bild durch, die Eingabe danach sofort frei – der zweite Klick eines
## Doppelklicks kam so schon im Spiel an (Doppelklick = Laufbefehl, rennen), ein zweites Esc öffnete das Pausenmenü bzw.
## übersprang gleich die Eröffnungssequenz. Darum schluckt der Schirm nach einem Sprung SKIP_SWALLOW_MS lang weitere
## Klicks und Sprungtasten und gibt sich erst danach frei (zeichnet dann nichts mehr). Er hängt sich dafür in finish ans
## Ende von main: _input läuft in umgekehrter Baumreihenfolge, die Zwischensequenz (unter dem Runner) käme sonst zuerst.
##
## ERÖFFNUNGSSEQUENZ (ctx.opening_cutscene): Startet die Mission mit einer Zwischensequenz, blendet das HUD NICHT ein –
## sonst stünde es eine Sekunde da und verschwände dann schlagartig unter den Balken (Fensterlauf 2026-10-05). Es bleibt
## unsichtbar, bis die Sequenz es übernommen hat (main.hud aus) oder GUARD_MS vergangen sind; dafür lebt dieser Knoten
## nach finished noch kurz weiter (zeichnet nichts mehr).
##
## Der TON läuft während des Blockierens weiter, weil Godot ihn in einem eigenen Faden mischt. Das Bild steht dann –
## darum ist es so gebaut, dass JEDER eingefrorene Stand gut aussieht (siehe Kopf von loading_view.gd).
##
## VORHANG (transition_curtain.gd): Nach RETRY, NEXT MISSION oder einem Testlauf aus dem Editor kommt die Szene hinter
## dem Vorhang. Der Schirm hebt ihn, sobald sein erstes Bild steht, und WARTET, bis er ganz weg ist – ein halb gehobener
## Vorhang hinge sonst den ganzen ersten Baublock über dem Bild.
##
## HUD: Ab finish bekommen die Ebenen main.hud und main.mission_hud je ein CanvasModulate (Alpha 0 → 1, wirkt auf die
## ganze Ebene, ohne das modulate einzelner Knoten anzufassen, die ihr eigenes Ein-/Ausblenden haben). Danach wird es
## wieder entfernt.
##
## ---------------------------------------------------------------------------------------------------
## ALLE FRISTEN HIER LAUFEN ÜBER Time.get_ticks_msec(), NICHT ÜBER AUFSUMMIERTE _process-DELTAS.
## Das ist an diesem Schirm der wichtigste Punkt überhaupt: Godot DECKELT das delta, damit ein einzelnes
## langes Bild nicht die Physik überrollt. Gemessen stand die Summe der Deltas bei 3,7 Sekunden, während
## real 27,4 vergangen waren – und das Bild, in dem die Shader der ganzen Stadt übersetzt werden, dauerte
## real 9,05 Sekunden und meldete delta = 8 ms.
## Jede Frist auf Deltas ist damit wertlos, und jede Prüfung „war dieses Bild schnell?“ bekommt auf Deltas
## die falsche Antwort. Die Bilddauer wird hier deshalb selbst aus der Uhr gebildet (_frame_ms).
## ---------------------------------------------------------------------------------------------------
##
## ÖFFENTLICH
##   signal finished                                  nach Zoom/Aufdecken, unmittelbar vor queue_free (bzw. der HUD-Wache
##                                                    oder dem Schlucken der Sprung-Nachzügler)
##   func begin() -> void
##   func run_connection() -> void                    (async)
##   func set_stage(text: String, progress: float) -> void   progress 0..1, −1 = Stand behalten
##   func finish(ctx := {}) -> void                   (async) Zoom oder Aufdecken, gibt sich danach selbst frei.
##       ctx (alles optional, fehlt etwas, wird es aus main gelesen):
##         camera_rig        main.camera_rig
##         squad_center      Vector3, Mitte des Trupps (sonst squad.selection_center())
##         city              WorldCities-Eintrag {key, name, lat, lon} (sonst die Stadt aus der Mission bzw. London)
##         opening_cutscene  bool, eine START-Regel spielt eine Zwischensequenz (sonst aus main.mission gelesen)
##         skip_zoom         bool, nur aufdecken (Editor F5; sonst main.from_editor)

signal finished

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Config = preload("res://scripts/config.gd")
const LoadingView = preload("res://scripts/ui/loading/loading_view.gd")
const TransitionCurtain = preload("res://scripts/ui/transition_curtain.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
## Freie Karte (Straßen fürs Raster, Spielfeld für die Rahmung) – über die Brücke, ohne preload der Freiform-Module
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")

const TEXT := LoadingView.TITLE
## Vorhang: so lange wird höchstens auf sein Verschwinden gewartet (er hebt sich in 0,45 s)
const CURTAIN_WAIT_MS := 1500
## Notbremse für Eintippen und Aufschalten (normal ≈ 1,6 s; die Schrift tippt über _process-Deltas)
const SETTLE_TIMEOUT_MS := 4000
## Nach finish: so lange steht „ESTABLISHED“ mit vollem Balken mindestens da …
const READY_HOLD_MS := 380
## … und aufgedeckt wird erst nach so vielen ruhigen Bildern hintereinander (Aufdecken mitten in einem Ruckler sähe
## nach Absturz aus). Das schwere erste Bild der Welt fängt main._settle_world ab, hier nur noch der Rest.
const CALM_FRAME_MS := 50
const CALM_FRAMES := 3
const CALM_TIMEOUT_MS := 1500
## HUD: blendet im Aufdecken ab diesem Anteil von HUD_FADE_END ein (die Welt kommt zuerst), fertig bei HUD_FADE_END s
const HUD_FADE_FROM := 0.42
const HUD_FADE_END := 1.05
const AUDIO_FADE := 0.9

## ZOOM INS SPIEL – die Spielkamera (siehe Kopf; das Bild selbst: LoadingView.ZOOM_*/DIVE_*)
const DESCENT_FROM := 210.0       # Abstand beim Übergang (m): senkrecht über dem Trupp, gut drei Blöcke im Bild
const DESCENT_PITCH := 89.0       # fast senkrecht (set_view klemmt bei 89,9)
const DESCENT_FOV := 56.0         # Sichtfeld in der Höhe (Grad) – zieht beim Sinken auf das des Spiels zusammen
const DESCENT_TIME := 2.35        # vorher 1,9 (Nutzer 2026-10-06: „etwas langsamer in die Welt zoomen“)
const DESCENT_YAW := 20.0         # so weit dreht die Kamera beim Sinken noch (Grad) – das Rollen des Sturzflugs läuft aus
const DESCENT_TILT_FROM := 0.08   # das Neigen auf den Spielwinkel beginnt bei diesem Anteil des Abstiegs
const FOG_MIN := 0.12             # Nebel in der Höhe höchstens auf diesen Anteil ausgedünnt
## Raster: vier Zellen je Block, jede vierte Linie = Straßenmitte ((k + ½) × BLOCK_SPACING, city_builder.gd)
const GRID_CELL_M := Config.BLOCK_SPACING / 4.0
## RAHMUNG (Fensterlauf dead_end 2026-10-05: Trupp am Kartenrand, Überblendung und Abstieg zeigten mehr als halb leeren
## Boden außerhalb der Karte): Der Startpivot rückt vom Trupp zum Kern der Karte, bis das Bild am Übergang möglichst voll
## Karte ist – in FRAME_STEPS Schritten geprüft, der Trupp bleibt dabei im inneren FRAME_KEEP des Bildes (Zielklammern).
## Im Abstieg wandert der Pivot zum Trupp, im Gleichschritt mit der Höhe; DRIFT_LEAD > 1 = etwas voraus, sonst rutschte
## der Trupp beim Sinken erst nach außen (die Kamera kommt ihm schneller nahe, als sie hinüberschwenkt).
const FRAME_STEPS := 12
const FRAME_KEEP := 0.8
const DRIFT_LEAD := 1.6
## Freie Karte: Mittellinien fürs Raster auf so viel Abweichung (m) vereinfacht – Kurven brauchen sonst Hunderte Strecken
const ROAD_SIMPLIFY := 0.35
const HUD_IN := 0.55              # HUD blendet in den letzten so vielen Sekunden des Abstiegs ein
const ZOOM_AUDIO_FADE := 3.4      # der Zoom dauert jetzt ~6,5 s – das Rauschbett trägt den Sturzflug länger
## Höchstens so viel Zeit je Bild (s): Ein Ruckler verlangsamt kurz, statt einen Sprung zu zeigen
const MAX_STEP := 0.06
## Eröffnungssequenz: so lange bleibt das HUD höchstens unsichtbar und wartet auf sie, dann blendet es in GUARD_FADE ein
const GUARD_MS := 1200
const GUARD_FADE := 0.3
## Nach einem Sprung so lange weitere Klicks und Sprungtasten schlucken (siehe NACHZÜGLER DES SPRUNGS im Kopf) – länger
## als der Abstand der zwei Klicks eines Doppelklicks, kürzer als jede bewusste neue Eingabe
const SKIP_SWALLOW_MS := 350

## DER RUF KOMMT NIE ZWEIMAL: Startet die Mission aus dem Menü, ruft schon die Kamerafahrt ins Hologramm
## (scripts/ui/holo/launch_sequence.gd) „initiating drone connection“ – dieselbe Datei. Ist er dort ganz
## durchgelaufen, legt sie einen Zeitstempel unter diesem Schlüssel ab; der Schirm lässt seinen Ruf dann weg
## (das Rauschbett bleibt). Nur ein frischer Stempel zählt – ein liegengebliebener (Mission ließ sich nicht
## laden, zurück ins Menü) darf einen späteren Start nicht stumm machen.
const VOICE_META := "sw2_launch_voice"
const VOICE_HANDOVER_MS := 6000

var _view: LoadingView
var _player: AudioStreamPlayer      # der Ruf, einmal
var _bed: AudioStreamPlayer         # Rauschen darunter, als Schleife
var _handed_over := false           # der Ruf kam schon aus der Kamerafahrt des Menüs (VOICE_META)

var _shown_at := 0     # Uhrzeit beim Einhängen (ms)
var _tick := 0         # Uhrzeit des letzten _process
var _frame_ms := 0     # ECHTE Dauer des letzten Bildes (siehe Kopf der Datei)
var _frames := 0       # eigene Bildzählung, siehe _next_frames
var _finishing := false
var _hud_fades: Array[CanvasModulate] = []

var _skippable := false   # Klick/Enter/Esc springen ans Ende (nur während finish)
var _skip := false
var _opening := false     # Mission beginnt mit einer Zwischensequenz: HUD bleibt aus (siehe Kopf)
var _plan := {}           # Zoom: Spielkamera und ihr Ziel (_zoom_plan); leer = schlicht aufdecken
var _rig_held: Node3D     # Spielkamera, solange sie hier im Regie-Modus steht
var _fov_game := 40.0     # Sichtfeld des Spiels, kommt beim Abgeben zurück
var _env: Environment     # Nebel der Spielwelt (_thin_fog)
var _fog_base := 0.0
var _fog_set := -1.0
var _vfog_base := 0.0
var _vfog_set := -1.0
var _guard_ms := -1       # HUD-Wache nach finished (Eröffnungssequenz): Beginn, −1 = keine
var _guard_fade_ms := -1
var _swallow_until := -1  # nach einem Sprung: bis zu dieser Uhrzeit (ms) Klicks/Sprungtasten schlucken, −1 = nie
var _free_pending := false   # abgegeben, wartet nur noch das Schlucken ab (_process gibt frei)


func _init() -> void:
	name = "IntroScreen"
	layer = 200   # über allem, auch über HUD und Auswahlfenstern (unter dem Vorhang, 1000)
	# Läuft auch über einem angehaltenen Baum weiter: main wartet auf finish() – hinge die Bildzählung, hinge der Start
	process_mode = Node.PROCESS_MODE_ALWAYS


## Bild einhängen und Ton starten. Missionszeile und Stadt kommen aus main (mission, from_editor) – ohne Mission ist es
## das freie Spiel. Mehrfach aufrufbar (set_stage vor begin baut das Bild selbst).
func begin() -> void:
	if _view != null or _finishing:
		return   # nach finish gibt es kein Bild mehr – ein später set_stage baute sonst ein neues auf
	_shown_at = Time.get_ticks_msec()
	var main := get_parent()
	var mission := {}
	var test_run := false
	if main != null:
		var data: Variant = main.get("mission")
		if data is Dictionary:
			mission = data
		var editor_run: Variant = main.get("from_editor")
		test_run = editor_run is bool and editor_run
	var faction := PlayerFaction.current
	_view = LoadingView.new(faction, LoadingView.info_for(mission, faction, test_run))
	# Klicks gehören nicht dem halbfertigen Spiel darunter (HUD-Knöpfe stehen schon, bevor die Welt läuft)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	# Uhr der Kugel aus der Kamerafahrt übernehmen: dann ist dieses erste Bild genau ihr letztes
	_view.adopt_clock()
	_apply_match_info()   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Partie-Zeilen, falls main sie vor begin() gesetzt hat (sonst nichts)

	# ZWEI Tonspuren. Das Bett läuft als Schleife, solange der Schirm steht – der Aufbau dauert länger als
	# jede der beiden Dateien, und Stille mitten im Laden klänge wie ein Absturz. Der Ruf liegt darüber und
	# kommt genau einmal.
	_bed = _make_player("Hintergrund", Config.SFX_INTRO_BACKGROUND_PATH, true, Config.INTRO_BACKGROUND_DB)
	_handed_over = _voice_handed_over()
	if not _handed_over:
		_player = _make_player("Verbindungston", Config.SFX_DRONE_CONNECT_PATH, false, 0.0)


## Hat die Kamerafahrt des Menüs den Ruf eben schon ganz gespielt? (Stempel wird dabei verbraucht – siehe VOICE_META)
static func _voice_handed_over() -> bool:
	if not Engine.has_meta(VOICE_META):
		return false
	var stamp: Variant = Engine.get_meta(VOICE_META)
	Engine.remove_meta(VOICE_META)
	return stamp is int and Time.get_ticks_msec() - int(stamp) < VOICE_HANDOVER_MS


## Ein Tonkanal des Schirms – oder null, wenn die Datei fehlt. FEHLT SIE, LÄUFT DER SCHIRM TROTZDEM:
## Ein Spiel, das nicht startet, weil eine WAV fehlt, wäre ein schlechter Tausch für einen Klang.
func _make_player(bezeichnung: String, pfad: String, schleife: bool, db: float) -> AudioStreamPlayer:
	var stream := AudioLoader.load_stream(pfad)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.name = bezeichnung
	player.stream = AudioLoader.looped(stream) if schleife else stream
	player.volume_db = db
	add_child(player)
	player.play()
	return player


## Vorhang heben und abwarten, dann Titel und Missionszeile eintippen und die Stadt aufschalten.
## Der Aufrufer baut ERST DANACH die Stadt. Das letzte Abwarten ist entscheidend: Der fertige Stand muss noch gezeichnet
## werden, bevor der Hauptfaden blockiert, sonst hinge ein Zwischenstand die ganze Ladezeit über auf dem Schirm.
func run_connection() -> void:
	if _view == null:
		begin()
	await _next_frames(1)   # das erste Bild steht (unter dem Vorhang, falls einer liegt)
	var start := Time.get_ticks_msec()
	while _curtain_present() and Time.get_ticks_msec() - start < CURTAIN_WAIT_MS:
		TransitionCurtain.lift(get_tree())   # hebt sich nur einmal; während eines Wechsels nimmt er kein Heben an
		await _next_frames(1)
	_view.type_in()
	while not _view.settled() and Time.get_ticks_msec() - start < SETTLE_TIMEOUT_MS:
		await _next_frames(1)
	await _next_frames(1)


## Stand des Aufbaus: neue Zeile im Kasten (gleicher Text = nur der Balken), progress < 0 = Balken behalten
func set_stage(text: String, progress: float) -> void:
	if _view == null:
		begin()
	if _view != null:
		_view.set_stage(text, progress)


## Liegt der Vorhang (transition_curtain.gd) noch an der Wurzel? Erst wenn er ganz weg ist, darf gebaut werden.
func _curtain_present() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var curtain := tree.root.get_node_or_null(TransitionCurtain.NODE_NAME)
	return curtain != null and not curtain.is_queued_for_deletion()


## Wartet, bis _process so viele weitere Male gelaufen ist.
## GEZÄHLT WIRD SELBST, statt process_frame einfach mehrfach abzuwarten: Wer sich WÄHREND der Auslösung
## dieses Signals erneut darauf anmeldet, kommt unter Umständen noch in derselben Runde wieder dran –
## zwei Wartepunkte hintereinander liefen dann beide im selben Bild durch.
func _next_frames(count: int) -> void:
	var ziel := _frames + count
	while _frames < ziel:
		await get_tree().process_frame


## Die Welt steht und läuft (main._settle_world). Stand voll zeigen, ruhige Bilder abwarten, dann ZOOM ins Spiel (oder
## schlicht aufdecken, siehe Kopf und ctx dort). Alles nach der Uhr. Danach ist nichts mehr übrig: Bild, Töne, Kamera im
## Regie-Modus, Nebel, Sichtfeld und HUD-Blenden sind zurückgegeben, finished kommt unmittelbar vor queue_free (mit
## Eröffnungssequenz: vor der kurzen HUD-Wache).
func finish(ctx := {}) -> void:
	if _finishing:
		return
	_finishing = true
	if _view == null or not is_inside_tree():
		finished.emit()
		queue_free()
		return
	_opening = _opening_cutscene(ctx)
	_plan = _zoom_plan(ctx)
	# Ans Ende von main: Sprung und Nachzügler (_input) kommen so vor allen anderen Knoten an (siehe Kopf)
	var parent := get_parent()
	if parent != null:
		parent.move_child(self, -1)
	_view.complete()
	_skippable = true
	# HUD ab jetzt unsichtbar (der Schirm deckt es noch) – es kommt erst am Ende des Zooms bzw. Aufdeckens
	_hud_fade_begin()
	if not _plan.is_empty():
		var city: Variant = ctx.get("city")
		if city is Dictionary:
			_view.set_city(city)
		# Kamera SCHON JETZT in die Höhe: Was die neue Lage kostet, fällt unter das stehende Ladebild
		_hold_camera()
	var start := Time.get_ticks_msec()
	var calm := 0
	while Time.get_ticks_msec() - start < CALM_TIMEOUT_MS and not _skip:
		await _next_frames(1)
		calm = calm + 1 if _frame_ms <= CALM_FRAME_MS else 0
		if calm >= CALM_FRAMES and Time.get_ticks_msec() - start >= READY_HOLD_MS:
			break
	if _plan.is_empty():
		await _play_reveal()
	else:
		await _play_zoom()
	_close()


## Schlichtes Aufdecken (ctx.skip_zoom, keine Spielkamera): Blende ab der Kugelmitte, HUD blendet hinterher ein
func _play_reveal() -> void:
	if _skip:
		return
	HoloSounds.play(HoloSounds.DRAW_LONG, -6.0, 1.4)
	var end := maxf(LoadingView.REVEAL_END, HUD_FADE_END)
	var t := 0.0
	var prev := Time.get_ticks_usec()
	while not _skip and is_instance_valid(_view):
		var now := Time.get_ticks_usec()
		t += minf(float(now - prev) / 1000000.0, MAX_STEP)
		prev = now
		_view.set_reveal(t)
		if not _opening:
			var k := clampf((t / HUD_FADE_END - HUD_FADE_FROM) / (1.0 - HUD_FADE_FROM), 0.0, 1.0)
			_set_hud_alpha(k * k * (3.0 - 2.0 * k))
		_set_volume(1.0 - clampf(t / AUDIO_FADE, 0.0, 1.0))
		if t >= end:
			break
		await _next_frames(1)


## ZOOM: Das Bild spielt seinen Flug (LoadingView.set_zoom), die Spielkamera steht bis zum Übergang in der Höhe über dem
## Kartenkern (pos0, siehe RAHMUNG) und sinkt danach auf den Spielblick über dem Trupp. Höhe (log), Drehung und Sichtfeld
## laufen auf Hermite-Kurven, deren Anfangstempo das Endtempo des Sturzflugs ist; der Pivot wandert mit der Höhe. Das
## Bild wird frei, sobald nichts mehr von ihm zu sehen ist (ZOOM_VIEW_END).
func _play_zoom() -> void:
	var rig: Node3D = _plan["rig"]
	var pos: Vector3 = _plan["pos"]
	var pos0: Vector3 = _plan["pos0"]
	var map: Dictionary = _plan["map"]
	var zoom0 := float(_plan["zoom0"])
	var zoom1 := float(_plan["zoom1"])
	var yaw0 := float(_plan["yaw0"])
	var pitch1 := float(_plan["pitch1"])
	var log_span := maxf(log(zoom0 / zoom1), 0.01)
	var v_zoom := clampf(LoadingView.dive_log_rate() * DESCENT_TIME / log_span, 0.3, 2.8)
	var v_yaw := clampf(rad_to_deg(LoadingView.dive_roll_rate()) * DESCENT_TIME / DESCENT_YAW, 0.0, 2.8)
	var total := LoadingView.ZOOM_JUNCTION + DESCENT_TIME
	if _skip:
		return   # schon im Stehen übersprungen: _close stellt den Spielblick her
	_view.begin_zoom({"zoom": zoom0, "fov": DESCENT_FOV, "pitch": DESCENT_PITCH, "yaw": deg_to_rad(yaw0),
		"pivot": Vector2(pos0.x, pos0.z), "plane": -float(_plan["ph"]), "squad": _plan["squad"], "cell": GRID_CELL_M,
		"origin": Vector2(Config.BLOCK_SPACING * 0.5, Config.BLOCK_SPACING * 0.5), "freeform": map["freeform"],
		"roads": map["segs"], "road_hw": map["hw"], "houses": map["boxes"], "field": map["field"]})
	HoloSounds.play(HoloSounds.DRAW_LONG, -6.0, 1.4)
	var t := 0.0
	var prev := Time.get_ticks_usec()
	while not _skip:
		if not is_instance_valid(rig) or not rig.is_inside_tree():
			break
		var now := Time.get_ticks_usec()
		t += minf(float(now - prev) / 1000000.0, MAX_STEP)
		prev = now
		var s := clampf((t - LoadingView.ZOOM_JUNCTION) / DESCENT_TIME, 0.0, 1.0)
		var k_zoom := LoadingView.hermite(s, v_zoom, 0.0)
		# Tempo von ln(Höhe) je Sekunde: der Staub im Bild rast damit weiter (vor dem Übergang rechnet es das Bild selbst)
		var log_rate := log_span * LoadingView.hermite_rate(s, v_zoom, 0.0) / DESCENT_TIME
		var zoom := zoom0 * exp(-log_span * k_zoom)
		var yaw := yaw0 + DESCENT_YAW * LoadingView.hermite(s, v_yaw, 0.0)
		var tilt := clampf((s - DESCENT_TILT_FROM) / (1.0 - DESCENT_TILT_FROM), 0.0, 1.0)
		tilt = tilt * tilt * tilt * (tilt * (tilt * 6.0 - 15.0) + 10.0)
		var fov := lerpf(DESCENT_FOV, _fov_game, k_zoom)
		var pitch := lerpf(DESCENT_PITCH, pitch1, tilt)
		var pivot := pos0.lerp(pos, 1.0 - pow(1.0 - k_zoom, DRIFT_LEAD))
		rig.call("set_view", pivot, zoom, yaw, pitch)
		_set_fov(fov)
		_thin_fog(zoom)
		if _view != null:
			_view.set_zoom(t, {"log": log(zoom0 / zoom), "rate": log_rate, "zoom": zoom, "pitch": pitch,
				"yaw": deg_to_rad(yaw), "fov": fov, "pivot": Vector2(pivot.x, pivot.z)})
			if t >= LoadingView.ZOOM_VIEW_END:
				_drop_view()
		if not _opening:
			_set_hud_alpha(smoothstep(total - HUD_IN, total, t))
		_set_volume(1.0 - clampf(t / ZOOM_AUDIO_FADE, 0.0, 1.0))
		if t >= total:
			break
		await _next_frames(1)


## Ende von Zoom/Aufdecken (auch übersprungen): Kamera, Nebel und Sichtfeld zurück, Bild und Töne weg, HUD ganz da – oder
## mit Eröffnungssequenz unsichtbar, bis die Sequenz übernimmt (Wache in _process)
func _close() -> void:
	_skippable = false
	_drop_view()
	_release_camera()
	if _bed != null:
		_bed.stop()
	if _player != null:
		_player.stop()
	var guard := _opening and not _hud_fades.is_empty() and is_inside_tree()
	if not guard:
		_hud_fade_end()
	finished.emit()
	if guard:
		_guard_ms = Time.get_ticks_msec()
	else:
		_release_self()


## Freigeben – oder, solange Nachzügler eines Sprungs geschluckt werden (SKIP_SWALLOW_MS), erst danach (_process)
func _release_self() -> void:
	if _swallow_until > Time.get_ticks_msec():
		_free_pending = true
	else:
		queue_free()


func _exit_tree() -> void:
	# Szene wird mitten im Zoom abgebaut: keine Blende bleibt an einem HUD, keine Kamera im Regie-Modus, kein dünner Nebel
	_hud_fade_end()
	_release_camera()


## Klick (links/rechts/Mitte), Enter, Esc oder Leertaste: ans Ende springen. Verbraucht – ein Esc öffnete sonst danach
## das Pausenmenü, ein Klick schickte keine Agenten (die Eingabe ist gesperrt), soll aber auch nichts anderes treffen.
## Danach SKIP_SWALLOW_MS lang dasselbe schlucken, auch wenn das Spiel schon übernommen hat (siehe Kopf).
func _input(event: InputEvent) -> void:
	var hit := false
	var fresh := true   # keine Tastenwiederholung – nur ein neuer Druck springt
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		hit = button.pressed and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	elif event is InputEventKey:
		var key := event as InputEventKey
		hit = key.pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_SPACE]
		fresh = not key.echo
	if not hit:
		return
	if _swallow_until >= 0 and Time.get_ticks_msec() < _swallow_until:
		get_viewport().set_input_as_handled()   # Nachzügler des Sprungs
		return
	if not _skippable or _skip or not fresh:
		return
	_skip = true
	_swallow_until = Time.get_ticks_msec() + SKIP_SWALLOW_MS
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var jetzt := Time.get_ticks_msec()
	_frame_ms = jetzt - _tick if _tick > 0 else 0
	_tick = jetzt
	_frames += 1
	if _guard_ms >= 0:
		_run_guard(jetzt)
	elif _free_pending and jetzt >= _swallow_until:
		_free_pending = false
		queue_free()


# ==============================================================================
#  ZOOM: SPIELKAMERA, NEBEL, SICHTFELD
# ==============================================================================

## Ziel der Spielkamera und alles, was der Zoom braucht – leer = schlicht aufdecken (skip_zoom, keine Kamera, die
## Kamera gehört schon einer Regie). Ziel wie cutscene_player._finish: Pivot über dem Trupp auf dessen Etage, Zoom und
## Drehung, wie main sie eingestellt hat, Neigung des Spiels – und durch dieselbe Klemme wie end_cinematic, sonst
## spränge der Pivot beim Abgeben am Stadtrand.
func _zoom_plan(ctx: Dictionary) -> Dictionary:
	var main := get_parent()
	var skip: Variant = ctx.get("skip_zoom")
	if not (skip is bool):
		skip = main != null and main.get("from_editor") == true
	if skip:
		return {}
	var rig_v: Variant = ctx.get("camera_rig")
	if rig_v == null and main != null:
		rig_v = main.get("camera_rig")
	if not is_instance_valid(rig_v) or not (rig_v is Node3D):
		return {}
	var rig := rig_v as Node3D
	if not rig.is_inside_tree() or not rig.has_method("set_view") or not rig.has_method("begin_cinematic") \
			or not rig.has_method("end_cinematic") or rig.get("cinematic") == true:
		return {}
	var cam: Variant = rig.get("camera")
	if not (cam is Camera3D):
		return {}
	var center := rig.position
	var wanted: Variant = ctx.get("squad_center")
	if wanted is Vector3:
		center = wanted
	elif main != null:
		var squad: Variant = main.get("squad")
		if is_instance_valid(squad) and (squad as Object).has_method("selection_center"):
			center = (squad as Object).call("selection_center")
	if main != null and main.has_method("_update_camera_floor"):
		main.call("_update_camera_floor")
	var squad := Vector2(center.x, center.z)
	var pivot_height: Variant = rig.get("pivot_height")
	var ph := float(pivot_height) if pivot_height != null else 0.0
	var pos := _ground_pivot(rig, squad, ph)
	var zoom1 := float(rig.get("distance"))
	if rig.has_method("zoom_limit"):
		zoom1 = clampf(zoom1, Config.ZOOM_MIN, float(rig.call("zoom_limit")))
	var zoom0 := maxf(DESCENT_FROM, zoom1 * 1.5)
	var yaw1 := rig.rotation_degrees.y
	var world := rig.get_world_3d()
	var env: Environment = world.environment if world != null else null
	if env == null and main != null and main.get("environment") is Environment:
		env = main.get("environment")
	_fov_game = (cam as Camera3D).fov
	# Rahmung: Startpivot zum Kern der Karte; die Straßen fürs Raster um Trupp und Startpivot
	var map := _map_info(main, rig)
	var pos0 := _ground_pivot(rig, _frame_pivot(squad, map["field"], zoom0, yaw1 - DESCENT_YAW), ph)
	_pick_map(map, [squad, Vector2(pos0.x, pos0.z)])
	return {"rig": rig, "pos": pos, "pos0": pos0, "ph": ph, "squad": squad, "map": map, "zoom0": zoom0,
		"zoom1": zoom1, "yaw0": yaw1 - DESCENT_YAW, "pitch1": Config.CAMERA_PITCH_DEG, "env": env}


## Pivot über diesem Punkt: durch dieselbe Klemme wie end_cinematic (sonst spränge er beim Abgeben am Stadtrand), Höhe =
## Boden + pivot_height. Boden erst unter dem GEKLEMMTEN Pivot messen: Dort misst camera_rig nach der Übergabe ground_y –
## am ungeklemmten Punkt gemessen, zöge es den Pivot an einem Hang am Feldrand nach der Landung noch weich nach oben/unten.
static func _ground_pivot(rig: Node3D, at: Vector2, ph: float) -> Vector3:
	var pos := Vector3(at.x, 0.0, at.y)
	if rig.has_method("_clamp_to_city"):
		var keep := rig.position
		rig.position = pos
		rig.call("_clamp_to_city")
		pos = Vector3(rig.position.x, 0.0, rig.position.z)
		rig.position = keep
	var ground := float(rig.call("ground_under", pos.x, pos.z)) if rig.has_method("ground_under") else 0.0
	pos.y = ground + ph
	return pos


## Startpivot (RAHMUNG): vom Trupp in FRAME_STEPS Schritten zur Mitte des Karteninhalts; je Schritt zählt, wie viel des
## Bildes am Übergang (senkrecht, Abstand zoom0, Drehung yaw_deg, Sichtfeld DESCENT_FOV) auf der Karte liegt. Genommen
## wird die Mitte der Schritte, die fast das Beste erreichen; der Trupp muss im inneren FRAME_KEEP bleiben.
func _frame_pivot(squad: Vector2, field: Rect2, zoom0: float, yaw_deg: float) -> Vector2:
	if not field.has_area():
		return squad
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1152.0, 648.0)
	var hh := zoom0 * tan(deg_to_rad(DESCENT_FOV) * 0.5)
	var hw := hh * vp.x / maxf(vp.y, 1.0)
	var a := deg_to_rad(yaw_deg)
	var c := cos(a)
	var s := sin(a)
	var target := field.get_center()
	var covers: Array[float] = []
	var best := 0.0
	for step in FRAME_STEPS + 1:
		var pivot := squad.lerp(target, float(step) / FRAME_STEPS)
		# Bild <-> Boden senkrecht von oben: Welt = Pivot + (x c − y s, −x s − y c), umgekehrt dieselbe Matrix
		var d := squad - pivot
		if absf(d.x * c - d.y * s) > hw * FRAME_KEEP or absf(-d.x * s - d.y * c) > hh * FRAME_KEEP:
			break   # der Abstand wächst mit jedem Schritt – weiter hinaus fiele der Trupp erst recht aus dem Bild
		var inside := 0
		for iy in 5:
			for ix in 9:
				var x := (float(ix) / 4.0 - 1.0) * hw
				var y := (float(iy) / 2.0 - 1.0) * hh
				if field.has_point(pivot + Vector2(x * c - y * s, -x * s - y * c)):
					inside += 1
		covers.append(inside / 45.0)
		best = maxf(best, covers[-1])
	# Ist die Karte kleiner als das Bild, bringt jeder Schritt ab einem Punkt gleich viel (Plateau) – dann die MITTE des
	# Plateaus: der leere Rand verteilt sich auf beide Seiten, statt als ein breiter Streifen neben der Karte zu liegen
	var first := -1
	var last := -1
	for step in covers.size():
		if covers[step] >= best - 0.03:
			if first < 0:
				first = step
			last = step
		elif first >= 0:
			break
	if first <= 0:
		return squad   # schon über dem Trupp so gut wie möglich (große Karte) – nichts zu rahmen
	return squad.lerp(target, (first + last) * 0.5 / FRAME_STEPS)


## Was Rahmung und Raster über die Karte wissen: {freeform, field: Rect2 (Inhalt), lines: [[Mittellinie, halbe Breite]…],
## houses: [Rect2…]}. Rasterstadt: der Boden der Blöcke als Feld, sonst nichts (das Blockraster zeichnet der Shader).
## Freie Karte: aus dem laufenden CityModel (geglättete Mittellinien wie im Spiel), sonst roh aus dem Layout der Mission.
func _map_info(main: Node, rig: Node3D) -> Dictionary:
	var model: Variant = FreeformRuntime.city_model()
	var mission: Variant = main.get("mission") if main != null else null
	var city: Variant = (mission as Dictionary).get("city") if mission is Dictionary else null
	var layout: Variant = (city as Dictionary).get("layout") if city is Dictionary else null
	var free := model != null or (city is Dictionary and str((city as Dictionary).get("base", "")) == "freeform")
	var info := {"freeform": free, "field": Rect2(), "lines": [], "houses": [], "segs": PackedVector4Array(),
		"hw": PackedFloat32Array(), "boxes": PackedVector4Array()}
	if not free:
		var half := Config.city_size() * 0.5   # kleinere Stadt einer Mission (city_size.gd) – main setzt sie vor dem Ladeschirm
		info["field"] = Rect2(-half, -half, half * 2.0, half * 2.0)
		return info
	var lines: Array = info["lines"]
	var houses: Array = info["houses"]
	if model != null:
		var roads: Variant = (model as Object).get("roads")
		if roads is Dictionary:
			for id: Variant in roads:
				var road: Variant = (roads as Dictionary)[id]
				var width := float((road as Dictionary).get("w", 6.0)) if road is Dictionary else 6.0
				lines.append([(model as Object).call("centerline", str(id)), width * 0.5])
		var homes: Variant = (model as Object).get("houses")
		if homes is Dictionary:
			for id: Variant in homes:
				houses.append((model as Object).call("house_box", (homes as Dictionary)[id]))
	elif layout is Dictionary:
		_layout_lines(layout, lines, houses)
	var field: Rect2 = rig.get("field") if rig.get("field") is Rect2 else Rect2()
	if not field.has_area():
		field = FreeformRuntime.play_field()
	if not field.has_area():
		var box := Rect2()
		var has := false
		for pair: Array in lines:
			for p: Vector2 in (pair[0] as PackedVector2Array):
				box = box.expand(p) if has else Rect2(p, Vector2.ZERO)
				has = true
		for rect: Rect2 in houses:
			box = box.merge(rect) if has else rect
			has = true
		field = box.grow(12.0) if has else Rect2()
	info["field"] = field
	return info


## Ohne laufendes CityModel: Straßen als Linie durch ihre Stützpunkte (wie die Briefing-Karte), Häuser über
## CityModel.house_box (statisch, über die Brücke geladen)
static func _layout_lines(layout: Dictionary, lines: Array, houses: Array) -> void:
	var nodes := {}
	for value: Variant in layout.get("nodes", []):
		if value is Dictionary:
			nodes[str((value as Dictionary).get("id", ""))] = _v2((value as Dictionary).get("p"))
	for value: Variant in layout.get("roads", []):
		if not (value is Dictionary):
			continue
		var road: Dictionary = value
		var a := str(road.get("a", ""))
		var b := str(road.get("b", ""))
		if not nodes.has(a) or not nodes.has(b):
			continue
		var line := PackedVector2Array([nodes[a]])
		for pt: Variant in road.get("pts", []):
			line.append(_v2(pt))
		line.append(nodes[b])
		lines.append([line, float(road.get("w", 6.0)) * 0.5])
	var model_script := FreeformRuntime.script_of(FreeformRuntime.CITY_MODEL_PATH)
	if model_script == null:
		return
	for value: Variant in layout.get("houses", []):
		if value is Dictionary:
			houses.append(model_script.call("house_box", value))


static func _v2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


## Freie Karte: Mittellinien vereinfachen und die Strecken und Häuser nehmen, die den Brennpunkten (Trupp, Startpivot)
## am nächsten liegen – höchstens so viele, wie das Raster zeichnet (LoadingView.MAX_ROAD_SEGS/MAX_HOUSES)
static func _pick_map(map: Dictionary, focus: Array) -> void:
	if not map["freeform"]:
		return
	var segs: Array = []
	for pair: Array in map["lines"]:
		var line := _simplify(pair[0] as PackedVector2Array, ROAD_SIMPLIFY)
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var near := INF
			for f: Vector2 in focus:
				near = minf(near, Geometry2D.get_closest_point_to_segment(f, a, b).distance_to(f))
			segs.append([near, Vector4(a.x, a.y, b.x, b.y), float(pair[1])])
	segs.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var out_segs: PackedVector4Array = map["segs"]
	var out_hw: PackedFloat32Array = map["hw"]
	for i in mini(segs.size(), LoadingView.MAX_ROAD_SEGS):
		out_segs.append(segs[i][1])
		out_hw.append(segs[i][2])
	var boxes: Array = []
	for rect: Rect2 in map["houses"]:
		var near := INF
		for f: Vector2 in focus:
			near = minf(near, rect.get_center().distance_to(f))
		boxes.append([near, Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y)])
	boxes.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var out_boxes: PackedVector4Array = map["boxes"]
	for i in mini(boxes.size(), LoadingView.MAX_HOUSES):
		out_boxes.append(boxes[i][1])
	map["segs"] = out_segs
	map["hw"] = out_hw
	map["boxes"] = out_boxes


## Douglas-Peucker: nur die Punkte, ohne die die Linie um mehr als tol abwiche
static func _simplify(line: PackedVector2Array, tol: float) -> PackedVector2Array:
	if line.size() <= 2:
		return line
	var keep := PackedByteArray()
	keep.resize(line.size())
	keep.fill(0)
	keep[0] = 1
	keep[line.size() - 1] = 1
	var spans: Array[Vector2i] = [Vector2i(0, line.size() - 1)]
	while not spans.is_empty():
		var span: Vector2i = spans.pop_back()
		var best := -1
		var best_d := tol
		for i in range(span.x + 1, span.y):
			var d := Geometry2D.get_closest_point_to_segment(line[i], line[span.x], line[span.y]).distance_to(line[i])
			if d > best_d:
				best_d = d
				best = i
		if best >= 0:
			keep[best] = 1
			spans.append(Vector2i(span.x, best))
			spans.append(Vector2i(best, span.y))
	var out := PackedVector2Array()
	for i in line.size():
		if keep[i] == 1:
			out.append(line[i])
	return out


## Spielkamera übernehmen und in die Höhe stellen (Regie-Modus wie eine Zwischensequenz) – über dem Kartenkern (pos0),
## Nebel dünn, Sichtfeld weit
func _hold_camera() -> void:
	var rig: Node3D = _plan["rig"]
	rig.call("begin_cinematic")
	_rig_held = rig
	_env = _plan["env"]
	_fog_set = -1.0
	_vfog_set = -1.0
	rig.call("set_view", _plan["pos0"], float(_plan["zoom0"]), float(_plan["yaw0"]), DESCENT_PITCH)
	_set_fov(DESCENT_FOV)
	_thin_fog(float(_plan["zoom0"]))


## Spielkamera abgeben: genau der Spielblick, Sichtfeld und Nebel wie vorher. Mehrfach aufrufbar (Ende, Abbau).
func _release_camera() -> void:
	var rig := _rig_held
	_rig_held = null
	if is_instance_valid(rig) and not _plan.is_empty():
		var yaw := float(_plan["yaw0"]) + DESCENT_YAW
		rig.call("set_view", _plan["pos"], float(_plan["zoom1"]), yaw, float(_plan["pitch1"]))
		rig.call("end_cinematic", float(_plan["zoom1"]))
		var cam: Variant = rig.get("camera")
		if cam is Camera3D:
			(cam as Camera3D).fov = _fov_game
	_restore_fog()


func _set_fov(value: float) -> void:
	if is_instance_valid(_rig_held):
		var cam: Variant = _rig_held.get("camera")
		if cam is Camera3D:
			(cam as Camera3D).fov = value


## Tiefennebel und volumetrischen Nebel mit der Höhe ausdünnen: Dichte × Spielabstand / Abstand – am Pivot bleibt der
## Dunst damit wie im Spiel, aus 200 m sähe man sonst nur Nebel. Hat zwischendurch jemand anderes geschrieben (Regen:
## weather._apply_rain, Grafik-Panel), gilt dessen Wert als neuer Grundwert – zurückgegeben wird immer der jüngste.
func _thin_fog(zoom: float) -> void:
	if _env == null or _plan.is_empty():
		return
	var k := clampf(float(_plan["zoom1"]) / maxf(zoom, 1.0), FOG_MIN, 1.0)
	if _fog_set < 0.0 or not is_equal_approx(_env.fog_density, _fog_set):
		_fog_base = _env.fog_density
	if _vfog_set < 0.0 or not is_equal_approx(_env.volumetric_fog_density, _vfog_set):
		_vfog_base = _env.volumetric_fog_density
	_fog_set = _fog_base * k
	_vfog_set = _vfog_base * k
	_env.fog_density = _fog_set
	_env.volumetric_fog_density = _vfog_set


func _restore_fog() -> void:
	if _env != null:
		if _fog_set >= 0.0 and is_equal_approx(_env.fog_density, _fog_set):
			_env.fog_density = _fog_base
		if _vfog_set >= 0.0 and is_equal_approx(_env.volumetric_fog_density, _vfog_set):
			_env.volumetric_fog_density = _vfog_base
	_fog_set = -1.0
	_vfog_set = -1.0
	_env = null


## Ladebild freigeben (nichts mehr davon zu sehen) – danach zeichnet der Schirm nichts mehr
func _drop_view() -> void:
	if _view != null:
		if is_instance_valid(_view):
			_view.queue_free()
		_view = null


## Beginnt die Mission mit einer Zwischensequenz? ctx.opening_cutscene, sonst aus der Mission gelesen: eine Regel, deren
## Bedingungen alle START sind und die eine Sequenz mit Einstellungen spielt (wie MissionData.validate es prüft).
func _opening_cutscene(ctx: Dictionary) -> bool:
	var flag: Variant = ctx.get("opening_cutscene")
	if flag is bool:
		return flag
	var main := get_parent()
	var data: Variant = main.get("mission") if main != null else null
	return data is Dictionary and _mission_opens_with_cutscene(data)


static func _mission_opens_with_cutscene(data: Dictionary) -> bool:
	var scenes := {}
	for scene: Variant in data.get("cutscenes", []):
		if scene is Dictionary and not ((scene as Dictionary).get("shots", []) as Array).is_empty():
			scenes[str((scene as Dictionary).get("id", ""))] = true
	for rule: Variant in data.get("rules", []):
		if not (rule is Dictionary):
			continue
		var when: Array = (rule as Dictionary).get("when", [])
		var at_start := not when.is_empty()
		for cond: Variant in when:
			if not (cond is Dictionary) or str((cond as Dictionary).get("if", "")) != MissionData.COND_START \
					or bool((cond as Dictionary).get("not", false)):
				at_start = false
		if not at_start:
			continue
		for action: Variant in (rule as Dictionary).get("do", []):
			if action is Dictionary and str((action as Dictionary).get("do", "")) == MissionData.ACT_CUTSCENE \
					and scenes.has(str((action as Dictionary).get("cutscene", ""))):
				return true
	return false


## HUD-Wache (Eröffnungssequenz): Hat die Sequenz das HUD ausgeschaltet (main.set_cinematic), kommen die Blenden weg –
## die Missionsanzeige (Meldungen) blendet kurz ein; kam keine Sequenz, blendet nach GUARD_MS alles ein. Dann frei.
func _run_guard(now_ms: int) -> void:
	if _guard_fade_ms < 0:
		var main := get_parent()
		var hud: Variant = main.get("hud") if main != null else null
		var taken := is_instance_valid(hud) and hud is CanvasLayer and not (hud as CanvasLayer).visible
		if taken or now_ms - _guard_ms >= GUARD_MS:
			_guard_fade_ms = now_ms
	if _guard_fade_ms < 0:
		return
	var k := clampf(float(now_ms - _guard_fade_ms) / (GUARD_FADE * 1000.0), 0.0, 1.0)
	_set_hud_alpha(k * k * (3.0 - 2.0 * k))
	if k >= 1.0:
		_guard_ms = -1
		_hud_fade_end()
		_release_self()


## HUD-Ebenen von main (Agentenleiste, Minikarte … und die Missionsanzeige) für das Aufdecken unsichtbar schalten
func _hud_fade_begin() -> void:
	var main := get_parent()
	if main == null:
		return
	for key: String in ["hud", "mission_hud"]:
		var layer: Variant = main.get(key)
		if not is_instance_valid(layer) or not (layer is CanvasLayer):
			continue
		var fade := CanvasModulate.new()
		fade.name = "IntroFadeIn"
		fade.color = Color(1.0, 1.0, 1.0, 0.0)
		(layer as CanvasLayer).add_child(fade)
		_hud_fades.append(fade)


func _set_hud_alpha(value: float) -> void:
	for fade: CanvasModulate in _hud_fades:
		if is_instance_valid(fade):
			fade.color = Color(1.0, 1.0, 1.0, value)


func _hud_fade_end() -> void:
	for fade: CanvasModulate in _hud_fades:
		if is_instance_valid(fade):
			fade.color = Color.WHITE
			fade.queue_free()
	_hud_fades.clear()


## Ton mit dem Bild ausblenden – fiele er erst beim Freigeben weg, bräche die Schleife hart ab. Aus dem Anteil wird ein
## Pegel in Dezibel – linear ausgeblendet klingt ein Ton bis zuletzt fast voll da.
func _set_volume(value: float) -> void:
	var db := linear_to_db(maxf(value, 0.0001))
	if _bed != null:
		_bed.volume_db = Config.INTRO_BACKGROUND_DB + db
	if _player != null:
		_player.volume_db = db


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): PARTIE-ZEILEN IM LADEBILD (Vertrag scratchpad e2/VERTRAG.md 6.7, G10)
# ==============================================================================
## main._ready ruft set_match_info direkt nach dem Einhängen (vor begin) – nur mit einem START, der "split_line" trägt (Versus):
## Serie, Karte · ELIMINATION, Aufteilung, Regelkarte Zeile 1–2. Bis MATCH_INFO_MAX kleine Zeilen (Schrift MATCH_INFO_SIZE = die
## Schrittzeilen des Kastens 12 − 3), gedämpft, unter dem Kasten der Verbindungsschritte (Knoten „Steps“ des LoadingView). Das
## Label hängt am Kasten selbst: Es klappt beim Aufdecken und beim Zoom mit ihm zur Mittellinie zusammen und blendet mit ihm aus.
## Kein Tippen, keine Bewegung (jeder eingefrorene Stand sieht gut aus, siehe Kopf). Leer = aus. Der Einzelspieler ruft es nie –
## dann entsteht hier nichts (begin fragt nur _match_info ab).
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const MATCH_INFO_MAX := 5
const MATCH_INFO_SIZE := 9          # Schrittzeilen des Kastens (loading_steps: 12) − 3
const MATCH_INFO_GAP := 10.0        # Abstand unter dem Kasten
const MATCH_INFO_NODE := "MatchInfo"
var _match_info := PackedStringArray()
var _match_label: Label = null


## Bis zu MATCH_INFO_MAX Zeilen (Text groß); leer = Zeilen aus. Vor begin() gemerkt, danach sofort gesetzt.
func set_match_info(lines: PackedStringArray) -> void:
	_match_info = PackedStringArray()
	for line in lines:
		var text := str(line).strip_edges().to_upper()
		if text != "" and _match_info.size() < MATCH_INFO_MAX:
			_match_info.append(text)
	_apply_match_info()


## Label unter dem Kasten anlegen bzw. auffrischen; ohne Bild (vor begin) bleibt es beim Merker
func _apply_match_info() -> void:
	if _match_info.is_empty():
		if _match_label != null and is_instance_valid(_match_label):
			_match_label.visible = false
		return
	if _view == null or not is_instance_valid(_view):
		return
	if _match_label == null or not is_instance_valid(_match_label):
		var steps := _view.get_node_or_null("Steps") as Control
		_match_label = Label.new()
		_match_label.name = MATCH_INFO_NODE
		_match_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_match_label.add_theme_font_override("font", HoloStyle.font("tracked"))
		_match_label.add_theme_font_size_override("font_size", MATCH_INFO_SIZE)
		_match_label.add_theme_color_override("font_color", Color(HoloStyle.COL_TEXT_DIM, 0.95))
		_match_label.add_theme_constant_override("line_spacing", 2)
		if steps != null:
			steps.add_child(_match_label)
			_match_label.position = Vector2(2.0, steps.size.y + MATCH_INFO_GAP)
			_match_label.size = Vector2(steps.size.x - 4.0, 0.0)
			_match_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			# Rückfall (anderes Ladebild ohne „Steps“): unten in der Bildmitte
			_view.add_child(_match_label)
			_match_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_match_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
			_match_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
			_match_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
			_match_label.offset_left = -360.0
			_match_label.offset_right = 360.0
			_match_label.offset_bottom = -24.0
	_match_label.text = "\n".join(_match_info)
	_match_label.visible = true
