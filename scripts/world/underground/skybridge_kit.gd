extends RefCounted
## skybridge_kit.gd – BRÜCKEN ZWISCHEN HÄUSERN (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19), rein
## statisch. Eine Brücke besteht aus ZWEI Hälften, je eine gehört dem Haus an ihrem Ende (Annex, building_interiors):
## Stürzt ein Haus ein, stürzt die GANZE Brücke mit (Nutzer 2026-10-20: „wenn ein haus kaputt geht und eine brücke zwischen
## denen steht, soll die brücke mit einstürzen“, drop_with_house): Seine Hälfte fällt mit ihm, die andere knickt an ihrer
## Fassade ab – kein Stummel mit Endgeländer mehr. Jede stürzende Hälfte schlägt zuletzt FLACH unter ihrem Grundriss auf und meldet das
## (landed) – passages.gd zerstört dort alles, was darunter war (Nutzer 2026-10-21, siehe AUFSCHLAG bei den Konstanten).
##
## AUFBAU JE HÄLFTE (Wurzel = StaticBody3D auf Config.LAYER_BUILDINGS, Ursprung im Teilungspunkt auf Deckhöhe, lokal +Z zum
## eigenen Haus, +X quer, die Achse folgt einem Höhenunterschied der Enden):
##   "Deck"      MeshInstance3D mit einem BoxMesh (shaders/skybridge.gdshader mode 0) + "DeckShape" am Körper. Ein BoxMesh
##               mit Schatten, damit building_interiors._wire_start die Hälfte wie ein Haus als Strichzeichnung zeigt, sobald
##               sie die Sicht auf einen Agenten nimmt (Körper auf LAYER_BUILDINGS, kein Haus = _by_body kennt ihn nicht).
##               Die Kollision reicht END_TUCK in die Fassade (kein Spalt an der Tür), die Optik endet AN der Fassade.
##   "Railing"   StaticBody3D auf LAYER_RAILING (Borde/Brüstung halten Figuren, aber keine Kugeln und keinen Blick –
##               config.gd LAYER_RAILING). Rippen und Glas haben KEINE Kollision.
##   "Frame"     ein ArrayMesh aus Quadern (mode 1): Borde, Handlauf, Rippen bzw. Pfosten, Fassadenkragen mit leuchtendem
##               Portal, SCHOTTRAHMEN am Teilungspunkt (dort fällt door_passed – der Türton bekommt einen Rahmen; zwei
##               Hälften = ein doppelt dicker Schott), bei langen Brücken ein Blinkfeuer auf dem Kragen.
##   "Glass"     additive Holo-Scheiben (shaders/skybridge_glass.gdshader): verdecken nie die Leute auf der Brücke.
##   (keine Leuchtschrift mehr – Nutzerwunsch 2026-10-20: keine Benamungen wie „SKYLINK“)
## Höchstens 4 Oberflächen je Hälfte; Rahmen, Glas und Schild mit Sichtweite Config.DETAIL_RANGE_MEDIUM (das Deck mit
## seinen Leuchtkanten bleibt immer stehen). Kein Light3D: Licht ist Emission, der Schein der Rippen fällt als Emission auf
## den Belag. Gleiche Sprache wie Keller und Tunnel: heller Belag, Warnstreifen, gelbe Sicherheitslinie, schmale Leuchtkanten.
##
## STILE (style, Groß-/Kleinschreibung egal): "glass" GLASRÖHRE (Vorgabe: Rippenbögen alle 2,4 m, Glasseiten und -dach),
## "neon" NEONDECK (offen, Pfosten, Neon-Handläufe in zwei Farben, Lauflicht in der Blende), "catwalk" STEG (Gitterrost,
## Rohrgeländer, Glühbirnen in Bernstein). Unbekannt = Glasröhre. Farben je Lage gewürfelt (LOOK_SALT 9931, nie _ctx.rng).
##
## Der Aufrufer (passages.gd) hängt die Hälften unter einen Knoten im WELTURSPRUNG, der NICHT unter einer Navigationswurzel
## liegt (sonst ginge die Kollision in den Bake). drop_half braucht die Hälften im Baum (Tween), sonst nur queue_free.
##
## LANGE SPANNWEITEN (Etappe 3, Nutzerwunsch „es dürfen auch lange Tunnel entstehen und Brücken“, bis ~40 m): Ein 2,4 m
## schmales Deck, das 30 m frei zwischen zwei Fassaden hängt, liest sich wie ein Brett – ab LONG_SPAN bekommt jede Hälfte
## ein TRAGWERK, damit die Brücke gebaut aussieht:
##   - Fischbauch-Fachwerk unter dem Deck (truss_depth: in der Mitte am tiefsten, zur Fassade flacher – dort sitzt das
##     Auflager), Pfosten und Streben dunkel, der Untergurt mit einer Leuchtlinie in der Akzentfarbe: Bei Nacht zieht die
##     Brücke einen hellen Bogen über die Straße. Rotes Blinklicht unter der Mitte.
##   - Ab STAY_SPAN SCHRÄGSEILE von Ankerplatten an den Fassaden ÜBER dem Deck (nie Pylone auf der Straße), aber nur, wenn
##     der Aufrufer den Platz über dem Deck kennt (headroom, Fassadenhöhe über dem Deck je Ende) – ohne die Angabe bliebe
##     ein Anker womöglich über dem Dach eines niedrigen Hauses hängen. Die Seile leuchten schwach (Strichzeichnung bei Nacht).
## Alles davon steckt im Rahmen-Mesh ("Frame") der Hälfte: keine neue Oberfläche, fällt mit der Hälfte (drop_half,
## drop_whole). box_of rechnet Fachwerk und Seile mit ein (Leitungen, Flugwagen,
## Planer).
##
## LESBARKEIT AUS DER SPIELKAMERA (Brücken-Sichtprüfung 2026-10-20, Nutzer: Brücken „kaum zu sehen“ – dunkel, dünn, oft
## nur türkiser Drahtumriss): Das 3D-Bild läuft in HALBER Auflösung, aus 25–40 m ist ein Pixel 4–5 cm breit – die alten
## Leuchtleisten (2–5 cm) zerfielen im Bayer-Dithering, das dunkle Deck verschwand auf der dunklen Straße. Jetzt dieselbe
## Sprache wie der aufgeschnittene Tunnel (underground_glass EDGE_W 0,13 / EDGE_GLOW 3,3): grelle LEUCHTKANTEN auf beiden
## Borden (EDGE_W breit, heißer Kern), heller Belag mit Arbeitslicht als Emission, Warnstreifen an beiden Rändern (auch
## beim Steg), unter dem Deck ein Lichtband und ein weicher HOF neben den Borden (additiv im Glas-Mesh: von oben ein
## Lichtsaum um die Brücke vor der dunklen Straße), Röhre mit Leuchtrippen und Traufkanten, Blinkfeuer mit Grundlicht,
## Fachwerk aus hellem, selbstleuchtendem Stahl mit Lichtknoten, Seile über der Glow-Schwelle. Weiter höchstens 4
## Oberflächen (Deck, Rahmen, Glas/Hof, Schild), kein Light3D. Verdeckt eine Hälfte einen ausgewählten Agenten, blendet
## building_interiors sie sanft aus (BRIDGE_COVER_*), statt sie als Strichzeichnung zu zeigen.
## RUHE-PASS (2026-10-20, Nutzer: „warum leuchten brücken so sehr, weniger“): dieselben Bauteile, aber jede Leuchtstärke etwa
## ein Drittel und UNTER der Glow-Schwelle – Zahlen und Begründung bei den Konstanten „RUHIGE BRÜCKEN“ unten.

const Config = preload("res://scripts/config.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const BRIDGE_SHADER := preload("res://shaders/skybridge.gdshader")
const GLASS_SHADER := preload("res://shaders/skybridge_glass.gdshader")

const STYLE_GLASS := "glass"
const STYLE_NEON := "neon"
const STYLE_CATWALK := "catwalk"

const DECK_T := 0.35          # Deckdicke
const KERB := 0.14            # Bord je Seite außerhalb der lichten Breite
const END_TUCK := 0.3         # so weit reicht die Deck-KOLLISION in die Fassade
## ... und so weit (m) über das Schott in die andere Hälfte: Beide Kästen endeten genau in der Teilungsebene, ein Strahl genau dort
## fiel durch die Fuge (gemessen 2026-10-20: auf das Schott von B031 geworfene Ladung landete auf der Straße).
const SPLIT_OVERLAP := 0.04
const TUBE_HEIGHT := 2.9      # Glasröhre: lichte Höhe bis zum Rippenbogen
const GATE_HEIGHT := 2.6      # Neondeck/Steg: Höhe von Schott- und Fassadenportal
const RIB_SPACING := 2.4      # Rippen bzw. Lichtlachen
const RIB_W := 0.12
const POST_SPACING := 1.2     # Pfosten des offenen Decks
const SPLIT_FRAME := 0.14     # Dicke des Schottrahmens je Hälfte (lokal z 0 .. SPLIT_FRAME)
const COLLAR := 0.45          # Tiefe des Fassadenkragens
const BEACON_SPAN := 10.0     # ab dieser Spannweite Blinkfeuer auf den Kragen (über Straßen)
const SIGN_LIFT := 0.95       # Leuchtschrift so hoch über dem Dach (über den Blinkfeuern des Schottsturzes)
const LOOK_SALT := 9931
const FALL_SAG := 0.5         # Bogenmaß: so weit kippt die tote Hälfte um das Schott, bevor sie abreißt
const FALL_SAG_TIME := 0.35
const LIE_TIME := 1.5         # so lange liegt das Wrack, bevor es ausblendet
const FADE_TIME := 1.2
## AUFSCHLAG UNTER DER BRÜCKE (Nutzer 2026-10-21: „wenn eine brücke einstürzt und unter ihr was ist, ist das objekt sofort kaputt wie
## auto, spider, menschen, usw“): Jede Hälfte liegt am Ende FLACH auf dem Boden unter ihrem eigenen Grundriss – nur so trifft das
## Wrack sichtbar, was passages.gd beim Aufschlag zerstört (landed). Früher hing eine hohe Hälfte nach dem Schwingen fast senkrecht
## (1,2 rad) an der Fassade, ihr Schottende kam nie über der Straßenmitte herunter.
const WHOLE_TILT := 0.5       # drop_whole: höchstens so weit (Bogenmaß) knickt eine Hälfte an ihrer Fassadenkante ab, dann reißt sie
const WHOLE_CLEAR := 0.05     # das liegende Wrack: Unterkante (samt Fachwerk) so hoch (m) über dem Boden
const REST_TILT := 0.05       # ... und so geneigt (Bogenmaß): das stehengebliebene Ende liegt etwas höher
const SLAM_TIME := Vector2(0.3, 0.75)   # Flachlegen (s, aus der Länge): das hohe Ende schlägt auf, das untere rutscht nach außen
const GRAVITY := 9.81
## Lange Spannweiten (siehe Kopf)
const LONG_SPAN := 16.0       # ab dieser Spannweite (m, waagrecht a -> b) Fachwerk unter dem Deck
const TRUSS_PANEL := 2.4      # Feldweite des Fachwerks (wie die Rippenteilung)
const TRUSS_MIN := 0.75       # Fachwerkhöhe in der Mitte: so viel bei LONG_SPAN …
const TRUSS_MAX := 1.9        # … höchstens so viel (40 m); zur Fassade hin TRUSS_END_SHARE davon
const TRUSS_END_SHARE := 0.45
const STAY_SPAN := LONG_SPAN  # ab dieser Spannweite Schrägseile (wenn headroom bekannt)
## Tragen Seile BEIDE Hälften, ist das Fachwerk nur noch Versteifungsträger: so viel seiner Höhe (gleich an beiden Hälften,
## sonst stünde an der Teilung eine Stufe)
const CABLE_GIRDER := 0.6
const STAY_MIN_RISE := 4.0    # Anker so hoch über dem Deck mindestens – flacher hängen Seile wie Wäscheleinen
const STAY_MAX_RISE := 9.0
const STAY_TOP_CLEAR := 0.6   # Anker so weit unter der Oberkante der Fassade
const STAY_STEP := 3.0        # Seilabstand längs des Decks
const STAY_REACH := 2.8       # ein Seil höchstens so weit (× Ankerhöhe) von der Fassade – flacher trägt es nicht
## RUHIGE BRÜCKEN (Nutzer 2026-10-20: „warum leuchten brücken so sehr, weniger“): Der Lesbarkeits-Pass (siehe Kopf) hatte
## Kanten und Linien bei 2,2–3,4, Blinkfeuer bei 6, einen Belag mit Arbeitslicht wie eine Leuchtplatte und einen Lichthof im
## Glas – alles über der Glow-Schwelle (Config.GLOW_THRESHOLD 1,6), jede Brücke stand mit Hof als Lichtskulptur über der
## Straße. Wie bei den Leuchtkanten des Untergrunds (Config.UNDERGROUND_*_GLOW): etwa ein Drittel, ALLES unter der Schwelle
## (auch Blinkfeuer, Lichtknoten und heißer Kern), schmale Linien ohne Hof. Lesbar bleibt die Brücke über HELLIGKEIT statt
## Leuchten: hellerer Stahl (STEEL), heller Belag mit Warnstreifen, eine schmale Kantenlinie. Die Werte gehen als Vertex-
## Leuchtstärke in den Rahmen und als Uniforms in die Materialien (_material); die Vorgaben in skybridge.gdshader sind dieselben
## Zahlen (skybridge_glass.gdshader behält die alten, der Kiosk teilt ihn). Wer hier dreht: über 1,6 blüht es wieder.
const EDGE_W := 0.06          # Leuchtkante auf jedem Bord (m) – vorher 0,13
const EDGE_GLOW := 1.1        # Leuchtkanten: Borde, Lichtband der Blende, Türschwelle, Ränder der Unterseite – vorher 3,3 / 3,0 / 2,6
const LINE_GLOW := 0.85       # Leuchtlinien: Handläufe, Traufen, Rippen, Portale, Schottfuge, Fachwerk-Untergurt – vorher 2,6..3,4
const CABLE_GLOW := 0.6       # Schrägseile – vorher 3,0
const PAINT_GLOW := 0.35      # Anteil der gemalten Leuchtteile des Belags (Warnstreifen, Fugen, Leitlinie, Rost) – vorher 1
const DECK_LIGHT := 0.13      # Arbeitslicht des Belags (× Albedo): Grundlicht – vorher 0,38 …
const POOL_LIGHT := 0.25      # … plus Lichtlachen in der Rippenteilung – vorher 0,65 (heller Belag ~0,2 statt ~0,58)
const STEEL_SELF := 0.3       # Eigenleuchten des unbeleuchteten Stahls (× Albedo, dafür hellerer Stahl) – vorher 0,45
const GLASS_GLOW := 0.2       # Holo-Glas: Schimmer, Fugen, Ränder, Fresnel (Faktor auf die Glas-Vorgaben; Rand 1,6 -> 0,32) – vorher 1
const HALO_GLOW := 0.06       # Lichthof neben den Borden – vorher 0,3
const HALO_W := 0.9           # … seine Breite (m) – vorher 1,7
const BEACON_SIZE := 0.12     # Blinkfeuer (Würfel) – vorher 0,24
const BEACON_GLOW := 1.4      # … sein Blitz (Grundlicht 22 %), knapp unter der Schwelle – vorher 6,0
const STEEL := Color(0.36, 0.38, 0.43)  # heller Stahl: Rippen, Pfosten, Fachwerk (Wert statt Leuchten) – vorher 0,2/0,22/0,26
const RUST := Color(0.42, 0.27, 0.16)   # Steg: Roststahl – vorher 0,32/0,19/0,1

## Gemeinsame Materialien (je Modus eines, nie verändert – alles Brückenspezifische steht in Instanz-Uniforms).
static var _deck_material: ShaderMaterial
static var _frame_material: ShaderMaterial
static var _glass_material: ShaderMaterial


## Brücke von a nach b (Welt, y = Fußboden der beiden Ebenen, Enden auf den Fassaden), lichte Breite width
## (Config.PASSAGE_BRIDGE_WIDTH), style = Optik (siehe Kopf), sign_text = wird ignoriert (keine Benamungen).
## Rückgabe {"halves": [StaticBody3D (Hälfte bei a), StaticBody3D (Hälfte bei b)], "split": Vector3, "style": String} –
## der Aufrufer hängt die Hälften ein. Zu kurz (unter 0,2 m) -> {"halves": []}.
## headroom (optional) = Fassadenhöhe ÜBER dem Deck am Ende a (x) bzw. b (y), Meter; negativ = unbekannt. Nur damit
## bekommen lange Brücken (ab STAY_SPAN) ihre Schrägseile an die Fassaden darüber.
static func build(_materials, a: Vector3, b: Vector3, width: float, style: String, sign_text: String,
		headroom := Vector2(-1.0, -1.0)) -> Dictionary:
	var span := Vector2(b.x - a.x, b.z - a.z).length()
	if span < 0.2:
		return {"halves": []}
	var look := style_of(style)
	var colors := _colors(look, a, b)
	# Lichtfarben des Stadtteils (Config.UNDERGROUND_DISTRICT_COLORS, Nutzer 2026-11-30) – nach dem Würfeln, der RNG bleibt gleich
	var tones: Array = DistrictDecay.light_tones((a + b) / 2.0)
	if not tones.is_empty():
		colors = [tones[0], Color(1.0, 0.8, 0.55) if look == STYLE_CATWALK else tones[1]]
	var w := clampf(width, 1.2, 6.0)
	var split := (a + b) / 2.0
	var structure := _structure(span, (b - a).length() / 2.0, headroom)
	var halves: Array = []
	for i in 2:
		var end := a if i == 0 else b
		halves.append(_build_half(split, end, w, look, colors, sign_text.strip_edges() if i == 0 else "", i, span,
			structure[i + 1], structure.x))
	return {"halves": halves, "split": split, "style": look}


## Tragwerk einer Brücke: x = Fachwerkhöhe in der Mitte (0 = keins), y/z = Ankerhöhe der Seile an Ende a/b (0 = keine).
## walk = halbe Länge (Schott -> Fassade, mit Steigung).
static func _structure(span: float, walk: float, headroom: Vector2) -> Vector3:
	var rise_a := stay_rise(span, walk, headroom.x)
	var rise_b := stay_rise(span, walk, headroom.y)
	var below := truss_depth(span)
	if rise_a > 0.0 and rise_b > 0.0:
		below *= CABLE_GIRDER
	return Vector3(below, rise_a, rise_b)


## Fachwerkhöhe in der Brückenmitte (m unter der Deck-Unterkante) für eine Spannweite; 0 unter LONG_SPAN. Für Planer und
## Kästen: So tief hängt eine lange Brücke unter ihrem Deck (+ DECK_T).
static func truss_depth(span: float) -> float:
	if span < LONG_SPAN:
		return 0.0
	return clampf(TRUSS_MIN + (span - LONG_SPAN) / (40.0 - LONG_SPAN) * (TRUSS_MAX - TRUSS_MIN), TRUSS_MIN, TRUSS_MAX)


## Ankerhöhe der Schrägseile über dem Deck für eine Hälfte (walk = Schott -> Fassade) bei bekanntem Platz room über dem
## Deck; 0 = keine Seile (zu kurz, Platz unbekannt oder zu knapp).
static func stay_rise(span: float, walk: float, room: float) -> float:
	if span < STAY_SPAN or room <= 0.0:
		return 0.0
	var rise := minf(minf(room - STAY_TOP_CLEAR, walk * 0.55), STAY_MAX_RISE)
	return rise if rise >= STAY_MIN_RISE else 0.0


## Stil-Schlüssel aus einer freien Angabe (Datei, Generator): "glass" | "neon" | "catwalk".
static func style_of(style: String) -> String:
	var s := style.to_lower()
	if s.contains("neon") or s.contains("deck"):
		return STYLE_NEON
	if s.contains("cat") or s.contains("grat") or s.contains("steg") or s.contains("industr"):
		return STYLE_CATWALK
	return STYLE_GLASS


## Kasten, den die Brücke von a nach b einnimmt (Welt, achsparallel, ohne Schild) – für Flugwagen, Drohnen, Werbung und
## Leitungen (passages.bridge_boxes), auch schon vor dem Bau. Lange Brücken: samt Fachwerk darunter (truss_depth in der
## Mitte) und, mit headroom wie bei build, samt Seilankern darüber.
static func box_of(a: Vector3, b: Vector3, width: float, style: String, headroom := Vector2(-1.0, -1.0)) -> AABB:
	var top := TUBE_HEIGHT + RIB_W + 0.1 if style_of(style) == STYLE_GLASS else GATE_HEIGHT + 0.3
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var span := dir.length()
	var right := Vector3(-dir.z, 0.0, dir.x).normalized() if span > 0.01 else Vector3.RIGHT
	var half_w := clampf(width, 1.2, 6.0) / 2.0 + KERB + 0.35
	var walk := Vector3(b.x - a.x, b.y - a.y, b.z - a.z).length() / 2.0
	var structure := _structure(span, walk, headroom)
	var below := DECK_T + 0.1 + structure.x + (0.12 if structure.x > 0.0 else 0.0)
	var box := AABB(a, Vector3.ZERO)
	var ends: Array[Vector3] = [a, b]
	for i in 2:
		var p := ends[i]
		var rise: float = structure[i + 1]
		var up := maxf(top, rise + 0.4)
		var reach := half_w + (0.1 if rise > 0.0 else 0.0)   # Ankerplatten stehen etwas weiter draußen
		for side: float in [-1.0, 1.0]:
			box = box.expand(p + right * reach * side + Vector3.DOWN * below)
			box = box.expand(p + right * reach * side + Vector3.UP * up)
	return box


## Hälfte i (0 = bei a, 1 = bei b) abstürzen lassen: Kollision sofort aus (Figuren darauf fallen echt – das regelt
## passages.gd), dann sackt die Hälfte um das Schott durch (das Fassadenende zuerst), reißt ab, fällt mit ausflackerndem Licht, bis
## das Fassadenende aufschlägt, und schlägt flach auf den Boden unter ihrem Grundriss (siehe AUFSCHLAG bei den Konstanten); liegt kurz
## als Wrack und blendet aus (queue_free, nie free). Mit end_rail bekommt die andere Hälfte ihr Endgeländer (Warnbalken, Blinkfeuer,
## Kollision auf LAYER_RAILING) – passages.gd braucht das seit drop_with_house nicht mehr; drop_with_house ruft ohne.
## landed (optional): wird mit i gerufen, sobald die Hälfte flach liegt – passages.gd zerstört dann, was darunter war. Ohne Baum sofort.
## Zweimal für dieselbe Hälfte ist harmlos (kein zweiter Sturz, kein zweites landed).
static func drop_half(halves: Array, i: int, end_rail := true, landed := Callable()) -> void:
	if i < 0 or i >= halves.size():
		return
	if end_rail and halves.size() > 1:
		var other: Variant = halves[1 - i]
		if is_instance_valid(other) and other is StaticBody3D:   # erst is_instance_valid: „is“ auf Freigegebenem ist ein Fehler
			_add_end_rail(other as StaticBody3D)
	var dead: Variant = halves[i]
	if not is_instance_valid(dead) or not (dead is StaticBody3D):
		return
	var body := dead as StaticBody3D
	if body.has_meta("falling"):
		return
	body.set_meta("falling", true)
	_collision_off(body)
	if not body.is_inside_tree():
		body.queue_free()
		_land(landed, i)
		return
	var start := body.global_transform
	var info: Dictionary = body.get_meta("bridge", {})
	var walk := maxf(float(info.get("walk", 1.0)), 0.2)
	# lange Hälften hängen ihr Fachwerk unter das Deck: das Wrack liegt mit dem Untergurt auf dem Boden
	var below := float(info.get("below", 0.0)) + DECK_T
	var along := start.basis.z.normalized()
	var slope := asin(clampf(along.y, -1.0, 1.0))   # > 0: das Fassadenende liegt höher als das Schott
	var far := start * Vector3(0.0, 0.0, walk)      # Fassadenende des Decks (Welt)
	var far_rest := _ground_below(body, far - along * 0.5) + below + WHOLE_CLEAR
	var tip_rest := _ground_below(body, start.origin) + below + WHOLE_CLEAR + walk * sin(REST_TILT)
	# 1. Durchsacken um das Schott (höchstens bis das Fassadenende auf dem Boden wäre)
	var sag := clampf(slope - asin(clampf((far_rest - start.origin.y) / walk, -1.0, 1.0)), 0.0, FALL_SAG)
	var sagged := start.basis * Basis(Vector3.RIGHT, sag)
	# 2. Abriss und freier Fall, bis das Fassadenende aufschlägt
	var drop := maxf(start.origin.y + (sagged * Vector3(0.0, 0.0, walk)).y - far_rest, 0.0)
	var fall_time := sqrt(2.0 * drop / GRAVITY) if drop > 0.05 else 0.0
	# 3. Flachlegen: Das Schottende schlägt auf (bleibt waagerecht an der Teilung), das Fassadenende rutscht nach außen
	var rest := slope - asin(clampf((far_rest - tip_rest) / walk, -0.95, 0.95))
	var slam := clampf(SLAM_TIME.x + walk * 0.025, SLAM_TIME.x, SLAM_TIME.y)
	var tween := body.create_tween()
	tween.tween_method(func(t: float) -> void: _sag(body, start, sag, t), 0.0, 1.0, FALL_SAG_TIME)
	if fall_time > 0.0:
		tween.tween_method(func(t: float) -> void: _drop_pose(body, sagged, start.origin, minf(0.5 * GRAVITY * pow(t * fall_time, 2.0), drop)),
			0.0, 1.0, fall_time)
	tween.tween_method(func(t: float) -> void: _slam_far(body, start, walk, lerpf(sag, rest, t * t), far_rest), 0.0, 1.0, slam)
	tween.tween_callback(func() -> void: _land(landed, i))
	tween.tween_interval(LIE_TIME)
	tween.tween_method(func(t: float) -> void: _fade(body, t), 0.0, 1.0, FADE_TIME)
	tween.tween_callback(body.queue_free)


## HAUS EINGESTÜRZT (passages._on_building_removed, Nutzer 2026-10-20: „soll die brücke mit einstürzen“): Die ganze Brücke geht.
## Die Hälfte am toten Haus dead fällt mit ihm (drop_half ohne Endgeländer: sackt am Hausende ab, reißt am Schott ab), die andere
## knickt an IHRER noch stehenden Fassade ab und schwingt hinunter (drop_whole überspringt die schon fallende Hälfte). landed wie
## bei drop_half/drop_whole – je Hälfte genau einmal.
static func drop_with_house(halves: Array, dead: int, landed := Callable()) -> void:
	if dead >= 0 and dead < halves.size():
		drop_half(halves, dead, false, landed)
	drop_whole(halves, false, landed)


## GANZE BRÜCKE gesprengt (passages.blast – Nutzer 2026-10-20: „brücken kann man zerstören“): Beide Hälften stürzen, ohne Endgeländer
## (es bleibt kein Stummel). Anders als drop_half bricht die Brücke in der MITTE: Jede Hälfte knickt an IHRER Fassade ab – das
## Schottende sackt zuerst, die Hälfte schwingt um die Fassadenkante nach unten (höchstens WHOLE_TILT, nie unter den Boden), reißt ab,
## fällt, bis das Schottende aufschlägt, und schlägt dann flach auf (das Fassadenende rutscht die Fassade hinunter, das Schottende auf
## dem Boden zurück unter die Teilung – siehe AUFSCHLAG bei den Konstanten); liegt kurz als Wrack und blendet aus (queue_free, nie
## free). Eine Hälfte, die schon fällt (drop_half nach einem Hauseinsturz), bleibt bei ihrem Sturz.
## KOLLISION BIS ZUM ABRISS (Nutzer 2026-10-20: „der der da drauf ist fällt in den tod“ – er soll MIT der Brücke stürzen): Deck und
## Geländer tragen, solange die Hälfte abknickt – die Ragdolls der Opfer (passages.gd tötet sie, gore.fall_to_death) rutschen auf dem
## kippenden Deck zur Bruchkante, statt neben der Fassade durch das stehenbleibende Deckstück zu fallen. Mit dem Abriss (Ende des
## Schwingens) geht die Kollision aus (deferred): Wer noch darauf liegt, fällt frei – nie bleibt jemand auf dem Wrack liegen, das danach
## ausblendet. Lebende stehen nicht darauf (passages.gd tötet jeden auf dem Deck). carry = false (Hauseinsturz, drop_with_house):
## Kollision sofort aus wie früher – sonst rutschten die Leichen über das Schott bis an den Fuß des einstürzenden Hauses und lägen
## nach dem Einbacken auf dessen Schutt (gemessen ug_destroy g: Agent auf 1,11 m).
## landed (optional): wird je Hälfte mit ihrem Index gerufen, sobald sie flach liegt (passages.gd: was darunter war, ist kaputt).
static func drop_whole(halves: Array, carry := true, landed := Callable()) -> void:
	for index in halves.size():
		var half: Variant = halves[index]
		if not is_instance_valid(half) or not (half is StaticBody3D):
			continue
		var body := half as StaticBody3D
		if body.has_meta("falling"):
			continue
		body.set_meta("falling", true)
		if not carry or not body.is_inside_tree():
			_collision_off(body)
		if not body.is_inside_tree():
			body.queue_free()
			_land(landed, index)
			continue
		var start := body.global_transform
		var info: Dictionary = body.get_meta("bridge", {})
		var walk := maxf(float(info.get("walk", 1.0)), 0.2)
		var below := float(info.get("below", 0.0)) + DECK_T
		var along := start.basis.z.normalized()
		var slope := asin(clampf(along.y, -1.0, 1.0))   # > 0: das Fassadenende liegt höher als das Schott
		var hinge := start * Vector3(0.0, 0.0, walk)    # Fassadenkante des Decks (Welt)
		var tip_rest := _ground_below(body, start.origin) + below + WHOLE_CLEAR
		var hinge_rest := _ground_below(body, hinge - along * 0.5) + below + WHOLE_CLEAR + walk * sin(REST_TILT)
		# 1. Abknicken um die Fassadenkante: höchstens WHOLE_TILT, und die Spitze nie unter ihre Ruhehöhe
		var tilt := clampf(asin(clampf((hinge.y - tip_rest) / walk, -1.0, 1.0)) - slope, 0.0, WHOLE_TILT)
		var swing := clampf(0.3 + walk * 0.03, 0.4, 0.9)
		# 2. Abriss und freier Fall, bis das Schottende aufschlägt
		var bent := start.basis * Basis(Vector3.RIGHT, -tilt)
		var drop := maxf((hinge - bent * Vector3(0.0, 0.0, walk)).y - tip_rest, 0.0)
		var fall_time := sqrt(2.0 * drop / GRAVITY) if drop > 0.05 else 0.0
		# 3. Flachlegen: Das Fassadenende rutscht die Fassade hinunter und schlägt auf, das Schottende rutscht zurück unter die Teilung
		var rest := asin(clampf((hinge_rest - tip_rest) / walk, -0.95, 0.95)) - slope
		var slam := clampf(SLAM_TIME.x + walk * 0.025, SLAM_TIME.x, SLAM_TIME.y)
		var tween := body.create_tween()
		tween.tween_method(func(t: float) -> void: _swing(body, start, hinge, walk, -tilt * t * t, 0.0, t), 0.0, 1.0, swing)
		if carry:
			tween.tween_callback(func() -> void: _collision_off(body))   # Abriss: ab hier trägt nichts mehr
		if fall_time > 0.0:
			var fall := func(t: float) -> void: _swing(body, start, hinge, walk, -tilt, minf(0.5 * GRAVITY * pow(t * fall_time, 2.0), drop), 1.0)
			tween.tween_method(fall, 0.0, 1.0, fall_time)
		tween.tween_method(func(t: float) -> void: _slam_tip(body, start, hinge, walk, lerpf(tilt, rest, t * t), tip_rest), 0.0, 1.0, slam)
		var at := index
		tween.tween_callback(func() -> void: _land(landed, at))
		tween.tween_interval(LIE_TIME)
		tween.tween_method(func(t: float) -> void: _fade(body, t), 0.0, 1.0, FADE_TIME)
		tween.tween_callback(body.queue_free)


## Pose einer abknickenden Hälfte: um die Fassadenkante hinge um angle (Bogenmaß um die lokale X-Achse; negativ = Schottende nach unten)
## gedreht, dann down Meter gesunken; Licht flackert bis zum Abriss (t = 1), danach aus.
static func _swing(body: StaticBody3D, start: Transform3D, hinge: Vector3, walk: float, angle: float, down: float, t: float) -> void:
	if not is_instance_valid(body):
		return
	var basis := start.basis * Basis(Vector3.RIGHT, angle)
	body.global_transform = Transform3D(basis, hinge - basis * Vector3(0.0, 0.0, walk) + Vector3.DOWN * down)
	_power(body, 0.0 if t >= 1.0 else (1.0 if fmod(t * 11.0, 1.0) < 0.55 else 0.2))


## drop_whole, Phase 3: um tilt (Bogenmaß, wie _swing: Schottende tiefer) geneigt; das Schottende (Ursprung) liegt auf tip_y, das
## Fassadenende bleibt waagerecht an der Fassade – es rutscht hinunter, während das Schottende nach außen gleitet. Licht aus.
static func _slam_tip(body: StaticBody3D, start: Transform3D, hinge: Vector3, walk: float, tilt: float, tip_y: float) -> void:
	if not is_instance_valid(body):
		return
	var basis := start.basis * Basis(Vector3.RIGHT, -tilt)
	var tip := hinge - basis * Vector3(0.0, 0.0, walk)
	body.global_transform = Transform3D(basis, Vector3(tip.x, tip_y, tip.z))
	_power(body, 0.0)


## drop_half, Phase 2: in der durchgesackten Lage basis um down Meter unter origin gefallen. Licht aus.
static func _drop_pose(body: StaticBody3D, basis: Basis, origin: Vector3, down: float) -> void:
	if not is_instance_valid(body):
		return
	body.global_transform = Transform3D(basis, origin + Vector3.DOWN * down)
	_power(body, 0.0)


## drop_half, Phase 3: um sag (Bogenmaß, wie _sag: Fassadenende tiefer) geneigt; das Fassadenende liegt auf far_y, das Schottende
## (Ursprung) bleibt waagerecht an der Teilung und schlägt herunter, das Fassadenende gleitet nach außen. Licht aus.
static func _slam_far(body: StaticBody3D, start: Transform3D, walk: float, sag: float, far_y: float) -> void:
	if not is_instance_valid(body):
		return
	var basis := start.basis * Basis(Vector3.RIGHT, sag)
	var origin := start.origin
	origin.y = far_y - (basis * Vector3(0.0, 0.0, walk)).y
	body.global_transform = Transform3D(basis, origin)
	_power(body, 0.0)


## landed rufen, falls es (noch) gilt – der Rufer (passages.gd) kann mit der Stadt schon abgebaut sein.
static func _land(landed: Callable, index: int) -> void:
	if landed.is_valid():
		landed.call(index)


# ------------------------------------------------------------------------------------------------------------------
#  Bau einer Hälfte
# ------------------------------------------------------------------------------------------------------------------

static func _build_half(split: Vector3, end: Vector3, w: float, look: String, colors: Array, _sign_text: String,
		index: int, span: float, rise := 0.0, below := -1.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "BridgeHalf_%d" % index
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	var dir := end - split
	var walk := dir.length()   # Schott -> Fassade (mit Steigung)
	var z := dir.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	body.transform = Transform3D(Basis(x, y, z), split)
	var accent: Color = colors[0]
	var accent2: Color = colors[1]
	if below < 0.0:
		below = truss_depth(span)
	body.set_meta("bridge", {"width": w, "style": look, "accent": accent, "accent2": accent2, "walk": walk,
		"below": below + (DECK_T if below > 0.0 else 0.0), "stays": rise})
	var hw := w / 2.0
	var deck_w := w + KERB * 2.0
	var style_id := 0.0
	if look == STYLE_NEON:
		style_id = 1.0
	elif look == STYLE_CATWALK:
		style_id = 2.0

	# Deck: Optik bis zur Fassade, Kollision END_TUCK hinein
	var deck := MeshInstance3D.new()
	deck.name = "Deck"
	var box := BoxMesh.new()
	box.size = Vector3(deck_w, DECK_T, walk)
	deck.mesh = box
	deck.material_override = _material(0)
	deck.position = Vector3(0.0, -DECK_T / 2.0, walk / 2.0)
	deck.set_instance_shader_parameter("deck_info", Vector4(deck_w, DECK_T, walk, style_id))
	deck.set_instance_shader_parameter("deck_extra", Vector4(w, RIB_SPACING if look == STYLE_GLASS else POST_SPACING * 2.0,
		1.0, 0.0))
	_paint(deck, accent, accent2)
	deck.set_meta("keep_visible", true)
	body.add_child(deck)
	var shape := CollisionShape3D.new()
	shape.name = "DeckShape"
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(deck_w, DECK_T, walk + END_TUCK + SPLIT_OVERLAP)
	shape.shape = deck_box
	shape.position = Vector3(0.0, -DECK_T / 2.0, (walk + END_TUCK - SPLIT_OVERLAP) / 2.0)
	body.add_child(shape)

	# Borde/Brüstung: Figuren halten, Kugeln und Blick nicht
	var rail := StaticBody3D.new()
	rail.name = "Railing"
	rail.collision_layer = Config.LAYER_RAILING
	rail.collision_mask = 0
	for side: float in [-1.0, 1.0]:
		var rs := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		rb.size = Vector3(0.12, Config.RAIL_HEIGHT, walk)
		rs.shape = rb
		rs.position = Vector3(side * (hw + 0.06), Config.RAIL_HEIGHT / 2.0, walk / 2.0)
		rail.add_child(rs)
	body.add_child(rail)

	# Rahmen
	var parts := _Parts.new()
	match look:
		STYLE_NEON:
			_frame_neon(parts, w, walk, accent, accent2, false)
		STYLE_CATWALK:
			_frame_neon(parts, w, walk, accent, accent2, true)
		_:
			_frame_glass(parts, w, walk, accent)
	if span >= BEACON_SPAN:
		# Blinkfeuer auf beiden Ecken des Kragens, auf Hälfte 0 zusätzlich auf dem Schottsturz (die Mitte über der Straße)
		var red := Color(1.0, 0.08, 0.04)
		var gate := TUBE_HEIGHT if look == STYLE_GLASS else GATE_HEIGHT
		for side: float in [-1.0, 1.0]:
			parts.box(Vector3(side * (hw + 0.15), gate + 0.3 + BEACON_SIZE * 0.5, walk - COLLAR * 0.5),
				Vector3.ONE * BEACON_SIZE, red, BEACON_GLOW, 2.0)
			if index == 0:
				parts.box(Vector3(side * (hw + 0.12), gate + 0.24 + BEACON_SIZE * 0.5, SPLIT_FRAME * 0.5),
					Vector3.ONE * BEACON_SIZE, red, BEACON_GLOW, 2.0)
	# Tragwerk langer Brücken: im selben Rahmen-Mesh (keine neue Oberfläche)
	if below > 0.0:
		_truss(parts, hw, walk, below, look, accent, accent2, index)
	if rise > 0.0:
		_stays(parts, hw, walk, rise, look, accent)
	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	frame.mesh = parts.to_mesh(_material(1))
	_detail(frame)
	body.add_child(frame)

	# Glas
	var glass := _glass_mesh(look, w, walk)
	if glass != null:
		var gi := MeshInstance3D.new()
		gi.name = "Glass"
		gi.mesh = glass
		gi.material_override = _material(2)
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.set_instance_shader_parameter("accent", accent)
		_detail(gi)
		body.add_child(gi)

	# KEINE Leuchtschrift (Nutzer 2026-10-20: „Nimm die Benamungen raus wie Skylink oder Metro“) – _sign_text bleibt nur
	# als Parameter, damit Daten und Aufrufer unverändert bleiben.
	return body


## Rahmen der Glasröhre: Borde mit Leuchtkante, leuchtender Handlauf, Rippenbögen (heller Stahl, Innenkanten und Scheitel
## leuchten – von oben eine Leiter aus Lichtstrichen), zwei Traufkanten längs auf den Rippenköpfen (von oben der Umriss
## der Röhre), Dachfirst, Fassadenkragen mit Portal, Schottrahmen (Warnanstrich, warme Fuge).
static func _frame_glass(p: _Parts, w: float, walk: float, accent: Color) -> void:
	var hw := w / 2.0
	var run := walk - COLLAR   # Rippen und Glas zwischen Schott und Kragen
	_kerbs(p, hw, walk, accent, STEEL)
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * (hw + 0.05), Config.RAIL_HEIGHT, walk / 2.0), Vector3(0.07, 0.07, walk), accent, LINE_GLOW, 0.0)
	# Rippen
	var count := maxi(0, floori((run - SPLIT_FRAME - 0.3) / RIB_SPACING))
	for k in count:
		var rz := SPLIT_FRAME + RIB_SPACING * (float(k) + 0.75)
		if rz > run - 0.3:
			break
		_rib(p, hw, rz, TUBE_HEIGHT, accent, STEEL)
	if run - SPLIT_FRAME > 0.2:
		var zm := (SPLIT_FRAME + run) / 2.0
		var len_z := run - SPLIT_FRAME
		# Traufkanten: je Seite eine Leuchtleiste längs auf den Rippenköpfen
		for side: float in [-1.0, 1.0]:
			p.box(Vector3(side * (hw + 0.08), TUBE_HEIGHT + RIB_W + 0.03, zm), Vector3(0.11, 0.06, len_z), accent, LINE_GLOW,
				4.0)
		# Dachfirst: eine schwächere Leuchtlinie in der Mitte
		p.box(Vector3(0.0, TUBE_HEIGHT + RIB_W + 0.03, zm), Vector3(0.08, 0.05, len_z), accent, LINE_GLOW * 0.7, 0.0)
	# Fassadenkragen
	_collar(p, hw, walk, TUBE_HEIGHT, accent, STEEL)
	# Schott
	_split_frame(p, hw, TUBE_HEIGHT)


## Rahmen des offenen Decks (Neon) bzw. des Stegs (catwalk = true): Borde mit Leuchtkante, Pfosten, zwei Handläufe (Neon: je
## Seite eine Farbe; Steg: Rohr mit Glühbirnen), Mittelholm, Portal am Schott und an der Fassade.
static func _frame_neon(p: _Parts, w: float, walk: float, accent: Color, accent2: Color, catwalk: bool) -> void:
	var hw := w / 2.0
	var steel := RUST if catwalk else STEEL
	var pipe := Color(0.45, 0.43, 0.4)
	var warm := Color(1.0, 0.62, 0.28)
	_kerbs(p, hw, walk, accent2 if not catwalk else warm, steel)
	var run := walk - COLLAR
	var posts := maxi(1, floori((run - SPLIT_FRAME) / POST_SPACING))
	for side: float in [-1.0, 1.0]:
		var x := side * (hw + 0.05)
		for k in posts + 1:
			var pz := SPLIT_FRAME + 0.1 + (run - SPLIT_FRAME - 0.2) * float(k) / float(posts)
			p.box(Vector3(x, Config.RAIL_HEIGHT / 2.0, pz), Vector3(0.06, Config.RAIL_HEIGHT, 0.06), steel, 0.0, 0.0)
		p.box(Vector3(x, 0.55, walk / 2.0), Vector3(0.04, 0.04, walk), steel, 0.0, 0.0)
		if catwalk:
			p.box(Vector3(x, Config.RAIL_HEIGHT, walk / 2.0), Vector3(0.06, 0.06, walk), pipe, 0.0, 0.0)
			var bulbs := maxi(1, floori(walk / RIB_SPACING))
			for k in bulbs:
				var bz := (float(k) + 0.5) * walk / float(bulbs)
				p.box(Vector3(x, Config.RAIL_HEIGHT + 0.08, bz), Vector3(0.09, 0.09, 0.09), warm, LINE_GLOW * 1.3, 0.0)
		else:
			var tube := accent if side < 0.0 else accent2
			p.box(Vector3(x, Config.RAIL_HEIGHT, walk / 2.0), Vector3(0.08, 0.08, walk), tube, LINE_GLOW * 1.15, 0.0)
	var glow := warm if catwalk else accent
	_collar(p, hw, walk, GATE_HEIGHT, glow, steel)
	_split_frame(p, hw, GATE_HEIGHT)
	if not catwalk:
		# Neonbogen über dem Schott: die Leiste unter dem Sturz in der Zweitfarbe, sichtbar von oben und von der Straße
		p.box(Vector3(0.0, GATE_HEIGHT + 0.25, SPLIT_FRAME / 2.0), Vector3(w + 0.3, 0.07, SPLIT_FRAME * 0.6), accent2,
			LINE_GLOW, 0.0)


## Borde beider Seiten: Stahlblech, obenauf eine schmale LEUCHTKANTE (EDGE_W, EDGE_GLOW unter der Glow-Schwelle, Muster 4) –
## von oben die zwei hellen Linien, an denen man jede Brücke erkennt (wie die Schnittkante des Tunnels).
static func _kerbs(p: _Parts, hw: float, walk: float, glow: Color, steel: Color) -> void:
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * (hw + KERB / 2.0), 0.08, walk / 2.0), Vector3(KERB, 0.16, walk), steel, 0.0, 0.0)
		p.box(Vector3(side * (hw + KERB / 2.0), 0.175, walk / 2.0), Vector3(EDGE_W, 0.03, walk), glow, EDGE_GLOW, 4.0)


## Ein Rippenbogen bei lokal z = rz: zwei Pfosten und Sturz aus hellem Stahl, an den Innenkanten Leuchtleisten, oben auf dem
## Sturz ein Leuchtstrich quer (von oben die Sprossen der Röhre).
static func _rib(p: _Parts, hw: float, rz: float, height: float, glow: Color, steel: Color) -> void:
	var x := hw + 0.08
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * x, height / 2.0, rz), Vector3(RIB_W, height, RIB_W), steel, 0.0, 0.0)
		# Innenkanten schwächer als der Strich obenauf: aus der Nähe standen die Rippen sonst als grüne Rahmen im Bild
		p.box(Vector3(side * (x - RIB_W / 2.0 - 0.02), height / 2.0 + 0.05, rz), Vector3(0.04, height - 0.3, 0.07), glow,
			LINE_GLOW * 0.6, 0.0)
	p.box(Vector3(0.0, height + RIB_W / 2.0, rz), Vector3(x * 2.0 + RIB_W, RIB_W, RIB_W), steel, 0.0, 0.0)
	p.box(Vector3(0.0, height - 0.02, rz), Vector3(x * 2.0 - RIB_W, 0.04, 0.07), glow, LINE_GLOW * 0.6, 0.0)
	p.box(Vector3(0.0, height + RIB_W + 0.015, rz), Vector3(x * 2.0, 0.03, 0.08), glow, LINE_GLOW, 0.0)


## Fassadenkragen: kräftiges Portal am Hausende (lokal z walk - COLLAR .. walk), innen ein leuchtender Rahmen, oben auf dem
## Sturz eine Leuchtkante zur Brücke hin (von oben ein heller Querstrich an der Fassade).
static func _collar(p: _Parts, hw: float, walk: float, height: float, glow: Color, steel: Color) -> void:
	var zc := walk - COLLAR / 2.0
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * (hw + 0.17), (height + 0.2) / 2.0, zc), Vector3(0.26, height + 0.2, COLLAR), steel, 0.0, 0.0)
		p.box(Vector3(side * (hw + 0.03), height / 2.0, walk - COLLAR + 0.04), Vector3(0.07, height, 0.08), glow,
			LINE_GLOW, 0.0)
	p.box(Vector3(0.0, height + 0.15, zc), Vector3(hw * 2.0 + 0.6, 0.3, COLLAR), steel, 0.0, 0.0)
	p.box(Vector3(0.0, height - 0.035, walk - COLLAR + 0.04), Vector3(hw * 2.0, 0.07, 0.08), glow, LINE_GLOW, 0.0)
	p.box(Vector3(0.0, height + 0.315, walk - COLLAR + 0.06), Vector3(hw * 2.0 + 0.6, 0.03, 0.1), glow, LINE_GLOW, 4.0)


## Schottrahmen am Teilungspunkt (lokal z 0 .. SPLIT_FRAME): Pfosten und Sturz mit Warnanstrich, innen und unter dem Sturz
## eine warme Leuchtfuge.
static func _split_frame(p: _Parts, hw: float, height: float) -> void:
	var zc := SPLIT_FRAME / 2.0
	var seam := Color(1.0, 0.75, 0.3)
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * (hw + 0.12), (height + 0.1) / 2.0, zc), Vector3(0.2, height + 0.1, SPLIT_FRAME), Color(0.1, 0.1, 0.1),
			0.0, 1.0)
		p.box(Vector3(side * (hw + 0.01), height / 2.0, zc), Vector3(0.05, height, SPLIT_FRAME * 0.6), seam, LINE_GLOW, 0.0)
	p.box(Vector3(0.0, height + 0.12, zc), Vector3(hw * 2.0 + 0.44, 0.24, SPLIT_FRAME), Color(0.1, 0.1, 0.1), 0.0, 1.0)
	p.box(Vector3(0.0, height - 0.025, zc), Vector3(hw * 2.0, 0.05, SPLIT_FRAME * 0.6), seam, LINE_GLOW, 0.0)


## FACHWERK unter dem Deck einer langen Hälfte (lokal: z 0 = Schott = Brückenmitte, walk = Fassade; Deck von y -DECK_T bis
## 0). Fischbauch: in der Mitte d_mid tief, an der Fassade TRUSS_END_SHARE davon – dort sitzt eine Auflagerkonsole an der
## Wand. Je Seite Ober- und Untergurt, ein Pfosten je Feld, Streben oben an der Fassadenseite eines Felds schräg hinab zur
## Mitte (die Gegenhälfte spiegelt sie, in der Mitte steht ein V), unten Querriegel. Heller, leicht selbstleuchtender Stahl
## (Steg: Rost); außen am Untergurt eine ruhige Leuchtlinie in der Akzentfarbe mit Lichtknoten an jedem Pfosten – bei Nacht
## ein heller Bogen aus Lichtperlen über der Straße. Unter der Mitte ein rotes Blinklicht (nur Hälfte 0, sonst stünden zwei
## aufeinander). Der erste Pfosten steht SPLIT_FRAME/2 neben dem Schott: mit
## dem der Gegenhälfte ein Doppelpfosten, keine deckungsgleichen Flächen.
static func _truss(p: _Parts, hw: float, walk: float, d_mid: float, look: String, accent: Color, accent2: Color,
		index: int) -> void:
	var steel := RUST if look == STYLE_CATWALK else STEEL
	var glow := Color(1.0, 0.62, 0.28) if look == STYLE_CATWALK else (accent2 if look == STYLE_NEON else accent)
	var xs := hw + KERB * 0.5
	var top_y := -DECK_T
	var d_end := maxf(d_mid * TRUSS_END_SHARE, 0.4)
	var run := maxf(walk - 0.05, 0.5)   # bis an die Fassade
	var n := maxi(2, roundi(run / TRUSS_PANEL))
	var zs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	for i in n + 1:
		var zi := run * float(i) / float(n)
		if i == 0:
			zi = SPLIT_FRAME * 0.5
		var f := zi / maxf(walk, 0.1)
		zs.append(zi)
		ys.append(top_y - (d_end + (d_mid - d_end) * (1.0 - f * f)))
	for side: float in [-1.0, 1.0]:
		var x := side * xs
		var out := Vector3(side * 0.1, -0.03, 0.0)   # Leuchtlinie außen am Untergurt (zur Kamera hin sichtbar)
		# Obergurt unter der Deckkante
		p.box(Vector3(x, top_y - 0.06, run / 2.0), Vector3(0.14, 0.12, run), steel, 0.0, 0.0)
		for i in n:
			var a := Vector3(x, ys[i], 0.0 if i == 0 else zs[i])
			var b := Vector3(x, ys[i + 1], zs[i + 1])
			# Untergurt (das erste Stück ab dem Schott) und außen darunter die Leuchtlinie
			p.beam(a, b, Vector2(0.16, 0.16), steel, 0.0, 0.0)
			p.beam(a + out, b + out, Vector2(0.09, 0.09), glow, LINE_GLOW, 0.0)
			# Strebe: oben an der Fassadenseite des Felds -> unten an der Mitte-Seite
			p.beam(Vector3(x, top_y - 0.1, zs[i + 1]), Vector3(x, ys[i] + 0.06, zs[i]), Vector2(0.09, 0.09), steel, 0.0, 0.0)
		for i in n + 1:
			p.beam(Vector3(x, top_y - 0.05, zs[i]), Vector3(x, ys[i] + 0.05, zs[i]), Vector2(0.1, 0.1), steel, 0.0, 0.0)
			# Lichtknoten am Fuß jedes Pfostens (klein, unter der Schwelle) – die Perlenkette des Bogens
			if i > 0:
				p.box(Vector3(x, ys[i], zs[i]) + out, Vector3.ONE * 0.11, glow, LINE_GLOW * 1.3, 4.0)
	# Querriegel unten (jedes zweite Feld und am Ende)
	for i in n + 1:
		if i % 2 == 0 or i == n:
			p.beam(Vector3(-xs, ys[i], zs[i]), Vector3(xs, ys[i], zs[i]), Vector2(0.08, 0.08), steel, 0.0, 0.0)
	# Auflagerkonsole an der Fassade, oben und unten eine Leuchtkante zur Brücke hin
	var ze := walk - 0.1
	var dy: float = ys[n]
	p.box(Vector3(0.0, (top_y + dy) / 2.0, ze), Vector3(xs * 2.0 + 0.36, top_y - dy + 0.2, 0.2), steel, 0.0, 0.0)
	p.box(Vector3(0.0, dy - 0.07, ze - 0.11), Vector3(xs * 2.0 + 0.36, 0.07, 0.05), glow, LINE_GLOW, 0.0)
	if index == 0:
		for side: float in [-1.0, 1.0]:
			p.box(Vector3(side * xs, ys[0] - 0.14, 0.0), Vector3.ONE * BEACON_SIZE, Color(1.0, 0.08, 0.04), BEACON_GLOW, 2.0)


## SCHRÄGSEILE einer langen Hälfte: je Seite eine Ankerplatte an der Fassade rise über dem Deck, darunter eine Stahllisene
## vom Kragen hinauf (der Anker hängt sichtbar an der Wand, nicht in der Luft), von dort ein Fächer leuchtender Seile zu
## Auslegern unter der Deckkante alle STAY_STEP – nur so weit, wie ein Seil noch steil genug trägt (rise × STAY_REACH).
## Die Seile laufen außerhalb von Rippen und Kragen (xa).
static func _stays(p: _Parts, hw: float, walk: float, rise: float, look: String, accent: Color) -> void:
	var steel := RUST if look == STYLE_CATWALK else STEEL
	var cable := Color(1.0, 0.7, 0.4) if look == STYLE_CATWALK else accent
	var xa := hw + 0.34
	var top := TUBE_HEIGHT + RIB_W if look == STYLE_GLASS else GATE_HEIGHT + 0.3
	var za := walk - 0.07
	var reach := minf(rise * STAY_REACH, walk - 0.8)
	var arm := xa - hw - KERB + 0.12
	for side: float in [-1.0, 1.0]:
		var x := side * xa
		var l0 := top + 0.1
		var l1 := rise + 0.35
		if l1 > l0:
			p.box(Vector3(x, (l0 + l1) / 2.0, za), Vector3(0.18, l1 - l0, 0.1), steel, 0.0, 0.0)
		p.box(Vector3(x, rise, za - 0.02), Vector3(0.34, 0.5, 0.12), steel, 0.0, 0.0)
		p.box(Vector3(x, rise, za - 0.09), Vector3(0.3, 0.3, 0.03), cable, LINE_GLOW, 4.0)
		for k in 64:
			var zk := walk - COLLAR - STAY_STEP * (float(k) + 0.5)
			if zk < walk - reach or zk < 0.6:
				break
			p.box(Vector3(side * (hw + KERB + arm / 2.0 - 0.06), -0.12, zk), Vector3(arm, 0.1, 0.1), steel, 0.0, 0.0)
			p.beam(Vector3(x, -0.07, zk), Vector3(x, rise - 0.12, za - 0.08), Vector2(0.07, 0.07), cable, CABLE_GLOW, 0.0)


## Holo-Scheiben: Glasröhre = Seiten (Bord bis Bogen) und Dach, Neondeck = niedrige Brüstung, Steg = keine. Bei ALLEN
## Stilen dazu der LICHTHOF: je Seite ein waagrechtes Band unter der Deckkante, HALO_W breit nach außen – COLOR.g 1 (nicht
## r 2: Vertexfarben werden auf 0..1 geklemmt), UV x = Meter längs, y = Abstand von der Bordkante, UV2 = (Länge, HALO_W).
## Additiv: von oben ein weicher Lichtsaum um die Brücke vor der dunklen Straße. null nur bei einer Hälfte unter 0,2 m.
static func _glass_mesh(look: String, w: float, walk: float) -> ArrayMesh:
	var hw := w / 2.0
	var z0 := SPLIT_FRAME
	var z1 := walk - COLLAR
	if walk < 0.2:
		return null
	var s := _Parts.new()
	var xh := hw + KERB
	var yh := -DECK_T - 0.04
	for side: float in [-1.0, 1.0]:
		var xo := side * (xh + HALO_W)
		s.quad([Vector3(side * xh, yh, 0.0), Vector3(side * xh, yh, walk), Vector3(xo, yh, walk), Vector3(xo, yh, 0.0)],
			Vector3.UP, [Vector2(0.0, 0.0), Vector2(walk, 0.0), Vector2(walk, HALO_W), Vector2(0.0, HALO_W)],
			Color(0.0, 1.0, 0.0), Vector2(walk, HALO_W))
	if look == STYLE_CATWALK or z1 - z0 < 0.2:
		return s.to_mesh(null)
	var y0 := 0.17
	var y1 := TUBE_HEIGHT if look == STYLE_GLASS else Config.RAIL_HEIGHT - 0.04
	var x := hw + (0.06 if look == STYLE_GLASS else 0.03)
	for side: float in [-1.0, 1.0]:
		s.quad([Vector3(side * x, y0, z0), Vector3(side * x, y0, z1), Vector3(side * x, y1, z1), Vector3(side * x, y1, z0)],
			Vector3(side, 0.0, 0.0), [Vector2(z0, 0.0), Vector2(z1, 0.0), Vector2(z1, y1 - y0), Vector2(z0, y1 - y0)],
			Color(0.0, 0.0, 0.0), Vector2(0.0, y1 - y0))
	if look == STYLE_GLASS:
		s.quad([Vector3(-x, y1, z0), Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(-x, y1, z1)], Vector3.UP,
			[Vector2(z0, -x), Vector2(z0, x), Vector2(z1, x), Vector2(z1, -x)], Color(1.0, 0.0, 0.0), Vector2.ZERO)
	return s.to_mesh(null)


## Endgeländer am Stummel (drop_half mit end_rail – die Gegenhälfte ist abgestürzt): Warnbalken quer über das Deck direkt hinter dem Schott, rote
## Leuchtleiste, Blinkfeuer auf den Pfosten, Kollision auf LAYER_RAILING. Deferred eingehängt – drop_half kann aus einem
## Physik-Rückruf kommen (building_removed während einer Explosion).
static func _add_end_rail(half: StaticBody3D) -> void:
	if half.has_node("EndRail") or half.has_meta("end_rail"):
		return
	half.set_meta("end_rail", true)
	var info: Dictionary = half.get_meta("bridge", {})
	var w := float(info.get("width", Config.PASSAGE_BRIDGE_WIDTH))
	var hw := w / 2.0
	var z := SPLIT_FRAME + 0.14
	var red := Color(1.0, 0.1, 0.05)
	var p := _Parts.new()
	for side: float in [-1.0, 1.0]:
		p.box(Vector3(side * (hw - 0.06), (Config.RAIL_HEIGHT + 0.1) / 2.0, z), Vector3(0.08, Config.RAIL_HEIGHT + 0.1, 0.08),
			Color(0.1, 0.1, 0.1), 0.0, 1.0)
		p.box(Vector3(side * (hw - 0.06), Config.RAIL_HEIGHT + 0.16, z), Vector3.ONE * BEACON_SIZE, red, BEACON_GLOW, 2.0)
	for y: float in [0.55, Config.RAIL_HEIGHT]:
		p.box(Vector3(0.0, y, z), Vector3(w - 0.1, 0.12, 0.05), Color(0.1, 0.1, 0.1), 0.0, 1.0)
	p.box(Vector3(0.0, Config.RAIL_HEIGHT + 0.075, z), Vector3(w - 0.1, 0.03, 0.05), red, EDGE_GLOW, 0.0)
	var mesh := MeshInstance3D.new()
	mesh.name = "EndRail"
	mesh.mesh = p.to_mesh(_material(1))
	_detail(mesh)
	var blocker := StaticBody3D.new()
	blocker.name = "EndRailBody"
	blocker.collision_layer = Config.LAYER_RAILING
	blocker.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + KERB * 2.0, Config.RAIL_HEIGHT, 0.14)
	cs.shape = bs
	cs.position = Vector3(0.0, Config.RAIL_HEIGHT / 2.0, z)
	blocker.add_child(cs)
	half.add_child.call_deferred(mesh)
	half.add_child.call_deferred(blocker)


# ------------------------------------------------------------------------------------------------------------------
#  Absturz
# ------------------------------------------------------------------------------------------------------------------

## Alle Kollision der Hälfte aus (deferred: wir können mitten in einem Physik-Rückruf stehen).
static func _collision_off(node: Node) -> void:
	if node is CollisionObject3D:
		node.set_deferred("collision_layer", 0)
		node.set_deferred("collision_mask", 0)
	elif node is CollisionShape3D:
		node.set_deferred("disabled", true)
	for child in node.get_children():
		_collision_off(child)


## Bodenhöhe unter p (Strahl auf LAYER_GROUND); ohne Treffer 8 m unter p.
static func _ground_below(body: Node3D, p: Vector3) -> float:
	var world := body.get_world_3d()
	if world == null:
		return p.y - 8.0
	var query := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 400.0, Config.LAYER_GROUND)
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return p.y - 8.0
	return (hit["position"] as Vector3).y


## drop_half, Phase 1: Die Hälfte kippt um das Schott (Ursprung) um bis zu sag, das Hausende sackt ab; das Licht flackert.
static func _sag(body: StaticBody3D, start: Transform3D, sag: float, t: float) -> void:
	if not is_instance_valid(body):
		return
	var e := t * t * (3.0 - 2.0 * t)
	body.global_transform = Transform3D(start.basis * Basis(Vector3.RIGHT, sag * e), start.origin)
	_power(body, 1.0 if fmod(t * 9.0, 1.0) < 0.6 else 0.25)


## Phase 3: Wrack ausblenden.
static func _fade(body: StaticBody3D, t: float) -> void:
	if not is_instance_valid(body):
		return
	_set_transparency(body, t)


static func _set_transparency(node: Node, t: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).transparency = t
	for child in node.get_children():
		_set_transparency(child, t)


## Strom der Leuchtteile (Instanz-Uniform power in beiden Brücken-Shadern); das Schild geht mit aus.
static func _power(body: Node, p: float) -> void:
	for child in body.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).set_instance_shader_parameter("power", p)
		elif child is Label3D:
			(child as Label3D).visible = p > 0.5


# ------------------------------------------------------------------------------------------------------------------
#  Material, Farben, Sichtweite
# ------------------------------------------------------------------------------------------------------------------

## 0 Deck, 1 Rahmen, 2 Glas – je eines für die ganze Stadt, nie verändert. Leuchtstärken aus „RUHIGE BRÜCKEN“ (Kopf).
static func _material(kind: int) -> ShaderMaterial:
	match kind:
		0:
			if _deck_material == null:
				_deck_material = _bridge_material(0)
			return _deck_material
		1:
			if _frame_material == null:
				_frame_material = _bridge_material(1)
			return _frame_material
	if _glass_material == null:
		_glass_material = ShaderMaterial.new()
		_glass_material.shader = GLASS_SHADER
		_glass_material.set_shader_parameter("glass_glow", GLASS_GLOW)
		_glass_material.set_shader_parameter("grime_amount", Config.BRIDGE_GRIME)   # Verfall (2026-11-30)
		_glass_material.set_shader_parameter("halo_glow", HALO_GLOW)
	return _glass_material


## Deck- (mode 0) bzw. Rahmenmaterial (mode 1) von skybridge.gdshader mit den Leuchtstärken von oben.
static func _bridge_material(mode: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BRIDGE_SHADER
	mat.set_shader_parameter("mode", mode)
	mat.set_shader_parameter("edge_glow", EDGE_GLOW)
	mat.set_shader_parameter("line_glow", LINE_GLOW)
	mat.set_shader_parameter("paint_glow", PAINT_GLOW)
	mat.set_shader_parameter("deck_light", DECK_LIGHT)
	mat.set_shader_parameter("pool_light", POOL_LIGHT)
	mat.set_shader_parameter("steel_self", STEEL_SELF)
	mat.set_shader_parameter("grime_amount", Config.BRIDGE_GRIME)   # Verfall (Config, 2026-11-30)
	return mat


## Leuchtfarben [Akzent, Zweitfarbe] je Lage gewürfelt (LOOK_SALT, Seed aus der Brückenmitte – gleiche Brücke, gleiche Farbe).
static func _colors(look: String, a: Vector3, b: Vector3) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi((a.x + b.x) * 5.0), LOOK_SALT, roundi((a.z + b.z) * 5.0))) ^ Config.CITY_SEED
	var neon: Array = Config.NEON_COLORS
	match look:
		STYLE_NEON:
			var first: Color = neon[0]
			var second: Color = neon[1]
			if rng.randf() < 0.5:
				return [second, first]
			return [first, second]
		STYLE_CATWALK:
			return [neon[2], Color(1.0, 0.8, 0.55)]
	var pick: Array = [neon[0], neon[0], neon[3], neon[4]]
	return [pick[rng.randi_range(0, pick.size() - 1)], Color(0.85, 0.95, 1.0)]


static func _paint(mi: MeshInstance3D, accent: Color, accent2: Color) -> void:
	mi.set_instance_shader_parameter("accent", accent)
	mi.set_instance_shader_parameter("accent2", accent2)


## Kleinteile: Sichtweite DETAIL_RANGE_MEDIUM, keine GI (dünne Leuchtleisten sollen kein SDFGI-Licht streuen).
static func _detail(mi: GeometryInstance3D) -> void:
	mi.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	mi.visibility_range_end_margin = 4.0
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.set_meta("keep_visible", true)


## Sammelt achsparallele Quader und Vierecke einer Oberfläche: Position, Normale, UV (Meter), UV2 (Leuchtstärke, Muster),
## Farbe. Wicklung wie underground_kit._Surf (Vorderseite im Uhrzeigersinn).
class _Parts:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uvs2 := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## Viereck a-b-c-d mit Normale n, UV je Ecke, Farbe und UV2 (für alle Ecken gleich).
	func quad(corners: Array, n: Vector3, quad_uvs: Array, col: Color, uv2: Vector2) -> void:
		var base := verts.size()
		for i in 4:
			verts.append(corners[i])
			normals.append(n)
			uvs.append(quad_uvs[i])
			uvs2.append(uv2)
			colors.append(col)
		var a: Vector3 = corners[0]
		var b: Vector3 = corners[1]
		var c: Vector3 = corners[2]
		if (b - a).cross(c - a).dot(n) > 0.0:
			indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		else:
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	## Achsparalleler Quader (Mitte, Kantenlängen); energy > 0 = Leuchtteil, flag = Muster (Kopf von skybridge.gdshader).
	func box(center: Vector3, size: Vector3, col: Color, energy: float, flag: float) -> void:
		var h := size / 2.0
		for axis in 3:
			for sign_v: float in [1.0, -1.0]:
				var n := Vector3.ZERO
				n[axis] = sign_v
				var u := Vector3.ZERO
				var v := Vector3.ZERO
				u[(axis + 1) % 3] = 1.0
				v[(axis + 2) % 3] = 1.0
				var c := center + n * h[axis]
				var hu: float = h[(axis + 1) % 3]
				var hv: float = h[(axis + 2) % 3]
				var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
				var face_uvs: Array = []
				for corner: Vector3 in corners:
					face_uvs.append(Vector2(corner[(axis + 1) % 3], corner[(axis + 2) % 3]))
				quad(corners, n, face_uvs, col, Vector2(energy, flag))

	## Gedrehter Quader von a nach b (Mitten der Stirnflächen), Querschnitt size (x quer, y „hoch“ = up_hint senkrecht zur
	## Achse gestellt): Streben, Gurte, Seile. energy/flag wie box; UV je Fläche in Metern des Quaders.
	func beam(a: Vector3, b: Vector3, size: Vector2, col: Color, energy: float, flag: float, up_hint := Vector3.UP) -> void:
		var d := b - a
		var length := d.length()
		if length < 0.001:
			return
		var z := d / length
		var up := up_hint.normalized()
		if absf(up.dot(z)) > 0.95:
			up = Vector3.RIGHT if absf(z.x) < 0.9 else Vector3.BACK
		var x := up.cross(z).normalized()
		var y := z.cross(x)
		var basis := Basis(x, y, z)
		var center := (a + b) / 2.0
		var h := Vector3(size.x / 2.0, size.y / 2.0, length / 2.0)
		for axis in 3:
			for sign_v: float in [1.0, -1.0]:
				var n := Vector3.ZERO
				n[axis] = sign_v
				var u := Vector3.ZERO
				var v := Vector3.ZERO
				u[(axis + 1) % 3] = 1.0
				v[(axis + 2) % 3] = 1.0
				var c := n * h[axis]
				var hu: float = h[(axis + 1) % 3]
				var hv: float = h[(axis + 2) % 3]
				var corners := [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
				var world: Array = []
				var face_uvs: Array = []
				for corner: Vector3 in corners:
					world.append(center + basis * corner)
					face_uvs.append(Vector2(corner[(axis + 1) % 3], corner[(axis + 2) % 3]))
				quad(world, (basis * n).normalized(), face_uvs, col, Vector2(energy, flag))

	## Als ArrayMesh (eine Oberfläche, material darf null sein = material_override am Knoten).
	func to_mesh(material: Material) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if verts.is_empty():
			return mesh
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uvs2
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if material != null:
			mesh.surface_set_material(0, material)
		return mesh
