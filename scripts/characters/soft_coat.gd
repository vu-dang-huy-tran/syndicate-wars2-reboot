extends Node3D
## soft_coat.gd – Weicher Stoff der Figuren als SoftBody3D (Nutzerwünsche 2026-10-07: „die Mäntel sind total steif –
## verwende Softbody3D“, „softbody muss auch bis zu Schulter sein“, „die Polizei und die Zeloten müssen auch noch umgebaut
## werden, die haben ein Cape“, „figuren mit langen haaren – auch das wird ein softbody“, „im Menü ausschaltbar“).
## Ein Stück Stoff von der Schulter bis zum Saum, das Jolt simuliert: Der Rock schleppt beim Rennen hinterher, schwingt bei
## Drehungen aus und legt sich beim Hocken auf den Boden. Er ersetzt solange das starre Oberteil und die zwei starren Schöße
## (humanoid_builder). Dasselbe Gerüst trägt die langen Haare.
##
## BAUARTEN: KIND_COAT = Trenchcoat der Agenten; KIND_POLICE = langer Überwurf der Polizei (gleicher Aufbau, engerer
## Schlitz); KIND_CAPE = Cape/Robe der Zeloten – von Hals und Schultern aufgehängt, vorn von oben bis unten offen, bis zum
## Boden; nur die Schulterreihen hängen am Oberkörper, der Stoff dazwischen fällt frei. HAARE (setup_hair, _hair): die
## hängenden Strähnen von lang / Mähne / Pferdeschwanz – oben am Kopf angeheftet, fallen frei, liegen auf dem Rücken
## (der Stoff-Shader schiebt sie aus Rumpf, Schultern und Hals). Die Schädelhaube bleibt starr.
##
## SCHALTER: `enabled` (Menü SOFT BODIES, graphics_settings „soft_bodies“) – aus: Jeder weiche Stoff wird sofort freigegeben,
## alle starren Teile sind wieder da („dann wird wieder alles statisch genommen“). `npc_max` (Menü „soft_npc_max“): so viele
## Passanten-Capes und so viele Passanten-Haare gleichzeitig; 0 = Passanten bleiben statisch, die Agenten behalten ihren Mantel.
##
## Der Knoten hängt als Kind der Figur (Sichtbarkeit und Abbau erbt er), der SoftBody3D darunter ist top_level: Er
## simuliert in WELTKOORDINATEN und folgt dem Elternknoten NICHT. Nur die obersten Reihen sind angeheftet; diesen Pins
## führt _physics_process jeden Tick die Position nach (PhysicsServer3D.soft_body_move_point). Die Pins der Engine
## (set_point_pinned mit Knotenpfad) schreiben nur einmal pro BILD und halten rohe Zeiger – gemessen 14-18 % Dehnung beim
## Rennen gegen 2-3 % mit Tick-Pins.
##
## ANKER (Mantel): Oben Reihen am Oberkörper-Drehpunkt (rig["upper"]: Neigung, Wippen, Drehung beim Zielen); die obersten
## Reihen des Rocks an den beiden Schoß-Drehpunkten der starren Schöße (rig["coat"], walker.gd animiert sie mit den Beinen
## und in der Hocke), je Spalte zwischen links und rechts überblendet – hinten, wo beide aufeinander treffen, je zur Hälfte:
## Dort bleibt der Stoff ZUSAMMEN, statt aufzuklaffen wie die Halbröhren. Alles darunter ist frei. ANKER (Haare): der
## Kopf-Drehpunkt (rig["head"]: Drehen, Nicken). Die starren Teile bleiben als Rückfall im Rig; solange der weiche Stoff
## läuft, sind ihre Netze ausgeblendet (Kind-Ebene, nicht der Drehpunkt – den blenden Tod und Klon-Wechsel selbst; Marke
## "soft_hidden", damit ein Klon-Abbild sie wieder einblendet, agent._clean_copy).
## VORHALT: Die Figur setzt ihre Haltung NACH unserem Tick (Navigations-Rückruf); ohne Vorhalt hinge der Rumpf einen Tick
## (beim Rennen ~10 cm) hinter dem Körper. Darum wird die Position um Geschwindigkeit × Tick vorausgesetzt.
##
## WANN LÄUFT ER (_wanted): Schalter an, Figur sichtbar im Baum, nicht im Fahrzeug, nicht im Aufzug (displaced), nicht geklont
## (Clone Shield: der eigene Körper ist weg) und nicht tot (die Leiche behält ihr starres Oberteil bzw. Haar; hide_coat_tails
## blendet die Schöße aus). Sonst wird der Stoff FREIGEGEBEN und beim Zurückkommen NEU aufgebaut – robuster als einfrieren: Ein
## per process_mode=DISABLED aus dem Raum genommener Soft-Body baut sich aus dem verformten Netz an der alten Stelle neu auf
## (Ruhelängen = verformte Längen). Dasselbe gilt für Teleports (Pin-Sprung > JUMP_LIMIT pro Tick, sonst reißt der Stoff:
## gemessen Kantenstreckung 266) und für eine Pause im Tick-Zähler (Fahrzeug, Aufzug, Etage ausgeblendet, Ruhe-Zone).
##
## KIOSKTREPPE (Nutzer 2026-10-20: „die röcke der agents sind seltsam gefreezt wenn sie die treppe runter gehen und dort weiter
## gehen“): Auf der geskripteten Bahn (walker.follow_script_path) geht die Figur OHNE Kollision durch Stadt-Kollision, die es dort
## optisch nicht gibt – Pflaster und Ground-Box (y -1..0, kein Loch über dem Schacht), Kiosk-Gehäuse als voller Quader,
## TunnelSolid. Der Stoff kollidierte weiter damit: Gemessen (Probe 2026-10-20, Kiosk E001) blieb der Saum beim Hinabgehen OBEN
## auf dem Pflaster liegen (bis 3,3 m über den Füßen, 162 von 162 Rockpunkten > 0,8 m neben ihrer Lage), unten im Keller hing er
## danach 1,5 m hinter der Figur fest (Bewegung relativ zur Figur 0,003 m/Tick statt 0,026); hinauf blieb er UNTER der Platte
## hängen (1,1 m unter den Sohlen) und kam nie mehr los – kein Teleport, keine Tick-Pause, also kein Neuaufbau. Darum (GEIST):
## Solange die Bahn läuft, hat der Stoff keine Kollisionsmaske; nach dem Ende frühestens nach PATH_GHOST_MIN Ticks wieder, und
## nur, wenn kein Rockpunkt (Haare: kein Punkt) tiefer als die Sohlen hängt – sonst stäke er beim Einschalten unter dem Boden
## fest. Wird das in PATH_GHOST_MAX Ticks nichts, wird der Stoff neu gebaut. Der VORHALT entfällt auf der Bahn: Dort setzt
## walker._script_step Lage und Haltung schon in SEINEM Tick (vor unserem), ein Vorhalt schöbe den Rumpf einen Tick voraus.
##
## PASSANTEN (budgeted): Es gibt Dutzende Polizisten, Zeloten und Langhaarige, aber nur die nächsten `npc_max` (je Capes und
## Haare) innerhalb Config.SOFT_COAT_NPC_RANGE um den Kamera-Pivot (ActivityManager.focus) bekommen weichen Stoff, der Rest
## behält die starren Teile. Der Rang wird alle RANK_EVERY Ticks neu gebildet (laufende bevorzugt, Hysterese), Neuaufbauten
## sind auf BUILDS_PER_TICK je Tick begrenzt. Der Rohbau des Netzes wird je Bauart geteilt (_raw_cache) – ein Neuaufbau
## kostet nur einen Transform und das Anlegen.
##
## VORRAT STATT NEUBAU (Ruckler 2026-11-15, Nutzer: „Haare und Shader hinter dem Ladeschirm vorwärmen und die Rechenspitzen der
## einzelnen Systeme verteilen“): Teuer am Aufbau ist nicht das Netz, sondern das ANLEGEN des SoftBody3D – die Engine liest das
## Netz dabei dreimal von der Grafikkarte zurück (SoftBody3D._become_mesh_owner, Jolt _create_shared_settings beim Eintritt in
## den Physikraum, Zeichner-Puffer beim ersten Bild), und das Rücklesen wartet auf die Grafikkarte (Zahlen: siehe _create;
## im Befund-Lauf vom 15.11. mit VSync 10–37 ms je Aufbau, in den Läufen des Umbaus 4–5 ms). Darum wird
## der Körper je Figur nur noch EINMAL gebaut und danach nie mehr freigegeben, solange die Figur lebt:
##   _create  baut ihn (teuer) – für Passanten hinter dem Ladeschirm (prewarm, von main._settle_world über
##            crowd_spawner.prewarm_soft_cloth), höchstens WARM_BUDGET_MS lang, die nächsten zur Kamera zuerst;
##   _park    legt ihn zurück, wo früher freigegeben wurde (außer Reichweite, Schalter aus, Fahrzeug, Aufzug, Klon, Ruhe-Zone,
##            Teleport): unsichtbar, Zeichner der Engine angehalten (ohne Netz kehrt SoftBody3D._draw_soft_mesh sofort um), Jolt
##            schläft. Er BLEIBT im Physikraum – jeder neue Eintritt läse das (verformte!) Netz wieder zurück;
##   _resume  holt ihn zurück: Netz wieder dran, ALLE Punkte auf die aktuelle Haltung, Geschwindigkeiten 0 – derselbe Zustand
##            wie nach einem Neubau (die Ruhelängen der Kanten stammen weiter aus dem ersten Aufbau), aber ohne Rücklesen.
## Rang, Hysterese, BUILDS_PER_TICK, BUILD_GAP und die Schwenk-Sperre gelten unverändert auch fürs Zurückholen: Wer wann weich
## ist, bleibt wie es war. Neu gebaut wird im Spiel nur noch, wer erst im Spiel entsteht (Nachrücker, Polizei-Besatzungen)
## oder den Baum verlassen hat – und das spät im Bild statt im Physikschritt (_create_late). disable_mode ist deshalb KEEP_ACTIVE (REMOVE nähme den Körper aus dem Raum, sobald die Figur ruht); stattdessen legt
## _notification den Stoff zurück, wenn die Figur stillgelegt wird. Schalter: SW2_COAT_POOL=0 gibt wie früher frei.
##
## Gemessene Spielregeln der Engine (Prototyp 2026-10-07, 4.7.2): linear_stiffness, total_mass und simulation_precision
## werden beim AUFBAU in die Kantennachgiebigkeit gebacken (VOR add_child setzen); drag_coefficient ist unter Jolt ein
## No-Op; damping_coefficient wirkt auf die WELT-Geschwindigkeit (= Luftwiderstand); pressure_coefficient bläht einen
## offenen Rock auf (nie benutzen); jeder move_point weckt den Körper, darum wird nur bei bewegtem Anker geschrieben
## (ruhende Figur = schlafender Stoff); bewegte Kapseln als Kollisionskörper machen den Stoff unruhig (Splitter,
## Kantenstreckung 2-5), deshalb gibt es keine – die Beine/der Rumpf schieben den Stoff erst beim Zeichnen weg
## (soft_cloth.gdshader), die Physik kollidiert nur mit Boden und Gebäuden (Maske).
##
## MÄNTEL PARKEN H3 (E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 5.8, KONZEPT 10.3): Die Modus-Spalte "coat_park"
## (CAMPAIGN/FREE ROAM false, ELIMINATION true) legt einen AGENTENMANTEL (nicht budgetiert, kein Haar) in den Vorrat (_park), solange
## sein Agent außerhalb JEDER Sicht steht (lokaler Ausschnitt + Zusatzsichten, Views.in_any_view) – weg erst PARK_VIEW_M außerhalb,
## zurück (_resume über _physics_process, Baubudget wie immer) schon RESUME_VIEW_M davor, damit der Stoff vor dem Bildrand wieder weich
## ist. Geparkt wird nur ein schon gebauter Körper und nur mit Vorrat (pool): gebaut wird wie bisher am Anfang, das Zurückholen ist
## dann nur _resume. Ohne bekannte Sicht oder mit Spalte false (Einzelspieler) läuft alles wie bisher. Die Spalte wird je Mantel EINMAL
## gelesen.

const Config = preload("res://scripts/config.gd")
const CoatMesh = preload("res://scripts/characters/coat_mesh.gd")
const FigureMeshes = preload("res://scripts/characters/figure_meshes.gd")
const Walker = preload("res://scripts/characters/walker.gd")
const ActivityManager = preload("res://scripts/world/activity_manager.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const Views = preload("res://scripts/net/views.gd")          # E4a (2026-11-23), H3: in irgendeiner Sicht (lokal + Zusatzsichten)
const Modes = preload("res://scripts/data/modes.gd")         # E4a (2026-11-23), H3: Modus-Spalte coat_park (main lädt modes.gd ohnehin)
const CLOTH_SHADER = preload("res://shaders/soft_cloth.gdshader")

enum { KIND_COAT, KIND_POLICE, KIND_CAPE }

## Menü-Schalter (graphics_settings „soft_bodies“ / „soft_npc_max“ setzen diese statischen Werte)
static var enabled := Config.SOFT_COAT
static var npc_max := Config.SOFT_COAT_NPC_MAX

## Profil je Mantel-Bauart: Schlitz vorn an der Taille / am Saum (halbe Öffnung, Grad), Rumpf geschlossen?, angeheftete Reihen
## am Oberkörper (von der Schulter) und an den Beinen (ab der Taille), Zahl der Reihen mit der Rumpffarbe.
const PROFILES := {
	KIND_COAT: {"gap_top": 12.0, "gap_hem": 34.0, "closed_torso": true, "up_pins": 5, "leg_pins": 3, "split": 5},
	KIND_POLICE: {"gap_top": 8.0, "gap_hem": 26.0, "closed_torso": true, "up_pins": 5, "leg_pins": 3, "split": 5},
	KIND_CAPE: {"gap_top": 22.0, "gap_hem": 22.0, "closed_torso": false, "up_pins": 2, "leg_pins": 2, "split": 0},
}
## Profil je Frisur: Ringe und Bogen aus figure_meshes.gd (dasselbe wie das starre Netz), Spalten, Reihen, angeheftete Reihen.
## Der Bogen wird als „Lücke vorn“ gebaut: 118° heißt Spalten von 118° bis 242° (hinten).
const HAIR := {
	"long": {"gap": 118.0, "cols": 10, "rows": 7, "pins": 2},
	"mane": {"gap": 68.0, "cols": 14, "rows": 7, "pins": 2},
	"ponytail": {"gap": 0.0, "cols": 8, "rows": 6, "pins": 2},
}

## Netzauflösung Mantel: die vier Agenten fein, Passanten grob (gemessen: 16 laufende feine Capes kosteten 1,4-2,7 ms je
## Physikbild, fast alles davon die Pin-Schleife und der Soft-Body-Schritt – das grobe Netz hat ein Drittel der Punkte).
const LOD_FULL := {"cols": 26, "torso_rows": 5, "skirt_rows": 9, "leg_pins": 3}
const LOD_LITE := {"cols": 16, "torso_rows": 3, "skirt_rows": 7, "leg_pins": 2}
const TILT_BOOST := 0.3      # Anker neigt sich um diesen Anteil MEHR als der starre Schoß mit dem Bein (Prototyp: 0,75 statt 0,55)
const JUMP_LIMIT := 1.2      # Meter pro Tick; mehr = Teleport -> Stoff neu aufbauen
const LEAD := 1.0            # Vorhalt in Ticks (siehe Kopfkommentar)
const PRECISION := 8         # simulation_precision: XPBD-Teilschritte je Tick (gebacken)
const MASS := 2.0            # total_mass (gebacken)
const STIFFNESS := 0.8       # linear_stiffness (gebacken)
const DAMPING := 4.0         # damping_coefficient: Saum schleppt beim Rennen schräg hinterher (0 = schwingt ewig)
const HAIR_PRECISION := 4    # Haare: leichter, weicher, schwingen länger
const HAIR_MASS := 0.4
const HAIR_STIFFNESS := 0.7
const HAIR_DAMPING := 3.5
const COLLIDE_MASK := Config.LAYER_GROUND | Config.LAYER_BUILDINGS   # womit der Stoff kollidiert (außer auf der Bahn)
const PATH_GHOST_MIN := 12   # Ticks nach dem Ende der Kiosktreppe ohne Kollision (der Saum holt die Figur ein), siehe KIOSKTREPPE
const PATH_GHOST_MAX := 60   # … spätestens dann: hängt noch etwas unter den Sohlen, wird der Stoff neu gebaut
const PATH_FLOOR_SLACK := 0.03   # so weit (m) unter den Sohlen darf ein Punkt hängen, bevor die Kollision wieder an darf
const RANK_EVERY := 12       # Ticks zwischen zwei Rangbildungen der Passanten-Mäntel
const BUILDS_PER_TICK := 2   # Neuaufbauten je Physik-Tick (alle Mäntel zusammen)
## Beinsegmente, aus denen der Stoff-Shader (soft_cloth.gdshader) die Punkte schiebt: Radius oben/unten bei 1,8 m Körpergröße
## (humanoid_builder: Oberschenkel 0,09 -> 0,062, Unterschenkel 0,062 -> 0,042, plus Hose/Stiefel) und Länge des Unterschenkels.
const THIGH_R := Vector2(0.095, 0.072)
const SHIN_R := Vector2(0.072, 0.054)
const SHIN := 0.44
## Maße des humanoid_builder (Figuren-Koordinaten, 1,8 m): Kopf-Mittelpunkt, Kopf-Drehpunkt (Hals), Hüfte (Oberkörper-Drehpunkt)
const HEAD_Y := 1.67
const NECK_Y := 1.53
const HIP_Y := 0.92
const CLOTH_MARGIN := 0.012  # Abstand des Stoffs zum Bein (soft_cloth.gdshader, margin)
const HAIR_MARGIN := 0.018   # … des Haars zu Rumpf, Schultern und Hals

static var _raw_cache := {}        # Bauart + Profil -> Rohbau des Netzes (coat_mesh.build)
static var _texture_cache := {}    # [Rumpfmaterial, Rockmaterial] -> Farbtextur (zwei Texel)
static var _npcs: Array = []       # Passanten-Stoffe im Baum (für die Rangbildung)
static var _rank_frame := -1000
static var _build_frame := -1
static var _builds := 0
## SCHWENK-TAKT (Config.COAT_PACING, Leistungsumbau Welle B): Ein Aufbau kostet gemessen ~7,8 ms (SoftBody3D samt Jolt-Kanten).
## Passanten-Stoffe bauen deshalb höchstens einen je BUILD_GAP Physikschritte (10 je Sekunde) und keinen, solange die Kamera
## schneller als PAN_HOLD_SPEED schwenkt (ActivityManager.focus_speed) – nach dem Schwenk holen sie nacheinander auf.
const BUILD_GAP := 6
const PAN_HOLD_SPEED := 9.0
static var _npc_build_frame := -1000
## VORRAT (siehe Kopfkommentar, Ruckler 2026-11-15): aus = Körper wie früher freigeben und neu bauen (Umgebung SW2_COAT_POOL=0)
static var pool := OS.get_environment("SW2_COAT_POOL") != "0"
const WARM_BUDGET_MS := 900.0   # so lange darf das Vorwärmen hinter dem Ladeschirm insgesamt dauern (alle Aufrufe zusammen)
static var _warm_used_us := 0
## Zähler für Messläufe (census): Neubauten, aus dem Vorrat Geholte, Zurückgelegte, Freigegebene, Vorgewärmte; Zeiten in µs
static var tally := {"build": 0, "build_us": 0, "build_max_us": 0, "resume": 0, "resume_us": 0, "resume_max_us": 0,
	"park": 0, "drop": 0, "warm": 0, "warm_us": 0, "sight_park": 0}
## E4a (2026-11-23), H3: Agentenmantel weg, wenn sein Agent weiter als PARK_VIEW_M außerhalb jeder Sicht steht; zurück ab RESUME_VIEW_M
const PARK_VIEW_M := 14.0
const RESUME_VIEW_M := 8.0

var _agent: Walker
var _hair := false                    # Haarstoff statt Mantel
var _hair_style := ""
var _budgeted := false                # Passant: Obergrenze und Reichweite gelten, grobes Netz
var _cols := 26                       # Netzauflösung (LOD_FULL / LOD_LITE / HAIR)
var _torso_rows := 5
var _skirt_rows := 9
var _leg_pins := 3
var _allowed := false                 # Ergebnis der Rangbildung (nur Passanten)
var _kind := KIND_COAT
var _tails: Array[Node3D] = []        # starre Schöße des EIGENEN Körpers: [links, rechts] (Drehpunkte = Anker)
var _upper: Node3D                    # Oberkörper-Drehpunkt (Anker der oberen Reihen; bei Haaren: Rumpf für den Shader)
var _head: Node3D                     # Kopf-Drehpunkt (Anker der Haare)
var _head_xf := Transform3D()         # Haarnetz (Kopfmittelpunkt, ohne Maßstab) -> Raum des Kopf-Drehpunkts
var _top_part: MeshInstance3D         # starres Oberteil bzw. starre Strähnen (ausgeblendet, solange der weiche Stoff läuft)
var _rings: Array = []                # Profil: [y, halbe Breite, halbe Tiefe, Versatz z], absteigend
var _seam_y := 1.1
var _scale := 1.0
var _material: ShaderMaterial         # je Figur eines (Beine/Rumpf sind Uniforms), Shader und Textur sind geteilt
var _cloth_tex: Texture2D
var _hair_color := Color(0.3, 0.2, 0.1)    # Haarfarbe (aufgehellt wie character()) und Strähnenzahl für den Shader
var _hair_strands := 22.0
var _roughness := 0.75
var _legs: Array[Node3D] = []         # Hüft- und Knie-Drehpunkte [links, rechts] (Beinsegmente für den Shader)
var _knees: Array[Node3D] = []
var _female := false
var _rest_pivot: Array[Vector3] = []  # Ruhelage der Schoß-Drehpunkte im Figuren-System
var _rest_upper := Transform3D()      # Ruhelage des Oberkörper-Drehpunkts im Figuren-System
var _info: Dictionary                 # geteilter Rohbau
var _prepared := false
var _off_up := PackedVector3Array()   # Ruhelage jedes Punkts im Raum des Oberkörpers (Haare: des Kopfes) / der Schoß-Anker
var _off_left := PackedVector3Array()
var _off_right := PackedVector3Array()
var _weight := PackedFloat32Array()   # Anteil des rechten Schoß-Ankers je Punkt
var _leg_from := 0                    # erster Punkt, dessen Haltung von den Beinen kommt (darunter: Oberkörper/Kopf)
var _pins := PackedInt32Array()
var _body: SoftBody3D
var _rid := RID()
var _on := false
var _dead := false
var _rigid_hidden := false
var _last_up := Transform3D()
var _last_left := Transform3D()
var _last_right := Transform3D()
var _last_pos := Vector3.ZERO
var _last_frame := -1
var _ghost := false                   # Stoff ohne Kollision: Figur auf der Kiosktreppe oder gerade davon herunter (KIOSKTREPPE)
var _ghost_ticks := 0                 # Ticks seit dem Ende der Bahn
var _owned_mesh: Mesh                 # Netz, das dem Körper gehört – im Vorrat hängt es nicht an ihm (siehe _stow)
var _drawn := false                   # der Körper hat sein erstes Bild hinter sich (Zeichner-Puffer der Engine steht)
var _stale := false                   # der Körper hat mit der Figur den Baum verlassen: unbrauchbar, beim nächsten Tick weg
var _create_queued := false           # Neubau steht an: _process stößt ihn spät im Bild an (_create_late)
var _create_called := false           # … und hat das für dieses Mal schon getan
var _made_late := false               # _create_late hat den Körper gebaut: der nächste Tick holt ihn ohne neuen Budgetplatz
var _park_col := -1                   # E4a (2026-11-23), H3: Modus-Spalte coat_park für diesen Mantel (-1 noch nicht gelesen, 0 aus, 1 an)
var _out_of_sight := false            # E4a (2026-11-23), H3: Agent steht außerhalb jeder Sicht (mit Hysterese)


func _init() -> void:
	name = "SoftCoat"
	process_physics_priority = 100   # nach der Figur (sie läuft in _physics_process bzw. im Navigations-Callback)


func _enter_tree() -> void:
	if _budgeted:
		if _npcs.is_empty():
			_warm_used_us = 0   # erste Figur einer neuen Welt: das Vorwärm-Budget gilt je Aufbau
		_npcs.append(self)


func _exit_tree() -> void:
	_npcs.erase(self)
	# Ruckler 2026-11-15: Mit dem Baum verlässt der Körper den Physikraum; käme er zurück, baute Jolt ihn aus dem verformten
	# Netz neu (oder gar nicht, wenn er im Vorrat lag). Er wird beim nächsten Tick freigegeben, der Stoff dann neu gebaut.
	_stale = is_instance_valid(_body)
	_on = false


## Die Figur wird stillgelegt (Ruhe-Zone, versteckt, Fahrzeug: process_mode DISABLED): Der Körper liefe sonst ohne seine Pins
## weiter (KEEP_ACTIVE, siehe VORRAT). Zurücklegen, starre Teile zeigen – beim Aufwachen holt _physics_process ihn wieder.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED and _on:
		_park(true)


## Verbindet den Mantel mit dem Rig einer Figur. false, wenn das Rig keinen Mantel dieser Bauart hat (dann nichts anhängen).
## Das Rig muss das EIGENE der Figur sein (nicht die Kopie eines Klons) und in Ruhehaltung stehen (gleich nach dem Bau).
## budgeted: Passant – Obergrenze und Reichweite (siehe Kopfkommentar); false für die vier Agenten des Trupps.
func setup(agent: Walker, rig: Dictionary, budgeted := false) -> bool:
	var tails: Array = rig.get("coat", [])
	var upper = rig.get("upper")
	if tails.size() != 2 or not (upper is Node3D):
		return false
	for tail in tails:
		if not (tail is Node3D) or not tail.has_meta("coat_top_rings") or not tail.has_meta("tail"):
			return false
	var key := String(tails[0].get_meta("tail"))
	if key.begins_with("robe_"):
		_kind = KIND_CAPE
	elif key.begins_with("coat_"):
		_kind = KIND_POLICE if str(agent.get("role")) == Config.ROLE_POLICE else KIND_COAT
	else:
		return false   # Röcke ("mini", "skirt") bleiben starr
	_agent = agent
	_budgeted = budgeted
	var lod: Dictionary = LOD_LITE if budgeted else LOD_FULL
	_cols = int(lod["cols"])
	_torso_rows = int(lod["torso_rows"])
	_skirt_rows = int(lod["skirt_rows"])
	_leg_pins = int(lod["leg_pins"])
	for tail in tails:
		_tails.append(tail)
	_upper = upper
	_scale = float(_tails[0].get_meta("coat_scale"))
	_top_part = _tails[0].get_meta("coat_top_part")
	for tail in _tails:
		_rest_pivot.append(tail.get_meta("coat_rest"))
	_rest_upper = Transform3D(Basis(_upper.basis.get_rotation_quaternion()), _upper.position)
	# Profil Schulter -> Saum: Ringe des Oberteils bis kurz über der Taille, dann die Rockringe; absteigend sortiert
	var skirt: Array = _tails[0].get_meta("coat_rings")
	var top: Array = _tails[0].get_meta("coat_top_rings")
	_seam_y = float(skirt[0][0])
	for ring: Array in top:
		if ring[0] > _seam_y + 0.03:
			_rings.append([ring[0], ring[1], ring[2], ring[3]])
	for ring: Array in skirt:
		_rings.append([ring[0], ring[1], ring[2], 0.0])
	_rings.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var skirt_mat: StandardMaterial3D = _tails[0].get_meta("coat_mat")
	_cloth_tex = _cloth_texture(_tails[0].get_meta("coat_top_mat"), skirt_mat)
	_roughness = skirt_mat.roughness
	var legs: Array = rig.get("legs", [])
	var knees: Array = rig.get("knees", [])
	if legs.size() != 2 or knees.size() != 2:
		return false
	for i in 2:
		_legs.append(legs[i])
		_knees.append(knees[i])
	_female = bool(agent.get("female"))
	return true


## Verbindet lange Haare mit dem Rig einer Figur. info = rig["hair_soft"] (humanoid_builder._add_hair): {style, part, mat,
## scale, head_scale}; leer = kurze Haare, dann false (nichts anhängen).
func setup_hair(agent: Walker, rig: Dictionary, info: Dictionary, budgeted := true) -> bool:
	if info.is_empty() or not HAIR.has(String(info["style"])):
		return false
	var head = rig.get("head")
	var upper = rig.get("upper")
	if not (head is Node3D) or not (upper is Node3D) or not (info["part"] is MeshInstance3D) or not (info["mat"] is ShaderMaterial):
		return false
	name = "SoftHair"
	_agent = agent
	_hair = true
	_hair_style = String(info["style"])
	_budgeted = budgeted
	_head = head
	_upper = upper
	_scale = float(info["scale"])
	_female = bool(agent.get("female"))
	_top_part = info["part"]
	var head_scale: Vector3 = info["head_scale"]
	# das starre Netz sitzt als Kind des Kopf-Drehpunkts: um (Kopfmitte - Hals) nach oben, mit Kopf- und Figurenmaßstab
	_head_xf = Transform3D(Basis.from_scale(head_scale * _scale), Vector3(0.0, (HEAD_Y - NECK_Y) * _scale, 0.0))
	var hair_mat: ShaderMaterial = info["mat"]   # materials.hair(): Marken statt Eigenschaften
	_hair_color = hair_mat.get_meta("hair_color")
	_hair_strands = float(hair_mat.get_meta("hair_strands"))
	_roughness = float(hair_mat.get_meta("hair_rough"))
	var profile: Dictionary = HAIR[_hair_style]
	_cols = int(profile["cols"])
	return true


func is_on() -> bool:
	return _on


func body() -> SoftBody3D:
	return _body if _on else null   # ein Körper im Vorrat zählt nicht (Ruckler 2026-11-15)


## Farbtextur mit zwei Texeln (oben Rumpf, unten Rock; coat_mesh setzt v = 0,25 / 0,75) aus den Albedo-Farben der starren
## Teile (character() hat sie schon aufgehellt). Dasselbe Bild für alle Figuren mit denselben Grundmaterialien (mats.character()
## teilt seine Materialien). Der Shader (soft_cloth.gdshader) macht daraus Albedo und Eigenleuchten wie character().
static func _cloth_texture(top_base: StandardMaterial3D, skirt_base: StandardMaterial3D) -> Texture2D:
	var key := [top_base.get_instance_id(), skirt_base.get_instance_id()]
	if not _texture_cache.has(key):
		var img := Image.create_empty(1, 2, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, top_base.albedo_color)
		img.set_pixel(0, 1, skirt_base.albedo_color)
		_texture_cache[key] = ImageTexture.create_from_image(img)
	return _texture_cache[key]


func _physics_process(_delta: float) -> void:
	if _dead or _agent == null:
		return
	var frame := Engine.get_physics_frames()
	var paused := _last_frame >= 0 and frame - _last_frame > 3   # Knoten lief nicht (Fahrzeug, Aufzug, Etage aus, Ruhe-Zone)
	_last_frame = frame
	if _stale:
		_stale = false
		_drop()
	if _agent.is_dead:
		_drop()           # die Leiche behält ihr starres Oberteil bzw. Haar; ihre Schöße blendet walker.hide_coat_tails aus
		_set_top(true)
		_dead = true
		set_physics_process(false)
		return
	if _budgeted:
		_rank(frame)
	if not _wanted():
		if _on or _rigid_hidden:
			_park(true)
		return
	var pos := _agent.global_position
	var restart := _on and (paused or pos.distance_to(_last_pos) > JUMP_LIMIT)
	_last_pos = pos
	if restart:
		_park(false)      # Teleport / Wiedereinschalten: neu aufsetzen
	if _on:
		_ghost_step(_agent.is_on_script_path())   # Kiosktreppe: Kollision aus und wieder an (kann neu aufbauen lassen)
	if not _on:
		# eben spät im Bild angelegt (_create_late): sein Platz im Baubudget ist schon gezählt, jetzt nur noch holen
		var made := _made_late and is_instance_valid(_body)
		if not made and (_create_queued or not _may_build(frame) or (_budgeted and not _npc_may_build(frame))):
			if _rigid_hidden:
				_set_rigid(true)   # solange der Neuaufbau wartet, zeigt die Figur ihre starren Teile
			return
		_made_late = false
		var pt := Probe.start()
		var t0 := Time.get_ticks_usec()
		if is_instance_valid(_body):
			# Ruckler 2026-11-15: Der Körper liegt im Vorrat – nur zurückholen (kein Rücklesen von der Grafikkarte)
			_resume()
			_count("resume", Time.get_ticks_usec() - t0)
			Probe.lap("soft_coat", "resume_hair" if _hair else "resume_cloth", pt)
		elif pool:
			# Neubau (nur noch, wer erst im Spiel entsteht oder das Vorwärmen verpasst hat): SPÄT im Bild anlegen, siehe
			# _create_late; der nächste Tick holt ihn dann aus dem Vorrat. Bis dahin die starren Teile.
			_create_queued = true
			if _rigid_hidden:
				_set_rigid(true)
			return
		else:
			_build()
			_count("build", Time.get_ticks_usec() - t0)
			Probe.lap("soft_coat", "build_hair" if _hair else "build_cloth", pt)
	_drive_pins(false)


## Soll der weiche Stoff jetzt laufen?
func _wanted() -> bool:
	if not enabled or not is_visible_in_tree():
		return false
	if _budgeted and not _allowed:
		return false
	# E4a (2026-11-23), H3: Agentenmantel außerhalb jeder Sicht liegt im Vorrat (Spalte coat_park; Einzelspieler: nie). Nur mit Vorrat
	# (pool) und erst, wenn der Körper einmal gebaut ist: Er entsteht wie bisher am Anfang (hinter dem Ladeschirm), danach kostet das
	# Zurückholen nur _resume – nie ein Neubau beim ersten Hinsehen, und ohne Vorrat kein Bauen/Freigeben im Wechsel.
	if pool and not _budgeted and not _hair and is_instance_valid(_body) and _parks_out_of_sight():
		return false
	if _agent.in_vehicle != null or _agent.displaced:
		return false
	# Clone Shield: der eigene Körper (und damit Mantel und Haar) ist weg; auch während des Hologramm-Flackerns
	if _agent.has_method("is_cloned") and _agent.is_cloned():
		return false
	return not _agent.has_meta("clone_fx")


## E4a (2026-11-23), H3: Liegt dieser Agentenmantel gerade außerhalb jeder Sicht? Spalte coat_park aus (Einzelspieler) oder keine
## bekannte Sicht (kein Ausschnitt, keine Zusatzsicht): false ohne Rechnung. Hysterese: hinaus erst über PARK_VIEW_M, herein schon unter
## RESUME_VIEW_M (Abstand zum Ausschnitt, Views.in_any_view – dieselbe Formel wie activity_manager).
func _parks_out_of_sight() -> bool:
	if _park_col < 0:
		_park_col = 1 if _coat_park_column() else 0
	if _park_col == 0:
		return false
	if Views.local_edges.size() < 12 and Views.extra_count() == 0:
		return false
	var pos := _agent.global_position
	if _out_of_sight:
		_out_of_sight = not Views.in_any_view(pos, RESUME_VIEW_M)
	elif not Views.in_any_view(pos, PARK_VIEW_M):
		_out_of_sight = true
		tally["sight_park"] = int(tally["sight_park"]) + 1
	return _out_of_sight


## E4a (2026-11-23), H3: Modus-Spalte coat_park des laufenden Spiels (Modes.current); fehlt sie → false
static func _coat_park_column() -> bool:
	var v: Variant = Modes.row(Modes.current(Engine.get_main_loop() as SceneTree)).get("coat_park", false)
	return v is bool and v


## Darf in diesem Tick noch ein Stoff gebaut werden? (alle zusammen höchstens BUILDS_PER_TICK)
static func _may_build(frame: int) -> bool:
	if frame != _build_frame:
		_build_frame = frame
		_builds = 0
	if _builds >= BUILDS_PER_TICK:
		return false
	_builds += 1
	return true


## Passanten-Stoff: darf er JETZT bauen? (siehe BUILD_GAP) Zählt den Aufbau gleich mit; den Platz im Tick-Budget hat
## _may_build schon belegt – das gibt hier nichts zurück (ein verworfener Platz verschiebt höchstens einen Aufbau um einen Tick).
static func _npc_may_build(frame: int) -> bool:
	if not Config.COAT_PACING:
		return true
	if frame - _npc_build_frame < BUILD_GAP or ActivityManager.focus_speed > PAN_HOLD_SPEED:
		return false
	_npc_build_frame = frame
	return true


## Rangbildung der Passanten-Stoffe: Die nächsten `npc_max` (Capes und Haare je für sich) innerhalb von
## Config.SOFT_COAT_NPC_RANGE um den Kamera-Pivot dürfen weich sein. Schon laufende bekommen Vorrang und etwas mehr
## Reichweite (Hysterese, sonst flackert die Grenze). Schlafende Figuren (Ruhe-Zone) zählen nicht: ihr Stoff ist eingefroren.
static func _rank(frame: int) -> void:
	if frame - _rank_frame < RANK_EVERY:
		return
	_rank_frame = frame
	var focus: Vector3 = ActivityManager.focus
	var cloth: Array = []
	var hair: Array = []
	for item in _npcs:
		var coat = item
		if not is_instance_valid(coat) or not coat.is_inside_tree() or not coat.can_process():
			continue
		if not focus.is_finite():
			coat._allowed = false
			continue
		var pos: Vector3 = coat._agent.global_position
		var dist := Vector2(pos.x - focus.x, pos.z - focus.z).length()
		var limit: float = Config.SOFT_COAT_NPC_RANGE * (1.25 if coat._on else 1.0)
		if dist > limit:
			coat._allowed = false
			continue
		(hair if coat._hair else cloth).append([dist - (6.0 if coat._on else 0.0), coat])
	for list: Array in [cloth, hair]:
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in list.size():
			list[i][1]._allowed = i < npc_max


## Rohbau und Ruhelagen einmal je Figur vorbereiten (beim ersten Aufbau).
func _prepare() -> void:
	if _prepared:
		return
	_prepared = true
	_material = ShaderMaterial.new()
	_material.shader = CLOTH_SHADER
	if _cloth_tex != null:
		_material.set_shader_parameter("cloth_tex", _cloth_tex)
	_material.set_shader_parameter("roughness", _roughness)
	_material.set_shader_parameter("glow", Config.CHARACTER_GLOW)
	if _hair:
		_prepare_hair()
	else:
		_prepare_cloth()


func _prepare_cloth() -> void:
	var profile: Dictionary = PROFILES[_kind]
	var cache_key := "%d|%d|%d|%d|%d" % [_kind, hash(_rings), _cols, _torso_rows, _skirt_rows]
	if not _raw_cache.has(cache_key):
		var shoulder_y: float = _rings[0][0]
		var hem_y: float = _rings[_rings.size() - 1][0]
		var rows := PackedFloat32Array()
		var gaps := PackedFloat32Array()
		for k in _torso_rows:
			rows.append(lerpf(shoulder_y, _seam_y + 0.09, float(k) / float(_torso_rows - 1)))
			gaps.append(0.0 if profile["closed_torso"] else float(profile["gap_top"]))
		for k in _skirt_rows:
			var t := float(k) / float(_skirt_rows - 1)
			rows.append(lerpf(_seam_y, hem_y, t))
			gaps.append(lerpf(float(profile["gap_top"]), float(profile["gap_hem"]), smoothstep(0.1, 1.0, t)))
		_raw_cache[cache_key] = CoatMesh.build(_rings, rows, gaps, mini(int(profile["split"]), _torso_rows), _cols)
	_info = _raw_cache[cache_key]
	_material.set_shader_parameter("margin", CLOTH_MARGIN)
	var rest: PackedVector3Array = _info["rest"]
	_weight = _info["weight"]
	_leg_from = _torso_rows * (_cols + 1)
	var up_inverse := _rest_upper.affine_inverse()
	_off_up.resize(rest.size())
	_off_left.resize(rest.size())
	_off_right.resize(rest.size())
	for i in rest.size():
		var p := rest[i] * _scale
		_off_up[i] = up_inverse * p
		_off_left[i] = p - _rest_pivot[0]
		_off_right[i] = p - _rest_pivot[1]
	_pins = CoatMesh.row_indices(_cols, 0, mini(int(profile["up_pins"]), _torso_rows))
	_pins.append_array(CoatMesh.row_indices(_cols, _torso_rows, mini(int(profile["leg_pins"]), _leg_pins)))


func _prepare_hair() -> void:
	var profile: Dictionary = HAIR[_hair_style]
	var rows_n := int(profile["rows"])
	var gap := float(profile["gap"])
	var cache_key := "hair|%s|%d|%d" % [_hair_style, _cols, rows_n]
	if not _raw_cache.has(cache_key):
		var source: Array = FigureMeshes.HAIR_LONG_RINGS
		if _hair_style == "mane":
			source = FigureMeshes.HAIR_MANE_RINGS
		elif _hair_style == "ponytail":
			source = FigureMeshes.HAIR_PONYTAIL_RINGS
		var rings: Array = []
		for ring: Array in source:
			rings.append([ring[0], ring[1], ring[2], ring[3]])
		var top_y: float = rings[0][0]
		var bottom_y: float = rings[rings.size() - 1][0]
		var rows := PackedFloat32Array()
		var gaps := PackedFloat32Array()
		for k in rows_n:
			rows.append(lerpf(top_y, bottom_y, float(k) / float(rows_n - 1)))
			gaps.append(gap)
		_raw_cache[cache_key] = CoatMesh.build(rings, rows, gaps, 0, _cols, {"row_uv": true})
	_info = _raw_cache[cache_key]
	_material.set_shader_parameter("margin", HAIR_MARGIN)
	_material.set_shader_parameter("hair", true)
	_material.set_shader_parameter("hair_color", _hair_color)
	_material.set_shader_parameter("strands", _hair_strands)
	_material.set_shader_parameter("arc", Vector2(deg_to_rad(gap), deg_to_rad(360.0 - gap)))
	var rest: PackedVector3Array = _info["rest"]
	_weight = _info["weight"]
	_leg_from = rest.size()   # alles hängt am Kopf
	_off_up.resize(rest.size())
	for i in rest.size():
		_off_up[i] = _head_xf * rest[i]
	_pins = CoatMesh.row_indices(_cols, 0, int(profile["pins"]))


## Neubau ("build") bzw. Zurückholen ("resume") zählen (tally, für census). KEINE Logzeile je Ereignis: Eine print-Zeile kostet
## im Messlauf selbst rund 3 ms (gemessen 2026-11-15) – perf_probe meldet wie überall nur, was über 1,5 ms liegt.
func _count(what: String, usec: int) -> void:
	tally[what] = int(tally[what]) + 1
	tally[what + "_us"] = int(tally[what + "_us"]) + usec
	tally[what + "_max_us"] = maxi(int(tally[what + "_max_us"]), usec)


## Stoff in der Ruhelage an der Figur aufbauen, dann sofort auf die aktuelle Haltung setzen (alter Weg in einem Stück: nur noch
## mit SW2_COAT_POOL=0).
func _build() -> void:
	_create(false)
	_place()


## NEUBAU SPÄT IM BILD (Ruckler 2026-11-15; von _process per call_deferred, also nach allen _process und unmittelbar vor dem
## Zeichnen): Das Rücklesen beim Anlegen wartet, bis die Grafikkarte das vorige Bild fertig hat – Probe mit einem gleich großen
## Netz (vier Läufe): im Physikschritt, gleich nach dem Abschicken des Bilds, 4,4–9,4 ms je Rücklesen (Mediane 4,9–7,3), in
## _process im Median 1,3–1,7 ms (ein Lauf 4,0). Der
## späte Neubau kostete gemessen rund 3,5 ms (zwei Stück) statt 4,0–5,0 ms im Physikschritt – weniger als erhofft, aber er
## liegt nicht mehr im selben Bild wie das Aufsetzen. Der Körper kommt unsichtbar in den Vorrat; _physics_process holt ihn im
## nächsten Tick (sein Platz im Baubudget ist schon gezählt).
func _create_late() -> void:
	_create_queued = false
	_create_called = false
	if not pool or not is_inside_tree() or _dead or _stale or is_instance_valid(_body):
		return
	if not is_instance_valid(_agent) or _agent.is_dead:
		return
	var pt := Probe.start()
	var t0 := Time.get_ticks_usec()
	_create(true)
	_stow()
	_made_late = true
	_count("build", Time.get_ticks_usec() - t0)
	Probe.lap("soft_coat", "build_hair" if _hair else "build_cloth", pt)


## Körper des Stoffs anlegen: Netz in der Ruhe-Haltung an der Figur (Ruhelängen der Kanten!), SoftBody3D in den Physikraum.
## DAS ist der teure Teil (siehe VORRAT im Kopfkommentar) – je Figur läuft er nur einmal. hidden: unsichtbar bis _resume
## (Vorwärmen, _create_late). Gemessen 2026-11-15 im Spiel mit VSync, Aufbau im Physikschritt (Passanten-Haar): Netz 0,08 ms,
## Knoten und Pins 0,04 ms, add_child 3,8–5,2 ms (darin zweimal Rücklesen, das erste wartet auf die Grafikkarte), alle Punkte
## setzen 0,05–0,15 ms – zusammen 4,0–5,0 ms je Aufbau, das Bild damit 16–21 statt 13 ms; dazu beim ersten Zeichnen 0,4–0,7 ms
## (drittes Rücklesen). Vorwärmen hinter dem Ladeschirm: 81 Körper in 0,29 s. Zurückholen aus dem Vorrat: 0,07–0,12 ms, das
## Bild bleibt bei 13 ms.
func _create(hidden: bool) -> void:
	_prepare()
	# Das Netz entsteht in der RUHE-Haltung (Ruhelängen der Kanten!) und wird danach auf die Anker gesetzt
	var xf: Transform3D
	if _hair:
		xf = _head.global_transform * _head_xf
	else:
		xf = _agent.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * _scale), Vector3.ZERO)
	var mesh := CoatMesh.make_mesh(_info, xf)
	mesh.surface_set_material(0, _material)

	var cloth := SoftBody3D.new()
	cloth.name = "Cloth"
	# Weltregeln VOR dem Eintritt in den Baum: top_level + Identität, Netz schon in Weltkoordinaten
	cloth.top_level = true
	cloth.transform = Transform3D.IDENTITY
	cloth.mesh = mesh
	cloth.ray_pickable = false
	cloth.visible = not hidden
	# KEEP_ACTIVE: Der Körper bleibt im Physikraum, auch wenn die Figur stillgelegt wird (siehe VORRAT, _notification)
	cloth.disable_mode = SoftBody3D.DISABLE_MODE_KEEP_ACTIVE
	# Was in die Kanten gebacken wird, VOR add_child
	cloth.simulation_precision = HAIR_PRECISION if _hair else PRECISION
	cloth.total_mass = HAIR_MASS if _hair else MASS
	cloth.linear_stiffness = HAIR_STIFFNESS if _hair else STIFFNESS
	cloth.damping_coefficient = HAIR_DAMPING if _hair else DAMPING
	cloth.collision_layer = Config.LAYER_COAT          # niemand fragt dieses Bit ab (Klick, Schüsse, Blick, Navigation)
	# auf der Kiosktreppe gebaut (Budget, Schalter): gleich ohne Kollision, sonst hakt er sich schon im ersten Tick ein
	cloth.collision_mask = 0 if _agent.is_on_script_path() else COLLIDE_MASK
	for v in _pins:
		cloth.set_point_pinned(v, true)
	add_child(cloth)
	_body = cloth
	_rid = cloth.get_physics_rid()
	_owned_mesh = null
	_drawn = false
	if not RenderingServer.frame_post_draw.is_connected(_first_draw_done):
		RenderingServer.frame_post_draw.connect(_first_draw_done, CONNECT_ONE_SHOT)


## Nach dem ersten Bild eines neuen Körpers: Der Zeichner der Engine hat seinen Puffer angelegt (das letzte Rücklesen). Erst
## jetzt darf ein Körper im Vorrat sein Netz abgeben – sonst holte das erste Zurückholen dieses Rücklesen im Spiel nach.
func _first_draw_done() -> void:
	if not is_instance_valid(_body):
		return
	_drawn = true
	if not _on and not _stale and _body.mesh != null:
		_owned_mesh = _body.mesh
		_body.mesh = null


## Stoff einschalten und ALLE Punkte auf die aktuelle Haltung setzen (frisch gebaut oder aus dem Vorrat geholt; die Figur kann
## mitten im Schritt stehen). Identität setzt die Geschwindigkeiten auf 0.
func _place() -> void:
	_on = true
	_set_rigid(false)
	# auf der Kiosktreppe: ohne Kollision (siehe KIOSKTREPPE)
	_ghost = _agent.is_on_script_path()
	_ghost_ticks = 0
	_body.collision_mask = 0 if _ghost else COLLIDE_MASK
	var up := _upper_frame()
	var left := _anchor(0)
	var right := _anchor(1)
	for i in _off_up.size():
		PhysicsServer3D.soft_body_move_point(_rid, i, _pose(i, up, left, right))
	PhysicsServer3D.soft_body_set_transform(_rid, Transform3D.IDENTITY)
	_last_up = up
	_last_left = left
	_last_right = right
	_update_caps()


## Körper aus dem Vorrat zurückholen (siehe VORRAT): Netz wieder dran (der Zeichner der Engine läuft damit wieder), sichtbar,
## dann wie nach einem Neubau auf die Haltung der Figur. Kein Rücklesen von der Grafikkarte, keine neuen Kanten.
func _resume() -> void:
	if _body.mesh == null:
		_body.mesh = _owned_mesh
	_body.visible = true
	_place()


## Körper in den Vorrat legen: unsichtbar, ohne Netz (SoftBody3D._draw_soft_mesh kehrt dann sofort um – sonst schriebe die
## Engine jedes Bild alle Punkte in den Grafikspeicher), Jolt schläft. Vor seinem ersten Bild behält er das Netz noch
## (_first_draw_done nimmt es ihm danach ab).
func _stow() -> void:
	_body.visible = false
	if _drawn and _body.mesh != null:
		_owned_mesh = _body.mesh   # das eigene, dynamische Netz des Körpers (SoftBody3D._become_mesh_owner) – hier festhalten
		_body.mesh = null
	PhysicsServer3D.soft_body_set_state(_rid, PhysicsServer3D.BODY_STATE_SLEEPING, true)


## VORWÄRMEN hinter dem Ladeschirm (main._settle_world über crowd_spawner.prewarm_soft_cloth; darf mehrmals gerufen werden):
## baut die Körper aller Passanten-Stoffe, die noch keinen haben, und legt sie gleich in den Vorrat – die nächsten zum
## Kamera-Pivot zuerst, je Aufruf höchstens slice_ms, alle Aufrufe zusammen höchstens WARM_BUDGET_MS (wer dann noch fehlt, baut
## wie früher erst im Spiel). Die starren Teile der Figuren bleiben unberührt. Nichts zu tun, wenn weicher Stoff im Menü aus ist.
## Liefert, wie viele noch fehlen.
static func prewarm(slice_ms := WARM_BUDGET_MS) -> int:
	if not pool or not enabled or npc_max <= 0:
		return 0
	var left_us := int(WARM_BUDGET_MS * 1000.0) - _warm_used_us
	if left_us <= 0:
		return 0
	var focus: Vector3 = ActivityManager.focus
	var todo: Array = []
	for item in _npcs:
		var coat = item
		if not is_instance_valid(coat) or not coat.is_inside_tree() or coat._dead or is_instance_valid(coat._body):
			continue
		if not is_instance_valid(coat._agent) or coat._agent.is_dead:
			continue
		var pos: Vector3 = coat._agent.global_position
		todo.append([Vector2(pos.x - focus.x, pos.z - focus.z).length() if focus.is_finite() else 0.0, coat])
	if todo.is_empty():
		return 0
	todo.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var limit := mini(left_us, int(slice_ms * 1000.0))
	var t0 := Time.get_ticks_usec()
	var done := 0
	for entry: Array in todo:
		var coat = entry[1]
		coat._create(true)
		coat._stow()
		done += 1
		if Time.get_ticks_usec() - t0 >= limit:
			break
	var used := Time.get_ticks_usec() - t0
	_warm_used_us += used
	tally["warm"] = int(tally["warm"]) + done
	tally["warm_us"] = int(tally["warm_us"]) + used
	print("Weicher Stoff: %d Passanten-Stoffe vorgewärmt in %.0f ms (%d fehlen noch, Vorwärmen gesamt %.0f ms)" % [done,
		used / 1000.0, todo.size() - done, _warm_used_us / 1000.0])
	return todo.size() - done


## Bestand für Messläufe: laufende Passanten-Stoffe (Haare / Capes), Körper im Vorrat, Knoten – dazu die Zähler (tally)
static func census() -> Dictionary:
	var out: Dictionary = tally.duplicate()
	var hair_on := 0
	var cloth_on := 0
	var stored := 0
	for item in _npcs:
		var coat = item
		if not is_instance_valid(coat):
			continue
		if coat._on:
			if coat._hair:
				hair_on += 1
			else:
				cloth_on += 1
		elif is_instance_valid(coat._body):
			stored += 1
	out["hair_on"] = hair_on
	out["cloth_on"] = cloth_on
	out["stored"] = stored
	out["nodes"] = _npcs.size()
	return out


## Haltung eines Punkts: obere Reihen am Oberkörper (Haare: alle am Kopf), der Rest zwischen den beiden Schoß-Ankern überblendet.
func _pose(i: int, up: Transform3D, left: Transform3D, right: Transform3D) -> Vector3:
	if i < _leg_from:
		return up * _off_up[i]
	return (left * _off_left[i]).lerp(right * _off_right[i], _weight[i])


## Pins nachführen. Nur bei bewegtem Anker schreiben: jeder move_point weckt den Körper, die ruhende Figur lässt Jolt schlafen.
func _drive_pins(force: bool) -> void:
	# Auf der Bahn hat die Figur sich in diesem Tick schon bewegt (walker._script_step): kein Vorhalt (siehe KIOSKTREPPE)
	# Ebenso ohne Ausweichen (walker.moved_own_tick, RVO-LOD): Die Figur ging schon in ihrem eigenen Schritt
	var lead := Vector3.ZERO if _agent.is_on_script_path() or _agent.moved_own_tick \
		else _agent.velocity * (get_physics_process_delta_time() * LEAD)
	var up := _upper_frame()
	var left := _anchor(0)
	var right := _anchor(1)
	up.origin += lead
	left.origin += lead
	right.origin += lead
	if not force and up == _last_up and left == _last_left and right == _last_right:
		return
	_last_up = up
	_last_left = left
	_last_right = right
	for v in _pins:
		PhysicsServer3D.soft_body_move_point(_rid, v, _pose(v, up, left, right))


## KIOSKTREPPE (siehe Kopfkommentar): Solange die Figur eine Bahn geht, kollidiert der Stoff mit nichts. Danach bleibt das so,
## bis er frei über den Sohlen hängt (frühestens PATH_GHOST_MIN Ticks); hängt nach PATH_GHOST_MAX Ticks noch etwas darunter
## (z. B. von einem Abbruch an ein Wegende gesetzt), wird er freigegeben – _physics_process baut ihn im selben Tick neu.
func _ghost_step(scripted: bool) -> void:
	if scripted:
		_ghost_ticks = 0
		if not _ghost:
			_ghost = true
			_body.collision_mask = 0
		return
	if not _ghost:
		return
	_ghost_ticks += 1
	if _ghost_ticks < PATH_GHOST_MIN:
		return
	if _hangs_free():
		_ghost = false
		_body.collision_mask = COLLIDE_MASK
	elif _ghost_ticks >= PATH_GHOST_MAX:
		_ghost = false
		_park(false)     # Neuaufsetzen gleich danach (wartet es aufs Baubudget, zeigt die Figur solange die starren Teile)


## Hängt kein freier Punkt tiefer als die Sohlen (Mantel: der Rock unter den Rumpfreihen; Haare: alle)? Sonst läge er nach dem
## Einschalten der Kollision unter dem Pflaster bzw. in der Ground-Box und käme nicht mehr los.
func _hangs_free() -> bool:
	var floor_y := _agent.global_position.y - PATH_FLOOR_SLACK
	for i in range(0 if _hair else _leg_from, _off_up.size()):
		if PhysicsServer3D.soft_body_get_point_global_position(_rid, i).y < floor_y:
			return false
	return true


## Beinsegmente (Mantel) bzw. Rumpfsegmente (Haare) für den Stoff-Shader aus der aktuellen Haltung der Figur (jedes BILD, nicht
## jeden Tick: Die Figur setzt ihre Haltung im Navigations-Rückruf NACH unserem Tick, ein Tick alter Beine ließen den Stoff um
## bis zu 14 cm am Bein vorbei schieben).
func _process(_delta: float) -> void:
	if _on and not _dead:
		_update_caps()
	elif _create_queued and not _create_called:
		_create_called = true
		_create_late.call_deferred()   # nach allen _process dieses Bilds, unmittelbar vor dem Zeichnen


func _update_caps() -> void:
	if _material == null:
		return
	var caps := PackedVector4Array()
	caps.resize(8)
	if _hair:
		# Rumpf (Wirbelsäule), Schulterlinie und Hals im Raum des Oberkörper-Drehpunkts – die Haare liegen auf dem Rücken
		if not is_instance_valid(_upper):
			return
		var f := (0.9 if _female else 1.0)
		var xf := _upper.global_transform
		var s := _scale
		var parts := [
			[Vector3(0.0, 1.0, 0.01), 0.115 * f, Vector3(0.0, 1.46, 0.0), 0.115 * f],   # Rücken
			[Vector3(-0.17, 1.44, 0.0), 0.075 * f, Vector3(0.17, 1.44, 0.0), 0.075 * f], # Schultern
			[Vector3(0.0, 1.46, 0.0), 0.055, Vector3(0.0, 1.6, 0.0), 0.055],             # Hals
		]
		for i in parts.size():
			var a: Vector3 = xf * Vector3(parts[i][0].x * s, (parts[i][0].y - HIP_Y) * s, parts[i][0].z * s)
			var b: Vector3 = xf * Vector3(parts[i][2].x * s, (parts[i][2].y - HIP_Y) * s, parts[i][2].z * s)
			caps[i * 2] = Vector4(a.x, a.y, a.z, float(parts[i][1]) * s)
			caps[i * 2 + 1] = Vector4(b.x, b.y, b.z, float(parts[i][3]) * s)
		_material.set_shader_parameter("body_basis", xf.basis.orthonormalized())
	else:
		if not is_instance_valid(_legs[0]) or not is_instance_valid(_knees[0]):
			return
		var f := _scale * (0.92 if _female else 1.0)
		for i in 2:
			var hip := _legs[i].global_position
			var knee_node := _knees[i]
			var knee := knee_node.global_position
			var ankle := knee_node.global_transform * Vector3(0.0, -SHIN * _scale, 0.0)
			caps[i * 4] = Vector4(hip.x, hip.y, hip.z, THIGH_R.x * f)
			caps[i * 4 + 1] = Vector4(knee.x, knee.y, knee.z, THIGH_R.y * f)
			caps[i * 4 + 2] = Vector4(knee.x, knee.y, knee.z, SHIN_R.x * f)
			caps[i * 4 + 3] = Vector4(ankle.x, ankle.y, ankle.z, SHIN_R.y * f)
		_material.set_shader_parameter("body_basis", _agent.global_transform.basis.orthonormalized())
	_material.set_shader_parameter("caps", caps)


## Bezugssystem des Oberkörpers im Raum (Neigung, Wippen und Drehung kommen aus walker._animate_body); bei Haaren das des Kopfes.
func _upper_frame() -> Transform3D:
	if _hair:
		return Transform3D(Basis(_head.global_transform.basis.get_rotation_quaternion()), _head.global_position)
	return _agent.global_transform * Transform3D(Basis(_upper.basis.get_rotation_quaternion()), _upper.position)


## Bezugssystem eines Schoß-Drehpunkts im Raum: Lage und Drehung kommen aus walker.gd (Beine, Hocke); beim Gehen
## kippt der Anker etwas MEHR als der starre Schoß, in der Hocke genau wie dieser (Anteil _squat). Haare brauchen keinen.
func _anchor(side: int) -> Transform3D:
	if _hair:
		return Transform3D()
	var tail := _tails[side]
	var boost := 1.0 + TILT_BOOST * clampf(1.0 - _agent._squat, 0.0, 1.0)
	return _agent.global_transform * Transform3D(Basis.from_euler(Vector3(tail.rotation.x * boost, tail.rotation.y, 0.0)),
		tail.position)


## Stoff ausschalten – der Körper kommt in den Vorrat (siehe VORRAT; mit SW2_COAT_POOL=0 wird er wie früher freigegeben).
## restore_rigid: starre Teile wieder zeigen (Fahrzeug, Aufzug, Klon, Etage aus, außer Reichweite, Schalter aus – die Figur
## lebt). Beim Teleport/Wiedereinschalten bleibt es dem Aufrufer überlassen (gleich wird neu aufgesetzt).
func _park(restore_rigid: bool) -> void:
	if not pool:
		_drop()
	else:
		if _on and is_instance_valid(_body):
			_stow()
			tally["park"] = int(tally["park"]) + 1
		_on = false
	if restore_rigid:
		_set_rigid(true)


## Körper wirklich freigeben: am Tod der Figur (die Leiche braucht ihn nie mehr) und wenn er den Baum verlassen hat.
func _drop() -> void:
	if is_instance_valid(_body):
		_body.visible = false
		_body.queue_free()
		tally["drop"] = int(tally["drop"]) + 1
	_body = null
	_rid = RID()
	_owned_mesh = null
	_drawn = false
	_on = false


## Netze der starren Teile ein-/ausblenden – auf Kind-Ebene: Den Drehpunkt selbst blenden Tod (hide_coat_tails) und der
## Klon-Wechsel (CloneFx) ein und aus, das soll sich nicht in die Quere kommen. Ausgeblendete tragen die Marke "soft_hidden"
## (Node.duplicate() kopiert Metadaten): agent._clean_copy blendet sie im Klon-Abbild wieder ein.
func _set_rigid(on: bool) -> void:
	_rigid_hidden = not on
	_set_top(on)
	for tail in _tails:
		if not is_instance_valid(tail):
			continue
		for child in tail.get_children():
			if child is Node3D:
				_mark(child as Node3D, on)


func _set_top(on: bool) -> void:
	if is_instance_valid(_top_part):
		_mark(_top_part, on)


static func _mark(node: Node3D, on: bool) -> void:
	node.visible = on
	if on:
		if node.has_meta("soft_hidden"):
			node.remove_meta("soft_hidden")
	else:
		node.set_meta("soft_hidden", true)
