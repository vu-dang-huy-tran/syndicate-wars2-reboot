extends MeshInstance3D
## laser_sight.gd – Laservisier des Scharfschützengewehrs (long_range_rifle).
##
## WARUM: Seit Gebäude Etagen und Dächer haben, entscheidet die Geometrie darüber, ob ein Schuss überhaupt
## hinauskommt – eine Brüstung oder die eigene Bodenplatte schluckt ihn, wenn der Winkel zu steil ist. Ohne
## Rückmeldung ist das reines Raten. Der Laserpunkt zeigt deshalb GENAU die Stelle, die der Schuss treffen
## würde: Sitzt er auf der Brüstung statt auf der Straße, steht man falsch und muss näher an die Kante.
##
## WIE GEZEICHNET WIRD: Ein zur Kamera gedrehtes Band (ImmediateMesh) mit dem Shader des Polizei-Scanners –
## additiv, mit weichem Rand und fast weißem Kern. Ein Quader taugt dafür NICHT: Der hat Volumen, seine
## scheinbare Breite ändert sich mit dem Blickwinkel, und zeigt er auf die Kamera zu, wird er zum Klumpen
## statt zur Linie. Das Band ist dagegen aus jeder Richtung gleich dünn.
##
## Der Zielpunkt kommt von combat.aim_point() und wird NICHT selbst aus der Maus berechnet: Zwei Quellen für
## dieselbe Frage laufen früher oder später auseinander, und dann zeigt das Visier woandershin als der Schuss.
##
## Gezeichnet wird nur für ausgewählte, lebende Agenten mit gezogenem Gewehr – im Regelfall genau einer,
## höchstens vier. Ein Raycast je Agent und Frame, ein einziger Mesh für alle.

const Config = preload("res://scripts/config.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const SHADER := preload("res://shaders/scan_laser.gdshader")

const WEAPON := "long_range_rifle"
## Tiefes Laserrot (etwa 650 nm): fast reines Rot mit einem Hauch Grün, damit es nicht ins Orange kippt.
const BEAM_COLOR := Color(1.0, 0.07, 0.05)
## Breite des Bandes in Metern. Der Shader lässt die Ränder weich auslaufen (pow(across, 2.5)) und setzt in
## die Mitte einen fast weißen Kern – sichtbar bleibt davon ein Haar mit Leuchtsaum, kein Balken.
const BEAM_WIDTH := 0.06
## ACHTUNG, in diesem Projekt zweimal übersehen: Vertex-Farben eines ImmediateMesh werden auf 0..1
## BESCHNITTEN. Werte wie 4.0 oder 14.0 in surface_set_color() landen alle bei 1.0 – gemessen. Genau deshalb
## war der Strahl vorher so hell wie der Punkt. Die Gesamthelligkeit gehört in den Shader-Uniform "intensity"
## (echter Float), die Vertex-Farbe trägt nur noch das VERHÄLTNIS der Teile zueinander.
const GAIN := 5.0               # Gesamthelligkeit (Shader-Uniform intensity)
## Den Strahl soll man KAUM sehen – ein Laserpointer ist im Wesentlichen ein Punkt, der Strahl ist nur
## Streulicht in Staub und Regen. Nach hinten wird er noch schwächer, weil von dort weniger Streulicht ankommt.
## Der Shader mischt ADDITIV – ein Alpha gibt es dort nicht, die Helligkeit IST die Deckkraft.
## Mit GAIN 5,0 ergibt 0,06 an der Mündung einen Beitrag von 0,3 und 0,02 am Ziel einen von 0,1:
## ein Hauch über dem Nachtbild, während der Punkt mit 5,0 hundertmal so hell bleibt.
const BEAM_NEAR := 0.06
const BEAM_FAR := 0.02
## Der Fleck ist der eigentliche Laser: klein, sehr hell. Physikalisch wären wenige Zentimeter richtig – bei
## Kameraentfernung 20 bis 45 sind das ein bis zwei Pixel und er verschwindet ganz. 16 cm ist der kleinste
## Wert, der im Bild noch ankommt.
const DOT_SIZE := 0.16
const DOT_BRIGHTNESS := 1.0     # der hellste Teil, alles andere ist ein Anteil davon
const HALO_SIZE := 0.45         # Streulicht auf der getroffenen Fläche
const HALO_BRIGHTNESS := 0.3
## Zittern der Hand: Der Punkt wandert leicht, stärker auf große Entfernung (Winkel mal Strecke). Ohne das
## klebt der Punkt wie angenagelt und wirkt sofort künstlich.
const TREMOR_ANGLE := 0.0022    # Radiant – auf 30 m etwa 7 cm Ausschlag
const TREMOR_SPEED := Vector2(1.7, 2.3)   # zwei ungleiche Frequenzen, damit kein Kreis entsteht
const MAX_LENGTH := 120.0       # Notbremse, falls die Waffe keine Reichweite meldet
const SPOT_LIFT := 0.04         # Fleck einen Hauch vor der Trefferfläche, sonst steckt er darin
## MARKEN DES DURCHSCHLAGS (_markiere, Shader laser_mark.gdshader – ohne Tiefentest, damit der Körper die Marke nicht verdeckt).
## Wer getroffen würde: kleiner Punkt auf der Trefferzone (Kopf, Brust, Beine) mit der Nummer 1/2/3 darüber; dazu eine dünne
## Trefferlinie von der Mündung durch alle Getroffenen und – nach der dritten – ein Stopp-Balken. KEINE Ringe (Nutzer 2026-10-04:
## „weg mit dem Ring“ – erst war er zu prominent, dann unerwünscht).
const MARK_SHADER := preload("res://shaders/laser_mark.gdshader")
const MARK_DOT := 0.2            # Punkt auf der Trefferzone (Meter)
const MARK_LINE := 0.035         # Dicke der Trefferlinie
const MARK_STOP := 1.1           # Länge des Stopp-Balkens
const MARK_INTENSITY := 0.8      # Helligkeit aller Marken (Shader-Uniform): unter 1, damit nichts leuchtet oder überstrahlt
const MARK_NUMBER_LIFT := 1.25   # so weit über dem Punkt stehen Zielfernrohr-Symbol und Nummer (Meter, bei Kameraabstand MARK_SCALE_REF)
const ICON_PIXELS := 24          # Kantenlänge des Zielfernrohr-Symbols (Bildpunkte der Textur, bildschirmfest wie die Nummer)
const ICON_SHIFT := -15.0        # Symbol und Nummer stehen nebeneinander: so viele Bildschirmpunkte nach links ist das Symbol versetzt ...
const NUMBER_SHIFT := 9.0        # ... und so viele nach rechts die Nummer
const MARK_SCALE_REF := 45.0     # ab diesem Kameraabstand wachsen die Marken mit (Deckel MARK_SCALE_MAX): weit gezoomt bleiben sie lesbar
const MARK_SCALE_MAX := 1.8
const COL_HIT_DOT := Color(0.95, 0.8, 0.75, 0.5)    # a = Form im Shader: 0,5 Punkt, 1 Band
const COL_HIT_LINE := Color(0.7, 0.2, 0.16, 1.0)
const COL_NUMBER := Color(0.95, 0.2, 0.16)   # Symbol und Nummer: rot

var _squad
var _camera: Camera3D
var _combat                 # combat.gd: liefert den Zielpunkt (aim_point) – EINE Quelle für Visier und Schuss
var _mesh := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _marks := MeshInstance3D.new()      # Marken des Durchschlags: eigener Mesh mit eigenem Shader (ohne Tiefentest)
var _mark_mesh := ImmediateMesh.new()
var _mark_material := ShaderMaterial.new()
var _mark_open := false                 # ist die Fläche des Marken-Meshes gerade offen? (nur öffnen, wenn etwas gezeichnet wird)
var _labels: Array[Label3D] = []        # Nummern 1/2/3 über den Getroffenen
var _icons: Array[Sprite3D] = []        # Zielfernrohr-Symbol vor jeder Nummer


func _init() -> void:
	name = "LaserSight"
	top_level = true  # Eckpunkte werden in Weltkoordinaten gebaut
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 64.0  # das Band reicht weit über den Knotenursprung hinaus
	_material.shader = SHADER
	_material.set_shader_parameter("laser_color", Vector3(BEAM_COLOR.r, BEAM_COLOR.g, BEAM_COLOR.b))
	_material.set_shader_parameter("intensity", GAIN)
	_material.set_shader_parameter("core_color", Vector3(1.0, 0.82, 0.75))  # warmweißer Kern, kein Blaustich
	_material.set_shader_parameter("pulse_strength", 0.0)  # durchgehende Linie, kein abtastender Scanner
	material_override = _material
	_mark_material.shader = MARK_SHADER
	_mark_material.set_shader_parameter("intensity", MARK_INTENSITY)
	_marks.name = "Marks"
	_marks.top_level = true
	_marks.mesh = _mark_mesh
	_marks.material_override = _mark_material
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_marks.extra_cull_margin = 64.0
	add_child(_marks)
	var scope := _scope_texture()
	for i in 3:
		# wie die Nummer über dem Agenten (agent.gd): immer lesbar, gleich groß, durch alles hindurch
		var label := Label3D.new()
		label.font_size = 26
		label.pixel_size = 0.0006
		label.fixed_size = true
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.outline_size = 8
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		label.modulate = COL_NUMBER
		label.offset = Vector2(NUMBER_SHIFT, 0.0)
		label.top_level = true
		label.visible = false
		add_child(label)
		_labels.append(label)
		# Zielfernrohr-Symbol davor: ein Sprite mit derselben bildschirmfesten Größe und Tiefenfreiheit wie die Nummer
		var icon := Sprite3D.new()
		icon.texture = scope
		icon.pixel_size = 0.0006
		icon.fixed_size = true
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.no_depth_test = true
		icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		icon.modulate = COL_NUMBER
		icon.offset = Vector2(ICON_SHIFT, 0.0)
		icon.top_level = true
		icon.visible = false
		add_child(icon)
		_icons.append(icon)


func setup(squad, camera: Camera3D, combat, _materials = null) -> void:
	_squad = squad
	_camera = camera
	_combat = combat


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	_mark_mesh.clear_surfaces()
	for label in _labels:
		label.visible = false
	for icon in _icons:
		icon.visible = false
	if _squad == null or _camera == null or not is_instance_valid(_camera) or _combat == null:
		return
	var zielend: Array = []
	for agent in _squad.selected_agents():
		if _armed(agent):
			zielend.append(agent)
	if zielend.is_empty():
		return
	var eye: Vector3 = _camera.global_position
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for agent in zielend:
		_draw(agent, eye)
	_mesh.surface_end()
	if _mark_open:
		_mark_mesh.surface_end()
		_mark_open = false


## Zeigt dieser Agent gerade mit dem Gewehr? Insassen eines Autos und Liegende zielen nicht.
func _armed(agent) -> bool:
	return is_instance_valid(agent) and agent.is_alive() and not agent.is_down \
		and agent.weapon_name != "" and bool(WeaponStats.of(String(agent.weapon_name)).get("sight", false)) and agent.weapon_drawn \
		and agent.in_vehicle == null and not agent.displaced and agent.visible


## Band von der Mündung bis dorthin, wo der Schuss WIRKLICH landet, plus Fleck auf der Trefferfläche.
func _draw(agent, eye: Vector3) -> void:
	var stats: Dictionary = WeaponStats.of(String(agent.weapon_name))   # jede Waffe mit stats "sight": Gewehr, Repulsor Rifle
	var muzzle: Vector3 = agent.muzzle_position(float(stats.get("muzzle", 0.3)))
	# true: Das Gewehr ist eine Präzisionswaffe und zielt auf den Kopf – der Punkt muss dorthin, wo der
	# Schuss hingeht, sonst zeigt das Visier auf die Brust und der Treffer wäre wirkungslos.
	# Multiplayer Stufe 0 (2026-11-17): der Zielzustand des LOKALEN Spielers (combat.local_aim) – das Visier zeigt nur seine Auswahl.
	var ziel: Vector3 = _combat.aim_point(true, _combat.local_aim)
	var richtung := ziel - muzzle
	if richtung.length_squared() < 0.01:
		return
	richtung = _zittern(richtung.normalized(), agent)
	# Höhe gibt Reichweite (weapon_stats.range_with_height) – der Fleck muss dieselbe Grenze zeigen wie der
	# echte Schuss, sonst zeigt das Visier auf etwas, das gar nicht mehr erreichbar ist.
	var laenge := minf(WeaponStats.range_with_height(stats, muzzle, ziel), MAX_LENGTH)

	# Was liegt auf dem Weg? Gebäude UND Boden – ein Treffer auf der eigenen Brüstung ist genau die
	# Information, die der Spieler braucht. Dazu der lose Straßenmüll (Config.LAYER_LOOSE): Die Kugel bleibt an
	# einer Kiste hängen (props.trace), also gehört der Fleck auf die Kiste und nicht auf den Belag dahinter.
	var raum := get_viewport().world_3d.direct_space_state
	var query := PhysicsRayQueryParameters3D.create(muzzle, muzzle + richtung * laenge,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND | Config.LAYER_LOOSE)
	# Dieselben Hindernisse wie der Schuss: auch die obere Wandhälfte von Häusern (combat._trace), nur nicht die des eigenen
	query.collision_mask |= Config.LAYER_WALL_UPPER
	var frei: Array[RID] = [agent.get_rid()]
	frei.append_array(_combat.own_wall_rids(agent))
	query.exclude = frei
	var treffer := raum.intersect_ray(query)
	var ende: Vector3 = treffer["position"] if not treffer.is_empty() else muzzle + richtung * laenge
	var normale: Vector3 = treffer["normal"] if not treffer.is_empty() else -richtung
	var fleck_zeigen := not treffer.is_empty()

	# Steht jemand unter dem Zeiger, und zwar vor der Wand dahinter? Dann gehört der Fleck auf SEINEN Körper.
	# Er ist die einzige Anzeige der Trefferzone: Kopf tötet sofort, Brust halbiert, Beine vierteln. Läge der
	# Punkt wie früher auf der Mauer dahinter, zielte der Spieler blind.
	if _combat.aim_body(_combat.local_aim) != null:
		var weite: float = muzzle.distance_to(ziel)
		if not fleck_zeigen or muzzle.distance_to(ende) > weite:
			ende = muzzle + richtung * weite   # auf der zitternden Linie, nicht auf dem ruhigen Zielpunkt
			normale = -richtung
			fleck_zeigen = true
	var streuung := float(agent.get_instance_id() % 97) / 97.0  # eigenes Flackern je Agent

	# DURCHSCHLAG (stats "pierce", Wunsch 2026-10-04: „markiere mir das im Laserpointer“): Die Kugel bleibt in einer Figur nicht
	# stecken, sondern geht durch bis zu `pierce` Figuren hindurch. Der Weg kommt aus combat.pierce_preview – derselben Rechnung wie
	# der Schuss. Jede Figur, die getroffen würde, bekommt Fleck UND Ring (je mehr Ringe, desto mehr Treffer); die Linie läuft
	# durch sie hindurch bis zur Wand dahinter oder endet in der letzten Figur (die Kugel hat dann ihre Durchschläge verbraucht).
	var opfer: Array[Dictionary] = []
	var wandende := true
	if int(stats.get("pierce", 1)) > 1:
		var weg: Array[Dictionary] = _combat.pierce_preview(muzzle, richtung, laenge, agent, stats)
		for treffer_eintrag: Dictionary in weg:
			if treffer_eintrag["walker"] != null:
				opfer.append(treffer_eintrag)
		var letzter: Dictionary = weg[weg.size() - 1]
		ende = letzter["point"]
		normale = letzter["normal"] if letzter["hit"] else -richtung
		fleck_zeigen = bool(letzter["hit"])
		wandende = letzter["walker"] == null   # sonst endet die Linie in einer Figur, deren Marke schon alles zeigt

	_line(muzzle, ende, eye, streuung)
	if not opfer.is_empty():
		_markiere(muzzle, richtung, opfer, eye, opfer.size() >= int(stats.get("pierce", 1)))
	if fleck_zeigen and wandende:
		var fleck: Vector3 = ende + normale * SPOT_LIFT
		_dot(fleck, eye, streuung, HALO_SIZE, HALO_BRIGHTNESS)   # Streulicht zuerst, der Kern liegt darauf
		_dot(fleck, eye, streuung, DOT_SIZE, DOT_BRIGHTNESS)


## DIE MARKIERUNG DES DURCHSCHLAGS – schlicht und selbsterklärend: auf jeder Person, die getroffen würde, ein kleiner PUNKT an der
## Stelle, wo die Kugel durchgeht (er IST die Anzeige der Trefferzone: Kopf tötet, Brust halbiert, Beine vierteln) mit ihrer NUMMER
## (1, 2, 3 in Schussrichtung) darüber; eine dünne LINIE von der Mündung durch alle Punkte zeigt den Weg der Kugel; geht sie durch
## alle `pierce` Personen, steht nach der letzten ein STOPP-BALKEN quer zur Linie. Alles im Marken-Mesh (laser_mark.gdshader, ohne
## Tiefentest) und größenfest: weit herausgezoomt wachsen die Marken mit.
func _markiere(muzzle: Vector3, richtung: Vector3, opfer: Array[Dictionary], eye: Vector3, voll: bool) -> void:
	var letzter: Vector3 = opfer[opfer.size() - 1]["point"]
	var gross := clampf(eye.distance_to(letzter) / MARK_SCALE_REF, 1.0, MARK_SCALE_MAX)
	var kamera_hoch: Vector3 = _camera.global_transform.basis.y
	_mark_band(muzzle, letzter, eye, MARK_LINE * gross, COL_HIT_LINE)
	for rang in opfer.size():
		var punkt: Vector3 = opfer[rang]["point"]
		_mark_quad(punkt, eye, MARK_DOT * gross, COL_HIT_DOT)
		if rang < _labels.size():
			_labels[rang].text = str(rang + 1)
			var oben: Vector3 = punkt + kamera_hoch * MARK_NUMBER_LIFT * gross
			_labels[rang].global_position = oben
			_labels[rang].visible = true
			_icons[rang].global_position = oben
			_icons[rang].visible = true
	if voll:
		# Die Kugel hat ihre Durchschläge verbraucht: Balken quer zur Linie, einen halben Meter hinter der letzten Person
		var stopp := letzter + richtung * 0.55
		var quer := richtung.cross(eye - stopp)
		if quer.length_squared() > 0.000001:
			quer = quer.normalized() * MARK_STOP * gross * 0.5
			_mark_band(stopp - quer, stopp + quer, eye, MARK_LINE * 1.6 * gross, COL_HIT_LINE)


## Kleines Zielfernrohr-Symbol: Kreis mit Fadenkreuz, Mitte frei – weiß auf durchsichtig (die Farbe kommt von modulate).
static func _scope_texture() -> ImageTexture:
	var n := ICON_PIXELS
	var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var mitte := (float(n) - 1.0) * 0.5
	var radius := float(n) * 0.375       # Kreis
	for y in n:
		for x in n:
			var dx := float(x) - mitte
			var dy := float(y) - mitte
			var r := sqrt(dx * dx + dy * dy)
			var kreis := absf(r - radius) < 1.0
			var kreuz := (absf(dx) < 0.8 or absf(dy) < 0.8) and r > float(n) * 0.125 and r < float(n) * 0.48
			if kreis or kreuz:
				image.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(image)


func _mark_begin() -> void:
	if not _mark_open:
		_mark_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_mark_open = true


## Zur Kamera gedrehtes Viereck mit Kantenlänge size (die Form – Ring, Punkt – bestimmt COLOR.a im Shader).
func _mark_quad(pos: Vector3, eye: Vector3, size: float, color: Color) -> void:
	_mark_begin()
	var forward := (eye - pos).normalized()
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized() * size * 0.5
	var up := forward.cross(right).normalized() * size * 0.5
	_mark_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_mark_vertex(pos - right + up, Vector2(0.0, 1.0), color)
	_mark_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_mark_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_mark_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_mark_vertex(pos + right - up, Vector2(1.0, 0.0), color)


## Band von a nach b mit der Dicke width, zur Kamera gedreht (COLOR.a = 1: Form "Band" im Shader).
func _mark_band(a: Vector3, b: Vector3, eye: Vector3, width: float, color: Color) -> void:
	var along := b - a
	if along.length_squared() < 0.0001:
		return
	var across := along.cross(eye - (a + b) * 0.5)
	if across.length_squared() < 0.000001:
		return
	_mark_begin()
	across = across.normalized() * width * 0.5
	_mark_vertex(a - across, Vector2(0.0, 0.0), color)
	_mark_vertex(b - across, Vector2(0.0, 1.0), color)
	_mark_vertex(b + across, Vector2(1.0, 1.0), color)
	_mark_vertex(a - across, Vector2(0.0, 0.0), color)
	_mark_vertex(b + across, Vector2(1.0, 1.0), color)
	_mark_vertex(a + across, Vector2(1.0, 0.0), color)


func _mark_vertex(pos: Vector3, uv: Vector2, color: Color) -> void:
	_mark_mesh.surface_set_color(color)
	_mark_mesh.surface_set_uv(uv)
	_mark_mesh.surface_add_vertex(pos)


## Zittern der Hand: zwei langsame, ungleiche Schwingungen quer zur Ziellinie. Der Ausschlag ist ein WINKEL,
## wächst also mit der Entfernung – nah ist der Punkt ruhig, auf 50 m tanzt er. Je Agent eine eigene Phase,
## damit vier Agenten nicht im Gleichtakt zittern.
func _zittern(richtung: Vector3, agent) -> Vector3:
	var phase := float(agent.get_instance_id() % 211)
	var t := float(Time.get_ticks_msec()) * 0.001
	var quer := richtung.cross(Vector3.UP)
	if quer.length_squared() < 0.001:
		quer = Vector3.RIGHT
	quer = quer.normalized()
	var hoch := quer.cross(richtung).normalized()
	var x := sin(t * TREMOR_SPEED.x + phase) * TREMOR_ANGLE
	var y := sin(t * TREMOR_SPEED.y + phase * 1.7) * TREMOR_ANGLE
	return (richtung + quer * x + hoch * y).normalized()


## Zur Kamera gedrehtes Band. COLOR.r = Helligkeit, COLOR.b = Zufallswert fürs Flackern (siehe Shader),
## UV.x läuft quer über das Band, UV.y von der Mündung weg.
func _line(a: Vector3, b: Vector3, eye: Vector3, seed_value: float) -> void:
	var along := b - a
	if along.length_squared() < 0.0001:
		return
	var across := along.cross(eye - (a + b) * 0.5)
	if across.length_squared() < 0.000001:
		return  # Blickrichtung genau entlang des Strahls: dann ist er ohnehin nur ein Punkt
	across = across.normalized() * BEAM_WIDTH * 0.5
	var nah := Color(BEAM_NEAR, 0.0, seed_value, 0.0)
	var fern := Color(BEAM_FAR, 0.0, seed_value, 0.0)
	_vertex(a - across, Vector2(0.0, 0.0), nah)
	_vertex(b - across, Vector2(0.0, 1.0), fern)
	_vertex(b + across, Vector2(1.0, 1.0), fern)
	_vertex(a - across, Vector2(0.0, 0.0), nah)
	_vertex(b + across, Vector2(1.0, 1.0), fern)
	_vertex(a + across, Vector2(1.0, 0.0), nah)


## Runder Leuchtfleck, zur Kamera gedreht (COLOR.a = 1 schaltet im Shader die Punkt-Form ein).
func _dot(pos: Vector3, eye: Vector3, seed_value: float, size: float, brightness: float) -> void:
	var forward := (eye - pos).normalized()
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized() * size * 0.5
	var up := forward.cross(right).normalized() * size * 0.5
	var color := Color(brightness, 0.0, seed_value, 1.0)
	_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(pos - right + up, Vector2(0.0, 1.0), color)
	_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(pos - right - up, Vector2(0.0, 0.0), color)
	_vertex(pos + right + up, Vector2(1.0, 1.0), color)
	_vertex(pos + right - up, Vector2(1.0, 0.0), color)


func _vertex(pos: Vector3, uv: Vector2, color: Color) -> void:
	_mesh.surface_set_color(color)
	_mesh.surface_set_uv(uv)
	_mesh.surface_add_vertex(pos)
