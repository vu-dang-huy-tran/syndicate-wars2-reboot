extends Node
## fire_director.gd – Der Takt für das Feuerbudget. Er tut genau zwei Dinge, beide je FIRE_TICK:
##   1. Er meldet fx.gd, WO die Kamera steht. fx.gd konnte das bis heute nicht selbst herausfinden –
##      _eye() fragte parent.get_viewport().get_camera_3d(), die Kamera hängt aber im SubViewport
##      (pixel_viewport.gd), während combat, destruction und props unter main hängen. Deren Viewport
##      führt keine Camera3D, also lief jeder Effekt seit immer auf den Ausweichwert.
##   2. Er lässt fx.gd die laufenden Brände nach Abstand neu einstufen (Fx.retune_fires).
## Vorbild ist activity_manager.gd: ein kleiner Knoten mit eigenem Takt, der nichts anfasst, was sich
## nicht geändert hat. fx.gd selbst bleibt dabei statisch und hält KEINEN Knotenverweis – es bekommt je
## Takt zwei Vector3 und sonst nichts. Das ist Absicht: Ein statischer Verweis auf einen Knoten, der den
## Abbau des Szenenbaums überlebt, ist der dokumentierte Absturz beim Beenden (Exit 139, siehe Fx.release).
##
## ZWEI VERSCHIEDENE ORTE, und das ist kein Versehen:
##   Der PIVOT entscheidet über die Stufen – er ist der Punkt, den der Spieler ansieht, und er liegt
##   mitten im Bild. Die KAMERA steht je nach Zoom 12 bis 70 m schräg dahinter; sie ist der richtige
##   Bezug für die zur Kamera gedrehten Bänder (Fx._eye) und für die Sichtweiten, die der Renderer
##   ohnehin zur Kamera misst.

const Fx = preload("res://scripts/combat/fx.gd")

var _camera_rig
var _tick := 0.0


func _init() -> void:
	name = "FireDirector"


func setup(camera_rig) -> void:
	_camera_rig = camera_rig
	update_now()


func _process(delta: float) -> void:
	if _camera_rig == null:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = Fx.FIRE_TICK
	update_now()


## Einmal von Hand einstufen (Start, und wenn das Grafik-Panel die Deckel verstellt hat).
func update_now() -> void:
	if _camera_rig == null:
		return
	var camera: Camera3D = _camera_rig.camera
	if camera != null:
		Fx.eye_position = camera.global_position
	Fx.retune_fires(_camera_rig.position)
