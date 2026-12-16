extends PanelContainer
## graphics_panel.gd – Grafik-Werkstatt (Taste F10): stellt die ganze Renderkette im laufenden Spiel um und
## schreibt die Kosten gleich daneben (FPS, Draw Calls, GPU-ms, Render-CPU-ms, eingeschaltete Lichter).
## Absicht: Jede Aufrüstung soll im Bild selbst beurteilbar sein, statt über Messläufe nebenher.
##
## DIE REGLER KOMMEN AUS DEM SCHEMA (render/graphics_settings.gd, Nutzerwunsch 2026-10-05: „die Grafikeinstellungen aus
## dem Panel – das will ich jetzt alles im Menü“): dieselbe Liste baut die Seite SETTINGS im Hauptmenü. Jede Änderung
## wird gespeichert (user://graphics.cfg, entprellt, nur Abweichungen von der Vorgabe) und gilt damit auch beim nächsten
## Start. main._build_world legt das Panel bei JEDEM Stadtbau an – setup() wendet deshalb die gespeicherten Werte an,
## und main.gd braucht dafür keine eigene Zeile. Ohne gespeicherte Werte fasst setup() nichts an (Standardweg bitgleich).
## Nur Regen an/aus und der Blitz bleiben Augenblicks-Knöpfe: Das Wetter wechselt ohnehin von selbst.
## Die Messung (viewport_set_measure_render_time) läuft nur, solange das Panel offen ist.
##
## MENÜ-PRÜFUNG 2026-11-16:
##   EBENE   Die Tafel liegt auf einer eigenen CanvasLayer (LAYER, angelegt in hud.add_graphics_panel) ÜBER der
##           Missionsanzeige (mission_hud, Ebene 40): Vorher schrieb deren Missionskasten unten links über die unteren
##           Reglerzeilen. Die Ebene läuft immer (PROCESS_MODE_ALWAYS) – F10 geht damit auch im Pausenmenü
##           (mission_hud fängt die Taste dort ab, main steht in der Pause still), die Tafel liegt über der Pausenfläche.
##   HÖHE    von unter der Agentenleiste (PANEL_TOP) bis kurz über den unteren Rand statt ±300 um die Mitte – bei 648
##           Bildpunkten Höhe deckte sie sonst die Agentenleisten 1 und 2 ab. Der Rest rollt.
##   MAUSRAD Die Schieber sind nicht rollbar (scrollable = false, wie settings_screen.gd): Das Rad rollt die Liste und
##           verstellt nie still den Regler unter dem Zeiger (vorher wurde jede Radstufe gespeichert).
##   ESC     schließt die offene Tafel (_input, vor dem Pausenmenü), dazu ein X im Kopf.
##   PAUSE   SETTINGS im Pausenmenü (settings_screen.gd ohne Bühne) setzt nur Werte; beim Zurück reicht mission_hud die
##           geänderten Schlüssel an apply_settings – erst damit wirken sie auf die laufende Stadt.

const GraphicsSettings = preload("res://scripts/render/graphics_settings.gd")
const Marks = preload("res://scripts/combat/marks.gd")
const WalkerScript = preload("res://scripts/characters/walker.gd")  # Walker.gore: der Gore-Knoten

const COL_BG := Color(0.05, 0.04, 0.10, 0.985)
const COL_BORDER := Color(0.36, 0.24, 0.62)
const COL_TEXT := Color(0.72, 0.78, 0.95)
const COL_TITLE := Color(0.35, 0.95, 1.0)
const COL_VALUE := Color(1.0, 0.82, 0.29)
const STATS_INTERVAL := 0.2   # Zahlen fünfmal je Sekunde auffrischen (ruhig genug zum Ablesen)
const PANEL_WIDTH := 364.0
## Menü-Prüfung 2026-11-16 (siehe Kopf): Ebene über mission_hud (40), unter Letterbox (50) und Verbindungsschirm (200)
const LAYER := 41
const PANEL_TOP := 98.0       # unter der Agentenleiste (agent_bar.BAR_HEIGHT 90), wie die Tafeln von mission_hud
const PANEL_BOTTOM := 10.0    # Abstand vom unteren Rand

var environment: Environment
var light_culler                # scripts/world/light_culler.gd – Lichter und Laternenschatten
var weather                     # scripts/effects/weather.gd – Regen, Nebeldichte, Nässe
var materials                   # scripts/util/material_library.gd – Fassaden- und Straßen-Shader

var _sub: SubViewport           # 3D-Viewport (Pixel-Look); null, wenn direkt in den Root gerendert wird
var _container: SubViewportContainer
var _palette: ShaderMaterial    # pixel_palette.gdshader
var _outline: ShaderMaterial    # outline_dither.gdshader
var _stats: Label
var _tick := 0.0
var _rows: VBoxContainer
var _measuring := false
var _dust: GPUParticles3D       # Schwebestaub (main.dust)
## Verweise auf die gebaute Welt für GraphicsSettings.apply_key (Environment, Viewport, Shader, Licht, Wetter, LUT …)
var _world := {}
## Schlüssel -> Regler (HSlider / CheckBox / OptionButton); Voreinstellung und RESET stellen sie ohne Signal nach
var _controls := {}
var _preset_label: Label
var _preset_buttons := {}       # Voreinstellung -> Button


## main reicht sich selbst herein; alles Weitere wird von dort abgegriffen.
func setup(main) -> void:
	name = "GraphicsPanel"
	_world = GraphicsSettings.world_from(main)
	environment = _world.get("environment") as Environment
	light_culler = _world.get("light_culler")
	weather = _world.get("weather")
	materials = _world.get("materials")
	var render_viewport := _world.get("viewport") as Viewport
	if render_viewport is SubViewport:
		_sub = render_viewport
		_container = _sub.get_parent() as SubViewportContainer
		if _container != null and _container.material is ShaderMaterial:
			_palette = _container.material
	_outline = _world.get("outline") as ShaderMaterial
	_dust = _world.get("dust") as GPUParticles3D

	# Hat die frisch gebaute Welt wirklich die Vorgaben des Schemas? (Sonst zeigte das Menü falsche Werte als VORGABE.)
	# Nur in Debug-Läufen und VOR dem Anwenden – danach stünden ja die gespeicherten Werte darin.
	if OS.is_debug_build():
		var off := GraphicsSettings.check_world_defaults(_world)
		if not off.is_empty():
			push_warning("Grafik-Schema: Vorgaben weichen von der gebauten Welt ab: %s" % ", ".join(off))
	GraphicsSettings.apply_world(_world)
	# Lichtlachen, Hitzeflimmern und Rauchsäulen werden über Gruppen geschaltet – ein Teil davon entsteht erst NACH
	# diesem Aufruf (main._build_world baut weiter). Einmal nachziehen, wenn der Bau durch ist.
	_apply_groups_later.call_deferred()

	# Menü-Prüfung 2026-11-16: ganze Höhe zwischen Agentenleiste und unterem Rand statt ±300 um die Mitte (siehe Kopf)
	# Rechts bleibt die gemeinsame Karten-, Sicht- und Zielanzeige beim Vergleich frei.
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -10.0 - PANEL_WIDTH
	offset_right = -10.0
	offset_top = PANEL_TOP
	offset_bottom = -PANEL_BOTTOM
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = COL_BG
	style.border_color = COL_BORDER
	style.set_border_width_all(1)
	style.set_content_margin_all(10.0)
	add_theme_stylebox_override("panel", style)
	_build()
	visible = false


func _build() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	add_child(outer)

	# Kopf: Titel und (Menü-Prüfung 2026-11-16) ein X zum Schließen – wie Esc und F10
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	outer.add_child(head)
	var title := Label.new()
	title.text = "GRAPHICS  [F10]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", COL_TITLE)
	head.add_child(title)
	var shut := _small_button("X")
	shut.name = "Close"
	shut.tooltip_text = "Close (F10 / Esc)."
	shut.pressed.connect(close)
	head.add_child(shut)

	_stats = Label.new()
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.add_theme_font_size_override("font_size", 12)
	_stats.add_theme_color_override("font_color", COL_VALUE)
	outer.add_child(_stats)

	_build_presets(outer)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)

	for group_name: String in GraphicsSettings.GROUPS:
		_build_group(group_name)
	_update_presets()


# ------------------------------------------------------------------------------
#  Gruppen (aus dem Schema)
# ------------------------------------------------------------------------------

## Eine Gruppe des Schemas. Was die Welt nicht gebaut hat (kein Paletten-Shader, kein Staub …), fehlt wie früher.
## Hinweise zu Kosten und Wirkung stehen im Tooltip jedes Reglers (dieselben Texte wie im Menü).
##
## FEUER: Die Zahlen daneben stehen in der Statuszeile: "Fires n (v full, s lite)" – wer die Regler verstellt, sieht im
## selben Bild, was es kostet. Gemessen (ohne Stufen, alles Vollbrand): 0 Brände 44,9 FPS | 30: 43,6 | 60: 36,0 |
## 120: 23,7. Der Preis je Brand WÄCHST, weil sich die durchsichtigen Flächen überzeichnen – deshalb sind die Vollbrände
## der teure Posten und bekommen einen eigenen Regler. Die Umstufung läuft im Takt des Feuer-Direktors, ein neuer Wert
## greift also nach höchstens einem Viertel einer Sekunde. Rauchsäulen: Das Flag gilt für künftige Brände (dann entsteht
## die Säule gar nicht erst), die Gruppe schaltet die bestehenden – die bleiben als Partikelsystem stehen.
## GEWALT: statische Zahlen in marks.gd/gore.gd; neue Werte gelten ab dem nächsten Treffer.
func _build_group(group_name: String) -> void:
	var keys: Array[String] = []
	for key: String in GraphicsSettings.keys_in(group_name):
		if GraphicsSettings.is_available(key, _world):
			keys.append(key)
	var rain := group_name == "AIR" and weather != null
	if keys.is_empty() and not rain:
		return
	group(group_name)
	if rain:
		# Regen zieht Nässe, Wellen, Spritzer, Dunst und Gewitter hinter sich her – ein Schalter für alles. Bewusst NICHT
		# gespeichert: Das Wetter wechselt ohnehin nach eigener Uhr zwischen Regen und trocken.
		var raining: Variant = weather.get("rain_intensity")
		check("Rain", float(raining) > 0.5 if raining is float else true,
			func(on: bool) -> void: weather.set_rain(on, true))
	for key: String in keys:
		_build_setting(key)
		if key == "rain_visibility" and weather != null and weather.has_method("strike_now"):
			button("Trigger lightning", func() -> void: weather.strike_now())


## Ein Regler aus dem Schema: Startwert = wirksamer Wert (gespeichert oder Vorgabe), Änderung -> _on_changed.
func _build_setting(key: String) -> void:
	var e := GraphicsSettings.entry(key)
	var value: Variant = GraphicsSettings.get_value(key)
	var text := str(e["label"])
	var control: Control = null
	match str(e["type"]):
		"slider":
			var step := float(e["step"])
			var bar := slider(text, float(e["min"]), float(e["max"]), step, float(value),
				func(v: float) -> void: _on_changed(key, v))
			# Die Anzeige nennt den wirksamen Wert – eine Vorgabe neben dem Reglerraster (0,32 bei Schritt 0,05) steht
			# sonst als 0,30 da
			var readout := bar.get_meta("readout") as Label
			if readout != null:
				readout.text = _format(float(value), step)
			control = bar
		"check":
			control = check(text, bool(value), func(on: bool) -> void: _on_changed(key, on))
		"option":
			var items: Array = e["items"]
			control = option(text, items, int(value), func(index: int) -> void: _on_changed(key, index))
	if control == null:
		return
	var hint := str(e.get("hint", ""))
	var lock := GraphicsSettings.display_lock(key)
	if lock != "":
		hint = lock
		if control is BaseButton:
			(control as BaseButton).disabled = true
	control.tooltip_text = hint
	_controls[key] = control


## Regler bewegt: merken (entprellt gespeichert) und den wirksamen Wert sofort auf die Welt geben.
func _on_changed(key: String, value: Variant) -> void:
	var effective: Variant = GraphicsSettings.set_value(key, value, false)
	GraphicsSettings.save_later(get_tree())
	GraphicsSettings.apply_key(key, effective, _world)
	_update_presets()


## Voreinstellungen LOW … ULTRA und RESET – dieselben wie im Menü; die Kosten zeigt die Statuszeile darüber sofort.
func _build_presets(outer: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	outer.add_child(head)
	var caption := Label.new()
	caption.text = "Preset"
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", COL_TEXT)
	head.add_child(caption)
	_preset_label = Label.new()
	_preset_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_label.add_theme_font_size_override("font_size", 12)
	_preset_label.add_theme_color_override("font_color", COL_VALUE)
	head.add_child(_preset_label)
	var reset := _small_button("Reset all")
	reset.tooltip_text = "All graphics settings back to the game defaults."
	reset.pressed.connect(_reset_all)
	head.add_child(reset)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	outer.add_child(row)
	for preset: String in GraphicsSettings.PRESETS:
		var knob := _small_button(GraphicsSettings.preset_label(preset))
		knob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		knob.tooltip_text = "Resolution, anti-aliasing, light effects, fog, shadows, fire and ragdoll budgets."
		knob.pressed.connect(_apply_preset.bind(preset))
		row.add_child(knob)
		_preset_buttons[preset] = knob


func _small_button(text: String) -> Button:
	var knob := Button.new()
	knob.text = text
	knob.focus_mode = Control.FOCUS_NONE
	knob.add_theme_font_size_override("font_size", 11)
	knob.add_theme_color_override("font_color", COL_TEXT)
	knob.add_theme_color_override("font_hover_color", COL_TITLE)
	return knob


func _apply_preset(preset: String) -> void:
	_apply_changed(GraphicsSettings.apply_preset(preset, false))


func _reset_all() -> void:
	_apply_changed(GraphicsSettings.reset(false))


## Nach Voreinstellung/RESET: geänderte Werte auf die Welt geben und die Regler still nachstellen.
func _apply_changed(changed: Array[String]) -> void:
	if not changed.is_empty():
		GraphicsSettings.save_later(get_tree())
	for key: String in changed:
		if GraphicsSettings.is_available(key, _world):
			GraphicsSettings.apply_key(key, GraphicsSettings.get_value(key), _world)
	_sync_controls()
	_update_presets()


func _sync_controls() -> void:
	for key: String in _controls:
		var control: Control = _controls[key]
		if not is_instance_valid(control):
			continue
		var value: Variant = GraphicsSettings.get_value(key)
		if control is HSlider:
			var bar := control as HSlider
			bar.set_value_no_signal(float(value))
			var readout := bar.get_meta("readout") as Label
			if readout != null:
				readout.text = _format(float(value), bar.step)
		elif control is OptionButton:
			(control as OptionButton).select(int(value))
		elif control is BaseButton:
			(control as BaseButton).set_pressed_no_signal(bool(value))


func _update_presets() -> void:
	if _preset_label == null:
		return
	var current := GraphicsSettings.current_preset()
	_preset_label.text = GraphicsSettings.preset_label(current)
	for preset: String in _preset_buttons:
		var knob: Button = _preset_buttons[preset]
		knob.add_theme_color_override("font_color", COL_VALUE if preset == current else COL_TEXT)


## Gruppen-geschaltete Teile, die erst nach setup() entstanden sind, auf den gespeicherten Wert ziehen (siehe setup).
func _apply_groups_later() -> void:
	if not is_inside_tree():
		return
	for key: String in ["light_pools", "heat_haze", "smoke_columns"]:
		if not GraphicsSettings.is_default(key) and GraphicsSettings.is_available(key, _world):
			GraphicsSettings.apply_key(key, GraphicsSettings.get_value(key), _world)


func _exit_tree() -> void:
	GraphicsSettings.flush()   # eine noch laufende Entprellung nicht verlieren (Szenenwechsel, Beenden)


# ------------------------------------------------------------------------------
#  Bausteine (auch von späteren Ausbaustufen genutzt)
# ------------------------------------------------------------------------------

## Überschrift einer Gruppe.
func group(title: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 8.0)
	_rows.add_child(spacer)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COL_TITLE)
	_rows.add_child(label)


## Schieberegler mit Beschriftung und Zahlenwert. changed bekommt den neuen Wert.
func slider(text: String, minimum: float, maximum: float, step: float, value: float, changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)

	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(140.0, 0.0)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(label)

	var bar := HSlider.new()
	bar.min_value = minimum
	bar.max_value = maximum
	bar.step = step
	bar.value = clampf(value, minimum, maximum)
	bar.custom_minimum_size = Vector2(110.0, 18.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.focus_mode = Control.FOCUS_NONE  # sonst frisst der Regler WASD und die Leertaste
	# Menü-Prüfung 2026-11-16: Das Mausrad rollt die Liste, statt still den Regler unter dem Zeiger zu verstellen (und zu
	# speichern) – wie settings_screen.gd
	bar.scrollable = false
	row.add_child(bar)

	var readout := Label.new()
	readout.text = _format(bar.value, step)
	readout.custom_minimum_size = Vector2(46.0, 0.0)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.add_theme_font_size_override("font_size", 12)
	readout.add_theme_color_override("font_color", COL_VALUE)
	row.add_child(readout)
	bar.set_meta("readout", readout)   # Voreinstellung/RESET stellen die Anzeige mit nach (_sync_controls)

	bar.value_changed.connect(func(v: float) -> void:
		readout.text = _format(v, step)
		changed.call(v))
	return bar


## Schieberegler, der direkt ein Shader-Uniform setzt (Startwert kommt aus dem Material).
func shader_slider(material: ShaderMaterial, text: String, uniform: String,
		minimum: float, maximum: float, step: float, fallback := 0.0) -> HSlider:
	return slider(text, minimum, maximum, step, _param(material, uniform, fallback),
		func(v: float) -> void: material.set_shader_parameter(uniform, v))


## Aktueller Wert eines Uniforms. Wurde es nie von außen gesetzt, liefert Godot null – dann gilt der
## mitgegebene Ausweichwert (das ist die Vorgabe, die im Shader selbst steht).
static func _param(material: ShaderMaterial, uniform: String, fallback: float) -> float:
	var value = material.get_shader_parameter(uniform)
	return float(value) if value != null else fallback


## Knopf, der einmal etwas auslöst (Blitz).
func button(text: String, pressed: Callable) -> Button:
	var knob := Button.new()
	knob.text = text
	knob.focus_mode = Control.FOCUS_NONE
	knob.add_theme_font_size_override("font_size", 12)
	knob.add_theme_color_override("font_color", COL_TITLE)
	_rows.add_child(knob)
	knob.pressed.connect(pressed)
	return knob


## Umschalter.
func check(text: String, value: bool, changed: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.button_pressed = value
	box.focus_mode = Control.FOCUS_NONE
	box.add_theme_font_size_override("font_size", 12)
	box.add_theme_color_override("font_color", COL_TEXT)
	box.add_theme_color_override("font_hover_color", COL_TITLE)
	box.add_theme_color_override("font_pressed_color", COL_TITLE)
	_rows.add_child(box)
	box.toggled.connect(func(on: bool) -> void: changed.call(on))
	return box


## Auswahlliste; changed bekommt den Index.
func option(text: String, items: Array, selected: int, changed: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_rows.add_child(row)

	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(140.0, 0.0)
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COL_TEXT)
	row.add_child(label)

	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_theme_font_size_override("font_size", 12)
	for entry: String in items:
		picker.add_item(entry)
	picker.selected = clampi(selected, 0, items.size() - 1)
	row.add_child(picker)
	picker.item_selected.connect(func(index: int) -> void: changed.call(index))
	return picker


static func _format(value: float, step: float) -> String:
	if step >= 1.0:
		return "%d" % int(round(value))
	if step >= 0.05:
		return "%.2f" % value
	return "%.3f" % value


# ------------------------------------------------------------------------------
#  Ein-/Ausblenden und Zahlen
# ------------------------------------------------------------------------------

func toggle() -> void:
	visible = not visible
	_set_measuring(visible)
	if visible:
		_refresh_stats()


## Schließen, falls offen (X im Kopf, Esc, Pausenmenü: SETTINGS und Verlassen).
func close() -> void:
	if visible:
		toggle()


func is_open() -> bool:
	return visible


## Menü-Prüfung 2026-11-16: Esc schließt die offene Tafel – in _input, also VOR mission_hud._unhandled_input (sonst
## öffnete Esc das Pausenmenü darüber, und die Tafel stand nach RESUME noch offen). Die Auswahlfenster (Waffe, Etage)
## hängen in hud hinter dieser Ebene und bekommen Esc zuerst.
func _input(event: InputEvent) -> void:
	if not visible or not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	close()


## SETTINGS aus dem Pausenmenü (siehe Kopf): die dort geänderten Schlüssel auf die Welt geben und die Regler hier still
## nachstellen. Gespeichert hat die Seite schon selbst.
func apply_settings(keys: Array[String]) -> void:
	for key: String in keys:
		if GraphicsSettings.is_available(key, _world):
			GraphicsSettings.apply_key(key, GraphicsSettings.get_value(key), _world)
	_sync_controls()
	_update_presets()


func _set_measuring(on: bool) -> void:
	if on == _measuring:
		return
	_measuring = on
	var viewport: Viewport = _sub if _sub != null else get_viewport()
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), on)


func _process(delta: float) -> void:
	if not visible:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = STATS_INTERVAL
	_refresh_stats()


func _refresh_stats() -> void:
	var viewport: Viewport = _sub if _sub != null else get_viewport()
	var rid := viewport.get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var lights := 0
	var shadows := 0
	if light_culler != null and light_culler.has_method("stats"):
		var info: Dictionary = light_culler.stats()
		lights = int(info.get("on", 0))
		shadows = int(info.get("shadows", 0))
	# Renderauflösung: beim SubViewport die echten Pixel (get_visible_rect ist dort die Oberflächengröße)
	var size: Vector2 = Vector2((viewport as SubViewport).size) if viewport is SubViewport else viewport.get_visible_rect().size
	size *= viewport.scaling_3d_scale   # Regler "Resolution": die 3D-Welt rendert kleiner und wird hochskaliert
	# Brände: die Stufenverteilung aus fx.gd. "Voll" sind die teuren (8 Renderinstanzen), "Spar" die
	# zweien; der Rest brennt als Glut. Genau daran liest man ab, ob die Verdrängung greift.
	# fx.gd nur über den Pfad (wie in graphics_settings.gd): Ein Umbau dort darf die Statuszeile nicht abschießen.
	var fires: Dictionary = {"total": 0, "full": 0, "lean": 0}
	var fx := ResourceLoader.load(GraphicsSettings.FX_PATH) as Script
	if fx != null and fx.has_method("fire_stats"):
		var info: Variant = fx.call("fire_stats")
		if info is Dictionary:
			fires.merge(info as Dictionary, true)
	var blood: Dictionary = Marks.stats()
	var gore: Dictionary = {"ragdolls": 0, "gibs": 0}
	if WalkerScript.gore != null:
		gore = WalkerScript.gore.stats()
	_stats.text = "%d FPS   GPU %.1f ms   RenderCPU %.1f ms\n%d Draw Calls   %d Lights (%d with shadows)   %d x %d\nFires %d (%d full, %d lite)\nBlood %d/%d Decals   Mist %d   Drops %d\nSpurts %d   Ragdolls %d   Gibs %d" % [
		Engine.get_frames_per_second(), gpu, cpu, draws, lights, shadows, int(size.x), int(size.y),
		int(fires["total"]), int(fires["full"]), int(fires["lean"]),
		int(blood["blood"]), int(blood["blood_max"]), int(blood["mist"]), int(blood["spray"]), int(blood["spurt"]),
		int(gore["ragdolls"]), int(gore["gibs"])]
