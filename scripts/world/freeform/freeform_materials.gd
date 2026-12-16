extends RefCounted
## freeform_materials.gd – die vier Materialien der gezeichneten (Freiform-)Straßen:
##   asphalt      Fahrbahn, Kreuzungen, Wendeköpfe (shaders/road_surface.gdshader, Markierungen aus Vertex-Attributen)
##   paving       Gehwege, Ecken, Innenflächen, Hausflächen (shaders/paving_surface.gdshader, Viertelton je Punkt)
##   open_ground  offener Boden ohne Markierungen (shaders/open_ground.gdshader, Stil concrete/dirt/lot)
##   preview      Editor-Vorschau des gerade gezogenen Strichs: Asphalt mit Tiefen-Bias und kühler Tönung
##
## WARUM eigene Materialien statt materials.ground: der Rasterstraßen-Shader zeichnet sein 66-m-Netz in Weltkoordinaten
## und kann keine krummen Straßen. materials.ground bleibt, was es ist (rooftop.gd liest seine Nässe, die Rasterstadt
## nutzt es), und wird hier NIE verändert – nur Korn- und Pfützentextur werden gelesen, damit Raster- und Freiform-
## Belag im selben Regen dieselben Pfützen zeigen. material_library.gd bleibt unangetastet.
##
## NÄSSE: alle vier hängen an materials.register_weather – set_street_wetness (weather.gd) zieht sie mit, und sie
## starten mit dem zuletzt gesetzten Stand. Ohne Registry (ältere Bibliothek, Tests ohne materials) bleiben die
## Shader-Vorgaben (nass wie die Straße beim Start).

const Config = preload("res://scripts/config.gd")
const ProceduralTextures = preload("res://scripts/util/procedural_textures.gd")
const ROAD_SHADER := preload("res://shaders/road_surface.gdshader")
const PAVING_SHADER := preload("res://shaders/paving_surface.gdshader")
const GROUND_SHADER := preload("res://shaders/open_ground.gdshader")

## Stilnamen der Karte (city.layout.map.ground) -> Uniform "style" in open_ground.gdshader
const GROUND_STYLES := {"concrete": 0, "dirt": 1, "asphalt": 2, "asphalt_lot": 2, "asphalt-lot": 2, "lot": 2}   # "asphalt_lot" = Schreibweise von CityModel/Editor

## Vorschau: so viele Meter entlang des Sehstrahls zur Kamera (Tiefen-Bias ohne Bildversatz, siehe road_surface)
const PREVIEW_PULL := 0.15

var asphalt: ShaderMaterial
var paving: ShaderMaterial
var open_ground: ShaderMaterial
var preview: ShaderMaterial


## materials: die MaterialLibrary der Stadt (untypisiert wie in den Wahrzeichen-Bauern: register_weather ist optional).
## null ist erlaubt (Tests) – dann kommen Korn und Pfützenmaske aus denselben Seeds wie in material_library.gd.
func _init(materials) -> void:
	var grain: Texture2D = null
	var puddles: Texture2D = null
	if materials != null and materials.get("ground") is ShaderMaterial:
		var ground: ShaderMaterial = materials.get("ground")
		grain = ground.get_shader_parameter("grain_tex") as Texture2D
		puddles = ground.get_shader_parameter("puddle_tex") as Texture2D
	if grain == null:
		grain = ProceduralTextures.grain(Config.CITY_SEED + 7)
	if puddles == null:
		puddles = ProceduralTextures.puddle_mask(Config.CITY_SEED)
	asphalt = _make(ROAD_SHADER, grain, puddles)
	paving = _make(PAVING_SHADER, grain, puddles)
	open_ground = _make(GROUND_SHADER, grain, puddles)
	preview = _make(ROAD_SHADER, grain, puddles)
	preview.set_shader_parameter("view_pull", PREVIEW_PULL)
	preview.set_shader_parameter("preview_tint", 1.0)
	preview.render_priority = 1   # über der fertigen Straße, falls der Bias einmal nicht reicht
	if materials != null and materials.has_method("register_weather"):
		for mat: ShaderMaterial in [asphalt, paving, open_ground, preview]:
			materials.register_weather(mat)


## Stil des offenen Bodens umschalten ("concrete", "dirt", "asphalt"/"lot"); Unbekanntes wird Beton.
func set_ground_style(style: String) -> void:
	open_ground.set_shader_parameter("style", int(GROUND_STYLES.get(style, 0)))


static func _make(shader: Shader, grain: Texture2D, puddles: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("grain_tex", grain)
	mat.set_shader_parameter("puddle_tex", puddles)
	return mat
