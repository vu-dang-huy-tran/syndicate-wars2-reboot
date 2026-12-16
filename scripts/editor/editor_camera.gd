extends Node3D
## editor_camera.gd – Kamera des Missionseditors. Anders als die Spielkamera (camera_rig.gd) darf sie alles:
## ganz weit hinaus (die ganze Stadt im Bild), steil von oben (Grundriss), flach von der Seite, um Häuser.
##
## Die GEOMETRIE ist aber dieselbe wie im Spiel: Pivot dreht um Y (yaw), die Kamera hängt um pitch geneigt
## im Abstand distance dahinter. Eine im Editor aufgenommene Kameraeinstellung (Zwischensequenz) sieht im Spiel
## deshalb exakt so aus – cutscene_player.gd setzt dieselben drei Zahlen am camera_rig.
##
## Bedienung (alles gedämpft wie im Spiel, siehe camera_rig._zug):
##   WASD / Pfeile      schieben (Umschalt = schneller)
##   Q / E              drehen
##   Mausrad            zoomen – auf den Punkt unter dem Zeiger zu
##   mittlere Taste     ziehen = Stadt greifen und verschieben
##   linke Taste        ziehen auf leerem Boden (Werkzeug SELECT) = ebenso greifen (start_grab/end_grab)
##   rechte Taste       ziehen = um den Pivot kreisen (drehen + neigen)
##   Alt + linke Taste  ziehen = ebenso kreisen (für Touchpads)

const Config = preload("res://scripts/config.gd")

const DIST_MIN := 6.0
const DIST_MAX := 1150.0
const PITCH_MIN := 12.0
const PITCH_MAX := 89.5
const PAN_SPEED := 0.9          # Anteil des Abstands je Sekunde
const TURN_SPEED := 110.0       # Grad je Sekunde (Q/E)
const ORBIT_DEG_PER_PX := 0.28
const ZOOM_FACTOR := 1.16       # je Rasterstufe
const SMOOTH := 14.0

var camera: Camera3D
## Soll-Werte (Tasten, Maus); die Ist-Werte laufen weich hinterher.
var pivot := Vector3.ZERO
var yaw := Config.CAMERA_YAW_DEG
var pitch := Config.CAMERA_PITCH_DEG
var distance := 140.0
var _pivot_now := Vector3.ZERO
var _yaw_now := Config.CAMERA_YAW_DEG
var _pitch_now := Config.CAMERA_PITCH_DEG
var _dist_now := 140.0

## Tastatur abgeschaltet (Textfeld hat den Fokus) – setzt der Editor.
var keys_enabled := true
## Boden unter dem Pivot (Gelände): Beim Schieben folgt die Pivothöhe ihm, sonst kreiste man über hügeligem Gelände
## um einen Punkt in der Luft oder im Hang. Ungültig = Pivothöhe bleibt, wie sie ist (Etagenansicht setzt sie selbst).
var ground := Callable()
var _drag := 0                  # 0 nichts, 1 greifen (mittlere Taste), 2 kreisen
var _drag_moved := 0.0          # zurückgelegte Pixel beim Ziehen (Rechtsklick ohne Ziehen = Abbruch im Editor)
var _grab_point := Vector3.INF


func _init() -> void:
	name = "EditorCamera"
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = Config.CAMERA_FOV
	camera.near = 0.4
	camera.far = 2400.0
	add_child(camera)
	var listener := AudioListener3D.new()
	add_child(listener)


func _ready() -> void:
	camera.current = true
	snap()


static func _zug(speed: float, delta: float) -> float:
	return 1.0 - exp(-speed * delta)


## Ist-Werte sofort auf die Soll-Werte (nach dem Laden, beim Zurücksetzen der Ansicht)
func snap() -> void:
	_pivot_now = pivot
	_yaw_now = yaw
	_pitch_now = pitch
	_dist_now = distance
	_apply()


## Weich zu einem Punkt fahren; dist < 0 behält den Abstand.
func focus(world: Vector3, dist := -1.0) -> void:
	pivot = world
	if dist > 0.0:
		distance = clampf(dist, DIST_MIN, DIST_MAX)


## Draufsicht wie ein Grundriss (Norden oben)
func top_view() -> void:
	pitch = PITCH_MAX
	yaw = 0.0


## Blickwinkel des Spiels (40° Neigung, 45° gedreht)
func game_view() -> void:
	pitch = Config.CAMERA_PITCH_DEG
	yaw = Config.CAMERA_YAW_DEG
	distance = clampf(distance, DIST_MIN, 90.0)


## Liefert true, wenn das Ereignis der Kamera gehörte (dann bekommt es das Werkzeug nicht).
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var factor := 1.0 / ZOOM_FACTOR if mb.button_index == MOUSE_BUTTON_WHEEL_UP else ZOOM_FACTOR
			if mb.shift_pressed:
				factor = pow(factor, 3.0)
			_zoom_at(mb.position, factor)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_drag = 1
				_grab_point = _plane_point(mb.position, pivot.y)
			else:
				_drag = 0
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.alt_pressed):
			if mb.pressed:
				_drag = 2
				_drag_moved = 0.0
				return mb.button_index == MOUSE_BUTTON_LEFT   # Rechtsklick ohne Ziehen darf das Werkzeug noch sehen
			if _drag == 2:
				_drag = 0
				# kurzer Rechtsklick (kaum gezogen) ist ein Klick für das Werkzeug, kein Kreisen
				return _drag_moved > 4.0
		return false
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag == 1 and _grab_point != Vector3.INF:
			# GREIFEN: Der Punkt, der beim Drücken unter dem Zeiger lag, bleibt unter dem Zeiger
			_pivot_now = pivot
			_apply()
			var now := _plane_point(mm.position, _grab_point.y)
			if now != Vector3.INF:
				pivot += Vector3(_grab_point.x - now.x, 0.0, _grab_point.z - now.z)
				_pivot_now = pivot
				_apply()
			return true
		if _drag == 2:
			_drag_moved += mm.relative.length()
			if _drag_moved > 4.0:
				yaw = wrapf(yaw - mm.relative.x * ORBIT_DEG_PER_PX, 0.0, 360.0)
				pitch = clampf(pitch + mm.relative.y * ORBIT_DEG_PER_PX, PITCH_MIN, PITCH_MAX)
				# Beim Kreisen läuft der Winkel direkt mit – gedämpft fühlte es sich schwammig an
				_yaw_now = yaw
				_pitch_now = pitch
			return true
	return false


## Kreisen läuft gerade (der Editor zeigt dann keinen Platzierungs-Schatten)
func is_dragging() -> bool:
	return _drag != 0


## Greifen von außen starten: Werkzeug SELECT zieht mit links auf leerem Boden die Stadt wie mit der mittleren
## Taste. screen = Stelle, an der die Taste gedrückt wurde – dieser Punkt bleibt dann unter dem Zeiger.
func start_grab(screen: Vector2) -> void:
	_drag = 1
	_grab_point = _plane_point(screen, pivot.y)


func end_grab() -> void:
	_drag = 0


func _zoom_at(screen: Vector2, factor: float) -> void:
	var target := clampf(distance * factor, DIST_MIN, DIST_MAX)
	var hit := _plane_point(screen, pivot.y)
	if hit != Vector3.INF and distance > 0.01:
		var share := 1.0 - target / distance
		pivot += Vector3(hit.x - pivot.x, 0.0, hit.z - pivot.z) * share
	distance = target


## Schnittpunkt des Zeigerstrahls mit der waagerechten Ebene y = height (INF, wenn parallel oder dahinter)
func _plane_point(screen: Vector2, height: float) -> Vector3:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector3.INF
	var t := (height - from.y) / dir.y
	if t < 0.0:
		return Vector3.INF
	return from + dir * t


func _process(delta: float) -> void:
	if keys_enabled:
		var fast := 3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		var input_dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			input_dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			input_dir.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			input_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			input_dir.x += 1.0
		# Strg hält die Tastatur für Kürzel frei (Strg+S, Strg+D …)
		if input_dir != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
			var basis := Basis(Vector3.UP, deg_to_rad(yaw))
			var move := basis.x * input_dir.x + basis.z * input_dir.y
			move.y = 0.0
			pivot += move.normalized() * maxf(distance, 20.0) * PAN_SPEED * fast * delta
		if Input.is_key_pressed(KEY_Q) and not Input.is_key_pressed(KEY_CTRL):
			yaw = wrapf(yaw - TURN_SPEED * delta, 0.0, 360.0)
			_yaw_now = yaw
		if Input.is_key_pressed(KEY_E) and not Input.is_key_pressed(KEY_CTRL):
			yaw = wrapf(yaw + TURN_SPEED * delta, 0.0, 360.0)
			_yaw_now = yaw
	var limit := Config.city_size() * 0.5 + 60.0   # kleinere Stadt einer Mission (city_size.gd)
	pivot.x = clampf(pivot.x, -limit, limit)
	pivot.z = clampf(pivot.z, -limit, limit)
	if ground.is_valid():
		pivot.y = float(ground.call(pivot.x, pivot.z))
	var k := _zug(SMOOTH, delta)
	_pivot_now = _pivot_now.lerp(pivot, k)
	# Winkel über den kürzesten Weg nachziehen (359° -> 1° ist ein kleiner Schritt, keine Umdrehung)
	_yaw_now = _yaw_now + wrapf(yaw - _yaw_now, -180.0, 180.0) * k
	_pitch_now = lerpf(_pitch_now, pitch, k)
	_dist_now = lerpf(_dist_now, distance, k)
	_apply()


func _apply() -> void:
	position = _pivot_now
	rotation_degrees = Vector3(0.0, _yaw_now, 0.0)
	var p := deg_to_rad(_pitch_now)
	camera.position = Vector3(0.0, sin(p), cos(p)) * _dist_now
	camera.rotation = Vector3(-p, 0.0, 0.0)
	camera.far = clampf(_dist_now * 4.0 + 400.0, 600.0, 4000.0)


## Aktuelle Einstellung (für eine Zwischensequenz-Einstellung „aus der Ansicht“)
func current_shot() -> Dictionary:
	return {"pos": pivot, "zoom": distance, "yaw": yaw, "pitch": pitch}
