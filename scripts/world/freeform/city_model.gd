extends RefCounted
## city_model.gd – DIE GEZEICHNETE STADT ALS DATEN (Missionsabschnitt city.layout, city.base == "freeform").
##
## Die Rasterstadt entsteht aus einem Würfel je Block. Eine freie Karte hat keine Blöcke: Der Nutzer zeichnet
## Straßen (Knoten + Straßen mit Stützpunkten) und setzt Häuser. Diese Datei ist die EINE Stelle, die dieses Modell
## kennt: Laden/Speichern, Topologie (Einrasten, Kreuzungen teilen, Heilen, Zusammenlegen), Häuser mit Ankern an
## Straßen, Signaturen für den Teil-Neubau und die Mittellinie (centripetales Catmull-Rom).
##
## Wer baut, liest nur: road_geometry.gd (Kreuzungen, Gehwege), freeform_builder.gd, der Editor. Geschrieben wird
## NUR über die Operationen unten – sie halten die Invarianten:
##   - jeder Knoten hat mindestens eine Straße (Waisen verschwinden),
##   - keine Straße beginnt und endet am selben Knoten (Schleifen bekommen einen Ankerknoten in der Mitte),
##   - Knoten vom Grad 2 mit gleichen Straßen-Eigenschaften werden zu EINER Straße verheilt (der Knoten wird ein
##     Stützpunkt) – ausgenommen der Ankerknoten eines Rings,
##   - Häuser verschwinden NIE durch Straßenänderungen; ihr Anker wandert auf die nächste Straße oder wird frei.
## Wer die Wörterbücher doch direkt ändert, ruft danach touch() – sonst gelten die Zwischenspeicher weiter.
##
## FORMAT (JSON, Positionen [x, z] in Weltmetern auf 0,01 gerundet, Listen nach id sortiert, Unbekanntes bleibt):
##   {v: 1, map: {size, ground}, nodes[], roads[], houses[], faces[], lots[], landmarks[], plazas[], skywalks[],
##    tunnels[], bridges[], entrances[], districts: {cell, size, encoding, keys, data}}
##   node  {id, p, flags?: ["no_uturn", "no_crosswalk", "sharp"], fillet?: m (-1 = Vorgabe, 0 = eckig)}
##   road  {id, a, b, pts: [[x, z]…] (Stützpunkte ZWISCHEN a und b), sharp: [Index in pts], preset, w,
##          lanes: [a->b, b->a], walk: [links, rechts] bezogen auf a->b, lamps: Abstand m (0 = aus),
##          cross: [Ende a, Ende b] (1 = automatisch, 0 = aus), marks, seed}
##   house {id, p: Mitte der Grundfläche, yaw: Grad, size: [Breite an der Türwand, Höhe (0 = Vorgabe), Tiefe],
##          type, door: {side: 0 = lokal +Z, 1 = +X, 2 = −Z, 3 = −X, off}, roof: auto|walkable|none,
##          faction: ""|police|church|militia|unguided|syndicate, district: "" = Raster, seed,
##          anchor: {road, s: Bogenlänge auf centerline(road) ab a, side: +1 links / −1 rechts von a->b} oder {},
##          basement?: 0..2 Keller (fehlt = AUTO: nur mit city.underground.auto, sonst keiner – underground_plan.gd),
##          sealed?: "all" | [Seiten 0..3 wie door.side] – VERSIEGELTE Straßeneingänge (Etappe 4: statt der Tür eine Stahlplatte,
##          hinein nur durch Tunnel, Kellerkiosk oder Brücke; fehlt/[] = alle offen, vier Seiten = "all")}
##   face  {id, at: Punkt in der Fläche, fill: paved|ground|grass}  (Vorgabe: umschlossen = gepflastert)
##   DURCHGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“; gebaut von city_underground.gd, nur was hier steht):
##   tunnel   {id, a: {house, level: -1}, b: {house, level} | {entrance}, pts: [[x, z]…], width, style}
##   bridge   {id, a: {house, level}, b: {house, level}, pts: [[x, z], [x, z]], width, style, sign}
##   entrance {id, kind: cellar|plaza, p: [x, z], yaw, to: {house, level} | {tunnel}, sign}   (Etappe 3)
##            house = Haus-Kennung; level auf Platte öffentlich (-1/-2 = Keller), im Speicher nach MissionData.normalize
##            intern (28/29, levels.gd) – die Sammlungen werden hier nur durchgereicht. pts optional (fehlt = gerade
##            Verbindung der zugewandten Fassaden). Bewusst NICHT skywalks (reserviert für Straßen-Hochbrücken).
## Im Speicher: p/at als Vector2, pts als PackedVector2Array, sharp als PackedInt32Array, lanes/cross als Vector2i,
## walk als Vector2, size als Vector3, flags als Bitmaske.
##
## LINKS/RECHTS: Blick von oben (x nach rechts, z nach unten auf dem Bildschirm). Linke Normale von t = (x, z) ist
## (t.z, −t.x) – wer a->b fährt, hat walk.x links.

const DistrictMap = preload("res://scripts/world/freeform/district_map.gd")
const Districts = preload("res://scripts/data/districts.gd")
const Levels = preload("res://scripts/world/levels.gd")

## Das Modell der laufenden freien Karte (freeform_builder setzt es, Session.release_all leert es). null = Rasterstadt.
static var active = null
## SPIELFELD der laufenden freien Karte im SPIEL (x/z-Rechteck, siehe play_field). main.gd setzt es vor dem Stadtbau
## (FreeformRuntime.compute_play_field), deactivate/Session.release_all leert es. Leer = kein Feld: Rasterstadt, der
## Missionseditor (dort bleibt die ganze Karte bebaubar, das Feld ist nur ein Rahmen) und Tests ohne Mission.
static var field := Rect2()

const BASE_FREEFORM := "freeform"
const BASE_GRID := "grid"
const LAYOUT_VERSION := 1
## STRASSENSTAND der Karte (city.layout.road_v, Straßenumbau 2026-10-21): 2 = Vorgabe 9 m Fahrbahn / 5,5 m Gehweg. Fehlt
## der Schlüssel, gilt 1 (6 / 3,5) – tools/migrate_roads.py rechnet solche Karten EINMAL um und setzt 2. Neue leere Karten
## tragen 2 von Anfang an, sonst hielte das Werkzeug sie für alt (eine bewusst gezeichnete ALLEY 6/3,5 würde verbreitert).
## Unbekannte Layout-Schlüssel überleben _load/to_dict über extra – der Wert bleibt beim Speichern erhalten.
const ROAD_V_KEY := "road_v"
const ROAD_V := 2

## RNG-Salze der freien Stadt (im Baum geprüft unbenutzt; die Rasterstadt nutzt 9733 Block / 9743 city_edits).
## Jedes Element baut aus rng.seed = hash(Vector3i(seed, SALT, 0)) – nie aus dem Stadt-RNG.
const SALT_ROAD := 9851
const SALT_HOUSE := 9857
const SALT_DRESSING := 9859
const SALT_LOT := 9871
const SALT_LANDMARK := 9883

## STRASSENTYPEN. Phase 1 kennt nur STREET – das Aussehen der Rasterstadt seit dem Straßenumbau (2026-10-21, Nutzer:
## „straßen und gehwege werden breiter … häuser bleiben gleich groß“): 9 m Fahrbahn, je Richtung eine 4,5-m-Spur (Taxi
## 3,98 m breit), 5,5 m Gehweg (Parken am Rand braucht mindestens WALK_PARKING), Laternen alle 30 m, Zebrastreifen
## automatisch. Vorher 6 m / 3,5 m.
## Die Werte werden beim Zeichnen IN die Straße kopiert – ein späteres Umstellen der Vorgabe ändert alte Karten nicht
## (sie behalten w 6 / walk 3,5, bis sie umgerechnet werden). Der Editor (CITY › ROADS) setzt Fahrbahn und Gehweg je
## Strich (connect_stroke(…, fields)) und je Straße (update_road) frei: Fahrbahn ROAD_W_MIN..ROAD_W_MAX, Gehweg
## WALK_MIN..WALK_MAX.
## Regeln (Editor-Ampel, road_geometry.validate_stroke):
##   fillet          Bordsteinrundung an Kreuzungen (m); klein, damit Kreuzungen ~9 m statt 14 m tief werden
##   min_radius      kleinster Kurvenradius ohne Warnung – scharfe Ecken (Strg) werden darauf ausgerundet
##   red_radius      darunter faltet der Gehweg (ROT)
##   min_angle_*     spitzester Kreuzungswinkel (ROT / GELB)
##   mouth_gap_red   Abstand der Kreuzungsmünder (ROT, ~29,5 m Knoten zu Knoten bei 9 m) -> MERGE INTO JUNCTION
##   link_amber      kürzere Verbindungen stauen (nur ein Auto passt dazwischen)
##   grade_*         Steigung (GELB / ROT)
##   speed           Fahrtempo m/s
const PRESETS := {
	"street": {"w": 9.0, "lanes": Vector2i(1, 1), "walk": Vector2(5.5, 5.5), "lamps": 30.0, "cross": true,
		"marks": true, "fillet": 1.5, "min_radius": 12.0, "red_radius": 7.5, "min_angle_red": 20.0,
		"min_angle_amber": 30.0, "mouth_gap_red": 17.5, "link_amber": 40.0, "grade_amber": 0.08,
		"grade_red": 0.12, "speed": 13.0},
}
const DEFAULT_PRESET := "street"

## Karte und Einrasten
const MAP_SIZE := 990.0
const MAP_HALF := 495.0
const ROAD_BOUND := 482.0            # ±(495 − 10 − 3): Fahrbahn + Gehweg (4,5 + 5,5) + Rand bleiben auf der Karte
const NODE_SNAP := 4.0               # Endpunkt so nah an einem Knoten -> an den Knoten
const CENTER_SNAP_EXTRA := 1.0       # Endpunkt bis halbe Breite + 1 m neben einer Mittellinie -> T-Kreuzung
## MERGE INTO JUNCTION: so nah an einem Knoten -> in den Knoten statt daneben. = RoadGeometry.NODE_GAP_RED: Mündungsabstand
## mouth_gap_red 17,5 + zweimal (halbe Fahrbahn 4,5 + Ausrundung 1,5) – vorher 26 bei 6-m-Straßen
const MERGE_NODE_DIST := 29.5
const SPLIT_MIN := 1.0               # näher am Ende wird nicht geteilt, sondern der Endknoten genommen
const WALK_MIN := 2.0
const WALK_MAX := 8.0
## Gehweg so breit, sonst kein Parken an dieser Seite (= RoadGraph.PARK_WALK_MIN; vorher 3,5): Bulli 3,50 m + Laufstreifen
const WALK_PARKING := 5.0
## Fahrbahnbreite (update_road, _road_from, connect_stroke-Felder)
const ROAD_W_MIN := 3.0
const ROAD_W_MAX := 30.0
const LAMP_CHOICES := [0.0, 20.0, 30.0, 40.0]
const HOUSE_SNAP := 25.0             # Haus-Geist rastet an Straßen in dieser Nähe
const ANCHOR_DIST := 40.0            # Anker wandert höchstens so weit auf eine andere Straße

## SPIELFELD (siehe Abschnitt SPIELFELD unten). FIELD_MARGIN: Rand um den äußersten Inhalt (Gehweg-Hinterkante,
## Hauswand, Figur). 12 m = etwa der alte Straßenquerschnitt (6 m Fahrbahn + 2 · 3,5 m = 13 m; bewusst nicht mitgewachsen): hinter der
## letzten Häuserreihe bleibt eine Gasse zum Herumlaufen, für Deckung und Querschläger, aber keine Brache mehr. Dazu
## rundet das Feld nach außen auf das 6-m-Bodenraster (FIELD_CELL = Terrain.CELL) – jede Bodenzelle liegt dann ganz
## drin oder ganz draußen, der Boden muss am Feldrand nichts schneiden. Effektiv also 12–18 m.
const FIELD_MARGIN := 12.0
## Leere Karte (nur der Trupp am Ursprung): ein Feld von einer Blockkante der Rasterstadt (66 m), sonst stünde man in
## einer 30-m-Schachtel
const FIELD_MIN := 66.0
const FIELD_CELL := 6.0              # Terrain.CELL
const FIELD_ORIGIN := -498.0         # Terrain.HALF_EXTENT: Rasterlinien des Bodens liegen bei −498 + k · 6
const FIELD_LIMIT := 498.0           # äußerste Rasterlinie (Boden, Gelände)
## Wendehammer und Kreuzungen reichen an den Straßenenden über den Gehweg des Bandes hinaus (RoadGeometry.BULB_EXTRA
## 3 m + Ausrundung) – so viel mehr um jeden Knoten
const FIELD_NODE_EXTRA := 4.0
## Hausfläche (RoadFaces.PAD_MARGIN 1 m) und Rampe zurück aufs Gelände (Terrain.PAD_APRON 3 m) um den Grundriss
const FIELD_HOUSE_EXTRA := 3.0
## Original-Objekte der Mission: grob ihr halber Umfang (Brücken und Rampen sind größer, stehen aber an Straßen)
const FIELD_OBJECT_EXTRA := 4.0
const EMPTY_BOX := Rect2(0.0, 0.0, -1.0, -1.0)

## Abtaster der Mittellinie
const SAGITTA := 0.02                # höchstens 2 cm Abweichung zwischen Sehne und Kurve
const MAX_STEP := 3.0                # längstes Segment
const ARM_EXTRA := 6.0               # gerader Arm = geschätzter Rückversatz der Kreuzung + 6 m
const SETBACK_MAX := 30.0
const SHAPE_GAP := 18.0              # Formpunkte beim Teilen so weit vor/hinter dem Schnitt
const GRID_CELL := 16.0              # Raster für die Schnittsuche

## Knoten-Merker (im JSON als Wörter)
const FLAG_NO_UTURN := 1
const FLAG_NO_CROSSWALK := 2
const FLAG_SHARP := 4                # Grad 2: beim Verheilen wird der Knoten eine scharfe Ecke
const FLAG_NAMES := {"no_uturn": FLAG_NO_UTURN, "no_crosswalk": FLAG_NO_CROSSWALK, "sharp": FLAG_SHARP}

## Knotenarten – aus dem Grad abgeleitet, nie gespeichert
const KIND_ORPHAN := "orphan"
const KIND_END := "end"              # Grad 1: Sackgasse mit Wendehammer
const KIND_MERGED := "merged"        # Grad 2, gleiche Eigenschaften (Ankerknoten eines Rings)
const KIND_JOIN := "join"            # Grad 2, verschiedene Eigenschaften (Übergang)
const KIND_JUNCTION := "junction"    # Grad ≥ 3

const FILLS := ["paved", "ground", "grass"]
const ROOFS := ["auto", "walkable", "none"]
const FACTIONS := ["", "police", "church", "militia", "unguided", "syndicate"]
const GROUND_STYLES := ["concrete", "dirt", "asphalt_lot"]
const EXTRA_COLLECTIONS := ["lots", "landmarks", "plazas", "skywalks", "tunnels", "bridges", "entrances"]
## Durchgänge (Kopf, DURCHGÄNGE): unter EXTRA_COLLECTIONS durchgereicht, aber jeder Eintrag braucht eine eindeutige Kennung
## (city.underground.removed, Verweise eines Eingangs auf seinen Tunnel, Editor) – _load füllt fehlende auf
const PASSAGE_COLLECTIONS := ["tunnels", "bridges", "entrances"]
const DEFAULT_HOUSE_SIZE := Vector3(8.0, 0.0, 12.0)   # SHOP 8 x 12, Höhe aus Typ/Viertel

const LAYOUT_KEYS := ["v", "map", "nodes", "roads", "houses", "faces", "districts"]
const NODE_KEYS := ["id", "p", "flags", "fillet"]
const ROAD_KEYS := ["id", "a", "b", "pts", "sharp", "preset", "w", "lanes", "walk", "lamps", "cross", "marks", "seed"]
## "basement" (Keller 0..2) steht nur da, wenn es gesetzt ist – fehlt = AUTO (_house_from/_house_json); ebenso "sealed"
## (versiegelte Eingänge, fehlt = offen)
const HOUSE_KEYS := ["id", "p", "yaw", "size", "type", "door", "roof", "faction", "district", "seed", "anchor", "basement",
	"sealed"]
## Wert „alle Fronten versiegelt“ (= UndergroundPlan.SEALED_ALL)
const SEALED_ALL := "all"
const FACE_KEYS := ["id", "at", "fill"]

var map_size := MAP_SIZE
var ground_style := "concrete"
## Zählt jede Änderung über die Operationen hoch (Editor: Minikarte, Neubau-Prüfung)
var revision := 0
var nodes: Dictionary = {}           # id -> {id, p: Vector2, flags: int, fillet: float}
var roads: Dictionary = {}           # id -> {id, a, b, pts, sharp, preset, w, lanes, walk, lamps, cross, marks, seed}
var houses: Dictionary = {}          # id -> {id, p, yaw, size: Vector3, type, door, roof, faction, district, seed, anchor, basement?}
var faces: Array = []                # [{id, at: Vector2, fill}]
var districts: DistrictMap = null
## lots / landmarks / plazas / skywalks (Phase 2+), tunnels / bridges / entrances (Untergrund, Kopf) und unbekannte
## Schlüssel: unverändert durchgereicht
var extra: Dictionary = {}
## Kennungen, die außerhalb des Modells schon vergeben sind (Figuren, Zonen …) – der Editor füllt das, damit
## new_id() in der ganzen Mission eindeutig bleibt
var used_outside: Dictionary = {}

var _map_extra: Dictionary = {}
var _epoch := 0                      # interne Änderungszählung (Zwischenspeicher)
var _ends: Dictionary = {}           # Knoten -> [[road_id, am_anfang]]
var _ends_epoch := -1
var _sig_cache: Dictionary = {}
var _sig_epoch := -1
var _lines: Dictionary = {}          # road_id -> Line (gültig, solange die Signatur passt)
var _renamed: Dictionary = {}        # während einer Operation: verheilte Straße -> behaltene Kennung
var _changed := {"nodes": {}, "roads": {}, "houses": {}, "faces": false}
var _content_key := []               # [_epoch, revision] des zwischengespeicherten content_rect
var _content := EMPTY_BOX


func _init() -> void:
	districts = DistrictMap.nearest_seed()


# ==============================================================================
#  MITTELLINIE (Abtastung)
# ==============================================================================

## Abgetastete Mittellinie einer Straße (a -> b). span[k] = Kontrollabschnitt des Segments pts[k] -> pts[k+1]
## (Abschnitt i liegt zwischen Stützpunkt i und i+1 der Folge a, pts…, b); knot_s = Bogenlänge an jedem Stützpunkt
## (scharfe Ecke: Mitte des Ausrundungsbogens).
class Line:
	extends RefCounted
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var span := PackedInt32Array()
	var knot_s := PackedFloat32Array()
	var box := Rect2()
	var sig := 0

	func length() -> float:
		return cum[cum.size() - 1] if not cum.is_empty() else 0.0

	func push(p: Vector2, seg: int) -> void:
		if pts.is_empty():
			pts.append(p)
			cum.append(0.0)
			span.append(seg)
			return
		var d := pts[pts.size() - 1].distance_to(p)
		if d < 1e-4:
			return
		span[span.size() - 1] = seg
		pts.append(p)
		cum.append(cum[cum.size() - 1] + d)
		span.append(seg)

	func set_knot(i: int, s: float) -> void:
		if i >= 0 and i < knot_s.size():
			knot_s[i] = s

	func line_to(b: Vector2, seg: int) -> void:
		var a := pts[pts.size() - 1]
		var steps := maxi(1, ceili(a.distance_to(b) / MAX_STEP))
		for k in range(1, steps + 1):
			push(a.lerp(b, float(k) / steps), seg)

	## Kubisches Hermite-Stück, adaptiv unterteilt (Pfeilhöhe ≤ SAGITTA, Segment ≤ MAX_STEP)
	func hermite(p0: Vector2, m0: Vector2, p1: Vector2, m1: Vector2, seg: int) -> void:
		var steps := maxi(1, ceili(p0.distance_to(p1) / MAX_STEP))
		var u0 := 0.0
		var q0 := p0
		for k in range(1, steps + 1):
			var u1 := float(k) / steps
			var q1 := _h(p0, m0, p1, m1, u1)
			_refine(p0, m0, p1, m1, u0, q0, u1, q1, seg, 0)
			u0 = u1
			q0 = q1

	func _refine(p0: Vector2, m0: Vector2, p1: Vector2, m1: Vector2, u0: float, q0: Vector2, u1: float, q1: Vector2,
			seg: int, depth: int) -> void:
		var um := (u0 + u1) * 0.5
		var qm := _h(p0, m0, p1, m1, um)
		var dev := Geometry2D.get_closest_point_to_segment(qm, q0, q1).distance_to(qm)
		if depth < 12 and (dev > SAGITTA or q0.distance_to(q1) > MAX_STEP):
			_refine(p0, m0, p1, m1, u0, q0, um, qm, seg, depth + 1)
			_refine(p0, m0, p1, m1, um, qm, u1, q1, seg, depth + 1)
		else:
			push(q1, seg)

	static func _h(p0: Vector2, m0: Vector2, p1: Vector2, m1: Vector2, u: float) -> Vector2:
		var u2 := u * u
		var u3 := u2 * u
		return p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + m0 * (u3 - 2.0 * u2 + u) + p1 * (3.0 * u2 - 2.0 * u3) + m1 * (u3 - u2)

	## Ein LAUF: Knoten P mit vorgegebener Richtung am Anfang (t0) und Ende (t1), dazwischen die Tangenten des
	## centripetalen Catmull-Rom (Parameterabstand = Wurzel der Sehne: keine Schlaufen, keine Spitzen). seg/ci je
	## Knoten: Kontrollabschnitt und Stützpunkt-Index (−1 = eingefügter Knoten).
	func run(p: PackedVector2Array, seg: PackedInt32Array, ci: PackedInt32Array, t0: Vector2, t1: Vector2) -> void:
		var m := p.size()
		if m == 0:
			return
		if m == 1:
			set_knot(ci[0], length())
			return
		var dt := PackedFloat32Array()
		dt.resize(m - 1)
		for j in m - 1:
			dt[j] = maxf(sqrt(p[j].distance_to(p[j + 1])), 1e-3)
		var tg := PackedVector2Array()
		tg.resize(m)
		for j in range(1, m - 1):
			tg[j] = (p[j] - p[j - 1]) / dt[j - 1] - (p[j + 1] - p[j - 1]) / (dt[j - 1] + dt[j]) + (p[j + 1] - p[j]) / dt[j]
		for j in m - 1:
			set_knot(ci[j], length())
			var chord := p[j].distance_to(p[j + 1])
			var m0: Vector2 = t0 * chord if j == 0 else tg[j] * dt[j]
			var m1: Vector2 = t1 * chord if j == m - 2 else tg[j + 1] * dt[j]
			hermite(p[j], m0, p[j + 1], m1, seg[j])
		set_knot(ci[m - 1], length())

	## Ausrundung einer scharfen Ecke: Kreisbogen ab e_in (Richtung d_in) um den Winkel turn, Tangentenlänge tl.
	## Liefert die Bogenlänge an der Bogenmitte.
	func arc(e_in: Vector2, d_in: Vector2, tl: float, turn: float, seg_a: int, seg_b: int) -> float:
		var r := tl / tan(absf(turn) * 0.5)
		var center := e_in + d_in.rotated(signf(turn) * PI * 0.5) * r
		var a0 := (e_in - center).angle()
		var steps := maxi(2, ceili(r * absf(turn) / minf(MAX_STEP, sqrt(0.16 * maxf(r, 0.01)))))
		var half := steps >> 1
		var mid_s := length()
		for k in range(1, steps + 1):
			var ang := a0 + turn * float(k) / steps
			push(center + Vector2(cos(ang), sin(ang)) * r, seg_a if k <= half else seg_b)
			if k == half:
				mid_s = length()
		return mid_s

	func finish() -> void:
		if pts.is_empty():
			box = Rect2()
			return
		var b := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			b = b.expand(p)
		box = b

	func point_at(s: float) -> Vector2:
		if pts.size() < 2:
			return pts[0] if not pts.is_empty() else Vector2.ZERO
		var k := _seg_at(s)
		var seg_len := cum[k + 1] - cum[k]
		var f := (clampf(s, 0.0, length()) - cum[k]) / seg_len if seg_len > 1e-6 else 0.0
		return pts[k].lerp(pts[k + 1], clampf(f, 0.0, 1.0))

	func tangent_at(s: float) -> Vector2:
		if pts.size() < 2:
			return Vector2.RIGHT
		var k := _seg_at(s)
		return (pts[k + 1] - pts[k]).normalized()

	func _seg_at(s: float) -> int:
		return clampi(cum.bsearch(clampf(s, 0.0, length()), true) - 1, 0, pts.size() - 2)

	## Nächster Punkt der Linie: {s, point, tangent, distance, seg}
	func project(p: Vector2) -> Dictionary:
		if pts.size() < 2:
			var only := pts[0] if not pts.is_empty() else Vector2.ZERO
			return {"s": 0.0, "point": only, "tangent": Vector2.RIGHT, "distance": only.distance_to(p), "seg": 0}
		var best := INF
		var best_k := 0
		var best_q := pts[0]
		for k in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])
			var d := q.distance_squared_to(p)
			if d < best:
				best = d
				best_k = k
				best_q = q
		return {"s": cum[best_k] + pts[best_k].distance_to(best_q), "point": best_q,
			"tangent": (pts[best_k + 1] - pts[best_k]).normalized(), "distance": sqrt(best), "seg": best_k}


# ==============================================================================
#  ANLEGEN, LADEN, SPEICHERN
# ==============================================================================

static func is_freeform(city: Variant) -> bool:
	return city is Dictionary and str((city as Dictionary).get("base", "")) == BASE_FREEFORM


## Leere Karte für den Missionsabschnitt city.layout (NEW MISSION -> EMPTY GROUND)
static func empty_layout(ground := "concrete") -> Dictionary:
	var layout := {"v": LAYOUT_VERSION, "map": {"size": MAP_SIZE, "ground": ground if GROUND_STYLES.has(ground) else "concrete"},
		"nodes": [], "roads": [], "houses": [], "faces": []}
	for key: String in EXTRA_COLLECTIONS:
		layout[key] = []
	layout["districts"] = DistrictMap.nearest_seed().encode()
	layout[ROAD_V_KEY] = ROAD_V
	return layout


## Modell aus dem Stadtabschnitt einer Mission (liest city.layout). Tolerant: Fehlendes wird aufgefüllt, Kaputtes
## übersprungen (mit Warnung), Unbekanntes bleibt erhalten.
static func from_city(city: Dictionary):
	var model = new()
	var layout: Variant = city.get("layout", {})
	model._load(layout if layout is Dictionary else {})
	return model


## Der Missionsabschnitt city.layout (JSON-fertig: Arrays, gerundet, nach id sortiert)
func to_dict() -> Dictionary:
	var map := _map_extra.duplicate(true)
	map["size"] = map_size
	map["ground"] = ground_style
	var out := {"v": LAYOUT_VERSION, "map": map}
	var list: Array = []
	for id: String in _sorted(nodes):
		list.append(_node_json(nodes[id]))
	out["nodes"] = list
	list = []
	for id: String in _sorted(roads):
		list.append(_road_json(roads[id]))
	out["roads"] = list
	list = []
	for id: String in _sorted(houses):
		list.append(_house_json(houses[id]))
	out["houses"] = list
	var face_list: Array = []
	for face: Dictionary in faces:
		face_list.append(_face_json(face))
	face_list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x["id"]) < str(y["id"]))
	out["faces"] = face_list
	for key: String in EXTRA_COLLECTIONS:
		out[key] = (extra.get(key, []) as Array).duplicate(true) if extra.get(key) is Array else []
	for key: String in extra:
		if not out.has(key):
			out[key] = extra[key].duplicate(true) if (extra[key] is Array or extra[key] is Dictionary) else extra[key]
	out["districts"] = (districts if districts != null else DistrictMap.nearest_seed()).encode()
	return out


## Stadtabschnitt einer Mission auf diese Karte setzen (base + layout)
func write_to(city: Dictionary) -> void:
	city["base"] = BASE_FREEFORM
	city["layout"] = to_dict()


## Dieses Modell ist die laufende Karte: CityModel.active, Viertel aus dem Raster, keine Wahrzeichen der Rasterstadt.
## Gegenstück: deactivate() bzw. Session.release_all().
func activate() -> void:
	active = self
	Districts.position_override = districts.at_position
	Districts.freeform = true


static func deactivate() -> void:
	active = null
	field = Rect2()
	Districts.position_override = Callable()
	Districts.freeform = false


## Eigener Zufall je Element: gleicher Same + Salz = gleiches Aussehen, egal in welcher Reihenfolge gebaut wird
static func rng_for(seed: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(seed, salt, 0))
	return rng


## Neuer 31-Bit-Same (übersteht JSON als float ohne Rundung). Eigener Würfel – nie der Stadt-RNG.
static func new_seed() -> int:
	var dice := RandomNumberGenerator.new()
	dice.randomize()
	return 1 + int(dice.randi() % 0x7FFFFFFE)


## Nach direktem Ändern der Wörterbücher: Zwischenspeicher verwerfen, Revision hochzählen
func touch() -> void:
	revision += 1
	_touch()


## Seit dem letzten Aufruf geänderte Kennungen {nodes, roads, houses: PackedStringArray, faces: bool}
## (entfernte stehen mit drin – sie fehlen dann in nodes/roads/houses)
func take_changes() -> Dictionary:
	var out := {"nodes": PackedStringArray(_changed["nodes"].keys()), "roads": PackedStringArray(_changed["roads"].keys()),
		"houses": PackedStringArray(_changed["houses"].keys()), "faces": bool(_changed["faces"])}
	_changed = {"nodes": {}, "roads": {}, "houses": {}, "faces": false}
	return out


## Neue vierstellige Hex-Kennung, eindeutig im Modell und gegenüber used_outside
func new_id() -> String:
	var used := {}
	for key: String in used_outside:
		used[key] = true
	for face: Dictionary in faces:
		used[str(face.get("id", ""))] = true
	for key: String in EXTRA_COLLECTIONS:
		for entry: Variant in (extra.get(key, []) if extra.get(key) is Array else []):
			if entry is Dictionary:
				used[str((entry as Dictionary).get("id", ""))] = true
	var dice := RandomNumberGenerator.new()
	dice.randomize()
	for attempt in 4000:
		var id := "%04X" % (dice.randi() & 0xFFFF)
		if not used.has(id) and not nodes.has(id) and not roads.has(id) and not houses.has(id):
			return id
	for k in 0x10000:
		var id := "%04X" % k
		if not used.has(id) and not nodes.has(id) and not roads.has(id) and not houses.has(id):
			return id
	return "FFFF"


func _load(layout: Dictionary) -> void:
	var map: Dictionary = layout.get("map", {}) if layout.get("map") is Dictionary else {}
	for key: Variant in map:
		if str(key) != "size" and str(key) != "ground":
			_map_extra[key] = map[key]
	map_size = float(map.get("size", MAP_SIZE))
	ground_style = str(map.get("ground", "concrete"))
	for key: Variant in layout:
		if not LAYOUT_KEYS.has(str(key)):
			var value: Variant = layout[key]
			extra[str(key)] = value.duplicate(true) if (value is Array or value is Dictionary) else value
	for key: String in EXTRA_COLLECTIONS:
		if not (extra.get(key) is Array):
			extra[key] = []
	for raw: Variant in _list(layout, "nodes"):
		var node := _node_from(raw)
		if str(node["id"]) == "" or nodes.has(node["id"]):
			node["id"] = new_id()
		nodes[node["id"]] = node
	for raw: Variant in _list(layout, "roads"):
		var road := _road_from(raw)
		if not nodes.has(road["a"]) or not nodes.has(road["b"]):
			push_warning("Freie Karte: Straße %s ohne Knoten übersprungen" % road["id"])
			continue
		if str(road["id"]) == "" or roads.has(road["id"]) or nodes.has(road["id"]):
			road["id"] = new_id()
		roads[road["id"]] = road
	for raw: Variant in _list(layout, "houses"):
		var house := _house_from(raw)
		if str(house["id"]) == "" or houses.has(house["id"]) or roads.has(house["id"]) or nodes.has(house["id"]):
			house["id"] = new_id()
		houses[house["id"]] = house
	for raw: Variant in _list(layout, "faces"):
		var face := _face_from(raw)
		if str(face["id"]) == "":
			face["id"] = new_id()
		faces.append(face)
	_fix_passage_ids()   # nach Knoten, Straßen, Häusern und Flächen: new_id kennt dann alle Kennungen
	var raw_districts: Variant = layout.get("districts", {})
	districts = DistrictMap.decode(raw_districts if raw_districts is Dictionary else {})
	_touch()
	# Invarianten auch für Hand-bearbeitete Dateien: keine Schleifen, keine Waisen, keine Anker ins Leere
	_fix_loops(PackedStringArray(roads.keys()))
	_drop_orphans()
	for id: String in houses:
		var anchor: Dictionary = houses[id]["anchor"]
		if not anchor.is_empty() and not roads.has(str(anchor.get("road", ""))):
			houses[id]["anchor"] = {}
	_changed = {"nodes": {}, "roads": {}, "houses": {}, "faces": false}


# ==============================================================================
#  SPIELFELD
# ==============================================================================
# Nutzerwunsch 2026-09-30: „ermittle auch das spielfeld automatisch, die map soll so groß sein dass alle wege und
# gebäude drauf passen. im moment kann ich mit den agent in ein großes leeres feld laufen“.
# Vorher war JEDE freie Karte 990 x 990 m begehbarer Boden – gemessen auf DEAD END (Straßen über ~260 x 180 m):
# Hauptkomponente der Gehweg-Navigation 979.791 m², 5.509 Bodendreiecke, Gehweg-Backen 1,2–1,5 s.
# Jetzt ist das Spielfeld ein achsparalleles Rechteck um ALLES, was auf der Karte steht: Straßen samt Gehwegen,
# Wendehämmern und Kreuzungen, Häuser samt Hausfläche, Blockfüllungen, gemalte Flächen, Objekte und Stücke der Mission,
# Trupp, Figuren (mit Streifenpunkten), Waffen und Zonen – plus FIELD_MARGIN, aufs Bodenraster gerundet. Ein Rechteck
# statt einer Hülle: Kamera, Minikarte, Mauer und Backraum der Navigation werden damit trivial, und eine Stadt ist
# fast immer rechteckig genug. Das Spiel baut nur im Feld begehbaren Boden (freeform_ground: Saum + Mauer dahinter),
# Kamera und Minikarte bleiben drin. Der Editor rechnet DASSELBE live (editor_city_live.update_field) und zeigt es als
# Rahmen – er selbst baut weiter die ganze Karte, damit man überall zeichnen kann; das Feld wächst mit.

## Hüllrechteck des gezeichneten Inhalts (Straßen mit Gehwegen, Enden, Häuser, Blockfüllungen, spätere Sammlungen).
## EMPTY_BOX (Breite < 0) ohne Inhalt. Zwischengespeichert bis zur nächsten Änderung – der Editor fragt es mehrmals je
## Sekunde, die Mittellinien liegen ohnehin im Zwischenspeicher (line_of).
func content_rect() -> Rect2:
	var key := [_epoch, revision]
	if key == _content_key:
		return _content
	var box := EMPTY_BOX
	for id: String in roads:
		var r: Dictionary = roads[id]
		var reach := _outer_offset(r)
		var line := line_of(id)
		if not line.pts.is_empty():
			box = union_box(box, line.box.grow(reach))
		for end: String in ["a", "b"]:
			var node: Variant = nodes.get(str(r[end]))
			if node is Dictionary:
				box = union_box(box, Rect2((node as Dictionary)["p"], Vector2.ZERO).grow(reach + FIELD_NODE_EXTRA))
	for id: String in houses:
		box = union_box(box, house_box(houses[id]).grow(FIELD_HOUSE_EXTRA))
	for face: Dictionary in faces:
		box = union_box(box, Rect2(face["at"], Vector2.ZERO))
	for key_name: String in EXTRA_COLLECTIONS:
		var list: Variant = extra.get(key_name)
		if list is Array:
			for entry: Variant in list:
				if entry is Dictionary:
					box = union_box(box, _entry_box(entry))
	_content_key = key
	_content = box
	return box


## Grundriss eines Hauses als Weltrechteck (Häuser stehen in 90°-Stufen; dieselbe Rechnung wie RoadGeometry.house_rect:
## die Türwand trägt die Breite size.x)
static func house_box(h: Dictionary) -> Rect2:
	var p := _v2(h.get("p"), Vector2.ZERO)
	var size := _v3(h.get("size"), DEFAULT_HOUSE_SIZE)
	var front := clampf(size.x, 3.4, 200.0)
	var depth := clampf(size.z, 2.6, 200.0)
	var door: Variant = h.get("door", {})
	var side := int((door as Dictionary).get("side", 0)) if door is Dictionary else 0
	var world_side := posmod(side + posmod(roundi(float(h.get("yaw", 0.0)) / 90.0), 4), 4)
	var ext := Vector2(front, depth) if world_side % 2 == 0 else Vector2(depth, front)
	return Rect2(p - ext * 0.5, ext)


## Hüllrechteck dessen, was die MISSION auf die Karte stellt: Objekte und Stücke (city.objects/props), Trupp, Figuren
## samt Streifenpunkten, Waffen, Zonen samt Radius. Zwischensequenzen nicht – eine Kamera darf auch von außen schauen.
static func mission_rect(city: Dictionary, mission: Dictionary) -> Rect2:
	var box := EMPTY_BOX
	for entry: Variant in _array(city.get("objects")):
		if entry is Dictionary:
			box = union_box(box, _pos_box(entry, FIELD_OBJECT_EXTRA))
	for entry: Variant in _array(city.get("props")):
		if entry is Dictionary:
			box = union_box(box, _pos_box(entry, 1.0))
	for key: String in ["squad", "items"]:
		for entry: Variant in _array(mission.get(key)):
			if entry is Dictionary:
				box = union_box(box, _pos_box(entry, 0.5))
	for unit: Variant in _array(mission.get("units")):
		if not (unit is Dictionary):
			continue
		box = union_box(box, _pos_box(unit, 0.5))
		var patrol: Variant = (unit as Dictionary).get("patrol")
		if patrol is Dictionary:
			for point: Variant in _array((patrol as Dictionary).get("points")):
				if point is Dictionary:
					box = union_box(box, _pos_box(point, 0.5))
	for zone: Variant in _array(mission.get("zones")):
		if zone is Dictionary:
			box = union_box(box, _pos_box(zone, float((zone as Dictionary).get("radius", 6.0))))
	return box


## Hüllrechteck der gemalten Flächen (surface_paint.gd: side x side Byte-Zellen zu cell Metern ab −half). Je Zeile
## nativ gezählt und gesucht (PackedByteArray.count/find), kein Durchlauf über die 245.000 Zellen in GDScript.
static func painted_rect(cells: PackedByteArray, side: int, cell: float, half: float) -> Rect2:
	if side <= 0 or cells.size() != side * side or cells.count(0) == cells.size():
		return EMPTY_BOX
	var box := EMPTY_BOX
	for j in side:
		var row := cells.slice(j * side, (j + 1) * side)
		if row.count(0) == side:
			continue
		var first := side
		var last := -1
		for kind in range(1, 4):
			var at := row.find(kind)
			if at >= 0:
				first = mini(first, at)
				last = maxi(last, row.rfind(kind))
		if last < 0:
			continue
		box = union_box(box, Rect2(-half + first * cell, -half + j * cell, (last - first + 1) * cell, cell))
	return box


## DAS SPIELFELD: Inhalt des Modells + Mission + gemalte Flächen (paint_box, siehe painted_rect), um FIELD_MARGIN
## gewachsen, mindestens FIELD_MIN, nach außen aufs 6-m-Bodenraster gerundet, höchstens die alte Kartenkante.
static func play_field(model, city: Dictionary, mission: Dictionary, paint_box := EMPTY_BOX) -> Rect2:
	var box: Rect2 = model.content_rect() if model != null else EMPTY_BOX
	box = union_box(box, mission_rect(city, mission))
	box = union_box(box, paint_box)
	return field_around(box)


## Feld um ein Inhaltsrechteck (EMPTY_BOX = nichts da: FIELD_MIN um den Ursprung)
static func field_around(content: Rect2) -> Rect2:
	var box := content.grow(FIELD_MARGIN) if content.size.x >= 0.0 else Rect2(Vector2.ZERO, Vector2.ZERO)
	var center := box.get_center()
	if box.size.x < FIELD_MIN:
		box = Rect2(center.x - FIELD_MIN * 0.5, box.position.y, FIELD_MIN, box.size.y)
	if box.size.y < FIELD_MIN:
		box = Rect2(box.position.x, center.y - FIELD_MIN * 0.5, box.size.x, FIELD_MIN)
	var x0 := clampf(FIELD_ORIGIN + floorf((box.position.x - FIELD_ORIGIN) / FIELD_CELL) * FIELD_CELL, -FIELD_LIMIT, FIELD_LIMIT)
	var z0 := clampf(FIELD_ORIGIN + floorf((box.position.y - FIELD_ORIGIN) / FIELD_CELL) * FIELD_CELL, -FIELD_LIMIT, FIELD_LIMIT)
	var x1 := clampf(FIELD_ORIGIN + ceilf((box.end.x - FIELD_ORIGIN) / FIELD_CELL) * FIELD_CELL, -FIELD_LIMIT, FIELD_LIMIT)
	var z1 := clampf(FIELD_ORIGIN + ceilf((box.end.y - FIELD_ORIGIN) / FIELD_CELL) * FIELD_CELL, -FIELD_LIMIT, FIELD_LIMIT)
	return Rect2(x0, z0, maxf(x1 - x0, FIELD_CELL), maxf(z1 - z0, FIELD_CELL))


## Vereinigung zweier Hüllrechtecke, EMPTY_BOX (Breite < 0) zählt nicht
static func union_box(a: Rect2, b: Rect2) -> Rect2:
	if b.size.x < 0.0:
		return a
	if a.size.x < 0.0:
		return b
	return a.merge(b)


static func _array(value: Variant) -> Array:
	return value if value is Array else []


## Punkt "pos" ([x, y, z] oder Vector3) eines Missionseintrags, um reach gewachsen – EMPTY_BOX ohne Lage
static func _pos_box(entry: Dictionary, reach: float) -> Rect2:
	var pos: Variant = entry.get("pos")
	var p := Vector2.INF
	if pos is Vector3:
		p = Vector2((pos as Vector3).x, (pos as Vector3).z)
	elif pos is Array and (pos as Array).size() >= 3:
		p = Vector2(float(pos[0]), float(pos[2]))
	elif pos is Array and (pos as Array).size() == 2:
		p = Vector2(float(pos[0]), float(pos[1]))
	if p == Vector2.INF or not p.is_finite():
		return EMPTY_BOX
	return Rect2(p, Vector2.ZERO).grow(maxf(reach, 0.0))


## DURCHGÄNGE (Kopf): nur Wörterbücher bleiben, jedes mit eigener, nicht leerer Kennung (doppelte und fehlende bekommen
## eine neue – die erste gleichnamige behält ihre). Die Kennungen anderer Sammlungen zählen über new_id mit.
func _fix_passage_ids() -> void:
	var seen := {}
	for key: String in PASSAGE_COLLECTIONS:
		var kept: Array = []
		for entry: Variant in extra[key]:
			if not (entry is Dictionary):
				continue
			var id := str((entry as Dictionary).get("id", ""))
			if id == "" or seen.has(id):
				id = new_id()
				(entry as Dictionary)["id"] = id
			seen[id] = true
			kept.append(entry)
		extra[key] = kept


## Eintrag einer späteren Sammlung (lots/landmarks/plazas/skywalks, tunnels/bridges/entrances): alle Punkte, die er trägt
## (p, at, pts, poly)
static func _entry_box(entry: Dictionary) -> Rect2:
	var box := EMPTY_BOX
	for key: String in ["p", "at"]:
		if entry.has(key):
			var v := _v2(entry[key], Vector2.INF)
			if v != Vector2.INF:
				box = union_box(box, Rect2(v, Vector2.ZERO))
	for key: String in ["pts", "poly"]:
		for v: Vector2 in _pts(entry.get(key)):
			box = union_box(box, Rect2(v, Vector2.ZERO))
	return box


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## Stützpunkte einer Straße: a, pts…, b
func controls(road_id: String) -> PackedVector2Array:
	var r: Dictionary = roads[road_id]
	var c := PackedVector2Array([nodes[r["a"]]["p"]])
	c.append_array(r["pts"])
	c.append(nodes[r["b"]]["p"])
	return c


## Abgetastete Mittellinie a..b (einschließlich), höchstens 3 m je Segment, 2 cm Pfeilhöhe. Gerade Arme an
## Kreuzungen und Sackgassen (geschätzter Rückversatz + 6 m), glatt durch Knoten vom Grad 2, scharfe Ecken auf den
## Mindestradius ausgerundet.
func centerline(road_id: String) -> PackedVector2Array:
	if not roads.has(road_id):
		return PackedVector2Array()
	return line_of(road_id).pts


## Die ganze abgetastete Linie (pts, cum, span, knot_s, box, point_at, tangent_at, project) – zwischengespeichert,
## solange signature("road", id) gleich bleibt
func line_of(road_id: String) -> Line:
	var sig := _road_sig(road_id)
	var cached: Variant = _lines.get(road_id)
	if cached != null and (cached as Line).sig == sig:
		return cached
	var r: Dictionary = roads[road_id]
	var line := _sample(controls(road_id), _sharp_set(r), _end_frame(road_id, true), _end_frame(road_id, false),
		_min_radius(r))
	line.sig = sig
	_lines[road_id] = line
	return line


func road_length(road_id: String) -> float:
	return line_of(road_id).length() if roads.has(road_id) else 0.0


## Punkt und Richtung (a -> b) bei Bogenlänge s: {point, tangent, left} – left = linke Normale
func point_at(road_id: String, s: float) -> Dictionary:
	if not roads.has(road_id):
		return {}
	var line := line_of(road_id)
	var t := line.tangent_at(s)
	return {"point": line.point_at(s), "tangent": t, "left": Vector2(t.y, -t.x)}


## Straßen an einem Knoten
func roads_at(node_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	for end: Array in _ends_of(node_id):
		if not out.has(end[0]):
			out.append(end[0])
	return out


func degree(node_id: String) -> int:
	return _ends_of(node_id).size()


func node_kind(node_id: String) -> String:
	var ends := _ends_of(node_id)
	match ends.size():
		0:
			return KIND_ORPHAN
		1:
			return KIND_END
		2:
			if ends[0][0] != ends[1][0]:
				var o1 := _oriented(ends[0][0], not ends[0][1])
				var o2 := _oriented(ends[1][0], ends[1][1])
				if not _same_attrs(o1, o2):
					return KIND_JOIN
			return KIND_MERGED
	return KIND_JUNCTION


## Nächster Knoten bis max_dist – "" wenn keiner
func nearest_node(p: Vector2, max_dist: float) -> String:
	var best := ""
	var best_d := max_dist
	for id: String in nodes:
		var d: float = (nodes[id]["p"] as Vector2).distance_to(p)
		if d <= best_d:
			best_d = d
			best = id
	return best


## Nächste Mittellinie bis max_dist: {road, s, point, tangent, side (+1 links / −1 rechts von a->b), distance} oder {}
func nearest_road(p: Vector2, max_dist := 40.0) -> Dictionary:
	return _nearest_among(p, PackedStringArray(), max_dist)


## Abtastung eines noch nicht eingefügten Strichs (Vorschau im Editor) – freie Enden, keine Arme
func sample_stroke(pts: PackedVector2Array, sharp: PackedInt32Array, preset := DEFAULT_PRESET) -> PackedVector2Array:
	if pts.size() < 2:
		return pts
	var corner := {}
	for i in sharp:
		if i > 0 and i < pts.size() - 1:
			corner[i] = true
	var info: Dictionary = PRESETS.get(preset, PRESETS[DEFAULT_PRESET])
	return _sample(pts, corner, _free_frame(pts, true), _free_frame(pts, false), float(info["min_radius"])).pts


## Signatur eines Elements: gleich = gleiches Ergebnis beim Bauen. kind: "road" (Eigenschaften, Stützpunkte, Lage
## der Knoten und die Endrahmen – also auch Nachbarn, die Arme oder Glättung ändern), "node" (Knoten + Signaturen
## aller angeschlossenen Straßen), "house", "face", "districts" (id egal). 0 = unbekannt.
func signature(kind: String, id: String) -> int:
	match kind:
		"road":
			return _road_sig(id) if roads.has(id) else 0
		"node":
			if not nodes.has(id):
				return 0
			var node: Dictionary = nodes[id]
			var parts: Array = [node["p"], node["flags"], node["fillet"]]
			var ends := _ends_of(id).duplicate()
			ends.sort_custom(func(x: Array, y: Array) -> bool: return str(x[0]) + str(x[1]) < str(y[0]) + str(y[1]))
			for end: Array in ends:
				parts.append([end[0], end[1], _road_sig(end[0])])
			return hash(parts)
		"house":
			return hash(JSON.stringify(_house_json(houses[id]), "", true)) if houses.has(id) else 0
		"face":
			for face: Dictionary in faces:
				if str(face["id"]) == id:
					return hash(JSON.stringify(_face_json(face), "", true))
			return 0
		"districts":
			return hash(districts.cells) if districts != null else 0
	return 0


## Häuser, deren Anker auf einer dieser Straßen liegt (Neu-Einrasten, Verlustliste im Editor)
func houses_anchored_to(road_ids: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in _sorted(houses):
		var anchor: Dictionary = houses[id]["anchor"]
		if not anchor.is_empty() and road_ids.has(str(anchor.get("road", ""))):
			out.append(id)
	return out


## Ankerstelle eines Hauses auf seiner Straße: {road, s, side, point, tangent, left} oder {} (frei gesetzt)
func anchor_frame(house_id: String) -> Dictionary:
	if not houses.has(house_id):
		return {}
	var anchor: Dictionary = houses[house_id]["anchor"]
	var road_id := str(anchor.get("road", ""))
	if not roads.has(road_id):
		return {}
	var s := clampf(float(anchor.get("s", 0.0)), 0.0, road_length(road_id))
	var out := point_at(road_id, s)
	out["road"] = road_id
	out["s"] = s
	out["side"] = int(anchor.get("side", 1))
	return out


# ==============================================================================
#  STRASSEN ÄNDERN
# ==============================================================================

## Einen gezeichneten Strich einfügen. pts = die geklickten Punkte, sharp = Indizes in pts mit Strg (scharfe Ecke).
## Enden rasten an Knoten (snap) oder an Mittellinien (halbe Breite + 1 m: T-Kreuzung); endet der Strich auf seinem
## Anfang, wird er ein Ring. Kreuzt er Straßen oder sich selbst, werden beide an der Stelle geteilt (X-Kreuzung).
## merge = true (Editor: MERGE INTO JUNCTION): neue Kreuzungen näher als MERGE_NODE_DIST an einem Knoten laufen IN
## diesen Knoten. Danach wird geheilt (Grad-2-Knoten), Waisen verschwinden, Häuser-Anker wandern mit.
## fields: Querschnitt der NEUEN Straßen statt der Vorgabe – {"w": Fahrbahn m, "walk": Vector2(links, rechts) m}
## (Editor CITY › ROADS: Regler ROAD / SIDEWALKS); geteilte vorhandene Straßen behalten ihren eigenen.
## Liefert {nodes: Knoten entlang des Strichs, roads: die Straßen, die ihn jetzt tragen, merged: vorhandene
## Knoten, an die er angeschlossen wurde}. Ein Rückgängig-Schritt = ein Aufruf (der Editor schnappt vorher).
func connect_stroke(pts: PackedVector2Array, sharp: PackedInt32Array, preset: String, snap := NODE_SNAP,
		merge := false, fields := {}) -> Dictionary:
	var result := {"nodes": PackedStringArray(), "roads": PackedStringArray(), "merged": PackedStringArray()}
	if not PRESETS.has(preset):
		preset = DEFAULT_PRESET
	_renamed = {}
	# 1. Säubern: Doppelklicks fallen weg, der Ecken-Merker wandert mit
	var ctrl := PackedVector2Array()
	var corner := {}
	for i in pts.size():
		var p := _rv(pts[i])
		if ctrl.is_empty() or p.distance_to(ctrl[ctrl.size() - 1]) >= 0.5:
			ctrl.append(p)
		if sharp.has(i):
			corner[ctrl.size() - 1] = true
	if ctrl.size() < 2:
		return result
	var reach := maxf(snap, MERGE_NODE_DIST) if merge else snap
	# 2. Enden einrasten
	var head := _snap_end(ctrl[0], snap, reach, merge)
	var closed := ctrl.size() >= 3 and ctrl[ctrl.size() - 1].distance_to(ctrl[0]) < snap
	var tail := head if closed else _snap_end(ctrl[ctrl.size() - 1], snap, reach, merge)
	ctrl[0] = head["point"]
	ctrl[ctrl.size() - 1] = tail["point"]
	if ctrl.size() == 2 and ctrl[0].distance_to(ctrl[1]) < 1.0:
		return result
	if not closed and head["node"] != "" and head["node"] == tail["node"] and ctrl.size() < 3:
		return result
	# 3. Kreuzungen mit dem Bestand und mit sich selbst
	var info: Dictionary = PRESETS[preset]
	var line := _sample(ctrl, _inner(corner, ctrl.size()), _free_frame(ctrl, true), _free_frame(ctrl, false),
		float(info["min_radius"]))
	var total := line.length()
	var raw_hits := _crossings(line)
	var dropped_pairs := {}
	for hit: Dictionary in raw_hits:
		if float(hit["s"]) < 1.0 or float(hit["s"]) > total - 1.0:
			if int(hit["pair"]) >= 0:
				dropped_pairs[hit["pair"]] = true
	var hits: Array = []
	for hit: Dictionary in raw_hits:
		if float(hit["s"]) < 1.0 or float(hit["s"]) > total - 1.0 or dropped_pairs.has(hit["pair"]):
			continue
		hit["node"] = ""
		if str(hit["road"]) != "":
			var near := nearest_node(hit["point"], reach)
			if near != "":
				hit["node"] = near
				hit["point"] = nodes[near]["p"]
		hits.append(hit)
	hits.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["s"]) < float(y["s"]))
	# Doppelte Treffer (Straßen, die sich im selben Knoten treffen; Segmentgrenzen) zusammenfassen
	var stops: Array = []
	for hit: Dictionary in hits:
		if not stops.is_empty():
			var last: Dictionary = stops[stops.size() - 1]
			var same_node: bool = str(hit["node"]) != "" and hit["node"] == last["node"]
			var same_spot: bool = int(hit["pair"]) < 0 and int(last["pair"]) < 0 and float(hit["s"]) - float(last["s"]) < 1.0
			if same_node or same_spot:
				continue
		if str(hit["node"]) != "" and (hit["node"] == head["node"] or hit["node"] == tail["node"]) \
				and minf(float(hit["s"]), total - float(hit["s"])) < 2.0 * reach:
			continue   # der Strich läuft durch seinen eigenen Endknoten: kein Zwischenhalt
		stops.append(hit)
	# 4. Knoten auflösen: vorhandene nehmen, Straßen teilen, Selbstkreuzungen einmal anlegen
	var family := {}
	var merged := {}
	var head_node := _resolve_end(head, family, merged)
	var stop_nodes: Array = [head_node]
	var pair_nodes := {}
	for hit: Dictionary in stops:
		var nid := ""
		if str(hit["node"]) != "":
			nid = hit["node"]
			merged[nid] = true
		elif str(hit["road"]) != "":
			nid = _split_family(family, hit["road"], hit["point"])
		elif pair_nodes.has(hit["pair"]):
			nid = pair_nodes[hit["pair"]]
		else:
			nid = _new_node(hit["point"])
			pair_nodes[hit["pair"]] = nid
		stop_nodes.append(nid)
	var tail_node := head_node if closed else _resolve_end(tail, family, merged)
	stop_nodes.append(tail_node)
	# 5. Den Strich an den Halten zerschneiden und die Stücke als Straßen anlegen
	var cuts: Array = []
	for k in stops.size():
		cuts.append({"s": stops[k]["s"], "p": nodes[stop_nodes[k + 1]]["p"]})
	var pieces := _cut_controls(ctrl, _inner(corner, ctrl.size()), line, cuts)
	var created := PackedStringArray()
	for k in pieces.size():
		var a: String = stop_nodes[k]
		var b: String = stop_nodes[k + 1]
		var piece: PackedVector2Array = pieces[k]["ctrl"]
		var interior := piece.slice(1, piece.size() - 1)
		if a == b and interior.size() < 2:
			continue   # Nullstück: zwei Halte im selben Knoten
		if a != b and interior.is_empty() and (nodes[a]["p"] as Vector2).distance_to(nodes[b]["p"]) < 0.5:
			continue
		var road := _new_road(a, b, interior, _to_interior(pieces[k]["sharp"]), preset)
		_apply_cross_section(road, fields)
		roads[road["id"]] = road
		created.append(road["id"])
		_mark("roads", road["id"])
	_touch()
	# Scharfe Ecke genau am Anschluss: bleibt beim Verheilen eine Ecke
	if corner.has(0) and str(head["node"]) != "" and nodes.has(head_node):
		nodes[head_node]["flags"] = int(nodes[head_node]["flags"]) | FLAG_SHARP
	if corner.has(ctrl.size() - 1) and str(tail["node"]) != "" and nodes.has(tail_node):
		nodes[tail_node]["flags"] = int(nodes[tail_node]["flags"]) | FLAG_SHARP
	# 6. Aufräumen: Schleifen verankern, Grad-2-Knoten heilen, Waisen weg
	created.append_array(_fix_loops(created))
	var touched := {}
	for nid: String in stop_nodes:
		touched[nid] = true
	for nid: String in touched:
		_heal(nid)
	_drop_orphans()
	# Ergebnis über Umbenennungen beim Heilen hinweg
	var out_roads := PackedStringArray()
	for id: String in created:
		var final_id := _resolve(id)
		if roads.has(final_id) and not out_roads.has(final_id):
			out_roads.append(final_id)
	var out_nodes := PackedStringArray()
	for nid: String in stop_nodes:
		if nodes.has(nid) and not out_nodes.has(nid):
			out_nodes.append(nid)
	var out_merged := PackedStringArray()
	for nid: String in merged:
		if nodes.has(nid):
			out_merged.append(nid)
	result["roads"] = out_roads
	result["nodes"] = out_nodes
	result["merged"] = out_merged
	revision += 1
	return result


## Straße an der Stelle teilen, die at am nächsten liegt. Liefert den Knoten dort (einen vorhandenen Endknoten,
## wenn at näher als SPLIT_MIN an einem Ende liegt). Die erste Hälfte behält Kennung und Samen.
func split_road(road_id: String, at: Vector2) -> String:
	if not roads.has(road_id):
		return ""
	_renamed = {}
	var pr := line_of(road_id).project(at)
	var res := _split_at(road_id, float(pr["s"]))
	revision += 1
	return res[0]


## Straße löschen. Übrig gebliebene Grad-2-Knoten heilen, Waisen verschwinden, verankerte Häuser wandern auf die
## nächste Straße (oder werden frei) – gelöscht wird nie eins. Liefert alle Straßen, deren Form sich geändert haben
## kann, dazu die gelöschte(n) – die fehlen dann in roads.
func remove_road(road_id: String) -> PackedStringArray:
	var changed := {}
	if not roads.has(road_id):
		return PackedStringArray()
	_renamed = {}
	var r: Dictionary = roads[road_id]
	var ends := [str(r["a"]), str(r["b"])]
	_erase_road(road_id)
	changed[road_id] = true
	_touch()
	for nid: String in ends:
		for other: String in roads_at(nid):
			changed[other] = true
		var kept := _heal(nid)
		if kept != "":
			changed[kept] = true
	_drop_orphans()
	for id: String in _renamed:
		changed[id] = true
	_reanchor_houses(PackedStringArray(changed.keys()), PackedStringArray())
	revision += 1
	return _final_ids(changed)


## Knoten verschieben (Editor: Knotengriff ziehen). Liefert die Straßen, deren Mittellinie sich ändern kann: die
## angeschlossenen und deren Nachbarn an den anderen Enden (Arme und Glättung hängen an den Richtungen).
func move_node(node_id: String, p: Vector2) -> PackedStringArray:
	if not nodes.has(node_id):
		return PackedStringArray()
	nodes[node_id]["p"] = _rv(p)
	_touch()
	_mark("nodes", node_id)
	var changed := {}
	for rid: String in roads_at(node_id):
		changed[rid] = true
		var r: Dictionary = roads[rid]
		for far: String in [str(r["a"]), str(r["b"])]:
			for other: String in roads_at(far):
				changed[other] = true
	for rid: String in changed:
		_mark("roads", rid)
	revision += 1
	return PackedStringArray(changed.keys())


## Knoten drop in keep aufgehen lassen (Knoten auf Knoten fallen lassen, MERGE INTO JUNCTION). Eine Straße
## zwischen beiden wird zur Schleife: kurz oder ohne Form -> weg, sonst bekommt sie einen Ankerknoten.
func merge_nodes(keep: String, drop: String) -> void:
	if keep == drop or not nodes.has(keep) or not nodes.has(drop):
		return
	_renamed = {}
	var affected := {}
	for end: Array in _ends_of(drop).duplicate():
		var r: Dictionary = roads[end[0]]
		r[("a" if end[1] else "b")] = keep
		affected[end[0]] = true
	nodes.erase(drop)
	_mark("nodes", drop)
	_mark("nodes", keep)
	_touch()
	var loops := PackedStringArray()
	for end: Array in _ends_of(keep):
		var r: Dictionary = roads[end[0]]
		if r["a"] == r["b"] and not loops.has(end[0]):
			loops.append(end[0])
	var keep_loops := PackedStringArray()
	for rid: String in loops:
		if (roads[rid]["pts"] as PackedVector2Array).size() < 2 or road_length(rid) < 2.0 * MERGE_NODE_DIST:
			_erase_road(rid)
			affected[rid] = true
		else:
			keep_loops.append(rid)
	_touch()
	for rid: String in _fix_loops(keep_loops):
		affected[rid] = true
	for rid: String in roads_at(keep):
		affected[rid] = true
	_heal(keep)
	_drop_orphans()
	for id: String in _renamed:
		affected[id] = true
	for rid: String in affected:
		_mark("roads", rid)
	_reanchor_houses(PackedStringArray(affected.keys()), PackedStringArray())
	revision += 1


## Eigenschaften einer Straße ändern (Inspektor: walk, lamps, cross, marks; Formgriffe: pts, sharp; preset kopiert
## dessen Werte zuerst). a/b/id bleiben. Gleiche Eigenschaften wie ein Grad-2-Nachbar -> die beiden verheilen.
## Liefert die Straßen, deren Form sich geändert haben kann (Kennungen nach dem Heilen).
func update_road(road_id: String, fields: Dictionary) -> PackedStringArray:
	if not roads.has(road_id):
		return PackedStringArray()
	_renamed = {}
	var r: Dictionary = roads[road_id]
	if fields.has("preset") and PRESETS.has(str(fields["preset"])):
		var info: Dictionary = PRESETS[str(fields["preset"])]
		r["preset"] = str(fields["preset"])
		r["w"] = float(info["w"])
		r["lanes"] = info["lanes"]
		r["walk"] = info["walk"]
		r["lamps"] = float(info["lamps"])
		r["cross"] = Vector2i(1, 1) if bool(info["cross"]) else Vector2i.ZERO
		r["marks"] = bool(info["marks"])
	for key: String in fields:
		match key:
			"id", "a", "b", "preset":
				pass
			"pts":
				var pts := _pts(fields["pts"])
				r["pts"] = pts
				if not fields.has("sharp"):
					r["sharp"] = _clean_sharp(r["sharp"], pts.size())
			"sharp":
				r["sharp"] = _clean_sharp(_ints(fields["sharp"]), (r["pts"] as PackedVector2Array).size())
			"w":
				r["w"] = clampf(float(fields["w"]), ROAD_W_MIN, ROAD_W_MAX)
			"lanes":
				r["lanes"] = _v2i(fields["lanes"], r["lanes"]).clamp(Vector2i.ZERO, Vector2i(4, 4))
			"walk":
				var walk := _v2(fields["walk"], r["walk"])
				r["walk"] = Vector2(clampf(walk.x, WALK_MIN, WALK_MAX), clampf(walk.y, WALK_MIN, WALK_MAX))
			"lamps":
				r["lamps"] = maxf(float(fields["lamps"]), 0.0)
			"cross":
				r["cross"] = _v2i(fields["cross"], r["cross"]).clamp(Vector2i.ZERO, Vector2i.ONE)
			"marks":
				r["marks"] = bool(fields["marks"])
			"seed":
				r["seed"] = int(fields["seed"])
			_:
				r[key] = fields[key]   # künftige Schlüssel laufen durch
	_touch()
	var changed := {road_id: true}
	for nid: String in [str(r["a"]), str(r["b"])]:
		for other: String in roads_at(nid):
			changed[other] = true
	for nid: String in [str(r["a"]), str(r["b"])]:
		var kept := _heal(nid)
		if kept != "":
			changed[kept] = true
	for id: String in _renamed:
		changed[id] = true
	for rid: String in changed:
		_mark("roads", rid)
	_reanchor_houses(PackedStringArray(_renamed.keys()), PackedStringArray())
	revision += 1
	return _final_ids(changed)


## STRAIGHTEN: alle Zwischenpunkte weg
func straighten_road(road_id: String) -> PackedStringArray:
	return update_road(road_id, {"pts": PackedVector2Array(), "sharp": PackedInt32Array()})


## Füllung der Fläche um at setzen (Editor: Klick in einen Block). fill "paved"|"ground"|"grass"; alles andere
## ("auto") nimmt die Vorgabe zurück. same_face(p, q) -> bool (road_faces.face_at) erkennt ältere Einträge derselben
## Fläche; ohne gilt nur ein Eintrag näher als 1 m als dieselbe Fläche.
func set_face_fill(at: Vector2, fill: String, same_face := Callable()) -> void:
	var kept: Array = []
	for face: Dictionary in faces:
		var fa: Vector2 = face["at"]
		var same := fa.distance_to(at) < 1.0 or (same_face.is_valid() and bool(same_face.call(fa, at)))
		if not same:
			kept.append(face)
	if FILLS.has(fill):
		var id := new_id()
		kept.append({"id": id, "at": _rv(at), "fill": fill})
	faces = kept
	_changed["faces"] = true
	_touch()
	revision += 1


# ==============================================================================
#  HÄUSER
# ==============================================================================

## Haus anlegen. Fehlende Felder bekommen Vorgaben, fehlender Same einen neuen, eine belegte oder leere id eine neue.
func add_house(h: Dictionary) -> String:
	var house := _house_from(h)
	var id := str(house["id"])
	if id == "" or houses.has(id) or roads.has(id) or nodes.has(id) or used_outside.has(id):
		id = new_id()
	house["id"] = id
	if int(house["seed"]) <= 0:
		house["seed"] = new_seed()
	houses[id] = house
	_mark("houses", id)
	_touch()
	revision += 1
	return id


## Felder eines Hauses ändern (p, yaw, size, type, door, roof, faction, district, seed, anchor, basement – null = AUTO,
## Unbekanntes)
func update_house(id: String, fields: Dictionary) -> void:
	if not houses.has(id):
		return
	var raw: Dictionary = (houses[id] as Dictionary).duplicate(true)
	for key: Variant in fields:
		raw[key] = fields[key]
	var house := _house_from(raw)
	house["id"] = id
	if int(house["seed"]) <= 0:
		house["seed"] = int(houses[id]["seed"])
	houses[id] = house
	_mark("houses", id)
	_touch()
	revision += 1


func remove_house(id: String) -> void:
	if not houses.has(id):
		return
	houses.erase(id)
	_mark("houses", id)
	_touch()
	revision += 1


# ==============================================================================
#  INTERN: TOPOLOGIE
# ==============================================================================

func _touch() -> void:
	_epoch += 1


func _mark(kind: String, id: String) -> void:
	(_changed[kind] as Dictionary)[id] = true


func _ends_of(node_id: String) -> Array:
	if _ends_epoch != _epoch:
		_ends = {}
		for id: String in roads:
			var r: Dictionary = roads[id]
			(_ends.get_or_add(str(r["a"]), []) as Array).append([id, true])
			(_ends.get_or_add(str(r["b"]), []) as Array).append([id, false])
		_ends_epoch = _epoch
	return _ends.get(node_id, [])


## Stützpunkt der Straße neben dem Knoten an diesem Ende
func _adjacent(end: Array) -> Vector2:
	var r: Dictionary = roads[end[0]]
	var pts: PackedVector2Array = r["pts"]
	if bool(end[1]):
		return pts[0] if not pts.is_empty() else nodes[r["b"]]["p"]
	return pts[pts.size() - 1] if not pts.is_empty() else nodes[r["a"]]["p"]


## Wie die Straße an einem Ende beginnt: dir zeigt vom Knoten IN die Straße; straight = Länge des geraden Arms
## (0 = keiner); smooth = Grad 2, die Tangente läuft glatt in die Nachbarstraße über (gleiche Richtung auf beiden
## Seiten – die Linie knickt am Knoten nicht).
func _end_frame(road_id: String, at_start: bool) -> Dictionary:
	var r: Dictionary = roads[road_id]
	var node_id := str(r["a"] if at_start else r["b"])
	var here: Vector2 = nodes[node_id]["p"]
	var next := _adjacent([road_id, at_start])
	var dir := (next - here).normalized() if next.distance_to(here) > 1e-4 else Vector2.RIGHT
	var ends := _ends_of(node_id)
	if ends.size() == 2:
		# Strg-Ecke (FLAG_SHARP) an einem Grad-2-Knoten, der NICHT verheilt ist (Ankerknoten eines Rings, Ring aus zwei
		# Straßen, Übergang mit anderen Eigenschaften): Die Ecke bleibt scharf. Vorher lief hier immer die glatte
		# Tangente durch – ein mit Strg gezeichnetes Rechteck bekam an den Schließecken Beulen (Test 1b: die Seite hing
		# in der Mitte 6 m durch, die T-Einmündung verfehlte sie und wurde ein 6-m-Stummel mit Wendehammer).
		if int(nodes[node_id]["flags"]) & FLAG_SHARP:
			return {"dir": dir, "straight": 0.0, "smooth": false}
		var other: Array = ends[1] if (ends[0][0] == road_id and bool(ends[0][1]) == at_start) else ends[0]
		var through := next - _adjacent(other)
		if through.length() > 1e-4 and through.normalized().dot(dir) > 0.05:
			return {"dir": through.normalized(), "straight": 0.0, "smooth": true}
		return {"dir": dir, "straight": 0.0, "smooth": false}
	var outer := _outer_offset(r)
	if ends.size() <= 1:
		return {"dir": dir, "straight": outer + ARM_EXTRA, "smooth": false}   # Wendehammer
	# Kreuzung: Rückversatz der Bordsteinecke zum spitzesten Nachbararm, o / tan(φ/2)
	var phi := PI
	for end: Array in ends:
		if end[0] == road_id and bool(end[1]) == at_start:
			continue
		var d := _adjacent(end) - here
		if d.length() > 1e-4:
			phi = minf(phi, absf(dir.angle_to(d.normalized())))
			outer = maxf(outer, _outer_offset(roads[end[0]]))
	phi = maxf(phi, deg_to_rad(float(_preset_of(r)["min_angle_red"])))
	var setback := minf(outer / tan(phi * 0.5), SETBACK_MAX)
	var fillet := float(nodes[node_id]["fillet"])
	if fillet < 0.0:
		fillet = float(_preset_of(r)["fillet"])
	return {"dir": dir, "straight": setback + fillet + ARM_EXTRA, "smooth": false}


static func _free_frame(ctrl: PackedVector2Array, at_start: bool) -> Dictionary:
	var here := ctrl[0] if at_start else ctrl[ctrl.size() - 1]
	var next := ctrl[1] if at_start else ctrl[ctrl.size() - 2]
	return {"dir": (next - here).normalized() if next.distance_to(here) > 1e-4 else Vector2.RIGHT,
		"straight": 0.0, "smooth": false}


static func _outer_offset(r: Dictionary) -> float:
	var walk: Vector2 = r["walk"]
	return float(r["w"]) * 0.5 + maxf(walk.x, walk.y)


static func _preset_of(r: Dictionary) -> Dictionary:
	return PRESETS.get(str(r.get("preset", DEFAULT_PRESET)), PRESETS[DEFAULT_PRESET])


static func _min_radius(r: Dictionary) -> float:
	return float(_preset_of(r)["min_radius"])


func _road_sig(road_id: String) -> int:
	if _sig_epoch != _epoch:
		_sig_cache = {}
		_sig_epoch = _epoch
	var cached: Variant = _sig_cache.get(road_id)
	if cached != null:
		return cached
	var r: Dictionary = roads[road_id]
	var sig := hash([r, nodes[r["a"]]["p"], nodes[r["b"]]["p"], _end_frame(road_id, true), _end_frame(road_id, false),
		nodes[r["a"]]["fillet"], nodes[r["b"]]["fillet"]])
	_sig_cache[road_id] = sig
	return sig


## Abtastung (siehe Line). ctrl = a, pts…, b; corner = Indizes in ctrl mit scharfer Ecke; fa/fb = Endrahmen.
static func _sample(ctrl: PackedVector2Array, corner: Dictionary, fa: Dictionary, fb: Dictionary, radius: float) -> Line:
	var out := Line.new()
	var n := ctrl.size()
	out.knot_s.resize(n)
	if n == 0:
		out.finish()
		return out
	out.push(ctrl[0], 0)
	if n == 1:
		out.finish()
		return out
	var fixed_a := not bool(fa.get("smooth", false))
	var fixed_b := not bool(fb.get("smooth", false))
	if n == 2 and fixed_a and fixed_b:
		out.line_to(ctrl[1], 0)
		out.set_knot(1, out.length())
		out.finish()
		return out
	var da: Vector2 = fa["dir"]
	var db: Vector2 = fb["dir"]
	var run := PackedVector2Array()
	var run_seg := PackedInt32Array()
	var run_ci := PackedInt32Array()
	var run_t0 := da
	var start := ctrl[0]
	var arm_a := float(fa.get("straight", 0.0))
	if fixed_a and arm_a > 0.0:
		var cap := 0.5 if (n == 2 or corner.has(1)) else 0.8
		start = ctrl[0] + da * minf(arm_a, ctrl[0].distance_to(ctrl[1]) * cap)
		out.line_to(start, 0)
	run.append(start)
	run_seg.append(0)
	run_ci.append(0 if start == ctrl[0] else -1)
	for i in range(1, n - 1):
		if corner.has(i):
			var prev := run[run.size() - 1]
			var d_in := ctrl[i] - prev
			var d_out := ctrl[i + 1] - ctrl[i]
			if d_in.length() > 0.1 and d_out.length() > 0.1:
				var turn := d_in.angle_to(d_out)
				if absf(turn) > deg_to_rad(2.0):
					turn = clampf(turn, -deg_to_rad(178.0), deg_to_rad(178.0))
					var tl := minf(radius * tan(absf(turn) * 0.5), minf(d_in.length(), d_out.length()) * 0.45)
					var e_in := ctrl[i] - d_in.normalized() * tl
					var e_out := ctrl[i] + d_out.normalized() * tl
					run.append(e_in)
					run_seg.append(i - 1)
					run_ci.append(-1)
					out.run(run, run_seg, run_ci, run_t0, d_in.normalized())
					out.set_knot(i, out.arc(e_in, d_in.normalized(), tl, turn, i - 1, i))
					run = PackedVector2Array([e_out])
					run_seg = PackedInt32Array([i])
					run_ci = PackedInt32Array([-1])
					run_t0 = d_out.normalized()
					continue
		run.append(ctrl[i])
		run_seg.append(i)
		run_ci.append(i)
	var finish := ctrl[n - 1]
	var arm_b := float(fb.get("straight", 0.0))
	var tail := fixed_b and arm_b > 0.0
	if tail:
		var cap := 0.5 if (n == 2 or corner.has(n - 2)) else 0.8
		finish = ctrl[n - 1] + db * minf(arm_b, ctrl[n - 2].distance_to(ctrl[n - 1]) * cap)
	run.append(finish)
	run_seg.append(n - 2)
	run_ci.append(-1 if tail else n - 1)
	out.run(run, run_seg, run_ci, run_t0, -db)
	if tail:
		out.line_to(ctrl[n - 1], n - 2)
	out.set_knot(0, 0.0)
	out.set_knot(n - 1, out.length())
	out.finish()
	return out


## Schnittpunkte der Linie mit allen Straßen ({s, point, road, pair: -1}) und mit sich selbst (road "", pair = Nummer
## des Paars – jede Selbstkreuzung erscheint zweimal). Rasterhash über die Segmente der Linie.
func _crossings(line: Line) -> Array:
	var out: Array = []
	var lp := line.pts
	var grid := {}
	for i in lp.size() - 1:
		for cell: Vector2i in _cells_of(lp[i], lp[i + 1]):
			(grid.get_or_add(cell, []) as Array).append(i)
	var bb := line.box.grow(1.0)
	for rid: String in roads:
		var other := line_of(rid)
		if not other.box.intersects(bb, true):
			continue
		var op := other.pts
		var seen := {}
		for j in op.size() - 1:
			var a := op[j]
			var b := op[j + 1]
			if not bb.intersects(Rect2(a, Vector2.ZERO).expand(b), true):
				continue
			for cell: Vector2i in _cells_of(a, b):
				for i: int in grid.get(cell, []):
					var key := Vector2i(i, j)
					if seen.has(key):
						continue
					seen[key] = true
					var x: Variant = _seg_cross(lp[i], lp[i + 1], a, b)
					if x != null:
						out.append({"s": line.cum[i] + lp[i].distance_to(x), "point": x, "road": rid, "pair": -1})
	var pair := 0
	var seen_self := {}
	for i in lp.size() - 1:
		for cell: Vector2i in _cells_of(lp[i], lp[i + 1]):
			for j: int in grid.get(cell, []):
				if j <= i + 1 or seen_self.has(Vector2i(i, j)):
					continue
				seen_self[Vector2i(i, j)] = true
				var x: Variant = _seg_cross(lp[i], lp[i + 1], lp[j], lp[j + 1])
				if x != null:
					out.append({"s": line.cum[i] + lp[i].distance_to(x), "point": x, "road": "", "pair": pair})
					out.append({"s": line.cum[j] + lp[j].distance_to(x), "point": x, "road": "", "pair": pair})
					pair += 1
	return out


## Schnittpunkt zweier Strecken oder null (wie RoadGeometry.seg_cross). NICHT Geometry2D.segment_intersects_segment:
## Das meldet in 4.7.2 bei fast kollinearen, sich nicht berührenden Stücken i/i+2 einer schrägen Geraden Treffer –
## connect_stroke teilte dann Straßen an erfundenen Selbstkreuzungen.
static func _seg_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Variant:
	var r := b - a
	var q := d - c
	var den := r.cross(q)
	var scale := r.length() * q.length()
	if scale < 1e-12 or absf(den) <= 1e-7 * scale:
		return null
	var w := c - a
	var t := w.cross(q) / den
	var u := w.cross(r) / den
	if t < -1e-9 or t > 1.0 + 1e-9 or u < -1e-9 or u > 1.0 + 1e-9:
		return null
	return a + r * t


static func _cells_of(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := floori(minf(a.x, b.x) / GRID_CELL)
	var x1 := floori(maxf(a.x, b.x) / GRID_CELL)
	var z0 := floori(minf(a.y, b.y) / GRID_CELL)
	var z1 := floori(maxf(a.y, b.y) / GRID_CELL)
	for gz in range(z0, z1 + 1):
		for gx in range(x0, x1 + 1):
			out.append(Vector2i(gx, gz))
	return out


## Endpunkt eines Strichs einrasten: {node, road, point}. Knoten in snap -> Knoten; sonst Mittellinie in halber
## Breite + 1 m -> Teilungspunkt auf der Straße (nahe an deren Knoten -> der Knoten; merge: bis reach).
func _snap_end(p: Vector2, snap: float, reach: float, merge: bool) -> Dictionary:
	var nid := nearest_node(p, snap)
	if nid != "":
		return {"node": nid, "road": "", "point": nodes[nid]["p"]}
	var best := {}
	var best_d := INF
	for rid: String in roads:
		var limit := float(roads[rid]["w"]) * 0.5 + CENTER_SNAP_EXTRA
		var line := line_of(rid)
		if not line.box.grow(limit).has_point(p):
			continue
		var pr := line.project(p)
		if float(pr["distance"]) <= limit and float(pr["distance"]) < best_d:
			best_d = pr["distance"]
			best = {"road": rid, "point": pr["point"]}
	if best.is_empty():
		return {"node": "", "road": "", "point": p}
	var near := nearest_node(best["point"], reach if merge else snap)
	if near != "":
		return {"node": near, "road": "", "point": nodes[near]["p"]}
	return {"node": "", "road": best["road"], "point": _rv(best["point"])}


func _resolve_end(end: Dictionary, family: Dictionary, merged: Dictionary) -> String:
	if str(end["node"]) != "":
		merged[end["node"]] = true
		return end["node"]
	if str(end["road"]) != "":
		return _split_family(family, end["road"], end["point"])
	return _new_node(end["point"])


## Eine ursprüngliche Straße wird für mehrere Treffer mehrmals geteilt: das Teilstück nehmen, das dem Punkt am
## nächsten liegt
func _split_family(family: Dictionary, road_id: String, point: Vector2) -> String:
	var candidates: Array = family.get(road_id, [road_id])
	var best := ""
	var best_d := INF
	var best_s := 0.0
	for rid: String in candidates:
		if not roads.has(rid):
			continue
		var pr := line_of(rid).project(point)
		if float(pr["distance"]) < best_d:
			best_d = pr["distance"]
			best = rid
			best_s = pr["s"]
	if best == "":
		return _new_node(point)
	var res := _split_at(best, best_s)
	if str(res[1]) != "":
		candidates.append(res[1])
	family[road_id] = candidates
	return res[0]


## Teilen bei Bogenlänge s: [Knoten, neue Straße ("" = nicht geteilt, Endknoten genommen)]. Formpunkte vor und hinter
## dem Schnitt halten die Kurve, obwohl die neue Kreuzung ihre Arme gerade zieht.
func _split_at(road_id: String, s: float) -> Array:
	var r: Dictionary = roads[road_id]
	var line := line_of(road_id)
	if s < SPLIT_MIN:
		return [str(r["a"]), ""]
	if s > line.length() - SPLIT_MIN:
		return [str(r["b"]), ""]
	var point := _rv(line.point_at(s))
	var pieces := _cut_controls(controls(road_id), _sharp_set(r), line, [{"s": s, "p": point}])
	var nid := _new_node(point)
	var first: PackedVector2Array = pieces[0]["ctrl"]
	var second: PackedVector2Array = pieces[1]["ctrl"]
	var r2: Dictionary = r.duplicate(true)
	r2["id"] = new_id()
	r2["seed"] = _child_seed(int(r["seed"]))
	r2["a"] = nid
	r2["pts"] = second.slice(1, second.size() - 1)
	r2["sharp"] = _to_interior(pieces[1]["sharp"])
	r2["cross"] = Vector2i(1, (r["cross"] as Vector2i).y)
	r["b"] = nid
	r["pts"] = first.slice(1, first.size() - 1)
	r["sharp"] = _to_interior(pieces[0]["sharp"])
	r["cross"] = Vector2i((r["cross"] as Vector2i).x, 1)
	roads[r2["id"]] = r2
	_mark("roads", road_id)
	_mark("roads", r2["id"])
	_touch()
	_reanchor_houses(PackedStringArray([road_id]), PackedStringArray([road_id, r2["id"]]))
	return [nid, r2["id"]]


## Stützpunkte an den Schnitten (aufsteigend nach s) zerlegen -> [{ctrl, sharp (Indizes in ctrl)}]. Stützpunkte
## näher als 1 m am Schnitt gehen darin auf; Formpunkte SHAPE_GAP davor/dahinter nur, wo die Linie wirklich krumm ist.
func _cut_controls(ctrl: PackedVector2Array, corner: Dictionary, line: Line, cuts: Array) -> Array:
	var pieces: Array = []
	var n := ctrl.size()
	var cur := PackedVector2Array([ctrl[0]])
	var cur_sharp := PackedInt32Array()
	var last_s := 0.0
	var ki := 1
	for c in cuts.size():
		var s := float(cuts[c]["s"])
		var p: Vector2 = cuts[c]["p"]
		while ki < n - 1 and line.knot_s[ki] < s - 1.0:
			cur.append(ctrl[ki])
			if corner.has(ki):
				cur_sharp.append(cur.size() - 1)
			last_s = line.knot_s[ki]
			ki += 1
		while ki < n - 1 and line.knot_s[ki] <= s + 1.0:
			ki += 1
		var before := s - SHAPE_GAP
		if before > last_s + 4.0:
			var q := _rv(line.point_at(before))
			if _off_segment(q, cur[cur.size() - 1], p) > 0.05:
				cur.append(q)
		cur.append(p)
		pieces.append({"ctrl": cur, "sharp": cur_sharp})
		cur = PackedVector2Array([p])
		cur_sharp = PackedInt32Array()
		last_s = s
		var limit := line.knot_s[ki] if ki < n - 1 else line.length()
		var next_p := ctrl[mini(ki, n - 1)]
		if c + 1 < cuts.size() and float(cuts[c + 1]["s"]) < limit:
			limit = float(cuts[c + 1]["s"])
			next_p = cuts[c + 1]["p"]
		var after := s + SHAPE_GAP
		if after < limit - 4.0:
			var q := _rv(line.point_at(after))
			if _off_segment(q, p, next_p) > 0.05:
				cur.append(q)
				last_s = after
	while ki < n - 1:
		cur.append(ctrl[ki])
		if corner.has(ki):
			cur_sharp.append(cur.size() - 1)
		ki += 1
	cur.append(ctrl[n - 1])
	pieces.append({"ctrl": cur, "sharp": cur_sharp})
	return pieces


static func _off_segment(q: Vector2, a: Vector2, b: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q)


## Grad-2-Knoten heilen: zwei Straßen mit gleichen Eigenschaften werden eine (der Knoten wird ein Stützpunkt,
## FLAG_SHARP -> scharfe Ecke). Grad 0 -> Knoten weg. Nicht bei Ringen aus zwei Straßen (das gäbe eine Schleife).
## Liefert die Kennung der verheilten Straße ("" = nichts getan).
func _heal(node_id: String) -> String:
	if not nodes.has(node_id):
		return ""
	var ends := _ends_of(node_id)
	if ends.is_empty():
		nodes.erase(node_id)
		_mark("nodes", node_id)
		_touch()
		return ""
	if ends.size() != 2 or ends[0][0] == ends[1][0]:
		return ""
	var id1 := str(ends[0][0])
	var id2 := str(ends[1][0])
	# o1 endet am Knoten, o2 beginnt dort
	var o1 := _oriented(id1, not bool(ends[0][1]))
	var o2 := _oriented(id2, bool(ends[1][1]))
	if o1["a"] == o2["b"] or not _same_attrs(o1, o2):
		return ""
	var keep := id1 if id1 < id2 else id2
	var drop := id2 if keep == id1 else id1
	var merged_road: Dictionary = o1.duplicate(true)
	merged_road["id"] = keep
	merged_road["seed"] = int(roads[keep]["seed"])
	var pts: PackedVector2Array = (o1["pts"] as PackedVector2Array).duplicate()
	var sharp: PackedInt32Array = (o1["sharp"] as PackedInt32Array).duplicate()
	pts.append(nodes[node_id]["p"])
	if int(nodes[node_id]["flags"]) & FLAG_SHARP:
		sharp.append(pts.size() - 1)
	var offset := pts.size()
	pts.append_array(o2["pts"])
	for i: int in o2["sharp"]:
		sharp.append(i + offset)
	merged_road["pts"] = pts
	merged_road["sharp"] = sharp
	merged_road["b"] = o2["b"]
	merged_road["cross"] = Vector2i((o1["cross"] as Vector2i).x, (o2["cross"] as Vector2i).y)
	_erase_road(id1)
	_erase_road(id2)
	roads[keep] = merged_road
	nodes.erase(node_id)
	_renamed[drop] = keep
	_mark("nodes", node_id)
	_mark("roads", keep)
	_mark("roads", drop)
	_touch()
	_reanchor_houses(PackedStringArray([id1, id2]), PackedStringArray([keep]))
	return keep


## Straße als Kopie in der gewünschten Richtung: forward = so wie gespeichert, sonst umgedreht (links/rechts und
## Spuren tauschen mit)
func _oriented(road_id: String, forward: bool) -> Dictionary:
	var r: Dictionary = (roads[road_id] as Dictionary).duplicate(true)
	if forward:
		return r
	var pts: PackedVector2Array = r["pts"]
	var rev := PackedVector2Array()
	for i in range(pts.size() - 1, -1, -1):
		rev.append(pts[i])
	var sharp := PackedInt32Array()
	for i: int in r["sharp"]:
		sharp.append(pts.size() - 1 - i)
	sharp.sort()
	var a: String = r["a"]
	r["a"] = r["b"]
	r["b"] = a
	r["pts"] = rev
	r["sharp"] = sharp
	var lanes: Vector2i = r["lanes"]
	var walk: Vector2 = r["walk"]
	var cross: Vector2i = r["cross"]
	r["lanes"] = Vector2i(lanes.y, lanes.x)
	r["walk"] = Vector2(walk.y, walk.x)
	r["cross"] = Vector2i(cross.y, cross.x)
	return r


static func _same_attrs(x: Dictionary, y: Dictionary) -> bool:
	return str(x["preset"]) == str(y["preset"]) and is_equal_approx(float(x["w"]), float(y["w"])) \
		and x["lanes"] == y["lanes"] and (x["walk"] as Vector2).is_equal_approx(y["walk"]) \
		and is_equal_approx(float(x["lamps"]), float(y["lamps"])) and bool(x["marks"]) == bool(y["marks"])


## Schleifen (a == b) bekommen einen Ankerknoten in der Mitte; winzige verschwinden. Liefert neu entstandene Straßen.
func _fix_loops(ids: PackedStringArray) -> PackedStringArray:
	var made := PackedStringArray()
	for id: String in ids:
		if not roads.has(id) or roads[id]["a"] != roads[id]["b"]:
			continue
		var length := road_length(id)
		if length < 2.0 or (roads[id]["pts"] as PackedVector2Array).size() < 2:
			_erase_road(id)
			_touch()
			continue
		var res := _split_at(id, length * 0.5)
		if str(res[1]) != "":
			made.append(res[1])
	return made


func _drop_orphans() -> void:
	for id: String in nodes.keys():
		if _ends_of(id).is_empty():
			nodes.erase(id)
			_mark("nodes", id)
			_touch()


func _erase_road(id: String) -> void:
	roads.erase(id)
	_lines.erase(id)
	_mark("roads", id)
	_touch()


func _new_node(p: Vector2) -> String:
	var id := new_id()
	nodes[id] = {"id": id, "p": _rv(p), "flags": 0, "fillet": -1.0}
	_mark("nodes", id)
	_touch()
	return id


func _new_road(a: String, b: String, pts: PackedVector2Array, sharp: PackedInt32Array, preset: String) -> Dictionary:
	var info: Dictionary = PRESETS.get(preset, PRESETS[DEFAULT_PRESET])
	return {"id": new_id(), "a": a, "b": b, "pts": pts, "sharp": _clean_sharp(sharp, pts.size()), "preset": preset,
		"w": float(info["w"]), "lanes": info["lanes"], "walk": info["walk"], "lamps": float(info["lamps"]),
		"cross": Vector2i(1, 1) if bool(info["cross"]) else Vector2i.ZERO, "marks": bool(info["marks"]),
		"seed": new_seed()}


## Eigener Querschnitt einer neuen Straße (connect_stroke fields): Fahrbahn und Gehwege geklemmt wie in update_road
static func _apply_cross_section(r: Dictionary, fields: Dictionary) -> void:
	if fields.is_empty():
		return
	if fields.has("w"):
		r["w"] = clampf(float(fields["w"]), ROAD_W_MIN, ROAD_W_MAX)
	if fields.has("walk"):
		var raw: Variant = fields["walk"]
		var walk := Vector2(float(raw), float(raw)) if raw is float or raw is int else _v2(raw, r["walk"])
		r["walk"] = Vector2(clampf(walk.x, WALK_MIN, WALK_MAX), clampf(walk.y, WALK_MIN, WALK_MAX))


## Same der zweiten Hälfte beim Teilen: abgeleitet, damit dieselbe Teilung dasselbe Aussehen gibt
static func _child_seed(seed: int) -> int:
	return 1 + (hash(Vector2i(seed, 7919)) % 0x7FFFFFFE)


## Verankerte Häuser betroffener Straßen neu zuordnen: nächste Straße aus candidates (leer = alle) bis ANCHOR_DIST,
## sonst frei. Die Lage des Hauses ändert sich hier nicht – das Neu-Einrasten macht der Editor (anchor_frame).
func _reanchor_houses(affected: PackedStringArray, candidates: PackedStringArray) -> void:
	for id: String in houses:
		var house: Dictionary = houses[id]
		var anchor: Dictionary = house["anchor"]
		if anchor.is_empty() or not affected.has(str(anchor.get("road", ""))):
			continue
		var best := _nearest_among(house["p"], candidates, ANCHOR_DIST)
		house["anchor"] = {} if best.is_empty() else {"road": best["road"], "s": snappedf(float(best["s"]), 0.01),
			"side": best["side"]}
		_mark("houses", id)


func _nearest_among(p: Vector2, candidates: PackedStringArray, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	var ids: Array = Array(candidates) if not candidates.is_empty() else roads.keys()
	for rid: String in ids:
		if not roads.has(rid):
			continue
		var line := line_of(rid)
		if not line.box.grow(max_dist).has_point(p):
			continue
		var pr := line.project(p)
		if float(pr["distance"]) <= best_d:
			best_d = pr["distance"]
			var t: Vector2 = pr["tangent"]
			var left := Vector2(t.y, -t.x)
			best = {"road": rid, "s": pr["s"], "point": pr["point"], "tangent": t,
				"side": 1 if (p - (pr["point"] as Vector2)).dot(left) >= 0.0 else -1, "distance": pr["distance"]}
	return best


func _resolve(id: String) -> String:
	var guard := 0
	while _renamed.has(id) and guard < 64:
		id = _renamed[id]
		guard += 1
	return id


func _final_ids(changed: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in changed:
		if not out.has(id):
			out.append(id)
		var final_id := _resolve(id)
		if not out.has(final_id):
			out.append(final_id)
	return out


static func _sharp_set(r: Dictionary) -> Dictionary:
	var out := {}
	for i: int in r["sharp"]:
		out[i + 1] = true   # pts-Index -> Index in controls()
	return out


## Ecken-Merker auf innere Stützpunkte beschränken (Enden sind Knoten)
static func _inner(corner: Dictionary, n: int) -> Dictionary:
	var out := {}
	for i: int in corner:
		if i > 0 and i < n - 1:
			out[i] = true
	return out


static func _to_interior(sharp: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in sharp:
		out.append(i - 1)
	return out


static func _clean_sharp(sharp: PackedInt32Array, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in sharp:
		if i >= 0 and i < count and not out.has(i):
			out.append(i)
	out.sort()
	return out


# ==============================================================================
#  INTERN: JSON <-> SPEICHER
# ==============================================================================

static func _list(layout: Dictionary, key: String) -> Array:
	var list: Variant = layout.get(key, [])
	if not (list is Array):
		return []
	var out: Array = (list as Array).filter(func(e: Variant) -> bool: return e is Dictionary)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x.get("id", "")) < str(y.get("id", "")))
	return out


static func _sorted(d: Dictionary) -> Array:
	var ids: Array = d.keys()
	ids.sort()
	return ids


static func _keep_unknown(raw: Dictionary, known: Array) -> Dictionary:
	var out := {}
	for key: Variant in raw:
		if not known.has(str(key)):
			var value: Variant = raw[key]
			out[key] = value.duplicate(true) if (value is Array or value is Dictionary) else value
	return out


static func _write_unknown(out: Dictionary, element: Dictionary, known: Array) -> void:
	for key: Variant in element:
		if not known.has(str(key)) and not str(key).begins_with("_"):
			out[key] = element[key]


static func _node_from(raw: Dictionary) -> Dictionary:
	var node := _keep_unknown(raw, NODE_KEYS)
	node["id"] = str(raw.get("id", ""))
	node["p"] = _rv(_v2(raw.get("p"), Vector2.ZERO))
	var flags := 0
	var unknown: Array = (node.get("_flags_unknown", []) as Array) if node.get("_flags_unknown") is Array else []
	var raw_flags: Variant = raw.get("flags", [])
	if raw_flags is int or raw_flags is float:
		flags = int(raw_flags)
	elif raw_flags is Array:
		for f: Variant in raw_flags:
			if FLAG_NAMES.has(str(f)):
				flags |= int(FLAG_NAMES[str(f)])
			elif not unknown.has(str(f)):
				unknown.append(str(f))
	node["flags"] = flags
	if unknown.is_empty():
		node.erase("_flags_unknown")
	else:
		node["_flags_unknown"] = unknown
	node["fillet"] = float(raw.get("fillet", -1.0))
	return node


static func _node_json(node: Dictionary) -> Dictionary:
	var out := {"id": node["id"], "p": _arr2(node["p"])}
	var names: Array = []
	for name: String in FLAG_NAMES:
		if int(node["flags"]) & int(FLAG_NAMES[name]):
			names.append(name)
	names.append_array(node.get("_flags_unknown", []))
	if not names.is_empty():
		out["flags"] = names
	if not is_equal_approx(float(node["fillet"]), -1.0):
		out["fillet"] = snappedf(float(node["fillet"]), 0.01)
	_write_unknown(out, node, NODE_KEYS)
	return out


static func _road_from(raw: Dictionary) -> Dictionary:
	var road := _keep_unknown(raw, ROAD_KEYS)
	var preset := str(raw.get("preset", DEFAULT_PRESET))
	if not PRESETS.has(preset):
		preset = DEFAULT_PRESET
	var info: Dictionary = PRESETS[preset]
	road["id"] = str(raw.get("id", ""))
	road["a"] = str(raw.get("a", ""))
	road["b"] = str(raw.get("b", ""))
	var pts := _pts(raw.get("pts", []))
	road["pts"] = pts
	road["sharp"] = _clean_sharp(_ints(raw.get("sharp", [])), pts.size())
	road["preset"] = preset
	road["w"] = clampf(float(raw.get("w", info["w"])), ROAD_W_MIN, ROAD_W_MAX)
	road["lanes"] = _v2i(raw.get("lanes"), info["lanes"]).clamp(Vector2i.ZERO, Vector2i(4, 4))
	var walk := _v2(raw.get("walk"), info["walk"])
	road["walk"] = Vector2(clampf(walk.x, 0.0, 20.0), clampf(walk.y, 0.0, 20.0))
	road["lamps"] = maxf(float(raw.get("lamps", info["lamps"])), 0.0)
	var cross: Variant = raw.get("cross", [1, 1])
	if cross is bool:
		road["cross"] = Vector2i(1, 1) if cross else Vector2i.ZERO
	else:
		road["cross"] = _v2i(cross, Vector2i(1, 1)).clamp(Vector2i.ZERO, Vector2i.ONE)
	road["marks"] = bool(raw.get("marks", info["marks"]))
	var seed := int(raw.get("seed", 0))
	road["seed"] = seed if seed > 0 else new_seed()
	return road


static func _road_json(road: Dictionary) -> Dictionary:
	var pts: Array = []
	for p: Vector2 in road["pts"]:
		pts.append(_arr2(p))
	var lanes: Vector2i = road["lanes"]
	var walk: Vector2 = road["walk"]
	var cross: Vector2i = road["cross"]
	var out := {"id": road["id"], "a": road["a"], "b": road["b"], "pts": pts, "sharp": Array(road["sharp"]),
		"preset": road["preset"], "w": snappedf(float(road["w"]), 0.01), "lanes": [lanes.x, lanes.y],
		"walk": [snappedf(walk.x, 0.01), snappedf(walk.y, 0.01)], "lamps": snappedf(float(road["lamps"]), 0.01),
		"cross": [cross.x, cross.y], "marks": bool(road["marks"]), "seed": int(road["seed"])}
	_write_unknown(out, road, ROAD_KEYS)
	return out


static func _house_from(raw: Dictionary) -> Dictionary:
	var house := _keep_unknown(raw, HOUSE_KEYS)
	house["id"] = str(raw.get("id", ""))
	house["p"] = _rv(_v2(raw.get("p"), Vector2.ZERO))
	house["yaw"] = snappedf(float(raw.get("yaw", 0.0)), 0.1)
	var size := _v3(raw.get("size"), DEFAULT_HOUSE_SIZE)
	house["size"] = Vector3(maxf(snappedf(size.x, 0.01), 1.0), maxf(snappedf(size.y, 0.01), 0.0), maxf(snappedf(size.z, 0.01), 1.0))
	house["type"] = str(raw.get("type", ""))
	var raw_door: Dictionary = raw.get("door", {}) if raw.get("door") is Dictionary else {}
	var door := _keep_unknown(raw_door, ["side", "off"])
	door["side"] = posmod(int(raw_door.get("side", 0)), 4)
	door["off"] = snappedf(float(raw_door.get("off", 0.0)), 0.01)
	house["door"] = door
	var roof := str(raw.get("roof", "auto"))
	house["roof"] = roof if ROOFS.has(roof) else "auto"
	var faction := str(raw.get("faction", ""))
	house["faction"] = faction if FACTIONS.has(faction) else ""
	house["district"] = str(raw.get("district", ""))
	house["seed"] = maxi(int(raw.get("seed", 0)), 0)
	var raw_anchor: Dictionary = raw.get("anchor", {}) if raw.get("anchor") is Dictionary else {}
	# Anker nur mit seinen drei Feldern: Wer das Ergebnis von nearest_road() direkt übergibt, schleppte sonst
	# point/tangent (Vector2) in die Datei
	if str(raw_anchor.get("road", "")) == "":
		house["anchor"] = {}
	else:
		house["anchor"] = {"road": str(raw_anchor["road"]), "s": snappedf(float(raw_anchor.get("s", 0.0)), 0.01),
			"side": -1 if int(raw_anchor.get("side", 1)) < 0 else 1}
	# KELLER: nur eine Zahl zählt (geklemmt auf 0..MAX_BASEMENTS); fehlt sie oder ist sie kaputt, bleibt das Feld weg = AUTO.
	# Es geht über _house_json in die Signatur – ein geänderter Keller baut das Haus im Editor live neu.
	var basement: Variant = raw.get("basement")
	if basement is int or basement is float:
		house["basement"] = clampi(int(basement), 0, Levels.MAX_BASEMENTS)
	# VERSIEGELT: "all" oder sortierte Seiten 0..3 (lokal wie door.side); offen = Feld weg. Auch das geht über die Signatur –
	# eine versiegelte Tür baut das Haus im Editor live neu.
	var sealed: Variant = sealed_of(raw)
	if sealed != null:
		house["sealed"] = sealed
	return house


## Versiegelte Seiten eines Hauses (Datei oder Modell): "all" | [Seiten 0..3] sortiert und eindeutig | null (= offen). true
## heißt "all"; alle vier Seiten auch. Dieselbe Regel wie UndergroundPlan.sealed_value.
static func sealed_of(house: Dictionary) -> Variant:
	var raw: Variant = house.get("sealed")
	if raw is bool:
		return SEALED_ALL if raw else null
	if (raw is String or raw is StringName) and str(raw).strip_edges().to_lower() == SEALED_ALL:
		return SEALED_ALL
	if not (raw is Array):
		return null
	var sides: Array = []
	for v: Variant in raw:
		if v is int or v is float:
			var side := posmod(int(v), 4)
			if not sides.has(side):
				sides.append(side)
	if sides.is_empty():
		return null
	if sides.size() == 4:
		return SEALED_ALL
	sides.sort()
	return sides


static func _house_json(house: Dictionary) -> Dictionary:
	var size: Vector3 = house["size"]
	var door: Dictionary = (house["door"] as Dictionary).duplicate(true)
	var anchor: Dictionary = (house["anchor"] as Dictionary).duplicate(true)
	var out := {"id": house["id"], "p": _arr2(house["p"]), "yaw": snappedf(float(house["yaw"]), 0.1),
		"size": [snappedf(size.x, 0.01), snappedf(size.y, 0.01), snappedf(size.z, 0.01)], "type": house["type"],
		"door": door, "roof": house["roof"], "faction": house["faction"], "district": house["district"],
		"seed": int(house["seed"]), "anchor": anchor}
	var basement: Variant = house.get("basement")
	if basement is int or basement is float:
		out["basement"] = clampi(int(basement), 0, Levels.MAX_BASEMENTS)
	var sealed: Variant = sealed_of(house)
	if sealed != null:
		out["sealed"] = (sealed as Array).duplicate() if sealed is Array else sealed
	_write_unknown(out, house, HOUSE_KEYS)
	return out


static func _face_from(raw: Dictionary) -> Dictionary:
	var face := _keep_unknown(raw, FACE_KEYS)
	face["id"] = str(raw.get("id", ""))
	face["at"] = _rv(_v2(raw.get("at"), Vector2.ZERO))
	var fill := str(raw.get("fill", "paved"))
	face["fill"] = fill if FILLS.has(fill) else "paved"
	return face


static func _face_json(face: Dictionary) -> Dictionary:
	var out := {"id": face["id"], "at": _arr2(face["at"]), "fill": face["fill"]}
	_write_unknown(out, face, FACE_KEYS)
	return out


static func _v2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Vector2i:
		return Vector2(value)
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


static func _v2i(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Vector2:
		return Vector2i(roundi((value as Vector2).x), roundi((value as Vector2).y))
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(roundi(float(value[0])), roundi(float(value[1])))
	return fallback


static func _v3(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


static func _pts(value: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if value is PackedVector2Array:
		for p: Vector2 in value:
			out.append(_rv(p))
	elif value is Array:
		for entry: Variant in value:
			if entry is Vector2 or (entry is Array and (entry as Array).size() >= 2):
				out.append(_rv(_v2(entry, Vector2.ZERO)))
	return out


static func _ints(value: Variant) -> PackedInt32Array:
	var out := PackedInt32Array()
	if value is PackedInt32Array:
		return value
	if value is Array:
		for entry: Variant in value:
			if entry is int or entry is float:
				out.append(int(entry))
	return out


static func _rv(v: Vector2) -> Vector2:
	return Vector2(snappedf(v.x, 0.01), snappedf(v.y, 0.01))


static func _arr2(v: Vector2) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]
