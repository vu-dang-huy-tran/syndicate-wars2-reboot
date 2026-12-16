extends Node3D
## editor_terrain.gd – GELÄNDE-PINSEL des Missionseditors. Hält eine Arbeitskopie der Höhenkarte (terrain.gd), zeigt
## sie als halbdurchsichtige Fläche mit Höhenlinien über der Stadt und malt mit Heben / Senken / Glätten /
## Einebnen / Zurücksetzen darauf. Die echte Stadt steht erst nach REBUILD (F6) auf dem Gelände.
##
## Die Vorschau ist in Kacheln geteilt (CHUNK x CHUNK Rasterzellen): Ein Pinselstrich baut nur die Kacheln neu,
## die er berührt – die ganze Karte (167 x 167 Punkte) in jedem Bild neu zu bauen kostete spürbar.

const Terrain = preload("res://scripts/world/terrain.gd")
const Config = preload("res://scripts/config.gd")

const CHUNK := 24
const PREVIEW_LIFT := 0.35   # über der (noch flachen) Stadt, damit die Fläche nicht mit dem Boden flimmert

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform float opacity = 0.42;
uniform float hatch_deg = 15.0;   // Config.TERRAIN_HATCH_SLOPE_DEG (aus _ready gesetzt)
uniform float walk_deg = 25.0;    // Config.WALK_MAX_SLOPE_DEG – ab hier keine Navigation mehr
varying float height;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height = wpos.y;
}
void fragment() {
	// Farbe nach Höhe: tief blau, eben dunkel, Hügel grün -> gelb -> rot
	float h = height;
	vec3 low = vec3(0.1, 0.35, 1.0);
	vec3 flat_c = vec3(0.12, 0.14, 0.22);
	vec3 mid = vec3(0.2, 0.95, 0.45);
	vec3 high = vec3(1.0, 0.8, 0.2);
	vec3 top = vec3(1.0, 0.25, 0.2);
	vec3 c = h < 0.0 ? mix(flat_c, low, clamp(-h / 10.0, 0.0, 1.0))
		: (h < 12.0 ? mix(flat_c, mid, clamp(h / 6.0, 0.0, 1.0)) : mix(high, top, clamp((h - 12.0) / 24.0, 0.0, 1.0)));
	if (h >= 6.0 && h < 12.0) { c = mix(mid, high, (h - 6.0) / 6.0); }
	// Höhenlinien alle 2 m, kräftiger alle 10 m
	float line2 = abs(fract(h / 2.0 + 0.5) - 0.5) * 2.0 / max(fwidth(h / 2.0) * 2.0, 0.0001);
	float line10 = abs(fract(h / 10.0 + 0.5) - 0.5) * 2.0 / max(fwidth(h / 10.0) * 2.0, 0.0001);
	float a = opacity;
	if (abs(h) > 0.05) {
		c = mix(c * 1.6, c, clamp(line2, 0.0, 1.0));
		c = mix(vec3(1.0), c, clamp(line10, 0.0, 1.0));
	} else {
		a *= 0.35;   // ebenes Gelände kaum sichtbar
	}
	// ZU STEIL FÜR HÄUSER: ab 15° rot schraffiert, ab 25° (Grenze der Navigation) voll rot. Häuser stehen auf ebenen
	// Flächen; an steilerem Hang entstehen unbegehbare Rampen vor den Türen (gemessen 2026-09-27, block_builder._house).
	vec3 n = normalize(cross(dFdx(wpos), dFdy(wpos)));
	float slope = degrees(acos(clamp(abs(n.y), 0.0, 1.0)));
	if (slope > hatch_deg) {
		float hatch = step(0.5, fract((wpos.x + wpos.z) / 3.0));
		float k = slope > walk_deg ? 0.85 : 0.45 * hatch;
		c = mix(c, vec3(1.0, 0.12, 0.1), k);
		a = max(a, 0.5 * k + 0.2);
	}
	ALBEDO = c;
	ALPHA = a;
}
"""

var values: PackedFloat32Array = Terrain.blank()
var _chunks := {}        # Vector2i (Kachel) -> MeshInstance3D
var _material: ShaderMaterial


func _init() -> void:
	name = "EditorTerrain"


func _ready() -> void:
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.render_priority = 4
	# Grenzen aus EINER Stelle (config.gd): dieselbe Steigung sperrt Navigation und Figuren (walker-Hangsperre)
	_material.set_shader_parameter("hatch_deg", Config.TERRAIN_HATCH_SLOPE_DEG)
	_material.set_shader_parameter("walk_deg", Config.WALK_MAX_SLOPE_DEG)
	visible = false


## Arbeitskopie aus der Mission laden (auch nach Rückgängig) und die ganze Vorschau neu bauen
func load_from(data: Dictionary) -> void:
	var city: Dictionary = data.get("city", {})
	var terrain: Variant = city.get("terrain", {})
	values = Terrain.decode(terrain if terrain is Dictionary else {})
	if visible:
		rebuild_all()


func to_data() -> Dictionary:
	return Terrain.encode(values)


func show_preview(on: bool) -> void:
	if on == visible:
		return
	visible = on
	if on:
		rebuild_all()


func is_flat() -> bool:
	for v in values:
		if absf(v) > 0.005:
			return false
	return true


func height_range() -> Vector2:
	var lo := 0.0
	var hi := 0.0
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return Vector2(lo, hi)


## Höhe der Arbeitskopie an (x, z)
func height_at(x: float, z: float) -> float:
	return Terrain.sample(values, x, z)


## Punkt der Arbeitskopie unter dem Mauszeiger: Strahl in 2-m-Schritten, dann halbiert. INF = kein Treffer.
func pick(camera: Camera3D, screen: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var t := 0.0
	var step := 2.0
	var prev := from
	for i in 3000:
		var p := from + dir * t
		if absf(p.x) > Terrain.HALF_EXTENT + 200.0 or absf(p.z) > Terrain.HALF_EXTENT + 200.0:
			if t > 50.0 and p.y < -50.0:
				break
		var h := height_at(p.x, p.z) + PREVIEW_LIFT
		if p.y <= h:
			var lo := t - step
			var hi := t
			for k in 12:
				var mid := (lo + hi) * 0.5
				var q := from + dir * mid
				if q.y <= height_at(q.x, q.z) + PREVIEW_LIFT:
					hi = mid
				else:
					lo = mid
			var hit := from + dir * hi
			return Vector3(hit.x, height_at(hit.x, hit.z), hit.z)
		prev = p
		t += step
		if t > 6000.0:
			break
	return Vector3.INF


## Ein Pinseltupfer; baut die berührten Kacheln neu
func dab(mode: String, center: Vector3, radius: float, amount: float, target := 0.0) -> void:
	var touched := Terrain.brush(values, mode, center, radius, amount, target)
	var c0 := Vector2i(touched.position.x / CHUNK, touched.position.y / CHUNK)
	var c1 := Vector2i(touched.end.x / CHUNK, touched.end.y / CHUNK)
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			_build_chunk(Vector2i(cx, cz))


func reset_all() -> void:
	values = Terrain.blank()
	rebuild_all()


func rebuild_all() -> void:
	var count := int(ceil(float(Terrain.SIZE - 1) / CHUNK))
	for cz in count:
		for cx in count:
			_build_chunk(Vector2i(cx, cz))


func _build_chunk(chunk: Vector2i) -> void:
	var x0 := chunk.x * CHUNK
	var z0 := chunk.y * CHUNK
	var x1 := mini(x0 + CHUNK, Terrain.SIZE - 1)
	var z1 := mini(z0 + CHUNK, Terrain.SIZE - 1)
	if x0 >= x1 or z0 >= z1:
		return
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var w := x1 - x0 + 1
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := Terrain.point(ix, iz)
			verts.append(Vector3(p.x, values[iz * Terrain.SIZE + ix] + PREVIEW_LIFT, p.z))
	for iz in range(z1 - z0):
		for ix in range(x1 - x0):
			var a := iz * w + ix
			indices.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node: MeshInstance3D = _chunks.get(chunk)
	if node == null:
		node = MeshInstance3D.new()
		node.material_override = _material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 64.0
		add_child(node)
		_chunks[chunk] = node
	node.mesh = mesh
