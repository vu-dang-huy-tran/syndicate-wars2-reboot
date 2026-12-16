extends SceneTree
## ug_shader_check.gd – SHADER-PRÜFUNG HEADLESS für die Untergrund-Etappen: Der Dummy-Renderer lässt den ShaderLanguage-
## Compiler trotzdem laufen (shader_set_code) und druckt „SHADER ERROR: …“ samt Zeile. Geprüft werden
##   - jede Datei aus UG_SHADERS (Komma-Liste von res://-Pfaden; Vorgabe: Untergrund- und Brücken-Shader),
##   - ein Probe-Shader, der shaders/underground_cut.gdshaderinc ZWEIMAL einbindet (der #ifndef-Schutz muss halten) und
##     sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD) so aufruft, wie es die Bodenshader tun sollen.
## Aufruf über den Sperr-Läufer (nie zwei Godot gleichzeitig):
##   python -I <scratchpad>/godot_run.py --timeout 120 -- --headless --path . \
##       --script res://tools/underground_tests/ug_shader_check.gd
## Ergebnis: keine Zeile „SHADER ERROR“ und am Ende „UG_SHADER_CHECK DONE n=…“. Fängt Syntax- und Symbolfehler;
## Instanz-Uniform-Grenzen und Eigenheiten des echten Backends zeigt erst ein Fensterlauf.

const DEFAULT_SHADERS := ["res://shaders/underground_liner.gdshader", "res://shaders/underground_glass.gdshader",
	"res://shaders/skybridge.gdshader", "res://shaders/skybridge_glass.gdshader", "res://shaders/kiosk.gdshader",
	"res://shaders/outline_dither.gdshader", "res://shaders/street_surface.gdshader", "res://shaders/road_surface.gdshader",
	"res://shaders/lawn_surface.gdshader", "res://shaders/holo_dancer.gdshader", "res://shaders/holo_dancer_hair.gdshader",
	"res://shaders/disco_beam.gdshader", "res://shaders/stage_haze.gdshader",
	"res://shaders/conveyor_belt.gdshader", "res://shaders/cyborg_body.gdshader", "res://shaders/weld_spark.gdshader",
	"res://shaders/car_glass_clear.gdshader", "res://shaders/car_cabin.gdshader", "res://shaders/head_skin.gdshader",
	"res://shaders/body_skin.gdshader"]
const PROBE_CODE := """shader_type spatial;
#include "res://shaders/underground_cut.gdshaderinc"
#include "res://shaders/underground_cut.gdshaderinc"
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (sw2_cut_ground(world_pos, CAMERA_POSITION_WORLD)) {
		discard;
	}
	ALBEDO = vec3(0.5);
}
"""

var _frames := 0
var _count := 0


func _initialize() -> void:
	var paths: Array = DEFAULT_SHADERS.duplicate()
	var env := OS.get_environment("UG_SHADERS").strip_edges()
	if env != "":
		paths = Array(env.split(",", false))
	for path: Variant in paths:
		var p := String(path).strip_edges()
		var shader: Variant = load(p)
		if not (shader is Shader):
			print("UG_SHADER_CHECK FAIL not loadable: %s" % p)
			continue
		_attach(shader as Shader, p)
	var probe := Shader.new()
	probe.code = PROBE_CODE
	_attach(probe, "probe(underground_cut.gdshaderinc x2)")


func _attach(shader: Shader, label: String) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = material
	root.add_child(mesh)
	_count += 1
	print("UG_SHADER_CHECK loaded %s" % label)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		print("UG_SHADER_CHECK DONE n=%d" % _count)
		quit()
	return false
