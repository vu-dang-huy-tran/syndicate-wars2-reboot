extends Node3D
## lab_conveyor.gd – HÄNGEBAHN DES CYBER LABS (Nutzer 2026-10-13: „Tubes are also sometimes driven up into the ceiling and
## lowered somewhere else. It should look like a FACTORY.“; 2026-10-21: „die röhren im cyber lab sollen hin und her im raum
## transportiert werden nicht nur am rand“)
##
## WAS MAN SIEHT: Über jeder Reihe Präparattanks läuft ein SCHLITZ in der (nicht gezeichneten) Decke – dunkle Kanten in der
## Deckenebene CEIL mit je einer Leuchtlinie in der Farbe der Etage, über jedem Dock eine LUKE (gelb-schwarze Warnstreifen, breiterer
## Rahmen), an den Enden ein gestreifter Abschluss; zwei Reihen an benachbarten Wänden nahe einer Ecke teilen sich einen Schlitz über
## Eck. SEIT 2026-10-21 IST ES EIN NETZ: QUERSCHLITZE laufen achsparallel durch die Halle (um OP-Feld, Aufzug und Fertigungsstraße
## herum) und verbinden die Reihen eines Raums mit der ÜBERGABEINSEL – zwei bis drei Docks mitten in der Halle unter dem Querschlitz,
## dahinter ein flacher Versorgungsblock, in den ihre Rohre laufen (an der Wand gingen sie in die Wand). Wo ein Querschlitz aus einer
## Reihe abzweigt oder auf einen anderen trifft, liegt eine WEICHE: Die Kanten laufen dort auf Gehrung um die Öffnung, gelbe
## Eckplatten und Warnstreifen markieren die Kreuzung. Ohne Platz für eine Insel (kleine Labore) verbindet ein Querschlitz zwei Reihen
## desselben Raums direkt. Reihen in verschiedenen Räumen bleiben getrennte Netze (ein Schlitz verlässt nie seinen Raum).
## Die Bahn läuft IN der Decke – aus dem Schlitz hängt nur die gelbe UNTERFLASCHE (Hakenplatte mit drei Klauen, Hubblock mit
## Rundumleuchte) an zwei Seilen; JE NETZ EINE, die Netze fahren gleichzeitig. 3–7 s nach jedem Auftrag (FIRST_DELAY, CYCLE, je
## Flasche) holt sie eine Kapsel aus ihrem Dock und setzt sie in ein freies – bevorzugt eine Kapsel NAHE der Flasche (EMPTY_REACH: die
## Leerfahrt will niemand sehen) WEIT WEG, in eine andere Reihe oder auf die Insel (CROSS_WEIGHT, ISLAND_WEIGHT); der erste Auftrag
## nach dem Betreten der Etage ist der beste, und die Flasche steht beim Bau schon über seiner Quelle (_first_job) – nach 1,5–4 s hebt
## sich die erste Kapsel, ohne Leerfahrt. TEMPO (Prüfung 2026-10-21: „man sieht meist eine stehende Bahn“): leer 1,6 m/s, hoch mit Last
## 1,7 m/s, tief 0,55 m/s, Hub 0,7 m/s – ein Querauftrag über 24 m dauert gut 30 s statt 50–60 s. Ablauf: Leuchte dreht bernstein →
## Flasche fährt hin →
## senkt sich auf die Nabe und greift → die Backen öffnen sich, der Sockel bläst Dampf ab, seine Dioden melden LEER → die Kapsel
## fährt hoch IN DIE DECKE (Shader schneiden ab, was über CEIL liegt: Instanz-Parameter ceiling_y, specimen_tanks Capsule.clip_at; eine
## dunkle Scheibe in der Deckenebene deckt den Schnitt von oben) → Fahrt auf dem kürzesten Weg durch das Netz (Weichen = Knoten) →
## über dem freien Dock absenken, verriegeln → Klauen auf, die Flasche zieht sich ein und wartet dort auf den nächsten Auftrag (zu
## Beginn steht sie eingezogen über der Quelle des ersten Auftrags; gibt es keinen, am Ende eines Reihenschlitzes, dem Parkplatz).
## Die Leuchtlinien der QUERSCHLITZE und das Leuchtband der Insel bleiben unter der Glow-Schwelle (Leuchtanteil GLOW_HALL), nur die
## Reihenschlitze an der Wand blühen leicht (0,9): Quer durch die dunkle Halle läsen sich zwei blühende Linien als frei schwebendes Neon.
##
## DECKENRIG (building_interiors._add_ceiling_rig: Schienen 2,86–2,94 m, ein Rohr 2,62–2,74 m und in jedem dritten Raum ein Ventilator
## unter der Decke – auch im Labor): Hoch hängt eine Kapsel von 2,35 m bis in die Decke, der leere Haken 2,62–2,96 m; quer durch die
## Halle führen sie durch jede Schiene. Der Lichtknoten der Etage („Etagenlicht“) entsteht bei JEDEM Zeigen neu, nach dem Detailpass;
## dieser Knoten schneidet ihn frei, sobald er da ist (_cut_rig: child_entered_tree am Etagenknoten, aufgeschoben ans Ende des Bilds):
## Schiene und Rohr bekommen über jedem Schlitz eine Lücke (RIG_GAP ab Schlitzmitte = Öffnung, Kante und Lukenrahmen), das Rohr steigt
## an jeder Lücke als Steigrohr mit Muffe in die Decke, ein Ventilator oder Lampenkörper über einem Schlitz verschwindet. Nur das Mesh
## wird getauscht (neues ArrayMesh, die Meshes von MeshFactory sind geteilt) – Knoten, Material, Sichtebene, Sichtweite, Überblendung
## und Prop-Anmeldung bleiben, wie building_interiors sie gesetzt hat.
##
## ZWEI HÖHEN (Kapsel 1,94 m hoch, Nabe 2,22 m über dem Boden, Oberkante 2,24 m):
##   TIEF  (LIFT 1,2 m, Unterkante 1,5 m, 1,5 m hängen sichtbar): nur ÜBER DER EIGENEN REIHE bzw. der Insel – dort steht niemand,
##         der Schlitz liegt über den Sockeln. Dort darf keine andere Kapsel stehen (Oberkante 2,24 m): Der Weg wird geprüft.
##   HOCH  (HIGH_LIFT 2,05 m, Unterkante 2,35 m über Köpfen bis 1,9 m UND über eingedockten Kapseln, 0,65 m hängen noch sichtbar):
##         überall sonst, also auf jedem Querschlitz und über den Eckstücken. Damit fährt eine Kapsel auch über besetzte Docks – die
##         alte Regel „nur zu Nachbarn“ fällt weg.
##   Der Übergang ist eine Rampe (RAMP) über der Reihe vor der Weiche: Die Kapsel steigt im Fahren weiter in die Decke bzw. kommt
##   wieder heraus. Ist der tiefe Teil nicht frei (besetzte Docks, Trümmer), fährt die ganze Fahrt hoch (hebt schon am Dock ganz an).
##   Hoch fährt die Flasche schneller (SPEED_HIGH), in Ecken und Weichen langsam (CORNER_SPEED).
##
## PLANUNG (statisch, beim Bau der Etage aus interior_kit._lab_tank_rows – dort sucht die zweite Tankreihe zuerst Wände im Raum der
## ersten, denn nur Reihen eines Raums lassen sich verbinden): plan (Reihenschlitze wie bisher) → plan_network (Inselplatz zuerst in
## Flucht einer Luke, nahe der Raummitte, Insel samt 1,2-m-Gang frei; Querschlitze per Wegesuche auf einem Raster in der Halle: nur
## achsparallel, Abbiegestrafe, nie über OP-Feld, Aufzug oder Fertigungsstraße, nie parallel dicht neben einem anderen Schlitz; die
## besten Plätze werden benotet: alle Reihen angeschlossen, kurz, wenig Ecken, keine Haken) → interior_kit stellt die Inseldocks und
## den Versorgungsblock → finish_network (Knoten, Kanten, Docks, Parkplätze) → build_net (EIN Mesh je Etage). Kein Würfel: Alles
## folgt fest aus dem Grundriss. Die Gänge unter den Querschlitzen und um die Insel sperrt interior_kit für alle später gestellten
## Möbel (corridors) – dort bleibt der Boden frei.
##
## STROM (power_grid.gd): Ohne Strom am Labor steht die Bahn – kein neuer Auftrag, laufende Fahrten halten an, wo sie sind, und
## laufen weiter, sobald der Strom wiederkommt. Abgefragt beim Start und auf power_changed. Die Leuchten der Flaschen dimmt der
## Shader (powered).
##
## WER WAS BESITZT:
##   interior_kit (Bau der Etage, Laborwürfel)  plant das Netz (plan, plan_network, finish_network), stellt die Docks (auch die der
##                                             Insel) und baut die Schlitze (build_net) in das Etagenmodell; das Netz steht als
##                                             Meta META am Etagenknoten.
##   interior_detail (Detailpass, NUR die gezeigte Etage)  hängt EINEN Knoten dieser Klasse in seinen Wurzelknoten. Er baut die
##                                             Unterflaschen und fährt die Aufträge. Er stirbt mit dem Detailpass; solange die Etage
##                                             versteckt ist, schläft er (NOTIFICATION_VISIBILITY_CHANGED -> set_process).
##   specimen_tanks (Dock = Tank, Kapsel = Capsule)  Zustände des Docks (LEER-Blinken, Backen), Bruch im Dock oder im Fall.
## MÖBEL-ANMELDUNG (combat/props.gd): Das Dock bleibt das Möbelstück – angedockt hat es die Trefferhöhe der Kapsel (CAPSULE_TOP),
## leer die des Sockels (DOCK_TOP). Die HÄNGENDE Kapsel meldet sich für die Fahrt als eigenes Prop an (Festeinbau ohne Kollision, jedes
## Bild nachgeführt, Trefferhöhe = was unter der Decke hängt): Getroffen bricht sie in der Luft, kippt und fällt (Capsule.shatter_falling),
## die Stelle merkt sich die Etage (DEBRIS_META); die Flasche lässt los, zieht sich ein und wartet. Ein zerschossenes Dock nimmt keine Kapsel
## mehr an.
## ABBRUCH: Stirbt der Knoten mitten in einer Fahrt (Etagenwechsel), dockt die Kapsel sofort im Ziel-, sonst im Quelldock ein –
## nichts bleibt in der Luft hängen. Die Kapsel hängt unterwegs weiter als Kind an IHREM Dock (Tank.undock).
## KOSTEN: ein _process je gezeigter Labor-Etage; ohne Auftrag nur Zeitzähler. Ein Mesh für alle Schlitze der Etage, je Flasche 6,
## dazu EINE Deckelscheibe je Flasche. Wege: Dijkstra über ein paar Dutzend Knoten je Fahrt. Keine Lichter. Töne: aus (SOUNDS).
## Rig freischneiden: einmal je Zeigen der Etage, ein paar Teile, kein neuer Knoten.
## KEIN Vorladen von interior_kit.gd, interior_detail.gd oder building_interiors.gd (alle laden diese Datei vor, direkt oder über
## interior_kit – ein Ring wäre ein Parse-Fehler) und keins von walker.gd (dessen statische Verweise auf props/interiors holt _ready
## zur Laufzeit).

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const SpecimenTanks = preload("res://scripts/world/specimen_tanks.gd")

const META := "lab_conveyor"          # Meta am Etagenknoten: {"net": Dictionary (finish_network), "tint": Color}
const DEBRIS_META := "lab_debris"     # Meta am Etagenknoten: PackedVector2Array – wo zerbrochene Kapseln liegen
## DECKENSCHLITZ (siehe Kopf): Deckenebene über dem Etagenboden (= Etagenhöhe), halbe lichte Weite (Kapsel 0,475 + Luft – auch
## gekippt und in der Kurve bleibt ihr Schnitt darin), Breite und Stärke einer Kante, halbe Länge einer Luke entlang der Bahn
const CEIL := 3.0
const SLOT_HALF := 0.56
const LIP_W := 0.14
const LIP_H := 0.035
const HATCH_HALF := 0.62
const HATCH_RIM := 0.09               # so viel breiter ist die Kante an einer Luke (Rahmen nach außen)
const STRIPE := 0.12                  # Warnstreifen: Länge eines gelben Felds (Lücke gleich lang)
const END_PAD := 0.3                  # Abschluss so weit hinter dem Schlitzende (die Flasche parkt am Ende, Hubblock 0,36 lang)
const JUNCTION_PLATE := 0.34          # WEICHE: gelbe Eckplatte an jeder Innenecke (Kantenlänge)
const JUNCTION_STRIPES := 0.72        # Warnstreifen auf den Kanten eines Querschlitzes gleich hinter der Weiche
## Haken (Unterkante der Hakenplatte): eingezogen knapp unter der Decke (Rundumleuchte oben auf dem Hubblock: Oberkante 0,36 über
## der Platte), beim Greifen 2 cm über der Nabe, mit Last LIFT (tief) bzw. HIGH_LIFT (hoch, siehe Kopf) höher
const HOOK_PARK := 2.62
const HOOK_GRIP := SpecimenTanks.GRIP_Y + 0.02
const LIFT := 1.2
const HIGH_LIFT := 2.05
const HOOK_CARRY := HOOK_GRIP + LIFT
const HOOK_HIGH := HOOK_GRIP + HIGH_LIFT
const BLOCK_TOP := 0.255              # Oberkante des Hubblocks über der Plattenunterkante: dort laufen die Seile ein
const BEACON_AT := Vector3(0.12, 0.28, -0.07)   # Rundumleuchte auf dem Hubblock (Kuppe bis 0,337 über der Platte)
const FINGER_R := 0.2
const FINGER_OPEN := 0.6              # Bogenmaß
## Planung der Reihenschlitze (plan)
const PARK_EXT := 0.95                # so weit läuft die Schiene über das letzte Dock hinaus (Parkplatz der Katze)
const END_MIN := 0.2                  # mindestens so weit (Prellbock) – auch wenn dort schon ein OP-Feld beginnt
const JOIN_REACH := 4.5               # zwei Reihen werden über Eck verbunden, wenn ihre Enden so nah an der Ecke liegen
const ROOM_MARGIN := 0.2              # Abstand der Schiene zu den Raumkanten (sie verlässt den Raum nie – keine Wand im Weg)
const KEEP_GROW := 0.25               # Luft um Aufzug, OP-Feld und Türen (Luftraum über dem Behandlungsplatz bleibt frei)
## Planung des Netzes (plan_network): Querschlitze bleiben HALL_MARGIN von den Wänden (außer am Abzweig aus der Reihe), fahren nie
## parallel näher als ROW_BAND an einem anderen Schlitz (zwei Schlitze nebeneinander läsen sich als einer), Raster GRID_MIN..GRID_MAX
## (GRID_CELLS Zellen über die längere Raumseite), TURN_COST Meter Strafe je Abbiegen. HARD_GROW: um so viel wächst interior_kit Aufzug und
## Fertigungsstraße für die Querschlitze (Kapselradius + Luft – die hohe Kapsel hängt bis 2,35 m herab, Presse und Roboter sind höher).
const HALL_MARGIN := 0.8
const ROW_BAND := 1.45
const GRID_MIN := 0.6
const GRID_MAX := 1.2
const GRID_CELLS := 24.0             # so viele Rasterzellen hat die längere Raumseite (Kosten der Wegesuche ~ Zellen²)
const TURN_COST := 2.5
const HARD_GROW := SpecimenTanks.CAPSULE_R + KEEP_GROW
const T_KEEP := 1.2                   # eine Weiche mitten auf einem Querschlitz bleibt so weit von seinen Ecken und Enden
## ÜBERGABEINSEL: Docks im Abstand ISLAND_PITCH (wie eine Reihe), Versorgungsblock (Tiefe, Höhe) hinter den Docks, Gang ringsum,
## Schlitz so weit über die äußeren Docks hinaus (dort setzen die Querschlitze an), höchstens so viele Plätze mit Wegesuche
const ISLAND_PITCH := 1.3              # = SpecimenTanks.SPOT.x + LAB_TANK_GAP (wie eine Wandreihe)
const ISLAND_SPINE := Vector2(0.45, 0.5)
const ISLAND_SPINE_GAP := 0.02
const ISLAND_WALK := 1.2
const ISLAND_EXT := 0.9
const ISLAND_TRIES := 5
const NET_HALL_MIN := 6.0             # ein Raum mit kürzerer Seite bekommt weder Insel noch Querschlitz
const LOW_SPAN := 0.6                 # so weit über die äußeren Docks hinaus zählt der Schlitz noch als „über der Reihe“ (tief)
const KIND_ROW := 0
const KIND_CROSS := 1
const KIND_ISLAND := 2
## Fahrt
const CLEAR := 2.0 * SpecimenTanks.CAPSULE_R + 0.05
const DEBRIS_CLEAR := 1.6
## TEMPO (Prüfung 2026-10-21: in 90 s ein Auftrag, „man sieht meist eine stehende Bahn“ – vorher leer 1,1, tief 0,4, hoch 1,2,
## Ecken 0,4, Anfahren 0,5 m/s², Hub 0,5 m/s, Pause 6–14 s, erste Leerfahrt bis 21 s)
const SPEED_EMPTY := 1.6
const SPEED_LOADED := 0.55
const SPEED_HIGH := 1.7
const CORNER_SPEED := 0.5
const CORNER_SLOW := 0.3
const CORNER_BLEND := 0.3
const ACCEL := 0.75
const HOIST_SPEED := 0.7              # 1,2 m in die Decke in 1,7 s, ganz hoch (2,05 m) in 2,9 s
const RAMP := 1.4                     # Rampe tief -> hoch entlang der Fahrt
const TURN_RATE := 1.6                # rad/s: so schnell dreht die Flasche über der Drehscheibe einer Weiche
const DISPLACED := 0.05               # weiter geschoben (props._push), nimmt das Dock an keinem Auftrag teil
const FIRST_DELAY := Vector2(1.5, 4.0)
const FIRST_STAGGER := 2.0            # jede weitere Flasche der Etage beginnt so viel später
const CYCLE := Vector2(3.0, 7.0)
const BEACON_TIME := 0.8              # so lange dreht die Leuchte, bevor die Flasche losfährt
const CROSS_WEIGHT := 4.0             # Auftragswahl: in eine andere Reihe bzw. Insel so viel lieber als nebenan
const ISLAND_WEIGHT := 2.0            # ... und von oder zur Insel noch einmal so viel (sie steht mitten in der Halle)
const EMPTY_REACH := 7.0              # Auftragswahl: eine Kapsel so weit von der Flasche zählt nur noch halb (quadratisch fallend)
## Leuchtanteil der Leuchtlinien quer durch die Halle (Querschlitze, Inselschlitz) und des Leuchtbands am Inselblock. Der Shader macht
## daraus tint x a x 2,2: mit 0,66 höchstens 1,45 je Kanal, unter der Glow-Schwelle 1,6 (mit 0,9 waren es 1,88–1,98).
const GLOW_HALL := 0.66
## DECKENRIG FREISCHNEIDEN (siehe Kopf): Deckenebene des Rigs (= building_interiors.CEILING_Y, kein Vorladen), Teile ganz darüber zählen
## (Lampenkörper ab 2,44, Lichtkegel und Lachen reichen bis zum Boden), Schiene/Rohr sind mindestens RIG_LONG lang und höchstens RIG_THIN
## dick, Lücke RIG_GAP ab Schlitzmitte (Öffnung 0,56 + Kante 0,14 + Lukenrahmen 0,09 + Luft), kürzere Reststücke als RIG_STUB fallen
## weg; Steigrohr-Muffe; Ventilator: Blattspitze ab Nabe; Lampenkörper: frei bis SLOT_HALF + LAMP_AIR ab Schlitzmitte
const RIG_TOP := 2.94
const RIG_MIN_Y := 2.4
const RIG_LONG := 1.5
const RIG_THIN := 0.2
const RIG_GAP := SLOT_HALF + LIP_W + HATCH_RIM + 0.05
const RIG_STUB := 0.35
const RIG_COLLAR := 1.7
const FAN_REACH := 0.7
const LAMP_AIR := 0.1
const RIG_META := "lab_rig_cut"       # am Lichtknoten: schon freigeschnitten
const LIGHT_NODE := "Etagenlicht"
const SPINNER_PATH := "res://scripts/effects/spinner.gd"
const SALT := 5113.0
const TRANSIT_HEALTH := 20.0          # Glas: weniger als ein Möbel derselben Fläche
## Pendeln der hängenden Kapsel: rücktreibend (g / Seillänge), gedämpft, angeregt von der Beschleunigung der Katze. Der Schlitz
## führt die Kapsel: halber Ausschlag
const SWING_K := 9.0
const SWING_C := 1.1
const SWING_GAIN := 1.6
const SWING_MAX := 0.035
## Deckelscheibe: dunkel, etwas größer als der Kapselschnitt (Kragen 0,475 plus Pendeln), kleiner als der Schlitz
const CAP_R := 0.52
const CAP_COLOR := Color(0.06, 0.065, 0.075, 0.0)
const WALKER_PATH := "res://scripts/characters/walker.gd"
## Stromnetz (power_grid.gd): zur Laufzeit geladen und nur, wenn es die Datei gibt – kein Vorladen (Ring über building_interiors)
const POWER_PATH := "res://scripts/world/power_grid.gd"
const POWER_POLL := 2.0
const SFX_SERVO := "res://audio/sfx/spider_leg.wav"
const SFX_CLUNK := "res://audio/sfx/weapon_holster.wav"
const SFX_HISS := "res://audio/sfx/building_door.wav"
const SFX_DRIVE := "res://audio/sfx/car_hover.wav"
const SFX_BREAK := "res://audio/sfx/glass_break.wav"
const DIRS: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]
const STEP_I: Array[int] = [1, -1, 0, 0]
const STEP_J: Array[int] = [0, 0, 1, -1]

enum {IDLE, BEACON, TO_SOURCE, LOWER, GRIP, DETACH, LIFT_UP, CARRY, SETTLE, LOWER_LOAD, LOCK, RELEASE, RAISE}

static var _mesh_cache := {}
static var _steam_mat: StandardMaterial3D = null


## Ein Fahrweg durch das Netz (Laufzeit, Etagenkoordinaten x/z): Punkte, Netzknoten je Punkt (-1 = Startpunkt mitten auf einer
## Kante, deren anderes Ende back ist), Weglängen, beim Tragen die Abschnitte, die HOCH gefahren werden müssen.
class Route:
	var pts := PackedVector2Array()
	var nodes := PackedInt32Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	var back := -1
	var dir0 := Vector2(1.0, 0.0)          # Richtung eines Wegs aus nur einem Punkt
	var high: Array[Vector2] = []          # (von, bis) in Weglänge
	var all_high := false
	var slow: Array[Vector2] = []          # (Stelle, Höchstgeschwindigkeit): Ecken und Rampenanfänge
	var hall := false                      # führt über einen Querschlitz


## Eine Unterflasche samt ihrem Netz und Auftrag (Laufzeit).
class Hoist:
	var index := 0
	var docks := PackedInt32Array()        # Indizes in die Dock-Listen des Knotens
	var parks := PackedInt32Array()        # Parkknoten dieses Netzes
	var node := -1                         # Knoten, an dem die Flasche steht (-1: unterwegs auf route)
	var route: Route = null
	var carry: Route = null                # Weg mit Last, berechnet beim Anheben
	var s := 0.0
	var v := 0.0
	var v_prev := 0.0
	var h := HOOK_PARK
	var yaw := 0.0
	var grip := 0.0                        # Klauen: 0 offen, 1 zu
	var theta := 0.0                       # Pendelwinkel der Last
	var omega := 0.0
	var trolley: Node3D                    # Fahrpunkt in der Deckenebene (unsichtbar, die Katze läuft IN der Decke)
	var body: MeshInstance3D               # Hakenplatte samt Hubblock (Kind von hook)
	var hook: Node3D
	var cable: Node3D
	var fingers: Array[Node3D] = []
	var beacon: MeshInstance3D
	var meshes: Array[GeometryInstance3D] = []   # alles, was mit der Kapsel in die Decke fährt (ceiling_y, powered)
	var cap_disc: MeshInstance3D = null
	var state := IDLE
	var t := 0.0
	var wait := 0.0
	var jobs := 0
	var src := -1
	var dst := -1
	var last := Vector2i(-1, -1)
	var first := Vector2i(-1, -1)          # erster Auftrag (Quelle, Ziel), beim Bau gewählt – die Flasche steht schon darüber
	var cap: SpecimenTanks.Capsule = null
	var carried := false                   # die Kapsel hängt an der Klaue (ab DETACH bis LOCK)
	var cap_yaw0 := 0.0
	var yaw_grip := 0.0
	var yaw_from := 0.0
	var yaw_to := 0.0
	var h_from := 0.0
	var h_to := 0.0
	var dur := 1.0
	var prop = null
	var hit := false
	var job_cross := false
	var job_hall := false
	var job_high := false
	var job_len := 0.0


var _floor: Node3D
var _hoists: Array[Hoist] = []
var _nodes := PackedVector2Array()
var _adj: Array = []                      # je Knoten: Array[Vector2i] (Nachbar, Kante)
var _edge_len := PackedFloat32Array()
var _edge_low := PackedByteArray()
var _edge_kind := PackedInt32Array()
var _dock_tank: Array = []                # specimen_tanks.Tank
var _dock_node := PackedInt32Array()
var _dock_at := PackedVector2Array()
var _dock_group := PackedInt32Array()
var _dock_isle := PackedByteArray()       # 1 = Dock der Übergabeinsel (ohne Wand)
var _net := {}                            # das Netz aus META (für das Freischneiden des Deckenrigs)
var _props = null
var _sfx = null
var _seed := Vector2.ZERO
var _ceiling_world := 100000.0            # Deckenebene in Weltkoordinaten (ceiling_y der Shader)
var _dock_props := {}                     # Stück (Node3D) -> Prop des Docks
var _puffs: Array = []                    # [MeshInstance3D, Alter, Steiggeschwindigkeit]
var _grid: Script = null                  # power_grid.gd, falls es sie gibt
var _unpowered := false
var _poll := 0.0                          # > 0: ohne Signal selbst nachsehen (Restzeit)
## Zähler für Messskripte: begonnene/erledigte Aufträge, davon in eine andere Gruppe (Reihe/Insel), über einen Querschlitz,
## mit hoher Fahrt; längster Weg
var stats := {"jobs": 0, "done": 0, "crossed": 0, "hall": 0, "high": 0, "longest": 0.0, "rig_cut": 0, "rig_fans": 0, "rig_lamps": 0}


func _init() -> void:
	name = "LabConveyor"


func _ready() -> void:
	_floor = _find_floor()
	if _floor == null:
		queue_free()
		return
	var layout: Dictionary = _floor.get_meta(META)
	var net: Dictionary = layout.get("net", {})
	var parent := get_parent() as Node3D
	if parent != null:
		transform = parent.global_transform.affine_inverse() * _floor.global_transform   # Knotenraum = Etagenraum
	var tint: Color = layout.get("tint", Color(0.3, 1.0, 0.8))
	var walker_script: Variant = load(WALKER_PATH)
	if walker_script != null:
		_props = walker_script.get("furniture")
		var inside: Variant = walker_script.get("interiors")
		if inside != null:
			_sfx = inside.get("sfx")
	var g := _floor.global_position
	_seed = Vector2(g.x + g.y * 0.37, g.z - g.y * 0.61)
	_ceiling_world = (global_transform * Vector3(0.0, CEIL, 0.0)).y
	_net = net
	_load_net(net)
	_make_hoists(tint)
	if _hoists.is_empty():
		queue_free()
		return
	_bind_dock_props()
	_bind_power()
	_watch_rig()
	set_process(is_visible_in_tree() and Config.INTERIOR_MOTION)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and not _hoists.is_empty():
		set_process(is_visible_in_tree() and Config.INTERIOR_MOTION)


## Erster Vorfahr mit der Bahn-Meta: der Etagenknoten (Detailpass -> Etage).
func _find_floor() -> Node3D:
	var node := get_parent()
	for i in 4:
		if node == null:
			return null
		if node is Node3D and node.has_meta(META):
			return node as Node3D
		node = node.get_parent()
	return null


# ==============================================================================
#  PLANUNG DER REIHENSCHLITZE (statisch, aus interior_kit beim Bau der Etage)
# ==============================================================================

## Reihenschlitze einer Etage planen. rows = [{"cell": Rect2, "n": Vector2 (Wandnormale), "at": Array[Vector2] (Dockmitten, Etage),
## "docks": Array (Tank)}], Reihen mit weniger als zwei Docks fallen weg. bays = Mitten der OP-Felder mit Radius bay_r, keepouts =
## weitere Sperrflächen (Aufzug, Vorplätze und Spuren der Türen) – darüber läuft kein Reihenschlitz. Liefert je Schlitz
## {"points": PackedVector2Array, "cell": Rect2, "seg_rows": Array (je Abschnitt die Reihe darunter: n, t, d, lo, hi, at, docks),
## "park_s": float, "wall_n": PackedVector2Array}. Kein Würfel.
static func plan(rows: Array, bays: PackedVector2Array, bay_r: float, keepouts: Array[Rect2]) -> Array:
	var lines: Array = []
	for row: Dictionary in rows:
		var at_list: Array = row["at"]
		var dock_list: Array = row["docks"]
		if at_list.size() < 2 or at_list.size() != dock_list.size():
			continue
		var n: Vector2 = row["n"]
		var t := Vector2(n.y, -n.x)
		var order: Array = range(at_list.size())
		order.sort_custom(func(a: int, b: int) -> bool: return (at_list[a] as Vector2).dot(t) < (at_list[b] as Vector2).dot(t))
		var at := PackedVector2Array()
		var docks: Array = []
		for k: int in order:
			at.append(at_list[k])
			docks.append(dock_list[k])
		var cell: Rect2 = row["cell"]
		var d := at[0].dot(n)
		var lo := at[0].dot(t)
		var hi := at[at.size() - 1].dot(t)
		lines.append({"cell": cell, "n": n, "t": t, "d": d, "lo": lo, "hi": hi, "at": at, "docks": docks,
			"ext_lo": _reach(cell, n, t, d, lo, -1.0, bays, bay_r, keepouts),
			"ext_hi": _reach(cell, n, t, d, hi, 1.0, bays, bay_r, keepouts)})
	var rails: Array = []
	var joined := {}
	for i in lines.size():
		if joined.has(i):
			continue
		var partner := -1
		var corner := Vector2.INF
		for j in range(i + 1, lines.size()):
			if joined.has(j):
				continue
			corner = _corner(lines[i], lines[j], bays, bay_r, keepouts)
			if corner.is_finite():
				partner = j
				break
		if partner >= 0:
			joined[partner] = true
			rails.append(_rail_joined(lines[i], lines[partner], corner))
		else:
			rails.append(_rail_single(lines[i]))
	return rails


## Wie weit die Schiene über das End-Dock a hinaus darf (Richtung sgn entlang t): bis PARK_EXT, solange sie im Raum bleibt
## und weder Aufzug noch OP-Feld überfährt; mindestens END_MIN.
static func _reach(cell: Rect2, n: Vector2, t: Vector2, d: float, a: float, sgn: float, bays: PackedVector2Array, bay_r: float,
		keepouts: Array[Rect2]) -> float:
	var steps := int(PARK_EXT / 0.1)
	for k in range(1, steps + 1):
		var p := n * d + t * (a + sgn * 0.1 * float(k))
		if not cell.grow(-ROOM_MARGIN).has_point(p) or _blocked(p, bays, bay_r, keepouts):
			return maxf(0.1 * float(k - 1), END_MIN)
	return PARK_EXT


static func _blocked(p: Vector2, bays: PackedVector2Array, bay_r: float, keepouts: Array[Rect2]) -> bool:
	for b in bays:
		if p.distance_to(b) < bay_r + KEEP_GROW:
			return true
	for r in keepouts:
		if r.has_area() and r.grow(KEEP_GROW).has_point(p):
			return true
	return false


## Ecke zweier Reihen desselben Raums an benachbarten Wänden (Normalen senkrecht): Schnittpunkt ihrer Linien, wenn beide Enden
## höchstens JOIN_REACH davon entfernt liegen und der Weg dorthin frei ist; sonst INF.
static func _corner(a: Dictionary, b: Dictionary, bays: PackedVector2Array, bay_r: float, keepouts: Array[Rect2]) -> Vector2:
	var cell: Rect2 = a["cell"]
	if cell != (b["cell"] as Rect2) or absf((a["n"] as Vector2).dot(b["n"])) > 0.01:
		return Vector2.INF
	var c: Vector2 = (a["n"] as Vector2) * float(a["d"]) + (b["n"] as Vector2) * float(b["d"])
	if not cell.grow(-ROOM_MARGIN).has_point(c) or _blocked(c, bays, bay_r, keepouts):
		return Vector2.INF
	for line: Dictionary in [a, b]:
		var t: Vector2 = line["t"]
		var ac := c.dot(t)
		var end := 0.0
		if ac > float(line["hi"]):
			end = float(line["hi"])
		elif ac < float(line["lo"]):
			end = float(line["lo"])
		else:
			return Vector2.INF
		if absf(ac - end) > JOIN_REACH:
			return Vector2.INF
		var n: Vector2 = line["n"]
		var from := n * float(line["d"]) + t * end
		var steps := ceili(absf(ac - end) / 0.2)
		for k in range(1, steps + 1):
			if _blocked(from.lerp(c, float(k) / float(steps)), bays, bay_r, keepouts):
				return Vector2.INF
	return c


static func _end_point(line: Dictionary, high: bool) -> Vector2:
	var t: Vector2 = line["t"]
	var a := float(line["hi"]) + float(line["ext_hi"]) if high else float(line["lo"]) - float(line["ext_lo"])
	return (line["n"] as Vector2) * float(line["d"]) + t * a


static func _rail_single(line: Dictionary) -> Dictionary:
	var p0 := _end_point(line, false)
	var p1 := _end_point(line, true)
	var park := p0.distance_to(p1) if float(line["ext_hi"]) >= float(line["ext_lo"]) else 0.0
	return {"points": PackedVector2Array([p0, p1]), "cell": line["cell"], "seg_rows": [line], "park_s": park,
		"wall_n": PackedVector2Array([line["n"]])}


## Über Eck: vom fernen Ende der ersten Reihe zur Ecke c, von dort zum fernen Ende der zweiten.
static func _rail_joined(a: Dictionary, b: Dictionary, c: Vector2) -> Dictionary:
	var far_a := _end_point(a, c.dot(a["t"]) < float(a["lo"]))
	var far_b := _end_point(b, c.dot(b["t"]) < float(b["lo"]))
	var total := far_a.distance_to(c) + c.distance_to(far_b)
	# Parkplatz am Ende mit dem längeren Überstand (dort steht die Katze nicht über einem Dock)
	var ext_a := float(a["ext_hi"]) if c.dot(a["t"]) < float(a["lo"]) else float(a["ext_lo"])
	var ext_b := float(b["ext_hi"]) if c.dot(b["t"]) < float(b["lo"]) else float(b["ext_lo"])
	return {"points": PackedVector2Array([far_a, c, far_b]), "cell": a["cell"], "seg_rows": [a, b],
		"park_s": 0.0 if ext_a >= ext_b else total, "wall_n": PackedVector2Array([a["n"], b["n"]])}


# ==============================================================================
#  PLANUNG DES NETZES: Übergabeinsel und Querschlitze (statisch, siehe Kopf)
# ==============================================================================

## Netz einer Etage über den Reihenschlitzen (rails aus plan): je Raum mit Reihen (meiste Docks zuerst) ein Platz für die
## ÜBERGABEINSEL (eine je Etage) samt Querschlitzen von jeder Reihe dorthin; ohne Insel ein Querschlitz zwischen zwei Reihen desselben
## Raums. bays/bay_r = OP-Felder, hard = Sperrflächen der Querschlitze (Aufzug, Fertigungsstraße – schon um HARD_GROW gewachsen),
## fits = Callable(cell: Rect2, rect: Rect2) -> bool (interior_kit: Floor.is_free – frei von allem Gesperrten der Etage).
## Liefert {"cross": Array[PackedVector2Array], "island": Dictionary (leer = keine; Lage siehe _island_shape)}. Kein Würfel.
static func plan_network(rails: Array, bays: PackedVector2Array, bay_r: float, hard: Array[Rect2], fits: Callable) -> Dictionary:
	var out := {"cross": [], "island": {}}
	var cells: Array[Rect2] = []
	var by_cell := {}
	for rail: Dictionary in rails:
		var cell: Rect2 = rail["cell"]
		if not by_cell.has(cell):
			by_cell[cell] = []
			cells.append(cell)
		(by_cell[cell] as Array).append(rail)
	cells.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		var na := _rail_docks(by_cell[a])
		var nb := _rail_docks(by_cell[b])
		return na > nb or (na == nb and a.get_area() > b.get_area()))
	var island_done := false
	for cell in cells:
		if minf(cell.size.x, cell.size.y) < NET_HALL_MIN:
			continue
		var here: Array = by_cell[cell]
		var bands := _rail_bands(here)
		var row_lines: Array = []
		for rail: Dictionary in here:
			row_lines.append_array(rail["seg_rows"])
		row_lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a["at"] as PackedVector2Array).size() > (b["at"] as PackedVector2Array).size())
		if not island_done:
			var got := _plan_island(cell, row_lines, bands, bays, bay_r, hard, fits)
			if not got.is_empty():
				out["island"] = got["island"]
				(out["cross"] as Array).append_array(got["cross"])
				island_done = true
				continue
		if here.size() >= 2:
			# zwei Reihenschlitze im selben Raum ohne Insel: die zweite quer durch die Halle an eine Luke der ersten
			var none: Array[Rect2] = []
			var found := _search(cell, _row_sources((here[1] as Dictionary)["seg_rows"]),
				_row_targets((here[0] as Dictionary)["seg_rows"]), bands, [], bays, bay_r, hard, none)
			if not found.is_empty():
				(out["cross"] as Array).append(found["path"])
	return out


static func _rail_docks(list: Array) -> int:
	var n := 0
	for rail: Dictionary in list:
		for row: Dictionary in rail["seg_rows"]:
			n += (row["at"] as PackedVector2Array).size()
	return n


## Bänder der Reihenschlitze eines Raums: [von, bis, Überstand] je Abschnitt
static func _rail_bands(list: Array) -> Array:
	var bands: Array = []
	for rail: Dictionary in list:
		var pts: PackedVector2Array = rail["points"]
		for k in pts.size() - 1:
			bands.append([pts[k], pts[k + 1], END_PAD])
	return bands


## Quellen einer Wegesuche: die Luken einer Reihe, Abfahrt senkrecht von der Wand weg in die Halle
static func _row_sources(rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var away := _dir_index(-(row["n"] as Vector2))
		for p in (row["at"] as PackedVector2Array):
			out.append({"p": p, "dir": away})
	return out


## Ziele einer Wegesuche: die Luken einer Reihe, Ankunft nur senkrecht auf die Wand zu
static func _row_targets(rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var into := _dir_index(row["n"])
		for p in (row["at"] as PackedVector2Array):
			out.append({"p": p, "allow": [into], "pref": -1, "tag": -1})
	return out


## INSELPLATZ (siehe Kopf): Zuerst Plätze, die mit einer Luke einer Reihe FLUCHTEN – der Querschlitz läuft dann gerade aus der Reihe
## in das Inselende (Insel quer zur Reihe) oder mit EINER Ecke an ihr Ende (Insel längs) –, je Flucht der freie Platz (Insel samt
## Gang, fits), der der Raummitte am nächsten liegt; gibt es keinen, Ring für Ring von der Raummitte nach außen. Die besten
## ISLAND_TRIES Plätze bekommen ihre Querschlitze (_link_island) und eine Note: zuerst möglichst alle Reihen (höchstens zwei)
## angeschlossen, dann wenig Weg, wenig Ecken, keine kurzen Haken (zwei Ecken dicht hintereinander sehen nach Fehler aus), nah an der
## Mitte, lieber drei Docks. {"island": …, "cross": [Wege]} oder leer.
static func _plan_island(cell: Rect2, row_lines: Array, bands: Array, bays: PackedVector2Array, bay_r: float, hard: Array[Rect2],
		fits: Callable) -> Dictionary:
	if row_lines.is_empty():
		return {}
	var step := clampf(maxf(cell.size.x, cell.size.y) / GRID_CELLS, GRID_MIN, GRID_MAX)
	var center := cell.get_center()
	var found: Array = []   # [Vorwahl, Mitte, Achse, Docks]
	var seen := {}
	for row: Dictionary in row_lines:
		var n: Vector2 = row["n"]
		var t := Vector2(n.y, -n.x)
		var depth := cell.size.x if n.x != 0.0 else cell.size.y
		for p in (row["at"] as PackedVector2Array):
			for count: int in [3, 2]:
				var half := _island_len(count) / 2.0 + ISLAND_EXT
				for axis: Vector2 in [Vector2(absf(n.x), absf(n.y)), Vector2(absf(t.x), absf(t.y))]:
					var across := absf(axis.dot(n)) > 0.5   # Insel quer zur Reihe: gerader Querschlitz ins nahe Ende
					var offsets: Array[float] = [0.0]
					if not across:
						offsets = [half, -half]
					for off: float in offsets:
						var base := p + t * off
						var mid_d := (center - base).dot(-n)
						for k in int(depth / step) * 2 + 1:
							var d := mid_d + floorf(float(k + 1) * 0.5) * step * (1.0 if k % 2 == 1 else -1.0)
							if d < 1.0 or d > depth:
								continue
							var c := base - n * d
							if not _island_fits(cell, c, axis, count, fits, bands, bays, bay_r, hard):
								continue
							var key := "%.2f|%.2f|%d|%d" % [c.x, c.y, int(axis.x), count]
							if not seen.has(key):
								seen[key] = true
								found.append([c.distance_to(center) + (0.0 if count == 3 else 2.0) - (1.5 if across else 0.0), c, axis,
									count])
							break
	if found.is_empty():
		var rings := ceili(maxf(cell.size.x, cell.size.y) * 0.5 / step)
		for count: int in [3, 2]:
			for k in rings + 1:
				for c in _ring(center, k, step):
					for axis: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0)]:
						if found.size() < 2 * ISLAND_TRIES and _island_fits(cell, c, axis, count, fits, bands, bays, bay_r, hard):
							found.append([c.distance_to(center) + (0.0 if count == 3 else 2.0), c, axis, count])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var want := mini(row_lines.size(), 2)
	var best := {}
	var best_score := INF
	for i in mini(found.size(), ISLAND_TRIES):
		var entry: Array = found[i]
		var isle := _island_shape(cell, entry[1], entry[2], entry[3])
		var links := _link_island(cell, isle, row_lines, bands, bays, bay_r, hard)
		if links.is_empty():
			continue
		var score := 1000.0 * float(want - links.size()) + 0.5 * float(entry[0])
		var axis: Vector2 = entry[2]
		for path: PackedVector2Array in links:
			var corners := path.size() - 2
			var last := (path[path.size() - 1] - path[path.size() - 2]).normalized()
			if absf(last.dot(axis)) < 0.5:
				corners += 1   # mit einer Ecke an das Inselende
			score += 2.0 * TURN_COST * float(corners)
			for k in path.size() - 1:
				score += path[k].distance_to(path[k + 1])
				if path[k].distance_to(path[k + 1]) < 1.2:
					score += 8.0
		if score < best_score:
			best_score = score
			best = {"island": isle, "cross": links}
		if links.size() >= want and score - 0.5 * float(entry[0]) < _ideal(links):
			break   # alle angeschlossen, kaum Ecken: besser wird es kaum, die Suche kostet
	return best


## Schwelle für „gut genug“ (siehe _plan_island): Weglänge plus je Weg eine Ecke
static func _ideal(links: Array) -> float:
	var total := 0.0
	for path: PackedVector2Array in links:
		for k in path.size() - 1:
			total += path[k].distance_to(path[k + 1])
		total += 2.0 * TURN_COST + 0.01
	return total


static func _island_len(count: int) -> float:
	return float(count) * SpecimenTanks.SPOT.x + float(count - 1) * (ISLAND_PITCH - SpecimenTanks.SPOT.x)


## Platz für eine Insel: Gang im Raum und frei (fits), Schlitz frei von Sperrflächen und nicht dicht neben einem Reihenschlitz
static func _island_fits(cell: Rect2, c: Vector2, axis: Vector2, count: int, fits: Callable, bands: Array, bays: PackedVector2Array,
		bay_r: float, hard: Array[Rect2]) -> bool:
	var walk := _island_walk(c, axis, count)
	if not cell.encloses(walk) or not bool(fits.call(cell, walk)):
		return false
	var half := _island_len(count) / 2.0 + ISLAND_EXT
	return _slot_ok(c - axis * half, c + axis * half, bands, bays, bay_r, hard)


## Punkte im Chebyshev-Abstand k um center (Rasterweite step), Seitenmitten zuerst
static func _ring(center: Vector2, k: int, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if k == 0:
		out.append(center)
		return out
	var kf := float(k)
	for o in k + 1:
		var signs: Array[float] = [1.0]
		if o > 0:
			signs.append(-1.0)
		for sgn: float in signs:
			var s := sgn * float(o)
			out.append(center + Vector2(s, -kf) * step)
			out.append(center + Vector2(s, kf) * step)
			if o < k:
				out.append(center + Vector2(-kf, s) * step)
				out.append(center + Vector2(kf, s) * step)
	return out


## Lage einer Insel mit count Docks um c entlang axis: Dockmitten "at", Versorgungsblock "spine" auf der Seite n (zur Seite, die die
## Spielkamera nicht sieht – sie steht bei +X/+Z, Config.CAMERA_YAW_DEG), "body" = Docks + Block, "walk" = mit Gang ringsum,
## "ends" = Schlitzenden (dort setzen die Querschlitze an)
static func _island_shape(cell: Rect2, c: Vector2, axis: Vector2, count: int) -> Dictionary:
	var n := Vector2(0.0, -1.0) if axis.x != 0.0 else Vector2(-1.0, 0.0)
	var length := _island_len(count)
	var at := PackedVector2Array()
	for i in count:
		at.append(c + axis * ((float(i) - float(count - 1) / 2.0) * ISLAND_PITCH))
	var docks := _rect_along(c, axis, length, SpecimenTanks.SPOT.y)
	var spine := _rect_along(c + n * (SpecimenTanks.SPOT.y / 2.0 + ISLAND_SPINE_GAP + ISLAND_SPINE.x / 2.0), axis, length,
		ISLAND_SPINE.x)
	var body := docks.merge(spine)
	var half := length / 2.0 + ISLAND_EXT
	return {"cell": cell, "center": c, "axis": axis, "n": n, "count": count, "length": length, "at": at, "spine": spine,
		"body": body, "walk": body.grow(ISLAND_WALK), "ends": PackedVector2Array([c - axis * half, c + axis * half]), "docks": []}


## Nur das Rechteck mit Gang (wie _island_shape "walk")
static func _island_walk(c: Vector2, axis: Vector2, count: int) -> Rect2:
	var n := Vector2(0.0, -1.0) if axis.x != 0.0 else Vector2(-1.0, 0.0)
	var length := _island_len(count)
	var docks := _rect_along(c, axis, length, SpecimenTanks.SPOT.y)
	var spine := _rect_along(c + n * (SpecimenTanks.SPOT.y / 2.0 + ISLAND_SPINE_GAP + ISLAND_SPINE.x / 2.0), axis, length,
		ISLAND_SPINE.x)
	return docks.merge(spine).grow(ISLAND_WALK)


static func _rect_along(center: Vector2, axis: Vector2, along: float, across: float) -> Rect2:
	var size := Vector2(along, across) if axis.x != 0.0 else Vector2(across, along)
	return Rect2(center - size / 2.0, size)


## Inselschlitz e0–e1 frei von Sperrflächen und nicht dicht parallel neben einem Reihenschlitz
static func _slot_ok(e0: Vector2, e1: Vector2, bands: Array, bays: PackedVector2Array, bay_r: float, hard: Array[Rect2]) -> bool:
	var steps := ceili(e0.distance_to(e1) / 0.25)
	for k in steps + 1:
		if _cross_blocked(e0.lerp(e1, float(k) / float(steps)), bays, bay_r, hard):
			return false
	var u := (e1 - e0).normalized()
	for band: Array in bands:
		var b0: Vector2 = band[0]
		var b1: Vector2 = band[1]
		var bu := (b1 - b0).normalized()
		if absf(bu.dot(u)) < 0.99:
			continue
		var lat := absf((e0 - b0).dot(Vector2(-bu.y, bu.x)))
		if lat >= ROW_BAND + SLOT_HALF:
			continue
		var lo := minf((e0 - b0).dot(bu), (e1 - b0).dot(bu))
		var hi := maxf((e0 - b0).dot(bu), (e1 - b0).dot(bu))
		if hi > -ROW_BAND and lo < b0.distance_to(b1) + ROW_BAND:
			return false
	return true


## Querschlitze von den Reihen eines Raums zur Insel: jede Reihe (höchstens zwei) an ein freies Schlitzende der Insel oder – ist
## keins mehr frei – mit einer Weiche mitten auf einen schon gefundenen Querschlitz. Liefert die Wege.
static func _link_island(cell: Rect2, isle: Dictionary, row_lines: Array, bands: Array, bays: PackedVector2Array, bay_r: float,
		hard: Array[Rect2]) -> Array:
	var paths: Array = []
	var ends: PackedVector2Array = isle["ends"]
	var axis: Vector2 = isle["axis"]
	var used := [false, false]
	var avoid: Array = [PackedVector2Array([ends[0], ends[1]])]
	var solid: Array[Rect2] = [(isle["body"] as Rect2).grow(0.3)]
	for r in mini(row_lines.size(), 2):
		var targets: Array = []
		for e in 2:
			if not used[e]:
				targets.append({"p": ends[e], "allow": [], "pref": _dir_index(axis if e == 0 else -axis), "tag": e})
		for path: PackedVector2Array in paths:
			for k in path.size() - 1:
				var u := (path[k + 1] - path[k]).normalized()
				var across := [_dir_index(Vector2(-u.y, u.x)), _dir_index(Vector2(u.y, -u.x))]
				targets.append({"seg": [path[k], path[k + 1]], "allow": across, "pref": -1, "tag": -1})
		var found := _search(cell, _row_sources([row_lines[r]]), targets, bands, avoid, bays, bay_r, hard, solid)
		if found.is_empty():
			continue
		var path: PackedVector2Array = found["path"]
		paths.append(path)
		avoid.append(path)
		var tag := int(found["tag"])
		if tag >= 0:
			used[tag] = true
	return paths


static func _cross_blocked(p: Vector2, bays: PackedVector2Array, bay_r: float, hard: Array[Rect2]) -> bool:
	for b in bays:
		if p.distance_to(b) < bay_r + KEEP_GROW:
			return true
	for r in hard:
		if r.has_point(p):
			return true
	return false


static func _dir_index(v: Vector2) -> int:
	if absf(v.x) >= absf(v.y):
		return 0 if v.x > 0.0 else 1
	return 2 if v.y > 0.0 else 3


## WEGESUCHE eines Querschlitzes (siehe Kopf): kürzester achsparalleler Weg mit Abbiegestrafe auf einem Raster in der Halle
## (Rasterlinien durch alle Quellen, Ziele und Ecken bestehender Schlitze). sources = [{"p", "dir"}] – Abfahrt nur geradeaus in dir;
## targets = [{"p" | "seg": [a, b], "allow": [Richtungen] (leer = jede), "pref": Richtung ohne Strafe (-1 = egal), "tag"}];
## bands = [von, bis, Überstand]: parallel daneben (näher als ROW_BAND) wird nicht gefahren; avoid = bestehende Schlitze (ihre
## Knoten sind belegt, ihre Bänder gelten); solid = Rechtecke, durch die nichts fährt. {"path": PackedVector2Array, "tag"} oder leer.
static func _search(cell: Rect2, sources: Array, targets: Array, bands: Array, avoid: Array, bays: PackedVector2Array,
		bay_r: float, hard: Array[Rect2], solid: Array[Rect2]) -> Dictionary:
	if sources.is_empty() or targets.is_empty():
		return {}
	var g := clampf(maxf(cell.size.x, cell.size.y) / GRID_CELLS, GRID_MIN, GRID_MAX)
	var inner := cell.grow(-HALL_MARGIN)
	var sx: Array[float] = []
	var sz: Array[float] = []
	for s: Dictionary in sources:
		sx.append((s["p"] as Vector2).x)
		sz.append((s["p"] as Vector2).y)
	for t: Dictionary in targets:
		var list: Array = t["seg"] if t.has("seg") else [t["p"]]
		for p: Vector2 in list:
			sx.append(p.x)
			sz.append(p.y)
	for poly: PackedVector2Array in avoid:
		for p in poly:
			sx.append(p.x)
			sz.append(p.y)
	var xs := _axis_values(inner.position.x, inner.end.x, g, sx)
	var zs := _axis_values(inner.position.y, inner.end.y, g, sz)
	var nx := xs.size()
	var nz := zs.size()
	var n := nx * nz
	# Belegung: 1 = frei; Bandsperren je Knoten: Bit 1 = keine Fahrt entlang x hinein, Bit 2 = keine entlang z
	var free := PackedByteArray()
	free.resize(n)
	var band_mask := PackedByteArray()
	band_mask.resize(n)
	var room := inner.grow(0.001)
	for i in nx:
		for j in nz:
			var p := Vector2(xs[i], zs[j])
			if room.has_point(p) and not _cross_blocked(p, bays, bay_r, hard) and not _in_rects(p, solid):
				free[i * nz + j] = 1
	var all_bands: Array = bands.duplicate()
	for poly: PackedVector2Array in avoid:
		for k in poly.size() - 1:
			all_bands.append([poly[k], poly[k + 1], 0.0])
			_mark_line(free, xs, zs, poly[k], poly[k + 1], 0, 0.0)
	for band: Array in all_bands:
		_mark_band(band_mask, xs, zs, band[0], band[1], float(band[2]))
	# Quellen und Ziele auf das Raster
	var src_dir := {}
	for s: Dictionary in sources:
		var id := _grid_id(xs, zs, s["p"])
		if id >= 0:
			src_dir[id] = int(s["dir"])
	var goal_of := {}
	for t: Dictionary in targets:
		if t.has("p"):
			var id := _grid_id(xs, zs, t["p"])
			if id >= 0 and not src_dir.has(id):
				goal_of[id] = t
		else:
			var seg: Array = t["seg"]
			for id: int in _line_ids(xs, zs, seg[0], seg[1], T_KEEP):
				if not src_dir.has(id):
					goal_of[id] = t
	if src_dir.is_empty() or goal_of.is_empty():
		return {}
	# Dijkstra über (Knoten, Richtung)
	var dist := PackedFloat32Array()
	dist.resize(n * 4)
	dist.fill(1e20)
	var prev := PackedInt32Array()
	prev.resize(n * 4)
	prev.fill(-1)
	var hk: Array = []
	var hv: Array = []
	for id: int in src_dir:
		var st: int = id * 4 + int(src_dir[id])
		dist[st] = 0.0
		_heap_push(hk, hv, 0.0, st)
	var best_cost := 1e20
	var best_state := -1
	var best_goal := -1
	var best_tag := -1
	while not hk.is_empty():
		var top: Array = _heap_pop(hk, hv)
		var cost: float = top[0]
		var state: int = top[1]
		if cost > dist[state] + 0.0001:
			continue
		if cost >= best_cost:
			break
		var node := state >> 2
		var d := state & 3
		var i := node / nz
		var j := node % nz
		var is_src := src_dir.has(node)
		for nd in 4:
			if nd == (d ^ 1) or (is_src and nd != d):
				continue
			var ni := i + STEP_I[nd]
			var nj := j + STEP_J[nd]
			if ni < 0 or ni >= nx or nj < 0 or nj >= nz:
				continue
			var nb := ni * nz + nj
			var length := absf(xs[ni] - xs[i]) + absf(zs[nj] - zs[j])
			var nc := cost + length + (TURN_COST if nd != d else 0.0)
			if goal_of.has(nb):
				var t: Dictionary = goal_of[nb]
				var allow: Array = t["allow"]
				if not allow.is_empty() and not allow.has(nd):
					continue
				var pref := int(t["pref"])
				var fc := nc + (TURN_COST if pref >= 0 and nd != pref else 0.0)
				if fc < best_cost:
					best_cost = fc
					best_state = state
					best_goal = nb
					best_tag = int(t["tag"])
				continue
			if free[nb] == 0 or src_dir.has(nb):
				continue
			if band_mask[nb] & (1 if nd < 2 else 2):
				continue
			var ns := nb * 4 + nd
			if nc < dist[ns]:
				dist[ns] = nc
				prev[ns] = state
				_heap_push(hk, hv, nc, ns)
	if best_state < 0:
		return {}
	var pts := PackedVector2Array([Vector2(xs[best_goal / nz], zs[best_goal % nz])])
	var st := best_state
	while st >= 0:
		var node := st >> 2
		pts.append(Vector2(xs[node / nz], zs[node % nz]))
		st = prev[st]
	pts.reverse()
	return {"path": _simplify(pts), "tag": best_tag}


## Rasterwerte einer Achse: alle step ab lo bis hi, dazu die besonderen Werte (Quellen, Ziele, Ecken); ein gewöhnlicher Wert weicht
## einem besonderen, der näher als 0,3 step liegt
static func _axis_values(lo: float, hi: float, step: float, special: Array[float]) -> PackedFloat32Array:
	var values: Array[float] = []
	var v := lo
	while v <= hi + 0.0001:
		var near := false
		for s in special:
			if absf(s - v) < step * 0.3:
				near = true
				break
		if not near:
			values.append(v)
		v += step
	values.append_array(special)
	values.sort()
	var out := PackedFloat32Array()
	for x in values:
		if out.is_empty() or x - out[out.size() - 1] > 0.004:
			out.append(x)
	return out


static func _index_of(values: PackedFloat32Array, v: float) -> int:
	var i := values.bsearch(v)
	for k in [i - 1, i, i + 1]:
		if k >= 0 and k < values.size() and absf(values[k] - v) < 0.006:
			return k
	return -1


static func _grid_id(xs: PackedFloat32Array, zs: PackedFloat32Array, p: Vector2) -> int:
	var i := _index_of(xs, p.x)
	var j := _index_of(zs, p.y)
	if i < 0 or j < 0:
		return -1
	return i * zs.size() + j


## Rasterknoten auf der achsparallelen Strecke a–b (ohne die, die näher als keep an ihren Enden liegen)
static func _line_ids(xs: PackedFloat32Array, zs: PackedFloat32Array, a: Vector2, b: Vector2, keep: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var nz := zs.size()
	if absf(a.x - b.x) < 0.01:
		var i := _index_of(xs, a.x)
		if i < 0:
			return out
		for j in nz:
			if zs[j] >= minf(a.y, b.y) + keep - 0.006 and zs[j] <= maxf(a.y, b.y) - keep + 0.006:
				out.append(i * nz + j)
	elif absf(a.y - b.y) < 0.01:
		var j := _index_of(zs, a.y)
		if j < 0:
			return out
		for i in xs.size():
			if xs[i] >= minf(a.x, b.x) + keep - 0.006 and xs[i] <= maxf(a.x, b.x) - keep + 0.006:
				out.append(i * nz + j)
	return out


static func _mark_line(free: PackedByteArray, xs: PackedFloat32Array, zs: PackedFloat32Array, a: Vector2, b: Vector2, value: int,
		keep: float) -> void:
	for id in _line_ids(xs, zs, a, b, keep):
		free[id] = value


## Bandsperre (siehe _search): Knoten näher als ROW_BAND neben der Strecke a–b (bis ext über ihre Enden) dürfen nicht parallel
## zu ihr angefahren werden
static func _mark_band(mask: PackedByteArray, xs: PackedFloat32Array, zs: PackedFloat32Array, a: Vector2, b: Vector2,
		ext: float) -> void:
	var nz := zs.size()
	var along_x := absf(a.y - b.y) < 0.01
	var bit := 1 if along_x else 2
	var lo := minf(a.x, b.x) - ext if along_x else minf(a.y, b.y) - ext
	var hi := maxf(a.x, b.x) + ext if along_x else maxf(a.y, b.y) + ext
	var line := a.y if along_x else a.x
	# nur der Indexbereich des Bands (Raster aufsteigend sortiert)
	var along_vals := xs if along_x else zs
	var lat_vals := zs if along_x else xs
	var a0 := along_vals.bsearch(lo)
	var a1 := along_vals.bsearch(hi, false)
	var l0 := lat_vals.bsearch(line - ROW_BAND)
	var l1 := lat_vals.bsearch(line + ROW_BAND, false)
	for ia in range(a0, a1):
		for il in range(l0, l1):
			if absf(lat_vals[il] - line) >= ROW_BAND:
				continue
			var i := ia if along_x else il
			var j := il if along_x else ia
			mask[i * nz + j] |= bit


static func _in_rects(p: Vector2, rects: Array[Rect2]) -> bool:
	for r in rects:
		if r.has_point(p):
			return true
	return false


## Doppelte und gerade durchlaufene Punkte weg
static func _simplify(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		if not out.is_empty() and out[out.size() - 1].distance_to(p) < 0.01:
			continue
		if out.size() >= 2:
			var a := out[out.size() - 2]
			var b := out[out.size() - 1]
			if absf((b - a).normalized().cross((p - b).normalized())) < 0.001:
				out[out.size() - 1] = p
				continue
		out.append(p)
	return out


static func _heap_push(keys: Array, vals: Array, k: float, v: int) -> void:
	keys.append(k)
	vals.append(v)
	var i := keys.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if float(keys[parent]) <= k:
			break
		keys[i] = keys[parent]
		vals[i] = vals[parent]
		i = parent
	keys[i] = k
	vals[i] = v


static func _heap_pop(keys: Array, vals: Array) -> Array:
	var top := [keys[0], vals[0]]
	var last_k: float = keys.pop_back()
	var last_v: int = vals.pop_back()
	var n := keys.size()
	if n > 0:
		var i := 0
		while true:
			var l := 2 * i + 1
			if l >= n:
				break
			var r := l + 1
			var c := l if r >= n or float(keys[l]) <= float(keys[r]) else r
			if float(keys[c]) >= last_k:
				break
			keys[i] = keys[c]
			vals[i] = vals[c]
			i = c
		keys[i] = last_k
		vals[i] = last_v
	return top


## NETZ ZUSAMMENSETZEN: Reihenschlitze, Querschlitze und Inselschlitz werden an allen Ecken, Docks und Abzweigen in Kanten geteilt.
## island = Lage aus plan_network mit "docks" (die Tanks, von interior_kit gestellt). Liefert das Netz für META:
## {"nodes": PackedVector2Array, "edges": [{"a", "b", "kind", "wall": Vector2 (Wandnormale der Reihe, sonst 0), "low": bool}],
##  "docks": [{"tank", "node", "at", "group", "wall"}], "parks": PackedInt32Array, "stats": {...}}
static func finish_network(rails: Array, cross: Array, island: Dictionary) -> Dictionary:
	var nodes := PackedVector2Array()
	var polys: Array = []   # [Punkte, Art, Wandnormale je Abschnitt, Dock-Spanne je Abschnitt (Array[Vector2]: Dockmitten)]
	var docks: Array = []
	var group := 0
	for rail: Dictionary in rails:
		var pts: PackedVector2Array = rail["points"]
		var spans: Array = []
		for row: Dictionary in rail["seg_rows"]:
			var at: PackedVector2Array = row["at"]
			spans.append(at)
			for k in at.size():
				docks.append({"tank": (row["docks"] as Array)[k], "at": at[k], "group": group, "wall": row["n"]})
			group += 1
		polys.append([pts, KIND_ROW, rail["wall_n"], spans])
	for path: PackedVector2Array in cross:
		polys.append([path, KIND_CROSS, PackedVector2Array(), []])
	if not island.is_empty():
		var ends: PackedVector2Array = island["ends"]
		var at: PackedVector2Array = island["at"]
		var tanks: Array = island.get("docks", [])
		for k in at.size():
			if k < tanks.size() and tanks[k] != null:
				docks.append({"tank": tanks[k], "at": at[k], "group": group, "wall": Vector2.ZERO})
		group += 1
		polys.append([ends, KIND_ISLAND, PackedVector2Array(), [at]])
	for poly: Array in polys:
		for p in (poly[0] as PackedVector2Array):
			_node_at(nodes, p)
	for d: Dictionary in docks:
		d["node"] = _node_at(nodes, d["at"])
	var edges: Array = []
	var seen := {}
	for poly: Array in polys:
		var pts: PackedVector2Array = poly[0]
		var walls: PackedVector2Array = poly[2]
		var spans: Array = poly[3]
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var length := a.distance_to(b)
			if length < 0.01:
				continue
			var u := (b - a) / length
			var on: Array = []   # [Lage entlang, Knoten]
			for i in nodes.size():
				var q := nodes[i]
				var along := (q - a).dot(u)
				if along < -0.03 or along > length + 0.03 or absf((q - a).cross(u)) > 0.03:
					continue
				on.append([along, i])
			on.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
			# tief nur über der Reihe: zwischen den äußeren Docks dieses Abschnitts (+ LOW_SPAN)
			var span := Vector2(INF, -INF)
			if k < spans.size():
				for p in (spans[k] as PackedVector2Array):
					var along := (p - a).dot(u)
					span = Vector2(minf(span.x, along), maxf(span.y, along))
			var wall := walls[k] if k < walls.size() else Vector2.ZERO
			for m in on.size() - 1:
				var na: int = on[m][1]
				var nb: int = on[m + 1][1]
				if na == nb:
					continue
				var key := Vector2i(mini(na, nb), maxi(na, nb))
				if seen.has(key):
					continue
				seen[key] = true
				var low := span.x <= span.y and float(on[m][0]) >= span.x - LOW_SPAN and float(on[m + 1][0]) <= span.y + LOW_SPAN
				edges.append({"a": na, "b": nb, "kind": int(poly[1]), "wall": wall, "low": low})
	var degree := PackedInt32Array()
	degree.resize(nodes.size())
	for e: Dictionary in edges:
		degree[int(e["a"])] += 1
		degree[int(e["b"])] += 1
	var is_dock := {}
	for d: Dictionary in docks:
		is_dock[int(d["node"])] = true
	var parks := PackedInt32Array()
	for rail: Dictionary in rails:
		var pts: PackedVector2Array = rail["points"]
		for p in [pts[0], pts[pts.size() - 1]]:
			var k := _node_at(nodes, p)
			if degree[k] == 1 and not is_dock.has(k) and not parks.has(k):
				parks.append(k)
	var junctions := 0
	for k in nodes.size():
		if degree[k] >= 3:
			junctions += 1
	var island_docks := (island.get("at", PackedVector2Array()) as PackedVector2Array).size() if not island.is_empty() else 0
	return {"nodes": nodes, "edges": edges, "docks": docks, "parks": parks,
		"stats": {"rails": rails.size(), "cross": cross.size(), "junctions": junctions, "island": island_docks,
			"docks": docks.size(), "edges": edges.size()}}


static func _node_at(nodes: PackedVector2Array, p: Vector2) -> int:
	for i in nodes.size():
		if nodes[i].distance_to(p) < 0.03:
			return i
	nodes.append(p)
	return nodes.size() - 1


## Gänge, die unter den Querschlitzen frei bleiben (interior_kit sperrt sie für alle später gestellten Möbel): je Querkante ein
## Streifen Kapselbreite + Luft
static func corridors(net: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var nodes: PackedVector2Array = net.get("nodes", PackedVector2Array())
	for e: Dictionary in net.get("edges", []):
		if int(e["kind"]) != KIND_CROSS:
			continue
		var a := nodes[int(e["a"])]
		var b := nodes[int(e["b"])]
		out.append(Rect2(a, Vector2.ZERO).expand(b).grow(SpecimenTanks.CAPSULE_R + 0.1))
	return out


# ==============================================================================
#  SCHLITZE UND INSELBLOCK (Meshes, statisch)
# ==============================================================================

## DECKENSCHLITZE des ganzen Netzes in das Etagenmodell (root = Etagenknoten, Fußboden y 0; siehe Kopf): EIN Mesh aus Vertexfarben,
## alles in der Deckenebene CEIL. Je Kante zwei dunkle Kanten mit Leuchtlinie an der Innenseite; auf der WANDSEITE einer Reihe nur eine
## Leuchtlinie dicht an der Wand (die Docks stehen mit ihrer Mitte 0,55 m vor der Wand – eine Kante dort steckte in der Wand). An
## Ecken auf Gehrung, an Weichen um die Öffnung herum (Innenecken mit gelben Eckplatten, Warnstreifen auf dem abgehenden Querschlitz),
## an offenen Enden ein gestreifter Abschluss. Über jedem Dock eine LUKE (breitere Kante, gelb-schwarz). Kein Schatten.
## Liefert die Zahl der Meshes (MESH_BUDGET der Etage).
static func build_net(root: Node3D, net: Dictionary, tint: Color) -> int:
	var nodes: PackedVector2Array = net.get("nodes", PackedVector2Array())
	if nodes.size() < 2 or (net.get("edges", []) as Array).is_empty():
		return 0
	var node := MeshFactory.instance(_net_mesh(net), SpecimenTanks.metal_material(tint), Vector3.ZERO, false)
	node.name = "ConveyorSlot"
	root.add_child(node)
	return 1


static func _net_mesh(net: Dictionary) -> ArrayMesh:
	var b := SpecimenTanks.Build.new()
	var dark := SpecimenTanks.H_DARK
	var yellow := SpecimenTanks.H_HAZARD
	# Leuchtanteil 0,9 (Emission ~2,0, blüht leicht): mit 0,7 war die Bahn in der Übersicht nicht von den Stangen der Deckenleuchten
	# zu unterscheiden (Sichtprüfung 2026-10-13). Das gilt für die REIHENSCHLITZE an der Wand; quer durch die Halle bleibt die Linie
	# unter der Glow-Schwelle (GLOW_HALL, siehe Kopf) – dort steht sie frei vor dunklem Boden und ist ohnehin nicht zu übersehen.
	var glow_row := Color(SpecimenTanks.H_GLOW.r, SpecimenTanks.H_GLOW.g, SpecimenTanks.H_GLOW.b, 0.9)
	var glow_hall := Color(SpecimenTanks.H_GLOW.r, SpecimenTanks.H_GLOW.g, SpecimenTanks.H_GLOW.b, GLOW_HALL)
	var nodes: PackedVector2Array = net["nodes"]
	var edges: Array = net["edges"]
	var dirs: Array = []          # je Knoten: Richtungen der Kanten von dort weg
	var end_wall: Array = []      # je Knoten: Wandnormale der (einzigen) Kante
	for k in nodes.size():
		dirs.append([])
		end_wall.append(Vector2.ZERO)
	for e: Dictionary in edges:
		var a := int(e["a"])
		var c := int(e["b"])
		var u := (nodes[c] - nodes[a]).normalized()
		(dirs[a] as Array).append(u)
		(dirs[c] as Array).append(-u)
		end_wall[a] = e["wall"]
		end_wall[c] = e["wall"]
	var y := CEIL - LIP_H / 2.0
	var stripe_w := LIP_W - 0.022
	for e: Dictionary in edges:
		var ia := int(e["a"])
		var ic := int(e["b"])
		var a := nodes[ia]
		var c := nodes[ic]
		var length := a.distance_to(c)
		if length < 0.01:
			continue
		var u := (c - a) / length
		var side := Vector2(-u.y, u.x)
		var wall: Vector2 = e["wall"]
		var da: Array = dirs[ia]
		var dc: Array = dirs[ic]
		var glow := glow_row if int(e["kind"]) == KIND_ROW else glow_hall
		for sgn: float in [-1.0, 1.0]:
			var p := side * sgn
			if wall != Vector2.ZERO and p.dot(wall) > 0.5:
				var off := SLOT_HALF - 0.04
				var ta := _trim(da, u, p, off, -off, -(END_PAD - LIP_W))
				var tc := _trim(dc, -u, p, off, -off, -(END_PAD - LIP_W))
				if length - ta - tc > 0.01:
					_bar(b, a + u * ta + p * off, c - u * tc + p * off, y, Vector2(0.022, LIP_H + 0.008), glow)
				continue
			var lip := SLOT_HALF + LIP_W / 2.0
			var ta := _trim(da, u, p, SLOT_HALF, -(SLOT_HALF + LIP_W), -END_PAD)
			var tc := _trim(dc, -u, p, SLOT_HALF, -(SLOT_HALF + LIP_W), -END_PAD)
			if length - ta - tc > 0.01:
				_bar(b, a + u * ta + p * lip, c - u * tc + p * lip, y, Vector2(LIP_W, LIP_H), dark)
			var line := SLOT_HALF + 0.011
			ta = _trim(da, u, p, SLOT_HALF, -(SLOT_HALF + 0.022), 0.0)
			tc = _trim(dc, -u, p, SLOT_HALF, -(SLOT_HALF + 0.022), 0.0)
			if length - ta - tc > 0.01:
				_bar(b, a + u * ta + p * line, c - u * tc + p * line, y, Vector2(0.022, LIP_H + 0.008), glow)
			# Warnstreifen hinter einer Weiche (nur Querschlitze und Inselschlitz)
			if int(e["kind"]) != KIND_ROW:
				for end in 2:
					var at_node := ia if end == 0 else ic
					if (dirs[at_node] as Array).size() < 3:
						continue
					var from := SLOT_HALF + JUNCTION_PLATE + 0.04
					if length < 2.0 * (from + JUNCTION_STRIPES):
						continue
					var origin := a if end == 0 else c
					var dir := u if end == 0 else -u
					var fields := int(JUNCTION_STRIPES / (2.0 * STRIPE)) + 1
					for i in fields:
						var mid := origin + dir * (from + STRIPE * (0.5 + 2.0 * float(i))) + p * (SLOT_HALF + 0.022 + stripe_w / 2.0)
						_bar(b, mid - dir * STRIPE / 2.0, mid + dir * STRIPE / 2.0, y, Vector2(stripe_w, LIP_H + 0.006), yellow)
	# LUKEN über den Docks: Rahmen nach außen und gelbe Streifen quer über Kante und Rahmen (nicht über die Leuchtlinie); keine auf der
	# Wandseite und keine auf einer Seite, auf der an diesem Dock ein Querschlitz abgeht (dort ist die Weiche)
	var hatch_w := LIP_W - 0.022 + HATCH_RIM
	var count := int(2.0 * HATCH_HALF / (2.0 * STRIPE)) + 1
	for d: Dictionary in net["docks"]:
		var k := int(d["node"])
		var at := nodes[k]
		var u := _axis_at(dirs[k])
		if u == Vector2.ZERO:
			continue
		var side := Vector2(-u.y, u.x)
		var wall: Vector2 = d["wall"]
		for sgn: float in [-1.0, 1.0]:
			var p := side * sgn
			if (wall != Vector2.ZERO and p.dot(wall) > 0.5) or _has_dir(dirs[k], p):
				continue
			var rim := at + p * (SLOT_HALF + LIP_W + HATCH_RIM / 2.0)
			_bar(b, rim - u * HATCH_HALF, rim + u * HATCH_HALF, y, Vector2(HATCH_RIM, LIP_H), dark)
			var band := at + p * (SLOT_HALF + 0.022 + hatch_w / 2.0)
			for i in count:
				var along := (float(i) - float(count - 1) / 2.0) * 2.0 * STRIPE
				var cc := band + u * along
				_bar(b, cc - u * STRIPE / 2.0, cc + u * STRIPE / 2.0, y, Vector2(hatch_w, LIP_H + 0.006), yellow)
	# WEICHEN: gelbe Eckplatte mit dunklem Feld an jeder Innenecke (zwischen zwei Kanten, die rechtwinklig abgehen)
	for k in nodes.size():
		var ds: Array = dirs[k]
		if ds.size() < 3:
			continue
		for w: Vector2 in ds:
			for q: Vector2 in ds:
				if w.cross(q) < 0.9:
					continue
				var corner := nodes[k] + (w + q) * SLOT_HALF
				_plate(b, corner + (w + q) * (JUNCTION_PLATE / 2.0), JUNCTION_PLATE, y + 0.004, yellow)
				_plate(b, corner + (w + q) * (JUNCTION_PLATE * 0.72), JUNCTION_PLATE * 0.42, y + 0.008, dark)
	# ABSCHLUSS an offenen Enden: dunkler Riegel quer über den Schlitz (von der Raumkante bis an die Wand), gelbe Felder darauf
	for k in nodes.size():
		var ds: Array = dirs[k]
		if ds.size() != 1:
			continue
		var u: Vector2 = ds[0]
		var out := -u
		var side := Vector2(-u.y, u.x)
		var wall: Vector2 = end_wall[k]
		var wall_sgn := signf(side.dot(wall)) if wall != Vector2.ZERO else 0.0
		var lo := -(SLOT_HALF + LIP_W)
		var hi := SLOT_HALF - 0.03 if wall_sgn != 0.0 else SLOT_HALF + LIP_W
		var across := side * (wall_sgn if wall_sgn != 0.0 else 1.0)   # +across zeigt zur Wand
		var at := nodes[k] + out * (END_PAD - LIP_W / 2.0)
		var center := at + across * (lo + hi) / 2.0
		_bar(b, center - across * (hi - lo) / 2.0, center + across * (hi - lo) / 2.0, y, Vector2(LIP_W, LIP_H), dark)
		var fields := 5
		for i in fields:
			if i % 2 == 1:
				continue
			var o := lo + (hi - lo) * (float(i) + 0.5) / float(fields)
			var cc := at + across * o
			var half := (hi - lo) / float(fields) / 2.0
			_bar(b, cc - across * half, cc + across * half, y, Vector2(LIP_W - 0.02, LIP_H + 0.006), yellow)
	return b.mesh()


## Wo eine Kante an einem Knoten beginnt (Abstand t entlang ihrer Richtung w vom Knoten; negativ = über den Knoten hinaus), Seite p:
## geht dort eine Kante nach p ab -> Innenecke (inner); läuft eine Kante geradeaus weiter -> 0; biegt sie zur anderen Seite ab ->
## Außenecke (outer); keine weitere Kante -> offenes Ende (end)
static func _trim(dirs: Array, w: Vector2, p: Vector2, inner: float, outer: float, end: float) -> float:
	var others := 0
	var has_p := false
	var has_back := false
	var has_neg := false
	var skipped := false
	for d: Vector2 in dirs:
		if not skipped and d.dot(w) > 0.99:
			skipped = true
			continue
		others += 1
		if d.dot(p) > 0.99:
			has_p = true
		elif d.dot(-w) > 0.99:
			has_back = true
		elif d.dot(-p) > 0.99:
			has_neg = true
	if others == 0:
		return end
	if has_p:
		return inner
	if has_back:
		return 0.0
	if has_neg:
		return outer
	return 0.0


static func _has_dir(dirs: Array, p: Vector2) -> bool:
	for d: Vector2 in dirs:
		if d.dot(p) > 0.99:
			return true
	return false


## Richtung des Schlitzes an einem Dock: eine Richtung, zu der auch die Gegenrichtung abgeht (durchlaufend), sonst die einzige
static func _axis_at(dirs: Array) -> Vector2:
	for d: Vector2 in dirs:
		if _has_dir(dirs, -d):
			return d
	return dirs[0] if not dirs.is_empty() else Vector2.ZERO


## Quader von from nach to (Etage x/z) in der Höhe y, size = (Breite quer, Höhe)
static func _bar(b: SpecimenTanks.Build, from: Vector2, to: Vector2, y: float, size: Vector2, col: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.001:
		return
	var u := (to - from) / length
	var mid := (from + to) / 2.0
	b.add(SpecimenTanks._box(Vector3(length, size.y, size.x)), Transform3D(Basis(Vector3.UP, atan2(-u.y, u.x)), Vector3(mid.x, y, mid.y)), col)


static func _plate(b: SpecimenTanks.Build, center: Vector2, size: float, y: float, col: Color) -> void:
	b.add(SpecimenTanks._box(Vector3(size, LIP_H, size)), SpecimenTanks._at(Vector3(center.x, y, center.y)), col)


## VERSORGUNGSBLOCK der Übergabeinsel (lokal wie ein Möbelstück: +X entlang der Insel, +Z weg von den Docks, y vom Boden): flacher
## dunkler Block, Deckleiste, vorn oben gelb-schwarz gestreift, Leuchtband in der Tönung der Etage, je Dock zwei Flansche, in die die
## Versorgungsrohre des Sockels laufen (Höhe und Abstand wie specimen_tanks._dock_mesh), und ein Statusfenster. EIN Mesh je Dockzahl.
static func spine_mesh(count: int) -> ArrayMesh:
	var key := "spine%d" % count
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var b := SpecimenTanks.Build.new()
	var length := float(count) * SpecimenTanks.SPOT.x + float(count - 1) * (ISLAND_PITCH - SpecimenTanks.SPOT.x)
	var depth := ISLAND_SPINE.x
	var height := ISLAND_SPINE.y
	var front := -depth / 2.0
	b.add(SpecimenTanks._box(Vector3(length, height - 0.04, depth)), SpecimenTanks._at(Vector3(0.0, (height - 0.04) / 2.0, 0.0)),
		SpecimenTanks.H_DARK)
	b.add(SpecimenTanks._box(Vector3(length + 0.02, 0.04, depth + 0.02)), SpecimenTanks._at(Vector3(0.0, height - 0.02, 0.0)),
		SpecimenTanks.H_MID)
	var fields := int(length / (2.0 * STRIPE))
	for i in fields:
		var x := -length / 2.0 + STRIPE * (0.5 + 2.0 * float(i)) + (length - float(fields) * 2.0 * STRIPE) / 2.0
		b.add(SpecimenTanks._box(Vector3(STRIPE, 0.05, 0.012)), SpecimenTanks._at(Vector3(x, height - 0.075, front - 0.006)),
			SpecimenTanks.H_HAZARD)
	b.add(SpecimenTanks._box(Vector3(length - 0.12, 0.018, 0.01)), SpecimenTanks._at(Vector3(0.0, 0.3, front - 0.005)),
		Color(SpecimenTanks.H_GLOW.r, SpecimenTanks.H_GLOW.g, SpecimenTanks.H_GLOW.b, GLOW_HALL))   # unter der Glow-Schwelle
	for i in count:
		var x := (float(i) - float(count - 1) / 2.0) * ISLAND_PITCH
		for dx: float in [-0.15, 0.15]:
			b.add(SpecimenTanks._cyl(0.06, 0.06, 0.03, 12), Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x + dx, 0.16, front - 0.015)),
				SpecimenTanks.H_MID)
		b.add(SpecimenTanks._box(Vector3(0.18, 0.06, 0.01)), SpecimenTanks._at(Vector3(x, 0.38, front - 0.006)), SpecimenTanks.H_LABEL)
	var mesh := b.mesh()
	_mesh_cache[key] = mesh
	return mesh


# ==============================================================================
#  NETZ ZUR LAUFZEIT UND UNTERFLASCHEN
# ==============================================================================

## Netz aus META lesen: Knoten, Kanten (Länge, tief erlaubt, Art), Nachbarn, Docks
func _load_net(net: Dictionary) -> void:
	_nodes = net.get("nodes", PackedVector2Array())
	_adj.clear()
	for k in _nodes.size():
		_adj.append([])
	for e: Dictionary in net.get("edges", []):
		var a := int(e["a"])
		var b := int(e["b"])
		if a < 0 or b < 0 or a >= _nodes.size() or b >= _nodes.size():
			continue
		var index := _edge_len.size()
		_edge_len.append(_nodes[a].distance_to(_nodes[b]))
		_edge_low.append(1 if bool(e["low"]) else 0)
		_edge_kind.append(int(e["kind"]))
		(_adj[a] as Array).append(Vector2i(b, index))
		(_adj[b] as Array).append(Vector2i(a, index))
	for d: Dictionary in net.get("docks", []):
		var k := int(d["node"])
		if k < 0 or k >= _nodes.size() or d.get("tank") == null:
			continue
		_dock_tank.append(d["tank"])
		_dock_node.append(k)
		_dock_at.append(d["at"])
		_dock_group.append(int(d["group"]))
		_dock_isle.append(1 if (d.get("wall", Vector2.ZERO) as Vector2) == Vector2.ZERO else 0)


## Je zusammenhängendem Netz mit mindestens zwei Docks eine Unterflasche, eingezogen am ersten Parkplatz (Ende eines Reihenschlitzes)
func _make_hoists(tint: Color) -> void:
	var comp := PackedInt32Array()
	comp.resize(_nodes.size())
	comp.fill(-1)
	var count := 0
	for start in _nodes.size():
		if comp[start] >= 0:
			continue
		var stack: Array[int] = [start]
		comp[start] = count
		while not stack.is_empty():
			var k: int = stack.pop_back()
			for link: Vector2i in _adj[k]:
				if comp[link.x] < 0:
					comp[link.x] = count
					stack.append(link.x)
		count += 1
	var layout: Dictionary = _floor.get_meta(META)
	var parks: PackedInt32Array = (layout.get("net", {}) as Dictionary).get("parks", PackedInt32Array())
	for c in count:
		var hoist := Hoist.new()
		for i in _dock_node.size():
			if comp[_dock_node[i]] == c:
				hoist.docks.append(i)
		if hoist.docks.size() < 2:
			continue
		for k in parks:
			if k >= 0 and k < comp.size() and comp[k] == c:
				hoist.parks.append(k)
		hoist.index = _hoists.size()
		hoist.node = hoist.parks[0] if not hoist.parks.is_empty() else _dock_node[hoist.docks[0]]
		# gleich etwas sehen: Die Flasche wartet schon über der Quelle des besten Auftrags (die Etage wurde eben erst gezeigt)
		hoist.first = _first_job(hoist)
		if hoist.first.x >= 0:
			hoist.node = _dock_node[hoist.first.x]
		_build_hoist(hoist, tint)
		hoist.wait = lerpf(FIRST_DELAY.x, FIRST_DELAY.y, _rand(hoist.index * 17)) + FIRST_STAGGER * float(hoist.index)
		_hoists.append(hoist)


## Die Unterflasche: Fahrpunkt in der Deckenebene (trolley, ohne Mesh – die Katze läuft IN der Decke), daran die zwei Seile bis zum
## Hubblock und der Haken (Platte, Hubblock, Rundumleuchte, drei Klauen); dazu ihre Deckelscheibe. Alles, was mit der Kapsel in die
## Decke fährt, schneidet sein Shader an der Deckenebene ab (ceiling_y).
func _build_hoist(hoist: Hoist, tint: Color) -> void:
	hoist.trolley = Node3D.new()
	hoist.trolley.name = "Trolley%d" % hoist.index
	add_child(hoist.trolley)
	hoist.cable = Node3D.new()
	hoist.cable.name = "Cable"
	hoist.trolley.add_child(hoist.cable)
	hoist.cable.add_child(MeshFactory.instance(_cable_mesh(), SpecimenTanks.metal_material(tint), Vector3.ZERO, false))
	hoist.hook = Node3D.new()
	hoist.hook.name = "Hook"
	hoist.trolley.add_child(hoist.hook)
	hoist.body = MeshFactory.instance(_hook_mesh(), SpecimenTanks.metal_material(tint), Vector3.ZERO, false)
	hoist.body.name = "Block"
	hoist.hook.add_child(hoist.body)
	hoist.meshes.append(hoist.body)
	hoist.beacon = MeshFactory.instance(_beacon_mesh(), SpecimenTanks.signal_material(1, 3.0), BEACON_AT, false)
	hoist.beacon.name = "Beacon"
	hoist.beacon.set_instance_shader_parameter(&"active", 0.0)
	hoist.hook.add_child(hoist.beacon)
	hoist.meshes.append(hoist.beacon)
	for k in 3:
		var finger := Node3D.new()
		finger.name = "Finger%d" % k
		hoist.hook.add_child(finger)
		var claw := MeshFactory.instance(_finger_mesh(), SpecimenTanks.metal_material(tint), Vector3.ZERO, false)
		finger.add_child(claw)
		hoist.fingers.append(finger)
		hoist.meshes.append(claw)
	for mesh in hoist.meshes:
		mesh.set_instance_shader_parameter(&"ceiling_y", _ceiling_world)
	# Deckelscheibe schon jetzt angelegt – so steht sie in der Mesh-Liste, über die building_interiors die Etage einblendet und auf
	# die Innenraum-Sichtebene legt (_add_detail)
	hoist.cap_disc = MeshFactory.instance(_cap_mesh(), SpecimenTanks.metal_material(tint), Vector3(0.0, CEIL - 0.006, 0.0), false)
	hoist.cap_disc.name = "CeilingCap%d" % hoist.index
	hoist.cap_disc.visible = false
	add_child(hoist.cap_disc)
	var r := Route.new()
	r.pts.append(_nodes[hoist.node])
	r.nodes.append(hoist.node)
	r.cum.append(0.0)
	for link: Vector2i in _adj[hoist.node]:
		r.dir0 = (_nodes[link.x] - _nodes[hoist.node]).normalized()
		break
	hoist.route = r
	hoist.yaw = _yaw_of(r.dir0)
	_pose(hoist, 0.0)


## UNTERFLASCHE (Ursprung = Unterkante der Hakenplatte, lokal +X entlang der Bahn): gelbe Hakenplatte mit Leuchtring, darauf der
## gelbe Hubblock mit drei schwarzen Warnbändern, Motorkappe (-X) und Schaltkasten mit Leuchtstreifen in der Tönung der Etage (+Z),
## oben zwei Seileinläufe (BLOCK_TOP) und der Sockel der Rundumleuchte (BEACON_AT). Eingezogen (HOOK_PARK) bleibt die Leuchte
## knapp unter der Decke.
static func _hook_mesh() -> ArrayMesh:
	if _mesh_cache.has("hook"):
		return _mesh_cache["hook"]
	var b := SpecimenTanks.Build.new()
	var yellow := SpecimenTanks.H_HAZARD
	var dark := SpecimenTanks.H_DARK
	var glow := Color(SpecimenTanks.H_GLOW.r, SpecimenTanks.H_GLOW.g, SpecimenTanks.H_GLOW.b, 1.0)
	b.add(SpecimenTanks._cyl(0.19, 0.19, 0.03, 20), SpecimenTanks._at(Vector3(0.0, 0.015, 0.0)), yellow)
	b.add(SpecimenTanks._tor(0.165, 0.195, 24, 4), SpecimenTanks._at(Vector3(0.0, 0.03, 0.0)),
		Color(SpecimenTanks.H_GLOW.r, SpecimenTanks.H_GLOW.g, SpecimenTanks.H_GLOW.b, 0.6))
	b.add(SpecimenTanks._box(Vector3(0.36, 0.2, 0.24)), SpecimenTanks._at(Vector3(0.0, 0.135, 0.0)), yellow)
	for x: float in [-0.12, -0.06, 0.0]:
		b.add(SpecimenTanks._box(Vector3(0.022, 0.202, 0.242)), SpecimenTanks._at(Vector3(x, 0.135, 0.0)), dark)
	b.add(SpecimenTanks._cyl(0.05, 0.05, 0.05, 12), Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(-0.205, 0.135, 0.0)), dark)
	b.add(SpecimenTanks._box(Vector3(0.16, 0.09, 0.02)), SpecimenTanks._at(Vector3(0.08, 0.14, 0.13)), dark)
	b.add(SpecimenTanks._box(Vector3(0.12, 0.014, 0.006)), SpecimenTanks._at(Vector3(0.08, 0.16, 0.142)), glow)
	for x: float in [-0.022, 0.022]:
		b.add(SpecimenTanks._cyl(0.014, 0.014, 0.02, 8), SpecimenTanks._at(Vector3(x, BLOCK_TOP - 0.01, 0.0)), dark)
	b.add(SpecimenTanks._cyl(0.034, 0.038, 0.02, 12), SpecimenTanks._at(Vector3(BEACON_AT.x, BLOCK_TOP - 0.01, BEACON_AT.z)), dark)
	var mesh := b.mesh()
	_mesh_cache["hook"] = mesh
	return mesh


## Rundumleuchte: Linse mit Kuppe (lab_signal.gdshader, mode 1 – der Lichtkegel läuft im Shader um)
static func _beacon_mesh() -> ArrayMesh:
	if _mesh_cache.has("beacon"):
		return _mesh_cache["beacon"]
	var b := SpecimenTanks.Build.new()
	b.add(SpecimenTanks._cyl(0.032, 0.032, 0.05, 14), SpecimenTanks._at(Vector3.ZERO), Color.WHITE)
	b.add(SpecimenTanks._sph(0.032, 14), SpecimenTanks._at(Vector3(0.0, 0.025, 0.0)), Color.WHITE)
	var mesh := b.mesh()
	_mesh_cache["beacon"] = mesh
	return mesh


## Zwei Seile von der Decke nach unten, Länge 1 (der Knoten wird in y gestreckt)
static func _cable_mesh() -> ArrayMesh:
	if _mesh_cache.has("cable"):
		return _mesh_cache["cable"]
	var b := SpecimenTanks.Build.new()
	for x: float in [-0.022, 0.022]:
		b.add(SpecimenTanks._cyl(0.006, 0.006, 1.0, 6), SpecimenTanks._at(Vector3(x, -0.5, 0.0)), SpecimenTanks.H_DARK)
	var mesh := b.mesh()
	_mesh_cache["cable"] = mesh
	return mesh


## Eine Klaue (Ursprung = Gelenk am Plattenrand, lokal +Z nach außen): Finger nach unten, Zahn nach innen – geschlossen greift
## er unter den Rand der Nabe
static func _finger_mesh() -> ArrayMesh:
	if _mesh_cache.has("finger"):
		return _mesh_cache["finger"]
	var b := SpecimenTanks.Build.new()
	b.add(SpecimenTanks._box(Vector3(0.05, 0.1, 0.026)), SpecimenTanks._at(Vector3(0.0, -0.05, 0.0)), SpecimenTanks.H_HAZARD)
	b.add(SpecimenTanks._box(Vector3(0.05, 0.02, 0.035)), SpecimenTanks._at(Vector3(0.0, -0.088, -0.017)), SpecimenTanks.H_DARK)
	var mesh := b.mesh()
	_mesh_cache["finger"] = mesh
	return mesh


## Deckelscheibe (siehe Kopf und _show_cap): flache, dunkle Scheibe in der Deckenebene (Oberseite auf CEIL) mit einem
## gelb-schwarz gestreiften Rand – die Luke, durch die Kapsel und Flasche in die Decke fahren (Fensterlauf 2026-10-13: ganz schwarz
## und ohne Rand las sie sich als schwarzer Fleck, nicht als Öffnung)
static func _cap_mesh() -> ArrayMesh:
	if _mesh_cache.has("cap"):
		return _mesh_cache["cap"]
	var b := SpecimenTanks.Build.new()
	b.add(SpecimenTanks._cyl(CAP_R, CAP_R, 0.012, 28), SpecimenTanks._at(Vector3.ZERO), CAP_COLOR)
	var r := CAP_R - 0.03
	for i in 12:
		if i % 2 == 1:
			continue
		var a := TAU * (float(i) + 0.5) / 12.0
		b.add(SpecimenTanks._box(Vector3(TAU * r / 12.0, 0.014, 0.045)),
			Transform3D(Basis(Vector3.UP, -a - PI / 2.0), Vector3(cos(a) * r, 0.013, sin(a) * r)), SpecimenTanks.H_HAZARD)
	var mesh := b.mesh()
	_mesh_cache["cap"] = mesh
	return mesh


## Fahrpunkt, Haken, Seil und Klauen nach Lage, h und grip stellen. Die Flasche dreht nie um (fährt rückwärts statt zu wenden) und
## dreht sich an einer Ecke oder Weiche mit TURN_RATE auf die neue Achse (Drehscheibe).
func _pose(hoist: Hoist, dt: float) -> void:
	var p := _point(hoist.route, hoist.s)
	var d := _heading(hoist.route, hoist.s)
	var want := _yaw_of(d)
	if absf(angle_difference(hoist.yaw, want)) > PI / 2.0:
		want = _yaw_of(-d)
	hoist.yaw = hoist.yaw + clampf(angle_difference(hoist.yaw, want), -TURN_RATE * dt, TURN_RATE * dt) if dt > 0.0 else want
	hoist.trolley.transform = Transform3D(Basis(Vector3.UP, hoist.yaw), Vector3(p.x, CEIL, p.y))
	hoist.hook.position = Vector3(0.0, hoist.h - CEIL, 0.0)
	var rope := CEIL - (hoist.h + BLOCK_TOP)
	hoist.cable.visible = rope > 0.005
	if hoist.cable.visible:
		hoist.cable.scale = Vector3(1.0, rope, 1.0)
	var open := (1.0 - hoist.grip) * FINGER_OPEN
	for k in hoist.fingers.size():
		var turn := Basis(Vector3.UP, TAU * float(k) / 3.0)
		hoist.fingers[k].transform = Transform3D(turn * Basis(Vector3.RIGHT, -open), turn * Vector3(0.0, 0.0, FINGER_R))


## Deckelscheibe zeigen, solange etwas durch die Deckenebene fährt – die Unterflasche (Klauen bis Leuchte) oder die Kapsel
## (Glasunterkante bis Nabe) – und unter den Fahrpunkt stellen. Sonst sähe die Kamera von oben in den offenen Schnitt.
func _show_cap(hoist: Hoist) -> void:
	if hoist.cap_disc == null:
		return
	var h := hoist.h
	var show := h - 0.1 < CEIL and h + BEACON_AT.y + 0.06 > CEIL
	if hoist.carried and hoist.cap != null and is_instance_valid(hoist.cap):
		var rise := h - HOOK_GRIP
		show = show or (rise + SpecimenTanks.BASE_HEIGHT < CEIL and rise + SpecimenTanks.CAPSULE_TOP > CEIL)
	hoist.cap_disc.visible = show
	if show:
		var p := _point(hoist.route, hoist.s)
		hoist.cap_disc.position = Vector3(p.x, CEIL - 0.006, p.y)


func _point(r: Route, s: float) -> Vector2:
	if r.pts.size() < 2:
		return r.pts[0] if not r.pts.is_empty() else Vector2.ZERO
	var k := _segment(r, s)
	var a := r.pts[k]
	var c := r.pts[k + 1]
	var span := r.cum[k + 1] - r.cum[k]
	return a.lerp(c, clampf((s - r.cum[k]) / maxf(span, 0.0001), 0.0, 1.0))


func _segment(r: Route, s: float) -> int:
	for k in r.pts.size() - 2:
		if s < r.cum[k + 1]:
			return k
	return maxi(r.pts.size() - 2, 0)


## Fahrtrichtung bei s; an Ecken über CORNER_BLEND weich übergeblendet
func _heading(r: Route, s: float) -> Vector2:
	if r.pts.size() < 2:
		return r.dir0
	var k := _segment(r, s)
	var d := (r.pts[k + 1] - r.pts[k]).normalized()
	var into := s - r.cum[k]
	var left := r.cum[k + 1] - s
	if k > 0 and into < CORNER_BLEND:
		var prev := (r.pts[k] - r.pts[k - 1]).normalized()
		d = prev.lerp(d, 0.5 + 0.5 * maxf(into, 0.0) / CORNER_BLEND).normalized()
	elif k + 2 < r.pts.size() and left < CORNER_BLEND:
		var next := (r.pts[k + 2] - r.pts[k + 1]).normalized()
		d = next.lerp(d, 0.5 + 0.5 * maxf(left, 0.0) / CORNER_BLEND).normalized()
	return d if d != Vector2.ZERO else r.dir0


## Gierwinkel, unter dem lokal +X in Richtung d (Etage x/z) zeigt
static func _yaw_of(d: Vector2) -> float:
	return atan2(-d.y, d.x)


# ==============================================================================
#  WEGE
# ==============================================================================

## Kürzeste Wege im Netz zu target (ein paar Dutzend Knoten): Abstand je Knoten, INF = nicht erreichbar
func _dist_to(target: int) -> PackedFloat32Array:
	var n := _nodes.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(INF)
	var done := PackedByteArray()
	done.resize(n)
	dist[target] = 0.0
	for _i in n:
		var best := -1
		var best_d := INF
		for k in n:
			if done[k] == 0 and dist[k] < best_d:
				best_d = dist[k]
				best = k
		if best < 0:
			break
		done[best] = 1
		for link: Vector2i in _adj[best]:
			var nd := best_d + _edge_len[link.y]
			if nd < dist[link.x]:
				dist[link.x] = nd
	return dist


func _edge_between(a: int, b: int) -> int:
	if a < 0 or b < 0:
		return -1
	for link: Vector2i in _adj[a]:
		if link.x == b:
			return link.y
	return -1


## Weg von der Flasche (Knoten oder mitten auf der laufenden Fahrt) zum Knoten target. loaded: Höhenverlauf für die Kapsel (siehe Kopf,
## ZWEI HÖHEN), all_high erzwingt die hohe Fahrt.
func _route_to(hoist: Hoist, target: int, loaded: bool, all_high := false) -> Route:
	var dist := _dist_to(target)
	var r := Route.new()
	r.dir0 = _heading(hoist.route, hoist.s) if hoist.route != null else Vector2(1.0, 0.0)
	var start := hoist.node
	if start < 0 and hoist.route != null and hoist.route.pts.size() >= 2:
		var cur := hoist.route
		var p := _point(cur, hoist.s)
		var k := _segment(cur, hoist.s)
		var a := cur.nodes[k] if cur.nodes[k] >= 0 else cur.back
		var b := cur.nodes[k + 1]
		var ca := p.distance_to(_nodes[a]) + dist[a] if a >= 0 else INF
		var cb := p.distance_to(_nodes[b]) + dist[b]
		start = a if ca <= cb else b
		if p.distance_to(_nodes[start]) > 0.01:
			r.pts.append(p)
			r.nodes.append(-1)
			r.back = b if start == a else a
	if start < 0:
		start = target
	var cur_n := start
	r.pts.append(_nodes[cur_n])
	r.nodes.append(cur_n)
	var guard := 0
	while cur_n != target and guard < 512:
		guard += 1
		var next := -1
		for link: Vector2i in _adj[cur_n]:
			if absf(dist[link.x] + _edge_len[link.y] - dist[cur_n]) < 0.002:
				next = link.x
				break
		if next < 0:
			break
		cur_n = next
		r.pts.append(_nodes[cur_n])
		r.nodes.append(cur_n)
	r.cum.append(0.0)
	for k in range(1, r.pts.size()):
		r.cum.append(r.cum[k - 1] + r.pts[k - 1].distance_to(r.pts[k]))
	r.length = r.cum[r.cum.size() - 1]
	for k in range(1, r.pts.size() - 1):
		var a := (r.pts[k] - r.pts[k - 1]).normalized()
		var b := (r.pts[k + 1] - r.pts[k]).normalized()
		if a.dot(b) < 0.98:
			r.slow.append(Vector2(r.cum[k], CORNER_SPEED))
	for k in r.pts.size() - 1:
		var e := _edge_between(r.back if r.nodes[k] < 0 else r.nodes[k], r.nodes[k + 1])
		if e >= 0 and _edge_kind[e] == KIND_CROSS:
			r.hall = true
	if loaded:
		_profile(r, all_high)
	return r


## Höhenverlauf einer Fahrt mit Last: hoch überall, wo die Kante nicht über der eigenen Reihe liegt; davor/danach eine Rampe. Ist der
## Teil, der nicht ganz oben fährt, nicht frei (besetzte Docks, Trümmer), fährt die ganze Fahrt hoch.
func _profile(r: Route, all_high: bool) -> void:
	r.high.clear()
	r.all_high = all_high
	if not all_high:
		for k in r.pts.size() - 1:
			var e := _edge_between(r.back if r.nodes[k] < 0 else r.nodes[k], r.nodes[k + 1])
			if e >= 0 and _edge_low[e] == 1:
				continue
			if not r.high.is_empty() and absf(r.high[r.high.size() - 1].y - r.cum[k]) < 0.001:
				var joined := r.high[r.high.size() - 1]
				joined.y = r.cum[k + 1]
				r.high[r.high.size() - 1] = joined
			else:
				r.high.append(Vector2(r.cum[k], r.cum[k + 1]))
		if not _low_clear(r):
			r.all_high = true
			r.high.clear()
	if not r.all_high:
		for iv in r.high:
			if iv.x - RAMP > 0.05:
				r.slow.append(Vector2(iv.x - RAMP, SPEED_LOADED))
			if iv.y < r.length - 0.05:
				r.slow.append(Vector2(iv.y, SPEED_LOADED))


## 0 = tief, 1 = hoch (Rampe mit Smoothstep)
func _w(r: Route, s: float) -> float:
	if r.all_high:
		return 1.0
	if r.high.is_empty():
		return 0.0
	var d := INF
	for iv in r.high:
		if s >= iv.x and s <= iv.y:
			return 1.0
		d = minf(d, iv.x - s if s < iv.x else s - iv.y)
	var k := clampf(1.0 - d / RAMP, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _carry_h(r: Route, s: float) -> float:
	return lerpf(HOOK_CARRY, HOOK_HIGH, _w(r, s))


## Kommt die Kapsel dort, wo sie nicht ganz oben fährt, einem besetzten Dock oder Trümmern näher als CLEAR bzw. DEBRIS_CLEAR?
func _low_clear(r: Route) -> bool:
	var debris: PackedVector2Array = _floor.get_meta(DEBRIS_META) if _floor.has_meta(DEBRIS_META) else PackedVector2Array()
	var steps := maxi(1, ceili(r.length / 0.2))
	for k in steps + 1:
		var s := r.length * float(k) / float(steps)
		if _w(r, s) > 0.999:
			continue
		var p := _point(r, s)
		for i in _dock_tank.size():
			var tank: SpecimenTanks.Tank = _dock_tank[i]
			if is_instance_valid(tank) and tank.capsule != null and p.distance_to(_dock_at[i]) < CLEAR:
				return false
		for q in debris:
			if p.distance_to(q) < DEBRIS_CLEAR:
				return false
	return true


# ==============================================================================
#  AUFTRÄGE
# ==============================================================================

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if not _puffs.is_empty():
		_step_puffs(dt)
	if _poll > 0.0:
		_poll -= dt
		if _poll <= 0.0:
			_poll = POWER_POLL
			_on_power_changed()
	if _unpowered:
		return   # STROM weg (siehe Kopf): kein Auftrag, keine Fahrt – auch eine hängende Kapsel bleibt, wo sie ist
	for hoist in _hoists:
		_step(hoist, dt)


func _step(hoist: Hoist, dt: float) -> void:
	if hoist.state == IDLE:
		hoist.wait -= dt
		if hoist.wait <= 0.0 and not _start_job(hoist):
			hoist.wait = lerpf(CYCLE.x, CYCLE.y, _rand(hoist.index * 131 + hoist.jobs * 7 + 3)) * 0.5   # nichts zu tun: bald wieder
		return
	hoist.t += dt
	if hoist.hit:
		hoist.hit = false
		_drop_in_transit(hoist)
	elif hoist.carried and (hoist.cap == null or not is_instance_valid(hoist.cap) or (hoist.prop != null and hoist.prop.destroyed)):
		_lose_capsule(hoist)
	_check_docks(hoist)
	match hoist.state:
		BEACON:
			if hoist.t >= BEACON_TIME:
				_enter(hoist, TO_SOURCE)
		TO_SOURCE:
			if _drive(hoist, dt, false):
				_enter(hoist, LOWER)
		LOWER:
			if _hoist(hoist):
				_enter(hoist, GRIP)
		GRIP:
			hoist.grip = minf(hoist.t / 0.45, 1.0)
			if hoist.t >= 0.45:
				_play(SFX_CLUNK, _hook_floor(hoist), -8.0, 0.6)
				_enter(hoist, DETACH)
		DETACH:
			var src := _tank(hoist.src)
			if src != null:
				src.set_jaws(minf(hoist.t / 0.7, 1.0))
			if hoist.t >= 0.7 and _take_capsule(hoist):
				_enter(hoist, LIFT_UP)
		LIFT_UP:
			if _hoist(hoist):
				_enter(hoist, CARRY)
		CARRY:
			var arrived := _drive(hoist, dt, true)
			hoist.h = _carry_h(hoist.route, hoist.s)
			if arrived:
				_enter(hoist, SETTLE)
		SETTLE:
			if (absf(hoist.theta) < 0.004 and absf(hoist.omega) < 0.02) or hoist.t >= 1.6:
				_enter(hoist, LOWER_LOAD)
		LOWER_LOAD:
			if _hoist(hoist):
				_enter(hoist, LOCK)
		LOCK:
			var dst := _tank(hoist.dst)
			if dst != null:
				dst.set_jaws(1.0 - minf(hoist.t / 0.5, 1.0))
			if hoist.t >= 0.5:
				_lock_capsule(hoist)
				_enter(hoist, RELEASE)
		RELEASE:
			hoist.grip = 1.0 - minf(hoist.t / 0.4, 1.0)
			if hoist.t >= 0.4:
				_enter(hoist, RAISE)
		RAISE:
			if _hoist(hoist):
				_finish(hoist)   # wartet, wo sie ist (wie ein Hallenkran) – der nächste Auftrag beginnt von hier
				return
	_swing(hoist, dt)
	_pose(hoist, dt)
	if hoist.carried and hoist.cap != null:
		_pose_capsule(hoist)
	_show_cap(hoist)


## Einen Auftrag würfeln (Lage der Etage + laufende Nummer, kein rng): eine Kapsel in ein freies Dock desselben Netzes, lieber in
## eine andere Reihe bzw. die Insel und lieber weit (CROSS_WEIGHT, Abstand), die eben gefahrene Strecke ungern gleich zurück. Jeder
## Weg ist möglich – im Zweifel fährt die Kapsel hoch (siehe Kopf).
func _start_job(hoist: Hoist) -> bool:
	var options: Array = []   # [Quelle, Ziel, Gewicht]
	var total := 0.0
	var here := _point(hoist.route, hoist.s)
	for i: int in hoist.docks:
		if not _source_ok(i):
			continue
		# eine Kapsel nahe der Flasche lieber (die Leerfahrt ist nicht das, was man sehen will) ...
		var gap := here.distance_to(_dock_at[i]) / EMPTY_REACH
		var near := 1.0 / (1.0 + gap * gap)
		for j: int in hoist.docks:
			if j == i or not _free_target(j):
				continue
			# ... und weit weg bringen, am liebsten in eine andere Reihe bzw. auf die Insel
			var weight := _job_weight(i, j)
			if Vector2i(j, i) == hoist.last:
				weight *= 0.35
			weight *= near
			options.append([i, j, weight])
			total += weight
	hoist.jobs += 1
	if options.is_empty():
		return false
	var pick: Array = options[options.size() - 1]
	if hoist.jobs == 1 and hoist.first.x >= 0 and _source_ok(hoist.first.x) and _free_target(hoist.first.y):
		pick = [hoist.first.x, hoist.first.y, 0.0]   # beim Bau gewählt, die Flasche steht schon darüber (_first_job)
	elif hoist.jobs == 1:
		# der erste Auftrag nach dem Betreten der Etage: der beste – gleich etwas sehen, keine lange Leerfahrt
		for option: Array in options:
			if float(option[2]) > float(pick[2]):
				pick = option
	else:
		var roll := _rand(hoist.index * 131 + hoist.jobs * 7 + 1) * total
		for option: Array in options:
			roll -= float(option[2])
			if roll <= 0.0:
				pick = option
				break
	hoist.src = pick[0]
	hoist.dst = pick[1]
	hoist.last = Vector2i(hoist.src, hoist.dst)
	hoist.cap = null
	hoist.carried = false
	hoist.carry = null
	hoist.beacon.set_instance_shader_parameter(&"active", 1.0)
	stats["jobs"] = int(stats["jobs"]) + 1
	_enter(hoist, BEACON)
	return true


## Gewicht eines Auftrags von Dock i nach Dock j ohne die Lage der Flasche: weit weg lieber, in eine andere Reihe bzw. auf die Insel
## lieber (CROSS_WEIGHT), von oder zur Insel noch lieber (ISLAND_WEIGHT)
func _job_weight(i: int, j: int) -> float:
	var weight := 1.0 + _dock_at[i].distance_to(_dock_at[j]) / 4.0
	if _dock_group[i] != _dock_group[j]:
		weight += CROSS_WEIGHT
		if _dock_isle[i] == 1 or _dock_isle[j] == 1:
			weight += ISLAND_WEIGHT
	return weight


## Kapsel in Dock i, die sich holen lässt
func _source_ok(i: int) -> bool:
	var a := _tank(i)
	return a != null and _usable(i) and a.capsule != null and not a.capsule.broken


## Der erste Auftrag einer Flasche (beim Bau, vor dem ersten Bild): der mit dem höchsten Gewicht – die Flasche wird über seine Quelle
## gestellt, damit sich gleich nach dem Betreten der Etage eine Kapsel hebt und quer durch die Halle fährt. (-1, -1): keiner.
func _first_job(hoist: Hoist) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_w := -1.0
	for i: int in hoist.docks:
		if not _source_ok(i):
			continue
		for j: int in hoist.docks:
			if j == i or not _free_target(j):
				continue
			var weight := _job_weight(i, j)
			if weight > best_w + 0.001:
				best_w = weight
				best = Vector2i(i, j)
	return best


func _finish(hoist: Hoist) -> void:
	hoist.beacon.set_instance_shader_parameter(&"active", 0.0)
	hoist.v = 0.0
	hoist.theta = 0.0
	hoist.omega = 0.0
	hoist.src = -1
	hoist.dst = -1
	hoist.cap = null
	hoist.carried = false
	hoist.carry = null
	hoist.state = IDLE
	if hoist.cap_disc != null:
		hoist.cap_disc.visible = false
	hoist.wait = lerpf(CYCLE.x, CYCLE.y, _rand(hoist.index * 131 + hoist.jobs * 7 + 2))


## Zustand wechseln; Wege, Töne und Hubwege beim Eintritt
func _enter(hoist: Hoist, state: int) -> void:
	hoist.state = state
	hoist.t = 0.0
	match state:
		TO_SOURCE:
			_begin(hoist, _route_to(hoist, _dock_node[hoist.src], false))
			if hoist.route.length > 0.05:
				_play(SFX_DRIVE, _hook_floor(hoist), -16.0, 0.5)
		LOWER:
			_hoist_to(hoist, HOOK_GRIP)
		LIFT_UP:
			if hoist.carry == null:
				hoist.carry = _route_to(hoist, _dock_node[hoist.dst], true)
				_note_job(hoist, hoist.carry)
			_hoist_to(hoist, _carry_h(hoist.carry, 0.0))
		CARRY:
			if hoist.carry != null:
				_begin(hoist, hoist.carry)
				hoist.carry = null
			_play(SFX_DRIVE, _hook_floor(hoist), -15.0, 0.45)
		RAISE:
			_hoist_to(hoist, HOOK_PARK)
		LOWER_LOAD:
			_hoist_to(hoist, HOOK_GRIP)
			hoist.yaw_from = _cap_yaw(hoist)
			var dst := _tank(hoist.dst)
			hoist.yaw_to = _dock_yaw(dst) if dst != null else hoist.yaw_from
		DETACH:
			_play(SFX_HISS, _hook_floor(hoist), -10.0, 0.7)
			var src := _tank(hoist.src)
			if src != null:
				_puff(hoist, src)
		LOCK:
			_play(SFX_HISS, _hook_floor(hoist), -10.0, 0.9)
			_play(SFX_CLUNK, _hook_floor(hoist), -9.0, 0.5)
		RELEASE:
			_play(SFX_CLUNK, _hook_floor(hoist), -12.0, 0.75)


## Fahrt beginnen: Weg setzen, die Flasche steht an keinem Knoten mehr
func _begin(hoist: Hoist, r: Route) -> void:
	hoist.route = r
	hoist.s = 0.0
	hoist.v = 0.0
	hoist.node = r.nodes[r.nodes.size() - 1] if r.length < 0.003 else -1


func _note_job(hoist: Hoist, r: Route) -> void:
	hoist.job_cross = _dock_group[hoist.src] != _dock_group[hoist.dst]
	hoist.job_hall = r.hall
	hoist.job_high = r.all_high or not r.high.is_empty()
	hoist.job_len = r.length


func _hoist_to(hoist: Hoist, target: float) -> void:
	hoist.h_from = hoist.h
	hoist.h_to = target
	hoist.dur = maxf(absf(target - hoist.h) / HOIST_SPEED, 0.3)
	if absf(target - hoist.h) > 0.02:
		_play(SFX_SERVO, _hook_floor(hoist), -12.0, 0.85)


## Haken weich zum Ziel (Smoothstep über dur); true = angekommen
func _hoist(hoist: Hoist) -> bool:
	var k := clampf(hoist.t / hoist.dur, 0.0, 1.0)
	hoist.h = lerpf(hoist.h_from, hoist.h_to, k * k * (3.0 - 2.0 * k))
	return k >= 1.0


## Flasche bis ans Ende ihres Wegs fahren: weich anfahren und bremsen (ACCEL), vor Ecken, Weichen und Rampen langsam; mit Last hoch
## schneller (SPEED_HIGH), tief SPEED_LOADED. true = angekommen.
func _drive(hoist: Hoist, dt: float, loaded: bool) -> bool:
	var r := hoist.route
	var rem := r.length - hoist.s
	if rem < 0.003 and absf(hoist.v) < 0.06:
		hoist.s = r.length
		hoist.v = 0.0
		hoist.node = r.nodes[r.nodes.size() - 1]
		return true
	var cap := lerpf(SPEED_LOADED, SPEED_HIGH, _w(r, hoist.s)) if loaded else SPEED_EMPTY
	for sp in r.slow:
		var gap := sp.x - hoist.s
		if absf(gap) < CORNER_SLOW:
			cap = minf(cap, sp.y)
		elif gap > 0.0:
			cap = minf(cap, sqrt(sp.y * sp.y + 2.0 * ACCEL * (gap - CORNER_SLOW)))
	var want := minf(cap, sqrt(2.0 * ACCEL * maxf(rem, 0.0)))
	hoist.v = move_toward(hoist.v, want, ACCEL * dt)
	hoist.s += hoist.v * dt
	if hoist.s >= r.length:
		hoist.s = r.length
		hoist.v = 0.0
		hoist.node = r.nodes[r.nodes.size() - 1]
		return true
	return false


## Pendeln der Last: angeregt durch die Beschleunigung der Katze entlang der Fahrtrichtung; beim Heben und Senken stark gedämpft.
func _swing(hoist: Hoist, dt: float) -> void:
	var acc := (hoist.v - hoist.v_prev) / maxf(dt, 0.001)
	hoist.v_prev = hoist.v
	if not hoist.carried:
		hoist.theta = 0.0
		hoist.omega = 0.0
		return
	var damping := SWING_C
	if hoist.state == SETTLE:
		damping = SWING_C * 3.0
	elif hoist.state == LOWER_LOAD or hoist.state == LIFT_UP:
		damping = 8.0
	var alpha := -SWING_K * hoist.theta - damping * hoist.omega + acc * SWING_GAIN
	hoist.omega += alpha * dt
	hoist.theta = clampf(hoist.theta + hoist.omega * dt, -SWING_MAX, SWING_MAX)
	if hoist.state == LOWER_LOAD:
		hoist.theta = lerpf(hoist.theta, 0.0, minf(dt * 4.0, 1.0))


## Die gegriffene Kapsel ist frei: Dock meldet LEER (Trefferhöhe des Sockels), die Kapsel meldet sich als hängendes Prop an.
## false = nichts zu greifen (Quelle inzwischen zerbrochen) – dann ist schon auf Leerfahrt umgestellt.
func _take_capsule(hoist: Hoist) -> bool:
	var src := _tank(hoist.src)
	if src == null or src.broken or src.capsule == null or src.capsule.broken:
		_abort_empty(hoist)
		return false
	hoist.cap_yaw0 = _dock_yaw(src)
	hoist.yaw_grip = hoist.yaw
	hoist.cap = src.undock()
	hoist.cap.clip_at(_ceiling_world)   # ab jetzt fährt sie in die Decke (siehe Kopf)
	src.set_jaws(1.0)
	hoist.carried = true
	_sync_dock(src)
	_register_transit(hoist)
	return true


## Kapsel im Ziel verriegeln: umhängen ins Ziel-Dock (genau auf den Sockel), Trefferhöhe zurück, hängendes Prop ab.
func _lock_capsule(hoist: Hoist) -> void:
	_forget_transit(hoist)
	if hoist.cap == null:
		return
	var dst := _tank(hoist.dst)
	var src := _tank(hoist.src)
	if dst != null and not dst.broken and dst.capsule == null:
		dst.dock(hoist.cap)
		_sync_dock(dst)
		stats["done"] = int(stats["done"]) + 1
		if hoist.job_cross:
			stats["crossed"] = int(stats["crossed"]) + 1
		if hoist.job_hall:
			stats["hall"] = int(stats["hall"]) + 1
		if hoist.job_high:
			stats["high"] = int(stats["high"]) + 1
		stats["longest"] = maxf(float(stats["longest"]), hoist.job_len)
	elif src != null and not src.broken and src.capsule == null:
		src.dock(hoist.cap)
		_sync_dock(src)
	hoist.cap = null
	hoist.carried = false


## Nichts gegriffen (Quelle zerschossen o. Ä.): Klauen auf, einziehen, warten
func _abort_empty(hoist: Hoist) -> void:
	hoist.cap = null
	hoist.carried = false
	_forget_transit(hoist)
	_enter(hoist, RELEASE if hoist.grip > 0.0 else RAISE)


## Unterwegs getroffen (props meldet es über on_destroyed): Die Kapsel bricht, kippt in Fahrtrichtung und fällt; die Flasche
## lässt los und zieht sich ein. Die Stelle merkt sich die Etage (DEBRIS_META) – dort fährt keine Kapsel mehr tief durch.
func _drop_in_transit(hoist: Hoist) -> void:
	if hoist.cap == null or not hoist.carried:
		return
	_forget_transit(hoist)
	var d := _heading(hoist.route, hoist.s)
	var tip_global := global_transform.basis * Vector3(d.x, 0.0, d.y)
	var parent := hoist.cap.get_parent() as Node3D
	var tip := parent.global_transform.basis.inverse() * tip_global if parent != null else tip_global
	var at := _point(hoist.route, hoist.s)
	hoist.cap.shatter_falling(tip)
	_play(SFX_BREAK, Vector3(at.x, 1.4, at.y), -4.0, 0.9)
	var debris: PackedVector2Array = _floor.get_meta(DEBRIS_META) if _floor.has_meta(DEBRIS_META) else PackedVector2Array()
	debris.append(at + d * 0.8)
	_floor.set_meta(DEBRIS_META, debris)
	hoist.cap = null
	hoist.carried = false
	hoist.carry = null
	_enter(hoist, RELEASE)


## Die Kapsel gehört uns nicht mehr, ohne dass sie getroffen wurde – das Schwarze Loch reißt Möbel samt Knoten heraus
## (props._loosen: zerstört, aber ohne on_destroyed). Loslassen, leer zurück; den Knoten bewegt ab jetzt jemand anders.
func _lose_capsule(hoist: Hoist) -> void:
	_forget_transit(hoist)
	hoist.cap = null
	hoist.carried = false
	hoist.carry = null
	_enter(hoist, RELEASE)


## Laufende Fahrt gegen zerschossene Docks prüfen: Quelle weg, bevor die Kapsel frei ist -> leer zurück; Ziel weg -> nächstes freies
## Ziel im Netz (ganz hoch hin), sonst fällt die Kapsel (wie getroffen).
func _check_docks(hoist: Hoist) -> void:
	if hoist.state in [BEACON, TO_SOURCE, LOWER, GRIP, DETACH]:
		var src := _tank(hoist.src)
		if src == null or src.broken or src.capsule == null or src.capsule.broken:
			if src != null:
				src.show_state()
			_abort_empty(hoist)
		return
	if not hoist.carried:
		return
	var dst := _tank(hoist.dst)
	if dst != null and _usable(hoist.dst) and dst.capsule == null:
		return
	var here := _point(hoist.route, hoist.s)
	var best := -1
	for j: int in hoist.docks:
		if _free_target(j) and (best < 0 or here.distance_to(_dock_at[j]) < here.distance_to(_dock_at[best])):
			best = j
	if best < 0:
		hoist.hit = false
		_drop_in_transit(hoist)
		return
	hoist.dst = best
	# erst ganz hoch (LIFT_UP geht danach von selbst in CARRY über), dann zum neuen Ziel
	hoist.carry = _route_to(hoist, _dock_node[best], true, true)
	_note_job(hoist, hoist.carry)
	_enter(hoist, LIFT_UP)


func _tank(i: int) -> SpecimenTanks.Tank:
	if i < 0 or i >= _dock_tank.size():
		return null
	var tank: Variant = _dock_tank[i]
	if tank == null or not is_instance_valid(tank):
		return null
	return tank as SpecimenTanks.Tank


## Dock nutzbar: da, im Baum, nicht zerbrochen, nicht weggeschoben
func _usable(i: int) -> bool:
	var tank := _tank(i)
	if tank == null or not tank.is_inside_tree() or tank.broken or tank.top_level:
		return false
	var local := _to_floor(tank.global_position)
	return Vector2(local.x, local.z).distance_to(_dock_at[i]) < DISPLACED


## Ziel-Dock: nutzbar, leer, keine Trümmer in der Nähe
func _free_target(j: int) -> bool:
	if not _usable(j):
		return false
	if _tank(j).capsule != null:
		return false
	if _floor.has_meta(DEBRIS_META):
		for p: Vector2 in (_floor.get_meta(DEBRIS_META) as PackedVector2Array):
			if p.distance_to(_dock_at[j]) < DEBRIS_CLEAR + 0.6:
				return false
	return true


# ==============================================================================
#  KAPSEL AN DER KLAUE, PROPS
# ==============================================================================

func _cap_yaw(hoist: Hoist) -> float:
	return hoist.cap_yaw0 + angle_difference(hoist.yaw_grip, hoist.yaw)


func _pose_capsule(hoist: Hoist) -> void:
	var p := _point(hoist.route, hoist.s)
	var d := _heading(hoist.route, hoist.s)
	var yaw := _cap_yaw(hoist)
	if hoist.state == LOWER_LOAD:
		var k := clampf(hoist.t / hoist.dur, 0.0, 1.0)
		yaw = hoist.yaw_from + angle_difference(hoist.yaw_from, hoist.yaw_to) * k
	var axis := Vector3.UP.cross(Vector3(d.x, 0.0, d.y)).normalized()
	var basis := Basis(axis, hoist.theta) * Basis(Vector3.UP, yaw)
	var grip_p := Vector3(p.x, hoist.h - (HOOK_GRIP - SpecimenTanks.GRIP_Y), p.y)
	var xf := Transform3D(basis, grip_p - basis * Vector3(0.0, SpecimenTanks.GRIP_Y, 0.0))
	hoist.cap.global_transform = global_transform * xf
	if hoist.prop != null and _props != null and is_instance_valid(_props):
		var foot := hoist.cap.global_position
		var size: Vector2 = hoist.prop.rect.size
		hoist.prop.rect = Rect2(Vector2(foot.x, foot.z) - size / 2.0, size)
		# der obere Teil steckt in der Decke: getroffen wird nur, was darunter hängt
		hoist.prop.height = clampf(CEIL - (hoist.h - HOOK_GRIP), 0.2, SpecimenTanks.CAPSULE_TOP)
		_props.relocate(hoist.prop)


## Gierwinkel eines Docks im Etagenraum
func _dock_yaw(tank: SpecimenTanks.Tank) -> float:
	var b := (global_transform.affine_inverse() * tank.global_transform).basis
	return atan2(-b.x.z, b.x.x)


func _to_floor(world: Vector3) -> Vector3:
	return global_transform.affine_inverse() * world


func _hook_floor(hoist: Hoist) -> Vector3:
	var p := _point(hoist.route, hoist.s)
	return Vector3(p.x, hoist.h, p.y)


## Props der Docks einmal suchen (props.props_for läuft über alle Objekte – einmal je Zeigen der Etage) und Trefferhöhen setzen
func _bind_dock_props() -> void:
	if _props == null or not is_instance_valid(_props):
		return
	var pieces: Array = []
	for i in _dock_tank.size():
		var tank := _tank(i)
		if tank != null and tank.get_parent() != null:
			pieces.append(tank.get_parent())
	_dock_props = _props.props_for(pieces)
	for i in _dock_tank.size():
		var tank := _tank(i)
		if tank != null:
			_sync_dock(tank)


## Trefferhöhe des Dock-Props nach Belegung: besetzt die Kapsel, leer der Sockel (Schüsse gehen über ein leeres Dock hinweg,
## und es zählt nicht mehr als hohe Deckung). Kollision und Netzloch bleiben unberührt.
func _sync_dock(tank: SpecimenTanks.Tank) -> void:
	if not is_instance_valid(tank):
		return
	var prop = _dock_props.get(tank.get_parent())
	if prop == null or prop.destroyed or prop.toppled:
		return
	prop.height = SpecimenTanks.CAPSULE_TOP if tank.capsule != null else SpecimenTanks.DOCK_TOP


## Die hängende Kapsel als eigenes Prop: Festeinbau ohne Kollision (kippt nicht, keine Deckung), Glas-Lebenspunkte; wird sie
## zerstört, ruft props on_destroyed – hier nur eine Marke, gefallen wird im nächsten _process (nicht mitten in props).
func _register_transit(hoist: Hoist) -> void:
	if _props == null or not is_instance_valid(_props) or hoist.cap == null:
		return
	var size := Vector2.ONE * (2.0 * SpecimenTanks.CAPSULE_R)
	hoist.prop = _props.add_furniture(hoist.cap, size, SpecimenTanks.CAPSULE_TOP, null, RID(), 0, false, false, true)
	if hoist.prop != null:
		hoist.prop.health = TRANSIT_HEALTH
		hoist.prop.on_destroyed = _on_transit_destroyed.bind(hoist)


func _on_transit_destroyed(_buried: bool, hoist: Hoist) -> void:
	hoist.hit = true


func _forget_transit(hoist: Hoist) -> void:
	if hoist.prop != null and _props != null and is_instance_valid(_props):
		hoist.prop.on_destroyed = Callable()
		_props.remove_furniture([hoist.prop])
	hoist.prop = null


## Für Messskripte: die erste Flasche mit Last (Lage, Höhe, ob sie hoch über einem Querschlitz hängt), sonst Zustand und Lage aller
func debug_carry() -> Dictionary:
	for hoist in _hoists:
		if hoist.carried and hoist.cap != null and is_instance_valid(hoist.cap):
			var p := _point(hoist.route, hoist.s)
			var k := _segment(hoist.route, hoist.s)
			var e := -1
			if hoist.route.pts.size() >= 2:
				e = _edge_between(hoist.route.back if hoist.route.nodes[k] < 0 else hoist.route.nodes[k], hoist.route.nodes[k + 1])
			var high := hoist.h >= HOOK_HIGH - 0.05
			return {"carried": true, "hoist": hoist.index, "state": hoist.state, "high": high, "s": snappedf(hoist.s, 0.001),
				"h": snappedf(hoist.h, 0.001), "hall": high and hoist.state == CARRY and e >= 0 and _edge_kind[e] == KIND_CROSS,
				"at": p, "world": global_transform * Vector3(p.x, 2.6, p.y)}
	var states: Array = []
	for hoist in _hoists:
		states.append([hoist.state, snappedf(hoist.s, 0.001), snappedf(hoist.h, 0.001)])
	return {"carried": false, "hoists": states}


## Für Messskripte: die hängende Kapsel der ersten tragenden Flasche als getroffen melden (wie props.on_destroyed)
func debug_hit() -> bool:
	for hoist in _hoists:
		if hoist.carried and hoist.cap != null:
			hoist.hit = true
			return true
	return false


# ==============================================================================
#  DECKENRIG FREISCHNEIDEN (siehe Kopf)
# ==============================================================================

## Auf den Lichtknoten der Etage warten: Er entsteht bei jedem Zeigen neu (building_interiors._add_floor_lighting, NACH dem Detailpass)
## und ist beim Einhängen noch leer – deshalb aufgeschoben ans Ende des Bilds. Steht er schon (Detailpass neu gebaut, die Etage blieb
## gezeigt): ebenso. Die Verbindung stirbt mit diesem Knoten.
func _watch_rig() -> void:
	if _net.is_empty() or _floor == null:
		return
	if not _floor.child_entered_tree.is_connected(_on_floor_child):
		_floor.child_entered_tree.connect(_on_floor_child)
	for child in _floor.get_children():
		_on_floor_child(child)


func _on_floor_child(node: Node) -> void:
	if node is Node3D and String(node.name).begins_with(LIGHT_NODE):
		_cut_rig.call_deferred(node)


## Flächen über dem Netz, unter denen kein Rig hängen darf: je Kante das Rechteck der Strecke, gewachsen um RIG_GAP (deckt auch die
## Abschlüsse an offenen Enden, END_PAD, und die Lukenrahmen)
static func rig_areas(net: Dictionary) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var nodes: PackedVector2Array = net.get("nodes", PackedVector2Array())
	for e: Dictionary in net.get("edges", []):
		var a := int(e["a"])
		var b := int(e["b"])
		if a < 0 or b < 0 or a >= nodes.size() or b >= nodes.size():
			continue
		out.append(Rect2(nodes[a], Vector2.ZERO).expand(nodes[b]).grow(RIG_GAP))
	return out


## Rig unter dem Lichtknoten freischneiden (einmal je Lichtknoten, RIG_META): Schienen und Rohre bekommen Lücken über den Schlitzen
## (_cut_part), ein Ventilator, dessen Blätter in einen Schlitz reichen, und ein Lampenkörper über einem Schlitz verschwinden (die Lampe
## leuchtet weiter – die Decke ist ohnehin nicht gezeichnet). light ist untypisiert: aufgeschoben kann er schon freigegeben sein.
func _cut_rig(light: Variant) -> void:
	if not is_instance_valid(light) or not (light is Node3D) or _floor == null or not is_instance_valid(_floor):
		return
	var root := light as Node3D
	if not root.is_inside_tree() or root.has_meta(RIG_META):
		return
	root.set_meta(RIG_META, true)
	var areas := rig_areas(_net)
	if areas.is_empty():
		return
	var to_floor := _floor.global_transform.affine_inverse()
	var spinner: Script = load(SPINNER_PATH) as Script if ResourceLoader.exists(SPINNER_PATH) else null
	var lamps: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if spinner != null and node.get_script() == spinner and node is Node3D:
			# VENTILATOR (Nabe + vier Blätter, dreht sich): die Blattspitzen dürfen nicht in den Schlitz reichen
			var p := to_floor * (node as Node3D).global_position
			if p.y >= RIG_MIN_Y and (node as Node3D).visible:
				for r in areas:
					if r.grow(SLOT_HALF + LAMP_AIR + FAN_REACH - RIG_GAP).has_point(Vector2(p.x, p.z)):
						(node as Node3D).visible = false
						stats["rig_fans"] = int(stats["rig_fans"]) + 1
						break
			continue
		if node is MeshInstance3D:
			var res := _cut_part(node as MeshInstance3D, to_floor, areas)
			if res == 1:
				stats["rig_cut"] = int(stats["rig_cut"]) + 1
			elif res == -1:
				lamps.append(node as MeshInstance3D)
		for child in node.get_children():
			stack.append(child)
	# LAMPENKÖRPER: Stange, Schirm und Glas einer Lampe stehen auf derselben Stelle – ragt eines in den Schlitz, gehen alle
	var hide := PackedVector2Array()
	var spots := PackedVector2Array()
	for mi in lamps:
		var box := (to_floor * mi.global_transform) * mi.mesh.get_aabb()
		var flat := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		spots.append(flat.get_center())
		for r in areas:
			if r.grow(SLOT_HALF + LAMP_AIR - RIG_GAP).intersects(flat):
				hide.append(flat.get_center())
				break
	if hide.is_empty():
		return
	for i in lamps.size():
		for q in hide:
			if spots[i].distance_to(q) < 0.05:
				lamps[i].visible = false
				stats["rig_lamps"] = int(stats["rig_lamps"]) + 1
				break


## Ein Teil des Rigs: 0 = nicht betroffen, 1 = geschnitten (oder ganz weg), -1 = kurzes Teil unter der Decke (Lampenkörper, entscheidet
## _cut_rig). Schiene (BoxMesh) und Rohr (CylinderMesh) liegen achsparallel; aus der Länge [lo, hi] fallen die Lücken über den Schlitzen
## heraus, die Reststücke kommen als EIN neues ArrayMesh im Raum des Knotens zurück (SurfaceTool.append_from: Normalen und UV wie das
## Original). Am Rohr steigt an jeder Schnittkante ein Steigrohr bis RIG_TOP, oben eine Muffe.
func _cut_part(mi: MeshInstance3D, to_floor: Transform3D, areas: Array[Rect2]) -> int:
	if mi.mesh == null or not mi.visible:
		return 0
	var xf := to_floor * mi.global_transform
	var box := xf * mi.mesh.get_aabb()
	if box.position.y < RIG_MIN_Y or box.end.y > CEIL + 0.01:
		return 0
	var along_x := box.size.x >= box.size.z
	var long := box.size.x if along_x else box.size.z
	var thin := box.size.z if along_x else box.size.x
	if long < RIG_LONG:
		return -1
	var form := MeshLod.source(mi.mesh)   # LOD-Kopie einer Grundform (mesh_lod.gd) zählt als die Grundform
	if thin > RIG_THIN or not (form is BoxMesh or form is CylinderMesh):
		return 0
	var c := box.get_center()
	var across := c.z if along_x else c.x
	var lo := box.position.x if along_x else box.position.z
	var hi := box.end.x if along_x else box.end.z
	var gaps: Array[Vector2] = []
	for r in areas:
		var r_lo := r.position.y if along_x else r.position.x
		var r_hi := r.end.y if along_x else r.end.x
		if across + thin / 2.0 <= r_lo or across - thin / 2.0 >= r_hi:
			continue
		var g := Vector2(r.position.x, r.end.x) if along_x else Vector2(r.position.y, r.end.y)
		if g.y > lo and g.x < hi:
			gaps.append(g)
	if gaps.is_empty():
		return 0
	gaps.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var keep: Array[Vector2] = []
	var from := lo
	for g in gaps:
		if g.x - from >= RIG_STUB:
			keep.append(Vector2(from, g.x))
		from = maxf(from, g.y)
	if hi - from >= RIG_STUB:
		keep.append(Vector2(from, hi))
	if keep.is_empty():
		mi.visible = false
		return 1
	var pipe := form is CylinderMesh
	var to_local := xf.affine_inverse()
	var st := SurfaceTool.new()
	for k in keep:
		var length := k.y - k.x
		var at := _rig_point(along_x, (k.x + k.y) / 2.0, across, c.y)
		if not pipe:
			var size := Vector3(length, box.size.y, thin) if along_x else Vector3(thin, box.size.y, length)
			st.append_from(MeshFactory.box(size), 0, to_local * Transform3D(Basis.IDENTITY, at))
			continue
		var radius := thin / 2.0
		var lay := Basis(Vector3.BACK, PI / 2.0) if along_x else Basis(Vector3.RIGHT, PI / 2.0)
		st.append_from(MeshFactory.cylinder(radius, length), 0, to_local * Transform3D(lay, at))
		var rise := RIG_TOP - c.y
		if rise < 0.05:
			continue
		for side in 2:
			var end := k.x if side == 0 else k.y
			if absf(end - (lo if side == 0 else hi)) < 0.01:
				continue   # Rohrende an der Wand: bleibt, wie es war
			var t := end + radius if side == 0 else end - radius
			st.append_from(MeshFactory.cylinder(radius, rise), 0,
				to_local * Transform3D(Basis.IDENTITY, _rig_point(along_x, t, across, c.y + rise / 2.0)))
			st.append_from(MeshFactory.cylinder(radius * RIG_COLLAR, 0.04), 0,
				to_local * Transform3D(Basis.IDENTITY, _rig_point(along_x, t, across, RIG_TOP - 0.02)))
	mi.mesh = st.commit()
	return 1


static func _rig_point(along_x: bool, t: float, across: float, y: float) -> Vector3:
	return Vector3(t, y, across) if along_x else Vector3(across, y, t)


# ==============================================================================
#  STROM (siehe Kopf)
# ==============================================================================

## power_grid.gd zur Laufzeit holen (nur wenn es die Datei und ihre Fassade gibt), auf power_changed hören und einmal nachsehen.
## Ohne Netz-Knoten (noch keine Stadt, Testszene) bleibt die Bahn an; ohne Signal sieht sie alle POWER_POLL Sekunden selbst nach.
func _bind_power() -> void:
	if not ResourceLoader.exists(POWER_PATH):
		return
	var script := load(POWER_PATH) as Script
	if script == null or not _has_static(script, "has_power_at"):
		return
	_grid = script
	var linked := false
	if _has_static(script, "instance"):
		var grid: Variant = script.call("instance")
		if grid is Object and is_instance_valid(grid) and (grid as Object).has_signal("power_changed"):
			(grid as Object).connect("power_changed", _on_power_changed)
			linked = true
	if not linked:
		_poll = POWER_POLL
	_on_power_changed()


static func _has_static(script: Script, method: String) -> bool:
	for entry: Dictionary in script.get_script_method_list():
		if String(entry.get("name", "")) == method:
			return true
	return false


## Strom an der Etage nachsehen; bei einem Wechsel die eigenen Leuchten mitschalten (powered). Die Unterflaschen entstehen erst mit
## dem Detailpass – war der Strom da schon weg, hat PowerGrid sie beim Abschalten nicht gesehen.
func _on_power_changed(_entries: Array = []) -> void:
	if _grid == null or _floor == null or not is_instance_valid(_floor):
		return
	var on := bool(_grid.call("has_power_at", _floor.global_position))
	if on != _unpowered:
		return   # unverändert
	_unpowered = not on
	var value := 1.0 if on else 0.0
	for hoist in _hoists:
		for mesh in hoist.meshes:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter(&"powered", value)


# ==============================================================================
#  DAMPF, TÖNE, WÜRFEL, ABBRUCH
# ==============================================================================

## Etwas Dampf aus dem Sockelring, wenn die Kapsel sich löst: drei Ringe, die aufsteigen, aufgehen und verblassen
func _puff(hoist: Hoist, tank: SpecimenTanks.Tank) -> void:
	if _steam_mat == null:
		_steam_mat = StandardMaterial3D.new()
		_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_steam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_steam_mat.albedo_color = Color(0.8, 0.85, 0.87, 0.16)   # Sichtprüfung 2026-10-13: mit 0,32 ein weißer Reifen
	var at := _to_floor(tank.global_position)
	for k in 3:
		var ring := MeshFactory.instance(_steam_mesh(), _steam_mat, at + Vector3(0.0, SpecimenTanks.BASE_HEIGHT + 0.03, 0.0), false)
		ring.name = "Steam"
		ring.rotation.y = float(k) * 1.1
		ring.transparency = 1.0
		if is_instance_valid(hoist.body):
			ring.layers = hoist.body.layers
		add_child(ring)
		_puffs.append([ring, -0.18 * float(k), 0.16 + 0.05 * float(k)])


static func _steam_mesh() -> Mesh:
	if _mesh_cache.has("steam"):
		return _mesh_cache["steam"]
	var mesh := SpecimenTanks._tor(0.44, 0.53, 24, 6)
	_mesh_cache["steam"] = mesh
	return mesh


func _step_puffs(dt: float) -> void:
	for i in range(_puffs.size() - 1, -1, -1):
		var entry: Array = _puffs[i]
		var ring: MeshInstance3D = entry[0]
		var age: float = entry[1] + dt
		entry[1] = age
		if not is_instance_valid(ring):
			_puffs.remove_at(i)
			continue
		if age < 0.0:
			continue
		var k := age / 1.4
		if k >= 1.0:
			ring.queue_free()
			_puffs.remove_at(i)
			continue
		ring.position.y += float(entry[2]) * dt
		var grow := 1.0 + 0.7 * k
		ring.scale = Vector3(grow, 1.0 + 1.2 * k, grow)
		ring.transparency = 0.45 + 0.55 * k


## STUMM (Nutzer 2026-10-13: „brauche keine Servo-Geräusche“): Die Hängebahn arbeitet lautlos – Hubwerk, Klonk, Zischen,
## Fahrt und auch der Glasbruch einer getroffenen Kapsel (wie alle Möbel, die stumm umfallen). Die Aufrufe bleiben stehen, damit
## ein Ton später an EINER Stelle wieder einzuschalten wäre.
const SOUNDS := false


func _play(path: String, at: Vector3, volume_db: float, pitch: float) -> void:
	if not SOUNDS:
		return
	if _sfx != null and is_instance_valid(_sfx):
		_sfx.play_file_at(path, global_transform * at, 0.05, volume_db, pitch)


## Fester Wurf 0..1 aus der Lage der Etage und einer Nummer (kein rng – der Würfel der Etage bleibt unberührt)
func _rand(n: int) -> float:
	return fposmod(sin(_seed.x * 12.9898 + _seed.y * 78.233 + float(n) * 37.719 + SALT) * 43758.5453, 1.0)


## Etage wird verlassen und der Detailpass freigegeben (oder das Haus stürzt ein): Eine Kapsel unterwegs dockt sofort ein – im
## Ziel, sonst in ihrer Quelle, sonst bricht sie dort, wo sie hängt. Nichts bleibt in der Luft, kein Prop bleibt angemeldet.
func _exit_tree() -> void:
	for hoist in _hoists:
		_forget_transit(hoist)
		var dst := _tank(hoist.dst)
		var src := _tank(hoist.src)
		var cap := hoist.cap
		if cap != null and is_instance_valid(cap) and hoist.carried and not cap.broken and cap.is_inside_tree():
			if dst != null and dst.is_inside_tree() and not dst.broken and dst.capsule == null:
				dst.dock(cap)
				_sync_dock(dst)
			elif src != null and src.is_inside_tree() and not src.broken and src.capsule == null:
				src.dock(cap)
				_sync_dock(src)
			else:
				cap.shatter_here()
		elif src != null and src.is_inside_tree() and src.capsule != null and not src.broken:
			src.set_jaws(0.0)   # mitten im Lösen abgebrochen: wieder verriegeln
		hoist.cap = null
		hoist.carried = false
