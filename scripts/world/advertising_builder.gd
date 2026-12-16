extends RefCounted
## advertising_builder.gd – Alles, was leuchtet und wirbt:
##   an Gebäuden:  Textschilder, Neonstreifen, Fassaden-Bildschirme, Ausleger-Schilder,
##                 Laufschrift-Bänder, Dach-Werbetafeln
##   an Hochhäusern zusätzlich das TURMPROGRAMM (_tower_programme): Holo-Ringe über dem Dach, Riesen-
##                 Videowand, umlaufende Ticker-Bänder, gestapeltes Turmschild, Drohnen-Landefeuer,
##                 Logo-Projektor am Ausleger
##   frei stehend: Holo-Projektoren (3D-Hologramm oder Figur im Lichtkegel),
##                 Himmels-Werbung über Kreuzungen, Holo-Litfaßsäulen
## Bildschirm-Inhalte werden prozedural im Shader erzeugt (siehe shaders/holo_content.gdshaderinc)
## oder zeigen eines der Werbevideos (scripts/data/ad_videos.gd).

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const AdVideos = preload("res://scripts/data/ad_videos.gd")
const AdPosters = preload("res://scripts/data/ad_posters.gd")
const Districts = preload("res://scripts/data/districts.gd")
const HoloDancer = preload("res://scripts/effects/holo_dancer.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const DistrictLighting = preload("res://scripts/world/district_lighting.gd")

const CONTENT_PORTRAIT := 0
const CONTENT_PRODUCT := 1
const CONTENT_LOGO := 2
const CONTENT_TICKER := 3
const CONTENT_EYE := 4
const CONTENT_DANCER := 5
const CONTENT_HEART := 6
const SCREEN_CONTENTS := [CONTENT_PORTRAIT, CONTENT_PRODUCT, CONTENT_LOGO, CONTENT_EYE]
const PROJECTION_CONTENTS := [CONTENT_PORTRAIT, CONTENT_PORTRAIT, CONTENT_PRODUCT, CONTENT_LOGO, CONTENT_EYE]

## --- Turmprogramm -----------------------------------------------------------------------------------
## Ab dieser Höhe ist ein Haus ein Turm und bekommt das Programm. Gemessen: 286 der 2.627 Körper der Stadt.
const TOWER_MIN_HEIGHT := 18.0
## Eigener Würfel aus der Gebäudeposition – der Stadt-RNG wird hier NIE angefasst, ein zusätzlicher Zug
## verschöbe jedes danach gebaute Haus. Belegt sind: 7001, 7103, 7211, 7331, 7717, 7823, 7919, 4242,
## 8081, 8117, 8231, 8353, 8419, 9137, 9473 (rooftop.gd) – und 9311 (hier). Positions-Hashes der Holo-Tänzerinnen:
## 9861/9862 (ad_column), 9864 (_holo_rings), 9866/9867 (tower_dressing._holo).
const TOWER_SALT := 9311
## Eigener Würfel für die Plakate (ad_posters.gd). NICHT der Turmwürfel: Ein zusätzlicher Zug dort
## verschöbe das ganze Turmprogramm (Ringe, Ticker, Schilder) jedes Turms der Stadt.
const POSTER_SALT := 9743
## Ein Plakat muss mindestens so hoch werden, sonst bleibt es bei Holo-Grafik: Darunter liest man das
## Bild aus der Ferne nicht mehr, und die Fassade trägt nur einen bunten Fleck.
const POSTER_MIN_HEIGHT := 7.0
## Leuchtstärken nach dem Budget der Palette (AgX, Glow-Schwelle 1,6): große Flächen 0,8–2,0, dünne Leisten
## 2–4, Punkte dürfen hell sein. Nichts Leuchtendes dünner als 0,2 m – das aliast bei halber Auflösung.
const TOWER_STRIP := 2.5
const TOWER_PANEL := 2.2          # mittelgroße Flächen (Schildsegmente 1,0 x 0,9)
const TOWER_POINT := 6.0
const TOWER_RING_INTENSITY := 1.3 # wie der Ring des Holo-Projektors (Shader: Farbe · Intensität · (0,1 + Rand · 1,2))
const TOWER_RING_TUBE := 0.3
const TOWER_RING_TILT := 0.2      # leicht gekippt, sonst sieht man einen Ring nicht drehen (er ist rund)
const RING_SPINS: Array[float] = [0.35, -0.28, 0.42]
const RING_LIFT: Array[float] = [4.0, 5.1, 6.2]    # über der Dachoberkante, oberhalb des Antennenmasts (3,35)
const MEGA_MIN_SIDE := 6.0        # gemessen: die Turmfronten der Stadt sind meist 7-9 m, bei 7 fiel jede zweite Wand weg
const MEGA_OUT := 0.32            # Bildebene der Riesenwand vor der Fassade (Rückplatte +0,06 … +0,30)
const MEGA_FRAME := 0.3           # Rand um das Bild: Rückplatte (+0,3) und Leuchtleisten (0,19 + 0,11)
## Beim Räumen vor der Wand (clear_mega_front) gehen auch Teile mit, die ein geräumtes Teil BERÜHREN – aber nur
## schmale (MEGA_CHAIN_WIDTH entlang der Fassade, MEGA_CHAIN_SIZE hoch) innerhalb dieses Saums um den Rahmen.
## So verschwinden Seitengeländer eines Balkons (bis 1,9 m neben dem Rahmen) und Leitern einer Feuerleiter mit,
## Plattformen und Brücken aber nicht – sonst lief die Kette eine ganze Etage unter den Rahmen.
const MEGA_CHAIN_REACH := 2.5
const MEGA_CHAIN_WIDTH := 1.0
const MEGA_CHAIN_SIZE := 3.5
const MEGA_PIECE_MIN := 0.5       # Reststücke zerschnittener Quader: mindestens so lang …
const MEGA_PIECE_THIN := 0.08     # … und so dick, sonst fallen sie weg
const MEGA_NEIGHBOUR_RANGE := 60.0   # Mittelpunktabstand, ab dem ein Nachbarhaus nicht mehr in die Wand reichen kann
## Nur was höchstens so weit vor der Fassade BEGINNT, gehört zur Fassade (tiefster Anbau: Skydeck 3,5 m). Ohne diese
## Grenze schnitt das Räumen über Hausgrenzen Löcher in das Haus gegenüber, das im Blick vor der Wand stand.
const MEGA_DEPTH := 4.0
## LICHT UNTER DER RIESENWAND (_mega_spill; Schalter und Stärken in Config, Block "TURMFUSS: LEDWAND")
const MEGA_GLOW_OUT := 0.03       # Zunge vor dem Putz: hinter Rückplatte (ab +0,06), Laufschrift (+0,05) und allem Anbau
const MEGA_GLOW_STOP := 3.9       # so hoch über dem Hausfuß endet sie: das Leuchtvordach reicht bis 3,83 (tower_dressing)
const MEGA_GLOW_MIN := 1.5        # kürzer lohnt kein Quad (Wand dicht über dem Vordach)
const MEGA_GLOW_SALT := 9749      # Positions-Hash für die Lage der Bahnen (kein Würfel)
const MEGA_GLOW_NEON_MIN := 0.5   # arme Viertel: unter diesem Neon-Faktor weder Zunge noch Teppich (wie die Turm-Lache)
const MEGA_POOL_RADIUS := 5.5     # halbe Tiefe des Teppichs: reicht bis über die Fahrbahnmitte (Gehweg 5,5 + 9 m)
const MEGA_POOL_PUSH := 2.5       # so weit rückt er von der Fassade ab: der Wandfuß gehört Schaufenster-, Eingangs- und Turm-Lache
const MEGA_POOL_MIN_RADIUS := 2.5 # passt weniger hin (Nachbarhaus, Hang, Sockelaufsatz), entfällt er
const MEGA_POOL_GROUND_TOL := 0.15   # so weit darf der Boden unter dem Teppich vom Hausfuß abweichen (Bordstein 0,1 zählt nicht)
## Bodenproben entlang der Normalen, in Radien ab MEGA_POOL_PUSH: nah, Mitte, fern (die Lache reicht von -0,4 bis +1,6)
const MEGA_POOL_PROBES: Array[float] = [-0.2, 0.6, 1.4]
const MEGA_POOL_BIG_AREA := 60.0  # = led_wall_light.MIN_AREA (das Skript wird nur bei LED_WALL_LIGHT geladen, darum die Zahl)
## Namen der Werbetafel-Anker, deren Teile das Räumen nie anfasst (eigene wie fremde)
const SCREEN_ANCHORS: Array[StringName] = [&"MegaScreen", &"FacadeScreen", &"ClubHolo"]
const SKY_BEAM_SHADER := preload("res://shaders/sky_write_beam.gdshader")
const SkyProjectorNode = preload("res://scripts/world/sky_projector_node.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const TICKER_BAND := 0.3
const TICKER_DROP: Array[float] = [1.5, 2.2]        # unter der Dachoberkante
const BLADE_SEGMENT := Vector3(1.0, 0.9, 0.3)      # steht 7 cm über den 0,16 m dicken Träger heraus: leuchtet beidseitig
const BLADE_PITCH := 1.2
const BEACON_COLOR := Color(1.0, 0.8, 0.45)        # Landefeuer: warmweiß, weder das Rot des Masts noch Neon
const APPROACH_COLOR := Color(0.7, 0.95, 1.0)
const APPROACH_CUBE := Vector3(0.3, 0.3, 0.3)
const APPROACH_PITCH := 2.0
const LOGO_ARM := 1.3             # so weit steht der Projektor vor der Fassade – siehe _logo_disc

var _ctx: BuildContext
var _font: SystemFont
var _sky_ad_count := 0
## Eigener Zufall für die Video-Auswahl, damit sich der Aufbau der Stadt nicht verschiebt
var _video_rng := RandomNumberGenerator.new()
## Hologramm-Materialien des Turmprogramms: ein ShaderMaterial je Farbe/Drehung/Phase statt drei je Turm
## (hologram() liefert immer ein neues Objekt; 286 Türme wären sonst bis zu 900 Materialien).
var _tower_holo_cache := {}
## Lichtzunge (led_wall_spill.gdshader): EIN Material für alle Wände (Farbe und Maße je Tafel als instance uniform),
## dazu eines je Plakatmotiv, wenn Config.MEGA_GLOW_IMAGE die Bildfarbe einmischt (Schlüssel: Instanz-ID des Plakatmaterials)
var _spill_base: ShaderMaterial
var _spill_images := {}
## false, solange ein Bildschirm gebaut wird, der gleich wieder verworfen wird (facade_screen): Seine Bilder sollen
## keine Motive im Umkreis belegen (image_for / BuildContext.note_image).
var _note_images := true
## Standorte der Himmelsprojektoren (sky_projector) – für den Mindestabstand
var _sky_projectors: Array[Vector3] = []
var _sky_draw_stream: AudioStream   # das Zeichengeräusch, einmal geladen für alle Projektoren


func _init(ctx: BuildContext) -> void:
	_ctx = ctx
	_video_rng.seed = Config.CITY_SEED + 4242
	# Systemschrift mit japanischen Zeichen; lateinische Buchstaben enthält sie ebenfalls
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(Config.JAPANESE_FONTS)
	_font.font_weight = 700


## Textbreite in "em" (Vielfache der Schriftgröße): japanische Zeichen sind etwa doppelt so breit.
static func text_width_em(text: String) -> float:
	var width := 0.0
	for i in text.length():
		width += 1.0 if text.unicode_at(i) >= 0x2E80 else 0.6
	return width


# ==============================================================================
#  AN GEBÄUDEN
# ==============================================================================

## Beschriftetes Neonschild flach an der Fassade.
func text_sign(body: Node3D, size: Vector3, normal: Vector3) -> void:
	const FONT_SIZE := 64
	var neon := _ctx.pick_neon()
	var text: String = _ctx.pick(_ctx.sign_texts())
	var side_length := MeshFactory.side_half_length(size, normal) * 2.0

	var pixel_size := 0.008
	var text_width := text_width_em(text) * FONT_SIZE * pixel_size
	if text_width > side_length - 0.8:
		pixel_size *= maxf(0.5, side_length - 0.8) / text_width
		text_width = maxf(0.5, side_length - 0.8)

	var y_low := -size.y / 2.0 + 3.6  # über dem Schaufenster
	var y := _ctx.rng.randf_range(y_low, maxf(y_low, size.y / 2.0 - 1.5))
	var sign_node := facade_anchor(body, "Sign", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) + 0.1) + Vector3(0.0, y, 0.0))
	# Kennung statt Name: Das zweite Schild eines Hauses heißt nicht mehr "Sign" (Godot benennt um)
	sign_node.set_meta("text_sign", true)
	sign_node.set_meta("sign_text", text)   # building_builder._add_sign_dancer liest den Text (Rotlicht-Schild → Tänzerin davor)

	# Dunkle Trägerplatte mit leuchtendem Rahmen
	var plate_size := Vector3(text_width + 0.5, FONT_SIZE * pixel_size * 1.6, 0.08)
	sign_node.add_child(MeshFactory.instance(MeshFactory.box(plate_size), _ctx.materials.roof, Vector3.ZERO))
	sign_node.add_child(MeshFactory.instance(
		MeshFactory.box(plate_size + Vector3(0.12, 0.12, -0.04)), _ctx.materials.emissive(neon, 2.0), Vector3(0.0, 0.0, -0.03), false))

	var label := neon_label(text, FONT_SIZE, pixel_size, 10, neon)
	label.position = Vector3(0.0, 0.0, 0.06)
	sign_node.add_child(label)

	if _ctx.rng.randf() < 0.5:
		var glow := MeshFactory.omni_light(neon, 2.5, 7.0, Vector3(0.0, -0.5, 1.2))
		sign_node.add_child(glow)
		if _ctx.rng.randf() < 0.35:
			_ctx.lights.add_flicker(glow)
	_tower_programme(body, size, normal)


## Senkrechter Neonstreifen an einer Fassade.
func neon_strip(body: Node3D, size: Vector3, normal: Vector3) -> void:
	var rng := _ctx.rng
	var neon := _ctx.pick_neon()
	var top := size.y / 2.0
	var panel_h := minf(rng.randf_range(2.0, 5.0), size.y - 4.0)
	if panel_h < 1.0:
		return
	var y_low := -top + 3.2 + panel_h / 2.0
	var y_high := maxf(y_low, top - panel_h / 2.0 - 0.3)
	var tangent := normal.cross(Vector3.UP)
	var half_side := MeshFactory.side_half_length(size, normal)
	var panel_pos := normal * (MeshFactory.facade_half_extent(size, normal) + 0.35) \
		+ tangent * rng.randf_range(-maxf(0.0, half_side - 0.5), maxf(0.0, half_side - 0.5)) \
		+ Vector3(0.0, rng.randf_range(y_low, y_high), 0.0)

	var strip := MeshFactory.instance(
		MeshFactory.box(MeshFactory.wall_box(0.6, panel_h, 0.15, normal)), _ctx.materials.emissive(neon, 4.0), panel_pos, false)
	body.add_child(strip)
	# Lichtlache und Leuchte gehören zum Streifen: Räumt clear_mega_front ihn, gehen sie mit (Meta "mega_source")
	if Config.LIGHT_POOLS:
		var pool := MeshFactory.light_pool(_ctx.materials.light_pool(neon), panel_pos, normal, -top, 3.2)
		pool.set_meta("mega_source", strip)
		body.add_child(pool)

	if rng.randf() < 0.4:
		var glow := MeshFactory.omni_light(neon, 2.0, 6.0, panel_pos + normal)
		glow.set_meta("mega_source", strip)
		body.add_child(glow)
		if rng.randf() < 0.35:
			_ctx.lights.add_flicker(glow)
	_tower_programme(body, size, normal)


## Großer animierter Bildschirm an der Fassade (oberes Drittel), mit Text darunter.
## Steht auf dieser Seite schon die Videowand des Turmprogramms (Meta "mega_side"), wird der Bildschirm
## gebaut und gleich wieder verworfen: Alle Züge aus dem Stadt-RNG fallen wie immer, nur das Ergebnis
## kommt nicht in die Szene – die beiden lägen sonst ineinander.
func facade_screen(body: Node3D, size: Vector3, normal: Vector3) -> void:
	var half_side := MeshFactory.side_half_length(size, normal)
	var w := minf(half_side * 1.6, 7.0)
	var h := minf(size.y * 0.4, 8.0)
	# Neben Röhre und Strebepfeiler des Detailpasses so schmal wie nötig (wie _mega_screen); reicht der Platz nicht
	# für 2 m oder hängt hier schon die Club-Tafel, wird der Bildschirm gebaut und verworfen (Würfe wie immer).
	var room := _free_half_width(body, normal) - 0.2
	if room < INF:
		w = minf(w, 2.0 * room)
	# Unter 0,45:1 passt kein Plakat mehr (gemessen: 2,4 x 8 m zeigten nur 55 % der Bildbreite)
	var discard: bool = body.get_meta("mega_side", Vector3.ZERO) == normal or _side_has(body, "ClubHolo", normal) \
		or w < 2.0 or w / h < 0.45
	w = maxf(w, 1.0)
	var color_a := _ctx.pick_neon()
	var color_b := _ctx.pick_neon()
	var content: int = _ctx.pick(_ctx.contents("screen_contents", SCREEN_CONTENTS))
	var text: String = _ctx.pick(_ctx.sign_texts())

	var panel := facade_anchor(body, "FacadeScreen", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) + 0.3) + Vector3(0.0, size.y / 2.0 - h / 2.0 - 1.2, 0.0))
	panel.add_child(MeshFactory.instance(MeshFactory.box(Vector3(w + 0.4, h + 0.4, 0.2)), _ctx.materials.metal, Vector3(0.0, 0.0, -0.12)))
	_note_images = not discard   # ein verworfener Bildschirm soll keine Motive im Umkreis belegen
	var screen := _screen(Vector2(w, h), color_a, color_b, content, body.global_position + panel.position, 101)
	_note_images = true
	panel.add_child(screen)
	var shown := Vector2(w, h)
	if screen is MeshInstance3D and (screen as MeshInstance3D).mesh is QuadMesh:
		shown = ((screen as MeshInstance3D).mesh as QuadMesh).size   # ein Video ist auf 3:2 gebracht
	var pool: Node3D = null
	if Config.LIGHT_POOLS:
		# Große Fläche hoch oben: weiter, schwächer eingefärbter Schein auf dem Gehweg davor
		pool = MeshFactory.light_pool(_ctx.materials.light_pool(color_a.lerp(color_b, 0.5).darkened(0.35)),
			normal * MeshFactory.facade_half_extent(size, normal), normal, -size.y / 2.0, 4.5)
		body.add_child(pool)

	# Die Schrift gehört zur Holo-Grafik; ein Plakatbild trägt seine eigene (der Text-Wurf oben fällt trotzdem)
	if not screen.has_meta("shows_image"):
		var label := neon_label(text, 96, minf(0.006, (w - 0.4) / (text_width_em(text) * 96.0)), 12, Color(1.0, 1.0, 1.0))
		label.outline_modulate = Color(color_a.r * 0.5, color_a.g * 0.5, color_a.b * 0.5)
		label.position = Vector3(0.0, -h / 2.0 + 0.7, 0.03)
		panel.add_child(label)

	panel.add_child(MeshFactory.omni_light(color_a.lerp(color_b, 0.5), 1.6, 10.0, Vector3(0.0, 0.0, 2.5)))
	if discard:
		body.remove_child(panel)
		# queue_free, NIE free(): Node.free() gibt die RenderingServer-Instanzen SYNCHRON frei und zwingt den
		# Render-Thread mitten im Stadtaufbau zu einem Sync je Aufruf. Gemessen (gefenstert): mit free() wuchs der
		# Prozess um ~170 MB/s auf 24 GB, ohne dass die Stadt je fertig wurde; mit queue_free steht sie nach
		# 25 s bei 3,4 GB. Headless fällt das nicht auf (Dummy-Renderer, kein Sync).
		panel.queue_free()
		if pool != null:   # der Schein eines Bildschirms, den es nicht gibt
			body.remove_child(pool)
			pool.queue_free()
	else:
		# Auch vor diesem Bildschirm wird geräumt (Neonröhren, Bänder, Ausleger liefen quer über die Bilder)
		var cy := size.y / 2.0 - h / 2.0 - 1.2
		add_frame(body, {
			"normal": normal,
			"wall": MeshFactory.facade_half_extent(size, normal),
			"plane": MeshFactory.facade_half_extent(size, normal) + 0.3,
			"rect": Rect2(-shown.x / 2.0 - 0.2, cy - shown.y / 2.0 - 0.2, shown.x + 0.4, shown.y + 0.4),
			"image_top": cy + shown.y / 2.0,
		})
	_tower_programme(body, size, normal)


## Ausleger-Schild: ragt quer zur Fassade in die Straße, Buchstaben senkrecht gestapelt,
## von beiden Seiten lesbar.
func blade_sign(body: Node3D, size: Vector3, normal: Vector3) -> void:
	const FONT_SIZE := 64
	var rng := _ctx.rng
	var height := minf(rng.randf_range(3.0, 6.0), size.y - 4.5)
	if height < 2.0:
		return
	var neon := _ctx.pick_neon()
	var text: String = _ctx.pick(_ctx.blade_texts())
	var tangent := normal.cross(Vector3.UP)
	var half_side := MeshFactory.side_half_length(size, normal)
	var along := (1.0 if rng.randf() < 0.5 else -1.0) * maxf(0.0, half_side - 0.7)
	var y_low := -size.y / 2.0 + 3.5 + height / 2.0
	var y := rng.randf_range(y_low, maxf(y_low, size.y / 2.0 - height / 2.0 - 0.5))
	# Hängt an dieser Ecke schon das gestapelte Turmschild (_blade_stack), rückt das Schild darunter.
	# Nur das ERGEBNIS des Wurfs ändert sich, der Wurf selbst fällt wie immer.
	if body.get_meta("blade_stack_side", Vector3.ZERO) == normal and signf(along) == float(body.get_meta("blade_stack_corner", 0.0)):
		var below: float = float(body.get_meta("blade_stack_bottom", 0.0)) - height / 2.0 - 0.3
		if below >= y_low:
			y = minf(y, below)

	# Lokales +Z zeigt entlang der Fassade -> die Schildfläche steht quer zur Wand
	var anchor := Node3D.new()
	anchor.name = "BladeSign"
	anchor.position = normal * (MeshFactory.facade_half_extent(size, normal) + 0.85) + tangent * along + Vector3(0.0, y, 0.0)
	anchor.rotation.y = atan2(tangent.x, tangent.z)
	body.add_child(anchor)

	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(1.32, height + 0.12, 0.08)), _ctx.materials.emissive(neon, 3.0), Vector3.ZERO, false))
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(1.2, height, 0.18)), _ctx.materials.roof, Vector3.ZERO))
	# Halterung zur Wand
	for dy: float in [-height * 0.35, height * 0.35]:
		var bracket := MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.08, 0.08, 0.3, normal)), _ctx.materials.metal,
			anchor.position - normal * 0.75 + Vector3(0.0, dy, 0.0))
		bracket.set_meta("mega_source", anchor)   # geht mit, wenn clear_mega_front das Schild räumt
		body.add_child(bracket)

	var stacked := "\n".join(text.split(""))
	var pixel_size := minf(0.011, height * 0.92 / (text.length() * FONT_SIZE * 1.25))
	for side: float in [1.0, -1.0]:
		var label := neon_label(stacked, FONT_SIZE, pixel_size, 10, neon)
		label.position = Vector3(0.0, 0.0, side * 0.1)
		label.rotation.y = 0.0 if side > 0.0 else PI
		anchor.add_child(label)

	if rng.randf() < 0.3:
		anchor.add_child(MeshFactory.omni_light(neon, 1.8, 6.0, Vector3.ZERO))
	_tower_programme(body, size, normal)


## Laufschrift-Band, das sich auf einer Etage um die angegebenen Seiten zieht.
func ticker_band(body: Node3D, size: Vector3, sides: Array[Vector3]) -> void:
	var floors := int(size.y / 3.0)
	if floors < 4:
		return
	var y := -size.y / 2.0 + _ctx.rng.randi_range(2, floors - 2) * 3.0 + 1.5
	var mat := _ctx.materials.holo(_ctx.pick_neon(), _ctx.pick_neon(), CONTENT_TICKER, _ctx.rng.randf() * 10.0)
	for normal in sides:
		var anchor := facade_anchor(body, "Ticker", normal, normal * (MeshFactory.facade_half_extent(size, normal) + 0.05) + Vector3(0.0, y, 0.0))
		var quad := QuadMesh.new()
		quad.size = Vector2(MeshFactory.side_half_length(size, normal) * 2.0 - 0.2, 0.9)
		anchor.add_child(MeshFactory.instance(quad, mat, Vector3.ZERO, false))
	if not sides.is_empty():
		_tower_programme(body, size, sides[0])


## Große Werbetafel auf Stützen auf dem Dach, zur Kamera gedreht.
func rooftop_billboard(body: Node3D, size: Vector3) -> void:
	var rng := _ctx.rng
	var normal: Vector3 = _ctx.pick([Vector3.RIGHT, Vector3.BACK])
	var w := minf(MeshFactory.side_half_length(size, normal) * 1.8, 9.0)
	var h := rng.randf_range(2.8, 4.5)
	var legs := 1.2
	var anchor := facade_anchor(body, "RooftopBillboard", normal,
		normal * MeshFactory.facade_half_extent(size, normal) * 0.4 + Vector3(0.0, size.y / 2.0 + 0.25 + legs + h / 2.0, 0.0))

	for x: float in [-w * 0.35, w * 0.35]:
		anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.18, legs + h, 0.18)), _ctx.materials.metal,
			Vector3(x, -(legs + h) / 2.0 + h / 2.0 - h / 2.0, -0.3)))
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(w + 0.3, h + 0.3, 0.25)), _ctx.materials.metal, Vector3(0.0, 0.0, -0.15)))
	var color_a := _ctx.pick_neon()
	var color_b := _ctx.pick_neon()
	anchor.add_child(_screen(Vector2(w, h), color_a, color_b, _ctx.pick(_ctx.contents("screen_contents", SCREEN_CONTENTS)),
		body.global_position + anchor.position, 103))
	if rng.randf() < 0.5:
		anchor.add_child(MeshFactory.omni_light(color_a, 3.0, 12.0, Vector3(0.0, -h / 2.0, 2.0)))


# ==============================================================================
#  TURMPROGRAMM – was ein Hochhaus aus 70 m Entfernung von einem hohen Haus unterscheidet
# ==============================================================================
#  REGELN: kein Zug aus _ctx.rng (eigener Würfel aus der Position, TOWER_SALT), keine Light3D (die Bildrate
#  hängt an der Zahl sichtbarer Lichter – alles leuchtet über Emissionsmaterial), feste Maße für den
#  Mesh-Cache, Wiederholtes als MultiMesh. Bei 50° Kameraneigung ist ein Turm 60–120 Bildpunkte hoch:
#  Es zählen Silhouette (Ringe, Schild, Masten), Lichtsignatur (Bänder, Wand) und Wiederholung (Landefeuer).
#  Das Programm hängt sich an die vorhandenen Aufrufe des Stadtbaus (text_sign, blade_sign, neon_strip,
#  facade_screen, ticker_band) – der erste davon baut es, ein Meta am Körper verhindert das zweite Mal.
#  So braucht building_builder keinen neuen Aufruf, und die Werbedichte des Viertels (ad_boost) hebt die
#  Chancen wie bei den übrigen Schildern Richtung 1.

## Das Programm eines Turms. normal = eine zur Straße und zur Kamera zeigende Seite (der Aufrufer weiß es).
func _tower_programme(body: Node3D, size: Vector3, normal: Vector3) -> void:
	if size.y <= TOWER_MIN_HEIGHT or normal.length_squared() < 0.5 or body.has_meta("tower_ads"):
		return
	body.set_meta("tower_ads", true)
	var at := body.global_position
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(at.x * 10.0), TOWER_SALT, roundi(at.z * 10.0)))
	var boost: float = _ctx.ad_boost()

	# Erst alle Würfe, dann bauen: Was ein Turm bekommt, hängt nur von seiner Position und dem Viertel ab.
	var want_rings := rng.randf() < lerpf(0.35, 0.7, boost)
	var want_mega := rng.randf() < lerpf(0.3, 0.75, boost)
	var want_ticker := rng.randf() < lerpf(0.45, 0.85, boost)
	var want_blades := rng.randf() < lerpf(0.4, 0.8, boost)
	var want_beacons := rng.randf() < lerpf(0.5, 0.9, boost)
	var want_disc := rng.randf() < lerpf(0.3, 0.6, boost)
	if not (want_rings or want_mega or want_ticker or want_blades or want_beacons or want_disc):
		want_beacons = true  # kein Turm ohne Programm
	var color_a := _tower_neon(rng)
	var color_b := _tower_neon(rng)

	# Das oberste Dach: bei einem zurückgesetzten Aufbau ("_Tier") dessen Deckel, sonst das Hauptdach
	var roof_body: Node3D = body
	var roof_size := size
	var roof_top := size.y / 2.0
	for child in body.get_children():
		if child is StaticBody3D and String(child.name).ends_with("_Tier") and child.get_child_count() > 0:
			var tier_mesh := child.get_child(0) as MeshInstance3D
			if tier_mesh != null and tier_mesh.mesh is BoxMesh:
				roof_body = child
				roof_size = (tier_mesh.mesh as BoxMesh).size
				roof_top = size.y / 2.0 + roof_size.y

	var count := 0
	if want_rings and not _roof_taken(roof_body):
		_holo_rings(body, roof_size, roof_top, rng, color_a)
		count += 1
	if want_mega and _mega_screen(body, size, normal, rng, color_a, color_b):
		count += 1
	if want_ticker:
		_ticker_ring(body, size, color_a, color_b)
		count += 1
	# Nicht auf der Seite der Riesenwand: Das Schild hängt an der Ecke im Rahmen und würde am Ende des Hausbaus
	# ohnehin geräumt – blade_sign wiche dann einem Schild aus, das es nicht mehr gibt.
	if want_blades and body.get_meta("mega_side", Vector3.ZERO) != normal and _blade_stack(body, size, normal, rng, color_b):
		count += 1
	if want_beacons or count == 0:
		_drone_beacons(body, size, normal, rng)
	if want_disc:
		_logo_disc(body, size, normal, rng, color_a, color_b)


## Neonfarbe aus der Palette des Viertels – mit dem EIGENEN Würfel, nicht mit _ctx.pick_neon().
func _tower_neon(rng: RandomNumberGenerator) -> Color:
	var palette: Array = _ctx.district.get("neon", Config.NEON_COLORS)
	return palette[rng.randi() % palette.size()]


## Steht auf dem Dach schon eine Tafel (Stadtbau oder Bautyp)? Dann keine Ringe – sie schnitten hindurch.
static func _roof_taken(roof_body: Node3D) -> bool:
	for child in roof_body.get_children():
		if child.name == "RooftopBillboard" or child.name == "TypeRoofSign":
			return true
	return false


## Hologramm-Material aus dem eigenen Cache (siehe _tower_holo_cache). phase 0..3 versetzt die Animation
## in vier Stufen – ganz ohne Versatz liefen alle Ringe einer Farbe stadtweit im Gleichtakt.
func _tower_hologram(color: Color, intensity: float, spin: float, tilt: float, phase: int) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f|%.2f|%d" % [color.to_html(false), intensity, spin, tilt, phase]
	if not _tower_holo_cache.has(key):
		_tower_holo_cache[key] = _ctx.materials.hologram(color, intensity, spin, tilt, float(phase) * 2.7)
	return _tower_holo_cache[key]


## Drei schwebende Hologramm-Ringe über der Dachmitte, gestapelt, leicht gekippt und gegenläufig drehend
## (der Vertex-Shader von hologram.gdshader dreht – keine Zeile GDScript je Bild). Der äußere Radius bleibt
## unter 0,3·Grundriss, damit die Ringe über dem Dach stehen und nicht über der Straße; sie beginnen 4 m über
## der Dachkante, oberhalb des Antennenmasts (3,35 m) und oberhalb von Rooftop.HEAD_ROOM – auf einem
## begehbaren Deck sperren sie nichts.
func _holo_rings(body: Node3D, roof_size: Vector3, roof_top: float, rng: RandomNumberGenerator, color: Color) -> void:
	var rings := Node3D.new()
	rings.name = "HoloRings"
	rings.position = Vector3(0.0, roof_top, 0.0)
	body.add_child(rings)
	var outer := clampf(snappedf(minf(roof_size.x, roof_size.z) * 0.3, 0.5), 1.5, 4.0)
	var phase := rng.randi() % 4
	for i in RING_LIFT.size():
		var r := maxf(outer - 0.5 * float(i), 1.0)
		var tilt := TOWER_RING_TILT * (1.0 if i % 2 == 0 else -1.0)
		rings.add_child(MeshFactory.instance(MeshFactory.torus(r - TOWER_RING_TUBE, r, 24, 8),
			_tower_hologram(color, TOWER_RING_INTENSITY, RING_SPINS[i], tilt, phase), Vector3(0.0, RING_LIFT[i], 0.0), false))
	# SKY-TÄNZERIN (Pleasure District, Nutzer 2026-10-14; Inhalt 5 gibt es nur dort): In etwa jeder zweiten Ringsäule
	# schwebt eine 3D-Tänzerin – Schenkel im unteren Ring (4,0), Brust im mittleren (5,1), der obere (6,2) als
	# Heiligenschein. Füße 2,35 über der Dachkante, also über Deck (0,25) + Rooftop.HEAD_ROOM (2,0): deck_blockers
	# zählt sie nicht, das Deck bleibt frei. Kein Zug aus dem Turmwürfel (phase ist oben gezogen), die Wahl kommt aus
	# der Position (Salz 9864). Hat der Detailpass (tower_dressing._holo) schon eine, bleibt es bei der (Meta).
	var at := body.global_position
	if not body.has_meta("sky_dancer") and _ctx.contents("projection_contents", PROJECTION_CONTENTS).has(CONTENT_DANCER) \
			and posmod(hash(Vector3i(roundi(at.x * 10.0), 9864, roundi(at.z * 10.0))), 2) == 0:
		var girl := HoloDancer.create(rings, 4.0, phase, float(phase) * HoloDancer.LOOP / 4.0, 0.8)
		if girl != null:
			girl.position = Vector3(0.0, 2.35, 0.0)
			girl.rotation.y = PI / 4.0   # zur Kamera (+X/+Z)
			body.set_meta("sky_dancer", true)


## Riesige Videowand über mehrere Etagen im oberen Teil der Fassade: Rahmen, zwei senkrechte Leuchtleisten,
## darin ein Bildschirm (Plakat, Werbevideo oder Holo-Inhalt). Gruppe "ad_screens" wie jeder Bildschirm von
## _screen() (Messläufe zählen sie; die Fahndung schaltet seit 26.09. nur die Kreuzungen um, wanted_posters.gd).
## false, wenn die Seite zu schmal ist oder dort schon der Bildschirm des Stadtbaus (facade_screen) hängt;
## ist die Wand zuerst da, merkt sich der Körper die Seite ("mega_side") und facade_screen weicht.
func _mega_screen(body: Node3D, size: Vector3, normal: Vector3, rng: RandomNumberGenerator, color_a: Color, color_b: Color) -> bool:
	var side := MeshFactory.side_half_length(size, normal) * 2.0
	if side < MEGA_MIN_SIDE or _side_has(body, "FacadeScreen", normal):
		return false
	var w := clampf(snappedf(side - 2.0, 1.0), 4.0, 12.0)
	# Röhre und Strebepfeiler des Detailpasses (tower_dressing, Meta "facade_blockers") stehen über die ganze Höhe
	# bis 1 m vor der Fassade – herausschneiden ließe sich das nicht (Leuchtspur und Maschinenraum blieben in der
	# Luft). Die Wand wird deshalb so schmal, dass ihr Rahmen danebenpasst; reicht es nicht für 4 m, keine Wand.
	var room := _free_half_width(body, normal) - MEGA_FRAME   # halbe Bildbreite, die frei ist
	if room < INF:
		w = minf(w, floorf(2.0 * room))
		if w < 4.0:
			return false
	var h := clampf(snappedf(size.y * 0.42, 1.0), 6.0, 15.0)
	h = minf(h, size.y - 6.0)  # das Erdgeschoss und die Etage darüber bleiben frei
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var material: Material = null
	var contents: Array = _ctx.contents("screen_contents", SCREEN_CONTENTS)
	var content: int = contents[rng.randi() % contents.size()]
	# PLAKAT: Ein Teil der großen Wände zeigt ein festes Bild statt Holo-Grafik oder Video – und darf dabei
	# höher werden als beides (Config.POSTER_MAX_HEIGHT): Es ist das eine Motiv, das die Fassade trägt.
	# Eigener Würfel aus der Hausposition (POSTER_SALT), damit der Turmwürfel rng unangetastet bleibt.
	var poster_rng := RandomNumberGenerator.new()
	var at := body.global_position
	poster_rng.seed = hash(Vector3i(roundi(at.x * 10.0), POSTER_SALT, roundi(at.z * 10.0)))
	var poster_phase := poster_rng.randf() * 10.0
	var is_poster := false
	# Welche Bilder hier hängen dürfen: zu Hause (Viertel / Nähe eines Bautyps) und allgemein (ad_posters.gd)
	var pools: Array = AdPosters.candidates(Districts.at_position(at), func(types: Array) -> bool:
		return _ctx.near_type(types, at, Config.POSTER_NEAR_RADIUS))
	var home: Array[int] = pools[0]
	var general: Array[int] = pools[1]
	var chance := Config.AD_POSTER_HOME_CHANCE if not home.is_empty() else Config.AD_POSTER_CHANCE
	if not (home.is_empty() and general.is_empty()) and poster_rng.randf() < chance:
		# Meist das Heimat-Plakat. Passt das gewählte nicht an diese Wand (Querformat an schmaler Turmfront,
		# Bilddatei fehlt), nimmt die Wand das nächste – erst aus derselben Liste, dann aus der anderen.
		var home_first := not home.is_empty() and (general.is_empty() or poster_rng.randf() < Config.AD_POSTER_HOME_SHARE)
		var order: Array[int] = []
		order.append_array(_rotated(home if home_first else general, poster_rng.randi()))
		order.append_array(_rotated(general if home_first else home, poster_rng.randi()))
		for pick: int in _fresh_first(order, at):
			var dims := _poster_size(AdPosters.aspect(pick), side, minf(size.y, AdPosters.max_height(pick) + 6.0), room)
			if dims == Vector2.ZERO:
				continue
			var poster_material: Material = _ctx.materials.poster(pick)
			if poster_material == null:
				continue
			material = poster_material
			is_poster = true
			quad.size = dims
			_ctx.note_image(pick, at)
			break
	# Ein Teil zeigt ein Werbevideo; die Fläche bekommt dann genau das 3:2-Format des Videos, wenn das noch
	# in die Fassade passt – sonst Holo-Inhalt im vorgesehenen Hochformat
	# Der Videowurf fällt IMMER, auch wenn das Plakat die Wand schon hat: Er stand vor dem Plakat in der
	# Reihe, und bei kurzgeschlossenem 'and' fiele er aus. Damit ist ein Turm OHNE Plakat Zug für Zug
	# derselbe wie vorher. Ein Turm MIT Plakat zieht zwangsläufig weniger (kein Videoindex, keine
	# Holo-Phase) – sein eigenes Programm (Ticker, Schilder, Baken) fällt deshalb anders aus als vorher.
	# Das betrifft nur diesen einen Turm: Der Würfel ist aus seiner Position geseedet, der Stadt-RNG
	# bleibt unberührt, und kein anderes Haus verschiebt sich.
	var video_roll := rng.randf()
	if material == null and video_roll < Config.AD_VIDEO_CHANCE and w / AdVideos.aspect() <= size.y - 6.0:
		material = _ctx.materials.video(rng.randi() % AdVideos.VIDEOS.size(), rng.randf() * 60.0)
		if material != null:
			quad.size = Vector2(w, w / AdVideos.aspect())
	if material == null:
		# Auch ohne Plakatwurf ein echtes Bild statt der Holo-Platzhalter (Wand behält ihr Maß, der Shader
		# beschneidet). Der Wurf für die Holo-Phase fällt weiter – der Turmwürfel bleibt Zug für Zug gleich.
		var holo_phase := rng.randf() * 10.0
		var image := image_for(quad.size, at, 107)
		if image >= 0:
			material = _ctx.materials.poster(image)
			is_poster = true
		else:
			material = _with_aspect(_ctx.materials.holo(color_a, color_b, content, holo_phase), quad.size.x / quad.size.y)
	body.set_meta("mega_side", normal)

	var top := size.y / 2.0
	var center_y := top - 1.0 - quad.size.y / 2.0
	# Rahmen für clear_mega_front und die Fensterposten (lookouts.gd): Seite, Bildebene, das Rechteck
	# (entlang der Fassade, Höhe) samt Rand und die Oberkante des BILDES – alles körperlokal. Die Wand hängt
	# mittig auf der Seite.
	add_frame(body, {
		"normal": normal,
		"wall": MeshFactory.facade_half_extent(size, normal),
		"plane": MeshFactory.facade_half_extent(size, normal) + MEGA_OUT,
		"rect": Rect2(-quad.size.x / 2.0 - MEGA_FRAME, center_y - quad.size.y / 2.0 - MEGA_FRAME,
			quad.size.x + 2.0 * MEGA_FRAME, quad.size.y + 2.0 * MEGA_FRAME),
		"image_top": center_y + quad.size.y / 2.0,
	})
	var panel := facade_anchor(body, "MegaScreen", normal,
		normal * (MeshFactory.facade_half_extent(size, normal) + MEGA_OUT) + Vector3(0.0, center_y, 0.0))
	panel.add_child(MeshFactory.instance(MeshFactory.box(Vector3(quad.size.x + 0.6, quad.size.y + 0.6, 0.24)), _ctx.materials.metal,
		Vector3(0.0, 0.0, -0.14)))
	var screen := MeshFactory.instance(quad, material, Vector3.ZERO, false)
	screen.add_to_group("ad_screens")  # alle Werbe-Bildschirme (Messläufe); Fahndungsbilder nur über Kreuzungen
	if is_poster:
		# Format und Flackertakt gehören der TAFEL, nicht dem Material (ad_poster.gdshader: instance uniform):
		# So teilen sich alle Plakate der Stadt ein Material – sonst hätte jede Wand ihr eigenes.
		screen.set_instance_shader_parameter("screen_aspect", quad.size.x / quad.size.y)
		screen.set_instance_shader_parameter("phase", poster_phase)
		screen.add_to_group("ad_posters")   # für Messläufe zählbar
	panel.add_child(screen)
	# Leuchtleisten links und rechts über die volle Höhe – die Kanten, die man aus der Ferne noch liest
	var strip := _ctx.materials.emissive(color_a, TOWER_STRIP)
	for s: float in [-1.0, 1.0]:
		panel.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.22, quad.size.y + 0.6, 0.14)), strip,
			Vector3(s * (quad.size.x / 2.0 + 0.19), 0.0, 0.0), false))
	# Lichtzunge an der eigenen Fassade und Lichtteppich auf der Straße – NACH allen Würfen, selbst ohne Wurf
	if Config.mega_pool_on():
		var poster_mat: ShaderMaterial = null
		if is_poster:
			poster_mat = material as ShaderMaterial   # nur das Plakat trägt ein Bild mit Mipmaps (Holo und Video nicht)
		_mega_spill(body, panel, size, normal, quad.size, color_a, poster_mat)
	return true


## LICHT UNTER DER RIESENWAND (Config.mega_pool_on) – zwei Teile, beide ohne Light3D und ohne Würfelzug (weder _ctx.rng
## noch Turm- oder Plakatwürfel; die Lage der Bahnen kommt aus einem Positions-Hash mit eigenem Salz):
##   LICHTZUNGE (Config.mega_glow_on): additives Quad MEGA_GLOW_OUT vor der Fassade, so breit wie die Rückplatte, von
##     der Bildunterkante abwärts. Die oberen 0,3 m stecken hinter dem Rand der Rückplatte – keine Naht. Hängt UNTER dem
##     Anker "MegaScreen": clear_mega_front fasst sie nie an, und verwirft die Stadtteil-Dimmung die Wand, geht sie mit.
##     Was unter der Wand vor der Fassade hängt, verdeckt sie (Tiefentest) und steht als Silhouette im Schein.
##     Reichweite = Länge / Config.MEGA_GLOW_REACH_DIV; hängt die Wand über dem Bild (Unterkante über
##     Config.MEGA_GLOW_HIGH_EDGE), wird die Zunge bis MEGA_GLOW_LENGTH_HIGH lang.
##   LICHTTEPPICH: Lichtlache als Streifen auf Gehweg und Fahrbahn, Kind des Körpers wie jede Lache (Einsturz,
##     Stromausfall, Schnittansicht, Grafik-Panel "light_pools" nehmen sie mit). Nur so weit, wie der Boden davor auf
##     Höhe des Hausfußes liegt (_pool_radius); vor einem Nachbarhaus und an der Turm-Lache kürzt trim_mega_pools.
## Beide tragen das Meta "glow_only": underground_plan zählt sie nicht als Fassadendeko (Brücken- und Kioskplan bleiben
## gleich). NICHT in der Gruppe "ad_screens" (led_wall_light zählt sie).
## ARME VIERTEL: Beide folgen dem Neon-Faktor des Viertels (DistrictLighting.neon_factor, kein Würfel) – schwächer, unter
## MEGA_GLOW_NEON_MIN gar nicht.
## image = Größe des Bildes, color = Farbe der Leuchtleisten, poster = Plakatmaterial der Wand oder null.
func _mega_spill(body: Node3D, panel: Node3D, size: Vector3, normal: Vector3, image: Vector2, color: Color,
		poster: ShaderMaterial) -> void:
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var at := body.global_position
	var factor := DistrictLighting.neon_factor(at)
	if factor < MEGA_GLOW_NEON_MIN:
		return
	if Config.mega_glow_on():
		# Unterkante der Rückplatte über dem Hausfuß (körperlokal; panel.position.y ist die Bildmitte) und der Platz
		# darunter bis über das Vordach
		var edge := panel.position.y - image.y / 2.0 - MEGA_FRAME + size.y / 2.0
		var length := clampf(image.y * 0.6, Config.MEGA_GLOW_LENGTH.x, Config.MEGA_GLOW_LENGTH.y)
		if edge > Config.MEGA_GLOW_HIGH_EDGE:
			length = Config.MEGA_GLOW_LENGTH_HIGH
		length = minf(length, edge - MEGA_GLOW_STOP)
		var spill: ShaderMaterial = _spill_material(poster) if length >= MEGA_GLOW_MIN else null
		if spill != null:
			var sheet := QuadMesh.new()
			sheet.size = Vector2(image.x + 2.0 * MEGA_FRAME, length + MEGA_FRAME)
			var tongue := MeshFactory.instance(sheet, spill,
				Vector3(0.0, -image.y / 2.0 - sheet.size.y / 2.0, MEGA_GLOW_OUT - MEGA_OUT), false)
			tongue.name = "MegaSpill"
			tongue.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			tongue.set_instance_shader_parameter("tint", color)
			tongue.set_instance_shader_parameter("spill",
				Vector4(sheet.size.x, sheet.size.y, length / Config.MEGA_GLOW_REACH_DIV, factor))
			tongue.set_instance_shader_parameter("seed",
				float(posmod(hash(Vector3i(roundi(at.x * 10.0), MEGA_GLOW_SALT, roundi(at.z * 10.0))), 1000)) * 0.1)
			if poster != null:
				tongue.set_instance_shader_parameter("screen_aspect", image.x / image.y)
			tongue.set_meta("glow_only", true)      # underground_plan._body_shapes: keine Fassadendeko
			tongue.set_meta("keep_visible", true)   # level_of_detail: lebt so lange wie die Wand (kein Wegspringen bei 150 m)
			panel.add_child(tongue)
	if Config.LIGHT_POOLS:
		# Nur wo der Boden davor auf Höhe des Hausfußes liegt: Auf einem Sockelaufsatz läge der Teppich auf dem Podest, am
		# Hang schnitte ihn die Straße oder er schwebte über ihr
		var radius := _pool_radius(at, normal, half_ext, at.y - size.y / 2.0)
		if radius >= MEGA_POOL_MIN_RADIUS:
			var along := minf(image.x + 2.0, MeshFactory.side_half_length(size, normal) * 2.0)
			var dark := Config.MEGA_POOL_DARKEN_BIG if image.x * image.y >= MEGA_POOL_BIG_AREA else Config.MEGA_POOL_DARKEN
			# Neutralen Anteil halb zurücknehmen (ICE, GOLD), dann abdunkeln: Teppich + Schaufensterlache + Projektor nie weiß
			var neutral := minf(color.r, minf(color.g, color.b)) * 0.5
			var pool_color := Color(color.r - neutral, color.g - neutral, color.b - neutral).darkened(dark)
			if factor < 1.0:
				pool_color = pool_color.darkened(1.0 - factor)
			# Vorgabe-Deckkraft (kein alpha-Argument): Nur dann liefert material_library die Lache MIT Regenspur
			var pool := MeshFactory.light_pool(_ctx.materials.light_pool(pool_color), normal * (half_ext + MEGA_POOL_PUSH),
				normal, -size.y / 2.0, radius, along)
			pool.set_meta("glow_only", true)
			body.add_child(pool)
			body.set_meta("mega_pool", {"node": pool, "normal": normal, "wall": half_ext, "half": along / 2.0,
				"radius": radius, "push": MEGA_POOL_PUSH})


## Radius des Lichtteppichs (in halben Metern), bei dem der Boden an drei Stellen entlang der Normalen – nah, Mitte,
## fern (MEGA_POOL_PROBES) – höchstens MEGA_POOL_GROUND_TOL von der Höhe des Hausfußes abweicht. Der Teppich ist EINE
## ebene Fläche 3,5 cm über dem Hausfuß: Steigt die Straße davor, schnitte sie ihn; fällt sie, schwebte er.
## 0 = passt nicht einmal mit MEGA_POOL_MIN_RADIUS (Sockelaufsatz, steiler Hang). Reine Abfrage, kein Würfel.
static func _pool_radius(at: Vector3, normal: Vector3, half_ext: float, foot_y: float) -> float:
	var radius := MEGA_POOL_RADIUS
	while radius >= MEGA_POOL_MIN_RADIUS:
		var level := true
		for f: float in MEGA_POOL_PROBES:
			var p := at + normal * (half_ext + MEGA_POOL_PUSH + radius * f)
			if absf(Terrain.ground_at(p.x, p.z) - foot_y) > MEGA_POOL_GROUND_TOL:
				level = false
				break
		if level:
			return radius
		radius -= 0.5
	return 0.0


## Material der Lichtzunge. poster != null und Config.MEGA_GLOW_IMAGE: eines je Plakatmotiv mit dessen Bild, sonst das
## eine gemeinsame. Der Shader wird erst hier geladen – mit Schalter AUS lädt ihn niemand. null = Shader fehlt.
func _spill_material(poster: ShaderMaterial) -> ShaderMaterial:
	var shader := load("res://shaders/led_wall_spill.gdshader") as Shader
	if shader == null:
		return null
	if poster != null and Config.MEGA_GLOW_IMAGE and poster.get_shader_parameter("poster") is Texture2D:
		var key := poster.get_instance_id()
		if not _spill_images.has(key):
			var with_image := _new_spill(shader)
			with_image.set_shader_parameter("image", poster.get_shader_parameter("poster"))
			with_image.set_shader_parameter("image_aspect", poster.get_shader_parameter("poster_aspect"))
			with_image.set_shader_parameter("crop_bias", poster.get_shader_parameter("crop_bias"))
			with_image.set_shader_parameter("image_mix", Config.MEGA_GLOW_IMAGE_MIX)
			_spill_images[key] = with_image
		return _spill_images[key]
	if _spill_base == null:
		_spill_base = _new_spill(shader)
	return _spill_base


static func _new_spill(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("strength", Config.MEGA_GLOW_STRENGTH)
	mat.set_shader_parameter("streaks", Config.MEGA_GLOW_STREAKS)
	return mat


## Wie weit darf der Rahmen der Riesenwand (halbe Breite, von der Seitenmitte aus) reichen, ohne Röhre oder
## Strebepfeiler des Detailpasses zu treffen? tower_dressing legt sie als Meta "facade_blockers" ab
## (Seite -> Array[Vector2(von, bis)] entlang der Fassade). INF = nichts im Weg, 0 = die Mitte ist belegt.
static func _free_half_width(body: Node3D, normal: Vector3) -> float:
	if not body.has_meta("facade_blockers"):
		return INF
	var blockers: Dictionary = body.get_meta("facade_blockers")
	var room := INF
	for span: Vector2 in blockers.get(normal, []):
		if span.x <= 0.0 and span.y >= 0.0:
			return 0.0
		room = minf(room, span.x if span.x > 0.0 else -span.y)
	return room


## Plakatmaß für eine Wand: so hoch wie erlaubt, so breit, wie Seite und Platz neben Röhre/Pfeilern (room =
## halbe freie Bildbreite) zulassen. Auf halbe Meter gerastert: Rahmen und Leuchtleisten entstehen aus der
## Quadgröße, und MeshFactory.box cacht Meshes nach ihrer Größe. ZERO = passt nicht (Hochformat unter
## POSTER_MIN_HEIGHT, Querformat schmaler als Config.POSTER_MIN_WIDTH).
static func _poster_size(aspect: float, side: float, height: float, room: float) -> Vector2:
	var poster_h := snappedf(minf(Config.POSTER_MAX_HEIGHT, height - 6.0), 0.5)
	var poster_w := snappedf(minf(minf(side - 1.2, Config.POSTER_MAX_WIDTH), poster_h * aspect), 0.5)
	if room < INF:
		poster_w = minf(poster_w, floorf(4.0 * room) / 2.0)   # auf halbe Meter abgerundet
	if poster_w <= 0.0:
		return Vector2.ZERO
	poster_h = snappedf(poster_w / aspect, 0.5)
	if poster_h > height - 6.0:
		return Vector2.ZERO
	if aspect > 1.0:
		if poster_w < Config.POSTER_MIN_WIDTH:
			return Vector2.ZERO
	elif poster_h < POSTER_MIN_HEIGHT:
		return Vector2.ZERO
	return Vector2(poster_w, poster_h)


## Liste ab einem zufälligen Startpunkt, im Kreis herum.
static func _rotated(list: Array[int], start: int) -> Array[int]:
	var result: Array[int] = []
	for i in list.size():
		result.append(list[(start + i) % list.size()])
	return result


## RÄUMEN VOR DEN WERBETAFELN (Meta "ad_frames": Riesenwand, Fassaden-Bildschirm, Club-Tafel). Die Riesenwand
## hängt MEGA_OUT vor der Fassade, aber Klimageräte (+0,59), Balkone
## (+0,91), Feuerleitern (+0,92), Neonstreifen (+0,43), die Ringbänder und Lamellen des Detailpasses (+0,40 /
## +0,70), Skydecks und Brückenstummel entstehen unabhängig davon – teils vorher (building_builder,
## tower_dressing), teils danach (neon_strip, blade_sign). Gemessen: 100 von 112 Wänden und 35 von 37 Plakaten
## hatten etwas, das durch das Bild stak; zwei Klimageräte waren die "dunklen Kästchen" auf dem Geisha-Plakat.
## Deshalb läuft das hier EINMAL am Ende des Hausbaus (building_builder.build), ohne Zug aus irgendeinem Würfel:
##   * Jedes EINZELTEIL (MeshInstance3D), das im Rahmen vor der Bildebene steckt, fliegt raus – remove_child
##     + queue_free, NIE free() (siehe facade_screen). Einzelteile, nicht Baugruppen: Eine Gruppe wie die
##     Landefeuer (zwei Masten an den Ecken) ergäbe als EIN Kasten eine Wand über die ganze Seite.
##   * Quader, die über den Rahmen hinausreichen (Balkonbänder, Skydecks, Ringbänder, Lamellen – als Knoten
##     wie als MultiMesh-Instanz), werden am Rahmen ZERSCHNITTEN: Links, rechts, darunter und darüber bleibt
##     stehen, was nicht vor dem Bild liegt.
##   * Oben zählt nur das BILD, nicht der 0,3-m-Rand darüber: Dort sitzen Dachkrone, Gesims und Mastfüße, die
##     das Bild nicht verdecken.
##   * Schmale Anhängsel (MEGA_CHAIN_WIDTH), die ein entferntes Teil berühren – Seitengeländer am Balkon, Leiter
##     an der Feuerleiterplattform –, gehen mit, im Saum MEGA_CHAIN_REACH um den Rahmen.
##   * Baugruppen ohne sichtbares Teil (Ausleger samt Schrift und Licht) gehen ganz; ebenso Begleiter mit Meta
##     "mega_source" (Lichtlache und Leuchte eines Neonstreifens, Halter eines Auslegers, Leiste und Geländer
##     eines Skydecks), wenn ihr Teil ganz entfernt wurde.
##   * Label3D haben während des Aufbaus keine AABB (sie wird erst im nächsten Bild berechnet): Eine Schrift geht
##     mit ihrer Baugruppe oder fällt einzeln, wenn ihre geschätzte Höhe (Zeilen x Schriftgröße) vor dem Bild liegt.
##   * Textschilder ("Sign"), die HINTER einer Tafel hängen und seitlich herausschauen, gehen ganz.
## Requisiten (Gruppe "props"/"props_clutter") und Werbetafeln selbst bleiben unangetastet.
func clear_mega_front(body: Node3D) -> void:
	for frame: Dictionary in frames_of(body):
		_clear_from(body, frame, body, Transform3D.IDENTITY, false)


## Rahmen einer Werbetafel am Haus vermerken (Meta "ad_frames"): Riesenwand, Fassaden-Bildschirm, Club-Tafel.
## Schlüssel: normal, wall (Fassadenebene), plane (Bildebene), rect (entlang, Höhe; samt Rand), image_top.
static func add_frame(body: Node3D, frame: Dictionary) -> void:
	var frames: Array = frames_of(body).duplicate()
	frames.append(frame)
	body.set_meta("ad_frames", frames)


static func frames_of(body: Node3D) -> Array:
	return body.get_meta("ad_frames") if body.has_meta("ad_frames") else []


## Dasselbe über Hausgrenzen: Ausleger und Kronen des NACHBARhauses ragten sonst in die Tafel (gemessen: ein
## Blade-Schild 0,9 m ins Bild, ein Turmschild 0,35 m). Läuft, wenn ein Haus fertig ist, gegen die schon gebauten
## Nachbarn in beide Richtungen. Nur Nachbarn NEBEN der Tafel zählen (_beside): Ein Haus, das gegenüber in der Gasse
## oder auf der anderen Straßenseite VOR der Fassade steht, verdeckt die Tafel ohnehin – an ihm wurde früher der
## Dachrand herausgeschnitten (106 Dachplatten hinter 3-m-Gassen). Das spart zugleich die meisten Aufrufe.
func clear_mega_neighbours(body: Node3D, neighbours: Array[Node3D]) -> void:
	var world := _world(body)
	for other: Node3D in neighbours:
		if other == body or not is_instance_valid(other):
			continue
		var other_world := _world(other)
		if Vector2(other_world.origin.x - world.origin.x, other_world.origin.z - world.origin.z).length() > MEGA_NEIGHBOUR_RANGE:
			continue
		var to_body := world.affine_inverse() * other_world
		for frame: Dictionary in frames_of(body):
			if _beside(frame, other, to_body):
				_clear_from(body, frame, other, to_body, true)
		var to_other := other_world.affine_inverse() * world
		for frame: Dictionary in frames_of(other):
			if _beside(frame, body, to_other):
				_clear_from(other, frame, body, to_other, true)


## LICHTTEPPICH DER RIESENWAND (_mega_spill, Meta "mega_pool") nachschneiden. Aufruf aus building_builder._finish (nur
## bei Config.mega_pool_on()) nach clear_mega_neighbours; near = schon gebaute Nachbarn aus _ctx.bodies_near (body
## selbst steht noch nicht darin). Kein Würfelzug, entfernt und ändert nur den eigenen Teppich.
##   1. TURM-LACHE: Liegt auf derselben Seite die Lichtlache des Leuchtvordachs (tower_dressing._canopy_lit), bleibt
##      SIE, und der Teppich weicht nach außen (_yield_to_tower_pool).
##   2. NACHBARHAUS: Turmblöcke geben alle vier Seiten als Front (block_builder.TOWER_FRONTS) – die Wand kann zur
##      3-m-Gasse hängen, der Teppich läge dann unter dem Nachbarflügel und käme in dessen aufgeschnittenem Erdgeschoss
##      zum Vorschein. led_wall_light verwirft solche Wände zur Laufzeit (_wall_of: building_at); hier dasselbe beim Bau,
##      gemessen am Baukörper (Meta "hull") wie in _beside. In BEIDE Richtungen: Der Kern eines Turmblocks entsteht vor
##      seinen Flügeln, das Haus gegenüber oft später.
func trim_mega_pools(body: Node3D, near: Array[Node3D]) -> void:
	if body.has_meta("mega_pool"):
		_yield_to_tower_pool(body)
	var mine := body.has_meta("mega_pool")
	var world := _world(body)
	for other: Node3D in near:
		if other == body or not is_instance_valid(other):
			continue
		var theirs := other.has_meta("mega_pool")
		if not (mine or theirs):
			continue
		var other_world := _world(other)
		if Vector2(other_world.origin.x - world.origin.x, other_world.origin.z - world.origin.z).length() > MEGA_NEIGHBOUR_RANGE:
			continue
		if mine and body.has_meta("mega_pool"):
			_trim_pool(body, other, world.affine_inverse() * other_world)
		if theirs:
			_trim_pool(other, body, other_world.affine_inverse() * world)


## Der Teppichknoten von owner – oder null (und das Meta "mega_pool" ist abgeräumt), wenn die Stadtteil-Dimmung ihn mit
## der Wand verworfen hat (district_lighting.dim_new nimmt alle frischen Kinder weg, die Metas bleiben stehen).
static func _pool_of(owner: Node3D) -> MeshInstance3D:
	var info: Dictionary = owner.get_meta("mega_pool")
	var raw: Variant = info.get("node")
	if not is_instance_valid(raw) or not (raw is MeshInstance3D) or (raw as Node).get_parent() != owner:
		owner.remove_meta("mega_pool")
		return null
	return raw as MeshInstance3D


## Teppich auf neuen Abstand und Radius bringen (Maße wie mesh_factory.light_pool: Ebene (Länge, 2 x Radius), Mitte
## 0,6 Radien vor dem Ansatzpunkt). Unter MEGA_POOL_MIN_RADIUS entfällt er – ein 1-m-Streifen läse sich als Fehler.
static func _resize_pool(owner: Node3D, pool: MeshInstance3D, info: Dictionary, push: float, radius: float) -> void:
	if radius < MEGA_POOL_MIN_RADIUS:
		owner.remove_child(pool)
		pool.queue_free()   # NIE free(), siehe facade_screen
		owner.remove_meta("mega_pool")
		return
	var normal: Vector3 = info["normal"]
	var wall: float = info["wall"]
	var half: float = info["half"]
	pool.mesh = MeshFactory.plane(Vector2(half * 2.0, radius * 2.0))
	var mid := normal * (wall + push + radius * 0.6)
	pool.position = Vector3(mid.x, pool.position.y, mid.z)
	info["radius"] = radius
	info["push"] = push
	owner.set_meta("mega_pool", info)


## DIE TURM-LACHE BLEIBT, DER TEPPICH WEICHT: Trägt dieselbe Seite die Lichtlache des Leuchtvordachs (Meta "canopy_lit" =
## Seite, Gruppe "light_pools"), beginnt der Teppich erst an deren hellster Linie; sein fernes Ende bleibt, wo es war
## (auf halbe Meter abgerundet). Die Turm-Lache wird nie angefasst.
static func _yield_to_tower_pool(owner: Node3D) -> void:
	var pool := _pool_of(owner)
	if pool == null:
		return
	var info: Dictionary = owner.get_meta("mega_pool")
	var normal: Vector3 = info["normal"]
	var wall: float = info["wall"]
	var core := -1.0
	for child in owner.get_children():
		if child == pool or not (child is MeshInstance3D) or not child.has_meta("canopy_lit") \
				or not child.is_in_group("light_pools"):
			continue
		var side: Variant = child.get_meta("canopy_lit")
		if typeof(side) == TYPE_VECTOR3 and (side as Vector3).is_equal_approx(normal):
			core = maxf(core, (child as MeshInstance3D).position.dot(normal) - wall)
	if core < 0.0:
		return
	var radius: float = info["radius"]
	var push: float = info["push"]
	if push - 0.4 * radius >= core:
		return
	var far_edge := push + 1.6 * radius
	var fits := floorf(far_edge - core) / 2.0   # (fernes Ende - Kern) / 2, auf halbe Meter abgerundet
	_resize_pool(owner, pool, info, core + 0.4 * fits, fits)


## Den Teppich von owner gegen den Baukörper von source prüfen (to_owner bildet source-lokal auf owner-lokal ab).
static func _trim_pool(owner: Node3D, source: Node3D, to_owner: Transform3D) -> void:
	var pool := _pool_of(owner)
	if pool == null:
		return
	var hull: MeshInstance3D = null
	for child in source.get_children():
		if child is MeshInstance3D and child.has_meta("hull"):
			hull = child
			break
	if hull == null:
		return
	var info: Dictionary = owner.get_meta("mega_pool")
	var normal: Vector3 = info["normal"]
	var span := _to_facade(to_owner * _relative(hull, source) * hull.get_aabb(), normal, normal.cross(Vector3.UP))
	var wall: float = info["wall"]
	var half: float = info["half"]
	var radius: float = info["radius"]
	var push: float = info["push"]
	var floor_y := pool.position.y
	var gap := span.position.z - wall                                      # so weit vor der Fassade beginnt das Haus
	var overlap := minf(span.end.x, half) - maxf(span.position.x, -half)   # so viel der Teppichlänge deckt es
	# Nur ein Haus, das VOR dieser Fassade am Boden steht und mindestens ein Drittel des Teppichs deckt
	if gap < -0.05 or overlap < half * 2.0 / 3.0 or span.position.y > floor_y + 1.5 or span.end.y < floor_y + 0.5:
		return
	# Fernster Punkt des Teppichs = Abstand + 1,6 x Radius (mesh_factory.light_pool); 0,3 m Luft zum Nachbarn, auf halbe Meter
	var fits := floorf((gap - 0.3 - push) / 1.6 * 2.0) / 2.0
	if fits >= radius:
		return
	_resize_pool(owner, pool, info, push, fits)


## Steht source NEBEN der Tafel (seine Fassade etwa in ihrer Flucht, nah genug am Rahmen)? Gemessen an seinem
## Baukörper (Meta "hull") im Koordinatensystem der Tafel.
static func _beside(frame: Dictionary, source: Node3D, to_owner: Transform3D) -> bool:
	var hull: MeshInstance3D = null
	for child in source.get_children():
		if child is MeshInstance3D and child.has_meta("hull"):
			hull = child
			break
	if hull == null:
		return false
	var normal: Vector3 = frame["normal"]
	var span := _to_facade(to_owner * _relative(hull, source) * hull.get_aabb(), normal, normal.cross(Vector3.UP))
	var wall: float = frame["wall"]
	var rect: Rect2 = frame["rect"]
	# Steht VOR der Fassade (Gasse, Straße) und verdeckt die Tafel: hat nichts daran. Ein Eckhaus beginnt dagegen
	# genau in der Wandflucht NEBEN dem Bild – seine Ausleger und Feuerleitern ragen sehr wohl hinein.
	if span.position.z >= wall - 0.05 and span.end.x > rect.position.x and span.position.x < rect.end.x:
		return false
	var near := rect.grow(MEGA_CHAIN_REACH + MEGA_DEPTH)
	return near.intersects(Rect2(span.position.x, span.position.y, span.size.x, span.size.y)) \
		and span.end.z > wall - MEGA_DEPTH


## Räumt aus source, was vor der Tafel frame von owner steckt. to_owner bildet source-lokal auf owner-lokal ab
## (beim eigenen Haus die Einheitsmatrix). neighbour: Teile eines anderen Hauses müssen GANZ innerhalb von
## MEGA_DEPTH vor der Fassade liegen – ein Nachbar-Dach, das dort nur beginnt, bleibt.
func _clear_from(owner: Node3D, frame: Dictionary, source: Node3D, to_owner: Transform3D, neighbour: bool) -> void:
	var normal: Vector3 = frame["normal"]
	var tangent := normal.cross(Vector3.UP)
	var plane: float = frame["plane"]
	var wall: float = frame["wall"]
	var rect: Rect2 = frame["rect"]
	var image_top: float = frame["image_top"]
	var max_end := wall + MEGA_DEPTH if neighbour else INF
	var reach := rect.grow(MEGA_CHAIN_REACH)
	var culled: Array[AABB] = []
	var gone := {}        # ganz entfernte Knoten -> true (für Begleiter mit Meta "mega_source")
	var touched := {}     # Baugruppen (direkte Kinder von source), aus denen etwas entfernt wurde
	var rest: Array[GeometryInstance3D] = []
	var spans: Array[AABB] = []
	for leaf: GeometryInstance3D in _mega_leaves(source):
		if not source.is_ancestor_of(leaf):
			continue   # hing an einem schon entfernten Teil
		var local := to_owner * _relative(leaf, source)
		if leaf is MultiMeshInstance3D:
			_split_instances(leaf as MultiMeshInstance3D, local, normal, tangent, wall, plane, rect, image_top, max_end)
			continue
		var span := _to_facade(local * leaf.get_aabb(), normal, tangent)
		if _in_front(span, wall, plane, rect, image_top, max_end):
			var parent_local := to_owner * _relative(leaf.get_parent() as Node3D, source)
			if _cut_leaf(leaf, local, parent_local, span, rect, tangent):
				culled.append(_inside(span, rect))
			else:
				gone[leaf] = true
				# Ganz weg: Kleines darf mit seiner vollen Ausdehnung Anhängsel mitnehmen; ein langes Teil (Fallrohr,
				# Leitersprosse über drei Etagen) nur mit dem Stück im Rahmen, sonst liefe die Kette die Wand entlang.
				culled.append(span if maxf(span.size.x, span.size.y) <= MEGA_CHAIN_SIZE else _inside(span, rect))
			_drop_leaf(source, leaf, touched)
		elif span.end.z > wall + 0.3 and span.position.z < wall + MEGA_DEPTH and span.end.z < max_end \
				and span.size.x <= MEGA_CHAIN_WIDTH and span.size.y <= MEGA_CHAIN_SIZE and span.position.y < image_top - 0.02 \
				and reach.intersects(Rect2(span.position.x, span.position.y, span.size.x, span.size.y)):
			rest.append(leaf)
			spans.append(span)
	# Anhängsel: was ein entferntes Teil berührt, bis nichts mehr dazukommt
	var changed := not culled.is_empty()
	while changed:
		changed = false
		for i in range(rest.size() - 1, -1, -1):
			if not source.is_ancestor_of(rest[i]):
				rest.remove_at(i)
				spans.remove_at(i)
				continue
			var grown := spans[i].grow(0.05)
			for removed: AABB in culled:
				if grown.intersects(removed):
					culled.append(spans[i])
					gone[rest[i]] = true
					_drop_leaf(source, rest[i], touched)
					rest.remove_at(i)
					spans.remove_at(i)
					changed = true
					break
	for unit: Node in touched.keys():
		if not is_instance_valid(unit) or unit.get_parent() != source:
			continue
		# Baugruppe ohne sichtbaren Rest ganz entfernen (Schrift, Licht, leerer Anker) …
		if not _has_geometry(unit):
			gone[unit] = true
			source.remove_child(unit)
			unit.queue_free()
			continue
		# … sonst ihre Schrift, soweit sie vor dem Bild steht: Ein Ausleger, dessen Tafel am Rahmen zerschnitten
		# wurde, trug sonst seine volle Leuchtschrift weiter davor.
		for label: Node in unit.find_children("*", "Label3D", true, false):
			if _label_in_front(label as Label3D, to_owner * _relative(label as Node3D, source).origin, normal, tangent,
					wall, rect, image_top):
				label.get_parent().remove_child(label)
				label.queue_free()
	# Textschilder HINTER der Tafel, die seitlich oder unten herausschauen ("[C" und "E]" neben der Club-Tafel)
	for child in source.get_children():
		if not child.has_meta("text_sign") or not child is Node3D or not is_instance_valid(child):
			continue
		var sign_span := AABB()
		var found := false
		for part: Node in (child as Node).find_children("*", "MeshInstance3D", true, false):
			var box := _to_facade(to_owner * _relative(part as Node3D, source) * (part as MeshInstance3D).get_aabb(), normal, tangent)
			sign_span = box if not found else sign_span.merge(box)
			found = true
		if found and sign_span.end.z <= plane + 0.01 and sign_span.position.z > wall - 0.05 \
				and sign_span.end.x > rect.position.x + 0.1 and sign_span.position.x < rect.end.x - 0.1 \
				and sign_span.end.y > rect.position.y + 0.1 and sign_span.position.y < image_top - 0.1:
			gone[child] = true
			source.remove_child(child)
			child.queue_free()
	if gone.is_empty():
		return
	for child in source.get_children():
		if child.has_meta("mega_source") and gone.has(child.get_meta("mega_source")):
			source.remove_child(child)
			child.queue_free()


## Steht eine Leuchtschrift vor dem Bild? Label3D haben beim Aufbau keine AABB – geschätzt wird ihre Höhe aus Zeilen,
## Schriftgröße und Pixelgröße (Zeilenabstand ~1,25), die Breite reicht als 0,5-m-Saum um den Ursprung.
static func _label_in_front(label: Label3D, origin: Vector3, normal: Vector3, tangent: Vector3, wall: float, rect: Rect2,
		image_top: float) -> bool:
	var q := Vector3(origin.dot(tangent), origin.y, origin.dot(normal))
	if q.z <= wall + 0.05 or q.z >= wall + MEGA_DEPTH:
		return false
	if q.x < rect.position.x - 0.5 or q.x > rect.end.x + 0.5:
		return false
	var lines := label.text.count("\n") + 1
	var half_h := float(lines) * float(label.font_size) * label.pixel_size * 1.25 / 2.0
	return q.y + half_h > rect.position.y and q.y - half_h < image_top


## Alle Meshes an einem Haus – ohne Werbetafeln (SCREEN_ANCHORS, eigene wie fremde), ohne den Baukörper selbst
## (Meta "hull"), ohne weitere Körper (Aufbauten "_Tier") und ohne Requisiten. Nur MeshInstance3D und
## MultiMeshInstance3D: Partikel tragen ihre Reichweite als AABB, Label3D während des Aufbaus gar keine.
static func _mega_leaves(source: Node3D) -> Array[GeometryInstance3D]:
	var leaves: Array[GeometryInstance3D] = []
	var stack: Array[Node] = []
	stack.append_array(source.get_children())
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.name in SCREEN_ANCHORS or node is PhysicsBody3D or node.has_meta("hull") \
				or node.is_in_group("props") or node.is_in_group("props_clutter"):
			continue
		stack.append_array(node.get_children())
		if node is MeshInstance3D or node is MultiMeshInstance3D:
			leaves.append(node as GeometryInstance3D)
	return leaves


## Steckt ein Teil (Ausdehnung in Fassadenkoordinaten: x entlang, y Höhe, z nach außen) im Rahmen vor der
## Bildebene? Seitlich und unten zählt der Rand mit, oben nur das Bild. 1–2 cm Luft gegen Rundung: Was knapp
## HINTER dem Bild endet, verdeckt die Rückplatte ohnehin, und ein Mastfuß genau auf der Bildkante bleibt.
## Und es muss an DIESER Fassade hängen: höchstens MEGA_DEPTH vor ihr beginnen (sonst ist es das Haus gegenüber)
## und – bei Nachbarn – vor max_end enden.
static func _in_front(span: AABB, wall: float, plane: float, rect: Rect2, image_top: float, max_end: float) -> bool:
	return span.end.z > plane - 0.01 and span.position.z < wall + MEGA_DEPTH and span.end.z < max_end \
		and span.end.x > rect.position.x + 0.01 and span.position.x < rect.end.x - 0.01 \
		and span.end.y > rect.position.y + 0.01 and span.position.y < image_top - 0.02


## Der Teil einer Ausdehnung, der im Rahmen liegt (für die Anhängsel-Suche).
static func _inside(span: AABB, rect: Rect2) -> AABB:
	var x0 := maxf(span.position.x, rect.position.x)
	var x1 := minf(span.end.x, rect.end.x)
	var y0 := maxf(span.position.y, rect.position.y)
	var y1 := minf(span.end.y, rect.end.y)
	return AABB(Vector3(x0, y0, span.position.z), Vector3(maxf(x1 - x0, 0.0), maxf(y1 - y0, 0.0), span.size.z))


static func _drop_leaf(source: Node3D, leaf: Node, touched: Dictionary) -> void:
	var unit := leaf
	while unit.get_parent() != source and unit.get_parent() != null:
		unit = unit.get_parent()
	if unit != leaf:
		touched[unit] = true
	leaf.get_parent().remove_child(leaf)
	leaf.queue_free()


static func _has_geometry(node: Node) -> bool:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		return true
	for child in node.get_children():
		if _has_geometry(child):
			return true
	return false


## Transform eines Nachfahren relativ zu einem Vorfahren – ohne global_transform, der Körper muss dafür nicht
## im Baum hängen.
static func _relative(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		var spatial := current as Node3D
		if spatial != null:
			xform = spatial.transform * xform
		current = current.get_parent()
	return xform


## Welttransform über die ganze Elternkette (auch außerhalb des Baums).
static func _world(node: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null:
		var spatial := current as Node3D
		if spatial != null:
			xform = spatial.transform * xform
			if spatial.top_level:
				break
		current = current.get_parent()
	return xform


## Lokale AABB -> Fassadenkoordinaten (x = entlang tangent, y = Höhe, z = entlang normal).
static func _to_facade(box: AABB, normal: Vector3, tangent: Vector3) -> AABB:
	var low := Vector3(INF, INF, INF)
	var high := -low
	for i in 8:
		var p := box.get_endpoint(i)
		var q := Vector3(p.dot(tangent), p.y, p.dot(normal))
		low = low.min(q)
		high = high.max(q)
	return AABB(low, high - low)


## Zeigt jede Achse der Basis genau entlang einer Weltachse (90°-Drehungen, Skalierung)? Nur dann ist die AABB
## der Quader selbst und lässt sich am Rahmen zerschneiden.
static func _axis_aligned(basis: Basis) -> bool:
	for axis in 3:
		var column := basis[axis]
		var count := 0
		for i in 3:
			if absf(column[i]) > 0.0001:
				count += 1
		if count != 1:
			return false
	return true


## Ein Quader-Knoten, der über den Rahmen hinausreicht (Balkonband eines Wohnsilos, Skydeck), wird zerschnitten:
## Die Stücke außerhalb bleiben als Geschwister mit demselben Mesh und Material stehen. false = keine Stücke
## (dann wird das Teil ganz entfernt).
static func _cut_leaf(leaf: GeometryInstance3D, local: Transform3D, parent_local: Transform3D, span: AABB, rect: Rect2,
		tangent: Vector3) -> bool:
	var mesh_leaf := leaf as MeshInstance3D
	if mesh_leaf == null or not (mesh_leaf.mesh is BoxMesh) or not _axis_aligned(local.basis):
		return false
	var pieces := _pieces_outside(span, rect)
	if pieces.is_empty():
		return false
	var parent := leaf.get_parent()
	var back := parent_local.affine_inverse()
	for piece: Rect2 in pieces:
		var copy := MeshInstance3D.new()
		copy.mesh = mesh_leaf.mesh
		copy.material_override = mesh_leaf.material_override
		for i in mesh_leaf.get_surface_override_material_count():
			copy.set_surface_override_material(i, mesh_leaf.get_surface_override_material(i))
		copy.cast_shadow = mesh_leaf.cast_shadow
		copy.layers = mesh_leaf.layers
		copy.visibility_range_end = mesh_leaf.visibility_range_end
		copy.visibility_range_end_margin = mesh_leaf.visibility_range_end_margin
		for key: StringName in mesh_leaf.get_meta_list():
			copy.set_meta(key, mesh_leaf.get_meta(key))
		copy.transform = back * _fit_piece(piece, span, tangent) * local
		parent.add_child(copy)
	return true


## MultiMesh-Instanzen, die durch das Bild stecken, am Rahmen zerschneiden (wie _cut_leaf). Geht nur bei
## achsparallelen Quadern ohne Farben/Zusatzdaten – sonst wird die Instanz auf Größe null gesetzt. Headless
## liefert get_instance_transform immer die Einheitsmatrix: Dort liegt jede Instanz im Hauskern, nichts ändert sich.
## local = Transform des MultiMesh-Knotens im Koordinatensystem der Wand.
static func _split_instances(node: MultiMeshInstance3D, local: Transform3D, normal: Vector3, tangent: Vector3, wall: float,
		plane: float, rect: Rect2, image_top: float, max_end: float) -> void:
	var multimesh := node.multimesh
	if multimesh == null or multimesh.mesh == null or multimesh.transform_format != MultiMesh.TRANSFORM_3D:
		return
	var back := local.affine_inverse()
	var mesh_box := multimesh.mesh.get_aabb()
	var cuttable: bool = multimesh.mesh is BoxMesh and not multimesh.use_colors and not multimesh.use_custom_data
	var kept: Array[Transform3D] = []
	var changed := false
	for i in multimesh.instance_count:
		var xform := multimesh.get_instance_transform(i)
		var span := _to_facade(local * xform * mesh_box, normal, tangent)
		if not _in_front(span, wall, plane, rect, image_top, max_end):
			kept.append(xform)
			continue
		changed = true
		if not cuttable or not _axis_aligned((local * xform).basis):
			kept.append(Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), xform.origin))
			continue
		for piece: Rect2 in _pieces_outside(span, rect):
			kept.append(back * _fit_piece(piece, span, tangent) * local * xform)
	if not changed:
		return
	# instance_count leert den Puffer – danach alles neu schreiben
	multimesh.instance_count = kept.size()
	for i in kept.size():
		multimesh.set_instance_transform(i, kept[i])


## Was von einem Quader (x/y in Fassadenkoordinaten) außerhalb des Rahmens bleibt: links und rechts in voller
## Höhe, dazwischen darunter und darüber. Ein Stück bleibt, wenn es in der SCHNITTRICHTUNG mindestens
## MEGA_PIECE_THIN misst (ein 3-cm-Span einer Deckplatte nein) und in irgendeiner Richtung – die Tiefe
## eingeschlossen – MEGA_PIECE_MIN (ein Feuerleiter-Podest 0,35 x 0,06 x 0,9 bleibt wie sein Geländer).
static func _pieces_outside(span: AABB, rect: Rect2) -> Array[Rect2]:
	var x0 := span.position.x
	var x1 := span.end.x
	var y0 := span.position.y
	var y1 := span.end.y
	var depth := span.size.z
	var pieces: Array[Rect2] = []
	var sides: Array[Rect2] = []
	if rect.position.x > x0:
		sides.append(Rect2(x0, y0, rect.position.x - x0, y1 - y0))
	if x1 > rect.end.x:
		sides.append(Rect2(rect.end.x, y0, x1 - rect.end.x, y1 - y0))
	for piece: Rect2 in sides:   # links/rechts: geschnitten wurde in x
		if piece.size.x >= MEGA_PIECE_THIN and maxf(maxf(piece.size.x, piece.size.y), depth) >= MEGA_PIECE_MIN:
			pieces.append(piece)
	var mid0 := maxf(x0, rect.position.x)
	var mid1 := minf(x1, rect.end.x)
	if mid1 > mid0:
		var caps: Array[Rect2] = []
		if rect.position.y > y0:
			caps.append(Rect2(mid0, y0, mid1 - mid0, rect.position.y - y0))
		if y1 > rect.end.y:
			caps.append(Rect2(mid0, rect.end.y, mid1 - mid0, y1 - rect.end.y))
		for piece: Rect2 in caps:   # darunter/darüber: geschnitten wurde in y
			if piece.size.y >= MEGA_PIECE_THIN and maxf(maxf(piece.size.x, piece.size.y), depth) >= MEGA_PIECE_MIN:
				pieces.append(piece)
	return pieces


## Abbildung (im Koordinatensystem der Wand), die den Quader span (Fassadenkoordinaten) in x und y auf piece
## staucht; die Tiefe bleibt. tangent ist eine Achse (±X/±Z), darum reicht eine Skalierung entlang ihres Betrags.
static func _fit_piece(piece: Rect2, span: AABB, tangent: Vector3) -> Transform3D:
	var fx := piece.size.x / maxf(span.size.x, 0.0001)
	var fy := piece.size.y / maxf(span.size.y, 0.0001)
	var scale := Vector3.ONE + (fx - 1.0) * tangent.abs() + (fy - 1.0) * Vector3.UP
	var shift := tangent * (piece.position.x - fx * span.position.x) + Vector3.UP * (piece.position.y - fy * span.position.y)
	return Transform3D(Basis.from_scale(scale), shift)


## Zwei umlaufende Leuchtbänder dicht unter der Dachkante, in zwei Farben. Ein MultiMesh je Farbe mit vier
## SKALIERTEN Einheitswürfeln: So braucht kein Haus ein eigenes Mesh für seine Seitenlänge (der Cache bliebe
## sonst je Turm um zwei Größen dicker), und es sind zwei Knoten statt acht.
func _ticker_ring(body: Node3D, size: Vector3, color_a: Color, color_b: Color) -> void:
	var colors: Array[Color] = [color_a, color_b]
	for band in TICKER_DROP.size():
		var y := size.y / 2.0 - TICKER_DROP[band]
		var xforms: Array[Transform3D] = []
		for normal: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var length := MeshFactory.side_half_length(size, normal) * 2.0 + 0.24
			var scale := MeshFactory.wall_box(length, TICKER_BAND, 0.12, normal)
			xforms.append(Transform3D(Basis.from_scale(scale),
				normal * (MeshFactory.facade_half_extent(size, normal) + 0.06) + Vector3(0.0, y, 0.0)))
		var ring := _multimesh("TickerRing_%d" % band, MeshFactory.box(Vector3.ONE),
			_ctx.materials.emissive(colors[band], TOWER_STRIP), xforms, false)
		body.add_child(ring)


## Gestapeltes Turmschild an einer Ecke der Seite: 4–6 leuchtende Segmente auf einem dunklen Träger, quer zur
## Wand, mit senkrecht gestapelter Schrift auf beiden Seiten. Vom Dach abwärts – dort, wo der Turm gegen den
## Himmel steht. false, wenn an beiden Ecken schon ein Ausleger-Schild des Stadtbaus hängt; sonst merkt sich
## der Körper Seite, Ecke und Unterkante, und blade_sign rückt später darunter.
func _blade_stack(body: Node3D, size: Vector3, normal: Vector3, rng: RandomNumberGenerator, color: Color) -> bool:
	var tangent := normal.cross(Vector3.UP)
	var used := _blade_corners(body, normal)
	var corner := 1.0 if rng.randf() < 0.5 else -1.0
	if corner in used:
		corner = -corner
	if corner in used:
		return false
	var segments := mini(4 + rng.randi_range(0, 2), int((size.y - 8.0) / BLADE_PITCH))
	if segments < 4:
		return false
	var height := float(segments) * BLADE_PITCH
	var half_side := MeshFactory.side_half_length(size, normal)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var top := size.y / 2.0
	var center_y := top - 1.0 - height / 2.0
	body.set_meta("blade_stack_side", normal)
	body.set_meta("blade_stack_corner", corner)
	body.set_meta("blade_stack_bottom", top - 1.0 - height)

	# Lokales +Z zeigt entlang der Fassade -> die Schildfläche steht quer zur Wand (wie blade_sign)
	var anchor := Node3D.new()
	anchor.name = "BladeStack"
	anchor.position = normal * (half_ext + 0.75) + tangent * corner * maxf(0.0, half_side - 0.9) + Vector3(0.0, center_y, 0.0)
	anchor.rotation.y = atan2(tangent.x, tangent.z)
	body.add_child(anchor)
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(1.2, height, 0.16)), _ctx.materials.roof, Vector3.ZERO))
	var xforms: Array[Transform3D] = []
	for i in segments:
		xforms.append(Transform3D(Basis.IDENTITY, Vector3(0.0, height / 2.0 - BLADE_PITCH * (float(i) + 0.5), 0.0)))
	anchor.add_child(_multimesh("Segments", MeshFactory.box(BLADE_SEGMENT), _ctx.materials.emissive(color, TOWER_PANEL), xforms, false))
	# Halterung zur Wand: zwei Arme über die 0,75 m Abstand
	for dy: float in [-height * 0.35, height * 0.35]:
		body.add_child(MeshFactory.instance(MeshFactory.box(MeshFactory.wall_box(0.1, 0.1, 0.8, normal)), _ctx.materials.metal,
			normal * (half_ext + 0.4) + tangent * corner * maxf(0.0, half_side - 0.9) + Vector3(0.0, center_y + dy, 0.0)))
	# Schrift weiß auf den farbigen Segmenten, beidseitig
	var texts: Array = _ctx.blade_texts()
	var text: String = texts[rng.randi() % texts.size()]
	var stacked := "\n".join(text.split(""))
	var pixel_size := minf(0.011, height * 0.9 / (float(text.length()) * 64.0 * 1.25))
	for side: float in [1.0, -1.0]:
		var label := neon_label(stacked, 64, pixel_size, 10, Color(1.0, 1.0, 1.0))
		label.outline_modulate = Color(color.r * 0.3, color.g * 0.3, color.b * 0.3)
		label.position = Vector3(0.0, 0.0, side * 0.17)
		label.rotation.y = 0.0 if side > 0.0 else PI
		anchor.add_child(label)
	return true


## Drohnen-Landefeuer an der Dachkante dieser Seite: zwei blinkende Masten an den oberen Ecken (das Blinken
## schaltet der LightAnimator nur sichtbar/unsichtbar – kein Licht, keine Bildzeit) und eine Reihe kleiner
## Leuchtwürfel entlang der Kante als Anflugbefeuerung (ein MultiMesh). Alles steht AUSSEN vor der Fassade:
## Auf einem begehbaren Deck bleibt die Sperrfläche der Masten damit außerhalb der Navigationsfläche
## (Rooftop.EDGE_INSET + Brüstung = 0,7 m, der Mast steht 0,45 m draußen und ist 0,05 m dick).
func _drone_beacons(body: Node3D, size: Vector3, normal: Vector3, rng: RandomNumberGenerator) -> void:
	var tangent := normal.cross(Vector3.UP)
	var half_side := MeshFactory.side_half_length(size, normal)
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var top := size.y / 2.0
	var beacons := Node3D.new()
	beacons.name = "DroneBeacons"
	body.add_child(beacons)
	var tip_mat := _ctx.materials.emissive(BEACON_COLOR, TOWER_POINT)
	var phase := rng.randf() * 2.0
	for s: float in [-1.0, 1.0]:
		var foot := normal * (half_ext + 0.45) + tangent * s * maxf(0.0, half_side - 0.45)
		beacons.add_child(MeshFactory.instance(MeshFactory.cylinder(0.05, 3.0), _ctx.materials.metal, foot + Vector3(0.0, top + 0.5, 0.0)))
		var tip := MeshFactory.instance(MeshFactory.sphere(0.16, 0.32), tip_mat, foot + Vector3(0.0, top + 2.1, 0.0), false)
		beacons.add_child(tip)
		_ctx.lights.add_blink(tip, null, phase + (0.0 if s < 0.0 else 1.0))
	# Anflugbefeuerung: Würfel alle 2 m, 0,2 m vor der Fassade, eine halbe Etage unter der Kante
	var count := int((half_side * 2.0 - 1.0) / APPROACH_PITCH)
	if count >= 2:
		var xforms: Array[Transform3D] = []
		for i in count:
			var t := (float(i) - float(count - 1) / 2.0) * APPROACH_PITCH
			xforms.append(Transform3D(Basis.IDENTITY, normal * (half_ext + 0.2) + tangent * t + Vector3(0.0, top - 0.5, 0.0)))
		beacons.add_child(_multimesh("ApproachLights", MeshFactory.box(APPROACH_CUBE),
			_ctx.materials.emissive(APPROACH_COLOR, TOWER_STRIP + 0.5), xforms, false))


## Logo-Projektor am Ausleger: ein Arm ragt oben aus der Fassadenmitte, darauf ein Leuchtteller, aus dem ein
## Lichtkegel nach oben in eine schwebende Logo-Projektion läuft (holo_projection.gdshader dreht sie alle
## paar Sekunden um 90° – dasselbe wie die Himmels-Werbung, aber am Haus). NICHT in der Gruppe "sky_ads":
## props.gd behandelt die als frei stehende Requisiten und wanted_posters tauscht ihr Material – beides passt
## zu einem Teil am Haus nicht. Der Arm ist LOGO_ARM lang, damit der Kegel (Sperrfläche auf einem begehbaren
## Deck: Radius 1,0 + 0,55) höchstens 0,25 m in den Grundriss reicht – die Navigation endet 0,7 m davor.
func _logo_disc(body: Node3D, size: Vector3, normal: Vector3, rng: RandomNumberGenerator, color_a: Color, color_b: Color) -> void:
	var half_ext := MeshFactory.facade_half_extent(size, normal)
	var top := size.y / 2.0
	var mats := _ctx.materials
	var anchor := facade_anchor(body, "LogoDisc", normal, normal * (half_ext + LOGO_ARM) + Vector3(0.0, top - 0.3, 0.0))
	# Arm zurück zur Wand (lokales -Z zeigt zur Fassade)
	anchor.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.3, 0.12, LOGO_ARM + 0.2)), mats.metal, Vector3(0.0, 0.0, -LOGO_ARM / 2.0)))
	anchor.add_child(MeshFactory.instance(MeshFactory.cylinder(0.4, 0.3), mats.emissive(color_a, 3.0), Vector3(0.0, 0.1, 0.0), false))
	var beam := CylinderMesh.new()
	beam.top_radius = 1.0
	beam.bottom_radius = 0.15
	beam.height = 3.0
	beam.cap_top = false
	beam.cap_bottom = false
	var offset := rng.randf() * 20.0
	anchor.add_child(MeshFactory.instance(beam, mats.hologram(color_a, 0.5, 0.0, 0.0, offset), Vector3(0.0, 0.25 + 1.5, 0.0), false))
	var contents: Array = _ctx.contents("projection_contents", PROJECTION_CONTENTS)
	var content: int = CONTENT_LOGO if rng.randf() < 0.6 else int(contents[rng.randi() % contents.size()])
	# PLEASURE DISTRICT (Nutzer 2026-10-14): Tänzer-Inhalt als 3D-Tänzerin auf dem Leuchtteller (Oberkante 0,25) im
	# Kegel, Blick zur Straße (Anker +Z = Fassadennormale). Beide Inhaltswürfe sind oben gefallen; Farbsatz und Takt
	# kommen aus dem schon gezogenen offset. 2,6 m: Die Arme reichen ~1,1 m, weniger als LOGO_ARM – nicht in die
	# Fassade. Ohne Modell bleibt die flache Projektion.
	var dancer: Node3D = null
	if content == CONTENT_DANCER:
		dancer = HoloDancer.create(anchor, 2.6, posmod(int(offset * 13.0), HoloDancer.PALETTES.size()),
			fposmod(offset, HoloDancer.LOOP), 0.85)
	if dancer != null:
		dancer.position = Vector3(0.0, 0.27, 0.0)
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2(3.0, 3.0)
		anchor.add_child(MeshFactory.instance(quad,
			_with_aspect(mats.projection(color_a, color_b, content, 1.8, offset, false, 7.0), 1.0),
			Vector3(0.0, 0.25 + 3.0 - 0.6, 0.0), false))


## Gibt es unter body schon einen Fassaden-Anker dieses Namens auf der Seite normal? (facade_anchor dreht
## seine Anker mit atan2(normal.x, normal.z) – daran erkennt man die Seite.)
static func _side_has(body: Node3D, anchor_name: String, normal: Vector3) -> bool:
	var yaw := atan2(normal.x, normal.z)
	for child in body.get_children():
		if child.name == anchor_name and child is Node3D and absf(angle_difference((child as Node3D).rotation.y, yaw)) < 0.01:
			return true
	return false


## Ecken (+1/-1 entlang der Wand), an denen auf dieser Seite schon ein Ausleger-Schild (blade_sign) hängt.
static func _blade_corners(body: Node3D, normal: Vector3) -> Array[float]:
	var tangent := normal.cross(Vector3.UP)
	var yaw := atan2(tangent.x, tangent.z)
	var used: Array[float] = []
	for child in body.get_children():
		if child.name == "BladeSign" and child is Node3D and absf(angle_difference((child as Node3D).rotation.y, yaw)) < 0.01:
			used.append(signf((child as Node3D).position.dot(tangent)))
	return used


## MultiMeshInstance3D für wiederholte Teile: ein Knoten und ein Draw Call statt eines Meshes je Stück.
static func _multimesh(node_name: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D], casts_shadow: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = xforms.size()
	for i in xforms.size():
		multimesh.set_instance_transform(i, xforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = mat
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


# ==============================================================================
#  FREI STEHEND
# ==============================================================================

## Holo-Projektor: Sockel mit Leuchtring, Lichtkegel nach oben, darüber ein schwebendes Hologramm
## (rotierendes Logo aus Ring + Kristall oder eine Projektion, z. B. eine Figur).
## with_base = false: nur der Leuchtring am Boden (begehbar, z. B. mitten auf dem Platz).
## build = false: Alle Würfe fallen wie immer, gebaut wird aber nichts – dort steht jetzt ein Himmelsprojektor
## (sky_projector). So bleibt der Stadt-RNG Zug für Zug derselbe.
func holo_projector(parent: Node3D, base: Vector3, beam_height: float, radius: float, with_base := true, build := true) -> void:
	var rng := _ctx.rng
	var mats := _ctx.materials
	var color := _ctx.pick_neon()
	var offset := rng.randf() * 10.0
	var logo := rng.randf() < 0.5
	var projection_b := Color.BLACK
	var projection_content := 0
	if not logo:
		# dieselbe Reihenfolge wie früher in den Argumenten von mats.projection(): erst die Farbe, dann das Motiv
		projection_b = _ctx.pick_neon()
		projection_content = _ctx.pick(_ctx.contents("projection_contents", PROJECTION_CONTENTS))
	if not build:
		return

	var projector := Node3D.new()
	projector.name = "HoloProjector"
	projector.add_to_group("holo_projectors")
	projector.position = base
	parent.add_child(projector)

	var emitter_y := 0.02
	if with_base:
		projector.add_child(MeshFactory.instance(MeshFactory.cylinder(radius * 0.35, 0.3), mats.metal, Vector3(0.0, 0.15, 0.0)))
		emitter_y = 0.32
	projector.add_child(MeshFactory.instance(MeshFactory.cylinder(radius * 0.3, 0.04), mats.emissive(color, 5.0), Vector3(0.0, emitter_y, 0.0), false))

	# Lichtkegel, der sich nach oben öffnet
	var beam := CylinderMesh.new()
	beam.top_radius = radius
	beam.bottom_radius = radius * 0.12
	beam.height = beam_height
	beam.cap_top = false
	beam.cap_bottom = false
	projector.add_child(MeshFactory.instance(beam, mats.hologram(color, 0.5, 0.0, 0.0, offset), Vector3(0.0, emitter_y + beam_height / 2.0, 0.0), false))

	var top := emitter_y + beam_height
	if logo:
		# Rotierendes 3D-Logo: senkrechter Ring + facettierter Kristall, gegenläufig
		var ring := TorusMesh.new()
		ring.inner_radius = radius * 0.62
		ring.outer_radius = radius * 0.78
		ring.rings = 24
		ring.ring_segments = 8
		projector.add_child(MeshFactory.instance(ring, mats.hologram(color, 1.3, 0.7, PI / 2.0, offset), Vector3(0.0, top + radius * 0.4, 0.0), false))
		var crystal := SphereMesh.new()
		crystal.radius = radius * 0.35
		crystal.height = radius * 0.8
		crystal.radial_segments = 6
		crystal.rings = 3
		projector.add_child(MeshFactory.instance(crystal, mats.hologram(color.lerp(Color.WHITE, 0.3), 1.6, -1.1, 0.0, offset), Vector3(0.0, top + radius * 0.4, 0.0), false))
	else:
		# PLEASURE DISTRICT (Nutzer 2026-10-14; nur dort enthält projection_contents die 5): statt der flachen Tänzerin eine
		# 3D-Holo-Tänzerin auf der Linse im Lichtkegel. Alle Würfe sind oben schon gefallen (offset liefert Farbsatz und
		# Takt); ohne Modell bleibt die Fläche. Zerschossen flackert sie mit aus (props._break_holo).
		var dancer: Node3D = null
		if projection_content == CONTENT_DANCER:
			dancer = HoloDancer.create(projector, maxf(radius * 2.5, 1.3), posmod(int(offset * 13.0), HoloDancer.PALETTES.size()),
				fposmod(offset, HoloDancer.LOOP), 0.85)
		if dancer != null:
			dancer.position = Vector3(0.0, emitter_y + 0.03, 0.0)
			dancer.rotation.y = PI / 4.0   # zur Kamera (+X/+Z); die alte Fläche war ein Billboard
		else:
			# Projektion (Figur, Produkt, Logo, Auge) im oberen Teil des Kegels
			var quad := QuadMesh.new()
			quad.size = Vector2(radius * 2.2, radius * 2.8)
			projector.add_child(MeshFactory.instance(quad,
				_with_aspect(mats.projection(color, projection_b, projection_content, 2.2, offset), quad.size.x / quad.size.y),
				Vector3(0.0, top - radius * 0.4, 0.0), false))

	projector.add_child(MeshFactory.omni_light(color, 2.5, radius * 4.0, Vector3(0.0, top * 0.5, 0.0)))


## HIMMELSWERBUNG MIT PROJEKTOR (Wunsch 26.09.: "ein paar himmelswerbungen hoch über der stadt. unten sieht man den
## projector der das nach oben strahlt"). Unten ein flacher Projektor ohne Kollision (auf dem Startplatz stehen die
## Agenten darauf), aus ihm ein senkrechter Lichtkegel mit hellem Kern, oben – ab Config.SKY_PROJECTOR_BOTTOM – die
## Werbung als Hologramm, zur Kamera gedreht. figure >= 0: eine freigestellte Figur (ad_posters.HOLO_FIGURES) statt
## eines Plakats; poster_key: genau dieses Plakat (sonst gewürfelt). Kein Zug aus dem Stadt-RNG. false = kein Bild
## vorhanden, nichts gebaut.
## Warum nicht höher: siehe Config.SKY_PROJECTOR_BOTTOM – über der Kamera ist bei keinem Zoom etwas zu sehen.
func sky_projector(parent: Node3D, base: Vector3, figure := -1, poster_key := "") -> bool:
	var mats := _ctx.materials
	var pick_rng := _pick_rng(base, 211)
	var color: Color = Config.NEON_COLORS[pick_rng.randi() % Config.NEON_COLORS.size()]
	var offset := pick_rng.randf() * 10.0
	var material: Material = null
	var size := Vector2.ZERO
	if figure >= 0:
		material = mats.sky_figure(figure, color, offset)
		if material != null:
			size = Vector2(Config.SKY_FIGURE_HEIGHT * AdPosters.figure_aspect(figure), Config.SKY_FIGURE_HEIGHT)
	if material == null:
		var pick := AdPosters.index_of(poster_key) if not poster_key.is_empty() else -1
		if pick < 0:
			pick = _sky_image_pick(base, pick_rng)
		if pick < 0:
			return false
		material = mats.sky_image(pick, color, offset)
		if material == null:
			return false
		_ctx.note_image(pick, base)
		var aspect := AdPosters.aspect(pick)
		size = Vector2(Config.SKY_AD_SIZE, Config.SKY_AD_SIZE / aspect) if aspect >= 1.0 \
			else Vector2(Config.SKY_AD_SIZE * aspect, Config.SKY_AD_SIZE)
	var bottom := Config.SKY_PROJECTOR_BOTTOM
	var node := SkyProjectorNode.new()   # führt die Schreib-Uhr und den Ton
	node.clock = offset
	if material is ShaderMaterial:
		node.materials.append(material as ShaderMaterial)
	node.name = "SkyProjector"
	node.position = base
	node.add_to_group("sky_projectors")
	parent.add_child(node)
	# Projektor: flache Scheiben (Gehäuse, Leuchtring, Linse) – nur Meshes, keine Kollision
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(1.3, 0.12), mats.metal, Vector3(0.0, 0.06, 0.0)))
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(1.05, 0.04), mats.emissive(color, 3.0), Vector3(0.0, 0.14, 0.0), false))
	node.add_child(MeshFactory.instance(MeshFactory.cylinder(0.45, 0.06), mats.emissive(color.lerp(Color.WHITE, 0.6), 5.0),
		Vector3(0.0, 0.17, 0.0), false))
	# Der dünne Schreibstrahl von der Linse zur Schreibstelle oben (sky_write_beam.gdshader): Er fährt das Bild zeilen-
	# und reihenweise ab, dieselbe Uhr (offset) wie das Bild. Die Geometrie entsteht im Vertex-Shader – custom_aabb
	# über die ganze Höhe, sonst verschwindet er, sobald der Projektor am Boden aus dem Bild ist.
	var beam_quad := QuadMesh.new()
	beam_quad.size = Vector2(1.0, 1.0)
	var beam_material := _sky_beam_material(color, size, bottom + size.y / 2.0, offset)
	node.materials.append(beam_material)
	var beam := MeshFactory.instance(beam_quad, beam_material, Vector3.ZERO, false)
	beam.name = "WriteBeam"
	var reach := maxf(size.x, size.y)
	beam.custom_aabb = AABB(Vector3(-reach, 0.0, -reach), Vector3(2.0 * reach, bottom + reach + 1.0, 2.0 * reach))
	node.add_child(beam)
	var quad := QuadMesh.new()
	quad.size = size
	var picture := MeshFactory.instance(quad, material, Vector3(0.0, bottom + size.y / 2.0, 0.0), false)
	picture.name = "SkyImage"
	node.add_child(picture)
	node.add_child(MeshFactory.omni_light(color, 2.5, 9.0, Vector3(0.0, 1.0, 0.0)))
	# Zeichengeräusch an der Linse – läuft nur, während der Strahl schreibt (sky_projector_node.gd)
	if _sky_draw_stream == null:
		_sky_draw_stream = AudioLoader.load_stream(Config.SFX_SKY_DRAW_PATH)
	if _sky_draw_stream != null:
		var sound := AudioStreamPlayer3D.new()
		sound.name = "DrawSound"
		sound.stream = _sky_draw_stream
		sound.volume_db = Config.SFX_SKY_DRAW_DB
		sound.max_distance = Config.SFX_SKY_DRAW_RANGE
		sound.unit_size = 8.0
		sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		sound.panning_strength = 0.5
		sound.position = Vector3(0.0, 1.0, 0.0)
		node.add_child(sound)
		node.sound = sound
	_sky_projectors.append(base)
	return true


static func _sky_beam_material(color: Color, image_size: Vector2, image_center_y: float, offset: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_BEAM_SHADER
	mat.set_shader_parameter("color", color.lerp(Color.WHITE, 0.25))
	mat.set_shader_parameter("width", Config.SKY_BEAM_WIDTH)
	mat.set_shader_parameter("time_offset", offset)
	mat.set_shader_parameter("image_size", image_size)
	mat.set_shader_parameter("image_center_y", image_center_y)
	mat.set_shader_parameter("lens_y", 0.2)
	mat.set_shader_parameter("write_period", Config.SKY_WRITE_PERIOD)
	mat.set_shader_parameter("write_time", Config.SKY_WRITE_TIME)
	mat.set_shader_parameter("write_lines", Config.SKY_WRITE_LINES)
	mat.set_shader_parameter("write_cols", Config.SKY_WRITE_COLS)
	return mat


## Bekommt dieser Platz einen Himmelsprojektor? Würfel aus der Position (SKY_PROJECTOR_CHANCE) und Abstand zu den
## schon gebauten (SKY_PROJECTOR_SPACING) – "ein paar", nicht über jedem Platz.
func wants_sky_projector(base: Vector3) -> bool:
	if _pick_rng(base, 217).randf() >= Config.SKY_PROJECTOR_CHANCE:
		return false
	for other: Vector3 in _sky_projectors:
		if Vector2(other.x - base.x, other.z - base.z).length() < Config.SKY_PROJECTOR_SPACING:
			return false
	return true


## Bild für den Himmel: ein großes (keine der ~270-px-Vorlagen), möglichst eines, das in der Nähe noch nicht hängt;
## Heimat-Bilder des Viertels bevorzugt.
func _sky_image_pick(base: Vector3, pick_rng: RandomNumberGenerator) -> int:
	var pools: Array = AdPosters.candidates(Districts.at_position(base), func(types: Array) -> bool:
		return _ctx.near_type(types, base, Config.POSTER_NEAR_RADIUS))
	var lists: Array = []
	for pool: Array in pools:
		var usable: Array[int] = []
		for pick: int in pool:
			if AdPosters.max_height(pick) >= Config.SKY_AD_SIZE and _ctx.materials.poster(pick) != null:
				usable.append(pick)
		lists.append(usable)
	var home: Array[int] = lists[0]
	var general: Array[int] = lists[1]
	var list: Array[int] = home if not home.is_empty() and (general.is_empty() or pick_rng.randf() < 0.6) else general
	if list.is_empty():
		return -1
	var fresh := _only_fresh(list, base)
	var from: Array[int] = fresh if not fresh.is_empty() else list
	return from[pick_rng.randi() % from.size()]


## Himmels-Werbung: riesige schwebende Projektion über einer Kreuzung (ohne Sockel).
## Sie steht quer über einer Straße, damit der Verkehr sie lesen kann (von beiden Seiten sichtbar),
## und dreht sich alle paar Sekunden um 90° zur Querstraße.
func sky_ad(parent: Node3D, pos: Vector3) -> void:
	var rng := _ctx.rng
	_sky_ad_count += 1
	var quad := QuadMesh.new()
	quad.size = Vector2(rng.randf_range(8.0, 11.0), rng.randf_range(5.0, 6.5))
	var material := _ctx.materials.projection(_ctx.pick_neon(), _ctx.pick_neon(), _ctx.pick(_ctx.contents("projection_contents", PROJECTION_CONTENTS)),
		1.5, rng.randf() * 20.0, false, rng.randf_range(8.0, 14.0))
	# Ein Teil zeigt ein Werbevideo; die Fläche bekommt dann genau das 3:2-Format des Videos
	if _video_rng.randf() < Config.SKY_AD_VIDEO_CHANCE:
		if _ctx.materials.use_video_on_projection(material, _video_rng.randi() % AdVideos.VIDEOS.size(), _video_rng.randf() * 60.0):
			quad.size = Vector2(quad.size.x, quad.size.x / AdVideos.aspect())
	_with_aspect(material, quad.size.x / quad.size.y)
	var instance := MeshFactory.instance(quad, material, pos, false)
	instance.name = "SkyAd_%d" % _sky_ad_count
	instance.add_to_group("sky_ads")
	# Startausrichtung: entlang der Nord-Süd- oder der Ost-West-Straße
	instance.rotation.y = 0.0 if rng.randf() < 0.5 else PI / 2.0
	parent.add_child(instance)


## Holo-Litfaßsäule auf dem Gehweg (mit Kollision -> Figuren weichen aus).
func ad_column(sidewalks: Node3D, pos: Vector3) -> void:
	const RADIUS := 0.55
	const HEIGHT := 2.8
	var mats := _ctx.materials
	var column := StaticBody3D.new()
	column.name = "AdColumn"
	column.add_to_group("ad_columns")
	column.position = pos
	column.collision_layer = Config.LAYER_BUILDINGS
	column.collision_mask = 0
	sidewalks.add_child(column)

	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = HEIGHT / 2.0
	column.add_child(collision)

	var color_a := _ctx.pick_neon()
	var screen := CylinderMesh.new()
	screen.top_radius = RADIUS
	screen.bottom_radius = RADIUS
	screen.height = HEIGHT - 0.5
	screen.cap_top = false
	screen.cap_bottom = false
	# Holo-Material wie bisher (dieselben Würfe aus dem Stadt-RNG), angezeigt wird aber ein Plakatbild – eines je
	# Säulenhälfte: Es läuft zweimal ums Rund (uv_scale.x 2), die Mantel-UV des CylinderMesh reicht nur bis v 0,5
	# (uv_scale.y 2). Die Bildmitte (u 0,25) liegt bei +X; um -45° gedreht schaut sie zur Kamera (+X+Z).
	var column_holo := mats.holo(color_a, _ctx.pick_neon(), _ctx.pick([CONTENT_PORTRAIT, CONTENT_TICKER, CONTENT_EYE]), _ctx.rng.randf() * 10.0)
	var half_wrap := Vector2(PI * RADIUS, HEIGHT - 0.5)
	var image := image_for(half_wrap, pos, 109)
	var surface := MeshFactory.instance(screen, column_holo if image < 0 else mats.poster(image),
		Vector3(0.0, 0.25 + (HEIGHT - 0.5) / 2.0, 0.0), false)
	if image >= 0:
		surface.rotation.y = deg_to_rad(-45.0)
		surface.set_instance_shader_parameter("screen_aspect", half_wrap.x / half_wrap.y)
		surface.set_instance_shader_parameter("uv_scale", Vector2(2.0, 2.0))
		surface.set_instance_shader_parameter("phase", fposmod(pos.x * 0.37 + pos.z * 0.11, 10.0))
	column.add_child(surface)
	column.add_child(MeshFactory.instance(MeshFactory.cylinder(RADIUS + 0.08, 0.25), mats.metal, Vector3(0.0, 0.125, 0.0)))
	column.add_child(MeshFactory.instance(MeshFactory.cylinder(RADIUS + 0.12, 0.25), mats.metal, Vector3(0.0, HEIGHT - 0.125, 0.0)))
	column.add_child(MeshFactory.instance(MeshFactory.cylinder(RADIUS + 0.13, 0.05), mats.emissive(color_a, 4.0), Vector3(0.0, HEIGHT - 0.28, 0.0), false))
	if _ctx.rng.randf() < 0.4:
		column.add_child(MeshFactory.omni_light(color_a, 1.5, 5.0, Vector3(0.0, 1.5, 0.0)))
	# PLEASURE DISTRICT (Nutzer 2026-10-14; Inhalt 5 gibt es nur dort): Auf etwa 60 % der Säulen tanzt oben auf der
	# Deckkappe (Oberkante HEIGHT) eine Tänzerin. Alle Würfe der Säule sind oben gefallen; Wahl, Farbsatz und Takt
	# kommen aus der Position (Salze 9861/9862). Keine Kollision (die Säule endet bei HEIGHT), kein Licht.
	# Zerschossen verschwindet sie mit dem Bildschirm (props._break_ad_column).
	if Config.HOLO_DANCERS_ON_SIDEWALK and _ctx.contents("projection_contents", PROJECTION_CONTENTS).has(CONTENT_DANCER) \
			and posmod(hash(Vector3i(roundi(pos.x * 10.0), 9861, roundi(pos.z * 10.0))), 100) < 60:
		var key: int = hash(Vector3i(roundi(pos.x * 10.0), 9862, roundi(pos.z * 10.0)))
		var girl := HoloDancer.create(column, 2.0, posmod(key, HoloDancer.PALETTES.size()),
			float(posmod(key >> 5, 997)) / 997.0 * HoloDancer.LOOP, 0.9)
		if girl != null:
			girl.position = Vector3(0.0, HEIGHT + 0.01, 0.0)
			girl.rotation.y = PI / 4.0   # zur Kamera (+X/+Z), wie das Plakatbild


## Leuchtender Getränkeautomat (Jidōhanbaiki) mit Kollision, Front zeigt entlang facing.
func vending_machine(sidewalks: Node3D, pos: Vector3, facing: Vector3) -> void:
	const SIZE := Vector3(1.0, 1.9, 0.75)
	var mats := _ctx.materials
	var colors := [Color(0.85, 0.87, 0.9), Color(0.75, 0.12, 0.12), Color(0.12, 0.3, 0.75), Color(0.1, 0.1, 0.12)]
	var machine := MeshFactory.static_box("VendingMachine", SIZE, pos + Vector3(0.0, SIZE.y / 2.0, 0.0),
		mats.make(_ctx.pick(colors), 0.4, 0.3), Config.LAYER_BUILDINGS)
	machine.rotation.y = atan2(facing.x, facing.z)  # lokales +Z = Front
	machine.add_to_group("vending_machines")
	sidewalks.add_child(machine)

	var glow := _ctx.pick_neon().lerp(Color.WHITE, 0.6)
	# Beleuchtete Auslage oben, Tastenreihe, Ausgabefach unten
	machine.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.8, 0.9, 0.04)), mats.emissive(glow, 2.5), Vector3(0.0, 0.35, SIZE.z / 2.0 + 0.01), false))
	machine.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.8, 0.06, 0.04)), mats.emissive(_ctx.pick_neon(), 4.0), Vector3(0.0, -0.2, SIZE.z / 2.0 + 0.01), false))
	machine.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.6, 0.2, 0.04)), mats.roof, Vector3(0.0, -0.7, SIZE.z / 2.0 + 0.01)))
	if _ctx.rng.randf() < 0.35:
		machine.add_child(MeshFactory.omni_light(glow, 1.2, 3.5, Vector3(0.0, 0.3, SIZE.z / 2.0 + 0.6)))


# ==============================================================================
#  HELFER
# ==============================================================================

## Node3D an der Fassade, dessen lokales +Z nach außen zeigt (für Schilder/Tafeln).
func facade_anchor(body: Node3D, anchor_name: String, normal: Vector3, pos: Vector3) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = anchor_name
	anchor.position = pos
	anchor.rotation.y = atan2(normal.x, normal.z)
	body.add_child(anchor)
	return anchor


## Leuchtender 3D-Text. Die Farbe wird über 1 hinaus verstärkt (HDR) -> Glow.
func neon_label(text: String, font_size: int, pixel_size: float, outline_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = _font
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.outline_size = outline_size
	var boost := Config.NEON_LABEL_BOOST
	label.modulate = Color(color.r * boost, color.g * boost, color.b * boost)
	label.outline_modulate = Color(color.r * 0.4, color.g * 0.4, color.b * 0.4)
	label.shaded = false
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return label


## Seitenverhältnis der Fläche an den Inhalt weitergeben (Figuren werden auf breiten Tafeln sonst gestaucht).
static func _with_aspect(material: ShaderMaterial, aspect: float) -> ShaderMaterial:
	material.set_shader_parameter("content_aspect", aspect)
	return material


## Bildschirmfläche (zeigt entlang +Z, im Anker bei Vector3.ZERO) mit einem Werbevideo, wenn das Format
## ungefähr passt (Videos sind 3:2, zu schmale oder zu breite Flächen würden sie verzerren), sonst mit einem
## Plakatbild (image_for) – auf breiten Tafeln meist eine Reihe von Plakaten (_panel_row) – und nur wenn es keine
## Bilder gibt mit Holo-Grafik. at = Weltposition der Fläche, salt = Nummer des Aufrufers: beides seedet den
## Bildwürfel. Der Zug aus dem Stadt-RNG für die Holo-Phase fällt IMMER. Zeigt die Fläche ein Bild, trägt der
## zurückgegebene Knoten das Meta "shows_image".
func _screen(screen_size: Vector2, color_a: Color, color_b: Color, content: int, at: Vector3, salt: int) -> Node3D:
	var quad := QuadMesh.new()
	quad.size = screen_size
	var aspect := screen_size.x / maxf(screen_size.y, 0.01)
	var holo_phase := _ctx.rng.randf() * 10.0
	var material: Material = null
	var is_image := false
	var fits := absf(aspect / AdVideos.aspect() - 1.0) < Config.AD_VIDEO_ASPECT_TOLERANCE
	if fits and _video_rng.randf() < Config.AD_VIDEO_CHANCE:
		var video := _ctx.materials.video(_video_rng.randi() % AdVideos.VIDEOS.size(), _video_rng.randf() * 60.0)
		if video != null:
			material = video
			# 3:2 genau treffen: Höhe an die Breite anpassen
			quad.size = Vector2(screen_size.x, screen_size.x / AdVideos.aspect())
	if material == null and aspect >= Config.PANEL_ASPECT:
		var row := _panel_row(screen_size, at, salt, holo_phase)
		if row != null:
			return row
	if material == null:
		var image := image_for(screen_size, at, salt)
		if image >= 0:
			material = _ctx.materials.poster(image)
			is_image = true
	if material == null:
		material = _with_aspect(_ctx.materials.holo(color_a, color_b, content, holo_phase), aspect)
	var screen := MeshFactory.instance(quad, material, Vector3.ZERO, false)
	screen.add_to_group("ad_screens")  # alle Werbe-Bildschirme (Messläufe); Fahndungsbilder nur über Kreuzungen
	if is_image:
		screen.set_instance_shader_parameter("screen_aspect", quad.size.x / quad.size.y)
		screen.set_instance_shader_parameter("phase", holo_phase)
		screen.add_to_group("ad_posters")
		screen.set_meta("shows_image", true)
	return screen


## Breite Tafel: eine REIHE hochformatiger Plakate nebeneinander (je etwa PANEL_TARGET breit/hoch, 12 cm Fuge, in
## der die Rückplatte sichtbar bleibt) statt eines gestreckten Querformats. Ein Heimat-Querformat (Neon Pulse im
## Stadtkern, Gene Pulse bei Kliniken) behält die ganze Tafel, ein allgemeines mit Config.PANEL_SINGLE_SHARE – aber
## nur, wenn es nicht schon im Umkreis hängt. In einer Reihe steht jedes Motiv höchstens einmal.
## null = die Tafel bekommt ein einzelnes Bild (oder es gibt gar keine Bilder).
func _panel_row(screen_size: Vector2, at: Vector3, salt: int, phase: float) -> Node3D:
	var aspect := screen_size.x / maxf(screen_size.y, 0.01)
	var whole := _choose_image(screen_size, at, salt, [])
	if whole < 0:
		return null
	if absf(log(AdPosters.aspect(whole) / aspect)) <= Config.SCREEN_IMAGE_ASPECT_TOLERANCE:
		if AdPosters.is_home(whole) or (not _ctx.image_near(whole, at, Config.IMAGE_REPEAT_RADIUS) \
				and _pick_rng(at, salt + 500).randf() < Config.PANEL_SINGLE_SHARE):
			return null
	const GAP := 0.12
	var count := clampi(roundi(aspect / Config.PANEL_TARGET), 2, 4)
	var panel_w := (screen_size.x - GAP * float(count - 1)) / float(count)
	var row := Node3D.new()
	row.name = "PanelRow"
	var used: Array[int] = []
	for i in count:
		var image := image_for(Vector2(panel_w, screen_size.y), at, salt * 10 + i, used)
		if image < 0:
			return null   # kann nicht vorkommen, wenn whole >= 0 war – dann eben ein Einzelbild
		used.append(image)
		var quad := QuadMesh.new()
		quad.size = Vector2(panel_w, screen_size.y)
		var panel := MeshFactory.instance(quad, _ctx.materials.poster(image),
			Vector3(-screen_size.x / 2.0 + panel_w / 2.0 + float(i) * (panel_w + GAP), 0.0, 0.0), false)
		panel.set_instance_shader_parameter("screen_aspect", quad.size.x / quad.size.y)
		panel.set_instance_shader_parameter("phase", fposmod(phase + float(i) * 1.7, 10.0))
		panel.add_to_group("ad_screens")
		panel.add_to_group("ad_posters")
		row.add_child(panel)
	row.set_meta("shows_image", true)
	return row


## BILD für eine beliebige flache Werbefläche (Fassaden-Bildschirm, Dachtafel, Club-Tafel, Litfaßsäule,
## Riesenwand ohne Plakatwurf) – statt der prozeduralen Holo-Platzhalter, die seit dem Helligkeits-Fix als
## "Dummy-Plakate" auffielen. Eines der Plakate aus ad_posters.gd, dessen Format möglichst nah an der Fläche
## liegt (der Shader beschneidet "cover"; ein Hochformat auf einer Breitwand zeigte sonst nur einen Streifen),
## möglichst keines, das im Umkreis schon hängt, und keines aus exclude. Das gewählte Bild wird vermerkt
## (BuildContext.note_image). Eigener Würfel aus Position und salt: Der Stadt-RNG sieht keinen Zug.
## -1 = kein Bild vorhanden.
func image_for(screen_size: Vector2, at: Vector3, salt: int, exclude: Array[int] = []) -> int:
	var pick := _choose_image(screen_size, at, salt, exclude)
	if pick >= 0 and _note_images:
		_ctx.note_image(pick, at)
	return pick


## Wie image_for, aber ohne das Bild zu vermerken. Reihenfolge: frische Heimat-Bilder (mit SCREEN_HOME_SHARE) oder
## frische allgemeine, erst wenn es gar kein frisches gibt die schon vorhandenen, zuletzt – falls nichts ins Format
## passt – das Bild mit dem kleinsten Formatunterschied, das für die Höhe scharf genug ist.
func _choose_image(screen_size: Vector2, at: Vector3, salt: int, exclude: Array[int]) -> int:
	var pick_rng := _pick_rng(at, salt)
	var pools: Array = AdPosters.candidates(Districts.at_position(at), func(types: Array) -> bool:
		return _ctx.near_type(types, at, Config.POSTER_NEAR_RADIUS))
	var aspect := screen_size.x / maxf(screen_size.y, 0.01)
	var home := _fitting_images(pools[0], aspect, screen_size.y, exclude)
	var general := _fitting_images(pools[1], aspect, screen_size.y, exclude)
	var home_fresh := _only_fresh(home, at)
	var general_fresh := _only_fresh(general, at)
	var share := pick_rng.randf() < Config.SCREEN_HOME_SHARE
	var pool: Array[int] = []
	if not home_fresh.is_empty() and (general_fresh.is_empty() or share):
		pool = home_fresh
	elif not general_fresh.is_empty():
		pool = general_fresh
	elif not home.is_empty() and (general.is_empty() or share):
		pool = home
	else:
		pool = general
	if not pool.is_empty():
		return pool[pick_rng.randi() % pool.size()]
	# Kein Bild im passenden Format: das mit dem kleinsten Formatunterschied – bevorzugt eines, das für diese Höhe
	# scharf genug ist (die ~270-px-Plakate gehören nicht auf 12-m-Wände)
	var best := -1
	var best_score := INF
	for list: Array in pools:
		for pick: int in list:
			if pick in exclude or _ctx.materials.poster(pick) == null:
				continue
			var score := absf(log(AdPosters.aspect(pick) / aspect))
			if screen_size.y > AdPosters.max_height(pick):
				score += 10.0
			if score < best_score:
				best = pick
				best_score = score
	return best


## Nur die Bilder, die im Umkreis noch nicht hängen.
func _only_fresh(list: Array[int], at: Vector3) -> Array[int]:
	var fresh: Array[int] = []
	for pick: int in list:
		if not _ctx.image_near(pick, at, Config.IMAGE_REPEAT_RADIUS):
			fresh.append(pick)
	return fresh


## Bilder, die im Umkreis noch nicht hängen, nach vorn (Reihenfolge sonst unverändert).
func _fresh_first(list: Array[int], at: Vector3) -> Array[int]:
	var fresh := _only_fresh(list, at)
	for pick: int in list:
		if not pick in fresh:
			fresh.append(pick)
	return fresh


static func _pick_rng(at: Vector3, salt: int) -> RandomNumberGenerator:
	var pick_rng := RandomNumberGenerator.new()
	pick_rng.seed = hash(Vector3i(roundi(at.x * 10.0), salt * 1000 + roundi(at.y * 10.0), roundi(at.z * 10.0)))
	return pick_rng


## Bilder aus list, deren Format zur Fläche passt, die für ihre Höhe scharf genug sind, deren Datei da ist und
## die nicht in exclude stehen.
func _fitting_images(list: Array, aspect: float, height: float, exclude: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for pick: int in list:
		if pick in exclude:
			continue
		if absf(log(AdPosters.aspect(pick) / aspect)) > Config.SCREEN_IMAGE_ASPECT_TOLERANCE:
			continue
		if height > AdPosters.max_height(pick):
			continue
		if _ctx.materials.poster(pick) == null:
			continue
		result.append(pick)
	return result
