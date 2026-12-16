extends RefCounted
## graphics_settings.gd – ALLE GRAFIK-EINSTELLUNGEN AN EINER STELLE (Nutzerwunsch 2026-10-05: „die Grafikeinstellungen aus
## dem Panel im Spiel (F10) – das will ich jetzt alles im Menü“). Bisher kannte nur graphics_panel.gd die Regler, und es
## speicherte nichts: Jeder Start fing bei config.gd an. Jetzt gibt es EIN Schema – Schlüssel, Gruppe, Beschriftung, Art
## (slider/check/option), Grenzen, Vorgabe, Hinweis, Kosten –, aus dem das F10-Panel UND die Seite SETTINGS im Menü
## (settings_screen.gd) ihre Regler bauen, dazu Laden/Speichern, Voreinstellungen und das Anwenden auf die Welt.
##
## DIE VORGABEN SIND DIE ECHTEN STARTWERTE, ohne dass eine Stadt stehen muss: aus Config (die meisten), aus den
## Projekteinstellungen (Vollbild, VSync), aus den Uniform-Vorgaben der Shader (Fassade; im Kopflos-Lauf liefert der
## Dummy-Renderer dort nichts, dann gilt der Spiegelwert), aus den Konstanten von fx.gd (Brandbudget) und – wo der
## Umgebungsbau feste Zahlen setzt – aus world_environment_builder.gd (gespiegelt, siehe ENV_*). graphics_panel prüft
## in Debug-Läufen nach dem Stadtbau, ob die gebaute Welt diese Vorgaben wirklich hat, und warnt sonst.
##
## GESPEICHERT WIRD NUR, WAS ABWEICHT (user://graphics.cfg, Abschnitt [graphics]): Ändert sich später eine Vorgabe im
## Spiel, erreicht sie auch Spieler, die irgendetwas anderes umgestellt haben. Ein Wert, der höchstens einen halben
## Reglerschritt neben der Vorgabe liegt, IST die Vorgabe – zurückgeschoben heißt zurückgesetzt.
##
## STANDARDWEG BLEIBT BITGLEICH: Ohne Datei wird nichts angewandt (apply_world fasst nur gespeicherte Werte an und die
## statischen Schalter, falls sie vom vorigen Spiel noch verstellt sind); kein Zufall, keine neue Reihenfolge.
##
## ANWENDEN: Die Welt existiert im Menü noch nicht. Das Menü setzt deshalb nur Werte (set_value) – angewandt werden sie,
## wenn die Stadt entsteht: main._build_world legt jedes Mal das F10-Panel an, und dessen setup() ruft apply_world().
## Ausnahme DISPLAY (Vollbild, VSync): betrifft das Fenster, nicht die Welt, und gilt sofort (apply_display_key).
## Läuft das Spiel eingebettet im Spiel-Reiter des Godot-Editors, lässt sich das Fenster nicht umschalten – dann ist
## FULLSCREEN gesperrt (display_lock).
##
## ÖFFENTLICH (statisch)
##   GROUPS, PRESETS, PRESET_KEYS, CUSTOM, var path := "user://graphics.cfg"
##   schema() -> Array[Dictionary]       {key, group, label, type, default, min, max, step, int, items, hint, cost, target …}
##   entry(key) -> Dictionary / keys_in(group) -> Array[String] / group_title(group) -> String
##   default_value(key) / get_value(key) / set_value(key, value, save_now := true) -> Variant (wirksamer Wert)
##   is_default(key) -> bool / changed_keys(group := "") -> Array[String]
##   reset(save_now := true, include_audio := false) -> Array[String]   alles auf Vorgabe; Rückgabe: geänderte Schlüssel
##   load() / save() -> bool / save_later(tree) / flush()     Datei; save_later sammelt Reglerfahrten (entprellt)
##   preset_values(name) -> Dictionary / apply_preset(name, save_now := true) -> Array[String]
##   current_preset() -> String ("low" | "medium" | "high" | "ultra" | "custom") / preset_label(name) -> String
##   format_value(key, value) -> String / cost_label(key) -> String
##   is_available(key, world := {}) -> bool / display_lock(key) -> String ("" = frei, sonst der Grund)
##   world_from(main) -> Dictionary      Verweise auf die gebaute Welt (Environment, Viewport, Shader, Licht, Wetter …)
##   apply_world(world) / apply_key(key, value, world) / apply_display(only_stored := true) / apply_display_key(key, value)
##   live_value(key, world) -> Variant   aktueller Wert in der Welt (null = nicht lesbar)
##   check_world_defaults(world) -> Array[String]   Schlüssel, deren gebaute Welt NICHT der Vorgabe entspricht
##
## TON (Menü-Prüfung 2026-11-16): Gruppe AUDIO_GROUP mit vier Lautstärken (0–100 %, Vorgabe 100) im selben Schema und
## derselben Datei, aber NICHT in GROUPS – das F10-Panel baut aus GROUPS und bleibt Grafik, die Seite SETTINGS hängt den
## Reiter dahinter. Anwenden tut scripts/audio/audio_buses.gd (Busse), nie apply_world/apply_key; reset() lässt sie stehen,
## außer include_audio (RESET TO DEFAULTS der Seite SETTINGS).
## BELICHTUNG (Menü-Prüfung 2026-11-16): "exposure" und "ambient" sind FAKTOREN auf den Wert der gebauten Welt
## (world_environment_builder.apply_dusk legt ihn als Meta ab, siehe WORLD_BASE_META): angewandt = Weltwert × Einstellung /
## Vorgabe. Vorher schrieb apply_key die Zahl absolut ins Environment und überschrieb die Dämmerung der Mission (world.dusk).

const Config = preload("res://scripts/config.gd")
const ColorLut = preload("res://scripts/render/color_lut.gd")

## Gruppen in der Reihenfolge der Reiter (Menü) und der Abschnitte (F10-Panel)
const GROUPS: Array[String] = ["DISPLAY", "IMAGE", "LIGHT", "FACADE", "AIR", "FIRE", "GORE", "PHYSICS", "HUD"]
const GROUP_TITLES := {
	"HUD": "ON-SCREEN MARKERS",
	"DISPLAY": "WINDOW AND FRAME PACING",
	"IMAGE": "RESOLUTION, LENS AND POST PROCESS",
	"LIGHT": "GLOW, REFLECTIONS AND GLOBAL LIGHT",
	"FACADE": "BUILDING SURFACES",
	"AIR": "WEATHER, FOG AND HAZE",
	"FIRE": "FIRE BUDGET",
	"GORE": "BLOOD AND RAGDOLLS",
	"PHYSICS": "SOFT BODIES (CLOTH AND HAIR)",
	"AUDIO": "VOLUME LEVELS",
}
## Ton: eigene Gruppe außerhalb von GROUPS (siehe Kopf, Menü-Prüfung 2026-11-16)
const AUDIO_GROUP := "AUDIO"
## Belichtung als Faktor (siehe Kopf): Meta am Environment mit dem Wert, den die Welt gebaut hat
const WORLD_BASE_META := {"exposure": "sw2_world_exposure", "ambient": "sw2_world_ambient"}

const SECTION := "graphics"
const META_SECTION := "meta"
const FORMAT_VERSION := 1
## Entprellung beim Speichern: eine Reglerfahrt erzeugt Dutzende Werte je Sekunde, geschrieben wird erst, wenn sie ruht
const SAVE_DELAY := 0.6

const PRESETS: Array[String] = ["low", "medium", "high", "ultra"]
const CUSTOM := "custom"
const PRESET_LABELS := {"low": "LOW", "medium": "MEDIUM", "high": "HIGH", "ultra": "ULTRA", "custom": "CUSTOM"}
## Was eine Voreinstellung umstellt: die teuren Schalter (Bildzeit, Render-CPU, Überzeichnung). Alles andere – Palette,
## Vignette, Belichtung, Fassaden … – ist Geschmack, nicht Leistung, und bleibt, wie der Spieler es eingestellt hat.
const PRESET_KEYS: Array[String] = ["render_scale", "msaa", "glow", "ssao", "ssr", "ssil", "sdfgi", "lamp_shadows",
	"volumetric", "heat_haze", "full_fires", "total_fires", "smoke_columns", "ragdolls", "soft_npc_max"]

## Auflösungsstufen (Viewport.scaling_3d_scale). Unter 1 skaliert FSR 1.0 hoch – schärfer als bilinear, ohne TAA.
const RENDER_SCALES: Array[float] = [1.0, 0.75, 0.5, 1.0 / 3.0]
const RENDER_SCALE_ITEMS: Array[String] = ["Full (100 %)", "High (75 %)", "Half (50 %)", "Third (33 %)"]
const MSAA_MODES: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X]
const MSAA_ITEMS: Array[String] = ["Off", "2x", "4x", "8x"]

## Feste Zahlen aus world_environment_builder.gd (dort Literale, keine Config-Konstanten) – hier gespiegelt, damit das Menü
## sie ohne gebaute Welt kennt. check_world_defaults() fällt auf, wenn der Bau sie ändert und der Spiegel nicht.
const ENV_SSAO_INTENSITY := 2.6
const ENV_FOG_DENSITY := 0.008
const ENV_VOLUMETRIC_DENSITY := 0.007
const ENV_VOLUMETRIC_ANISOTROPY := 0.5
## Uniform-Vorgaben aus shaders/facade.gdshader (Spiegel für den Kopflos-Lauf, siehe _shader_default)
const FACADE_SHADER := "res://shaders/facade.gdshader"
const FACADE_FALLBACK := {"interior_depth": 2.6, "relief_strength": 0.4, "grime_strength": 0.5}

## Statische Schalter der Effekte, NUR über den Pfad angesprochen: fx.gd wird gerade umgebaut – ein preload hinge
## am Parse-Erfolg dieser Datei, und ein umbenannter Wert würde hier zum Parse-Fehler statt zu einem übersprungenen Regler.
const FX_PATH := "res://scripts/combat/fx.gd"
const MARKS_PATH := "res://scripts/combat/marks.gd"
const GORE_PATH := "res://scripts/combat/gore.gd"
const SOFT_COAT_PATH := "res://scripts/characters/soft_coat.gd"
const COMBAT_MODE_PATH := "res://scripts/ui/combat_mode.gd"
const AGENT_PATHS_PATH := "res://scripts/ui/agent_paths.gd"
const VISION_CONES_PATH := "res://scripts/ui/vision_cones.gd"
const HAZE_PATH := "res://scripts/effects/heat_haze.gd"
## Spiegel der Konstanten FIRE_FULL_MAX / FIRE_TOTAL_MAX, falls fx.gd sie (noch) nicht liefert
const FX_FALLBACK := {"FIRE_FULL_MAX": 20, "FIRE_TOTAL_MAX": 150}

static var path := "user://graphics.cfg"

static var _schema: Array[Dictionary] = []
static var _index := {}            # Schlüssel -> Eintrag
static var _stored := {}           # nur Abweichungen von der Vorgabe
static var _loaded := false
static var _dirty := false
static var _save_serial := 0
static var _warned := {}           # einmalige Warnungen (fehlender statischer Wert …)


# ==============================================================================
#  SCHEMA
# ==============================================================================

static func schema() -> Array[Dictionary]:
	if _schema.is_empty():
		_build_schema()
	return _schema


static func entry(key: String) -> Dictionary:
	if _schema.is_empty():
		_build_schema()
	var found: Variant = _index.get(key)
	return found if found is Dictionary else {}


static func keys_in(group: String) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in schema():
		if str(e["group"]) == group:
			out.append(str(e["key"]))
	return out


static func group_title(group: String) -> String:
	return str(GROUP_TITLES.get(group, group))


## Reihenfolge innerhalb der Gruppen = Reihenfolge des alten F10-Panels (wer es kennt, findet alles wieder).
static func _build_schema() -> void:
	_schema.clear()
	_index.clear()
	var sharp := Config.PIXEL_SCALE <= 1
	var palette_ok := not sharp or Config.PALETTE   # pixel_viewport.gd: nur dann gibt es den Paletten-Container
	var outline_ok := Config.TOON_OUTLINES

	# --- DISPLAY --------------------------------------------------------------------------------------------
	var window_mode := int(ProjectSettings.get_setting("display/window/size/mode", DisplayServer.WINDOW_MODE_WINDOWED))
	_check("fullscreen", "DISPLAY", "Fullscreen", window_mode >= DisplayServer.WINDOW_MODE_FULLSCREEN,
		"Borderless fullscreen on the current monitor. Applies at once.", "", "display")
	_check("vsync", "DISPLAY", "VSync",
		int(ProjectSettings.get_setting("display/window/vsync/vsync_mode", DisplayServer.VSYNC_ENABLED)) != DisplayServer.VSYNC_DISABLED,
		"Waits for the monitor refresh: no tearing, frame rate capped at the refresh rate. Applies at once.", "", "display")

	# --- IMAGE ----------------------------------------------------------------------------------------------
	_option("render_scale", "IMAGE", "Resolution", RENDER_SCALE_ITEMS, 0,
		"3D render resolution. Below 100 % the city is drawn smaller and upscaled with FSR – the HUD stays sharp.",
		"high", "viewport")
	_option("msaa", "IMAGE", "Anti-aliasing (MSAA)", MSAA_ITEMS, 2 if sharp else 0,
		"Smooths polygon edges. 8x costs noticeably more than 4x for a small gain.", "high", "viewport")
	_slider("palette_mix", "IMAGE", "Palette", 0.0, 1.0, 0.05, Config.PALETTE_MIX if Config.PALETTE else 0.0,
		"How strongly colours snap to the fixed cyberpunk palette.", "", "palette", palette_ok)
	_slider("dither", "IMAGE", "Dithering", 0.0, 0.3, 0.005, Config.DITHER_SPREAD,
		"Ordered dither before the palette lookup – softer gradients.", "", "palette", palette_ok)
	_slider("vignette", "IMAGE", "Vignette", 0.0, 1.0, 0.05, Config.VIGNETTE,
		"Darkens the image towards the edges.", "", "palette", palette_ok)
	_slider("color_fringe", "IMAGE", "Color fringe", 0.0, 4.0, 0.1, Config.CHROMATIC_ABERRATION,
		"Chromatic aberration at the screen edges, in pixels.", "", "palette", palette_ok)
	_slider("film_grain", "IMAGE", "Film grain", 0.0, 0.1, 0.005, Config.FILM_GRAIN,
		"Animated noise over the whole picture.", "", "palette", palette_ok)
	_slider("color_grade", "IMAGE", "Color grade", 0.0, 2.0, 0.05, Config.GRADE_STRENGTH,
		"Strength of the district colour mood (shadow and highlight tint).", "", "palette", palette_ok)
	_check("color_lut", "IMAGE", "Color LUT (Teal/Orange)", Config.COLOR_LUT,
		"Teal-and-orange colour lookup table on top of the tonemapper.", "", "lut")
	_slider("outlines", "IMAGE", "Outlines", 0.0, 1.0, 0.02, Config.OUTLINE_STRENGTH,
		"Opacity of the black comic outlines.", "", "outline", outline_ok)
	_slider("outline_width", "IMAGE", "Outline width", 0.5, 3.0, 0.1, Config.OUTLINE_WIDTH,
		"Line width of the outlines in render pixels.", "", "outline", outline_ok)
	_slider("light_streaks", "IMAGE", "Light streaks", 0.0, 1.5, 0.05, Config.STREAK_STRENGTH,
		"Anamorphic streaks through street lamps and neon.", "low", "outline", outline_ok)
	_slider("streak_length", "IMAGE", "Streak length", 4.0, 60.0, 1.0, Config.STREAK_LENGTH,
		"Length of the light streaks to each side, in render pixels.", "low", "outline", outline_ok)
	_slider("dof", "IMAGE", "Depth of field", 0.0, 1.5, 0.05, Config.DOF_STRENGTH,
		"Blurs what lies far in front of or behind the camera focus.", "low", "outline", outline_ok)
	_slider("dof_range", "IMAGE", "Focus range (m)", 6.0, 80.0, 1.0, Config.DOF_RANGE,
		"How many metres around the focus stay sharp.", "", "outline", outline_ok)
	_slider("exposure", "IMAGE", "Exposure", Config.BRIGHTNESS_MIN, Config.BRIGHTNESS_MAX, 0.05, Config.BRIGHTNESS,
		"Overall brightness of the tonemapper.", "", "env")

	# --- LIGHT ----------------------------------------------------------------------------------------------
	_check("glow", "LIGHT", "Glow", true,
		"Neon signs, windows and lamps bloom. Most of the night look comes from here.", "medium", "env")
	_slider("glow_threshold", "LIGHT", "Glow threshold", 0.4, 3.0, 0.05, Config.GLOW_THRESHOLD,
		"Brightness above which something starts to bloom.", "", "env")
	_slider("glow_strength", "LIGHT", "Glow strength", 0.0, 2.0, 0.05, Config.GLOW_INTENSITY,
		"Intensity of the bloom.", "", "env")
	_check("ssao", "LIGHT", "SSAO (contact shadows)", true,
		"Screen-space ambient occlusion: dark contact shadows in corners and under objects.", "medium", "env")
	_slider("ssao_strength", "LIGHT", "SSAO strength", 0.0, 6.0, 0.1, ENV_SSAO_INTENSITY,
		"Darkness of the contact shadows.", "", "env")
	_check("ssr", "LIGHT", "SSR (reflections)", true,
		"Screen-space reflections: wet streets mirror the neon.", "high", "env")
	_check("light_pools", "LIGHT", "Light pools under ads", Config.LIGHT_POOLS,
		"Coloured light spots under the billboards (no real lights, nearly free).", "", "tree")
	_slider("wet_gloss", "LIGHT", "Wet light trails", 0.0, 2.0, 0.05,
		Config.WET_LIGHT_STREAK_STRENGTH if Config.WET_LIGHT_STREAKS else 0.0,
		"Street lamps, neon and headlights leave stretched reflections on wet streets (0 = off).", "", "decay")
	_check("reflection_sky", "LIGHT", "Reflection sky", Config.REFLECTION_SKY,
		"A neon skyline as the reflection source for puddles and glass.", "", "sky", Config.REFLECTION_SKY)
	_check("ssil", "LIGHT", "SSIL (neon bounce)", Config.SSIL,
		"Screen-space indirect light: neon tints the wall next to it.", "high", "env")
	_slider("ssil_strength", "LIGHT", "SSIL strength", 0.0, 3.0, 0.05, Config.SSIL_INTENSITY,
		"Strength of the bounced neon light.", "", "env")
	_check("sdfgi", "LIGHT", "SDFGI (global light)", Config.GLOBAL_ILLUMINATION,
		"Real-time global illumination: glowing materials light their surroundings.", "high", "env")
	_slider("lamp_shadows", "LIGHT", "Lamp shadows", 0.0, 12.0, 1.0, float(Config.SHADOW_LIGHT_COUNT),
		"How many street lamps near the camera cast shadows at once. Costs render CPU, not GPU time.",
		"high", "culler", true, true)
	_slider("ambient", "LIGHT", "Base brightness", 0.0, 1.5, 0.02, Config.AMBIENT_LIGHT_ENERGY,
		"Ambient light. Low = more contrast, light comes from lamps and neon.", "", "env")

	# --- FACADE ---------------------------------------------------------------------------------------------
	_slider("interior_depth", "FACADE", "Rooms behind glass", 0.0, 6.0, 0.1, _shader_default("interior_depth"),
		"Fake rooms behind the windows, depth in metres (0 = flat glass).", "low", "facade")
	_slider("window_relief", "FACADE", "Window relief", 0.0, 1.2, 0.05, _shader_default("relief_strength"),
		"Depth of the window frames on the walls.", "", "facade")
	_slider("grime", "FACADE", "Grime streaks", 0.0, 1.5, 0.05, _shader_default("grime_strength"),
		"Dirt streaks running down the facades.", "", "facade")
	_slider("decay", "FACADE", "City decay", 0.0, 1.6, 0.05, Config.DECAY,
		"Dirt, cracks, rust, oil, litter, graffiti and boarded windows on walls, streets and roofs (0 = freshly cleaned).",
		"", "decay")
	_slider("street_wash", "FACADE", "Street glow on towers", 0.0, 0.8, 0.05,
		Config.TOWER_STREET_WASH_STRENGTH if Config.tower_wash_on() else 0.0,
		"High-rises stand in the neon light of their district: a painted colour wash on the lowest floors (0 = off).",
		"", "facade")

	# --- AIR ------------------------------------------------------------------------------------------------
	_slider("rain_visibility", "AIR", "Rain visibility", 0.0, 2.5, 0.05, 1.0,
		"Opacity of the rain drops (rain itself comes and goes with the weather).", "", "weather")
	_slider("ground_mist", "AIR", "Ground mist", 0.0, 2.5, 0.05, Config.GROUND_MIST_DENSITY,
		"Density of the drifting mist banks near the ground.", "medium", "mist")
	_check("dust", "AIR", "Floating dust", Config.DUST_MOTES,
		"Dust motes floating around the camera.", "low", "dust", Config.DUST_MOTES)
	_check("heat_haze", "AIR", "Heat haze", Config.HEAT_HAZE,
		"Air shimmers above steam vents and fires.", "medium", "static")
	_slider("depth_fog", "AIR", "Depth fog", 0.0, 0.03, 0.001, ENV_FOG_DENSITY,
		"Distance fog that swallows the far city.", "", "env")
	_check("volumetric", "AIR", "Volumetric fog", true,
		"Light cones around lamps and neon, fog banks, ground haze. Off removes all of them.", "high", "env")
	_slider("volumetric_fog", "AIR", "Volumetric density", 0.0, 0.03, 0.001, ENV_VOLUMETRIC_DENSITY,
		"Base density of the volumetric haze (rain thickens it).", "", "env")
	_slider("fog_scattering", "AIR", "Fog scattering", -0.9, 0.9, 0.05, ENV_VOLUMETRIC_ANISOTROPY,
		"How much the fog scatters light forward (towards the camera).", "", "env")

	# --- FIRE -----------------------------------------------------------------------------------------------
	_slider("full_fires", "FIRE", "Full fires", 0.0, 40.0, 1.0, float(_fx_const("FIRE_FULL_MAX")),
		"Fires nearest the camera drawn in full detail. The expensive part of a burning city.", "high", "static",
		true, true)
	_slider("total_fires", "FIRE", "Total fires", 0.0, 200.0, 5.0, float(_fx_const("FIRE_TOTAL_MAX")),
		"Fires burning at once – above this the farthest one goes out.", "medium", "static", true, true)
	_check("smoke_columns", "FIRE", "Smoke columns", true,
		"Tall smoke columns above big fires.", "medium", "static")

	# --- GORE -----------------------------------------------------------------------------------------------
	_slider("blood_amount", "GORE", "Blood amount", 0.0, 4.0, 0.1, Config.BLOOD_AMOUNT,
		"Amount of blood decals and spray (0 = no blood).", "", "static")
	_check("blood_mist", "GORE", "Blood mist", Config.BLOOD_MIST,
		"A red mist puff at each hit.", "low", "static")
	_slider("ragdolls", "GORE", "Ragdolls", 0.0, 24.0, 1.0, float(Config.RAGDOLL_MAX_ACTIVE),
		"Bodies simulated as physical ragdolls at the same time.", "high", "static", true, true)
	_slider("dismemberment", "GORE", "Dismemberment", 0.0, 2.0, 0.1, 1.0,
		"0 = never, 2 = already at half the damage.", "", "static")
	_slider("ragdoll_time", "GORE", "Ragdoll time (s)", 0.0, 30.0, 0.5, Config.RAGDOLL_LIVE_TIME,
		"Seconds of physics before a body is baked into the ground.", "medium", "static")

	# --- PHYSICS --------------------------------------------------------------------------------------------
	_check("soft_bodies", "PHYSICS", "Soft bodies", Config.SOFT_COAT,
		"Coats, capes and long hair as simulated cloth (SoftBody3D). Off: everything is static again. Applies at once.",
		"medium", "static")
	_slider("soft_npc_max", "PHYSICS", "Soft bodies on pedestrians", 0.0, 32.0, 1.0, float(Config.SOFT_COAT_NPC_MAX),
		"How many police capes, zealot capes and long-haired pedestrians nearest to the camera move as cloth at the same time (capes and hair counted separately). 0 = pedestrians stay static; your agents keep their coats.",
		"high", "static", true, true)

	# --- HUD ------------------------------------------------------------------------------------------------
	_check("combat_boxes", "HUD", "Combat boxes", true,
		"Coloured frames around every person, car, drone and spider in view while a weapon is drawn. Off: no frames – the COMBAT MODE banner stays.",
		"", "static")
	_check("agent_paths", "HUD", "Agent walking paths", true,
		"The glowing line on the ground from each walking agent to its destination (cyan walking, orange running). Off: no lines – the ring where you clicked stays.",
		"", "static", Config.SHOW_AGENT_PATHS)
	# Sichtkegel (vision_cones.gd): auf dem Schirm steht nirgends ein Tastenhinweis – die Taste I erklärt nur dieser Hinweis
	_check("vision_cones", "HUD", "Vision cones", true,
		"What scanned people see, drawn on the ground: the person under the mouse, everyone nearby in the Vision Cones view [I], and the witnesses while an agent closes in with the MD-9. Red = sees one of your agents. Off: no cones.",
		"", "static")

	# --- AUDIO (Menü-Prüfung 2026-11-16) -------------------------------------------------------------------------
	# Lautstärken der Busse (scripts/audio/audio_buses.gd); 100 % = der bisherige Klang. Ziel "audio": apply_world/apply_key
	# lassen sie aus, angewandt wird über audio_buses.apply()
	_slider("volume_master", AUDIO_GROUP, "Master", 0.0, 100.0, 1.0, 100.0,
		"Overall volume of the game – music, effects and voices together.", "", "audio", true, true)
	_slider("volume_music", AUDIO_GROUP, "Music", 0.0, 100.0, 1.0, 100.0,
		"Background music and mission music.", "", "audio", true, true)
	_slider("volume_effects", AUDIO_GROUP, "Effects", 0.0, 100.0, 1.0, 100.0,
		"Gunfire, explosions, street ambience, menu sounds and mission sounds.", "", "audio", true, true)
	_slider("volume_voice", AUDIO_GROUP, "Voice", 0.0, 100.0, 1.0, 100.0,
		"Spoken lines in cutscenes and radio messages during missions.", "", "audio", true, true)
	for key: String in ["volume_master", "volume_music", "volume_effects", "volume_voice"]:
		_index[key]["unit"] = "%"

	# Statische Ziele: welches Skript, welcher Wert
	_index["combat_boxes"]["static"] = [COMBAT_MODE_PATH, "boxes_enabled"]
	_index["agent_paths"]["static"] = [AGENT_PATHS_PATH, "lines_enabled"]
	_index["vision_cones"]["static"] = [VISION_CONES_PATH, "cones_enabled"]
	_index["heat_haze"]["static"] = [HAZE_PATH, "enabled"]
	_index["full_fires"]["static"] = [FX_PATH, "full_max"]
	_index["total_fires"]["static"] = [FX_PATH, "total_max"]
	_index["smoke_columns"]["static"] = [FX_PATH, "fire_columns"]
	_index["blood_amount"]["static"] = [MARKS_PATH, "blood_amount"]
	_index["blood_mist"]["static"] = [MARKS_PATH, "mist_enabled"]
	_index["ragdolls"]["static"] = [GORE_PATH, "max_active"]
	_index["dismemberment"]["static"] = [GORE_PATH, "dismember_scale"]
	_index["ragdoll_time"]["static"] = [GORE_PATH, "live_time"]
	_index["soft_bodies"]["static"] = [SOFT_COAT_PATH, "enabled"]
	_index["soft_npc_max"]["static"] = [SOFT_COAT_PATH, "npc_max"]


static func _add(e: Dictionary) -> void:
	_schema.append(e)
	_index[str(e["key"])] = e


static func _slider(key: String, group: String, label: String, minimum: float, maximum: float, step: float,
		default: float, hint: String, cost: String, target: String, available := true, whole := false) -> void:
	# Ganzzahlige Regler (Lampen, Brände, Ragdolls) speichern ints – so steht in der Datei "6" statt "6.0"
	var start: Variant = roundi(default) if whole else default
	_add({"key": key, "group": group, "label": label, "type": "slider", "min": minimum, "max": maximum, "step": step,
		"int": whole, "default": start, "hint": hint, "cost": cost, "target": target, "available": available})


static func _check(key: String, group: String, label: String, default: bool, hint: String, cost: String,
		target: String, available := true) -> void:
	_add({"key": key, "group": group, "label": label, "type": "check", "default": default, "hint": hint,
		"cost": cost, "target": target, "available": available})


static func _option(key: String, group: String, label: String, items: Array[String], default: int, hint: String,
		cost: String, target: String, available := true) -> void:
	_add({"key": key, "group": group, "label": label, "type": "option", "items": items, "default": default,
		"hint": hint, "cost": cost, "target": target, "available": available})


## Vorgabe eines Fassaden-Uniforms aus dem Shader selbst. Der Dummy-Renderer eines Kopflos-Laufs kennt keine Uniforms –
## dann (und falls jemand das Uniform umbenennt) gilt der Spiegelwert.
static func _shader_default(uniform: String) -> float:
	var fallback: float = FACADE_FALLBACK.get(uniform, 0.0)
	var shader := ResourceLoader.load(FACADE_SHADER) as Shader
	if shader == null:
		return fallback
	var value: Variant = RenderingServer.shader_get_parameter_default(shader.get_rid(), uniform)
	if value is float or value is int:
		return float(value)
	return fallback


static func _fx_const(constant: String) -> int:
	var script := _script(FX_PATH)
	var value: Variant = script.get(constant) if script != null else null
	if value is int or value is float:
		return int(value)
	return int(FX_FALLBACK.get(constant, 0))


static func _script(script_path: String) -> Script:
	if not ResourceLoader.exists(script_path):
		return null
	return ResourceLoader.load(script_path) as Script


# ==============================================================================
#  WERTE
# ==============================================================================

static func default_value(key: String) -> Variant:
	var e := entry(key)
	return e.get("default") if not e.is_empty() else null


static func get_value(key: String) -> Variant:
	_ensure_loaded()
	if _stored.has(key):
		return _stored[key]
	return default_value(key)


## Wert setzen (gesäubert: Typ, Grenzen). Liegt er auf der Vorgabe, verschwindet der Eintrag aus der Datei.
## Rückgabe: der jetzt WIRKSAME Wert (bei Vorgabe genau die Vorgabe) – den wendet der Aufrufer an. null = unbekannt.
static func set_value(key: String, value: Variant, save_now := true) -> Variant:
	var e := entry(key)
	if e.is_empty():
		push_warning("Grafik-Einstellung '%s' gibt es nicht" % key)
		return null
	_ensure_loaded()
	var clean: Variant = _sanitize(e, value)
	var before: Variant = get_value(key)
	if _same(e, clean, e["default"]):
		_stored.erase(key)
		clean = e["default"]
	else:
		_stored[key] = clean
	if not _same(e, before, clean):
		_dirty = true
	if save_now and _dirty:
		save()
	return clean


static func is_default(key: String) -> bool:
	_ensure_loaded()
	return not _stored.has(key)


static func changed_keys(group := "") -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	for e: Dictionary in schema():
		if _stored.has(e["key"]) and (group == "" or str(e["group"]) == group):
			out.append(str(e["key"]))
	return out


## Alles auf die Vorgaben. Rückgabe: die Schlüssel, die sich dabei geändert haben (die wendet der Aufrufer an).
## Die Lautstärken (AUDIO_GROUP) nur mit include_audio – „Reset all“ im F10-Panel meint die Grafik (Menü-Prüfung 2026-11-16).
static func reset(save_now := true, include_audio := false) -> Array[String]:
	var changed: Array[String] = []
	for key: String in changed_keys():
		if include_audio or str(entry(key).get("group", "")) != AUDIO_GROUP:
			changed.append(key)
	for key: String in changed:
		_stored.erase(key)
	if not changed.is_empty():
		_dirty = true
	if save_now and _dirty:
		save()
	return changed


static func _sanitize(e: Dictionary, value: Variant) -> Variant:
	match str(e["type"]):
		"check":
			if value is String:
				return (value as String).strip_edges().to_lower() in ["true", "on", "1", "yes"]
			return bool(value) if value != null else bool(e["default"])
		"option":
			var count: int = (e["items"] as Array).size()
			var index: int = int(value) if (value is int or value is float) else int(e["default"])
			return clampi(index, 0, maxi(count - 1, 0))
		_:
			var number: float = float(value) if (value is int or value is float) else float(e["default"])
			if is_nan(number) or is_inf(number):
				number = float(e["default"])
			number = clampf(number, float(e["min"]), float(e["max"]))
			if bool(e.get("int", false)):
				return roundi(number)
			return number


## Gleich im Sinne des Reglers: Schalter/Auswahl genau, Schieber auf einen halben Schritt genau (die Vorgabe muss nicht
## auf dem Raster des Reglers liegen – die Stellung, die ihr am nächsten ist, gilt als „Vorgabe“).
static func _same(e: Dictionary, a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return a == b
	match str(e["type"]):
		"check":
			return bool(a) == bool(b)
		"option":
			return int(a) == int(b)
		_:
			return absf(float(a) - float(b)) < maxf(float(e["step"]) * 0.5, 0.000001)


static func format_value(key: String, value: Variant) -> String:
	var e := entry(key)
	if e.is_empty() or value == null:
		return ""
	match str(e["type"]):
		"check":
			return "ON" if bool(value) else "OFF"
		"option":
			var items: Array = e["items"]
			var index := int(value)
			return str(items[index]).to_upper() if index >= 0 and index < items.size() else ""
		_:
			var step := float(e["step"])
			if e.has("unit"):
				return "%d %s" % [roundi(float(value)), str(e["unit"])]   # Lautstärken: "100 %"
			if step >= 1.0 or bool(e.get("int", false)):
				return "%d" % roundi(float(value))
			if step >= 0.01:
				return "%.2f" % float(value)
			return "%.3f" % float(value)


static func cost_label(key: String) -> String:
	match str(entry(key).get("cost", "")):
		"high":
			return "HIGH"
		"medium":
			return "MEDIUM"
		"low":
			return "LOW"
	return "NEGLIGIBLE"


# ==============================================================================
#  DATEI
# ==============================================================================

static func _ensure_loaded() -> void:
	if not _loaded:
		_load_file()


## Datei (neu) lesen. Fehlt sie oder ist sie kaputt, gelten alle Vorgaben. Unbekannte Schlüssel (ältere/neuere Spiele)
## werden übergangen; Werte auf der Vorgabe gar nicht erst gemerkt.
## (Im Skript selbst meint ein nacktes load(...) Godots Ressourcen-load – intern deshalb _load_file.)
static func load() -> void:
	_load_file()


static func _load_file() -> void:
	_loaded = true
	_dirty = false
	_stored.clear()
	if not FileAccess.file_exists(path):
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		push_warning("Grafik-Einstellungen %s nicht lesbar (Fehler %d) – Vorgaben gelten" % [path, err])
		return
	if not cfg.has_section(SECTION):
		return
	for key: String in cfg.get_section_keys(SECTION):
		var e := entry(key)
		if e.is_empty():
			continue
		var clean: Variant = _sanitize(e, cfg.get_value(SECTION, key))
		if not _same(e, clean, e["default"]):
			_stored[key] = clean


## Nur die Abweichungen schreiben (siehe Kopf). Rückgabe: geschrieben?
static func save() -> bool:
	_ensure_loaded()
	var cfg := ConfigFile.new()
	cfg.set_value(META_SECTION, "version", FORMAT_VERSION)
	for e: Dictionary in schema():
		var key := str(e["key"])
		if _stored.has(key):
			cfg.set_value(SECTION, key, _stored[key])
	var err := cfg.save(path)
	if err != OK:
		push_warning("Grafik-Einstellungen nach %s nicht speicherbar (Fehler %d)" % [path, err])
		return false
	_dirty = false
	return true


## Entprellt speichern: Jeder Aufruf schiebt den Termin hinaus, geschrieben wird SAVE_DELAY nach der letzten Änderung.
## Der Zeitgeber läuft auch in der Pause (process_always) – das F10-Panel lässt sich im angehaltenen Spiel bedienen.
static func save_later(tree: SceneTree) -> void:
	_dirty = true
	_save_serial += 1
	if tree == null:
		save()
		return
	var serial := _save_serial
	tree.create_timer(SAVE_DELAY, true, false, true).timeout.connect(func() -> void:
		if serial == _save_serial:
			flush())


## Offene Änderung sofort schreiben (Seite/Panel verlässt den Baum, Spiel endet).
static func flush() -> void:
	if _dirty:
		save()


# ==============================================================================
#  VOREINSTELLUNGEN
# ==============================================================================

static func preset_label(preset: String) -> String:
	return str(PRESET_LABELS.get(preset, preset.to_upper()))


## Werte einer Voreinstellung (nur PRESET_KEYS). HIGH = die Vorgaben des Spiels – eine frische Installation steht also
## auf HIGH. Die Kantenglättung bleibt im Pixel-Look (PIXEL_SCALE > 1) aus: sie verwüsche dort das Raster.
static func preset_values(preset: String) -> Dictionary:
	var sharp := Config.PIXEL_SCALE <= 1
	var values := {}
	for key: String in PRESET_KEYS:
		values[key] = default_value(key)
	match preset:
		"low":
			values.merge({"render_scale": 2, "msaa": 0, "glow": false, "ssao": false, "ssr": false, "ssil": false,
				"sdfgi": false, "lamp_shadows": 0, "volumetric": false, "heat_haze": false, "full_fires": 6,
				"total_fires": 60, "smoke_columns": false, "ragdolls": 4, "soft_npc_max": 0}, true)
		"medium":
			values.merge({"render_scale": 1, "msaa": 1 if sharp else 0, "glow": true, "ssao": true, "ssr": false,
				"ssil": false, "sdfgi": false, "lamp_shadows": 2, "volumetric": true, "heat_haze": true,
				"full_fires": 12, "total_fires": 100, "smoke_columns": true, "ragdolls": 8, "soft_npc_max": 8}, true)
		"ultra":
			values.merge({"render_scale": 0, "msaa": 3 if sharp else 0, "glow": true, "ssao": true, "ssr": true,
				"ssil": true, "sdfgi": true, "lamp_shadows": 12, "volumetric": true, "heat_haze": true,
				"full_fires": 30, "total_fires": 200, "smoke_columns": true, "ragdolls": 20, "soft_npc_max": 24}, true)
		"high":
			pass
		_:
			return {}
	return values


## Voreinstellung übernehmen. Rückgabe: Schlüssel, deren Wert sich geändert hat (die wendet der Aufrufer an).
static func apply_preset(preset: String, save_now := true) -> Array[String]:
	var changed: Array[String] = []
	var values := preset_values(preset)
	for key: String in values:
		var e := entry(key)
		if e.is_empty():
			continue
		var before: Variant = get_value(key)
		var after: Variant = set_value(key, values[key], false)
		if not _same(e, before, after):
			changed.append(key)
	if save_now and _dirty:
		save()
	return changed


static func current_preset() -> String:
	for preset: String in PRESETS:
		var values := preset_values(preset)
		var match_all := true
		for key: String in values:
			if not _same(entry(key), get_value(key), values[key]):
				match_all = false
				break
		if match_all:
			return preset
	return CUSTOM


# ==============================================================================
#  VERFÜGBARKEIT
# ==============================================================================

## Gibt es für den Regler ein Ziel? Ohne Welt (Menü) entscheidet Config, mit Welt (F10) zusätzlich, ob das Ziel
## wirklich gebaut wurde – wie im alten Panel, das fehlende Teile einfach ausließ.
static func is_available(key: String, world: Dictionary = {}) -> bool:
	var e := entry(key)
	if e.is_empty() or not bool(e.get("available", true)):
		return false
	if world.is_empty():
		return true
	var env := world.get("environment") as Environment
	match str(e["target"]):
		"display", "static", "tree":
			return true
		"viewport":
			return world.get("viewport") is Viewport
		"palette":
			return world.get("palette") is ShaderMaterial
		"outline":
			return world.get("outline") is ShaderMaterial
		"env", "lut":
			return env != null
		"sky":
			return env != null and env.sky != null
		"culler":
			var culler: Variant = world.get("light_culler")
			return culler is Object and (culler as Object).has_method("set_shadow_count")
		"facade":
			return not _facades(world).is_empty()
		"weather":
			var weather: Variant = world.get("weather")
			return weather is Object and (weather as Object).has_method("set_rain_visibility")
		"mist":
			var weather: Variant = world.get("weather")
			return weather is Object and (weather as Object).has_method("set_mist_density")
		"dust":
			return world.get("dust") is Node3D
	return true


## Warum ein Regler gesperrt ist ("" = frei). Nur DISPLAY kann gesperrt sein: Kopflos gibt es kein Fenster, und
## eingebettet im Spiel-Reiter des Godot-Editors gehört das Fenster dem Editor.
static func display_lock(key: String) -> String:
	if str(entry(key).get("target", "")) != "display":
		return ""
	if DisplayServer.get_name() == "headless":
		return "No window in a headless run."
	if key == "fullscreen" and Engine.is_embedded_in_editor():
		return "Not available while the game runs inside the Godot editor – start it in its own window."
	return ""


# ==============================================================================
#  ANWENDEN
# ==============================================================================

## Verweise auf die gebaute Welt aus main.gd – über get(), damit ein umbenanntes Feld dort einen Regler ausfallen lässt
## statt das Panel. Die Farb-LUT wird mit abgelegt: Abschalten setzt null, Wiedereinschalten braucht die alte Textur.
static func world_from(main: Node) -> Dictionary:
	var world := {}
	if main == null:
		return world
	world["tree"] = main.get_tree()
	var env: Variant = main.get("environment")
	if env is Environment:
		world["environment"] = env
		world["lut"] = (env as Environment).adjustment_color_correction
	var viewport: Variant = main.get("_render_viewport")
	if viewport is Viewport:
		world["viewport"] = viewport
		if viewport is SubViewport:
			var container := (viewport as SubViewport).get_parent() as SubViewportContainer
			if container != null and container.material is ShaderMaterial:
				world["palette"] = container.material
	var post: Variant = main.get("_post_material")
	if post is ShaderMaterial:
		world["outline"] = post
	for field: String in ["light_culler", "weather", "materials", "dust", "camera_rig"]:
		var value: Variant = main.get(field)
		if value is Object:
			world[field] = value
	return world


## Beim Stadtbau (graphics_panel.setup): gespeicherte Abweichungen anwenden – sonst nichts, der Bau hat die Vorgaben
## schon gesetzt. Die statischen Schalter (Feuer, Blut, Ragdolls, Hitzeflimmern) überleben dagegen den Szenenwechsel
## mit dem Wert vom VORIGEN Spiel; sie werden auf den wirksamen Wert gezogen, falls sie abweichen (auf dem Standardweg
## nie). DISPLAY nur, wenn gespeichert und das Fenster anders steht.
static func apply_world(world: Dictionary) -> void:
	_ensure_loaded()
	for e: Dictionary in schema():
		var key := str(e["key"])
		if not is_available(key, world):
			continue
		var target := str(e["target"])
		var value: Variant = get_value(key)
		if target == "audio":
			continue   # Lautstärken: audio_buses.gd wendet sie an (beim ersten Abspieler, im Menü wie im Spiel)
		if target == "display":
			if _stored.has(key):
				apply_display_key(key, value)
		elif target == "static":
			var live: Variant = live_value(key, world)
			if live != null and not _same(e, live, value):
				apply_key(key, value, world)
		elif _stored.has(key):
			apply_key(key, value, world)


## Gespeicherte Fenster-Einstellungen anwenden (Programmstart, Menü). only_stored = false zieht auch Vorgaben durch.
static func apply_display(only_stored := true) -> void:
	_ensure_loaded()
	for key: String in keys_in("DISPLAY"):
		if only_stored and not _stored.has(key):
			continue
		apply_display_key(key, get_value(key))


## Fenster sofort umstellen – nur wenn es nicht schon so steht (kein Flackern, keine Moduswechsel ohne Grund).
static func apply_display_key(key: String, value: Variant) -> void:
	if display_lock(key) != "":
		return
	var on := bool(value)
	match key:
		"fullscreen":
			var mode := DisplayServer.window_get_mode()
			var full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			if on and not full:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			elif not on and full:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			var wanted := DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED
			if DisplayServer.window_get_vsync_mode() != wanted:
				DisplayServer.window_set_vsync_mode(wanted)


## EINEN Wert auf die Welt anwenden. Fehlt das Ziel, passiert nichts (is_available entscheidet das vorher).
static func apply_key(key: String, value: Variant, world: Dictionary) -> void:
	var e := entry(key)
	if e.is_empty() or value == null:
		return
	var env := world.get("environment") as Environment
	var tree := world.get("tree") as SceneTree
	match key:
		"fullscreen", "vsync":
			apply_display_key(key, value)
		"render_scale":
			var viewport := world.get("viewport") as Viewport
			if viewport != null:
				var scale: float = RENDER_SCALES[clampi(int(value), 0, RENDER_SCALES.size() - 1)]
				viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
				viewport.scaling_3d_scale = scale
		"msaa":
			var viewport := world.get("viewport") as Viewport
			if viewport != null:
				viewport.msaa_3d = MSAA_MODES[clampi(int(value), 0, MSAA_MODES.size() - 1)] as Viewport.MSAA
		"palette_mix", "dither", "vignette", "color_fringe", "film_grain", "color_grade":
			var palette := world.get("palette") as ShaderMaterial
			if palette != null:
				palette.set_shader_parameter(_PALETTE_UNIFORMS[key], float(value))
		"outlines", "outline_width", "light_streaks", "streak_length", "dof", "dof_range":
			var outline := world.get("outline") as ShaderMaterial
			if outline != null:
				outline.set_shader_parameter(_OUTLINE_UNIFORMS[key], float(value))
		"color_lut":
			if env != null:
				var lut := world.get("lut") as Texture3D
				if bool(value) and lut == null:
					lut = ColorLut.build(Config.LUT_STRENGTH)
					world["lut"] = lut
				env.adjustment_color_correction = lut if bool(value) else null
		"light_pools":
			if tree != null:
				tree.call_group("light_pools", "set_visible", bool(value))
		"reflection_sky":
			if env != null:
				env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if bool(value) and env.sky != null \
					else Environment.REFLECTION_SOURCE_BG
		"lamp_shadows":
			var culler: Variant = world.get("light_culler")
			if culler is Object and (culler as Object).has_method("set_shadow_count"):
				(culler as Object).call("set_shadow_count", int(value))
		"interior_depth", "window_relief", "grime":
			for mat: ShaderMaterial in _facades(world):
				mat.set_shader_parameter(_FACADE_UNIFORMS[key], float(value))
		"decay":
			RenderingServer.global_shader_parameter_set("sw2_decay", float(value))   # gilt fuer alle Shader mit grime.gdshaderinc
			if env != null:
				env.set_meta("sw2_decay", float(value))
		"wet_gloss":
			RenderingServer.global_shader_parameter_set("sw2_gloss", float(value))   # Lichtspuren auf nasser Strasse (street_gloss.gdshaderinc)
			if env != null:
				env.set_meta("sw2_gloss", float(value))
			var library: Variant = world.get("materials")   # gestreckte Lichtlachen laufen am selben Regler mit
			if library is Object and (library as Object).has_method("set_pool_streak_strength"):
				(library as Object).call("set_pool_streak_strength", float(value))
		"rain_visibility":
			var weather: Variant = world.get("weather")
			if weather is Object and (weather as Object).has_method("set_rain_visibility"):
				(weather as Object).call("set_rain_visibility", float(value))
		"ground_mist":
			var weather: Variant = world.get("weather")
			if weather is Object and (weather as Object).has_method("set_mist_density"):
				(weather as Object).call("set_mist_density", float(value))
		"dust":
			var dust := world.get("dust") as Node3D
			if dust != null:
				dust.visible = bool(value)
		"exposure", "ambient":
			# Faktor auf den Wert der gebauten Welt (Dämmerung der Mission), nicht absolut – siehe Kopf (Menü-Prüfung 2026-11-16)
			if env != null:
				env.set(_ENV_PROPERTIES[key], _to_world(key, float(value), env))
		"depth_fog":
			# camera_rig._thin_fog dünnt den Tiefennebel jenseits ZOOM_MAX aus und rechnet relativ zum zuletzt
			# angewandten Faktor – der gespeicherte Wert ist die Grunddichte, also mit dem aktuellen Faktor setzen.
			if env != null:
				env.fog_density = float(value) * _fog_scale(world)
		"volumetric_fog":
			# weather.gd schreibt die Dichte jedes Bild aus seinem Grundwert neu (Regen verdichtet) – deshalb über ihn
			if env != null:
				env.volumetric_fog_density = float(value)
			var weather: Variant = world.get("weather")
			if weather is Object and (weather as Object).has_method("set_base_haze"):
				(weather as Object).call("set_base_haze", float(value))
		"heat_haze":
			_static_set(e, bool(value))   # künftige Feuer
			if tree != null:
				tree.call_group("heat_haze", "set_visible", bool(value))   # bestehende Gullis und Feuer
		"smoke_columns":
			# Wie beim Hitzeflimmern: das Flag gilt für künftige Brände, die Gruppe schaltet die bestehenden
			_static_set(e, bool(value))
			if tree != null:
				tree.call_group("fire_column", "set_visible", bool(value))
		_:
			if e.has("static"):
				_static_set(e, value)
			elif _ENV_PROPERTIES.has(key) and env != null:
				env.set(_ENV_PROPERTIES[key], value)
	# STRASSENSCHEIN AM TURMFUSS (Uniform street_wash aller Fassaden) hängt an drei Reglern: der eigenen Stärke und SSIL/SDFGI
	# (mit Streulicht gedämpft). Nach jedem der drei neu setzen – "ssil" und "sdfgi" haben oben schon die Umgebung geschaltet.
	if key == "street_wash" or key == "ssil" or key == "sdfgi":
		var wash := _street_wash_level()
		for mat: ShaderMaterial in _facades(world):
			mat.set_shader_parameter("street_wash", wash)


## Wirksamer Wert des Fassaden-Uniforms street_wash: die Stärke des Reglers, mit SSIL oder SDFGI gedämpft, bei Schalter AUS 0
## (Config.tower_wash_level – dieselbe Rechnung wie material_library._facade_material beim Stadtbau).
static func _street_wash_level() -> float:
	return Config.tower_wash_level(float(get_value("street_wash")), bool(get_value("ssil")) or bool(get_value("sdfgi")))


const _PALETTE_UNIFORMS := {"palette_mix": "palette_mix", "dither": "dither_spread", "vignette": "vignette",
	"color_fringe": "chromatic_aberration", "film_grain": "grain", "color_grade": "grade_strength"}
const _OUTLINE_UNIFORMS := {"outlines": "outline_strength", "outline_width": "outline_width",
	"light_streaks": "streak_strength", "streak_length": "streak_length", "dof": "dof_strength", "dof_range": "dof_range"}
const _FACADE_UNIFORMS := {"interior_depth": "interior_depth", "window_relief": "relief_strength",
	"grime": "grime_strength"}
const _ENV_PROPERTIES := {"exposure": "tonemap_exposure", "glow": "glow_enabled", "glow_threshold": "glow_hdr_threshold",
	"glow_strength": "glow_intensity", "ssao": "ssao_enabled", "ssao_strength": "ssao_intensity", "ssr": "ssr_enabled",
	"ssil": "ssil_enabled", "ssil_strength": "ssil_intensity", "sdfgi": "sdfgi_enabled",
	"ambient": "ambient_light_energy", "volumetric": "volumetric_fog_enabled",
	"fog_scattering": "volumetric_fog_anisotropy"}


## Aktueller Wert in der Welt (für den Abgleich der statischen Schalter und die Vorgaben-Prüfung). null = nicht lesbar.
static func live_value(key: String, world: Dictionary) -> Variant:
	var e := entry(key)
	if e.is_empty():
		return null
	if e.has("static"):
		return _static_get(e)
	var env := world.get("environment") as Environment
	match key:
		"fullscreen":
			var mode := DisplayServer.window_get_mode()
			return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		"vsync":
			return DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
		"render_scale":
			var viewport := world.get("viewport") as Viewport
			if viewport == null:
				return null
			var best := 0
			for i in RENDER_SCALES.size():
				if absf(RENDER_SCALES[i] - viewport.scaling_3d_scale) < absf(RENDER_SCALES[best] - viewport.scaling_3d_scale):
					best = i
			return best
		"msaa":
			var viewport := world.get("viewport") as Viewport
			return MSAA_MODES.find(int(viewport.msaa_3d)) if viewport != null else null
		"color_lut":
			return env.adjustment_color_correction != null if env != null else null
		"decay", "wet_gloss":
			# Vor apply_world ist der gespeicherte Wert noch nicht aktiv. Der Bau und
			# apply_key halten den gesetzten Wert ohne Rückfrage beim Renderthread fest.
			var param := "sw2_decay" if key == "decay" else "sw2_gloss"
			return env.get_meta(param) if env != null and env.has_meta(param) else null
		"street_wash":
			return get_value(key)
		"reflection_sky":
			return env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY if env != null else null
		"depth_fog":
			return env.fog_density / maxf(_fog_scale(world), 0.0001) if env != null else null
		"volumetric_fog":
			var weather: Variant = world.get("weather")
			if weather is Object:
				var base: Variant = (weather as Object).get("_base_haze")
				if base is float:
					return base
			return env.volumetric_fog_density if env != null else null
		"dust":
			var dust := world.get("dust") as Node3D
			return dust.visible if dust != null else null
		"exposure", "ambient":
			# zurück in die Einheit des Reglers (gebaute Welt = Vorgabe) – sonst meldete die Vorgaben-Prüfung jede Dämmerung
			return _from_world(key, float(env.get(_ENV_PROPERTIES[key])), env) if env != null else null
	if _PALETTE_UNIFORMS.has(key):
		return _uniform(world.get("palette") as ShaderMaterial, _PALETTE_UNIFORMS[key])
	if _OUTLINE_UNIFORMS.has(key):
		return _uniform(world.get("outline") as ShaderMaterial, _OUTLINE_UNIFORMS[key])
	if _FACADE_UNIFORMS.has(key):
		var facades := _facades(world)
		return _uniform(facades[0], _FACADE_UNIFORMS[key]) if not facades.is_empty() else null
	if _ENV_PROPERTIES.has(key) and env != null:
		return env.get(_ENV_PROPERTIES[key])
	return null


## Debug-Hilfe für graphics_panel: Welche Vorgaben hat die frisch gebaute Welt NICHT? (Vor apply_world aufrufen.) Nur
## Ziele, deren Wert sich sauber lesen lässt – Lampenschatten, Regen, Nebelbänke und Lichtlachen halten ihren Zustand
## verteilt und bleiben außen vor.
static func check_world_defaults(world: Dictionary) -> Array[String]:
	var off: Array[String] = []
	for e: Dictionary in schema():
		var key := str(e["key"])
		if str(e["target"]) in ["display", "static", "tree", "culler", "weather", "mist", "audio"] or not is_available(key, world):
			continue
		var live: Variant = live_value(key, world)
		if live != null and not _same(e, live, e["default"]):
			off.append(key)
	return off


static func _uniform(material: ShaderMaterial, uniform: String) -> Variant:
	if material == null:
		return null
	return material.get_shader_parameter(uniform)   # null = nie gesetzt (dann gilt die Shader-Vorgabe)


## Alle Fassadenmaterialien: auch die der Bautypen (material_library.all_facades), die das alte Panel nicht erreichte.
static func _facades(world: Dictionary) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	var materials: Variant = world.get("materials")
	if not (materials is Object):
		return out
	var list: Variant = (materials as Object).call("all_facades") if (materials as Object).has_method("all_facades") \
		else (materials as Object).get("facades")
	if list is Array:
		for mat: Variant in (list as Array):
			if mat is ShaderMaterial:
				out.append(mat as ShaderMaterial)
	return out


## Belichtung/Grundhelligkeit als Faktor (Menü-Prüfung 2026-11-16): Reglerwert -> Wert im Environment. Ohne Meta (Menü-
## Kulisse, Editor ohne Bau) oder bei Vorgabe 0 wie früher absolut.
static func _to_world(key: String, value: float, env: Environment) -> float:
	var base := _world_base(key, env)
	var default := float(default_value(key))
	if is_nan(base) or default <= 0.0001:
		return value
	return base * value / default


## Gegenrichtung: Wert im Environment -> Reglerwert (live_value, Vorgaben-Prüfung)
static func _from_world(key: String, live: float, env: Environment) -> float:
	var base := _world_base(key, env)
	var default := float(default_value(key))
	if is_nan(base) or base <= 0.0001 or default <= 0.0001:
		return live
	return live * default / base


static func _world_base(key: String, env: Environment) -> float:
	var meta := str(WORLD_BASE_META.get(key, ""))
	if env == null or meta == "" or not env.has_meta(meta):
		return NAN
	var value: Variant = env.get_meta(meta)
	return float(value) if (value is float or value is int) else NAN


static func _fog_scale(world: Dictionary) -> float:
	var rig: Variant = world.get("camera_rig")
	if rig is Object:
		var scale: Variant = (rig as Object).get("_fog_scale")
		if scale is float and scale > 0.0:
			return scale
	return 1.0


static func _static_get(e: Dictionary) -> Variant:
	var target: Array = e.get("static", [])
	if target.size() < 2:
		return null
	var script := _script(str(target[0]))
	if script == null:
		_warn_once(str(target[0]), "Grafik-Einstellung %s: %s nicht ladbar" % [e["key"], target[0]])
		return null
	return script.get(str(target[1]))


static func _static_set(e: Dictionary, value: Variant) -> void:
	var target: Array = e.get("static", [])
	if target.size() < 2:
		return
	var script := _script(str(target[0]))
	if script == null or script.get(str(target[1])) == null:
		# fx.gd & Co. ohne diesen Wert (Umbau): Regler bleibt wirkungslos, statt das Spiel anzuhalten
		_warn_once("%s:%s" % target, "Grafik-Einstellung %s: %s.%s fehlt" % [e["key"], target[0], target[1]])
		return
	var current: Variant = script.get(str(target[1]))
	if current is int:
		script.set(str(target[1]), int(value))
	elif current is float:
		script.set(str(target[1]), float(value))
	else:
		script.set(str(target[1]), value)


static func _warn_once(id: String, message: String) -> void:
	if _warned.has(id):
		return
	_warned[id] = true
	push_warning(message)
