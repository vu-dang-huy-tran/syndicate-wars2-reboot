extends Control
## minimap.gd – Minikarte oben rechts: die ganze Stadt als Raute, so gedreht wie die Kamera schaut (oben auf der Karte
## = oben im Bild). Dreht der Spieler die Kamera mit Q/E, dreht die Karte mit – sonst zeigte sie nach zwei
## Tastendrücken in eine ganz andere Richtung als das Bild, und man verliert die Orientierung. Viertel sind eingefärbt, Wahrzeichen heller hervorgehoben und mit Kürzel beschriftet, Zentralen
## der Fraktionen tragen einen farbigen Punkt. Live dazu: die Agenten (Nummern), der aktuelle Bildausschnitt der
## Kamera und – im Kampf – wer gerade auf den Trupp schießt. Linksklick auf die Karte setzt die Kamera dorthin.
## Die Stadtbevölkerung steht als winziger Punkt auf der Karte: grau, solange niemand sie erfasst hat,
## sonst in ihrer Fraktionsfarbe (dieselbe Regel wie die Kästen im Kampfmodus, combat_mode.gd).
## Flugwagen und ihre Landebuchten (sky_cars.gd) stehen als Punkte und Rauten in Config.SKY_SIGNATURE darauf.
## Militärspinnen (spiders.gd) sind die größte Marke: grüne Scheibe mit acht Beinstrahlen, im Gefecht mit hellem Kern.
## Darunter steht das Viertel, über dem die Kamera gerade steht.
## Die Karte selbst wird einmal als kleines Bild berechnet; pro Frame kommen nur die beweglichen Marken dazu.

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const Chrome = preload("res://scripts/ui/sw_chrome.gd")
## Freie Karte (city.base = "freeform"): Flächen aus dem GroundIndex, Häuser aus den Gebäudeeinträgen (_render_freeform)
const FreeformRuntime = preload("res://scripts/world/freeform/freeform_runtime.gd")
## SPIELERFRAKTION (Kirche/Unguided): Verbündete stehen wie das Gefolge grün auf der Karte und blinken nur als Angreifer, wenn sie
## wirklich auf den Trupp schießen (TargetInfo.player_ally – eine Regel für Tafel, Kampfmodus und Karte); die Zentrale der
## eigenen Seite trägt einen grünen Ring. Als EuroCorp greift nichts davon.
const TargetInfo = preload("res://scripts/ui/target_info.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
## CYBER LABS (Nutzer 2026-10-12: Zusatzteile gibt es nur in einem CYBER-LAB-Gebäude der Stadt): welche Häuser Labore sind
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
## PFANDHÄUSER (Nutzer 2026-10-13: „dort kann ich Waffen aus meinem Inventar verkaufen“): welche Häuser Pfandhäuser sind
const Pawnshops = preload("res://scripts/world/pawnshops.gd")
const Armouries = preload("res://scripts/world/armouries.gd")
var _armouries: Array[Vector3] = []
const PlayerHq = preload("res://scripts/world/player_hq.gd")   # eigenes HQ: goldenes Quadrat mit Rand
## STROMAUSFALL (Nutzer 2026-10-13): Zellen und Häuser ohne Strom liegen dunkel auf der Karte (_draw_power)
const PowerGrid = preload("res://scripts/world/power_grid.gd")
const Terrain = preload("res://scripts/world/terrain.gd")   # Kellereingänge: Straßentür oder Tür unten (_collect_kiosks)
const COL_POWER_OFF := Color(1.0, 0.62, 0.1)     # abgeschaltet (wie die Diode am Kasten)
const COL_POWER_BROKEN := Color(1.0, 0.18, 0.1)  # zerstört
const COL_POWER_SHADE := Color(0.0, 0.0, 0.02, 0.55)

## KANTENLÄNGE DER RAUTE IN BILDPUNKTEN – fest, nicht mit der Stadt wachsend. Vorher stand hier ein Maßstab
## (0,29 Bildpunkte je Meter); als die Stadt auf 990 m Kante wuchs, wurde die Karte 406 Bildpunkte groß und
## nahm ein Viertel des Bildes ein. Der Maßstab ergibt sich jetzt aus dieser Kante (_scale), die Karte bleibt
## bei jeder Stadtgröße gleich groß.
const MAP_SIDE := 208.0
const BAKE_YAW := 45.0              # Winkel, in dem die Karte EINMAL gebacken wird (= Startwinkel der Kamera)
const MARGIN := 10.0
## Die Karte sitzt UNTEN LINKS, nicht mehr oben rechts: Oben liegt die Agentenleiste, und zwei schwere
## Blöcke an derselben Kante drückten das Spielbild in die Mitte. Unten links ist die Ecke, in der man sie
## im Vorbild sucht – und der Blick wandert von der Leiste oben quer über das Bild zur Karte, statt beides
## übereinander zu stapeln.
const PLATE_PAD := 7.0              # Rand der Platte um das Kartenfeld
const LABEL_H := 22.0               # Schild für den Namen des Viertels unter der Karte
const REDRAW_HZ := 20.0             # Bildrate der Karte (die Welt darunter läuft weiter mit 60)
## MITZOOMEN. Zoomt der Spieler heran, vergrößert sich auch die Karte und rückt auf die Stelle, an der die
## Kamera steht. Ganz herausgezoomt bleibt sie die gewohnte Gesamtübersicht (Faktor 1) – dort ist sie das
## Mittel, um sich in der Stadt zu orientieren, und das darf sie nicht verlieren.
## Der Faktor wächst mit dem QUADRAT des Zoomanteils: In der weiten Hälfte des Zoombereichs passiert fast
## nichts, das Vergrößern setzt erst ein, wenn man wirklich an einem Ort arbeitet.
const VIEW_MAX := 3.0               # ganz nah: die Karte zeigt ein Drittel der Stadtkante
const COL_STREET := Color(0.05, 0.04, 0.09)
const COL_FRAME := Color(0.45, 0.3, 0.8)
const COL_VIEW := Color(1.0, 1.0, 1.0, 0.9)
const COL_AGENT := Color(0.3, 0.95, 1.0)
const COL_ATTACKER := Color(1.0, 0.2, 0.2)
const COL_DRONE := Color(0.25, 0.65, 1.0)    # fliegende Streifenwagen
const COL_SPIDER := Color(0.3, 1.0, 0.35)    # Militärspinnen (dieselbe Milizfarbe wie die Kaserne)
const COL_SPIDER_HOT := Color(0.85, 1.0, 0.85)   # ... ihr heller Kern im Gefecht
const SPIDER_ENGAGE := 1                     # spiders.State.ENGAGE – als Zahl wie bei den Drohnen, ohne preload
## Beinstrahlen der Spinnenmarke: Ruhewinkel der acht Beine (0 = vorn, wie spider_model.gd) und Länge in Bildpunkten
const SPIDER_SPOKES := [-0.55, -1.25, -1.95, -2.55, 0.55, 1.25, 1.95, 2.55]
const SPIDER_SPOKE_LEN := 5.5
const COL_SKY := Config.SKY_SIGNATURE         # Flugwagen und ihre Landebuchten (dieselbe Farbe wie in der Stadt)
const COL_SKY_DIM := Color(0.08, 0.5, 0.38)   # belegte Bucht, leerer Flugwagen: da, aber nicht das, was man sucht
const COL_SPOT := Color(1.0, 0.45, 0.15)     # Tatort, an dem die Polizei im Einsatz ist
const COL_PERSON := Color(0.55, 0.58, 0.66)  # Stadtbevölkerung, noch nicht erfasst
const COL_FOLLOWER := Color(0.3, 1.0, 0.55)  # eigene Gefolgsleute
const COL_LAB := Color(0.3, 1.0, 0.7)        # Cyber Lab: das kalte Grün-Cyan seiner Leuchtschrift (building_builder)
const LAB_REFRESH := 2.0                     # Sekunden, bis die Lage der Labore neu gelesen wird (_draw_labs)
const LAB_ARM := 4.0                         # halbe Armlänge des Laborkreuzes in Pixeln (vorher 2,5 beim kleinen Laden)
const LAB_BAR := 0.9                         # halbe Strichstärke des Kreuzes
## Pfandhaus: eine goldene MÜNZE (Scheibe mit dunklem Rand und eingeprägtem Ring) – rund statt Kreuz, Gold statt Grün-Cyan, kleiner
## als das Labor (es gibt mehr davon). Farbe = die Leuchtschrift "PAWNSHOP" (building_types.PAWN_TINT).
const COL_PAWN: Color = Pawnshops.TINT
const PAWN_RADIUS := 2.6
const PAWN_REFRESH := 2.0                    # Sekunden, bis die Lage der Pfandhäuser neu gelesen wird (_draw_pawnshops)
## Fraktionsfarben der Figuren – dieselben Werte wie die Kästen im Kampfmodus.
const ROLE_COLORS := {
	Config.ROLE_POLICE: Color(0.15, 0.6, 1.0), Config.ROLE_PUNK: Color(0.85, 0.3, 1.0),
	Config.ROLE_SOLDIER: Color(0.1, 1.0, 0.3), Config.ROLE_ZEALOT: Color(1.0, 0.82, 0.3),
	Config.ROLE_PRIEST: Color(1.0, 0.82, 0.3), Config.ROLE_RIVAL_AGENT: Color(1.0, 0.35, 0.15),
}
const FACTION_COLORS := {"police": Color(0.25, 0.6, 1.0), "unguided": Color(0.85, 0.3, 1.0), "militia": Color(0.3, 1.0, 0.35),
	"church": Color(1.0, 0.82, 0.3), "syndicate": Color(1.0, 0.4, 0.2)}
const SHORT_NAMES := {"stadium": "ARENA", "park": "PARK", "powerplant": "POWER", "temple": "TEMPLE", "cinema": "FILM",
	"casino": "PAGODA", "holo_plaza": "HOLO", "tower": "TOWER", "police_hq": "POLICE", "barracks": "BARRACKS", "hideout": "HIDEOUT"}

## Das Kartenfeld: ein eigener Control, nur damit clip_contents greifen kann. Gezeichnet wird von der
## Minikarte (_draw_field) – hier steht wirklich nur der Ausschnitt.
class Field extends Control:
	var map

	func _draw() -> void:
		if map != null:
			map._draw_field(self)


## LEISTUNG (Stufe 1, 2026-10-26): Die Karte steht jetzt in ZWEI Schichten. Das Feld (Field, oben) trägt nur noch, was
## stillsteht – Kartenbild, Rahmen, Kürzel, Zentralen, Tunnel/Brücken, Kellereingänge, Pfandhäuser, Labore – und wird
## nur neu gezeichnet, wenn sich Drehung/Zoom/Ausschnitt oder der Inhalt (Einsturz, Zustand einer Zentrale) ändert.
## Darüber liegt diese bewegliche Schicht mit allen Punkten, neu gezeichnet DYN_HZ-mal je Sekunde nach echter Zeit.
## Gemessen vorher: ~3.100 Zeichenbefehle und −9 ms im Gefecht, wenn die Karte aus war (bei < 20 FPS lief der alte
## 20-Hz-Takt in JEDEM Bild). Die Scheiben, Ringe, Rechtecke und Striche gehen jetzt als EIN Dreiecksbefehl (TriBatch).
class DynField extends Control:
	var map

	func _draw() -> void:
		if map != null:
			map._draw_dynamic(self)


## SAMMELBEFEHL: Scheiben, Ringe, Rechtecke, Striche und konvexe Vielecke als eine Dreiecksliste. Was nacheinander
## hineinkommt, wird auch nacheinander gezeichnet (gleiche Überdeckung wie früher mit Einzelbefehlen); vor jedem Befehl
## anderer Art (Text, Bevölkerungsstriche, Buchten) wird geleert – flush(). Kein Kantenglätten, wie die alten Befehle.
class TriBatch:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func disc(at: Vector2, r: float, color: Color, unit: PackedVector2Array) -> void:
		var base := pts.size()
		var n := unit.size()
		for i in n:
			pts.append(at + unit[i] * r)
			cols.append(color)
		for i in range(1, n - 1):
			idx.append(base)
			idx.append(base + i)
			idx.append(base + i + 1)

	func fan(points: PackedVector2Array, color: Color) -> void:
		var n := points.size()
		if n < 3:
			return
		var base := pts.size()
		pts.append_array(points)
		for i in n:
			cols.append(color)
		for i in range(1, n - 1):
			idx.append(base)
			idx.append(base + i)
			idx.append(base + i + 1)

	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
		var base := pts.size()
		pts.append(a)
		pts.append(b)
		pts.append(c)
		pts.append(d)
		for i in 4:
			cols.append(color)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 3)

	func rect(r: Rect2, color: Color) -> void:
		quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), color)

	## Umriss wie draw_rect(filled = false, width): Strich mittig auf der Kante
	func rect_outline(r: Rect2, color: Color, width: float) -> void:
		var o := r.grow(width * 0.5)
		var i := r.grow(-width * 0.5)
		rect(Rect2(o.position, Vector2(o.size.x, width)), color)
		rect(Rect2(Vector2(o.position.x, i.end.y), Vector2(o.size.x, width)), color)
		rect(Rect2(Vector2(o.position.x, i.position.y), Vector2(width, i.size.y)), color)
		rect(Rect2(Vector2(i.end.x, i.position.y), Vector2(width, i.size.y)), color)

	func line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
		var d := b - a
		var length := d.length()
		if length < 0.0001:
			return
		var n := Vector2(-d.y, d.x) / length * (width * 0.5)
		quad(a + n, b + n, b - n, a - n, color)

	## voller Ring wie draw_arc(at, r, 0, TAU, sides, color, width)
	func ring(at: Vector2, r: float, width: float, color: Color, sides: int) -> void:
		var base := pts.size()
		var r0 := maxf(r - width * 0.5, 0.0)
		var r1 := r + width * 0.5
		for i in sides + 1:
			var a := TAU * float(i) / float(sides)
			var u := Vector2(cos(a), sin(a))
			pts.append(at + u * r0)
			pts.append(at + u * r1)
			cols.append(color)
			cols.append(color)
		for i in sides:
			var k := base + i * 2
			idx.append(k)
			idx.append(k + 1)
			idx.append(k + 3)
			idx.append(k)
			idx.append(k + 3)
			idx.append(k + 2)

	func flush(ci: CanvasItem) -> void:
		if not idx.is_empty():
			RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)
		pts.clear()
		cols.clear()
		idx.clear()


const DYN_HZ := 10.0                 # Takt der beweglichen Schicht (echte Zeit, nicht delta)
var _dyn: DynField                   # bewegliche Schicht über dem Feld
var _tb := TriBatch.new()
var _next_dyn_us := 0
var _static_key := Vector4(INF, INF, INF, INF)   # Drehung, Zoom, Ausschnitt beim letzten Zeichnen der festen Schicht
var mission_location := ""
var _label_key := ""                 # Viertel im Schild (die Platte zeichnet nur bei Wechsel neu)
var _hq_spots: Array = []            # [[Weltpunkt, Fraktion], ...] aller Zentralen – Radar-Schwenk der beweglichen Schicht
var _camera_rig
var drones                           # police_drones.gd (wird nach dem Aufbau gesetzt)
var spiders                          # spiders.gd: Militärspinnen (wird nach dem Aufbau gesetzt), optional
var response                         # police_response.gd (wird nach dem Aufbau gesetzt): Tatorte
var sky = null                       # sky_cars.gd (wird nach dem Aufbau gesetzt): Landebuchten und Flugwagen
var target_info                      # target_info.gd (wird nach dem Aufbau gesetzt): wer ist schon erfasst?
var faction_squads                   # faction_squads.gd (nachgereicht, darf fehlen): Zustand der Zentralen und Radare
## building_interiors.gd (main.gd reicht es direkt nach add_minimap nach): Grundflächen der Häuser und die Zentralen
## (entry.faction) auf der FREIEN Karte. Die Rasterkarte braucht es nicht.
var interiors
var _squad
var _crowd
var _npc_combat
var _texture: ImageTexture
var _extent := 0.0   # halbe Kantenlänge der Raute in Pixeln (= halbe Stadtdiagonale)
var _scale := 0.29   # Bildpunkte je Meter, aus MAP_SIDE und der Stadtgröße (siehe setup)
var _redraw := 0.0   # Restzeit bis zum nächsten Neuzeichnen (REDRAW_HZ)
var _center := Vector2.ZERO   # Mitte des Kartenfeldes, in dessen eigenen Koordinaten
var _field: Control           # beschnittenes Feld, auf dem die Karte liegt
var _view := 1.0              # Vergrößerung der Karte (1 = ganze Stadt)
var _focus := Vector3.ZERO    # Weltpunkt, der in der Mitte des Feldes liegt
## Bevölkerungspunkte (_draw_population): Puffer werden wiederverwendet, Farben je instance_id zwischengespeichert.
const POPULATION_COLOR_SLICE := 64
const DISC_SIDES := 10
const SQRT2 := 1.4142136
static var _DISC_UNIT: PackedVector2Array = _make_disc_unit()
static var _DISC_FINE: PackedVector2Array = _make_disc_unit(24)   # Ersatz für draw_circle (Pfandhaus-Münze, Jobs, HQ-Eigentümer)
var _dot_points := PackedVector2Array()
var _dot_colors := PackedColorArray()
var _dot_colors_by_id := {}
var _color_cursor := 0
## Freie Karte: gebacken aus dem GroundIndex statt aus dem Blockraster (siehe rebake). Zentralen stehen dort nicht in
## Districts.LANDMARKS, sondern in den Gebäudeeinträgen – zwischengespeichert, neu gelesen einmal je Sekunde.
var _freeform := false
var _hq_marks: Array = []          # [[Weltpunkt, Fraktion], ...]
var _hq_refresh := 0.0
var _lab_marks: Array[Vector3] = []   # Weltpunkte der Cyber Labs (_draw_labs)
var _lab_refresh := 0.0
var _pawn_marks: Array[Vector3] = []  # Weltpunkte der Pfandhäuser (_draw_pawnshops)
var _pawn_refresh := 0.0
## TUNNEL UND BRÜCKEN (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2, 2026-10-19): je Annex-Hälfte ein Strich
## (_draw_passages) – Tunnel schwach gestrichelt im warmen Ton des Arbeitslichts, Brücken als dünne helle Linie. Gelesen aus den
## Annexen der Gebäudeeinträge (entry.annexes, Vertrag building_interiors.add_annex), alle PASSAGE_REFRESH Sekunden neu
## (Einsturz, Aufschub der freien Karte); gezeichnet im 20-Hz-Weg der Karte als zwei Sammelbefehle.
const COL_TUNNEL := Color(0.95, 0.72, 0.32, 0.5)
const COL_BRIDGE := Color(0.82, 0.92, 1.0, 0.9)
const PASSAGE_REFRESH := 3.0
const TUNNEL_DASH := 2.0                      # Länge eines Strichs und einer Lücke in Pixeln
var _tunnel_segs := PackedVector3Array()      # Welt-Endpunkte, je zwei ein Strich
var _bridge_segs := PackedVector3Array()
var _passage_refresh := 0.0
## KELLEREINGÄNGE (Etappe 3, 2026-10-19): je Kiosk an der Straße ein kleines grünes Quadrat (_draw_kiosks) im Grün der
## Kellerkacheln – man soll den nächsten Abgang finden. Die Türpunkte kommen vom Register (target_info.passages:
## all_entrances(), sonst usable_entrances()), alle PASSAGE_REFRESH Sekunden neu; gezeichnet im 20-Hz-Weg der Karte.
## Nur Türen auf Straßenhöhe (die EXIT-Türen unten liegen unter dem Kiosk und gehören zum selben Quadrat).
const COL_KIOSK := Color(0.45, 1.0, 0.6)
const KIOSK_HALF := 2.0                       # halbe Kante des Quadrats in Pixeln
const KIOSK_UNDER := 1.5                      # tiefer als das unter dem Gelände = Tür unten (siehe target_info.ENTRANCE_UNDER)
var _kiosk_marks: Array[Vector3] = []
var _kiosk_refresh := 0.0
## Zustand der Zentralen aus faction_squads.hq_marks(), einmal je Sekunde: Fraktion -> {"state", "radar", "pos"}
var _hq_status := {}
var _hq_status_refresh := 0.0
const COL_RADAR := Color(1.0, 1.0, 1.0, 0.8)      # Schwenk eines laufenden Radars
const COL_HACKED := Color(0.35, 0.95, 1.0)        # gehacktes Radar: Ring
const COL_CUT := Color(1.0, 0.25, 0.2)            # gekappter Nachschub / zerstörtes Radar
## Was die Karte zeigt (Welt x/z): die ganze Rasterstadt – auf der freien Karte ihr SPIELFELD (Nutzerwunsch 2026-09-30,
## FreeformRuntime.play_field). Die Raute ist dann das Feld, nicht die leere 990-m-Fläche drumherum: Ein Dorf von
## 250 m füllt die Karte statt als Fleck in der Mitte zu liegen, und nichts zeigt Boden, den man nicht betreten kann.
## Rasterstadt: so groß, wie sie gebaut ist (city_size – eine Mission kann sie kleiner wollen, city_size.gd)
var _city := Rect2(-Config.city_size() / 2.0, -Config.city_size() / 2.0, Config.city_size(), Config.city_size())
var _city_center := Vector3.ZERO   # Mitte von _city (y = 0)
var _half_diag := Config.city_size() * sqrt(2.0) / 2.0   # halbe Diagonale von _city: jede Drehung passt in diesen Kreis


static func _make_disc_unit(sides: int = DISC_SIDES) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in sides:
		var a := TAU * i / sides
		result.append(Vector2(cos(a), sin(a)))
	return result


func _init() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "City map – click: move camera there"


func setup(camera_rig, squad, crowd, npc_combat) -> void:
	_camera_rig = camera_rig
	_squad = squad
	_crowd = crowd
	_npc_combat = npc_combat
	_extent = MAP_SIDE / 2.0
	_scale = _extent * sqrt(2.0) / Config.city_size()
	var play_field := FreeformRuntime.play_field()
	if play_field.has_area():
		# Freie Karte: Maßstab aus der Felddiagonale – das Feld passt in jeder Drehung in die Raute
		_city = play_field
		_city_center = Vector3(play_field.get_center().x, 0.0, play_field.get_center().y)
		_half_diag = play_field.size.length() / 2.0
		_scale = _extent / maxf(_half_diag, 1.0)
	var side := _extent * 2.0
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = MARGIN
	offset_right = MARGIN + side + PLATE_PAD * 2.0
	offset_top = -(side + PLATE_PAD * 2.0 + LABEL_H + MARGIN)
	offset_bottom = -MARGIN
	# Das Kartenfeld ist ein EIGENER Control mit clip_contents: Beim Hineinzoomen ragt die Stadt über seine
	# Kanten hinaus, und nur so bleibt sie in der Platte statt über Rand und Schild zu laufen.
	_center = Vector2(_extent, _extent)   # in den Koordinaten des Feldes, nicht der Platte
	_field = Field.new()
	_field.map = self
	_field.name = "Feld"
	_field.clip_contents = true
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE   # Klicks bearbeitet die Minikarte selbst
	_field.position = Vector2(PLATE_PAD, PLATE_PAD)
	_field.size = Vector2(side, side)
	_field.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_field)
	_dyn = DynField.new()
	_dyn.map = self
	_dyn.name = "Punkte"
	_dyn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dyn.position = Vector2.ZERO
	_dyn.size = Vector2(side, side)
	_dyn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_field.add_child(_dyn)   # Kind des Feldes: dessen clip_contents beschneidet auch die Punkte
	_freeform = FreeformRuntime.ground_index() != null
	if _freeform:
		# Aufgeschoben: Die Grundflächen der Häuser kommen aus interiors, und das reicht main.gd erst direkt NACH
		# setup nach (Signatur von setup bleibt). Der Aufschub läuft noch im selben Bild, vor dem ersten Zeichnen.
		rebake.call_deferred()
	else:
		_texture = ImageTexture.create_from_image(_render_map(int(ceil(side))))


## Kartenbild neu backen (einmal, kein Bild-für-Bild-Weg): nach setup auf der freien Karte und immer dann, wenn sich
## die Stadt geändert hat – der Missionseditor darf es nach Straßen- oder Hausänderungen rufen. Drehung, Zoom und
## der 20-Hz-Weg der beweglichen Marken bleiben unberührt.
func rebake() -> void:
	_freeform = FreeformRuntime.ground_index() != null
	var side := int(ceil(_extent * 2.0))
	if side <= 0:
		return
	var image := _render_map(side)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.set_image(image)
	_hq_refresh = 0.0
	_lab_refresh = 0.0
	_pawn_refresh = 0.0
	_passage_refresh = 0.0
	_kiosk_refresh = 0.0
	_hq_status_refresh = 0.0
	_static_key = Vector4(INF, INF, INF, INF)
	queue_redraw()
	if _field != null:
		_field.queue_redraw()
	if _dyn != null:
		_dyn.queue_redraw()


## Welt (x, z) -> Kartenpunkt, gedreht wie die Kamera: Was im Bild oben ist, ist auch auf der Karte oben.
## Gedreht wird um den Kartenmittelpunkt. Die Stadt ist ein Quadrat, seine Ecken liegen in JEDER Drehung
## innerhalb des Kreises mit Radius _extent (= halbe Stadtdiagonale) – die Karte passt also immer ins Feld,
## egal wie gedreht. Bei BAKE_YAW ergibt das genau die alte Formel (x - z, x + z) * _scale / Wurzel(2).
func to_map(pos: Vector3) -> Vector2:
	return _to_map_at(pos, _yaw())


func to_world(point: Vector2) -> Vector3:
	return _to_world_at(point, _yaw())


func _to_map_at(pos: Vector3, winkel: float) -> Vector2:
	var c := cos(winkel)
	var s := sin(winkel)
	var d := pos - _focus
	return _center + Vector2(d.x * c - d.z * s, d.x * s + d.z * c) * (_scale * _view)


func _to_world_at(point: Vector2, winkel: float) -> Vector3:
	var p := (point - _center) / (_scale * _view)
	var c := cos(winkel)
	var s := sin(winkel)
	return _focus + Vector3(p.x * c + p.y * s, 0.0, -p.x * s + p.y * c)


## Zoomstand der Kamera als Anteil: 0 = ganz weit weg, 1 = ganz nah dran. Die obere Grenze wächst mit der
## Pivothöhe (camera_rig._zoom_max), deshalb wird sie hier genauso gerechnet.
func _zoom_ratio() -> float:
	if _camera_rig == null:
		return 0.0
	# Dieselbe Grenze wie die Kamera selbst (camera_rig.zoom_limit: Pivothöhe UND Spinnen-Zoom, spiders._camera_zoom) –
	# sonst stünde die Karte beim Spinnen-Zoom schon am Anschlag, während die Kamera noch weiter hinausfährt
	var maximum: float = Config.ZOOM_MAX + maxf(_camera_rig.pivot_height, 0.0) * Config.ZOOM_HEIGHT_GAIN
	if _camera_rig.has_method("zoom_limit"):
		maximum = float(_camera_rig.zoom_limit())
	return clampf(1.0 - (_camera_rig.distance - Config.ZOOM_MIN) / maxf(maximum - Config.ZOOM_MIN, 0.01), 0.0, 1.0)


## Vergrößerung und Mittelpunkt der Karte aus dem Zoomstand.
## Der Mittelpunkt folgt der Kamera, wird aber so begrenzt, dass das Feld die Stadt nie verlässt: Die halbe
## Sichtweite der Karte in Metern ist _extent / (_scale * _view), der Umkreis der Stadt FLOOR_SIZE/√2 · … –
## bei Faktor 1 sind beide gleich groß, die Grenze wird damit 0 und die Karte rastet von selbst wieder auf
## die Stadtmitte ein. Es braucht also keine Sonderbehandlung für "ganz herausgezoomt".
func _update_view() -> void:
	if _camera_rig == null:
		return
	var anteil := _zoom_ratio()
	_view = lerpf(1.0, VIEW_MAX, anteil * anteil)
	var sichtbar: float = _extent / maxf(_scale * _view, 0.001)
	var stadt: float = _half_diag
	var grenze: float = maxf(stadt - sichtbar, 0.0)
	var pos: Vector3 = _camera_rig.position
	_focus = _city_center + (Vector3(pos.x, 0.0, pos.z) - _city_center).limit_length(grenze)


## Blickrichtung der Kamera als Kartenwinkel. Der Pivot dreht um Y; bei BAKE_YAW schaut die Kamera nach
## (-X/-Z), und genau in dieser Lage wurde das Kartenbild gebacken.
func _yaw() -> float:
	return deg_to_rad(_camera_rig.rotation_degrees.y if _camera_rig != null else BAKE_YAW)


## Bildpunkt des GEBACKENEN Bildes -> Welt. Eigene Rechnung, weil das Bild EINMAL entsteht und weder Zoom
## noch Kartenmittelpunkt kennen darf: Es liegt in seinen eigenen Koordinaten, Stadtmitte in der Bildmitte,
## Drehung BAKE_YAW. Beim Zeichnen wird es dann als Ganzes gedreht, verschoben und vergrößert.
func _bake_to_world(point: Vector2, mitte: Vector2) -> Vector3:
	var p := (point - mitte) / _scale
	var c := cos(deg_to_rad(BAKE_YAW))
	var s := sin(deg_to_rad(BAKE_YAW))
	return _city_center + Vector3(p.x * c + p.y * s, 0.0, -p.x * s + p.y * c)


## Statische Karte: je Pixel Viertel-Farbe (Block) oder Straße; Wahrzeichen-Plätze heller.
func _render_map(side: int) -> Image:
	if _freeform:
		return _render_freeform(side)
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var mitte := Vector2(side, side) * 0.5
	var half_city := Config.city_size() / 2.0
	var half_walk := Config.SIDEWALK_SIZE / 2.0
	for py in side:
		for px in side:
			var world := _bake_to_world(Vector2(px + 0.5, py + 0.5), mitte)
			if absf(world.x) > half_city or absf(world.z) > half_city:
				continue  # außerhalb der Stadt: durchsichtig
			var gx := roundi(world.x / Config.BLOCK_SPACING)
			var gz := roundi(world.z / Config.BLOCK_SPACING)
			var district: Dictionary = Districts.info(Districts.of_block(gx, gz))
			var base: Color = district["map_color"]
			var landmark := Districts.landmark_at(gx, gz)
			var color := COL_STREET
			if not landmark.is_empty():
				var c := Districts.landmark_center(landmark)
				var slab := Districts.landmark_slab(landmark) / 2.0
				if absf(world.x - c.x) < slab and absf(world.z - c.z) < slab:
					color = base.lightened(0.25)
			elif absf(world.x - gx * Config.BLOCK_SPACING) < half_walk and absf(world.z - gz * Config.BLOCK_SPACING) < half_walk:
				color = base.darkened(0.55)
			elif StreetLayout.covered(world):
				color = base.darkened(0.45)   # im Straßen-Editor geschlossene Straße: Gehweg
			color.a = 0.92
			image.set_pixel(px, py, color)
	return image


## STATISCHE KARTE DER FREIEN STADT. Es gibt kein Blockraster: Was Fahrbahn, Gehweg, Pflaster oder freier Boden ist,
## weiß das 0,5-m-Klassenraster (GroundIndex). Daraus EINMAL ein achsparalleles Raster in etwa Kartenpixelgröße
## (GroundIndex.downsample, 4-fach überabgetastet – eine 6-m-Straße bleibt so bei 6,7 m je Kartenpixel sichtbar), das
## gedrehte Kartenbild liest dann je Pixel nur noch eine Zelle. Farben wie im Raster: Fahrbahn fast schwarz, Gehweg
## und Pflaster in der gedunkelten Viertelfarbe, freier Boden dazwischen, Häuser heller (_paint_houses).
## Annahme zum Raster: Zeile = z, Spalte = x, beide von -half bis +half. Liefert downsample etwas anderes (oder fehlt
## es), fragt die Karte class_at je Pixel – langsamer, aber richtig.
func _render_freeform(side: int) -> Image:
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var ground = FreeformRuntime.ground_index()
	if ground == null:
		return image
	var mitte := Vector2(side, side) * 0.5
	# Quadratisches Raster um die Mitte des Spielfelds (ohne Feld: die ganze Karte um den Ursprung)
	var half_city := maxf(_city.size.x, _city.size.y) / 2.0
	var cx0 := _city_center.x
	var cz0 := _city_center.z
	var cells := maxi(16, int(ceil(half_city * 2.0 * _scale)))
	var classes := PackedByteArray()
	if ground.has_method("downsample"):
		classes = ground.downsample(cells, half_city, 4, Vector2(cx0, cz0))
	var raster := classes.size() == cells * cells
	var cell_size := half_city * 2.0 / float(cells)
	var half_x := _city.size.x / 2.0
	var half_z := _city.size.y / 2.0
	var bases := {}   # Viertel -> Kartenfarbe (einmal je Viertel aus Districts.info)
	for py in side:
		for px in side:
			var world := _bake_to_world(Vector2(px + 0.5, py + 0.5), mitte)
			if absf(world.x - cx0) > half_x or absf(world.z - cz0) > half_z:
				continue  # außerhalb der Stadt bzw. des Spielfelds: durchsichtig
			var kind: int
			if raster:
				var cx := clampi(int((world.x - cx0 + half_city) / cell_size), 0, cells - 1)
				var cz := clampi(int((world.z - cz0 + half_city) / cell_size), 0, cells - 1)
				kind = classes[cz * cells + cx] & ~FreeformRuntime.CLASS_MIXED
			else:
				kind = int(ground.class_at(world.x, world.z)) & ~FreeformRuntime.CLASS_MIXED
			var color := COL_STREET
			if kind != FreeformRuntime.CLASS_ROAD and kind != FreeformRuntime.CLASS_JUNCTION \
					and kind != FreeformRuntime.CLASS_CROSSWALK:
				var key := Districts.at_position(world)
				if not bases.has(key):
					bases[key] = Districts.info(key)["map_color"]
				var base: Color = bases[key]
				if kind == FreeformRuntime.CLASS_SIDEWALK or kind == FreeformRuntime.CLASS_PAVED \
						or kind == FreeformRuntime.CLASS_PAD:
					color = base.darkened(0.55)
				else:
					color = COL_STREET.lerp(base.darkened(0.55), 0.3)   # freier Boden: da, aber kein Weg
			color.a = 0.92
			image.set_pixel(px, py, color)
	_paint_houses(image, mitte)
	return image


## Grundflächen der Häuser (interiors.entries, achsparallel wie alle Häuser dieser Stufe) ins gebackene Bild. Je Haus
## nur das Pixelrechteck um seine vier gedrehten Ecken, kein Durchlauf über die ganze Karte; ein Haus kleiner als ein
## Pixel bekommt wenigstens seinen Mittelpunkt.
func _paint_houses(image: Image, mitte: Vector2) -> void:
	if interiors == null or not ("entries" in interiors):
		return
	var c := cos(deg_to_rad(BAKE_YAW))
	var s := sin(deg_to_rad(BAKE_YAW))
	var side := image.get_width()
	var ox := _city_center.x   # das Bild ist um die Mitte des Spielfelds gebacken (_bake_to_world)
	var oz := _city_center.z
	for entry in interiors.entries:
		if entry.body == null or not is_instance_valid(entry.body):
			continue
		var center: Vector3 = entry.body.global_position
		if not _city.has_point(Vector2(center.x, center.z)):
			continue
		var half := Vector2(entry.size.x, entry.size.z) * 0.5
		var color: Color = (Districts.info(Districts.at_position(center))["map_color"] as Color).darkened(0.2)
		color.a = 0.95
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
			var wx := center.x + corner.x - ox
			var wz := center.z + corner.y - oz
			# Umkehrung von _bake_to_world: Welt -> Bildpunkt (Drehung um BAKE_YAW zurück)
			var at := mitte + Vector2(wx * c - wz * s, wx * s + wz * c) * _scale
			low = low.min(at)
			high = high.max(at)
		var painted := false
		for py in range(maxi(floori(low.y), 0), mini(ceili(high.y), side)):
			for px in range(maxi(floori(low.x), 0), mini(ceili(high.x), side)):
				var world := _bake_to_world(Vector2(px + 0.5, py + 0.5), mitte)
				if absf(world.x - center.x) <= half.x and absf(world.z - center.z) <= half.y:
					image.set_pixel(px, py, color)
					painted = true
		if not painted:
			var dx := center.x - ox
			var dz := center.z - oz
			var dot := mitte + Vector2(dx * c - dz * s, dx * s + dz * c) * _scale
			if dot.x >= 0.0 and dot.y >= 0.0 and dot.x < side and dot.y < side:
				image.set_pixel(int(dot.x), int(dot.y), color)


## Zentralen der freien Karte: Gebäudeeinträge mit Fraktion (faction_squads setzt sie per set_ownership, sobald die
## Zentralen stehen – ein paar Sekunden nach dem Start). Einmal je Sekunde neu gelesen, gezeichnet wie die Punkte
## der Wahrzeichen-Zentralen.
func _collect_freeform_hqs() -> void:
	_hq_marks.clear()
	var known: Array = faction_squads.hq_marks() if faction_squads != null and is_instance_valid(faction_squads) else []
	for mark: Dictionary in known:
		_hq_marks.append([mark["pos"], mark["key"]])
	if _hq_marks.is_empty() and interiors != null and "entries" in interiors:
		for entry in interiors.entries:
			if entry.faction != "" and entry.body != null and is_instance_valid(entry.body):
				_hq_marks.append([entry.body.global_position, entry.faction])


## Zentralen der freien Karte in den Sammelbefehl (feste Schicht)
func _draw_freeform_hqs() -> void:
	for mark: Array in _hq_marks:
		var at := to_map(mark[0])
		_hq_disc(at, str(mark[1]))
		if _own_hq(str(mark[1])):
			_home_ring(at)


## FESTE SCHICHT: alles, was die feste Schicht zeigt und nur selten neu gelesen wird (Zentralen 1 s, Labore/Pfandhäuser 2 s,
## Tunnel/Kiosks 3 s). Liefert true, wenn sich dabei etwas geändert hat – nur dann zeichnet das Feld neu.
func _refresh_static_data() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	var hq_due := now >= _hq_status_refresh
	if hq_due:
		var old_status := _hq_status.duplicate(true)
		_refresh_hq_status()
		if old_status != _hq_status:
			changed = true
	if _freeform and now >= _hq_refresh:
		_hq_refresh = now + 1.0
		var old_marks := _hq_marks.duplicate(true)
		_collect_freeform_hqs()
		if old_marks != _hq_marks:
			changed = true
	if now >= _passage_refresh:
		_passage_refresh = now + PASSAGE_REFRESH
		var old_t := _tunnel_segs.duplicate()
		var old_b := _bridge_segs.duplicate()
		_collect_passages()
		if old_t != _tunnel_segs or old_b != _bridge_segs:
			changed = true
	if now >= _kiosk_refresh:
		_kiosk_refresh = now + PASSAGE_REFRESH
		var old_k := _kiosk_marks.duplicate()
		_collect_kiosks()
		if old_k != _kiosk_marks:
			changed = true
	if now >= _lab_refresh:
		_lab_refresh = now + LAB_REFRESH
		var old_l := _lab_marks.duplicate()
		_collect_labs()
		if old_l != _lab_marks:
			changed = true
	if now >= _pawn_refresh:
		_pawn_refresh = now + PAWN_REFRESH
		var old_p := _pawn_marks.duplicate()
		var old_a := _armouries.duplicate()
		_collect_pawnshops()
		if old_p != _pawn_marks or old_a != _armouries:
			changed = true
	if hq_due:
		_hq_spots.clear()
		if _freeform:
			_hq_spots = _hq_marks.duplicate()
		else:
			for landmark: Dictionary in Districts.layout_for(Config.layout_half()):
				if landmark.has("faction"):
					_hq_spots.append([Districts.landmark_center(landmark), str(landmark["faction"])])
	return changed


## TUNNEL UND BRÜCKEN (siehe COL_TUNNEL): Die Striche stehen in Weltkoordinaten zwischengespeichert; je Neuzeichnen nur
## to_map der Endpunkte und zwei draw_multiline. Strichelung von Hand (feste Pixellänge, auch beim Hineinzoomen).
func _draw_passages(c: CanvasItem) -> void:
	if _tunnel_segs.is_empty() and _bridge_segs.is_empty():
		return
	if not _tunnel_segs.is_empty():
		var dashes := PackedVector2Array()
		for i in range(0, _tunnel_segs.size() - 1, 2):
			var a := to_map(_tunnel_segs[i])
			var b := to_map(_tunnel_segs[i + 1])
			var length := a.distance_to(b)
			if length < 0.5 or not is_finite(length):
				continue
			length = minf(length, MAP_SIDE * VIEW_MAX)   # Sicherung: nie mehr Striche als die Karte breit ist
			var step := (b - a) / length
			var t := 0.0
			while t < length:
				dashes.append(a + step * t)
				dashes.append(a + step * minf(t + TUNNEL_DASH, length))
				t += TUNNEL_DASH * 2.0
		if not dashes.is_empty():
			c.draw_multiline(dashes, COL_TUNNEL, 1.0)
	if not _bridge_segs.is_empty():
		var lines := PackedVector2Array()
		for i in range(0, _bridge_segs.size() - 1, 2):
			lines.append(to_map(_bridge_segs[i]))
			lines.append(to_map(_bridge_segs[i + 1]))
		c.draw_multiline(lines, Color(0.0, 0.0, 0.0, 0.8), 2.6)   # dunkler Saum: auf hellen Vierteln lesbar
		c.draw_multiline(lines, COL_BRIDGE, 1.2)


## KELLEREINGÄNGE (siehe COL_KIOSK): ein Quadrat mit dunklem Saum je Kiosk; die Liste nur alle PASSAGE_REFRESH Sekunden neu.
func _draw_kiosks() -> void:
	if _kiosk_marks.is_empty():
		return
	var shade := Color(0.0, 0.0, 0.0, 0.9)
	var half := KIOSK_HALF
	for pos: Vector3 in _kiosk_marks:
		var at := to_map(pos)
		_tb.rect(Rect2(at - Vector2(half + 1.0, half + 1.0), Vector2(2.0 * half + 2.0, 2.0 * half + 2.0)), shade)
		_tb.rect(Rect2(at - Vector2(half, half), Vector2(2.0 * half, 2.0 * half)), COL_KIOSK)


## Türpunkte der Kiosks vom Register holen. all_entrances() (alle lebenden Kiosks) ist der saubere Weg; ohne sie bleibt
## usable_entrances() – das hängt an der Auswahl: Steht sie unten, liefert es nur EXIT-Türen. Dann bleiben die zuletzt gesehenen
## Straßentüren stehen, statt dass alle Quadrate verschwinden, sobald der Trupp in den Keller geht.
func _collect_kiosks() -> void:
	var reg: Variant = null
	if target_info != null and is_instance_valid(target_info):
		reg = (target_info as Object).get("passages")
	if reg == null or not (reg is Object) or not is_instance_valid(reg):
		_kiosk_marks.clear()
		return
	var raw: Variant = null
	var complete := false
	if (reg as Object).has_method("all_entrances"):
		raw = (reg as Object).call("all_entrances")
		complete = true
	elif (reg as Object).has_method("usable_entrances"):
		raw = (reg as Object).call("usable_entrances")
	if not (raw is Array):
		return
	var marks: Array[Vector3] = []
	for v: Variant in raw:
		if not (v is Vector3) or not (v as Vector3).is_finite():
			continue
		var spot: Vector3 = v
		if spot.y - Terrain.ground_at(spot.x, spot.z) >= -KIOSK_UNDER:
			marks.append(spot)
	if complete or not marks.is_empty():
		_kiosk_marks = marks


## Annex-Hälften aller Häuser einsammeln (entry.annexes, Schema siehe building_interiors.add_annex). Strich je Hälfte: vom
## Teilungspunkt durch die Mitte bis ans Hausende (gespiegelt) – das braucht keine Annahme über die Drehrichtung von yaw. Liegt
## split nicht am Ende der langen Achse (geknickte Hälfte), gilt die lange Achse des gedrehten Rechtecks (Basis(UP, yaw) wie
## underground_view). Eingestürzte Häuser (Körper weg) fallen heraus.
func _collect_passages() -> void:
	_tunnel_segs.clear()
	_bridge_segs.clear()
	var inside: Variant = interiors
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		inside = CyberLabs.interiors()   # Walker.interiors – wie bei den Laboren
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		return
	for entry: Variant in (inside as Object).get("entries"):
		if entry == null or not (entry is Object):
			continue
		var annexes: Variant = (entry as Object).get("annexes")
		if not (annexes is Array) or (annexes as Array).is_empty():
			continue
		var body: Variant = (entry as Object).get("body")
		if not (body is Node3D) or not is_instance_valid(body) or not (body as Node3D).is_inside_tree():
			continue
		for annex_v: Variant in annexes:
			if not (annex_v is Dictionary):
				continue
			var annex: Dictionary = annex_v
			var seg := _annex_segment(annex)
			if seg.size() != 2:
				continue
			if String(annex.get("kind", "")) == "bridge":
				_bridge_segs.append_array(seg)
			else:
				_tunnel_segs.append_array(seg)


## Strich einer Annex-Hälfte in Weltkoordinaten (y = 0, die Karte ist flach) – leer, wenn das Rechteck unbrauchbar ist.
static func _annex_segment(annex: Dictionary) -> PackedVector3Array:
	var seg := PackedVector3Array()
	var c_v: Variant = annex.get("center")
	var h_v: Variant = annex.get("half")
	if not (c_v is Vector2) or not (h_v is Vector2):
		return seg
	var center: Vector2 = c_v
	var half: Vector2 = h_v
	var long := maxf(half.x, half.y)
	if long <= 0.0:
		return seg
	var split_v: Variant = annex.get("split")
	if split_v is Vector3 and (split_v as Vector3).is_finite():
		var split := Vector2((split_v as Vector3).x, (split_v as Vector3).z)
		if split.distance_to(center) >= long * 0.5:
			var far := center + (center - split)
			seg.append(Vector3(split.x, 0.0, split.y))
			seg.append(Vector3(far.x, 0.0, far.y))
			return seg
	var yaw := float(annex.get("yaw", 0.0))
	var axis := Vector2(cos(yaw), -sin(yaw)) if half.x >= half.y else Vector2(sin(yaw), cos(yaw))
	var a := center - axis * long
	var b := center + axis * long
	seg.append(Vector3(a.x, 0.0, a.y))
	seg.append(Vector3(b.x, 0.0, b.y))
	return seg


## CYBER LABS (Nutzer 2026-10-12: „Zusatzteile kann man NUR in einem Gebäude namens CYBER LAB kaufen und einbauen“): ein
## Kreuz im Grün-Cyan der Leuchtschrift auf ihrer Traufe, damit man das nächste Labor findet. Die Lagen kommen aus den
## Gebäudeeinträgen (interiors.entries mit type_key "cyberlab", CyberLabs.is_lab) und werden alle LAB_REFRESH Sekunden
## neu gelesen statt einmal gebacken: Ein Labor kann einstürzen (building_interiors.remove_building), und auf der freien
## Karte stehen die Häuser erst nach dem Aufschub fest. Seit das Labor ein großer Solitär ist (Nutzer 2026-10-12 abends:
## „ein GROSSES Gebäude“) gibt es nur noch eine Handvoll davon, und das Kreuz ist größer (LAB_ARM statt 2,5 px) – es
## markiert einen Ort, den man ansteuert, nicht einen Laden unter vielen. Vier Rechtecke je Labor.
func _collect_labs() -> void:
	_lab_marks.clear()
	var inside: Variant = interiors
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		inside = CyberLabs.interiors()   # Walker.interiors – dieselbe Verwaltung, falls main.gd sie hier nicht nachreicht
	if inside != null:
		# labs_in hält die Liste der Labore zwischen (nicht jedes Mal alle Gebäudeeinträge durchgehen)
		for entry: Variant in CyberLabs.labs_in(inside):
			var body: Node3D = entry.body
			if body.is_inside_tree():
				_lab_marks.append(body.global_position)


func _draw_labs() -> void:
	var shade := Color(0.0, 0.0, 0.0, 0.9)
	var arm := LAB_ARM
	var bar := LAB_BAR
	for pos: Vector3 in _lab_marks:
		var at := to_map(pos)
		_tb.rect(Rect2(at - Vector2(arm + 1.0, bar + 1.0), Vector2(2.0 * arm + 2.0, 2.0 * bar + 2.0)), shade)
		_tb.rect(Rect2(at - Vector2(bar + 1.0, arm + 1.0), Vector2(2.0 * bar + 2.0, 2.0 * arm + 2.0)), shade)
		_tb.rect(Rect2(at - Vector2(arm, bar), Vector2(2.0 * arm, 2.0 * bar)), COL_LAB)
		_tb.rect(Rect2(at - Vector2(bar, arm), Vector2(2.0 * bar, 2.0 * arm)), COL_LAB)


## STROMAUSFALL (power_grid.gd): Zelle eines Verteilers ohne Strom als dunkler Schleier, Haus mit abgeschaltetem Kasten als
## dunkles Rechteck, dazu eine kleine Raute am Kasten (bernstein = abgeschaltet, rot = zerstört). Billig: nur die Einträge, die
## gerade NICHT an sind (PowerGrid.outages), ein Polygon je Stück.
func _draw_power() -> void:
	var down := PowerGrid.outages()
	if down.is_empty():
		return
	var half := Config.BLOCK_SPACING * 0.5
	for record in down:
		var area := Rect2()
		if record.kind == "grid":
			area = Rect2(record.cell.x * Config.BLOCK_SPACING - half, record.cell.y * Config.BLOCK_SPACING - half,
				Config.BLOCK_SPACING, Config.BLOCK_SPACING)
		elif record.entry != null and is_instance_valid(record.entry.body):
			var at: Vector3 = record.entry.body.global_position
			area = Rect2(at.x - record.entry.size.x * 0.5, at.z - record.entry.size.z * 0.5, record.entry.size.x, record.entry.size.z)
		if area.has_area():
			var poly := PackedVector2Array()
			for corner: Vector2 in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]:
				poly.append(to_map(Vector3(corner.x, 0.0, corner.y)))
			_tb.fan(poly, COL_POWER_SHADE)
	for record in down:
		var mark := to_map(PowerGrid.position_of(record))
		var r := 3.2 if record.kind == "grid" else 2.4
		var color := COL_POWER_BROKEN if record.state == PowerGrid.STATE_DESTROYED else COL_POWER_OFF
		_tb.fan(PackedVector2Array([mark + Vector2(0, -r - 1), mark + Vector2(r + 1, 0), mark + Vector2(0, r + 1),
			mark + Vector2(-r - 1, 0)]), Color.BLACK)
		_tb.fan(PackedVector2Array([mark + Vector2(0, -r), mark + Vector2(r, 0), mark + Vector2(0, r),
			mark + Vector2(-r, 0)]), color)


## PFANDHÄUSER (Nutzer 2026-10-13: „im Pfandhaus kann ich Waffen aus meinem Inventar verkaufen“): eine kleine goldene Münze, damit man
## das nächste findet – wie die Labore aus den Gebäudeeinträgen (Pawnshops.shops_in, zwischengespeichert) und alle PAWN_REFRESH
## Sekunden neu gelesen (Einsturz, Aufschub der freien Karte). Unter dem Laborkreuz gezeichnet: Stehen beide nah beieinander,
## bleibt das Labor lesbar. Drei Kreise je Pfandhaus.
func _collect_pawnshops() -> void:
	_pawn_marks.clear()
	_armouries.clear()
	var inside: Variant = interiors
	if inside == null or not is_instance_valid(inside) or not ("entries" in inside):
		inside = CyberLabs.interiors()
	if inside != null:
		for entry: Variant in Pawnshops.shops_in(inside):
			var body: Node3D = entry.body
			if body.is_inside_tree():
				_pawn_marks.append(body.global_position)
		if not CyberLabs.mode_denies("armoury"):
			for entry in inside.entries:
				if Armouries.is_store(entry) and entry.body.is_inside_tree():
					_armouries.append(entry.body.global_position)


func _draw_pawnshops() -> void:
	for pos in _armouries:
		var at := to_map(pos)
		_tb.disc(at, 5.0, Color(0.01, 0.03, 0.08, 0.95), _DISC_FINE)
		_tb.line(at + Vector2(-3,3), at + Vector2(0,-4), Armouries.TINT, 1.5)
		_tb.line(at + Vector2(3,3), at + Vector2(0,-4), Armouries.TINT, 1.5)
		_tb.line(at + Vector2(-2,1), at + Vector2(2,1), Armouries.TINT, 1.3)
	for pos: Vector3 in _pawn_marks:
		var at := to_map(pos)
		_tb.disc(at, PAWN_RADIUS + 1.0, Color(0.0, 0.0, 0.0, 0.9), _DISC_FINE)
		_tb.disc(at, PAWN_RADIUS, COL_PAWN, _DISC_FINE)
		_tb.ring(at, PAWN_RADIUS * 0.5, 1.0, COL_PAWN.darkened(0.45), 10)


## EIGENES HQ (player_hq.gd, Nutzer 2026-10-25): ein goldenes Quadrat mit dunklem Kern, über Labor und Pfandhaus – nur eins je Karte,
## gefragt bei jedem Neuzeichnen (ein Verweis, keine Suche)
func _draw_hq() -> void:
	# Markierte Eigentümer eines Hauses, das ein HQ werden soll (Nutzer 2026-10-25: „zeig mir wer die besitzer sind“): rote Punkte
	var site: Variant = PlayerHq.site()
	if site != null and PlayerHq.marked_house() != null:
		for pos: Variant in site.call("marked_positions"):
			var dot := to_map(pos)
			_tb.disc(dot, 3.2, Color(0.0, 0.0, 0.0, 0.9), _DISC_FINE)
			_tb.disc(dot, 2.3, PlayerHq.ALARM_TINT, _DISC_FINE)
	var entry: Variant = PlayerHq.hq_entry()
	if entry == null or not (entry.body as Node3D).is_inside_tree():
		return
	var at := to_map((entry.body as Node3D).global_position)
	_tb.rect(Rect2(at - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color(0.0, 0.0, 0.0, 0.9))
	_tb.rect(Rect2(at - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), PlayerHq.TINT)
	_tb.rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(0.08, 0.05, 0.0))


## MISSIONSZIELE (Nutzer 2026-10-28: „grüner Punkt = entführen, rot = töten, usw., Kreis für den Extraktionspunkt“): dieselben
## Ziele wie die Rauten in der Welt (mission_runner.minimap_marks). Figuren als Punkt mit pulsendem Ring in der Farbe ihres
## Auftrags (Gegenstand orange wie seine Raute in der Welt – die Goldmünzen sind Pfandhäuser), Gegenstände als Raute, Objekte als Quadrat, Zonen als Kreis in ihrer echten Größe (mindestens ZONE_MIN_PX).
const GOAL_COLORS := {
	"kill": Color(1.0, 0.16, 0.12), "persuade": Color(0.25, 1.0, 0.3), "escort": Color(0.35, 0.65, 1.0),
	"item": Color(1.0, 0.6, 0.15), "destroy": Color(1.0, 0.16, 0.12), "reach": Color(0.75, 1.0, 1.0),
	"bomb": Color(1.0, 0.92, 0.2),
	"extract": Color(1.0, 1.0, 1.0), "deliver": Color(1.0, 0.6, 0.15),
}
const ZONE_MIN_PX := 5.0
var _goal_marks: Array = []
var _main_ref: WeakRef = null


func _read_goal_marks() -> Array:
	if _main_ref == null or _main_ref.get_ref() == null:
		var scene := get_tree().current_scene
		if scene == null or not ("mission_runner" in scene):
			return []
		_main_ref = weakref(scene)
	var runner = _main_ref.get_ref().get("mission_runner")
	if runner == null or not is_instance_valid(runner) or not runner.has_method("minimap_marks"):
		return []
	return runner.minimap_marks()


## Zonen unter allem Beweglichen: dunkler Rand, darin der Kreis; der Abholpunkt atmet, damit man ihn auch klein findet
func _draw_goal_zones() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 4.0)
	for mark: Dictionary in _goal_marks:
		if not mark.has("radius"):
			continue
		var kind := str(mark["kind"])
		var color: Color = GOAL_COLORS.get(kind, GOAL_COLORS["escort"])
		var at := to_map(mark["pos"])
		var r := maxf(float(mark["radius"]) * _scale * _view, ZONE_MIN_PX)
		_tb.disc(at, r, Color(color, 0.12), _DISC_FINE)
		_tb.ring(at, r, 3.0, Color(0.0, 0.0, 0.0, 0.85), 28)
		_tb.ring(at, r, 1.5, Color(color, 0.7 + 0.3 * pulse), 28)
		if kind == "extract":
			_tb.ring(at, r + 2.0 + 2.0 * pulse, 1.0, Color(color, 0.6 * (1.0 - pulse)), 28)


## Ziele über Bevölkerung und Gefolge, unter den Agenten
func _draw_goal_units() -> void:
	if _goal_marks.is_empty():
		return
	var phase := fmod(Time.get_ticks_msec() / 1000.0, 1.1) / 1.1
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3
	for mark: Dictionary in _goal_marks:
		if mark.has("radius"):
			continue
		var kind := str(mark["kind"])
		var color: Color = GOAL_COLORS.get(kind, Color.WHITE)
		var at := to_map(mark["pos"])
		match kind:
			"kill", "persuade", "escort":
				_tb.ring(at, 3.5 + phase * 5.0, 1.3, Color(color, 1.0 - phase), 18)
				_tb.disc(at, 4.0, Color.BLACK, _DISC_UNIT)
				_tb.disc(at, 3.0, color, _DISC_UNIT)
			"item":
				var d := 4.5
				_tb.quad(at + Vector2(0, -d - 1.2), at + Vector2(d + 1.2, 0), at + Vector2(0, d + 1.2), at + Vector2(-d - 1.2, 0), Color.BLACK)
				_tb.quad(at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0), color)
			"destroy", "reach":
				_tb.rect(Rect2(at - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), Color.BLACK)
				_tb.rect_outline(Rect2(at - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), color, 2.0)
				_tb.rect(Rect2(at - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), color)
			"bomb":
				_tb.disc(at, 4.0, Color.BLACK, _DISC_UNIT)
				_tb.disc(at, 3.0, color if blink else color.darkened(0.6), _DISC_UNIT)


## ZUFALLSAUFTRÄGE DES FREIEN SPIELS (mission/free_jobs.gd, Nutzer 2026-10-25): je Auftrag ein Punkt in seiner Farbe mit Nummer,
## der Abgabepunkt als Quadrat. Das Skript wird erst hier geladen (kein preload: free_jobs hängt am HUD und an Menüklassen).
const FREE_JOBS_PATH := "res://scripts/mission/free_jobs.gd"
static var _jobs_script: Script = null


func _draw_jobs(c: CanvasItem) -> void:
	if _jobs_script == null:
		if not ResourceLoader.exists(FREE_JOBS_PATH):
			return
		_jobs_script = load(FREE_JOBS_PATH)
	var node: Variant = _jobs_script.call("instance")
	if node == null:
		return
	var font := get_theme_default_font()
	for mark: Dictionary in (node as Object).call("marks"):
		var at := to_map(mark["pos"])
		var color: Color = mark["color"]
		if bool(mark["drop"]):
			_tb.rect(Rect2(at - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), Color(0.0, 0.0, 0.0, 0.9))
			_tb.rect_outline(Rect2(at - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), color, 1.5)
			continue
		_tb.disc(at, 5.0, Color(0.0, 0.0, 0.0, 0.9), _DISC_FINE)
		_tb.disc(at, 4.0, color, _DISC_FINE)
		_tb.flush(c)   # Nummer über ihre Scheibe
		c.draw_string(font, at + Vector2(-3.0, 3.5), str(mark["number"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.02, 0.08))


## Die Karte wird nicht in jedem Bild neu gezeichnet. Seit die ganze Stadtbevölkerung darauf steht, sind das
## ein paar hundert Marken je Durchgang – gemessen 1,3 ms bei 300 Figuren, also fast 4 FPS. Bei REDRAW_HZ
## sieht man auf einer 100 Pixel großen Übersicht keinen Unterschied, und die Ersparnis bleibt.
## LEISTUNG (Stufe 1, 2026-10-26): Takt nach ECHTER Zeit (Time.get_ticks_usec) statt über delta – der alte Zähler lief
## bei < 20 FPS in jedem Bild ab. Die bewegliche Schicht (_dyn) zeichnet DYN_HZ-mal je Sekunde, die feste (_field) nur bei
## geänderter Drehung/Zoom/Ausschnitt oder geändertem Inhalt, die Platte mit dem Schild nur beim Viertelwechsel.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if now < _next_dyn_us:
		return
	_next_dyn_us = now + int(1000000.0 / DYN_HZ)
	_update_view()
	var key := Vector4(_yaw(), _view, _focus.x, _focus.z)
	var content_changed := _refresh_static_data()
	if _field != null and (content_changed or not key.is_equal_approx(_static_key)):
		_static_key = key
		_field.queue_redraw()
	if _dyn != null:
		_dyn.queue_redraw()
	if _camera_rig != null and mission_location.is_empty():
		var label: String = Districts.info(Districts.at_position(_camera_rig.position))["name"]
		if label != _label_key:
			_label_key = label
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var dragged: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if pressed or dragged:
		# Klickpunkt ist in Koordinaten der PLATTE, die Karte rechnet in denen des Feldes.
		var world := to_world(event.position - Vector2(PLATE_PAD, PLATE_PAD))
		if _city.grow(0.01).has_point(Vector2(world.x, world.z)):
			_camera_rig.focus_on(world)
		accept_event()


func _draw() -> void:
	if _texture == null:
		return
	var font := get_theme_default_font()
	# --- Gerät: Platte, darin das eingelassene Kartenfeld ------------------------------------------
	var side := _extent * 2.0
	var plate := Rect2(0.0, 0.0, side + PLATE_PAD * 2.0, side + PLATE_PAD * 2.0)
	Chrome.plate(self, plate, 6.0, Chrome.COL_RIM, 1.0)
	Chrome.slot(self, Rect2(PLATE_PAD, PLATE_PAD, side, side), 10.0)
	# Viertel unter der Kamera
	var district: Dictionary = Districts.info(Districts.at_position(_camera_rig.position))
	var label: String = district["name"] if mission_location.is_empty() else mission_location
	var label_color: Color = (district["map_color"] as Color).lightened(0.65)
	# Schild unter der Karte – im Vorbild steht dort der Auftrag, bei uns das Viertel: dieselbe Stelle,
	# dieselbe Form, nur die Auskunft, die wir wirklich haben.
	var schild := Rect2(0.0, size.y - LABEL_H, size.x, LABEL_H)
	Chrome.plate(self, schild, 4.0, Chrome.COL_RIM, 1.0)
	if not mission_location.is_empty():
		label_color = Chrome.COL_TEXT
		if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > size.x - 12.0:
			label = label.get_slice("·", 0).strip_edges()
	draw_string(font, Vector2(0.0, schild.get_center().y + 4.0), label.to_upper(),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, label_color)


## FESTE SCHICHT des Kartenfeldes. Gezeichnet wird auf dem BESCHNITTENEN Feld (siehe Field), nicht auf der
## Minikarte selbst – beim Hineinzoomen ragt die Stadt über das Feld hinaus, und ohne Beschnitt läge
## sie über dem Rand der Platte und über dem Schild darunter. Alles Bewegliche steht in _draw_dynamic (Kind _dyn).
func _draw_field(c: CanvasItem) -> void:
	if _texture == null:
		return
	var font := get_theme_default_font()
	# Rahmen der Raute (Rasterstadt: die ganze Stadt, freie Karte: das Spielfeld)
	var corners := PackedVector2Array()
	var lo := _city.position
	var hi := _city.end
	for corner: Vector3 in [Vector3(lo.x, 0, lo.y), Vector3(hi.x, 0, lo.y), Vector3(hi.x, 0, hi.y), Vector3(lo.x, 0, hi.y),
			Vector3(lo.x, 0, lo.y)]:
		corners.append(to_map(corner))
	c.draw_colored_polygon(corners.slice(0, 4), Color(0.02, 0.01, 0.05, 0.7))
	# Das Kartenbild liegt fest gebacken vor; gedreht wird es beim Zeichnen. Neu backen je Drehung wäre
	# ein Pixel-für-Pixel-Durchlauf über die ganze Stadt und würde bei jedem Tastendruck stocken.
	# Das Bild ist um seine eigene Mitte gebacken. to_map(0) ist der Punkt, an dem die Stadtmitte gerade
	# liegt – Zoom und Verschiebung stecken damit schon drin, und die Marken darüber passen automatisch.
	var bild_mitte := Vector2(_texture.get_width(), _texture.get_height()) * 0.5
	c.draw_set_transform(to_map(_city_center), _yaw() - deg_to_rad(BAKE_YAW), Vector2(_view, _view))
	c.draw_texture(_texture, -bild_mitte)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_polyline(corners, COL_FRAME, 1.5)

	# Wahrzeichen: Kürzel, Zentralen mit Fraktionsfarbe. Die freie Karte hat keine Rasterwahrzeichen – dort stünden die
	# Kürzel über leerem Boden; ihre Zentralen kommen aus den Gebäudeeinträgen. Erst alle Scheiben (ein Sammelbefehl),
	# dann die Kürzel darüber.
	if _freeform:
		_draw_freeform_hqs()
	var landmarks: Array = [] if _freeform else Districts.layout_for(Config.layout_half())
	for landmark: Dictionary in landmarks:
		if landmark.has("faction"):
			var at_hq := to_map(Districts.landmark_center(landmark))
			_hq_disc(at_hq, str(landmark["faction"]))
			if _own_hq(str(landmark["faction"])):
				_home_ring(at_hq)
	_tb.flush(c)
	for landmark: Dictionary in landmarks:
		var text: String = SHORT_NAMES.get(landmark["key"], "")
		if text == "":
			continue
		var at := to_map(Districts.landmark_center(landmark))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		c.draw_string_outline(font, at + Vector2(-width / 2.0, -5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color(0, 0, 0, 0.9))
		c.draw_string(font, at + Vector2(-width / 2.0, -5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.95))

	# Tunnel und Brücken liegen wie die Häuser fest – ganz unten, unter Laboren und Pfandhäusern
	_draw_passages(c)
	_draw_kiosks()   # Kellereingänge: über den Tunnelstrichen, die zu ihnen führen
	# Cyber Labs: kleines Kreuz, Pfandhäuser: goldene Münze – unter allen beweglichen Marken, sie stehen ja still
	_draw_pawnshops()
	_draw_labs()
	_tb.flush(c)


## BEWEGLICHE SCHICHT (DynField über dem Feld, DYN_HZ): Radar-Schwenk, eigenes HQ, Aufträge, Strom, Bildausschnitt,
## Bevölkerung, Drohnen, Spinnen, Flugwagen, Tatorte, Angreifer, Gefolge, Agenten – Reihenfolge wie vorher, fast alles
## in EINEM Dreiecksbefehl (_tb), dazwischen nur die Bevölkerungsstriche, die Buchten und Text.
func _draw_dynamic(c: CanvasItem) -> void:
	if _texture == null or _camera_rig == null:
		return
	var font := get_theme_default_font()
	# laufende Radare der Zentralen: kreisender Schwenk (die Scheibe selbst steht in der festen Schicht)
	if not _hq_status.is_empty():
		var angle := fmod(Time.get_ticks_msec() / 1000.0 * 2.4, TAU)
		var sweep := Vector2(cos(angle), sin(angle)) * 7.5
		for spot: Array in _hq_spots:
			var status: Dictionary = _hq_status.get(str(spot[1]), {})
			if str(status.get("radar", "")) == "online":
				var at_r := to_map(spot[0])
				_tb.line(at_r, at_r + sweep, COL_RADAR, 1.0)
	_draw_hq()
	_draw_jobs(c)
	_draw_power()
	_goal_marks = _read_goal_marks()
	_draw_goal_zones()
	if not _ons_marks.is_empty(): _draw_ons(true)   # ONSLAUGHT (2026-11-24): Bereichsring der Kiste unter allem Beweglichen

	# Bildausschnitt der Kamera (Bodenpunkte der vier Bildecken)
	var view := _view_polygon()
	if view.size() == 5:
		for i in 4:
			_tb.line(view[i], view[i + 1], COL_VIEW, 1.0)
	_tb.flush(c)

	# Stadtbevölkerung: ein Punkt je Figur (siehe _draw_population). Ruhende Figuren stehen still, ihre Position
	# stimmt trotzdem: Sie zeigen, wo die Stadt lebt, auch weit weg von der Kamera.
	if _crowd != null:
		_draw_population(c)

	# Fliegende Polizeidrohnen: kleiner blauer Punkt, im Einsatz (Scannen/Gefecht) mit hellem Kern
	if drones != null:
		for d in drones.drones:
			if is_instance_valid(d.node):
				var at_drone := to_map(d.node.global_position)
				_tb.disc(at_drone, 2.6, Color(0.02, 0.04, 0.1, 0.9), _DISC_UNIT)
				_tb.disc(at_drone, 1.7, COL_DRONE, _DISC_UNIT)
				if d.state == 1 or d.state == 2:
					_tb.disc(at_drone, 0.9, Color(0.8, 0.95, 1.0), _DISC_UNIT)

	# MILITÄRSPINNEN: größer als jede andere Marke – eine Scheibe mit acht kurzen Beinstrahlen in Milizgrün, im Gefecht mit
	# hellem Kern. Die Strahlen folgen der Blickrichtung der Spinne und der Drehung der Karte (Richtung über to_map).
	if spiders != null:
		for s in spiders.spiders:
			if is_instance_valid(s.node) and int(s.state) <= SPIDER_ENGAGE:
				_draw_spider(s.node, int(s.state) == SPIDER_ENGAGE)

	# Flugwagen: Buchten als Raute, Wagen als Punkt, alles in der Signaturfarbe – damit man sie in der Stadt
	# findet. Freie Bucht (Landeziel) hell mit dunklem Kern, belegte gedämpft. Wagen mit eigenen Leuten groß
	# mit hellem Kern, leere klein und gedämpft; wer fliegt, trägt einen Ring.
	# GEMESSEN war das nicht billig: 4,5–5,8 ms je Neuzeichnen (drei Polygone je Bucht, draw_circle baut jedes
	# Mal einen 64-Eck-Kreis). Jetzt stehen alle Buchten in drei Sammelbefehlen (_draw_pads), Punkte sind 10-Ecke.
	if sky != null:
		_tb.flush(c)
		_draw_pads(c)
		for flyer in sky.flyers:
			if not is_instance_valid(flyer.node):
				continue
			var flyer_pos: Vector3 = flyer.node.global_position
			var at_flyer := to_map(flyer_pos)
			var manned: bool = not flyer.occupants.is_empty()
			if not flyer.parked:
				_tb.ring(at_flyer, 4.4 if manned else 3.4, 1.0, COL_SKY, 14)
			_tb.disc(at_flyer, 3.0 if manned else 2.2, Color(0.0, 0.0, 0.0, 0.9), _DISC_UNIT)
			_tb.disc(at_flyer, 2.2 if manned else 1.4, COL_SKY if manned else COL_SKY_DIM, _DISC_UNIT)
			if manned:
				_tb.disc(at_flyer, 0.9, Color(0.9, 1.0, 0.96), _DISC_UNIT)

	# Tatorte (police_response.gd): ein Ring, der mit jedem Takt aufgeht – so fällt er auch klein auf
	if response != null:
		for spot in response.spots:
			if spot.stage <= 0 and spot.officers.is_empty():
				continue
			var at_spot := to_map(spot.goal)
			var pulse := fmod(Time.get_ticks_msec() / 1000.0, 1.2) / 1.2
			var rings: int = maxi(spot.stage, 1)
			_tb.ring(at_spot, 2.0 + pulse * (4.0 + 2.0 * rings), 1.4, Color(COL_SPOT, 1.0 - pulse), 18)
			_tb.disc(at_spot, 2.0, COL_SPOT, _DISC_UNIT)

	# Angreifer (rot blinkend), dann das Gefolge, dann die Agenten obenauf. Gefolgsleute kämpfen auch
	# (npc_combat führt sie als Kämpfer) – aber FÜR den Trupp: Rot blinkend sähen sie aus wie der Feind.
	if _npc_combat != null and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
		for person in _crowd.awake:
			if not person.is_dead and person.persuaded_by == null and _npc_combat.is_attacking(person) \
					and not _friendly_ally(person):
				_tb.rect(Rect2(to_map(person.global_position) - Vector2(1.5, 1.5), Vector2(3, 3)), COL_ATTACKER)
	# GEFOLGE: etwas größer als die Bevölkerungspunkte und mit dunklem Rand, damit man den Pulk hinter dem
	# Trupp auf einen Blick sieht. Höchstens zehn (followers.MAX_FOLLOWERS), die Gruppe "followers" pflegt der
	# Manager selbst – hier wird nur gelesen.
	for person in get_tree().get_nodes_in_group("followers"):
		if not (person is Node3D) or person.get("is_dead") == null or person.is_dead:
			continue
		if _vs_on and _vs_follower(person): continue   # Versus 0.9 (E1) (2026-11-22): im Nebel weg, feindliches Gefolge rot
		var at_follower := to_map(person.global_position)
		_tb.disc(at_follower, 2.2, Color.BLACK, _DISC_UNIT)
		_tb.disc(at_follower, 1.5, COL_FOLLOWER, _DISC_UNIT)
	_draw_goal_units()
	if not _ons_marks.is_empty(): _draw_ons(false)   # ONSLAUGHT (2026-11-24): Kiste am Beampunkt, Nachzügler (auch solo)
	if Squads.is_multi():
		_draw_net_agents()   # Multiplayer Stufe 4 (2026-11-18): Agenten der anderen Trupps, unter den eigenen
		if _vs_on: _draw_versus()   # Versus 0.9 (E1) (2026-11-22): feindliche Cerberus, Ping-Kreise, Sweep, Schützenmarke
	var labels: Array = []
	for agent in _squad.agents:
		var at := to_map(agent.global_position)
		var color := COL_AGENT if agent.is_alive() else Color(0.4, 0.4, 0.45)
		_tb.disc(at, 3.5 if agent.selected else 2.5, Color.BLACK, _DISC_UNIT)
		_tb.disc(at, 2.5 if agent.selected else 1.8, color, _DISC_UNIT)
		if agent.selected and agent.is_alive():
			# Eng beieinander stehende Agenten bekommen ein gemeinsames Schild.
			var group := -1
			for i in labels.size():
				if at.distance_squared_to(labels[i][0]) < 12.0 * 12.0:
					group = i
					break
			if group >= 0:
				labels[group][1] += " " + str(agent.number)
			else:
				labels.append([at, str(agent.number)])
	_tb.flush(c)
	var taken: Array[Rect2] = []
	for entry: Array in labels:
		var at: Vector2 = entry[0]
		if not Rect2(Vector2.ZERO, c.size).has_point(at):
			continue
		var text: String = entry[1]
		var w := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x) + 6.0
		for delta: Vector2 in [Vector2(6,-7),Vector2(-w-6,-7),Vector2(-w/2,-21),Vector2(-w/2,7)]:
			var box := Rect2((at+delta).round(), Vector2(w,14))
			if not Rect2(Vector2.ZERO, c.size).encloses(box) or taken.any(func(r: Rect2): return r.intersects(box)):
				continue
			taken.append(box)
			c.draw_rect(box, Color(0.01,0.03,0.08,0.92))
			c.draw_string(font, box.position+Vector2(3,11), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_AGENT)
			break


## ALLE PUNKTE DER BEVÖLKERUNG IN EINEM ZEICHENBEFEHL. Gemessen im Gefecht: 9–10 ms je Neuzeichnen bei 680 Figuren,
## und weil unter 50 ms Bildzeit fast jedes Bild neu zeichnet, war die Karte der größte Einzelposten (Kampf ohne
## Karte 24,7 statt 34–35 ms im Median). Teuer waren je Figur ein eigenes draw_rect, to_map mit eigenem
## Kosinus/Sinus und _person_color (is_scanned fragt has_method über die ganze Klassenkette).
## Jetzt: Drehung und Maßstab einmal je Durchgang; jede Figur ist ein 2 px kurzer, 2 px dicker Strich in
## draw_multiline_colors (= das alte 2x2-Quadrat); die Farbe kommt aus einem Zwischenspeicher, von dem je
## Durchgang nur POPULATION_COLOR_SLICE Figuren neu erfragt werden (ganze Stadt in gut einer halben Sekunde).
func _draw_population(c: CanvasItem) -> void:
	var people: Array = _crowd.pedestrians
	var count := people.size()
	if count == 0:
		return
	if _dot_colors_by_id.size() > count * 2:
		_dot_colors_by_id.clear()   # Tote und Weggeräumte sammeln sich sonst über die Sitzung an
	if target_info != null:
		for i in mini(POPULATION_COLOR_SLICE, count):
			_color_cursor = (_color_cursor + 1) % count
			var person = people[_color_cursor]
			_dot_colors_by_id[person.get_instance_id()] = _person_color(person)
	var winkel := _yaw()
	var k := _scale * _view
	var cs := cos(winkel) * k
	var sn := sin(winkel) * k
	var fx := _focus.x
	var fz := _focus.z
	var cx := _center.x
	var cy := _center.y
	_dot_points.resize(count * 2)
	_dot_colors.resize(count)
	var used := 0
	for person in people:
		if person.is_dead:
			continue
		if _vs_on and person.has_meta(&"net_fog"): continue   # Versus 0.9 (E1) (2026-11-22): verborgene Figuren nicht zeigen
		var p: Vector3 = person.global_position
		var dx := p.x - fx
		var dz := p.z - fz
		var x := cx + dx * cs - dz * sn
		var y := cy + dx * sn + dz * cs
		_dot_points[used * 2] = Vector2(x - 1.0, y)
		_dot_points[used * 2 + 1] = Vector2(x + 1.0, y)
		_dot_colors[used] = _dot_colors_by_id.get(person.get_instance_id(), COL_PERSON)
		used += 1
	if used == 0:
		return
	if used < count:
		_dot_points.resize(used * 2)
		_dot_colors.resize(used)
	c.draw_multiline_colors(_dot_points, _dot_colors, 2.0)


## Grau, solange niemand die Figur erfasst hat – danach ihre Fraktionsfarbe. Ohne target_info (Tests)
## bleibt alles grau.
func _person_color(person) -> Color:
	if target_info == null or not target_info.is_scanned(person):
		return COL_PERSON
	if person.persuaded_by != null or TargetInfo.player_ally(person):
		return COL_FOLLOWER   # Gefolge und Verbündete der Spielerfraktion: die eigene Seite
	return ROLE_COLORS.get(person.role, COL_PERSON)


## Verbündeter der Spielerfraktion, der gerade NICHT auf den Trupp schießt (sein Gefecht mit Dritten ist kein Angriff auf uns –
## wie beim Gefolge blinkt er dann nicht rot). Als EuroCorp immer false.
func _friendly_ally(person) -> bool:
	if not TargetInfo.player_ally(person):
		return false
	var target = _npc_combat.target_of(person) if _npc_combat != null else null
	if target == null or not is_instance_valid(target):
		return true
	return not (target.has_method("set_disguised") or target.get("persuaded_by") != null)


## Zentrale der eigenen Seite (Spielerfraktion Kirche oder Unguided)? Als EuroCorp hat der Spieler keine in der Stadt.
static func _own_hq(faction: String) -> bool:
	if PlayerFaction.current == PlayerFaction.EUROCORP:
		return false
	return faction == PlayerFaction.ally(PlayerFaction.current)


## Zustand der Zentralen einmal je Sekunde lesen (fünf Einträge, keine Kosten je Neuzeichnen).
func _refresh_hq_status() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _hq_status_refresh:
		return
	_hq_status_refresh = now + 1.0
	_hq_status.clear()
	if faction_squads == null or not is_instance_valid(faction_squads) or not faction_squads.has_method("hq_marks"):
		return
	for mark: Dictionary in faction_squads.hq_marks():
		_hq_status[str(mark["key"])] = mark


## Scheibe einer Zentrale nach ihrem Zustand: liefert = Fraktionsfarbe wie bisher, gekappt = gedämpft mit rotem Strich,
## zerstört = schwarz mit einem X in Fraktionsfarbe. Dazu das Radar: laufend = kreisender Schwenk, gehackt = Ring,
## zerstört = kleines rotes X daneben.
func _hq_disc(at: Vector2, key: String) -> void:
	var color: Color = FACTION_COLORS.get(key, Color.WHITE)
	var status: Dictionary = _hq_status.get(key, {})
	var state := str(status.get("state", "ok"))
	var radar := str(status.get("radar", ""))
	_tb.disc(at, 4.0, Color.BLACK, _DISC_UNIT)
	match state:
		"destroyed":
			_tb.line(at + Vector2(-2.6, -2.6), at + Vector2(2.6, 2.6), color, 1.4)
			_tb.line(at + Vector2(-2.6, 2.6), at + Vector2(2.6, -2.6), color, 1.4)
		"cut":
			_tb.disc(at, 3.0, color.darkened(0.55), _DISC_UNIT)
			_tb.line(at + Vector2(-3.4, 3.4), at + Vector2(3.4, -3.4), COL_CUT, 1.3)
		_:
			_tb.disc(at, 3.0, color, _DISC_UNIT)
	match radar:
		# "online": der kreisende Schwenk steht in der beweglichen Schicht (_draw_dynamic, _hq_spots)
		"hacked":
			_tb.ring(at, 7.2, 1.2, COL_HACKED, 18)
		"destroyed":
			var x := at + Vector2(6.0, -6.0)
			_tb.line(x + Vector2(-1.8, -1.8), x + Vector2(1.8, 1.8), COL_CUT, 1.3)
			_tb.line(x + Vector2(-1.8, 1.8), x + Vector2(1.8, -1.8), COL_CUT, 1.3)


## Grüner Ring um die Zentrale der eigenen Seite (Farbe des Gefolges: „hier sind unsere Leute“)
func _home_ring(at: Vector2) -> void:
	_tb.ring(at, 5.6, 2.6, Color.BLACK, 18)
	_tb.ring(at, 5.6, 1.3, COL_FOLLOWER, 18)


## Marke einer Militärspinne. node = ihr Wurzelknoten (Rumpfmitte, vorn = -Z), engaged = im Gefecht. Die Beinrichtung kommt
## aus der Welt: Weltpunkt einen Meter in Beinrichtung durch to_map, davon nur die Richtung – die Länge bleibt in Bildpunkten
## fest, bei jedem Zoom.
func _draw_spider(node: Node3D, engaged: bool) -> void:
	var pos: Vector3 = node.global_position
	var at := to_map(pos)
	var vorn: Vector3 = -node.global_basis.z
	vorn.y = 0.0
	if vorn.length_squared() < 0.0001:
		vorn = Vector3.FORWARD
	vorn = vorn.normalized()
	var strahlen := PackedVector2Array()
	for winkel: float in SPIDER_SPOKES:
		var bein := vorn.rotated(Vector3.UP, -winkel)   # positiver Winkel = nach +X (rechts), wie spider_model.gd
		var richtung := to_map(pos + bein) - at
		if richtung.length_squared() < 0.0001:
			continue
		strahlen.append(at)
		strahlen.append(at + richtung.normalized() * SPIDER_SPOKE_LEN)
	for i in range(0, strahlen.size() - 1, 2):
		_tb.line(strahlen[i], strahlen[i + 1], Color(0.0, 0.0, 0.0, 0.9), 2.6)
	for i in range(0, strahlen.size() - 1, 2):
		_tb.line(strahlen[i], strahlen[i + 1], COL_SPIDER, 1.2)
	_tb.disc(at, 3.4, Color(0.0, 0.0, 0.0, 0.9), _DISC_UNIT)
	_tb.disc(at, 2.5, COL_SPIDER, _DISC_UNIT)
	if engaged:
		_tb.disc(at, 1.3, COL_SPIDER_HOT, _DISC_UNIT)


## Alle Landebuchten in drei Zeichenbefehlen. Eine Raute mit halber Diagonale r ist ein Strich der Länge r·√2 in
## Diagonalrichtung mit der Breite r·√2 – so passen beliebig viele in einen draw_multiline-Aufruf: schwarzer
## Rand, Füllung je Bucht (frei hell, belegt gedämpft), dunkler Kern bei den freien.
func _draw_pads(c: CanvasItem) -> void:
	var pads: Array = sky.pads
	if pads.is_empty():
		return
	var winkel := _yaw()
	var k := _scale * _view
	var cs := cos(winkel) * k
	var sn := sin(winkel) * k
	var centers := PackedVector2Array()
	var vacant_centers := PackedVector2Array()
	var colors := PackedColorArray()
	for pad: Dictionary in pads:
		var pos: Vector3 = pad["pos"]
		var dx := pos.x - _focus.x
		var dz := pos.z - _focus.z
		var at := _center + Vector2(dx * cs - dz * sn, dx * sn + dz * cs)
		var vacant: bool = pad["car"] == null
		centers.append(at)
		colors.append(COL_SKY if vacant else COL_SKY_DIM)
		if vacant:
			vacant_centers.append(at)
	c.draw_multiline(_diamond_strokes(centers, 4.2), Color(0.0, 0.0, 0.0, 0.85), 4.2 * SQRT2)
	c.draw_multiline_colors(_diamond_strokes(centers, 3.2), colors, 3.2 * SQRT2)
	if not vacant_centers.is_empty():
		c.draw_multiline(_diamond_strokes(vacant_centers, 1.4), Color(0.0, 0.0, 0.0, 0.9), 1.4 * SQRT2)


## Je Mittelpunkt ein Strich von Mitte − (r/2; r/2) nach Mitte + (r/2; r/2): mit der Breite r·√2 eine Raute der
## halben Diagonale r (siehe _draw_pads).
static func _diamond_strokes(centers: PackedVector2Array, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(centers.size() * 2)
	var off := Vector2(r * 0.5, r * 0.5)
	for i in centers.size():
		out[i * 2] = centers[i] - off
		out[i * 2 + 1] = centers[i] + off
	return out


## Die vier Bildecken auf den Boden projiziert (geschlossener Linienzug in Kartenkoordinaten). Mit Gelände liegt
## dieser Boden auf der Höhe unter dem Pivot (camera_rig.ground_y, sonst 0) – auf einem Hügel schnitte die Ebene
## y = 0 die Blickstrahlen weit hinter dem Bild und die Sichtfläche wüchse mit der Hügelhöhe.
func _view_polygon() -> PackedVector2Array:
	var camera: Camera3D = _camera_rig.camera
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var plane_y: float = _camera_rig.ground_y
	var result := PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(viewport_size.x, 0.0), viewport_size, Vector2(0.0, viewport_size.y), Vector2.ZERO]:
		var origin := camera.project_ray_origin(corner)
		var dir := camera.project_ray_normal(corner)
		if dir.y >= -0.01:
			return PackedVector2Array()
		result.append(to_map(origin + dir * ((plane_y - origin.y) / dir.y)))
	return result


# ==============================================================================
#  Multiplayer Stufe 4 (2026-11-18): AGENTEN DER ANDEREN TRUPPS (VERTRAG mp4 4.3)
# ==============================================================================

const Squads = preload("res://scripts/net/squads.gd")
const COL_ALLY := Color(0.22, 0.62, 0.72)      # verbündeter Trupp (Koop): das Agenten-Cyan gedämpft
const COL_ENEMY := Color(1.0, 0.2, 0.2)        # feindlicher Agent (Versus), nur ohne Nebel (Meta net_fog)
const COL_ENEMY_DEAD := Color(0.5, 0.5, 0.55)  # toter feindlicher Agent: graues Kreuz (Tote sind immer sichtbar)

## Nur mit mehreren Trupps (_draw_dynamic fragt Squads.is_multi): verbündete wie die eigenen, nur gedämpft (Tote grau), feindliche rot,
## solange sie nicht im Nebel stehen, tote feindliche als graues Kreuz. Ohne Nummern – die stehen nur an den eigenen.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag e2 6.3: im Versus (vs_attach hat die Teamfarben aus mp_tuning gelesen) Verbündete in
## der EIGENEN Teamfarbe (gefüllt, dunkler Rand), Feinde in IHRER Teamfarbe mit dunkelrotem Außenring (nur ohne net_fog) – Team B ist
## Rot-Orange, ein rotes „Feind“ wäre für einen Spieler in B von seinen Verbündeten kaum zu trennen. Koop wie bisher.
## E4a (2026-11-23), Vertrag e4 6 und 2 (13): FARBEN RELATIV ZUM BETRACHTER – Verbündete in ALLY_COLOR (grün), Feinde in Partien mit
## 2 Teams in ENEMY_COLOR (nur hier auf der Minikarte), im FFA (≥ 3 Teams) in ihrer Teamfarbe mit Außenring ENEMY_RING (wie E2).
func _draw_net_agents() -> void:
	var team := int(_squad.get("team")) if _squad != null and _squad.get("team") != null else 1
	var tinted := _vs_on and not _vs_team_colors.is_empty()   # E2: Teamfarben nur im Versus
	for sq in Squads.squads():
		if sq == _squad:
			continue
		var ally := int(sq.get("team")) == team
		var tint: Color = _vs_rel_color(ally, int(sq.get("team"))) if tinted else (COL_ALLY if ally else COL_ENEMY)
		for agent in sq.agents:
			if not is_instance_valid(agent):
				continue
			var at := to_map(agent.global_position)
			if ally:
				_tb.disc(at, 2.5, Color.BLACK, _DISC_UNIT)
				_tb.disc(at, 1.8, tint if agent.is_alive() else Color(0.4, 0.4, 0.45), _DISC_UNIT)
			elif not agent.is_alive():
				_tb.line(at + Vector2(-2.2, -2.2), at + Vector2(2.2, 2.2), COL_ENEMY_DEAD, 1.4)
				_tb.line(at + Vector2(-2.2, 2.2), at + Vector2(2.2, -2.2), COL_ENEMY_DEAD, 1.4)
			elif not agent.has_meta(&"net_fog"):
				if tinted and _vs_ffa:
					_tb.disc(at, 3.3, _vs_enemy_ring, _DISC_UNIT)   # E2/E4a: dunkelroter Außenring = Feind, innen seine Teamfarbe (nur FFA)
				_tb.disc(at, 2.6, Color.BLACK, _DISC_UNIT)
				_tb.disc(at, 1.9, tint, _DISC_UNIT)


# --- PARTEIEN + GEFUEHL (E2) (2026-11-23): Teamfarben (aus mp_tuning, per load() erst in vs_attach – also nur im Versus) ---
const COL_ENEMY_RING := Color(0.55, 0.02, 0.04)   # Außenring feindlicher Agenten (Vertrag e2 6.3)
const COL_TEAM_NONE := Color(0.6, 0.62, 0.68)     # Team ≤ 0 bzw. ohne Farbtafel: grau (wie mp_tuning.team_color)
const MP_TUNING_PATH := "res://scripts/net/mp_tuning.gd"
var _vs_team_colors: Array = []                   # mp_tuning.TEAM_COLORS (A, B, C, D), gelesen – nie gespiegelt
var _vs_team_grey := COL_TEAM_NONE                # mp_tuning.TEAM_GREY, sobald gelesen
# E4a (2026-11-23), Vertrag e4 6: Farben relativ zum Betrachter (mp_tuning ALLY_COLOR/ENEMY_COLOR/ENEMY_RING, Rückfall = dieselben Werte)
var _vs_ally := Color(0.55, 1.0, 0.62)            # Verbündete (Punkte, Ping-Kreise)
var _vs_enemy := COL_ENEMY                        # Feinde in Partien mit 2 Teams (nur Minikarte)
var _vs_enemy_ring := COL_ENEMY_RING              # Außenring feindlicher Seiten im FFA
var _vs_ffa := false                              # START mit ≥ 3 Teams (START.ffa bzw. sides)


func _vs_team_color(t: int) -> Color:
	if t < 1 or t > _vs_team_colors.size():
		return _vs_team_grey
	var c: Variant = _vs_team_colors[t - 1]
	return c if c is Color else _vs_team_grey


## E4a (2026-11-23), Vertrag e4 6: Farbe einer fremden Seite relativ zum Betrachter – verbündet ALLY, sonst im FFA ihre Teamfarbe (der
## Außenring kommt beim Zeichnen dazu), bei 2 Teams ENEMY_COLOR
func _vs_rel_color(ally: bool, t: int) -> Color:
	if ally:
		return _vs_ally
	return _vs_team_color(t) if _vs_ffa else _vs_enemy


## Team eines Spielers (Trupp im Register); ohne Trupp die Spielernummer selbst (= E1: jeder Spieler eine Seite)
static func _vs_team_of_player(p: int) -> int:
	var sq: Variant = Squads.squad_of_player(p)
	return int(sq.team) if sq != null else p


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): NEBEL, PING-KREISE, SWEEP, SCHÜTZENMARKE, FEINDLICHE CERBERUS (VERTRAG e1 5, 7, A5)
# ==============================================================================
## Erst ab vs_attach (net_hud.gd, sobald main.net_match steht) aktiv. Vorher, im Einzelspieler und im Koop ist _vs_on false – jeder
## der drei Haken in _draw_dynamic/_draw_population ist dann ein einziger Feld-Test. Im Versus:
##   NEBEL     Gefolge-Schleife und _draw_population überspringen Figuren mit Meta net_fog (der lokale Spieler sieht sie gerade nicht);
##             sichtbares FEINDLICHES Gefolge (Squads.hostile zum eigenen Agenten) steht in COL_ENEMY statt COL_FOLLOWER (_vs_follower).
##   PING      vs_ping (kind "ping"): je Punkt ein Kreis r PING_CIRCLE_M (mp_tuning, im Maßstab der Karte) für d.s Sekunden – rot beim
##             Gegner, gedämpftes Cyan bei der eigenen Mitte; die wahre Mitte liegt immer darin (Raster 60 m).
##   SWEEP     vs_ping (kind "sweep"): je feindlichem Agenten ein Punkt mit Ring, d.s Sekunden (die eigenen stehen ohnehin da).
##   SCHÜTZE   vs_shooter (Rückblick beim Besitzer des Opfers): rotes Kreuz mit Ring am Ort des Täters, blinkend.
##   CERBERUS  jeder arbeitende FEINDLICHE Turm als kleines rotes Dreieck – VS_SENTRY_MS-Takt aus main.combat.sentries.vs_marks(out,
##             lokaler Spieler), beide Rollen (A5: für den Gegner immer sichtbar).
## Alles läuft über _tb im Takt der beweglichen Schicht (DYN_HZ, _draw_versus über den fremden Agenten, unter den eigenen) – kein
## eigener Takt, kein zusätzliches Neuzeichnen. Ablauf nach der Uhr, ältere Marken über VS_MARKS_MAX fallen weg.

const VS_SENTRY_MS := 1000
const VS_MARKS_MAX := 24
const VS_FADE_S := 0.5
const COL_VS_OWN := Color(0.3, 0.95, 1.0, 0.7)
var _vs_on := false
var _vs_main: WeakRef = null
var _vs_marks: Array = []        # {"kind": "ping"|"sweep"|"shooter", "pos": Vector3, "enemy": bool, "until": ms, "r": m}
var _vs_sentries: Array = []     # Weltpunkte der feindlichen Türme (VS_SENTRY_MS)
var _vs_sentry_next := 0
var _vs_out: Array = []          # Ausgabe von sentries.vs_marks (wiederverwendet)


## net_hud (Versus 0.9): Versus an – ab jetzt filtert die Karte den Nebel bei Gefolge und Bevölkerung und zeichnet die Versus-Marken
func vs_attach(main) -> void:
	_vs_on = true
	if main != null and is_instance_valid(main):
		_vs_main = weakref(main)
	_vs_sentry_next = 0
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Teamfarben einmal lesen (mp_tuning per load(), nur hier = nur im Versus)
	if _vs_team_colors.is_empty() and ResourceLoader.exists(MP_TUNING_PATH):
		var tune: Variant = load(MP_TUNING_PATH)
		var consts: Dictionary = (tune as Script).get_script_constant_map() if tune is Script else {}
		var cols: Variant = consts.get("TEAM_COLORS", [])
		if cols is Array:
			_vs_team_colors = (cols as Array).duplicate()
		if consts.get("TEAM_GREY") is Color:
			_vs_team_grey = consts["TEAM_GREY"]
		# E4a (2026-11-23), Vertrag e4 6: Farben relativ zum Betrachter
		if consts.get("ALLY_COLOR") is Color:
			_vs_ally = consts["ALLY_COLOR"]
		if consts.get("ENEMY_COLOR") is Color:
			_vs_enemy = consts["ENEMY_COLOR"]
		if consts.get("ENEMY_RING") is Color:
			_vs_enemy_ring = consts["ENEMY_RING"]
	# E4a (2026-11-23): FFA = START mit ≥ 3 Teams (Seitenregel; dann Teamfarbe + Außenring statt ENEMY_COLOR)
	var start: Variant = (main as Object).get("net_start") if main != null and is_instance_valid(main) else null
	_vs_ffa = start is Dictionary and (bool((start as Dictionary).get("ffa", false)) or int((start as Dictionary).get("sides", 0)) >= 3)


## net_hud (ping_shown): d = {"kind": "ping"|"sweep", "pts": [[player, x, z], …], "s": Sekunden}; circle_m = PING_CIRCLE_M
func vs_ping(d: Dictionary, circle_m: float, seconds: float) -> void:
	var sweep := str(d.get("kind", "ping")) == "sweep"
	var until := Time.get_ticks_msec() + int(maxf(seconds, 0.0) * 1000.0)
	var pts: Variant = d.get("pts", [])
	var me := Squads.LOCAL_PLAYER   # E4a (2026-11-23): einmal gelesen – Team UND eigene Marke (Anzeige)
	var own_team := _vs_team_of_player(me)   # PARTEIEN + GEFUEHL (E2): Feind = anderes TEAM (Teamkameraden sind keine Gegner)
	for value: Variant in (pts as Array if pts is Array else []):
		if not (value is Array) or (value as Array).size() < 3:
			continue
		var row: Array = value
		var row_team := _vs_team_of_player(int(row[0]))
		var enemy := row_team != own_team
		if sweep and not enemy:
			continue
		if not sweep and circle_m <= 0.0:
			continue
		# E4a (2026-11-23), Vertrag e4 2 (11): Team und „eigen“ je Marke – Farbe relativ zum Betrachter beim Zeichnen (_vs_mark_color)
		_vs_marks.append({"kind": "sweep" if sweep else "ping", "pos": Vector3(float(row[1]), 0.0, float(row[2])), "enemy": enemy,
				"until": until, "r": circle_m, "team": row_team, "own": int(row[0]) == me})
	while _vs_marks.size() > VS_MARKS_MAX:
		_vs_marks.pop_front()


## net_hud (Rückblick): Marke am Ort des Täters, seconds lang
func vs_shooter(pos: Vector3, seconds: float) -> void:
	_vs_marks.append({"kind": "shooter", "pos": pos, "enemy": true, "until": Time.get_ticks_msec() + int(seconds * 1000.0), "r": 0.0})
	while _vs_marks.size() > VS_MARKS_MAX:
		_vs_marks.pop_front()


## Gefolge-Schleife im Versus: true = erledigt (im Nebel: übersprungen; feindlich: rot gezeichnet), false = wie bisher grün
func _vs_follower(person) -> bool:
	if person.has_meta(&"net_fog"):
		return true
	if _squad == null or _squad.agents.is_empty() or not Squads.hostile(person, _squad.agents[0]):
		return false
	var at := to_map(person.global_position)
	if _vs_ffa and not _vs_team_colors.is_empty():
		# E4a (2026-11-23), Vertrag e4 6: im FFA feindliches Gefolge in der Teamfarbe seiner Seite mit Außenring (wie die Agenten)
		_tb.disc(at, 2.9, _vs_enemy_ring, _DISC_UNIT)
		_tb.disc(at, 2.2, Color.BLACK, _DISC_UNIT)
		_tb.disc(at, 1.5, _vs_team_color(Squads.team_of(person)), _DISC_UNIT)
		return true
	_tb.disc(at, 2.2, Color.BLACK, _DISC_UNIT)
	_tb.disc(at, 1.5, _vs_enemy, _DISC_UNIT)   # E4a (2026-11-23): ENEMY_COLOR (mp_tuning; Rückfall COL_ENEMY, derselbe Wert)
	return true


## Versus-Marken der beweglichen Schicht (aus _draw_dynamic, nur mit mehreren Trupps und _vs_on)
func _draw_versus() -> void:
	var now := Time.get_ticks_msec()
	if now >= _vs_sentry_next:
		_vs_sentry_next = now + VS_SENTRY_MS
		_vs_read_sentries()
	for spot: Vector3 in _vs_sentries:
		var at_s := to_map(spot)
		_tb.fan(PackedVector2Array([at_s + Vector2(0.0, -5.4), at_s + Vector2(4.8, 3.4), at_s + Vector2(-4.8, 3.4)]), Color(0, 0, 0, 0.9))
		_tb.fan(PackedVector2Array([at_s + Vector2(0.0, -3.6), at_s + Vector2(3.2, 2.2), at_s + Vector2(-3.2, 2.2)]), COL_ENEMY)
	for i in range(_vs_marks.size() - 1, -1, -1):
		if now >= int(_vs_marks[i]["until"]):
			_vs_marks.remove_at(i)
	var blink := fmod(now / 1000.0, 0.5) < 0.32
	for m: Dictionary in _vs_marks:
		var at := to_map(m["pos"])
		var fade := clampf(float(int(m["until"]) - now) / 1000.0 / VS_FADE_S, 0.0, 1.0)
		var col: Color = _vs_mark_color(m)   # E4a (2026-11-23): relativ zum Betrachter (vorher: Feind rot, sonst Cyan)
		var rim := _vs_ffa and bool(m["enemy"]) and m.has("team")   # E4a: Außenring feindlicher Seiten nur im FFA
		match str(m["kind"]):
			"ping":
				var r := maxf(float(m["r"]) * _scale * _view, 3.0)
				_tb.disc(at, r, Color(col, 0.10 * fade), _DISC_FINE)
				_tb.ring(at, r, 2.8, Color(0.0, 0.0, 0.0, 0.7 * fade), 40)
				_tb.ring(at, r, 1.4, Color(col, 0.9 * fade), 40)
				if rim:
					_tb.ring(at, r + 2.1, 1.4, Color(_vs_enemy_ring, 0.9 * fade), 40)
			"sweep":
				_tb.ring(at, 4.6, 1.2, Color(col, 0.9 * fade), 14)
				if rim:
					_tb.ring(at, 5.8, 1.2, Color(_vs_enemy_ring, 0.9 * fade), 14)
				_tb.disc(at, 2.6, Color(0.0, 0.0, 0.0, 0.9 * fade), _DISC_UNIT)
				_tb.disc(at, 1.9, Color(col, fade), _DISC_UNIT)
			"shooter":
				var ink := Color(col, (1.0 if blink else 0.45) * fade)
				_tb.ring(at, 5.5, 2.6, Color(0.0, 0.0, 0.0, 0.7 * fade), 16)
				_tb.ring(at, 5.5, 1.2, ink, 16)
				_tb.line(at + Vector2(-3.0, -3.0), at + Vector2(3.0, 3.0), ink, 1.4)
				_tb.line(at + Vector2(-3.0, 3.0), at + Vector2(3.0, -3.0), ink, 1.4)


## E4a (2026-11-23), Vertrag e4 2 (11)/6: Farbe einer Versus-Marke relativ zum Betrachter – Schützenmarke rot wie bisher; eigene
## Ping-Mitte wie heute (COL_VS_OWN); Teamkameraden ALLY; Feinde im FFA in ihrer Teamfarbe (Außenring beim Zeichnen), sonst ENEMY_COLOR.
func _vs_mark_color(m: Dictionary) -> Color:
	if str(m.get("kind", "")) == "shooter" or not m.has("team"):
		return COL_ENEMY if bool(m.get("enemy", true)) else COL_VS_OWN
	if bool(m.get("own", false)):
		return COL_VS_OWN
	return _vs_rel_color(not bool(m["enemy"]), int(m["team"]))


## Feindliche Türme lesen (beide Rollen): sentries.vs_marks(out, lokaler Spieler) → {"pos": Vector3, "player": Besitzer}
func _vs_read_sentries() -> void:
	_vs_sentries.clear()
	var main: Variant = _vs_main.get_ref() if _vs_main != null else null
	var combat: Variant = (main as Object).get("combat") if main != null and is_instance_valid(main) else null
	var sentries: Variant = (combat as Object).get("sentries") if combat != null and is_instance_valid(combat) else null
	if sentries == null or not is_instance_valid(sentries) or not (sentries as Object).has_method("vs_marks"):
		return
	_vs_out.clear()
	(sentries as Object).call("vs_marks", _vs_out, Squads.LOCAL_PLAYER)
	for e: Variant in _vs_out:
		if e is Dictionary and (e as Dictionary).get("pos") is Vector3:
			_vs_sentries.append((e as Dictionary)["pos"])


# ==============================================================================
#  ONSLAUGHT (2026-11-24): KISTEN- UND NACHZÜGLER-MARKEN (Vertrag scratchpad onslaught/VERTRAG.md 4, 7, S7)
# ==============================================================================
## net_hud ruft ons_mark(kind, pos, seconds, radius): radius > 0 = Bereichsring in Weltgröße (Kiste unterwegs: gold, r 17 m – dropship
## beamt irgendwo auf dem Ring 9–17 m), sonst eine Marke – "crate" goldenes blinkendes Quadrat am Beampunkt, "straggler" roter Ring
## (5 s). Eine neue Kistenmarke ("crate"/"crate_area") löst die alte ab (Ring → Quadrat bei der Landung); seconds ≤ 0 räumt die Marken
## dieser Art weg (bei einer Kiste die ganze Kistenfamilie). Gezeichnet in der beweglichen Schicht (DYN_HZ, _tb) UNABHÄNGIG von _vs_on und
## Squads.is_multi (solo hat nur einen Trupp): Ringe unter allem Beweglichen, Marken über Bevölkerung und Gefolge, unter den Agenten.
## Ablauf nach der Uhr (die letzten ONS_FADE_S blenden aus), höchstens ONS_MARKS_MAX. Ohne Marken kostet es einen Feldtest je Durchgang.
const ONS_MARKS_MAX := 24
const ONS_FADE_S := 0.5
const ONS_RING_MIN_PX := 6.0                     # kleinster Bereichsring (ganz herausgezoomt)
const COL_ONS_CRATE := Color(1.0, 0.82, 0.3)     # Gold der Kisten (wie HoloStyle.COL_GOLD)
const COL_ONS_STRAGGLER := Color(1.0, 0.2, 0.2)  # letzte Gegner der Welle
var _ons_marks: Array = []                        # {"kind", "pos": Vector3, "until": ms, "r": m (0 = Marke)}


## Marke setzen (siehe Abschnittskopf); kind "crate_area" | "crate" | "straggler" (andere Arten zeichnen wie "straggler")
func ons_mark(kind: String, pos: Vector3, seconds: float, radius := 0.0) -> void:
	var crate := kind.begins_with("crate")
	if crate or seconds <= 0.0:
		for i in range(_ons_marks.size() - 1, -1, -1):
			var k := str(_ons_marks[i]["kind"])
			if (crate and k.begins_with("crate")) or (not crate and k == kind):
				_ons_marks.remove_at(i)
	if seconds <= 0.0:
		return
	_ons_marks.append({"kind": kind, "pos": pos, "until": Time.get_ticks_msec() + int(seconds * 1000.0), "r": maxf(radius, 0.0)})
	while _ons_marks.size() > ONS_MARKS_MAX:
		_ons_marks.pop_front()


## Zähler (Test): stehende Marken je Art
func ons_marks_now() -> Dictionary:
	var out := {}
	for m: Dictionary in _ons_marks:
		out[str(m["kind"])] = int(out.get(str(m["kind"]), 0)) + 1
	return out


## areas = true: Bereichsringe (r > 0; räumt vorher Abgelaufenes weg), false: Marken am Punkt
func _draw_ons(areas: bool) -> void:
	var now := Time.get_ticks_msec()
	if areas:
		for i in range(_ons_marks.size() - 1, -1, -1):
			if now >= int(_ons_marks[i]["until"]):
				_ons_marks.remove_at(i)
	var pulse := 0.5 + 0.5 * sin(float(now) / 1000.0 * 4.0)
	var blink := fmod(float(now) / 1000.0, 0.6) < 0.4
	for m: Dictionary in _ons_marks:
		var r_m := float(m["r"])
		if (r_m > 0.0) != areas:
			continue
		var at := to_map(m["pos"])
		var fade := clampf(float(int(m["until"]) - now) / 1000.0 / ONS_FADE_S, 0.0, 1.0)
		var kind := str(m["kind"])
		var col: Color = COL_ONS_CRATE if kind.begins_with("crate") else COL_ONS_STRAGGLER
		if areas:
			var r := maxf(r_m * _scale * _view, ONS_RING_MIN_PX)
			_tb.disc(at, r, Color(col, 0.10 * fade), _DISC_FINE)
			_tb.ring(at, r, 3.0, Color(0.0, 0.0, 0.0, 0.8 * fade), 32)
			_tb.ring(at, r, 1.5, Color(col, (0.65 + 0.35 * pulse) * fade), 32)
			continue
		if kind == "crate":
			var ink: Color = col if blink else col.darkened(0.45)
			_tb.rect(Rect2(at - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color(0.0, 0.0, 0.0, 0.9 * fade))
			_tb.rect(Rect2(at - Vector2(3.8, 3.8), Vector2(7.6, 7.6)), Color(ink, fade))
			_tb.rect(Rect2(at - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), Color(0.1, 0.06, 0.0, fade))
			continue
		var rr := 4.6 + pulse * 1.6   # Nachzügler: roter Ring, der leise atmet
		_tb.ring(at, rr, 2.8, Color(0.0, 0.0, 0.0, 0.7 * fade), 16)
		_tb.ring(at, rr, 1.4, Color(col, fade), 16)
		_tb.disc(at, 1.4, Color(col, fade), _DISC_UNIT)
