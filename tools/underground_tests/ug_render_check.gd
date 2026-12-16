extends SceneTree
## ug_render_check.gd – KURZPRÜFUNG HEADLESS der Untergrund-Darstellung (Etappe 1, RENDER): ohne Stadt, mit einem
## nachgebauten Gebäuderegister (underground_spaces + Signale).
##   1. UndergroundView: Schnittbox eines 10 × 8-m-Kellers (B1), Kamera schräg darüber – is_cut für Grubenmitte, nahen
##      Streifen, Boden hinter und neben der Grube; Globals gesetzt und nach release() wieder auf null.
##   2. UndergroundKit.basement_liner mit einem Portal: Oberflächen, Portal-Kappe, Sichtebene, theme_of.
##   3. camera_rig: pivot_abs_y taucht ab (B2), Zoom-Untergrenze wächst, NAN kehrt zur Straße zurück.
## Aufruf über den Sperr-Läufer:
##   python -I <scratchpad>/godot_run.py --timeout 120 -- --headless --path . \
##       --script res://tools/underground_tests/ug_render_check.gd
## Ergebnis: Zeilen „UG_RENDER ok …“ bzw. „UG_RENDER FAIL …“, am Ende „UG_RENDER DONE fails=n“.

const UndergroundView = preload("res://scripts/world/underground/underground_view.gd")
const UndergroundKit = preload("res://scripts/world/underground/underground_kit.gd")
const CameraRig = preload("res://scripts/camera/camera_rig.gd")


class FakeInteriors extends Node:
	signal underground_changed()
	signal floor_built(entry, level: int)
	var spaces: Array[Dictionary] = []

	func underground_spaces() -> Array[Dictionary]:
		return spaces


var _fails := 0
var _frames := 0


func _check(label: String, ok: bool) -> void:
	if ok:
		print("UG_RENDER ok %s" % label)
	else:
		_fails += 1
		print("UG_RENDER FAIL %s" % label)


func _run() -> void:
	# --- 1. Ansicht ---------------------------------------------------------------------------------------------
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 20.0, 25.0)
	var fake := FakeInteriors.new()
	root.add_child(fake)
	var view: Node = UndergroundView.new()
	root.add_child(view)
	view.setup(cam, fake)
	fake.spaces = [{"key": "H:test:28", "kind": "basement", "entry": null, "level": 28, "center": Vector3(0, -1.75, 0),
		"half": Vector3(5.0, 1.75, 4.0), "yaw": 0.0, "floor_y": -3.5, "top_y": 0.0, "focus": 0, "focus_point": Vector3.ZERO}]
	fake.underground_changed.emit()
	view._process(1.0)   # Neubau + ganz aufgedeckt
	view._process(1.0)
	_check("cut center", UndergroundView.is_cut(Vector3(0, 0, 0)))
	_check("cut near strip z=5.5", UndergroundView.is_cut(Vector3(0, 0, 5.5)))
	_check("no cut near z=9", not UndergroundView.is_cut(Vector3(0, 0, 9.0)))
	_check("no cut behind z=-6", not UndergroundView.is_cut(Vector3(0, 0, -6.0)))
	_check("no cut side x=7", not UndergroundView.is_cut(Vector3(7, 0, 0)))
	_check("sidewalk top 0.15 inside cut", UndergroundView.is_cut(Vector3(2, 0.15, 1)))
	# Der Dummy-Renderer liefert Globals nicht zurück (null) – dann zählt das CPU-Abbild
	var eye_v: Variant = RenderingServer.global_shader_parameter_get("sw2_cut_eye")
	print("UG_RENDER eye=%s (null = Dummy-Renderer)" % [eye_v])
	var vols: Array = UndergroundView._volumes
	_check("one volume", vols.size() == 1)
	if vols.size() == 1:
		var h0: Vector4 = vols[0]["h"]
		_check("h0 = half + grow, reveal 1", absf(h0.x - 5.05) < 0.001 and absf(h0.z - 4.05) < 0.001 and absf(h0.w - 1.0) < 0.001)
	# gedreht um 90°: x/z tauschen die Rollen
	fake.spaces[0]["yaw"] = PI / 2.0
	fake.underground_changed.emit()
	view._process(1.0)
	_check("yaw 90: no cut x=4.6 (half x now 4.05)", not UndergroundView.is_cut(Vector3(4.6, 0, -3.0)))
	_check("yaw 90: no cut x=-6.5", not UndergroundView.is_cut(Vector3(-6.5, 0, 0)))
	_check("yaw 90: cut (0,0,4.6) (half z now 5.05)", UndergroundView.is_cut(Vector3(0, 0, 4.6)))
	view.release()
	_check("release clears", UndergroundView._volumes.is_empty() and not UndergroundView.is_cut(Vector3.ZERO))

	# --- 2. Hülle -----------------------------------------------------------------------------------------------
	var liner: Node3D = UndergroundKit.basement_liner(null, Vector3(10, 12, 8), 6.5,
		[{"normal": Vector3.RIGHT, "offset": 1.0, "width": 3.0}], UndergroundKit.theme_of("stripclub"), Color(1, 0.2, 0.8))
	root.add_child(liner)
	var mi := liner.get_node_or_null("Liner") as MeshInstance3D
	_check("liner mesh 3 surfaces", mi != null and mi.mesh != null and mi.mesh.get_surface_count() == 3)
	_check("liner on underground layer", mi != null and mi.layers == 1 << 2 and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_check("portal cap node", liner.get_node_or_null("PortalCap_0") is MeshInstance3D)
	if mi != null:
		var aabb := mi.get_aabb()
		print("UG_RENDER liner aabb=%s" % aabb)
		_check("liner aabb -slab..height, footprint+grow", absf(aabb.position.y + 0.4) < 0.01 and absf(aabb.end.y - 6.5) < 0.01 \
			and absf(aabb.size.x - 10.1) < 0.01 and absf(aabb.size.z - 8.1) < 0.01)
		_check("cut_info slab line B2", (mi.get_instance_shader_parameter("cut_info") as Vector4).z > 2.9)
	_check("theme_of", UndergroundKit.theme_of("datenfestung") == 2 and UndergroundKit.theme_of("") == 0)

	# --- 3. Kamera ----------------------------------------------------------------------------------------------
	var rig: Node3D = CameraRig.new()
	root.add_child(rig)
	rig.pivot_abs_y = -6.5
	rig.set_zoom(12.0)
	for i in 400:
		rig._process(1.0 / 60.0)
	print("UG_RENDER rig y=%.2f dist=%.2f" % [rig.position.y, rig.distance])
	_check("rig dives to B2", absf(rig.position.y + 6.5) < 0.1)
	_check("rig zoom floor B2 ~14.8", rig.distance > 14.7 and rig.distance < 15.0)
	_check("camera above ground", rig.position.y + rig.distance * sin(deg_to_rad(rig.pitch_deg)) > 2.9)
	rig.pivot_abs_y = NAN
	for i in 400:
		rig._process(1.0 / 60.0)
	rig.set_zoom(12.0)
	_check("rig back at street", absf(rig.position.y) < 0.05 and absf(rig.distance - 12.0) < 0.001)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		_run()   # erst jetzt ist root im Baum (global_position)
	if _frames == 3:
		print("UG_RENDER DONE fails=%d" % _fails)
		quit()
	return false
