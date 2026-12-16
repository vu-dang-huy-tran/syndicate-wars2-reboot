extends Node3D
## dropship.gd – Das Space-Shuttle, das Fraktionsleute in die Stadt bringt. Polizei, Punks, Miliz, Church und
## das fremde Syndikat treten nicht mehr aus einer Haustür: Sie werden zu ihrer Zentrale GEFLOGEN und dort
## aus dem schwebenden Shuttle HERUNTERGEBEAMT. Das Shuttle landet nie. Bewohner (Zivilisten, Ärzte) kommen
## weiterhin aus den Hochhäusern – das ist nicht Sache dieser Datei.
##   AUFTRAG:    deliver(near, on_arrival) sucht um "near" (die Tür der Zentrale) einen BEAMPUNKT und schickt
##               ein Shuttle los. Gibt es keinen Punkt oder sind schon Config.SHUTTLE_MAX_ACTIVE Shuttles unterwegs, wird der
##               Auftrag abgelehnt (false) – der Auftraggeber versucht es beim nächsten Takt wieder. Es gibt
##               KEINEN Ersatzweg: Wird nicht geliefert, erscheint auch niemand. Ob die Zentrale noch steht,
##               prüft der Auftraggeber (faction_squads._hq_alive). on_arrival wird GENAU EINMAL gerufen, mit
##               dem Beampunkt, in dem Moment, in dem die Figur im Strahl erscheint – und nie, wenn der Flug
##               vorher abgebrochen wird (Spielende, Frist).
##   BEAMPUNKT:  Ein Ring von 9–17 m um die Tür wird in zwölf Richtungen abgesucht (_find_spot). Der Punkt muss
##               auf dem NavMesh liegen (closest_point; ein exaktes (0,0,0) wird verworfen – das liefert die
##               Karte, solange sie nicht synchron ist) UND auf Gehweg oder Zebrastreifen (is_walkway – dort
##               kann eine Figur stehen, auf der Fahrbahn oder im Türdurchgang nicht). SENKRECHT darüber muss
##               es frei sein (_column_clear, Raycasts gegen Config.LAYER_BUILDINGS): die Mitte vom Boden bis
##               zur Anflughöhe, damit der Strahl durchkommt und das Shuttle nicht in einem Hochhaus hängt; Bug,
##               Heck und beide Flügel erst ab knapp unter der Schwebehöhe, damit ein Flügel über einem
##               niedrigen Dach kein Ausschlussgrund ist. Der Rumpf richtet sich längs der Straße aus
##               (_street_heading). Die Figur erscheint GENAU am Beampunkt, senkrecht unter dem Shuttle.
##   FLUG:       ANFLUG   entsteht in Reiseflughöhe (Config.SHUTTLE_CRUISE_ALTITUDE, über der Turmspitze mit
##                        58,6 m) und Config.SHUTTLE_SPAWN_DISTANCE entfernt, den Kurs um SPAWN_SKEW neben der
##                        Peilung – so fliegt es eine sichtbare Kurve mit Querneigung ein. Fahrt nach der
##                        Bremsweg-Regel v = sqrt(2·a·d): beschleunigt weich,
##                        bremst weich und steht über dem Punkt, ohne je eine Geschwindigkeit „umzuschalten“.
##               SINKFLUG senkrecht bis auf die SCHWEBEHÖHE: bis Config.SHUTTLE_SINK_MAX, dann ausgeflart (Sinkrate =
##                        sqrt(2·FLARE·h) + FINAL_SINK). FLARE liegt unter der Bremsrate SINK_BRAKE, damit
##                        die Sinkrate der Kurve folgen KANN – bei gleichen Werten hinkte sie 2 m/s hinterher
##                        und das Shuttle sackte 2 m unter die Schwebehöhe. Endet HOVER_ENTER darüber; den
##                        Rest schwingt die Höhenregelung des Schwebeflugs weich aus (gut 0,3 m Durchsacken,
##                        wie ein Hubschrauber, der die Höhe fängt).
##               SCHWEBEN hält Höhe und Ort, aber nicht wie angenagelt: zwei ungleiche Sinusse fürs Wippen,
##                        kleines Schlingern, Nicken und Gieren der Regelung und alle paar Sekunden eine Bö,
##                        die es seitlich versetzt (halbe Sinuswelle, Rückstellung über SETTLE_RATE) – dasselbe
##                        „etwas unstabile“ Gefühl wie bei den Polizeidrohnen. Dann der BEAM (unten), danach
##                        Config.SHUTTLE_HOVER_LEAVE Sekunden Ruhe und Start. Alles zusammen gut 4 s.
##               START    senkrecht steigen, ab DEPART_CLIMB_OVER über der Schwebehöhe beschleunigt davon und
##                        steigend – aber NUR auf freier Bahn: Ab halber Abflughöhe wird die Abflugbahn (Mitte und
##                        beide Flügelspitzen, mit dem Steigwinkel DEPART_CLIMB/DEPART_SPEED, bis hinauf zur
##                        Reiseflughöhe) gegen Gebäude abgetastet (_depart_clear, alle DEPART_PROBE_EVERY s drei
##                        Strahlen). Ist sie versperrt, steigt es auf der Stelle weiter, bis sie frei ist, notfalls
##                        bis zur Reiseflughöhe (dort ist nichts mehr). Nötig, weil der Gehweg neben einem
##                        Wahrzeichen nicht immer geradeaus weiterläuft: Vor der Prüfung flog ein Abflug längs
##                        x = 172 in 40 m Höhe durch ein Haus (17 von 17714 Messpunkten im Gebäude). Im Abflug
##                        wird weiter nachgemessen (DEPART_PROBE_AHEAD voraus); steht doch etwas im Weg, zieht es
##                        DEPART_PULL_UP-fach steiler hoch und halbiert die Fahrt. Bei Zoom 45 ist ohnehin nur bis
##                        17,8 m über dem Beampunkt etwas zu sehen – ob es darüber schräg oder senkrecht steigt,
##                        sieht der Spieler nicht. Entfernt, sobald es REMOVE_DISTANCE vom Kamera-Pivot weg ist.
##               Gemessen: Anflug ~5,4 s, Sinkflug ~6,1 s, Schweben ~4,4 s (Figur nach ~2,8 s davon), Start
##               bis zum Entfernen ~8,8 s; Auftrag bis Figur ~14,2 s.
##   SCHWEBEHÖHE Config.SHUTTLE_HOVER_ALTITUDE = 12 m über dem Beampunkt. Höher wäre schöner, ist aber NICHT im Bild: Die
##               Kamera hat 40° Öffnung bei 50° Neigung, sieht also nur, was 30°–70° unter ihr liegt, und sie
##               steht 0,766·Zoom hoch. Senkrecht über dem Pivot ist damit sichtbar bis 0,395·Zoom: 17,8 m bei
##               Zoom 45, 9,9 m bei Zoom 25, 27,6 m bei Zoom 70 – 30 oder 40 m Höhe lägen bei JEDEM Zoom über
##               dem oberen Bildrand (im Bild geprüft: bei 34 m ist bei Zoom 45 nichts zu sehen). 12 m ist das
##               Doppelte der Drohnen (6,2 m), über den Dächern der drei- bis viergeschossigen Blöcke, bei
##               Zoom 45 auf 59 % zur Oberkante über dem Beampunkt und noch im Bild, wenn der Beampunkt bis
##               10 m hinter dem Pivot liegt (bei 14 m nur 6,6 m – dann war es mit dem Pivot auf der Tür schon
##               am Rand); bei Zoom 70 knapp über der Mitte. Bei Zoom 25 sieht man es nur, wenn der Beampunkt im unteren
##               Bilddrittel liegt (Pivot 4–13 m dahinter) – sonst kommt der Strahl von oben ins Bild und das
##               Shuttle bleibt „im Himmel“. Reiseflughöhe und Beampunkt-Suche sind davon unabhängig.
##   BEAM:       Ein schlanker Strahl von der Beamlinse unter dem Rumpf senkrecht zum Boden, je Flug gebaut
##               (_beam_build) und danach freigegeben (_beam_free) – ohne laufenden Beam kostet er nichts.
##               Zwei geteilte MeshFactory-Zylinder: ein dünner heller KERN (Radius 0,16 m, Farbe·2,2 bei
##               Alpha 0,7 -> ~1,5 im Bild) und ein breiter, schwacher HOF (0,55 m, ·1,2 bei Alpha 0,25 ->
##               ~0,3). Beide additiv, unbeleuchtet, halbdurchsichtig; nur wo beide übereinanderliegen, geht
##               die Summe (~1,85) über die Glow-Schwelle 1,6 – ein schmaler leuchtender Faden im
##               durchscheinenden Cyan. Die erste Fassung (Kern ·2,6/0,8 = 2,1, Hof ·1,8/0,3, Radien 0,26/
##               0,7 m) war bei Zoom 25 ein 4 m breites, weiß ausgebranntes Band, in dem die Figur verschwand.
##               Am Boden ein Ring (Torus) und ein Fleck, die mit dem Strahl wachsen, dazu das EINE Licht des
##               Shuttles (kaltes Weiß-Cyan, Reichweite 9 m) – erst der Lichtfleck auf dem Asphalt verkauft
##               den Beam. Zeitplan ab Schwebebeginn:
##                 1,0 s  Ruhe, die Linse leuchtet auf (Materialwechsel, geteilt),
##                 0,45 s AUFBAU: der Strahl schießt vom Rumpf zum Boden (Länge wächst, ausgebremst am Boden),
##                        Ring und Fleck erscheinen, sobald er unten ankommt,
##                 1,7 s  STEHEN mit feinem Flackern; nach 1,3 s davon ERSCHEINT die Figur (spät, denn sie läuft
##                        sofort los – so steht der Strahl nicht über dem leeren Punkt): on_arrival(spot),
##                        Signal delivered, Lichtsäule (Fx.column, wie combat._update_displaced), aufblühende
##                        Kugel und Ring (Fx.sphere, Fx.ring), dazu der Teleport-Klang (time_machine.wav),
##                 0,5 s  ABBAU: der Strahl zieht sich vom Boden zum Rumpf zurück und wird dünner,
##                 0,7 s  Ruhe, dann Start.
##               Farbe BEAM_COLOR (0,62/0,90/1,0): kaltes Weiß-Cyan – der Teleport-Look des Displacers und der
##               Neon-Ton der Stadt; warm (Bernstein) wäre ein Suchscheinwerfer, kein Beamen.
##   BEWEGUNG:   Position und Höhe stehen in EIGENEN Feldern (heading, speed, sink, climb, alt) und werden
##               integriert; yaw/pitch/roll sind gedämpfte eigene Felder, die nur GESCHRIEBEN werden. Wippen,
##               Schlingern und Bö kommen als Zuschlag auf den Knoten – nie wird die eigene rotation
##               zurückgelesen (das schaukelt sich auf; police_drones.gd hat dieselbe Regel). Querneigung folgt
##               der Drehrate, das Nicken der Beschleunigung (Bug senkt sich beim Beschleunigen, hebt sich beim
##               Bremsen). Die Unruhe des Schwebeflugs blendet über ein gedämpftes Feld (hover) ein und aus.
##   MODELL:     Nach der Vorlage: WEISSER, langer, kantiger Rumpf (12 m, 4:1) mit V-förmig zulaufender Nase
##               aus gedrehten Boxen, zwei gepfeilte Deltaflügel tief am Rumpf, hohes Heckleitwerk mit zwei
##               Finnen, vier Triebwerksdüsen mit Abgasfahnen, sieben sehr dünne Nadeln nach vorn, schräg oben
##               und hinten (tapered_cylinder, Radius 1,5–6 cm) mit leuchtenden Spitzen. Weiß heißt Albedo
##               0,88–0,92, fast ungesättigt. Mit reinem Albedo (materials.make) war der Rumpf im Bild aber
##               BLAU (gemessen 86/128/163, in den Slums 55/81/180): Der Mond leuchtet (0,45/0,50/0,85) bei
##               Energie 0,45, das Ambientlicht (0,3/0,36/0,55) bei 0,28 – ein weißes Albedo liefert
##               (0,25/0,29/0,49). Darum tragen Rumpf, Flügel und Leitwerk das Figuren-Material
##               (materials.character): dasselbe Albedo plus Eigenleuchten CHARACTER_GLOW 0,5 (absolut ~0,45,
##               weit unter GLOW_THRESHOLD 1,6 – kein Glow, keine Lichtwolke; genau die Lösung, mit der die
##               Figuren nachts lesbar bleiben) und Randlicht. Gemessen: Rumpfton 183/192/206 = Weiß, Kanten
##               scharf. Wer es ohne Eigenleuchten will: in _build mats.make statt mats.character, sonst
##               nichts. Damit die Form nachts lesbar bleibt, sind die Facetten abgesetzt: Flügel und
##               Leitwerk ein wenig grauer als der Rumpf, dunkle Kanzel mit dunklem Rahmen, dunkle Düsen,
##               dunkle Flügelpods, zwei dunkle Fugenbänder um den Rumpf, dunkler Kiel und dunkle Nadeln (vor
##               dem weißen Rumpf verschwänden helle Nadeln). Kufen gibt es nicht mehr: Das Shuttle setzt nie
##               auf, statt der Kufen sitzt unter dem Rumpf die Beamlinse. Alles unter EINEM skalierten Knoten
##               "Shell" (Config.SHUTTLE_SCALE) aus geteilten MeshFactory-Meshes und geteilten Materialien der
##               MaterialLibrary. 53 MeshInstance3D je Shuttle, kein Schattenwurf, keine GI.
##               Positionslichter: rot links, grün rechts (Luftfahrt), weißer Doppelblitz auf dem Leitwerk.
##   LICHT:      EIN OmniLight3D je Shuttle, und zwar nur während des Beams am Boden (Teil des Beam-Knotens,
##               shadow_enabled = false). In der Luft braucht es keins: aus 12 m erreicht kein Punktlicht den
##               Asphalt. Düsen, Fahnen und Beamlinse wechseln zwischen GETEILTEN emissiven Materialstufen
##               (materials.emissive ist gecacht, nichts wird verändert); Energien 1,0 / 1,75 / 2,5 bleiben
##               unter der Grenze, ab der AgX nach Weiß entsättigt (~2,5, GLOW_THRESHOLD 1,6).
##   SOUND:      Kein eigenes Shuttle-Geräusch vorhanden. Genommen wird die Rotorschleife der Polizeidrohnen
##               (Config.SFX_DRONE_FLIGHT_PATH), um fast eine Oktave tiefer gestimmt (ENGINE_PITCH 0,55): So
##               klingt sie wie eine schwere Turbine und nicht wie eine Drohne, wird mit mehr Schub etwas
##               höher und ist nur in der Nähe zu hören. Der Stream wird einmal geladen und geteilt. Beim
##               Erscheinen der Figur der Teleport-Klang des Displacers (BEAM_SOUND) – wenn sound_effects da
##               ist, sonst schweigt es. Ohne Datei kein Fehler, nur eine Warnung.
##   LEISTUNG:   Höchstens Config.SHUTTLE_MAX_ACTIVE (2) Shuttles, je 53 Meshes, ein Licht, ein 3D-Ton, im
##               Beam 4 Meshes mehr; Pfadsuche nur beim Auftrag (höchstens 36 Kandidaten mit je bis zu 5
##               Raycasts und einer Gehweg-Abfrage), im Start und Abflug drei Raycasts alle DEPART_PROBE_EVERY
##               Sekunden. Eigener Zufall (SEED_OFFSET), damit sich die Stadt nicht verschiebt.
##   FRIST:      Ein Shuttle darf nie hängenbleiben: Nach Config.SHUTTLE_MAX_FLIGHT Sekunden steigt es auf, was auch immer
##               es gerade tut (ein laufender Beam wird abgebrochen); nach Config.SHUTTLE_MAX_LIFE wird es entfernt.
##               _exit_tree räumt alles weg.

const Config = preload("res://scripts/config.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const MaterialLibrary = preload("res://scripts/util/material_library.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## Multiplayer Stufe 0 (2026-11-17): Abflug verschwindet erst weit weg vom NÄCHSTEN Pivot (Zusatzsichten, _depart)
const Views = preload("res://scripts/net/views.gd")
## Multiplayer Stufe 3b (2026-11-18): Spiel-ID eines Flugs (nur mit net_bus vergeben)
const NetIds = preload("res://scripts/net/net_ids.gd")

## Die Stellschrauben (Zahl der Shuttles, Größe, Schwebe- und Reiseflughöhe, Fahrt, Beamzeiten, Suchringe, Fristen)
## stehen in Config im Block „Space-Shuttle“ (SHUTTLE_*) – EINE Wahrheit je Wert. Hier nur die Feinwerte von
## Bewegung, Beam-Aussehen und Modell.
## Eigener Zufall. Belegt sind: 7001, 7103, 7211, 7331, 7717, 7823, 7919, 4242, 8081 (+1), 8117 (+1, +2).
const SEED_OFFSET := 7919
const VIEW_RANGE := 260.0            # Sichtweite der Teile, damit kein LOD sie kürzt (es fliegt 72 m hoch)

## Anflug (Höhe, Abstand und Reisefahrt: Config.SHUTTLE_CRUISE_ALTITUDE, _SPAWN_DISTANCE, _CRUISE_SPEED)
const SPAWN_SKEW := 0.42             # rad: Anfangskurs neben der Peilung -> eine sichtbare Kurve mit Querneigung
const ACCEL := 8.0                   # m/s² beim Beschleunigen
const BRAKE := 6.5                   # m/s² beim Bremsen
const BRAKE_RULE := 5.2              # Bremsweg-Regel v = sqrt(2·BRAKE_RULE·d): MUSS unter BRAKE liegen, damit die
                                     # Fahrt der Kurve folgen KANN. Mit BRAKE selbst hinkte sie nach, das Shuttle
                                     # schoss über den Punkt hinaus, nahm wieder Fahrt auf und drehte eine 10-s-Schleife
const TURN_RATE := 0.9               # rad/s: Kurvenradius bei 20 m/s gut 20 m
const ARRIVE_DISTANCE := 1.2         # so nah über dem Punkt beginnt der Sinkflug
const ARRIVE_BEHIND := 8.0           # liegt der Punkt schon HINTER dem Shuttle, beginnt der Sinkflug ebenfalls (den
                                     # Restversatz zieht er heraus) – nie eine Schleife
const MAX_STEP := 0.025              # längster Integrationsschritt (s): ein Ruckler (Bild speichern, Einsturz) wird in
                                     # Teilschritten gerechnet, sonst verfehlt die Fahrt die Bremskurve

## Sinkflug und Schweben (Schwebehöhe und schnellstes Sinken: Config.SHUTTLE_HOVER_ALTITUDE, _SINK_MAX)
const SINK_ACCEL := 8.0
const SINK_BRAKE := 6.0              # m/s²: so schnell darf die Sinkrate höchstens abgebaut werden
const FLARE := 4.0                   # Ausflaren: Sinkrate = sqrt(2·FLARE·h) + FINAL_SINK; MUSS unter SINK_BRAKE bleiben
const FINAL_SINK := 0.5              # Restsinken beim Erreichen der Schwebehöhe (fängt die Regelung weich ab)
const HOVER_ENTER := 0.3             # so weit über der Schwebehöhe endet der Sinkflug
const HOVER_SPRING := 1.6            # Höhenregelung: Soll-Sinkrate = HOVER_SPRING · Abstand zur Schwebehöhe (1/s)
const SETTLE_RATE := 1.6             # Versatz zum Beampunkt wird so schnell herausgezogen (1/s), auch gegen die Bö
const SETTLE_RAMP := 0.8             # s, in denen die Rückstellung von null auf SETTLE_RATE anwächst: Ohne Rampe
                                     # sprang die Bahngeschwindigkeit beim Wechsel in den Sinkflug um 1,5 m/s (ein
                                     # Lerp auf die Position IST eine Geschwindigkeit, gemessen 71 m/s² in einem Frame)
const GUST_INTERVAL := Vector2(1.6, 3.4)   # Sekunden zwischen zwei Böen im Schwebeflug
const GUST_TIME := 1.1               # so lange wirkt eine Bö (halbe Sinuswelle: anschieben, ausregeln)
const GUST_STRENGTH := 0.45          # Seitenversatz einer Bö in Metern
const WOBBLE_ROLL := 0.035           # Schlingern der Regelung im Schwebeflug (rad)
const WOBBLE_PITCH := 0.025
const WOBBLE_YAW := 0.02

## Beam (Zeiten: Config.SHUTTLE_BEAM_*, siehe Kopfkommentar)
const BEAM_COLOR := Color(0.62, 0.90, 1.0)   # kaltes Weiß-Cyan (Teleport-Look, Neon-Ton der Stadt)
const BEAM_THREAD_RADIUS := 0.07     # heller FADEN in der Mitte: blüht als dünne Linie
const BEAM_THREAD_ENERGY := 1.9      # · Alpha 0,8 -> ~1,5: erst zusammen mit Körper und Hof (~2,1) über der
const BEAM_THREAD_ALPHA := 0.8       # Glow-Schwelle, und das nur auf 14 cm Breite – eine Fassung mit 2,2 + 0,6 + 0,2
                                     # blühte zu einer weißen Säule auf, in der die Ringe verschwanden
const BEAM_CORE_RADIUS := 0.3        # durchscheinender cyanfarbener KÖRPER
const BEAM_CORE_ENERGY := 0.9        # · Alpha 0,5 -> ~0,45: bleibt cyan, brennt nicht aus
const BEAM_CORE_ALPHA := 0.5
const BEAM_HALO_RADIUS := 0.6        # schwacher HOF
const BEAM_HALO_ENERGY := 0.7        # · Alpha 0,2 -> ~0,14
const BEAM_HALO_ALPHA := 0.2
const BEAM_RINGS := 5                # Ringe, die im Strahl abwärts laufen (Transporter-Look, kein Scheinwerfer)
const BEAM_RING_SPEED := 4.5         # m/s abwärts
const BEAM_RING_RADIUS := 0.5        # größer als der Körper, kleiner als der Hof: man sieht sie um den Strahl
const BEAM_RING_ENERGY := 2.0        # · Alpha 0,8 -> 1,6: genau an der Glow-Schwelle, ein Hauch Leuchten
const BEAM_GROUND_RADIUS := 1.5      # Bodenring (Torus, wächst mit)
const BEAM_LIGHT_ENERGY := 1.5       # das eine Licht, am Boden, nur während des Beams
const BEAM_LIGHT_RANGE := 9.0
const BEAM_SOUND := "res://audio/sfx/combat/time_machine.wav"   # Teleport-Klang des Displacers
const BEAM_EMITTER := Vector3(0.0, -1.06, 0.3)   # Beamlinse unter dem Rumpf (Shell-Koordinaten)

## Start (Fristen: Config.SHUTTLE_MAX_FLIGHT, _MAX_LIFE)
const CLIMB_MAX := 9.0
const CLIMB_ACCEL := 5.0
const DEPART_CLIMB_OVER := 10.0      # über der Schwebehöhe: ab hier geht es beschleunigt davon
const DEPART_SPEED := 32.0
const DEPART_ACCEL := 9.0
const DEPART_CLIMB := 6.0
const DEPART_PROBE_EVERY := 0.25     # s: so oft wird die Abflugbahn abgetastet (drei Strahlen, billig)
const DEPART_PROBE_AHEAD := 80.0     # m: mindestens so weit voraus (im Start bis zur Reiseflughöhe)
const DEPART_PULL_UP := 2.5          # versperrte Bahn im Abflug: so viel steiler steigen
const WING_HALF := 5.0               # halbe Spannweite: Strahlen links und rechts der Rumpfmitte
const REMOVE_DISTANCE := 170.0       # so weit vom Kamera-Pivot (oder vom Beampunkt) wird es entfernt

## Beampunkt (Suchringe und Richtungen: Config.SHUTTLE_PAD_RADII, _PAD_ANGLES)
const PAD_SNAP := 2.5                # weiter darf closest_point den Wunschpunkt nicht verschieben
const FOOTPRINT: Array[Vector2] = [Vector2(0.0, -5.0), Vector2(0.0, 5.0),
	Vector2(-3.6, 2.6), Vector2(3.6, 2.6)]   # (rechts, hinten) in Metern: Bug, Heck, beide Flügel
const FOOTPRINT_CLEAR := 2.0         # so weit unter der Schwebehöhe beginnt die Prüfung für Bug, Heck und Flügel

## Bewegung und Licht
const BOB := 0.14                    # Wippen um die Höhe im Flug
const ENGINE_COLOR := Color(1.0, 0.55, 0.20)
const ENGINE_LEVELS: Array[float] = [1.0, 1.75, 2.5]   # Leuchtstärken der Düsen: Leerlauf, Fahrt, Schweben
const STROBE_PERIOD := 1.4
const STROBE_FLASH := 0.09
const STROBE_GAP := 0.2
const WING_SWEEP := 0.61             # Pfeilung der Deltaflügel (35°)
const STRAKE_SWEEP := 1.0            # Pfeilung des Wurzelansatzes (57°)
const ENGINE_PITCH := 0.55           # Rotorschleife der Drohnen, fast eine Oktave tiefer = Turbine
const ENGINE_SOUND := false          # Turbinenschleife – vom Nutzer abgewählt (2026-10-21, „Helicopter-Geräusch“)
const ENGINE_DB_OFFSET := -3.0       # leiser als eine Drohne, es ist meist weit weg

enum State { APPROACH, DESCENT, HOVER, ASCENT, DEPART }

signal delivered(spot: Vector3)


## Ein Flug. node ist die Wurzel, die Rumpfmitte liegt in ihrem Ursprung.
class Flight:
	var node: Node3D
	var light: OmniLight3D             # das eine Licht: am Boden im Beam-Knoten, sonst null
	var engine: AudioStreamPlayer3D
	var nozzles: Array[MeshInstance3D] = []   # Düsen und Fahnen: Material wechselt mit der Schubstufe
	var plumes: Array[Node3D] = []            # Pivots der Abgasfahnen: Länge folgt der Fahrt
	var strobe: MeshInstance3D
	var lens: MeshInstance3D           # Beamlinse unter dem Rumpf: leuchtet während des Beams
	var beam: Node3D                   # Beam-Knoten am Boden (nur während des Beams)
	var beam_thread: MeshInstance3D    # Faden, Körper, Hof: drei Zylinder von der Linse zum Boden
	var beam_core: MeshInstance3D
	var beam_halo: MeshInstance3D
	var beam_rings: Array[MeshInstance3D] = []   # laufende Ringe im Strahl
	var beam_ring: MeshInstance3D      # Bodenring und Bodenfleck
	var beam_disc: MeshInstance3D
	var beam_reach := 0.0             # 0..1 Anteil des Strahls vom Rumpf aus, der gerade steht
	var beam_strength := 0.0          # 0..1 Breite/Helligkeit des Strahls
	var state: int = State.APPROACH
	var pad := Vector3.ZERO           # Beampunkt (Bodenpunkt auf dem NavMesh)
	var land_heading := Vector3.FORWARD   # Ausrichtung längs der Straße im Schwebeflug
	var heading := Vector3.FORWARD    # waagerechte Flugrichtung
	var speed := 0.0                  # waagerechte Fahrt (m/s)
	var accel := 0.0                  # letzte waagerechte Beschleunigung (für das Nicken)
	var turn := 0.0                   # letzte Drehrate (rad/s, für die Querneigung)
	var sink := 0.0                   # Sinkrate (m/s, positiv nach unten; im Schwebeflug auch negativ)
	var climb := 0.0                  # Steigrate beim Start (m/s)
	var probe := 0.0                  # Sekunden bis zur nächsten Abtastung der Abflugbahn
	var path_clear := false           # letzte Abtastung: Abflugbahn frei
	var alt := 0.0                    # wahre Höhe der Rumpfmitte (das Wippen kommt nur auf den Knoten)
	var yaw := 0.0
	var pitch := 0.0
	var roll := 0.0
	var hover := 0.0                  # 0..1 gedämpft: wie stark die Unruhe des Schwebeflugs wirkt
	var settle := 0.0                 # 0..1 Rampe: wie stark der Versatz zum Beampunkt herausgezogen wird
	var gust := 0.0                   # Sekunden bis zur nächsten Bö
	var gust_time := 0.0              # Restdauer der laufenden Bö
	var gust_amount := 0.0            # aktuelle Stärke der Bö (Meter)
	var gust_dir := Vector3.ZERO      # Richtung der Bö (waagerecht plus etwas auf/ab)
	var thrust := 0.0                 # 0..1 Schubstufe (gedämpft): Düsenlicht, Tonhöhe
	var level := -1                   # zuletzt gesetzte Materialstufe der Düsen
	var timer := 0.0                  # Zeit im aktuellen Zustand
	var age := 0.0                    # Gesamtzeit des Fluges
	var phase := 0.0                  # Versatz für Wippen und Blitz
	var on_arrival: Callable
	var called := false               # on_arrival schon gerufen
	## Reiseflughöhe DIESES Flugs (Welt): Config.SHUTTLE_CRUISE_ALTITUDE über dem höchsten Gelände zwischen Anflugpunkt
	## und Beampunkt (mindestens über dem Beampunkt). Ohne Gelände genau SHUTTLE_CRUISE_ALTITUDE.
	var cruise := Config.SHUTTLE_CRUISE_ALTITUDE
	## Multiplayer Stufe 3b (2026-11-18): Spiel-ID (NUR mit net_bus vergeben, sonst 0); Mitspieler: letzte Pose (ms)
	var net_id := 0
	var net_seen_ms := 0


var _flights: Array[Flight] = []
var _navigation
var _materials: MaterialLibrary
var _camera_rig
var _sfx
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _spawned := 0
var _engine_sound: AudioStream        # Turbinenschleife, von allen Shuttles geteilt
var _engine_missing := false
var _lens_off: Material               # Beamlinse dunkel / leuchtend (geteilt, nur umgehängt)
var _lens_on: Material
## Multiplayer Stufe 3b (2026-11-18): Host – net_bus = EventHost (Haken je EINE Zeile `if net_bus != null:` in deliver/_remove);
## Mitspieler – net_puppet, ab GO set_puppet_mode(true): Modul DISABLED, Bild über puppet_pose/puppet_step (Dateiende)
var net_bus = null
var net_puppet := false
var _net_mode := false
var _net_fx: Node3D = null      # Mitspieler: Halter mit eigenem PROCESS_MODE_PAUSABLE für Fx (das Modul ist DISABLED)


func _init() -> void:
	name = "Dropships"
	_rng.seed = Config.CITY_SEED + SEED_OFFSET


## navigation = city_navigation.gd, materials = MaterialLibrary, camera_rig und sound_effects dürfen null sein.
func setup(navigation, materials, camera_rig, sound_effects) -> void:
	_navigation = navigation
	_materials = materials
	_camera_rig = camera_rig
	_sfx = sound_effects


func _exit_tree() -> void:
	for f in _flights:
		_beam_free(f)
		if f.node != null and is_instance_valid(f.node):
			f.node.queue_free()
	_flights.clear()
	_engine_sound = null


# ==============================================================================
#  SCHNITTSTELLE
# ==============================================================================

## true, wenn gerade kein weiterer Auftrag angenommen wird.
func busy() -> bool:
	return _flights.size() >= Config.SHUTTLE_MAX_ACTIVE


## Shuttles in der Luft (für Tests und Leistungsmessung).
func active_count() -> int:
	return _flights.size()


## Bringt eine Figur zu einer Zentrale: Das Shuttle kommt von oben, schwebt über einem Beampunkt neben der
## Zentrale, beamt die Figur herunter (on_arrival mit dem Beampunkt) und fliegt wieder weg. false = Auftrag
## NICHT angenommen (kein Beampunkt, schon zu viele Shuttles unterwegs) – dann beim nächsten Takt erneut
## versuchen. Es gibt KEINEN Ersatzweg. Bricht der Flug ab, wird on_arrival nie gerufen: Der Auftraggeber
## muss seinen „Lieferung läuft“-Merker nach einer Frist (Vorschlag 60 s) selbst zurücksetzen.
func deliver(near: Vector3, on_arrival: Callable) -> bool:
	if busy() or _navigation == null or _materials == null or not is_inside_tree():
		return false
	if not near.is_finite() or near == Vector3.ZERO:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var found_spot := _find_spot(near, space)
	if found_spot.is_empty():
		return false
	var f := Flight.new()
	f.pad = found_spot["spot"]
	f.land_heading = found_spot["heading"]
	f.on_arrival = on_arrival
	f.phase = _rng.randf() * TAU
	f.gust = _rng.randf_range(GUST_INTERVAL.x, GUST_INTERVAL.y)
	# Anflug von hinten, den Kurs um SPAWN_SKEW neben der Peilung: So sieht man die Kurve. Steht auf der
	# Strecke in Anflughöhe etwas (Turmspitze), wird die Gegenseite genommen; steht auch dort etwas, gar nicht.
	var start := Vector3.ZERO
	var found := false
	for skew: float in [SPAWN_SKEW, -SPAWN_SKEW]:
		var from_dir := (-f.land_heading).rotated(Vector3.UP, skew)
		start = f.pad + from_dir * Config.SHUTTLE_SPAWN_DISTANCE
		# GELÄNDE: Reiseflughöhe über dem höchsten Punkt der Anflugstrecke und dem Beampunkt
		f.cruise = _cruise_for(start, f.pad)
		start.y = f.cruise
		if not _blocked(space, start, Vector3(f.pad.x, f.cruise, f.pad.z)):
			found = true
			break
	if not found:
		return false
	f.heading = f.land_heading
	f.alt = f.cruise
	f.yaw = atan2(-f.heading.x, -f.heading.z)
	_build(f)
	f.node.position = start
	f.node.rotation = Vector3(0.0, f.yaw, 0.0)
	_flights.append(f)
	if net_bus != null:   # Multiplayer Stufe 3b (2026-11-18): SHUTTLE_SPAWN mit neuer Spiel-ID
		net_bus.call("shuttle_spawn", NetIds.assign(f), start, f.pad, f.yaw, f.cruise)
	return true


# ==============================================================================
#  BEAMPUNKT
# ==============================================================================

## Beampunkt um near: auf dem NavMesh, auf Gehweg oder Zebrastreifen (dort kann die Figur stehen), senkrecht
## darüber frei bis zur Anflughöhe, Rumpf längs der Straße. Leeres Wörterbuch = keiner – dann gibt es KEINEN
## Ersatzpunkt.
func _find_spot(near: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	var start_angle := _rng.randf() * TAU
	for radius: float in Config.SHUTTLE_PAD_RADII:
		for k in Config.SHUTTLE_PAD_ANGLES:
			var angle := start_angle + float(k) * TAU / float(Config.SHUTTLE_PAD_ANGLES)
			var wanted := Vector3(near.x + cos(angle) * radius, 0.3, near.z + sin(angle) * radius)
			if Terrain.active:
				wanted.y = Terrain.ground_at(wanted.x, wanted.z) + 0.3   # knapp über dem Gehweg dort, nicht y = 0,3
			var spot: Vector3 = _navigation.closest_point(wanted)
			if spot == Vector3.ZERO or _flat(spot, wanted) > PAD_SNAP:
				continue  # (0,0,0): Karte nicht synchron; weit weg: der Wunschpunkt liegt in einem Gebäude
			if not _navigation.is_walkway(spot):
				continue  # Fahrbahn oder Türdurchgang: dort darf keine Figur erscheinen
			var heading := _street_heading(spot)
			if not _column_clear(space, spot, heading):
				continue
			return {"spot": spot, "heading": heading}
	return {}


## Ausrichtung längs der nächsten Straße: Die Fahrbahnachsen liegen bei (i + 0,5)·BLOCK_SPACING (wie bei den
## Drohnen und dem fliegenden Verkehr). Liegt der Punkt näher an einer Nord-Süd-Achse, zeigt der Rumpf nach
## Norden oder Süden, sonst nach Osten oder Westen; die Richtung würfelt der eigene Zufall.
func _street_heading(spot: Vector3) -> Vector3:
	var spacing: float = Config.BLOCK_SPACING
	var dx := absf(fposmod(spot.x - spacing / 2.0, spacing) - spacing / 2.0)
	var dz := absf(fposmod(spot.z - spacing / 2.0, spacing) - spacing / 2.0)
	var sign_dir := 1.0 if _rng.randf() < 0.5 else -1.0
	if dx < dz:
		return Vector3(0.0, 0.0, sign_dir)   # nahe an x = Achse: Straße läuft in Z
	return Vector3(sign_dir, 0.0, 0.0)


## Ist die Luft über dem Beampunkt frei? Die Mitte vom Boden bis zur Anflughöhe (der Strahl muss durchkommen,
## das Shuttle sinkt senkrecht herab), Bug, Heck und beide Flügel erst ab FOOTPRINT_CLEAR unter der Schwebehöhe
## (ein Flügel über einem niedrigen Dach stört nicht). Strahlen gegen Gebäude, Pfeiler und Clutter;
## hit_from_inside, damit ein Strahl, der in einem Baukörper beginnt (Punkt im Erdgeschoss), diesen auch meldet.
func _column_clear(space: PhysicsDirectSpaceState3D, spot: Vector3, heading: Vector3) -> bool:
	# GELÄNDE: Reiseflughöhe über dem Boden am Beampunkt (ohne Gelände SHUTTLE_CRUISE_ALTITUDE)
	var cruise := Config.SHUTTLE_CRUISE_ALTITUDE + Terrain.height_at(spot.x, spot.z)
	if _blocked(space, spot + Vector3.UP * 0.6, Vector3(spot.x, cruise, spot.z)):
		return false
	var right := heading.cross(Vector3.UP).normalized()
	var from_y := spot.y + (Config.SHUTTLE_HOVER_ALTITUDE - FOOTPRINT_CLEAR) * Config.SHUTTLE_SCALE
	for point: Vector2 in FOOTPRINT:
		var base := spot + right * point.x * Config.SHUTTLE_SCALE - heading * point.y * Config.SHUTTLE_SCALE
		if _blocked(space, Vector3(base.x, from_y, base.z), Vector3(base.x, cruise, base.z)):
			return false
	return true


## Gebäude – und mit Gelände auch der Boden (ein Hang voraus im Abflug). Ohne Gelände nur Gebäude wie früher.
static func _blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to,
		Config.LAYER_BUILDINGS | (Config.LAYER_GROUND if Terrain.active else 0))
	query.hit_from_inside = true
	return not space.intersect_ray(query).is_empty()


## Reiseflughöhe eines Anflugs von start zum Beampunkt pad: SHUTTLE_CRUISE_ALTITUDE über dem höchsten Gelände der
## Strecke (alle 6 m ein height_at, einmal je Auftrag) und über dem Beampunkt selbst. Ohne Gelände genau
## SHUTTLE_CRUISE_ALTITUDE.
static func _cruise_for(start: Vector3, pad: Vector3) -> float:
	if not Terrain.active:
		return Config.SHUTTLE_CRUISE_ALTITUDE
	var top := pad.y
	var steps := maxi(1, ceili(Vector2(start.x - pad.x, start.z - pad.z).length() / Terrain.CELL))
	for i in steps + 1:
		var p := start.lerp(pad, float(i) / float(steps))
		top = maxf(top, Terrain.height_at(p.x, p.z))
	return Config.SHUTTLE_CRUISE_ALTITUDE + top


# ==============================================================================
#  MODELL (alles aus MeshFactory + MaterialLibrary, geteilt; je Shuttle ein frisches Exemplar)
# ==============================================================================

## Ein frisches Shuttle: Wurzelknoten, darunter der skalierte "Shell"-Knoten mit allen 53 Teilen, dazu der
## Turbinenton. Wird je Flug gerufen – bei höchstens zwei Shuttles ist das billig. Das Licht kommt erst mit
## dem Beam (_beam_build).
func _build(f: Flight) -> void:
	_spawned += 1
	var node := Node3D.new()
	node.name = "Shuttle_%d" % _spawned
	add_child(node)
	f.node = node

	var shell := Node3D.new()
	shell.name = "Shell"
	shell.scale = Vector3.ONE * Config.SHUTTLE_SCALE
	node.add_child(shell)

	# Weiß nach der Vorlage: Albedo hell und fast ungesättigt, matt (metallisch spiegelte nachts nur den
	# dunklen Himmel und würde grau). Als Figuren-Material (character: Eigenleuchten 0,5 unter der
	# Glow-Schwelle), weil reines Albedo im blauen Mondlicht blau wird – Messwerte im Kopfkommentar. Flügel
	# und Leitwerk einen Hauch grauer, damit sich die Facetten absetzen; alles Dunkle ist ein tiefes Blaugrau.
	var mats := _materials
	var hull := mats.character(Color(0.88, 0.89, 0.92), 0.55, 0.05)      # Rumpf: weiß
	var wing := mats.character(Color(0.78, 0.80, 0.85), 0.5, 0.05)       # Flügel: hellgrau
	var tail := mats.character(Color(0.83, 0.84, 0.88), 0.5, 0.05)       # Leitwerk: dazwischen
	var dark := mats.make(Color(0.10, 0.11, 0.14), 0.45, 0.6)       # Fugen, Düsen, Kanzelrahmen, Pods, Nadeln
	var frame := mats.make(Color(0.22, 0.23, 0.27), 0.5, 0.3)       # Kiel und Beamlinse: mittleres Grau
	var glass := mats.make(Color(0.02, 0.05, 0.10), 0.08, 0.92)     # Kanzel: dunkel
	var strip := mats.emissive(Color(0.70, 0.90, 1.0), 2.0)          # dünne Leuchtkanten, kalt wie der Beam
	var nav_red := mats.emissive(Color(1.0, 0.10, 0.08), 2.5)
	var nav_green := mats.emissive(Color(0.20, 1.0, 0.35), 2.5)
	var white := mats.emissive(Color(1.0, 1.0, 1.0), 3.0)
	var tip := mats.emissive(Color(1.0, 0.45, 0.15), 2.5)
	var engine := mats.emissive(ENGINE_COLOR, ENGINE_LEVELS[0])
	if _lens_off == null:
		_lens_off = frame
		_lens_on = mats.emissive(BEAM_COLOR, 2.5)

	# --- Rumpf: Vorwärts = -Z. Drei facettierte Abschnitte mit sechseckigem Querschnitt (Decke, zwei Schrägen,
	# zwei Flanken, Boden – jede Fläche ein eigener Ton im Mondlicht, so liest man die Form auch in Weiß):
	# Heckkörper 2,5 x 1,5 m, dann eine Verjüngung, dann die Nase, die facettiert in die Spitze läuft.
	# Ein reiner Kasten (die erste Fassung) war von vorn nur eine weiße Platte mit schwarzem Rechteck.
	_hull(shell, hull, 1.0, 2.2, 5.6, 2.5, 1.5)          # Heckkörper z -0,6 .. 5,0
	_hull(shell, hull, 0.68, -2.1, 3.0, 2.5, 1.5)        # Verjüngung z -3,6 .. -0,6 (vorn 1,7 x 1,02)
	_hull(shell, hull, 0.08, -4.9, 2.6, 1.7, 1.02)       # Nase z -6,2 .. -3,6, läuft in die Spitze
	# Fugenbänder: je ein Hauch größer als der Rumpf, so liegt ein dunkler Ring auf allen Facetten – an der
	# Stufe zur Verjüngung und vor den Triebwerken. Das gibt dem weißen Rumpf die Gliederung der Vorlage.
	_hull(shell, dark, 1.0, -0.6, 0.12, 2.56, 1.56)
	_hull(shell, dark, 1.0, 3.7, 0.12, 2.56, 1.56)
	_part(shell, MeshFactory.box(Vector3(1.0, 0.28, 6.4)), frame, Vector3(0.0, -0.78, 0.8))   # Kiel, dunkler

	# --- Kanzel: kleiner, abgesetzter Aufbau auf der Verjüngung, Rahmen und Glas beide dunkel, Glas vorn geneigt
	_part(shell, MeshFactory.box(Vector3(1.15, 0.3, 1.8)), dark, Vector3(0.0, 0.62, -2.3))
	var canopy := _part(shell, MeshFactory.box(Vector3(0.9, 0.42, 1.4)), glass, Vector3(0.0, 0.78, -2.35))
	canopy.rotation.x = -0.1
	# Rückenleiste: die Leuchtlinie, die man aus der Draufsicht als Längsachse liest
	_part(shell, MeshFactory.box(Vector3(0.2, 0.06, 5.2)), strip, Vector3(0.0, 0.77, 2.1))

	# --- Deltaflügel: tief am Rumpf, nach hinten gepfeilt; ein steiler gepfeilter Wurzelansatz davor macht
	# aus dem Parallelogramm ein Dreieck. Leuchtkante vorn, dunkler Pod mit Positionslicht an der Spitze.
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side * cos(WING_SWEEP), 0.0, sin(WING_SWEEP))      # zur Flügelspitze
		var lead := Vector3(side * sin(WING_SWEEP), 0.0, -cos(WING_SWEEP))    # Vorderkante
		var root := Vector3(0.0, -0.35, 1.5)
		var panel := _part(shell, MeshFactory.box(Vector3(3.4, 0.14, 1.9)), wing, root + out * 2.6)
		panel.rotation.y = -side * WING_SWEEP
		var strake_out := Vector3(side * cos(STRAKE_SWEEP), 0.0, sin(STRAKE_SWEEP))
		var strake := _part(shell, MeshFactory.box(Vector3(2.0, 0.11, 1.3)), wing,
			Vector3(0.0, -0.33, 0.1) + strake_out * 1.45)
		strake.rotation.y = -side * STRAKE_SWEEP
		var edge := _part(shell, MeshFactory.box(Vector3(3.3, 0.05, 0.12)), strip,
			root + out * 2.6 + lead * 0.9 + Vector3(0.0, 0.07, 0.0))
		edge.rotation.y = -side * WING_SWEEP
		var pod := _part(shell, MeshFactory.box(Vector3(0.45, 0.36, 1.7)), dark, root + out * 4.1)
		pod.rotation.y = -side * WING_SWEEP
		var lamp := _part(shell, MeshFactory.box(Vector3(0.16, 0.12, 0.5)), nav_green if side > 0.0 else nav_red,
			root + out * 4.1 + Vector3(0.0, 0.2, 0.0))
		lamp.rotation.y = -side * WING_SWEEP

	# --- Heck: hohes Leitwerk mit dunklem Kennstreifen, zwei nach außen geneigte Finnen, Blitz auf der Spitze
	var fin := _part(shell, MeshFactory.box(Vector3(0.14, 1.7, 2.0)), tail, Vector3(0.0, 1.35, 4.0))
	fin.rotation.x = 0.49   # 28°: Oberkante nach hinten gepfeilt
	var fin_stripe := _part(shell, MeshFactory.box(Vector3(0.16, 0.5, 1.2)), dark, Vector3(0.0, 1.7, 4.3))
	fin_stripe.rotation.x = 0.49
	for side: float in [-1.0, 1.0]:
		var small := _part(shell, MeshFactory.box(Vector3(0.1, 0.9, 1.3)), tail, Vector3(side * 1.0, 0.75, 4.5))
		small.rotation = Vector3(0.44, 0.0, -side * 0.61)
	f.strobe = _part(shell, MeshFactory.box(Vector3(0.14, 0.14, 0.14)), white, Vector3(0.0, 2.25, 4.55))
	f.strobe.visible = false

	# --- Triebwerke: vier dunkle Düsen zu zweit übereinander, je eine Glühscheibe und eine Abgasfahne als
	# KEGEL (breit an der Düse, spitz nach hinten – Klötze sahen aus wie orange Ziegel). Die Fahne hängt an
	# einem Pivot am Düsenaustritt und wird in Z gestreckt (_lights) – sie wächst nur nach hinten.
	for x: float in [-0.62, 0.62]:
		for y: float in [-0.36, 0.36]:
			var nozzle := _part(shell, MeshFactory.cylinder(0.36, 0.7), dark, Vector3(x, y, 5.2))
			nozzle.rotation.x = PI / 2.0
			var glow := _part(shell, MeshFactory.cylinder(0.28, 0.1), engine, Vector3(x, y, 5.58))
			glow.rotation.x = PI / 2.0
			f.nozzles.append(glow)
			var pivot := Node3D.new()
			pivot.position = Vector3(x, y, 5.65)
			shell.add_child(pivot)
			var plume := _part(pivot, MeshFactory.tapered_cylinder(0.05, 0.24, 1.0), engine, Vector3(0.0, 0.0, 0.5))
			plume.rotation.x = PI / 2.0   # Zylinderachse +Y -> +Z: das breite Ende an der Düse, die Spitze nach hinten
			f.nozzles.append(plume)
			f.plumes.append(pivot)

	# --- Beamlinse unter dem Rumpf (statt der Kufen: es setzt nie auf): dunkle Fassung, darunter die Linse,
	# die während des Beams leuchtet (Materialwechsel, geteilt)
	_part(shell, MeshFactory.cylinder(0.46, 0.14), dark, Vector3(0.0, -0.96, 0.3))
	f.lens = _part(shell, MeshFactory.cylinder(0.34, 0.06), _lens_off, Vector3(0.0, -1.05, 0.3))

	# --- Nadeln: sehr dünn, lang und dunkel (vor dem weißen Rumpf verschwänden helle), sie prägen die
	# Silhouette. Basis im Rumpf, Richtung als Vektor, Leuchtpunkt an der Spitze.
	_needle(shell, Vector3(0.0, 0.0, -6.0), Vector3(0.0, 0.0, -1.0), 4.0, dark, tip)
	for side: float in [-1.0, 1.0]:
		_needle(shell, Vector3(side * 0.3, 0.2, -4.4), Vector3(side * 0.17, 0.30, -0.94), 3.6, dark, null)
		_needle(shell, Vector3(side * 1.05, 0.15, 0.6), Vector3(side * 0.22, 0.34, -0.91), 4.2, dark, tip)
		_needle(shell, Vector3(side * 0.55, 0.65, 2.4), Vector3(side * 0.15, 0.85, 0.5), 2.4, dark, nav_red)

	# --- Turbinenton: 3D am Shuttle, geteilter Stream, tief gestimmt (siehe Kopfkommentar)
	# Abgeschaltet (Nutzer 2026-10-21: „Helicopter-Geräusch ganz entfernen“) – ENGINE_SOUND schaltet es wieder ein; der Wurf
	# für die Startstelle bleibt, damit die Würfelfolge der Shuttles gleich bleibt.
	var stream: AudioStream = _engine_stream() if ENGINE_SOUND else null
	if not ENGINE_SOUND:
		_rng.randf()
	elif stream != null:
		var player := AudioStreamPlayer3D.new()
		player.name = "Engine"
		player.stream = stream
		player.volume_db = Config.SFX_DRONE_FLIGHT_DB + ENGINE_DB_OFFSET
		player.max_distance = 110.0
		player.unit_size = 16.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.pitch_scale = ENGINE_PITCH
		player.panning_strength = 0.5
		node.add_child(player)
		player.play(_rng.randf() * maxf(1.0, stream.get_length()))
		f.engine = player


## Ein Bauteil: kein Schattenwurf (53 Teile je Shuttle, aus 12 m wirft nichts einen lesbaren Schatten), keine
## globale Beleuchtung (bewegte Leuchtteile gehören nicht in SDFGI), eigene Sichtweite gegen jedes LOD.
func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var part := MeshFactory.instance(mesh, mat, pos, false)
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = VIEW_RANGE
	part.visibility_range_end_margin = 8.0
	parent.add_child(part)
	return part


## Rumpfabschnitt aus dem Facettenmesh: Mitte bei z, Breite (Ecke zu Ecke), Höhe (Decke zu Boden) und Länge
## kommen über die Skalierung des Knotens – ein Mesh je Verjüngung, geteilt von allen Shuttles.
func _hull(shell: Node3D, mat: Material, front_ratio: float, z: float, length: float, width: float, height: float) -> MeshInstance3D:
	var part := _part(shell, _facet_mesh(front_ratio), mat, Vector3(0.0, 0.0, z))
	part.scale = Vector3(width * 0.5, height / sqrt(3.0), length)
	return part


## Facettierter Rumpfabschnitt: sechseckiger Querschnitt in XY (Ecken links und rechts, Flächen oben und unten),
## Länge 1 entlang Z, hinten (+Z) Radius 1, vorn front_ratio (klein = Spitze). FLACHE Normalen je Fläche – erst so
## lesen sich Decke, Schräge und Flanke als drei Töne; ein CylinderMesh mit 6 Segmenten würde rund schattiert.
## Gecacht und geteilt (MeshFactory kennt keine Prismen). Godot will die Vorderseiten im Uhrzeigersinn.
static var _facet_cache := {}

static func _facet_mesh(front_ratio: float) -> ArrayMesh:
	var key := "%.3f" % front_ratio
	if _facet_cache.has(key):
		return _facet_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back: Array[Vector3] = []
	var front: Array[Vector3] = []
	for i in 6:
		var a := float(i) * TAU / 6.0
		back.append(Vector3(cos(a), sin(a), 0.5))
		front.append(Vector3(cos(a) * front_ratio, sin(a) * front_ratio, -0.5))
	for i in 6:
		var j := (i + 1) % 6
		_facet(st, back[i], front[i], front[j])
		_facet(st, back[i], front[j], back[j])
		_facet(st, Vector3(0.0, 0.0, 0.5), back[i], back[j])
		_facet(st, Vector3(0.0, 0.0, -0.5), front[j], front[i])
	var mesh := st.commit()
	_facet_cache[key] = mesh
	return mesh


## Ein Dreieck mit flacher Normale; (a, b, c) gegen den Uhrzeigersinn von außen gesehen, abgelegt im Uhrzeigersinn.
static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v: Vector3 in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)


## Nadel: konischer Zylinder mit der Basis in base, der entlang dir zeigt (Zylinderachse +Y wird auf dir gedreht).
## tip_mat != null setzt einen kleinen Leuchtwürfel an die Spitze – so liest man die Nadel auch bei Zoom 45.
func _needle(parent: Node3D, base: Vector3, dir: Vector3, length: float, mat: Material, tip_mat: Material) -> void:
	var axis := dir.normalized()
	var needle := _part(parent, MeshFactory.tapered_cylinder(0.015, 0.06, length), mat, base + axis * length / 2.0)
	needle.transform.basis = Basis(Quaternion(Vector3.UP, axis))
	if tip_mat != null:
		_part(parent, MeshFactory.box(Vector3(0.1, 0.1, 0.1)), tip_mat, base + axis * length)


## Turbinenschleife einmal laden, alle Shuttles teilen sie (die Datei ist groß).
func _engine_stream() -> AudioStream:
	if _engine_sound == null and not _engine_missing:
		var loaded := AudioLoader.load_stream(Config.SFX_DRONE_FLIGHT_PATH)
		if loaded == null:
			_engine_missing = true
			push_warning("Turbinenton der Shuttles nicht gefunden: %s" % Config.SFX_DRONE_FLIGHT_PATH)
			return null
		_engine_sound = AudioLoader.looped(loaded)
	return _engine_sound


# ==============================================================================
#  BEAM (je Flug gebaut und wieder freigegeben)
# ==============================================================================

## Beam-Knoten am Beampunkt: Faden, Körper und Hof (Zylinder, jeden Frame vom Rumpf zum Boden gespannt), die
## laufenden Ringe, Bodenring, Bodenfleck und das eine Licht. Die Linse am Rumpf leuchtet auf.
func _beam_build(f: Flight) -> void:
	var holder := Node3D.new()
	holder.name = "Beam"
	holder.top_level = true
	add_child(holder)
	holder.global_position = f.pad
	f.beam = holder
	f.beam_thread = _part(holder, MeshFactory.cylinder(BEAM_THREAD_RADIUS, 1.0),
		_beam_material(BEAM_COLOR, BEAM_THREAD_ENERGY, BEAM_THREAD_ALPHA), Vector3.ZERO)
	f.beam_core = _part(holder, MeshFactory.cylinder(BEAM_CORE_RADIUS, 1.0),
		_beam_material(BEAM_COLOR, BEAM_CORE_ENERGY, BEAM_CORE_ALPHA), Vector3.ZERO)
	f.beam_halo = _part(holder, MeshFactory.cylinder(BEAM_HALO_RADIUS, 1.0),
		_beam_material(BEAM_COLOR, BEAM_HALO_ENERGY, BEAM_HALO_ALPHA), Vector3.ZERO)
	var ring_mat := _beam_material(BEAM_COLOR, BEAM_RING_ENERGY, 0.8)
	f.beam_rings.clear()
	for i in BEAM_RINGS:
		var ring := _part(holder, MeshFactory.torus(0.86, 1.0), ring_mat, Vector3.ZERO)
		ring.visible = false
		f.beam_rings.append(ring)
	f.beam_ring = _part(holder, MeshFactory.torus(0.84, 1.0), _beam_material(BEAM_COLOR, 2.0, 0.8), Vector3.UP * 0.12)
	f.beam_disc = _part(holder, MeshFactory.cylinder(1.0, 0.04), _beam_material(BEAM_COLOR, 0.9, 0.3), Vector3.UP * 0.08)
	f.beam_ring.visible = false
	f.beam_disc.visible = false
	var light := OmniLight3D.new()
	light.name = "BeamLight"
	light.light_color = BEAM_COLOR
	light.light_energy = 0.0
	light.omni_range = BEAM_LIGHT_RANGE
	light.light_volumetric_fog_energy = 1.2
	light.shadow_enabled = false
	light.position = Vector3.UP * 1.6
	light.set_meta("blink", true)   # die Lichtverwaltung lässt bewegte Lichter in Ruhe
	light.light_cull_mask = Config.SURFACE_LIGHT_MASK   # KELLER: nie durch die Erde in den Untergrund
	holder.add_child(light)
	f.light = light
	if f.lens != null and is_instance_valid(f.lens):
		f.lens.material_override = _lens_on


## Beam wegräumen (Ende, Frist, Entfernen): Knoten samt Licht frei, Linse wieder dunkel.
func _beam_free(f: Flight) -> void:
	if f.beam != null and is_instance_valid(f.beam):
		f.beam.queue_free()
	f.beam = null
	f.beam_thread = null
	f.beam_core = null
	f.beam_halo = null
	f.beam_rings.clear()
	f.beam_ring = null
	f.beam_disc = null
	f.light = null
	f.beam_reach = 0.0
	f.beam_strength = 0.0
	if f.lens != null and is_instance_valid(f.lens) and _lens_off != null:
		f.lens.material_override = _lens_off


## Additives, unbeleuchtetes, halbdurchsichtiges Leuchtmaterial. Je Beam frisch (höchstens zwei zugleich) und
## mit dem Beam-Knoten wieder weg – die geteilten Bibliotheksmaterialien werden nicht angefasst.
static func _beam_material(color: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, alpha)
	return mat


## Strahl vom Rumpf (Beamlinse, folgt Wippen und Bö) senkrecht zum Beampunkt spannen: reach = Anteil der
## Länge von der Linse aus (Aufbau wächst nach unten, Abbau zieht sich nach oben zurück), strength = Breite.
## Ring, Fleck und Licht kommen erst, wenn der Strahl unten ankommt, und gehen mit ihm.
func _beam_pose(f: Flight) -> void:
	if f.beam == null or not is_instance_valid(f.beam):
		return
	var top := f.node.to_global(BEAM_EMITTER * Config.SHUTTLE_SCALE) - f.pad
	var full := top.length()
	if full < 0.5:
		return
	var dir := top / full
	var length := maxf(full * f.beam_reach, 0.01)
	var width := maxf(f.beam_strength, 0.01) * (1.0 + 0.06 * sin(_time * 21.0 + f.phase))   # feines Flackern
	var basis := Basis(Quaternion(Vector3.UP, dir))
	var center := top - dir * length * 0.5
	f.beam_thread.transform = Transform3D(basis * Basis.from_scale(Vector3(width, length, width)), center)
	f.beam_core.transform = Transform3D(basis * Basis.from_scale(Vector3(width, length, width)), center)
	f.beam_halo.transform = Transform3D(basis * Basis.from_scale(Vector3(width * 0.85 + 0.15, length, width * 0.85 + 0.15)), center)
	# Laufende Ringe: von der Linse abwärts, gleichmäßig verteilt, nur im stehenden Teil des Strahls (beim
	# Aufbau kommen sie nach und nach dazu, beim Abbau verschwinden sie von unten her)
	var spacing := full / float(BEAM_RINGS)
	var ring_size := BEAM_RING_RADIUS * (0.6 + 0.4 * f.beam_strength)
	for i in f.beam_rings.size():
		var along := fmod(_time * BEAM_RING_SPEED + float(i) * spacing, full)   # Abstand von der Linse
		var ring := f.beam_rings[i]
		var show := along < length - 0.3 and f.beam_strength > 0.3
		if ring.visible != show:
			ring.visible = show
		if show:
			ring.transform = Transform3D(basis * Basis.from_scale(Vector3(ring_size, 1.0, ring_size)), top - dir * along)
	var ground := clampf((f.beam_reach - 0.85) / 0.15, 0.0, 1.0) * f.beam_strength
	var on := ground > 0.01
	if f.beam_ring.visible != on:
		f.beam_ring.visible = on
		f.beam_disc.visible = on
	if on:
		var ring := BEAM_GROUND_RADIUS * (0.5 + 0.5 * ground) * (1.0 + 0.05 * sin(_time * 7.0 + f.phase))
		f.beam_ring.scale = Vector3(ring, 1.0, ring)
		var disc := BEAM_HALO_RADIUS * 1.6 * ground
		f.beam_disc.scale = Vector3(disc, 1.0, disc)
	if f.light != null and is_instance_valid(f.light):
		f.light.light_energy = BEAM_LIGHT_ENERGY * ground
		if f.light.visible != on:
			f.light.visible = on


## Die Figur erscheint im Strahl: on_arrival GENAU EINMAL (nur bei gültigem Callable), Signal, kurze schmale
## Lichtsäule wie beim Displacer (combat._update_displaced), aufblühende Kugel und Bodenring, Teleport-Klang.
## Schmal und kurz mit Bedacht: Fx.column zeichnet Endpunkte mit dem SECHSFACHEN der Breite, Fx.sphere ist
## bei Stärke 3 eine weiße Kugel – die erste Fassung (Säule 0,8 breit, 5 m hoch, Kugel bis 1,4 m) war ein 5 m
## breiter, weiß ausgebrannter Pilz, in dem die Figur eine halbe Sekunde lang verschwand.
func _materialize(f: Flight) -> void:
	f.called = true
	var spot := f.pad
	if f.on_arrival.is_valid():
		f.on_arrival.call(spot)
	delivered.emit(spot)
	Fx.column(self, spot, 2.6, BEAM_COLOR, 0.15, 0.45)
	Fx.sphere(self, spot + Vector3.UP * 0.9, 0.15, 0.55, BEAM_COLOR, 0.35, 1.2)
	Fx.ring(self, spot, 0.2, 1.8, BEAM_COLOR, 0.5, 0.1)
	if _sfx != null and is_instance_valid(_sfx) and _sfx.has_method("play_file_at"):
		_sfx.play_file_at(BEAM_SOUND, spot, 0.06, -4.0)


# ==============================================================================
#  FLUG
# ==============================================================================

## Teilschritte: Ein Ruckler (0,13 s beim Speichern eines Bildes, ein Einsturz) wird nicht als EIN Schritt
## integriert, sondern als mehrere kurze – sonst hinkt die Fahrt der Bremskurve hinterher und der Punkt wird
## verfehlt (so entstand die Schleife). Höchstens zwei Shuttles, also billig.
func _process(delta: float) -> void:
	_time += delta
	var steps := clampi(ceili(delta / MAX_STEP), 1, 8)
	var sub := delta / float(steps)
	for f in _flights.duplicate():
		for i in steps:
			if not _flights.has(f):
				break
			_update(f, sub)


func _update(f: Flight, delta: float) -> void:
	if f.node == null or not is_instance_valid(f.node):
		_beam_free(f)
		_flights.erase(f)
		if net_bus != null and f.net_id != 0:   # Multiplayer Stufe 3b (2026-11-18): SHUTTLE_GONE (Knoten weg)
			net_bus.call("shuttle_gone", f.net_id, f.pad)
		return
	f.age += delta
	f.timer += delta
	if f.age > Config.SHUTTLE_MAX_LIFE:
		_remove(f)
		return
	if f.age > Config.SHUTTLE_MAX_FLIGHT and f.state < State.ASCENT:
		_begin(f, State.ASCENT)   # Frist: was auch immer klemmt, es fliegt ab (on_arrival bleibt aus)
	match f.state:
		State.APPROACH:
			_approach(f, delta)
		State.DESCENT:
			_descend(f, delta)
		State.HOVER:
			_hover(f, delta)
		State.ASCENT:
			_ascend(f, delta)
		State.DEPART:
			_depart(f, delta)
	if not _flights.has(f):
		return
	_pose(f, delta)
	_lights(f, delta)
	_beam_pose(f)   # nach _pose: der Strahl hängt an der Linse des fertig gestellten Knotens


## Zustandswechsel. Beim Start geht ein laufender Beam weg (Frist), Sink- und Steigrate beginnen bei null.
func _begin(f: Flight, state: int) -> void:
	f.state = state
	f.timer = 0.0
	if state == State.ASCENT:
		_beam_free(f)
		f.sink = 0.0
		f.climb = 0.0


## Höhe der Rumpfmitte im Schwebeflug.
func _hover_alt(f: Flight) -> float:
	return f.pad.y + Config.SHUTTLE_HOVER_ALTITUDE * Config.SHUTTLE_SCALE


## Fahrt weich an das Ziel heranführen: Beschleunigen und Bremsen mit festen Raten, nie ein Sprung.
func _drive(f: Flight, goal: float, accel: float, brake: float, delta: float) -> void:
	var before := f.speed
	if f.speed < goal:
		f.speed = minf(goal, f.speed + accel * delta)
	else:
		f.speed = maxf(goal, f.speed - brake * delta)
	f.accel = (f.speed - before) / maxf(delta, 0.0001)


## Sinkrate weich an das Ziel heranführen (positiv = sinken), getrennte Raten für mehr und weniger Sinken.
func _vertical(f: Flight, goal: float, faster: float, slower: float, delta: float) -> void:
	if f.sink < goal:
		f.sink = minf(goal, f.sink + faster * delta)
	else:
		f.sink = maxf(goal, f.sink - slower * delta)


## Kurs begrenzt auf die Peilung drehen; die Drehrate bleibt für die Querneigung.
func _steer(f: Flight, want: Vector3, rate: float, delta: float) -> void:
	var turn := clampf(f.heading.signed_angle_to(want, Vector3.UP), -rate * delta, rate * delta)
	f.heading = f.heading.rotated(Vector3.UP, turn).normalized()
	f.turn = turn / maxf(delta, 0.0001)


## Restversatz zum Beampunkt weich herausziehen – auch gegen die Bö, so bleibt die Drift begrenzt. Die Rate
## wächst über SETTLE_RAMP von null an, damit der Übergang in den Sinkflug keinen Geschwindigkeitssprung hat.
func _settle(f: Flight, delta: float) -> void:
	f.settle = minf(1.0, f.settle + delta / SETTLE_RAMP)
	var k := minf(1.0, SETTLE_RATE * f.settle * delta)
	f.node.position.x = lerpf(f.node.position.x, f.pad.x, k)
	f.node.position.z = lerpf(f.node.position.z, f.pad.z, k)


## Böen im Schwebeflug (wie bei den Drohnen): alle paar Sekunden ein Schub zur Seite als halbe Sinuswelle –
## anschieben, wieder ausregeln. Der Auf-und-ab-Anteil kommt nur als Zuschlag auf den Knoten (_pose).
func _gust(f: Flight, delta: float) -> void:
	f.gust -= delta
	if f.gust <= 0.0:
		f.gust = _rng.randf_range(GUST_INTERVAL.x, GUST_INTERVAL.y)
		f.gust_time = GUST_TIME
		var right := f.heading.cross(Vector3.UP).normalized()
		f.gust_dir = (right * _rng.randf_range(-1.0, 1.0) + f.heading * _rng.randf_range(-0.5, 0.5)
			+ Vector3.UP * _rng.randf_range(-0.5, 0.5)).normalized()
	f.gust_amount = 0.0
	if f.gust_time > 0.0:
		f.gust_time -= delta
		f.gust_amount = sin(PI * clampf(1.0 - f.gust_time / GUST_TIME, 0.0, 1.0)) * GUST_STRENGTH
		var push := Vector3(f.gust_dir.x, 0.0, f.gust_dir.z) * f.gust_amount * delta * 2.0
		f.node.position += push


## ANFLUG: in Reiseflughöhe auf den Punkt über dem Beampunkt zu, Bremsweg-Regel für die Fahrt. Der Sinkflug
## beginnt, sobald der Punkt nah ist ODER schon hinter dem Shuttle liegt – dann wird nur noch gebremst, nie wieder
## Fahrt aufgenommen; den Restversatz zieht der Sinkflug heraus (_settle). Vorher konnte ein Ruckler das Shuttle
## mit 4,7 m/s über den Punkt tragen, es beschleunigte wieder und flog 10 s im Kreis.
func _approach(f: Flight, delta: float) -> void:
	var node := f.node
	var to := Vector3(f.pad.x - node.position.x, 0.0, f.pad.z - node.position.z)
	var d := to.length()
	var ahead := to.dot(f.heading)   # > 0: der Punkt liegt voraus
	if d > 2.0 and ahead > 0.0:
		_steer(f, to / d, TURN_RATE, delta)
	else:
		f.turn = 0.0
	var goal := minf(Config.SHUTTLE_CRUISE_SPEED, sqrt(2.0 * BRAKE_RULE * maxf(d - 0.4, 0.0)))
	if ahead <= 0.0:
		goal = 0.0
	_drive(f, goal, ACCEL, BRAKE, delta)
	node.position += f.heading * f.speed * delta
	if d < ARRIVE_DISTANCE or (ahead <= 0.0 and d < ARRIVE_BEHIND):
		_begin(f, State.DESCENT)


## SINKFLUG: senkrecht herab bis knapp über die Schwebehöhe, erst schnell, dann ausgeflart; der Rumpf dreht
## sich längs der Straße, der Restversatz zum Beampunkt wird weich herausgezogen.
func _descend(f: Flight, delta: float) -> void:
	var node := f.node
	var h := maxf(f.alt - _hover_alt(f), 0.0)
	_vertical(f, minf(Config.SHUTTLE_SINK_MAX, sqrt(2.0 * FLARE * h) + FINAL_SINK), SINK_ACCEL, SINK_BRAKE, delta)
	f.alt -= f.sink * delta
	_drive(f, 0.0, ACCEL, BRAKE, delta)
	node.position += f.heading * f.speed * delta
	_settle(f, delta)
	_steer(f, f.land_heading, TURN_RATE * 0.5, delta)
	if h <= HOVER_ENTER:
		_begin(f, State.HOVER)   # der Rest des Sinkens schwingt in der Höhenregelung aus


## SCHWEBEN: Höhe und Ort halten (Regelung, Bö, Rückstellung), dabei der Beam nach dem Zeitplan des
## Kopfkommentars; die Figur erscheint genau einmal; danach Ruhe und Start.
func _hover(f: Flight, delta: float) -> void:
	var node := f.node
	var h := f.alt - _hover_alt(f)
	_vertical(f, clampf(h * HOVER_SPRING, -2.0, 2.0), SINK_BRAKE, SINK_BRAKE, delta)
	f.alt -= f.sink * delta
	_drive(f, 0.0, ACCEL, BRAKE, delta)
	node.position += f.heading * f.speed * delta
	_gust(f, delta)
	_settle(f, delta)
	_steer(f, f.land_heading, TURN_RATE * 0.5, delta)

	var t := f.timer
	var full_at := Config.SHUTTLE_BEAM_START + Config.SHUTTLE_BEAM_RISE
	var fade_at := full_at + Config.SHUTTLE_BEAM_HOLD
	var end_at := fade_at + Config.SHUTTLE_BEAM_FADE
	if t >= Config.SHUTTLE_BEAM_START and t < end_at:
		if f.beam == null:
			_beam_build(f)
		if t < full_at:
			var p := (t - Config.SHUTTLE_BEAM_START) / Config.SHUTTLE_BEAM_RISE
			f.beam_reach = 1.0 - pow(1.0 - p, 3.0)   # schießt los, bremst am Boden
			f.beam_strength = minf(1.0, p * 2.0)
		elif t < fade_at:
			f.beam_reach = 1.0
			f.beam_strength = 1.0
		else:
			var q := (t - fade_at) / Config.SHUTTLE_BEAM_FADE
			f.beam_reach = 1.0 - q * q                # zieht sich vom Boden zum Rumpf zurück
			f.beam_strength = 1.0 - q
		if not f.called and t >= full_at + Config.SHUTTLE_BEAM_MATERIALIZE:
			_materialize(f)
	elif f.beam != null:
		_beam_free(f)
	if t >= end_at + Config.SHUTTLE_HOVER_LEAVE:
		_begin(f, State.ASCENT)


## START: senkrecht steigen. Ab halber Abflughöhe wird die Abflugbahn abgetastet (bis zur Reiseflughöhe voraus):
## Ist sie frei, nimmt es langsam Fahrt auf (der Bug senkt sich) und geht ab DEPART_CLIMB_OVER in den Abflug;
## ist sie versperrt, steigt es auf der Stelle weiter – bis sie frei ist oder es die Reiseflughöhe erreicht hat.
func _ascend(f: Flight, delta: float) -> void:
	f.climb = minf(CLIMB_MAX, f.climb + CLIMB_ACCEL * delta)
	f.alt += f.climb * delta
	var over := f.alt - _hover_alt(f)
	var high := over > DEPART_CLIMB_OVER * 0.5
	f.probe -= delta
	if high and f.probe <= 0.0:
		f.probe = DEPART_PROBE_EVERY
		var ahead := maxf((f.cruise - f.alt) * DEPART_SPEED / DEPART_CLIMB, DEPART_PROBE_AHEAD)
		f.path_clear = _depart_clear(f, ahead)
	_drive(f, 6.0 if high and f.path_clear else 0.0, ACCEL * 0.5, BRAKE, delta)
	f.node.position += f.heading * f.speed * delta
	f.turn = 0.0
	if (over >= DEPART_CLIMB_OVER and f.path_clear) or f.alt >= f.cruise:
		_begin(f, State.DEPART)


## ABFLUG: beschleunigt und steigend geradeaus, bis es außer Sicht ist. Dabei wird weiter vorausgemessen; steht
## doch etwas im Weg (die Bahn war nur bis zur letzten Abtastung frei), zieht es hoch und halbiert die Fahrt.
func _depart(f: Flight, delta: float) -> void:
	f.probe -= delta
	if f.probe <= 0.0:
		f.probe = DEPART_PROBE_EVERY
		# Über der Reiseflughöhe ist nichts mehr – außer mit Gelände: Der Abflug führt über anderes Land als der
		# Anflug, dort wird weiter vorausgemessen
		f.path_clear = (f.alt >= f.cruise and not Terrain.active) or _depart_clear(f, DEPART_PROBE_AHEAD)
	f.climb = lerpf(f.climb, DEPART_CLIMB * (1.0 if f.path_clear else DEPART_PULL_UP), 1.5 * delta)
	f.alt += f.climb * delta
	_drive(f, DEPART_SPEED * (1.0 if f.path_clear else 0.5), DEPART_ACCEL, BRAKE, delta)
	f.node.position += f.heading * f.speed * delta
	f.turn = 0.0
	var anchor := f.pad
	if _camera_rig != null and is_instance_valid(_camera_rig):
		anchor = _camera_rig.position
	# Multiplayer Stufe 0 (2026-11-17): ein näherer Zusatz-Pivot ersetzt den Anker (Gleichstand: lokal) – ohne Zusatzsicht gleich
	if Views.extra_count() > 0:
		var ep := Views.nearest_extra_pivot(f.node.position)
		if ep.is_finite() and _flat(f.node.position, ep) < _flat(f.node.position, anchor):
			anchor = ep
	if _flat(f.node.position, anchor) > REMOVE_DISTANCE or f.alt > f.cruise + 60.0:
		_remove(f)


## Ist die Abflugbahn frei? Drei Strahlen – Rumpfmitte und beide Flügelspitzen (WING_HALF) – von der Unterkante
## des Rumpfes entlang des Kurses mit dem Steigwinkel des Abflugs (DEPART_CLIMB/DEPART_SPEED), ahead Meter weit,
## gegen Gebäude. hit_from_inside in _blocked meldet auch einen Rumpf, der schon in einem Baukörper steckt.
func _depart_clear(f: Flight, ahead: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var slope := DEPART_CLIMB / DEPART_SPEED
	var right := f.heading.cross(Vector3.UP).normalized()
	var base := Vector3(f.node.position.x, f.alt - 1.0, f.node.position.z)
	for side: float in [-1.0, 0.0, 1.0]:
		var from := base + right * side * WING_HALF
		if _blocked(space, from, from + f.heading * ahead + Vector3.UP * ahead * slope):
			return false
	return true


func _remove(f: Flight) -> void:
	if net_bus != null and f.net_id != 0:   # Multiplayer Stufe 3b (2026-11-18): SHUTTLE_GONE
		net_bus.call("shuttle_gone", f.net_id, f.node.global_position if f.node != null and is_instance_valid(f.node) else f.pad)
	_flights.erase(f)
	_beam_free(f)
	if f.node != null and is_instance_valid(f.node):
		f.node.queue_free()
	f.node = null


## Lage: Gieren folgt dem Kurs, Querneigung der Drehrate, Nicken der Beschleunigung – alles gedämpfte eigene
## Felder. Wippen, Schlingern und Bö kommen nur als Zuschlag auf den Knoten; die Unruhe des Schwebeflugs
## blendet über das gedämpfte Feld hover ein und aus, damit beim Zustandswechsel nichts springt.
func _pose(f: Flight, delta: float) -> void:
	var node := f.node
	var face := atan2(-f.heading.x, -f.heading.z)
	f.yaw = lerp_angle(f.yaw, face, minf(1.0, 5.0 * delta))
	var bank := clampf(-f.turn * (0.25 + f.speed * 0.03), -0.45, 0.45)
	f.roll = lerpf(f.roll, bank, minf(1.0, 4.0 * delta))
	var nose := clampf(-f.accel * 0.03, -0.3, 0.3)   # Beschleunigen: Bug runter, Bremsen: Bug hoch
	if f.state == State.DESCENT:
		nose += 0.03
	elif f.state == State.DEPART:
		nose += 0.06
	f.pitch = lerpf(f.pitch, nose, minf(1.0, 3.0 * delta))
	f.hover = lerpf(f.hover, 1.0 if f.state == State.HOVER else 0.0, minf(1.0, 1.5 * delta))
	var t := _time + f.phase
	var hover := f.hover
	var gust := f.gust_amount * hover
	var right := f.heading.cross(Vector3.UP).normalized()
	var side := right.dot(f.gust_dir)   # seitlicher Anteil der Bö: legt das Shuttle schräg
	node.position.y = f.alt + sin(t * 1.3) * BOB + sin(t * 3.7 + f.phase * 2.1) * BOB * 0.35 * hover \
		+ f.gust_dir.y * gust * 0.4
	node.rotation = Vector3(
		f.pitch + sin(t * 1.1) * 0.012 + sin(t * 2.3 + f.phase * 2.6) * WOBBLE_PITCH * hover,
		f.yaw + sin(t * 2.7 + f.phase * 1.7) * WOBBLE_YAW * hover,
		f.roll + sin(t * 0.9) * 0.02 + (sin(t * 1.9) * WOBBLE_ROLL + sin(t * 5.7 + f.phase * 3.3) * WOBBLE_ROLL * 0.4) * hover
			- side * gust * 0.3)


## Schub sichtbar machen: Düsenstufe, Länge der Abgasfahnen, Blitz, Tonhöhe. Das Bodenlicht gehört zum Beam.
func _lights(f: Flight, delta: float) -> void:
	var want := 0.5
	match f.state:
		State.APPROACH:
			want = 0.5 + 0.5 * clampf(f.speed / Config.SHUTTLE_CRUISE_SPEED, 0.0, 1.0)
		State.DESCENT:
			want = 1.0
		State.HOVER:
			want = 0.85   # Schweben braucht vollen Schub, die Düsen glühen
		State.ASCENT:
			want = 1.0
		State.DEPART:
			want = 0.8
	f.thrust = lerpf(f.thrust, want, minf(1.0, 2.5 * delta))
	var level := clampi(roundi(f.thrust * float(ENGINE_LEVELS.size() - 1)), 0, ENGINE_LEVELS.size() - 1)
	if level != f.level:
		f.level = level
		var mat := _materials.emissive(ENGINE_COLOR, ENGINE_LEVELS[level])
		for part in f.nozzles:
			if is_instance_valid(part):
				part.material_override = mat
	# Abgasfahne: lang bei Fahrt, kurz im Schwebeflug
	var plume := 0.15 + 1.1 * clampf(f.speed / Config.SHUTTLE_CRUISE_SPEED, 0.0, 1.0) + 0.35 * f.thrust
	for pivot in f.plumes:
		if is_instance_valid(pivot):
			pivot.scale = Vector3(1.0, 1.0, plume)
	# Doppelblitz auf dem Leitwerk
	if f.strobe != null and is_instance_valid(f.strobe):
		var since := fmod(_time + f.phase, STROBE_PERIOD)
		var on := (since < STROBE_FLASH) or (since >= STROBE_GAP and since < STROBE_GAP + STROBE_FLASH)
		if f.strobe.visible != on:
			f.strobe.visible = on
	# Turbine: mit dem Schub etwas höher
	if f.engine != null and is_instance_valid(f.engine):
		f.engine.pitch_scale = ENGINE_PITCH + 0.12 * f.thrust


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18): SHUTTLES ÜBER NETZ
# ==============================================================================
## Host: net_rows (FORMAT, einmal je Takt), net_snapshot_start (Startpaket: SHUTTLE_SPAWN aller laufenden Flüge; Flüge von vor dem
## Anschluss bekommen erst hier ihre Spiel-ID), net_find. Mitspieler: set_puppet_mode(true) bei GO, net_spawn/net_gone aus
## SHUTTLE_SPAWN/SHUTTLE_GONE, puppet_pose je Bild aus der Glättung, puppet_step je Bild: Düsen, Blitz, Strahl (baut sich aus beam_reach
## auf und ab), das Aufblühen beim Erscheinen. KEINE Logik beim Mitspieler: kein on_arrival (die Abgesetzten kommen als SPAWN), kein
## Signal delivered, keine Flugsteuerung, kein Entfernen aus eigener Entscheidung (das Ende kommt als SHUTTLE_GONE).
## Nutzlast O_SHUTTLE (5 B, VERTRAG 3.3): u8 state · u8 thrust×255 · u8 speed×4 · u8 beam_reach×255 · u8 beam_strength×255.

const NET_O_SHUTTLE := 4          # = NetSnapshot.O_SHUTTLE (FORMAT, VERTRAG 3.3)
const NET_PAYLOAD := 5
const NET_HIDE_MS := 2500         # Mitspieler: so lange ohne Pose → ausgeblendet (vor der ersten Pose ebenso)


# --- Host ---------------------------------------------------------------------

func net_rows(out: Array) -> void:
	for f in _flights:
		if f.net_id == 0 or f.node == null or not is_instance_valid(f.node):
			continue
		var p := PackedByteArray()
		p.resize(NET_PAYLOAD)
		p.encode_u8(0, clampi(f.state, 0, 255))
		p.encode_u8(1, clampi(roundi(f.thrust * 255.0), 0, 255))
		p.encode_u8(2, clampi(roundi(f.speed * 4.0), 0, 255))
		p.encode_u8(3, clampi(roundi(f.beam_reach * 255.0), 0, 255))
		p.encode_u8(4, clampi(roundi(f.beam_strength * 255.0), 0, 255))
		out.append([NET_O_SHUTTLE, f.net_id, f.node.global_transform, p])


## Startpaket (GO): SHUTTLE_SPAWN für jeden laufenden Flug (lief er schon vor dem Anschluss, bekommt er jetzt seine Spiel-ID)
func net_snapshot_start() -> void:
	if net_bus == null:
		return
	for f in _flights:
		if f.node == null or not is_instance_valid(f.node):
			continue
		if f.net_id == 0:
			NetIds.assign(f)
		net_bus.call("shuttle_spawn", f.net_id, f.node.global_position, f.pad, f.yaw, f.cruise)


## Flug zur ID (Host und Mitspieler); null = unbekannt
func net_find(id: int) -> Object:
	if id == 0:
		return null
	for f in _flights:
		if f.net_id == id:
			return f
	return null


# --- Mitspieler -------------------------------------------------------------------

## GO beim Mitspieler: vor GO lokal gestartete Flüge (ohne Spiel-ID) gehören nicht zur Host-Welt und gehen.
func set_puppet_mode(on: bool) -> void:
	_net_mode = on
	if not on:
		return
	_net_fx_node()
	for f in _flights.duplicate():
		if f.net_id == 0:
			_net_drop(f)


## SHUTTLE_SPAWN: d = {id, start, pad, yaw, cruise}. Bis zur ersten Pose verborgen.
func net_spawn(d: Dictionary) -> void:
	var id := int(d.get("id", 0))
	if id == 0 or net_find(id) != null or _materials == null:
		return
	var f := Flight.new()
	f.net_id = id
	f.pad = d.get("pad", Vector3.ZERO)
	var yaw := float(d.get("yaw", 0.0))
	f.yaw = yaw
	f.heading = Vector3(-sin(yaw), 0.0, -cos(yaw))
	f.land_heading = f.heading
	f.cruise = float(d.get("cruise", Config.SHUTTLE_CRUISE_ALTITUDE))
	f.alt = f.cruise
	f.phase = _rng.randf() * TAU
	_build(f)
	var start: Vector3 = d.get("start", f.pad)
	f.node.global_position = start
	f.node.rotation = Vector3(0.0, yaw, 0.0)
	f.node.visible = false
	_flights.append(f)
	NetIds.assign(f, id)


## SHUTTLE_GONE
func net_gone(id: int) -> void:
	var f := net_find(id) as Flight
	if f != null:
		_net_drop(f)


## Je Bild aus der Glättung (FORMAT): Knoten direkt, Zustand/Schub/Fahrt/Strahl aus der Nutzlast.
func puppet_pose(obj, pos: Vector3, rot: Quaternion, payload: PackedByteArray) -> void:
	var f := obj as Flight
	if f == null or f.node == null or not is_instance_valid(f.node):
		return
	f.net_seen_ms = Time.get_ticks_msec()
	f.node.global_transform = Transform3D(Basis(rot.normalized()), pos)
	if not f.node.visible:
		f.node.visible = true
	f.alt = pos.y
	if payload.size() < NET_PAYLOAD:
		return
	f.state = clampi(payload.decode_u8(0), 0, State.DEPART)
	f.thrust = float(payload.decode_u8(1)) / 255.0
	f.speed = float(payload.decode_u8(2)) / 4.0
	f.beam_reach = float(payload.decode_u8(3)) / 255.0
	f.beam_strength = float(payload.decode_u8(4)) / 255.0


## Je Bild nach allen Posen (FORMAT): Lichter, Strahl, Erscheinen – reines Bild.
func puppet_step(delta: float) -> void:
	_time += delta
	var now := Time.get_ticks_msec()
	for f in _flights:
		if f.node == null or not is_instance_valid(f.node):
			continue
		if f.node.visible and now - f.net_seen_ms > NET_HIDE_MS:
			f.node.visible = false
			_beam_free(f)
		if not f.node.visible:
			continue
		_lights(f, 0.0)   # delta 0: der Schub kommt fertig vom Host, _lights setzt nur Düsen/Fahnen/Blitz danach
		var reach := f.beam_reach
		var strength := f.beam_strength
		if reach > 0.004 and f.beam == null:
			_beam_build(f)
		elif reach <= 0.004 and f.beam != null:
			_beam_free(f)
		f.beam_reach = reach
		f.beam_strength = strength
		_beam_pose(f)
		# Die Figur erscheint beim Host SHUTTLE_BEAM_MATERIALIZE nach dem vollen Aufbau – hier nur das Aufblühen (die Figur kommt als SPAWN)
		if f.state == State.HOVER and reach >= 0.999 and strength >= 0.999 and not f.called:
			f.timer += delta
			if f.timer >= Config.SHUTTLE_BEAM_MATERIALIZE:
				f.called = true
				_net_materialize_fx(f)


func _net_fx_node() -> Node3D:
	if _net_fx == null or not is_instance_valid(_net_fx):
		_net_fx = Node3D.new()
		_net_fx.name = "NetFx"
		_net_fx.process_mode = Node.PROCESS_MODE_PAUSABLE   # das Modul ist DISABLED; Tweens der Fx laufen hier
		add_child(_net_fx)
	return _net_fx


func _net_drop(f: Flight) -> void:
	_flights.erase(f)
	_beam_free(f)
	if f.net_id != 0:
		NetIds.release(f.net_id)
	if f.node != null and is_instance_valid(f.node):
		f.node.queue_free()
	f.node = null


## Bild von _materialize ohne on_arrival und ohne Signal
func _net_materialize_fx(f: Flight) -> void:
	var fx := _net_fx_node()
	var spot := f.pad
	Fx.column(fx, spot, 2.6, BEAM_COLOR, 0.15, 0.45)
	Fx.sphere(fx, spot + Vector3.UP * 0.9, 0.15, 0.55, BEAM_COLOR, 0.35, 1.2)
	Fx.ring(fx, spot, 0.2, 1.8, BEAM_COLOR, 0.5, 0.1)
	if _sfx != null and is_instance_valid(_sfx) and _sfx.has_method("play_file_at"):
		_sfx.play_file_at(BEAM_SOUND, spot, 0.06, -4.0)
