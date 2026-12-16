extends RefCounted
## dancer_stage_fx.gd – NEBEL UND DISCOLICHT um die Holo-Tänzerinnen (Nutzer 2026-10-20: „auch nebel und discolichter für die
## tänzerinnen einbauen“).
##
## Um jede Tänzerin in Kameranähe steht eine kleine Lichtanlage (Rig), bei mehreren dicht beieinander (eine Bühne) eine
## gemeinsame:
##   * NEBEL (shaders/stage_haze.gdshader): flache Schwaden am Boden, ein geteiltes Netz, Drift im Vertex-Shader. Additiv –
##     im dunklen Club sieht man Nebel nur, wo Licht hineinfällt: unter den Lichtflecken, an den Lampen, dazu ein schwacher
##     Grundschimmer in der Farbe der Tänzerin. Draußen größer und dünner. Über ihrem Gesicht bleibt immer ein Loch.
##   * STRAHLEN (shaders/disco_beam.gdshader): STAGE_FX_BEAMS farbige Lichtbänder. In einer Etage von einer gedachten
##     Traverse knapp unter der Decke (die Etage ist aufgeschnitten, oben sieht man nur Schienen auf 2,94 m) schräg auf den
##     Boden um sie herum; draußen vom Rand ihres Projektortellers schräg in den Himmel (Fächer). Die Lampen hängen NIE auf
##     der Kameraseite (aus 40° läge eine Lampe dort genau vor ihrem Gesicht) und jeder Strahl bleibt in seinem Winkelbereich –
##     er kreuzt sie nie.
##   * LICHTFLECKEN: je Strahl ein Decal mit Leuchttextur (legt sich auch über Möbel und Figuren), draußen zwei Flecken „von
##     oben“, dazu ein langsam drehendes Punktmuster wie von einer Spiegelkugel (ein Decal).
##   * EIN echtes Licht je Anlage (SpotLight3D, ohne Schatten), es folgt dem Leitstrahl und färbt Figuren und Möbel. Mehr
##     nicht: Jedes sichtbare Licht kostet ~10 µs Render-CPU (big-city-performance).
## TAKT: Ein Schlag = HoloDancer.SWAY / 4 = 0,6 s (100 BPM), die Uhr rastet auf die Tanzposition der Leit-Tänzerin ein – die
## Akzente fallen auf ihre Hüftstöße. Muster wechseln alle 8 Schläge (Fächer, Kreisen, Sprünge, Pulsieren mit Lauflicht), Farben
## alle 4, die letzten 2 Schläge jeder 32er-Phrase ein sanftes Stroboskop.
## BUDGET: höchstens Config.STAGE_FX_MAX_RIGS Anlagen, nach waagerechtem Abstand zum Kamera-Pivot (draußen STAGE_FX_RANGE, in
## einer Etage STAGE_FX_RANGE_INSIDE), nur Tänzerinnen im Bild (ihr VisibleOnScreenEnabler3D) – in einer Etage also nur die
## gezeigte eines offenen Hauses. Anlagen werden beim ersten Bedarf gebaut und danach wiederverwendet (Pool), eine freie steht
## versteckt. Je Bild Arbeit nur für die aktiven: ~25 RenderingServer-Aufrufe je Anlage, die Auswahl läuft alle 0,25 s.
## KAPUTT: Zerschossen (Meta holo_broken), Projektor aus (props._holo_base_off -> power_off: Strahlen flackern und erlöschen),
## Stromausfall (Körper versteckt), Etage ausgeblendet – die Strahlen gehen aus, der Nebel verzieht sich langsam.
##
## ANBINDUNG: HoloDancer.create meldet jede Tänzerin über adopt() an (sobald sie im Baum steht). Der Leiter (Knoten
## "DancerStageFx") hängt sich selbst unter die laufende Szene und stirbt mit ihr. Keine Würfe aus _ctx.rng: Muster und Farben
## kommen aus dem Fußpunkt (Salz 7431) und der Showzeit.

const Config = preload("res://scripts/config.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const BEAM_SHADER := preload("res://shaders/disco_beam.gdshader")
const HAZE_SHADER := preload("res://shaders/stage_haze.gdshader")

const MAX_BEAMS := 6            # Bänder im geteilten Netz (= Uniform-Felder des Shaders)
const SPOTS := 5                # Lichtquellen im Nebel-Shader
const FACES := 4                # Gesichter mit Loch im Nebel
const BEAT := HoloDancer.SWAY / 4.0
const SELECT_TICK := 0.25
const SALT := 7431
const POOL_EXTRA := 2           # so viele Anlagen dürfen über MAX hinaus noch ausblenden
## Lampen: Winkel vom Rücken der Tänzerin aus (von der Kamera weg), je Lampe. ±1,85 rad = seitlich (±74° zur Kamera), ±0,65 =
## hinten. Nie auf der Kameraseite.
const EMIT_SPREAD := [1.85, 0.65, -0.65, -1.85, 1.25, -1.25]
const SWING := 0.95             # so weit schwenkt ein Strahl um seine Lampe (rad, ±)
const BEAM_SEGMENTS := 8
## INNEN (Etage): Traverse knapp unter den Deckenschienen, Ziele auf dem Boden im Ring R_MIN..reach
const TRUSS_TOP := 2.72         # Lampenhöhe über dem Fußboden (Schienen 2,94, Keller-Decke 2,9)
const TRUSS_RADIUS := 1.35
const R_MIN := 0.85
const REACH_INSIDE := 2.5
const W_LAMP := 0.03            # halbe Kernbreite an der Lampe (m)
const W_END := 0.2              # … am Boden
const SPOT_INSIDE := 0.4        # halbe Breite des Lichtflecks (m)
## DRAUSSEN: Fächer vom Tellerrand in den Himmel
const PLATE_RADIUS := 0.45
const TILT := Vector2(0.12, 0.62)   # Neigung aus der Senkrechten (rad)
const W_UP_LAMP := 0.04
const W_UP_END := 0.3
const REACH_OUTSIDE := 3.0
const SPOT_OUTSIDE := 0.55
const LIGHT_HEIGHT := 4.5       # draußen: das echte Licht steht so hoch über ihr (×Größe) und zielt auf den ersten Fleck
const GROUND_PROBE := 0.8       # so tief darf der Boden unter ihren Füßen liegen, damit Nebel und Flecken draußen „liegen“
const DECAL_DEPTH := 2.4
const MIRROR_SPIN := 0.33       # rad/s
const FADE_IN := 0.6
const FADE_OUT := 0.7
const FOG_FADE := 1.6           # so lange verzieht sich der Nebel, wenn sie zerstört wird
const FACE_AT := [0.9, 0.66, 0.55]   # Gesichtshöhe je Tanz (STAND, FLOOR, SIT) als Anteil der Standhöhe

static var _director_id := 0


## Eine Tänzerin anmelden (HoloDancer.create, sobald sie im Baum steht).
static func adopt(root: Node3D) -> void:
	if not Config.STAGE_FX or OS.get_environment("SW2_NO_STAGE_FX") != "":
		return
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	var director := _director(root.get_tree())
	if director != null:
		director.track(root)


## Projektor aus (props._holo_base_off): die Anlage dieser Tänzerin geht sofort aus, laut = die Strahlen flackern dabei.
static func power_off(root: Node3D, loud := false) -> void:
	var director: Variant = instance_from_id(_director_id) if _director_id != 0 else null
	if director is Director:
		(director as Director).kill(root, loud)


## Messläufe: headless gibt es kein is_on_screen() – mit true zählt jede Tänzerin in Reichweite als „im Bild“.
static func set_force_on_screen(on: bool) -> void:
	Director.force_on_screen = on


## Für Messläufe: {"rigs": aktive Anlagen, "usec": Rechenzeit des letzten Bildes, "tracked": angemeldete Tänzerinnen}.
static func stats() -> Dictionary:
	var director: Variant = instance_from_id(_director_id) if _director_id != 0 else null
	if director is Director:
		return (director as Director).stats
	return {}


static func _director(tree: SceneTree) -> Director:
	var existing: Variant = instance_from_id(_director_id) if _director_id != 0 else null
	if existing is Director and not (existing as Node).is_queued_for_deletion():
		return existing
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var director := Director.new()
	director.name = "DancerStageFx"
	host.add_child.call_deferred(director)
	_director_id = director.get_instance_id()
	return director


# ==============================================================================
#  Eine Tänzerin (Stand der Dinge, einmal ermittelt)
# ==============================================================================

class Info:
	extends RefCounted
	var root: Variant = null           # Node3D – kann freigegeben werden, darum untypisiert
	var id := 0
	var prepared := false
	var skip := false
	var body: MeshInstance3D = null
	var enabler: VisibleOnScreenNotifier3D = null
	var player: AnimationPlayer = null
	var interior := false
	var floor_y := 0.0
	var standing := 1.78
	var style := 0
	var d2 := 0.0

	func prepare() -> void:
		prepared = true
		var r: Node3D = root
		body = r.get_node_or_null("Skeleton3D/Body") as MeshInstance3D
		player = r.get_node_or_null("Dance") as AnimationPlayer
		for child in r.get_children():
			if child is VisibleOnScreenNotifier3D:
				enabler = child
		standing = HoloDancer.standing_height(r)
		style = clampi(int(r.get_meta("holo_style", 0)), 0, 2)
		skip = body == null or standing > Config.STAGE_FX_GIANT
		# In einer Etage? Der Etagenknoten heißt "Floor_<Ebene>_<Nutzung>", hängt unter "<Haus>_Interior" und liegt auf
		# Fußbodenhöhe (building_interiors._ensure_floor). Ein begehbares Dach ("Floor_<n>_rooftop") ist draußen.
		var node := r.get_parent()
		while node != null:
			var parent := node.get_parent()
			if node is Node3D and parent != null and String(node.name).begins_with("Floor_") \
					and String(parent.name).ends_with("_Interior"):
				if not String(node.name).ends_with("_rooftop"):
					interior = true
					floor_y = (node as Node3D).global_position.y
				break
			node = parent

	func showing() -> bool:
		if not is_instance_valid(root):
			return false
		var r: Node3D = root
		if not r.is_inside_tree() or r.has_meta("holo_broken") or not r.is_visible_in_tree():
			return false
		return body != null and is_instance_valid(body) and body.visible and body.transparency < 0.97

	func on_screen() -> bool:
		return enabler != null and is_instance_valid(enabler) and enabler.is_on_screen()

	## Sichtbarkeit beim Ein-/Ausblenden der Etage (building_interiors setzt transparency).
	func shown() -> float:
		return 1.0 - clampf(body.transparency, 0.0, 1.0) if body != null and is_instance_valid(body) else 0.0

	func face() -> Vector4:
		var r: Node3D = root
		var at := r.global_position + Vector3.UP * standing * float(FACE_AT[style])
		return Vector4(at.x, at.y, at.z, 0.2 * standing + 0.06)


# ==============================================================================
#  Leiter: Auswahl und Takt
# ==============================================================================

class Director:
	extends Node
	static var force_on_screen := false
	var stats := {"rigs": 0, "usec": 0, "tracked": 0}
	var _list: Array = []          # Info
	var _known := {}               # Instanz-ID -> Info
	var _rigs: Array = []          # Rig
	var _tick := 0.0
	var _camera: Camera3D = null
	var _pivot: Node3D = null

	func track(root: Node3D) -> void:
		var id := root.get_instance_id()
		if _known.has(id):
			return
		var info := Info.new()
		info.root = root
		info.id = id
		_known[id] = info
		_list.append(info)

	func kill(root: Node3D, loud: bool) -> void:
		for rig: Rig in _rigs:
			if rig.busy and rig.leader != null and rig.leader.root == root:
				rig.die(loud)

	func _exit_tree() -> void:
		for rig: Rig in _rigs:
			rig.leader = null
			rig.members.clear()

	func _process(delta: float) -> void:
		var t0 := Time.get_ticks_usec()
		if not _find_camera():
			return
		_tick -= delta
		if _tick <= 0.0:
			_tick = SELECT_TICK
			_select()
		var eye := _camera.global_position
		var active := 0
		for rig: Rig in _rigs:
			if rig.busy:
				rig.update(delta, eye)
				if rig.busy:
					active += 1
		stats["rigs"] = active
		stats["tracked"] = _list.size()
		stats["usec"] = Time.get_ticks_usec() - t0

	func _find_camera() -> bool:
		if _camera != null and is_instance_valid(_camera) and _pivot != null and is_instance_valid(_pivot):
			return true
		_camera = null
		_pivot = null
		var scene := get_tree().current_scene
		if scene == null:
			return false
		for key: String in ["camera_rig", "cam"]:
			var rig: Variant = scene.get(key)
			if rig is Node3D and is_instance_valid(rig):
				var cam: Variant = (rig as Node3D).get("camera")
				if cam is Camera3D and is_instance_valid(cam):
					_pivot = rig
					_camera = cam
					return true
		return false

	## Wer bekommt eine Anlage? Die nächsten Tänzerinnen im Bild, Nachbarn innerhalb STAGE_FX_CLUSTER teilen sich eine.
	## Bestehende Leiterinnen zählen etwas näher (sonst spränge die Anlage beim Schwenken zwischen zwei Nachbarinnen hin und her).
	func _select() -> void:
		var pivot := _pivot.global_position
		var leaders := {}
		for rig: Rig in _rigs:
			if rig.busy and rig.assigned and rig.leader != null:
				leaders[rig.leader.id] = rig
		var cands: Array = []
		var keep: Array = []
		for item: Variant in _list:
			var info: Info = item
			if not is_instance_valid(info.root):
				_known.erase(info.id)
				continue
			keep.append(info)
			var root: Node3D = info.root
			if not root.is_inside_tree():
				continue
			if not info.prepared:
				info.prepare()
			if info.skip:
				continue
			var p := root.global_position
			var dx := p.x - pivot.x
			var dz := p.z - pivot.z
			var reach: float = Config.STAGE_FX_RANGE_INSIDE if info.interior else Config.STAGE_FX_RANGE
			var d2 := dx * dx + dz * dz
			if d2 > reach * reach or not info.showing():
				continue
			var held := leaders.has(info.id)
			if not (force_on_screen or held or info.on_screen()):
				continue
			info.d2 = d2 * (0.6 if held else 1.0)
			cands.append(info)
		_list = keep
		cands.sort_custom(func(a: Info, b: Info) -> bool: return a.d2 < b.d2)
		var groups: Array = []   # [Leiterin, [Mitglieder]]
		var cluster: float = Config.STAGE_FX_CLUSTER
		for item: Variant in cands:
			var info: Info = item
			var at: Vector3 = (info.root as Node3D).global_position
			var joined := false
			for group: Array in groups:
				var lead: Info = group[0]
				var lp: Vector3 = (lead.root as Node3D).global_position
				if lead.interior == info.interior and absf(lp.y - at.y) < 1.6 \
						and Vector2(lp.x - at.x, lp.z - at.z).length() < cluster:
					(group[1] as Array).append(info)
					joined = true
					break
			if not joined and groups.size() < Config.STAGE_FX_MAX_RIGS:
				groups.append([info, [info]])
		var wanted := {}
		for group: Array in groups:
			wanted[(group[0] as Info).id] = group
		for rig: Rig in _rigs:
			if not rig.busy or not rig.assigned:
				continue
			if rig.leader != null and wanted.has(rig.leader.id):
				rig.set_members((wanted[rig.leader.id] as Array)[1])
				wanted.erase(rig.leader.id)
			else:
				rig.release()
		var eye := _camera.global_position
		for id: Variant in wanted:
			var rig := _free_rig()
			if rig == null:
				break
			var group: Array = wanted[id]
			rig.assign(group[0], group[1], eye)

	func _free_rig() -> Rig:
		for rig: Rig in _rigs:
			if not rig.busy:
				return rig
		if _rigs.size() >= Config.STAGE_FX_MAX_RIGS + POOL_EXTRA:
			return null
		var rig := Rig.new()
		rig.build(self)
		_rigs.append(rig)
		return rig


# ==============================================================================
#  Eine Anlage
# ==============================================================================

class Rig:
	extends RefCounted
	var node: Node3D
	var beams: MeshInstance3D
	var haze: MeshInstance3D
	var spots: Array[Decal] = []
	var mirror: Decal
	var light: SpotLight3D
	var beam_mat: ShaderMaterial
	var haze_mat: ShaderMaterial
	var busy := false
	var assigned := false
	var leader: Info = null
	var members: Array = []
	var beam_power := 0.0
	var fog_power := 0.0
	var dying := 0               # 0 lebt, 1 still aus, 2 laut (flackert)
	var dying_t := 0.0
	var up := false              # draußen: Strahlen in den Himmel
	var grounded := true         # Boden unter ihr (Nebel und Flecken liegen), sonst ein Kranz um den Teller
	var k := 1.0                 # Maßstab aus ihrer Größe
	var base := Vector3.ZERO     # Welt: Bodenmitte der Anlage (= Ursprung des Knotens)
	var lift := 0.0              # draußen: Höhe ihres Tellers über base
	var reach := 2.5
	var yaw := 0.0               # Richtung zur Kamera (rad), gedämpft
	var seed := 0
	var colors: Array[Color] = []
	var clock := 0.0             # Showzeit (s)
	var count := 4               # Strahlen
	var spot_count := 4          # Lichtflecken (Decals)
	var intensity := 1.0
	var _from := PackedVector4Array()
	var _to := PackedVector4Array()
	var _col := PackedVector4Array()
	var _spots := PackedVector4Array()
	var _spot_col := PackedVector4Array()
	var _faces := PackedVector4Array()
	var _ground := PackedVector3Array()   # Bodenziele der Flecken (relativ)
	var _spot_size := PackedFloat32Array()

	static var _beam_mesh: ArrayMesh = null
	static var _haze_meshes := {}
	static var _spot_tex: ImageTexture = null
	static var _dots_tex: ImageTexture = null


	## MAX_BEAMS Bänder: UV.x quer, UV.y längs, UV2.x = Nummer. Die Lage stellt der Vertex-Shader.
	static func beam_mesh() -> ArrayMesh:
		if _beam_mesh != null:
			return _beam_mesh
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var uv2s := PackedVector2Array()
		var index := PackedInt32Array()
		for b in MAX_BEAMS:
			var first := verts.size()
			for s in BEAM_SEGMENTS + 1:
				var v := float(s) / float(BEAM_SEGMENTS)
				for u: float in [0.0, 1.0]:
					verts.append(Vector3(u - 0.5, v, 0.0))
					uvs.append(Vector2(u, v))
					uv2s.append(Vector2(float(b), 0.0))
			for s in BEAM_SEGMENTS:
				var a := first + s * 2
				index.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = index
		_beam_mesh = ArrayMesh.new()
		_beam_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return _beam_mesh


	## count Schwaden: je ein Viereck, Würfe in COLOR (Ring, Winkel, Tempo, Größe) – fest, aus einem eigenen Zufallsstrom.
	static func haze_mesh(count: int) -> ArrayMesh:
		if _haze_meshes.has(count):
			return _haze_meshes[count]
		var rng := RandomNumberGenerator.new()
		rng.seed = SALT + count
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var index := PackedInt32Array()
		for i in count:
			var first := verts.size()
			# gleichmäßig auf der Fläche (Wurzel), Winkel gestaffelt plus Rauschen, Drift beide Richtungen
			var params := Color(sqrt((float(i) + rng.randf()) / float(count)), fposmod(float(i) * 0.618034 + rng.randf() * 0.2, 1.0),
				rng.randf_range(0.15, 0.85), rng.randf())
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				verts.append(Vector3(corner.x - 0.5, corner.y - 0.5, 0.0))
				uvs.append(corner)
				colors.append(params)
			index.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = index
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_haze_meshes[count] = mesh
		return mesh


	## Lichtfleck: weiche Scheibe, innen etwas dunkler als am Rand (wie ein Moving-Head-Spot ohne Gobo).
	static func spot_texture() -> ImageTexture:
		if _spot_tex != null:
			return _spot_tex
		var size := 64
		var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var d := Vector2(float(x) + 0.5 - size * 0.5, float(y) + 0.5 - size * 0.5).length() / (size * 0.5)
				var v := (1.0 - smoothstep(0.68, 1.0, d)) * (0.78 + 0.22 * smoothstep(0.3, 0.75, d))
				img.set_pixel(x, y, Color(v, v, v, v))
		img.generate_mipmaps()
		_spot_tex = ImageTexture.create_from_image(img)
		return _spot_tex


	## Spiegelkugel: kleine Lichtpunkte auf Schwarz, nach außen seltener (fester Zufallsstrom, Salz 7431).
	static func dots_texture() -> ImageTexture:
		if _dots_tex != null:
			return _dots_tex
		var size := 128
		var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = SALT
		var placed := 0
		var tries := 0
		while placed < 90 and tries < 600:
			tries += 1
			var at := Vector2(rng.randf_range(4.0, size - 4.0), rng.randf_range(4.0, size - 4.0))
			var d := at.distance_to(Vector2(size, size) * 0.5) / (size * 0.5)
			if d > 0.95 or rng.randf() < d * 0.55:
				continue
			placed += 1
			var bright := rng.randf_range(0.55, 1.0) * (1.0 - smoothstep(0.7, 0.95, d))
			var radius := rng.randf_range(1.0, 1.8)
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var px := int(at.x) + ox
					var py := int(at.y) + oy
					var fall := 1.0 - smoothstep(radius * 0.5, radius + 0.6, Vector2(ox, oy).length())
					if fall <= 0.0:
						continue
					var v := maxf(img.get_pixel(px, py).r, bright * fall)
					img.set_pixel(px, py, Color(v, v, v, v))
		img.generate_mipmaps()
		_dots_tex = ImageTexture.create_from_image(img)
		return _dots_tex


	## Farbe mit hellstem Kanal 1 (satt), leicht vom Grau weg gezogen.
	static func _vivid(c: Color) -> Color:
		var m := maxf(c.r, maxf(c.g, c.b))
		if m <= 0.001:
			return Color(1.0, 0.3, 0.8)
		var v := Color(c.r / m, c.g / m, c.b / m)
		var grey := (v.r + v.g + v.b) / 3.0
		return Color(clampf(v.r + (v.r - grey) * 0.35, 0.0, 1.0), clampf(v.g + (v.g - grey) * 0.35, 0.0, 1.0),
			clampf(v.b + (v.b - grey) * 0.35, 0.0, 1.0))

	func build(parent: Node) -> void:
		node = Node3D.new()
		node.name = "StageRig"
		node.visible = false
		parent.add_child(node)
		beam_mat = ShaderMaterial.new()
		beam_mat.shader = BEAM_SHADER
		beams = MeshInstance3D.new()
		beams.name = "Beams"
		beams.mesh = beam_mesh()
		beams.material_override = beam_mat
		beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(beams)
		haze_mat = ShaderMaterial.new()
		haze_mat.shader = HAZE_SHADER
		haze = MeshInstance3D.new()
		haze.name = "Haze"
		haze.material_override = haze_mat
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(haze)
		for i in MAX_BEAMS:
			var decal := Decal.new()
			decal.texture_emission = spot_texture()
			decal.size = Vector3(1.0, DECAL_DEPTH, 1.0)
			decal.upper_fade = 0.3
			decal.lower_fade = 0.3
			decal.normal_fade = 0.5
			decal.visible = false
			node.add_child(decal)
			spots.append(decal)
		mirror = Decal.new()
		mirror.texture_emission = dots_texture()
		mirror.upper_fade = 0.3
		mirror.lower_fade = 0.3
		mirror.normal_fade = 0.55
		node.add_child(mirror)
		light = SpotLight3D.new()
		light.shadow_enabled = false
		light.light_specular = 0.4
		light.light_volumetric_fog_energy = 0.0
		light.spot_angle_attenuation = 0.9
		node.add_child(light)
		_from.resize(MAX_BEAMS)
		_to.resize(MAX_BEAMS)
		_col.resize(MAX_BEAMS)
		_spots.resize(SPOTS)
		_spot_col.resize(SPOTS)
		_faces.resize(FACES)
		_ground.resize(MAX_BEAMS)
		_spot_size.resize(MAX_BEAMS)

	## Anlage an eine Leiterin (und ihre Nachbarinnen) übergeben: Lage, Maßstab, Farben, Masken – dann blendet sie ein.
	func assign(info: Info, list: Array, eye: Vector3) -> void:
		leader = info
		assigned = true
		busy = true
		dying = 0
		beam_power = 0.0
		fog_power = 0.0
		var root: Node3D = info.root
		var foot := root.global_position
		# Mitte der Bühne: Schwerpunkt der Gruppe (waagerecht), die Reichweite deckt die Nachbarinnen mit ab
		var center := Vector3.ZERO
		var spread := 0.0
		var live := 0
		for item: Variant in list:
			var other: Info = item
			if is_instance_valid(other.root):
				center += (other.root as Node3D).global_position
				live += 1
		center = center / float(maxi(live, 1)) if live > 0 else foot
		for item: Variant in list:
			var other: Info = item
			if is_instance_valid(other.root):
				var at: Vector3 = (other.root as Node3D).global_position
				spread = maxf(spread, Vector2(at.x - center.x, at.z - center.z).length())
		foot = Vector3(center.x, foot.y, center.z)
		count = clampi(Config.STAGE_FX_BEAMS, 1, MAX_BEAMS)
		intensity = 1.0
		var body_layers := info.body.layers
		var cellar := body_layers & (1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)) != 0
		if info.interior:
			up = false
			grounded = true
			k = clampf(info.standing / 1.78, 0.8, 1.15)
			base = Vector3(foot.x, info.floor_y + 0.03, foot.z)
			lift = 0.0
			reach = maxf(REACH_INSIDE * k, spread + 1.3)
			spot_count = count
		else:
			up = true
			k = clampf(info.standing / 1.78, 0.75, 2.4)
			var hit := _probe_ground(root, root.global_position)
			grounded = hit.is_finite()
			base = Vector3(foot.x, hit.y, foot.z) if grounded else foot
			lift = foot.y - base.y
			reach = maxf((REACH_OUTSIDE if grounded else 1.0) * k, spread + 1.3 * k)
			spot_count = 2 if grounded else 0
			intensity = 0.9
		node.global_transform = Transform3D(Basis(), base)
		# Sichtebene wie ihre Etage (Innenraum/Untergrund), Licht und Flecken nicht in den Keller (außer im Keller selbst)
		beams.layers = body_layers
		haze.layers = body_layers
		var decal_mask := body_layers | 1
		for decal: Decal in spots:
			decal.cull_mask = decal_mask
		mirror.cull_mask = decal_mask
		light.light_cull_mask = ((1 << (Config.UNDERGROUND_VISUAL_LAYER - 1)) | 1) if cellar else Config.SURFACE_LIGHT_MASK
		# Muster und Farben aus dem Fußpunkt (kein Wurf aus _ctx.rng)
		seed = posmod(hash(Vector3i(roundi(foot.x * 4.0), SALT, roundi(foot.z * 4.0))), 1 << 20)
		var palette: Array = HoloDancer.colors(root)
		colors.clear()
		for index: int in [2, 4, 0, 5]:   # Stoff, Haar, Haut, Haarspitzen – der helle Saum (3) würde fast weiß
			colors.append(_vivid(palette[index]))
		colors.append(Color(1.0, 0.62, 0.16) if seed % 2 == 0 else Color(0.15, 0.9, 1.0))
		var rot := seed % colors.size()
		for _r in rot:
			colors.push_back(colors.pop_front())
		yaw = atan2(eye.x - base.x, eye.z - base.z)
		clock = _anim_clock(-1.0)
		if clock < 0.0:
			clock = float(seed % 97) * BEAT
		_configure_haze(palette)
		# Hüllquader (Netze laufen im Vertex-Shader aus ihrer Ruhelage heraus)
		var top := (TRUSS_TOP + 0.3) if not up else lift + 10.0 * k
		var half := maxf(reach, TRUSS_RADIUS * k) + 2.5 * k
		var box := AABB(Vector3(-half, -0.6, -half), Vector3(half * 2.0, top + 0.8, half * 2.0))
		beams.custom_aabb = box
		haze.custom_aabb = box
		# Spiegelkugel-Punkte: Kreis um sie herum, Tiefe bis knapp über ihren Kopf
		var mirror_r := (reach + 1.1) if grounded else 0.0
		mirror.visible = mirror_r > 0.0
		mirror.size = Vector3(mirror_r * 2.0, DECAL_DEPTH, mirror_r * 2.0)
		for i in MAX_BEAMS:
			spots[i].visible = i < spot_count
			_spot_size[i] = -1.0
		light.spot_range = (TRUSS_TOP * 1.9 + 0.5) if not up else LIGHT_HEIGHT * k * 1.5
		light.spot_angle = 16.0 if not up else 13.0
		set_members(list)
		node.visible = true

	## Draußen: Boden unter ihren Füßen (Straße, Dach)? Welt-Fußpunkt des Bodens oder INF.
	func _probe_ground(root: Node3D, foot: Vector3) -> Vector3:
		var space := root.get_world_3d().direct_space_state
		if space == null:
			return Vector3.INF
		var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.05, foot + Vector3.DOWN * GROUND_PROBE,
			Config.LAYER_GROUND | Config.LAYER_BUILDINGS | Config.LAYER_WALKABLE)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return Vector3.INF
		return Vector3(foot.x, (hit["position"] as Vector3).y + 0.02, foot.z)

	func _configure_haze(palette: Array) -> void:
		var puffs: int = maxi(3, Config.STAGE_FX_FOG_PUFFS)
		# Schleier: Pastell aus ihren Farben (zur Hälfte Weiß) – Bühnennebel ist hell, die Farbe kommt vom Licht
		var tint: Color = _vivid((palette[2] as Color).lerp(palette[4], 0.5)).lerp(Color(0.85, 0.85, 0.95), 0.5)
		haze_mat.set_shader_parameter("haze_color", Vector3(tint.r, tint.g, tint.b))
		if not up:
			haze.mesh = haze_mesh(puffs)
			haze_mat.set_shader_parameter("ring", Vector2(0.35, reach + 0.3))
			haze_mat.set_shader_parameter("puff_size", Vector2(0.6, 1.15))
			haze_mat.set_shader_parameter("height", Vector2(0.08, 0.38))
			haze_mat.set_shader_parameter("top", 0.9)
			haze_mat.set_shader_parameter("density", 0.58 * Config.STAGE_FX_FOG)
			haze_mat.set_shader_parameter("haze_glow", 0.5)
			haze_mat.set_shader_parameter("drift", 0.1)
		elif grounded:
			haze.mesh = haze_mesh(roundi(puffs * 1.4))
			haze_mat.set_shader_parameter("ring", Vector2(0.4 * k, reach + 0.4 * k))
			haze_mat.set_shader_parameter("puff_size", Vector2(0.8, 1.5) * k)
			haze_mat.set_shader_parameter("height", Vector2(0.1, 0.45) * k)
			haze_mat.set_shader_parameter("top", 1.1 * k)
			haze_mat.set_shader_parameter("density", 0.55 * Config.STAGE_FX_FOG)
			haze_mat.set_shader_parameter("haze_glow", 0.5)
			haze_mat.set_shader_parameter("drift", 0.07)
		else:
			# schwebt (Fassade, Ringsäule): ein Nebelkranz um den Teller
			haze.mesh = haze_mesh(maxi(4, puffs / 2))
			haze_mat.set_shader_parameter("ring", Vector2(0.25 * k, 0.75 * k))
			haze_mat.set_shader_parameter("puff_size", Vector2(0.35, 0.6) * k)
			haze_mat.set_shader_parameter("height", Vector2(-0.12, 0.08) * k)
			haze_mat.set_shader_parameter("top", 0.45 * k)
			haze_mat.set_shader_parameter("density", 0.32 * Config.STAGE_FX_FOG)
			haze_mat.set_shader_parameter("haze_glow", 0.4)
			haze_mat.set_shader_parameter("drift", 0.16)
		beam_mat.set_shader_parameter("glow", Config.STAGE_FX_BEAM_GLOW * intensity)
		beam_mat.set_shader_parameter("end_fade", 1.0 if up else 0.4)

	## Mitglieder (sie selbst und Nachbarinnen): ihre Gesichter bleiben frei von Nebel und Strahlen.
	func set_members(list: Array) -> void:
		members = list
		for i in FACES:
			_faces[i] = Vector4.ZERO
		var n := 0
		for item: Variant in list:
			var info: Info = item
			if n >= FACES or not is_instance_valid(info.root):
				continue
			_faces[n] = info.face()
			n += 1
		beam_mat.set_shader_parameter("faces", _faces)
		haze_mat.set_shader_parameter("faces", _faces)

	## Nicht mehr gewählt: ausblenden, danach frei.
	func release() -> void:
		assigned = false

	## Projektor aus / zerstört: Strahlen gehen sofort (laut: flackernd) aus, der Nebel verzieht sich.
	func die(loud: bool) -> void:
		if dying == 0:
			dying = 2 if loud else 1
			dying_t = 0.0

	func _park() -> void:
		busy = false
		assigned = false
		leader = null
		members = []
		node.visible = false

	## Showzeit aus der Tanzposition der Leiterin (Schleife HoloDancer.LOOP); < 0, wenn es keine gibt.
	func _anim_clock(fallback: float) -> float:
		if leader == null or leader.player == null or not is_instance_valid(leader.player):
			return fallback
		var player := leader.player
		if not player.is_playing():
			return fallback
		return player.current_animation_position

	func update(delta: float, eye: Vector3) -> void:
		var alive := assigned and dying == 0 and leader != null and leader.showing()
		if assigned and dying == 0 and not alive:
			dying = 1
			dying_t = 0.0
		var target := 1.0 if alive else 0.0
		if dying != 0:
			dying_t += delta
			beam_power = move_toward(beam_power, 0.0, delta / 0.12) if dying == 1 or dying_t > 0.45 else beam_power
			# Etage weggeblendet (oder sie ist fort): der Nebel geht mit, statt über einem leeren Boden zu hängen
			var gone := leader == null or not is_instance_valid(leader.root) or not (leader.root as Node3D).is_visible_in_tree()
			fog_power = move_toward(fog_power, 0.0, delta / (0.15 if gone else FOG_FADE))
		else:
			beam_power = move_toward(beam_power, target, delta / (FADE_IN if target > beam_power else FADE_OUT))
			fog_power = move_toward(fog_power, target, delta / (FADE_IN * 1.5 if target > fog_power else FADE_OUT))
		if beam_power <= 0.0 and fog_power <= 0.0 and (dying != 0 or not assigned):
			_park()
			return
		var vis := leader.shown() if leader != null and leader.body != null and is_instance_valid(leader.body) else 1.0
		# Uhr: läuft selbst und rastet auf ihren Tanz ein, solange der läuft (die Hüftstöße sind die Akzente)
		clock += delta
		var anim := _anim_clock(-1.0)
		if anim >= 0.0:
			var err := wrapf(anim - fposmod(clock, HoloDancer.LOOP), -HoloDancer.LOOP * 0.5, HoloDancer.LOOP * 0.5)
			clock += err if absf(err) > 0.8 else err * clampf(delta * 3.0, 0.0, 1.0)
		yaw = lerp_angle(yaw, atan2(eye.x - base.x, eye.z - base.z), clampf(delta * 2.0, 0.0, 1.0))
		var flicker := 1.0
		if dying == 2 and dying_t <= 0.45:
			flicker = 1.0 if fposmod(dying_t * 23.0 + float(seed % 7), 2.0) < 0.9 else 0.08
		_show(clock / BEAT, beam_power * vis * flicker, fog_power * vis)

	# --------------------------------------------------------------------------------------------------------------

	## Ein Bild der Show: Strahlen, Flecken, Nebellicht, Spiegelkugel, das echte Licht.
	func _show(tb: float, bp: float, fp: float) -> void:
		var beat := floori(tb)
		var ph := tb - float(beat)
		var section := floori(tb / 8.0)
		var in_section := tb - float(section) * 8.0
		var pattern := posmod(section + seed, 4)
		var previous := posmod(section - 1 + seed, 4)
		var blend := smoothstep(0.0, 1.0, in_section)
		# Akzent auf jedem Schlag, kräftiger auf den Hüftstößen (ungerade Schläge = Hüfte ganz außen)
		var accent := exp(-ph * 5.0) * (1.0 if posmod(beat, 2) == 1 else 0.55)
		var phrase := posmod(beat, 32)
		var flash := 0.0
		if phrase >= 30 and Config.STAGE_FX_STROBE > 0.0:
			flash = Config.STAGE_FX_STROBE if fposmod(tb * 2.0, 1.0) < 0.22 else 0.0
		var mirror_level := lerpf(0.35 if previous != 3 else 1.0, 0.35 if pattern != 3 else 1.0, blend)
		var back := yaw + PI
		var lead := posmod(section, count)
		var lead_from := Vector3.ZERO
		var lead_to := Vector3.ZERO
		var lead_col := Color.WHITE
		for i in MAX_BEAMS:
			if i >= count:
				_col[i] = Vector4.ZERO
				continue
			var aim := _aim(pattern, i, tb, beat, ph)
			if blend < 1.0:
				aim = _aim(previous, i, tb, beat, ph).lerp(aim, blend)
			var emit_az := back + float(EMIT_SPREAD[i])
			var col := _color(i, tb)
			var bright := clampf(aim.z * (0.82 + 0.3 * accent), 0.0, 1.0)
			var from: Vector3
			var to: Vector3
			if not up:
				from = Vector3(sin(emit_az), 0.0, cos(emit_az)) * TRUSS_RADIUS * k + Vector3.UP * TRUSS_TOP
				var theta := emit_az + aim.x * SWING
				var r := lerpf(R_MIN * k, reach, aim.y)
				to = Vector3(sin(theta) * r, 0.0, cos(theta) * r)
				_from[i] = Vector4(from.x, from.y, from.z, W_LAMP * k)
				_to[i] = Vector4(to.x, to.y, to.z, W_END * k)
				_ground[i] = to
			else:
				from = Vector3(sin(emit_az), 0.0, cos(emit_az)) * PLATE_RADIUS * k + Vector3.UP * (lift + 0.06)
				var phi := emit_az + aim.x * SWING * 0.6
				var tilt := lerpf(TILT.x, TILT.y, aim.y)
				var length := clampf(2.2 * leader_standing() + 1.5, 4.0, 9.0)
				to = from + Vector3(sin(phi) * sin(tilt), cos(tilt), cos(phi) * sin(tilt)) * length
				_from[i] = Vector4(from.x, from.y, from.z, W_UP_LAMP * k)
				_to[i] = Vector4(to.x, to.y, to.z, W_UP_END * k)
				# Flecken „von oben“ auf dem Boden um sie herum (nur die ersten spot_count)
				var g_theta := emit_az + aim.x * SWING
				var g_r := lerpf(1.0 * k, reach, aim.y)
				_ground[i] = Vector3(sin(g_theta) * g_r, 0.0, cos(g_theta) * g_r)
			_col[i] = Vector4(col.r, col.g, col.b, bright)
			if i == lead:
				lead_from = from
				lead_to = to if not up else _ground[i]
				lead_col = col
			if i < SPOTS - 1:
				var src := _ground[i] if not up else from
				_spots[i] = Vector4(src.x, src.y + (0.15 if not up else 0.0), src.z, (0.75 if not up else 0.55) * k)
				_spot_col[i] = Vector4(col.r, col.g, col.b, bright * bp * (0.55 if not up else 0.45))
		for i in range(count, SPOTS - 1):
			_spot_col[i] = Vector4.ZERO
		# Lichtflecken (Decals): elliptisch in Strahlrichtung, Mittelpunkt etwas über dem Boden (Möbel, Bühne)
		for i in spot_count:
			var decal := spots[i]
			var g := _ground[i]
			var c: Vector4 = _col[i]
			var horiz := Vector2(g.x - _from[i].x, g.z - _from[i].z)
			var drop := maxf(_from[i].y - g.y, 0.5) if not up else 6.0
			var stretch := sqrt(1.0 + horiz.length_squared() / (drop * drop))
			var half := (SPOT_INSIDE if not up else SPOT_OUTSIDE) * k
			var ang := atan2(horiz.x, horiz.y)
			decal.transform = Transform3D(Basis(Vector3.UP, ang), Vector3(g.x, g.y + DECAL_DEPTH * 0.5 - 0.5, g.z))
			var size_z := 2.0 * half * stretch
			if absf(size_z - _spot_size[i]) > 0.06:
				_spot_size[i] = size_z
				decal.size = Vector3(2.0 * half, DECAL_DEPTH, size_z)
			decal.modulate = Color(c.x, c.y, c.z, 1.0)
			decal.emission_energy = Config.STAGE_FX_SPOT_ENERGY * c.w * bp * intensity
		# Spiegelkugel: dreht sich langsam, stärker im Pulsier-Muster
		if mirror.visible:
			mirror.transform = Transform3D(Basis(Vector3.UP, clock * MIRROR_SPIN), Vector3(0.0, DECAL_DEPTH * 0.5 - 0.5, 0.0))
			mirror.modulate = Color(0.85, 0.82, 1.0).lerp(lead_col, 0.25)
			mirror.emission_energy = Config.STAGE_FX_MIRROR * mirror_level * bp * (0.85 + 0.3 * accent) * intensity
		# das echte Licht: folgt dem Leitstrahl (draußen von hoch oben auf den ersten Fleck bzw. auf sie)
		var light_from := lead_from
		var light_to := lead_to
		if up:
			light_to = lead_to if spot_count > 0 else Vector3(0.0, lift, 0.0)
			light_from = Vector3(light_to.x * 0.3, lift + LIGHT_HEIGHT * k, light_to.z * 0.3)
		var dir := light_to - light_from
		if dir.length_squared() > 0.0001:
			var up_hint := Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.FORWARD
			light.transform = Transform3D(Basis.looking_at(dir, up_hint), light_from)
		light.light_color = lead_col
		light.light_energy = Config.STAGE_FX_LIGHT_ENERGY * bp * (0.8 + 0.35 * accent) * intensity
		light.visible = bp > 0.02
		# Nebel: die Lampe des Leitlichts als fünfte Quelle (innen über den Flecken, draußen am Boden)
		_spots[SPOTS - 1] = Vector4(light_to.x, light_to.y + 0.2, light_to.z, 0.9 * k)
		_spot_col[SPOTS - 1] = Vector4(lead_col.r, lead_col.g, lead_col.b, 0.35 * bp)
		beam_mat.set_shader_parameter("beam_from", _from)
		beam_mat.set_shader_parameter("beam_to", _to)
		beam_mat.set_shader_parameter("beam_color", _col)
		beam_mat.set_shader_parameter("power", bp)
		beam_mat.set_shader_parameter("flash", flash)
		haze_mat.set_shader_parameter("spots", _spots)
		haze_mat.set_shader_parameter("spot_color", _spot_col)
		haze_mat.set_shader_parameter("power", fp)
		haze_mat.set_shader_parameter("flash", flash * bp)

	func leader_standing() -> float:
		return leader.standing if leader != null else 1.78

	## Zielwahl je Muster: x = Schwenk (-1..1 um die Lampe), y = Weite 0..1 (innen Ring, draußen Neigung), z = Helligkeit 0..1.
	func _aim(pattern: int, i: int, tb: float, beat: int, ph: float) -> Vector3:
		var fi := float(i)
		match pattern:
			0:   # Fächer: langsames Schwenken über 8 Schläge, Nachbarn versetzt
				return Vector3(sin(TAU * tb / 8.0 + fi * 1.3), 0.5 + 0.45 * sin(TAU * tb / 4.0 + fi * 2.1), 0.85)
			1:   # Kreisen: je 2 Schläge ein Kreis um die Lampe
				var a := TAU * tb / 2.0 + fi * PI * 0.5
				return Vector3(0.75 * sin(a), 0.5 + 0.42 * cos(a), 0.8)
			2:   # Sprünge: auf jeden Schlag ein neues Ziel, schnell angefahren (Moving Heads)
				var e := smoothstep(0.0, 0.28, ph)
				var h0 := _hash2(beat - 1, i)
				var h1 := _hash2(beat, i)
				return Vector3(lerpf(h0.x, h1.x, e) * 2.0 - 1.0, lerpf(h0.y, h1.y, e), 0.55 + 0.45 * exp(-ph * 4.0))
			_:   # Pulsieren: alle zu ihr und wieder hinaus, ein Lauflicht geht über die Strahlen
				var chase := 1.0 if posmod(beat, count) == i else 0.3
				return Vector3(0.35 * sin(TAU * tb / 16.0 + fi), 0.08 + 0.84 * (0.5 + 0.5 * cos(TAU * tb / 2.0)), 0.4 + 0.6 * chase)

	func _hash2(beat: int, i: int) -> Vector2:
		var h := hash(Vector3i(seed, beat, i))
		return Vector2(float(h & 0xFFFF) / 65535.0, float((h >> 16) & 0xFFFF) / 65535.0)

	## Farbe eines Strahls: wechselt alle 4 Schläge, kurz überblendet; Nachbarn versetzt.
	func _color(i: int, tb: float) -> Color:
		var m := colors.size()
		var f := tb / 4.0 + float(i) * 1.0
		var n := floori(f)
		var a := colors[posmod(n - 1, m)]
		var b := colors[posmod(n, m)]
		return a.lerp(b, smoothstep(0.0, 0.08, f - float(n)))
