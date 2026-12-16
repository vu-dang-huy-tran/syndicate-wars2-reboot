extends Control
## target_info.gd – Zielanzeige: Fährt die Maus über eine Person, ein Auto oder ein OBJEKT (Laterne,
## Mülltonne, Automat, Baum ...), erscheint ein Rahmen aus Ecken um
## das Ziel und daneben ein Info-Kasten (Hex-Kennung, Rolle/Modell, Lebens- bzw. Panzerungsbalken, Bewaffnung, Status).
## Objekte sind die dritte Zielsorte: Sie werden NICHT gescannt (ihre Tafel steht sofort, siehe _prop_info),
## zeigen Zustand, Brennbarkeit und „brennt“, und ihr Klick bleibt ein Marschbefehl – geschossen wird auf
## sie mit der rechten Taste wie auf alles andere.
## Beim ersten Überfahren wird ein fremdes Ziel gescannt (eigene Agenten und die Polizei nicht): der Rahmen fährt heran, ein Scanring gleitet an der Figur bzw. am
## Auto auf und ab, eine Scanlinie wischt über das Ziel, und die Werte entschlüsseln sich nacheinander. Gescannte
## Ziele werden danach sofort angezeigt.
## Der Mauszeiger sagt, was ein Klick tut: über einem freien Wagen wird er zum Einsteigen-Zeiger (Pfeil in
## eine Tür), über einem beschießbaren Ziel zum Fadenkreuz. Das Fadenkreuz erscheint nur über angreifbaren Zielen (Passanten, Polizei, Autos), die ein ausgewählter Agent mit
## gezogener Waffe treffen kann: in Reichweite und mit freiem Schussfeld. Eigene Agenten werden grün eingerahmt, Tote grau. Hinter Gebäuden wird nichts angezeigt –
## außer im Röntgen-Modus.
## PERSUADERTRON: Trägt ein Ausgewählter einen, wird der Zeiger über jeder bekehrbaren Person zum eisblauen
## Bekehren-Zeiger (Ring mit Funken um einen Kern) – egal ob das Gerät gezogen ist, denn der Rechtsklick zieht
## es selbst und schickt den Agenten hin (persuade_orders.gd). Wer sich nicht bekehren lässt (Polizei & Co.
## ohne Persuadertron 2, Gefolgschaft voll), bekommt denselben Zeiger matt. Die Tafel sagt dazu, was passiert.
## Gefolgsleute gelten als bekannt (kein Scan) und sind kein Ziel mehr: Auf die eigenen Leute zielt niemand.
## HQ-RADAR (Plan H3): Über dem Radar einer Zentrale steht seine eigene Tafel („POLICE HQ RADAR“, ONLINE / HACKING n % /
## HACKED / DESTROYED, Lebensbalken, „explosives only“, „Right-click / HACK“) und der HACK-Zeiger (matt: HACK_NO). Zeiger
## und Klick fragen dieselbe Abfrage hack_orders.radar_under – sie sagen also nie Verschiedenes.
## MÖBEL der Etagen (props.gd, kind "furniture") sind KEIN Mausziel mehr (Nutzer 2026-10-12: „ich brauch kein Mouseover für alle
## Möbel“) – nur noch die Straßenobjekte. Ein Möbelstück verdeckt dabei auch nichts: Der Koffer auf dem Tisch bleibt anklickbar.
## MISSIONSGEGENSTÄNDE (cargo.gd, Nutzer 2026-10-12): Ein liegender Koffer zeigt unten rechts dieselbe Fundstück-Tafel wie eine Waffe,
## nur mit gezeichnetem Koffer-Sinnbild, „MISSION ITEM“ und „CLICK: PICK UP“; die Tafel eines Agenten sagt, was er trägt („Carrying“).
## TRAGPFEILER (Nutzer 2026-10-20: „pfeiler haben auch ein mouseover“): Über einem Kellerpfeiler eines gezeigten B1 steht eine eigene
## Tafel wie beim Radar – Zustand, Lebenspunkte, Balken und WOHIN DAS HAUS FÄLLT (Pfeil in der Tafel und am Pfeiler). Siehe
## PILLAR_ARROW_Y.

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const Names = preload("res://scripts/data/names.gd")
const BuildingInteriors = preload("res://scripts/world/building_interiors.gd")
const Weapons = preload("res://scripts/data/weapons.gd")
const TrafficScript = preload("res://scripts/vehicles/traffic.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const TextureLoader = preload("res://scripts/util/texture_loader.gd")
const Props = preload("res://scripts/combat/props.gd")   # KINDS: Lebenspunkte und Brennbarkeit je Sorte
## SPIELERFRAKTION (PlayerFaction.current): Die eigenen Agenten tragen den Namen ihrer Seite, die fremden Agenten heißen je nach
## Seite „Rival Syndicate“ (der Spieler ist EuroCorp) oder „EuroCorp“, und die Verbündeten der Kirche/Unguided gelten wie
## Gefolgsleute als bekannt und befreundet (player_ally).
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const HqRadar = preload("res://scripts/world/hq_radar.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
## Stromnetz: Zustand, Kennung und Arbeitsstand der Kästen (power_repair.gd lädt power_grid.gd selbst zur Laufzeit)
const PowerRepair = preload("res://scripts/world/power_repair.gd")
## Pausen (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause“): Zustandszeile „lunch break · back in 0:45“
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
const Terrain = preload("res://scripts/world/terrain.gd")   # Kellereingänge: liegt eine Tür unter dem Gelände (EXIT unten)?
const PillarKit = preload("res://scripts/world/underground/pillar_kit.gd")   # Tragpfeiler: Maße, Lebenspunkte, Zustände

const PICK_RADIUS := 1.1           # so nah (Meter) muss der Mausstrahl an einer Figur vorbeigehen
## So weit sucht die Maus nach einem OBJEKT. Die Suche läuft über das 8-m-Raster von props.gd, und zwar
## über das ganze Rechteck zwischen Anfang und Ende des Strahls – bei 200 m wären das bis zu 25x25
## Rasterzellen, je Bild und nur, damit die Maus über dem Gehweg steht. 90 m deckt die fernste Bildecke
## beim Standardzoom (Kameraabstand 45 m) ab und hält die Suche bei rund 6x6 Zellen; meistens endet sie
## ohnehin viel früher, weil _prop_under nur bis zum Boden- oder Wandtreffer sucht.
const PROP_PICK_RANGE := 90.0
const PANEL_WIDTH := 200.0
const LINE_HEIGHT := 16.0
const FONT_SIZE := 13
const COL_HOSTILE := Color(1.0, 0.25, 0.25)
const COL_FRIEND := Color(0.3, 1.0, 0.5)
const COL_VEHICLE := Color(1.0, 0.6, 0.15)
## Objekte: kühles Blaugrau. Kein Rot (das gehört den Gegnern), kein Orange (das sind die Autos) – Sachen
## sind niemandes Fraktion.
const COL_OBJECT := Color(0.6, 0.75, 0.9)
const COL_FLAMMABLE := Color(1.0, 0.65, 0.25)   # „brennbar“ sticht heraus, das ist die Spielinformation
const COL_DEAD := Color(0.55, 0.55, 0.6)
const COL_PANEL := Color(0.03, 0.02, 0.08, 0.82)
const COL_TEXT := Color(0.85, 0.9, 1.0)
const COL_LABEL := Color(0.55, 0.6, 0.8)
const COL_SCAN := Color(0.35, 0.95, 1.0)
## Scan an Autos: feine Linie in Wagenform statt eines gestreckten Rings (siehe _build_car_scan_fx)
const CAR_SCAN_MARGIN := 0.18     # so weit liegt die Linie außerhalb der Karosserie
const CAR_SCAN_LINE := 0.03       # halbe Linienbreite: 6 cm, auf jedem Wagen gleich
const CAR_SCAN_PLANE_ALPHA := 0.05
const COL_IN_RANGE := Color(0.4, 1.0, 0.55)
const COL_OUT_OF_RANGE := Color(1.0, 0.6, 0.2)
## Eisblau der Bekehrung – dieselbe Farbe wie der Persuadertron (weapon_stats.gd) und die Verwandlung
## (conversion_fx.gd). Kein Grün: Das gehört den eigenen Agenten, und bekehrt ist die Person erst danach.
const COL_PERSUADE := Color(0.55, 0.85, 1.0)
const COL_CLONE := Color(0.4, 1.0, 0.75)   # Clone Shield: mintgrün wie sein Scan-Laser (clone_orders.SCAN_COLOR)
const COL_OWNER := Color(1.0, 0.36, 0.3)    # Eigentümer eines Hauses (eigenes HQ: muss weg, bevor man es nimmt)
const COL_ACCESS := Color(1.0, 0.82, 0.3)   # Zutritt zu Gebäuden: Gold wie ein Schlüssel (Zeile "Access" und Rahmen um die Häuser)
const COL_DISSOLVE := Color(0.35, 0.85, 1.0)   # Molecular Dissolver: elektrisches Cyan wie seine Schneide
const COL_HACK := Color(1.0, 0.5, 0.12)        # Radar hacken: Hack-Orange wie der Laser (hack_orders.HACK_COLOR)
const SCAN_TIME := 1.6            # so lange dauert der erste Scan eines Ziels
const SPIDER_BAR_WIDTH := 90.0     # Lebensbalken über der Miliz-Spinne: Mindestbreite (Pixel) ...
const SPIDER_BAR_HEIGHT := 6.0     # ... Höhe ...
const SPIDER_BAR_LIFT := 16.0      # ... und so weit über dem Bildrechteck des Rumpfs
const AUTO_HOLD := 1.6            # so lange bleibt die Anzeige nach einem automatischen Nahscan stehen
const LOCK_TIME := 0.3            # Rahmen fährt so lange von außen heran
## Sinnbild einer liegenden Waffe unten rechts: groß genug, um es im Vorbeifahren zu lesen, und über
## den Sichtmodus-Knöpfen, damit es nichts verdeckt.
const DROP_ICON_SCALE := 4
const DROP_PANEL_MARGIN := Vector2(14.0, 78.0)   # Abstand von der rechten unteren Ecke
const COL_DROP_PANEL := Color(0.03, 0.06, 0.08, 0.88)
const COL_DROP_EDGE := Color(0.55, 1.0, 0.85)
## Missionsgegenstand (cargo.gd): dasselbe Mint wie die Fundstück-Tafel und der Aufheben-Zeiger – liegend, in der Hand (Zeile
## „Carrying“) und im Kärtchen der Agentenkachel (agent_panel.gd) ist er immer dieselbe Farbe.
const COL_CARGO := COL_DROP_EDGE
## So oft sucht _prop_under hinter einem Möbelstück weiter, bevor es aufgibt (Möbel sind kein Mausziel, verdecken aber auch nichts).
const FURNITURE_SKIPS := 3
## DURCHSICHTIGE RÄUME (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 2, 2026-10-19) – siehe _visible:
const SEE_THROUGH_SKIPS := 3      # so viele Körper im selben Raum (Tunnelwand, Decke, Brückenbrüstung) überspringt ein Sichtstrahl
const SEE_ROOM_PAD := 0.8         # Untergrund-Raum seitlich so viel größer (Wände und Hülle stehen außerhalb des Grundrisses)
const SEE_ROOM_PAD_Y := 0.3       # ... oben und unten nur so viel: Über der Bodenhöhe beginnt die Stadt, die weiter verdeckt
const BRIDGE_SEE_PAD := 0.3       # Brückenkasten so viel größer (Brüstung, Kragen am Haus)
const BRIDGE_SEE_UP := 2.2        # ... und nach oben verlängert: Die Brust einer Figur auf dem Deck liegt sicher darin
const BRIDGE_BOX_REFRESH := 2.0   # Sekunden, bis passages.bridge_boxes neu gelesen wird (Einsturz)
const LIFT_CURSOR_PIXELS := 32.0  # so nah am Aufzug (Bildschirmpixel) zeigt die Maus das Fahrstuhl-Sinnbild
## KELLEREINGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, Etappe 3, 2026-10-19): Über der Tür eines benutzbaren
## Kiosks (passages.usable_entrances) zeigt die Maus eine Treppe mit Pfeil und an der Tür, was der Klick tut („ENTER B1“,
## „ENTER TUNNEL“, „EXIT TO STREET“). Getestet wird wie beim Klick (main.gd -> passages.handle_click): Wo schneidet der
## Mausstrahl die Höhe der Tür, und liegt das höchstens Config.ENTRANCE_CLICK_RADIUS waagerecht von ihr? Das gilt oben auf dem
## Gehweg wie unten im Keller. Die Türliste kommt nur alle ENTRANCE_REFRESH Sekunden neu (Auswahl gewechselt, Kiosk tot) – je
## Bild bleibt ein Strahl-Ebenen-Schnitt je Tür, ein paar Dutzend Multiplikationen.
const ENTRANCE_REFRESH := 0.25
const ENTRANCE_UNDER := 1.5       # liegt eine Tür so weit (m) unter dem Gelände, ist sie der Ausgang unten (EXIT TO STREET)
const ENTRANCE_DOOR_H := 2.2      # Höhe der Klammern um die Tür (m)
const COL_ENTRANCE := Color(0.45, 1.0, 0.6)   # das Grün der Kellerkacheln im Stockwerkswähler (floor_picker.COL_BASEMENT)
const HINT_ENTER := "ENTER UNDERGROUND"   # Rückfall, wenn passages keinen eigenen Text liefert (entrance_hint)
const HINT_EXIT := "EXIT TO STREET"
## TRAGPFEILER UNTER DER MAUS (Nutzer 2026-10-20: „pfeiler haben auch ein mouseover“): eigene Tafel wie das Radar – „LOAD-BEARING
## PILLAR“, Zustand, Lebenspunkte (jede Waffe zehrt an ihm), Lebensbalken, was ihn noch bricht, und WOHIN DAS HAUS FÄLLT: „HOUSE FALLS / THIS
## WAY“ mit einem kleinen Pfeil in der Tafel und einem gestrichelten Lauflicht-Pfeil auf dem Bildschirm vom Pfeiler über die Fassade
## seiner Seite hinaus – dieselbe Seite (Entry.pillars[i]["side"]), die destruction._pillar_blast an topple_building gibt. Kein Text
## in der Welt. Gefunden wird der Pfeiler mit EINEM Strahl je Bild und nur, solange irgendwo ein Keller gezeigt wird (_cellar_rids):
## kein Lauf über alle Pfeiler, kein pillars_near (das plant Pfeiler fremder Häuser und lässt zerstörte aus).
const PILLAR_ARROW_Y := 1.2        # Höhe des Fallpfeils über dem Kellerboden (m) – an beiden Enden gleich, dann zeigt er auf dem
                                   # Bildschirm genau in die Richtung der Weltachse
const PILLAR_ARROW_PAST := 3.0     # so weit (m) reicht er über die Fassade der Fallseite hinaus: Dort schlägt das Haus auf
const PILLAR_ARROW_MIN := 48.0     # Mindestlänge auf dem Bildschirm (px) – weit herausgezoomt bliebe sonst ein Strich
const COL_PILLAR := Color(1.0, 0.72, 0.2)         # Bernstein der Warnstreifen und der LED eines heilen Pfeilers (pillar_kit)
const COL_PILLAR_HURT := Color(1.0, 0.45, 0.15)   # beschädigt: Die LED am Pfeiler ist rot, die Tafel brennt orange
const COL_FALL := Color(1.0, 0.36, 0.22)          # Fallrichtung: Warnrot – hier liegt gleich ein Haus
## Klick-Rückmeldung: Der Zeiger wächst kurz und wird heller, dann fällt er in den Ruhezustand zurück.
## Alle Zeiger benutzen dieselbe Bewegung – eine Stelle zum Ändern, überall dasselbe Gefühl. Die Bilder
## entstehen EINMAL beim Aufbau (CURSOR_FRAMES je Zeiger); zur Laufzeit wird nur durchgeschaltet.
const CURSOR_FRAMES := 6          # Einzelbilder je Zeiger; das erste UND das letzte sind der Ruhezustand
const CURSOR_ANIM_TIME := 0.22    # so lange dauert das Aufblitzen
## Gedrückt statt größer: Ein wachsender Zeiger liefe am Rand der 32 Pixel an und schnitte ab – das
## Fadenkreuz reicht schon im Ruhezustand fast bis an die Kante. Das Zusammenziehen liest sich ohnehin
## mehr nach „gedrückt“, und der Helligkeitsschlag macht die Rückmeldung deutlich genug.
const CURSOR_PRESS := 0.24        # so weit zieht sich der Zeiger auf dem Höhepunkt zusammen
const CURSOR_FLASH := 0.7         # ... und so weit rückt seine Farbe Richtung Weiß
const CURSOR_HOTSPOT := Vector2(16, 16)
## Krümmung der Flugbahn im Wurf-Zeiger (_throw_shape): Scheitel (8, 6), Landung im Angelpunkt (16, 16) -> 10 / 8²
const THROW_ARC_K := 10.0 / 64.0
const FLASH_TIME := 0.35
const SCAN_GLYPHS := "#%&@$*+=?01<>/XZ"
## Geräte, die nichts treffen: Mit ihnen gibt es kein helles Fadenkreuz. Der Persuadertron gehört seit
## 2026-09-25 dazu – er schießt nicht mehr, er schickt den Agenten hin (eigener Zeiger, siehe _persuade_state).
## Der Clone Shield ebenso: seit 2026-09-26 ein Scanner im Nahkontakt (clone_orders.gd, eigener Zeiger _clone_state).
## Der Molecular Dissolver auch: Nahkampf über einen Laufauftrag (dissolve_orders.gd, Zeiger _dissolve_state).
const NO_ATTACK_KINDS := ["heal", "disguise", "persuade", "dissolve"]

## Was der Mauszeiger gerade anzeigt: nichts, Fadenkreuz, einsteigen, aussteigen, bekehren.
## STAIRS_DOWN/STAIRS_UP: Kellereingang (Kiosk an der Straße hinunter, EXIT-Tür unten hinauf) – hinten angehängt, damit sich
## keine bestehende Nummer verschiebt.
enum Cursor { NONE, WALK, AIM, AIM_IDLE, BOARD, EXIT, LIFT, PICKUP, PERSUADE, PERSUADE_NO, CLONE, CLONE_NO, DISSOLVE, HACK,
	HACK_NO, GRAB, THROW, POWER_OFF, POWER_FIX, STAIRS_DOWN, STAIRS_UP }

## Grundfarbe je Zeiger. Grün bringt die Agenten ins Auto, Bernstein wieder heraus, Rot ist der
## Angriffsmodus (matt = kein Treffer möglich), Blau der Aufzug, Weiß der Marschbefehl.
const CURSOR_COLORS := {
	Cursor.WALK: Color(0.85, 0.94, 1.0),
	Cursor.AIM: Color(1.0, 0.22, 0.2),
	Cursor.AIM_IDLE: Color(0.62, 0.30, 0.30),
	Cursor.BOARD: Color(0.35, 1.0, 0.5),
	Cursor.EXIT: Color(1.0, 0.72, 0.25),
	Cursor.LIFT: Color(0.45, 0.9, 1.0),
	Cursor.PICKUP: Color(0.55, 1.0, 0.85),
	Cursor.PERSUADE: COL_PERSUADE,
	Cursor.PERSUADE_NO: Color(0.36, 0.44, 0.56),   # matt: Der Persuadertron greift hier nicht
	Cursor.CLONE: COL_CLONE,
	Cursor.CLONE_NO: Color(0.34, 0.5, 0.46),       # matt: keine Ladung mehr
	Cursor.DISSOLVE: COL_DISSOLVE,
	Cursor.HACK: COL_HACK,
	Cursor.HACK_NO: Color(0.5, 0.38, 0.3),          # matt: Radar aus, verbündet oder nur sprengbar
	# LEICHEN (corpse_haul.gd): knochenfarben – weder das Mint des Aufhebens noch das Bernstein des Aussteigens. Ohne Eintrag
	# hier gäbe es keine Bilder (_build_cursors) und über einer Leiche stünde der Systempfeil.
	Cursor.GRAB: Color(0.93, 0.85, 0.68),
	Cursor.THROW: Color(1.0, 0.8, 0.55),
	# STROM (power_orders.gd, Nutzer 2026-10-13): Blitz – Bernstein = abschalten, Grün = reparieren (wie Ring und Banner)
	Cursor.POWER_OFF: Color(1.0, 0.62, 0.15),
	Cursor.POWER_FIX: Color(0.35, 0.95, 0.55),
	# KELLEREINGANG: dasselbe Grün in beide Richtungen – der Pfeil sagt hinunter oder hinauf
	Cursor.STAIRS_DOWN: COL_ENTRANCE,
	Cursor.STAIRS_UP: COL_ENTRANCE,
}

## Beruf der Techniker (Meta "trade" der Leute von power_repair, agent.clone_trade im Klon) – dasselbe Wort wie power_orders.TRADE_TECHNICIAN
const TRADE_TECHNICIAN := "technician"
const ROLE_NAMES := {
	Config.ROLE_CIVILIAN: ["Civilian", "Civilian"],
	Config.ROLE_DOCTOR: ["Scientist", "Scientist"],
	Config.ROLE_PUNK: ["Unguided", "Unguided"],
	Config.ROLE_POLICE: ["Police Officer", "Police Officer"],
	Config.ROLE_SOLDIER: ["Militia Operative", "Militia Operative"],
	Config.ROLE_ZEALOT: ["Zealot", "Zealot"],
	Config.ROLE_PRIEST: ["High Priest", "High Priestess"],
	Config.ROLE_RIVAL_AGENT: ["Syndicate Agent", "Syndicate Agent"],
	Config.ROLE_HOSTESS: ["Hostess", "Hostess"],
}
const FACTIONS := {
	Config.ROLE_CIVILIAN: "Civilians",
	Config.ROLE_DOCTOR: "Research",
	Config.ROLE_PUNK: "Unguided",
	Config.ROLE_POLICE: "Police",
	Config.ROLE_SOLDIER: "Militia",
	Config.ROLE_ZEALOT: "Church of the New Epoch",
	Config.ROLE_PRIEST: "Church of the New Epoch",
	Config.ROLE_RIVAL_AGENT: "EuroCorp",   # nur noch Rückfall – die Zeile richtet sich nach der Spielerfraktion (_faction_label)
	Config.ROLE_HOSTESS: "Pleasure District",
}
## Name der EIGENEN Seite auf der Tafel der Agenten (Schreibweise der Tafel, nicht die Großbuchstaben des Menüs)
const PLAYER_FACTION_NAMES := {"eurocorp": "EuroCorp", "church": "Church of the New Epoch", "unguided": "Unguided"}
## Klarnamen der Objektsorten (props.gd: KINDS und die Gruppen, über die sich der Stadtbau dort anmeldet).
## Steht eine Sorte nicht drin, heißt sie schlicht „Objekt“ – eine neue Sorte im Stadtbau darf die
## Zielanzeige nicht stolpern lassen, sie soll nur weniger verraten.
const KIND_NAMES := {
	"crate": "Crate", "bin": "Trash Bin", "bag": "Trash Bag", "bollard": "Bollard",
	"lamp": "Streetlight", "tree": "Tree", "ad_column": "Ad Column", "vending": "Vending Machine",
	"holo": "Holo Projector", "holo_dancer": "Hologram", "sky_ad": "Sky Ad", "furniture": "Furnishings",
	"bench": "Bench", "holo_column": "Holo Column", "tank": "Tank", "generator": "Generator",
	"container": "Container", "mast_lamp": "Mast Light", "stele": "Stele", "barrel": "Barrel",
	"fuel_tank": "Fuel Tank", "crate_big": "Large Crate", "brazier": "Brazier",
	"banner_mast": "Flagpole", "transformer": "Transformer", "barrier": "Barrier",
	"gate_post": "Gate Post", "bollard_post": "Bollard Post", "floodlight": "Floodlight",
	"pedestal": "Pedestal", "lantern": "Lantern", "park_bench": "Park Bench", "park_lamp": "Park Lamp",
	"roof_unit": "Roof Unit", "roof_dish": "Satellite Dish", "roof_tank": "Roof Tank",
	"swo_fence": "Fence", "swo_barrier": "Barrier", "swo_post": "Post", "swo_lamp": "Lamp Post",
	"swo_box": "Housing", "swo_marker": "Markers", "swo_crate": "Crate", "swo_crate_wood": "Wooden Crate",
	"swo_scrap": "Scrap",
	"power_box": "Power Box", "power_grid": "Power Distributor",   # Stromnetz (power_grid.gd), eigene Tafel: _power_info
}
const CAR_MODELS := {
	"sedan": "Sedan", "coupe": "Coupe", "taxi": "Taxi", "bike": "Hoverbike", "truck": "Delivery Van",
	"police": "Police Car", "van": "Police Van", "ambulance": "Ambulance", "fire": "Fire Engine",
	"garbage": "Garbage Truck", "skycar": "Flying Car", "skycab": "Flying Taxi",
}

var _camera: Camera3D
var _screen_scale := 1.0
var _squad
var _crowd
var _traffic
var _combat
var _vision
var notoriety      # notoriety.gd (optional): Aufmerksamkeit der Agenten
var npc_combat     # npc_combat.gd (optional): wen ein Bewaffneter gerade angreift
var _target = null           # Figur (Node3D), Auto (Traffic.Car) oder Objekt (Props.Prop)
## KELLER (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Kollisionskörper der Häuser, die gerade einen
## Keller zeigen (building_interiors.underground_spaces). Über der Grube sind Kellerdecke (Unterkante - 0,2 .. Unterkante),
## B1-Platte und Kellerwände nur noch Kollision – zu sehen ist der Keller. Ohne Ausnahme hielte die Decke jeden Sichtstrahl
## der Maus auf (_visible), und keine Figur im Keller wäre anzuwählen, anzugreifen oder bekäme einen Kampfkasten. Neu
## gesammelt bei underground_changed (der Takt meldet jede Änderung der gezeigten Untergrund-Räume), nicht je Bild.
var _cellar_rids: Array[RID] = []
var _cellar_hooked := false
## TUNNEL UND BRÜCKEN (Etappe 2): Räume, in denen ein Sichtstrahl Körper überspringt, wenn auch das Ziel darin steht (_visible).
## _see_rooms: gezeigte Untergrund-Räume (Keller, Tunnel) als gedrehte Kästen {"c", "h", "cos", "sin"}, gesammelt mit den
## Keller-Körpern bei underground_changed. _bridge_boxes: Kästen aller Brücken (passages.bridge_boxes), alle
## BRIDGE_BOX_REFRESH Sekunden neu gelesen. passages reicht main.gd nach (darf fehlen: dann keine Brücken).
var passages = null
var _see_rooms: Array[Dictionary] = []
var _bridge_boxes: Array[AABB] = []
var _bridge_min_y := INF          # tiefste Unterkante aller Brückenkästen: Ziele darunter (Straße) sparen sich den Test
var _bridge_clock := 0.0
## KELLEREINGÄNGE (siehe ENTRANCE_REFRESH): Türpunkte aus passages.usable_entrances(), dazu je Tür, ob sie unten liegt (Ausgang
## hinauf), und der Text an der Tür – drei gleich lange Listen, als Ganzes ersetzt. _entrance: Index der Tür unter der Maus, -1 = keine.
var _entrance_spots: Array[Vector3] = []
var _entrance_up: Array[bool] = []
var _entrance_hints: Array[String] = []
var _entrance_clock := 0.0
var _entrance := -1
var _cursor: int = Cursor.NONE   # welcher Mauszeiger gerade gesetzt ist
var _cursor_frames := {}         # Cursor -> Array[Image], Bild 0 = Ruhezustand (Image statt ImageTexture: siehe _stamp)
var _cursor_anim := 0.0          # Restzeit des Aufblitzens nach einem Klick
var _cursor_frame := -1          # gerade gesetztes Einzelbild (-1 = noch keines)
## elevator_control.gd (wird nach dem Aufbau gesetzt): Aufzüge, die die Auswahl gerade bedienen kann.
var elevator_control
## weapon_drops.gd (wird nach dem Aufbau gesetzt): Waffen, die in der Welt liegen.
## Sie laufen ABSICHTLICH nicht über _target: Die Ziel-Tafel kennt Figuren und Autos, und eine liegende
## Waffe hat weder Lebenspunkte noch Fraktion noch Fahrer. Sie bekommt nur den Mauszeiger und den Klick.
var weapon_drops
var _drop_target = null      # liegende Waffe oder liegender Koffer unter der Maus (nur wenn sonst nichts darunter liegt)
var _drop_icons := {}        # Waffen-ID -> kleines Sinnbild (erst bei Bedarf geladen)
var _progress := {}              # Ziel-ID -> Scan-Fortschritt 0..1
var _target_key := 0
var _hover_time := 0.0
var _flash := 0.0                # Aufblitzen nach abgeschlossenem Scan
var _scan_fx: Node3D             # Scanring + Scanfeld am Ziel
var _scan_ring: MeshInstance3D
var _scan_field: MeshInstance3D
var _scan_voice := AudioStreamPlayer.new()  # Scan-Geräusch, läuft nur während eines Scans
var _scan_mats: Array[StandardMaterial3D] = []   # geteilte Materialien des Scan-Effekts (_scan_materials, Ruckler 2026-11-15)
## Tests: feste Mausposition statt der echten (negativ = echte Maus)
var mouse_override := Vector2(-1.0, -1.0)
## Liegt die Maus gerade auf einem HUD-Element? combat.gd fragt es, damit ein Haus unter der Maus nicht Gitter bleibt, wenn man
## zur Agentenleiste greift.
var mouse_over_ui := false
var _auto_target = null          # Ziel des automatischen Nahscans (agent_scanner.gd)
var _auto_hold := 0.0            # Nachlaufzeit, damit man die Werte nach dem Scan noch lesen kann
var _auto_shown := false         # die Tafel zeigt gerade den Nahscan, NICHT das Ziel unter der Maus
## Maßstab des Lebensbalkens beim Objekt-Ziel: props.gd führt nur den RESTWERT. Der Höchstwert kommt aus
## KINDS – bei Möbeln ist er je Stück überschrieben, deshalb zählt zusätzlich der höchste Wert, den
## dieses Ziel hatte, solange die Maus darauf liegt. Wird beim Zielwechsel zurückgesetzt.
var _prop_full := 0.0
## HQ-RADAR unter der Maus (hack_orders.radar_under) – oder null. main.gd reicht hack_orders und faction_squads nach.
var hack_orders = null
var faction_squads = null
var _radar = null
var _radar_time := 0.0           # so lange liegt die Maus schon auf diesem Radar (Rahmen fährt heran)
## LEICHEN WEGSCHAFFEN (Wunsch 2026-10-12: „Ich kann Leichen, wenn ich mit der Maus rüberfahre und auf Maustaste links, ziehen und aus
## dem Sichtfeld von Zeugen schaffen … Mit Rechtsklick wird die Leiche in die Richtung geworfen.“) – corpse_haul.gd, main.gd reicht
## es nach (darf fehlen). Die Leiche läuft wie die liegende Waffe NICHT über _target: _pick überspringt Tote weiter (die Waffe unter
## dem Körper soll greifbar bleiben), die Leiche bekommt nur ihren eigenen Zeiger GREIFEN und den Linksklick (hovered_corpse).
var corpse_haul = null
var _corpse_target = null        # Leiche unter der Maus (corpse_haul.corpse_under) – oder null
## STROM (Nutzer 2026-10-13): Stromkästen und -verteiler sind Objekte wie jedes andere (props.gd, Sorten power_box/power_grid), mit
## eigener Tafel (_power_info: Kennung, ON/OFF/DESTROYED, Arbeitsstand, was der Rechtsklick tut) und eigenem Zeiger (Blitz). Ein
## ZERSTÖRTER Kasten fällt aus props.trace heraus – power_orders.wreck_under findet ihn trotzdem (reparieren). main.gd reicht
## power_orders nach (darf fehlen) und fragt beim Rechtsklick hovered_power.
var power_orders = null
## REMOTE EXPLOSIVE / scharfe Zeitbombe unter der Maus (combat.remote_bombs.hover_at, Nutzer 2026-10-19): Linksklick sammelt sie ein
## (main.gd -> remote_bombs.handle_click). Zeiger AUFHEBEN wie über einer liegenden Waffe, den Ring zeichnet remote_bombs selbst.
var _bomb_hover := false
## TRAGPFEILER unter der Maus (siehe PILLAR_ARROW_Y): {} oder {"id": Instanz-ID des Körpers, "body", "entry", "index"}.
## _pillar_time: so lange liegt die Maus schon darauf (Rahmen fährt heran).
var _pillar := {}
var _pillar_time := 0.0


func _init() -> void:
	name = "TargetInfo"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # die Sinnbilder sind 30 x 9 px und werden vergrößert


func setup(camera: Camera3D, screen_scale: float, squad, crowd, traffic, combat, vision) -> void:
	_camera = camera
	_screen_scale = screen_scale
	_squad = squad
	_crowd = crowd
	_traffic = traffic
	_combat = combat
	_vision = vision
	_build_cursors()
	# Ruckler 2026-11-15: Materialien des Scan-Effekts samt Shader schon hier anlegen (setup läuft hinter dem Ladeschirm)
	for mat: StandardMaterial3D in _scan_materials():
		mat.get_rid()
	_scan_voice.name = "ScanVoice"
	_scan_voice.stream = AudioLoader.load_stream(Config.SFX_TARGET_SCAN_PATH)
	add_child(_scan_voice)


func _exit_tree() -> void:
	if _cursor != Cursor.NONE:
		# Über cursor_state.gd: Die F12-Aufnahme muss wissen, welcher Zeiger steht (Hardware-Zeiger sind nie im Bild)
		preload("res://scripts/util/cursor_state.gd").set_cursor(null)
	_remove_scan_fx(false)


func _process(delta: float) -> void:
	if _camera == null:
		return
	var pt := Probe.start()
	if not _cellar_hooked:
		_hook_cellars()
	_bridge_clock -= delta
	if _bridge_clock <= 0.0:
		_bridge_clock = BRIDGE_BOX_REFRESH
		_collect_bridges()
	_entrance_clock -= delta
	if _entrance_clock <= 0.0:
		_entrance_clock = ENTRANCE_REFRESH
		_collect_entrances()
	var mouse := mouse_override if mouse_override.x >= 0.0 else get_viewport().get_mouse_position()
	var over_ui := mouse_override.x < 0.0 and get_viewport().gui_get_hovered_control() != null
	mouse_over_ui = over_ui
	pt = Probe.lap("target_info", "refresh", pt)
	var target = null if over_ui else _pick(mouse)
	pt = Probe.lap("target_info", "pick", pt)
	_update_radar(mouse, over_ui, target, delta)
	_update_pillar(mouse, over_ui, target, delta)   # mit dem Ziel UNTER DER MAUS, vor dem Nahscan (wie das Radar)
	pt = Probe.lap("target_info", "radar+pillar", pt)
	# Zeigt die Maus auf nichts, übernimmt der automatische Nahscan die Anzeige (gleiche Tafel wie beim Überfahren)
	_auto_hold = maxf(0.0, _auto_hold - delta)
	if _auto_target != null and (_auto_hold <= 0.0 or _key_of(_auto_target) == 0):
		_auto_target = null
	_auto_shown = false
	if target == null and _auto_target != null:
		target = _auto_target
		_auto_shown = true
	var key := _key_of(target)
	if key != _target_key:
		_target_key = key
		_hover_time = 0.0
		_flash = 0.0
		_prop_full = 0.0
		_remove_scan_fx(false)
	_target = target
	# Liegende Waffe unter der Maus – aber nur, wenn dort nicht ohnehin jemand steht. Eine Waffe zu Füßen
	# eines Passanten soll den Klick auf den Passanten nicht schlucken.
	# Gefragt wird, was UNTER DER MAUS liegt – nicht, ob die Tafel gerade den Nahscan zeigt: Sonst war in einer Zentrale voller Wachen,
	# die die Agenten nacheinander erfassen, der Koffer auf dem Tisch sekundenlang weder zu greifen noch anzuklicken (hovered()).
	# Ein OBJEKT schluckt den Klick ebenso wenig (hovered() gibt Objekte nie heraus): Der Koffer, den eine Mission auf eine Kiste am
	# Straßenrand legt, ist dann zu greifen – der Zeiger PICKUP geht vor, die Objekttafel bleibt daneben stehen.
	_drop_target = null
	_corpse_target = null
	_bomb_hover = false
	var free_ray: bool = target == null or _auto_shown or _is_prop(target)
	# Ein EIGENER Agent unter der Maus verdeckt die Leiche nicht ganz: Wer eine zieht, hat sie einen Meter hinter sich – und wer gerade
	# jemanden niedergeschossen hat, steht oft direkt daneben. Sein Brustpunkt fängt die Maus im weiten PICK_RADIUS, und die Leiche
	# (Linksklick = greifen oder wieder loslassen) war dann nicht zu erreichen. Hier entscheidet, was dem Mausstrahl näher liegt.
	# NICHT _squad.agents.has(target): agents ist ein typisiertes Array[Agent], has() mit einem Passanten oder Polizisten schrieb
	# jedes Bild zwei Fehlerzeilen ins Log (dieselbe Falle wie building_interiors._is_watched). set_disguised haben nur Agenten
	# (wie known_without_scan). GEFOLGSLEUTE zählen genauso: Sie laufen dicht hinter dem Trupp – genau dort, wo die gezogene Leiche
	# hängt –, und ein Linksklick auf sie ist ohnehin nur ein Laufbefehl (main.gd).
	var own_agent: bool = not free_ray and is_instance_valid(target) and target is Node3D \
			and (target.has_method("set_disguised") or target.get("persuaded_by") != null)
	# AUTO am Boden: _pick nimmt es schon, wenn der Strahl bis etwa half_length an seiner Mitte vorbeigeht – eine Leiche neben der
	# Fahrertür (erschossener Fahrer, Polizist am Streifenwagen) zeigte sonst EINSTEIGEN, und der Klick stieg ein. Auch hier entscheidet,
	# was dem Strahl näher liegt; das Auto bekommt 0,3 m Vorsprung (Einsteigen soll leicht bleiben). Ein FLIEGENDER Flugwagen schlägt
	# weiter alles am Boden (wie in _pick).
	var car_near: bool = not free_ray and not (target is Node3D) and _traffic != null and not _traffic.is_airborne(target)
	if (free_ray or own_agent or car_near) and not over_ui:
		var ray := mouse / _screen_scale
		var ray_from := _camera.project_ray_origin(ray)
		var ray_dir := _camera.project_ray_normal(ray)
		if free_ray and weapon_drops != null:
			_drop_target = weapon_drops.drop_under(ray_from, ray_dir)
		# Bombe unter der Maus (remote_bombs: haftende Remote Explosive, tickende Zeitbombe) – auch an einem Wagen unter dem Zeiger
		if (free_ray or car_near) and _combat != null and _combat.get("remote_bombs") != null:
			_bomb_hover = bool(_combat.remote_bombs.hover_at(ray_from, ray_dir))
		# LEICHE unter der Maus: dieselbe Bedingung wie die liegende Waffe – nur wenn keine fremde lebende Figur darunter liegt
		# (ein Objekt schluckt sie nicht; Agent, Gefolgsmann und Auto am Boden siehe oben). Liegen Waffe und Leiche beide unter dem Zeiger (die Waffe fällt meist direkt neben
		# ihren Träger), gewinnt, was dem Mausstrahl näher liegt: So bleibt die Waffe greifbar, ohne die Leiche zu verdecken.
		if corpse_haul != null:
			_corpse_target = corpse_haul.corpse_under(ray_from, ray_dir)
			if _corpse_target != null and not _corpse_takeable(_corpse_target):
				_corpse_target = null   # niemand könnte greifen (alle im Wagen): kein GREIFEN, der Klick fährt bzw. läuft
			if _corpse_target != null and car_near:
				var car_center: Vector3 = target.node.global_position + Vector3.UP * 0.5
				if _ray_distance(ray_from, ray_dir, _corpse_center(_corpse_target)) + 0.3 >= _ray_distance(ray_from, ray_dir, car_center):
					_corpse_target = null   # die Maus meint das Auto (Einsteigen)
			if _corpse_target != null and own_agent:
				var chest: Vector3 = target.global_position + Vector3.UP * (0.35 if target.is_down else 1.0)
				if _ray_distance(ray_from, ray_dir, chest) <= _ray_distance(ray_from, ray_dir, _corpse_center(_corpse_target)):
					_corpse_target = null   # die Maus meint den Agenten (Tafel, Folgen), nicht die Leiche
			if _corpse_target != null and _drop_target != null:
				var drop_score := _ray_distance(ray_from, ray_dir, _drop_target.position + Vector3.UP * 0.2)
				if _ray_distance(ray_from, ray_dir, _corpse_center(_corpse_target)) < drop_score:
					_drop_target = null
				else:
					_corpse_target = null
	pt = Probe.lap("target_info", "rays", pt)
	_flash = maxf(0.0, _flash - delta)
	var scanning := false
	if _target != null and _auto_shown:
		_hover_time += delta   # der Fortschritt kommt vom Scanner des Agenten, nicht von der Maus
	elif _target != null:
		_hover_time += delta
		# Eigene Agenten und die Polizei sind bekannt: kein Scan nötig, die Tafel steht sofort
		var own: bool = known_without_scan(_target)
		var progress: float = 1.0 if own else _progress.get(key, 0.0)
		# PERSONEN werden beim Überfahren NICHT gescannt (Wunsch 2026-09-26: „schalt das ab“) – kein Scan-Ring, kein
		# Scan-Ton, kein Fortschritt. Die Tafel zeigt, was schon bekannt ist: nach dem automatischen Nahscan der Agenten
		# (agent_scanner.gd, set_auto_scan/mark_scanned) im Klartext, vorher verschlüsselt (Nachkorrektur: „ich sehe
		# trotzdem alle Daten, obwohl ich nicht gescannt habe“). Autos scannen beim Überfahren weiter.
		if progress < 1.0 and not (_target is Node3D):
			scanning = true
			_play_scan_sound(progress)
			progress = minf(1.0, progress + delta / SCAN_TIME)
			_progress[key] = progress
			_update_scan_fx(progress)
			if progress >= 1.0:
				_flash = FLASH_TIME
				_remove_scan_fx(true)
	if not scanning:
		_fade_scan_sound(delta)
	_entrance = -1 if over_ui else _entrance_under(mouse)
	# Der Zeiger zeigt, was ein LINKSklick tut – aber das Fadenkreuz hat Vorrang: Wer die Waffe gezogen hat,
	# will schießen, nicht mitfahren. Beim Nahscan bleibt der Zeiger normal, die Maus liegt ja auf nichts.
	_set_cursor(_cursor_for(mouse, over_ui))
	if _cursor_anim > 0.0:
		_cursor_anim = maxf(_cursor_anim - delta, 0.0)
		# Das letzte Bild IST der Ruhezustand – deshalb bleibt am Ende kein gedrückter Zeiger stehen.
		var played := 1.0 - _cursor_anim / CURSOR_ANIM_TIME
		_apply_cursor(clampi(int(played * float(CURSOR_FRAMES - 1)), 0, CURSOR_FRAMES - 1))
	queue_redraw()


## Scan-Geräusch starten; bei einem schon angescannten Ziel an der passenden Stelle weiter.
func _play_scan_sound(progress: float) -> void:
	if _scan_voice.stream == null:
		return
	_scan_voice.volume_db = Config.SFX_VOLUME_DB + Config.SFX_TARGET_SCAN_DB
	if not _scan_voice.playing:
		_scan_voice.play(progress * SCAN_TIME)


## Scan fertig oder Maus weg: Geräusch kurz ausblenden statt abrupt abzuschneiden.
func _fade_scan_sound(delta: float) -> void:
	if not _scan_voice.playing:
		return
	_scan_voice.volume_db -= 150.0 * delta
	if _scan_voice.volume_db < Config.SFX_VOLUME_DB + Config.SFX_TARGET_SCAN_DB - 30.0:
		_scan_voice.stop()


## Automatischer Nahscan (agent_scanner.gd): Fortschritt eintragen und die Zielanzeige auf dieses Ziel richten,
## solange die Maus auf kein anderes Ziel zeigt. So sieht man dieselbe Tafel wie beim Überfahren mit der Maus.
func set_auto_scan(target, progress: float) -> void:
	var key := _key_of(target)
	if key == 0:
		return
	_progress[key] = maxf(_progress.get(key, 0.0), progress)
	_auto_target = target
	_auto_hold = maxf(_auto_hold, 0.2)


## Scan beendet oder abgebrochen: Tafel noch kurz stehen lassen.
func release_auto_scan(target) -> void:
	if _key_of(target) == _key_of(_auto_target):
		_auto_hold = AUTO_HOLD


## Ziel als gescannt eintragen, ohne dass die Maus darauf zeigt (automatischer Nahscan, agent_scanner.gd).
func mark_scanned(target) -> void:
	var key := _key_of(target)
	if key != 0:
		_progress[key] = 1.0
		_flash = FLASH_TIME


## Ziele, die man gar nicht erst erfassen muss: die eigenen Agenten – und die Polizei. Blaue Panzerung,
## Streifenwagen mit Leuchtbalken: Wer das vor sich hat, weiß auch ohne Scan, wen er vor sich hat.
static func known_without_scan(target) -> bool:
	if target == null:
		return false
	# Objekte werden nicht gescannt: Niemand wartet 1,6 s, um zu erfahren, dass vor ihm eine Mülltonne
	# steht. Ihre Tafel steht sofort da (_prop_info).
	if _is_prop(target):
		return true
	if target is Node3D:
		# GEFOLGSLEUTE auch: Wer gerade vor den eigenen Augen bekehrt wurde, muss nicht erst gescannt werden –
		# ohne das stünden frisch Bekehrte in Kampfmodus und Minikarte noch grau da (is_scanned).
		# VERBÜNDETE der Spielerfraktion ebenso: Die eigenen Leute erkennt man, ohne sie erst zu erfassen.
		return target.has_method("set_disguised") or target.get("role") == Config.ROLE_POLICE \
			or target.get("persuaded_by") != null or player_ally(target)
	return target.get("type_name") == "police"


## SPIELERFRAKTION: Gehört diese Figur zur verbündeten Stadtfraktion des Spielers (PlayerFaction.ally – Kirche: Zeloten und
## Priester, Unguided: Punks)? Dieselbe Regel wie npc_combat._side_ally: als EuroCorp nie (erster Vergleich), keine
## Gefolgsleute (die zeigen sich schon selbst als eigene Leute), keine Figur, die der Autor einer Mission feindlich gesetzt hat.
## Kampfmodus und Minikarte zeigen Verbündete wie Gefolgsleute: grün, ohne Zielkasten.
static func player_ally(target) -> bool:
	if PlayerFaction.current == PlayerFaction.EUROCORP:
		return false
	if target == null or not is_instance_valid(target) or not (target is Node3D):
		return false
	if target.get("persuaded_by") != null or target.has_meta("mission_hostile"):
		return false
	var role_value: Variant = target.get("role")
	if role_value == null:
		return false   # Agenten (kein role, siehe squad.gd), Spinnen
	var faction := str(Config.FACTION_OF_ROLE.get(role_value, ""))
	return faction != "" and faction == PlayerFaction.ally(PlayerFaction.current)


## Wurde dieses Ziel (Figur oder Traffic.Car) schon vollständig gescannt?
func is_scanned(target) -> bool:
	if known_without_scan(target):
		return true
	return _progress.get(_key_of(target), 0.0) >= 1.0


## Welcher Zeiger gehört an diese Mausposition? Der Zeiger sagt immer, was ein LINKSklick tun würde –
## das FADENKREUZ dagegen gehört dem Angriffsmodus: Solange kein Agent die Waffe gezogen hat, gibt es
## keines, egal worüber die Maus steht. Ist die Waffe gezogen, ist das Fadenkreuz der Grundzeiger; hell
## wird es nur über einem Ziel, das ein ausgewählter Agent wirklich treffen kann (in Reichweite, freie
## Schusslinie), sonst bleibt es matt. Einsteigen, Aussteigen und Fahrstuhl gehen trotzdem vor: Sie sind
## die einzigen Klicks, die etwas anderes tun als laufen oder schießen.
## Über der Bedienoberfläche bleibt der normale Zeiger des Systems.
func _cursor_for(mouse: Vector2, over_ui: bool) -> int:
	if over_ui:
		return Cursor.NONE
	if _bomb_hover:
		return Cursor.PICKUP   # Remote Explosive / scharfe Zeitbombe: Linksklick sammelt sie ein (main.gd, remote_bombs.gd)
	if _drop_target != null:
		return Cursor.PICKUP
	# LEICHE: Linksklick greift sie (oder lässt sie los, wenn der Agent sie schon zieht) – die Hand gilt für beides
	if _corpse_target != null:
		return Cursor.GRAB
	# Objekte sind hier ausdrücklich ausgenommen: Sie sind kein Node3D, aber auch kein Auto – _can_board
	# fragte sonst nach car.speed und bräche mitten im Zeichnen ab.
	if not _auto_shown and _target != null and not _target is Node3D and not _is_prop(_target):
		if _can_board(_target):
			return Cursor.BOARD
		if _can_exit(_target):
			return Cursor.EXIT
	# KELLEREINGANG vor dem Aufzug – in derselben Reihenfolge wie der Klick (main.gd: passages.handle_click vor
	# elevator_control.handle_click). Ein Auto unter der Maus geht vor (oben), genau wie beim Klick.
	if _entrance >= 0:
		return Cursor.STAIRS_UP if _entrance_up[_entrance] else Cursor.STAIRS_DOWN
	if _lift_under(mouse):
		return Cursor.LIFT
	# WERFEN: Zieht ein ausgewählter Agent eine Leiche, wirft der Rechtsklick sie zum Zeiger (combat._request_throw) – und zwar VOR
	# Bekehren, Zerstäuben, Klonen, Hacken und Schießen. Deshalb steht der Bogenpfeil auch hier davor, nur die Linksklicks oben
	# (Aufheben, Greifen, Einsteigen, Aufzug) gehen vor. Kein Fadenkreuz: Wer zieht, hat die Waffe weggesteckt.
	# Hat ein ANDERER Ausgewählter eine Waffe gezogen, bleibt der Klick zugleich sein Schuss (combat.set_trigger) – dann zeigt
	# der Zeiger wie sonst, ob er trifft (_weapons_drawn sieht nur die anderen: Zieher haben die Waffe weggesteckt).
	if corpse_haul != null and corpse_haul.any_selected_hauling() and not _weapons_drawn():
		return Cursor.THROW
	# Bekehren: Der Zeiger zeigt es auch bei weggestecktem Gerät – der Rechtsklick zieht es selbst.
	# "hard"/"full" nur dann matt, wenn der Klick wirklich nichts tut: Trägt ein anderer Ausgewählter eine echte
	# Waffe, wird er zum Schuss (persuade_orders._refuse), und der Zeiger zeigt wie sonst, ob er trifft.
	if not _auto_shown and _target != null:
		match _persuade_state(_target):
			"ok":
				return Cursor.PERSUADE
			"hard", "full":
				# matt nur, wenn der Klick wirklich nichts tut – Klinge oder Clone Shield nehmen ihn sonst
				if not _combat.selection_has_gun() and _dissolve_state(_target) != "ok" and _clone_state(_target) != "ok":
					return Cursor.PERSUADE_NO
		# Zustoßen: Molecular Dissolver (dissolve_orders.gd) – Vorrang wie beim Klick (combat.set_trigger)
		if _dissolve_state(_target) == "ok":
			return Cursor.DISSOLVE
		# Klonen: derselbe Gedanke mit dem Clone Shield (clone_orders.gd)
		match _clone_state(_target):
			"ok":
				return Cursor.CLONE
			"empty":
				if not _combat.selection_has_gun():
					return Cursor.CLONE_NO
	# HQ-Radar: Hacken (Rechtsklick schickt einen Agenten aufs Dach) – außer der Klick bleibt ein Schuss (siehe _radar_cursor)
	if _radar != null:
		var hack := _radar_cursor()
		if hack != Cursor.NONE:
			return hack
	# STROMKASTEN: Rechtsklick schickt einen Agenten zum Abschalten bzw. Reparieren (dieselbe Frage wie der Klick: action_for).
	# "shoot" (Waffe gezogen) zeigt wie sonst das Fadenkreuz, "" (niemand zu Fuß ausgewählt) den Geh-Zeiger.
	var power: Variant = hovered_power()
	if power != null:
		match String(power_orders.action_for(power)):
			"off":
				return Cursor.POWER_OFF
			"repair":
				return Cursor.POWER_FIX
			"working":
				return Cursor.POWER_OFF if String(power_orders.job_mode(power)) == PowerRepair.MODE_OFF else Cursor.POWER_FIX
	if not _weapons_drawn():
		return Cursor.WALK
	var hit: bool = not _auto_shown and _target != null and _is_attackable(_target) \
			and _range_info(_target)["clear"]
	return Cursor.AIM if hit else Cursor.AIM_IDLE


## Hat einer der ausgewählten Agenten eine Waffe gezogen, mit der der Rechtsklick schießt? Ein gezogener
## PERSUADERTRON (oder CLONE SHIELD) zählt nicht – genau wie in combat._draw_weapons: Den zieht jeder Bekehrungsauftrag selbst, und
## solange nur er in der Hand ist, zieht der nächste Rechtsklick erst die übrigen Waffen, statt zu schießen.
## Ein Fadenkreuz wäre dort ein Versprechen, das der Klick nicht hält.
func _weapons_drawn() -> bool:
	for agent in _squad.agents:
		if agent.selected and agent.is_alive() and agent.weapon_drawn and not WeaponStats.is_touch(agent.weapon_name):
			return true   # Persuadertron und Clone Shield schießen nie (WeaponStats.TOUCH_KINDS)
	return false


## Kann ein ausgewählter Agent diese Person mit seinem Persuadertron bekehren? Dieselbe Prüfung, die auch
## der Klick benutzt (combat.persuade_check), damit Zeiger und Wirkung nie auseinanderlaufen:
##   ""   – kein Persuadertron in der Auswahl, oder das Ziel ist keine Person (Auto, Objekt, Agent)
##   "ok" – bekehrbar: Rechtsklick schickt den Agenten hin
##   sonst der Grund aus persuade_check ("hard", "full", "taken", "dead", "vehicle")
## Hält ein Agent den Persuadertron 2, zählt er – ein Grund, den nur das Gerät betrifft ("hard"), wird von
## einem Grund am Ziel verdrängt, genau wie in persuade_orders.request.
func _persuade_state(target) -> String:
	if _combat == null or not (target is Node3D) or not is_instance_valid(target):
		return ""
	if target.has_method("set_disguised") or not target.has_method("persuade"):
		return ""
	var reason := ""
	var found := false
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive() or agent.is_down or agent.in_vehicle != null:
			continue
		if agent.weapon_name == "" or WeaponStats.of(agent.weapon_name)["kind"] != "persuade":
			continue
		found = true
		var why: String = _combat.persuade_check(agent, target)
		if why == "":
			# Greift die Person den Trupp an und ist eine echte Waffe in der Auswahl, wird der Klick ein Schuss
			# (combat.persuade_yields) – dann bieten weder Zeiger noch Tafel das Bekehren an.
			return "" if _combat.persuade_yields(target) else "ok"
		if reason == "" or reason == "hard":
			reason = why
	return reason if found else ""


## Kann ein ausgewählter Agent diese Person mit seinem Clone Shield klonen? Dieselbe Prüfung wie der Klick
## (combat.clone_check): "" – kein Clone Shield in der Auswahl oder keine Person, "ok" – Rechtsklick schickt den
## Agenten zum Scannen hin, sonst der Grund ("empty", "dead", "vehicle").
func _clone_state(target) -> String:
	if _combat == null or not (target is Node3D) or not is_instance_valid(target):
		return ""
	if target.has_method("set_disguised") or not target.has_method("persuade"):
		return ""
	# Die Klinge geht dem Klonen vor (combat.set_trigger): Wird zerstäubt, gibt es nichts mehr zu klonen
	if _dissolve_state(target) == "ok":
		return ""
	var reason := ""
	var found := false
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive() or agent.is_down or agent.in_vehicle != null:
			continue
		if agent.weapon_name == "" or WeaponStats.of(agent.weapon_name)["kind"] != "disguise":
			continue
		found = true
		var why: String = _combat.clone_check(agent, target)
		if why == "":
			return "" if _combat.persuade_yields(target) else "ok"
		if reason == "":
			reason = why
	return reason if found else ""


## Kann ein ausgewählter Agent diese Person mit seinem Molecular Dissolver zerstäuben? Dieselbe Prüfung wie der Klick
## (combat.dissolve_check): "" – kein MD-9 in der Auswahl oder keine Person, "ok" – Rechtsklick schickt den Agenten
## zum Zustoßen hin, sonst der Grund ("dead", "taken", "vehicle"). Bekehrbar hat Vorrang (wie im Klick).
func _dissolve_state(target) -> String:
	if _combat == null or not (target is Node3D) or not is_instance_valid(target):
		return ""
	if Squads.is_multi() and target.has_method("set_disguised") and _hostile_to_local(target): return _vs_dissolve_state(target)   # EIN REGELWERK (E-R) (2026-11-23): Seite statt Modus
	if target.has_method("set_disguised") or not target.has_method("persuade"):
		return ""
	if _persuade_state(target) == "ok":
		return ""
	var reason := ""
	var found := false
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive() or agent.is_down or agent.in_vehicle != null:
			continue
		if agent.weapon_name == "" or WeaponStats.of(agent.weapon_name)["kind"] != "dissolve":
			continue
		found = true
		var why: String = _combat.dissolve_check(agent, target)
		if why == "":
			return "ok"
		if reason == "":
			reason = why
	return reason if found else ""


## HQ-RADAR unter der Maus bestimmen (hack_orders.radar_under – dieselbe Abfrage wie der Klick, combat._request_hack).
## Nur wenn dort keine Figur und kein Auto liegt: Eine Person vor dem Radar geht vor (auch beim Klick). Ein Objekt
## (das Radar selbst ist eins, props.gd "hq_radar") verdrängt es nicht – die Radartafel ersetzt dann die Objekttafel.
func _update_radar(mouse: Vector2, over_ui: bool, target, delta: float) -> void:
	var radar = null
	if not over_ui and hack_orders != null and is_instance_valid(hack_orders) and (target == null or _is_prop(target)):
		var screen_pos := mouse / _screen_scale
		radar = hack_orders.radar_under(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))
	if radar != _radar:
		_radar_time = 0.0
	_radar = radar
	if _radar != null:
		_radar_time += delta


## Zeiger über dem Radar: HACK, wenn der Rechtsklick einen Agenten aufs Dach schickt; HACK_NO, wenn er nichts tut (aus,
## gehackt, verbündet, nur sprengbar). Cursor.NONE heißt „wie sonst“: Ein gezogener Werfer, Sprengsatz oder Satellit macht
## den Klick zum Wurf (hack_orders.selection_blasts), eine Waffe macht den abgelehnten Klick zum Schuss, und ohne
## Agenten zu Fuß gibt es nichts zu hacken.
func _radar_cursor() -> int:
	if _auto_shown or hack_orders == null or not is_instance_valid(hack_orders):
		return Cursor.NONE
	if hack_orders.selection_blasts():
		return Cursor.NONE
	match String(hack_orders.hack_state(_radar)):
		"ok", "hacking":
			return Cursor.HACK
		"nobody":
			return Cursor.NONE
	if _combat != null and _combat.selection_has_gun():
		return Cursor.NONE
	return Cursor.HACK_NO


## Tafel des HQ-Radars: Rahmen um den Trefferzylinder, daneben Name, Zustand, Lebensbalken (nur Explosionen schaden ihm)
## und was ein Rechtsklick tut. Kein Scan – das Radar einer Zentrale kennt jeder.
func _draw_radar() -> void:
	var radar = _radar
	if radar == null or not is_instance_valid(radar):
		return
	var base: Vector3 = radar.scan_base()
	var height: float = radar.scan_height()
	var rect := screen_box(base + Vector3.UP * height * 0.5, Vector3(HqRadar.RADIUS, height * 0.5, HqRadar.RADIUS))
	if rect.size == Vector2.ZERO:
		return
	var info := _radar_info(radar)
	var color: Color = info["color"]
	var lock := 1.0 - ease(minf(1.0, _radar_time / LOCK_TIME), 0.4)
	_draw_brackets(rect.grow(4.0 + lock * 40.0), color)
	_draw_panel(rect, info, color, color, 1.0)


func _radar_info(radar) -> Dictionary:
	var state := String(radar.state_name())
	var progress: float = hack_orders.progress_of(radar) if hack_orders != null else 0.0
	var hack := String(hack_orders.hack_state(radar)) if hack_orders != null else ""
	var color: Color = radar.faction_color
	var status := "ONLINE"
	match state:
		"destroyed":
			status = "DESTROYED"
			color = COL_DEAD
		"hacked":
			status = "HACKED"
			color = COL_HACK
		_:
			if hack_orders != null and hack_orders.is_hacked_now(radar):
				status = "HACKING %d %%" % roundi(progress * 100.0)
				color = COL_HACK
	# Lebensbalken aus props.gd (Sorte "hq_radar"): nur der Restwert steht im Prop, der Höchstwert im Katalog
	var full := float(Props.KINDS.get(HqRadar.KIND, {}).get("health", 150.0))
	var bar := 0.0
	if state != "destroyed":
		bar = 1.0
		var prop = radar.prop
		if prop != null:
			bar = clampf(float(prop.health) / maxf(full, 0.01), 0.0, 1.0)
	var lines: Array = [["Status", status.to_lower(), color]]
	if state == "online" and progress > 0.0:
		lines.append(["Hack", "%d %%" % roundi(progress * 100.0), COL_HACK])
	var key := String(radar.faction)
	if faction_squads != null and is_instance_valid(faction_squads) and faction_squads.has_method("supplies"):
		var supplies := bool(faction_squads.supplies(key))
		lines.append(["Supply", "reinforcements" if supplies else "cut off", COL_TEXT if supplies else COL_HACK])
	lines.append(["Armour", "explosives only", COL_FLAMMABLE])
	match hack:
		"ok", "hacking":
			lines.append(["Right-click", "HACK", COL_HACK, true])
		"ally":
			lines.append(["Hack", "allied HQ", COL_FRIEND, true])
		"noroof":
			lines.append(["Hack", "no roof access", COL_DEAD, true])
	return {"title": "%s RADAR" % String(radar.short_name()), "subtitle": status, "bar": bar, "color": color,
		"lines": lines, "fixed": true}


# ==============================================================================
#  TRAGPFEILER UNTER DER MAUS (siehe PILLAR_ARROW_Y)
# ==============================================================================

## Pfeiler unter der Maus bestimmen – nur wenn dort sonst nichts liegt (Figur, Auto, Objekt und Radar gehen vor) und irgendwo ein
## Keller gezeigt wird. Ohne gezeigten Keller kostet das nichts.
func _update_pillar(mouse: Vector2, over_ui: bool, target, delta: float) -> void:
	var found := {}
	if not over_ui and target == null and _radar == null and not _cellar_rids.is_empty():
		found = _pillar_under(mouse)
	if int(found.get("id", 0)) != int(_pillar.get("id", 0)):
		_pillar_time = 0.0
	_pillar = found
	if not _pillar.is_empty():
		_pillar_time += delta


## Ein Strahl von der Kamera auf LAYER_BUILDINGS, ausgenommen wie in _visible: die Häuser, die einen Keller zeigen (_cellar_rids),
## und das Gitterhaus unter der Maus (combat.hover_rids) – ihre Decken, Platten und Kellerwände sind dort nur noch Kollision. Der
## erste Treffer ist der Pfeiler (Meta "pillar", pillar_kit.build). Was IM gezeigten Raum davor steht (Deckungskasten eines Möbels,
## Tunnelwand) und das Glas eines Kiosks wird übersprungen, höchstens SEE_THROUGH_SKIPS Mal; alles andere verdeckt ihn.
func _pillar_under(mouse: Vector2) -> Dictionary:
	if _combat == null or _camera == null:
		return {}
	var interiors: Variant = _combat.get("interiors")
	if not is_instance_valid(interiors) or not (interiors as Object).has_method("entry_of_collider"):
		return {}
	var ray := mouse / _screen_scale
	var from := _camera.project_ray_origin(ray)
	var dir := _camera.project_ray_normal(ray)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * Config.RAY_LENGTH, Config.LAYER_BUILDINGS)
	var skip: Array[RID] = []   # eigene Liste: combat.hover_rids gehört combat, nie hineinschreiben
	skip.append_array(_combat.hover_rids())
	skip.append_array(_cellar_rids)
	query.exclude = skip
	var space := _camera.get_world_3d().direct_space_state
	for _i in SEE_THROUGH_SKIPS + 1:
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Variant = hit.get("collider")
		if not is_instance_valid(collider):
			return {}
		var thing := collider as Object
		if thing.has_meta("pillar") and thing is Node3D:
			return _pillar_record(interiors as Object, thing as Node3D)
		var room := _see_room_of(hit["position"])
		if not thing.has_meta("entrance") and (room < 0 or room >= _see_rooms.size()):
			return {}
		skip.append(hit["rid"])
		query.exclude = skip
	return {}


## Haus und Nummer eines Pfeilerkörpers: Meta "house_body" (building_interiors._build_pillars) → entry_of_collider → der Eintrag in
## Entry.pillars mit genau diesem Körper (höchstens vier). Nur solange das Haus B1 zeigt (PILLAR_LEVEL) und sein Keller unter den
## gezeigten steht (_cellar_rids): Das Gitterhaus unter der Maus ist auch OHNE gezeigten Keller ausgenommen – sein Pfeiler stünde
## dann unsichtbar in der Erde und bekäme trotzdem eine Tafel.
func _pillar_record(interiors: Object, body: Node3D) -> Dictionary:
	if not body.is_visible_in_tree() or not body.has_meta("house_body"):
		return {}
	var house: Variant = body.get_meta("house_body")
	if not is_instance_valid(house) or not (house is CollisionObject3D):
		return {}
	if not _cellar_rids.has((house as CollisionObject3D).get_rid()):
		return {}
	var entry: Variant = interiors.call("entry_of_collider", house)
	if entry == null or int(entry.get("shown_floor")) != BuildingInteriors.PILLAR_LEVEL:
		return {}
	var pillars: Variant = entry.get("pillars")
	if not (pillars is Array):
		return {}
	var id := body.get_instance_id()
	for i in (pillars as Array).size():
		var pillar: Variant = (pillars as Array)[i]
		if not (pillar is Dictionary):
			continue
		var own: Variant = (pillar as Dictionary).get("body")
		if is_instance_valid(own) and (own as Object).get_instance_id() == id:
			return {"id": id, "body": body, "entry": entry, "index": i}
	return {}


## Pfeiler unter der Maus für andere und für Tests: {"entry", "index"} oder {} – kein Klickziel (ein Linksklick bleibt ein Laufbefehl).
func hovered_pillar() -> Dictionary:
	if _pillar.is_empty() or _pillar_data().is_empty():
		return {}
	return {"entry": _pillar["entry"], "index": _pillar["index"]}


## Datensatz des Pfeilers unter der Maus (Entry.pillars[index]: state, health, side, center …) – {} wenn Körper oder Haus weg sind.
func _pillar_data() -> Dictionary:
	if _pillar.is_empty() or not is_instance_valid(_pillar.get("body")):
		return {}
	var entry: Variant = _pillar.get("entry")
	if entry == null or not is_instance_valid(entry.get("body")):
		return {}
	var pillars: Variant = entry.get("pillars")
	var index := int(_pillar.get("index", -1))
	if not (pillars is Array) or index < 0 or index >= (pillars as Array).size():
		return {}
	var pillar: Variant = (pillars as Array)[index]
	if pillar is Dictionary:
		return pillar
	return {}


## Tafel des Pfeilers unter der Maus: Fallpfeil am Pfeiler, Rahmen um den Schaft (zerstört: um den Stumpf), daneben die Tafel. Kein
## Scan – ein Pfeiler hat nichts zu verbergen. false = nichts gezeichnet (Haus inzwischen eingestürzt): dann zeigt _draw wie sonst.
func _draw_pillar() -> bool:
	var pillar := _pillar_data()
	if pillar.is_empty():
		return false
	var body: Node3D = _pillar["body"]
	var entry: Variant = _pillar["entry"]
	var state := int(pillar.get("state", PillarKit.INTACT))
	var foot := body.global_position   # Pfeilermitte auf Kellerboden-Höhe (pillar_kit.build)
	var height: float = PillarKit.STUMP if state >= PillarKit.DESTROYED else PillarKit.HEIGHT
	var half := PillarKit.SIZE / 2.0
	var rect := screen_box(foot + Vector3.UP * height * 0.5, Vector3(half, height * 0.5, half))
	if rect.size == Vector2.ZERO:
		return false
	var arrow := _fall_arrow(entry, pillar, foot)
	var arrow_dir := (arrow[1] - arrow[0]).normalized() if arrow.size() == 2 else Vector2.ZERO
	var info := _pillar_info(entry, pillar, state, foot, height, arrow_dir)
	var color: Color = info["color"]
	if arrow.size() == 2:
		_draw_fall_arrow(arrow[0], arrow[1], COL_HOSTILE if state >= PillarKit.DESTROYED else COL_FALL)
	var lock := 1.0 - ease(minf(1.0, _pillar_time / LOCK_TIME), 0.4)
	_draw_brackets(rect.grow(4.0 + lock * 40.0), color)
	_draw_panel(rect, info, color, color, 1.0)
	return true


## Inhalt der Pfeilertafel. Was ihn bricht, nach destruction (PILLAR_CONTACT): Eine Sprengladung zerstört einen heilen Pfeiler bis
## 3,3 m, eine Remote Explosive bis 3,1 m (angeheftet immer) – „1 HE or remote“; ein beschädigter bricht beim nächsten Knall in
## der Nähe. Jede andere Waffe zehrt an ihm, nur langsam (Config.PILLAR_WEAPON_FACTOR: Uzi ~22 s Dauerfeuer) – darum stehen
## die Lebenspunkte da und nicht mehr „explosives only“.
func _pillar_info(entry: Variant, pillar: Dictionary, state: int, foot: Vector3, height: float, arrow_dir: Vector2) -> Dictionary:
	var health := clampf(float(pillar.get("health", PillarKit.HEALTH)) / PillarKit.HEALTH, 0.0, 1.0)
	var status := "intact"
	var color := COL_PILLAR
	var collapse := "HOUSE FALLS"
	var fall_color := COL_FALL
	match state:
		PillarKit.DAMAGED:
			status = "damaged"
			color = COL_PILLAR_HURT
		PillarKit.DESTROYED:
			status = "destroyed"
			color = COL_HOSTILE
			collapse = "IMMINENT"   # das Haus knarzt schon (PILLAR_CREAK_TIME) und fällt gleich
			fall_color = COL_HOSTILE
			health = 0.0
	# Lebenspunkte statt „explosives only“ (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören, es bruacht nur länger als
	# explossives“): Beschuss zehrt sichtbar an ihnen, aufgerundet – ein Pfeiler mit 0,3 Rest steht noch („1 / 100“, nicht „0“)
	var points := float(pillar.get("health", PillarKit.HEALTH)) if state < PillarKit.DESTROYED else 0.0
	var lines: Array = [
		["Status", status, color],
		["Health", "%d / %d" % [ceili(maxf(points, 0.0)), roundi(PillarKit.HEALTH)], color],
	]
	if state == PillarKit.INTACT:
		lines.append(["Breach", "1 HE or remote", COL_TEXT])
	elif state == PillarKit.DAMAGED:
		lines.append(["Breach", "1 more blast", COL_PILLAR_HURT])
	if state < PillarKit.DESTROYED:
		lines.append(["Gunfire", "any weapon, slowly", COL_LABEL])
	lines.append(["Collapse", collapse, fall_color, true])
	if arrow_dir != Vector2.ZERO:
		lines.append(["", "THIS WAY", fall_color, true, arrow_dir])   # fünfter Eintrag: Pfeil hinter dem Wert (_draw_panel)
	lines.append(_pillar_distance(foot, height))
	return {"title": "LOAD-BEARING PILLAR", "subtitle": "BLDG %s · B1" % BuildingInteriors.building_code(entry),
		"bar": health, "color": color, "lines": lines, "fixed": true}


## Abstand des nächsten ausgewählten Agenten zum Pfeiler – in 3D bis zur Oberfläche des Schafts: Wer oben auf der Straße steht, ist
## nicht „0 m“ entfernt, sondern ein Stockwerk.
func _pillar_distance(foot: Vector3, height: float) -> Array:
	var half := PillarKit.SIZE / 2.0
	var box := AABB(foot - Vector3(half, 0.0, half), Vector3(PillarKit.SIZE, height, PillarKit.SIZE))
	var nearest := INF
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive():
			continue
		var chest: Vector3 = agent.global_position + Vector3.UP * 1.0
		nearest = minf(nearest, chest.clamp(box.position, box.end).distance_to(chest))
	if nearest == INF:
		return ["Distance", "no agent selected", COL_LABEL]
	return ["Distance", "%d m" % roundi(nearest), COL_TEXT]


## Fallpfeil auf dem Bildschirm [Anfang, Spitze]: vom Rand des Pfeilers zu seiner Seite (Weltachse, der Innenraum ist ungedreht) bis
## PILLAR_ARROW_PAST über die Fassade hinaus, beide Enden PILLAR_ARROW_Y über dem Kellerboden. Leer, wenn die Seite fehlt oder ein
## Ende hinter der Kamera liegt.
func _fall_arrow(entry: Variant, pillar: Dictionary, foot: Vector3) -> PackedVector2Array:
	var result := PackedVector2Array()
	var side_v: Variant = pillar.get("side")
	var size_v: Variant = entry.get("size")
	var house: Variant = entry.get("body")
	if not (side_v is Vector3) or not (size_v is Vector3) or not is_instance_valid(house):
		return result
	var side: Vector3 = side_v
	if side.length_squared() < 0.01:
		return result
	var size: Vector3 = size_v
	var center: Vector3 = (house as Node3D).global_position
	var level := Vector3(foot.x, foot.y + PILLAR_ARROW_Y, foot.z)
	var start := level + side.normalized() * (PillarKit.SIZE / 2.0 + 0.2)
	var tip := level
	if absf(side.x) >= absf(side.z):
		tip.x = center.x + signf(side.x) * (size.x / 2.0 + PILLAR_ARROW_PAST)
	else:
		tip.z = center.z + signf(side.z) * (size.z / 2.0 + PILLAR_ARROW_PAST)
	if _camera.is_position_behind(start) or _camera.is_position_behind(tip):
		return result
	var a := _camera.unproject_position(start) * _screen_scale
	var b := _camera.unproject_position(tip) * _screen_scale
	var length := a.distance_to(b)
	if length < 1.0:
		return result
	if length < PILLAR_ARROW_MIN:
		b = a + (b - a) / length * PILLAR_ARROW_MIN
	result.append(a)
	result.append(b)
	return result


## Gestrichelter Pfeil mit gefüllter Spitze; die Striche wandern zur Spitze (Lauflicht: „dorthin“). Schwarzer Unterleger wie bei
## draw_brackets, damit er auf hellem Kellerboden und auf dunkler Erde gleich gut steht.
func _draw_fall_arrow(a: Vector2, b: Vector2, color: Color) -> void:
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var dir := (b - a) / length
	var normal := Vector2(-dir.y, dir.x)
	var head := clampf(length * 0.3, 10.0, 18.0)
	var shaft := maxf(length - head * 0.8, 0.0)
	var dash := 9.0
	var period := dash + 5.0
	var shift := fmod(Time.get_ticks_msec() * 0.03, period)
	for pass_index in 2:
		var width := 5.0 if pass_index == 0 else 2.5
		var c := Color(0, 0, 0, 0.7) if pass_index == 0 else color
		var s := shift - period
		while s < shaft:
			var s0 := maxf(s, 0.0)
			var s1 := minf(s + dash, shaft)
			if s1 > s0:
				draw_line(a + dir * s0, a + dir * s1, c, width)
			s += period
	var tip := PackedVector2Array([b, b - dir * head + normal * head * 0.55, b - dir * head - normal * head * 0.55])
	draw_colored_polygon(tip, color)
	var outline := tip.duplicate()
	outline.append(b)
	draw_polyline(outline, Color(0, 0, 0, 0.7), 1.5)


## Kleiner Pfeil in der Tafel (Zeile „THIS WAY“): dieselbe Bildschirmrichtung wie der Fallpfeil am Pfeiler.
func _draw_mini_arrow(center: Vector2, dir: Vector2, color: Color) -> void:
	var a := center - dir * 7.0
	var b := center + dir * 7.0
	var normal := Vector2(-dir.y, dir.x)
	draw_line(a, b - dir * 3.0, Color(0, 0, 0, 0.7), 4.0)
	draw_line(a, b - dir * 3.0, color, 2.0)
	draw_colored_polygon(PackedVector2Array([b + dir, b - dir * 5.0 + normal * 4.5, b - dir * 5.0 - normal * 4.5]), color)


## Liegt die Maus über einem Aufzug, den die Auswahl bedienen kann? Gerechnet wird auf dem BILDSCHIRM und
## nicht mit einem Strahl in die Welt: Die Kabine steht im Gebäude, ein Bodenstrahl träfe sie nie, und der
## Klick selbst prüft ohnehin den Abstand am Boden (elevator_control.LIFT_CLICK_RADIUS).
func _lift_under(mouse: Vector2) -> bool:
	if elevator_control == null:
		return false
	for spot: Vector3 in elevator_control.usable_lifts():
		var at: Vector3 = spot + Vector3.UP * 1.0
		if _camera.is_position_behind(at):
			continue
		if (_camera.unproject_position(at) * _screen_scale).distance_to(mouse) <= LIFT_CURSOR_PIXELS:
			return true
	return false


## KELLEREINGÄNGE: Türpunkte neu lesen (alle ENTRANCE_REFRESH Sekunden aus _process). Ob eine Tür UNTEN liegt (Ausgang zur
## Straße), sagt ihre Höhe gegen die Bodenoberkante (Terrain.ground_at: Gehweg, Hausplatte, Fahrbahn – NICHT height_at, die am Hang
## unter einer abgeflachten Hausplatte liegen kann) – ein Kellerboden liegt mindestens 3,5 m tiefer, eine Straßentür auf ±0,3 m. Den Text an
## der Tür liefert passages selbst, wenn es kann (entrance_hint: „ENTER B1“, „ENTER TUNNEL“ …), sonst gilt HINT_ENTER/HINT_EXIT.
## Fehlt das Register (ältere Stadtpfade, Editor) oder liefert es nichts, bleibt die Liste leer und der Zeiger wie bisher.
func _collect_entrances() -> void:
	var spots: Array[Vector3] = []
	var ups: Array[bool] = []
	var hints: Array[String] = []
	if passages != null and is_instance_valid(passages) and passages.has_method("usable_entrances"):
		var raw: Variant = passages.usable_entrances()
		var hinted: bool = passages.has_method("entrance_hint")
		if raw is Array:
			for v: Variant in raw:
				if not (v is Vector3) or not (v as Vector3).is_finite():
					continue
				var spot: Vector3 = v
				var up: bool = spot.y - Terrain.ground_at(spot.x, spot.z) < -ENTRANCE_UNDER
				var hint := ""
				if hinted:
					var h: Variant = passages.entrance_hint(spot)
					if h is String or h is StringName:
						hint = String(h)
				if hint.is_empty():
					hint = HINT_EXIT if up else HINT_ENTER
				spots.append(spot)
				ups.append(up)
				hints.append(hint)
	_entrance_spots = spots
	_entrance_up = ups
	_entrance_hints = hints
	if _entrance >= _entrance_spots.size():
		_entrance = -1


## Index der benutzbaren Kiosk-Tür unter der Maus (-1 = keine): der Punkt, an dem der Mausstrahl die Höhe der Tür schneidet, höchstens
## Config.ENTRANCE_CLICK_RADIUS waagerecht von ihr – derselbe Abstand, den der Klick prüft. Liegen zwei Türen im Kreis, gewinnt die
## nähere. Rechnet in der Welt und nicht auf dem Bildschirm wie _lift_under: Die Tür steht am Boden (Gehweg bzw. Kellerboden), und der
## Klick landet ebenfalls auf dem Boden.
func _entrance_under(mouse: Vector2) -> int:
	if _entrance_spots.is_empty() or _camera == null:
		return -1
	var ray := mouse / _screen_scale
	var from := _camera.project_ray_origin(ray)
	var dir := _camera.project_ray_normal(ray)
	if dir.y > -0.05:
		return -1   # Strahl läuft (fast) waagerecht oder nach oben – bei dieser Kamera nie, nur Sicherung gegen Division durch 0
	var best := -1
	var best_d := Config.ENTRANCE_CLICK_RADIUS
	for i in _entrance_spots.size():
		var spot: Vector3 = _entrance_spots[i]
		var t := (spot.y - from.y) / dir.y
		if t <= 0.0:
			continue
		var hit := from + dir * t
		var d := Vector2(hit.x - spot.x, hit.z - spot.z).length()
		if d <= best_d:
			best_d = d
			best = i
	# MAUS AUF DEM KIOSKDACH (Integrator Etappe 3): Der Strahl trifft den Boden HINTER dem Gehäuse, oft weiter als den Radius von der
	# Tür – der Klick (passages._entrance_hit) nimmt das Gehäuse im Sehstrahl trotzdem, also zeigt auch der Zeiger die Treppe.
	if best < 0 and passages != null and is_instance_valid(passages) and passages.has_method("entrance_under_ray"):
		var door: Variant = passages.entrance_under_ray(from, from + dir * Config.RAY_LENGTH)
		if door is Vector3 and (door as Vector3).is_finite():
			for i in _entrance_spots.size():
				if _entrance_spots[i].distance_to(door as Vector3) < 0.05:
					return i
	return best


## Kiosk-Tür unter der Maus (Weltpunkt aus passages.usable_entrances) – INF, wenn keine. main.gd gibt beim Linksklick genau diesen
## Punkt an passages.handle_click: Zeigt der Zeiger die Treppe, trifft der Klick die Tür auch dann, wenn der Bodenpunkt unter der
## Maus auf dem ausgestanzten Kiosk-Grundriss liegt und navigation.closest_point ihn an einen fernen Rand gerastet hat.
## Nur solange der Zeiger die Treppe zeigt: Hat etwas anderes Vorrang (Bombe, liegende Waffe, Leiche, Auto – _cursor_for), gilt die
## Tür hier als nicht gemeint.
func hovered_entrance() -> Vector3:
	if _entrance < 0 or _entrance >= _entrance_spots.size():
		return Vector3.INF
	if _cursor != Cursor.STAIRS_DOWN and _cursor != Cursor.STAIRS_UP:
		return Vector3.INF
	return _entrance_spots[_entrance]


## Was liegt gerade unter der MAUS? Figur (Node3D), Auto (Traffic.Car) oder null.
## main.gd fragt das beim Linksklick ab: Autos liegen auf keinem Physik-Layer, ein Klick auf ein Auto
## fällt also auf die Straße durch – ohne diesen Picker gäbe es kein Einsteigen per Mausklick.
## AUSDRÜCKLICH NICHT das Ziel des automatischen Nahscans (agent_scanner.gd): Das steht zwar in derselben
## Tafel, liegt aber nicht unter dem Zeiger. Solange es hier mitgeliefert wurde, war jeder Klick auf den
## Gehweg ein Einsteigebefehl, sobald ein Agent zufällig neben einem Auto stand – die Agenten stiegen
## scheinbar von selbst ein.
## OBJEKTE bleiben hier draußen: hovered() beantwortet den LINKSklick (einsteigen, aufheben, folgen), und
## ein Poller ist nichts davon. vehicle_control.handle_click hielte alles, was kein Node3D ist, für ein
## Auto und fragte nach seinem Tempo. Ein Klick auf ein Objekt bleibt deshalb ein Marschbefehl – geschossen
## wird mit der rechten Taste, und die geht ohnehin nicht über die Zielanzeige.
func hovered() -> Variant:
	if _auto_shown:
		return _drop_target   # der Nahscan liegt nicht unter dem Zeiger – eine liegende Waffe oder ein Koffer aber schon
	if _target != null and not _is_prop(_target):
		return _target
	return _drop_target


## Leiche unter der MAUS (corpse_haul.gd) – oder null. main.gd fragt das beim Linksklick NACH dem Aufheben ab: Ein Klick darauf
## schickt den nächsten freien Agenten zum Ziehen hin (bzw. lässt die Leiche los, die er schon zieht). Eigener Zugang statt
## hovered(): Dort hinge eine Leiche sonst an Einsteigen, Folgen und Aufzug, die mit einem Toten alle nichts anfangen können.
func hovered_corpse() -> Variant:
	if _corpse_target == null or not is_instance_valid(_corpse_target):
		return null
	return _corpse_target


## Bombe unter der MAUS (remote_bombs.hover_at: Remote Explosive oder scharfe Zeitbombe)? main.gd fragt das beim Linksklick VOR
## Leiche und Aufheben – Zeiger und Klick meinen dieselbe Bombe; über einer Person unter dem Zeiger bleibt der Klick ein Folgen.
func hovered_bomb() -> bool:
	return _bomb_hover


## Stromkasten bzw. Stromverteiler unter der MAUS (props.gd-Prop, auch zerstört) – oder null. main.gd fragt das beim RECHTSklick
## (power_orders.request_box) VOR combat: Zeiger, Tafel und Klick sehen dasselbe Objekt. Nicht beim Nahscan (liegt nicht unter dem
## Zeiger) und nicht über einer Person oder einem Auto (die gehen vor, _pick).
func hovered_power() -> Variant:
	if _auto_shown or _target == null or not _is_prop(_target):
		return null
	if power_orders == null or not is_instance_valid(power_orders) or not power_orders.is_power_prop(_target):
		return null
	return _target


## Tut ein Linksklick auf diese Leiche etwas (corpse_haul.handle_click)? Ja, wenn ein Ausgewählter sie zieht (loslassen) oder einer zu
## Fuß greifen könnte. Sitzen alle im Wagen, wird der Klick ein Fahrbefehl – dann darf der Zeiger kein GREIFEN versprechen.
func _corpse_takeable(corpse) -> bool:
	if _squad == null:
		return false
	for agent in _squad.selected_agents():
		if corpse_haul.corpse_of(agent) == corpse:
			return true
		if agent.is_alive() and not agent.is_down and agent.in_vehicle == null and agent.boarding == null \
				and not agent.displaced:
			return true
	return false


## Mitte des Körpers einer Leiche – dort, wo corpse_haul sie greift (gore.body_center: Rumpf der laufenden Ragdoll, sonst der
## eingebackene Oberkörper). gore darf fehlen oder die Abfrage (noch) nicht kennen: dann knapp über dem Fußpunkt.
func _corpse_center(corpse) -> Vector3:
	var gore = _combat.get("gore") if _combat != null else null
	if gore != null and gore.has_method("body_center"):
		return gore.body_center(corpse)
	return corpse.global_position + Vector3.UP * 0.3


## Ist dieses Ziel ein Objekt (props.gd: Prop)? Geprüft wird über die FELDER und nicht mit „is Props.Prop“:
## Ein Prop ist weder Node3D (Clutter hat gar keinen eigenen Knoten) noch ein Auto, und „kind“ hat von den
## drei Zielsorten nur er.
static func _is_prop(target) -> bool:
	return target != null and not target is Node3D and target.get("kind") != null


## Mitte des Trefferzylinders eines Objekts – sein Platz in der Welt. prop.position ist der FUSSPUNKT.
static func _prop_center(prop) -> Vector3:
	var foot: Vector3 = prop.position
	var height: float = prop.height
	return foot + Vector3.UP * height * 0.5


static func _key_of(target) -> int:
	if target == null:
		return 0
	if target is Node3D:
		return target.get_instance_id()
	if _is_prop(target):
		return target.get_instance_id()  # ein Prop ist selbst der Schlüssel: Clutter hat keinen Knoten
	return target.node.get_instance_id() if is_instance_valid(target.node) else 0


# ==============================================================================
#  ZIEL FINDEN
# ==============================================================================

func _pick(mouse: Vector2) -> Variant:
	var screen_pos := mouse / _screen_scale
	var from := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var best = null
	var best_score := INF
	var people: Array = []
	people.append_array(_squad.agents)
	people.append_array(_crowd.awake)  # ruhende Passanten sind außerhalb des Bildausschnitts
	if Squads.is_multi():
		_net_pick_people(people)   # Multiplayer Stufe 4 (2026-11-18): Agenten der anderen Trupps (feindliche nur ohne Nebel)
	for walker in people:
		if not is_instance_valid(walker) or not walker.is_visible_in_tree():
			continue
		# TOTE werden weiter gezeigt, sind aber kein Ziel mehr für die Maus: Unter einer Leiche liegt in
		# aller Regel ihre Waffe (weapon_drops.gd), und die will man anklicken. Solange der Körper den
		# Zeiger abfing, kam man nicht an sie heran.
		if walker.is_dead:
			continue
		var chest: Vector3 = walker.global_position + Vector3.UP * (0.35 if walker.is_down else 1.0)
		var score := _ray_distance(from, dir, chest)
		if score < PICK_RADIUS and score < best_score and _visible(from, chest):
			if walker.has_meta(&"net_fog"): continue   # Versus 0.9 (E1) (2026-11-22): verborgene Figur (Nebel) ist kein Ziel
			best = walker
			best_score = score
	for car in _traffic.awake:
		if not is_instance_valid(car.node):
			continue
		var center: Vector3 = car.node.global_position + Vector3.UP * 0.5
		var score := _ray_distance(from, dir, center) + 0.3  # Personen haben Vorrang
		if score >= car.half_length + 0.3:
			continue
		# Ein FLIEGENDER Flugwagen (fliegen tun nur Spielerwagen) schlägt alles, was am Boden hinter ihm auf dem
		# Strahl liegt – gewählt wird sonst nach seitlichem Abstand, nicht nach dem vordersten Treffer, und ein Klick
		# auf seine Nase träfe den Passanten 30 m tiefer. Keine Sichtprüfung: Türme vor ihm blendet
		# building_interiors aus (_update_occluders), ihre Kollision bleibt aber stehen.
		if _traffic.is_airborne(car):
			best = car
			best_score = -1.0
			continue
		if score < best_score and _visible(from, center):
			best = car
			best_score = score
	# Dritte Zielsorte: OBJEKTE. Sie kommen nur zum Zug, wenn weder Figur noch Auto unter der Maus liegt –
	# wer auf jemanden hinter einer Mülltonne zeigt, meint den Menschen und nicht die Tonne.
	if best == null and _combat != null and _combat.destruction != null:
		var prop = _prop_under(from, dir)
		# ZERSTÖRTER STROMKASTEN: props.trace sieht ihn nicht mehr, er bleibt aber Ziel – der Rechtsklick repariert (power_orders)
		if prop == null and power_orders != null and is_instance_valid(power_orders):
			prop = power_orders.wreck_under(from, dir, _combat.hover_box())
		return prop
	return best


## Objekt unter dem Mausstrahl (props.gd). Gefragt wird ZUERST die Physik, wo der Strahl auf Boden oder
## Wand trifft, und nur bis dorthin wird im Objektraster gesucht. Das hält die Suche kurz (sie geht über
## das ganze Rechteck zwischen Anfang und Ende des Strahls, siehe PROP_PICK_RANGE) und erledigt zugleich
## die Verdeckung: Was hinter einer Hauswand steht, wird gar nicht erst gefunden.
func _prop_under(from: Vector3, dir: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * PROP_PICK_RANGE,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
	query.exclude = _combat.hover_rids()
	var wall := _camera.get_world_3d().direct_space_state.intersect_ray(query)
	var reach := PROP_PICK_RANGE
	if not wall.is_empty():
		# + 0,5 m Zugabe: Der Kollisionsquader eines Objekts hält den Strahl an seiner OBERFLÄCHE an,
		# props.trace misst dagegen bis zum Eintritt in den Trefferzylinder. Ohne die Zugabe fände die
		# Maus ausgerechnet das Objekt nicht, das ihren Strahl gestoppt hat.
		reach = minf(reach, from.distance_to(wall["position"]) + 0.5)
	# MÖBEL sind kein Mausziel (Nutzer 2026-10-12, siehe Kopf): keine Tafel „Furnishings“, kein Rahmen. trace_props liefert aber nur
	# das NÄCHSTE Objekt – ein Möbelstück davor verschluckte sonst, was dahinter steht. Darum wird hinter ihm weitergesucht. Wichtiger
	# noch ist das null am Ende: Nur dann sucht _process nach einer liegenden Waffe oder einem Koffer (_drop_target) – vorher fing der
	# Tisch die Maus ab, und der Koffer auf ihm war weder zu sehen noch anzuklicken.
	var start := from
	var left := reach
	for _skip in FURNITURE_SKIPS:
		var hit: Dictionary = _combat.destruction.trace_props(start, dir, left, _combat.hover_box())
		if hit.is_empty():
			break
		var prop = hit["prop"]
		if not _is_furniture(prop):
			return prop
		var past := _furniture_exit(start, dir, prop, float(hit["distance"])) + 0.05
		start += dir * past
		left -= past
		if left <= 0.0:
			break
	# Die festen Original-Objekte (Zaun, Poller, Mauerstück) haben keinen Trefferzylinder (props: no_trace) – sonst
	# fände die Maus sie nie. Hat der Strahl ihren Kollisionskörper getroffen, ist das das Objekt unter der Maus.
	if not wall.is_empty() and _combat.destruction.has_method("prop_of"):
		var solid = _combat.destruction.prop_of(wall["collider"])
		return null if _is_furniture(solid) else solid
	return null


## Ist dieses Objekt ein Möbelstück einer Etage (props.add_furniture)? Die sind kein Mausziel.
static func _is_furniture(prop) -> bool:
	return prop != null and String(prop.kind) == "furniture"


## Abstand ab from, an dem der Strahl ein Möbelstück wieder verlässt – dahinter sucht _prop_under weiter. Stehende Möbel sind so groß
## wie ihre Stellfläche (props.trace: Quader über prop.rect von der Fußhöhe bis height); umgekippte und winzige zählen dort als
## Zylinder, für sie reicht der Eintritt plus Durchmesser.
static func _furniture_exit(from: Vector3, dir: Vector3, prop, entry: float) -> float:
	var rect: Rect2 = prop.rect
	if bool(prop.toppled) or rect.size.x <= 0.05 or rect.size.y <= 0.05:
		return entry + float(prop.radius) * 2.0
	var foot: Vector3 = prop.position
	var lo := Vector3(rect.position.x, foot.y, rect.position.y)
	var hi := Vector3(rect.end.x, foot.y + float(prop.height), rect.end.y)
	var exit := INF
	for axis in 3:
		if absf(dir[axis]) > 0.000001:
			exit = minf(exit, maxf((lo[axis] - from[axis]) / dir[axis], (hi[axis] - from[axis]) / dir[axis]))
	return maxf(exit, entry)


static func _ray_distance(from: Vector3, dir: Vector3, point: Vector3) -> float:
	var t := (point - from).dot(dir)
	return INF if t <= 0.0 else (from + dir * t).distance_to(point)


## Nicht hinter einem Gebäude – im Röntgen-Modus sieht man durch Wände (die Sichtkegel-Ansicht ist ein normales Bild).
## DURCHSICHTIGE RÄUME (Etappe 2): Steht das Ziel in einem gezeigten Untergrund-Raum (Keller, Tunnel) oder auf einer Brücke, zählt
## ein Treffer IM SELBEN Raum nicht – Tunnelwände und -decke (Kollision unter „Underground“), Annex-Platten, Deck, Brüstung und
## Rippen einer Brücke (LAYER_BUILDINGS) hielten sonst den Strahl auf eine Figur darin auf, die man sieht (der Boden ist
## aufgeschnitten, die Brücke offen). Der Körper wird für diesen einen Strahl ausgenommen und neu gefragt, höchstens
## SEE_THROUGH_SKIPS Mal. Ein Treffer AUSSERHALB des Raums (ein Haus davor) verdeckt weiter. Kosten: nur bei einem Treffer, und
## dann ein paar Kastentests – Ziele auf der Straße prüfen die Brücken gar nicht (_bridge_min_y).
func _visible(from: Vector3, point: Vector3) -> bool:
	if _vision != null and _vision.mode == _vision.XRAY:
		return true
	var query := PhysicsRayQueryParameters3D.create(from, point, Config.LAYER_BUILDINGS)
	var skip: Array[RID] = []
	if _combat != null:
		# das Haus unter der Maus ist Gitter: Seine Leute sind zu sehen (und zu wählen) – ebenso die Häuser, die einen Keller zeigen
		skip = _combat.hover_rids()
		if not _cellar_rids.is_empty():
			skip = skip.duplicate()
			skip.append_array(_cellar_rids)
		query.exclude = skip
	var space := _camera.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return true
	var room := _see_room_of(point)
	if room < 0:
		return false
	skip = skip.duplicate()   # combat.hover_rids ist die Liste von combat selbst – nie hineinschreiben
	for _i in SEE_THROUGH_SKIPS:
		# Kiosk eines Kellereingangs (passages.gd, meta "entrance") vor einer Figur UNTEN: Glasgehäuse auf dem Gehweg über der
		# offenen Grube – es verdeckt den Blick in den Keller nicht (Integrator Etappe 3)
		var collider: Variant = hit.get("collider")
		var kiosk_glass: bool = room < _see_rooms.size() and collider is Object and is_instance_valid(collider) \
			and (collider as Object).has_meta("entrance")
		if not kiosk_glass and not _see_room_has(room, hit["position"]):
			return false
		var rid: RID = hit["rid"]
		skip.append(rid)
		query.exclude = skip
		hit = space.intersect_ray(query)
		if hit.is_empty():
			return true
	return false


## Index des durchsichtigen Raums, in dem p liegt: erst die gezeigten Untergrund-Räume, dann die Brücken
## (Index _see_rooms.size() + i); -1 = keiner.
func _see_room_of(p: Vector3) -> int:
	for i in _see_rooms.size():
		if _in_turned_box(_see_rooms[i], p):
			return i
	if p.y >= _bridge_min_y:
		for i in _bridge_boxes.size():
			if _bridge_boxes[i].has_point(p):
				return _see_rooms.size() + i
	return -1


func _see_room_has(room: int, p: Vector3) -> bool:
	if room < _see_rooms.size():
		return _in_turned_box(_see_rooms[room], p)
	var i := room - _see_rooms.size()
	return i < _bridge_boxes.size() and _bridge_boxes[i].has_point(p)


## Liegt p im gedrehten Kasten {"c", "h", "cos", "sin"}? Drehung wie underground_view._box_ray (Gierwinkel um +Y, Basis
## Basis(UP, yaw)): lokal = Kehrwert der Basis angewandt auf p - c.
static func _in_turned_box(box: Dictionary, p: Vector3) -> bool:
	var c: Vector3 = box["c"]
	var h: Vector3 = box["h"]
	var cs: float = box["cos"]
	var sn: float = box["sin"]
	var d := p - c
	if absf(d.y) > h.y:
		return false
	return absf(cs * d.x - sn * d.z) <= h.x and absf(sn * d.x + cs * d.z) <= h.z


## Einmal an building_interiors.underground_changed hängen (combat.interiors steht erst nach dem Stadtbau).
func _hook_cellars() -> void:
	if _combat == null:
		return
	var interiors: Variant = _combat.get("interiors")
	if not (interiors is Object) or not (interiors as Object).has_signal("underground_changed"):
		return
	_cellar_hooked = true
	(interiors as Object).connect("underground_changed", _collect_cellars.bind(interiors))
	_collect_cellars(interiors)


func _collect_cellars(interiors: Object) -> void:
	_cellar_rids.clear()
	_see_rooms.clear()
	if not is_instance_valid(interiors):
		return
	for space: Dictionary in interiors.call("underground_spaces"):
		var room := _see_room_from(space)
		if not room.is_empty():
			_see_rooms.append(room)
		var entry: Variant = space.get("entry")
		if not (entry is Object):
			continue
		var body: Variant = (entry as Object).get("body")
		if body is CollisionObject3D and is_instance_valid(body):
			_cellar_rids.append((body as CollisionObject3D).get_rid())


## Gedrehter Kasten eines Untergrund-Raums (building_interiors.underground_spaces: center, half, yaw – Weltmaße, half.y deckt
## Fußboden bis Bodenhöhe), seitlich um SEE_ROOM_PAD, oben/unten um SEE_ROOM_PAD_Y größer. Fehlt half.y, gilt floor_y .. top_y.
## {} = unbrauchbar.
static func _see_room_from(space: Dictionary) -> Dictionary:
	var c_v: Variant = space.get("center")
	var h_v: Variant = space.get("half")
	var center := Vector3.ZERO
	var half := Vector3.ZERO
	if c_v is Vector3:
		center = c_v
	elif c_v is Vector2:
		center = Vector3((c_v as Vector2).x, 0.0, (c_v as Vector2).y)
	else:
		return {}
	if h_v is Vector3:
		half = h_v
	elif h_v is Vector2:
		half = Vector3((h_v as Vector2).x, 0.0, (h_v as Vector2).y)
	if half.y <= 0.0 and space.has("floor_y") and space.has("top_y"):
		var lo := float(space["floor_y"])
		var hi := float(space["top_y"])
		center.y = (lo + hi) / 2.0
		half.y = absf(hi - lo) / 2.0
	if half.x <= 0.0 or half.y <= 0.0 or half.z <= 0.0:
		return {}
	var yaw := float(space.get("yaw", 0.0))
	return {"c": center, "h": half + Vector3(SEE_ROOM_PAD, SEE_ROOM_PAD_Y, SEE_ROOM_PAD), "cos": cos(yaw), "sin": sin(yaw)}


## Brückenkästen neu lesen (passages.bridge_boxes, Welt-AABB je Brücke): größer um BRIDGE_SEE_PAD, nach oben um BRIDGE_SEE_UP.
## Ohne Register (alte Pfade, Editor) bleibt die Liste leer.
func _collect_bridges() -> void:
	_bridge_boxes.clear()
	_bridge_min_y = INF
	if passages == null or not is_instance_valid(passages) or not (passages as Object).has_method("bridge_boxes"):
		return
	var boxes: Variant = (passages as Object).call("bridge_boxes")
	if not (boxes is Array):
		return
	for box_v: Variant in boxes:
		if not (box_v is AABB):
			continue
		var box: AABB = box_v
		var grown := AABB(box.position - Vector3.ONE * BRIDGE_SEE_PAD,
			box.size + Vector3(2.0 * BRIDGE_SEE_PAD, 2.0 * BRIDGE_SEE_PAD + BRIDGE_SEE_UP, 2.0 * BRIDGE_SEE_PAD))
		_bridge_boxes.append(grown)
		_bridge_min_y = minf(_bridge_min_y, grown.position.y)


## Nächster ausgewählter Agent und ob ein Agent das Ziel mit gezogener Waffe treffen kann: in Reichweite und mit
## freiem Schussfeld (kein Gebäude, Objekt, Auto, Passant oder anderer Agent dazwischen).
func _range_info(target) -> Dictionary:
	# Ein OBJEKT hat kein global_position: Kisten, Tonnen und Poller leben als Instanz in einem MultiMesh
	# und haben gar keinen eigenen Knoten. Ihr Platz ist der Fußpunkt aus props.gd, gezielt wird auf die
	# Mitte des Trefferzylinders – genau dorthin, wohin auch die Kugel fliegt.
	var is_object := _is_prop(target)
	var pos: Vector3 = _prop_center(target) if is_object else (target.global_position if target is Node3D else target.node.global_position)
	var aim_point: Vector3 = pos
	if not is_object:
		aim_point = pos + Vector3.UP * (0.5 if not target is Node3D else (0.35 if target.is_down else 1.0))
	var nearest := INF
	var in_range := false
	var clear := false
	var armed := false
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive() or agent == target:
			continue
		var distance := Vector2(agent.global_position.x - pos.x, agent.global_position.z - pos.z).length()
		nearest = minf(nearest, distance)
		# weggesteckte Waffen zählen mit: der nächste Rechtsklick zieht sie
		var stats: Dictionary = WeaponStats.of(agent.weapon_name)
		if stats["kind"] in NO_ATTACK_KINDS:
			continue
		armed = true
		if distance > float(stats.get("range", 0.0)):
			continue
		in_range = true
		if _line_clear(agent, target, aim_point):
			clear = true
	return {"in_range": in_range, "clear": clear, "distance": nearest, "armed": armed}


## Freie Schusslinie vom Agenten zum Ziel? Nutzt dieselbe Trefferprüfung wie die Waffen (combat.gd: _trace).
func _line_clear(agent, target, aim_point: Vector3) -> bool:
	if _combat == null:
		return true
	var from: Vector3 = agent.global_position + Vector3.UP * 1.3
	var to_target := aim_point - from
	var length := to_target.length()
	if length < 0.3:
		return true
	var dir := to_target / length
	var hit: Dictionary = _combat._trace(from, dir, length + 0.5, agent)
	# Das Ziel selbst zählt nie als Hindernis - Figur, Auto ODER Objekt. Die drei Sorten werden hier
	# nebeneinander geprüft statt über "ist es ein Node3D": Ein Prop ist keins von beidem.
	# Eine MILITÄRSPINNE (spiders.gd) zählt nicht als Hindernis: Meist kreuzt nur eines ihrer langen Beine die Linie, und das
	# ist im nächsten Augenblick weitergestiegen – „blocked“ flackerte sonst bei jedem Schritt auf.
	var reaches: bool = hit["walker"] == target or hit["car"] == target or hit.get("prop") == target \
		or hit.get("spider") != null or not hit["hit"] or hit["distance"] >= length - 0.3
	return reaches and _combat._blocking_agent(from, aim_point, agent) == null


func _distance_line(target) -> Array:
	var range_info := _range_info(target)
	if range_info["distance"] == INF:
		return ["Distance", "no agent selected", COL_LABEL]
	var meters := "%d m" % roundi(range_info["distance"])
	# Bekehrbar: Die Entfernung ist kein Hindernis, der Agent geht hin. „zu weit“ wäre hier eine Lüge.
	if _persuade_state(target) == "ok":
		return ["Distance", meters + " – walks over", COL_PERSUADE]
	if _clone_state(target) == "ok":
		return ["Distance", meters + " – walks over", COL_CLONE]
	if _dissolve_state(target) == "ok":
		return ["Distance", meters + " – walks over", COL_DISSOLVE]
	if not range_info["armed"]:
		return ["Distance", meters + " – unarmed", COL_LABEL]
	if not range_info["in_range"]:
		return ["Distance", meters + " – too far", COL_OUT_OF_RANGE]
	if not range_info["clear"]:
		return ["Distance", meters + " – blocked", COL_OUT_OF_RANGE]
	return ["Distance", meters + " – clear shot", COL_IN_RANGE]


func _is_attackable(target) -> bool:
	if target is Node3D:
		# Eigene Agenten nicht. Gefolgsleute SCHON (seit 2026-09-26): Wer direkt auf einen zeigt, trifft ihn auch
		# (combat._spares_follower schont ihn nur bei Querschlägern).
		return not target.is_dead and not target.has_method("set_disguised")
	if _is_prop(target):
		return not target.destroyed  # auf Sachen darf man immer schießen: helles Fadenkreuz
	return target.occupants.is_empty()  # Autos – außer dem eigenen, in dem der Trupp sitzt


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	_draw_spider_bars()
	if _entrance >= 0 and (_cursor == Cursor.STAIRS_DOWN or _cursor == Cursor.STAIRS_UP):
		_draw_entrance()
	if _drop_target != null:
		_draw_drop_panel()
	if _radar != null:
		_draw_radar()
		return
	# TRAGPFEILER unter der Maus: eigene Tafel wie das Radar – sie verdrängt auch den Nahscan, die Maus zeigt ja auf den Pfeiler
	if not _pillar.is_empty() and _draw_pillar():
		return
	if _target == null:
		return
	var rect := _screen_rect(_target)
	if rect.size == Vector2.ZERO:
		return
	var info: Dictionary = _prop_info(_target) if _is_prop(_target) else (_person_info(_target) if _target is Node3D else _car_info(_target))
	# Bekannte (eigene Agenten, Polizei, Gefolge, Objekte) sofort; alle anderen nur so weit, wie gescannt wurde – eine
	# Person, die noch niemand gescannt hat, steht NICHT in _progress und ist verschlüsselt (0), nicht aufgedeckt.
	var progress: float = 1.0 if known_without_scan(_target) else _progress.get(_target_key, 0.0)
	var color: Color = info["color"]
	var frame_color := COL_SCAN.lerp(color, progress * progress) if progress < 1.0 else color
	frame_color = frame_color.lerp(Color.WHITE, _flash / FLASH_TIME)
	# Rahmen fährt beim Überfahren von außen heran
	var lock := 1.0 - ease(minf(1.0, _hover_time / LOCK_TIME), 0.4)
	_draw_brackets(rect.grow(4.0 + lock * 40.0), frame_color)
	# UNGESCANNT: eine Person, die gerade niemand scannt (Überfahren scannt nicht mehr, nur der Nahscan der Agenten).
	# Dann steht die Tafel ruhig verschlüsselt da – kein Sweep, kein „SCANNING TARGET“, kein Prozentbalken, der nie
	# weiterläuft (Prüfbefund 2026-09-26).
	var locked: bool = progress < 1.0 and _target is Node3D and not (_auto_target != null and _key_of(_auto_target) == _target_key)
	if progress < 1.0 and not locked:
		_draw_sweep(rect.grow(6.0), progress)
	_draw_panel(rect, info, color, frame_color, progress, locked)
	if _target is Node3D and progress >= 1.0:
		_draw_access(_target, rect)


## LEBENSBALKEN DER MILIZ-SPINNE (Nutzer 2026-10-05: „warum sehe ich keinen Lebensbalken bei der Spinne?“): Die Spinne
## (spiders.gd) ist weder Figur noch Auto noch Objekt und läuft darum nicht über die Zieltafel. Stattdessen trägt jede
## wache, lebende Spinne, die die Kamera sieht, ständig einen Balken über dem Rumpf – ein schwerer Gegner, den man im
## Gefecht im Blick behalten will. Darüber steht „MILITIA SPIDER“; die Füllung läuft von Grün über Gelb nach Rot.
## Den Verwalter holt sie sich über combat.spiders (main.gd setzt ihn dort), ohne eigenen Draht.
func _draw_spider_bars() -> void:
	if _combat == null or _camera == null:
		return
	var spiders = _combat.get("spiders")
	if spiders == null:
		return
	var font := get_theme_default_font()
	for s in spiders.spiders:
		if s.asleep or not spiders.alive(s):
			continue
		var node: Node3D = s.node
		if not node.is_visible_in_tree():
			continue
		var center: Vector3 = node.global_position
		if not (camera_sees(center + Vector3.UP * 0.6) or camera_sees(center + Vector3.DOWN * 0.6)):
			continue
		var rect := screen_box(center, spiders.screen_half(s))
		if rect.size == Vector2.ZERO:
			continue
		var ratio := clampf(float(s.health) / maxf(float(s.max_health), 1.0), 0.0, 1.0)
		var width := clampf(rect.size.x, SPIDER_BAR_WIDTH, SPIDER_BAR_WIDTH * 2.0)
		var at := Vector2(rect.get_center().x - width * 0.5, rect.position.y - SPIDER_BAR_LIFT)
		at.x = clampf(at.x, 6.0, maxf(size.x - width - 6.0, 6.0))
		at.y = clampf(at.y, 22.0, maxf(size.y - 12.0, 22.0))
		var fill := Color(1.0, 0.25, 0.2).lerp(Color(1.0, 0.85, 0.2), clampf(ratio * 2.0, 0.0, 1.0))
		if ratio > 0.5:
			fill = Color(1.0, 0.85, 0.2).lerp(Color(0.35, 1.0, 0.45), (ratio - 0.5) * 2.0)
		draw_rect(Rect2(at - Vector2(2.0, 2.0), Vector2(width + 4.0, SPIDER_BAR_HEIGHT + 4.0)), Color(0.0, 0.0, 0.0, 0.75))
		draw_rect(Rect2(at, Vector2(width, SPIDER_BAR_HEIGHT)), Color(0.25, 0.05, 0.05, 0.9))
		draw_rect(Rect2(at, Vector2(width * ratio, SPIDER_BAR_HEIGHT)), fill)
		_text(font, at + Vector2(0.0, -5.0), "MILITIA SPIDER", COL_HOSTILE, FONT_SIZE - 1)


## Die Häuser, die die gezeigte Person betreten darf: goldener Rahmen um jedes (soweit im Bild) mit seiner Kennung
## und eine feine Linie von der Person dorthin. Erst wenn die Tafel entschlüsselt ist – vorher weiß man es nicht.
func _draw_access(walker, person_rect: Rect2) -> void:
	var houses: Array = BuildingInteriors.access_of(walker)
	if houses.is_empty():
		return
	var font := get_theme_default_font()
	var view := Rect2(Vector2.ZERO, size).grow(-6.0)
	for entry in houses:
		var rect := screen_box(entry.body.global_position, entry.size / 2.0)
		if rect.size == Vector2.ZERO or not rect.intersects(view):
			continue
		var shown := rect.intersection(view)
		draw_line(person_rect.get_center(), shown.get_center(), Color(COL_ACCESS, 0.35), 1.0)
		draw_brackets(self, shown, Color(COL_ACCESS, 0.9), 3.0)
		var at := Vector2(clampf(shown.position.x + 8.0, 8.0, size.x - 190.0), clampf(shown.position.y + 20.0, 90.0, size.y - 12.0))
		_text(font, at, "ACCESS · BLDG " + BuildingInteriors.building_code(entry), COL_ACCESS, FONT_SIZE - 1)


## Bildschirmrechteck eines Ziels (Figur oder Auto). Öffentlich, weil der Kampfmodus (combat_mode.gd)
## seine Fraktionskästen an dieselbe Stelle setzt wie die Zielanzeige ihren Rahmen.
func screen_rect(target) -> Rect2:
	return _screen_rect(target)


## Freie Sicht von der Kamera auf einen Punkt (im Röntgen-Modus immer wahr) – ebenfalls für
## combat_mode.gd: Was hinter einem Haus steht, bekommt keinen Kasten.
func camera_sees(point: Vector3) -> bool:
	return _visible(_camera.global_position, point)


## Bildschirmrechteck um einen Quader (Mittelpunkt + Halbmaße) – für Ziele, die weder Figur noch Auto sind.
## combat_mode.gd markiert damit die fliegenden Polizeidrohnen.
func screen_box(center: Vector3, half: Vector3) -> Rect2:
	var rect := Rect2()
	var first := true
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner := center + Vector3(sx * half.x, sy * half.y, sz * half.z)
				if _camera.is_position_behind(corner):
					continue
				var screen := _camera.unproject_position(corner) * _screen_scale
				if first:
					rect = Rect2(screen, Vector2.ZERO)
					first = false
				else:
					rect = rect.expand(screen)
	return rect if not first else Rect2()


func _draw_brackets(rect: Rect2, color: Color) -> void:
	draw_brackets(self, rect, color)


## KELLEREINGANG unter der Maus: Klammern um die Tür (dieselben Ecken wie um ein Ziel) und darüber in Grün, was der Klick tut –
## „ENTER B1“, „ENTER TUNNEL“, „EXIT TO STREET“. Kein Feld, keine Tafel: Ein Kiosk hat nichts zu scannen, und der Text steht genau dort,
## wo man hinschaut. Die Höhe der Klammern kommt aus der Tür selbst (Fußpunkt bis ENTRANCE_DOOR_H), ihre Breite ist ein fester Anteil.
func _draw_entrance() -> void:
	if _entrance < 0 or _entrance >= _entrance_spots.size() or _camera == null:
		return
	var spot: Vector3 = _entrance_spots[_entrance]
	var top := spot + Vector3.UP * ENTRANCE_DOOR_H
	if _camera.is_position_behind(spot) or _camera.is_position_behind(top):
		return
	var foot := _camera.unproject_position(spot) * _screen_scale
	var head := _camera.unproject_position(top) * _screen_scale
	var tall := maxf(absf(foot.y - head.y), 14.0)
	var rect := Rect2(Vector2(foot.x - tall * 0.32, minf(foot.y, head.y)), Vector2(tall * 0.64, tall))
	_draw_brackets(rect.grow(3.0), COL_ENTRANCE)
	var font := get_theme_default_font()
	var hint: String = _entrance_hints[_entrance] if _entrance < _entrance_hints.size() else HINT_ENTER
	var width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	_text(font, Vector2(rect.get_center().x - width / 2.0, rect.position.y - 9.0), hint, COL_ENTRANCE, FONT_SIZE)


## Liegende Waffe unter der Maus: Sinnbild, Name und Restmunition unten rechts. Ein Rahmen um die Waffe
## selbst wäre am Boden kaum zu sehen – ein festes Feld am Bildrand liest man sofort, ohne den Blick vom
## Zeiger zu nehmen. Die Sinnbilder sind die kleinen Symbole der Original-Ausrüstungsleiste (30 x 9 px),
## vierfach vergrößert und hart skaliert (texture_filter NEAREST, in _init gesetzt).
func _draw_drop_panel() -> void:
	var id: String = _drop_target.weapon_id
	if Cargo.has(id):
		_draw_cargo_panel(id)
		return
	if not _drop_icons.has(id):
		_drop_icons[id] = TextureLoader.load_texture(Weapons.SMALL_ICON_DIR + id + ".png")
	var icon: Texture2D = _drop_icons[id]
	var font := get_theme_default_font()
	var label := Weapons.display_name(id).to_upper()
	# Waffen ohne Munition (Klinge des Molecular Dissolvers): nichts zu zählen
	var ammo := "%d ROUNDS" % int(_drop_target.ammo) if WeaponStats.full_ammo(id) > 0 else "MELEE"
	var icon_size := Vector2.ZERO
	if icon != null:
		icon_size = Vector2(icon.get_width(), icon.get_height()) * DROP_ICON_SCALE
	var text_width := maxf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x,
		font.get_string_size(ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var inner := Vector2(maxf(icon_size.x, text_width), icon_size.y + 34.0)
	var box := Rect2(Vector2(size.x - DROP_PANEL_MARGIN.x - inner.x - 16.0,
		size.y - DROP_PANEL_MARGIN.y - inner.y - 12.0), inner + Vector2(16.0, 12.0))
	draw_rect(box, COL_DROP_PANEL)
	draw_rect(box, COL_DROP_EDGE, false, 1.0)
	var at := box.position + Vector2(8.0, 6.0)
	if icon != null:
		draw_texture_rect(icon, Rect2(at, icon_size), false)
	var text_y := at.y + icon_size.y + 14.0
	draw_string(font, Vector2(at.x, text_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COL_DROP_EDGE)
	draw_string(font, Vector2(at.x, text_y + 15.0), ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT)


## Liegender MISSIONSGEGENSTAND (cargo.gd): dieselbe Tafel an derselben Stelle, aber ohne Munition und ohne Waffen-Sinnbild (für die
## Koffer gibt es keine Original-Grafik). Oben das gezeichnete Koffer-Sinnbild in der Höhe der Waffen-Sinnbilder, damit die Tafel
## ihre Form behält; darunter Name, „MISSION ITEM“ und was der Klick tut – aufgehoben wird wie eine Waffe (Zeiger PICKUP).
func _draw_cargo_panel(id: String) -> void:
	var font := get_theme_default_font()
	var label := Cargo.display_name(id).to_upper()
	var kind := "MISSION ITEM"
	var hint := "CLICK: PICK UP"
	var text_width := maxf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x,
		maxf(font.get_string_size(kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x))
	var icon_size := Vector2(30.0, 9.0) * DROP_ICON_SCALE   # Maß der Waffen-Sinnbilder (30 x 9 px, vergrößert)
	var inner := Vector2(maxf(icon_size.x, text_width), icon_size.y + 49.0)
	var box := Rect2(Vector2(size.x - DROP_PANEL_MARGIN.x - inner.x - 16.0,
		size.y - DROP_PANEL_MARGIN.y - inner.y - 12.0), inner + Vector2(16.0, 12.0))
	draw_rect(box, COL_DROP_PANEL)
	draw_rect(box, COL_DROP_EDGE, false, 1.0)
	var at := box.position + Vector2(8.0, 6.0)
	draw_cargo_icon(self, Rect2(at + Vector2(0.0, 2.0), Vector2(icon_size.x, icon_size.y - 4.0)), id, COL_CARGO)
	var text_y := at.y + icon_size.y + 14.0
	draw_string(font, Vector2(at.x, text_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, COL_DROP_EDGE)
	draw_string(font, Vector2(at.x, text_y + 15.0), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_LABEL)
	draw_string(font, Vector2(at.x, text_y + 30.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT)


## SINNBILD EINES MISSIONSGEGENSTANDS (cargo.gd), in rect eingepasst und dort mittig: Koffer von der Seite (Körper im Seitenverhältnis
## des Katalogs, Deckelfuge, Griffbügel, Statusdiode in seiner Leuchtfarbe) bzw. der Datenkern als stehender Zylinder mit Kappen und
## Leuchtring. Gezeichnet statt geladen – es gibt keine Grafik dafür. Statisch wie draw_brackets: Das Kärtchen in der Agentenkachel
## (agent_panel.gd) zeigt dasselbe Bild.
static func draw_cargo_icon(canvas: CanvasItem, rect: Rect2, cargo_id: String, color: Color) -> void:
	var spec: Dictionary = Cargo.CARGO.get(cargo_id, Cargo.CARGO["briefcase"])
	var glow: Color = spec.get("glow", Color(0.0, 0.0, 0.0, 0.0))
	var dims: Vector3 = spec.get("size", Vector3(0.1, 0.32, 0.44))
	var center := rect.get_center()
	var line := maxf(1.0, rect.size.y * 0.08)
	var seam := color.darkened(0.65)
	if not bool(spec.get("handle", true)):
		# Datenkern: stehender Zylinder (Dicke X : Höhe Y), breitere Kappen oben und unten, Leuchtring in der Mitte
		var core_h := rect.size.y
		var core_w := minf(core_h * dims.x / dims.y * 1.6, rect.size.x)
		var core := Rect2(center - Vector2(core_w, core_h) * 0.5, Vector2(core_w, core_h))
		canvas.draw_rect(core.grow_individual(-line, 0.0, -line, 0.0), color)
		for y: float in [core.position.y, core.end.y - line * 1.6]:
			canvas.draw_rect(Rect2(core.position.x, y, core.size.x, line * 1.6), color.lightened(0.25))
		if glow.a > 0.0:
			canvas.draw_rect(Rect2(core.position.x + line, center.y - line, core.size.x - line * 2.0, line * 2.0), glow)
		return
	# Koffer: Länge Z zu Höhe Y aus dem Katalog, der Griff nimmt oben knapp ein Viertel der Höhe
	var handle_h := rect.size.y * 0.24
	var body_h := rect.size.y - handle_h
	var body_w := body_h * dims.z / dims.y
	if body_w > rect.size.x:
		body_h *= rect.size.x / body_w
		handle_h *= rect.size.x / body_w
		body_w = rect.size.x
	var top := center.y - (body_h + handle_h) * 0.5 + handle_h
	var body := Rect2(center.x - body_w * 0.5, top, body_w, body_h)
	canvas.draw_rect(body, color)
	canvas.draw_line(Vector2(body.position.x, top + body_h * 0.3), Vector2(body.end.x, top + body_h * 0.3), seam, line)
	var grip := body_w * 0.18
	canvas.draw_polyline(PackedVector2Array([Vector2(center.x - grip, top), Vector2(center.x - grip, top - handle_h + line * 0.5),
		Vector2(center.x + grip, top - handle_h + line * 0.5), Vector2(center.x + grip, top)]), color, line)
	if glow.a > 0.0:
		var diode := maxf(2.0, body_h * 0.16)
		canvas.draw_rect(Rect2(body.end.x - body_w * 0.22 - diode, top + body_h * 0.55, diode * 2.0, diode), glow)


## Rahmen aus vier Ecken, leicht pulsierend. Statisch und mit Zeichenfläche, damit der Kampfmodus GENAU
## denselben Rahmen zeichnet: Die Fraktionskennzeichnung soll aussehen wie ein Ziel unter der Maus.
static func draw_brackets(canvas: CanvasItem, rect: Rect2, color: Color, thick := 4.0) -> void:
	var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.008) * 2.0
	rect = rect.grow(pulse)
	var arm := clampf(minf(rect.size.x, rect.size.y) * 0.3, 6.0, 16.0)
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var directions := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for pass_index in 2:
		var width := thick if pass_index == 0 else thick * 0.5
		var c := Color(0, 0, 0, 0.7) if pass_index == 0 else color
		for i in 4:
			var corner: Vector2 = corners[i]
			var d: Vector2 = directions[i]
			canvas.draw_line(corner, corner + Vector2(d.x * arm, 0.0), c, width)
			canvas.draw_line(corner, corner + Vector2(0.0, d.y * arm), c, width)


## Scan auf dem Bildschirm: feine Scanlinien über dem Ziel und eine helle Linie mit Nachleuchten, die hinunter und
## wieder hinauf wischt.
func _draw_sweep(rect: Rect2, progress: float) -> void:
	var y := rect.position.y
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(COL_SCAN, 0.08), 1.0)
		y += 3.0
	var sweep := _sweep(progress)
	var line_y := lerpf(rect.position.y, rect.end.y, sweep)
	var trail := -1.0 if fmod(progress * 2.0, 2.0) < 1.0 else 1.0  # Nachleuchten hinter der Bewegung
	for k in 10:
		var ty := line_y + trail * k * 2.0
		if ty >= rect.position.y and ty <= rect.end.y:
			draw_line(Vector2(rect.position.x, ty), Vector2(rect.end.x, ty), Color(COL_SCAN, 0.4 * (1.0 - k / 10.0)), 2.0)
	draw_line(Vector2(rect.position.x - 6.0, line_y), Vector2(rect.end.x + 6.0, line_y), Color(0.85, 1.0, 1.0), 2.0)


## 0 -> 1 -> 0 über den Scan: hinunter und wieder hinauf.
static func _sweep(progress: float) -> float:
	return 1.0 - absf(fmod(progress * 2.0, 2.0) - 1.0)


## Anteil t (0..1) eines Abschnitts von from bis to im Scan-Fortschritt.
static func _stage(progress: float, from: float, to: float) -> float:
	return clampf((progress - from) / (to - from), 0.0, 1.0)


## Text "entschlüsseln": vorn schon lesbar, der Rest flackert als Zufallszeichen (bei Kennungen: Hex-Ziffern).
static func _decrypt(text: String, t: float, salt: int, glyphs: String = SCAN_GLYPHS) -> String:
	if t >= 1.0:
		return text
	if t <= 0.0:
		return ""
	var shown := int(text.length() * t)
	var result := text.substr(0, shown)
	var tick := int(Time.get_ticks_msec() / 60)
	for i in range(shown, text.length()):
		if text[i] == " ":
			result += " "
		else:
			var h := hash(Vector3i(i, tick, salt))
			result += glyphs[absi(h) % glyphs.length()]
	return result


## locked: ungescannt und niemand scannt – ruhig verschlüsselt (siehe _draw). Zeilen mit einem vierten Eintrag true
## (Handlungshinweise wie „Right-click: DISSOLVE“, die Entfernung) sind immer lesbar: Sie beschreiben den eigenen
## Trupp, nicht das Ziel. Ein FÜNFTER Eintrag (Vector2, Bildschirmrichtung) zeichnet einen kleinen Pfeil hinter den Wert
## (Tragpfeiler: „THIS WAY“).
## info["fixed"] (Radar, Tragpfeiler): Die Tafel gehört nicht zu _target – keine Entfernungszeile anhängen. Sonst hing beim Radar
## bzw. Pfeiler unter der Maus die Entfernung des Nahscan-Ziels (_target, eine Person) an der fremden Tafel.
func _draw_panel(target_rect: Rect2, info: Dictionary, color: Color, frame_color: Color, progress: float,
		locked := false) -> void:
	var font := get_theme_default_font()
	var lines: Array = info["lines"].duplicate()
	if _target != null and not bool(info.get("fixed", false)) and _is_attackable(_target):
		lines.append(_distance_line(_target) + [true])
	var height := 12.0 + LINE_HEIGHT * 2.2 + 14.0 + lines.size() * LINE_HEIGHT + (8.0 if progress < 1.0 and not locked else 0.0)
	var pos := Vector2(target_rect.end.x + 18.0, target_rect.position.y - 6.0)
	if pos.x + PANEL_WIDTH > size.x - 8.0:
		pos.x = target_rect.position.x - 18.0 - PANEL_WIDTH
	pos.y = clampf(pos.y, 72.0, size.y - height - 40.0)
	var panel := Rect2(pos, Vector2(PANEL_WIDTH, height))
	# Verbindungslinie zum Ziel
	var anchor := Vector2(target_rect.end.x + 4.0 if panel.position.x > target_rect.end.x else target_rect.position.x - 4.0,
		target_rect.position.y + 6.0)
	var panel_anchor := Vector2(panel.position.x if panel.position.x > target_rect.end.x else panel.end.x, panel.position.y + 14.0)
	draw_line(anchor, panel_anchor, Color(frame_color, 0.8), 1.0)
	draw_rect(panel, COL_PANEL)
	draw_rect(panel, Color(frame_color, 0.9), false, 1.0)
	draw_rect(Rect2(panel.position, Vector2(3.0, panel.size.y)), frame_color)

	var x := panel.position.x + 10.0
	var y := panel.position.y + 18.0
	var salt := _target_key
	# Titel: während des Scans zuerst "SCANNE ZIEL", dann entschlüsselt sich die Kennung (flackert in Hex-Ziffern)
	var title_t := _stage(progress, 0.12, 0.45)
	if title_t <= 0.0 and locked:
		_text(font, Vector2(x, y), "UNSCANNED", COL_SCAN, FONT_SIZE + 1)
	elif title_t <= 0.0:
		var dots := ".".repeat(int(Time.get_ticks_msec() / 250) % 4)
		_text(font, Vector2(x, y), "SCANNING TARGET" + dots, COL_SCAN, FONT_SIZE + 1)
	else:
		var glyphs: String = Names.HEX_DIGITS if info.get("hex_title", false) else SCAN_GLYPHS
		# Lange Titel („Power Distributor · BLOCK -1,0“ maß 220 px bei 180 px Platz, Integration 2026-10-13): kleiner, bis er passt
		var title_size := FONT_SIZE + 2
		while title_size > FONT_SIZE - 2 and font.get_string_size(String(info["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1,
				title_size).x > PANEL_WIDTH - 20.0:
			title_size -= 1
		_text(font, Vector2(x, y), _decrypt(info["title"], title_t, salt, glyphs), color, title_size)
	y += LINE_HEIGHT
	_text(font, Vector2(x, y), _decrypt(info["subtitle"], _stage(progress, 0.3, 0.55), salt + 1), COL_LABEL, FONT_SIZE - 1)
	y += LINE_HEIGHT * 0.7
	# Balken (Leben bzw. Panzerung) füllt sich
	var ratio: float = clampf(info["bar"], 0.0, 1.0) * _stage(progress, 0.42, 0.7)
	var bar := Rect2(Vector2(x, y), Vector2(PANEL_WIDTH - 20.0, 6.0))
	draw_rect(bar, Color(0.15, 0.05, 0.08))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(1.0, 0.2, 0.3).lerp(Color(0.3, 1.0, 0.5), ratio))
	y += 14.0 + LINE_HEIGHT * 0.6
	# Zeilen nacheinander, passend verteilt auf den Rest des Scans (egal wie viele Zeilen)
	var span := 0.36 / maxf(1.0, lines.size())
	for i in lines.size():
		var line: Array = lines[i]
		var always: bool = line.size() > 3 and bool(line[3])
		var t := 1.0 if progress >= 1.0 or always else _stage(progress, 0.52 + i * span, 0.64 + i * span)
		if t <= 0.0:
			draw_rect(Rect2(Vector2(x, y - 8.0), Vector2(60.0 + (i * 23) % 50, 3.0)), Color(COL_SCAN, 0.15))
		else:
			_text(font, Vector2(x, y), _decrypt(line[0], minf(1.0, t * 2.0), salt + 10 + i), COL_LABEL, FONT_SIZE - 1)
			var value_color: Color = line[2] if line.size() > 2 else COL_TEXT
			_text(font, Vector2(x + 86.0, y), _decrypt(line[1], t, salt + 20 + i), value_color, FONT_SIZE - 1)
			if line.size() > 4 and line[4] is Vector2 and t >= 1.0:
				var arrow_dir: Vector2 = line[4]
				if arrow_dir != Vector2.ZERO:
					var value_w := font.get_string_size(String(line[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 1).x
					_draw_mini_arrow(Vector2(x + 86.0 + value_w + 14.0, y - 4.0), arrow_dir.normalized(), value_color)
		y += LINE_HEIGHT
	if progress < 1.0 and not locked:
		# Scan-Fortschritt am unteren Rand
		var scan_bar := Rect2(Vector2(x, panel.end.y - 9.0), Vector2(PANEL_WIDTH - 20.0, 3.0))
		draw_rect(scan_bar, Color(COL_SCAN, 0.15))
		draw_rect(Rect2(scan_bar.position, Vector2(scan_bar.size.x * progress, 3.0)), COL_SCAN)
		_text(font, Vector2(panel.end.x - 38.0, panel.position.y + 18.0), "%d %%" % roundi(progress * 100.0), COL_SCAN, FONT_SIZE - 2)


func _text(font: Font, pos: Vector2, text: String, color: Color, font_size: int) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Bildschirm-Rechteck des Ziels aus den Ecken seiner Weltbox.
func _screen_rect(target) -> Rect2:
	var points: Array[Vector3] = []
	if target is Node3D:
		var feet: Vector3 = target.global_position
		var top: Vector3 = feet + Vector3.UP * float(target.body_height)
		var head: Node3D = target.rig.get("head") if not target.rig.is_empty() else null
		# Ein abgetrennter Kopf (gore.gd) kann Meter weit weg liegen – dann spannte er den Rahmen über die Straße
		if target.is_down and head != null and head.global_position.distance_to(feet) < 2.5:
			top = head.global_position
		for p: Vector3 in [feet, top]:
			for dx: float in [-0.35, 0.35]:
				for dz: float in [-0.35, 0.35]:
					points.append(p + Vector3(dx, 0.0, dz))
		if target.is_down:
			points.append(feet + Vector3.UP * 0.4)
	elif _is_prop(target):
		# Objekt: der Trefferzylinder aus props.gd, als Quader über dem Fußpunkt. Genau das Maß, mit dem
		# auch die Kugel prüft – der Rahmen umschließt also, was man trifft, und nicht das Sichtbare
		# (eine Laterne ist 4,2 m hoch, ihr Mast aber dünn).
		var foot: Vector3 = target.position
		var radius: float = target.radius
		var height: float = target.height
		for y: float in [0.0, height]:
			for dx: float in [-radius, radius]:
				for dz: float in [-radius, radius]:
					points.append(foot + Vector3(dx, y, dz))
	else:
		var xform: Transform3D = target.node.global_transform
		# Höhe des Modells (SW-Transporter 2,57 m) statt fest 1,3 – sonst ragte das halbe Dach aus dem Rahmen
		var top := float(VehicleBuilder.TYPES.get(target.get("type_name"), {}).get("height", 1.3))
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				for y: float in [0.0, top]:
					points.append(xform * Vector3(sx * target.half_width, y, sz * target.half_length))
	var rect := Rect2()
	var first := true
	for p in points:
		if _camera.is_position_behind(p):
			continue
		var screen := _camera.unproject_position(p) * _screen_scale
		if first:
			rect = Rect2(screen, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(screen)
	return rect if not first else Rect2()


# ==============================================================================
#  INHALT
# ==============================================================================

func _person_info(walker: Node3D) -> Dictionary:
	var is_agent: bool = walker.has_method("set_disguised")
	var female: bool = walker.female
	var status: Array[String] = []
	var title := ""
	var subtitle := ""
	var arms := ""
	var arms_label := "Weapon"
	var bar := 0.0
	var attention := ""
	var follower := false   # bekehrt: folgt dem Trupp (persuaded_by)
	var follows := ""       # wem er folgt – eigene Zeile, siehe unten
	var disguise := ""      # Agent im geklonten Körper: als wen, wie lange noch
	if is_agent:
		title = "Agent %d" % walker.number
		subtitle = "ID " + Names.agent_id(walker.number, int(walker.get("owner_player")) if walker.get("owner_player") != null else 1)
		var weapon: Dictionary = Weapons.WEAPONS.get(walker.weapon_name, {})
		arms = weapon.get("name", "none")
		if not weapon.is_empty() and not walker.weapon_drawn:
			arms_label = "Holstered"
		bar = walker.health / walker.max_health
		if walker.disguise_time > 0.0:
			status.append("disguised")
			# Als wen? Rolle des Vorbilds und Restzeit (Clone Shield, agent.wear_clone) – kurz, die Wertespalte ist eng.
			# Clone Shield und Start als Klon mit Dauer 0 halten bis zum Treffer (agent.disguise_open_ended): "until hit".
			if String(walker.clone_role) != "":
				var names: Array = ROLE_NAMES.get(walker.clone_role, ["Person", "Person"])
				var who: String = names[1 if walker.clone_female else 0]
				# Im Körper eines Technikers (agent.clone_trade, Nutzer 2026-10-13): Der Beruf ist das, worauf es ankommt – so
				# getarnt meldet niemand die Arbeit am Stromkasten (power_orders.disguised_as_technician)
				if str(walker.get("clone_trade")) == TRADE_TECHNICIAN:
					who = "Technician"
				if walker.has_method("disguise_open_ended") and bool(walker.disguise_open_ended()):
					disguise = "%s UNTIL HIT" % who
				else:
					disguise = "%s %d s" % [who, ceili(walker.disguise_time)]
		if notoriety != null and not walker.is_dead:
			attention = "%d %% – %s" % [roundi(notoriety.level(walker)), notoriety.stage_name(notoriety.stage(walker))]
	else:
		# Keine Namen mehr: Jede Person ist eine Hex-Kennung (names.gd). Figuren einer Mission tragen die Kennung aus
		# dem Missionseditor – dieselbe, die Briefing, Ziele und Regeln nennen („ELIMINATE 3F9A“).
		# Saat = stabile Netz-ID (Names.seed_of, Multiplayer Stufe 0, 2026-11-17), ohne ID wie bisher die Objekt-ID
		title = "ID " + (String(walker.get_meta("mission_unit")) if walker.has_meta("mission_unit") 			else Names.person_id(Names.seed_of(walker)))
		var role_names: Array = ROLE_NAMES.get(walker.role, ["Person", "Person"])
		subtitle = role_names[1 if female else 0]
		if walker.role == Config.ROLE_RIVAL_AGENT and not PlayerFaction.is_default():
			subtitle = "EuroCorp Agent"   # für die Kirche und die Unguided sind die fremden Agenten EuroCorp
		# TECHNIKER (Meta "trade", power_repair: Reparaturtrupps und Wartungsrunden, Nutzer 2026-10-13): Der Spieler muss einen
		# FINDEN, um ihn zu klonen – getarnt als Techniker meldet niemand die Arbeit am Stromkasten. Darum steht der Beruf im
		# Titel („Technician · 3F9A“); der Zivilist heißt darunter nach seiner Arbeit, der Mann einer Zentrale behält seine Rolle
		# (die entscheidet, wen ein Klon von ihm täuscht).
		if walker.has_meta("trade") and str(walker.get_meta("trade")) == TRADE_TECHNICIAN:
			title = "Technician · " + title.substr(3)   # "ID 3F9A" -> "Technician · 3F9A"
			if walker.role == Config.ROLE_CIVILIAN:
				subtitle = "Power Maintenance"
		var weapon: Dictionary = Weapons.WEAPONS.get(walker.weapon_name, {})
		arms = weapon.get("name", "none")
		bar = walker.health / walker.max_health
		follower = walker.persuaded_by != null
		if follower:
			# persuaded_by ist immer ein lebender Agent: der, der ihn bekehrt hat (stirbt er, übernimmt ein anderer). Wem der
			# Gefolgsmann folgt, steht in einer eigenen Zeile – „bekehrt – folgt dem Trupp (Agent 2)“ lief in
			# einer Zeile über den Rand der Tafel hinaus.
			var converting = walker.get("convert_time")
			status.append("being persuaded" if converting != null and float(converting) > 0.0 else "persuaded")
			var lead = walker.persuaded_by
			if is_instance_valid(lead) and lead.get("number") != null:
				follows = "Agent %d" % int(lead.number)
			else:
				follows = "Agent"
		elif walker.panic_time > 0.0:
			status.append("panicking")
		if _combat != null and _combat.clone_orders != null and _combat.clone_orders.is_scanning(walker):
			status.push_front("being scanned")
		if walker.drained:
			status.append("exhausted")
		if walker.time_warp < 0.9:
			status.append("slow motion")   # in einer Zeitblase des Chromotap (time_bubbles.gd)
		if npc_combat != null:
			var fight: String = npc_combat.describe(walker)
			if fight != "":
				status.push_front(fight)
		var pause := BreakRoles.status_text(walker)   # in der Pause statt „on guard“ des Trupps
		if pause != "":
			status.push_front(pause)
		elif walker.has_meta("squad_status") and not walker.in_combat:
			status.push_front(walker.get_meta("squad_status"))
	if walker.is_dead:
		status = ["burned" if walker.has_meta("charred") else ("blown apart" if walker.has_meta("gibbed") else "dead")]
		bar = 0.0
	else:
		if walker.is_down:
			status.append("down")
		if _combat != null and _combat._burning.has(walker):
			status.append("burning")
		if walker.hands_up:
			status.append("hands up")
	if status.is_empty():
		status.append("moving" if walker.velocity.length() > 0.3 else "waiting")
	# Gefolgsleute tragen die Farbe der eigenen Seite (Kampfmodus und Minikarte zeigen sie ebenso grün) – und mit ihnen die
	# Verbündeten der Spielerfraktion, solange sie den Trupp nicht selbst angreifen.
	var friend: bool = is_agent or follower or (player_ally(walker) and not _attacks_squad(walker))
	var color := COL_DEAD if walker.is_dead else (COL_FRIEND if friend else COL_HOSTILE)
	var faction: String = _faction_label(walker, is_agent, follower)
	var lines: Array = [
		["Faction", faction],
		["Health", "%d %%" % roundi(bar * 100.0)],
		[arms_label, arms],
		["Status", ", ".join(status)],
	]
	if attention != "":
		lines.insert(2, ["Notoriety", attention])
	# MISSIONSGEGENSTAND in der Hand (agent.cargo, Nutzer 2026-10-12): direkt unter der Waffe, also vor „Status“ (das bleibt immer die
	# letzte Zeile). Bei mehreren der erste und die Zahl der übrigen, wie bei „Access“.
	if is_agent and not walker.is_dead:
		var carried: Variant = walker.get("cargo")
		if carried is Array and not (carried as Array).is_empty():
			var entries: Array = carried
			var first: Dictionary = entries[0]
			var text := Cargo.short_name(String(first.get("id", "")))
			if entries.size() > 1:
				text += " +%d" % (entries.size() - 1)
			lines.insert(lines.size() - 1, ["Carrying", text, COL_CARGO])
	if follows != "" and not walker.is_dead:
		lines.insert(1, ["Follows", follows, COL_FRIEND])
	if disguise != "" and not walker.is_dead:
		lines.insert(1, ["Clone", disguise, COL_CLONE])
	# ZUTRITT (Nutzerwunsch 2026-09-27): welche Häuser diese Person betreten darf – Editor (BUILDING ACCESS), Bewohner,
	# Leute einer Zentrale; ein Agent im Klon trägt den Zutritt seines Vorbilds. Die Häuser rahmt _draw_access ein.
	if not walker.is_dead:
		var houses: Array = BuildingInteriors.access_of(walker)
		if not houses.is_empty():
			var text := "BLDG " + BuildingInteriors.building_code(houses[0])
			if houses.size() > 1:
				text += " +%d" % (houses.size() - 1)
			lines.insert(1, ["Access", text, COL_ACCESS])
		# EIGENTÜMER (Nutzer 2026-10-25: „zeig mir wer die besitzer sind“, eigenes HQ): Bewohner eines Hauses – er muss tot oder bekehrt
		# sein, bevor dort ein HQ entstehen kann
		if walker.has_meta("owner_of") and walker.get("persuaded_by") == null:
			lines.insert(1, ["Owner", "BLDG %s" % String(walker.get_meta("owner_of")), COL_OWNER])
	# Was ein Rechtsklick mit dem Persuadertron hier täte – oder warum er es nicht tut. Ganz oben, wie
	# „Linksklick: EINSTEIGEN“ beim Auto: Es ist die eine Zeile, die man vor dem Klick lesen will.
	if not is_agent and not walker.is_dead:
		match _persuade_state(walker):
			"ok":
				lines.push_front(["Right-click", "PERSUADE", COL_PERSUADE])
			"hard":
				lines.push_front(["Persuade", "Strong-willed (P2)", COL_OUT_OF_RANGE])
			"full":
				lines.push_front(["Persuade", "Followers full (%d)" % int(_combat.follower_limit()), COL_OUT_OF_RANGE])
		if _dissolve_state(walker) == "ok":
			lines.push_front(["Right-click", "DISSOLVE", COL_DISSOLVE, true])
		match _clone_state(walker):
			"ok":
				lines.push_front(["Right-click", "CLONE", COL_CLONE, true])
			"empty":
				lines.push_front(["Clone", "Shield empty", COL_OUT_OF_RANGE, true])
	var info := {"title": title, "subtitle": subtitle, "bar": bar, "color": color, "lines": lines, "hex_title": not is_agent}
	if is_agent and Squads.is_multi():
		_net_agent_info(walker, info)   # Multiplayer Stufe 4 (2026-11-18): fremder Agent – Farbe, Fraktion, Spieler
	return info


## Zeile „Faction“ der Personentafel. Die eigenen Agenten tragen den Namen ihrer Seite (vorher hieß der Spieler namenlos
## „Syndicate“), die fremden Agenten heißen wie in PlayerFaction.rival_label: Wer selbst EuroCorp ist, trifft auf ein
## rivalisierendes Syndikat – für die Kirche und die Unguided SIND sie EuroCorp. Verbündete behalten ihren Fraktionsnamen;
## dass sie auf der eigenen Seite stehen, zeigt die grüne Tafel (ein Zusatz liefe bei „Church of the New Epoch“ über den Rand).
func _faction_label(walker, is_agent: bool, follower: bool) -> String:
	var side := PlayerFaction.sanitize(PlayerFaction.current)
	if is_agent:
		return str(PLAYER_FACTION_NAMES.get(side, "EuroCorp"))
	if follower:
		return "Followers"
	if walker.role == Config.ROLE_RIVAL_AGENT:
		return "Rival Syndicate" if PlayerFaction.is_default(side) else "EuroCorp"
	return str(FACTIONS.get(walker.role, "unknown"))


## Greift diese Figur gerade den Trupp an (einen Agenten oder Gefolgsmann)? Ein gereizter Verbündeter ist kein Freund mehr –
## seine Tafel wird wieder rot.
func _attacks_squad(walker) -> bool:
	if npc_combat == null:
		return false
	var target = npc_combat.target_of(walker)
	if target == null or not is_instance_valid(target):
		return false
	return target.has_method("set_disguised") or target.get("persuaded_by") != null


## OBJEKT unter der Maus (props.gd: Prop). Die Tafel steht sofort – ohne Scan, ohne Scanring, ohne
## entschlüsselnde Werte (known_without_scan). Ein 1,6-Sekunden-Scan auf eine Mülltonne wäre albern.
## Gezeigt wird, was für den Schuss zählt: was es ist, wie viel es noch aushält, ob es brennen kann und
## ob es gerade brennt.
func _prop_info(prop) -> Dictionary:
	if power_orders != null and is_instance_valid(power_orders) and power_orders.is_power_prop(prop):
		return _power_info(prop)
	var kind: String = prop.kind
	var art: Dictionary = Props.KINDS.get(kind, {})
	# BRENNBARKEIT STEHT IM OBJEKT, nicht im Katalog: Ein Möbelstück kennt sie über sein Material
	# (add_furniture setzt sie je Stück), und KINDS["furniture"]["flammable"] ist deshalb immer false.
	# Vorher stand über einem brennenden Sofa "nicht brennbar".
	var flammable: bool = bool(prop.flammable)
	# Maßstab des Balkens: props.gd führt nur den Restwert (siehe _prop_full).
	var full: float = art.get("health", 0.0)
	_prop_full = maxf(maxf(_prop_full, full), float(prop.health))
	var bar: float = clampf(float(prop.health) / maxf(_prop_full, 0.01), 0.0, 1.0)
	var status: Array[String] = []
	if prop.burning:
		status.append("burning")
	if bar >= 0.999:
		status.append("intact")
	elif bar > 0.0:
		status.append("damaged")
	var lines: Array = [
		["Condition", "%d %%" % roundi(bar * 100.0)],
		["Property", "flammable" if flammable else "not flammable", COL_FLAMMABLE if flammable else COL_TEXT],
		["Status", ", ".join(status)],
	]
	return {"title": KIND_NAMES.get(kind, "Object"), "subtitle": "Furniture" if kind == "furniture" else "Street furniture",
		"bar": bar, "color": COL_OBJECT, "lines": lines}


## Tafel eines STROMKASTENS bzw. STROMVERTEILERS (Nutzer 2026-10-13): „Power Box · BLDG 3F9A“ / „Power Distributor · BLOCK 2,-1“,
## Zustand ON/OFF/DESTROYED in seiner Farbe, was er versorgt, der Arbeitsstand am Kasten (power_repair: abschalten bzw. reparieren in
## Prozent, wer gerade dran ist oder „paused“) und was der Rechtsklick tut (power_orders.action_for – dieselbe Frage wie Zeiger und Klick).
func _power_info(prop) -> Dictionary:
	var kind: String = prop.kind
	var record: Variant = PowerRepair.record_of(prop)
	var state := PowerRepair.state_of(record)
	var status := "ON"
	var color := COL_FRIEND
	match state:
		PowerRepair.STATE_OFF:
			status = "OFF"
			color = PowerRepair.OFF_COLOR
		PowerRepair.STATE_DESTROYED:
			status = "DESTROYED"
			color = COL_HOSTILE
	var full := float(Props.KINDS.get(kind, {}).get("health", 0.0))
	_prop_full = maxf(maxf(_prop_full, full), float(prop.health))
	var bar := 0.0 if state == PowerRepair.STATE_DESTROYED else clampf(float(prop.health) / maxf(_prop_full, 0.01), 0.0, 1.0)
	var box := PowerRepair.is_box(prop)
	var lines: Array = [
		["Power", status.to_lower(), color],
		["Supplies", "this building" if box else "whole block"],
	]
	var mode := PowerRepair.work_mode(prop)
	if mode != "":
		var work_color := PowerRepair.OFF_COLOR if mode == PowerRepair.MODE_OFF else PowerRepair.REPAIR_COLOR
		var percent := roundi(PowerRepair.work_progress(prop, mode) * 100.0)
		lines.append(["Switch-off" if mode == PowerRepair.MODE_OFF else "Repair", "%d %%" % percent, work_color])
		var worker = power_orders.worker_of(prop)
		var by := "paused"
		if worker != null:
			by = ("agent %d" if PowerRepair.work_active(prop) else "agent %d coming") % int(worker.number)
		elif PowerRepair.work_active(prop):
			# Reparateur der Stadt (Record.worker): Zivilist = Techniker, sonst der Mann der Zentrale mit seiner Rolle
			var crew: Variant = PowerRepair.field(record, ["worker"])
			by = "technician"
			if crew != null and is_instance_valid(crew) and crew is Node3D and String(crew.get("role")) != Config.ROLE_CIVILIAN \
					and ROLE_NAMES.has(String(crew.get("role"))):
				by = String(ROLE_NAMES[String(crew.get("role"))][0]).to_lower()
		lines.append(["By", by, work_color if by != "paused" else COL_LABEL])
	var action := String(power_orders.action_for(prop))
	match action:
		"off":
			lines.append(["Right-click", "SWITCH OFF %d s" % roundi(PowerRepair.seconds(PowerRepair.MODE_OFF)),
				PowerRepair.OFF_COLOR, true])
		"repair":
			lines.append(["Right-click", "REPAIR %d s" % roundi(PowerRepair.seconds(PowerRepair.MODE_REPAIR)),
				PowerRepair.REPAIR_COLOR, true])
		"shoot":
			lines.append(["Right-click", "SHOOT", COL_HOSTILE, true])
	# ALS TECHNIKER GETARNT (Nutzer 2026-10-13: „… ohne Verdacht“): Der Agent, der hier arbeitet bzw. auf den Klick hin ginge,
	# trägt den Körper eines Technikers – niemand meldet die Arbeit (power_orders.cover_for). Vor dem Klick zu lesen.
	if (action in ["off", "repair"] or power_orders.job_on(prop) != null) and power_orders.has_method("cover_for") \
			and bool(power_orders.cover_for(prop)):
		lines.append(["Cover", "Technician", COL_CLONE])
	return {"title": PowerRepair.title_of(prop, record),
		"subtitle": "POWER %s" % status if state != PowerRepair.STATE_DESTROYED else "DESTROYED – NO POWER",
		"bar": bar, "color": color, "lines": lines}


func _car_info(car) -> Dictionary:
	var node: Node3D = car.node
	var flyer: bool = car.flyer
	var airborne: bool = _traffic.is_airborne(car)
	var sky = _traffic.get("sky")   # sky_cars.gd, duck-typed: darf fehlen (Tests, Stadt ohne Flugwagen)
	var status: Array[String] = []
	# Flugwagen: der Flugzustand steht immer VORN (startet / fliegt / schwebt / landet / stürzt ab) – er sagt,
	# was ein Klick gerade bewirkt. Ohne sky_cars reicht "fliegt"/"steht".
	if flyer:
		if sky != null:
			var state: String = sky.state_name(car)
			status.append(state)
		else:
			status.append("flying" if airborne else "stopped")
	elif car.panic_time > 0.0 and car.driver == null:
		status.append("driver panicking")
	if car.disabled_time > 0.0:
		status.append("disabled (EMP)")
	if car.slow < 1.0:
		status.append("slowed")
	if node.has_meta("fire"):
		status.append("burning")
	elif node.has_meta("smoke"):
		status.append("smoking")
	if status.is_empty():
		status.append("driving" if car.speed > 0.5 else "stopped")
	var police: bool = TrafficScript.is_police_type(car.type_name)   # Streifenwagen und Polizei-Bulli
	var seats: int = TrafficScript.seats_of(car)
	# Saat = stabile Netz-ID des Wagens (Names.seed_of, Multiplayer Stufe 0, 2026-11-17), ohne ID die Objekt-ID
	var driver: String = ("Patrol " if police else "") + Names.person_id(Names.seed_of(car) + 7)
	if car.driver != null:
		driver = "Agent %d" % car.driver.number
	elif flyer:
		# Flugwagen stehen leer auf ihren Buchten, bis jemand einsteigt; leer in der Luft heißt: Besatzung tot,
		# er landet von selbst (sky.autoland)
		driver = "Autopilot" if airborne else "none"
	var lines: Array = [
		["Armor", "%d %%" % roundi(clampf(car.health / TrafficScript.CAR_HEALTH, 0.0, 1.0) * 100.0)],
		["Driver", driver],
		["Speed", "%d km/h" % roundi(car.speed * 3.6)],
		["Status", ", ".join(status)],
	]
	if airborne and sky != null:
		var height: float = sky.altitude(car)
		lines.insert(3, ["Altitude", "%d m" % roundi(height)])
	# BESATZUNG (police_crews.gd, 2026-10-21): „Crew drinnen/alle“, dazu wie viele zu Fuß unterwegs sind. Nur Polizeiwagen mit
	# erfasster Besatzung; ohne das Paket fehlt die Zeile (traffic.crew_* liefern dann 0).
	if police and car.driver == null and _traffic.has_method("crew_total"):
		var crew_all: int = _traffic.crew_total(car)
		if crew_all > 0:
			var crew_in: int = _traffic.crew_inside(car)
			var crew_text := "%d/%d" % [crew_in, crew_all]
			if crew_all > crew_in:
				crew_text += ", %d on foot" % (crew_all - crew_in)
			lines.insert(2, ["Crew", crew_text, COL_HOSTILE if crew_in > 0 else COL_TEXT])
	if not car.occupants.is_empty():
		lines.insert(2, ["Passengers", "%d/%d" % [car.occupants.size(), seats]])
		if _can_exit(car):
			# In der Luft steigt niemand aus: Der Klick lässt ihn erst landen (vehicle_control.exit_selected).
			# Zwei Zeilen, weil "LANDEN UND AUSSTEIGEN" in einer über den Rand der Tafel hinauslief.
			if airborne:
				lines.push_front(["", "AND EXIT", COL_IN_RANGE])
				lines.push_front(["Left-click", "LAND", COL_IN_RANGE])
			else:
				lines.push_front(["Left-click", "EXIT", COL_IN_RANGE])
	elif _can_board(car):
		# Der Hinweis erscheint nur, wenn der Klick auch wirklich etwas tut
		lines.push_front(["Left-click", "ENTER", COL_IN_RANGE])
	# Flugwagen in ihrer Signaturfarbe (dieselbe wie Turbinenringe, Buchten und Kartensymbole) – man soll auf
	# einen Blick sehen, dass DIESER Wagen fliegen kann.
	return {"title": CAR_MODELS.get(car.type_name, car.type_name.capitalize()), "subtitle": "Plate " + Names.plate(Names.seed_of(car)),
		"bar": car.health / TrafficScript.CAR_HEALTH, "color": Config.SKY_SIGNATURE if flyer else COL_VEHICLE, "lines": lines}


## Kann ein ausgewählter Agent zu Fuß in dieses Auto einsteigen? Gleiche Bedingung wie
## vehicle_control._board_problem: Der Wagen muss praktisch stehen und leer sein, darf nicht fliegen oder
## abstürzen, und sein Fahrer darf nicht in Panik fliehen.
func _can_board(car) -> bool:
	if car.speed >= Config.VEHICLE_BOARD_SPEED or not _traffic.cars.has(car):
		return false
	if car.driver != null or not car.occupants.is_empty():
		return false
	if car.crashing or car.panic_time > 0.0 or _traffic.is_airborne(car):
		return false
	if _traffic.has_method("crew_inside") and int(_traffic.crew_inside(car)) > 0:
		return false   # Beamte an Bord: „CREW ON BOARD“ (vehicle_control._board_problem)
	for agent in _squad.agents:
		if agent.selected and agent.is_alive() and agent.in_vehicle == null:
			return true
	return false


## Sitzt einer der ausgewählten Agenten in diesem STEHENDEN Wagen? Dann lässt ein Klick darauf ihn
## aussteigen (vehicle_control.handle_click) – bei einem fahrenden Wagen bleibt der Klick ein Fahrbefehl.
## Flugwagen: auch in der Luft, bei jedem Tempo – dort heißt der Klick "landen und aussteigen".
func _can_exit(car) -> bool:
	if not _traffic.cars.has(car) or car.crashing:
		return false
	if not _traffic.is_airborne(car) and car.speed >= Config.VEHICLE_STANDING_SPEED:
		return false
	for agent in car.occupants:
		if is_instance_valid(agent) and agent.selected:
			return true
	return false


# ==============================================================================
#  SCAN-EFFEKT AM ZIEL
# ==============================================================================

## Scanring gleitet an der Figur (bzw. am Auto) von oben nach unten und zurück, umgeben von einem schwachen Scanfeld.
func _update_scan_fx(progress: float) -> void:
	var node: Node3D = _target if _target is Node3D else _target.node
	if _scan_fx == null or not is_instance_valid(_scan_fx) or _scan_fx.get_parent() != node:
		_remove_scan_fx(false)
		_build_scan_fx(node)
	var flicker := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.05)
	if not _target is Node3D:
		# Auto: Linie und Scanebene gleiten zusammen über die ganze Wagenhöhe (SW-Transporter 2,57 m)
		var top := float(VehicleBuilder.TYPES.get(_target.get("type_name"), {}).get("height", 1.3)) + 0.1
		_scan_ring.position.y = lerpf(top, 0.05, _sweep(progress))
		_scan_field.position.y = _scan_ring.position.y
		_scan_ring.transparency = 0.1 + 0.5 * (1.0 - flicker)
		return
	var height: float = float(_target.body_height) + 0.1
	_scan_ring.position.y = lerpf(height, 0.05, _sweep(progress))
	_scan_field.position.y = height * 0.5
	_scan_field.scale.y = height
	_scan_ring.transparency = 1.0 - flicker
	_scan_field.transparency = 0.2 + (1.0 - flicker)


## RUCKLER 2026-11-15: Die vier Materialien des Scan-Effekts (Ring und Feld der Figur, Linie und Ebene des Wagens) entstehen EINMAL
## und werden geteilt – setup baut sie hinter dem Ladeschirm. Vorher baute jeder neue Scan zwei frische StandardMaterial3D; war das
## vorige Scanbild schon freigegeben, legte Godot Material und Shader für den nächsten Wagen neu an (gemessen 3,5 ms im Bild
## des Scan-Beginns; mit geteilten Materialien 0,24 ms, fast nur noch das Liniennetz des Wagens). Teilen ist sicher: Geflackert
## und ausgeblendet wird über die transparency der MeshInstance3D (_update_scan_fx, _remove_scan_fx), nie über das Material.
## Farben und Schalter sind dieselben wie vorher.
func _scan_materials() -> Array[StandardMaterial3D]:
	if _scan_mats.is_empty():
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mat.albedo_color = Color(COL_SCAN.r * 1.6, COL_SCAN.g * 1.6, COL_SCAN.b * 1.6, 1.0)
		var field_mat: StandardMaterial3D = ring_mat.duplicate()
		field_mat.albedo_color = Color(0.1, 0.45, 0.6, 0.07)
		var line_mat: StandardMaterial3D = ring_mat.duplicate()
		line_mat.albedo_color = Color(COL_SCAN, 1.0)   # ohne die Überhöhung der Figuren (1,6): blüht nicht
		var plane_mat: StandardMaterial3D = ring_mat.duplicate()
		plane_mat.albedo_color = Color(COL_SCAN, CAR_SCAN_PLANE_ALPHA)
		_scan_mats = [ring_mat, field_mat, line_mat, plane_mat]
	return _scan_mats


func _build_scan_fx(node: Node3D) -> void:
	var mats := _scan_materials()
	_scan_fx = Node3D.new()
	_scan_fx.name = "ScanFx"
	node.add_child(_scan_fx)
	if not _target is Node3D:
		_build_car_scan_fx(mats[2], mats[3])
		return
	# Ring und Feld der Figur erst hier (Ruckler 2026-11-15): Für einen Wagen wurden sie vorher mitgebaut und nie benutzt
	var torus := TorusMesh.new()
	torus.inner_radius = 0.47
	torus.outer_radius = 0.53
	torus.rings = 32
	torus.ring_segments = 6
	torus.material = mats[0]
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	cylinder.radial_segments = 24
	cylinder.rings = 1
	cylinder.material = mats[1]
	_scan_ring = MeshInstance3D.new()
	_scan_ring.mesh = torus
	_scan_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_fx.add_child(_scan_ring)
	_scan_field = MeshInstance3D.new()
	_scan_field.mesh = cylinder
	_scan_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_fx.add_child(_scan_field)


## AUTO: eine feine Linie in Wagenform – abgerundetes Rechteck CAR_SCAN_MARGIN außerhalb der Karosserie, überall
## gleich breit (liegendes und stehendes Band, damit sie aus jedem Blickwinkel eine Linie bleibt) – und darin eine
## kaum sichtbare Scanebene, die mit ihr über den Wagen gleitet. Früher ein Einheitsring, auf die Wagengröße
## GESTRECKT: Mit ihm wuchs die Ringdicke, bei den breiten SW-Wagen zu einem 20 cm dicken, grell blühenden Band,
## dazu ein Leuchtzylinder um den ganzen Wagen.
func _build_car_scan_fx(line_mat: StandardMaterial3D, plane_mat) -> void:
	_scan_fx.set_meta("car", true)
	# Farben der Linie und der Ebene stehen jetzt in den geteilten Materialien (_scan_materials)
	var half := Vector2(float(_target.half_width), float(_target.half_length)) + Vector2.ONE * CAR_SCAN_MARGIN
	var outline := _rounded_rect(half, minf(half.x, half.y) * 0.45, 6)
	var t := CAR_SCAN_LINE
	var line := SurfaceTool.new()
	line.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plane := SurfaceTool.new()
	plane.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var a: Array = outline[i]
		var b: Array = outline[(i + 1) % outline.size()]
		var pa := Vector3(a[0].x, 0.0, a[0].y)
		var pb := Vector3(b[0].x, 0.0, b[0].y)
		var na := Vector3(a[1].x, 0.0, a[1].y) * t
		var nb := Vector3(b[1].x, 0.0, b[1].y) * t
		_quad(line, pa - na, pa + na, pb + nb, pb - nb)                                   # liegend
		_quad(line, pa + na + Vector3.DOWN * t, pa + na + Vector3.UP * t,
			pb + nb + Vector3.UP * t, pb + nb + Vector3.DOWN * t)                           # stehend, außen
		plane.add_vertex(Vector3.ZERO)
		plane.add_vertex(pa)
		plane.add_vertex(pb)
	_scan_ring = MeshInstance3D.new()
	_scan_ring.mesh = line.commit()
	_scan_ring.material_override = line_mat
	_scan_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_fx.add_child(_scan_ring)
	_scan_field = MeshInstance3D.new()
	_scan_field.mesh = plane.commit()
	_scan_field.material_override = plane_mat
	_scan_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_fx.add_child(_scan_field)


## Abgerundetes Rechteck (halbe Maße half, Eckradius r) als Liste [Punkt, Normale nach außen] in XZ.
static func _rounded_rect(half: Vector2, r: float, steps: int) -> Array:
	var out := []
	var inner := half - Vector2.ONE * r
	var corners := [Vector2(inner.x, inner.y), Vector2(-inner.x, inner.y), Vector2(-inner.x, -inner.y),
		Vector2(inner.x, -inner.y)]
	for c in 4:
		for k in steps + 1:
			var angle := (float(c) + float(k) / float(steps)) * PI * 0.5
			var normal := Vector2(cos(angle), sin(angle))
			out.append([corners[c] + normal * r, normal])
	return out


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


## Scan-Effekt entfernen; burst: nach abgeschlossenem Scan kurz aufweiten.
func _remove_scan_fx(burst: bool) -> void:
	if _scan_fx == null or not is_instance_valid(_scan_fx):
		_scan_fx = null
		return
	var fx := _scan_fx
	_scan_fx = null
	if burst and fx.has_meta("car"):
		# Auto: die Linie weitet sich ein wenig und verblasst – kein Aufplatzen auf das 1,6-Fache eines 6-m-Wagens
		var fade := fx.create_tween().set_parallel(true)
		fade.tween_property(fx, "scale", Vector3(1.08, 1.0, 1.08), 0.3).set_ease(Tween.EASE_OUT)
		for part in fx.get_children():
			fade.tween_property(part, "transparency", 1.0, 0.3)
		fade.chain().tween_callback(fx.queue_free)
	elif burst:
		var tween := fx.create_tween()
		tween.tween_property(fx, "scale", fx.scale * Vector3(1.6, 1.0, 1.6), 0.2).set_ease(Tween.EASE_OUT)
		tween.tween_callback(fx.queue_free)
	else:
		fx.queue_free()


# ==============================================================================
#  FADENKREUZ
# ==============================================================================

func _set_cursor(mode: int) -> void:
	if mode == _cursor:
		return
	_cursor = mode
	_cursor_anim = 0.0
	_cursor_frame = -1
	_apply_cursor(0)


## Ein Einzelbild des aktuellen Zeigers setzen. Godot kennt keine animierten Mauszeiger – die Bewegung
## entsteht dadurch, dass hier Bild für Bild eine andere Textur gesetzt wird.
func _apply_cursor(frame: int) -> void:
	if frame == _cursor_frame:
		return
	_cursor_frame = frame
	var frames: Array = _cursor_frames.get(_cursor, [])
	# Über cursor_state.gd statt direkt: wirkt auf dem Schirm genauso, merkt sich aber Bild und Angelpunkt für die
	# F12-Aufnahme – Hardware-Zeiger stehen nie im gerenderten Bild (Nutzerwunsch: Zeiger soll ins Video)
	if frames.is_empty():
		preload("res://scripts/util/cursor_state.gd").set_cursor(null)
		return
	preload("res://scripts/util/cursor_state.gd").set_cursor(frames[clampi(frame, 0, frames.size() - 1)],
		Input.CURSOR_ARROW, CURSOR_HOTSPOT)


## Der Klick ist herausgegangen: Der Zeiger blitzt kurz auf. Rückmeldung ohne Text – man sieht an der
## Maus selbst, dass der Befehl angekommen ist, und zwar genau dort, wo man hinschaut. main.gd ruft das
## bei jedem Linksklick in die Welt.
func click_feedback() -> void:
	if _cursor != Cursor.NONE:
		_cursor_anim = CURSOR_ANIM_TIME
		_cursor_frame = -1


## Alle Zeiger einmal beim Aufbau zeichnen, je CURSOR_FRAMES Einzelbilder. Bild 0 ist der Ruhezustand,
## die übrigen ziehen sich zusammen, hellen auf und kehren zum Schluss dorthin zurück (Sinus-Bogen).
func _build_cursors() -> void:
	for kind: int in CURSOR_COLORS:
		var base: Color = CURSOR_COLORS[kind]
		var shape := _shape_for(kind)
		var frames: Array[Image] = []
		for k in CURSOR_FRAMES:
			var bump := sin(PI * float(k) / float(CURSOR_FRAMES - 1))
			frames.append(_stamp(shape, base.lerp(Color.WHITE, CURSOR_FLASH * bump),
				1.0 - CURSOR_PRESS * bump))
		_cursor_frames[kind] = frames


static func _shape_for(kind: int) -> Callable:
	match kind:
		Cursor.WALK:
			return _walk_shape()
		Cursor.BOARD:
			return _door_arrow(true)
		Cursor.EXIT:
			return _door_arrow(false)
		Cursor.LIFT:
			return _lift_shape()
		Cursor.PICKUP:
			return _pickup_shape()
		Cursor.PERSUADE, Cursor.PERSUADE_NO:
			return _persuade_shape()
		Cursor.CLONE, Cursor.CLONE_NO:
			return _clone_shape()
		Cursor.DISSOLVE:
			return _dissolve_shape()
		Cursor.HACK, Cursor.HACK_NO:
			return _hack_shape()
		Cursor.GRAB:
			return _grab_shape()
		Cursor.THROW:
			return _throw_shape()
		Cursor.POWER_OFF, Cursor.POWER_FIX:
			return _power_shape()
		Cursor.STAIRS_DOWN:
			return _stairs_shape(true)
		Cursor.STAIRS_UP:
			return _stairs_shape(false)
	return _crosshair_shape()


## Kellereingang-Zeiger: eine Treppe aus drei Stufen als Linienzug, daneben ein Pfeil. HINUNTER (Kiosk an der Straße): die Stufen fallen
## nach rechts, der Pfeil oben rechts zeigt nach unten. HINAUF (EXIT-Tür unten): gespiegelt, die Stufen steigen nach rechts, der Pfeil
## oben links zeigt nach oben. Der Angelpunkt (16, 16) liegt auf der mittleren Stufe – dort, wo die Tür gemeint ist.
static func _stairs_shape(down: bool) -> Callable:
	return func(x: float, y: float) -> bool:
		var sx := x if down else 31.0 - x   # Treppe einmal fallend gezeichnet, für HINAUF gespiegelt
		# Stufen: Trittflächen bei y 10 / 16 / 22 / 28, Setzstufen bei x 10 / 16 / 22
		if sx >= 3.0 and sx <= 28.0:
			var tread := 10.0 + 6.0 * clampf(floorf((sx - 4.0) / 6.0), 0.0, 3.0)
			if absf(y - tread) <= 1.0:
				return true
		for riser: float in [10.0, 16.0, 22.0]:
			if absf(sx - riser) <= 1.0 and y >= riser - 1.0 and y <= riser + 7.0:
				return true
		if down:
			# Pfeil hinunter oben rechts: Schaft x 24..26, Spitze endet bei y 14
			if absf(x - 25.0) <= 1.0 and y >= 2.0 and y <= 9.0:
				return true
			return y >= 8.0 and y <= 14.0 and absf(x - 25.0) <= (14.0 - y) * 0.8
		# Pfeil hinauf oben links: Spitze bei y 2, Schaft bis y 17
		if absf(x - 7.0) <= 1.0 and y >= 7.0 and y <= 17.0:
			return true
		return y >= 2.0 and y <= 8.0 and absf(x - 7.0) <= (y - 2.0) * 0.8


## Strom-Zeiger (power_orders.gd): ein Blitz im Zickzack, der Angelpunkt (16, 16) liegt auf seinem Mittelstrich – Bernstein heißt
## abschalten, Grün reparieren (CURSOR_COLORS).
static func _power_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var p := Vector2(x, y)
		if _seg_dist(p, Vector2(21.5, 3.0), Vector2(12.0, 16.0)) < 1.6:
			return true
		if _seg_dist(p, Vector2(12.0, 16.0), Vector2(20.0, 16.0)) < 1.6:
			return true
		return _seg_dist(p, Vector2(20.0, 16.0), Vector2(10.5, 29.0)) < 1.6


## Geh-Zeiger: ein Pfeil, der von oben auf einen Fleck am Boden zeigt – dasselbe Bild wie die
## Zielmarkierung, die nach dem Klick auf dem Gehweg liegt (target_marker.gd). Die SPITZE sitzt genau im
## Angelpunkt (16, 16), den alle Zeiger teilen: So springt nichts beim Umschalten, und der Punkt unter der
## Spitze ist derselbe, den auch Fadenkreuz und Türpfeil meinen. Der Fleck liegt in der Bodenebene, also
## als flache Ellipse – von dieser Kamera aus sieht ein Kreis auf der Straße genau so aus.
static func _walk_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var dx := x - 16.0
		if absf(dx) <= 1.5 and y >= 2.0 and y <= 10.0:
			return true                                        # Schaft
		if y >= 10.0 and y <= 16.0 and absf(dx) <= (16.0 - y) * 0.85:
			return true                                        # Spitze, sie endet im Angelpunkt
		var outer: bool = Vector2(dx / 8.5, (y - 20.0) / 3.8).length_squared() <= 1.0
		var inner: bool = Vector2(dx / 6.3, (y - 20.0) / 2.3).length_squared() <= 1.0
		return outer and not inner                             # Fleck am Boden


## Fahrstuhl-Zeiger: Kabinenrahmen mit Pfeil hinauf und Pfeil hinunter – das Sinnbild, das an jedem
## Aufzug klebt.
static func _lift_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var frame: bool = x >= 5.0 and x <= 26.0 and y >= 3.0 and y <= 28.0
		var inner: bool = x >= 8.0 and x <= 23.0 and y >= 6.0 and y <= 25.0
		if frame and not inner:
			return true    # Kabinenrahmen
		if not inner:
			return false
		if x <= 15.0:
			# Pfeil hinauf: Spitze bei y = 9, darunter der Schaft
			if y >= 9.0 and y <= 14.0:
				return absf(x - 11.5) <= (y - 9.0) * 0.6
			return y <= 21.0 and absf(x - 11.5) <= 1.0
		# Pfeil hinunter: Spitze bei y = 22
		if y <= 22.0 and y >= 17.0:
			return absf(x - 19.5) <= (22.0 - y) * 0.6
		return y >= 10.0 and absf(x - 19.5) <= 1.0


## Türrahmen rechts, Pfeil waagerecht: inward = hinein (Einsteigen), sonst hinaus (Aussteigen) – dasselbe
## Sinnbild wie an jedem Notausgang, nur in zwei Richtungen.
static func _door_arrow(inward: bool) -> Callable:
	return func(x: float, y: float) -> bool:
		if x >= 23.0 and x <= 25.0 and y >= 4.0 and y <= 27.0:
			return true   # Türpfosten
		if (y >= 4.0 and y <= 6.0 or y >= 25.0 and y <= 27.0) and x >= 18.0 and x <= 25.0:
			return true   # Türsturz und Schwelle
		if y >= 15.0 and y <= 16.0 and x >= 8.0 and x <= 20.0:
			return true   # Pfeilschaft
		if inward:
			return x >= 14.0 and x <= 20.0 and absf(y - 15.5) <= (20.0 - x) * 0.95
		return x >= 3.0 and x <= 9.0 and absf(y - 15.5) <= (x - 3.0) * 0.95


## Aufheb-Zeiger: eine Hand von oben, die nach einem flachen Gegenstand am Boden greift. Bei 32 Pixeln
## zählt nur die Silhouette – vier Fingerbalken, ein Daumen quer, darunter der Strich des Gegenstands.
## Ohne den Strich sähe es aus wie ein Zeigefinger, also wie „hier hin“ statt „das da nehmen“.
static func _pickup_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		if y >= 24.0 and y <= 26.0 and x >= 8.0 and x <= 24.0:
			return true    # der Gegenstand am Boden
		if y >= 15.0 and y <= 21.0 and x >= 9.0 and x <= 22.0:
			return true    # Handfläche
		if y >= 6.0 and y <= 15.0:
			for finger: float in [11.0, 14.5, 18.0, 21.5]:
				if absf(x - finger) <= 1.3:
					return true   # vier Finger
		return y >= 12.0 and y <= 19.0 and absf(x - 7.0) <= 1.4   # Daumen


## Greif-Zeiger (Leiche ziehen): eine geschlossene FAUST von der Seite, die eine Stange quer umklammert – Kragen oder Seil, an dem
## der Agent den Körper hinter sich herzieht. Oben das Handgelenk, darunter der Handrücken, unten vier gekrümmte Finger (je 3 px,
## die Fugen zieht _stamp als dunkle Linien nach), links und rechts ragt die Stange heraus. Vom Aufheb-Zeiger (offene Hand von oben,
## Gegenstand darunter) schon an der Silhouette zu unterscheiden: zupacken und festhalten statt aufnehmen.
static func _grab_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		if absf(y - 20.0) <= 1.2 and ((x >= 2.0 and x < 9.0) or (x > 23.0 and x <= 30.0)):
			return true                                        # Stange links und rechts der Faust
		if x >= 12.0 and x <= 20.0 and y >= 2.0 and y <= 8.0:
			return true                                        # Handgelenk
		if x < 9.0 or x > 23.0 or y < 8.0:
			return false
		if y <= 15.0:
			# Handrücken mit abgerundeten oberen Ecken
			if y <= 9.0 and (x <= 9.0 or x >= 23.0):
				return false
			return true
		# gekrümmte Finger um die Stange: drei Fugen, die beiden mittleren Finger reichen eine Zeile tiefer
		for gap: float in [12.0, 16.0, 20.0]:
			if absf(x - gap) < 0.5:
				return false
		var bottom := 25.0 if (x > 12.0 and x < 20.0) else 24.0
		return y <= bottom


## Wurf-Zeiger (gezogene Leiche werfen): ein Bogenpfeil – die Flugbahn steigt links auf und fällt mit der Spitze genau in den
## gemeinsamen Angelpunkt (16, 16), darunter der flache Fleck am Boden wie beim Geh-Zeiger: „dorthin fliegt sie“. Ohne Ring und
## Achsstriche – kein Zielen, der Agent hat die Waffe weggesteckt.
static func _throw_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var p := Vector2(x, y)
		# Flugbahn: Parabel aus Handhöhe links (2, 11,6) über den Scheitel (8, 6) hinab in den Angelpunkt (16, 16) – Abstand
		# senkrecht zur Kurve genähert, damit der steile Abstieg so dick bleibt wie der flache Scheitel
		var slope := 2.0 * THROW_ARC_K * (x - 8.0)
		var curve := 6.0 + THROW_ARC_K * (x - 8.0) * (x - 8.0)
		if x >= 1.5 and x <= 13.6 and absf(y - curve) / sqrt(1.0 + slope * slope) <= 1.05:
			return true
		# Pfeilspitze in Flugrichtung am Ende der Bahn, Spitze im Angelpunkt
		var tip := Vector2(16.0, 16.0)
		var along_dir := Vector2(1.0, 2.0 * THROW_ARC_K * 8.0).normalized()
		var back := (tip - p).dot(along_dir)
		var across := absf((p - tip).dot(Vector2(-along_dir.y, along_dir.x)))
		if back >= 0.0 and back <= 6.5 and across <= back * 0.7:
			return true
		# Fleck am Boden um den Landepunkt
		var outer: bool = Vector2((x - 16.0) / 7.5, (y - 20.0) / 3.2).length_squared() <= 1.0
		var inner: bool = Vector2((x - 16.0) / 5.4, (y - 20.0) / 1.8).length_squared() <= 1.0
		return outer and not inner and y >= 18.0


## Bekehren-Zeiger: ein leuchtender Kern (der Funke, der überspringt), darum ein dünner Ring und außen ein
## zweiter, in vier Bögen zerlegter Ring mit kurzen Funken auf den Diagonalen – eine Welle, die vom Kern
## ausgeht. Bewusst OHNE die Achsstriche des Fadenkreuzes: Das hier ist kein Zielen, und das soll man schon
## an der Silhouette sehen. Der Kern sitzt im gemeinsamen Angelpunkt (16, 16) wie die Mitte des Fadenkreuzes.
static func _persuade_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var v := Vector2(x - 15.5, y - 15.5)
		var r := v.length()
		if r < 2.6:
			return true                                        # Kern
		if absf(r - 7.0) < 0.9:
			return true                                        # innerer Ring
		# äußerer Ring in vier Bögen: Lücken auf den Achsen, damit er nicht wie ein Zielring wirkt
		if absf(r - 11.0) < 0.85 and absf(v.x) > 2.5 and absf(v.y) > 2.5:
			return true
		# Funken: kurze Striche auf den Diagonalen, jenseits des äußeren Rings
		var diagonal := absf(absf(v.x) - absf(v.y)) < 1.2
		return diagonal and r > 12.8 and r < 15.5


## Klon-Zeiger: vier Scanner-Winkel um einen Kopf mit Schultern, quer darüber die Abtastlinie – „diesen Menschen
## erfassen“. Ohne Ring und Achsstriche: kein Zielen, und vom runden Bekehren-Zeiger schon an der Silhouette zu
## unterscheiden. Die Mitte liegt im gemeinsamen Angelpunkt (16, 16).
static func _clone_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var dx := absf(x - 15.5)
		var dy := absf(y - 15.5)
		# Winkel in den vier Ecken (je 6 px lang, 1,5 px stark)
		if dx >= 10.5 and dx <= 12.0 and dy >= 6.0 and dy <= 12.0:
			return true
		if dy >= 10.5 and dy <= 12.0 and dx >= 6.0 and dx <= 12.0:
			return true
		# Abtastlinie quer durch die Mitte
		if absf(y - 16.0) <= 0.8 and dx <= 9.0:
			return true
		# Kopf und Schultern
		if Vector2(x - 15.5, y - 11.0).length() <= 3.0:
			return true
		return y >= 18.0 and y <= 21.0 and dx <= 6.0 - (21.0 - y) * 0.8


## Zerstäuben-Zeiger: eine Klinge, die schräg von oben rechts auf den Angelpunkt (16, 16) sticht, dahinter Griff und
## Parierstück, um die Spitze ein paar Punkte – der Staub. Kein Ring, keine Achsstriche: Das ist Nahkampf, kein Zielen.
static func _dissolve_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		# Achse von der Spitze (16, 16) nach oben rechts
		var v := Vector2(x - 16.0, y - 16.0)
		var along := (v.x - v.y) * 0.7071      # entlang der Klinge (0 = Spitze)
		var across := (v.x + v.y) * 0.7071     # quer dazu
		if along >= 0.0 and along <= 10.0 and absf(across) <= minf(along * 0.35, 1.6):
			return true                                        # Klinge, zur Spitze hin schmaler
		if along >= 10.5 and along <= 11.8 and absf(across) <= 3.4:
			return true                                        # Parierstück
		if along >= 12.2 and along <= 17.0 and absf(across) <= 1.3:
			return true                                        # Griff
		# Staubpunkte um die Spitze
		for dot: Vector2 in [Vector2(-4.0, 2.0), Vector2(-2.0, 5.0), Vector2(-6.0, -1.0), Vector2(1.0, 6.0)]:
			if (v - dot).length() < 0.9:
				return true
		return false


## Hack-Zeiger: eine Radarschüssel (Bogen links unten, öffnet sich nach rechts oben), ihr Speisearm endet im Angelpunkt
## (16, 16), rechts oben ein Blitz – „die Schüssel anzapfen“. Ohne Ring und Achsstriche: kein Zielen.
static func _hack_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var p := Vector2(x, y)
		var v := p - Vector2(15.5, 15.5)
		var r := v.length()
		if r < 1.8:
			return true                                        # Angelpunkt (Brennpunkt der Schüssel)
		if r > 8.4 and r < 10.2 and v.y - v.x > 3.0:
			return true                                        # Schüssel
		if _seg_dist(p, Vector2(9.5, 21.5), Vector2(14.5, 16.5)) < 0.9:
			return true                                        # Speisearm
		if _seg_dist(p, Vector2(24.0, 2.5), Vector2(19.5, 9.0)) < 1.0:
			return true                                        # Blitz: drei Striche im Zickzack
		if _seg_dist(p, Vector2(19.5, 9.0), Vector2(25.0, 9.0)) < 1.0:
			return true
		return _seg_dist(p, Vector2(25.0, 9.0), Vector2(20.5, 15.0)) < 1.0


## Abstand eines Punkts von der Strecke a-b (für die Zeigerformen).
static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Fadenkreuz: Ring mit Lücken, Striche nach innen, Mittelpunkt.
static func _crosshair_shape() -> Callable:
	return func(x: float, y: float) -> bool:
		var v := Vector2(x - 15.5, y - 15.5)
		var r := v.length()
		var on_axis := absf(v.x) < 1.0 or absf(v.y) < 1.0
		if absf(r - 10.0) < 1.0 and not on_axis:
			return true   # Ring (an den Achsen unterbrochen)
		if on_axis and r > 4.0 and r < 15.0 and not (r > 8.0 and r < 12.0):
			return true   # Striche innen und außen
		return r < 1.5    # Mittelpunkt


## Zeichnet eine Zeigerform (32 x 32) in Farbe und legt einen dunklen Rand darum – ohne den verschwindet
## jeder Zeiger auf hellem Asphalt. scale staucht oder streckt die Form um den Angelpunkt (Klick-Blitz):
## Abgetastet wird dafür rückwärts, der Angelpunkt bleibt also auf demselben Pixel.
## RUCKLER 2026-11-15: liefert das IMAGE selbst, keine ImageTexture mehr. Input.set_custom_mouse_cursor holt sich aus einer
## Textur das Bild mit get_image() von der GRAFIKKARTE zurück – bei jedem Zeigerwechsel und bei jedem der fünf Einzelbilder des
## Klick-Blitzes, und das Zurücklesen wartet, bis die Karte alle laufenden Bilder fertig hat (gemessen mit VSync im selben Lauf,
## je 120 Zeigerbilder: Textur im Mittel 1,8 ms, bis 8,5 ms in einem Bild – Image 0,55 ms, höchstens 1,4 ms; der Rest ist das
## Anlegen des Windows-Zeigers). Ein Image nimmt die Engine direkt: dasselbe Bild auf dem Schirm, kein Zurücklesen.
## cursor_state.gd (F12-Aufnahme) kann beide Quellen.
static func _stamp(shape: Callable, color: Color, scale := 1.0) -> Image:
	const N := 32
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var hit := func(x: int, y: int) -> bool:
		return shape.call(16.0 + (float(x) - 16.0) / scale, 16.0 + (float(y) - 16.0) / scale)
	for y in N:
		for x in N:
			if hit.call(x, y):
				img.set_pixel(x, y, color)
			else:
				for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx := x + offset.x
					var ny := y + offset.y
					if nx >= 0 and ny >= 0 and nx < N and ny < N and hit.call(nx, ny):
						img.set_pixel(x, y, Color(0, 0, 0, 0.85))
						break
	return img


# ==============================================================================
#  Multiplayer Stufe 4 (2026-11-18): FREMDE AGENTEN (VERTRAG mp4 4.3)
# ==============================================================================

const Squads = preload("res://scripts/net/squads.gd")

## _pick mit mehreren Trupps: die Agenten der anderen Trupps als Kandidaten – verbündete immer, feindliche nur ohne Nebel (Meta
## net_fog: der lokale Trupp sieht sie gerade nicht). Die übrigen Prüfungen (sichtbar, tot, Sichtlinie) macht _pick selbst.
func _net_pick_people(people: Array) -> void:
	var team := int(_squad.get("team")) if _squad != null and _squad.get("team") != null else 1
	for sq in Squads.squads():
		if sq == _squad:
			continue
		var ally := int(sq.get("team")) == team
		for a in sq.agents:
			if is_instance_valid(a) and (ally or not a.has_meta(&"net_fog")):
				people.append(a)


## Personentafel eines Agenten eines ANDEREN Spielers: rot (feindlich) bzw. grün (verbündet), Fraktion seines Trupps, eine Zeile
## „Player PLAYER n“ (keine Namen), keine Notoriety-Zeile (die rechnet nur der Host für seine Seite). Eigene Agenten: unverändert.
func _net_agent_info(walker, info: Dictionary) -> void:
	var player := Squads.player_of(walker)
	if player == 0 or player == Squads.LOCAL_PLAYER:
		return
	var team := int(_squad.get("team")) if _squad != null and _squad.get("team") != null else 1
	var hostile := Squads.team_of(walker) != team
	var side_color := COL_HOSTILE if hostile else COL_FRIEND
	info["color"] = COL_DEAD if walker.is_dead else side_color
	var side := PlayerFaction.sanitize(Squads.look_faction_of(walker))   # E4a (2026-11-23), 5.3: echte Fraktion (nicht die Stadtsicht)
	var lines: Array = info.get("lines", [])
	for i in range(lines.size() - 1, -1, -1):
		var row: Variant = lines[i]
		if not (row is Array) or (row as Array).size() < 2:
			continue
		if str(row[0]) == "Faction":
			row[1] = str(PLAYER_FACTION_NAMES.get(side, "EuroCorp"))
		elif str(row[0]) == "Notoriety":
			lines.remove_at(i)
	lines.insert(0, ["Player", "PLAYER %d" % player, side_color])
	# Versus 0.9 (E1) Nacharbeit (2026-11-22): die Zeile zum MD-9 wie bei Nicht-Agenten (ganz oben, immer lesbar) – nur auf einen
	# feindlichen Agenten und nur, wenn der Rechtsklick wirklich zustieße (_dissolve_state → _vs_dissolve_state "ok").
	# EIN REGELWERK (E-R) (2026-11-23): „feindlich“ nach der Seite (_hostile_to_local, Squads.hostile), nicht mehr „nur im Versus“
	if hostile and not walker.is_dead and _hostile_to_local(walker) and _dissolve_state(walker) == "ok":
		lines.push_front(["Right-click", "DISSOLVE", COL_DISSOLVE, true])


# ==============================================================================
#  Versus 0.9 (E1) (2026-11-22): MD-9 AUF FEINDLICHE AGENTEN, NEBEL UNTER DEM ZEIGER (VERTRAG e1 5, 7, 2.3 MD-9)
# ==============================================================================
## _pick überspringt Figuren mit Meta net_fog (der Wurzelknoten bleibt bei set_fog_hidden sichtbar – ohne den Haken fände die Maus
## verborgenes Gefolge). _dissolve_state: Agenten einer FEINDLICHEN Seite sind gültige MD-9-Ziele (Paarregel P10). combat.
## dissolve_check lässt sie nur über CombatRules zu (combat_rules.pair) – den hat der Mitspieler nicht; darum prüft
## _vs_dissolve_state die Gründe selbst (dieselben wie dissolve_check), in beiden Rollen gleich. Eigene und verbündete Agenten
## bleiben "" wie bisher.
## EIN REGELWERK (E-R) (2026-11-23): Die Modusfrage „läuft ein Versus?“ (_vs_versus über main.net_mode) ist ersetzt durch die
## Seitenfrage _hostile_to_local – die Paarregel gilt, wo zwei Seiten sind, in jedem Modus (Versus wie bisher, Koop nie).

## Ist target einem Agenten des lokalen Trupps feindlich (Squads.hostile: beide Spielerseite, verschiedene Teams)? Ohne Trupp nie.
func _hostile_to_local(target) -> bool:
	if _squad == null:
		return false
	for agent in _squad.agents:
		if is_instance_valid(agent):
			return Squads.hostile(agent, target)
	return false


## "" = kein MD-9 in der Auswahl oder kein Feind, "ok" = Rechtsklick schickt den Agenten zum Zustoßen, sonst der Grund
func _vs_dissolve_state(target) -> String:
	var reason := ""
	var found := false
	for agent in _squad.agents:
		if not agent.selected or not agent.is_alive() or agent.is_down or agent.in_vehicle != null:
			continue
		if agent.weapon_name == "" or WeaponStats.of(agent.weapon_name)["kind"] != "dissolve":
			continue
		if not Squads.hostile(agent, target):
			continue
		found = true
		var why := _vs_stab_check(target)
		if why == "":
			return "ok"
		if reason == "":
			reason = why
	return reason if found else ""


## Gründe wie combat.dissolve_check, ohne die Agenten-Sperre: ohne Körper oder im Nebel "invalid", tot/liegt/löst sich auf "dead",
## im Wagen "vehicle", sonst ""
static func _vs_stab_check(target) -> String:
	var body: Variant = target.get("rig")
	if not (body is Dictionary) or (body as Dictionary).is_empty() or target.has_meta(&"net_fog"):
		return "invalid"
	if target.has_meta("dissolving") or target.is_dead or target.is_down or target.displaced:
		return "dead"
	if target.in_vehicle != null:
		return "vehicle"
	return ""
