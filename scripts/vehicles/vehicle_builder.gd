extends RefCounted
## vehicle_builder.gd – Die Fahrzeuge der Stadt sind die ORIGINALMODELLE aus Syndicate Wars in ihrer echten Größe
## (assets/models/swars_vehicles, aus PRIMVEH.OBJ gezogen mit tools/swars_primveh_to_glb.py; Polizeiwagen 4,60 m),
## beim Laden abgerundet (CAR_ROUND, *_round.glb) und je Modell gleichmäßig skaliert (CAR_SCALE, Streife × 1,30 = 5,98 m).
## Das SW-Modell ist die Karosserie. Dazu kommen die Spielteile, die das Modell nicht hat und an denen andere
## Systeme hängen: Schwebefelder und Unterbodenleuchte (beim Parken aus), Leuchtstreifen vorn und hinten (auf ihnen
## liegt der Warnblinker von traffic.gd), Blaulichtbalken mit Blaulicht, Scheinwerfer und Rücklicht.
## Flugwagen (sky_cars.gd) fliegen wie in SW ohne Zusatzleuchten darunter: keine Lichtkegel, keine Bodenleuchte.
## Wo diese Teile sitzen, wird EINMAL je Modell an seiner echten Form ermittelt – Strahlen gegen die Dreiecke –
## und nicht aus Länge und Breite geschätzt: SW-Nasen sind Keile, eine Lampe auf "halber Länge" säße sonst im Blech
## oder schwebte davor.

const Config = preload("res://scripts/config.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const GLASS_SHADER := preload("res://shaders/car_glass_textured.gdshader")
const PAINT_SHADER := preload("res://shaders/car_paint.gdshader")
## Pulsierende Schwebefelder (siehe _pad_material): Leuchten wie früher emissive(pad, 3.0), nur nie heller
const PAD_SHADER := preload("res://shaders/car_hover_pad.gdshader")

## DURCHSICHTIGE SCHEIBEN UND KABINE (Nutzer 2026-10-21: „fenster durchsichtiger, dass ich sehen kann wieviele leute im
## auto sitzen“). Die .glb bleiben, wie sie sind: _cabin_info teilt beim Laden EINMAL je Modell die Scheiben aus der
## Karosserie ("BodyGlass": dieselben Flächen, Glas als eigene durchsichtige Fläche, car_glass_clear, Dach als
## Rauchglas) und baut die dunkle Kabine dahinter ("Cabin": Rückseiten der Karosserie, Sitzlehnen, Bodenplatte,
## car_cabin, unbeleuchtet). Weiter als CABIN_RANGE bleibt das unveränderte "Body" – keine Transparenz, keine Kabine.
## Welche Dreiecke Glas sind, steht JE MODELL fest; allgemeine Regeln (Normale, Fläche, Höhe) scheitern an den
## Limousinen ohne Fensterdreiecke, an zu dicht liegenden Atlas-Kacheln und am Müllwagen:
##   GLASS_TILES: Atlas-Kacheln, getroffen von der UV-Mitte des Dreiecks (Klassen body und shiny). Nicht erfasstes
##                shiny bleibt Chrom (car_glass_textured wie bisher).
##   GLASS_BAND:  Modelle OHNE Fensterdreiecke (Limousinen #00/#21, Bulli #09): jede Seitenfläche wird an der Gürtellinie
##                belt geteilt, darüber ist Glas. Beim Bulli nur die Kabine vorn (z <= zmax), der Kasten bleibt Blech.
## Klassen unlit und glow werden nie Glas. Müllwagen #10, Feuerwehr #12 und Zelot #03 bleiben opak (nicht gelistet).
const CLEAR_GLASS_SHADER := preload("res://shaders/car_glass_clear.gdshader")
const CABIN_SHADER := preload("res://shaders/car_cabin.gdshader")
const T_POLICE := Rect2(0.255, 0.0, 0.025, 0.05)
const T_DARK := Rect2(0.755, 0.26, 0.02, 0.035)
const GLASS_TILES := {8: [T_POLICE], 1: [Rect2(0.755, 0.135, 0.025, 0.03), Rect2(0.88, 0.15, 0.01, 0.015)],
	22: [Rect2(0.32, 0.205, 0.016, 0.025)], 14: [Rect2(0.91, 0.14, 0.02, 0.025)], 24: [Rect2(0.91, 0.14, 0.02, 0.025)],
	2: [Rect2(0.88, 0.15, 0.05, 0.05), T_DARK], 28: [Rect2(0.88, 0.15, 0.05, 0.05), T_DARK], 13: [T_DARK], 11: [T_DARK],
	31: [Rect2(0.88, 0.45, 0.02, 0.035)]}
const GLASS_BAND := {0: {"belt": 0.45}, 21: {"belt": 0.47}, 9: {"belt": 1.40, "zmax": -0.80}}
## Sitze je Modell (Mitte der Sitzfläche = Hüftgelenk der Insassen; Wagenwurzel, Nase −Z), angegeben im UNSKALIERTEN
## Modellraum – _cabin_info multipliziert sie mit dem Modellmaßstab (CAR_SCALE). Reihenfolge wie die Halterungen der
## Fensterwaffen: 0 vorn links, 1 vorn rechts, 2 hinten rechts, 3 hinten links (Platz 0 ist KEIN Fahrerplatz – die
## Wagen fahren selbst, Nutzer: „auto brauchen keinen fahrer“). scale = Maßstab von Lehne und Insassen: 1,0 = die
## Figur in VOLLER Größe wie draußen (Nutzer: „insassen drinne kleiner … gleich überall skallieren“). Die Sitze liegen
## dafür tief (scale_plan §1, Bisektion mit 2,5 cm Luft samt Hut: s_max >= 1,0 je Platz). Bulli: nur die zwei
## Kabinenplätze – die übrigen sechs Plätze im Kasten sieht man nie (Nutzer: „nur zwei haben vorne fenster“).
## Schwebebike: zwei Fahrer hintereinander (Variante A, Maßstab 1,30).
const CABIN_SEATS := {
	# HUT-FREIHEIT (21.10.): Hutträger streiften die gerundete Dachkante (Taxi vorn rechts 0,962, Limousine #00 0,971, Streife 0,983) –
	# Sitze 2–3 cm tiefer und 1–3 cm zur Mitte, wo das Dach höher ist (Nebeneinander-Abstand bleibt ≥ 0,32).
	8: {"scale": 1.0, "seats": [Vector3(-0.33, 0.02, -0.15), Vector3(0.33, 0.02, -0.15), Vector3(0.33, 0.02, 1.00),
		Vector3(-0.33, 0.02, 1.00)]},
	0: {"scale": 1.0, "seats": [Vector3(-0.33, 0.02, -0.10), Vector3(0.33, 0.02, -0.10), Vector3(0.33, 0.02, 0.80),
		Vector3(-0.33, 0.02, 0.80)]},
	21: {"scale": 1.0, "seats": [Vector3(-0.36, 0.02, -0.08), Vector3(0.36, 0.02, -0.08), Vector3(0.36, 0.02, 0.82),
		Vector3(-0.36, 0.02, 0.82)]},
	14: {"scale": 1.0, "seats": [Vector3(-0.37, 0.23, -0.24), Vector3(0.37, 0.23, -0.24), Vector3(0.37, 0.23, 0.41),
		Vector3(-0.37, 0.23, 0.41)]},
	24: {"scale": 1.0, "seats": [Vector3(-0.37, 0.23, -0.24), Vector3(0.37, 0.23, -0.24), Vector3(0.37, 0.23, 0.41),
		Vector3(-0.37, 0.23, 0.41)]},
	1: {"scale": 1.0, "seats": [Vector3(-0.40, 0.26, 0.47), Vector3(0.40, 0.26, 0.47)]},
	22: {"scale": 1.0, "seats": [Vector3(-0.40, 0.26, 0.47), Vector3(0.40, 0.26, 0.47)]},
	2: {"scale": 1.0, "seats": [Vector3(0.0, 0.70, 0.24), Vector3(0.0, 0.50, 0.79)]},
	28: {"scale": 1.0, "seats": [Vector3(0.0, 0.70, 0.24), Vector3(0.0, 0.50, 0.79)]},
	13: {"scale": 1.0, "seats": [Vector3(-0.40, 0.04, 0.24), Vector3(0.40, 0.04, 0.24), Vector3(0.38, 0.03, 0.89),
		Vector3(-0.38, 0.03, 0.89)]},
	11: {"scale": 1.0, "seats": [Vector3(-0.40, 0.95, -1.60), Vector3(0.40, 0.95, -1.60)]},
	31: {"scale": 1.0, "seats": [Vector3(-0.40, 0.95, -1.60), Vector3(0.40, 0.95, -1.60)]},
	9: {"scale": 1.0, "seats": [Vector3(-0.48, 0.92, -1.55), Vector3(0.48, 0.92, -1.55)]},
}

## GLEICHMÄSSIGER MASSSTAB JE MODELL (Nutzer 2026-10-21: „die insassen drinne kleiner als die menschen draußen. ist das
## auto zu klein?“ → „nicht nur in der höhe sondern gleich überall skallieren“). scale_plan Variante A: nur so weit wie
## nötig, damit Insassen in voller Menschengröße auf den tiefen Sitzen (CABIN_SEATS) Platz haben; alle anderen 1,0
## (Coupé, Ambulanz, LKW und Bulli fassen Vollgroße schon so). Skaliert wird das MESH beim Laden (_scale_mesh, Ecken × k),
## NIE ein Knoten: traffic._place schreibt die Basis jedes Bild neu, und Lichter, Schwebefelder und Insassen würden falsch
## mitwachsen. Alles danach (Vermessung, Anbaupunkte, Glas, Sitze, TYPES-Maße) sieht den skalierten Wagen.
## Config.CAR_SCALE = false: Originalgröße; die Insassen schrumpfen dann auf 1/k (gleiche Lage relativ zum Wagen).
const CAR_SCALE := {8: 1.30, 0: 1.22, 21: 1.17, 14: 1.22, 24: 1.22, 2: 1.30, 28: 1.30}
## ABGERUNDETE MODELLE (Nutzer 2026-10-21: „die autos sind noch echt kantig, bischen abrunden“, round_plan): neben
## jeder Stadt-.glb liegt NN_name_round.glb (tools/swars_round_vehicles.py, Blender-Fase 12 cm am UNSKALIERTEN Modell,
## Hüllbox = Original). Gezeichnet und in Glas/Kabine geteilt wird die runde Form; Maße, Versatz und Anbaupunkte
## (Lampen, Leuchtbalken, Lichter) misst _measure weiter am ORIGINAL – an der runden Form rutschten die Frontleisten
## des Taxis auf die gerundeten Flügelspitzen. Fehlt die Datei (Bikes, Zelot) oder passt ihre Hülle nicht: Original.
## Config.CAR_ROUND = false: überall das Original.
const ROUND_SUFFIX := "_round"
const ROUND_BOX_TOLERANCE := 0.01      # m (× Maßstab): so weit darf die Hülle der runden Form abweichen
## Meta am Wagenknoten (build): der Modellmaßstab k (CAR_SCALE bzw. 1,0). Dazu im Ergebnis von build() und im
## Modell-Vorrat (model_shape) "scale" = k und "round" = runde Form geladen.
const SCALE_META := "car_scale"
## Ab diesem Kameraabstand das alte, opake "Body" statt Glas und Kabine (Rand = Hysterese, ohne Überblenden).
const CABIN_RANGE := Config.CAR_CABIN_RANGE
const CABIN_RANGE_MARGIN := 5.0
## Kabinenschale: zur Mitte der Glas-Hülle gestaucht, damit sie nie mit der Karosserie flimmert (Verkohlen setzt
## material_override auf ALLE Meshes des Wagens, auch auf die Kabine).
const CABIN_SHRINK := 0.985
## Sitzlehne: Quader (Breite, Höhe, Tiefe) × scale, Mitte = Sitz + SEAT_BACK_AT × scale, um SEAT_BACK_TILT rad nach
## hinten gekippt
const SEAT_BACK_SIZE := Vector3(0.40, 0.50, 0.08)
const SEAT_BACK_AT := Vector3(0.0, 0.30, 0.20)
const SEAT_BACK_TILT := 0.15
## Metas an "Cabin": Sitze (Array[Vector3], Wagen-Raum) und Maßstab der Insassen dort (car_occupants.gd)
const SEATS_META := "cabin_seats"
const SEAT_SCALE_META := "cabin_seat_scale"
## SEITENSCHEIBE RUNTER (Nutzer 2026-10-21, wörtlich: „wenn die waffe aus dem auto gehalten wird, geht die seitenscheibe
## runter“): Lage der Seitenscheiben für car_glass_clear.gdshader, EINMAL je Modell in _cabin_info (_window_info) aus den
## Glas-Ecken der skalierten, runden Karosserie und den Sitzen gerechnet und beim Bau als Instanz-Parameter win_z/win_y/win_x an
## "BodyGlass" gesetzt (auch am Rumpf "Hull" der Flugstreife – sie baut über build()). Dieselben Werte stehen als Meta WIN_META an
## "BodyGlass" ({z, y, x, rows}) – car_occupants fährt damit win_down je Kanal und schickt sie bei jeder Bewegung neu mit (ein
## material_override, z. B. Wärmebild, setzt Instanz-Parameter in Godot auf die Vorgabe zurück).
##   Seitenscheibe: Glas-Ecke mit |Normale.x| >= WIN_SIDE_NX (dieselbe Schwelle wie im Shader); Dach (Rauchglas) nie.
##   Reihen: liegen die Sitze mehr als WIN_ROW_GAP × k hintereinander, teilt die Mitte zwischen vorderer und hinterer Sitzreihe
##           jede Seite in vorn (z_min … Mitte) und hinten (Mitte … z_max); sonst gehört die ganze Seite der einen Reihe.
##   rows:   Reihe je Sitz (0 vorn, 1 hinten) – Kanal von win_down = Reihe × Seite des ausgestreckten Arms (0 vorn links,
##           1 vorn rechts, 2 hinten rechts, 3 hinten links; bei Streife/Limousine also genau der Platz).
const WIN_META := "win_glass"
const WIN_SIDE_NX := 0.45
const WIN_ROW_GAP := 0.3

const MODEL_DIR := "res://assets/models/swars_vehicles/"
## SW-Objektnummer (= VehicleObjectModel des Spiels) -> Datei ohne ".glb". Nur was die Stadt benutzt.
const MODEL_FILES := {
	0: "00_civil_car_black", 1: "01_delorean_grey", 2: "02_hoverbike_brown", 3: "03_zealot_transport_red",
	8: "08_police_car", 9: "09_police_van", 10: "10_utility_small_yellow", 11: "11_truck_bullfrog",
	12: "12_fire_truck", 13: "13_ambulance", 14: "14_taxi_yellow", 21: "21_civil_car_red",
	22: "22_delorean_yellow", 24: "24_taxi_red", 28: "28_hoverbike_brown_accel", 31: "31_truck_manga",
}

## Fahrzeugtypen.
##   models:   SW-Objektnummern; je Wagen wird EINES gezogen. Das ersetzt die frühere Zufallsfarbe und zieht wie sie
##             genau eine Zufallszahl – die Stadt (Typen, Plätze, alles danach) bleibt dieselbe.
##   length/width/height: das GRÖSSTE Modell des Typs in Metern NACH dem Modellmaßstab (manifest.json × CAR_SCALE, auf
##             1 cm aufgerundet; ohne Config.CAR_SCALE die Originalmaße). traffic.gd und alle Treffer-, Tür- und
##             Abstandsrechnungen lesen sie hier; build() warnt, wenn ein Modell größer ist.
##   seats:    Plätze (der Trupp hat 4). Früher aus der Länge abgeleitet – die SW-Maße passen nicht mehr zu der Regel
##             (Streife 4,60 m, Flugtaxi soll den ganzen Trupp tragen).
##   weight:   Häufigkeit im Zufallsverkehr (0 = nur gezielt gesetzt: Müllabfuhr, Flugwagen).
##   lightbar: zwei abwechselnd blinkende Farben auf dem Dach; pads: Farbe der Schwebefelder (sonst Eisblau).
##   lean:     Faktor für Kurvenneigung, Nicken und Drift des Schwebens (traffic._hover); hohe und breite Kästen kleiner,
##             sonst schleift die tiefe Kante. Flugwagen und Flugstreife lesen ihn nicht.
## Die breiten SW-Wagen (Taxi 3,98 m skaliert, Transporter 3,49 m) sind breiter als eine 3-m-Spur. Das ist gewollt
## (echte Größe); traffic.gd begrenzt darum die Rammreichweite zur Seite auf die Fahrbahn und stellt Parkplätze nur mit
## schmalen Wagen voll (random_type(max_width)).
## Die Maße der skalierten Typen (sedan, taxi, bike, police, skycab) stehen als "a if _SCALED else b" da: a = Modell ×
## CAR_SCALE, b = Original. Bleibt ein konstanter Ausdruck – andere Skripte dürfen TYPES weiter in const verwenden.
const _SCALED := Config.CAR_SCALE
const TYPES := {
	# 4 Sitze: Auf Parkplätzen (Buchten nur bis 2,3 m Breite) ist die Limousine fast der einzige Wagen – mit 2 Sitzen
	# hätte der Trupp dort keinen Wagen mehr gefunden. Ein 4,1 m langer Wagen fasst vier Leute.
	"sedan": {"models": [0, 21], "length": 4.86 if _SCALED else 4.10, "width": 2.66 if _SCALED else 2.27,
		"height": 1.02 if _SCALED else 0.87, "seats": 4, "weight": 3,
		"lean": 1.0},
	"coupe": {"models": [1, 22], "length": 4.78, "width": 3.01, "height": 1.43, "seats": 2, "weight": 2,
		"lean": 0.85},
	"taxi": {"models": [14, 24], "length": 6.57 if _SCALED else 5.38, "width": 3.98 if _SCALED else 3.27,
		"height": 1.63 if _SCALED else 1.34, "seats": 4, "weight": 2,
		"lean": 0.8},
	# Das Schwebebike legt sich am weitesten in die Kurve: schmal, viel Luft unter der Kante – wie ein Motorrad
	"bike": {"models": [2, 28], "length": 5.86 if _SCALED else 4.51, "width": 2.18 if _SCALED else 1.68,
		"height": 2.18 if _SCALED else 1.68, "seats": 2, "weight": 1,
		"lean": 1.2},
	"truck": {"models": [11, 31], "length": 4.31, "width": 3.41, "height": 2.36, "seats": 2, "weight": 0.5,
		"lean": 0.6},
	"police": {"models": [8], "length": 5.98 if _SCALED else 4.60, "width": 2.89 if _SCALED else 2.22,
		"height": 1.18 if _SCALED else 0.91, "seats": 4, "weight": 1, "lean": 1.0,
		"lightbar": [Color(1.0, 0.1, 0.1), Color(0.2, 0.4, 1.0)], "pads": Color(0.52, 0.30, 1.00)},
	# POLIZEI-BULLI (Nutzer 2026-10-21: „bis zu 8 polizisten drin“): 8 Sitze, nur am Boden (2,57 m passen nicht unter den Skywalk).
	# Gewicht und Stelle in der Liste bleiben – random_type zieht damit bitgleich wie vorher.
	"van": {"models": [9], "length": 4.81, "width": 3.50, "height": 2.57, "seats": 8, "weight": 1, "lean": 0.55,
		"lightbar": [Color(0.2, 0.45, 1.0), Color(0.2, 0.45, 1.0)]},
	"ambulance": {"models": [13], "length": 4.16, "width": 2.57, "height": 1.02, "seats": 4, "weight": 1, "lean": 0.9,
		"lightbar": [Color(1.0, 0.1, 0.1), Color(1.0, 1.0, 1.0)]},
	# "loop": false – die Feuerwehr wendet nur am Boden (scale_plan §4.5; traffic._loop_type_ok liest den Schlüssel)
	"fire": {"models": [12], "length": 6.33, "width": 2.71, "height": 2.02, "seats": 4, "weight": 0.5, "lean": 0.6,
		"lightbar": [Color(1.0, 0.1, 0.1), Color(0.2, 0.4, 1.0)], "loop": false},
	# Stadtreinigung: garbage_truck.gd setzt sie gezielt (traffic.spawn_service). Der kleine gelbe Nutzwagen mit
	# Warnstreifen aus SW – eine Trommel hat er nicht mehr, garbage_truck dreht dann eben nichts.
	"garbage": {"models": [10], "length": 2.24, "width": 1.74, "height": 1.46, "seats": 2, "weight": 0, "lean": 0.8,
		"lightbar": [Color(1.0, 0.62, 0.06), Color(1.0, 0.62, 0.06)]},
	# FLUGWAGEN (sky_cars.gd): In SW fliegen dieselben Modelle. "flyer" färbt die Schwebefelder in der Signaturfarbe
	# des Flugsystems (Config.SKY_SIGNATURE) und lässt Lichtkegel und Unterbodenleuchte weg (siehe build).
	"skycar": {"models": [1, 22], "length": 4.78, "width": 3.01, "height": 1.43, "seats": 2, "weight": 0,
		"lean": 1.0, "flyer": true},
	"skycab": {"models": [14, 24], "length": 6.57 if _SCALED else 5.38, "width": 3.98 if _SCALED else 3.27,
		"height": 1.63 if _SCALED else 1.34, "seats": 4, "weight": 0,
		"lean": 1.0, "flyer": true},
}

## Modelle für den Deko-Flugverkehr hoch über den Straßen (flying_traffic.gd): alles, was in SW auch fliegt.
const SKY_TRAFFIC_MODELS := [8, 14, 1, 11, 24, 22, 2, 3, 31, 21, 28, 0]

const HEADLIGHT_ENERGY := 4.0
const TAIL_LIGHT_ENERGY := 1.2
const BRAKE_LIGHT_ENERGY := 3.5
## Eigenleuchten der SW-Texturen (Anteil der Texturfarbe). Die Originaltexturen sind dunkel (Mittel 0,08–0,25);
## nur vom Mond beleuchtet wären die meisten Wagen nachts schwarze Flecken. 0,5 wie CHARACTER_GLOW bei den Figuren:
## Der hellste Texel bleibt mit Mondlicht bei etwa 1,0 und damit unter der Glow-Schwelle.
const VEHICLE_GLOW := 0.5
const PAD_COLOR := Color(0.3, 0.6, 1.0)
const LIGHTBAR_ENERGY := 8.0

const FLYER_FOG_ENERGY := 1.5         # Scheinwerfer im Nebel: wie police_drones – 4,0 hinge als Keil in der Luft

var _ctx: BuildContext
## Modell-Vorrat: SW-Nummer -> {mesh, classes, offset, size, front, back, roof ...} (siehe _measure), bei Modellen mit
## Glas dazu {glass_mesh, glass_classes, cabin_mesh, seats, seat_scale, glass_box, roof_y} (siehe _cabin_info). STATISCH:
## Stadtverkehr, Flugwagen, Flugstreife und Deko-Flugverkehr haben je einen eigenen Bauer, teilen sich aber dieselben
## Meshes und Materialien – nur so instanziert Godot gleiche Modelle zusammen (Draw Calls).
## Wie bei MeshFactory gehört dazu release() beim Verlassen – sonst hängen die Ressourcen am Prozessende.
static var _models := {}
## Materialklasse der SW-Flächen (body, shiny, unlit, cutout, glow) -> Material, für alle Modelle gemeinsam.
static var _materials := {}
static var _warned := {}
## Gebaute Wagen mit Schwebefeldern (alle Bauer zusammen): gibt jedem Wagen eine eigene Pulsphase, ohne eine
## Zufallszahl zu ziehen (aus _ctx.rng zu ziehen verschöbe die ganze Stadt). release() setzt ihn zurück, damit ein
## neuer Stadtbau dieselben Phasen bekommt.
static var _pad_count := 0
## UNTERBODEN (Salto-Wende, Testlauf 2026-09-29): Die Original-Modelle tragen unten eine UNBELEUCHTETE Fläche (Klasse
## unlit, bei drei Modellen body) mit einer weißen Triebwerksscheibe, grünen Leisten und roten Punkten – Atlasfeld
## UNDERSIDE_RECT, das NUR von nach unten zeigenden Flächen benutzt wird (geprüft über alle 40 .glb). Von oben nie zu
## sehen. In der Salto-Wende hängt der Wagen im Scheitel aber kopfüber, und die Scheibe brannte als pfirsichfarbener
## Fleck aus, größer als die Schwebefelder (unbeleuchtetes Weiß über der Glow-Schwelle; die Prüfung hielt ihn für das
## Unterlicht). Einmal beim Laden werden die grauweißen Texel des Feldes in die Farbe der Schwebefelder getaucht und
## gedämpft: Die Scheibe liest sich als Teil des Schwebeantriebs, Leisten und Punkte bleiben wie im Original.
const UNDERSIDE_RECT := Rect2(0.031, 0.5, 0.032, 0.063)   # Anteil der Atlasgröße (1024 x 512: x 32–63, y 256–287)
const UNDERSIDE_GLOW := 0.5
static var _atlases := {}   # RID des Original-Atlas -> Atlas mit gedämpfter Unterbodenscheibe


func _init(ctx: BuildContext) -> void:
	_ctx = ctx


## Gemeinsamen Vorrat freigeben (combat._exit_tree, zusammen mit MeshFactory.release()).
static func release() -> void:
	_models.clear()
	_materials.clear()
	_warned.clear()
	_atlases.clear()
	_pad_count = 0


## Zufälliger Fahrzeugtyp, gewichtet nach "weight". max_width (Parkplatzbuchten): Fällt der Zug auf einen breiteren
## Typ, wird daraus eine Limousine – so bleibt der Anteil jedes erlaubten Typs wie ohne Filter (die Streife stand
## sonst auf jedem fünften Parkplatz statt auf jedem zwölften). Zieht immer genau EINE Zufallszahl.
func random_type(max_width := INF) -> String:
	var total := 0.0
	for type_name: String in TYPES:
		total += float(TYPES[type_name]["weight"])
	var roll := _ctx.rng.randf() * total
	for type_name: String in TYPES:
		roll -= float(TYPES[type_name]["weight"])
		if roll < 0.0:
			return type_name if float(TYPES[type_name]["width"]) <= max_width else "sedan"
	return "sedan"


## Baut ein Fahrzeug. Liefert:
##   node:          das Fahrzeug (Vorwärts = -Z, Unterkante bei y = 0, Mitte der Grundfläche im Ursprung)
##   lightbar:      [Lampe A, Lampe B] oder [] – abwechselnd sichtbar schalten
##   beacon:        OmniLight3D des Blaulichts oder null, beacon_colors: [Farbe A, Farbe B]
##   tail_light:    OmniLight3D des Rücklichts (für Bremslicht)
##   hover:         Schwebefelder und Unterbodenlicht (beim Parken aus), headlight: Scheinwerfer
##   lamps:         die Leuchtstreifen vorn und hinten (MeshInstance3D) – traffic.gd hängt darauf im Warnblinker
##                  ein anderes Material; sie gehören sonst niemandem und bleiben beim Parken sichtbar
##   model:         die gezogene SW-Objektnummer
##   cabin:         MeshInstance3D "Cabin" (dunkler Innenraum hinter den durchsichtigen Scheiben) oder null – Modell
##                  ohne Glas (Müllwagen, Feuerwehr, Ersatzkasten) oder Config.CAR_GLASS aus
##   seats:         Sitze im Wagen-Raum (Sitzfläche Mitte, CABIN_SEATS), nur MIT Kabine, sonst leer: Wo keine Scheibe
##                  durchsichtig ist, braucht niemand Insassen. seat_scale: Maßstab der Insassen dort (1,0 = volle
##                  Menschengröße; nur mit Config.CAR_SCALE = false kleiner)
##   scale:         Modellmaßstab k des gezogenen Modells (CAR_SCALE, sonst 1,0) – steht auch als Meta SCALE_META am
##                  Knoten. Alle Maße, Anbaupunkte und Sitze sind schon skaliert; wer eigene Teile in Modellmaßen
##                  setzt (Fensterhalterungen, Landeboxen), multipliziert mit k. round: runde Form (CAR_ROUND) geladen
## Mit Kabine liegt neben "Body" noch "BodyGlass" (dieselbe Karosserie mit durchsichtigen Scheiben). Beide und
## "Cabin" schaltet allein die Sichtweite (siehe _glass_parts); wer eigene Teile in die Kabine setzt (Insassen),
## hängt sie genauso per visibility_parent an "Body".
## Nur Flugwagen (TYPES mit "flyer") zusätzlich: rings, discs und cones – alle LEER. SW-Flugwagen haben keine
## Turbinen, und das Leuchten darunter (vier Lichtkegel, Lichthof auf dem Boden) hat der Nutzer entfernen lassen.
## Ebenso fehlt Flugwagen die Unterbodenleuchte "Underglow"; sky_cars.gd kommt mit beidem zurecht.
func build(type_name: String) -> Dictionary:
	var spec: Dictionary = TYPES[type_name]
	var model: int = _ctx.pick(spec["models"])
	var flyer: bool = spec.get("flyer", false)
	var mats := _ctx.materials

	var root := Node3D.new()
	root.name = "Car_" + type_name
	var shape := _shape(model, spec)
	var body := _body(model, spec, mats)
	root.add_child(body)
	# Nahansicht mit durchsichtigen Scheiben und Kabine (zieht keine Zufallszahl: die Teilung steht je Modell fest)
	var cabin := _glass_parts(root, body, shape)
	var size: Vector3 = shape["size"]   # Breite, Höhe, Länge
	_check_size(type_name, spec, size)

	# Schwebefelder unter dem Boden: Grundfarbe Eisblau, die Streife Violett, Flugwagen in der Signaturfarbe ihres
	# Systems. Der Abstand zum Blau des Leuchtbalkens muss groß bleiben, sonst geht der blaue Blitz im Dauerleuchten unter.
	var pad_color: Color = Config.SKY_SIGNATURE if flyer else spec.get("pads", PAD_COLOR)
	var pad_mat := _pad_material(pad_color)
	var hover_parts: Array[Node3D] = []
	# Pulsphase je Feld (i = 0 vorn, 1 hinten): Der Goldene Winkel (2,4 rad) verteilt aufeinanderfolgende Wagen
	# gleichmäßig über den Kreis, das hintere Feld läuft 1,1 rad nach – so wandert der Puls über den Wagen. Einmal
	# gesetzt, kostet das Pulsieren danach keine CPU mehr (Instanz-Uniform; das Material bleibt für alle dasselbe).
	var pad_phase := fposmod(float(_pad_count) * 2.39996, TAU)
	var pad_z := [-size.z * 0.22, size.z * 0.26]
	for i in pad_z.size():
		var z: float = pad_z[i]
		var pad := MeshFactory.instance(MeshFactory.box(Vector3(size.x * 0.4, 0.08, size.z * 0.22)), pad_mat,
			Vector3(0.0, -0.03, z), false)
		pad.set_instance_shader_parameter("phase", pad_phase + 1.1 * float(i))
		root.add_child(pad)
		hover_parts.append(pad)
	_pad_count += 1

	# Leuchtstreifen vorn (weiß) und hinten (rot), dicht vor der Karosserie an den Stellen, die _measure an der echten
	# Nase und am echten Heck gefunden hat. Sie gehen als "lamps" hinaus: Der Warnblinker eines Fahrers in Panik
	# (traffic.gd) legt ihnen per material_override ein Bernstein-Material über und nimmt es mit null wieder weg.
	# Darum sitzt ihr EIGENES Leuchten als Oberflächen-Material darunter, nicht im material_override.
	var lamps: Array[MeshInstance3D] = []
	for at: Vector3 in shape["front"]:
		var front := MeshFactory.instance(MeshFactory.box(Vector3(0.22, 0.07, 0.06)), null, at + Vector3(0.0, 0.0, -0.03), false)
		front.set_surface_override_material(0, mats.emissive(Color(0.9, 0.95, 1.0), 6.0))
		root.add_child(front)
		lamps.append(front)
	for at: Vector3 in shape["back"]:
		var back := MeshFactory.instance(MeshFactory.box(Vector3(0.36, 0.07, 0.06)), null, at + Vector3(0.0, 0.0, 0.03), false)
		back.set_surface_override_material(0, mats.emissive(Color(1.0, 0.05, 0.05), 5.0))
		root.add_child(back)
		lamps.append(back)

	# --- Echte Lichtquellen -----------------------------------------------------------
	# Scheinwerfer: ein breiter Lichtkegel nach vorn, leicht nach unten (im Nebel als Strahl sichtbar)
	var nose: Vector3 = shape["nose"]
	var headlight := SpotLight3D.new()
	headlight.name = "Headlight"
	headlight.light_color = Color(0.9, 0.95, 1.0)
	headlight.light_energy = HEADLIGHT_ENERGY
	headlight.spot_range = 18.0
	headlight.spot_angle = 32.0
	headlight.spot_attenuation = 0.8
	headlight.light_volumetric_fog_energy = 4.0  # sichtbarer Lichtkegel im Nebel
	headlight.position = nose + Vector3(0.0, 0.0, -0.1)
	headlight.rotation.x = deg_to_rad(-14.0)  # SpotLight leuchtet entlang -Z
	# KELLER: Scheinwerfer reichen 18 m – nie durch die Erde in Keller und Tunnel (Untergrund-Sichtebene auslassen)
	headlight.light_cull_mask = Config.SURFACE_LIGHT_MASK
	if flyer:
		# Aus der Höhe steiler nach unten und wenig Nebelenergie: Mit 4,0 hinge vor einem Flugwagen ein 32° breiter
		# heller Keil in der Luft (dieselbe Korrektur wie bei police_drones._build_model).
		headlight.rotation.x = deg_to_rad(-30.0)
		headlight.light_volumetric_fog_energy = FLYER_FOG_ENERGY
		headlight.shadow_enabled = false
	root.add_child(headlight)

	# Rücklicht: rotes Leuchten hinter dem Heck, beim Bremsen heller (siehe Traffic)
	var tail: Vector3 = shape["tail"]
	var tail_light := MeshFactory.omni_light(Color(1.0, 0.08, 0.05), TAIL_LIGHT_ENERGY, 3.5, tail + Vector3(0.0, 0.0, 0.4))
	tail_light.name = "TailLight"
	tail_light.light_cull_mask = Config.SURFACE_LIGHT_MASK   # KELLER: wie der Scheinwerfer
	root.add_child(tail_light)

	# Unterbodenleuchte der Schwebefelder, nur auf der Straße. Breite SW-Wagen bekommen etwas mehr Reichweite
	# (höchstens 4,2 m: ein Licht je Wagen, und der Verkehr hat kein Sichtweiten-Limit), sonst bliebe der Hof ganz
	# unter dem Blech. Flugwagen bekommen KEINE: Ihr Lichthof beim Landen war ein weißer Fleck unter dem Wagen, den
	# der Nutzer nicht wollte (sky_cars.gd sucht sie mit get_node_or_null und kommt ohne aus).
	if not flyer:
		var underglow := MeshFactory.omni_light(pad_color, 1.6, minf(3.2 * maxf(1.0, size.x / 2.0), 4.2),
			Vector3(0.0, -0.25, 0.0))
		underglow.name = "Underglow"
		root.add_child(underglow)
		hover_parts.append(underglow)

	var lightbar: Array[Node3D] = []
	var beacon: OmniLight3D = null
	var beacon_colors: Array = []
	if spec.has("lightbar"):
		beacon_colors = spec["lightbar"]
		var roof: Array = shape["roof"]
		var lamp_size := Vector3(minf(size.x * 0.22, 0.46), 0.12, 0.32)
		for i in 2:
			var at: Vector3 = roof[i]
			var lamp := MeshFactory.instance(MeshFactory.box(lamp_size), mats.emissive(beacon_colors[i], LIGHTBAR_ENERGY),
				at + Vector3(0.0, 0.06, 0.0), false)
			root.add_child(lamp)
			lightbar.append(lamp)
		# Ein Licht fürs Blaulicht, das im Takt der Lampen die Farbe wechselt
		beacon = MeshFactory.omni_light(beacon_colors[0], 4.0, 11.0, Vector3(0.0, maxf(roof[0].y, roof[1].y) + 0.6, 0.0))
		beacon.name = "Beacon"
		root.add_child(beacon)

	var k := float(shape.get("scale", 1.0))
	root.set_meta(SCALE_META, k)
	var result := {
		"node": root, "lightbar": lightbar, "beacon": beacon, "beacon_colors": beacon_colors,
		"tail_light": tail_light, "hover": hover_parts, "headlight": headlight, "lamps": lamps, "model": model,
		"cabin": cabin, "seats": (shape["seats"] as Array).duplicate() if cabin != null else [],
		"seat_scale": float(shape.get("seat_scale", 1.0)) if cabin != null else 1.0,
		"scale": k, "round": bool(shape.get("round", false)),
	}
	if flyer:
		var rings: Array[MeshInstance3D] = []
		var discs: Array[MeshInstance3D] = []
		var cones: Array[MeshInstance3D] = []
		result.merge({"rings": rings, "discs": discs, "cones": cones})
		_quiet_parts(root)
	return result


## Nur die Karosserie eines SW-Modells, Grundfläche mittig im Ursprung, Unterkante auf y = 0 – für Fahrzeuge ohne
## Spielteile (flying_traffic.gd). Ersatzkasten, wenn das Modell fehlt.
static func model_body(model: int, mats) -> MeshInstance3D:
	return _body(model, {}, mats)


## Maße und Anbaupunkte eines Modells (siehe _measure); leer, wenn es nicht geladen werden kann.
static func model_shape(model: int) -> Dictionary:
	return _shape(model, {})


## Gleichmäßiger Maßstab eines SW-Modells (CAR_SCALE; 1,0 bei Config.CAR_SCALE = false oder ohne Eintrag). Ohne Laden.
static func model_scale(model: int) -> float:
	return float(CAR_SCALE.get(model, 1.0)) if Config.CAR_SCALE else 1.0


## Maßstab eines Fahrzeugtyps (TYPES): der des größten Modells – alle Modelle eines Typs teilen ihn heute.
static func type_scale(type_name: String) -> float:
	var k := 1.0
	for m: int in (TYPES.get(type_name, {}) as Dictionary).get("models", []):
		k = maxf(k, model_scale(m))
	return k


# ==============================================================================
#  SW-MODELLE
# ==============================================================================

## Die Karosserie: das geteilte Mesh aus der .glb, eigene Materialien je Flächenklasse als Oberflächen-Material
## (NIE material_override – den setzen Warnblinker, Verkohlen und Wärmebild als Schalter und nehmen ihn mit null
## wieder weg). Nicht in die globale Beleuchtung: ein fahrendes, leicht leuchtendes Teil ist keine statische Quelle.
static func _body(model: int, spec: Dictionary, mats) -> MeshInstance3D:
	var info := _model(model)
	var body: MeshInstance3D
	if info.is_empty():
		var size := _spec_size(spec)
		body = MeshFactory.instance(MeshFactory.box(size), mats.make(Color(0.36, 0.37, 0.42), 0.5, 0.2), Vector3(0.0, size.y / 2.0, 0.0))
	else:
		body = MeshInstance3D.new()
		body.mesh = info["mesh"]
		body.position = info["offset"]
		var classes: PackedStringArray = info["classes"]
		for i in classes.size():
			body.set_surface_override_material(i, _class_material(classes[i], info["atlas"]))
	body.name = "Body"
	body.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return body


## "BodyGlass" und "Cabin" neben das Original-"Body" hängen (nur Modelle mit _cabin_info), liefert die Kabine oder null.
## Gleiche Materialregel wie _body: je Fläche ein Oberflächen-Material aus dem gemeinsamen Vorrat, nie
## material_override (Warnblinker, Verkohlen und Wärmebild schalten ihn). Die Glasfläche ist transparent und schreibt
## keine Tiefe: Umriss und Tiefenschärfe sehen die Kabine dahinter.
## UMSCHALTEN NAH/FERN ohne Skriptkosten: "Body" wird erst ab CABIN_RANGE gezeichnet (visibility_range_begin), und
## "BodyGlass" und "Cabin" hängen per visibility_parent an "Body" – Godot zeigt sie GENAU DANN, wenn "Body" wegen der
## Nähe ausgeblendet ist (Godots HLOD-Regel). Getrennte Sichtweiten (Body ab 80 m, BodyGlass bis 80 m) wären nicht
## sicher: Ein Wagen, der im Hysterese-Rand (75–85 m) entsteht, wäre bei beiden ausgeblendet, und police_drones
## setzt visibility_range_end auf ALLE Teile seines Rumpfs (140 m) – dann lägen Body und BodyGlass doppelt übereinander.
static func _glass_parts(root: Node3D, body: MeshInstance3D, shape: Dictionary) -> MeshInstance3D:
	if not shape.has("glass_mesh"):
		return null
	var atlas: Texture2D = shape["atlas"]
	var classes: PackedStringArray = shape["classes"]
	var glass_classes: PackedInt32Array = shape["glass_classes"]
	var glass := MeshInstance3D.new()
	glass.name = "BodyGlass"
	glass.mesh = shape["glass_mesh"]
	glass.position = shape["offset"]
	for i in glass_classes.size():
		var cls := "glass_clear" if glass_classes[i] < 0 else classes[glass_classes[i]]
		glass.set_surface_override_material(i, _class_material(cls, atlas))
	glass.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Seitenscheiben für „Scheibe runter“ (WIN_META): Lage je Modell, win_down bleibt 0 (alle Scheiben oben)
	if shape.has("win"):
		var win: Dictionary = shape["win"]
		glass.set_meta(WIN_META, win)
		glass.set_instance_shader_parameter("win_z", win["z"])
		glass.set_instance_shader_parameter("win_y", win["y"])
		glass.set_instance_shader_parameter("win_x", win["x"])
	root.add_child(glass)
	var cabin := MeshInstance3D.new()
	cabin.name = "Cabin"
	cabin.mesh = shape["cabin_mesh"]
	cabin.set_surface_override_material(0, _class_material("cabin", atlas))
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cabin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Die Sitze am Knoten: car_occupants.gd setzt die Insassen-Büsten daran, ohne Modell oder Typ kennen zu müssen (auch am Rumpf
	# der Flugstreife). Das Array gehört dem Modell-Vorrat – nur lesen.
	cabin.set_meta(SEATS_META, shape["seats"])
	cabin.set_meta(SEAT_SCALE_META, float(shape.get("seat_scale", 1.0)))
	root.add_child(cabin)
	body.visibility_range_begin = CABIN_RANGE
	body.visibility_range_begin_margin = CABIN_RANGE_MARGIN
	body.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	var to_body := NodePath("../" + String(body.name))
	glass.visibility_parent = to_body
	cabin.visibility_parent = to_body
	return cabin


## Maße und Anbaupunkte: aus dem Modell, sonst (Modell fehlt) aus den TYPES-Maßen als Kasten.
static func _shape(model: int, spec: Dictionary) -> Dictionary:
	var info := _model(model)
	if not info.is_empty():
		return info
	var size := _spec_size(spec)
	return _box_shape(size)


static func _spec_size(spec: Dictionary) -> Vector3:
	return Vector3(float(spec.get("width", 2.0)), float(spec.get("height", 0.9)), float(spec.get("length", 4.4)))


## Modell laden und vermessen (einmal je Nummer). Normalweg ist die importierte Szene. Wird das Spiel aus der
## Projektverwaltung gestartet, ohne dass der Editor die .glb je gesehen hat, gibt es keinen Import – dann wird
## die Datei direkt gelesen (GLTFDocument, geht nur im Projektordner; ein Export hat immer den Import).
## Scheitert beides: leerer Eintrag, eine Warnung, und der Wagen wird ein grauer Kasten in TYPES-Größe.
## Reihenfolge (scale_plan §5, round_plan): Original laden -> Mesh × k (model_scale) -> vermessen (Versatz, Maße,
## Anbaupunkte am Original) -> runde Form laden, × k, Hülle gegen das Original prüfen, als Karosserie einsetzen ->
## Glas teilen und Kabine bauen (_cabin_info, auf der runden, skalierten Form). Kein Zufall, einmal je Modell.
static func _model(model: int) -> Dictionary:
	if _models.has(model):
		return _models[model]
	var info := {}
	var path := MODEL_DIR + String(MODEL_FILES.get(model, "")) + ".glb"
	if MODEL_FILES.has(model):
		var mesh := _load_mesh(path)
		if mesh != null:
			var k := model_scale(model)
			if k != 1.0:
				mesh = _scale_mesh(mesh, k)
			info = _measure(mesh)
			info["scale"] = k
			info["round"] = false
			var rounded := _round_mesh(model, path, k, mesh.get_aabb())
			if rounded != null:
				# Gleiche Hülle wie das Original: Versatz und Anbaupunkte gelten weiter, nur die Form und ihre Flächen
				# (Klassen) wechseln. Der Atlas ist derselbe (swv_atlas.png).
				info["mesh"] = rounded
				var classes := PackedStringArray()
				for i in rounded.get_surface_count():
					classes.append(_surface_class(rounded, i))
				info["classes"] = classes
				info["round"] = true
			if Config.CAR_GLASS and (GLASS_TILES.has(model) or GLASS_BAND.has(model)):
				info.merge(_cabin_info(model, info))
	# Detailstufen (mesh_lod.gd): _scale_mesh und die Glas-/Kabinen-Netze entstehen neu und verlieren damit die Stufen des
	# Imports (meshes/generate_lods). Einmal je Modell, in place – Vermessung und Glas oben lasen noch die volle Form.
	for key: String in ["mesh", "glass_mesh", "cabin_mesh"]:
		if info.get(key) is ArrayMesh:
			MeshLod.add_lods(info[key] as ArrayMesh)
	if info.is_empty() and not _warned.has(model):
		_warned[model] = true
		push_warning("vehicle_builder: SW-Modell %s nicht ladbar – Ersatzkasten" % path)
	_models[model] = info
	return info


## Erstes Mesh einer SW-.glb: aus dem Import, sonst direkt gelesen (siehe _model); null, wenn beides scheitert.
static func _load_mesh(path: String) -> Mesh:
	var mesh: Mesh = null
	if _imported(path):
		var scene := load(path) as PackedScene
		if scene != null:
			mesh = _scene_mesh(scene.get_state())
	if mesh == null:
		mesh = _gltf_mesh(path)
	return mesh


## Die abgerundete Form (NN_name_round.glb neben dem Original), mit demselben Maßstab k wie das Original; null =
## Original behalten: Config.CAR_ROUND aus, keine Datei (Schwebebikes, Zelot – still) oder die Hülle weicht um mehr als
## ROUND_BOX_TOLERANCE × k ab (dann einmal eine Warnung: Versatz und Anbaupunkte passten nicht mehr).
static func _round_mesh(model: int, path: String, k: float, want: AABB) -> Mesh:
	if not Config.CAR_ROUND:
		return null
	var round_path := path.trim_suffix(".glb") + ROUND_SUFFIX + ".glb"
	if not ResourceLoader.exists(round_path) and not FileAccess.file_exists(round_path):
		return null
	var mesh := _load_mesh(round_path)
	if mesh == null:
		return null
	if k != 1.0:
		mesh = _scale_mesh(mesh, k)
	var box := mesh.get_aabb()
	var err := 0.0
	for a in 3:
		err = maxf(err, maxf(absf(box.position[a] - want.position[a]), absf(box.end[a] - want.end[a])))
	if err > ROUND_BOX_TOLERANCE * k:
		var key := "round_%d" % model
		if not _warned.has(key):
			_warned[key] = true
			push_warning("vehicle_builder: %s hat eine andere Hülle (%s statt %s) – kantiges Original" % [round_path, box, want])
		return null
	return mesh


## Neues ArrayMesh mit allen Ecken × k (gleichmäßig in x, y und z). Normalen und Tangenten bleiben gültig, Material und
## Flächenname werden übernommen (_surface_class liest sie). Einmal je Modell beim Laden, nie je Bild.
static func _scale_mesh(src: Mesh, k: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in src.get_surface_count():
		var arr := src.surface_get_arrays(i)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for j in vs.size():
			vs[j] = vs[j] * k
		arr[Mesh.ARRAY_VERTEX] = vs
		out.add_surface_from_arrays(src.surface_get_primitive_type(i), arr)
		out.surface_set_material(i, src.surface_get_material(i))
		if src is ArrayMesh:
			out.surface_set_name(i, (src as ArrayMesh).surface_get_name(i))
	return out


## Hat Godot die Datei schon importiert? (Die .import-Datei nennt dann den Pfad der importierten Szene.) Ohne
## diese Prüfung meldete load() auf einer nie importierten .glb je Modell einen Fehler.
static func _imported(path: String) -> bool:
	var config := ConfigFile.new()
	if config.load(path + ".import") != OK:
		return ResourceLoader.exists(path)
	return String(config.get_value("remap", "path", "")) != ""


## Die .glb ohne Import lesen: erstes Mesh der Datei. Die Atlas-Textur holt GLTFDocument dabei selbst (relative URI).
static func _gltf_mesh(path: String) -> Mesh:
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		return null
	var meshes := state.get_meshes()
	if meshes.is_empty():
		return null
	var importer_mesh: ImporterMesh = meshes[0].mesh
	return importer_mesh.get_mesh() if importer_mesh != null else null


## Das Mesh aus der importierten Szene lesen, ohne sie zu instanzieren (kein Knoten, der wieder frei muss).
static func _scene_mesh(state: SceneState) -> Mesh:
	for n in state.get_node_count():
		for p in state.get_node_property_count(n):
			if state.get_node_property_name(n, p) == &"mesh":
				var value: Variant = state.get_node_property_value(n, p)
				if value is Mesh:
					return value
	return null


## Vermessen: Versatz (Grundfläche mittig, Unterkante 0), Maße, Flächenklassen und die Anbaupunkte
##   front / back: je zwei Punkte für die Leuchtstreifen, dicht an Nase und Heck
##   nose / tail:  Mitte vorn und hinten (Scheinwerfer, Rücklicht)
##   roof:         zwei Punkte auf dem Dach für den Blaulichtbalken
## Gefunden per Strahl gegen die Dreiecke des Modells; trifft ein Strahl nichts (schmale Nase), wird weiter innen
## und tiefer gesucht, zuletzt die Kante der Hüllbox genommen.
static func _measure(mesh: Mesh) -> Dictionary:
	var box := mesh.get_aabb()
	var center := box.get_center()
	var offset := Vector3(-center.x, -box.position.y, -center.z)
	var size := box.size
	var classes := PackedStringArray()
	var atlas: Texture2D = null
	for i in mesh.get_surface_count():
		classes.append(_surface_class(mesh, i))
		var imported := mesh.surface_get_material(i) as BaseMaterial3D
		if atlas == null and imported != null:
			atlas = imported.albedo_texture
	atlas = _underside_atlas(atlas)
	var faces := mesh.get_faces()
	for i in faces.size():
		faces[i] = faces[i] + offset
	var shape := _box_shape(size)
	var w := size.x
	var h := size.y
	var l := size.z
	var nose: Variant = _probe_end(faces, l, -1.0, [Vector2(0.0, h * 0.3), Vector2(0.0, h * 0.2), Vector2(0.0, h * 0.1),
		Vector2(0.0, h * 0.45)])
	var tail: Variant = _probe_end(faces, l, 1.0, [Vector2(0.0, h * 0.4), Vector2(0.0, h * 0.25), Vector2(0.0, h * 0.1),
		Vector2(0.0, h * 0.55)])
	if nose != null:
		shape["nose"] = nose
	if tail != null:
		shape["tail"] = tail
	var front: Array[Vector3] = []
	var back: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var at: Variant = _probe_end(faces, l, -1.0, [Vector2(side * w * 0.25, h * 0.3), Vector2(side * w * 0.16, h * 0.22),
			Vector2(side * w * 0.08, h * 0.15), Vector2(side * w * 0.04, h * 0.3)])
		# Schmale Nase (Schwebebike): kein Treffer weiter außen -> die Streifen dicht neben die Nasenspitze
		front.append(at if at != null else shape["nose"] + Vector3(side * 0.12, 0.0, 0.02))
		at = _probe_end(faces, l, 1.0, [Vector2(side * w * 0.32, h * 0.4), Vector2(side * w * 0.2, h * 0.3),
			Vector2(side * w * 0.1, h * 0.2), Vector2(side * w * 0.04, h * 0.4)])
		back.append(at if at != null else shape["tail"] + Vector3(side * 0.12, 0.0, -0.02))
	shape["front"] = front
	shape["back"] = back
	var roof: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var x := side * minf(w * 0.12, 0.4)
		var t := _ray(faces, Vector3(x, h + 1.0, 0.0), Vector3.DOWN)
		roof.append(Vector3(x, h + 1.0 - t if t < INF else h, 0.0))
	shape["roof"] = roof
	shape["mesh"] = mesh
	shape["offset"] = offset
	shape["classes"] = classes
	shape["atlas"] = atlas
	return shape


## Scheiben aus der Karosserie teilen und die Kabine dahinter bauen – EINMAL je Modell beim Laden (_model), ohne Zufall.
## Portiert aus der Probe glass_driver.gd (_split, _clip, _commit; Lauf 4). Liefert ({} = das Modell bleibt opak):
##   glass_mesh:    alle Originalflächen OHNE die Scheiben in Originalreihenfolge (leer gewordene fallen weg), danach
##                  EINE Glasfläche; deren Vertex-Farbe a = 1 kennzeichnet das Dach über der Kabine (Rauchglas)
##   glass_classes: je Fläche von glass_mesh der Index der Originalfläche, −1 = Glas
##   cabin_mesh:    EINE Fläche im Wagen-Raum: Rückseiten der ganzen Karosserie (zur Glas-Hüllmitte um CABIN_SHRINK
##                  gestaucht), Sitzlehnen, Bodenplatte – Vertex-Farbe wie in car_cabin.gdshader beschrieben
##   seats, seat_scale: aus CABIN_SEATS (× Modellmaßstab k); glass_box: Hülle der Scheiben (Wagen-Raum); roof_y: Dachhöhe über der Kabine
##   glass_tris, roof_tris: Zahl der Glas- und Dach-Dreiecke (für die Prüfung)
## Schnitt-Regeln:
##   BAND:   jedes Dreieck (außer unlit/glow) mit Normale y <= 0,97 wird an y = belt geteilt (Sutherland-Hodgman,
##           Normale und UV interpoliert), der Teil darüber ist Glas; beim Bulli zusätzlich an z = zmax, dahinter Blech.
##   Kachel: Dreiecke der Klassen body/shiny, deren UV-Mitte in einer Kachel aus GLASS_TILES liegt.
##   DACH:   flache Body-Dreiecke (Normale y > 0,9, bei BAND > 0,97) über der Kabine: Mitte y >= Glas-Oberkante − 0,12,
##           z innerhalb der Glas-Hülle ± 0,1, |x| innerhalb der Glas-Hülle + 0,1. Sie werden Rauchglas (a = 1).
##   Alle Längen hier (belt, zmax, 0,12, 0,1) gelten im UNSKALIERTEN Modell und werden mit k (info["scale"]) multipliziert.
static func _cabin_info(model: int, info: Dictionary) -> Dictionary:
	var src: Mesh = info["mesh"]
	var off: Vector3 = info["offset"]
	var classes: PackedStringArray = info["classes"]
	# Modellmaßstab: Gürtellinie, Kabinengrenze und Dach-Toleranzen stehen in UNSKALIERTEN Modellmaßen (GLASS_TILES
	# hängen an der UV und skalieren nicht)
	var ks := float(info.get("scale", 1.0))
	var band: Dictionary = (GLASS_BAND.get(model, {}) as Dictionary).duplicate()
	for key: String in ["belt", "zmax"]:
		if band.has(key):
			band[key] = float(band[key]) * ks
	var tiles: Array = GLASS_TILES.get(model, [])
	var keep := []        # je Originalfläche: Polygone, Ecke = [Lage im Wagen-Raum, Normale, UV]
	var glass := []       # Scheiben
	var roof_cand := []   # [Originalfläche, Polygon]: flach liegend – vielleicht das Dach über der Kabine
	var roof_polys := []
	var shell := []       # alle Original-Dreiecke für die Kabinenschale
	for s in src.get_surface_count():
		keep.append([])
		var arr := src.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var us: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		if ns.size() != vs.size() or us.size() != vs.size():
			push_warning("vehicle_builder: SW-Modell %d, Fläche %d ohne Normalen/UV – Scheiben bleiben opak" % [model, s])
			return {}
		var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var corners := ids.size() if ids.size() > 0 else vs.size()
		var cls := classes[s]
		for t in range(0, corners - 2, 3):
			var poly := []
			for k in 3:
				var ix := ids[t + k] if ids.size() > 0 else t + k
				poly.append([vs[ix] + off, ns[ix], us[ix]])
			shell.append(poly)
			var uvc: Vector2 = (poly[0][2] + poly[1][2] + poly[2][2]) / 3.0
			var nrm: Vector3 = (poly[0][1] + poly[1][1] + poly[2][1]).normalized()
			if cls == "unlit" or cls == "glow":
				keep[s].append(poly)
				continue
			if not band.is_empty():
				if nrm.y > 0.97:
					roof_cand.append([s, poly])
					continue
				var parts := _clip_poly(poly, 1, float(band["belt"]))   # [Teil >= belt, Teil < belt]
				if not (parts[1] as Array).is_empty():
					keep[s].append(parts[1])
				var up: Array = parts[0]
				if up.is_empty():
					continue
				if band.has("zmax"):
					var zp := _clip_poly(up, 2, float(band["zmax"]))
					if not (zp[0] as Array).is_empty():
						keep[s].append(zp[0])   # hinter der Kabine: Blech
					up = zp[1]
				if not up.is_empty():
					glass.append(up)
				continue
			var is_glass := false
			for r: Rect2 in tiles:
				if r.has_point(uvc):
					is_glass = true
			if is_glass:
				glass.append(poly)
			elif cls == "body" and nrm.y > 0.9:
				roof_cand.append([s, poly])
			else:
				keep[s].append(poly)
	if glass.is_empty():
		push_warning("vehicle_builder: SW-Modell %d hat keine Scheiben nach GLASS_TILES/GLASS_BAND – bleibt opak" % model)
		return {}
	# Glas-Hülle, dann das Dach darüber
	var gbox := AABB(glass[0][0][0], Vector3.ZERO)
	for poly: Array in glass:
		for v: Array in poly:
			gbox = gbox.expand(v[0])
	var roof_y := gbox.end.y
	var half_x := maxf(absf(gbox.position.x), absf(gbox.end.x)) + 0.1 * ks
	for rc: Array in roof_cand:
		var poly: Array = rc[1]
		var c: Vector3 = (poly[0][0] + poly[1][0] + poly[2][0]) / 3.0
		if c.y >= gbox.end.y - 0.12 * ks and c.z >= gbox.position.z - 0.1 * ks and c.z <= gbox.end.z + 0.1 * ks \
				and absf(c.x) <= half_x:
			roof_y = maxf(roof_y, c.y)
			roof_polys.append(poly)
		else:
			keep[int(rc[0])].append(poly)
	# Die geteilte Karosserie: Blech je Originalfläche, zuletzt EINE Glasfläche (Scheiben a = 0, Dach a = 1)
	var glass_mesh := ArrayMesh.new()
	var glass_classes := PackedInt32Array()
	for s in keep.size():
		if (keep[s] as Array).is_empty():
			continue
		_commit_polys(glass_mesh, keep[s], -off, [], false)
		glass_classes.append(s)
	_commit_polys(glass_mesh, glass, -off, roof_polys, true)
	glass_classes.append(-1)
	var n_glass := 0
	for poly: Array in glass:
		n_glass += poly.size() - 2
	var n_roof := 0
	for poly: Array in roof_polys:
		n_roof += poly.size() - 2
	# Die Kabine: Schale + Lehnen + Bodenplatte in EINER Fläche (ein Draw Call je Wagen)
	# Sitze: Tabelle im unskalierten Modellraum × k. Ihr Insassen-Maßstab gilt für den Wagen mit vollem CAR_SCALE –
	# ohne Config.CAR_SCALE schrumpfen die Insassen mit dem Wagen (gleiche Lage und Kopffreiheit relativ zum Blech).
	var seat_spec: Dictionary = CABIN_SEATS.get(model, {})
	var seats: Array[Vector3] = []
	for at: Vector3 in seat_spec.get("seats", []):
		seats.append(at * ks)
	var seat_scale := float(seat_spec.get("scale", 1.0)) * ks / float(CAR_SCALE.get(model, 1.0))
	var floor_y := gbox.position.y - 0.3 * ks
	if not seats.is_empty():
		floor_y = INF
		for at in seats:
			floor_y = minf(floor_y, at.y)
	# Bodenplatte knapp unter der tiefsten Sitzfläche: Sie deckt die Schwebefelder ab (Leuchtkasten y −0,07…+0,01,
	# ragt 1 cm über den Wagenboden und schien im Probelauf lila durch die Scheibe)
	var plate_y := floor_y - 0.02
	var height := maxf(roof_y - plate_y, 0.1)
	var mid := gbox.get_center()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poly: Array in shell:
		for v: Array in poly:
			var p: Vector3 = mid + ((v[0] as Vector3) - mid) * CABIN_SHRINK
			st.set_color(Color(0.0, clampf((p.y - plate_y) / height, 0.0, 1.0), 0.0))
			st.set_normal(v[1])
			st.add_vertex(p)
	var tilt := Basis(Vector3.RIGHT, SEAT_BACK_TILT)
	for at in seats:
		_cabin_box(st, SEAT_BACK_SIZE * seat_scale, Transform3D(tilt, at + SEAT_BACK_AT * seat_scale), 1.0, plate_y, height)
	var plate := Vector3(maxf(gbox.size.x - 0.1 * ks, 0.4), 0.03, maxf(gbox.size.z - 0.1 * ks, 0.6))
	_cabin_box(st, plate, Transform3D(Basis(), Vector3(mid.x, plate_y, mid.z)), 0.0, plate_y, height)
	var out := {"glass_mesh": glass_mesh, "glass_classes": glass_classes, "cabin_mesh": st.commit(), "seats": seats,
		"seat_scale": seat_scale, "glass_box": gbox, "roof_y": roof_y, "glass_tris": n_glass, "roof_tris": n_roof}
	var win := _window_info(glass, seats, off, ks)
	if not win.is_empty():
		out["win"] = win
	return out


## Lage der Seitenscheiben (siehe WIN_META) im MESH-Raum von "BodyGlass" (= Wagen-Raum − Versatz off; der Shader liest VERTEX):
## {z: Vector4(vorn z_min, vorn z_max, hinten z_min, hinten z_max), y: Vector2(Brüstung, Oberkante), x: ab diesem |x| Seite,
## rows: PackedInt32Array Reihe je Sitz}. Ohne Reihe hinten: z_min > z_max (trifft nichts). {} ohne Seitenscheiben.
static func _window_info(glass: Array, seats: Array, off: Vector3, ks: float) -> Dictionary:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var x_in := INF
	for poly: Array in glass:
		for v: Array in poly:
			var n: Vector3 = v[1]
			if n.length_squared() < 0.000001 or absf(n.normalized().x) < WIN_SIDE_NX:
				continue
			var p: Vector3 = (v[0] as Vector3) - off
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
			x_in = minf(x_in, absf(p.x))
	if not lo.is_finite() or hi.y - lo.y < 0.05:
		return {}
	var front := INF
	var back := -INF
	for at: Vector3 in seats:
		front = minf(front, at.z)
		back = maxf(back, at.z)
	var split := INF
	if not seats.is_empty() and back - front > WIN_ROW_GAP * ks:
		split = (front + back) * 0.5 - off.z
	var rows := PackedInt32Array()
	for at: Vector3 in seats:
		rows.append(0 if at.z - off.z < split else 1)
	var z := Vector4(lo.z, hi.z, 1.0e6, -1.0e6) if split == INF else Vector4(lo.z, split, split, hi.z)
	return {"z": z, "y": Vector2(lo.y, hi.y), "x": maxf(x_in - 0.02, 0.0), "rows": rows}


## Polygon an der Ebene (Achse axis = value) teilen: [Teil >= value, Teil < value]; ein Teil mit weniger als drei Ecken
## ist leer. Ecken [Lage, Normale, UV] – an den Schnittpunkten werden Normale (neu normiert) und UV interpoliert.
static func _clip_poly(poly: Array, axis: int, value: float) -> Array:
	var above := []
	var below := []
	for i in poly.size():
		var p: Array = poly[i]
		var q: Array = poly[(i + 1) % poly.size()]
		var dp: float = (p[0] as Vector3)[axis] - value
		var dq: float = (q[0] as Vector3)[axis] - value
		if dp >= 0.0:
			above.append(p)
		else:
			below.append(p)
		if (dp >= 0.0) != (dq >= 0.0):
			var t := dp / (dp - dq)
			var m := [(p[0] as Vector3).lerp(q[0], t), (p[1] as Vector3).lerp(q[1], t).normalized(),
				(p[2] as Vector2).lerp(q[2], t)]
			above.append(m)
			below.append(m)
	return [above if above.size() >= 3 else [], below if below.size() >= 3 else []]


## Polygone als Fächer in EINE neue Fläche von out, Lage um back verschoben (zurück in den Mesh-Raum). colored: Vertex-
## Farbe a = 0 für polys, a = 1 für roof_polys (Dach-Kennung für car_glass_clear); sonst keine Vertex-Farbe.
static func _commit_polys(out: ArrayMesh, polys: Array, back: Vector3, roof_polys: Array, colored: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lists := [polys, roof_polys]
	for li in lists.size():
		for poly: Array in lists[li]:
			for k in range(1, poly.size() - 1):
				for v: Array in [poly[0], poly[k], poly[k + 1]]:
					if colored:
						st.set_color(Color(1.0, 1.0, 1.0, float(li)))
					st.set_normal(v[1])
					st.set_uv(v[2])
					st.add_vertex((v[0] as Vector3) + back)
	st.commit(out)


## Quader (Sitzlehne, Bodenplatte) in die Kabinenfläche: Vertex-Farbe r = seat, g = Höhe über dem Kabinenboden.
static func _cabin_box(st: SurfaceTool, size: Vector3, xf: Transform3D, seat: float, floor_y: float, height: float) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arr := box.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in ids:
		var p := xf * vs[i]
		st.set_color(Color(seat, clampf((p.y - floor_y) / height, 0.0, 1.0), 0.0))
		st.set_normal((xf.basis * ns[i]).normalized())
		st.add_vertex(p)


## Atlas mit gedämpfter Unterbodenscheibe (siehe UNDERSIDE_RECT), einmal je Original-Atlas (alle Wagen teilen einen).
## Grauweiße Texel (Scheibe samt Kranz) werden Schwebefeld-Blau mit ihrer Helligkeit × UNDERSIDE_GLOW; die grünen
## Leisten, roten Punkte und der schwarze Grund sind farbig bzw. dunkel und bleiben. Geht das Bild nicht zu lesen
## (Dummy-Renderer im Test ohne Fenster), bleibt der Original-Atlas.
static func _underside_atlas(atlas: Texture2D) -> Texture2D:
	if atlas == null:
		return null
	var key := atlas.get_rid()
	if _atlases.has(key):
		return _atlases[key]
	var img := atlas.get_image()
	if img == null or img.is_empty():
		_atlases[key] = atlas
		return atlas
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := float(img.get_width())
	var h := float(img.get_height())
	for y in range(roundi(UNDERSIDE_RECT.position.y * h), roundi(UNDERSIDE_RECT.end.y * h)):
		for x in range(roundi(UNDERSIDE_RECT.position.x * w), roundi(UNDERSIDE_RECT.end.x * w)):
			var c := img.get_pixel(x, y)
			var hi := maxf(c.r, maxf(c.g, c.b))
			if hi > 0.15 and hi - minf(c.r, minf(c.g, c.b)) < 0.08:
				var k := hi * UNDERSIDE_GLOW
				img.set_pixel(x, y, Color(PAD_COLOR.r * k, PAD_COLOR.g * k, PAD_COLOR.b * k, c.a))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_atlases[key] = tex
	return tex


## Anbaupunkte eines Kastens w × h × l (Ersatz, wenn ein Modell fehlt, und Startwerte für _measure).
static func _box_shape(size: Vector3) -> Dictionary:
	var w := size.x
	var h := size.y
	var l := size.z
	var front: Array[Vector3] = [Vector3(-w * 0.25, h * 0.3, -l / 2.0), Vector3(w * 0.25, h * 0.3, -l / 2.0)]
	var back: Array[Vector3] = [Vector3(-w * 0.32, h * 0.4, l / 2.0), Vector3(w * 0.32, h * 0.4, l / 2.0)]
	var roof: Array[Vector3] = [Vector3(-w * 0.12, h, 0.0), Vector3(w * 0.12, h, 0.0)]
	return {"size": size, "front": front, "back": back, "roof": roof,
		"nose": Vector3(0.0, h * 0.3, -l / 2.0), "tail": Vector3(0.0, h * 0.4, l / 2.0)}


## Punkt auf der Nase (end = -1) oder am Heck (end = +1): Strahl von außen längs Z auf die Karosserie, für die
## Kandidaten (x, y) der Reihe nach. Es zählt der erste Treffer, der mindestens ein Drittel der halben Länge vor
## (hinter) der Mitte liegt – ein Strahl, der an einer schmalen Nase vorbei erst in der Wagenmitte auftrifft, gilt
## nicht. null, wenn keiner passt.
static func _probe_end(faces: PackedVector3Array, length: float, end: float, candidates: Array) -> Variant:
	for c: Vector2 in candidates:
		var from := Vector3(c.x, c.y, end * length)
		var t := _ray(faces, from, Vector3(0.0, 0.0, -end))
		if t < INF:
			var hit := from + Vector3(0.0, 0.0, -end * t)
			if hit.z * end >= length * 0.17:
				return hit
	return null


## Abstand bis zum nächsten Dreieck längs dir (beide Seiten zählen), INF ohne Treffer. Möller-Trumbore.
static func _ray(faces: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := INF
	for i in range(0, faces.size() - 2, 3):
		var a := faces[i]
		var e1 := faces[i + 1] - a
		var e2 := faces[i + 2] - a
		var p := dir.cross(e2)
		var det := e1.dot(p)
		if absf(det) < 1e-9:
			continue
		var inv := 1.0 / det
		var s := from - a
		var u := s.dot(p) * inv
		if u < 0.0 or u > 1.0:
			continue
		var q := s.cross(e1)
		var v := dir.dot(q) * inv
		if v < 0.0 or u + v > 1.0:
			continue
		var t := e2.dot(q) * inv
		if t > 0.0 and t < best:
			best = t
	return best


## Flächenklasse aus dem Materialnamen der .glb (swv_body, swv_shiny, swv_unlit, swv_cutout, swv_glow).
static func _surface_class(mesh: Mesh, index: int) -> String:
	var mat := mesh.surface_get_material(index)
	var label := mat.resource_name if mat != null else ""
	if label == "" and mesh is ArrayMesh:
		label = (mesh as ArrayMesh).surface_get_name(index)
	label = label.trim_prefix("swv_")
	return label if label in ["body", "shiny", "unlit", "cutout", "glow"] else "body"


## Material einer Flächenklasse (für alle Modelle dasselbe, der Atlas ist gemeinsam):
##   body:        polierter Lack – car_paint.gdshader: Klarlack-Glanzlichter und schwache Neon-Spiegelung
##   shiny:       Scheiben und Chrom – car_glass_textured.gdshader mit kräftiger Neon-Spiegelung
##   cutout:      Textur beleuchtet, mit Klarlack und Eigenleuchten aus der Textur (VEHICLE_GLOW, MULTIPLY – mit ADD
##                glühte alles), Farbschlüssel per Alpha-Scissor (Feuerwehrleiter)
##   unlit:       SW-Zeichenmodus 2, voll hell: Lampen, Leuchtschilder, Lichtbalken
##   glow:        Raketenflammen
##   glass_clear: durchsichtige Scheiben und Rauchglasdach der Nah-Karosserie "BodyGlass" (car_glass_clear.gdshader)
##   cabin:       dunkler, unbeleuchteter Innenraum "Cabin" (car_cabin.gdshader, braucht keinen Atlas)
## Pixelgenau mit Mipmaps wie im Original.
static func _class_material(cls: String, atlas: Texture2D) -> Material:
	if _materials.has(cls):
		return _materials[cls]
	if cls == "glass_clear" or cls == "cabin":
		var inner := ShaderMaterial.new()
		inner.shader = CLEAR_GLASS_SHADER if cls == "glass_clear" else CABIN_SHADER
		if cls == "glass_clear":
			inner.set_shader_parameter("atlas", atlas)
			inner.set_shader_parameter("glow", VEHICLE_GLOW)
		_materials[cls] = inner
		return inner
	if cls == "shiny" or cls == "body":
		# Scheiben und Chrom (im Original mit Umgebungsspiegelung) und der Lack: Ein glattes StandardMaterial zeigte
		# nichts davon – aus der Vogelperspektive spiegelt sich nur die dunkle Straße. Wie die Kuppeln der alten Wagen
		# (car_glass): stilisierte Neon-Skyline, die beim Fahren über Scheibe und Blech gleitet; der Lack schwächer
		# und mit Klarlack-Glanzlichtern (car_paint), damit er poliert aussieht.
		var polished := ShaderMaterial.new()
		polished.shader = GLASS_SHADER if cls == "shiny" else PAINT_SHADER
		polished.set_shader_parameter("atlas", atlas)
		polished.set_shader_parameter("glow", VEHICLE_GLOW)
		_materials[cls] = polished
		return polished
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = atlas
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.texture_repeat = false
	if cls == "unlit":
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		if Config.TOON_SHADING and Config.TOON_DIFFUSE:
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		if Config.TOON_SHADING and Config.TOON_SPECULAR:
			mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
		mat.roughness = 0.5
		mat.metallic = 0.1
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.08
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_texture = atlas
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_energy_multiplier = 1.3 if cls == "glow" else VEHICLE_GLOW
		if cls == "cutout":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
	_materials[cls] = mat
	return mat


## Material der Schwebefelder, eines je Farbe und für alle Bauer gemeinsam (liegt mit im _materials-Vorrat, darum
## räumt release() es mit ab). Ein ShaderMaterial statt emissive(): car_hover_pad.gdshader lässt das Feld leise
## pulsieren, die Phase kommt je Feld als Instanz-Uniform dazu (build) – gleiches Material, also weiter gebündelt.
static func _pad_material(color: Color) -> ShaderMaterial:
	var key := "pad|" + color.to_html(false)
	var mat: ShaderMaterial = _materials.get(key)
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = PAD_SHADER
		mat.set_shader_parameter("pad_color", color)
		mat.set_shader_parameter("energy", 3.0)
		_materials[key] = mat
	return mat


## Einmal je Typ warnen, wenn ein Modell größer ist als TYPES (Abstände, Treffer und Türen rechnen mit TYPES).
func _check_size(type_name: String, spec: Dictionary, size: Vector3) -> void:
	var key := "size_" + type_name
	if _warned.has(key):
		return
	var limit := _spec_size(spec) + Vector3.ONE * 0.02
	if size.x > limit.x or size.y > limit.y or size.z > limit.z:
		_warned[key] = true
		push_warning("vehicle_builder: Modell von '%s' ist %s, TYPES sagt %s" % [type_name, size, _spec_size(spec)])


# ==============================================================================
#  FLUGWAGEN
# ==============================================================================

## Alle Teile eines Flugwagens: kein Schattenwurf (aus 25 m wirft ein Auto keinen lesbaren Schatten) und nicht in
## die globale Beleuchtung – gleiche Regel wie police_drones._prepare_parts.
static func _quiet_parts(node: Node) -> void:
	if node is GeometryInstance3D:
		var part := node as GeometryInstance3D
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in node.get_children():
		_quiet_parts(child)
