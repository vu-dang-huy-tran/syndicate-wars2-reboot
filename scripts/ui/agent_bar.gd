extends Control
## agent_bar.gd – Obere Leiste im Syndicate-Wars-Stil: dunkles Band mit einem Panel pro Agent.

const Squad = preload("res://scripts/characters/squad.gd")
const AgentPanel = preload("res://scripts/ui/agent_panel.gd")
const WeaponPicker = preload("res://scripts/ui/weapon_picker.gd")

const Chrome = preload("res://scripts/ui/sw_chrome.gd")

## Zwei Etagen je Kachel (Lebensbalken oben, Nummer + Waffe darunter) brauchen mehr Höhe als die eine
## Zeile von früher. 78 Bildpunkte sind bei 1080p rund 7 % der Bildhöhe – dasselbe Verhältnis wie im Vorbild.
## AGGRESSIONS-REGLER (2026-11-10): +12 für den Streifen über der Waffenkachel (agent_panel._draw_stance). Mitgezogen:
## notoriety_banner.TOP, combat_mode.TOP, side_column.TOP, mission_hud.PANEL_TOP, weapon_picker.TOP_HUD_H.
const BAR_HEIGHT := 90.0
const MARGIN := 5.0
## Das Band hinter den Kacheln ist fast schwarz: Im Vorbild schweben die leuchtenden Platten über dem Bild,
## ein kräftig gefärbtes Band davor nähme ihnen genau diesen Kontrast.
const COL_BAND_TOP := Color(0.04, 0.03, 0.09, 0.92)
const COL_BAND_BOTTOM := Color(0.01, 0.01, 0.03, 0.92)
const COL_BAND_EDGE := Chrome.COL_RIM


var panels: Array[AgentPanel] = []


func setup(squad: Squad, picker: WeaponPicker = null) -> void:
	name = "AgentBar"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_bottom = BAR_HEIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Klicks nur auf den Panels abfangen

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = MARGIN
	row.offset_top = MARGIN
	row.offset_right = -MARGIN
	row.offset_bottom = -MARGIN
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	for agent in squad.agents:
		var panel := AgentPanel.new()
		row.add_child(panel)
		panel.setup(agent, squad, picker)
		panels.append(panel)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_polygon(
		PackedVector2Array([rect.position, Vector2(rect.end.x, 0), rect.end, Vector2(0, rect.end.y)]),
		PackedColorArray([COL_BAND_TOP, COL_BAND_TOP, COL_BAND_BOTTOM, COL_BAND_BOTTOM]))
	draw_line(Vector2(0, size.y - 1.0), Vector2(size.x, size.y - 1.0), COL_BAND_EDGE, 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
