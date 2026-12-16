extends RefCounted
## material_library.gd – Erzeugt und teilt alle Materialien (Toon-Shading, Emission-Cache, Shader).

const Config = preload("res://scripts/config.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
const HOLO_SHADER := preload("res://shaders/holo_billboard.gdshader")
const PROJECTION_SHADER := preload("res://shaders/holo_projection.gdshader")
const HOLOGRAM_SHADER := preload("res://shaders/hologram.gdshader")
const FACADE_SHADER := preload("res://shaders/facade.gdshader")
const CAR_GLASS_SHADER := preload("res://shaders/car_glass.gdshader")
const VIDEO_SHADER := preload("res://shaders/video_screen.gdshader")
const POSTER_SHADER := preload("res://shaders/ad_poster.gdshader")
const FIGURE_SHADER := preload("res://shaders/holo_figure.gdshader")
const AdVideos = preload("res://scripts/data/ad_videos.gd")
const AdPosters = preload("res://scripts/data/ad_posters.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const STREET_SHADER := preload("res://shaders/street_surface.gdshader")
const ROOF_SHADER := preload("res://shaders/roof_surface.gdshader")
const WIND_SHADER := preload("res://shaders/wind_sway.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")
const CONE_SHADER := preload("res://shaders/interior_cone.gdshader")
const SCREEN_SHADER := preload("res://shaders/interior_screen.gdshader")
const LED_SHADER := preload("res://shaders/status_led.gdshader")
const HAIR_SHADER := preload("res://shaders/hair_strands.gdshader")
const FACE_SHADER := preload("res://shaders/face_marks.gdshader")
const HEAD_SHADER := preload("res://shaders/head_skin.gdshader")
const BODY_SHADER := preload("res://shaders/body_skin.gdshader")

var ground: ShaderMaterial    # Fahrbahn (street_surface.gdshader)
var sidewalk: ShaderMaterial  # Gehweg-Platten (street_surface.gdshader)
var roof: Material          # Dachplatten, Kübel, Balkonplatten – roof_surface.gdshader; NICHT als StandardMaterial3D typisieren
var metal: StandardMaterial3D
var facades: Array[ShaderMaterial] = []
## Ein Material JE BILD für die ganze Stadt (siehe poster/holo_figure). Der Wert darf null sein:
## Dann fehlt die Bilddatei, und der Aufrufer baut wie bisher Holo-Grafik oder Video.
var _poster_cache := {}
var _figure_cache := {}

## Fassadenstil und Grundton je Bautyp (V2). Das MUSTER entscheidet, ob man den Bau aus 100 m Entfernung
## einordnet; der Ton färbt nur Wand und Lichtschlitze leicht ein. Typen ohne Eintrag (Ripperdoc, Arkade,
## Nudelbar, Pfandhaus) sind zu klein für eine eigene Fassade und nehmen weiter die des Viertels.
const TYPE_FACADES := {
	"turm": {"style": ProceduralTextures.FACADE_BANDS, "tint": Color(0.45, 0.72, 1.0)},
	"wohnsilo": {"style": ProceduralTextures.FACADE_GRID, "tint": Color(1.0, 0.72, 0.38)},
	"kaufhaus": {"style": ProceduralTextures.FACADE_PANEL, "tint": Color(1.0, 0.55, 0.15)},
	"klinik": {"style": ProceduralTextures.FACADE_GRID, "tint": Color(0.72, 0.88, 1.0)},
	"datenfestung": {"style": ProceduralTextures.FACADE_PANEL, "tint": Color(0.25, 0.42, 0.55)},
	"stripclub": {"style": ProceduralTextures.FACADE_PANEL, "tint": Color(1.0, 0.12, 0.6)},
}

## Eigener Seed für die Bautyp-Fassaden. Er MUSS vom Stadt-RNG getrennt bleiben: aus dem würfelt _init(),
## noch bevor der BuildContext steht – ein zusätzlicher Zug dort verschöbe jedes danach gebaute Haus.
## Freier Offset (belegt sind 7001, 7103, 7211, 7331, 7717, 7823, 7919, 4242, 8081, 8117, 8231).
const TYPE_FACADE_SEED := 8353

## VERFALL der Kleinteile (Config.PROP_GRIME): Solange das Flag steht (city_builder schaltet es fuer die Dauer des Stadtbaus
## ein), tragen alle make()-Materialien eine Schmutztextur in Weltkoordinaten (assets/grunge_albedo.res, Triplanar).
## Nur fuer UNBEWEGTES: Ein bewegter Koerper schwimmt durch ein Weltmuster. Waffen, Dropship, Figuren entstehen nach dem
## Stadtbau und bleiben sauber – sie rufen make() erst auf, wenn das Flag wieder aus ist.
var grime_props := false
var _grime_albedo: Texture2D
var _interior_grime_masks := {}   # Stärke des Innenraum-Schmutzes -> 1x1-Maske (_interior_grime)
var _emissive_cache := {}
var _pool_cache := {}       # Lichtlachen unter Reklamen (light_pool), je Farbe eines
## LICHTLACHEN MIT SPUR (Config.WET_POOL_STREAKS, shaders/light_pool_streak.gdshader): die Lachen der Straße, die bei
## Nässe eine Spur zur Kamera ziehen. Sie stehen auch in _pool_cache; diese Liste führt nur Nässe und Stärke nach.
var _pool_streaks: Array[ShaderMaterial] = []
var _pool_streak_scale := 1.0   # Regler „Wet light trails“ (graphics_settings wet_gloss)
var _car_wet_scale := 1.0       # Stärke der nassen Wagen (set_car_wet_strength; 0 = wie Config.WET_CARS false)
var _make_cache := {}   # gleiche Farbe/Rauheit/Metall -> dasselbe Material (der Renderer fasst gleiche Teile zusammen)
var _sidewalk_cache := {}
var _wind_cache := {}   # Material je Farbe/Pivot/Ausschlag – wie _make_cache: NICHT nachträglich ändern
var _car_glass_cache := {}
var _type_facade_cache := {}  # Bautyp -> Fassadenmaterial; wie alle Caches: NICHT nachträglich ändern
var _surface_tex := {}        # Innenraum-Oberflächen (procedural_textures.interior_surface), je Art eine
var _ground_shadow: StandardMaterial3D
## WETTER-REGISTRY: private ShaderMaterials mit den Uniforms "wetness" (0..1) und "rain_ripples" (0..1), die
## weather.gd über set_street_wetness mitziehen soll (Dachplatten, Rasen, Wege, Decks, Wahrzeichen-Böden).
## ground/sidewalk/_sidewalk_cache stehen NICHT darin – set_street_wetness geht sie weiter explizit durch.
## Andere Bauskripte tragen ihre Materialien nur hinter `if mats.has_method("register_weather")` ein.
## Die Bibliothek lebt je Stadtbau (RefCounted); die Liste stirbt mit ihr, nichts muss ausgetragen werden.
var _weather_materials: Array[ShaderMaterial] = []
var _last_wet := 1.0       # zuletzt gesetzte Nässe – weather._wetness startet bei 1.0, wie die Shader-Vorgaben
var _last_ripples := 1.0


func _init(rng: RandomNumberGenerator) -> void:
	# Straßen im Syndicate-Wars-Stil: körniger Asphalt mit Pfützen, Rinnstein, Linien, neongrüne Zebrastreifen;
	# Gehwege aus Betonplatten. Alles zeichnet der Shader in Weltkoordinaten.
	var puddles := ProceduralTextures.puddle_mask(Config.CITY_SEED)
	var grain := ProceduralTextures.grain(Config.CITY_SEED + 7)
	ground = _street_material(false, grain, puddles)
	sidewalk = _street_material(true, grain, puddles)
	# Dachplatten (und alles andere mit materials.roof): Bitumenbahnen, Nähte, Teerflicken, Korn und Pfützen
	# aus DERSELBEN Maske wie die Straße. Keine RNG-Züge – die Fassadenschleife unten bleibt unverschoben.
	var roof_mat := _roof_material(grain, puddles)
	roof = roof_mat
	register_weather(roof_mat)
	metal = make(Color(0.3, 0.3, 0.34), 0.4, 0.8)

	# Pro Neonfarbe zwei Fassaden: Wohnhaus (Einzelfenster) und Büro (Fensterbänder).
	# Reihenfolge und Zahl der Würfe hier NICHT anfassen: districts.gd indiziert diese Liste, und jeder
	# zusätzliche Zug aus dem Stadt-RNG verschiebt jedes danach gebaute Haus.
	for tint: Color in Config.NEON_COLORS:
		for style: String in [ProceduralTextures.FACADE_WINDOWS, ProceduralTextures.FACADE_BANDS]:
			facades.append(_facade_material(ProceduralTextures.facade(rng, tint, style), style))


## Fassaden-Shader auf ein Texturtripel setzen (shaders/facade.gdshader: Weltkoordinaten, spiegelndes Glas).
## pane_size muss zum Muster passen – der Shader nummeriert danach die Scheiben (Lichtsignatur, Bruchstellen).
static func _facade_material(tex: Array[ImageTexture], style: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FACADE_SHADER
	mat.set_shader_parameter("albedo_tex", tex[0])
	mat.set_shader_parameter("emission_tex", tex[1])
	mat.set_shader_parameter("surface_tex", tex[2])
	mat.set_shader_parameter("pane_size", Vector2(16.0, 32.0) if style == ProceduralTextures.FACADE_BANDS else Vector2(32.0, 32.0))
	# STRASSENSCHEIN AM TURMFUSS (Uniform street_wash, Shader-Vorgabe 0 = aus): Stärke aus Config, mit SSIL oder SDFGI gedämpft
	# (dort färbt echtes Streulicht die Wand schon). Bei Schalter AUS 0.0. Der Regler „Street glow on towers“
	# (graphics_settings) führt den Wert auf allen Fassaden nach (all_facades).
	mat.set_shader_parameter("street_wash", Config.tower_wash_level(Config.TOWER_STREET_WASH_STRENGTH,
		Config.SSIL or Config.GLOBAL_ILLUMINATION))
	return mat


## (V2) Fassade zum Bautyp, oder null, wenn der Typ keine eigene braucht – dann nimmt der Aufrufer wie
## bisher BuildContext.pick_facade(). Ein Typ bekommt GENAU EIN Material, egal wie viele Häuser dieser
## Sorte stehen; es entsteht beim ersten Aufruf und wandert in den Cache.
## Die Textur würfelt ein eigener RNG mit festem Seed je Typ, nie der Stadt-RNG.
func facade_for(type_key: String) -> ShaderMaterial:
	if not TYPE_FACADES.has(type_key):
		return null
	if _type_facade_cache.has(type_key):
		return _type_facade_cache[type_key]
	var spec: Dictionary = TYPE_FACADES[type_key]
	var style: String = spec["style"]
	var tint: Color = spec["tint"]
	var rng := RandomNumberGenerator.new()
	rng.seed = TYPE_FACADE_SEED + hash(type_key)
	var mat := _facade_material(ProceduralTextures.facade(rng, tint, style), style)
	_type_facade_cache[type_key] = mat
	return mat


## Alle Fassadenmaterialien der Stadt, auch die der Bautypen – für Regler, die ein Uniform auf allen
## setzen wollen (graphics_panel.gd kennt bisher nur "facades").
func all_facades() -> Array[ShaderMaterial]:
	var all: Array[ShaderMaterial] = []
	all.append_array(facades)
	for mat: ShaderMaterial in _type_facade_cache.values():
		all.append(mat)
	return all


func _street_material(is_sidewalk: bool, grain: Texture2D, puddles: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = STREET_SHADER
	mat.set_shader_parameter("sidewalk", is_sidewalk)
	mat.set_shader_parameter("grain_tex", grain)
	mat.set_shader_parameter("puddle_tex", puddles)
	mat.set_shader_parameter("block_spacing", Config.BLOCK_SPACING)
	mat.set_shader_parameter("street_half_width", (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0)
	mat.set_shader_parameter("street_limit", Config.half_blocks() * Config.BLOCK_SPACING)
	mat.set_shader_parameter("crosswalk_offset", Config.CROSSWALK_OFFSET)
	mat.set_shader_parameter("crosswalk_width", Config.CROSSWALK_WIDTH)
	mat.set_shader_parameter("sidewalk_half", Config.SIDEWALK_SIZE / 2.0)
	mat.set_shader_parameter("track_inner", Config.LANE_OFFSET - 0.95)
	mat.set_shader_parameter("track_outer", Config.LANE_OFFSET + 0.95)
	mat.set_shader_parameter("patch_lane", 2.0 * Config.LANE_OFFSET)
	return mat


## DACHPLATTEN-Material (shaders/roof_surface.gdshader): Bitumenbahnen mit Nähten, Teerflicken, Korn und
## Pfützen, in denen sich das Neon spiegelt. EIN Material für alle rund 1.000 Platten plus Kübel, Balkonplatten,
## Schildrücken und Türblätter (der Renderer fasst sie weiter zusammen; Seiten zeigen nur Korn). Korn und
## Pfützenmaske sind dieselben Texturen wie auf der Straße, damit Dach und Fahrbahn im selben Regen dieselben
## Pfützen zeigen; die Nässe kommt über register_weather. Vorgaben wetness/rain_ripples 1.0 wie street_surface.
static func _roof_material(grain: Texture2D, puddles: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ROOF_SHADER
	mat.set_shader_parameter("grain_tex", grain)
	mat.set_shader_parameter("puddle_tex", puddles)
	mat.set_shader_parameter("base_color", Color(0.20, 0.20, 0.24))   # angehoben gegenüber 0.16/0.16/0.19: sonst frisst die Palette alles
	mat.set_shader_parameter("side_color", Color(0.16, 0.16, 0.19))
	mat.set_shader_parameter("strip_width", 1.0)
	mat.set_shader_parameter("seam", 0.12)
	mat.set_shader_parameter("patch_strength", 1.0)
	mat.set_shader_parameter("self_glow", 0.22)
	mat.set_shader_parameter("wetness", 1.0)
	mat.set_shader_parameter("rain_ripples", 1.0)
	return mat


## Material für Teile, die im Wind schwingen (Baumkronen, Dachbanner). Die Bewegung macht der
## Vertex-Shader, sie kostet also keine Bildzeit auf der CPU – und genau die ist hier der Flaschenhals.
##   pivot:  Höhe im Mesh, ab der es sich bewegt (Unterkante beim Baum, Oberkante beim hängenden Banner)
##   hang:   false = biegt sich nach oben weg, true = hängt und schwingt nach unten
## Gleiche Werte liefern DASSELBE Material – das Ergebnis nicht nachträglich verändern.
func wind(color: Color, pivot: float, sway: float, hang := false, roughness := 0.8) -> ShaderMaterial:
	var key := "%s|%.2f|%.3f|%s|%.2f" % [color.to_html(), pivot, sway, hang, roughness]
	if _wind_cache.has(key):
		return _wind_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = WIND_SHADER
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("roughness_value", roughness)
	mat.set_shader_parameter("pivot_y", pivot)
	mat.set_shader_parameter("hang", 1.0 if hang else 0.0)
	mat.set_shader_parameter("sway", sway)
	mat.set_shader_parameter("wind_speed", Config.WIND_SPEED)
	mat.set_shader_parameter("wind_strength", Config.WIND_STRENGTH)
	_wind_cache[key] = mat
	return mat


## LAUB (shaders/foliage.gdshader): Baumkronen, Büsche, Topfpflanzen. Der Shader schneidet Büschel aus der
## Kugel, stört die Normalen aus demselben Rauschen und färbt unten dunkel, oben hell – aus dem grünen Ball
## wird eine Krone, ohne ein einziges zusätzliches Dreieck. sway > 0 lässt sie im Wind schwingen (wie
## materials.wind), pivot ist die Höhe, ab der sie sich bewegt, clump die Zahl der Büschel je Meter.
## Die Materialien liegen im WIND-Cache, damit set_wind() ihre Windstärke mitzieht.
## shape = Stärke der Verformung (0 = Kugel wie früher, 1 = volle Verjüngung, Buckel und Neigung).
func foliage(color: Color, sway := 0.0, pivot := 0.0, glow := 0.0, clump := 2.6, shape := 1.0) -> ShaderMaterial:
	var key := "leaf|%s|%.3f|%.2f|%.2f|%.1f|%.2f" % [color.to_html(), sway, pivot, glow, clump, shape]
	if _wind_cache.has(key):
		return _wind_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE_SHADER
	# Zwei Töne aus EINER Farbe: die beschattete Unterseite dunkler, die Oberseite heller.
	mat.set_shader_parameter("albedo", color.darkened(0.35))
	mat.set_shader_parameter("albedo_top", color.lightened(0.28))
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("clump_scale", clump)
	mat.set_shader_parameter("taper", 0.38 * shape)
	mat.set_shader_parameter("lobes", 0.26 * shape)
	mat.set_shader_parameter("lean", 0.12 * shape)
	mat.set_shader_parameter("shape_variation", 0.42 * shape)
	mat.set_shader_parameter("pivot_y", pivot)
	mat.set_shader_parameter("sway", sway)
	mat.set_shader_parameter("wind_speed", Config.WIND_SPEED)
	mat.set_shader_parameter("wind_strength", Config.WIND_STRENGTH)
	_wind_cache[key] = mat
	return mat


## Windstärke aller schwingenden Teile setzen (weather.gd: bei Regen weht es stärker).
func set_wind(strength: float) -> void:
	for mat: ShaderMaterial in _wind_cache.values():
		mat.set_shader_parameter("wind_strength", strength)


## Nässe aller Straßen-, Gehweg- und Dachflächen setzen (weather.gd, nur bei Wertänderung während der
## 18 s Anstieg / 75 s Trocknung). Die Platz-Varianten aus sidewalk_variant sind DUPLIKATE und teilen ihre
## Uniforms nicht – sie müssen deshalb einzeln nachgezogen werden; dazu alles aus register_weather.
##   wet:     0 = trocken, 1 = nach kräftigem Regen (Pfützen wachsen, Belag wird dunkel und glatt)
##   ripples: Stärke der Einschlagringe, folgt direkt der Regenstärke
func set_street_wetness(wet: float, ripples: float) -> void:
	_last_wet = wet
	_last_ripples = ripples
	for mat: ShaderMaterial in [ground, sidewalk] + _sidewalk_cache.values():
		mat.set_shader_parameter("wetness", wet)
		mat.set_shader_parameter("rain_ripples", ripples)
	for mat: ShaderMaterial in _weather_materials:
		mat.set_shader_parameter("wetness", wet)
		mat.set_shader_parameter("rain_ripples", ripples)
	_update_pool_streaks()
	_update_car_wetness()
	# Rinnsale auf den Scheiben (facade.gdshader) laufen mit derselben Nässe – auf ALLEN Fassaden, auch den
	# Bautyp-Fassaden aus facade_for() (die bekamen über die Liste "facades" allein nie Regen).
	# all_facades() legt je Aufruf ein Array an: nur hinter dem Wertänderungs-Gatter von weather.gd aufrufen.
	if Config.FACADE_RAIN:
		for facade: ShaderMaterial in all_facades():
			facade.set_shader_parameter("wetness", wet)


## Ein privates ShaderMaterial mit den Uniforms "wetness" und "rain_ripples" an das Wetter hängen: Es bekommt
## sofort den zuletzt gesetzten Stand und ab dann jede Änderung aus set_street_wetness. Nie ein Cache-Material
## (make/emissive/wind/foliage/surface) eintragen – die teilen sich alle Aufrufer. Aufruf aus anderen
## Bauskripten nur hinter `if mats.has_method("register_weather")`, damit sie auch ohne Registry laufen.
func register_weather(mat: ShaderMaterial) -> void:
	if mat == null or mat.shader == null or _weather_materials.has(mat):
		return
	_weather_materials.append(mat)
	mat.set_shader_parameter("wetness", _last_wet)
	mat.set_shader_parameter("rain_ripples", _last_ripples)


## Gehweg-Material mit eigenem Pflasterton (je Viertel) – und für Wahrzeichen-Plätze über mehrere Blöcke mit Bordstein
## am Plattenrand statt im Blockraster (plaza_half > 0). Gleiche Werte liefern dasselbe Material.
func sidewalk_variant(slab_color: Color, plaza_center := Vector2.ZERO, plaza_half := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%.1f" % [slab_color.to_html(), plaza_center, plaza_half]
	if _sidewalk_cache.has(key):
		return _sidewalk_cache[key]
	var mat: ShaderMaterial = sidewalk.duplicate()
	mat.set_shader_parameter("slab_color", slab_color)
	mat.set_shader_parameter("curb_color", slab_color.darkened(0.35))
	mat.set_shader_parameter("plaza_center", plaza_center)
	mat.set_shader_parameter("plaza_half", plaza_half)
	_sidewalk_cache[key] = mat
	return mat


## Standard-Material, bei aktivem Cartoon-Look mit Toon-Shading. Gleiche Werte liefern DASSELBE Material (Farbe auf
## 1/64 gerundet) – deshalb das Ergebnis nicht nachträglich verändern; für beidseitige Flächen double_sided setzen.
func make(color: Color, roughness := 0.8, metallic := 0.0, double_sided := false) -> StandardMaterial3D:
	var grimy := grime_props and Config.PROP_GRIME and color.a >= 0.99
	var key := "%d|%d|%d|%d|%.2f|%.2f|%s|%s" % [roundi(color.r * 64.0), roundi(color.g * 64.0), roundi(color.b * 64.0),
		roundi(color.a * 64.0), roughness, metallic, double_sided, grimy]
	var cached: StandardMaterial3D = _make_cache.get(key)
	if cached != null:
		return cached
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	if grimy:
		if _grime_albedo == null:
			_grime_albedo = load("res://assets/grunge_albedo.res") as Texture2D
		if _grime_albedo != null:
			mat.albedo_texture = _grime_albedo
			set_world_triplanar(mat, 0.4)   # eine Wiederholung auf 2,5 m
	_make_cache[key] = mat
	return mat


## Getönte, spiegelnde Autoscheibe (shaders/car_glass.gdshader). Gleiche Tönung wird wiederverwendet.
func car_glass(tint: Color) -> ShaderMaterial:
	if not _car_glass_cache.has(tint):
		var mat := ShaderMaterial.new()
		mat.shader = CAR_GLASS_SHADER
		mat.set_shader_parameter("tint", tint)
		_car_glass_cache[tint] = mat
	return _car_glass_cache[tint]


## Werbevideo-Bildschirm (shaders/video_screen.gdshader). index: Eintrag in AdVideos.VIDEOS,
## time_offset: Startpunkt im Video in Sekunden. Null, wenn die Atlas-Textur fehlt.
func video(index: int, time_offset: float) -> ShaderMaterial:
	var entry: Dictionary = AdVideos.VIDEOS[index % AdVideos.VIDEOS.size()]
	var atlas := TextureLoader.load_texture(entry["atlas"])
	if atlas == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = VIDEO_SHADER
	_set_video_parameters(mat, entry, atlas)
	mat.set_shader_parameter("time_offset", time_offset)
	mat.set_shader_parameter("brightness", Config.VIDEO_BRIGHTNESS)
	return mat


## Eine Projektion (projection()) auf ein Werbevideo umschalten. false, wenn die Atlas-Textur fehlt.
func use_video_on_projection(mat: ShaderMaterial, index: int, time_offset: float) -> bool:
	var entry: Dictionary = AdVideos.VIDEOS[index % AdVideos.VIDEOS.size()]
	var atlas := TextureLoader.load_texture(entry["atlas"])
	if atlas == null:
		return false
	_set_video_parameters(mat, entry, atlas)
	mat.set_shader_parameter("use_video", true)
	mat.set_shader_parameter("video_time_offset", time_offset)
	mat.set_shader_parameter("video_brightness", Config.PROJECTION_VIDEO)
	return true


static func _set_video_parameters(mat: ShaderMaterial, entry: Dictionary, atlas: Texture2D) -> void:
	mat.set_shader_parameter("atlas", atlas)
	mat.set_shader_parameter("frame_count", entry["frames"])
	mat.set_shader_parameter("columns", AdVideos.COLUMNS)
	mat.set_shader_parameter("rows", entry["rows"])
	mat.set_shader_parameter("fps", entry["fps"])


## Selbstleuchtendes Material (Glow). Gleiche Farbe/Stärke wird wiederverwendet.
func emissive(color: Color, energy: float) -> StandardMaterial3D:
	# Farbe auf 1/32 und Stärke auf 0,25 gerundet: sehr ähnliche Leuchtfarben teilen sich ein Material, sonst käme
	# je Aufrufstelle ein eigenes (die Stadt hätte über 900 statt gut 200 Leuchtmaterialien = Draw Calls).
	var key := "%d|%d|%d|%d" % [roundi(color.r * 32.0), roundi(color.g * 32.0), roundi(color.b * 32.0), roundi(energy * 4.0)]
	if _emissive_cache.has(key):
		return _emissive_cache[key]
	# Bewusst ein eigenes Material und NICHT make(Color.BLACK, ...): make() liefert ein gemeinsames Objekt aus
	# seinem Cache. Ginge emissive() darüber, würden sich alle Leuchtteile der Stadt EIN Material teilen, und die
	# letzte angefragte Farbe würde alle anderen umfärben (genau dieser Fehler hat lange alles gleichfarbig gemacht).
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.roughness = 0.5
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_emissive_cache[key] = mat
	return mat


## Animierte Holo-Werbetafel (Shader: shaders/holo_billboard.gdshader).
## content: 0 Porträt, 1 Produkt, 2 Logo, 3 Laufschrift, 4 Auge (siehe shaders/holo_content.gdshaderinc).
## time_offset verschiebt die Animation, damit nicht alle Tafeln im Gleichtakt laufen.
func holo(color_a: Color, color_b: Color, content := 0, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HOLO_SHADER
	mat.set_shader_parameter("brightness", Config.SCREEN_BRIGHTNESS)
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("content", content)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


## Durchscheinende, schwebende Projektion, Inhalte wie bei holo().
##   billboard:   true = immer zur Kamera gedreht, false = fest in der Welt ausgerichtet
##   turn_period: > 0 = dreht sich alle turn_period Sekunden um 90° weiter
func projection(color_a: Color, color_b: Color, content: int, intensity := 1.8, time_offset := 0.0,
		billboard := true, turn_period := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PROJECTION_SHADER
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("content", content)
	mat.set_shader_parameter("intensity", intensity * Config.PROJECTION_FACTOR)
	mat.set_shader_parameter("time_offset", time_offset)
	mat.set_shader_parameter("billboard", billboard)
	mat.set_shader_parameter("turn_period", turn_period)
	return mat


## STANDBILD-PLAKAT (ad_posters.POSTERS) für eine Werbefläche. EIN Material je Bild für die ganze Stadt:
## Seitenverhältnis und Flackertakt der einzelnen Tafel kommen als instance uniform dazu
## (MeshInstance3D.set_instance_shader_parameter) – sonst hätte jede Tafel ihr eigenes Material und
## damit ihren eigenen Draw Call, bei 200 Tafeln also 200 statt einem.
## null = Bilddatei fehlt; der Aufrufer baut dann weiter Holo-Grafik oder Video.
func poster(index: int) -> ShaderMaterial:
	if AdPosters.POSTERS.is_empty():
		return null
	var key := index % AdPosters.POSTERS.size()
	if _poster_cache.has(key):
		return _poster_cache[key]
	var entry: Dictionary = AdPosters.POSTERS[key]
	var texture := TextureLoader.load_texture(String(entry["image"]))
	var mat: ShaderMaterial = null
	if texture != null:
		mat = ShaderMaterial.new()
		mat.shader = POSTER_SHADER
		mat.set_shader_parameter("poster", texture)
		mat.set_shader_parameter("poster_aspect", float(entry["aspect"]))
		mat.set_shader_parameter("brightness", float(entry.get("brightness", Config.POSTER_BRIGHTNESS)))
		mat.set_shader_parameter("crop_bias", float(entry.get("crop_bias", 0.35)))
		for curve: String in ["mid_lift", "saturation", "black_level"]:
			if entry.has(curve):   # sonst gilt der Standard im Shader
				mat.set_shader_parameter(curve, float(entry[curve]))
	_poster_cache[key] = mat
	return mat


## FREIGESTELLTE FIGUR (ad_posters.HOLO_FIGURES) als Hologramm: Das Bild hat einen weißen Hintergrund,
## den der Shader wegschneidet (holo_figure.gdshader). Wie poster(): ein Material je Bild, null wenn
## die Datei fehlt.
func holo_figure(index: int) -> ShaderMaterial:
	if AdPosters.HOLO_FIGURES.is_empty():
		return null
	var key := index % AdPosters.HOLO_FIGURES.size()
	if _figure_cache.has(key):
		return _figure_cache[key]
	var entry: Dictionary = AdPosters.HOLO_FIGURES[key]
	var texture := TextureLoader.load_texture(String(entry["image"]))
	var mat: ShaderMaterial = null
	if texture != null:
		mat = ShaderMaterial.new()
		mat.shader = FIGURE_SHADER
		mat.set_shader_parameter("figure", texture)
		mat.set_shader_parameter("tint", entry.get("tint", Color(1.0, 0.25, 0.55)))
		mat.set_shader_parameter("tint_strength", float(entry.get("tint_strength", 0.4)))
		mat.set_shader_parameter("intensity", float(entry.get("intensity", 1.6)) * Config.PROJECTION_FACTOR)
		if bool(entry.get("keyed", false)):
			# Schon freigestellt (Alpha): Der Weiß-Key fräße sonst weiße Fächerstreben und Blüten aus der Figur
			mat.set_shader_parameter("key_lum", 2.0)
	_figure_cache[key] = mat
	return mat


## HIMMELSWERBUNG: ein Plakatbild (ad_posters.POSTERS) als Holo-Projektion, zur Kamera gedreht
## (holo_projection.gdshader, use_image). Je Projektor ein eigenes Material – es sind nur ein paar, und der
## Leuchtrahmen trägt die Farbe seines Projektors. null = Bilddatei fehlt.
func sky_image(index: int, color: Color, time_offset: float) -> ShaderMaterial:
	if AdPosters.POSTERS.is_empty():
		return null
	var entry: Dictionary = AdPosters.POSTERS[index % AdPosters.POSTERS.size()]
	var texture := TextureLoader.load_texture(String(entry["image"]))
	if texture == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = PROJECTION_SHADER
	mat.set_shader_parameter("color_a", color)
	mat.set_shader_parameter("color_b", color.darkened(0.6))
	mat.set_shader_parameter("intensity", Config.SKY_IMAGE_INTENSITY)
	mat.set_shader_parameter("time_offset", time_offset)
	mat.set_shader_parameter("billboard", true)
	mat.set_shader_parameter("use_image", true)
	mat.set_shader_parameter("image", texture)
	mat.set_shader_parameter("image_brightness", float(entry.get("sky_brightness", 1.0)))
	_sky_write(mat, color)
	return mat


## Zeilenweises Schreiben und Nahblende für ein Himmelsbild (holo_projection / holo_figure).
static func _sky_write(mat: ShaderMaterial, color: Color) -> void:
	mat.set_shader_parameter("write_period", Config.SKY_WRITE_PERIOD)
	mat.set_shader_parameter("write_time", Config.SKY_WRITE_TIME)
	mat.set_shader_parameter("write_lines", Config.SKY_WRITE_LINES)
	mat.set_shader_parameter("write_cols", Config.SKY_WRITE_COLS)
	mat.set_shader_parameter("write_color", color.lerp(Color.WHITE, 0.55))
	mat.set_shader_parameter("near_fade", Config.SKY_NEAR_FADE)


## Die freigestellte Figur als Himmelsbild: eigenes Material (die Club-Figuren teilen sich das gecachte), mit
## Schreibtakt, Nahblende und derselben Uhr wie der Strahl. null = Bilddatei fehlt.
func sky_figure(index: int, color: Color, time_offset: float) -> ShaderMaterial:
	var shared := holo_figure(index)
	if shared == null:
		return null
	var mat := shared.duplicate() as ShaderMaterial
	mat.set_shader_parameter("time_offset", time_offset)
	_sky_write(mat, color)
	return mat


## Durchscheinendes 3D-Hologramm mit leuchtenden Kanten; dreht sich um die senkrechte Achse.
func hologram(color: Color, intensity := 2.5, spin_speed := 0.6, tilt := 0.0, time_offset := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HOLOGRAM_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("spin_speed", spin_speed)
	mat.set_shader_parameter("tilt", tilt)
	mat.set_shader_parameter("time_offset", time_offset)
	return mat


## Figuren-Material: wie make(), aber mit leichtem Eigenleuchten und Randlicht. Personen tragen kein
## eigenes Licht; in der dunklen Stadt würden dunkle Kleidungsfarben sonst mit dem Boden verschmelzen.
## Das Leuchten bleibt unter der Glow-Schwelle, die Figuren "strahlen" also nicht, sie bleiben nur lesbar.
func character(color: Color, roughness := 0.75, metallic := 0.0, double_sided := false) -> StandardMaterial3D:
	var key := "chr_%s_%.2f_%.2f_%s" % [color, roughness, metallic, double_sided]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(Config.CHARACTER_LIGHTEN)
	mat.roughness = roughness
	mat.metallic = metallic
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = Config.CHARACTER_GLOW
	mat.rim_enabled = true      # heller Saum an den Silhouettenkanten
	mat.rim = 0.7
	mat.rim_tint = 0.4
	_make_cache[key] = mat
	return mat


## HAAR-Material mit Strähnen (hair_strands.gdshader; Nutzerwunsch 2026-10-08: „die Haare strähniger“). Ersetzt für Haare das
## Figurenmaterial character(): gleiche aufgehellte Albedo, gleiches Eigenleuchten und Randlicht, nur dass Helligkeit und Glanz
## je Strähne schwanken. style "" = Haube/Bob/Kappe, "long" / "mane" / "ponytail" = die hängenden Teile (ausgefranste Spitzen,
## Strähnenzahl und Achse je Frisur; Maße wie figure_meshes.HAIR_*_RINGS). Die Marken am Material (hair_color, hair_rough,
## hair_strands, hair_src) liest soft_coat.setup_hair für den weichen Haarstoff.
const HAIR_STYLES := {
	"": {"strands": 22.0, "tips": Vector2.ZERO, "axis": Vector2.ZERO},
	"long": {"strands": 22.0, "tips": Vector2(0.06, -0.38), "axis": Vector2.ZERO},
	"mane": {"strands": 26.0, "tips": Vector2(0.04, -0.35), "axis": Vector2.ZERO},
	"ponytail": {"strands": 9.0, "tips": Vector2(0.04, -0.29), "axis": Vector2(0.0, 0.13)},
}


func hair(color: Color, roughness := 0.8, style := "") -> ShaderMaterial:
	var key := "hair_%s_%.2f_%s" % [color, roughness, style]
	if _make_cache.has(key):
		return _make_cache[key]
	var profile: Dictionary = HAIR_STYLES.get(style, HAIR_STYLES[""])
	var mat := ShaderMaterial.new()
	mat.shader = HAIR_SHADER
	var albedo := color.lightened(Config.CHARACTER_LIGHTEN)
	mat.set_shader_parameter("hair_color", albedo)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("glow", Config.CHARACTER_GLOW)
	mat.set_shader_parameter("strands", float(profile["strands"]))
	mat.set_shader_parameter("tips", profile["tips"])
	mat.set_shader_parameter("axis", profile["axis"])
	mat.set_meta("hair_src", color)
	mat.set_meta("hair_color", albedo)
	mat.set_meta("hair_rough", roughness)
	mat.set_meta("hair_strands", float(profile["strands"]))
	_make_cache[key] = mat
	return mat


## Gesicht der Figuren (figure_meshes.face_marks): EIN Material für alle, shaders/face_marks.gdshader malt Augen,
## Brauen und Mund und MULTIPLIZIERT damit die Haut darunter – ohne Aufhellung, Eigenleuchten und Randlicht von
## character() (die machten die "schwarzen" Augen zu blassblauen Punkten) und ohne eigenes Licht: Heller als die
## Haut wird nichts, die Glow-Schwelle bleibt unberührt. Transparent-Pass, wirft keinen Schatten.
func face_paint() -> ShaderMaterial:
	var cached: ShaderMaterial = _make_cache.get("face_paint")
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = FACE_SHADER
	_make_cache["face_paint"] = mat
	return mat


## ECHTE KÖPFE (Config.REAL_HEADS, figure_meshes.real_part): EIN Material für alle Köpfe (shaders/head_skin.gdshader). Die
## Hautfarbe setzt der Builder je Figur als Instanz-Uniform skin_tone (lineare Albedo von character(skin) – derselbe Ton wie die
## Hände); Augen, Brauen, Lippen und Verdeckung stehen in der Punktfarbe des Netzes. Kein Materialwechsel je Hautton.
func head_skin() -> ShaderMaterial:
	var cached: ShaderMaterial = _make_cache.get("head_skin")
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = HEAD_SHADER
	mat.set_shader_parameter("glow", Config.CHARACTER_GLOW)
	_make_cache["head_skin"] = mat
	return mat


## ECHTE KÖRPER (Config.REAL_BODIES): EIN Material je Figurenlook für alle Körperteile (shaders/body_skin.gdshader). Die Zonen
## bekommen genau die character()-Materialien, die der Loft-Körper an diesen Stellen trug (skin, Oberteil, Bauch, Unterteil, Oberarm,
## Unterarm, Beine, Stiefel) – Farbe (aufgehellte Albedo), Rauheit, Flecktarn-Textur. pant_end: Beine bedeckt bis (0 nackt … 1 Hose),
## boot_top: Stiefel bis zu dieser Höhe (0 keine). Gleiche Looks teilen das Material (Schlüssel = die Materialien selbst, die sind
## ihrerseits je Farbe gecacht).
## extra (Zivil-Vielfalt, humanoid_builder._civilian_variety): sleeve_end (Ärmel bis t, 1 = lang), neck_v (V-Ausschnitt-Tiefe m),
## pat_top/pat_bot (Vector4: Art 1 Streifen / 2 Karo, Streifen je Meter, Stärke) mit pat_top_col/pat_bot_col.
func body_skin(skin: Material, top: Material, mid: Material, bottom: Material, upper: Material, lower: Material, leg: Material,
		boot: Material, pant_end: float, boot_top: float, extra := {}) -> ShaderMaterial:
	var parts: Array[Material] = [skin, top, mid, bottom, upper, lower, leg, boot]
	var key := "body"
	for m in parts:
		key += "|%d" % (m.get_instance_id() if m != null else 0)
	key += "|%.3f|%.3f|%s" % [pant_end, boot_top, str(extra)]
	var cached: ShaderMaterial = _make_cache.get(key)
	if cached != null:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = BODY_SHADER
	var names := ["skin_col", "top_col", "mid_col", "bottom_col", "upper_col", "lower_col", "leg_col", "boot_col"]
	var rough := PackedFloat32Array([0.6, 0.75, 0.75, 0.7, 0.75, 0.75, 0.7, 0.4])
	var camo := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	for i in parts.size():
		var sm := parts[i] as StandardMaterial3D
		if sm == null:
			continue
		mat.set_shader_parameter(names[i], sm.albedo_color)
		rough[i] = sm.roughness
		if sm.albedo_texture != null and sm.uv1_triplanar:
			camo[i] = 1.0
			mat.set_shader_parameter("camo_tex", sm.albedo_texture)
	mat.set_shader_parameter("rough_a", Vector4(rough[1], rough[2], rough[3], rough[6]))
	mat.set_shader_parameter("rough_b", Vector4(rough[4], rough[5], rough[7], rough[0]))
	mat.set_shader_parameter("camo_a", Vector4(camo[1], camo[2], camo[3], camo[6]))
	mat.set_shader_parameter("camo_b", Vector4(camo[4], camo[5], 0.0, 0.0))
	mat.set_shader_parameter("pant_end", pant_end)
	mat.set_shader_parameter("boot_top", boot_top)
	mat.set_shader_parameter("glow", Config.CHARACTER_GLOW)
	for pname: String in extra:
		mat.set_shader_parameter(pname, extra[pname])
	_make_cache[key] = mat
	return mat


## Tarnanzug (Miliz): Flecktarn aus vier Farben [Grund, Flecken, Flecken, Schatten], sonst wie character() mit
## Eigenleuchten und Randlicht (das Leuchten folgt dem Muster). Das Muster liegt triplanar in OBJEKT-Koordinaten –
## die Figuren-Meshes haben keine UVs, und in Weltkoordinaten würde es beim Laufen über den Stoff wandern. Jedes
## Körperteil bekommt so sein eigenes Fleckbild, wie zugeschnittene Stoffbahnen.
func camo(colors: Array, roughness := 0.8) -> StandardMaterial3D:
	var key := "camo_%s_%.2f" % [str(colors), roughness]
	if _make_cache.has(key):
		return _make_cache[key]
	var tex := _camo_texture(colors)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = roughness
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_texture = tex
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission_energy_multiplier = Config.CHARACTER_GLOW
	mat.rim_enabled = true
	mat.rim = 0.7
	mat.rim_tint = 0.4
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_triplanar_sharpness = 4.0  # sonst verschmieren die Flecken an schrägen Flächen
	# eine Kachel ≈ 1 m, Flecken ≈ 25–35 cm: groß genug, dass man das Muster auch aus der Spielhöhe (Zoom 36)
	# noch erkennt – kleinere Flecken mittelt schon die Mipmap zu einem einheitlichen Oliv
	mat.uv1_scale = Vector3.ONE * 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_make_cache[key] = mat
	return mat


## Nahtlose Flecktarn-Kachel (128 px) aus zwei Rauschfeldern: Grundfarbe, zwei Fleckfarben, dunkle Schattenflecken.
static func _camo_texture(colors: Array) -> ImageTexture:
	var size := 128
	var noise_a := FastNoiseLite.new()
	noise_a.seed = 11
	noise_a.frequency = 0.022
	noise_a.fractal_octaves = 2
	var noise_b := FastNoiseLite.new()
	noise_b.seed = 23
	noise_b.frequency = 0.03
	noise_b.fractal_octaves = 2
	var field_a := noise_a.get_seamless_image(size, size)
	var field_b := noise_b.get_seamless_image(size, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var a := field_a.get_pixel(x, y).r
			var b := field_b.get_pixel(x, y).r
			var c: Color = colors[0]
			if a > 0.56:
				c = colors[1]
			if b > 0.6:
				c = colors[2]
			if a < 0.34 and b < 0.46:
				c = colors[3]
			img.set_pixel(x, y, c.lightened(Config.CHARACTER_LIGHTEN))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## INNENRAUM-MATERIAL: wie make(), aber ohne den Cache von make() zu teilen und mit optionalem, sehr
## schwachem Eigenleuchten. KEIN Randlicht und KEINE Aufhellung – genau das machte die Etagen flach:
## Mit character() trug jede Fläche Eigenleuchten 0,5 und leuchtete richtungslos aus sich selbst, der
## Boden war zwischen den Lampen fast so hell wie darunter, und Schatten hatten nichts mehr abzudunkeln.
## Figuren behalten character() und heben sich dadurch innen wieder ab (sie sind das Hellste im Raum).
func interior(color: Color, roughness := 0.8, metallic := 0.0, glow := 0.0, double_sided := false) -> StandardMaterial3D:
	if not Config.INTERIOR_MATERIALS:
		return character(color, roughness, metallic, double_sided)
	var key := "int_%s_%.2f_%.2f_%.2f_%s" % [color, roughness, metallic, glow, double_sided]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := _interior_base(color, roughness, metallic, glow)
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_make_cache[key] = mat
	return mat


## Innenraum-Material MIT Oberfläche (Fliesen, Estrich, Gewebe, Dielen, Paneele). Die Graustufen-Textur
## liegt in Weltkoordinaten (Triplanar), passt also auf jede Quadergröße und rastet an den Wänden ein.
## kind = ProceduralTextures.SURFACE_*; leer oder abgeschaltet liefert das glatte Material.
func surface(color: Color, roughness: float, metallic: float, kind: String,
		uv_scale := Config.INTERIOR_TEXTURE_SCALE, glow := 0.0) -> StandardMaterial3D:
	if kind == "" or not Config.INTERIOR_TEXTURES or not Config.INTERIOR_MATERIALS:
		return interior(color, roughness, metallic, glow)
	var key := "srf_%s_%s_%.2f_%.2f_%.2f_%.2f" % [kind, color, roughness, metallic, uv_scale, glow]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := _interior_base(color, roughness, metallic, glow)
	mat.albedo_texture = surface_texture(kind)
	if glow > 0.0:
		mat.emission_texture = mat.albedo_texture  # sonst füllt das Eigenleuchten die Fugen wieder auf
	set_world_triplanar(mat, uv_scale)
	if kind == ProceduralTextures.SURFACE_CONCRETE:
		_interior_grime(mat, glow, 1.5)   # Kellerwände und Beton: kräftiger verdreckt
	_make_cache[key] = mat
	return mat


## Oberflächentextur einer Art, einmal je Lauf geholt. Liegt unter res://assets/interior/<art>.png eine
## Bilddatei (etwa eine CC0-Textur von ambientcg.com), wird SIE genommen, sonst die zur Laufzeit erzeugte.
## Damit lassen sich echte Fotomuster einwechseln, ohne eine Zeile Code zu ändern; die Muster müssen
## nahtlos und als Graustufen um 1,0 herum angelegt sein – sie werden mit der Grundfarbe MULTIPLIZIERT.
func surface_texture(kind: String) -> Texture2D:
	if not _surface_tex.has(kind):
		var path := "res://assets/interior/%s.png" % kind
		var loaded: Texture2D = load(path) if ResourceLoader.exists(path) else null
		_surface_tex[kind] = loaded if loaded != null else ProceduralTextures.interior_surface(kind)
	return _surface_tex[kind]


func _interior_base(color: Color, roughness: float, metallic: float, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if Config.TOON_SHADING and Config.TOON_DIFFUSE:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if Config.TOON_SHADING and Config.TOON_SPECULAR:
		mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	_interior_grime(mat, glow, 1.0)
	return mat


## VERFALL DER INNENRÄUME (Nutzer 2026-11-30: „Tunnel, Etagen, Brücken sehen viel zu clean aus“, Config.INTERIOR_GRIME): Wände,
## Möbel und Einbauten tragen Schmutzflecken, Risse und Schlieren als DETAIL-Textur (assets/grunge_albedo.res, Mittel ~0,78,
## multipliziert). Sie liegt auf UV2 in WELTKOORDINATEN (Triplanar, eine Wiederholung auf ~4,5 m) – getrennt vom 2-m-Muster der
## Oberfläche auf UV1, damit Fliesen und Flecken nicht im selben Raster kacheln. Die Stärke steckt in einer 1x1-Maske (Detail-
## Mischung = Maskenwert). Leuchtende Teile bleiben sauber. Kein neues Material je Haus: Die Caches in interior()/surface() bleiben.
func _interior_grime(mat: StandardMaterial3D, glow: float, factor: float) -> void:
	var strength := clampf(Config.INTERIOR_GRIME * 0.75 * factor, 0.0, 1.0)
	if strength <= 0.0 or glow > 0.0 or mat.albedo_color.a < 0.99:
		return
	if _grime_albedo == null:
		_grime_albedo = load("res://assets/grunge_albedo.res") as Texture2D
	if _grime_albedo == null:
		return
	var key := roundi(strength * 32.0)
	var mask: Texture2D = _interior_grime_masks.get(key)
	if mask == null:
		var img := Image.create_empty(1, 1, false, Image.FORMAT_L8)
		img.set_pixel(0, 0, Color(key / 32.0, key / 32.0, key / 32.0))
		mask = ImageTexture.create_from_image(img)
		_interior_grime_masks[key] = mask
	mat.detail_enabled = true
	mat.detail_albedo = _grime_albedo
	mat.detail_mask = mask
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.uv2_triplanar = true
	mat.uv2_world_triplanar = true
	mat.uv2_scale = Vector3.ONE * 0.22


## Lichtlache: additiver, weich auslaufender Fleck in Schildfarbe auf dem Gehweg unter einer Leuchtreklame
## (Config.LIGHT_POOLS) oder auf dem Fußboden unter einem Deckenstrahler (Config.FLOOR_LIGHT_POOLS).
## Gleiche Farbe (1/32) und Deckkraft liefern dasselbe Material – der Renderer fasst gleiche Quads zusammen.
func light_pool(color: Color, alpha := Config.LIGHT_POOL_ALPHA) -> Material:
	var key := "%d|%d|%d|%d" % [roundi(color.r * 32.0), roundi(color.g * 32.0), roundi(color.b * 32.0),
		roundi(alpha * 100.0)]
	if _pool_cache.has(key):
		return _pool_cache[key]
	# Lachen der Straße (Vorgabe-Deckkraft: Neonstreifen, Schaufenster, Eingänge, Fassadenbildschirme) ziehen bei Nässe
	# eine Spur zur Kamera; Innenraum-Lachen haben andere Deckkraft und bleiben das schlichte Material unten.
	if Config.WET_POOL_STREAKS and is_equal_approx(alpha, Config.LIGHT_POOL_ALPHA) and ground != null:
		var streak := _pool_streak_material(color, alpha)
		if streak != null:
			_pool_cache[key] = streak
			return streak
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.albedo_texture = ProceduralTextures.soft_circle()
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pool_cache[key] = mat
	return mat


## LICHTLACHE MIT SPUR (shaders/light_pool_streak.gdshader): trocken dieselbe runde, additive Lache wie das schlichte
## Material oben (Deckkraft x weicher Kreis), bei Nässe zieht sie eine Spur vom Fassadenfuß zur Kamera. EIN Quad, EIN
## Draw Call – als zweiter Durchgang (next_pass) kostete die Spur gemessen 60–120 Draw Calls zusätzlich.
## Das Meta "wet_streak" sagt mesh_factory.light_pool, dass der Knoten Fassadennormale und Sichtrand braucht.
## Einsturz und Stromausfall erkennen die Lache am Dateinamen des Shaders (GLOW_HIDE in destruction.gd / power_grid.gd).
func _pool_streak_material(color: Color, alpha: float) -> ShaderMaterial:
	var shader := load("res://shaders/light_pool_streak.gdshader") as Shader
	if shader == null:
		return null
	var streak := ShaderMaterial.new()
	streak.shader = shader
	streak.set_shader_parameter("tint", Color(color.r, color.g, color.b))
	streak.set_shader_parameter("disc_alpha", alpha)
	streak.set_shader_parameter("disc_tex", ProceduralTextures.soft_circle())
	streak.set_shader_parameter("peak", Config.WET_POOL_STREAK_PEAK * _pool_streak_scale)
	streak.set_shader_parameter("film", Config.WET_POOL_STREAK_FILM)
	streak.set_shader_parameter("puddle_tex", ground.get_shader_parameter("puddle_tex"))
	streak.set_shader_parameter("grain_tex", ground.get_shader_parameter("grain_tex"))
	streak.set_shader_parameter("wetness", _last_wet)
	streak.set_shader_parameter("rain_ripples", _last_ripples)
	streak.set_meta("wet_streak", true)
	_pool_streaks.append(streak)
	return streak


## Nässe der Lichtlachen mit Spur nachführen (Aufruf aus set_street_wetness, also nur bei Wertänderung).
func _update_pool_streaks() -> void:
	for streak: ShaderMaterial in _pool_streaks:
		streak.set_shader_parameter("wetness", _last_wet)
		streak.set_shader_parameter("rain_ripples", _last_ripples)


## NASSE WAGEN (Config.WET_CARS, shaders/car_wet.gdshaderinc): Alle Wagen teilen EIN Material je Flächenklasse
## (vehicle_builder._class_material) – darum führt hier ein Shader-Global die Nässe nach statt eines Material-Parameters.
## x = Nässe der Wagen (aus der Straßennässe: ab WET_CAR_FROM, voll bei WET_CAR_FULL), y = Regen jetzt, z/w = Stärke auf
## Lack/Glas. Aufruf aus set_street_wetness, also nur bei Wertänderung.
func _update_car_wetness() -> void:
	var on := _car_wet_scale if Config.WET_CARS else 0.0
	RenderingServer.global_shader_parameter_set("sw2_wet", Vector4(
		smoothstep(Config.WET_CAR_FROM, Config.WET_CAR_FULL, _last_wet), clampf(_last_ripples, 0.0, 1.0),
		clampf(Config.WET_CAR_PAINT * on, 0.0, 1.0), clampf(Config.WET_CAR_GLASS * on, 0.0, 1.0)))


## Stärke der nassen Wagen zur Laufzeit (0 = aus, 1 = Config.WET_CAR_PAINT / WET_CAR_GLASS) – für Vergleichsläufe und Regler.
func set_car_wet_strength(factor: float) -> void:
	_car_wet_scale = clampf(factor, 0.0, 1.0)
	_update_car_wetness()


## Stärke der Spuren an den Lichtlachen (Regler „Wet light trails“): 0 = nur die runde Lache, 1 = Config.WET_POOL_STREAK_PEAK.
func set_pool_streak_strength(factor: float) -> void:
	_pool_streak_scale = maxf(factor, 0.0)
	for streak: ShaderMaterial in _pool_streaks:
		streak.set_shader_parameter("peak", Config.WET_POOL_STREAK_PEAK * _pool_streak_scale)


## SICHTBARER LICHTKEGEL unter einem Deckenstrahler (Config.INTERIOR_LIGHT_CONES, Shader
## shaders/interior_cone.gdshader). Additiv, ohne Tiefe, ohne Schatten. Der volumetrische Nebel zeigt einen
## 3 m langen Innenkegel praktisch nicht; dieses Kegelmesh macht ihn sichtbar. Gleiche Farbe (1/32) und
## Stärke liefern dasselbe Material, damit der Renderer die Kegel einer Etage zusammenfasst.
func light_cone(color: Color, intensity := Config.INTERIOR_CONE_INTENSITY) -> ShaderMaterial:
	var key := "cone|%d|%d|%d|%d" % [roundi(color.r * 32.0), roundi(color.g * 32.0),
		roundi(color.b * 32.0), roundi(intensity * 100.0)]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = CONE_SHADER
	mat.set_shader_parameter("beam_color", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("intensity", intensity)
	_make_cache[key] = mat
	return mat


## STATUSDIODE (shaders/status_led.gdshader): die Leuchtpunkte an Racks, Automaten, Klemmkästen und
## Geräten. Dauerlicht, Pulsen oder Blitzen – WELCHES, entscheidet die Weltposition der einzelnen Diode,
## nicht das Material. Deshalb reicht EIN Material je Farbe, und trotzdem blinkt keine wie die andere.
func led(color: Color, energy := 1.8) -> Material:
	if not Config.INTERIOR_MOTION:
		return emissive(color, energy)
	var key := "led|%d|%d|%d|%d" % [roundi(color.r * 32.0), roundi(color.g * 32.0),
		roundi(color.b * 32.0), roundi(energy * 20.0)]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = LED_SHADER
	mat.set_shader_parameter("led_color", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("energy", energy)
	_make_cache[key] = mat
	return mat


## BILDSCHIRM im Innenraum (shaders/interior_screen.gdshader): Monitor, Preisschild, Monitorwand.
##   content: 0 Balken, 1 Kurve, 2 Textzeilen, 3 Vollbild
##   phase:   irgendeine Zahl aus der Position – daraus wird der Zeitversatz, damit nicht alle Schirme
##            eines Raumes im Gleichtakt blinken.
## DER ZEITVERSATZ WIRD GERASTERT (acht Stufen): Ein Material je Möbel wäre je Etage ein Dutzend eigener
## Materialien und damit ein Dutzend eigener Zeichenaufrufe – acht Stufen reichen fürs Auge.
func screen(color: Color, accent: Color, content := 0, glow := 1.0, phase := 0.0) -> Material:
	if not Config.INTERIOR_SCREENS:
		return emissive(color, glow)
	var step_index := posmod(roundi(phase * 8.0), 8)
	var key := "scr|%d|%d|%d|%d|%d|%d|%d" % [roundi(color.r * 32.0), roundi(color.g * 32.0),
		roundi(color.b * 32.0), roundi(accent.r * 16.0) * 256 + roundi(accent.g * 16.0) * 16
		+ roundi(accent.b * 16.0), content, roundi(glow * 20.0), step_index]
	if _make_cache.has(key):
		return _make_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = SCREEN_SHADER
	mat.set_shader_parameter("screen_color", Vector3(color.r, color.g, color.b))
	mat.set_shader_parameter("accent_color", Vector3(accent.r, accent.g, accent.b))
	mat.set_shader_parameter("content", content)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("time_offset", float(step_index) * 0.79)
	_make_cache[key] = mat
	return mat


## Weicher dunkler Bodenfleck unter Figuren und Autos (contact_shadows.gd). Immer dasselbe Material.
func ground_shadow() -> StandardMaterial3D:
	if _ground_shadow == null:
		_ground_shadow = StandardMaterial3D.new()
		_ground_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ground_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Die Rundum-Verblassung steckt im Alpha der Textur, darum normales Mischen (kein Multiplizieren:
		# das ignoriert Alpha und würde ein dunkles Quadrat auf den Boden legen)
		_ground_shadow.albedo_color = Color(0.015, 0.012, 0.03, 0.5)
		_ground_shadow.albedo_texture = ProceduralTextures.soft_circle()
		_ground_shadow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return _ground_shadow


## Weicher, runder Billboard-Partikel (Dampf).
## keep_scale: Ohne dieses Flag verwirft Godots Partikel-Billboard JEDE Skalierung (scale_min/max und
## scale_curve des ParticleProcessMaterial) – gefunden 2026-09-23, die Dampfpuffs der Gullis blieben deshalb
## immer 1,2 m groß. Vorgabe false, damit die übrigen Aufrufer (Park, Tempel, Kraftwerk) unverändert bleiben.
func soft_particle(color: Color, keep_scale := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = keep_scale
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.albedo_texture = ProceduralTextures.soft_circle()
	return mat


## Texturkoordinaten aus der Weltposition -> kein UV-Stretching bei beliebigen Boxgrößen.
static func set_world_triplanar(mat: StandardMaterial3D, uv_scale: float) -> void:
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
