extends RefCounted
## editor_audio_field.gd – Feld für EINE Audiodatei im Missionseditor (Ton einer PLAY-SOUND-Aktion, Musik einer
## Zwischensequenz oder einer CHANGE-MUSIC-Aktion, Sprachzeile einer Einstellung): Dateiname, ▶ Probehören,
## „…“ Auswahl, ✕ leeren.
##
## Die Auswahl ist ein eigener Dialog (editor_ui._open_modal wie OPEN MISSION) statt einer Auswahlliste: Es sind über
## hundert Dateien in sechs Gruppen – eine OptionButton-Liste wäre länger als der Bildschirm und hätte keine Suche.
## Ein Klick spielt die Datei an (einen Ton sucht man mit den Ohren, nicht am Dateinamen), Doppelklick übernimmt.
## IMPORT FROM DISK holt eine eigene Datei über den Dateidialog des Systems und kopiert sie nach missions/audio
## (AudioLoader.import_file) – die Mission speichert nur den virtuellen Pfad, nie die Daten (Rückgängig-Schritte sind
## tiefe Kopien der ganzen Mission).
##
## Das Feld besitzt seinen eigenen AudioStreamPlayer (Kind der Zeile): Der Reiter wird nach jeder Änderung neu gebaut,
## und ein Player, der dabei mitverschwindet, verstummt von selbst (tree_exiting) – es läuft nie ein Ton weiter, dessen
## Knopf es nicht mehr gibt. Der Editor hat sonst keine Tonausgabe (kein MusicPlayer, keine SoundEffects).
##
## on_change bekommt den neuen Pfad ("" = keine Datei). Er kann SPÄTER kommen (aus dem Dialog, nach dem Import) –
## wer ihn übergibt, holt sein Ziel dann frisch aus editor.data (siehe editor_script_panel.gd, _entry).

const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const EditorTheme = preload("res://scripts/editor/editor_theme.gd")
const Form = preload("res://scripts/editor/editor_form.gd")

const NONE_TEXT := "– NONE –"
## Reihenfolge der Gruppen im Dialog (AudioLoader.list_audio_files liefert die Gruppe je Datei; Unbekanntes zuletzt)
const GROUPS := ["MISSION AUDIO", "SFX", "WEAPONS", "COMBAT", "MUSIC", "AMBIENCE"]
const FILTER := "*.ogg, *.wav, *.mp3 ; Audio files"


## Die Zeile: [CAPTION] [Dateiname……] [▶] […] [✕]. caption_width > 0 setzt die Breite der Beschriftung (die Karten
## im SCRIPT-Reiter haben eine schmalere Spalte als der Inspektor). Gibt die Zeile zurück.
static func build(parent: Control, editor, value: String, on_change: Callable, caption := "AUDIO",
		caption_width := -1.0) -> Control:
	var row := Form.row(parent, caption, "An audio file (.ogg, .wav, .mp3) – click the name or … to choose, " +
		"▶ to listen, ✕ to remove it")
	row.add_theme_constant_override("separation", 4)
	if caption != "" and caption_width > 0.0 and row.get_child_count() > 0:
		(row.get_child(0) as Control).custom_minimum_size.x = caption_width
	# Fehlende Datei rot: von Hand bearbeitete Mission, gelöschte oder nicht mitkopierte Datei – die Prüfung meldet es
	# auch, aber hier sieht man es an der Stelle, an der man es behebt
	var found := value == "" or AudioLoader.resolve_path(value) != ""
	var name := Form.button(row, value.get_file() if value != "" else NONE_TEXT,
		func() -> void: open_picker(editor, value, on_change), "")
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	name.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.add_theme_font_size_override("font_size", 12)
	if value == "":
		name.tooltip_text = "No audio file – click to choose one"
		name.add_theme_color_override("font_color", EditorTheme.COL_DIM)
	elif not found:
		name.tooltip_text = "%s\nFILE NOT FOUND – choose another one" % value
		name.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	else:
		name.tooltip_text = "%s\nClick to choose another file" % value
	var player := AudioStreamPlayer.new()
	row.add_child(player)
	var play := _small(row, "▶", "Listen to it (again = stop)")
	play.disabled = value == "" or not found
	play.pressed.connect(func() -> void: _toggle_preview(editor, player, play, value))
	player.finished.connect(func() -> void:
		if is_instance_valid(play):
			play.text = "▶")
	player.tree_exiting.connect(func() -> void: _silence(player))
	var more := _small(row, "…", "Choose a file from the game's sounds or your own (IMPORT FROM DISK)")
	more.pressed.connect(func() -> void: open_picker(editor, value, on_change))
	var clear := _small(row, "✕", "Remove the audio file")
	clear.add_theme_color_override("font_color", EditorTheme.COL_HOSTILE)
	clear.disabled = value == ""
	clear.pressed.connect(func() -> void: on_change.call(""))
	return row


## Der Auswahldialog: Suche, Dateien nach Gruppen, Klick = anhören, Doppelklick/USE = übernehmen, IMPORT FROM DISK.
## on_pick bekommt den gewählten Pfad (nur bei USE/Doppelklick/Import, nie bei CANCEL).
static func open_picker(editor, current: String, on_pick: Callable, title := "CHOOSE AUDIO") -> void:
	var ui = editor.ui
	var box: VBoxContainer = ui._open_modal(title, 640.0, "audio")
	Form.note(box, "Click a file to hear it, double-click (or USE) to take it. Your own files: IMPORT FROM DISK – " +
		"they are copied into the mission folder.")
	var search := LineEdit.new()
	search.placeholder_text = "Search – e.g. alarm, glass, scream, music"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(search)
	var list := ItemList.new()
	# Ohne reselect meldet ein Klick auf die schon gewählte Zeile (die vorgewählte aktuelle Datei, oder dieselbe noch
	# einmal nach STOP) kein item_selected – sie wäre nicht anzuhören
	list.allow_reselect = true
	list.custom_minimum_size = Vector2(620.0, 340.0)
	box.add_child(list)
	var details := Label.new()
	details.add_theme_font_size_override("font_size", 12)
	details.add_theme_color_override("font_color", EditorTheme.COL_DIM.lightened(0.25))
	details.clip_text = true
	details.custom_minimum_size = Vector2(60.0, 0.0)
	box.add_child(details)
	var player := AudioStreamPlayer.new()
	box.add_child(player)
	player.tree_exiting.connect(func() -> void: _silence(player))
	var files := _sorted(AudioLoader.list_audio_files())
	var rows: Array = []   # je Zeile der Liste der Pfad; "" = Gruppenüberschrift
	var fill := func(query: String) -> void:
		list.clear()
		rows.clear()
		var words := query.to_lower().split(" ", false)
		var group := ""
		for file: Dictionary in files:
			var path := String(file.get("path", ""))
			var name := String(file.get("name", path.get_file()))
			var hay := ("%s %s %s" % [name, path, String(file.get("group", ""))]).to_lower()
			var ok := true
			for word: String in words:
				if not hay.contains(word):
					ok = false
					break
			if not ok:
				continue
			var file_group := String(file.get("group", ""))
			if file_group != group:
				group = file_group
				var head := list.add_item(group if group != "" else "OTHER")
				list.set_item_selectable(head, false)
				list.set_item_disabled(head, true)
				list.set_item_custom_fg_color(head, EditorTheme.COL_CYAN)
				rows.append("")
			var index := list.add_item("    " + name)
			list.set_item_tooltip(index, path)
			rows.append(path)
			if path == current:
				list.set_item_custom_fg_color(index, EditorTheme.COL_CIVILIAN)
				list.select(index)
		if not list.get_selected_items().is_empty():
			list.ensure_current_is_visible()
		if rows.is_empty():
			details.text = "No audio files match." if not words.is_empty() else "No audio files found – IMPORT FROM DISK."
		elif current != "":
			details.text = "Now: " + current
		else:
			details.text = "Now: no audio file"
	fill.call("")
	search.text_changed.connect(func(text: String) -> void: fill.call(text))
	# Knopfleiste: IMPORT links, die Antworten rechts (wie die anderen Dialoge)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	box.add_child(bar)
	Form.button(bar, "IMPORT FROM DISK…", func() -> void: _import(editor, on_pick),
		"Pick an .ogg, .wav or .mp3 file anywhere on your computer – it is copied into the mission folder and used here")
	Form.spacer(bar)
	var stop := Form.button(bar, "■ STOP", func() -> void: player.stop(), "Stop listening")
	stop.disabled = true
	var picked := func() -> String:
		var selected := list.get_selected_items()
		return String(rows[selected[0]]) if not selected.is_empty() and selected[0] < rows.size() else ""
	var use := func() -> void:
		var path: String = picked.call()
		if path == "":
			return
		ui.close_dialog()
		on_pick.call(path)
	var use_button := Form.button(bar, "USE", use, "Take the selected file")
	Form.button(bar, "CANCEL", func() -> void: ui.close_dialog(), "Keep the file as it was")
	list.item_selected.connect(func(index: int) -> void:
		var path := String(rows[index]) if index < rows.size() else ""
		use_button.disabled = path == ""
		if path == "":
			return
		details.text = path
		# once: eine schleifend importierte Datei (Musik) spielte sonst endlos und meldete nie finished
		var stream := AudioLoader.once(AudioLoader.load_stream(path))
		if stream == null:
			details.text = path + "  –  can't be played"
			return
		player.stream = stream
		player.play()
		stop.disabled = false)
	list.item_activated.connect(func(_index: int) -> void: use.call())
	player.finished.connect(func() -> void:
		if is_instance_valid(stop):
			stop.disabled = true)
	use_button.disabled = String(picked.call()) == ""
	search.grab_focus.call_deferred()


## IMPORT FROM DISK: Dateidialog des Systems (Windows: der native), dann in den Missionsordner kopieren und nehmen.
## Ohne nativen Dialog (manche Linux-Desktops) Godots eigener FileDialog als Rückfall.
static func _import(editor, on_pick: Callable) -> void:
	var done := func(paths: PackedStringArray) -> void:
		if paths.is_empty():
			return
		var path := AudioLoader.import_file(paths[0])
		if path == "":
			editor.ui.toast("IMPORT FAILED – ONLY .OGG, .WAV AND .MP3 FILES", EditorTheme.COL_HOSTILE)
			return
		editor.ui.close_dialog()
		editor.ui.toast("IMPORTED  " + path.get_file())
		on_pick.call(path)
	var start_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		# Der Rückruf kommt beim Abarbeiten der Fensterereignisse – verzögert weiterreichen, damit der Dialog des
		# Editors nicht mitten in der Ereignisbehandlung geschlossen und neu gebaut wird
		var err := DisplayServer.file_dialog_show("IMPORT AUDIO", start_dir, "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray([FILTER]),
			func(status: bool, selected: PackedStringArray, _filter: int) -> void:
				if status:
					done.call_deferred(selected))
		if err == OK:
			return
	var dialog := FileDialog.new()
	dialog.title = "IMPORT AUDIO"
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


## ▶ / ■ im Feld: anspielen bzw. anhalten
static func _toggle_preview(editor, player: AudioStreamPlayer, button: Button, path: String) -> void:
	if player.playing:
		player.stop()
		button.text = "▶"
		return
	var stream := AudioLoader.once(AudioLoader.load_stream(path))   # einmal, nie endlos (siehe oben)
	if stream == null:
		editor.ui.toast("CAN'T PLAY  " + path.get_file(), EditorTheme.COL_HOSTILE)
		return
	player.stream = stream
	player.play()
	button.text = "■"


## Player anhalten und den Stream loslassen (ein laufender Stream am Ende gilt sonst als Leck, vgl. music_player.gd)
static func _silence(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null


## Dateien nach Gruppe (Reihenfolge GROUPS), darin nach Namen
static func _sorted(files: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for file: Variant in files:
		if file is Dictionary and String((file as Dictionary).get("path", "")) != "":
			out.append(file)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := _group_rank(String(a.get("group", "")))
		var gb := _group_rank(String(b.get("group", "")))
		if ga != gb:
			return ga < gb
		return String(a.get("name", "")).naturalnocasecmp_to(String(b.get("name", ""))) < 0)
	return out


static func _group_rank(group: String) -> int:
	var i := GROUPS.find(group)
	return i if i >= 0 else GROUPS.size()


## Kleiner Knopf der Zeile (▶, …, ✕): Schrift wie die kleinen Knöpfe der Skriptkarten, damit der Dateiname Platz hat
static func _small(parent: Control, text: String, tooltip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	parent.add_child(b)
	return b
