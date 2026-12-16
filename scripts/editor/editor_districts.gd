extends RefCounted
## editor_districts.gd – CITY › DISTRICTS auf FREIEN KARTEN: Stadtteile mit dem Pinsel malen.
##
## Jeder Stadtteil hat sein eigenes Gesicht (Rost, Ruß, Moos, Graffiti, vernagelte Fenster, Kabel, Wäsche – siehe
## data/district_decay.gd) und bestimmt Fassaden, Neonfarben, Laternen, Gehwegton, Bautypen und Passanten. Auf der Rasterstadt
## malt man ganze 66-m-Blöcke; hier gibt es keine Blöcke, sondern die Viertelkarte der Karte (freeform/district_map.gd):
## 90 x 90 Zellen zu 11 m. Der Pinsel setzt Zellen – 1, 3, 6 oder 12 Zellen breit (11 / 33 / 66 / 132 m).
##
## Bedienung: Klick oder Ziehen malt den gewählten Stadtteil, UMSCHALT oder Rechtsklick setzt auf den natürlichen Stadtteil
## (nächster Saatpunkt) zurück, STRG + Rad ändert die Pinselgröße, ESC bricht einen Strich ab. Über dem Boden liegt eine
## Farbkarte: hell = natürlicher Stadtteil, kräftig = gemalt.
##
## Technik: Das Werkzeug ändert nur das Modell (model.districts). Die Live-Stadt (editor_city_live.gd, sync) erkennt die
## geänderten Zellen und baut Pflaster und Häuser dort neu – EINMAL am Ende des Strichs, nicht je Mausbewegung. Während
## des Strichs wird nur die Farbkarte und die Shader-Karte der Verfalls-Shader nachgezogen (billig). Ein Strich = ein
## Rückgängig-Schritt (city_drag_begin … city_drag_end).

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")
const Overlay = preload("res://scripts/editor/editor_overlay.gd")

## Raster der Viertelkarte (wie district_map.gd)
const CELL := 11.0
const SIZE := 90
const HALF := 495.0
const NEAREST := 255
## Pinselbreiten in Zellen
const BRUSHES := [1, 3, 6, 12]
const REFRESH_MS := 90
const MAP_ALPHA_NATURAL := 0.2
const MAP_ALPHA_PAINTED := 0.5

var editor
var world
var live
var _cursor := Vector2.INF
var _stroke := false          # linke Taste unten, malt
var _begun := false           # Rückgängig-Schnappschuss des Strichs gemacht (erst beim ersten echten Unterschied)
var _erasing := false
var _changed := 0             # Zellen, die der Strich geändert hat
var _dirty := true
var _refresh_ms := 0
var _overlay: MeshInstance3D  # Pinselfeld unter dem Zeiger
var _overlay_key := ""
var _quad: MeshInstance3D     # Farbkarte über dem Boden
var _quad_hash := -1
var _quad_tex: ImageTexture


func _init(mission_editor, editor_world, city_live) -> void:
	editor = mission_editor
	world = editor_world
	live = city_live


# ==============================================================================
#  WERKZEUG-SCHNITTSTELLE (wie editor_roads.gd / editor_houses.gd)
# ==============================================================================

func busy() -> bool:
	return _stroke


## Moduswechsel, Werkzeugwechsel, Beenden: ein offener Strich gilt als fertig, die Überlagerung verschwindet
func cancel() -> void:
	if _stroke or _begun:
		_stroke = false
		_finish(true)
	_cursor = Vector2.INF
	_overlay_key = "x"
	if _overlay != null and is_instance_valid(_overlay):
		(_overlay.mesh as ImmediateMesh).clear_surfaces()
	if _quad != null and is_instance_valid(_quad):
		_quad.visible = false


func press(_screen: Vector2, hit: Dictionary, _mods: int) -> bool:
	if hit.is_empty() or _map() == null:
		return false
	_stroke = true
	_begun = false
	_changed = 0
	_erasing = Input.is_key_pressed(KEY_SHIFT)
	_dab(_flat(hit["pos"]))
	return true


func motion(_screen: Vector2, hit: Dictionary, _mods: int) -> bool:
	if hit.is_empty():
		_cursor = Vector2.INF
		return _stroke
	_cursor = _flat(hit["pos"])
	if _stroke:
		_dab(_cursor)
		return true
	return false


func release(_screen: Vector2, _hit: Dictionary, _mods: int) -> bool:
	if not _stroke:
		return false
	_stroke = false
	_finish(true)
	return true


## Kurzer Rechtsklick: mitten im Strich = abbrechen, sonst die Zellen unter dem Pinsel auf "natürlich" zurücksetzen
func right_click(_screen: Vector2, hit: Dictionary, _mods: int) -> bool:
	if _stroke:
		_cancel_stroke()
		return true
	if hit.is_empty() or _map() == null:
		return false
	_erasing = true
	_begun = false
	_changed = 0
	_dab(_flat(hit["pos"]))
	_erasing = false
	_finish(true)
	return true


func key(event: InputEventKey) -> bool:
	if _stroke and event.keycode == KEY_ESCAPE:
		_cancel_stroke()
		editor.ui.toast("CANCELLED")
		return true
	return false


func process(_delta: float) -> void:
	if _quad == null or not is_instance_valid(_quad):
		_make_quad()
	_quad.visible = true
	var now := Time.get_ticks_msec()
	if _dirty and now - _refresh_ms >= REFRESH_MS:
		_refresh_ms = now
		_dirty = false
		_update_quad()
		if _changed > 0:
			live.publish_districts()   # Verfalls-Shader (Rost, Ruß, Moos, Graffiti …) zeigen den neuen Stand sofort
	_redraw()


## STRG + Rad: Pinselbreite
func scale_brush(factor: float) -> bool:
	var idx := BRUSHES.find(_brush_cells())
	idx = clampi(idx + (1 if factor > 1.0 else -1), 0, BRUSHES.size() - 1)
	editor.brush["district_cells"] = BRUSHES[idx]
	_overlay_key = ""
	return true


func cursor_label() -> Dictionary:
	if _cursor == Vector2.INF:
		return {}
	var key := String(editor.brush.get("district", "zentrum"))
	var map = _map()
	var here := String(Districts.info(map.at(_cursor.x, _cursor.y) if map != null else "zentrum").get("name", ""))
	var erase := Input.is_key_pressed(KEY_SHIFT)
	var what := "RESET TO NATURAL" if erase else "PAINT " + String(Districts.info(key).get("name", key)).to_upper()
	var meters := _brush_cells() * int(CELL)
	return {"pos": Vector3(_cursor.x, Overlay.y_at(_cursor, 0.0) + 1.0, _cursor.y),
		"text": "%s · %d M BRUSH\nHERE: %s" % [what, meters, here.to_upper()],
		"color": Districts.info(key).get("map_color", Color.WHITE).lightened(0.35) if not erase else Color(1.0, 0.45, 0.4)}


func status_hint() -> String:
	var key := String(editor.brush.get("district", "zentrum"))
	var name_text := String(Districts.info(key).get("name", key)).to_upper()
	return "Click or drag to paint %s · SHIFT or right-click = back to the natural district · CTRL + WHEEL = brush size · " % name_text + \
		"houses and pavement in the painted area are rebuilt when you let go"


# ==============================================================================
#  MALEN
# ==============================================================================

func _map():
	if live == null or live.model == null:
		return null
	return live.model.get("districts")


func _brush_cells() -> int:
	var n := int(editor.brush.get("district_cells", 3))
	return n if BRUSHES.has(n) else 3


static func _flat(p: Variant) -> Vector2:
	return Vector2((p as Vector3).x, (p as Vector3).z) if p is Vector3 else Vector2.ZERO


## Pinseltupfer: alle Zellen im Quadrat um den Zeiger auf den gewählten Stadtteil ("" = natürlich) setzen.
## Den Rückgängig-Schnappschuss gibt es erst, wenn sich wirklich eine Zelle ändert – ein Klick auf schon bemalte Fläche
## legt keinen leeren Schritt an.
func _dab(p: Vector2) -> void:
	var map = _map()
	if map == null:
		return
	if (map.cells as PackedByteArray).size() != SIZE * SIZE:
		map.set_cell(0, 0, "")   # legt das Raster an (alles "natürlich")
	var key := "" if _erasing else String(editor.brush.get("district", "zentrum"))
	var target := NEAREST if key == "" else int((map.keys as PackedStringArray).find(key))   # -1: Schlüssel neu = Änderung
	var n := _brush_cells()
	var i0 := floori((p.x + HALF) / CELL) - (n - 1) / 2
	var j0 := floori((p.y + HALF) / CELL) - (n - 1) / 2
	for jj in n:
		for ii in n:
			var i := i0 + ii
			var j := j0 + jj
			if i < 0 or j < 0 or i >= SIZE or j >= SIZE:
				continue
			if int((map.cells as PackedByteArray)[j * SIZE + i]) == target:
				continue
			if not _begun:
				editor.city_drag_begin("Paint district")
				_begun = true
			map.set_cell(i, j, key)
			_changed += 1
	if _changed > 0:
		_dirty = true


## Strich beenden. commit = true: Live-Stadt gleicht ab (Pflaster, Häuser), Layout wird in die Mission geschrieben.
func _finish(commit: bool) -> void:
	if _begun:
		_begun = false
		if _changed > 0:
			live.publish_districts()
		editor.city_drag_end(commit)
		_dirty = true
		_refresh_ms = 0
	_changed = 0


func _cancel_stroke() -> void:
	_stroke = false
	_finish(false)   # Modell neu aus der unveränderten Mission lesen; sync() zieht die Shader-Karte nach


# ==============================================================================
#  ÜBERLAGERUNG
# ==============================================================================

func _make_quad() -> void:
	_quad = MeshInstance3D.new()
	_quad.name = "DistrictMapOverlay"
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-HALF, 0.0, -HALF), Vector3(HALF, 0.0, -HALF),
		Vector3(HALF, 0.0, HALF), Vector3(-HALF, 0.0, HALF)])
	# u läuft mit +x, v mit +z: Texel (i, j) = Zelle (i, j) der Viertelkarte
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.disable_fog = true
	mat.no_depth_test = true
	mat.render_priority = 5
	_quad.material_override = mat
	_quad.position = Vector3(0.0, 0.45, 0.0)
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	editor.add_child(_quad)
	_quad_hash = -1


func _update_quad() -> void:
	var map = _map()
	if map == null or _quad == null:
		return
	var cells: PackedByteArray = map.cells
	var h := hash(cells)
	if h == _quad_hash and _quad_tex != null:
		return
	_quad_hash = h
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var painted_ok := cells.size() == SIZE * SIZE
	var colors := {}
	for j in SIZE:
		for i in SIZE:
			var key: String = map.at(-HALF + (float(i) + 0.5) * CELL, -HALF + (float(j) + 0.5) * CELL)
			if not colors.has(key):
				colors[key] = Districts.info(key).get("map_color", Color(0.3, 0.3, 0.4))
			var c: Color = colors[key]
			var painted := painted_ok and int(cells[j * SIZE + i]) != NEAREST
			img.set_pixel(i, j, Color(c.r, c.g, c.b, MAP_ALPHA_PAINTED if painted else MAP_ALPHA_NATURAL))
	if _quad_tex == null:
		_quad_tex = ImageTexture.create_from_image(img)
		(_quad.material_override as StandardMaterial3D).albedo_texture = _quad_tex
	else:
		_quad_tex.update(img)


## Pinselfeld unter dem Zeiger (Zellen des Quadrats, auf Zellkanten gerastet)
func _redraw() -> void:
	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = Overlay.make(editor, "DistrictToolOverlay", 9)
	var n := _brush_cells()
	var key := String(editor.brush.get("district", "zentrum"))
	var cell_i := Vector2i(-9999, -9999)
	if _cursor != Vector2.INF:
		cell_i = Vector2i(floori((_cursor.x + HALF) / CELL), floori((_cursor.y + HALF) / CELL))
	var dist: float = editor.cam.distance
	var sig := "%s|%d|%s|%d|%d|%s" % [str(cell_i), n, key, roundi(log(maxf(dist, 1.0)) * 12.0), 1 if _stroke else 0,
		str(Input.is_key_pressed(KEY_SHIFT))]
	if sig == _overlay_key:
		return
	_overlay_key = sig
	var m := Overlay.begin(_overlay)
	if _cursor != Vector2.INF:
		var i0 := cell_i.x - (n - 1) / 2
		var j0 := cell_i.y - (n - 1) / 2
		var rect := Rect2(-HALF + float(i0) * CELL, -HALF + float(j0) * CELL, float(n) * CELL, float(n) * CELL)
		var color: Color = Districts.info(key).get("map_color", Color.WHITE).lightened(0.3)
		if Input.is_key_pressed(KEY_SHIFT):
			color = Color(1.0, 0.45, 0.4)
		var poly := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)])
		var w := Overlay.px_width(dist, 3.0)
		Overlay.fill(m, poly, Color(color, 0.2))
		Overlay.outline(m, poly, w, Color(color, 0.95))
	m.surface_end()


# ==============================================================================
#  TAFEL
# ==============================================================================

func build_panel(box: VBoxContainer) -> void:
	var ui = editor.ui
	var brush: Dictionary = editor.brush
	Form.note(box, "Paint districts onto your map. Each one has its own look and decides facades, neon colours, " +
		"street lights, pavement, building types and who walks there.", EditorTheme.COL_TEXT)
	var current := String(brush.get("district", "zentrum"))
	for key: String in Districts.DISTRICTS:
		var info: Dictionary = Districts.info(key)
		var color: Color = info.get("map_color", Color(0.3, 0.3, 0.4))
		var k := key
		var b := Button.new()
		b.text = String(info.get("name", key))
		b.toggle_mode = true
		b.button_pressed = current == key
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = DistrictDecay.note(key)
		b.icon = _swatch(color.darkened(0.45))
		b.add_theme_color_override("font_color", color.lightened(0.35))
		b.pressed.connect(func() -> void:
			brush["district"] = k
			_overlay_key = ""
			ui.refresh_tool())
		box.add_child(b)
	var look := Form.note(box, _sentence(DistrictDecay.note(current)), EditorTheme.COL_DIM)
	look.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Form.separator(box)
	var sizes := GridContainer.new()
	sizes.columns = 4
	sizes.add_theme_constant_override("h_separation", 4)
	sizes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(sizes)
	for n: int in BRUSHES:
		var b := Button.new()
		b.text = "%d M" % (n * int(CELL))
		b.toggle_mode = true
		b.button_pressed = _brush_cells() == n
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Brush %d × %d cells (%d m). A block of the generated city is %d m." % [n, n, n * int(CELL),
			roundi(Config.BLOCK_SPACING)]
		b.pressed.connect(func() -> void:
			brush["district_cells"] = n
			_overlay_key = ""
			ui.refresh_tool())
		sizes.add_child(b)
	Form.note(box, "Brush size · CTRL + WHEEL", EditorTheme.COL_DIM)
	Form.separator(box)
	var fill := Form.button(box, "FILL WHOLE MAP", func() -> void:
		var wanted := String(brush.get("district", "zentrum"))
		editor.city_edit("Fill map with district", func(model) -> void:
			var m = model.get("districts")
			if m != null:
				m.paint(Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0), wanted)),
		"Paint every cell with the chosen district (one UNDO step)")
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reset := Form.button(box, "RESET ALL TO NATURAL", func() -> void:
		editor.city_edit("Reset districts", func(model) -> void:
			var m = model.get("districts")
			if m != null:
				m.paint(Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0), "")),
		"Remove all painted districts – every cell follows the nearest seed point of the generated city again")
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Form.hint(box, "1. Pick a district above.\n2. Click or drag on the map – light colour = natural district, strong colour = painted.\n" +
		"3. SHIFT or right-click undoes cells. Pavement and houses in the painted area are rebuilt when you let go.")
	var stats := Form.note(box, "", EditorTheme.COL_TEXT)
	ui.tool_panel._live(func() -> void:
		var map = _map()
		var painted := 0
		if map != null and (map.cells as PackedByteArray).size() == SIZE * SIZE:
			for v in (map.cells as PackedByteArray):
				if int(v) != NEAREST:
					painted += 1
		var text := "%d cell%s painted" % [painted, "" if painted == 1 else "s"] if painted > 0 else "nothing painted – natural districts"
		if stats.text != text:
			stats.text = text)


static func _sentence(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1) + "." if text != "" else ""


static func _swatch(color: Color) -> ImageTexture:
	var img := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)
