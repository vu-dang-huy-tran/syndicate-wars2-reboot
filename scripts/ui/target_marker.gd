extends MeshInstance3D
## target_marker.gd – Pulsierender Ring, der das aktuelle Laufziel des Agenten markiert.
## GEHEN ODER RENNEN (Nutzerwunsch 2026-10-01): Gehen = der eine, ruhig pulsierende Ring; Rennen = zusätzlich ein
## innerer Ring (Zielscheibe) und ein schnellerer Takt. Kein Text: Das Bild bleibt aufgeräumt (minimal-hud).

const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const PULSE_WALK := 0.008     # Takt des Pulsierens (rad je ms)
const PULSE_RUN := 0.015

var _run_ring: MeshInstance3D
var _running := false


func setup(materials: MaterialLibrary) -> void:
	name = "TargetMarker"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.4
	mesh = torus
	material_override = materials.emissive(Color(0.2, 1.0, 0.4), 4.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	# Innerer Ring fürs Rennen: derselbe Stoff, kleiner – von der Kamera aus eine Zielscheibe
	var inner := TorusMesh.new()
	inner.inner_radius = 0.1
	inner.outer_radius = 0.18
	_run_ring = MeshInstance3D.new()
	_run_ring.name = "RunRing"
	_run_ring.mesh = inner
	_run_ring.material_override = material_override
	_run_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_run_ring.visible = false
	add_child(_run_ring)


## running = true: Renntempo (zweiter Ring), sonst Gehtempo.
func show_at(world_pos: Vector3, running := false) -> void:
	global_position = world_pos + Vector3(0.0, 0.05, 0.0)
	_running = running
	if _run_ring != null:
		_run_ring.visible = running
	visible = true


func _process(_delta: float) -> void:
	if visible:
		var pulse := 1.0 + 0.2 * sin(Time.get_ticks_msec() * (PULSE_RUN if _running else PULSE_WALK))
		scale = Vector3(pulse, 1.0, pulse)
