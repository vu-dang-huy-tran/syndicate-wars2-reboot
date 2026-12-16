extends Node3D
## led_wall_light.gd – Große LED-Wände werfen ihr Bild als weichen Farbschein auf Straße und Gehweg. Figuren davor färben sich kaum (dunkle Kleidung, steiles Licht).
## Immer nur die 1–2 nächsten Wände im Bild, nur ab MIN_AREA (Godot 4.8, Stand 04.11.2026). Standard AN seit 05.11.2026 (Config.LED_WALL_LIGHT), SW2_LED_LIGHT=1
## oder 0 schlägt die Konstante, SW2_LED_LOG=1 nennt die erfassten Wände und jeden Wechsel auf der Konsole. Aus heißt: kein Knoten, und weder
## dieses Skript noch sein Shader werden geladen (der Schalter steht in main._build_world).
##
## WIE DAS BILD IN DEN PROJEKTOR KOMMT (gemessen im Probelauf): DrawableTexture2D + blit_rect ist in 4.8 der einzige Weg für beliebig neuen
## Inhalt ohne vollen Neuaufbau des Decal-Atlas. ImageTexture.update erreicht den Projektor gar nicht, ein neues Bild je Takt über light_projector
## kostet +6,8 ms je Bild und wirft Motorfehler; nur der Tausch schon fertiger Texturen ist billig (+0,065 ms), taugt aber nicht für laufendes Bild.
## Darum bleibt jedes Licht für immer auf SEINER Drawable-Textur und nur deren Inhalt wechselt, auch beim Wechsel der Wand. Gerechnet wird auf der
## GPU (shaders/led_wall_projector.gdshader), aus derselben Textur wie an der Wand. Nichts wird zurückgelesen.
##
## SCHNITTE: Der Blit mischt neuen Inhalt mit Deckkraft (uniform amount, render_mode blend_mix) über den alten, sonst springt der Boden bei jedem
## Schnitt eines Videos hart um. Ein neuer Wandinhalt deckt voll (das Licht ist dabei noch dunkel), danach läuft video_mix.
##
## FALLE 4.8 beta2 (gemessen, D3D12 und Vulkan gleich): Ein Spot OHNE Schatten zeigt seinen Projektor nicht, auch mit einer gewöhnlichen ImageTexture: Der Fleck bleibt
## schwarz, nur ein kleiner Rest landet am falschen Ort. Darum
## shadow_enabled = true, aber shadow_caster_mask 0 und shadow_opacity 0: kein Werfer, kein Schatten im Bild, nur ein Platz in der
## Schattenkarte. distance_fade_shadow liegt vorsichtshalber hinter dem Ende der Ausblendung.
## FALLE Sichtweiten: LevelOfDetail.apply läuft nach diesem Knoten über ganz main und überschreibt die Ausblendung aller Spots.
## Darum setzt _assign sie jedes Mal neu.
##
## LICHTLISTE: Die Lichter hängen nicht unter der Stadt und entstehen nach light_culler.collect, also schaltet der Culler sie nicht
## und power_grid sammelt sie nicht ein. Sichtebene nur 1 (Stadt und Figuren): nicht in die Etagen (Ebene 2) und nicht in Keller
## (Ebene 3), denn ohne Schatten ginge das Licht sonst durch Wände und Boden.
## STROM UND ZERSTÖRUNG: Beide tauschen material_override der Wand gegen eine dunkle Fassung oder geben sie frei. Das prüft
## der Takt (_alive), das Licht blendet dann aus und kommt nach der Reparatur von selbst zurück.
## WANDLISTE: Eine Wand bleibt erfasst, solange ihre Tafel lebt, egal ob gerade dunkel (_known). Ist eine Tafel bei der ersten Erfassung schon dunkel
## (Block beim Start stromlos), liest _lit_material ihr Leuchtmaterial aus dem Merker von power_grid.
##
## HELLIGKEIT: Asphalt schluckt fast alles, helle Farbe (Striche, Taxis) hat das Zehnfache an Albedo und blüht ab GLOW_THRESHOLD. Darum staucht der Shader
## nach Wirkung, nimmt neutrales Weiß zurück und deckelt den stärksten Kanal; die Energie darf dafür hoch sein. Grenze (Prüflauf mit reinen Farben als
## Vollbild): Gewöhnliche Striche und Taxis blühen nicht mehr, Haltelinien und Zebrastreifen glimmen bei reinem Grün, Blau oder Gelb noch. Mit echten Bildern nicht gesehen.
## DURCH WÄNDE: Figuren in Häusern bleiben auf Ebene 1 (building_interiors), ohne Schatten träfe sie das Licht durch die Wand. Der Kegel erreicht das eigene
## Haus nicht (gerechnet: 0 %), Wände mit einem anderen Haus unter dem Fleck sind ausgenommen (_wall_of), am Rand bleibt höchstens ein schwacher Rest.
##
## WAS NUR NÄHERUNG IST: Das Licht kommt von EINEM Punkt, nicht von der ganzen Fläche, und das Bild liegt als gespiegelte Fläche auf
## dem Boden, was echtes Wandlicht nicht täte. Quelle und Einzelbild sind die der Wand, aber im Projektor bewusst weichgezeichnet,
## gesättigt und mit gestauchten Lichtern (Shader). Zeilen und Flackern der Wand fehlen, die Lichtenergie schwankt damit nicht.
## Nicht bedient: Litfaßsäulen, Dachtafeln, Kino, Polizeizentrale, alles unter MIN_AREA, Wände mit einem Haus unter dem Fleck.
##
## Stadtobjekte werden nur gelesen (kein duplicate, keine Materialkopie). Keine statischen Reste: Lichter, Texturen und Materialien
## hängen an diesem Knoten und gehen mit ihm.

const Terrain = preload("res://scripts/world/terrain.gd")
const PowerGrid = preload("res://scripts/world/power_grid.gd")
const BLIT_SHADER := preload("res://shaders/led_wall_projector.gdshader")

const PROJECTOR_SIZE := Vector2i(64, 36)
const SLOTS := 2
const TICK := 0.2              # so oft wird die Auswahl neu entschieden (Sekunden)
const BLIT_HZ := 15.0          # bewegtes Bild höchstens so oft; Plakate genau einmal
const FADE_TIME := 0.8         # Überblenden beim Wechsel der Wand
const MIN_AREA := 60.0         # kleinere Tafeln (m²) werfen nichts: Vor ihnen blieb im Probelauf kaum etwas sichtbar, der Fleck läse sich als Fehler
const MAX_DISTANCE := 70.0     # Abstand Bildmitte zum Lichtfleck
const MAX_ZOOM := 95.0         # darüber (Totale, Spinnen-Zoom) ist der Fleck nur noch ein Pixelhaufen
const KEEP_BONUS := 0.7        # eine schon leuchtende Wand gilt als so viel näher: kein Hin und Her an der Grenze
const MIN_ON := 1.5            # so lange (Sekunden) bleibt eine gewählte Wand mindestens: Ohne das zuckte der Schein beim Schwenk (gemessen)
const STAY_EDGE := 7.0         # eine leuchtende Wand bleibt, solange ein Punkt so weit neben der Fleckmitte im Bild liegt
const REACH_MIN := 9.0         # Fleckmitte so weit vor der Fassade
const REACH_MAX := 14.0
const POOL_CLEAR := 7.0        # so weit hinter der Fleckmitte muss frei sein
const LAMP_MIN := 6.0          # Lichthöhe über dem Boden, nicht die Höhe der Wand: Eine Wand auf 25 m bräuchte sonst 40 m Reichweite
const LAMP_MAX := 13.0
const LAMP_OUT := 4.0          # so weit vor der Bildebene hängt das Licht: steiler auf Köpfe und Schultern, die die Kamera sieht
const ANGLE_MIN := 34.0
const ANGLE_MAX := 62.0
const RANGE_MIN := 14.0
const RANGE_MAX := 34.0
const FADE_BEGIN := 110.0      # Abstand zur Kamera (Zoom 70: rund 70 m)
const FADE_LENGTH := 25.0
const LIGHT_LAYER := 1         # nur Sichtebene 1, siehe oben
const KIND_POSTER := 0
const KIND_VIDEO := 1
const KIND_HOLO := 2

## Helligkeit am Fleck (Lichtenergie je Bodenfläche, nach Abstand ausgeglichen) und Glanz auf nassem Boden. var, damit ein
## Prüflauf sie im laufenden Spiel stellen kann. Energie im Bild gewählt: Bis hier bleibt der Schein satt, die Stauchung im Shader fängt helle Bilder ab.
## Der Glanz bleibt klein: Bei 0,4 und halber Energie saß im Probelauf ein weißer Brennfleck auf einem Taxi im Schein.
var ground_energy := 16.0
var specular := 0.1
var angle_softness := 0.7
## Deckkraft je Blit beim laufenden Bild: 15 Blits/s, 1 - exp(-(1/15) / 0,15) = 0,36: Ein Schnitt ist nach rund 0,45 s durch (95 %).
var video_mix := 0.36

class Wall:
	var screen: MeshInstance3D    # die Tafel (Reihe: die erste), an ihr hängen Prüfung und Material
	var mat: Material             # Material beim Bau: Ist es ein anderes, ist die Wand dunkel
	var kind := KIND_POSTER
	var parts: Array = []         # was in den Projektor kommt: {source, rect, params}
	var center := Vector3.ZERO
	var normal := Vector3.BACK
	var across := Vector3.RIGHT
	var size := Vector2.ONE
	var ground := 0.0
	var pool := Vector3.ZERO      # Fleckmitte auf dem Boden

class Slot:
	var light: SpotLight3D
	var texture: DrawableTexture2D
	var material: ShaderMaterial
	var wall: Wall = null
	var want := false
	var fade := 0.0
	var energy := 0.0
	var queue: Array = []         # noch zu zeichnende Teile
	var armed := false            # Parameter gesetzt, Zeichnen im nächsten Bild
	var clock := 0.0
	var hold := 0.0               # Mindestzeit der gewählten Wand

var _rig: Node3D
var _interiors = null         # building_interiors (main.interiors): Liegt der Fleck in einem Haus?
var _walls: Array[Wall] = []
var _known := {}              # instance_id der Tafel -> Wall (Zahl als Schlüssel, Tafeln können mitten im Spiel frei werden)
var _slots: Array[Slot] = []
var _tick := 0.0
var _group_size := -1
var _blits := 0
var _log := OS.get_environment("SW2_LED_LOG") == "1"


func _init(camera_rig: Node3D) -> void:
	name = "LedWallLight"
	_rig = camera_rig


func _ready() -> void:
	_interiors = get_parent().get("interiors")
	for i in SLOTS:
		_slots.append(_new_slot(i))
	_scan()
	if _log:
		print("LEDLIGHT %d Wände ab %.0f m² erfasst" % [_walls.size(), MIN_AREA])
		for wall in _walls:
			print("LEDLIGHT Wand %s Art %d %.1fx%.1f m = %.0f m², Fleck %s, %s" % [str(wall.center), wall.kind, wall.size.x, wall.size.y, wall.size.x * wall.size.y, str(wall.pool), "leuchtet" if _alive(wall) else "dunkel"])


func _new_slot(index: int) -> Slot:
	var slot := Slot.new()
	slot.clock = float(index) * 0.5 / BLIT_HZ   # die Lichter zeichnen versetzt
	slot.texture = DrawableTexture2D.new()
	slot.texture.setup(PROJECTOR_SIZE.x, PROJECTOR_SIZE.y, DrawableTexture2D.DRAWABLE_FORMAT_RGBA8, Color(0.0, 0.0, 0.0, 1.0), false)
	slot.material = ShaderMaterial.new()
	slot.material.shader = BLIT_SHADER
	var light := SpotLight3D.new()
	light.name = "LedWallSpot%d" % index
	light.visible = false
	light.light_projector = slot.texture
	light.shadow_enabled = true       # siehe FALLE oben: nur für die Projektormatrix
	light.shadow_caster_mask = 0
	light.shadow_opacity = 0.0
	light.light_bake_mode = Light3D.BAKE_DISABLED
	light.light_indirect_energy = 0.0
	light.light_volumetric_fog_energy = 0.0
	light.light_cull_mask = LIGHT_LAYER
	light.light_specular = specular
	light.spot_angle_attenuation = angle_softness
	add_child(light)
	slot.light = light
	return slot


## Prüfzwecke: Zustand ohne Rückwirkung.
func stats() -> Dictionary:
	var lit: Array = []
	for slot in _slots:
		if slot.wall != null:
			lit.append({"center": slot.wall.center, "pool": slot.wall.pool, "size": slot.wall.size, "kind": slot.wall.kind, "fade": slot.fade,
				"energy": slot.energy, "range": slot.light.spot_range, "angle": slot.light.spot_angle, "lamp": slot.light.global_position})
	return {"walls": _walls.size(), "lit": lit, "blits": _blits}


## Alle Wände für einen Prüflauf: Lage und Art.
func wall_list() -> Array:
	var out: Array = []
	for wall in _walls:
		out.append({"center": wall.center, "normal": wall.normal, "size": wall.size, "kind": wall.kind, "pool": wall.pool, "parts": wall.parts.size(), "alive": _alive(wall)})
	return out


## Die Textur eines Lichts (nur für Prüfläufe: Bild des Projektors ansehen).
func slot_texture(index: int) -> DrawableTexture2D:
	return _slots[index].texture


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_choose()
	for slot in _slots:
		if slot.wall != null:
			_step(slot, delta)


## Die besten Wände wählen, Lichter zuteilen. Eine Wand ohne freies Licht wartet, bis eines ausgeblendet ist.
func _choose() -> void:
	var count := get_tree().get_node_count_in_group(&"ad_screens")
	if count != _group_size:
		_scan()
	var camera: Camera3D = _rig.get("camera")
	var wanted: Array[Wall] = []
	if camera != null and camera.is_inside_tree() and float(_rig.get("distance")) <= MAX_ZOOM:
		wanted = _best_walls(camera)
	for slot in _slots:
		slot.want = slot.wall != null and (wanted.has(slot.wall) or (slot.hold > 0.0 and _alive(slot.wall)))
	for wall in wanted:
		if _slot_of(wall) != null:
			continue
		for slot in _slots:
			if slot.wall == null:
				_assign(slot, wall)
				break


func _slot_of(wall: Wall) -> Slot:
	for slot in _slots:
		if slot.wall == wall:
			return slot
	return null


func _best_walls(camera: Camera3D) -> Array[Wall]:
	var focus: Vector3 = _rig.global_position
	var eye := camera.global_position
	var best: Array[Wall] = []
	var scores: Array[float] = []
	var limit := MAX_DISTANCE * MAX_DISTANCE
	for wall in _walls:
		var dx := wall.pool.x - focus.x
		var dz := wall.pool.z - focus.z
		var lit := _slot_of(wall) != null
		var score := (dx * dx + dz * dz) * (KEEP_BONUS * KEEP_BONUS if lit else 1.0)
		if score > limit:
			continue
		if (eye - wall.center).dot(wall.normal) <= 0.0:
			continue   # Rückseite: Man sähe einen Fleck ohne Wand
		if not _alive(wall) or not _in_view(camera, wall, lit):
			continue
		var at := best.size()
		for i in best.size():
			if score < scores[i]:
				at = i
				break
		if at < SLOTS:
			best.insert(at, wall)
			scores.insert(at, score)
			if best.size() > SLOTS:
				best.resize(SLOTS)
				scores.resize(SLOTS)
	return best


## Neue Wände nur mit der Fleckmitte im Bild, leuchtende bleiben, bis auch der Rand des Flecks draußen ist.
func _in_view(camera: Camera3D, wall: Wall, lit: bool) -> bool:
	if camera.is_position_in_frustum(wall.pool):
		return true
	if not lit:
		return false
	for offset: Vector3 in [Vector3(STAY_EDGE, 0.0, 0.0), Vector3(-STAY_EDGE, 0.0, 0.0), Vector3(0.0, 0.0, STAY_EDGE), Vector3(0.0, 0.0, -STAY_EDGE)]:
		if camera.is_position_in_frustum(wall.pool + offset):
			return true
	return false


## Gibt es die Wand noch, und zeigt sie noch ihr Bild? Einsturz gibt sie frei oder tauscht das Material, der Stromausfall ebenso. Ein aufgeschnittenes
## Haus blendet seine Tafel über transparency aus, sie bleibt dabei sichtbar geschaltet.
func _alive(wall: Wall) -> bool:
	return is_instance_valid(wall.screen) and wall.screen.is_inside_tree() and wall.screen.material_override == wall.mat and wall.screen.transparency < 0.5 and wall.screen.is_visible_in_tree()


func _assign(slot: Slot, wall: Wall) -> void:
	slot.wall = wall
	slot.want = true
	slot.hold = MIN_ON
	slot.fade = 0.0
	slot.armed = false
	slot.queue = wall.parts.duplicate()
	var ground_y := wall.ground
	var lamp_height := clampf(wall.center.y - ground_y - wall.size.y * 0.25, LAMP_MIN, LAMP_MAX)
	var lamp := Vector3(wall.center.x, ground_y + lamp_height, wall.center.z) + wall.normal * LAMP_OUT
	var to_pool := wall.pool - lamp
	var dist := to_pool.length()
	var dir := to_pool / dist
	# Basis: lokales X = quer zur Wand wie das Bild, -Z = Strahl, damit zeigt +Y (Bild-oben) zur Wand. Der Shader spiegelt in v.
	var z := -dir
	var x := wall.across
	slot.light.global_transform = Transform3D(Basis(x, z.cross(x), z), lamp)
	var pool_width := clampf(wall.size.x * 1.5, 12.0, 26.0)
	slot.light.spot_angle = clampf(rad_to_deg(atan2(pool_width * 0.5, dist)), ANGLE_MIN, ANGLE_MAX)
	var reach := clampf(dist * 1.9, RANGE_MIN, RANGE_MAX)
	slot.light.spot_range = reach
	slot.light.spot_attenuation = 1.0
	# Ausgleich der Lichtabschwächung (Formel wie im Forward+-Shader), damit eine hohe und eine niedrige Wand gleich hell auf dem Boden ankommen.
	var nd := dist / reach
	nd = nd * nd
	nd = nd * nd
	var falloff := pow(maxf(1.0 - nd, 0.05), 2.0) / dist
	var incidence := maxf(lamp_height / dist, 0.35)
	var area_gain := clampf(sqrt(wall.size.x * wall.size.y) / 9.0, 0.85, 1.2)   # große Wände werfen mehr, aber der Fleck wächst nicht mit: oben gedeckelt
	slot.energy = ground_energy * area_gain / (falloff * incidence)
	slot.light.light_specular = specular
	slot.light.spot_angle_attenuation = angle_softness
	slot.light.light_energy = 0.0
	slot.light.distance_fade_enabled = true
	slot.light.distance_fade_begin = FADE_BEGIN
	slot.light.distance_fade_length = FADE_LENGTH
	slot.light.distance_fade_shadow = FADE_BEGIN + FADE_LENGTH + 40.0
	slot.light.visible = true
	if _log:
		print("LEDLIGHT an: Wand %s Art %d %.0fx%.0f m, Fleck %s, Licht %s, Reichweite %.1f, Winkel %.1f, Energie %.1f" % [str(wall.center), wall.kind, wall.size.x, wall.size.y, str(wall.pool), str(lamp), reach, slot.light.spot_angle, slot.energy])


func _step(slot: Slot, delta: float) -> void:
	slot.hold -= delta
	# Inhalt: Parameter in einem Bild setzen, im nächsten zeichnen (der Blit liest die Materialdaten des Bildes). Erst wenn alles
	# im Projektor steht, blendet das Licht ein.
	if not slot.queue.is_empty():
		var part: Dictionary = slot.queue[0]
		if slot.armed:
			_blit(slot, part)
			slot.queue.pop_front()
			slot.armed = false
			if slot.queue.is_empty():
				slot.material.set_shader_parameter(&"amount", video_mix)   # ab jetzt weich, gilt ab dem nächsten Blit
		else:
			var params: Dictionary = part["params"]
			for key: StringName in params:
				slot.material.set_shader_parameter(key, params[key])
			slot.armed = true
		return
	if slot.wall.kind != KIND_POSTER and slot.want:
		slot.clock -= delta
		if slot.clock <= 0.0:
			slot.clock += 1.0 / BLIT_HZ
			if slot.clock <= 0.0:
				slot.clock = 1.0 / BLIT_HZ
			_blit(slot, slot.wall.parts[0])
	var target := 1.0 if slot.want else 0.0
	if slot.fade != target:
		slot.fade = move_toward(slot.fade, target, delta / FADE_TIME)
		slot.light.light_energy = slot.energy * smoothstep(0.0, 1.0, slot.fade)
		if slot.fade <= 0.0 and not slot.want:
			if _log:
				print("LEDLIGHT aus: Wand %s" % str(slot.wall.center))
			slot.light.visible = false
			slot.wall = null


func _blit(slot: Slot, part: Dictionary) -> void:
	slot.texture.blit_rect(part["rect"], part["source"], Color.WHITE, 0, slot.material)
	_blits += 1


## Wände der Stadt einsammeln (Gruppe ad_screens). Läuft beim Start und wenn sich die Zahl der Tafeln ändert (Einsturz, Editor). Schon bekannte
## Tafeln behalten ihre Wand, auch wenn sie gerade dunkel sind.
## Die Ausrichtung kommt aus der Tafel selbst: Ein QuadMesh schaut nach lokal +Z, das Bild läuft nach lokal +X.
func _scan() -> void:
	_group_size = get_tree().get_node_count_in_group(&"ad_screens")
	var known := {}
	_walls.clear()
	var rows_seen := {}
	for node: Node in get_tree().get_nodes_in_group(&"ad_screens"):
		if not node is MeshInstance3D or not (node as MeshInstance3D).mesh is QuadMesh:
			continue
		var parent := node.get_parent()
		var in_row := String(parent.name).begins_with("PanelRow")
		var anchor := parent.get_parent() if in_row else parent
		if anchor != null and String(anchor.name).begins_with("RooftopBillboard"):
			continue
		if in_row:
			if rows_seen.has(parent):
				continue
			rows_seen[parent] = true
		var first: MeshInstance3D = node
		var id := first.get_instance_id()
		var wall: Wall = _known.get(id)
		if wall == null:
			wall = _wall_of(first, parent as Node3D if in_row else null)
		if wall != null:
			known[id] = wall
			_walls.append(wall)
	_known = known


func _wall_of(screen: MeshInstance3D, row: Node3D) -> Wall:
	var wall := Wall.new()
	wall.screen = screen
	wall.mat = _lit_material(screen)
	var shader_mat := wall.mat as ShaderMaterial
	if shader_mat == null or shader_mat.shader == null:
		return null
	var file := shader_mat.shader.resource_path.get_file().get_basename()
	var basis := screen.global_basis.orthonormalized()
	wall.normal = basis.z
	wall.across = basis.x
	if absf(wall.normal.y) > 0.3:
		return null   # liegende Fläche
	if row != null:
		var from := INF
		var to := -INF
		var height := 0.0
		var panels: Array[MeshInstance3D] = []
		for child in row.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh is QuadMesh:
				var panel: MeshInstance3D = child
				var quad_size: Vector2 = (panel.mesh as QuadMesh).size
				from = minf(from, panel.position.x - quad_size.x * 0.5)
				to = maxf(to, panel.position.x + quad_size.x * 0.5)
				height = quad_size.y
				panels.append(panel)
		wall.size = Vector2(to - from, height)
		wall.center = row.to_global(Vector3((from + to) * 0.5, 0.0, 0.0))
		for panel in panels:
			var part := _poster_part(panel, _lit_material(panel) as ShaderMaterial, (panel.position.x - (panel.mesh as QuadMesh).size.x * 0.5 - from) / wall.size.x, (panel.mesh as QuadMesh).size.x / wall.size.x)
			if part.is_empty():
				return null
			wall.parts.append(part)
	else:
		wall.size = (screen.mesh as QuadMesh).size
		wall.center = screen.global_position
		if file == "ad_poster":
			var part := _poster_part(screen, shader_mat, 0.0, 1.0)
			if part.is_empty():
				return null
			wall.parts.append(part)
		elif file == "video_screen":
			wall.kind = KIND_VIDEO
			wall.parts.append(_part(shader_mat.get_shader_parameter("atlas"), 0.0, 1.0, {
				&"mode": 1,
				&"frame_count": shader_mat.get_shader_parameter("frame_count"),
				&"columns": shader_mat.get_shader_parameter("columns"),
				&"rows": shader_mat.get_shader_parameter("rows"),
				&"fps": shader_mat.get_shader_parameter("fps"),
				&"time_offset": shader_mat.get_shader_parameter("time_offset"),
			}))
		elif file == "holo_billboard":
			wall.kind = KIND_HOLO
			var aspect: Variant = shader_mat.get_shader_parameter("content_aspect")
			wall.parts.append(_part(null, 0.0, 1.0, {
				&"mode": 2,
				&"color_a": shader_mat.get_shader_parameter("color_a"),
				&"color_b": shader_mat.get_shader_parameter("color_b"),
				&"content": shader_mat.get_shader_parameter("content"),
				&"time_offset": shader_mat.get_shader_parameter("time_offset"),
				&"content_aspect": 1.0 if aspect == null else aspect,
			}))
		else:
			return null   # Kino, Fahndung und was sonst noch ad_screens heißt: eigener Inhalt, hier nicht nachgebaut
	if wall.size.x * wall.size.y < MIN_AREA:
		return null
	var reach := clampf(wall.size.y * 0.85, REACH_MIN, REACH_MAX)
	var foot := wall.center + wall.normal * reach
	if _interiors != null and _interiors.building_at(foot + wall.normal * POOL_CLEAR) != null:
		foot = wall.center + wall.normal * REACH_MIN   # enge Straße: Der Fleck rückt zur Wand, sonst reichte sein Rand durch die Fassade gegenüber
	if _interiors != null and _interiors.building_at(foot) != null:
		return null   # Turmwand über einem niedrigen Nachbarn: Der Fleck läge auf dessen Dach, das Licht fiele durch die Wände auf die Figuren darin
	wall.ground = Terrain.ground_at(foot.x, foot.z)
	wall.pool = Vector3(foot.x, wall.ground, foot.z)
	return wall


## Das Material, das die Tafel mit Strom trägt, auch wenn sie gerade dunkel ist: power_grid merkt sich den An-Wert als Meta [Art, an, aus]. Nur lesen.
## Ohne Merker bleibt das jetzige Material (eine von destruction endgültig gelöschte Tafel fällt damit weiter heraus).
func _lit_material(screen: MeshInstance3D) -> Material:
	var now := PowerGrid._override_of(screen)
	var memo: Variant = screen.get_meta(PowerGrid.META) if screen.has_meta(PowerGrid.META) else null
	if memo is Array and (memo as Array).size() == 3 and int(memo[0]) == PowerGrid.K_OVERRIDE and memo[2] == now:
		return memo[1] as Material
	return now


## Plakat: dasselbe Bild und derselbe Ausschnitt wie ad_poster.gdshader ("cover", crop_bias). span_from/span = Lage der Tafel in der Wand (0..1).
func _poster_part(panel: MeshInstance3D, mat: ShaderMaterial, span_from: float, span: float) -> Dictionary:
	if mat == null or mat.shader == null or mat.shader.resource_path.get_file().get_basename() != "ad_poster":
		return {}
	var source: Variant = mat.get_shader_parameter("poster")
	if not source is Texture2D:
		return {}
	var quad_size: Vector2 = (panel.mesh as QuadMesh).size
	var screen_aspect := quad_size.x / maxf(quad_size.y, 0.01)
	var image_aspect: Variant = mat.get_shader_parameter("poster_aspect")
	var bias: Variant = mat.get_shader_parameter("crop_bias")
	var fit := Vector2.ONE
	if screen_aspect > float(image_aspect):
		fit.y = float(image_aspect) / screen_aspect
	else:
		fit.x = screen_aspect / float(image_aspect)
	var shift := (1.0 - fit.y) * 0.5 * clampf(0.35 if bias == null else float(bias), 0.0, 1.0)
	return _part(source, span_from, span, {
		&"mode": 0,
		&"crop": Vector4(0.5 - fit.x * 0.5, 0.5 - fit.y * 0.5 - shift, fit.x, fit.y),
	})


func _part(source: Variant, span_from: float, span: float, params: Dictionary) -> Dictionary:
	var x0 := roundi(span_from * PROJECTOR_SIZE.x)
	var x1 := roundi((span_from + span) * PROJECTOR_SIZE.x)
	var rect := Rect2i(x0, 0, maxi(x1 - x0, 1), PROJECTOR_SIZE.y)
	params[&"dest"] = Vector4(span_from, 0.0, span, 1.0)
	params[&"amount"] = 1.0
	return {"source": source, "rect": rect, "params": params}
