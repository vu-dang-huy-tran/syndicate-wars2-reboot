extends Control
## cyber_lab.gd – DAS CYBER LAB im Holo-Projektormenü. Nutzerwunsch 2026-10-05: „Das Spiel merkt sich je Nutzer … die
## Modifikationen meiner Agenten“, dazu „Mit Geld kauft man …“. Vier Agentenkarten nebeneinander (Hex-Kennung aus
## names.gd agent_id – niemand hat Namen), je ein KÖRPER aus den ORIGINALBILDERN des Cryo-Tanks (cryo_parts.gd:
## Hologramm-Grundkörper + Brustkern, Beine, Arme, Schädel der jeweiligen Stufe, Nutzerwunsch „hier sind die körper und
## anbauteile als bmp“) und darunter die VIER Körperteile CHEST · ARMS · HEAD · LEGS (seit 2026-10-12, Nutzer: „Teile:
## Brust, Arm, Kopf, Beine. Die Brust ist immer Pflicht“ – vorher sechs mit HEART, EYES, BRAIN): drei Stufenmarken, die
## Wirkung der jetzigen Stufe und „UPGRADE 4,000 CR“. Herz und Augen haben im Original kein Bild – sie leuchten (das Herz
## warmrot im Herzschlag, sobald die BRUST eingebaut ist; die Augen Cyan, sobald der KOPF eingebaut ist; der Kopf zeigt
## die Schädel-Bilder des früheren BRAIN). Das Teil unter Maus oder Fokus leuchtet Cyan mit Umriss (ein
## fehlendes zeigt als Geist, was Stufe 1 einbaut), seine nächste Stufe steht in der Fußzeile; eine neue Stufe
## materialisiert mit einer Abtastlinie. Ein Klick auf ein Körperteil holt seinen UPGRADE-Knopf in den Fokus.
## Bildsatz nach der Fraktion der Bühne: Kirche = z-Körper, sonst EuroCorp (m).
##
## SEIT 2026-10-12 NICHT MEHR IM HAUPTMENÜ (Nutzer: „Anbauteile kann man NUR in einem Gebäude namens CYBER LAB kaufen und
## einbauen“, dann „zieh das aus dem Menü um“): Gekauft wird jetzt im Einsatz, im Inventar des Agenten (weapon_picker.gd,
## linke Spalte), solange er in einem CYBER LAB steht (cyber_labs.gd). Diese Datei bleibt als BIBLIOTHEK: BodyView (der
## Cryo-Körper, dort mit part_at statt eigener Maus), Pips, part_effect und part_hint. Die Seite selbst ist unverändert
## lauffähig (setup ohne Bühne), hängt aber in keinem Menü mehr.
##
## TÖNE wie im Original-Labor: cyro_init beim Betreten, cyro_in bei jeder eingebauten Stufe, cyro_out beim Verlassen
## (BACK/Esc); weapon_sell bei jeder Ablehnung (zu wenig Guthaben, schon ganz ausgebaut, kein Nutzer).
##
## Gekauft wird NUR über Profiles.buy_mod (bucht und speichert); was die Stufen bewirken, beschreibt agent_mods.gd
## (describe) – das Labor lädt es bei Bedarf und hat für den Fall, dass es fehlt oder nicht lädt, eine eigene Tabelle
## mit denselben Werten (FALLBACK, Vertrag PROFILE_SPEC §3). Wirken tun die Mods erst im Einsatz (squad.spawn).
##
## EINBAU wie jede Holo-Seite (holo_stage.gd): page.setup(stage) und dann stage.show_page(page). Ohne Bühne
## (setup(null), oder gar kein setup und kein Holo-Vorfahr) legt die Seite eine eigene an und steht für sich.
##
## ÖFFENTLICH
##   signal back                                         BACK / Esc (die Seite gibt sich nicht selbst frei)
##   signal upgraded(slot: int, part: String, level: int) nach einem Ausbau (schon gespeichert)
##   signal credits_changed(credits: int)
##   func setup(stage: Control = null) -> void
##   func refresh() -> void                              Profil neu lesen
##   static func part_effect(part: String, level: int) -> String   Wirkung einer Stufe ("RUN SPEED +10 %", 0 = NO UPGRADE)
##   static func part_hint(part: String) -> String                 ein Satz zum Körperteil (AgentMods.hint)

signal back
signal upgraded(slot: int, part: String, level: int)
signal credits_changed(credits: int)

const HoloStage = preload("res://scripts/ui/holo/holo_stage.gd")
const HoloBox = preload("res://scripts/ui/holo/holo_box.gd")
const HoloButton = preload("res://scripts/ui/holo/holo_button.gd")
const HoloLabel = preload("res://scripts/ui/holo/holo_label.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
const HoloStyle = preload("res://scripts/ui/holo/holo_style.gd")
const Names = preload("res://scripts/data/names.gd")
const Shop = preload("res://scripts/data/shop.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const CryoParts = preload("res://scripts/data/cryo_parts.gd")
## Nur für den Platzhalter {grid} im FALLBACK (Raster je Brust-Stufe)
const Inventory = preload("res://scripts/data/inventory.gd")
## Bausteinkiste der Menüseiten – hier nur für credits_text: alle Seiten schreiben Guthaben gleich ("50,000 CR")
const Kit = preload("res://scripts/ui/campaign_screen.gd")

## agent_mods.gd entsteht parallel (Besitzer MODS) – NICHT preloaden: fehlt die Datei oder hat sie einen Fehler, ließe
## sich sonst das ganze Labor nicht laden. Statt dessen einmal zur Laufzeit holen (_agent_mods) und sonst FALLBACK.
const AGENT_MODS_PATH := "res://scripts/characters/agent_mods.gd"

const MARGIN_X := 20.0
const MARGIN_TOP := 10.0          # der Kopf steht auf Höhe der Uhr der Bühne, rechts neben ihr
const MARGIN_BOTTOM := 14.0
const GAP := 10.0
const CARD_GAP := 10.0
const BODY_MIN_H := 100.0
const PART_W := 48.0
const UPGRADE_W := 128.0
const FLASH_TIME := 3.2
const CREDIT_ROLL := 0.6
const INFO_RATE := 220.0          # Zeichen je Sekunde der Auskunft in der Fußzeile

const PART_TITLES := {"chest": "CHEST", "arms": "ARMS", "head": "HEAD", "legs": "LEGS"}
## ERSATZ, falls agent_mods.gd (noch) nichts liefert: dieselben Werte und dieselbe Schreibweise wie AgentMods.describe/
## hint (ASCII-Minus – jede Schrift des Spiels hat es). Index = Stufe 1..3. Was von anderen Tabellen abhängt, steht als
## Platzhalter drin: {grid} = Inventar-Raster der Brust-Stufe (Inventory.grid_for). Den Scanradius nennt der Ersatz nur als
## Zuschlag – sein Grundwert gehört config.gd (SCAN_AUTO_RANGE) und wird nie abgeschrieben.
const FALLBACK := {
	"chest": ["DMG -10 % · GRID {grid} · STAMINA -15 % · HEAL 0.3/S", "DMG -20 % · GRID {grid} · STAMINA -30 % · HEAL 0.6/S",
		"DMG -30 % · GRID {grid} · STAMINA -45 % · HEAL 1.0/S"],
	"arms": ["RELOAD -10 % · HEAT -10 %", "RELOAD -20 % · HEAT -20 %", "RELOAD -30 % · HEAT -30 %"],
	"head": ["AIM -10 % · SCAN +2 M · STUN -15 %", "AIM -20 % · SCAN +4 M · STUN -30 %",
		"AIM -30 % · SCAN +6 M · STUN -45 % · CONVERTS POLICE"],
	"legs": ["RUN SPEED +5 %", "RUN SPEED +10 %", "RUN SPEED +15 %"],
}
const FALLBACK_HINTS := {
	"chest": "Armour, a boosted heart and a bigger inventory. Required for every other implant.",
	"arms": "Reinforced arms: faster reloads, weapons heat up more slowly.",
	"head": "Targeting eyes and brain chip: better aim, wider and quicker scans, gas wears off sooner. Level 3 converts police.",
	"legs": "Synthetic leg muscles: your agent sprints faster.",
}

## EBENE DES CRYO-KÖRPERS (BodyView). Die Originalbilder haben einen deckenden Hintergrund (das Labor hinter dem Körper,
## gleich dem Grundkörper an derselben Stelle) – „das Teil selbst“ sind die Pixel, die vom Grundkörper abweichen (part
## mask). Nur so leuchtet beim Hervorheben das Teil und nicht sein ganzes Rechteck.
##   highlight   0..1  Teil unter Maus/Fokus: heller, Cyan-Schimmer, Cyan-Umriss
##   center_gap        > 0 spart die Bildmitte (|x - Mitte| < Wert) aus, < 0 hebt NUR sie hervor (Armbild: Arme/Brust)
##   ghost       0..1  fehlendes Teil als flimmernder Cyan-Geist mit Zeilenraster (wie die Holo-Waffen im Lager)
##   reveal      <1.5  MATERIALISIEREN: über der Linie das neue Bild (noch Cyan, gerastert), darunter das alte
##                     (prev_tex) bzw. nichts – die Ebenen darunter scheinen durch. 2 = fertig.
## Modulate (Einblenden der Holo-Kästen) kommt als Vertex-Farbe – v_mod, weil fragment() die Farbe selbst bildet.
const LAYER_SHADER := """
shader_type canvas_item;
uniform sampler2D base_tex : filter_nearest;
uniform vec2 layer_offset = vec2(0.0);
uniform float highlight = 0.0;
uniform float center_gap = 0.0;
uniform float ghost = 0.0;
uniform float reveal = 2.0;
uniform sampler2D prev_tex : filter_nearest;
uniform float has_prev = 0.0;
uniform vec3 hot_color : source_color = vec3(0.45, 0.95, 1.0);

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

float diff_mask(vec4 c, vec4 b) {
	vec3 d = abs(c.rgb - b.rgb);
	return smoothstep(0.14, 0.3, max(d.r, max(d.g, d.b))) * step(0.5, c.a);
}

void fragment() {
	vec2 lsize = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 bsize = vec2(textureSize(base_tex, 0));
	vec4 tex = texture(TEXTURE, UV);
	vec3 rgb = tex.rgb;
	float a = tex.a;
	vec2 texel = clamp(floor(UV * lsize), vec2(0.0), lsize - 1.0);
	float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
	if (highlight > 0.001 || ghost > 0.001) {
		vec2 t0 = texel + 0.5;
		vec2 dx = vec2(1.0, 0.0);
		vec2 dy = vec2(0.0, 1.0);
		float m = diff_mask(texture(TEXTURE, t0 / lsize), texture(base_tex, (layer_offset + t0) / bsize));
		float m1 = diff_mask(texture(TEXTURE, (t0 + dx) / lsize), texture(base_tex, (layer_offset + t0 + dx) / bsize));
		float m2 = diff_mask(texture(TEXTURE, (t0 - dx) / lsize), texture(base_tex, (layer_offset + t0 - dx) / bsize));
		float m3 = diff_mask(texture(TEXTURE, (t0 + dy) / lsize), texture(base_tex, (layer_offset + t0 + dy) / bsize));
		float m4 = diff_mask(texture(TEXTURE, (t0 - dy) / lsize), texture(base_tex, (layer_offset + t0 - dy) / bsize));
		float edge = clamp(max(max(m1, m2), max(m3, m4)) - m, 0.0, 1.0);
		float dist = abs(layer_offset.x + t0.x - bsize.x * 0.5);
		float g = abs(center_gap);
		float keep = 1.0;
		if (center_gap > 0.0) {
			keep = smoothstep(g - 4.0, g + 3.0, dist);
		} else if (center_gap < 0.0) {
			keep = 1.0 - smoothstep(g - 4.0, g + 3.0, dist);
		}
		float pulse = 0.5 + 0.5 * sin(TIME * 5.0);
		if (ghost > 0.001) {
			float rows = mod(texel.y, 2.0) < 1.0 ? 1.0 : 0.55;
			float flick = 0.82 + 0.18 * sin(TIME * 21.0 + texel.y * 0.8);
			rgb = hot_color * (0.45 + 0.9 * lum);
			a = (m * 0.55 + edge * 0.8) * rows * flick * ghost;
		} else {
			float k = highlight * keep;
			rgb = mix(rgb, rgb * 1.3 + hot_color * (0.16 + 0.1 * pulse), m * k);
			rgb = mix(rgb, hot_color, edge * k * (0.65 + 0.35 * pulse));
		}
	}
	if (reveal < 1.5) {
		float y = UV.y;
		if (y > reveal) {
			vec4 p = texture(prev_tex, UV);
			rgb = p.rgb;
			a = p.a * has_prev;
		} else {
			float fresh = 1.0 - smoothstep(0.0, 0.2, reveal - y);
			float rows = mod(texel.y, 2.0) < 1.0 ? 1.0 : 0.6;
			rgb = mix(rgb, hot_color * (0.35 + lum), fresh * 0.75);
			a *= mix(1.0, rows, fresh);
		}
		float line = 1.0 - smoothstep(0.0, 3.0 * TEXTURE_PIXEL_SIZE.y, abs(y - reveal));
		rgb = mix(rgb, vec3(0.85, 1.0, 1.0), line);
		a = max(a, line * 0.9);
	}
	COLOR = vec4(rgb, a) * v_mod;
}
"""

static var _mods_script: GDScript = null
static var _mods_checked := false
static var _mods_methods := {}


## Drei Stufenmarken als schräge Felder (wie der Bedrohungsbalken des Briefings). Erreichte leuchten Cyan; ist der
## Knopf der Zeile gemeint (hot), blinkt die nächste.
class Pips extends Control:
	var level := 0:
		set(value):
			level = value
			queue_redraw()
	var hot := false:
		set(value):
			hot = value
			if is_inside_tree():
				set_process(value)
			queue_redraw()
	var _time := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(44.0, 11.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		set_process(hot)

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var n := Shop.MOD_MAX
		var gap := 3.0
		var slant := 3.0
		var w := (size.x - gap * float(n - 1)) / float(n)
		var h := size.y
		for i in n:
			var x := float(i) * (w + gap)
			var pts := PackedVector2Array([Vector2(x + slant, 0.0), Vector2(x + w, 0.0), Vector2(x + w - slant, h),
				Vector2(x, h)])
			var closed := pts.duplicate()
			closed.append(pts[0])
			if i < level:
				draw_colored_polygon(pts, Color(HoloStyle.COL_CYAN, 0.85))
				draw_polyline(closed, Color(HoloStyle.COL_CYAN_PALE, 0.9), 1.0, true)
			elif i == level and hot:
				var blink := 0.25 + 0.35 * (0.5 + 0.5 * sin(_time * 9.0))
				draw_colored_polygon(pts, Color(HoloStyle.COL_CYAN, blink))
				draw_polyline(closed, HoloStyle.COL_WHITE, 1.0, true)
			else:
				draw_colored_polygon(pts, Color(HoloStyle.COL_PANEL_FILL, 0.45))
				draw_polyline(closed, Color(HoloStyle.COL_PANEL_LINE, 0.6), 1.0, true)


## DER KÖRPER im Cryo-Tank: die ORIGINALBILDER (cryo_parts.gd) übereinander wie im Original-Labor – Hologramm-
## Grundkörper, darauf Brustkern, Beine, Arme und Schädel (HEAD) der jeweiligen Stufe, je Ebene ein TextureRect mit
## LAYER_SHADER. Vergrößert mit NEAREST, damit die Pixel scharf bleiben; nur wenn ein Bildpixel kleiner als ein
## Bildschirmpunkt wird (sehr kleines Fenster), glättet LINEAR – NEAREST ließe beim Verkleinern dünne Streben ausfallen.
## Herz und Augen haben im Original kein Bild: das Herz schlägt als warmrotes Leuchten in der Brust, sobald die BRUST
## eingebaut ist (lub-dub, je Stufe größer, heller, schneller), die Augen glimmen Cyan im Schädel, sobald der KOPF
## eingebaut ist (ab Stufe 3 mit Lichtstreif) – additiv in _fx. Seit 2026-10-12 vier Teile: chest, arms, head, legs.
## Das gemeinte Teil (hot) leuchtet Cyan mit Umriss, ein fehlendes zeigt als Geist seine Stufe 1 (Brust/Kopf gemeint:
## Herz bzw. Augen glimmen heller). Nach surge() MATERIALISIERT die neue Ebene (Abtastlinie von oben nach unten, darunter noch das alte
## Bild); wechselt mit der Brust der Rang von Armen und Beinen, folgen deren Ebenen kurz danach. Ein Abtaststreifen
## läuft über das Bild – das Labor „liest“ den Agenten. Seitlich stehen die Teile als BESCHRIFTUNG mit Führungslinie
## und drei Stufenpunkten (wie auf einem Scannerbild); auch sie lassen sich überfahren und anklicken.
class BodyView extends Control:
	signal part_hovered(part: String)
	signal part_clicked(part: String)

	const LAYERS: Array = CryoParts.LAYERS
	const SURGE_TIME := 0.9
	const MATERIALISE_TIME := 0.85
	const MATERIALISE_LAG := 0.25      # Sekunden, die Arme/Beine beim Rangwechsel (Brust-Ausbau) später folgen
	const HOT_FADE := 0.14
	const GHOST_FADE := 0.3
	const SCAN_PERIOD := 3.4
	## Beschriftungen: [Teil, Seite -1 links / 1 rechts, Höhe der Beschriftung als Anteil der Bildhöhe]. Zwei je Seite
	## (das Inventar ordnet seine Mod-Zeilen genauso: links CHEST, LEGS, rechts HEAD, ARMS): der Kopf rechts neben dem
	## Schädel, die Brust links, die Arme rechts, die Beine links.
	const CALLOUTS := [["head", 1, 0.03], ["chest", -1, 0.27], ["arms", 1, 0.5], ["legs", -1, 0.7]]
	const CALLOUT_SIZE := 9
	const CALLOUT_PAD := 4.0
	const CALLOUT_ROOM := 54.0         # Platz je Seite für die Beschriftungen, ehe das Bild schmaler wird
	const COL_HEART := Color(1.0, 0.3, 0.2)
	const COL_EYE := Color(0.35, 0.95, 1.0)

	static var _shader: Shader = null
	static var _glow_tex: GradientTexture2D = null
	static var _add_material: CanvasItemMaterial = null

	# Innere Zustände VOR levels/prefix/hot: deren Setter greifen darauf zu
	var _layers := {}                  # "base"/Teil -> TextureRect
	var _paths := {}                   # Ebene -> gezeigte Datei ("" = keine)
	var _offsets := {}                 # Ebene -> Lage im Grundkörper (Vector2i)
	var _hl := {}                      # Teil -> Hervorhebung 0..1, weich nachgeführt
	var _reveal := {}                  # Teil -> Fortschritt des Materialisierens (< 0 = wartet noch)
	var _pending := ""                 # surge() vor dem nächsten levels: materialisieren statt tauschen
	var _ghost: TextureRect = null
	var _ghost_path := ""
	var _ghost_offset := Vector2i.ZERO
	var _ghost_k := 0.0
	var _fx: Control = null            # additiv: Herz, Augen, Abtaststreifen
	var _marks: Control = null         # Beschriftungen
	var _surge := {}
	var _time := 0.0
	var _mouse_part := ""
	var _img := Rect2()                # Fläche des Grundkörpers in eigenen Koordinaten
	var _px := 1.0                     # eigene Punkte je Bildpixel

	var levels := {}:
		set(value):
			levels = value
			_apply_stack()
	## Bildsatz: "m" EuroCorp, "z" Kirche (CryoParts.prefix)
	var prefix := "m":
		set(value):
			if value != prefix:
				prefix = value
				_apply_stack()
	var hot := "":
		set(value):
			if value != hot:
				hot = value
				if _layers.has("arms"):
					_param("arms", "center_gap", _arms_gap())
				_apply_ghost()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_add_layer("base", false)
		for layer: String in LAYERS:
			_add_layer(layer, true)
		_ghost = _add_layer("ghost", true)
		_fx = _overlay("Glow", _draw_fx)
		_fx.material = _additive()
		_marks = _overlay("Marks", _draw_marks)
		resized.connect(_layout)
		mouse_exited.connect(func() -> void:
			if _mouse_part != "":
				_mouse_part = ""
				mouse_default_cursor_shape = Control.CURSOR_ARROW
				part_hovered.emit(""))
		_apply_stack()

	func _add_layer(layer: String, shaded: bool) -> TextureRect:
		var rect := TextureRect.new()
		rect.name = "Layer_" + layer
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.visible = false
		if shaded:
			var mat := ShaderMaterial.new()
			mat.shader = _layer_shader()
			rect.material = mat
		add_child(rect)
		if layer != "ghost":
			_layers[layer] = rect
		return rect

	func _overlay(node_name: String, painter: Callable) -> Control:
		var layer := Control.new()
		layer.name = node_name
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Schrift und Schein glatt – NEAREST gilt nur den Bildern
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		layer.draw.connect(painter)
		add_child(layer)
		return layer

	static func _layer_shader() -> Shader:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = LAYER_SHADER
		return _shader

	static func _additive() -> CanvasItemMaterial:
		if _add_material == null:
			_add_material = CanvasItemMaterial.new()
			_add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		return _add_material

	## Weicher runder Schein (Mitte voll, Rand 0) – Herz und Augen, in jeder Größe und Farbe (Modulate)
	static func _glow_texture() -> GradientTexture2D:
		if _glow_tex == null:
			var gradient := Gradient.new()
			gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
			gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
			_glow_tex = GradientTexture2D.new()
			_glow_tex.gradient = gradient
			_glow_tex.width = 64
			_glow_tex.height = 64
			_glow_tex.fill = GradientTexture2D.FILL_RADIAL
			_glow_tex.fill_from = Vector2(0.5, 0.5)
			_glow_tex.fill_to = Vector2(1.0, 0.5)
		return _glow_tex

	## Teil frisch eingebaut: Bildteile materialisieren beim nächsten levels (das Labor setzt es gleich danach in
	## _refresh_state); mit der Brust flammt das Herz auf, mit dem Kopf die Augen
	func surge(part: String) -> void:
		_surge[part] = 1.0
		_pending = part

	## Das Armbild trägt den Oberkörper mit (Rang = Brust-Stufe) und deckt die Brust-Ebene dort zu: Arme heben nur die
	## Seiten hervor, die Brust zusätzlich die Mitte des Armbilds (negativer Wert im Shader = nur die Mitte).
	func _arms_gap() -> float:
		return -CryoParts.ARMS_CENTER_GAP if hot == "chest" else CryoParts.ARMS_CENTER_GAP

	func _param(layer: String, key: String, value: Variant) -> void:
		var rect: TextureRect = _layers[layer]
		(rect.material as ShaderMaterial).set_shader_parameter(key, value)

	## Ebenen nach prefix + levels setzen. Nur geänderte Dateien werden getauscht; steht ein surge() an, materialisieren
	## sie, statt zu springen (Profil- oder Fraktionswechsel tauschen sofort).
	func _apply_stack() -> void:
		var base: TextureRect = _layers.get("base")
		if base == null:
			return
		var base_path := CryoParts.base_path(prefix)
		var base_changed := base_path != str(_paths.get("base", ""))
		if base_changed:
			_paths["base"] = base_path
			_offsets["base"] = Vector2i.ZERO
			base.texture = CryoParts.texture(base_path)
			base.visible = base.texture != null
		var animate := _pending != "" and is_visible_in_tree()
		for layer: String in LAYERS:
			var path := CryoParts.layer_path(prefix, layer, levels)
			if path == str(_paths.get(layer, "")) and not base_changed:
				continue
			var rect: TextureRect = _layers[layer]
			var mat := rect.material as ShaderMaterial
			var old_tex: Texture2D = rect.texture if rect.visible else null
			var tex := CryoParts.texture(path)
			_paths[layer] = path
			_offsets[layer] = CryoParts.layer_offset(prefix, layer, levels)
			rect.texture = tex
			rect.visible = tex != null
			mat.set_shader_parameter("base_tex", base.texture)
			mat.set_shader_parameter("layer_offset", Vector2(_offsets[layer]))
			mat.set_shader_parameter("center_gap", _arms_gap() if layer == "arms" else 0.0)
			if animate and tex != null and not base_changed:
				var start := 0.0 if layer == _pending else -MATERIALISE_LAG / MATERIALISE_TIME
				_reveal[layer] = start
				mat.set_shader_parameter("prev_tex", old_tex)
				mat.set_shader_parameter("has_prev", 1.0 if old_tex != null else 0.0)
				mat.set_shader_parameter("reveal", start)
			else:
				_end_reveal(layer)
		_pending = ""
		_apply_ghost()
		_layout()

	func _end_reveal(layer: String) -> void:
		_reveal.erase(layer)
		_param(layer, "reveal", 2.0)
		_param(layer, "has_prev", 0.0)
		_param(layer, "prev_tex", null)

	## Fehlendes Bildteil unter Maus/Fokus: seine Stufe 1 als Geist – zeigt, was der Knopf einbauen würde
	func _apply_ghost() -> void:
		if _ghost == null:
			return
		var path := ""
		if LAYERS.has(hot) and CryoParts.level_of(hot, levels) == 0:
			path = CryoParts.part_path(prefix, hot, 1, CryoParts.level_of("chest", levels))
		if path == _ghost_path:
			return
		_ghost_path = path
		_ghost_k = 0.0
		var tex := CryoParts.texture(path)
		_ghost.texture = tex
		_ghost.visible = tex != null
		if tex == null:
			return
		_ghost_offset = CryoParts.part_offset(prefix, hot, 1)
		var mat := _ghost.material as ShaderMaterial
		mat.set_shader_parameter("base_tex", (_layers["base"] as TextureRect).texture)
		mat.set_shader_parameter("layer_offset", Vector2(_ghost_offset))
		mat.set_shader_parameter("ghost", 0.0)
		_place(_ghost, _ghost_offset)

	## Bildfläche einpassen: Höhe füllt die Fläche, seitlich bleibt Platz für die Beschriftungen. Linke obere Ecke auf
	## ganze Punkte – alle Ebenen liegen auf demselben Pixelraster, NEAREST bleibt ohne Nähte.
	func _layout() -> void:
		var img := Vector2(CryoParts.SIZE)
		var room := maxf(size.x - 2.0 * CALLOUT_ROOM, size.x * 0.42)
		_px = maxf(minf(maxf(size.y - 4.0, 1.0) / img.y, room / img.x), 0.05)
		var w := img.x * _px
		var h := img.y * _px
		_img = Rect2(Vector2(roundf((size.x - w) * 0.5), roundf((size.y - h) * 0.5)), Vector2(w, h))
		for layer: String in _layers:
			_place(_layers[layer], _offsets.get(layer, Vector2i.ZERO))
		if _ghost_path != "":
			_place(_ghost, _ghost_offset)
		_update_filter()
		queue_redraw()
		if _fx != null:
			_fx.queue_redraw()
			_marks.queue_redraw()

	func _place(rect: TextureRect, offset: Vector2i) -> void:
		if rect.texture == null:
			return
		rect.position = _img.position + Vector2(offset) * _px
		rect.size = rect.texture.get_size() * _px

	## NEAREST, solange ein Bildpixel mindestens einen Bildschirmpunkt deckt (Bühnen-Streckung eingerechnet), sonst LINEAR
	func _update_filter() -> void:
		if not is_inside_tree():
			return
		var screen := get_global_transform_with_canvas().get_scale().x * get_viewport().get_final_transform().get_scale().x
		var want: CanvasItem.TextureFilter = CanvasItem.TEXTURE_FILTER_NEAREST if _px * screen >= 0.99 \
			else CanvasItem.TEXTURE_FILTER_LINEAR
		if texture_filter != want:
			texture_filter = want

	func _process(delta: float) -> void:
		_time += delta
		for part: Variant in _surge.keys():
			var left := float(_surge[part]) - delta / SURGE_TIME
			if left <= 0.0:
				_surge.erase(part)
			else:
				_surge[part] = left
		for layer: Variant in _reveal.keys():
			var r := float(_reveal[layer]) + delta / MATERIALISE_TIME
			if r >= 1.06:
				_end_reveal(str(layer))
			else:
				_reveal[layer] = r
				_param(str(layer), "reveal", r)
		var chest_hot := hot == "chest" and str(_paths.get("chest", "")) != ""
		for layer: String in LAYERS:
			var lit := layer == hot or (layer == "arms" and chest_hot)
			var target := 1.0 if lit and str(_paths.get(layer, "")) != "" else 0.0
			var current := float(_hl.get(layer, 0.0))
			if current != target:
				current = move_toward(current, target, delta / HOT_FADE)
				_hl[layer] = current
				_param(layer, "highlight", current)
		if _ghost_path != "" and _ghost_k < 1.0:
			_ghost_k = minf(_ghost_k + delta / GHOST_FADE, 1.0)
			(_ghost.material as ShaderMaterial).set_shader_parameter("ghost", _ghost_k)
		_update_filter()
		if is_visible_in_tree():
			_fx.queue_redraw()
			_marks.queue_redraw()

	func _to_view(p: Vector2) -> Vector2:
		return _img.position + p * _px

	## Rahmen mit Eckwinkeln knapp außerhalb des Bilds (unter den Ebenen gezeichnet)
	func _draw() -> void:
		if _img.size.x < 4.0:
			return
		var frame := _img.grow(2.0)
		draw_rect(frame, Color(HoloStyle.COL_PANEL_LINE, 0.3), false, 1.0)
		var col := Color(HoloStyle.COL_CYAN_PALE, 0.75)
		var arm := minf(10.0, frame.size.x * 0.2)
		var mid := frame.get_center()
		for corner: Vector2 in [frame.position, Vector2(frame.end.x, frame.position.y), frame.end,
				Vector2(frame.position.x, frame.end.y)]:
			var sx := 1.0 if corner.x < mid.x else -1.0
			var sy := 1.0 if corner.y < mid.y else -1.0
			draw_line(corner, corner + Vector2(arm * sx, 0.0), col, 1.5)
			draw_line(corner, corner + Vector2(0.0, arm * sy), col, 1.5)

	func _draw_fx() -> void:
		if _img.size.x < 4.0:
			return
		_draw_heart()
		_draw_eyes()
		# Abtaststreifen über das Bild
		var k := fmod(_time / SCAN_PERIOD, 1.0)
		var y := _img.position.y + k * _img.size.y
		var band := Rect2(_img.position.x, y - 6.0, _img.size.x, 12.0).intersection(_img)
		if band.has_area():
			_fx.draw_rect(band, Color(HoloStyle.COL_CYAN, 0.035))
		_fx.draw_line(Vector2(_img.position.x, y), Vector2(_img.end.x, y), Color(HoloStyle.COL_CYAN, 0.14), 1.0)

	func _glow(center: Vector2, radius: Vector2, color: Color) -> void:
		_fx.draw_texture_rect(_glow_texture(), Rect2(center - radius, radius * 2.0), false, color)

	## Herzschlag: zwei Schläge (lub-dub) je Takt, 0..~1
	static func _beat(t: float) -> float:
		var p := fmod(t, 1.0)
		return exp(-pow((p - 0.1) / 0.06, 2.0)) + 0.65 * exp(-pow((p - 0.3) / 0.07, 2.0))

	## Das Herz gehört zur BRUST (CryoParts.HEART_PART): schlägt erst mit Brust-Stufe 1
	func _draw_heart() -> void:
		var level := CryoParts.level_of(CryoParts.HEART_PART, levels)
		var surge_k := float(_surge.get(CryoParts.HEART_PART, 0.0))
		if level <= 0 and surge_k <= 0.0:
			return
		var lv := float(level)
		var beat := _beat(_time * (0.85 + 0.15 * lv))
		var hot_k := 0.3 if hot == CryoParts.HEART_PART else 0.0
		var strength := (0.2 + 0.18 * lv) * (0.5 + 0.5 * beat) + hot_k + 0.9 * surge_k
		var r := (4.0 + 2.2 * lv) * _px * (1.0 + 0.2 * beat + 1.4 * surge_k)
		var c := _to_view(CryoParts.HEART)
		_glow(c, Vector2(r, r) * 2.6, Color(COL_HEART, strength * 0.45))
		_glow(c, Vector2(r, r), Color(COL_HEART.lerp(Color(1.0, 0.75, 0.55), 0.35), strength))
		_glow(c, Vector2(r, r) * 0.4, Color(1.0, 0.85, 0.7, minf(strength, 1.0) * 0.8))

	## Die Augen gehören zum KOPF (CryoParts.EYES_PART): glimmen erst mit Kopf-Stufe 1
	func _draw_eyes() -> void:
		var level := CryoParts.level_of(CryoParts.EYES_PART, levels)
		var surge_k := float(_surge.get(CryoParts.EYES_PART, 0.0))
		if level <= 0 and surge_k <= 0.0:
			return
		var lv := float(level)
		# alle paar Sekunden ein kurzes Aufglimmen – die Augen „tasten ab“
		var glance := pow(maxf(sin(_time * 1.3 + 0.6), 0.0), 16.0)
		var flick := 0.9 + 0.1 * sin(_time * 19.0)
		var strength := (0.3 + 0.2 * lv) * flick + 0.35 * glance + (0.3 if hot == CryoParts.EYES_PART else 0.0) \
			+ surge_k
		var r := (1.3 + 0.6 * lv) * _px * (1.0 + 1.5 * surge_k)
		for p: Vector2 in CryoParts.EYES:
			var c := _to_view(p)
			_glow(c, Vector2(r, r) * 3.2, Color(COL_EYE, strength * 0.3))
			_glow(c, Vector2(r, r), Color(COL_EYE.lerp(Color.WHITE, 0.45), strength))
			if level >= 3 or surge_k > 0.0:
				_glow(c, Vector2(r * 5.5, r * 0.5), Color(COL_EYE, strength * 0.35))

	## Beschriftungen. (Die Ringe um Herz und Augen sind seit 2026-10-12 weg: beide sind keine eigenen Teile mehr – Brust
	## und Kopf haben ein Bild, das selbst aufleuchtet bzw. als Geist erscheint.)
	func _draw_marks() -> void:
		if _img.size.x < 4.0:
			return
		_draw_callouts()

	## Beschriftungen links/rechts: Name, darunter drei Stufenpunkte, Führungslinie (waagerecht, dann schräg zum Teil)
	func _draw_callouts() -> void:
		var font := HoloStyle.font("tracked")
		var ascent := font.get_ascent(CALLOUT_SIZE)
		for entry: Array in CALLOUTS:
			var part := str(entry[0])
			var side := int(entry[1])
			var level := CryoParts.level_of(part, levels)
			var rect := _callout_rect(part, side, float(entry[2]))
			var col := Color(HoloStyle.COL_PANEL_LINE, 0.85)
			if level > 0:
				col = Color(HoloStyle.COL_CYAN_PALE, 0.95)
			if part == hot:
				col = HoloStyle.COL_WHITE
			var anchor_px: Vector2 = CryoParts.ANCHORS.get(part, Vector2.ZERO)
			var anchor := _to_view(anchor_px)
			var line_y := rect.position.y + ascent * 0.55
			var edge_x := rect.end.x + 3.0 if side < 0 else rect.position.x - 3.0
			var elbow_x := anchor.x + float(side) * 12.0
			elbow_x = maxf(elbow_x, edge_x) if side < 0 else minf(elbow_x, edge_x)
			_marks.draw_polyline(PackedVector2Array([Vector2(edge_x, line_y), Vector2(elbow_x, line_y), anchor]),
				Color(col, 0.5 if part != hot else 0.9), 1.0, true)
			_marks.draw_circle(anchor, 1.8, col)
			_marks.draw_string(font, Vector2(rect.position.x, rect.position.y + ascent), str(PART_TITLES.get(part, part)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, CALLOUT_SIZE, col)
			var dot_y := rect.position.y + font.get_height(CALLOUT_SIZE) + 1.0
			for i in Shop.MOD_MAX:
				var dot_x := rect.position.x + float(i) * 6.0 if side < 0 else rect.end.x - float(Shop.MOD_MAX - i) * 6.0 + 2.0
				var dot := Rect2(dot_x, dot_y, 4.0, 4.0)
				if i < level:
					_marks.draw_rect(dot, Color(HoloStyle.COL_CYAN, 0.95))
				else:
					_marks.draw_rect(dot, Color(HoloStyle.COL_PANEL_LINE, 0.5), false, 1.0)

	## Lage einer Beschriftung in Flächenkoordinaten (Name + Stufenpunkte) – Zeichnen und Trefferprüfung nutzen dieselbe
	func _callout_rect(part: String, side: int, label_y: float) -> Rect2:
		var font := HoloStyle.font("tracked")
		var w := font.get_string_size(str(PART_TITLES.get(part, part)), HORIZONTAL_ALIGNMENT_LEFT, -1, CALLOUT_SIZE).x
		var hgt := font.get_height(CALLOUT_SIZE) + 6.0
		var y := _img.position.y + label_y * _img.size.y
		var x := CALLOUT_PAD if side < 0 else size.x - CALLOUT_PAD - w
		return Rect2(x, y, w, hgt)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var part := _part_at((event as InputEventMouseMotion).position)
			if part != _mouse_part:
				_mouse_part = part
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if part != "" else Control.CURSOR_ARROW
				part_hovered.emit(part)
		elif event is InputEventMouseButton:
			var button := event as InputEventMouseButton
			if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
				var part := _part_at(button.position)
				if part != "":
					accept_event()
					part_clicked.emit(part)

	## Für Einbauten, die die Maus selbst führen (das Inventar weapon_picker.gd zeichnet von Hand und trifft in seinem
	## eigenen _gui_input; dort steht dieser Körper auf MOUSE_FILTER_IGNORE): das Teil unter pos in eigenen Koordinaten,
	## "" = keins. Dieselbe Prüfung wie bei Maus und Klick hier.
	func part_at(pos: Vector2) -> String:
		return _part_at(pos)

	## Beschriftung oder Körperstelle unter dem Punkt (Trefferflächen in Bildpixeln: CryoParts.HIT)
	func _part_at(pos: Vector2) -> String:
		for entry: Array in CALLOUTS:
			if _callout_rect(str(entry[0]), int(entry[1]), float(entry[2])).grow(3.0).has_point(pos):
				return str(entry[0])
		if _px <= 0.0 or not _img.has_point(pos):
			return ""
		var p := (pos - _img.position) / _px
		for entry: Array in CryoParts.HIT:
			if (entry[1] as Rect2).has_point(p):
				return str(entry[0])
		return ""


var _stage: Control = null
var _own_stage := false
var _built := false
var _closing := false
var _entered_once := false
var _greeted := false
var _profile: Dictionary = {}
var _credits_shown := 0
var _credit_tween: Tween
var _flash_left := 0.0
var _hot_key := ""                 # "slot:part" unter Maus/Fokus
var _quiet := false                # Fokus ohne Auskunft (erster Fokus beim Öffnen)

var _page: Control
var _clock_gap: Control
var _header_kicker: HoloLabel
var _header_user: HoloLabel
var _header_credits: HoloLabel
var _bodies := {}                  # Platz -> BodyView
var _totals := {}                  # Platz -> HoloLabel ("MODS 7 / 18")
var _buttons := {}                 # "slot:part" -> HoloButton
var _pips := {}                    # "slot:part" -> Pips
var _effects := {}                 # "slot:part" -> HoloLabel
var _info_top: HoloLabel
var _info: HoloLabel
var _installed: HoloLabel
var _invested: HoloLabel


func _init() -> void:
	name = "CyberLab"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Seite bauen. stage = die Holo-Bühne des Menüs (Uhr, Fraktion, Licht); null = eine eigene anlegen. Ein zweiter Aufruf
## liest nur das Profil neu.
func setup(stage: Control = null) -> void:
	if _built:
		refresh()
		return
	_built = true
	_profile = Profiles.active()
	if stage == null:
		_stage = HoloStage.new()
		_own_stage = true
		add_child(_stage)
		_page = Control.new()
		_page.name = "CyberLabPage"
		_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_stage = stage
		_page = self
	# Fraktion der Bühne bestimmt den Bildsatz der Körper (Kirche = z) – wechselt sie, wechseln Körper und Kopfzeile mit
	if _stage.has_signal("faction_changed"):
		_stage.connect("faction_changed", _on_faction_changed)
	_build(_page)
	_refresh_state(false)
	_show_idle_info()
	if _own_stage:
		_stage.call("show_page", _page)


func _ready() -> void:
	if not _built:
		# Ohne setup eingehängt: in einer Bühne deren Licht und Uhr nutzen, sonst eine eigene (HoloStage.find fiele
		# sonst auf irgendeine Bühne im Baum zurück – die Seite stünde dann ohne Hintergrund daneben)
		var found := HoloStage.find(self)
		setup(found if found != null and found.is_ancestor_of(self) else null)
	if not _greeted:
		_greeted = true
		HoloSounds.play(HoloSounds.CYRO_INIT)
	_focus_first.call_deferred()


func _enter_tree() -> void:
	# Wieder eingehängt (das Menü hat die Seite aufbewahrt): Profil kann sich geändert haben, BACK wieder zulassen
	if _entered_once and _built:
		_closing = false
		refresh()
		HoloSounds.play(HoloSounds.CYRO_INIT)
	_entered_once = true


func refresh() -> void:
	if not _built:
		return
	_closing = false   # die Seite steht wieder (das Menü hat sie aufbewahrt und zeigt sie erneut)
	_profile = Profiles.active()
	_on_faction_changed("")
	_refresh_state(false)


## Fraktion der Bühne (gewechselt oder neu gelesen): Kopfzeile und Bildsatz der Körper
func _on_faction_changed(_key: String) -> void:
	if _header_kicker != null:
		_header_kicker.text = _kicker()
	var p := CryoParts.prefix(_faction_key())
	for slot: int in _bodies:
		(_bodies[slot] as BodyView).prefix = p


## Wirkung einer Stufe als eine Zeile in Großbuchstaben ("RUN SPEED +10 %", Stufe 0 "NO UPGRADE"). Quelle:
## AgentMods.describe, sonst FALLBACK (Platzhalter {grid} = Raster der Brust-Stufe).
static func part_effect(part: String, level: int) -> String:
	var api := _agent_mods()
	if api != null and _mods_methods.has("describe"):
		var text := str(api.call("describe", part, level)).strip_edges()
		if text != "":
			return text.to_upper()
	if level <= 0:
		return "NO UPGRADE"
	var lines: Array = FALLBACK.get(part, [])
	if lines.is_empty():
		return ""
	var lv := mini(level, lines.size())
	var grid := Inventory.grid_for(lv)
	return str(lines[lv - 1]).replace("{grid}", "%dx%d" % [grid.x, grid.y])


## Ein erklärender Satz zum Körperteil (Satzschreibung): AgentMods.hint, sonst FALLBACK_HINTS
static func part_hint(part: String) -> String:
	var api := _agent_mods()
	if api != null and _mods_methods.has("hint"):
		var text := str(api.call("hint", part)).strip_edges()
		if text != "":
			return text
	return str(FALLBACK_HINTS.get(part, ""))


## agent_mods.gd einmal je Prozess holen; null = fehlt oder lässt sich nicht übersetzen (dann FALLBACK)
static func _agent_mods() -> GDScript:
	if _mods_checked:
		return _mods_script
	_mods_checked = true
	if not ResourceLoader.exists(AGENT_MODS_PATH):
		return null
	var script := load(AGENT_MODS_PATH) as GDScript
	if script == null or not script.can_instantiate():
		return null
	for method: Dictionary in script.get_script_method_list():
		_mods_methods[str(method.get("name", ""))] = true
	_mods_script = script
	return script


# ==============================================================================
#  AUFBAU
# ==============================================================================

func _build(root: Control) -> void:
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(MARGIN_X))
	margin.add_theme_constant_override("margin_right", int(MARGIN_X))
	margin.add_theme_constant_override("margin_top", int(MARGIN_TOP))
	margin.add_theme_constant_override("margin_bottom", int(MARGIN_BOTTOM))
	root.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", int(GAP))
	margin.add_child(column)
	column.add_child(_build_header())
	var cards := HBoxContainer.new()
	cards.name = "Cards"
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", int(CARD_GAP))
	column.add_child(cards)
	for slot in Profiles.SLOTS:
		cards.add_child(_build_card(slot))
	column.add_child(_build_footer())


## Kopf rechts neben der Uhr der Bühne: Abteilung + CYBER LAB links, Nutzer + Guthaben rechts
func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	_clock_gap = Control.new()
	_clock_gap.name = "ClockGap"
	_clock_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_gap.custom_minimum_size = Vector2(_clock_width(), 0.0)
	row.add_child(_clock_gap)
	var box := HoloBox.new(16.0, 8.0)
	box.name = "Header"
	box.chamfer = true
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 16)
	box.add_child(line)
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 0)
	line.add_child(left)
	_header_kicker = HoloLabel.new(_kicker(), 11, HoloStyle.COL_CYAN, "tracked")
	left.add_child(_header_kicker)
	left.add_child(HoloLabel.new("CYBER LAB", 24, HoloStyle.COL_WHITE, "title"))
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 0)
	line.add_child(right)
	_header_user = HoloLabel.new("", 11, HoloStyle.COL_CYAN_PALE, "tracked")
	_header_user.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_header_user)
	_header_credits = HoloLabel.new("", 22, HoloStyle.COL_GOLD, "title")
	_header_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_header_credits)
	return row


## Karte eines Agenten: Kennung, Körper, je Körperteil eine Zeile (Shop.PARTS – seit 2026-10-12 vier)
func _build_card(slot: int) -> Control:
	var card := HoloBox.new(10.0, 8.0)
	card.name = "Agent%d" % (slot + 1)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 6)
	column.add_child(head)
	var tag := HoloLabel.new("AGENT", 10, HoloStyle.COL_TEXT_DIM, "tracked")
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tag)
	head.add_child(HoloLabel.new(Names.agent_id(slot + 1), 18, HoloStyle.COL_CYAN, "title"))
	var push := Control.new()
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(push)
	var total := HoloLabel.new("", 10, HoloStyle.COL_TEXT_DIM, "tracked")
	total.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(total)
	_totals[slot] = total
	var body := BodyView.new()
	body.name = "Body"
	body.prefix = CryoParts.prefix(_faction_key())
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(0.0, BODY_MIN_H)
	body.part_hovered.connect(_on_body_hover.bind(slot))
	body.part_clicked.connect(_on_body_click.bind(slot))
	column.add_child(body)
	_bodies[slot] = body
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	column.add_child(rows)
	for part: String in Shop.PARTS:
		rows.add_child(_build_row(slot, part))
	return card


## Zeile eines Körperteils: Name, Stufenmarken, UPGRADE-Knopf; darunter die Wirkung der jetzigen Stufe
func _build_row(slot: int, part: String) -> Control:
	var key := _key(slot, part)
	var row := VBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)
	row.add_child(line)
	var title := HoloLabel.new(str(PART_TITLES.get(part, part.to_upper())), 12, HoloStyle.COL_WHITE, "bold")
	title.custom_minimum_size = Vector2(PART_W, 0.0)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(title)
	var pips := Pips.new()
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(pips)
	var push := Control.new()
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(push)
	var button := HoloButton.new("UPGRADE", 10)
	button.name = "Upgrade_" + key.replace(":", "_")
	button.font_kind = "bold"
	button.press_sound = ""   # Einbau/Ablehnung spielen ihren eigenen Ton (cyro_in / weapon_sell)
	button.custom_minimum_size = Vector2(UPGRADE_W, 24.0)
	button.pressed.connect(_upgrade.bind(slot, part))
	button.gui_input.connect(_on_upgrade_input.bind(slot, part))
	button.mouse_entered.connect(_hover.bind(slot, part))
	button.focus_entered.connect(_hover.bind(slot, part))
	button.mouse_exited.connect(_unhover.bind(slot, part))
	button.focus_exited.connect(_unhover.bind(slot, part))
	line.add_child(button)
	var effect := HoloLabel.new("", 10, HoloStyle.COL_TEXT_DIM, "body")
	effect.clip_text = true
	row.add_child(effect)
	_buttons[key] = button
	_pips[key] = pips
	_effects[key] = effect
	return row


## Fußzeile: BACK, zwei Zeilen Auskunft (Teil unter Maus/Fokus bzw. Meldungen), rechts die Bilanz
func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	var back_button := HoloButton.new("◀  BACK", 14)
	back_button.name = "Back"
	back_button.press_sound = ""   # _go_back spielt cyro_out – auch für Esc
	back_button.custom_minimum_size = Vector2(140.0, 32.0)
	back_button.pressed.connect(_go_back)
	row.add_child(back_button)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	row.add_child(info)
	# Auskunft tippt bei jedem Wechsel neu ein (Projektor-Look), aber zügig: sie folgt der Maus
	_info_top = HoloLabel.new("", 10, HoloStyle.COL_CYAN, "tracked")
	_info_top.clip_text = true
	_info_top.chars_per_second = INFO_RATE
	info.add_child(_info_top)
	_info = HoloLabel.new("", 12, HoloStyle.COL_TEXT, "bold")
	_info.clip_text = true
	_info.chars_per_second = INFO_RATE
	info.add_child(_info)
	var tally := VBoxContainer.new()
	tally.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tally.alignment = BoxContainer.ALIGNMENT_CENTER
	tally.add_theme_constant_override("separation", 0)
	row.add_child(tally)
	_installed = HoloLabel.new("", 10, HoloStyle.COL_TEXT_DIM, "tracked")
	_installed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tally.add_child(_installed)
	_invested = HoloLabel.new("", 10, Color(HoloStyle.COL_GOLD, 0.85), "tracked")
	_invested.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tally.add_child(_invested)
	return row


static func _key(slot: int, part: String) -> String:
	return "%d:%s" % [slot, part]


# ==============================================================================
#  ZUSTAND
# ==============================================================================

func _credits() -> int:
	return int(_profile.get("credits", 0)) if not _profile.is_empty() else 0


func _level(slot: int, part: String) -> int:
	return Profiles.mod_level(_profile, slot, part) if not _profile.is_empty() else 0


## Fraktion der Bühne ("eurocorp" ohne Bühne oder ohne Angabe)
func _faction_key() -> String:
	var faction: Variant = _stage.get("faction") if _stage != null and is_instance_valid(_stage) else null
	return faction if faction is String else PlayerFaction.DEFAULT


func _kicker() -> String:
	return "%s  ·  CYBERNETICS DIVISION" % PlayerFaction.display(_faction_key())


func _refresh_state(animate_credits: bool) -> void:
	if _profile.is_empty():
		_header_user.text = "NO USER SELECTED"
		_header_credits.text = "---- CR"
		_credits_shown = 0
	else:
		_header_user.text = "USER  " + str(_profile.get("display", ""))
		_roll_credits(_credits(), animate_credits)
	var all_levels := 0
	var invested := 0
	for slot in Profiles.SLOTS:
		var levels := {}
		var sum := 0
		for part: String in Shop.PARTS:
			var level := _level(slot, part)
			levels[part] = level
			sum += level
			for step in range(1, level + 1):
				invested += maxi(Shop.mod_cost(step), 0)
			_style_row(slot, part, level)
		(_bodies[slot] as BodyView).levels = levels
		(_totals[slot] as HoloLabel).text = "MODS  %d / %d" % [sum, Shop.PARTS.size() * Shop.MOD_MAX]
		all_levels += sum
	_installed.text = "INSTALLED  %d / %d" % [all_levels, Profiles.SLOTS * Shop.PARTS.size() * Shop.MOD_MAX]
	_invested.text = "INVESTED  " + Kit.credits_text(invested)


func _style_row(slot: int, part: String, level: int) -> void:
	var key := _key(slot, part)
	var button: HoloButton = _buttons[key]
	(_pips[key] as Pips).level = level
	var effect: HoloLabel = _effects[key]
	effect.text = part_effect(part, level)
	effect.color = HoloStyle.COL_CYAN_PALE if level > 0 else HoloStyle.COL_TEXT_DIM
	if _profile.is_empty():
		button.text = "UPGRADE"
		button.disabled = true
	elif level >= Shop.MOD_MAX:
		button.text = "MAXED"
		button.disabled = true
	else:
		var cost := Shop.mod_cost(level + 1)
		button.text = "UPGRADE  " + Kit.credits_text(cost)
		# Dieselbe Prüfung wie beim Buchen: Guthaben UND Brust-Pflicht (INSTALL A CHEST FIRST)
		button.disabled = Profiles.mod_problem(_profile, slot, part) != ""


func _roll_credits(target: int, animate: bool) -> void:
	if _credit_tween != null and _credit_tween.is_valid():
		_credit_tween.kill()
	if not animate or not is_inside_tree() or target == _credits_shown:
		_show_credit_value(float(target))
		return
	_credit_tween = create_tween()
	_credit_tween.tween_method(_show_credit_value, float(_credits_shown), float(target), CREDIT_ROLL) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _show_credit_value(value: float) -> void:
	_credits_shown = roundi(value)
	_header_credits.text = Kit.credits_text(_credits_shown)


# ==============================================================================
#  AUSKUNFT (Fußzeile)
# ==============================================================================

func _hover(slot: int, part: String) -> void:
	_hot_key = _key(slot, part)
	for other: int in _bodies:
		(_bodies[other] as BodyView).hot = part if other == slot else ""
	for key: String in _pips:
		(_pips[key] as Pips).hot = key == _hot_key and not _profile.is_empty() and _level(slot, part) < Shop.MOD_MAX
	if _flash_left <= 0.0 and not _quiet:
		_show_part_info(slot, part)


func _unhover(slot: int, part: String) -> void:
	if _hot_key != _key(slot, part):
		return
	_hot_key = ""
	# Hat noch ein Knopf des Labors den Fokus (Maus verließ ihn nur), zeigt die Auskunft dessen Teil
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for key: String in _buttons:
		if _buttons[key] == focus:
			var bits := key.split(":")
			_hover(int(bits[0]), bits[1])
			return
	for other: int in _bodies:
		(_bodies[other] as BodyView).hot = ""
	for key: String in _pips:
		(_pips[key] as Pips).hot = false
	if _flash_left <= 0.0:
		_show_idle_info()


func _on_body_hover(part: String, slot: int) -> void:
	if part == "":
		var key := _hot_key
		if key.begins_with("%d:" % slot):
			_unhover(slot, key.get_slice(":", 1))
		return
	_hover(slot, part)


func _on_body_click(part: String, slot: int) -> void:
	var key := _key(slot, part)
	if _buttons.has(key):
		(_buttons[key] as HoloButton).grab_focus()


func _show_part_info(slot: int, part: String) -> void:
	var level := _level(slot, part)
	var top := "AGENT %s  ·  %s  ·  %s" % [Names.agent_id(slot + 1), PART_TITLES.get(part, part.to_upper()),
		part_hint(part)]
	if level >= Shop.MOD_MAX:
		_put_info(top, "LEVEL %d  (MAXIMUM)   %s" % [level, part_effect(part, level)], HoloStyle.COL_CYAN_PALE)
		return
	var cost := Shop.mod_cost(level + 1)
	var color := HoloStyle.COL_TEXT
	var line := "LEVEL %d → %d   %s   ·   %s" % [level, level + 1, part_effect(part, level + 1), Kit.credits_text(cost)]
	if _profile.is_empty():
		line += "   ·   NO USER"
	elif _credits() < cost:
		color = Color(HoloStyle.COL_RED, 0.95)
		line += "   ·   %s SHORT" % Kit.credits_text(cost - _credits())
	_put_info(top, line, color)


func _show_idle_info() -> void:
	if _profile.is_empty():
		_put_info("NO USER SELECTED", "CHOOSE A USER IN THE MAIN MENU TO INSTALL IMPLANTS", HoloStyle.COL_TEXT_DIM)
		return
	_put_info("", "", HoloStyle.COL_TEXT)


## Auskunft setzen: neu eintippen nur, was sich geändert hat (Maus und Fokus melden dasselbe Teil oft doppelt)
func _put_info(top: String, text: String, color: Color) -> void:
	_info_top.color = HoloStyle.COL_CYAN
	if _info_top.text != top:
		_info_top.set_text(top, true)
	_info.color = color
	if _info.text != text:
		_info.set_text(text, true)


func _flash(top: String, text: String, color: Color) -> void:
	_info_top.color = HoloStyle.COL_CYAN
	_info_top.set_text(top, true)
	_info.color = color
	_info.set_text(text, true)
	_flash_left = FLASH_TIME


# ==============================================================================
#  AUSBAU
# ==============================================================================

func _upgrade(slot: int, part: String) -> void:
	if _closing:
		return
	var why := Profiles.ERR_NO_USER if _profile.is_empty() else Profiles.buy_mod(_profile, slot, part)
	if why != "":
		_refuse(why, slot, part)
		return
	HoloSounds.play(HoloSounds.CYRO_IN)
	var level := _level(slot, part)
	(_bodies[slot] as BodyView).surge(part)
	_refresh_state(true)
	_flash("AGENT %s  ·  %s" % [Names.agent_id(slot + 1), part_hint(part)],
		"%s UPGRADED TO LEVEL %d   %s   ·   %s" % [PART_TITLES.get(part, part.to_upper()), level,
		Kit.credits_text(-Shop.mod_cost(level)), part_effect(part, level)], HoloStyle.COL_GREEN)
	upgraded.emit(slot, part, level)
	credits_changed.emit(_credits())


## Ablehnung: weapon_sell.wav, Grund in der Fußzeile, Guthaben blinkt rot
func _refuse(why: String, slot: int, part: String) -> void:
	HoloSounds.play(HoloSounds.WEAPON_SELL)
	var text := why
	match why:
		Profiles.ERR_CREDITS:
			var cost := Shop.mod_cost(_level(slot, part) + 1)
			text = "NOT ENOUGH CREDITS – %s SHORT" % Kit.credits_text(maxi(cost - _credits(), 0))
		Profiles.ERR_MAX:
			text = "%s IS FULLY UPGRADED" % PART_TITLES.get(part, part.to_upper())
		Profiles.ERR_CHEST_FIRST:
			text = "INSTALL A CHEST FIRST – EVERY OTHER IMPLANT NEEDS IT"
		Profiles.ERR_NO_USER:
			text = "NO USER – CHOOSE A USER IN THE MAIN MENU"
		Profiles.ERR_SAVE:
			text = "SAVE FAILED – NOTHING WAS CHARGED"
	_flash("AGENT %s  ·  %s" % [Names.agent_id(slot + 1), PART_TITLES.get(part, part.to_upper())], text,
		HoloStyle.COL_RED)
	if is_inside_tree() and not _profile.is_empty():
		var tween := create_tween()
		tween.tween_property(_header_credits, "color", HoloStyle.COL_GOLD, 0.55).from(HoloStyle.COL_RED)


## Klick oder Enter auf einen ABGESCHALTETEN Knopf (BaseButton meldet dann kein pressed) – sagen, warum nicht
func _on_upgrade_input(event: InputEvent, slot: int, part: String) -> void:
	var button: HoloButton = _buttons[_key(slot, part)]
	if not button.disabled or not button.has_appeared():
		return
	var click := event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if click or event.is_action_pressed("ui_accept"):
		var why := Profiles.ERR_NO_USER if _profile.is_empty() else Profiles.mod_problem(_profile, slot, part)
		_refuse(why if why != "" else Profiles.ERR_CREDITS, slot, part)


# ==============================================================================
#  ABLAUF
# ==============================================================================

## Tastatur: erster Knopf, der etwas kann (sonst der erste überhaupt). Still (_quiet): die Fußzeile baut sich mit der
## Seite auf und soll nicht schon vor den Kästen Text zeigen – der Körper und die Marken heben das Teil trotzdem hervor.
func _focus_first() -> void:
	if _closing or not is_inside_tree():
		return
	var target: HoloButton = null
	for slot in Profiles.SLOTS:
		for part: String in Shop.PARTS:
			var button: HoloButton = _buttons[_key(slot, part)]
			if target == null:
				target = button
			if not button.disabled and button.is_visible_in_tree():
				target = button
				break
		if target != null and not target.disabled:
			break
	if target == null or not target.is_visible_in_tree():
		return
	_quiet = true
	target.grab_focus()
	_quiet = false


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			if _hot_key != "":
				var bits := _hot_key.split(":")
				_show_part_info(int(bits[0]), bits[1])
			else:
				_show_idle_info()
	if _clock_gap != null:
		var w := _clock_width()
		if absf(w - _clock_gap.custom_minimum_size.x) > 0.5:
			_clock_gap.custom_minimum_size = Vector2(w, 0.0)


## Platz für die Uhr der Bühne links neben dem Kopf (0, wenn die Bühne keine zeigt)
func _clock_width() -> float:
	if _stage == null or not is_instance_valid(_stage) or not _stage.has_method("clock_area"):
		return 0.0
	var area: Rect2 = _stage.call("clock_area")
	if area.size.x <= 0.0:
		return 0.0
	return maxf(area.end.x + GAP - MARGIN_X, 0.0)


## Ist diese Seite die gezeigte? Eine Seite, die die Bühne gerade wegklappt, nimmt kein Esc mehr an.
func _is_current() -> bool:
	if _own_stage or _stage == null or not is_instance_valid(_stage) or not _stage.has_method("current_page"):
		return true
	var current: Control = _stage.call("current_page")
	return current == null or current == self or current.is_ancestor_of(self)


func _input(event: InputEvent) -> void:
	if not _built or _closing or not is_visible_in_tree() or not _is_current():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _go_back() -> void:
	if _closing:
		return
	_closing = true
	HoloSounds.play(HoloSounds.CYRO_OUT)
	back.emit()
