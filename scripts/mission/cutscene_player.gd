extends Node
## cutscene_player.gd – ZWISCHENSEQUENZEN einer Mission. Eine Sequenz ist eine Liste von Einstellungen; jede fährt die
## Kamera in `move` Sekunden weich auf ihren Pivot (pos), Abstand (zoom), Drehung (yaw) und Neigung (pitch), hält dort
## `hold` Sekunden und zeigt dabei ihren Text unten im Bild. `follow` = Kennung einer Figur, der die Kamera während
## der Einstellung folgt (der Pivot liegt dann auf ihr statt auf pos).
##
## DIE GEOMETRIE IST DIESELBE WIE IM EDITOR (editor_camera.gd, editor_markers.shot_geometry): Pivot auf pos, um yaw
## gedreht, Kamera um pitch geneigt im Abstand zoom dahinter. camera_rig bekommt dafür einen Regie-Modus (cinematic):
## Solange er läuft, liest die Taktikkamera keine Tasten und dämpft nichts nach, set_view setzt alles hart.
##
## WÄHREND DER SEQUENZ läuft die Welt weiter (die Regeln der Mission auch), aber der Spieler steuert nichts: HUD aus,
## Zielmarkierung, Wegstrecken und Laservisier aus, Eingabe gesperrt (main.set_cinematic). ESC oder LEERTASTE
## überspringt die GANZE Sequenz. Danach fährt die Kamera zurück zum Trupp (auf dessen Etage) – beim Überspringen
## schneidet sie hart zurück, weil man dann ja gerade keine Fahrt sehen will.
##
## Kein eigener Kameraknoten: Die Spielkamera selbst fährt. So gelten Nebel, Schärfeebene, Lichtausblendung und
## Tonhörer (am Pivot) ohne Sonderweg auch in der Sequenz.
##
## TON (runner.audio = mission_audio.gd): `music` der Sequenz ersetzt die Spielmusik von _begin bis _finish und blendet
## danach zu dem zurück, was vorher lief (auch zu einem Stück einer MUSIC-Aktion). `audio` einer Einstellung ist eine
## Sprachzeile/ein Geräusch, nicht positional (eine Totale darf 400 m weit weg stehen – positional wäre sie stumm), die
## Musik weicht solange. `audio_wait` hält die Einstellung mindestens, bis der Ton zu Ende ist. Überspringen und
## Missionsende schneiden die Stimme ab; beim Abbau der Szene räumt mission_audio selbst auf.
##
## ZIELPERSON IM HAUS (Nutzer 2026-10-28: „in den Cutscenes, wenn auf ein Haus gezeigt wird mit einer Person drin, wird das Haus
## auch Drahtgitter“ – „mit Person meine ich eine Zielperson“): Zeigt eine Einstellung auf ein Haus, in dem eine ZIELPERSON steht
## (eine Figur, die ein Ziel der Mission nennt oder die ein Dossier hat), steht dieses Haus für die Dauer der Einstellung als Gitter da –
## derselbe Weg wie das Haus unter der Maus (interiors.set_hover), also mit weicher Überblendung und sichtbarer Etage. Der Strahl dafür
## läuft von der Kamera zur Zielperson, damit ihre Etage zu den gezeigten gehört.
##
## EIGENBEWEGUNG (Nutzer 2026-10-28: „Kamera soll leicht rotieren, wenn ich selbst nicht rotiere, rein zoomen und rauszoomen“):
## Die Regie-Kamera dreht sich langsam um den Pivot (DRIFT_YAW_SPEED, die Richtung wechselt je Einstellung zurück über die Regie-Drehung,
## damit sich nichts aufsummiert) und atmet im Abstand (± DRIFT_ZOOM_AMP). Beides wird wie Q/E und Mausrad nur auf die Einstellung
## aufgerechnet (camera_rig.cine_drift_*). Dreht oder zoomt der Spieler selbst, hält die Eigenbewegung an, wo sie ist, und setzt erst
## DRIFT_RESUME s nach der letzten Eingabe weich wieder ein. Die Rückfahrt zum Trupp blendet sie aus.

signal finished

const Config = preload("res://scripts/config.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const MissionAudio = preload("res://scripts/mission/mission_audio.gd")
const SubtitleView = preload("res://scripts/ui/subtitle_view.gd")
const CutsceneMarks = preload("res://scripts/ui/cutscene_marks.gd")   # Ziele der Einstellung als einrastende Holo-Markierung

const LETTERBOX := 0.13        # Anteil der Bildhöhe je Balken (0,13: zwei Untertitelzeilen samt Sprecher passen hinein)
const BAR_TIME := 0.45         # Ein- und Ausfahren der Balken
const RETURN_TIME := 1.0       # Rückfahrt zum Trupp
const MUSIC_FADE_IN := 0.8     # Sequenzmusik einblenden
const MUSIC_RESTORE := 1.0     # zurück zur vorherigen Musik – so lang wie die Rückfahrt
const CAPTION_FADE := 0.35
## Untertitel erst, wenn die Balken stehen (+ dieser kurze Takt): Gleichzeitig gestartet war der Text (linear 0,35 s)
## schneller da als die Balken (Sinus 0,45 s, kriechen am Anfang) – er stand einen Moment frei über dem Bild und der
## Balken schob sich erst danach darunter (Fensterlauf 2026-10-05). Der Takt lässt beides als Folge lesen, nicht als
## „gleichzeitig, aber knapp daneben“.
const CAPTION_AFTER_BARS := 0.12
## Zielperson im Haus: so weit (waagerecht, vom Grundriss aus) darf der Pivot einer Einstellung neben dem Haus liegen – Einstellungen
## zielen oft auf einen Punkt vor der Tür (ec01: m.door("safe", 2)).
const TARGET_HOUSE_REACH := 10.0
## Folgt die Kamera einer Figur, wird so oft neu geprüft, ob sie (noch) in einem Haus steht.
const TARGET_HOUSE_RECHECK := 0.5
## Eigenbewegung (siehe Kopf)
const DRIFT_YAW_SPEED := 1.5     # Grad je Sekunde
const DRIFT_YAW_ACCEL := 1.0     # Grad/s² – so weich kehrt die Drehrichtung um
const DRIFT_ZOOM_AMP := 0.08     # Abstand ± 8 %
const DRIFT_ZOOM_PERIOD := 16.0  # Sekunden für einmal rein und wieder raus
const DRIFT_RESUME := 1.5        # so lange nach der letzten eigenen Drehung/Zoom ruht sie
const DRIFT_STOP := 0.25         # so schnell hält sie an, wenn der Spieler übernimmt
const DRIFT_START := 1.5         # so weich setzt sie wieder ein


var main
var runner
var playing := false
var _skip := false
var _letterbox := true
var _layer: CanvasLayer
var _top: ColorRect
var _bottom: ColorRect
var _caption: SubtitleView
var _marks: CutsceneMarks
var _bars := 0.0             # 0 = keine Balken, 1 = ganz eingefahren
var _bar_tween: Tween
var _caption_tween: Tween
var _saved := {}
## Musik vor der Sequenz (mission_audio.music_state) und die eigene Sequenzmusik – "" = die Sequenz hat keine,
## dann bleibt die Musik in _finish unberührt.
var _music_before := {}
var _scene_music := ""
## Die Szene wird gerade abgebaut (Neustart, Menü, Editor): Eine laufende Fahrt darf danach nicht weiterlaufen – ihre
## Koroutine käme sonst im nächsten Bild auf einem Knoten ohne Baum wieder an (gemessen: get_tree() == null).
var _gone := false
## Zielperson im Haus: Kennungen aller Zielpersonen (je Sequenz neu, die Ziele stehen fest) und was gerade als Gitter dasteht –
## {"entry", "person"} oder leer.
var _targets: Array[String] = []
var _target_house := {}
## Eigenbewegung: Drehversatz (Grad), dessen Tempo und Richtung, Phase des Zoom-Atmens, Stärke 0..1 (0 = der Spieler führt) und das
## Bild des letzten Schritts (zwei Einstellungen treffen sich in einem Bild – nur einmal rechnen)
var _drift_yaw := 0.0
var _drift_rate := 0.0
var _drift_dir := 1.0
var _drift_phase := 0.0
var _drift_weight := 1.0
var _drift_frame := -1
## MULTIPLAYER STUFE 4 (2026-11-18): 0 Einzelspieler, 1 Host, 2 Mitspieler (setzt der Runner in setup). Überspringen darf nur der
## Host (Esc/Leertaste, meldet es dem Runner – runner.net_cut_skip); der Mitspieler bricht auf cut_skip ab (net_skip).
var net_role := 0


func _init() -> void:
	name = "CutscenePlayer"


func setup(p_main, p_runner) -> void:
	main = p_main
	runner = p_runner
	_layer = CanvasLayer.new()
	_layer.name = "Letterbox"
	_layer.layer = 50   # über HUD und Missionsanzeige, unter dem Verbindungsschirm
	add_child(_layer)
	# Zielmarken VOR den Balken in die Ebene: die Balken schneiden sie ab
	_marks = CutsceneMarks.new()
	_marks.name = "ObjectiveMarks"
	_layer.add_child(_marks)
	_top = _bar(true)
	_bottom = _bar(false)
	# Untertitel im gemeinsamen Stil (subtitle_style.gd: Sprecher in seiner Farbe, Satz in normaler Schreibung)
	_caption = SubtitleView.new()
	_caption.name = "Caption"
	_caption.modulate.a = 0.0
	_layer.add_child(_caption)
	_layer.visible = false


func _exit_tree() -> void:
	_gone = true


func _bar(top: bool) -> ColorRect:
	var bar := ColorRect.new()
	bar.name = "Top" if top else "Bottom"
	bar.color = Color.BLACK
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0 if top else 1.0
	bar.anchor_bottom = 0.0 if top else 1.0
	_layer.add_child(bar)
	return bar


## Sequenz abspielen. Läuft schon eine, wird diese hier danach gespielt (zwei Regeln können gleichzeitig eine
## anstoßen). Kehrt erst zurück, wenn sie vorbei ist – eine Regel wartet damit auf ihr Ende.
func play(scene: Dictionary) -> void:
	while playing:
		await finished
		if _gone:
			return
	var shots: Array = scene.get("shots", [])
	if shots.is_empty() or runner.ended:
		return
	playing = true
	_skip = false
	_letterbox = bool(scene.get("letterbox", true))
	_begin(scene)
	var view := _current_view()
	for shot: Dictionary in shots:
		if _skip or runner.ended:
			break
		await _play_shot(shot, view)
		if _gone:
			return
	await _finish()
	if _gone:
		return
	playing = false
	finished.emit()


## Sofort abbrechen (Missionsende): wie Überspringen. Die Stimme verstummt sofort, nicht erst im nächsten Bild.
func stop() -> void:
	if playing:
		_skip = true
		var audio := _audio()
		if audio != null:
			audio.stop_voice()


func _input(event: InputEvent) -> void:
	if not playing or _skip:
		return
	if net_role == 2:
		return   # Multiplayer Stufe 4: der Mitspieler überspringt nicht selbst (net_skip vom Host)
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == KEY_SPACE):
		_skip = true
		get_viewport().set_input_as_handled()
		if net_role == 1 and runner != null and runner.has_method("net_cut_skip"):
			runner.call("net_cut_skip")   # Multiplayer Stufe 4: der Mitspieler bricht seine Sequenz mit ab


func _begin(scene: Dictionary) -> void:
	var rig = main.camera_rig
	_saved = {"zoom": rig.distance, "yaw": rig.rotation_degrees.y}
	main.set_cinematic(true)
	runner.set_markers_visible(false)
	rig.begin_cinematic()
	_layer.visible = true
	_caption.line = ""
	_caption.modulate.a = 0.0
	_animate_bars(1.0 if _letterbox else 0.0)
	_targets = _target_ids()
	_marks.setup_goals(runner, main.camera_rig.camera)
	_drift_yaw = 0.0
	_drift_rate = 0.0
	_drift_dir = 1.0
	_drift_phase = 0.0
	_drift_weight = 1.0
	_drift_frame = -1
	_start_music(scene)
	var audio := _audio()
	if audio != null:
		audio.set_scene_duck(true)   # Welt und Musik leiser, solange die Sequenz läuft


## Sequenzmusik statt der Spielmusik. Gemerkt wird, was vorher lief – eine MUSIC-Aktion der Mission bekommt ihr
## Stück danach zurück (von vorn; die Stelle hält MusicPlayer nur für die Playlist fest).
func _start_music(scene: Dictionary) -> void:
	_scene_music = ""
	_music_before = {}
	var music := str(scene.get("music", "")).strip_edges()
	var audio := _audio()
	if music == "" or audio == null:
		return
	_music_before = audio.music_state()
	audio.set_music(music, MUSIC_FADE_IN, true, float(scene.get("music_volume", 0.0)))
	# Fehlt die Datei, läuft die alte Musik weiter – dann am Ende auch nichts „zurückstellen“
	if audio.current_music() == music:
		_scene_music = music


## Am Ende zurück zur Musik von vorher – aber nur, wenn noch die Sequenzmusik läuft: Hat eine Regel während der
## Sequenz selbst die Musik gewechselt (MUSIC-Aktion), gilt deren Wahl.
func _restore_music() -> void:
	var audio := _audio()
	if _scene_music != "" and audio != null and audio.current_music() == _scene_music:
		audio.restore_music(_music_before, MUSIC_RESTORE)
	_scene_music = ""
	_music_before = {}


## Ton des Runners (mission_audio.gd); null, solange es ihn nicht gibt – die Sequenz läuft dann stumm weiter.
func _audio() -> MissionAudio:
	if runner == null:
		return null
	var audio = runner.get("audio")
	if is_instance_valid(audio) and audio is MissionAudio:
		return audio
	return null


func _current_view() -> Dictionary:
	var rig = main.camera_rig
	# Regie-Drehung und -Abstand OHNE die eigene Drehung/den eigenen Zoom des Spielers (Q/E, Mausrad) und ohne die Eigenbewegung –
	# set_view rechnet sie wieder ein, sonst zählten sie beim Übergang zur nächsten Einstellung doppelt.
	var scale := float(rig.cine_zoom_scale) * float(rig.cine_drift_zoom)
	return {"pos": rig.position, "zoom": float(rig.distance) / maxf(scale, 0.01),
		"yaw": float(rig.rotation_degrees.y) - float(rig.cine_yaw_offset) - float(rig.cine_drift_yaw),
		"pitch": float(rig.pitch_deg)}


## Eigenbewegung um ein Bild weiterrechnen und an die Kamera geben (siehe Kopf). Hält an, solange der Spieler selbst dreht oder zoomt.
func _step_drift() -> void:
	var frame := Engine.get_process_frames()
	if frame == _drift_frame:
		return
	_drift_frame = frame
	var delta := get_process_delta_time()
	var rig = main.camera_rig
	var idle := float(Time.get_ticks_msec() - int(rig.cine_input_ms)) / 1000.0
	if idle < DRIFT_RESUME:
		_drift_weight = move_toward(_drift_weight, 0.0, delta / DRIFT_STOP)
	else:
		_drift_weight = move_toward(_drift_weight, 1.0, delta / DRIFT_START)
	var w := _drift_weight * _drift_weight * (3.0 - 2.0 * _drift_weight)
	_drift_rate = move_toward(_drift_rate, DRIFT_YAW_SPEED * _drift_dir, DRIFT_YAW_ACCEL * delta)
	_drift_yaw += _drift_rate * w * delta
	_drift_phase += TAU / DRIFT_ZOOM_PERIOD * w * delta
	rig.cine_drift_yaw = _drift_yaw
	rig.cine_drift_zoom = 1.0 - DRIFT_ZOOM_AMP * sin(_drift_phase)


## Zielpersonen der Mission: jede Figur, die eine Bedingung eines Ziels nennt (DEAD, PERSUADED, IN ZONE …), und jede Figur mit Dossier.
func _target_ids() -> Array[String]:
	var ids: Array[String] = []
	var data: Dictionary = runner.data
	var brief: Variant = data.get("brief")
	var named: Array = []
	for goal: Variant in data.get("objectives", []):
		if goal is Dictionary:
			for cond: Variant in (goal as Dictionary).get("when", []):
				if cond is Dictionary:
					named.append((cond as Dictionary).get("unit", ""))
					named.append((cond as Dictionary).get("who", ""))
	if brief is Dictionary:
		for dossier: Variant in (brief as Dictionary).get("dossiers", []):
			if dossier is Dictionary:
				named.append((dossier as Dictionary).get("thing", ""))
	for value: Variant in named:
		var id := str(value)
		if id != "" and runner.units.has(id) and not ids.has(id):
			ids.append(id)
	return ids


## Das Haus mit einer Zielperson, auf das eine Einstellung zielt: {"entry", "person"} oder leer. Die Zielperson steht IN dem Haus
## (interiors.locate: auf einer seiner Etagen, nicht davor – auch als Leiche), der Pivot höchstens TARGET_HOUSE_REACH neben seinem
## Grundriss. Bei mehreren gewinnt das Haus, dessen Grundriss dem Pivot am nächsten liegt.
func _target_house_at(aim: Vector3) -> Dictionary:
	var interiors = main.get("interiors")
	if interiors == null or not is_instance_valid(interiors):
		return {}
	var best := {}
	var best_gap := TARGET_HOUSE_REACH
	for id: String in _targets:
		var person: Node3D = runner.unit_node(id)
		if person == null:
			continue
		var where: Dictionary = interiors.locate(person.global_position + Vector3.UP * 0.3)
		if where.is_empty():
			continue
		var entry = where["entry"]
		var center: Vector3 = entry.body.global_position
		var gap := Vector2(maxf(absf(aim.x - center.x) - entry.size.x / 2.0, 0.0),
			maxf(absf(aim.z - center.z) - entry.size.z / 2.0, 0.0)).length()
		if gap <= best_gap:
			best_gap = gap
			best = {"entry": entry, "person": person, "level": int(where["level"])}
	return best


## Gitter umschalten. Gelöst wird nur, was die Sequenz selbst gesetzt hat – das Haus unter der Maus gehört combat.gd. Ein anderes Haus
## übernimmt _hold_target_house im selben Bild (set_hover wechselt dann selbst).
func _set_target_house(found: Dictionary) -> void:
	var had := not _target_house.is_empty()
	_target_house = found
	if had and found.is_empty():
		var interiors = main.get("interiors")
		if interiors != null and is_instance_valid(interiors):
			interiors.set_hover(null)
			interiors.hover_cover = true


## Jedes Bild: das Haus weiter halten, mit dem Strahl Kamera → Zielperson. Gezeigt wird NUR ihre Etage (hover_levels): Der Strahl quert
## sonst die Etagen darüber, die Vorschau baute und bevölkerte sie, und deren Möbel und Leute verdeckten die Zielperson (ec01-Lauf). Ohne
## Deckungskästen (hover_cover) – die sind Spielhilfe beim Zielen, in der Sequenz nur Gewirr. Ein Haus, in dem ein Agent steht, ist ohnehin
## offen (set_hover überspringt es).
func _hold_target_house() -> void:
	if _target_house.is_empty():
		return
	var interiors = main.get("interiors")
	var person = _target_house["person"]
	if interiors == null or not is_instance_valid(interiors) or not is_instance_valid(person):
		_set_target_house({})
		return
	var from: Vector3 = main.camera_rig.camera.global_position
	var to: Vector3 = (person as Node3D).global_position + Vector3.UP
	interiors.hover_cover = false
	interiors.set_hover(_target_house["entry"], from, (to - from).normalized())
	interiors.hover_levels.assign([int(_target_house["level"])])


## Eine Einstellung: Fahrt (weich ein- und ausgeleitet), dann Halten. view wird dabei fortgeschrieben – die nächste
## Einstellung beginnt dort, wo diese aufgehört hat.
func _play_shot(shot: Dictionary, view: Dictionary) -> void:
	var goal := {"pos": MissionData.v3(shot.get("pos")), "zoom": maxf(float(shot.get("zoom", 40.0)), 2.0),
		"yaw": float(shot.get("yaw", Config.CAMERA_YAW_DEG)), "pitch": float(shot.get("pitch", Config.CAMERA_PITCH_DEG))}
	var move := maxf(float(shot.get("move", 1.5)), 0.0)
	var hold := maxf(float(shot.get("hold", 2.0)), 0.0)
	var follow := str(shot.get("follow", ""))
	_show_caption(str(shot.get("text", "")))
	# Ton der Einstellung: läuft über einen Schnitt hinweg weiter, bis die nächste Einstellung eigenen Ton bringt
	var sound := str(shot.get("audio", "")).strip_edges()
	var audio := _audio()
	if sound != "" and audio != null:
		var length: float = audio.voice(sound, float(shot.get("audio_volume", 0.0)))
		if bool(shot.get("audio_wait", false)) and length > 0.0:
			hold = maxf(hold, length - move)   # die Fahrt läuft schon unter dem Ton – nur der Rest verlängert das Halten
	var start := view.duplicate()
	var t := 0.0
	var recheck := 0.0
	# Eigenbewegung: jede Einstellung dreht zurück über die Regie-Drehung, so pendelt sie um sie herum
	_drift_dir = 1.0 if _drift_yaw < 0.0 else -1.0
	while true:
		var k := 1.0 if move <= 0.0 else _ease(clampf(t / move, 0.0, 1.0))
		var aim: Vector3 = goal["pos"]
		if follow != "":
			var unit: Node3D = runner.unit_node(follow)
			if unit != null:
				aim = unit.global_position
		view["pos"] = (start["pos"] as Vector3).lerp(aim, k)
		view["zoom"] = lerpf(float(start["zoom"]), float(goal["zoom"]), k)
		view["yaw"] = float(start["yaw"]) + wrapf(float(goal["yaw"]) - float(start["yaw"]), -180.0, 180.0) * k
		view["pitch"] = lerpf(float(start["pitch"]), float(goal["pitch"]), k)
		_step_drift()
		main.camera_rig.set_view(view["pos"], view["zoom"], view["yaw"], view["pitch"])
		# Zielperson im Haus: am Anfang der Einstellung nach ihrem ZIEL gewählt (nicht nach dem Weg dorthin – sonst blitzten unterwegs
		# fremde Häuser auf), bei einer Verfolgung alle TARGET_HOUSE_RECHECK s neu
		if t == 0.0 or (follow != "" and t >= recheck):
			recheck = t + TARGET_HOUSE_RECHECK
			_set_target_house(_target_house_at(aim))
		_hold_target_house()
		# Zielmarken: was zu dieser Einstellung gehört, rastet ein, sobald die Kamera fast da ist
		_marks.track(view["pos"], float(view["zoom"]), t >= move * 0.75)
		if t >= move + hold or _skip or runner.ended:
			break
		await get_tree().process_frame
		if _gone:
			return
		t += get_process_delta_time()


## Ende: zurück zum Trupp. Beim Überspringen ein harter Schnitt, sonst eine Fahrt auf den Blick des Spiels (Neigung
## 40°, Drehung und Zoom von vor der Sequenz), die Balken fahren dabei hinaus.
func _finish() -> void:
	_show_caption("")
	_animate_bars(0.0)
	_set_target_house({})
	_marks.clear()
	# Überspringen/Missionsende: Stimme sofort aus. Regulär klingt eine Zeile, die länger als ihre Einstellung ist,
	# noch aus. Die Musik blendet parallel zur Rückfahrt zurück (MUSIC_RESTORE = RETURN_TIME).
	var audio := _audio()
	if audio != null and (_skip or runner.ended):
		audio.stop_voice()
	if audio != null:
		audio.set_scene_duck(false)
	_restore_music()
	main._update_camera_floor()
	var rig = main.camera_rig
	var center: Vector3 = main.squad.selection_center()
	# pivot_height gilt über dem Boden (camera_rig): Weltlage = Boden unter dem Trupp + Etagenhöhe
	var home_y: float = float(rig.ground_under(center.x, center.z)) + float(rig.pivot_height)
	var home := {"pos": Vector3(center.x, home_y, center.z), "zoom": float(_saved["zoom"]),
		"yaw": float(_saved["yaw"]), "pitch": Config.CAMERA_PITCH_DEG}
	if not _skip and not runner.ended:
		var view := _current_view()
		var start := view.duplicate()
		var drift_yaw: float = rig.cine_drift_yaw
		var drift_zoom: float = rig.cine_drift_zoom
		var t := 0.0
		while t < RETURN_TIME and not _skip:
			await get_tree().process_frame
			if _gone:
				return
			t += get_process_delta_time()
			var k := _ease(clampf(t / RETURN_TIME, 0.0, 1.0))
			rig.cine_drift_yaw = drift_yaw * (1.0 - k)   # Eigenbewegung klingt mit der Rückfahrt aus
			rig.cine_drift_zoom = lerpf(drift_zoom, 1.0, k)
			rig.set_view((start["pos"] as Vector3).lerp(home["pos"], k), lerpf(float(start["zoom"]), float(home["zoom"]), k),
				float(start["yaw"]) + wrapf(float(home["yaw"]) - float(start["yaw"]), -180.0, 180.0) * k,
				lerpf(float(start["pitch"]), float(home["pitch"]), k))
	rig.cine_drift_yaw = 0.0
	rig.cine_drift_zoom = 1.0
	rig.set_view(home["pos"], home["zoom"], home["yaw"], home["pitch"])
	rig.end_cinematic(float(home["zoom"]))
	if runner.ended:
		# Mission während der Sequenz zu Ende (WIN/FAIL einer anderen Regel, Fehlschlag, Trupp tot): Der Endschirm hat
		# Eingabe und HUD schon gesperrt (mission_hud._on_mission_ended). set_cinematic(false) gäbe beides HINTER dem
		# Endschirm wieder frei – nur die Zieltafel kommt zurück, die bleibt dort als Bilanz stehen.
		if main.mission_hud != null:
			main.mission_hud.set_cinematic(false)
	else:
		runner.set_markers_visible(true)
		main.set_cinematic(false)
	if not _letterbox or _bars <= 0.01:
		_layer.visible = false


## Weiche Fahrt: langsam an, langsam aus (smootherstep – ohne Ruck am Anfang und am Ende).
static func _ease(x: float) -> float:
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


func _animate_bars(target: float) -> void:
	if _bar_tween != null and _bar_tween.is_valid():
		_bar_tween.kill()
	_bar_tween = null
	# Schon am Ziel (Sequenz OHNE Balken, die Balken sind ohnehin draußen): keine Leerfahrt 0 → 0 – die hielte sonst
	# den ersten Untertitel BAR_TIME lang zurück (_bars_pending), obwohl sich nichts bewegt. _set_bars einmal direkt,
	# weil es auch die Texthöhe für „ohne Balken“ setzt.
	if is_equal_approx(_bars, target):
		_set_bars(target)
		if target <= 0.0 and not playing:
			_layer.visible = false
		return
	_bar_tween = create_tween()
	_bar_tween.tween_method(_set_bars, _bars, target, BAR_TIME).set_trans(Tween.TRANS_SINE)
	if target <= 0.0:
		_bar_tween.tween_callback(func() -> void:
			if not playing:
				_layer.visible = false)


func _set_bars(value: float) -> void:
	_bars = value
	var height := get_viewport().get_visible_rect().size.y * LETTERBOX * value
	_top.offset_top = 0.0
	_top.offset_bottom = height
	_bottom.offset_top = -height
	_bottom.offset_bottom = 0.0
	_marks.bar_height = height
	# Mit Balken steht der Untertitel im unteren Balken, ohne etwas über dem unteren Rand
	var full := get_viewport().get_visible_rect().size.y
	_caption.bar_height = full * LETTERBOX if _letterbox else 0.0
	_caption.bottom_gap = full * 0.07


## Sekunden, bis die Balken stehen (ein- ODER ausgefahren); 0, wenn sie sich nicht bewegen. Gilt für jeden Start:
## mit Balken (einfahren), ohne Balken direkt nach einer Sequenz mit Balken (die fahren dann noch hinaus – der höher
## gesetzte Text läge sonst auf dem weichenden Balken) und ohne Balken aus dem Stand (keine Fahrt, kein Warten).
## Die Uhr ist dieselbe wie die der Untertitel-Tweens (Prozessbild dieses Knotens): Wartezeit und Fahrt laufen gleich.
func _bars_pending() -> float:
	if _bar_tween == null or not _bar_tween.is_valid() or not _bar_tween.is_running():
		return 0.0
	return maxf(BAR_TIME - _bar_tween.get_total_elapsed_time(), 0.0)


func _show_caption(text: String) -> void:
	if _caption_tween != null and _caption_tween.is_valid():
		_caption_tween.kill()
	_caption_tween = create_tween()
	if text.strip_edges() == "":
		_caption_tween.tween_property(_caption, "modulate:a", 0.0, CAPTION_FADE)
		return
	var fade_out := 0.0
	if _caption.modulate.a > 0.05:
		fade_out = CAPTION_FADE * 0.5
		_caption_tween.tween_property(_caption, "modulate:a", 0.0, fade_out)
	# Erster Text einer Sequenz: erst die Balken, dann der Text (CAPTION_AFTER_BARS). Später stehen die Balken, dann
	# ist _bars_pending 0 und der Wechsel läuft ohne Pause. Ein Ausblenden davor zählt schon zur Wartezeit.
	var pending := _bars_pending()
	if pending > 0.0:
		var wait := pending + CAPTION_AFTER_BARS - fade_out
		if wait > 0.0:
			_caption_tween.tween_interval(wait)
	# Die Animation (Flackern, Band, Name entschlüsseln, Satz einschreiben) treibt die Ansicht selbst ab dem Setzen der
	# Zeile (subtitle_view._t); hier nur das Einblenden
	var line := text.strip_edges()
	_caption_tween.tween_callback(func() -> void: _caption.line = line)
	_caption_tween.tween_property(_caption, "modulate:a", 1.0, CAPTION_FADE * 0.5)


## MULTIPLAYER STUFE 4 (2026-11-18): Mitspieler – der Host hat die Sequenz übersprungen (cut_skip): wie Esc, Stimme sofort aus
func net_skip() -> void:
	if not playing or _skip:
		return
	_skip = true
	var audio := _audio()
	if audio != null:
		audio.stop_voice()
