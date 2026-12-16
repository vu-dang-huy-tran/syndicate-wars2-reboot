extends RefCounted
## sealed_door_kit.gd – VERSIEGELTE HAUSTÜR (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 4, 2026-10-20).
## Nutzerwunsch: „ich kann auch gebäude eingänge entfernen, sodass manche gebäude nur durch tunnel zu erreichen kann“. Eine
## versiegelte Straßentür bekommt keine Türlücke in der Welt-Navigation (das entscheidet der Stadtbau VOR dem Bake,
## building_builder / underground_plan.sealed_for) – und damit man das von der Straße aus SIEHT und nicht für einen Fehler hält,
## setzt der Stadtbau dieses Stück in die Türöffnung der Fassade: ein verschweißter Stahlladen mit Winkelrahmen, gelb-schwarzen
## Warnbändern über Kreuz, glimmenden Schweißnähten und einem kleinen leuchtenden Schild „SEALED“.
## Rein statisch wie underground_kit, keine Würfel (jede versiegelte Tür sieht gleich aus – sie soll sich lesen wie ein Zeichen).
##
## LOKAL: Ursprung = Mitte der Türunterkante IN der Fassadenebene, +z = aus der Fassade hinaus (Türnormale), x längs der
## Fassade, y hoch. Der Laden sitzt 0–0,14 m vor der Fassade (der Rahmen am weitesten vorn), die Öffnung bleibt dahinter zu.
## Aufbau: EINE Oberfläche (kiosk.gdshader – dieselben Bausteine wie der Kiosk: Muster 9 Blech, 1 Warnanstrich, 5 Leuchtschild,
## Leuchtteile über UV2.x) und ein Label3D „SEALED“ (dunkle Schrift auf dem leuchtenden Schild). Nur Leuchtflächen, kein Light3D,
## kein Schatten (der Laden ist flach, die Fassade wirft ihn ohnehin), keine GI, Sichtweite DETAIL_RANGE_MEDIUM, keine Kollision
## (die Fassadenwand dahinter ist geschlossen). Kosten: 2 Draw Calls, Bau < 0,2 ms.
## accent = Leuchtfarbe des Schilds (Vorgabe Warnrot); materials wird nicht gebraucht (Signatur wie die Kits).

const Config = preload("res://scripts/config.gd")
const SkybridgeKit = preload("res://scripts/world/underground/skybridge_kit.gd")
const KIOSK_SHADER := preload("res://shaders/kiosk.gdshader")

const DEFAULT_ACCENT := Color(1.0, 0.22, 0.12)
const DARK := Color(0.07, 0.075, 0.085)
const FRAME := 0.1          # Winkelrahmen (Breite)
const FRAME_OUT := 0.14     # so weit steht der Rahmen vor der Fassade
const SHUTTER_OUT := 0.05   # Vorderseite des Ladens vor der Fassade
const STRAP := 0.16         # Warnband (Breite)
const WELD_GLOW := 0.9      # Schweißraupen am Rahmen: leises Glimmen
const PLATE := Vector2(0.62, 0.2)   # Schild „SEALED“
const PATTERN_SHUTTER := 9.0
const PATTERN_HAZARD := 1.0
const PATTERN_SIGN := 5.0

# EIN Material für alle versiegelten Türen (kiosk.gdshader; Akzent als Instanz-Uniform) – nie verändert
static var _material: ShaderMaterial


## Versiegelte Tür der Breite width und Höhe height (lichte Öffnung, m). Rückgabe: Node3D "SealedDoor" mit "Shutter"
## (MeshInstance3D) und "Plate" (Label3D), meta "sealed_door" = {"width", "height"}.
static func build(_materials, width: float, height: float, accent := DEFAULT_ACCENT) -> Node3D:
	var w := maxf(width, 0.6)
	var h := maxf(height, 1.2)
	var hw := w / 2.0
	var node := Node3D.new()
	node.name = "SealedDoor"
	node.set_meta("sealed_door", {"width": w, "height": h})
	var parts = SkybridgeKit._Parts.new()
	# Laden: verschweißtes Blech über die ganze Öffnung (Vorderseite SHUTTER_OUT vor der Fassade)
	parts.box(Vector3(0.0, h / 2.0, SHUTTER_OUT / 2.0), Vector3(w, h, SHUTTER_OUT), DARK, 0.0, PATTERN_SHUTTER)
	# Winkelrahmen ringsum (Pfosten, Sturz, Schwelle), dunkler Stahl
	var fz := FRAME_OUT / 2.0
	for sx: float in [-1.0, 1.0]:
		parts.box(Vector3(sx * (hw + FRAME / 2.0), (h + FRAME) / 2.0, fz), Vector3(FRAME, h + FRAME, FRAME_OUT), DARK, 0.0, 0.0)
	parts.box(Vector3(0.0, h + FRAME / 2.0, fz), Vector3(w + FRAME * 2.0, FRAME, FRAME_OUT), DARK, 0.0, 0.0)
	parts.box(Vector3(0.0, 0.03, fz), Vector3(w + FRAME * 2.0, 0.06, FRAME_OUT), DARK, 0.0, PATTERN_HAZARD)
	# Schweißraupen innen am Rahmen: glimmen warm (Leuchtteil, wenig Energie)
	var weld := Color(1.0, 0.45, 0.15)
	var wz := SHUTTER_OUT + 0.012
	for sx: float in [-1.0, 1.0]:
		parts.box(Vector3(sx * (hw - 0.015), h / 2.0, wz), Vector3(0.025, h - 0.04, 0.024), weld, WELD_GLOW, 0.0)
	parts.box(Vector3(0.0, h - 0.015, wz), Vector3(w - 0.04, 0.025, 0.024), weld, WELD_GLOW, 0.0)
	# Warnbänder über Kreuz (gelb-schwarz), vorn auf dem Laden
	var bz := SHUTTER_OUT + 0.03
	var lo := 0.25
	var hi := h - 0.3
	parts.beam(Vector3(-hw + 0.08, lo, bz), Vector3(hw - 0.08, hi, bz), Vector2(STRAP, 0.03), DARK, 0.0, PATTERN_HAZARD,
		Vector3.BACK)
	parts.beam(Vector3(-hw + 0.08, hi, bz), Vector3(hw - 0.08, lo, bz), Vector2(STRAP, 0.03), DARK, 0.0, PATTERN_HAZARD,
		Vector3.BACK)
	# Schild „SEALED“ auf der Kreuzung, leicht davor (Leuchtschild in der Akzentfarbe, Rand dunkel)
	var plate_y := clampf(h * 0.58, 1.1, h - 0.35)
	var pz := bz + 0.04
	parts.box(Vector3(0.0, plate_y, pz - 0.01), Vector3(PLATE.x + 0.06, PLATE.y + 0.06, 0.02), DARK, 0.0, 0.0)
	parts.box(Vector3(0.0, plate_y, pz + 0.005), Vector3(PLATE.x, PLATE.y, 0.02), accent, 0.0, PATTERN_SIGN)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = KIOSK_SHADER
		_material.set_shader_parameter("grime_amount", Config.UNDERGROUND_GRIME)   # Verfall (2026-11-30)
	var mi := MeshInstance3D.new()
	mi.name = "Shutter"
	mi.mesh = parts.to_mesh(_material)
	mi.set_instance_shader_parameter("accent", accent)
	mi.set_instance_shader_parameter("power", 1.0)
	_detail(mi)
	node.add_child(mi)
	var label := Label3D.new()
	label.name = "Plate"
	label.text = "SEALED"
	label.font_size = 48
	label.pixel_size = 0.0042
	label.outline_size = 0
	label.modulate = Color(0.04, 0.02, 0.02)
	label.shaded = false
	label.double_sided = false
	label.position = Vector3(0.0, plate_y, pz + 0.02)
	_detail(label)
	node.add_child(label)
	return node


## Sichtweite DETAIL_RANGE_MEDIUM, kein Schatten, keine GI, keep_visible (LevelOfDetail lässt die Sichtweite stehen).
static func _detail(gi: GeometryInstance3D) -> void:
	gi.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	gi.visibility_range_end_margin = 4.0
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	gi.set_meta("keep_visible", true)
