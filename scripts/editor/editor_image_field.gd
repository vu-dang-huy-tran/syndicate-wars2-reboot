extends RefCounted
## editor_image_field.gd – Feld für EIN Bild im Missionseditor (Foto einer INTEL-Seite, Bild eines Dossiers im
## BRIEFING-Reiter): Vorschaubild, Dateiname, „◉ FROM VIEW“ (Foto der Editoransicht), „…“ Auswahl, ✕ leeren.
## Gegenstück zu editor_audio_field.gd – dieselbe Zeile, derselbe Dialog-Aufbau, dieselben Regeln:
##
## Die Mission speichert nur den virtuellen Pfad („res://missions/images/gate_cam.png“), nie die Bilddaten: Jeder
## Rückgängig-Schritt ist eine tiefe Kopie der ganzen Mission, ein eingebettetes Foto wären Megabytes je Schritt.
## TextureLoader (scripts/util/texture_loader.gd) kennt Ordner, Import und Aufnahme.
##
## Das Vorschaubild IST der Knopf zur Auswahl: Wer ein Bild tauschen will, klickt auf das Bild – nicht auf einen
## Dateinamen, den er nicht kennt. Fehlt die Datei, steht der Name rot da (die Missionsprüfung meldet es auch, aber
## hier sieht man es an der Stelle, an der man es behebt).
##
## Vorschaubilder (160 x 90) werden einmal je Datei aus den Rohdaten verkleinert und gemerkt (_thumbs): Die Auswahl
## zeigt jedes Bild der Mission, ein volles Foto mit Mipmaps wären rund 5 MB je Eintrag. Im Dialog kommen sie
## nach und nach (einige je Bild), damit er sofort aufgeht, auch wenn der Ordner voll ist.
##
## on_change bekommt den neuen Pfad ("" = kein Bild). Er kann SPÄTER kommen (aus dem Dialog, nach dem Import, nach
## der Aufnahme) – wer ihn übergibt, holt sein Ziel dann frisch aus editor.data (Rückgängig-Sicherheit, siehe
## editor_briefing_panel.gd, _set_entry).

const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const MissionData = preload("res://scripts/mission/mission_data.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")

const NONE_TEXT := "– NONE –"
const FILTER := "*.png, *.jpg, *.jpeg, *.webp ; Images"
## Vorschau in der Zeile (16:9 wie die Aufnahme FROM VIEW) und im Dialog
const ROW_THUMB := Vector2(112.0, 63.0)
const THUMB_SIZE := Vector2i(160, 90)
const PREVIEW_SIZE := Vector2(300.0, 169.0)
## Gemerkte Vorschaubilder: 160 x 90 sind 57 KB – 96 Stück bleiben unter 6 MB
const THUMB_CACHE_MAX := 96
## Vorschaubilder je Bild, die der Dialog nachlädt (ein 1280x720-PNG zu lesen dauert rund 10 ms)
const THUMBS_PER_FRAME := 2

static var _thumbs := {}                 # "Pfad|Änderungszeit" -> Texture2D (160 x 90)
static var _thumb_order: Array[String] = []


## Die Zeile: [CAPTION] [Vorschau] [Dateiname / ◉ FROM VIEW … ✕]. caption_width > 0 setzt die Breite der
## Beschriftung (wie EditorAudioField.build). base_name = Grundname der Datei, die FROM VIEW anlegt ("" = aus der
## Mission abgeleitet). Gibt die Zeile zurück.
static func build(parent: Control, editor, value: String, on_change: Callable, caption := "IMAGE",
		caption_width := -1.0, base_name := "") -> Control:
	var row := Form.row(parent, caption, "A picture (.png, .jpg, .webp) – click it or … to choose one, ◉ FROM VIEW " +
		"photographs the editor view, ✕ removes it")
	row.add_theme_constant_override("separation", 6)
	if caption != "" and caption_width > 0.0 and row.get_child_count() > 0:
		(row.get_child(0) as Control).custom_minimum_size.x = caption_width
	var found := value == "" or TextureLoader.resolve_image(value) != ""
	# Vorschau als Knopf: expand_icon skaliert das Bild in den Rahmen (Seitenverhältnis bleibt)
	var thumb := Button.new()
	thumb.custom_minimum_size = ROW_THUMB
	thumb.focus_mode = Control.FOCUS_NONE
	thumb.expand_icon = true
	thumb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thumb.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	thumb.add_theme_font_size_override("font_size", 11)
	thumb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	thumb.pressed.connect(func() -> void: open_picker(editor, value, on_change))
	row.add_child(thumb)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 4)
	row.add_child(side)
	var name := Label.new()
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.custom_minimum_size = Vector2(40.0, 0.0)
	name.mouse_filter = Control.MOUSE_FILTER_PASS   # sonst kein Tooltip
	name.add_theme_font_size_override("font_size", 12)
	side.add_child(name)
	if value == "":
		thumb.text = "NO IMAGE"
		thumb.tooltip_text = "No picture – click to choose one"
		name.text = NONE_TEXT
		name.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	elif not found:
		thumb.text = "MISSING"
		thumb.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
		thumb.tooltip_text = "%s\nFILE NOT FOUND – choose another one" % value
		name.text = value.get_file()
		name.tooltip_text = thumb.tooltip_text
		name.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	else:
		thumb.icon = thumbnail(value)
		if thumb.icon == null:
			thumb.text = "CAN'T READ"
		thumb.tooltip_text = "%s\nClick to choose another picture" % value
		name.text = value.get_file()
		name.tooltip_text = value
		name.add_theme_color_override("font_color", EditorTheme.COL_TEXT)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	side.add_child(buttons)
	var shot := _small(buttons, "◉ FROM VIEW", "Take a photo of what the editor camera sees now (editor markers hidden) " +
		"and use it here – it is saved into the mission folder")
	shot.pressed.connect(func() -> void: capture(editor, base_name if base_name != "" else _base_name(editor), on_change))
	var more := _small(buttons, "…", "Choose one of the mission's pictures or your own (IMPORT FROM DISK)")
	more.pressed.connect(func() -> void: open_picker(editor, value, on_change))
	var clear := _small(buttons, "✕", "Remove the picture (the file stays in the mission folder)")
	clear.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	clear.disabled = value == ""
	clear.pressed.connect(func() -> void: on_change.call(""))
	return row


## ◉ FROM VIEW: Foto der Editoransicht (mission_editor.capture_view_image blendet Oberfläche und Marker für ein Bild
## aus und speichert über TextureLoader.save_mission_image). Eine Koroutine – on_change kommt erst nach der Aufnahme.
static func capture(editor, base_name: String, on_change: Callable) -> void:
	if not editor.has_method("capture_view_image"):
		editor.ui.toast("PHOTO FROM VIEW IS NOT AVAILABLE IN THIS BUILD", EditorTheme.COL_NEUTRAL)
		return
	var path: String = await editor.capture_view_image(base_name)
	if path == "":
		editor.ui.toast("PHOTO FAILED – NOTHING CHANGED", EditorTheme.COL_HOSTILE)
		return
	on_change.call(path)


## Grundname einer Aufnahme: Datei- bzw. Titelname der Mission + "_intel" ("night_owl_intel.png", dann _2, _3 …)
static func _base_name(editor) -> String:
	var path := String(editor.path)
	var stem := path.get_file().get_basename() if path != "" else MissionData.slug(String(editor.data.get("title", "")))
	return stem + "_intel"


## Der Auswahldialog: Suche, Vorschaubilder, Klick = groß ansehen, Doppelklick/USE = übernehmen, IMPORT FROM DISK.
## on_pick bekommt den gewählten Pfad (nur bei USE/Doppelklick/Import, nie bei CANCEL).
static func open_picker(editor, current: String, on_pick: Callable, title := "CHOOSE IMAGE") -> void:
	var ui = editor.ui
	var box: VBoxContainer = ui._open_modal(title, 820.0, "image")
	Form.note(box, "Click a picture to see it large, double-click (or USE) to take it. Your own pictures: IMPORT FROM " +
		"DISK – they are copied into the mission folder. ◉ FROM VIEW on the field photographs the editor view.")
	var search := LineEdit.new()
	search.placeholder_text = "Search – part of a file name"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(search)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 10)
	box.add_child(split)
	var list := ItemList.new()
	# Ohne reselect zeigte ein zweiter Klick auf die vorgewählte Zeile nichts an
	list.allow_reselect = true
	list.icon_mode = ItemList.ICON_MODE_TOP
	list.max_columns = 0
	list.same_column_width = true
	list.fixed_column_width = THUMB_SIZE.x + 12
	list.fixed_icon_size = THUMB_SIZE
	list.max_text_lines = 2
	list.custom_minimum_size = Vector2(480.0, 380.0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(list)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side.custom_minimum_size = Vector2(PREVIEW_SIZE.x, 0.0)
	split.add_child(side)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", EditorTheme.box(EditorTheme.COL_FIELD, EditorTheme.COL_CYAN.darkened(0.4), 4, 1, 2.0))
	side.add_child(frame)
	var preview := TextureRect.new()
	preview.custom_minimum_size = PREVIEW_SIZE
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(preview)
	var details := Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size = Vector2(PREVIEW_SIZE.x, 0.0)
	details.add_theme_font_size_override("font_size", 12)
	details.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	side.add_child(details)
	var files := TextureLoader.list_mission_images()
	var rows: Array[String] = []   # je Eintrag der Liste der Pfad
	var fill := func(query: String) -> void:
		list.clear()
		rows.clear()
		var words := query.to_lower().split(" ", false)
		var waiting: Array[int] = []
		for file: Dictionary in files:
			var path := String(file.get("path", ""))
			var name := String(file.get("name", path.get_file()))
			var hay := ("%s %s" % [name, path]).to_lower()
			var ok := true
			for word: String in words:
				if not hay.contains(word):
					ok = false
					break
			if not ok:
				continue
			var index := list.add_item(name.get_basename())
			list.set_item_tooltip(index, path)
			rows.append(path)
			var cached := _cached_thumb(path)
			if cached != null:
				list.set_item_icon(index, cached)
			else:
				waiting.append(index)
			if path == current:
				list.set_item_custom_fg_color(index, EditorTheme.COL_CIVILIAN)
				list.select(index)
		if not list.get_selected_items().is_empty():
			list.ensure_current_is_visible()
		if rows.is_empty():
			details.text = "No pictures match." if not words.is_empty() else \
				"No pictures yet – IMPORT FROM DISK, or use ◉ FROM VIEW on the field."
		elif current != "":
			details.text = "Now: " + current
		else:
			details.text = "Now: no picture"
		_fill_thumbs(list, rows.duplicate(), waiting)
	fill.call("")
	search.text_changed.connect(func(text: String) -> void: fill.call(text))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	box.add_child(bar)
	Form.button(bar, "IMPORT FROM DISK…", func() -> void: _import(editor, on_pick),
		"Pick a .png, .jpg or .webp picture anywhere on your computer – it is copied into the mission folder and used here")
	Form.spacer(bar)
	var picked := func() -> String:
		var selected := list.get_selected_items()
		return rows[selected[0]] if not selected.is_empty() and selected[0] < rows.size() else ""
	var use := func() -> void:
		var path: String = picked.call()
		if path == "":
			return
		ui.close_dialog()
		on_pick.call(path)
	var use_button := Form.button(bar, "USE", use, "Take the selected picture")
	Form.button(bar, "CANCEL", func() -> void: ui.close_dialog(), "Keep the picture as it was")
	var show := func(index: int) -> void:
		var path := rows[index] if index >= 0 and index < rows.size() else ""
		use_button.disabled = path == ""
		if path == "":
			return
		var texture := TextureLoader.load_mission_image(path)
		preview.texture = texture
		if texture == null:
			details.text = path + "  –  can't be read"
			return
		details.text = "%s\n%d × %d\n%s" % [path.get_file(), texture.get_width(), texture.get_height(), path]
	list.item_selected.connect(show)
	list.item_activated.connect(func(_index: int) -> void: use.call())
	var first := list.get_selected_items()
	if not first.is_empty():
		show.call(first[0])
	else:
		use_button.disabled = true
	search.grab_focus.call_deferred()


## Vorschaubilder nachladen, THUMBS_PER_FRAME je Bild – bricht ab, sobald der Dialog zu ist oder die Suche die Liste
## neu gefüllt hat (die Zeile zeigt dann einen anderen Pfad)
static func _fill_thumbs(list: ItemList, paths: Array[String], waiting: Array[int]) -> void:
	var done := 0
	for index: int in waiting:
		if not is_instance_valid(list) or not list.is_inside_tree():
			return
		if index >= list.item_count or list.get_item_tooltip(index) != paths[index]:
			return
		var texture := thumbnail(paths[index])
		if texture != null:
			list.set_item_icon(index, texture)
		done += 1
		if done % THUMBS_PER_FRAME == 0:
			await list.get_tree().process_frame


## Vorschaubild 160 x 90 (Seitenverhältnis bleibt) einer Missionsbild-Datei – null, wenn sie fehlt oder unlesbar ist
static func thumbnail(path: String) -> Texture2D:
	var cached := _cached_thumb(path)
	if cached != null:
		return cached
	var real := TextureLoader.resolve_image(path)
	if real == "":
		return null
	var image: Image = null
	if FileAccess.file_exists(real):
		# Rohdaten lesen: kein Umweg über eine VRAM-komprimierte Textur (die erst entpackt werden müsste)
		image = Image.load_from_file(ProjectSettings.globalize_path(real))
	if image == null or image.is_empty():
		# Exportiertes Spiel: in res:// liegt nur die importierte Textur
		var texture := TextureLoader.load_mission_image(real)
		image = texture.get_image() if texture != null else null
		if image != null and image.is_compressed() and image.decompress() != OK:
			image = null
	if image == null or image.is_empty():
		return null
	image.clear_mipmaps()
	var scale := minf(float(THUMB_SIZE.x) / float(image.get_width()), float(THUMB_SIZE.y) / float(image.get_height()))
	if scale < 1.0:
		image.resize(maxi(1, roundi(image.get_width() * scale)), maxi(1, roundi(image.get_height() * scale)),
			Image.INTERPOLATE_BILINEAR)
	var thumb := ImageTexture.create_from_image(image)
	var key := _thumb_key(real)
	_thumbs[key] = thumb
	_thumb_order.append(key)
	while _thumb_order.size() > THUMB_CACHE_MAX:
		_thumbs.erase(_thumb_order.pop_front())
	return thumb


static func _cached_thumb(path: String) -> Texture2D:
	var real := TextureLoader.resolve_image(path)
	if real == "":
		return null
	return _thumbs.get(_thumb_key(real)) as Texture2D


## Schlüssel mit Änderungszeit: Ersetzt jemand die Datei von Hand (gleicher Name), gilt das alte Vorschaubild nicht mehr
static func _thumb_key(real: String) -> String:
	var stamp := FileAccess.get_modified_time(real) if FileAccess.file_exists(real) else 0
	return "%s|%d" % [real, stamp]


## IMPORT FROM DISK: Dateidialog des Systems (Windows: der native), dann in den Missionsordner kopieren und nehmen.
## Ohne nativen Dialog Godots eigener FileDialog als Rückfall (wie EditorAudioField._import).
static func _import(editor, on_pick: Callable) -> void:
	var done := func(paths: PackedStringArray) -> void:
		if paths.is_empty():
			return
		var path := TextureLoader.import_image(paths[0])
		if path == "":
			editor.ui.toast("IMPORT FAILED – ONLY READABLE .PNG, .JPG AND .WEBP PICTURES", EditorTheme.COL_HOSTILE)
			return
		editor.ui.close_dialog()
		editor.ui.toast("IMPORTED  " + path.get_file())
		on_pick.call(path)
	var start_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		# Der Rückruf kommt beim Abarbeiten der Fensterereignisse – verzögert weiterreichen, damit der Dialog des
		# Editors nicht mitten in der Ereignisbehandlung geschlossen und neu gebaut wird
		var err := DisplayServer.file_dialog_show("IMPORT PICTURE", start_dir, "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray([FILTER]),
			func(status: bool, selected: PackedStringArray, _filter: int) -> void:
				if status:
					done.call_deferred(selected))
		if err == OK:
			return
	var dialog := FileDialog.new()
	dialog.title = "IMPORT PICTURE"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray([FILTER])
	dialog.current_dir = start_dir
	dialog.file_selected.connect(func(path: String) -> void:
		dialog.queue_free()
		done.call(PackedStringArray([path])))
	dialog.canceled.connect(dialog.queue_free)
	editor.ui.root.add_child(dialog)
	dialog.popup_centered_ratio(0.6)


## Kleiner Knopf der Zeile (◉ FROM VIEW, …, ✕) – wie EditorAudioField._small
static func _small(parent: Control, text: String, tooltip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	parent.add_child(b)
	return b
