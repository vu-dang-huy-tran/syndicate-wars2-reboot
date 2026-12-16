extends CanvasLayer
## hud.gd – Bildschirm-Overlay: obere Agenten-Leiste. Die Steuerungszeile am unteren Rand (Tastenbelegung)
## ist auf Wunsch des Nutzers entfallen.

const Squad = preload("res://scripts/characters/squad.gd")
const AgentBar = preload("res://scripts/ui/agent_bar.gd")
const VisionModes = preload("res://scripts/render/vision_modes.gd")
const SideColumn = preload("res://scripts/ui/side_column.gd")
const WeaponPicker = preload("res://scripts/ui/weapon_picker.gd")
const FloorPicker = preload("res://scripts/ui/floor_picker.gd")
const TargetInfo = preload("res://scripts/ui/target_info.gd")
const NotorietyBanner = preload("res://scripts/ui/notoriety_banner.gd")
const CombatMode = preload("res://scripts/ui/combat_mode.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const DistrictBanner = preload("res://scripts/ui/district_banner.gd")
const GraphicsPanel = preload("res://scripts/ui/graphics_panel.gd")


func _init() -> void:
	name = "HUD"


var weapon_picker: WeaponPicker
var floor_picker: FloorPicker   # Stockwerkswähler (add_floor_picker); main.gd reicht ihn an elevator_control
var agent_bar: AgentBar
var target_info: TargetInfo
var notoriety_banner: NotorietyBanner
var combat_mode: CombatMode
var minimap: Minimap
var graphics_panel: GraphicsPanel  # Grafik-Werkstatt (F10), entsteht erst nach dem Wetter
var side_column: SideColumn        # Zoom und Sichtmodi über der Karte
var hq_window: Control = null      # HQ-Fenster (ui/hq_window.gd, angelegt von world/player_hq_site.gd; Taste H, Knopf HQ im Inventar)


func setup(squad: Squad) -> void:
	weapon_picker = WeaponPicker.new()  # wird unten als letztes Kind eingehängt -> liegt über allem
	var bar := AgentBar.new()
	agent_bar = bar
	add_child(bar)
	bar.setup(squad, weapon_picker)
	add_child(weapon_picker)


## Zielanzeige (Rahmen + Info-Kasten + Fadenkreuz beim Überfahren von Personen und Autos mit der Maus).
func add_target_info(camera: Camera3D, screen_scale: float, squad, crowd, traffic, combat, vision) -> void:
	var info := TargetInfo.new()
	target_info = info
	add_child(info)
	move_child(info, 0)  # unter Agenten-Leiste und Auswahlfenster
	info.setup(camera, screen_scale, squad, crowd, traffic, combat, vision)


## Aufmerksamkeit: Balken in den Agenten-Panels, Meldungen unter der Leiste, Angaben im Info-Kasten.
## Munitionsanzeige in der Agentenleiste: Magazin, Vorrat, Nachladen, Hitze (agent_panel._draw_ammo).
## Das Inventar (weapon_picker.gd) braucht combat für den GÜRTEL (Medikit-Ladungen, benutzen) und die Munition der Waffe in der Hand.
func add_weapon_state(combat) -> void:
	for panel in agent_bar.panels:
		panel.combat = combat
	weapon_picker.combat = combat


func add_notoriety(squad, notoriety, npc_combat, sound_effects) -> void:
	for panel in agent_bar.panels:
		panel.notoriety = notoriety
	var banner := NotorietyBanner.new()
	notoriety_banner = banner
	add_child(banner)
	move_child(banner, 0)
	banner.setup(squad, notoriety, npc_combat, sound_effects)
	if target_info != null:
		target_info.notoriety = notoriety
		target_info.npc_combat = npc_combat


## Orientierung in der großen Stadt: Minikarte oben rechts und Einblendung des Viertels beim Wechsel.
func add_minimap(camera_rig, squad, crowd, npc_combat) -> void:
	var banner := DistrictBanner.new()
	add_child(banner)
	move_child(banner, 0)
	banner.setup(camera_rig)
	minimap = Minimap.new()
	add_child(minimap)
	move_child(minimap, 1)
	minimap.setup(camera_rig, squad, crowd, npc_combat)
	if side_column != null:
		side_column.attach_to_map(minimap)


## Kampfmodus: gezogene Waffen -> gescannte Personen und Autos farbig nach Fraktion umrandet, Anzeige mit Legende.
func add_combat_mode(squad, crowd, traffic, npc_combat, vision) -> void:
	combat_mode = CombatMode.new()
	add_child(combat_mode)
	move_child(combat_mode, 0)
	combat_mode.setup(squad, crowd, traffic, target_info, npc_combat, vision)


## Grafik-Werkstatt (F10): stellt Auflösung, Palette, Licht und Nebel im laufenden Spiel um und zeigt
## die Kosten daneben. Braucht Environment, Lichtverwaltung und Wetter – in main.gd deshalb spät.
## Menü-Prüfung 2026-11-16: auf eigener Ebene über der Missionsanzeige (GraphicsPanel.LAYER), die immer läuft – so ist die
## Tafel ganz lesbar und auch im Pausenmenü bedienbar. Eine CanvasLayer erbt die Sichtbarkeit dieser Ebene NICHT: Sie
## folgt ihr deshalb über visibility_changed (Zwischensequenz, Endschirm blenden das HUD aus).
func add_graphics_panel(main) -> void:
	if graphics_panel != null:
		return
	var layer := CanvasLayer.new()
	layer.name = "GraphicsLayer"
	layer.layer = GraphicsPanel.LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = visible
	add_child(layer)
	visibility_changed.connect(func() -> void: layer.visible = visible)
	graphics_panel = GraphicsPanel.new()
	layer.add_child(graphics_panel)
	graphics_panel.setup(main)
	_raise_pickers()


func toggle_graphics_panel() -> void:
	if graphics_panel != null:
		graphics_panel.toggle()


## Gemeinsame Werkzeugleiste für Zoom und Sichtmodi.
## Erst möglich, wenn die Sichtmodi existieren; die Kamera braucht sie für den Zoomstand.
func add_vision_buttons(vision: VisionModes, camera_rig) -> void:
	var column := SideColumn.new()
	side_column = column
	add_child(column)
	column.setup(vision, camera_rig)
	if minimap != null:
		column.attach_to_map(minimap)
	_raise_pickers()


## Stockwerkswähler für die Fahrstühle (floor_picker.gd). Die Bedienung (Taste F, Klick auf den Aufzug,
## Fahrt) macht world/elevator_control.gd – main.gd reicht ihm hud.floor_picker weiter.
func add_floor_picker() -> FloorPicker:
	if floor_picker != null:
		return floor_picker  # ein zweiter Aufruf darf kein zweites Fenster stapeln
	floor_picker = FloorPicker.new()
	add_child(floor_picker)
	# Nur ein Auswahlfenster zur Zeit: Geht die Etagentafel auf, schließt sich das Waffenfenster
	floor_picker.opened.connect(func() -> void: weapon_picker.close())   # schließt auch das Inventar
	_raise_pickers()
	return floor_picker


## Beide Auswahlfenster liegen über allem, egal in welcher Reihenfolge main.gd die add_*-Funktionen ruft:
## Alles andere wird mit move_child(…, 0) unten eingehängt, die Fenster wandern hier ans Ende.
func _raise_pickers() -> void:
	move_child(weapon_picker, -1)
	if floor_picker != null:
		move_child(floor_picker, -1)
	if hq_window != null and is_instance_valid(hq_window):
		move_child(hq_window, -1)
