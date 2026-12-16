extends Node3D
## traffic.gd – Autoverkehr auf den Straßen: Rechtsverkehr auf zwei Spuren, zufälliges Abbiegen an
## Kreuzungen (Bezier-Kurven), Abstand zum Vordermann, Halt vor Fußgängern und Agenten.
## Das Straßennetz ist das Raster der Kreuzungen zwischen den Häuserblöcken.
##
## NIE ÜBERFAHREN: Ein Auto fährt in keine Figur hinein, egal wie lange sie im Weg steht. Es hält mit
## Abstand an (Vorausblick wächst mit dem Bremsweg) und wendet nach
## CAR_TURN_BACK_AFTER auf der Geraden, wenn vorn dauerhaft etwas steht (stehende Figur, Wrack, gelandeter
## Flugwagen oder ein Vordermann, der selbst feststeckt). Umgefahren wird NUR, wer einem Fahrer in Panik
## (panic_time, nach Schüssen/Explosionen in der Nähe: scare) oder einem Agenten im Gefecht (rush_time) im
## Weg steht. Es zählen nur Figuren AUF der Fahrbahn und unter 2 m Höhe (Gehweg und Skywalk nicht).
##
## Regeln gegen Stau und Verklemmen:
##   - Kreuzungs-Reservierung: Nur ein Auto gleichzeitig auf einer Kreuzung, die anderen warten
##     vor dem Zebrastreifen. Reserviert wird nur, wenn die ganze Kurve frei von stehenden Figuren ist
##     und hinter dem Kurvenende Platz ist – so bleibt niemand mitten auf der Kreuzung stecken. Liegt ein
##     DAUERHAFTES Hindernis in der Kurve oder der Ausfahrt (Wrack, gelandeter Flugwagen, festsitzender Wagen),
##     fährt niemand hinein, auch nicht über die Notlösung unten: Wer kein Ziel hat, biegt anders ab
##     (_try_other_exit), sonst wendet der Wartende an seiner Haltelinie.
##   - Wenden: seit 2026-09-29 vor allem IN DER LUFT als Salto (loop_turn.gd, Nutzerwunsch „überall wenden“): ein
##     ganzer Looping, oben kopfüber, im senkrechten Sturz die halbe Rolle, Abfangen und Aufsetzen auf der Gegenspur –
##     irgendwo auf der Geraden (Zufall, geplantes Wenden, Panik, festgefahren, Spielerziel hinter dem Wagen). Geht das nicht
##     (Kopffreiheit, Gegenspur voll, zu nah an der Kreuzung, Feuerwehr zu lang), bleiben die alten Wege: an Kreuzungen
##     als Kurve (Zufall, Sackgasse, Flucht, Route), nicht unter dem Skywalk (Pfeiler in der Kreuzungsmitte,
##     allows_uturn); auf der Geraden als Bodenmanöver (turning_back). Auf dem Ausparkstück geht beides nicht – dort
##     fädelt der Wagen vor einem dauerhaften Hindernis in die Gegenrichtung ein.
##   - Hängt ein Wagen in der Kurve über 12 s hinter derselben stehenden Figur, kriecht er an ihr vorbei;
##     auf der Geraden ebenso, wenn das Wenden nicht ging (Ausparkstück, zu nah an der Kreuzung, Gegenspur voll).
##   - Notlösung gegen Kreisblockaden: Nach DEADLOCK_PATIENCE Sekunden hinter anderen Autos werden
##     diese kurz ignoriert. Normale Warteschlangen lösen sich vorher von selbst auf.
##
## Kampf: Autos haben Lebenspunkte (damage_car). Zerstörte Autos verschwinden mit Explosion
## (Signal car_destroyed) und tauchen nach RESPAWN_DELAY anderswo neu auf. EMP legt sie lahm
## (disabled_time), ein Stasisfeld verlangsamt sie (slow). Flugwagen (flyer, sky_cars.gd) hängen als
## normale Car hier mit drin; solange sie fliegen, bewegt sie sky_cars (sky.step), und ein Abschuss in der
## Luft wird erst ein Absturz (sky.crash), dann beim Aufschlag die echte Zerstörung.
##
## Spielerwagen (vehicle_control.gd): Sitzt ein Agent drin, bekommt das Auto eine Route (Liste von Kreuzungen)
## und einen Haltepunkt. Es fährt dann auf derselben Fahrspur, mit denselben Kreuzungs-Reservierungen und
## Bremsregeln wie der übrige Verkehr – nur die Abzweigung an der Kreuzung kommt aus der Route statt aus dem
## Zufall. Am Ziel rollt er an einen freien Bordsteinplatz (at_curb); nach dem Aussteigen parkt er dort
## (abandon) oder fährt per Autopilot zum nächsten freien Platz – leer weiterfahrende Geisterautos gibt es nicht.

const Config = preload("res://scripts/config.gd")
const Probe = preload("res://scripts/util/perf_probe.gd")   # Stoppuhr der Messläufe (SW2_AI_PROF=1), sonst stumm
const LifeSeed = preload("res://scripts/world/life_seed.gd")   # Saat des Stadtlebens (je Karte, im Editor änderbar)
const BuildContext = preload("res://scripts/util/build_context.gd")
const StreetBuilder = preload("res://scripts/world/street_builder.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const CrowdSpawner = preload("res://scripts/characters/crowd_spawner.gd")
const Squad = preload("res://scripts/characters/squad.gd")
const RoadRouter = preload("res://scripts/vehicles/road_router.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const LoopTurn = preload("res://scripts/vehicles/loop_turn.gd")
const Fx = preload("res://scripts/combat/fx.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps (Figurenraster) und Netz-IDs der Wagen
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

const DIRECTIONS :=[Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const HOVER_HEIGHT := 0.58         # Schwebehöhe eines FAHRENDEN Wagens (er hebt sich beim Anfahren)
const PARK_HEIGHT := 0.16          # abgestellter Wagen: er steht auf dem Gehweg (Höhe 0,1 m), er schwebt nicht
const LIFT_TIME := 1.1             # Sekunden vom Abstellen bis zur vollen Schwebehöhe (und zurück)
## SCHWEBEN (_hover): Bodenwagen reiten auf einem Luftkissen, und das soll man sehen. Vier gedämpfte Federn – Rollen
## (in die Kurve), Nicken (Anfahren Nase hoch, Bremsen Nase runter), Heben (das Kissen staucht und federt nach) und
## Gier (das Heck schwingt in der Kurve nach außen) – dazu ein langsames Wiegen, auch im Stand an der Ampel. Vorher
## wippte nur ein Sinus auf und ab, und die Kurvenneigung (-Drehrate · 0,09) kippte das Dach sogar nach AUSSEN: Der
## Wagen wirkte starr. Vorzeichen wie Godot (Basis.from_euler YXZ, vorwärts -Z): Gier + = Nase links, Rollen + = Dach
## links, Nicken + = Nase hoch. IN DIE KURVE heißt: Rollen hat dasselbe Vorzeichen wie die Drehrate.
## Federn halbimplizit: v += (wn²·(Ziel - x) - 2·ζ·wn·v)·dt, x += v·dt mit dt = min(delta, HOVER_DT_MAX) · slow (im
## Stasisfeld schwebt auch das Kissen langsamer). ALLES wirkt × lift: Ein abgestellter Wagen (lift 0) liegt exakt
## flach, und _park_idle schreibt danach nichts mehr. Kosten gemessen rund 5,7 µs je fahrendem Wagen und Bild, keine
## zusätzliche Transformation (_place schreibt weiter genau einmal). Aus der Kamera (Zoom 36, ~4 cm je Pixel) liest
## man vor allem das Rollen; ein paar Zentimeter Heben tragen erst mit Schatten und Unterbodenlicht.
const HOVER_FEEL := 1.0            # Gesamtstärke aller Schwebe-Bewegungen (0 = starr, nur noch die Hangneigung)
const HOVER_DT_MAX := 0.033        # längster Federschritt (Ruckler-Bilder bleiben stabil)
const HOVER_ALONG_MIN := -16.0     # Längsbeschleunigung begrenzen: Einsetzen, Aufwachen, Wendestart, Notstopp
const HOVER_ALONG_MAX := 6.0
## KRÄFTIGER ROLLEN (Nutzerwunsch 2026-09-28: „das seitliche Rollen soll mehr sein“): Neigung ~1,6-fach gegenüber
## der ersten Fassung (0,052 → 15°/9° in der Rechts-/Linkskurve bei 8,5 m/s), die tiefe Kante darf bis 6 cm an den
## Boden (vorher 14 cm) – sonst hätte roll_cap die größere Neigung bei breiten Wagen wieder auf ~21° gedeckelt.
const LEAN_PER_ACCEL := 0.085      # Kurvenneigung in rad je m/s² Querbeschleunigung (Dach zur Kurveninnenseite)
const LEAN_MAX := 0.44             # Ziel höchstens 25 Grad ...
const LEAN_MAX_PANIC := 0.54       # ... in Panik oder im Gefecht (rush) 31 Grad
const LEAN_OVERSHOOT := 1.15       # die Feder darf weich bis 1,15 × Grenze überschwingen (kein Knick)
const LEAN_CLEAR := 0.06           # so viel Luft bleibt unter der tiefen Kante (Obergrenze je Wagen: roll_cap)
const LEAN_CORNER_CLEAR := 0.02    # ... und unter der tiefsten Ecke, wenn Nicken und Rollen zusammenkommen (_corner_limit)
const LEAN_WN := 6.5
const LEAN_ZETA := 0.32
const LEAN_LOOKAHEAD_TIME := 0.35  # Vorausschau: die Neigung beginnt schon beim Einlenken, nicht danach
const LEAN_LOOKAHEAD_MIN := 1.5
const LEAN_LOOKAHEAD_MAX := 4.0
const LEAN_PREDICT := 0.5          # Anteil der Vorausschau (0 = aus, spart _lean_ahead ~1,1 µs je Wagen)
const GLIDE_LEAN_SCALE := 0.38     # Seitwärtsgleiten an den Bordstein: Anteil der Querbeschleunigung
## NICKEN WIE EINE DROHNE (Nutzerwunsch 2026-09-28, ausdrücklich): BESCHLEUNIGEN = Nase nach UNTEN (der Schub
## kippt nach vorn), BREMSEN = Nase nach OBEN (der Wagen stellt sich auf wie ein Hubschrauber beim Abfangen).
## Nicht umdrehen – die erste Fassung hatte es wie ein Auto auf Rädern (Anfahren hoch, Bremsen runter).
const PITCH_PER_ACCEL := 0.013     # Anfahren: Nase taucht
const PITCH_PER_BRAKE := 0.0065    # Bremsen: Nase hoch
const PITCH_UP_MAX := 0.085
const PITCH_DOWN_MAX := 0.085
const PITCH_WN := 7.0
const PITCH_ZETA := 0.30
const PITCH_JOLT := 0.12           # Notstopp (Tempo fällt schneller als HOVER_ALONG_MIN): Rest als Stoß
const HEAVE_PER_LAT := 0.003       # Kissen staucht in der Kurve (halbiert, seit der Wagen stärker rollt) ...
const HEAVE_PER_BRAKE := 0.0035    # ... und beim Bremsen
const HEAVE_SQUEEZE_MAX := 0.06    # ... zusammen höchstens so tief: Ausparkstücke haben harte 90-Grad-Ecken, die Wagen
                                   ## mit vollem Tempo nehmen (gemessen 9,3 m/s, Querbeschleunigung > 30 m/s²) – ungedeckelt
                                   ## sackte das Kissen 22 cm, und mit 18° Neigung tauchte die Ecke des Streifenwagens 9 cm in
                                   ## die Fahrbahn (Integrationstest). Normale Kurven stauchen 3–6 cm und bleiben darunter.
const RIDE_GAIN := 0.05            # schnell 2,5 cm höher, stehend 2,5 cm tiefer als HOVER_HEIGHT
const RIDE_SPEED := 8.0
const HEAVE_WN := 7.5
const HEAVE_ZETA := 0.33
const HEAVE_JOLT := 0.02
const HEAVE_BUMP := 0.5            # Gelände: Knick im Boden stößt das Kissen (Kuppe: schwebt kurz hoch)
const HEAVE_BUMP_MAX := 0.4
const DRIFT_PER_ACCEL := 0.016     # Heck schwingt nach außen, die Nase zeigt in die Kurve
const DRIFT_MAX := 0.08
const YAW_GAP_MAX := 0.35          # Nachlauf des Gierfilters wird ausgeglichen, Sprünge nur bis 20 Grad
const YAW_WN := 8.0
const YAW_ZETA := 0.45
const SWAY_CALM := 0.5             # Wiegen beim Fahren halb so stark wie im Stand
const EMP_SAG := 0.12              # EMP: Kissen sackt ab ...
const EMP_SWAY := 1.8              # ... und schwankt stärker
const GLOW_BREATH := 0.10          # Unterbodenlicht atmet ±10 %
const GLOW_SPEED := 0.15           # ... bei voller Fahrt 15 % heller
const GLOW_SQUEEZE := 3.0          # ... gestauchtes Kissen heller (je m Stauchung)
const GLOW_MIN := 0.7              # × Grundhelligkeit glow_base
const GLOW_MAX := 1.35             # × glow_base (1,6 -> höchstens 2,16)
const GLOW_STEP := 0.06            # erst ab dieser Änderung schreiben (wie das Rücklicht)
const GLOW_EMP := 0.3              # EMP: stotterndes Licht
const KICK_MAX_HEAVE := 0.8        # hover_kick: Obergrenzen der Geschwindigkeiten (m/s, rad/s)
const KICK_MAX_TILT := 1.5
## Halbe Fahrbahn der Rasterstadt: nur Figuren darin halten Autos auf (9 m Fahrbahn: 4,5; vorher 3,0 bei 6 m). Freie Karten
## rechnen je Spur (_road_hw, graph_traffic).
const ROAD_HALF_WIDTH := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
const PARK_CURB := ROAD_HALF_WIDTH + 1.25   # Abstand der Parkreihe von der Straßenmitte: Die Wagen stehen AUF dem
                                   ## Gehweg hinter dem Bordstein (4,5 m; vorher 3,0). Auf der damals 6 m schmalen
                                   ## Fahrbahn war sonst kein Platz – gemessen bremste der Verkehr von 4,6 auf 3,6 m/s.
const PARK_GAP := 1.6              # Mindestlücke zwischen zwei abgestellten Wagen
const TURN_SAMPLES := 16           # Stützpunkte der Kurve: mehr = runder Bogen (die Punkte kosten fast nichts)
const TURN_LEAD := 2.6             # so viele Meter VOR der Kreuzung beginnt der Bogen (Auto schneidet die Kurve an)
const CORNER_BRAKE := 9.0          # so früh wird auf Kurventempo gebremst (Bremslichter gehen vorher an)
const TURN_SPEED_FACTOR := 0.45   # Kurventempo (Radius der Innenkurve ist knapp 2 m – da fährt niemand schnell)
const UTURN_SPEED := 0.6          # Wendebogen (Radius LANE_OFFSET 2,25 m): noch einmal langsamer als die Kurve
## Zufällig wenden nur Wagen darunter (lange Kästen drehen nicht auf 4,5 m). roads_plan §3 schlug optional 6,6 vor (Streife
## 5,98 m und Taxi wendeten wieder an Kreuzungen); im Messlauf (Free Roam, Halbstadt 2) überdeckten sich dann Streife und
## wartende Transporter an der Haltelinie (4 von 7 Gegenverkehr-Paaren) – darum bleibt es bei 5,2.
const UTURN_MAX_LENGTH := 5.2
const LOOK_AHEAD_CARS := 8.5      # Abstand zum Vordermann (mindestens; wächst mit dem Bremsweg)
const LOOK_AHEAD_WALKERS := 7.0   # Anhalten vor Fußgängern/Agenten (mindestens; wächst mit dem Bremsweg)
const LANE_CLEARANCE_CARS := 1.6  # seitliche Toleranz: gleiche Spur
const LANE_CLEARANCE_WALKERS := 1.7
const WALKER_GAP := 0.8           # so viel Luft bleibt zwischen Stoßstange und Figur
const WALKER_MAX_HEIGHT := 2.0    # Figuren darüber (Skywalk, Obergeschoss) gehen den Verkehr nichts an
## ... mit Gelände gemessen über der Fahrbahn darunter (Terrain.above_ground, ein height_at je Figur): Dort liegen
## Gehweg und Hausplatten am Hang bis gut 3 m über der Fahrbahn, und wer darauf steht, zählt weiter (Einparken,
## Ausparken). Der Skywalk (7 m über der Fahrbahn) bleibt draußen.
const WALKER_MAX_HEIGHT_TERRAIN := 4.5
## UNTERGRENZE (Keller, 2026-10-19): Wer mehr als 1,5 m UNTER der Fahrbahn steht (Keller B1 -3,5 m, B2 -6,5 m), geht den
## Verkehr ebenso wenig an wie das Obergeschoss – sonst bremste ein Auto für einen Agenten im Keller darunter oder
## überführe ihn durch die Decke. Flach gegen p.y, mit Gelände gegen Terrain.above_ground (wie die Obergrenze).
const WALKER_MIN_HEIGHT := -1.5
const AIM_DISTANCE := 6.0         # Zielpunkt so weit voraus entlang der Strecke (Blickrichtung in der Kurve)
const SMOOTH_ZONE := 1.5          # Karosserie: Richtung wird höchstens so weit vor/hinter jedem Knick übergeblendet (_smooth_dir)
const ACCELERATION := 4.0
const BRAKING := 14.0
## WENDEN AUF DER GERADEN (turning_back): Halbkreis mit Radius LANE_OFFSET um die Straßenmitte (freie Karten: halber
## Abstand zur Gegenspur, car.tb_radius); der Drehpunkt liegt TURN_BACK_PIVOT hinter der Wagenmitte (wie die Hinterachse),
## die Wagenmitte läuft vorneweg. Lange Kästen (ab UTURN_MAX_LENGTH) drehen um ihre Mitte: Mit dem Drehpunkt hinten
## schwänge ihre Front bis sqrt(L² + (1 + halbe Länge)²) über die Gegenseite (damals bei L 1,5 beim Müllwagen 4,7 m, mitten
## in die Parkreihe und die Laternen). Mit der 9-m-Fahrbahn reicht die Front eines 5-m-Wagens 4,3 m weit (Bordstein 4,5).
const TURN_BACK_SPEED := 2.5
const TURN_BACK_PIVOT := 1.0
const TURN_BACK_AHEAD := 25.0     # so weit voraus muss die Gegenspur frei sein ...
const TURN_BACK_BEHIND := 6.0     # ... und so weit zurück (Wracks, Flugwagen; Wagen: Endlage der Wende, _try_turn_back)
const TURN_BACK_KEEP_OFF := 10.0  # nicht kurz vor der Haltelinie, wenn der Sperrhalter auf die Gegenspur fährt
## Fenster der Gegenspur beim Wenden (Raster 7,0; vorher fest 5,5 bei 3 m Spurabstand) – je Wagen 2 · tb_radius + 2,5
## (_turn_back_side), das hier ist der Rasterwert.
const TURN_BACK_SIDE := 2.0 * Config.LANE_OFFSET + 2.5
## Ein wendender Wagen belegt beide Spuren: so breit (quer) halten alle anderen an. Raster 5,5 (vorher 4,0); je Wagen
## 2 · tb_radius + 1 (_tb_clearance).
const TURN_BACK_CLEARANCE := 2.0 * Config.LANE_OFFSET + 1.0
## SALTO-WENDE (loop_turn.gd, Nutzerwunsch 2026-09-28 „überall wenden“; der Immelmann war ihm 2026-09-29 „nicht schön“ –
## jetzt der volle Looping aus dem ersten Plan). Die Geometrie steht spurfrei in loop_turn.gd; hier nur, WANN und OB ein
## Wagen abhebt, das Einfädeln und die Übergabe.
## Rate: LOOP_CHANCE je Gerade (Umgebungsvariable SW2_LOOP_CHANCE überschreibt, 0..1 – für Tests und zum Einstellen).
const AIR_TURNS := false           # Salto-Wende in der Luft (aus: alle wenden schlicht am Boden, siehe _loop_type_ok)
const LOOP_CHANCE := 0.06          # Anteil der Geraden, auf denen ein NPC-Wagen irgendwo in der Luft wendet
const LOOP_AFTER := 3.0            # festgefahren so lange (+ 0..1 s), dann Wende in der Luft; die Bodenwende bleibt Rückfall
const LOOP_CEILING := 8.8          # höchste Ecke über der Fahrbahn: 0,6 m unter dem Bauch der Flugwagen (Reiseflug 10 m)
const LOOP_CEILING_SKYWALK := 6.4  # unter dem Skywalk (Deck-Unterkante 6,8 m, das Deck hat KEINE Kollision)
const LOOP_MAX_ACTIVE := 6         # so viele gleichzeitig in der Luft (Spielerwagen und Tests zählen nicht)
const LOOP_SPACING := 25.0         # nie zwei Wenden (Luft oder Boden) näher beieinander – die Bahnen kreuzten sich
const LOOP_COOLDOWN := 6.0         # nach einer Wende so lange keine neue
const LOOP_HOLD := 1.6             # Landeplatz im Scheitel besetzt, eine Figur darauf: so hoch schwebt er darüber, bis frei ist
const LOOP_HOLD_LOW := 0.8         # ... nichts direkt unter der Landefläche (Verkehr davor/dahinter): tiefer schweben. 1,6 m
                                   ## über der Schwebelage lag er aus der Spielkamera (50°) optisch auf der ALTEN Spur, und das
                                   ## lange Absinken las sich als Seitwärtsrutschen über die Mittellinie (Richter Runde 3)
const LOOP_HOLD_WALKERS := 10.0    # ... eine Figur zählt nach so vielen Sekunden nicht mehr (wie Kriechen: niemand wird verletzt)
const LOOP_HOLD_SLIDE := 2.0       # ... bleibt der Platz so lange besetzt, rückt er über der Spur weiter (±4/8/12 m): Unter
                                   ## ihm stand im Test ein abgestellter Spielerwagen, der nie wegfährt – er schwebte ewig
const LOOP_SLIDE_TIME := 1.0       # ... in so vielen Sekunden (weich)
## HOLD sichtbar weich (Richter Runde 1: „bleibt in der Luft stehen, fällt wie ein Fahrstuhl, ruckt, parkt“): Der
## Abstieg bremst schon auf der Bahn bis zum Stillstand (loop_turn.gd), dann schwebt er mit Wippen und Wiegen, die
## Nase legt sich vom Bremsen auf LOOP_HOVER_PITCH. Beim Absetzen sinkt er in LOOP_SETTLE_TIME (+ Anteil der Höhe)
## und schiebt dabei an: Er setzt mit LOOP_SETTLE_V und LOOP_SETTLE_VZ auf (das Kissen federt) und fährt normal an –
## vorher sprang das Tempo beim Aufsetzen in einem Bild von 0 auf 5,5 m/s.
const LOOP_HOVER_PITCH := 0.04     # Nase leicht hoch im Schweben
const LOOP_HOLD_THRUST := 0.5      # Unterbodenlicht im Schweben: halber Schub. Mit dem vollen Schub vom Abfangen brannte in
                                   ## 1,4 m Höhe ein weißer Fleck auf die Fahrbahn (Testlauf Runde 3, Streifenwagen im HOLD)
const LOOP_SETTLE_PITCH := -0.04   # Nase leicht runter beim Anschieben (Drohne gibt Gas, Nutzerwunsch)
const LOOP_SETTLE_TIME := 0.6      # Absetzen: 0,6 s + LOOP_SETTLE_PER_M je Meter Schwebehöhe (1,6 m: 1,0 s)
const LOOP_SETTLE_PER_M := 0.25
const LOOP_SETTLE_V := 2.5         # ... Tempo nach vorn beim Aufsetzen (vom Stand aus angeschoben)
const LOOP_SETTLE_VZ := 2.2        # ... Sinkrate beim Aufsetzen
const LOOP_LAND_ROLL := 3.0        # Landeplatz: so viel mehr als LOOK_AHEAD_CARS bis zum Vordermann (Mitte zu Mitte)
## NACH DEM AUFSETZEN (Richter Runde 3): Die Limousine setzte mit 5,9 m/s auf, gab Gas bis 7,5 m/s und bremste 0,2 s
## später mit 13,6 m/s² hinter einer stehenden Schlange – „landen, Vollgas, Vollbremsung“. Jetzt rollt er LOOP_SOFT_TIME
## lang mit höchstens LOOP_SOFT_BRAKE auf einen langsameren Vordermann zu (_loop_soft_cap), und _loop_gap verlangt vorn
## den Weg dafür.
## AUFSETZEN LESBAR (Prüfung 2026-09-29: „Kissen-Federn aus der Spielkamera kaum sichtbar“, bei Zoom 36 sind 19 cm
## Stauchen nur ~4 px): Das Kissen federt weicher und weniger gedämpft (LOOP_BOUNCE_*), dazu nickt die Nase mit dem
## Stauchen (LOOP_NOD_PER_HEAVE: gestaucht = Nase runter, ausgefedert = hoch – die Nickfeder läuft hinterher, darum
## liegt das tiefste Nicken erst beim Ausfedern, nicht im tiefsten Stauchen). _corner_limit hält jede Ecke über der
## Fahrbahn. Mit VZ_LAND 3,2 m/s (loop_turn.gd): −32 cm nach 0,18 s, +20 cm nach 0,5 s, Nase −8,7° nach 0,37 s.
const LOOP_SOFT_BRAKE := 3.0
const LOOP_SOFT_TIME := 4.0
const LOOP_BOUNCE_TIME := 1.4
const LOOP_BOUNCE_WN := 8.0
const LOOP_BOUNCE_ZETA := 0.15
const LOOP_NOD_PER_HEAVE := 0.35   # rad Nickziel je Meter Stauchen, nur solange das Kissen nach der Landung federt
## NACH DEM ERSTEN NACHFEDERN RUHE (Prüfung: „das Nicken schaukelt 1,5 s weiter, −12,7° → +6,3° → −3,9° → +3,7°, wie ein
## Boot“): Das erste Stauchen, Ausfedern und Nicken bleiben (die Landung soll Gewicht haben), danach wird das Kissen ab
## LOOP_BOUNCE_CALM in 0,3 s auf LOOP_BOUNCE_ZETA_LATE gedämpft, und die Nase folgt ihm ab LOOP_NOD_FADE nicht mehr.
const LOOP_BOUNCE_CALM := 0.5
const LOOP_BOUNCE_ZETA_LATE := 0.6
const LOOP_NOD_FADE := 0.45
const LOOP_NOD_ZETA := 0.6         # Nickfeder nach dem Nicken (ab 0,3 s nach dem Aufsetzen, in 0,3 s eingeblendet)
## LUFTSCHATTEN (contact_shadows): Beim Abheben blendet er in LOOP_SHADOW_IN vom Bodenfleck über, nach dem Aufsetzen in
## LOOP_SHADOW_OUT zurück – also erst, wenn die Karosserie ihn schon zudeckt. Vorher schaltete er nach der HÖHE um und
## verschwand in 6 Bildern bei 0,8–1,0 m, genau im Abfangen (Prüfung: „der Schatten ploppt vor dem Aufsetzen weg“).
const LOOP_SHADOW_IN := 0.2
const LOOP_SHADOW_OUT := 0.45
## UNTERLICHT BEIM AUFSETZEN (Prüfung: der Müllwagen „verschwamm“ beim Aufsetzen in seinem blauen Unterlicht samt
## Spiegelung auf der nassen Fahrbahn): Schon im Anflug wird es matt (loop_turn._thrust), und solange das Kissen federt,
## höchstens LOOP_LAND_GLOW × Grundhelligkeit – tiefer gestaucht noch weniger (das Licht sitzt dann näher am Boden, sein
## Fleck wird von allein heller). Vorher machte das Stauchen es sogar 24 % heller (GLOW_SQUEEZE).
const LOOP_LAND_GLOW := 0.8
const LOOP_LAND_GLOW_DIP := 1.2    # ... je Meter Stauchen so viel dunkler (höchstens bis 0,6 davon)
## Breite Kästen und die Parkreihe (siehe _loop_curb_clear)
const LOOP_CURB_HW := 1.3          # erst ab dieser halben Breite (Coupé, Taxi, Laster, Transporter) reicht ein Abgestellter hinein
const LOOP_CURB_CLEAR := 0.1       # so viel Luft seitlich zwischen den Karosserien
const LOOP_CURB_BEHIND := 4.0      # tiefer Teil des Abstiegs: so weit hinter der Landestelle (neue Richtung) plus Längen
const LOOP_EVALS_PER_FRAME := 2    # Prüfungen je Bild (mit Physikabfrage) – Panik im Gefecht löste sonst Dutzende aus
const LOOP_AT_MIN := 19.0 + ROAD_HALF_WIDTH   # Zufallswende frühestens so weit hinter der Kreuzungsmitte (vorher 16: dann setzte er
                                   ## knapp vor seiner Haltelinie auf und stand gleich an der Kreuzung – „setzt auf, parkt“) ...
const LOOP_AT_SPAN := 24.0         # ... plus bis zu so viel (aus Bits des EINEN Wurfs je Strecke, keine neuen Würfel)
const LOOP_LAND_ROLLOUT := 6.0     # Landestelle möglichst so weit vor der Haltelinie (dafür etwas früher gelandet)
const LOOP_LAND_ROLL_MIN := 4.0    # ... und nie näher als das (sonst ROOM): Aufsetzen und sanft ausrollen braucht Platz
const LOOP_PLAYER_BEHIND := 8.0    # Spielerziel mehr als so weit hinter dem Wagen (gleiche Straße): sofort wenden
const LOOP_FLEE_RANGE := 40.0      # Panik: Gefahr voraus näher als das -> Wende weg von ihr
const LOOP_FOG_ENERGY := 1.0       # Scheinwerfer in der Luft: sonst fegte der Nebelkegel wie ein Suchscheinwerfer übers Bild
const LOOP_RING_TINT := 0.16       # Druckring beim Abheben/Aufsetzen: Anteil der Schwebefeldfarbe (Fx.ring färbt ×4)
## EIGENE SPUR HINTER IHM (Richter, erster Plan): Lange/breite Kästen ragen tief im Sturz über die Mittellinie zurück
## in die eigene Spur (loop_turn.shape side_h: Transporter ab 1,7 m, Laster 1,9 m, Taxi 1,9 m, Coupé 2,3 m,
## Krankenwagen 3,1 m). Dort stehen oft Wartende. Nur unter dieser Höhe wird geprüft; sonst SIDE (der Letzte der
## Schlange wendet zuerst).
const LOOP_SIDE_BELOW := 6.0
## FIGUREN AUF DER LANDEFLÄCHE (Testlauf 2026-09-29, Limousine): Geprüft wird beim Abheben und im Scheitel. Im Sturz
## (~1,9 s) lief eine Passantin quer über die Straße in die Landefläche, der Wagen setzte DURCH sie auf und stand dann
## 0,4 s nach dem Aufsetzen mit 16 m/s² Bremsung vor ihr. Die Bahn ist ab dem Scheitel fest (sonst springt sie). Darum
## springen freie Passanten im Sturz (LoopTurn.WARN_RING) und noch einmal auf halbem Weg zum Aufsetzen
## seitlich aus der Spur – kurzer Schreck (LOOP_DODGE_TIME). Zur Mittellinie hin (die Spur, aus der er kam, ist leer):
## Zum Bordstein hin rannte die Testfigur in Panik geradeaus in die Parkreihe und stieg auf ein Wagendach. Nur wer schon
## deutlich rechts der Spurmitte steht, springt zum Bordstein (kürzerer Weg). Bewaffnete, Kontrollierte, Kämpfer und
## Agenten bleiben stehen (deren Systeme führen sie; wer beim Scheitel dort stand, hat schon HOLD ausgelöst).
const LOOP_DODGE_TIME := 1.0
const LOOP_DODGE_RIGHT := 0.8      # so weit rechts der Spurmitte (neue Richtung) springt er zum Bordstein statt zur Mitte
const LOOP_DODGE_SIDE := 0.9       # so weit neben der Karosseriebreite zählt noch als „auf der Landefläche“
## LICHTSPUR (erster Plan): zwei dünne Bänder unter den Schwebefeldern zeichnen den Looping nach und verblassen hinter
## dem Wagen (shaders/loop_trail.gdshader, additiv). Einmal beim Abheben als Mesh gebaut (nur, wenn der Startpunkt im
## Bild ist), je Bild EIN Schreibzugriff (Kopfposition). Helligkeit unter der Glow-Schwelle. Notschalter LOOP_TRAIL.
const LOOP_TRAIL := true
const LOOP_TRAIL_ENERGY := 0.9     # × Schwebefeldfarbe (additiv, der Kern bleibt unter 1,6)
const LOOP_TRAIL_WIDTH := 0.16
const LOOP_TRAIL_SAMPLES := 48
const LOOP_TRAIL_FADE := 0.6       # nach dem Aufsetzen so lange noch sichtbar
const LOOP_TRAIL_SHADER := preload("res://shaders/loop_trail.gdshader")
enum LoopReason { NONE, RANDOM, PLANNED, STUCK, FLEE, PLAYER, TEST }
enum LoopPhase { FLIGHT, HOLD, SETTLE }
## LETZTER AUSWEG IN DER KURVE: dieselbe stehende Figur so lange vor sich, dann wird im Schritttempo vorbeigekrochen
const CREEP_AFTER := 12.0
const CREEP_SPEED := 1.5
## Hält DIESELBE Figur den Wagen so lange auf, gilt sie als stehend, auch wenn sie dabei herumläuft (Beamte am
## Tatort, Kämpfer, jemand, der in der Kreuzung hin und her geht). Nur nach dem Tempo entschieden, setzte jeder
## Schritt die Uhren fürs Wenden und Kriechen zurück – gemessen: Sperre 26 s, Wagen bis 81 s still.
const FIGURE_PATIENCE := 3.0
const DEADLOCK_PATIENCE := 20.0   # so lange wird hinter Autos gewartet, bevor sie ignoriert werden
const DEADLOCK_ESCAPE := 2.0
## Harte Stoßstangen-Grenze (2026-11-30, Nutzer: „ein Auto bleibt stehen, das andere fährt einfach rein“): Zum
## Vordermann in derselben Spur bleibt IMMER so viel Luft – auch während escape_time. Die Flucht darf Kreuzungs-
## sperren und Warteschlangen auflösen, aber nie mehr in einen Wagen hineinfahren.
const CAR_BUMP_GAP := 0.6
const LOCK_REQUEST_DISTANCE := 4.0  # Reservierung so weit vor der Haltelinie anfragen
const FIXED_NEAR := 15.0 + ROAD_HALF_WIDTH    # Wrack/Flugwagen im Kurvenkorridor: nur so nah an der Kreuzungsmitte überhaupt prüfen
                                  ## (Stoßstange bei der Anfrage höchstens ~14 m davor, dazu die Seitenreichweite)
## EINPARKEN AM BORDSTEIN (Spielerwagen am Ziel, Autopilot nach dem Aussteigen)
const CURB_MIN := ROAD_HALF_WIDTH + Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH + 2.5   # Platzmitte so weit von der Kreuzungsmitte (hinter dem Zebrastreifen; 11,0, vorher 9,5)
const CURB_STEP := 2.0            # Suchraster entlang der Geraden
const CURB_GLIDE_TIME := 1.5      # Seitwärtsgleiten von der Spur an den Bordstein
const LAMP_CLEAR := 2.5           # Abstand einer Parkplatzmitte zur nächsten Laterne (mindestens)
const UNPARK_LEAD := 5.0          # ausparken schräg nach vorn: so weit voraus trifft der Wagen die Spur
const CURB_FLYER_GAP := 16.0      # kein Platz so kurz HINTER einem Flugwagen in der Spur daneben (Ausparkstück
                                  ## LOOK_AHEAD_CARS + UNPARK_LEAD + halbe Länge: er führe beim Ausparken auf ihn zu)
const UNPARK_BACK_CLEAR := 15.0   # Ausparken in Gegenrichtung: so weit zurück muss die eigene Spur frei sein
## Raster für fahrende Autos: 3 x 3 Zellen decken den größten Vorausblick (Panik 14 m/s: gut 15 m) und die
## Gegenspurprüfung beim Wenden (-8,5 .. +25 m um einen Punkt 8,25 m voraus).
const CAR_GRID_CELL := 18.0
const HAZARD_HZ := 2.5            # Warnblinker in Panik
const HAZARD_COLOR := Color(1.0, 0.55, 0.05)
const HAZARD_ENERGY := 5.0
const UNLOCK_BLINKS := 2          # Halter schließt auf (blink_unlock): so oft blinkt der abgestellte Wagen ...
const UNLOCK_ON := 0.16           # ... so lange an ...
const UNLOCK_OFF := 0.18          # ... und so lange aus
const HIT_MIN_SPEED := 1.0        # darunter schiebt ein Auto niemanden um
const HIT_DAMAGE_PER_SPEED := 5.0 # Schaden an Agenten pro m/s
## RAMMEN VON OBJEKTEN (props.gd: Poller, Tonnen, Laternen, Bänke). Erst ab diesem Tempo reißt ein Wagen
## etwas um. 3 m/s sind knapp 11 km/h – darunter liegt alles, was ein Auto im Schritttempo tut: Einparken
## (die Parkreihe steht mit PARK_CURB 4,25 m AUF dem Gehweg, mitten in der Straßenmöblierung), Anfahren an
## der Kreuzung, Stop-and-Go hinter dem Vordermann. Mit der Schwelle für Figuren (HIT_MIN_SPEED 1 m/s)
## hätte jeder einparkende Wagen die halbe Möblierung abgeräumt.
const RAM_MIN_SPEED := 3.0
## ... und so oft wird dabei überhaupt nachgesehen: _drive läuft je fahrendem Auto je Bild (bis zu 603).
## 0,12 s sind bei 10 m/s gut ein Meter Fahrweg – feiner als jedes Auto lang ist (4,6 m), es kann also
## nichts übersprungen werden, und aus 603 Rastersuchen je Bild werden 8 je Sekunde und Wagen.
const RAM_TICK := 0.12
## Was das Rammen den Wagen selbst kostet: Schaden = Tempo mal diesem Wert. Bei 10 m/s sind das 12 von
## CAR_HEALTH 120, ein Wagen hält also rund zehn Laternen aus. Ohne diesen Posten wäre Rammen die
## billigste Zerstörungswaffe des Spiels – keine Munition, keine gezogene Waffe, keine Aufmerksamkeit.
const RAM_CAR_DAMAGE := 1.2
## Leichtes Zeug kostet den Wagen nichts: Müllsack, Kiste, Tonne und Absperrgitter fliegen weg, eine
## Laterne, ein Baum oder ein Trafo nicht.
const RAM_SOFT_KINDS := ["bag", "crate", "bin", "barrier"]
## Seitliche Rammreichweite höchstens bis zum Bordstein (von der Spurmitte aus). Die SW-Wagen haben echte Größe –
## Taxi 3,98 m, Transporter 3,50 m, fast so breit wie die 4,5-m-Spur. Ohne Deckel erwischten sie im Vorbeifahren jede
## Laterne und jeden Poller am Bordstein und zerlegten sich nach etwa zehn Treffern selbst. Rasterwert; je Wagen
## _ram_side (freie Karten: halbe Fahrbahn minus Spurversatz der eigenen Spur).
const RAM_SIDE_MAX := ROAD_HALF_WIDTH - Config.LANE_OFFSET
## Parkplatzbuchten: seit die SW-Wagen gleichmäßig größer sind (vehicle_builder.CAR_SCALE, Limousine 2,66 m breit) passte
## keine Pkw-Art mehr in die alten 2,12 m (45°-Raster mit 3 m entlang der Gasse). block_builder._build_parking legt darum
## DOPPELBUCHTEN an (6 m entlang der Gasse = 4,24 m quer, Eintrag "car_pos"); dort nur Wagen bis zu dieser Breite
## (random_type: Taxi 3,98 m wird zur Limousine, Bulli 3,50 und LKW 3,41 m passen).
const BAY_MAX_WIDTH := 3.6
## Am Bordstein (spawn_parked) ebenso: kein Taxi (3,98 m) – es ragte 0,58 m in die Fahrspur. Derselbe eine Wurf
## (random_type(max)), Bulli und LKW bleiben wie bisher (scale_plan §4.2).
const CURB_MAX_WIDTH := 3.6
## WÜRFELNEUTRAL VERWERFEN: _spawn_parked_car zieht aus dem Stadtzufall randf (Typ, random_type), randi (Modell, build →
## BuildContext.pick), randf_range (Tempo), randf (Phase), randf_range (Schieflage). Doppelbuchten und Parkreihen-Korrektur
## verwerfen Plätze, ohne dass sich die Zufallsfolge der Stadt ändert: Für jeden verworfenen Platz zieht _burn_parked_draws
## GENAU diese Aufrufe (nicht bloß gleich viele: randf kostet in Godot 4.7 zwei PCG-Schritte, randi einen – gemessen 9
## Schritte je Wagen). _check_parked_draws vergleicht das am ersten echten Wagen und warnt, falls build() einmal anders würfelt.
## Parkreihe am Bordstein: Ein Wagen, der seinen Nachbarn (echte halbe Längen + PARK_GAP/2) überdeckt, rückt höchstens so weit
## am Bordstein entlang; sonst bleibt sein Platz leer (würfelneutral, _burn_parked_draws).
const PARK_SHIFT_MAX := 2.0
## WRACKS MIT MASSEN (scale_plan §4.6): Beim Wracken bekommt der Knoten die Meta wreck_half = Vector2(halbe Breite,
## halbe Länge) – destroy_car/seize hier, alle anderen (Flugstreife) destruction._on_car_wrecked aus dem Grundriss.
## Die Wrack-Prüfungen dieser Datei rechneten früher mit einem Punkt; ihre Fenster sind auf ein Wrack bis WRECK_REF_HALF
## ausgelegt. Was ein Wrack (in seiner echten Drehung) darüber hinaus ragt, verbreitert die Fenster (wreck_excess).
const WRECK_HALF_META := "wreck_half"
const WRECK_REF_HALF := Vector2(1.1, 2.3)   # die alte Streife (2,22 × 4,60 m)
const GRID_CELL := 10.0           # Raster für die Figuren-Suche vor dem Auto (deckt LOOK_AHEAD_WALKERS ab)
const COARSE_TICK := 1.0          # ruhende Autos fahren in groben Schritten weiter (unsichtbar, ohne Regeln)
var _coarse_phase := 0.0          # Versatz des nächsten einschlafenden Wagens (siehe _set_asleep)
## GELÄNDE (terrain.gd): So schnell folgen Nicken und Rollen dem Hang (1/s). Der Gradient der bilinearen Karte
## springt an jeder 6-m-Zellkante; ohne Glätten zuckte der Wagen dort sichtbar. 8/s sind bei 10 m/s rund ein
## Meter Nachlauf – kürzer als der Wagen.
const TERRAIN_TILT_RATE := 8.0
## ... so steil legt sich ein Wagen höchstens (Anstieg je Meter, 0,48 = 26°): Rampen zu den Hausplatten neben der
## Spur sind am Hang steiler – dort steht er dann auf der hohen Seite (_curb_pose)
const TERRAIN_SLOPE_MAX := 0.48
## ... und so schnell (m/s) folgt ein Wagen neben der Spur einer Stufe zwischen Fahrbahn und Hausplatte – abwärts
## gemächlich, aufwärts schneller: Lieber kurz über einer Kante schweben als in eine Rampe tauchen
const CURB_STEP_RATE := 2.5
const CURB_STEP_RATE_UP := 6.0
## Stünde ein abgestellter Wagen mit einer Ecke weiter als das über dem Boden (Rampe zur Hausplatte steiler als
## TERRAIN_SLOPE_MAX), bleibt der Platz leer: beim Einsetzen (die Würfel sind dann schon gezogen) und bei der Suche
## nach einem Bordsteinplatz (_curb_slot_free)
const PARK_FLOAT_MAX := 0.4

enum Blocker { NONE, CAR, WALKER, JUNCTION }

const CAR_HEALTH := 120.0
const RESPAWN_DELAY := 20.0
## WEGGESTOSSENE WAGEN (Repulsor Rifle, shove_car): Verzögerung der Rutschbahn und wie lange der Wagen danach liegen bleibt
const SHOVE_FRICTION := 5.0        # m/s² – 14 m/s ergeben rund 20 m Rutschweg
const SHOVE_STRANDED := 25.0       # so lange steht ein weggestoßener Wagen danach als Hindernis, dann fährt ein neuer los
const SHOVE_STOP_SPEED := 0.6
var _shoved: Array[Dictionary] = []   # {"car", "vel" (Vector3), "spin" (rad/s), "stranded" (s, > 0: schon liegen geblieben)}
## Ein weggestoßener Wagen prallt auf einen anderen (combat/shove_collisions.gd hängt sich hier ein): Callable(car, other,
## speed, dir). Ohne Empfänger bleibt es beim alten Verhalten – er bleibt vor dem anderen Wagen stehen.
var shove_hit: Callable

signal car_destroyed(position: Vector3)
signal car_damaged(car)            # Schaden genommen, fährt aber noch (Rauch/Feuer: destruction.gd)
signal car_wrecked(node: Node3D)   # zerstört: der Knoten gehört jetzt dem Empfänger (Wrack)
signal person_run_over(car, walker)  # Auto hat eine Figur erfasst (Aufmerksamkeit, wenn ein Agent fährt)
## Ein belegter Wagen wird gleich vom Schwarzen Loch geholt (seize): Wer die Insassen verwaltet (vehicle_control),
## wirft sie JETZT hinaus – synchron, seize prüft gleich danach, ob der Wagen leer ist.
signal car_seizing(node: Node3D)
## POLIZEI-BESATZUNG (police_crews.gd, anderes Paket): Der Wagen verlässt GLEICH den Verkehr für immer – am Anfang von
## destroy_car (nach der Absturz-Weiche), VOR Insassen-Tod, car_wrecked und Explosion; ebenso in seize (Schwarzes Loch,
## Repulsor). Wer eine Besatzung an Bord führt, tötet sie hier (kill_inside), solange der Knoten noch steht.
signal car_destroying(car)


class Car:
	var node: Node3D
	var type_name := ""                 # Schlüssel in VehicleBuilder.TYPES
	var points := PackedVector3Array()  # aktuelle Strecke: [Start, Kurveneinfahrt, Kurvenpunkte ...]
	var index := 1                      # nächster anzufahrender Punkt
	var cell := Vector2i.ZERO           # Kreuzung, an der die aktuelle Strecke endet
	var direction := Vector3.ZERO       # Fahrtrichtung nach dieser Kreuzung
	var heading := Vector3.FORWARD
	var speed := 0.0
	var max_speed := 8.0
	var half_length := 2.0
	var half_width := 1.0
	var phase := 0.0
	var has_lock := false               # Kreuzung car.cell ist reserviert
	var car_wait := 0.0                 # wie lange schon ein Auto im Weg ist
	var ram_timer := 0.0                # Takt der Objekt-Rammprüfung (RAM_TICK), zählt nur beim Fahren
	var escape_time := 0.0              # > 0: andere Autos werden ignoriert (Kreisblockade lösen)
	var lightbar: Array[Node3D] = []
	var duty := 0.0                     # Sekunden, die das Blaulicht noch läuft (Einsatz)
	var beacon: OmniLight3D
	var beacon_colors: Array = []
	var tail_light: OmniLight3D
	var health := CAR_HEALTH
	## Zeitlupe: `slow` ist das PRODUKT aus slow_base (Stasisfeld, Rasierdraht – sie schreiben `slow = x`) und time_warp (Zeitblase
	## des Chromotap, time_bubbles.gd, seit 2026-10-19). Wie walker.slow: an EINER Stelle verrechnet, gelesen wird nur slow.
	var slow_base := 1.0
	var time_warp := 1.0:
		set(value):
			time_warp = value
			slow = slow_base   # über den Setter unten: Produkt neu
	var slow := 1.0:
		set(value):
			slow_base = value
			slow = value * time_warp
	var turning := false               # der geplante Abschnitt endet in einer Kurve (dann früher bremsen)
	var bank := 0.0                     # angezeigte Kurvenneigung inkl. Wiegen (Ausgabe von _hover, × lift); Dach zur Kurveninnenseite, + = Dach links
	var disabled_time := 0.0            # > 0: durch EMP lahmgelegt
	var halt_time := 0.0                # > 0: hält an (Polizeiauto im Schusswechsel, npc_combat.gd)
	var asleep := false                 # ruht weit weg von Kamera und Agenten (activity_manager.gd)
	var wake_until_ms := 0
	var coarse := 0.0                   # Zeit seit dem letzten groben Schritt (ruhend)
	# --- Spielerwagen (vehicle_control.gd) ---
	var occupants: Array = []           # Agenten im Wagen (unsichtbar, Position = Wagenposition)
	var driver = null                   # Agent am Steuer (erster Insasse), sonst null
	var route: Array[Vector2i] = []     # noch anzufahrende Kreuzungen; route[0] ist das Ende der nächsten Strecke
	var routing := false                # fährt ein Ziel an (Route + Haltepunkt) statt zufällig durch die Stadt
	var stop_target := Vector3.ZERO     # angeklicktes Ziel; der Haltepunkt wird daraus auf der letzten Geraden bestimmt
	var stop_at := Vector3.INF          # Haltepunkt auf der aktuellen Punktliste (INF = kein Halt geplant)
	var stop_index := 0                 # Punkt, VOR dem der Haltepunkt liegt (für die Reststrecke)
	var arrived := false                # steht am Haltepunkt (fragt dann keine Kreuzung mehr an)
	var parked := false                 # steht am Straßenrand: kein Fahren, kein Schweben, Licht aus
	var lift := 1.0                     # 0 = steht auf der Straße, 1 = volle Schwebehöhe
	var hover_parts: Array[Node3D] = [] # Schwebefelder und Unterbodenlicht (beim Parken aus)
	var headlight: Node3D               # Scheinwerfer (beim Parken aus)
	var base_max_speed := 0.0           # ursprüngliches Tempo, wird beim Aussteigen zurückgesetzt
	# --- Panik, Wenden, Parken, Flugwagen (Schnittstellen-Vertrag) ---
	var flyer := false                  # Flugwagen (sky_cars.gd); Knoten hängt trotzdem unter "Traffic"
	var sky = null                      # Flugzustand, gehört sky_cars.gd – traffic fasst ihn nie an
	var panic_time := 0.0               # > 0: Fahrer in Panik (NPC) – Figuren kein Hindernis, _run_over aktiv
	var panic_from := Vector3.ZERO      # wo es geknallt hat (Fluchtrichtung beim nächsten _plan_leg)
	var rush_time := 0.0                # > 0: Agent am Steuer im Gefecht – Figuren kein Hindernis, _run_over aktiv
	var stuck := false                  # vor ihm steht dauerhaft etwas (stehende Figur, Wrack, lane_block, stuck-Wagen)
	var stuck_time := 0.0
	var turning_back := false           # wendet gerade auf der Geraden (Hindernis für ALLE Autos ringsum)
	var crashing := false               # Flugwagen stürzt ab – weitere Treffer/Zerstörung ignorieren
	var lane_block := false             # steht/sinkt in einer Fahrspur (Flugwagen-Straßenlandung): Hindernis
	var lamps: Array = []               # Front-/Heck-Leuchtstreifen (MeshInstance3D) aus VehicleBuilder (Warnblinker)
	var at_curb := false                # steht am Bordstein (eingeparkt nach Ankunft), noch nicht "parked"
	# --- Polizei mit Besatzung (police_crews.gd, Nutzer 2026-10-21; die Besatzung ist NICHT occupants/driver) ---
	var crew_stop := false              # Einsatzfahrt mit Besatzung: am Ziel an den Bordstein (_wants_curb), leave_curb löscht es
	var block_src: Node3D = null        # nur Stellvertreter aus add_lane_block: die echte Karosserie (gelandete Flugstreife)
	# --- intern ---
	var leg_dir := Vector3.ZERO         # Richtung der laufenden Geraden (auf car.cell zu)
	var curve_from := 1                 # Index des Kurveneinfahrtspunkts; davor liegt die Gerade (2 nach dem Ausparken)
	var uturn := false                  # die geplante Kurve an car.cell ist eine Wende
	var arc_from := 0                   # Wendebogen: Punkte curve_from + arc_from .. + arc_to (langsamer)
	var arc_to := 0
	var hazard_on := false              # Warnblinker gerade an (material_override gesetzt)
	var bar_state := -1                 # Blaulicht zuletzt geschrieben: 0 aus, 1 Lampe A, 2 Lampe B
	var figure_watch: Node3D = null     # diese Figur (stehend oder laufend) hält den Wagen auf ...
	var figure_time := 0.0              # ... schon so lange (FIGURE_PATIENCE)
	var creep_watch: Node3D = null      # diese stehende Figur hält den Wagen in der Kurve fest ...
	var creep_time := 0.0               # ... schon so lange
	var creep_walker: Node3D = null     # an dieser Figur wird vorbeigekrochen (bis zur nächsten Geraden)
	var tb_center := Vector3.ZERO       # Wenden auf der Geraden: Kreismitte (Straßenmitte hinter dem Wagen)
	var tb_dir := Vector3.ZERO          # ... alte Fahrtrichtung
	var tb_right := Vector3.ZERO
	var tb_angle := 0.0                 # ... 0 bis PI
	var tb_pivot := TURN_BACK_PIVOT     # ... Drehpunkt so weit hinter der Wagenmitte (lange Kästen: 0)
	var tb_radius := Config.LANE_OFFSET # ... Radius = halber Abstand zur Gegenspur (Raster LANE_OFFSET, freie Karte je Spur)
	# --- Salto-Wende (loop_turn.gd): Lage kommt aus LoopTurn statt aus _hover/_place ---
	var looping := false                # im Manöver (NICHT is_airborne: das ist nur für Flugwagen)
	var lp: LoopTurn.Plan = null        # Bahn des laufenden Manövers
	var lp_t := 0.0                     # Manöverzeit (läuft mit slow: im Stasisfeld in Zeitlupe)
	var lp_phase := LoopPhase.FLIGHT
	var lp_reason := LoopReason.NONE
	var lp_committed := false           # Landeplatz im Scheitel nachgeprüft
	var lp_reckless := false            # Panik/Gefecht: Figuren am Landeplatz zählen nicht (dann _run_over beim Aufsetzen)
	var lp_keep_route := false          # Route nach der Landung behalten (sonst _route_back wie nach der Bodenwende)
	var lp_hold_t := 0.0                # so lange schon über dem besetzten Landeplatz
	var lp_check := 0.0                 # Takt der Landeplatzprüfung im HOLD
	var lp_slide_t := -1.0              # HOLD: Rücken zu einem freien Platz (0..1, -1 = steht)
	var lp_slide_from := 0.0
	var lp_slide_to := 0.0
	var lp_slide_at := 0.0              # ... zuletzt versucht (HOLD-Zeit)
	var lp_nose := 0.0                  # HOLD: Nase hoch gegenüber der Endlage (ohne Wiegen) – Start des Absetzens
	var lp_settle_t := 0.0              # Absetzen: Zeit seit Beginn
	var lp_settle_from := 0.0           # ... Nase zu Beginn (lp_nose)
	var lp_settle_shift := 0.0          # ... plan.shift zu Beginn (er schiebt dabei an)
	var lp_prev := Vector3.ZERO         # Mitte im letzten Bild (Tempo fürs HUD, den Ton und die Aussteiger)
	var lp_fx_down := false             # Aufsetzring schon gezeigt
	var lp_fog := -1.0                  # Nebelenergie des Scheinwerfers vor dem Dämpfen in der Luft (-1 = nicht gedämpft)
	var lp_soft := 0.0                  # nach dem Aufsetzen: so lange noch sanft auf den Vordermann zurollen (_loop_soft_cap)
	var lp_bounce := 0.0                # nach dem Aufsetzen: so lange federt das Kissen weich nach (LOOP_BOUNCE_*)
	var lp_trail: MeshInstance3D = null # Lichtspur des laufenden Manövers (LOOP_TRAIL), null = keine
	var air := 0.0                      # Höhe der Mitte über der Schwebelage (Ton, Kamera; 0 am Boden)
	var air_shadow := 0.0               # Anteil des Luftschattens (contact_shadows): 1 in der Wende, klingt nach dem Aufsetzen ab
	var half_height := 0.5              # halbe Karosseriehöhe (VehicleBuilder "height", _hover_setup)
	var loop_wish := LoopReason.NONE    # auf dieser Geraden in der Luft wenden (Zufall, geplantes Wenden, Spieler) ...
	var loop_at := 0.0                  # ... sobald die Mitte so weit hinter der letzten Kreuzungsmitte ist
	var loop_retry := 0.0               # Takt der Versuche (Wunsch/Panik 0,5 s, festgefahren 1 s)
	var loop_cool := 0.0                # nach einer Wende so lange keine neue
	var lock_stuck := false             # Kreuzung vor ihm dauerhaft versperrt (_lock_problem 1/4; hält sie ein anderer: 3)
	var gliding := false                # gleitet gerade seitwärts an den Bordstein
	var glide_from := Vector3.ZERO
	var glide_to := Vector3.ZERO
	var glide_t := 0.0
	var glide_time := CURB_GLIDE_TIME
	var curb_tried := false             # am Ziel schon nach einem Bordsteinplatz gesucht
	var park_on_arrive := false         # Autopilot nach dem Aussteigen: am nächsten freien Platz abstellen
	var curb_slot := Vector3.INF        # angepeilter Bordsteinplatz (Autopilot)
	var stop_asap := false              # stop_soon: nach einem Wendemanöver sofort halten statt neu planen
	# --- Gelände (terrain.gd): Die ganze Spurlogik rechnet FLACH (Punkte, Kreuzungen, pos: y = 0). Höhe, Nicken und
	# Rollen kommen erst beim Schreiben des Knotens dazu (_place). Ohne Gelände: Höhe 0, Nicken und Rollen 0.
	var body := RID()                   # Kasten für die Figuren (Config.LAYER_VEHICLE, _sync_bodies); leer = keiner
	var body_xf := Transform3D()        # ... zuletzt geschriebene Lage
	var yaw := 0.0                      # Gierwinkel des Knotens – wird nie vom Knoten zurückgelesen
	var pitch := 0.0                    # Nicken aus dem Hang (Nase hoch = positiv), gedämpft
	var roll := 0.0                     # Rollen aus dem Quergefälle (OHNE die Kurvenneigung bank), gedämpft
	var ground_y := 0.0                 # Boden unter der Wagenmitte: Fahrbahn, neben der Spur Gehweg/Rampe (_curb_base)
	var ground_off := 0.0               # ... davon der Versatz gegen die Fahrbahn (neben der Spur), weich nachgezogen
	var park_pos := Vector3.INF         # zuletzt von _park_idle geschriebene Lage (steht er noch da, schreibt er nichts)
	# --- Schweben (_hover): Federn und Ausgaben, nur fürs Bild. Die Spurlogik liest nichts davon, und pitch, roll und
	# yaw oben bleiben Hang bzw. Fahrtrichtung – vis_pitch und vis_yaw setzt erst _place obendrauf.
	var lean := 1.0                     # Neigungsfaktor des Typs (VehicleBuilder.TYPES "lean", fehlt er: 1)
	var roll_cap := 0.4                 # größte Neigung, bei der die tiefe Kante LEAN_CLEAR Luft behält
	var underglow: OmniLight3D = null   # Unterbodenlicht (aus hover_parts), Flugwagen: null
	var glow_base := 1.6                # Helligkeit aus VehicleBuilder
	var glow := 1.6                     # zuletzt geschrieben (_hover_glow schreibt nur sichtbare Änderungen)
	var hv_rate := 1.0                  # Takt des Wiegens je Wagen (aus phase, ohne Würfel)
	var hv_clock := 0.0                 # eigene Uhr des Wiegens (läuft mit slow, im Stasisfeld langsamer)
	var hv_speed := 0.0                 # Tempo im letzten Bild (Längsbeschleunigung)
	var hv_roll := 0.0                  # Feder Rollen in rad (+ = Dach links) ...
	var hv_roll_v := 0.0                # ... und ihre Geschwindigkeit in rad/s (ebenso die anderen _v)
	var hv_pitch := 0.0                 # Feder Nicken in rad (+ = Nase hoch)
	var hv_pitch_v := 0.0
	var hv_heave := 0.0                 # Feder Heben in m (gegen _ride_height)
	var hv_heave_v := 0.0
	var hv_yaw := 0.0                   # Feder Gier in rad (Drift, Ausgleich des Gierfilters)
	var hv_yaw_v := 0.0
	var hv_ground := 0.0                # Boden im letzten Bild (Gelände-Stoß)
	var hv_gv := 0.0                    # ... und wie schnell er stieg (m/s)
	var vis_pitch := 0.0                # Nicken der Karosserie zusätzlich zu pitch (Hang)
	var vis_yaw := 0.0                  # Gier der Karosserie zusätzlich zu yaw (Drift, Wiegen)
	var ride_off := 0.0                 # zuletzt geschriebene Höhe über dem Boden minus HOVER_HEIGHT (contact_shadows)
	# --- FREIE KARTE (graph_traffic.gd, Spurgraph statt Kreuzungsraster). Im Raster bleiben alle Felder auf ihren
	# Startwerten und werden nie gelesen – außer cum, und das ist dort immer leer (dann rechnen _path_length und
	# _distance_to_stop wie bisher mit der Punktschleife).
	var lane := -1                      # Spur der laufenden Geraden (RoadGraph)
	var next_lane := -1                 # Spur, auf der die Kurvenkette endet (Anfang der nächsten Geraden)
	var conn := -1                      # erster Verbinder der Kurvenkette (andere Ausfahrt probieren)
	var lane_s0 := 0.0                  # Spur-s am Punkt 0 der Punktliste
	var merge_end := -1                 # Index des Einfädelpunkts nach dem Ausparken (0/-1 = keiner)
	var cum := PackedFloat32Array()     # Weglänge ab Punkt 0 bis zu jedem Punkt (leer = Punktschleife)
	var lock_free := false              # Kurvenkette nur über Übergänge/Ringnaht: keine Sperre, keine Haltelinie
	var curve_vmax := INF               # Höchsttempo in der Kurvenkette (engster Bogen)
	## Multiplayer Stufe 0 (2026-11-17): Netz-ID (net_ids.gd). Aufbau: KIND_CAR (setup), KIND_PARKED (spawn_parked),
	## KIND_BAY (spawn_parked_at), KIND_SERVICE (spawn_service im Aufbau), KIND_SKY (sky_cars); sonst Spiel-ID. Das Wrack
	## behält sie (Meta "net_id" am Wrackknoten). Vergeben wird beim AUFRUFER (graph_traffic überschreibt _spawn_car).
	var net_id := 0
	## Multiplayer Stufe 2 (2026-11-18): PUPPE beim Mitspieler (puppet_pose/puppet_step) – beim Host und im Einzelspieler unbenutzt.
	var net_pose_ms := 0                # Ortszeit (ms) des letzten puppet_pose (statt eines Wörterbuchs int-ID -> ms)
	var net_flags := -1                 # zuletzt angewandte Zustandsbits NET_CF_* (-1 = noch keine)
	var net_pos := Vector3.INF          # zuletzt geschriebene Lage und Drehung: geschrieben wird nur bei Änderung
	var net_euler := Vector3.ZERO
	var net_ghost_ms := 0               # abgestellt, veraltet und im eigenen Ausschnitt seit (ms); 0 = nicht
	var net_awake := false              # steht in awake (Puppenliste, puppet_step)
	var net_gone := false               # remove_puppet_car lief: Knoten Wrack oder freigegeben

var cars: Array[Car] = []
## Wache Autos (activity_manager.gd) – darüber laufen Kampf, Polizei und Mauszeiger. Ohne Verwaltung alle.
var awake: Array = []
var parking_spots: Array = []   # Buchten der Parkplätze in der Stadt (aus dem Stadtbau)
## props.gd (wird nach dem Stadtaufbau nachgereicht, darf fehlen): die zerstörbaren Objekte der Stadt.
## Gebraucht für die Autoramme (_ram_props). traffic kennt weder destruction noch props von sich aus –
## combat.gd hält als einziges beide Handles und reicht es im ersten Bild danach durch.
var props
var wrecks: Array[Node3D] = []  # ausgebrannte Autos auf der Fahrbahn: blockieren wie stehende Autos
## Flugleitstand (sky_cars.gd, main.gd setzt ihn). traffic ruft davon NUR step, crash und on_flyer_destroyed.
var sky = null

var _lines: Array[float] = []
var _junction_owner := {}  # Vector2i -> Car
var _crowd: CrowdSpawner
var _squad: Squad
## Multiplayer Stufe 0 (2026-11-17): so viele Dienstwagen hat spawn_service im AUFBAU schon gesetzt (Müllabfuhr) – laufender
## Index der Aufbau-ID KIND_SERVICE. Später (Polizei-Bulli, Ersatz-Müllwagen) gibt es Spiel-IDs.
var _service_built := 0
var _rng := RandomNumberGenerator.new()
var _stop_gap := 0.0       # Abstand der Haltelinie vor dem Kreuzungsrand (Zebrastreifen + halbe Autolänge)
var _sfx: Node  # SoundEffects (derzeit ungenutzt: Autos hupen nicht mehr)
var _builder: VehicleBuilder
var _edges: Array = []  # alle befahrbaren Abschnitte [Kreuzung, Richtung] (für Neuzugänge)
var _blocked := {}      # Vector2i -> true: Kreuzungen, die es nicht gibt (Mitte eines Wahrzeichen-Superblocks)
var _grid := {}         # Vector2i -> Array: wache Figuren je Rasterzelle, jeden Frame neu (für _blocker/_run_over)
var _near: Array = []   # Wiederverwendeter Puffer für _nearby_walkers
## Fahrende Autos (wach, nicht abgestellt, kein Flugwagen) – EINMAL je Bild gebaut, dazu ein grobes Raster.
## Vorher lief _blocker für jedes Auto über ALLE wachen Autos (quadratisch); jetzt nur über die 3 x 3 Zellen.
var _moving: Array = []
var _car_grid := {}     # Vector2i -> Array[Car]
var _near_cars: Array = []  # Wiederverwendeter Puffer für _cars_near
var _flyers: Array[Car] = []      # alle Flugwagen (spawn_flyer) – klein, darf je Bild durchlaufen werden
var _lane_blocks: Array[Car] = [] # Flugwagen, die in einer Fahrspur stehen/sinken (wie ein Wrack)
## Fremde Spursperren (add_lane_block: gelandete Flugstreife, police_drones.gd): Stellvertreter-Car mit eigenem Markerknoten
## unter Traffic (node.position = Weltlage der Karosserie, je Bild in _build_moving nachgezogen). _build_moving nimmt sie in
## _lane_blocks auf – die Leser dort (Wenden, Salto-Landung, Bordstein, Vordermann, Kreuzung) bleiben unverändert.
var _extra_blocks: Array[Car] = []
## Besatzungen (police_crews.gd, Knoten "PoliceCrews" neben Traffic – anderes Paket, nur über Namen und call). Fehlt er,
## wird höchstens einmal je Sekunde neu gesucht (CREWS_LOOKUP_MS), sonst kostete jede Abfrage eine Knotensuche.
const CREWS_NODE := "PoliceCrews"
const CREWS_LOOKUP_MS := 1000
var _crews_node: Node = null
var _crews_look_ms := -100000
# Ergebnis von _blocker: nächstes Hindernis
var _block_dist := INF
var _block_walker: Node3D
var _block_stuck := false
var _bump_room := INF     # so weit darf der Wagen höchstens noch fahren, bis er CAR_BUMP_GAP vor dem Vordermann steht
var _lock_problem := 0    # _try_lock: 0 frei, 1 stehende Figur in der Kurve, 2 Ausfahrt voll, 3 reserviert,
                          # 4 dauerhaft versperrt (Wrack/Flugwagen in Kurve oder Ausfahrt, festsitzender Wagen)
var _hazard_mat: Material         # Bernstein-Warnblinker (geteilt, wird NIE verändert)
var _lamp_along: Array[float] = []  # Laternen entlang jeder Geraden, Meter ab Kreuzungsmitte (city_builder)
var _curb_cars: Array = []        # Abgestellte in der Nähe einer Platzsuche (je Suche einmal gesammelt)
var _pose_gap := 0.0              # Ergebnis von _curb_pose: so weit steht die höchste Ecke über dem Boden
var _slot_box := BoxShape3D.new()
var _slot_query := PhysicsShapeQueryParameters3D.new()
## Salto-Wende: Polizeidrohnen (police_drones.gd, main.gd reicht sie nach – darf fehlen): Sie fliegen 5,8 m über
## den Spuren und haben keine Physik, die Kopffreiheitsprüfung sähe sie nicht.
var drones = null
## Letzter Ablehnungsgrund einer Wende in der Luft (Tests, Konsole) und Zähler je Grund
var last_loop_refusal := ""
var loop_stats := {}
var park_row_stats := {}            # spawn_parked: "shifted"/"dropped" (Parkreihe nach echter Wagenlänge, für Tests)
var _parked_draws_checked := false  # _check_parked_draws: einmal je Stadtbau
var _loopers: Array[Car] = []       # Wagen gerade im Manöver (klein: höchstens LOOP_MAX_ACTIVE + Spieler)
var _loop_evals := 0                # Prüfungen in diesem Bild (LOOP_EVALS_PER_FRAME)
var _loop_radius := {}              # "Typ|Decke|Stand" -> Radius (LoopTurn.fit_radius, einmal je Schlüssel)
var _loop_box := BoxShape3D.new()   # eigene Abfrage, nicht _slot_box (die Platzsuche ändert deren Größe)
var _loop_query := PhysicsShapeQueryParameters3D.new()
var _loop_sfx_at := 0               # letzter Einzelton (ms) – höchstens alle 0,3 s einer
var _loop_chance := -1.0            # LOOP_CHANCE oder SW2_LOOP_CHANCE (einmal gelesen)
var _trail_mat: ShaderMaterial = null   # eine Lichtspur-Materialinstanz für alle (Farbe und Kopf als Instanz-Uniforms)
## FREIE KARTE: Flächenabfrage statt der Rasterformel in _on_road und _curb_base. (x, z, what) -> Variant, what =
## SURFACE_ROAD (bool: Fahrbahn, Kreuzung, Zebrastreifen) oder SURFACE_CURB_BASE (float: Boden neben der Spur).
## Nur graph_traffic.gd setzt ihn (und leert ihn in _exit_tree, main._exit_tree noch einmal): Ein statisches Callable,
## das das Programmende überlebt, hat schon einmal einen Absturz beim Beenden verursacht. Leer = Rasterstadt wie immer.
static var surface_hook := Callable()
const SURFACE_ROAD := 0
const SURFACE_CURB_BASE := 1
## WAGEN-KÄSTEN (Config.LAYER_VEHICLE, _sync_bodies – Nutzer 2026-11-11: „warum kann man durch autos laufen?“). Ein kinematischer
## Kasten je wachem Bodenwagen und je Wrack, nur über PhysicsServer3D (kein Knoten unter der Karosserie: die Haus- und
## Strukturen-Suchen nehmen jeden StaticBody3D als eigenes Gebäude). Er reicht BODY_DROP unter die Unterseite der Karosserie bis in
## den Boden: So ist die Seite eine glatte Wand ab dem Gehweg – mit einer Unterkante in Schwebehöhe stieße die untere Kapselrundung
## der Figur an die Kante, und die schräge Normale zählte als Boden, auf den sie hinaufrutschen könnte.
const BODY_DROP := 0.7
const WRECK_BODY_HALF_HEIGHT := 0.6   # Wracks haben kein Typmaß mehr: halbe Höhe des Kastens über der Unterseite
var _bodied: Array[Car] = []          # Wagen mit Kasten (car.body gültig)
var _wreck_bodies := {}               # Instanz-ID des Wrackknotens -> [RID, zuletzt geschriebene Lage, Bild zuletzt gesehen]
var _body_shapes := {}                # halbe Kanten (Vector3, auf cm) -> Box-Form (RID), geteilt von allen gleich großen


func _init() -> void:
	name = "Traffic"
	# Saat des Stadtlebens statt randomize(): gleiche Karte + gleiche Saat = derselbe Verkehr (life_seed.gd)
	_rng.seed = LifeSeed.mix("traffic")


## removed_junctions: Weltpositionen von Kreuzungen, die entfallen (districts.gd) – dort fährt nichts hin oder durch.
func setup(ctx: BuildContext, crowd: CrowdSpawner, squad: Squad, count: int, sound_effects: Node = null,
		removed_junctions: Array = []) -> void:
	_crowd = crowd
	_squad = squad
	_sfx = sound_effects
	_lines = StreetBuilder.street_lines()
	for pos: Vector3 in removed_junctions:
		for i in _lines.size():
			for j in _lines.size():
				if absf(_lines[i] - pos.x) < 0.5 and absf(_lines[j] - pos.z) < 0.5:
					_blocked[Vector2i(i, j)] = true
	# Straßen-Editor (street_layout.gd): Kreuzungen, von denen kein Abschnitt mehr abgeht, gibt es nicht. Die
	# Indizes von _lines und StreetLayout sind dieselben (Linie i bei (i - half + 0,5) · BLOCK_SPACING).
	for i in _lines.size():
		for j in _lines.size():
			if StreetLayout.junction_closed(Vector2i(i, j)):
				_blocked[Vector2i(i, j)] = true
	_stop_gap = Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH + 0.5
	_builder = VehicleBuilder.new(ctx)
	# Warnblinker: EIN geteiltes Leuchtmaterial aus der Bibliothek, gesetzt nur als material_override
	_hazard_mat = ctx.materials.emissive(HAZARD_COLOR, HAZARD_ENERGY)
	# Laternen stehen an jedem Blockrand im festen Raster (city_builder._build_block): Blockmitte liegt in der
	# Mitte jeder Geraden, die Laternen bei t = -corner + 2·corner·(i + 0,5)/steps davon. Ab Kreuzungsmitte
	# gemessen sind das (66 m Raster) 18,2 und 47,8 m – auf beiden Straßenseiten gleich.
	var corner := Config.SIDEWALK_SIZE / 2.0 - 0.4
	var steps := maxi(1, int(round(Config.SIDEWALK_SIZE / Config.STREET_LIGHT_SPACING)))
	for i in steps:
		var t := -corner + 2.0 * corner * (float(i) + 0.5) / float(steps)
		_lamp_along.append(Config.BLOCK_SPACING / 2.0 + t)
	_slot_query.shape = _slot_box
	# Dazu der lose Straßenmüll (props.gd): Er liegt seit 2026-09-27 auf eigener Ebene und wandert – verschoben,
	# weggeschleudert, auf die Fahrbahn gerollt. Ohne das Bit parkten Wagen quer über einer Kiste.
	_slot_query.collision_mask = Config.LAYER_BUILDINGS | Config.LAYER_LOOSE
	# Kopffreiheit der Wende: nur Gebäude, Brücken, Decks, Pfeiler (loser Müll liegt unter 1,5 m und zählt nicht)
	_loop_query.shape = _loop_box
	_loop_query.collision_mask = Config.LAYER_BUILDINGS

	# Alle befahrbaren Straßenabschnitte (Kreuzung + Richtung zur Nachbarkreuzung)
	var edges: Array = []
	for i in _lines.size():
		for j in _lines.size():
			for dir: Vector3 in DIRECTIONS:
				if _has_neighbor(Vector2i(i, j), dir):
					edges.append([Vector2i(i, j), dir])
	_edges = edges.duplicate()

	for k in mini(count, edges.size()):
		var edge: Array = edges.pop_at(ctx.rng.randi() % edges.size())
		NetIds.assign(_spawn_car(edge, ctx.rng, k), NetIds.build_id(NetIds.KIND_CAR, k))   # Multiplayer Stufe 0 (2026-11-17)


## Ein Dienstfahrzeug eines BESTIMMTEN Typs in den fließenden Verkehr setzen (Müllabfuhr). Der normale
## Verkehr würfelt seine Typen nach Gewicht; ein Müllwagen darf dem Zufall aber nicht überlassen bleiben.
func spawn_service(type_name: String) -> Car:
	if _edges.is_empty() or not VehicleBuilder.TYPES.has(type_name):
		return null
	# Nie auf eine Figur setzen: Abschnitte mit jemandem in der Einsetzfläche werden übersprungen
	var edge: Array = _edges[_rng.randi() % _edges.size()]
	for attempt in 12:
		if not _spawn_area_busy(edge):
			break
		edge = _edges[_rng.randi() % _edges.size()]
	var car := _spawn_car(edge, _rng, cars.size(), type_name)
	# Multiplayer Stufe 0 (2026-11-17): im Aufbau (main._world_ready noch false) KIND_SERVICE + laufender Index, sonst Spiel-ID
	if car != null and _in_build():
		NetIds.assign(car, NetIds.build_id(NetIds.KIND_SERVICE, _service_built))
		_service_built += 1
	else:
		NetIds.assign(car)
	return car


## Multiplayer Stufe 0 (2026-11-17): Läuft noch der Stadtaufbau? main setzt _world_ready am Ende von _build_world. Ohne main
## (Testszene) gilt: nicht im Aufbau (Spiel-IDs).
func _in_build() -> bool:
	var host := get_parent()
	if host == null:
		return false
	var built: Variant = host.get("_world_ready")
	return built != null and not bool(built)


## MISSIONSFAHRZEUG (Editor „POLICE VEHICLE“, mission_runner – Paket P5): einen Wagen GENAU dieses Typs an pos setzen.
## parked = true: er steht dort abgestellt, längs der nächsten Straße (ohne Bordstein-Versatz – der Autor hat den Platz gewählt).
## parked = false: er fädelt von dort in den Verkehr ein (_unpark wie beim Ausparken). Eigener Würfel aus Saat, Typ und Lage:
## Der Verkehrszufall (_rng) bleibt unberührt; VehicleBuilder.build zieht wie bei spawn_service EINE Zahl (Modellwahl).
## null bei unbekanntem Typ, Flugwagen-Typ oder zu steilem Platz (Gelände).
func spawn_type_at(type_name: String, pos: Vector3, parked: bool) -> Car:
	if not VehicleBuilder.TYPES.has(type_name) or bool(VehicleBuilder.TYPES[type_name].get("flyer", false)):
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([LifeSeed.mix("traffic_spawn_at"), type_name, roundi(pos.x * 10.0), roundi(pos.z * 10.0)])
	var dir := _street_dir_at(pos)
	var spot := Vector3(pos.x, 0.0, pos.z)
	var car := _spawn_parked_car(spot, dir, rng, cars.size() + 500000, INF, Vector3.ZERO, type_name)
	if car == null:
		return null
	NetIds.assign(car)   # Multiplayer Stufe 0 (2026-11-17): Missionsfahrzeug = Spiel-ID
	# wie spawn_parked_at: Startpunkt, falls er losfährt (cell_near kennt das Raster, siehe _unpark)
	car.cell = cell_near(spot)
	car.direction = dir if _has_neighbor(car.cell, dir) else (Vector3.RIGHT if _has_neighbor(car.cell, Vector3.RIGHT) else Vector3.BACK)
	if not parked:
		set_parked(car, false)
	return car


## Fahrtrichtung auf der nächsten Straße bei pos (Raster, Rechtsverkehr): Nord-Süd-Straße östlich der Mitte nach Norden (-Z),
## westlich nach Süden; Ost-West-Straße südlich der Mitte nach Osten (+X), nördlich nach Westen. Ohne Raster (freie Karte) -Z –
## dort sucht _unpark die Spur selbst.
func _street_dir_at(pos: Vector3) -> Vector3:
	if _lines.is_empty():
		return Vector3.FORWARD
	var best_x := INF
	var line_x := 0.0
	var best_z := INF
	var line_z := 0.0
	for l: float in _lines:
		if absf(pos.x - l) < best_x:
			best_x = absf(pos.x - l)
			line_x = l
		if absf(pos.z - l) < best_z:
			best_z = absf(pos.z - l)
			line_z = l
	if best_x <= best_z:
		return Vector3.FORWARD if pos.x >= line_x else Vector3.BACK
	return Vector3.RIGHT if pos.z >= line_z else Vector3.LEFT


# ==============================================================================
#  POLIZEI MIT BESATZUNG (Schnittstelle zu police_crews.gd und police_drones.gd, Nutzer 2026-10-21)
# ==============================================================================

## Dienstwagen der Polizei mit Besatzung: Streifenwagen und Polizei-Bulli ("van", SW-Modell #09, 8 Sitze, nur am Boden).
## Die EINE Stelle für diese Typprüfung (npc_combat, vehicle_control, target_info, street_crime fragen hier).
static func is_police_type(t) -> bool:
	var s := String(t)
	return s == "police" or s == "van"


## Knoten „PoliceCrews“ (police_crews.gd) neben Traffic, solange es ihn gibt und er läuft – sonst null (Paket fehlt, SW2_CREWS=0,
## Mission ohne Polizei: main schaltet ihn ab). Fehlt er, wird höchstens einmal je CREWS_LOOKUP_MS neu gesucht.
func police_crews() -> Node:
	if _crews_node != null:
		if is_instance_valid(_crews_node) and _crews_node.is_inside_tree() and not _crews_node.is_queued_for_deletion() \
				and _crews_node.process_mode != Node.PROCESS_MODE_DISABLED:
			return _crews_node
		_crews_node = null
	var now := Time.get_ticks_msec()
	if now - _crews_look_ms < CREWS_LOOKUP_MS:
		return null
	_crews_look_ms = now
	var host := get_parent()
	if host == null:
		return null
	var found := host.get_node_or_null(CREWS_NODE)
	if found != null and found.process_mode != Node.PROCESS_MODE_DISABLED:
		_crews_node = found
	return _crews_node


## Beamte IM Wagen (police_crews.crew_inside) – 0 für jeden anderen Typ und ohne PoliceCrews. Die Besatzung ist bewusst NICHT
## occupants/driver: Die heißen überall „Agentenwagen“ (gestohlen, wach halten, vehicle_control).
func crew_inside(car) -> int:
	return _crew_count(car, "crew_inside")


## Ausgestiegene Beamte dieses Wagens (police_crews.crew_out), sonst 0.
func crew_out(car) -> int:
	return _crew_count(car, "crew_out")


## Lebende Besatzung insgesamt, drinnen und draußen (police_crews.crew_total), sonst 0.
func crew_total(car) -> int:
	return _crew_count(car, "crew_total")


func _crew_count(car, method: String) -> int:
	if car == null or not (car is Car) or not is_police_type((car as Car).type_name):
		return 0
	var crews := police_crews()
	if crews == null or not crews.has_method(method):
		return 0
	return int(crews.call(method, car))


## Fremde Spursperre (P2: gelandete Flugstreife, police_landing): steht für den Verkehr wie ein Wrack bzw. ein auf der Straße
## gelandeter Flugwagen – Vordermann, Wenden davor, keine Kreuzungseinfahrt dahinter, kein Salto darauf, kein Einparken knapp
## dahinter, und sky_cars landet nicht darauf (extra_lane_blocks). node ist die Karosserie (Mitte), die halben Maße liest
## sky_cars. Liefert den Stellvertreter (Car mit lane_block = true) für remove_lane_block. Dieselbe Karosserie zweimal = dieselbe
## Sperre. Verschwindet die Karosserie (abgestürzt, freigegeben), räumt _build_moving die Sperre selbst ab.
func add_lane_block(node: Node3D, half_length: float, half_width: float) -> Object:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	for handle: Car in _extra_blocks:
		if handle.block_src == node:
			handle.half_length = half_length
			handle.half_width = half_width
			return handle
	var block := Car.new()
	block.type_name = "lane_block"
	block.lane_block = true
	block.parked = true
	block.block_src = node
	block.half_length = half_length
	block.half_width = half_width
	var marker := Node3D.new()
	marker.name = "LaneBlock_%d" % node.get_instance_id()
	add_child(marker)
	block.node = marker
	_sync_block(block)
	_extra_blocks.append(block)
	_lane_blocks.append(block)   # sofort wirksam, nicht erst ab dem nächsten _build_moving
	return block


## Sperre aus add_lane_block aufheben (Abheben). Unbekannte oder doppelte Aufrufe sind harmlos.
func remove_lane_block(handle) -> void:
	if handle == null or not (handle is Car):
		return
	var block: Car = handle
	_extra_blocks.erase(block)
	_lane_blocks.erase(block)
	if block.node != null and is_instance_valid(block.node):
		block.node.queue_free()
	block.block_src = null


## Die laufenden fremden Spursperren (für sky_cars._vehicle_in): Stellvertreter mit block_src, half_length, half_width.
func extra_lane_blocks() -> Array:
	return _extra_blocks


## Marker auf die Karosserie ziehen (flach gelesen: alle Leser rechnen mit x/z) und die Blickrichtung mitnehmen.
func _sync_block(block: Car) -> void:
	var at := to_local(block.block_src.global_position)   # die Leser vergleichen mit node.position der Wagen (unter Traffic)
	if block.node.position != at:
		block.node.position = at
	var fwd := -block.block_src.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.0001:
		block.heading = fwd.normalized()
		block.leg_dir = block.heading
		# Den Marker mitdrehen: Fliehende (walker._run_car_add) lesen den Grundriss aus der Basis des Markers – ungedreht lag
		# er auf einer Ost-West-Straße quer (Breite längs X), Läufer rannten in Nase und Heck (Review 2026-10-21)
		var yaw := atan2(-block.heading.x, -block.heading.z)
		block.yaw = yaw
		if absf(angle_difference(block.node.rotation.y, yaw)) > 0.001:
			block.node.rotation = Vector3(0.0, yaw, 0.0)


## Vom Bordstein zurück in den Verkehr (police_crews/police_response: Besatzung wieder an Bord, Einsatz vorbei). Hebt crew_stop
## auf, rollt vom Bordstein auf die Spur (_leave_curb über clear_route) und fährt als gewöhnlicher Verkehr weiter. Ein
## abgestellter Wagen hebt dabei ab und fädelt ein.
func leave_curb(car) -> void:
	if car == null or not (car is Car) or not cars.has(car):
		return
	var c: Car = car
	c.crew_stop = false
	if c.flyer:
		return
	if c.parked:
		set_parked(c, false)
	c.halt_time = 0.0
	clear_route(c)
	wake_car(c, 6.0)


## Ein Auto auf dem Abschnitt edge einsetzen (vorderer Teil des geraden Stücks).
## wanted_type leer = zufälliger Typ nach Gewicht (der normale Stadtverkehr).
func _spawn_car(edge: Array, rng: RandomNumberGenerator, k: int, wanted_type := "") -> Car:
	var car := Car.new()
	var type_name: String = wanted_type if wanted_type != "" else _builder.random_type()
	var visual := _builder.build(type_name)
	var spec: Dictionary = VehicleBuilder.TYPES[type_name]
	car.node = visual["node"]
	car.type_name = type_name
	car.node.name = "%s_%d" % [car.node.name, k]  # Geschwister-Namen müssen eindeutig sein
	car.half_length = float(spec["length"]) / 2.0
	car.half_width = float(spec["width"]) / 2.0
	car.lightbar.assign(visual["lightbar"])
	car.beacon = visual["beacon"]
	car.beacon_colors = visual["beacon_colors"]
	car.tail_light = visual["tail_light"]
	car.hover_parts.assign(visual["hover"])
	car.headlight = visual["headlight"]
	car.lamps = visual.get("lamps", [])
	car.max_speed = rng.randf_range(7.0, 10.0)
	if type_name == "garbage":
		car.max_speed *= 0.72   # ein voll beladener Kasten fährt keine Rennen
	car.phase = rng.randf() * TAU
	_hover_setup(car, spec)   # Typfaktor, Neigungsgrenze, Unterbodenlicht (half_width und hover_parts stehen schon)
	car.cell = edge[0]
	car.direction = edge[1]
	add_child(car.node)

	_plan_leg(car)
	# Irgendwo auf dem vorderen Teil des geraden Stücks starten (vor der Haltelinie)
	var start := car.points[0].lerp(car.points[1], rng.randf_range(0.05, 0.4))
	car.heading = (car.points[1] - car.points[0]).normalized()
	car.yaw = atan2(-car.heading.x, -car.heading.z)
	_place(car, start, HOVER_HEIGHT, 0.0, 1.0)   # delta 1: Hangneigung sofort, nicht erst eingeschwungen
	car.speed = car.max_speed
	_hover_reset(car)   # Federn ruhig, mit vollem Tempo und dem Boden aus _place (kein Anfahr-Nicken beim Einsetzen)
	cars.append(car)
	awake.append(car)
	return car


## Kampfschaden an einem Auto; bei 0 Lebenspunkten explodiert es.
func damage_car(car: Car, amount: float) -> void:
	if car.crashing or not cars.has(car):
		return  # ein abstürzender Flugwagen ist schon verloren: weitere Treffer zählen nicht
	wake_car(car, 8.0)
	car.health -= amount
	if car.health <= 0.0:
		destroy_car(car)
	else:
		car_damaged.emit(car)
		# Der Treffer schüttelt das Luftkissen: sackt ein, Nase taucht, kippt zur Seite. Die Seite ohne Würfel aus
		# phase und Restleben (wechselt von Treffer zu Treffer), die Stärke aus dem Schaden (ab 60 voller Stoß).
		var kk := minf(amount, 60.0) / 60.0
		var side := 1.0 if fposmod(car.phase * 7.3 + car.health, 2.0) < 1.0 else -1.0
		hover_kick(car, -0.5 * kk, -0.3 * kk, side * 0.9 * kk)


## Auto zerstören (Explosion, Wrack). Ein FLIEGENDER Flugwagen fällt erst herunter (sky.crash); beim Aufschlag
## ruft sky_cars diese Funktion mit force = true, dann erst explodiert er. Bis dahin bleibt er in cars.
func destroy_car(car: Car, force := false) -> void:
	if not cars.has(car):
		return
	if is_airborne(car) and not force and sky != null:
		if not car.crashing:
			car.crashing = true
			sky.crash(car)
		return
	# Besatzung an Bord (police_crews.gd): stirbt JETZT, solange Knoten und Lage noch stehen – vor dem Auswurf der Agenten
	# (car_wrecked) und vor der Explosion (car_destroyed), siehe die Reihenfolge unten
	car_destroying.emit(car)
	if car.looping:
		# Mitten in der Wende zerstört: aufrecht stellen, BEVOR das Wrack übergeben wird – destruction.gd dreht die
		# Euler-Rotation plus Drall weiter, ein Wagen kopfüber landete sonst auf dem Dach, das Feuer darunter. Die
		# Explosion verdeckt den Sprung; Höhe und Fall übernimmt destruction (Fallzeit wächst mit der Höhe).
		_end_loop(car)
		car.node.basis = Basis(Vector3.UP, atan2(-car.heading.x, -car.heading.z))
	_release_lock(car)
	_hazard_off(car)
	_drop_body(car)   # das Wrack bekommt über wrecks seinen eigenen Kasten
	cars.erase(car)
	awake.erase(car)
	_flyers.erase(car)
	var pos := car.node.global_position
	# ABSTURZ (crashing: in der Luft zerstört, jetzt aufgeschlagen): Niemand überlebt. Die Liste VOR car_wrecked
	# merken – vehicle_control wirft die Insassen dort aus (sie liegen dann an der Absturzstelle) und leert occupants.
	var victims: Array = car.occupants.duplicate() if car.crashing else []
	var failure := car.node.get_node_or_null("EngineFailure")
	if failure != null:
		failure.queue_free()   # der sterbende Antrieb hat ausgeblitzt, das Wrack blitzt nicht weiter
	# Maße fürs Wrack (Spurprüfungen hier, walker, sky_cars, Flugstreife): VOR car_wrecked, alle Empfänger sehen sie
	car.node.set_meta(WRECK_HALF_META, Vector2(car.half_width, car.half_length))
	if car.net_id != 0:
		car.node.set_meta(&"net_id", car.net_id)   # Multiplayer Stufe 0 (2026-11-17): das Wrack behält die Wagen-ID
	if car_wrecked.get_connections().is_empty():
		car.node.queue_free()
	else:
		car_wrecked.emit(car.node)
	# VOR car_destroyed: Dort explodiert das Wrack (combat._on_car_destroyed). Die Druckwelle warf die eben
	# ausgeworfenen Insassen sonst erst lebend um (mit "in 2,5 s wieder aufstehen"), und die Toten standen danach auf.
	_kill_crash_victims(victims, pos)
	car_destroyed.emit(pos)
	if car.flyer:
		# Flugwagen kommen auf eine freie Landebucht zurück, nicht in den Straßenverkehr
		if sky != null:
			sky.on_flyer_destroyed(car)
		return
	# Später fährt anderswo ein neues Auto los
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	_respawn_car()


## SCHWARZES LOCH (Graviton Gun, combat/black_holes.gd): den Wagen aus dem Verkehr nehmen, OHNE ihn zu zerstören.
## Er fällt aus allen Listen wie ein zerstörter (alle Halter fragen cars.has), der Knoten bleibt stehen und gehört
## dem Aufrufer, der ihn um das Loch kreisen lässt – später wreck_seized. Nicht für fliegende und abstürzende
## Wagen: false. BELEGTE Wagen (Wunsch 2026-09-25: "alles"): car_seizing wirft die Insassen erst hinaus; bleibt der
## Wagen trotzdem belegt (niemand hört zu), bleibt er im Verkehr. Ruhende werden geweckt.
func seize(car: Car) -> bool:
	if not cars.has(car) or car.flyer or car.crashing or not is_instance_valid(car.node):
		return false
	if not car.occupants.is_empty() or car.driver != null:
		car_seizing.emit(car.node)
		if not car.occupants.is_empty() or car.driver != null:
			return false
	if car.asleep:
		set_car_asleep(car, false)
	# Für eine Polizei-Besatzung ist der Wagen damit weg (police_crews.gd: Wer drin sitzt, stirbt im Loch; wer draußen ist,
	# wird Waise) – dasselbe Signal wie bei der Zerstörung. Weggestoßen wird ein besetzter Streifenwagen gar nicht (shove_car).
	car_destroying.emit(car)
	if car.looping:
		_end_loop(car)   # das Loch übernimmt den Knoten, wo er gerade in der Luft hängt
	car.node.set_meta(WRECK_HALF_META, Vector2(car.half_width, car.half_length))   # für wreck_seized (siehe destroy_car)
	_release_lock(car)
	_hazard_off(car)
	_drop_body(car)   # kreist jetzt um das Loch – ohne Kasten, wie alles, was das Loch mitreißt
	cars.erase(car)
	awake.erase(car)
	_flyers.erase(car)
	car.speed = 0.0
	return true


## Einen mit seize genommenen Wagen als Wrack abgeben, wo er gerade liegt: brennt, blockiert und explodiert wie bei
## destroy_car (erst car_wrecked, dann car_destroyed), und anderswo fährt später ein neuer los.
func wreck_seized(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	var pos := node.global_position
	if car_wrecked.get_connections().is_empty():
		node.queue_free()
	else:
		car_wrecked.emit(node)
	car_destroyed.emit(pos)
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	_respawn_car()


## Nach einem Absturz: Wer im Wagen saß, stirbt – auch wer die Explosion überstanden hätte (Panzerung, Schild).
## Die Insassen sind schon ausgeworfen und stehen neben dem Wrack; sie fallen vom Wrack weg tot um und bleiben liegen
## (walker._stand_up lässt Tote nicht aufstehen, auch wenn schon ein Aufstehen geplant war).
static func _kill_crash_victims(victims: Array, at: Vector3) -> void:
	for agent in victims:
		if not is_instance_valid(agent) or agent.is_dead:
			continue
		var push: Vector3 = agent.global_position - at
		push.y = 0.0
		push = push.normalized() if push.length() > 0.01 else Vector3.FORWARD
		if agent.is_down:
			# liegt schon (umgeworfen): nicht noch einmal umwerfen, nur nicht mehr aufstehen lassen
			agent.health = 0.0
			agent.is_dead = true
			agent.selected = false
		else:
			if agent.has_method("set_last_hit"):
				agent.set_last_hit(80.0, agent.global_position + Vector3.UP, "blast")
			agent.apply_damage(agent.health + 1000.0, push, true)


## WAGEN WEGSTOSSEN (Repulsor Rifle, combat._shove_car; Wunsch 2026-10-04: „personen und autos wegdrücken“): Der Wagen verlässt den
## Verkehr (seize), rutscht mit speed m/s in dir – langsamer werdend, leicht drehend, vor Gebäuden und anderen Wagen bleibt er stehen –
## und liegt dann SHOVE_STRANDED Sekunden als Hindernis da (unbeschädigt, keine Explosion). Danach verschwindet er, und ein neuer
## Wagen fährt los (_respawn_car): Seine Fahrspur ist nach dem Wegrutschen weg, er könnte nicht wieder einfädeln. Mit Insassen oder
## als Flugwagen nicht (false). true, wenn er sich jetzt bewegt.
func shove_car(car: Car, dir: Vector3, speed: float) -> bool:
	if not cars.has(car) or car.flyer or car.crashing or car.looping or not is_instance_valid(car.node):
		return false
	if not car.occupants.is_empty() or car.driver != null:
		return false
	if crew_inside(car) > 0:
		return false   # Polizei mit Besatzung an Bord: wie ein belegter Wagen (er verschwände sonst samt Beamten nach 25 s)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001 or not seize(car):
		return false
	_shoved.append({"car": car, "vel": flat.normalized() * speed, "spin": randf_range(-0.9, 0.9), "stranded": 0.0})
	return true


## Rutscht dieser Wagen gerade (weggestoßen, noch nicht liegen geblieben)? {"vel": Vector3} – sonst {}. Für den Aufprall
## auf Figuren (combat/shove_collisions.gd).
func shove_motion(car: Car) -> Dictionary:
	for entry: Dictionary in _shoved:
		if entry["car"] == car:
			if float(entry["stranded"]) > 0.0:
				return {}
			return {"vel": entry["vel"]}
	return {}


## Aufprall: nur der Anteil keep (0..1) des Tempos bleibt. Unter SHOVE_STOP_SPEED bleibt er in _update_shoved liegen.
func shove_cut(car: Car, keep: float) -> void:
	for entry: Dictionary in _shoved:
		if entry["car"] == car:
			entry["vel"] = (entry["vel"] as Vector3) * clampf(keep, 0.0, 1.0)


## Einmal je Bild: weggestoßene Wagen rutschen lassen, liegen gebliebene nach SHOVE_STRANDED Sekunden abräumen.
func _update_shoved(delta: float) -> void:
	for entry: Dictionary in _shoved.duplicate():
		var car: Car = entry["car"]
		if not is_instance_valid(car.node):
			_shoved.erase(entry)
			continue
		if float(entry["stranded"]) > 0.0:
			entry["stranded"] = float(entry["stranded"]) - delta
			if float(entry["stranded"]) <= 0.0:
				_shoved.erase(entry)
				car.node.queue_free()
				_respawn_car()
			continue
		var vel: Vector3 = entry["vel"]
		var speed := vel.length()
		var pos := car.node.global_position
		# Hindernis voraus? Gebäude (Strahl in Wagenhöhe) oder ein anderer Wagen: dort bleibt er stehen
		var ahead := vel.normalized() * (car.half_length + 0.4 + speed * delta)
		var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.7, pos + Vector3.UP * 0.7 + ahead, Config.LAYER_BUILDINGS)
		var blocked := not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
		var rammed: Car = null
		if not blocked:
			for other in cars:
				if other != car and is_instance_valid(other.node) and other.node.global_position.distance_to(pos + ahead) < other.half_length + 1.0:
					blocked = true
					rammed = other
					break
		# Auf einen anderen Wagen geprallt: Der steckt den Stoß ein (Schaden, Schub weiter – shove_collisions.gd); danach
		# bleibt dieser hier liegen wie vor einem Gebäude
		if rammed != null and shove_hit.is_valid() and speed >= SHOVE_STOP_SPEED:
			shove_hit.call(car, rammed, speed, vel.normalized())
		if blocked or speed < SHOVE_STOP_SPEED:
			entry["stranded"] = SHOVE_STRANDED
			continue
		car.node.global_position = pos + vel * delta
		car.node.rotate_y(float(entry["spin"]) * (speed / maxf(speed + 4.0, 1.0)) * delta)
		entry["vel"] = vel.normalized() * maxf(speed - SHOVE_FRICTION * delta, 0.0)


## Das EINE Prädikat für alle Aufrufer: Flugwagen, der gerade nicht auf dem Boden steht.
func is_airborne(car) -> bool:
	return car != null and car.flyer and not car.parked


## Bodenwagen mitten in der Salto-Wende (in der Luft, kopfüber möglich). Bewusst NICHT is_airborne: Das führt
## destroy_car in sky.crash und vehicle_control in sky.pivot_height – beides gibt es nur für Flugwagen.
func is_looping(car) -> bool:
	return car != null and car is Car and (car as Car).looping


## Punkt, dem die Kamera folgt: Während der Wende gleitet er EINMAL ruhig vom Start zur Landestelle, statt die
## Schleife (gut 4 m vor, 6,5 m zurück, 3 m zur Seite) mitzuschwingen. Sonst die Wagenposition.
func follow_point(car) -> Vector3:
	var c: Car = car
	if c == null or not is_instance_valid(c.node):
		return Vector3.ZERO
	if c.looping and c.lp != null:
		var land := LoopTurn.land_point(c.lp)
		var k := LoopTurn.s5(c.lp_t / maxf(c.lp.total, 0.01))
		var p := c.lp.p0.lerp(land, k)
		return Vector3(p.x, c.node.global_position.y, p.z)
	return c.node.global_position


## Einen fertig gebauten Flugwagen (VehicleBuilder-Ergebnis, sky_cars.gd) als Car einsetzen. Er steht
## abgestellt da (set_parked), genau auf der übergebenen Höhe – die setzt sky_cars, nicht _park_idle.
func spawn_flyer(visual: Dictionary, type_name: String, pos: Vector3, yaw: float) -> Car:
	var car := Car.new()
	var spec: Dictionary = VehicleBuilder.TYPES.get(type_name, {})
	car.node = visual["node"]
	car.type_name = type_name
	car.node.name = "Flyer_%s_%d" % [type_name, cars.size()]
	car.half_length = float(spec.get("length", 4.4)) / 2.0
	car.half_width = float(spec.get("width", 2.0)) / 2.0
	car.lightbar.assign(visual.get("lightbar", []))
	car.beacon = visual.get("beacon")
	car.beacon_colors = visual.get("beacon_colors", [])
	car.tail_light = visual.get("tail_light")
	car.hover_parts.assign(visual.get("hover", []))
	car.headlight = visual.get("headlight")
	car.lamps = visual.get("lamps", [])
	car.flyer = true
	car.max_speed = Config.SKY_CRUISE_SPEED
	car.phase = fposmod(pos.x * 0.37 + pos.z * 0.71, TAU)  # Streuung ohne Würfel
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var flat := Vector3(pos.x, 0.0, pos.z)
	car.heading = forward
	car.direction = forward
	car.leg_dir = forward
	car.points = PackedVector3Array([flat, flat + forward * 0.1])
	car.index = 1
	car.cell = cell_near(pos)
	car.lift = 0.0
	car.yaw = yaw   # nur zur Vollständigkeit: Lage und Drehung eines Flugwagens schreibt sky_cars, nie _place
	car.ground_y = pos.y
	add_child(car.node)
	car.node.position = pos
	car.node.rotation.y = yaw
	cars.append(car)
	_flyers.append(car)
	set_parked(car, true)
	return car


## Auto ruhen lassen (unsichtbar, keine Verkehrsregeln) oder aufwecken. Ruhen geht nicht, solange das Auto eine
## Kreuzung reserviert hat oder darauf zufährt – sonst bliebe die Reservierung hängen. Liefert, ob es geklappt hat.
func set_car_asleep(car: Car, value: bool) -> bool:
	if car.asleep == value:
		return true
	if value:
		# Belegte Autos ruhen nie: sonst verschwände der Trupp mitsamt Wagen, sobald die Kamera wegschwenkt.
		# Ebenso nie mitten in einem Manöver (Wenden, Einparken, Autopilot) und nie in der Luft.
		if car.index > car.curve_from or car.has_lock or car.halt_time > 0.0 or not car.occupants.is_empty() \
				or is_airborne(car) or car.turning_back or car.gliding or car.park_on_arrive or car.looping:
			return false
		car.asleep = true
		car.car_wait = 0.0
		car.stuck = false
		car.stuck_time = 0.0
		car.escape_time = 0.0
		# LEISTUNG (Stufe 1, 2026-10-26): versetzt starten (Goldener Schnitt je eingeschlafenem Wagen) – schlafen viele Wagen im
		# selben Bild ein (Kameraschwenk, activity_manager), rückten sie sonst ab da JEDE Sekunde alle im selben Bild weiter.
		# Negativ = später, nie ein Sprung nach vorn; kein Würfel (die Zufallsfolge des Verkehrs bleibt unberührt).
		_coarse_phase = fposmod(_coarse_phase + 0.618034, 1.0)
		car.coarse = -_coarse_phase * COARSE_TICK
		_hazard_off(car)
		car.node.visible = false  # nimmt auch Scheinwerfer und Rücklichter aus dem Rendern
		return true
	car.asleep = false
	car.node.visible = true
	return true


## Für seconds wach halten (und sofort aufwecken, falls ruhend).
func wake_car(car: Car, seconds: float) -> void:
	car.wake_until_ms = maxi(car.wake_until_ms, Time.get_ticks_msec() + int(seconds * 1000.0))
	if car.asleep:
		set_car_asleep(car, false)


## Blaulicht anschalten: Der Einsatz läuft noch seconds Sekunden weiter (wiederholtes Aufrufen hält es an).
func set_duty(car: Car, seconds: float) -> void:
	car.duty = maxf(car.duty, seconds)


## Auto kurz anhalten lassen (z. B. Polizei schießt aus dem Fenster). Nur auf dem geraden Stück vor der
## Kreuzung – nie mitten auf einer reservierten Kreuzung, sonst staut sich alles. false, wenn es nicht geht.
func halt(car: Car, seconds: float) -> bool:
	if car.index > car.curve_from or car.has_lock or car.turning_back or car.looping or is_airborne(car):
		return false
	car.halt_time = maxf(car.halt_time, seconds)
	return true


# ==============================================================================
#  FAHRER-PANIK
# ==============================================================================

## Alarm in der Nähe (Schüsse, Explosion, Einsturz): Wache, fahrende NPC-Wagen im Umkreis geraten in Panik –
## sie fahren schneller, weichen niemandem mehr aus und fliehen an der nächsten Kreuzung von pos weg. Sitzt
## ein Agent am Steuer, gibt es statt Panik rush_time (Figuren halten ihn nicht auf, Route und Tempo bleiben).
func scare(pos: Vector3, radius: float) -> void:
	var r2 := radius * radius
	for entry in awake:
		var car: Car = entry
		if not _can_panic(car):
			continue
		var p := car.node.position
		if Vector2(p.x - pos.x, p.z - pos.z).length_squared() <= r2:
			_scare(car, pos)


## Genau dieser Wagen wurde beschossen (from = Schütze oder Einschlag).
func scare_car(car, from: Vector3) -> void:
	if car == null or not (car is Car):
		return
	var target: Car = car
	if _can_panic(target) and cars.has(target):
		_scare(target, from)


## Polizei reagiert über npc_combat, Abgestellte und Flugwagen fahren nicht, und wer gerade für einen Einsteiger
## hält (halt_time), darf nicht davonrasen. Ein leerer Autopilot-Wagen (nach dem Aussteigen) hat keinen Fahrer.
## Ein gestohlener Streifenwagen mit Agent am Steuer ist keine Polizei mehr: Er bekommt rush_time wie jeder Wagen.
## Der Polizei-Bulli ("van") gehört seit 2026-10-21 dazu (is_police_type): Er flieht nie vor einer Schießerei.
func _can_panic(car: Car) -> bool:
	return (not is_police_type(car.type_name) or car.driver != null) and not car.flyer and not car.parked \
			and not car.asleep and car.halt_time <= 0.0 and not car.park_on_arrive and is_instance_valid(car.node)


func _scare(car: Car, from: Vector3) -> void:
	if car.driver != null:
		car.rush_time = Config.CAR_RUSH_TIME
		return
	car.panic_time = maxf(car.panic_time, Config.CAR_PANIC_TIME)
	car.panic_from = from
	wake_car(car, Config.CAR_PANIC_TIME + 2.0)


## Warnblinker: In Panik wechseln die Leuchtstreifen im Takt auf Bernstein. Geschrieben wird NUR beim Wechsel.
func _update_hazard(car: Car, t: float) -> void:
	var want := car.panic_time > 0.0 and fmod(t * HAZARD_HZ + car.phase / TAU, 1.0) < 0.5
	if want != car.hazard_on:
		_set_hazard(car, want)


func _hazard_off(car: Car) -> void:
	if car.hazard_on:
		_set_hazard(car, false)


func _set_hazard(car: Car, value: bool) -> void:
	car.hazard_on = value
	var mat: Material = _hazard_mat if value else null
	for lamp in car.lamps:
		if is_instance_valid(lamp) and lamp is GeometryInstance3D:
			(lamp as GeometryInstance3D).material_override = mat


## AUFSCHLIESSEN (street_crime.gd, Halter kehren zurück – Nutzer 2026-10-19: „so könnte ich eine trigger explossive hinter einem
## auto verstecken, sobald ein npc einsteigt könnte ich den dann in die luft jagen“): Ein abgestellter Wagen blinkt UNLOCK_BLINKS
## mal mit den Warnblinkern, wenn sein Halter vor der Tür steht. Ein Tween am Wagenknoten – stirbt mit ihm (Wrack, Abschleppen).
## Abgestellte schreiben ihre Lampen nie selbst (_park_idle); fährt er inzwischen los, nimmt _update_hazard ein „an“ im nächsten
## Bild zurück, und am Ende ist der Blinker in jedem Fall aus.
func blink_unlock(car: Car) -> void:
	if car == null or not cars.has(car) or not car.parked or car.lamps.is_empty() or not is_instance_valid(car.node):
		return
	var tween := car.node.create_tween()
	for i in UNLOCK_BLINKS:
		tween.tween_callback(_unlock_lamp.bind(car, true))
		tween.tween_interval(UNLOCK_ON)
		tween.tween_callback(_unlock_lamp.bind(car, false))
		tween.tween_interval(UNLOCK_OFF)


func _unlock_lamp(car: Car, on: bool) -> void:
	if not cars.has(car):
		return
	if on and car.parked and car.panic_time <= 0.0:
		_set_hazard(car, true)
	elif not on and car.panic_time <= 0.0:
		_hazard_off(car)


# ==============================================================================
#  SPIELERWAGEN (vehicle_control.gd)
# ==============================================================================

## Sitzplätze eines Autos: Taxi, Transporter, Streife ... nehmen den ganzen Trupp mit, kleine Wagen nur zwei.
## Steht in VehicleBuilder.TYPES ("seats"); ohne Eintrag gilt die alte Längenregel.
static func seats_of(car: Car) -> int:
	var spec: Dictionary = VehicleBuilder.TYPES.get(car.type_name, {})
	if spec.has("seats"):
		return int(spec["seats"])
	return 4 if float(spec.get("length", 4.0)) >= Config.VEHICLE_SEATS_LONG_FROM else 2


## Kreuzung, die pos am nächsten liegt (Raster _lines). Gesperrte Kreuzungen (Wahrzeichen) werden übersprungen.
func cell_near(pos: Vector3) -> Vector2i:
	var best := Vector2i.ZERO
	var best_distance := INF
	for i in _lines.size():
		for j in _lines.size():
			var cell := Vector2i(i, j)
			if _blocked.has(cell):
				continue
			var d := Vector2(_lines[i] - pos.x, _lines[j] - pos.z).length_squared()
			if d < best_distance:
				best_distance = d
				best = cell
	return best


## Weltposition einer Kreuzung (Mitte).
func junction_position(cell: Vector2i) -> Vector3:
	return _junction(cell)


## Gibt es von cell aus eine Straße in Richtung dir? (Öffentlich für den Streckenplaner road_router.gd.)
func has_neighbor(cell: Vector2i, dir: Vector3) -> bool:
	return _has_neighbor(cell, dir)


func grid_size() -> int:
	return _lines.size()


## Darf an dieser Kreuzung gewendet werden? Nicht unter dem Skywalk: street_builder.build_skywalk stellt auf
## JEDE Kreuzung der Nord-Süd-Straße x = BLOCK_SPACING/2 einen Pfeiler in die Mitte – der Wendebogen
## (Radius LANE_OFFSET um die Kreuzungsmitte) führe hindurch. road_router.gd fragt dasselbe.
func allows_uturn(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= _lines.size() or cell.y >= _lines.size() or _blocked.has(cell):
		return false
	return absf(_lines[cell.x] - Config.BLOCK_SPACING / 2.0) > 0.5


static func _uturn_ok_at(junction: Vector3) -> bool:
	return absf(junction.x - Config.BLOCK_SPACING / 2.0) > 0.5


## Startzustand für RoadRouter.find: [Startzelle, Anfahrtrichtung]. Solange der Wagen noch auf der Geraden
## vor car.cell fährt und keine Reservierung hat, ist die Kurve dort noch ersetzbar (set_route baut sie neu) –
## die Suche beginnt dann schon an car.cell. Sonst hinter der feststehenden Kurve (wie bisher).
func route_start(car: Car) -> Array:
	if car.looping:
		# In der Luft: geplant wird ab dem Zustand NACH der Landung – die Gegenspur führt zur Kreuzung hinter ihm
		return [car.cell + _step(-car.leg_dir), -car.leg_dir]
	if car.parked or car.at_curb:
		prepare_drive(car)  # Absicherung: ohne Ausparken gäbe es keine Gerade, auf der die Suche beginnt
	if _curve_replaceable(car):
		return [car.cell, car.leg_dir]
	return [car.cell + _step(car.direction), car.direction]


func _curve_replaceable(car: Car) -> bool:
	return car.index <= car.curve_from and not car.has_lock and not car.flyer and not car.turning_back \
			and not car.gliding and not car.looping and car.leg_dir != Vector3.ZERO


## FAHRBEFEHL an einen Bodenwagen: Route zum Punkt target planen und übergeben. false = kein Weg (Route bleibt, wie sie
## war). EIN Einstieg für alle Aufrufer (vehicle_control, police_response, garbage_truck), damit die freie Karte
## (graph_traffic.gd) ihren Spurgraph einsetzen kann. Im Raster genau die bisherige Folge der Aufrufer:
##   after_curve = false (Spielerwagen): Start aus route_start – die Kurve vor ihm ist noch ersetzbar;
##   after_curve = true (Einsatzfahrten): Start hinter der feststehenden Kurve (car.cell + car.direction).
func drive_to(car: Car, target: Vector3, after_curve := false) -> bool:
	var goal := cell_near(target)
	var start: Vector2i
	var come_from: Vector3
	if after_curve:
		start = car.cell + _step(car.direction)
		come_from = car.direction
	else:
		var rs: Array = route_start(car)
		start = rs[0]
		come_from = rs[1]
	var route: Array[Vector2i] = RoadRouter.find(self, start, come_from, goal)
	if route.is_empty():
		return false
	set_route(car, route, target)
	return true


## Gibt es überhaupt Straßen für Bodenwagen? (Raster: immer; freie Karte: sobald eine Spur gezeichnet ist)
func has_roads() -> bool:
	return not _edges.is_empty()


## Vor jedem Fahrbefehl eines Bodenwagens: Abgestellte heben ab und fädeln ein, ein Wagen am Bordstein
## rollt zurück auf die Spur. Danach wartet er auf die Route (set_route) – kommt keine, bleibt er stehen.
func prepare_drive(car: Car) -> void:
	if car.flyer:
		return
	if car.parked:
		set_parked(car, false)
		car.routing = true
		car.arrived = true
		car.stop_at = Vector3.INF
		car.stop_index = 0
	elif car.at_curb or car.gliding:
		_leave_curb(car)


## Neue Fahrstrecke: route sind die noch anzufahrenden Kreuzungen (route[0] = Ende der nächsten Strecke),
## target der angeklickte Punkt. Der Wagen hält auf der letzten Geraden möglichst nah an target.
## Beginnt die Route mit car.cell (route_start: Kurve noch ersetzbar), wird die Kurve dort neu gebaut –
## ein Klick hinter den eigenen Wagen wendet so an der nächsten Kreuzung, statt um den Block zu fahren.
func set_route(car: Car, route: Array[Vector2i], target: Vector3) -> void:
	if car.at_curb or car.gliding:
		_leave_curb(car)
	car.route = route.duplicate()
	car.routing = true
	car.stop_target = target
	car.arrived = false
	car.halt_time = 0.0
	car.stop_at = Vector3.INF
	car.stop_index = 0
	car.curb_tried = false
	car.park_on_arrive = false
	car.curb_slot = Vector3.INF
	car.stop_asap = false
	wake_car(car, 6.0)
	if car.looping:
		# Mitten in der Wende: nichts umbauen. route_start hat schon ab der Landung geplant, _reverse_leg übernimmt
		# die Route dort (sonst baute ein Klick in der Luft die Kurve der alten Richtung neu).
		car.lp_keep_route = true
		return
	if car.loop_wish != LoopReason.NONE:
		car.loop_wish = LoopReason.NONE   # ein neuer Befehl entscheidet neu über das Wenden
	# Ziel hinter dem Wagen: gleich hier in der Luft wenden statt an der nächsten Kreuzung oder um den Block
	if _player_loop(car, target):
		return
	if not car.route.is_empty() and car.route[0] == car.cell and _curve_replaceable(car):
		car.route.pop_front()
		if not car.route.is_empty():
			var step := car.route[0] - car.cell
			_replace_curve(car, Vector3(step.x, 0.0, step.y))
	if car.route.is_empty():
		_set_stop_near(car)  # Ziel liegt schon auf der laufenden Strecke


## Die Kurve an car.cell durch eine in Richtung next_dir ersetzen (Gerade davor bleibt, auch ein Ausparkstück).
func _replace_curve(car: Car, next_dir: Vector3) -> void:
	var dir := car.leg_dir
	if not _has_neighbor(car.cell, next_dir) or (next_dir == -dir and not allows_uturn(car.cell)):
		return
	var points := PackedVector3Array()
	for i in car.curve_from:
		points.append(car.points[i])
	points.append_array(_build_curve(car, _junction(car.cell), dir, next_dir))
	car.points = points
	car.turning = next_dir != dir
	car.direction = next_dir
	# Wende an car.cell: lieber vorher auf der Geraden in der Luft (die Kurve bleibt der Rückfall)
	if next_dir == -dir and car.loop_wish == LoopReason.NONE and _loop_capable(car, dir, car.points[0]):
		car.loop_wish = LoopReason.PLANNED
		car.loop_at = LOOP_AT_MIN
	elif next_dir != -dir and car.loop_wish == LoopReason.PLANNED:
		car.loop_wish = LoopReason.NONE


## Anhalten fürs Ein- und Aussteigen. Geht nur auf dem geraden Stück – mitten in der Kurve über
## der Kreuzung steigt niemand ein. Anders als halt() stört eine schon reservierte Kreuzung hier NICHT:
## Der Wagen steht ja davor, und sobald er parkt, gibt _drive die Reservierung wieder frei. Ohne diese
## Ausnahme ließe sich ausgerechnet das Auto, das vorn an der Ampel wartet, nicht besteigen.
## Nie in der Luft und nie bei einem Fahrer in Panik – der hält für niemanden an.
## Ein ABGESTELLTER Wagen (auch ein gelandeter Flugwagen) rollt nirgends hin: ja, aber ohne halt_time. Die zählt
## nur _drive herunter, und für Abgestellte läuft das nie – der Wagen schliefe sonst nie mehr ein (set_car_asleep).
func halt_for_boarding(car: Car, seconds: float) -> bool:
	if car.parked:
		return true
	if car.index > car.curve_from or is_airborne(car) or car.panic_time > 0.0 or car.turning_back or car.looping:
		return false
	car.halt_time = maxf(car.halt_time, seconds)
	return true


## Stehen bleiben, bis ein Fahrbefehl kommt (Agent ist eingestiegen). Nur auf der Geraden aufrufen –
## halt() prüft das vorher, und ein stehender Wagen auf einer Kreuzung würde den Querverkehr verklemmen.
func park(car: Car) -> void:
	car.routing = true
	car.route.clear()
	car.stop_at = Vector3.INF
	car.stop_index = 0
	car.arrived = true
	car.park_on_arrive = false
	car.curb_slot = Vector3.INF
	car.stop_asap = false
	car.panic_time = 0.0
	_hazard_off(car)


## So bald wie möglich anhalten (Aussteigen): auf der Geraden mit normalem Bremsweg, in der Kurve erst
## dahinter – mitten auf der Kreuzung hält niemand an.
func stop_soon(car: Car) -> void:
	if car.flyer or car.at_curb or car.gliding:
		return  # Flugwagen landen über sky_cars; am Bordstein steht er schon
	car.routing = true
	car.route.clear()
	car.arrived = false
	car.stop_asap = true
	if car.looping:
		return   # in der Luft: _reverse_leg hält 2 m nach dem Aufsetzen an (stop_asap), dann wird ausgestiegen
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	car.stop_target = pos + car.heading * (car.speed * car.speed / (2.0 * BRAKING) + 1.0)
	_set_stop_near(car)


## Der Wagen ist wieder ganz normaler Verkehr (Fahrt abgebrochen). Nach dem Aussteigen gilt abandon().
func clear_route(car: Car) -> void:
	if car.at_curb or car.gliding:
		_leave_curb(car)
	car.route.clear()
	car.routing = false
	car.stop_at = Vector3.INF
	car.stop_index = 0
	car.arrived = false
	car.park_on_arrive = false
	car.curb_slot = Vector3.INF
	car.stop_asap = false
	if car.base_max_speed > 0.0:
		car.max_speed = car.base_max_speed
		car.base_max_speed = 0.0


## Letzter Insasse ist raus (Agent oder Punk): Kein leeres Geisterauto. Steht der Wagen am Bordstein, wird er
## dort abgestellt; sonst fährt er per Autopilot zum nächsten freien Bordsteinplatz voraus (laufende oder
## folgende Geraden), parkt dort ein und wird abgestellt.
func abandon(car: Car) -> void:
	if car.base_max_speed > 0.0:
		car.max_speed = car.base_max_speed
		car.base_max_speed = 0.0
	if car.flyer or car.parked or not cars.has(car):
		return  # Flugwagen landen über sky_cars (set_parked dort)
	car.panic_time = 0.0
	car.rush_time = 0.0
	_hazard_off(car)
	car.halt_time = 0.0
	car.stop_asap = false
	car.park_on_arrive = true
	if car.at_curb:
		set_parked(car, true)
		return
	if car.gliding or car.turning_back or car.looping:
		return  # das Manöver endet von selbst; danach parkt er (Gleiten) bzw. sucht einen Platz (Wenden)
	car.curb_slot = Vector3.INF
	if not _seek_curb(car):
		_drive_on(car)   # kein Platz in Sicht: normal weiterfahren, _plan_leg sucht auf jeder neuen Geraden
	wake_car(car, 10.0)


## Haltepunkt auf der GERADEN vor der Kreuzung (bis zum Kurveneinfahrtspunkt), so nah wie möglich an stop_target.
## Nur dort – mitten auf der Kreuzung darf nie jemand stehen bleiben, das verklemmt den ganzen Querverkehr.
## Steckt der Wagen schon in der Kurve, hält er am Ende der Kurve an.
func _set_stop_near(car: Car) -> void:
	var flat := Vector3(car.stop_target.x, 0.0, car.stop_target.z)
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if car.index > car.curve_from:
		car.stop_at = car.points[car.points.size() - 1]
		car.stop_index = car.points.size() - 1
		return
	var from := pos if car.index == car.curve_from else car.points[car.curve_from - 1]
	car.stop_at = Geometry3D.get_closest_point_to_segment(flat, from, car.points[car.curve_from])
	car.stop_index = car.curve_from


## Reststrecke bis zum Haltepunkt entlang der Punktliste (nicht Luftlinie – sonst bremst der Wagen in der Kurve falsch).
func _distance_to_stop(car: Car, pos: Vector3) -> float:
	if car.stop_at == Vector3.INF or car.stop_index < car.index:
		return 0.0
	if car.cum.size() == car.points.size() and car.index < car.points.size():
		# Freie Karte: Weglängen stehen in cum (Spuren haben viele Punkte). Dasselbe Ergebnis wie die Schleife.
		if car.stop_index == car.index:
			return pos.distance_to(car.stop_at)
		return pos.distance_to(car.points[car.index]) + car.cum[car.stop_index - 1] - car.cum[car.index] \
				+ car.points[car.stop_index - 1].distance_to(car.stop_at)
	var total := 0.0
	var previous := pos
	for i in range(car.index, car.stop_index):
		total += previous.distance_to(car.points[i])
		previous = car.points[i]
	return total + previous.distance_to(car.stop_at)


func add_wreck(node: Node3D) -> void:
	wrecks.append(node)


## Halbe Breite und halbe Länge eines Wracks (Meta WRECK_HALF_META). Ohne Meta WRECK_REF_HALF – genau das, worauf die
## alten Punkt-Prüfungen ausgelegt waren (Überstand null).
static func wreck_half(node: Node3D) -> Vector2:
	if node.has_meta(WRECK_HALF_META):
		var half: Variant = node.get_meta(WRECK_HALF_META)
		if half is Vector2:
			return half
	return WRECK_REF_HALF


## Wie weit ragt ein Wrack über WRECK_REF_HALF hinaus – x längs fwd (flach, Einheitsvektor), y quer dazu? Mit seiner echten
## Drehung (das Wrack landet nach der Explosion schief, ±46° Gier): Ein langes, gedrehtes Wrack sperrt auch die Nachbarspur.
## Ohne Meta oder außerhalb des Baums null. Öffentlich für andere Wrack-Leser (Müllabfuhr, Flugstreife).
static func wreck_excess(node: Node3D, fwd: Vector3) -> Vector2:
	if not node.is_inside_tree() or not node.has_meta(WRECK_HALF_META):
		return Vector2.ZERO
	var half := wreck_half(node)
	var b := node.global_transform.basis
	var right := fwd.cross(Vector3.UP)
	# flache Anteile der Achsen (nicht normiert: ein gekipptes Wrack wirft einen kürzeren Grundriss)
	var along := half.x * absf(b.x.x * fwd.x + b.x.z * fwd.z) + half.y * absf(b.z.x * fwd.x + b.z.z * fwd.z)
	var side := half.x * absf(b.x.x * right.x + b.x.z * right.z) + half.y * absf(b.z.x * right.x + b.z.z * right.z)
	return Vector2(maxf(0.0, along - WRECK_REF_HALF.y), maxf(0.0, side - WRECK_REF_HALF.x))


## Wrack für die Punkt-Prüfungen (_ahead_in_lane): Mitte relativ zu from, längs und quer um den Überstand (wreck_excess)
## zum Prüfpunkt hin verkürzt – so liegt der Punkt dort, wo eine Wrack-Kante in Referenzgröße läge. Was vorher voraus lag
## (mehr als 0,5 m), bleibt voraus.
static func wreck_rel(node: Node3D, from: Vector3, fwd: Vector3) -> Vector3:
	var rel := node.position - from
	var e := wreck_excess(node, fwd)
	if e == Vector2.ZERO:
		return rel
	var right := fwd.cross(Vector3.UP)
	var a := rel.x * fwd.x + rel.z * fwd.z
	var s := rel.x * right.x + rel.z * right.z
	var a2 := maxf(absf(a) - e.x, 0.51 if absf(a) > 0.5 else 0.0) * signf(a)
	var s2 := maxf(absf(s) - e.y, 0.0) * signf(s)
	return fwd * a2 + right * s2 + Vector3(0.0, rel.y, 0.0)


func remove_wreck(node: Node3D) -> void:
	wrecks.erase(node)


func _respawn_car() -> void:
	if _edges.is_empty():
		return   # kein befahrbarer Abschnitt (im Raster nie): sonst Division durch null beim Würfeln
	for attempt in 20:
		var edge: Array = _edges[_rng.randi() % _edges.size()]
		var start := _junction(edge[0])
		var clear := not _spawn_area_busy(edge)  # nie auf eine Figur setzen
		if clear:
			for other in cars:
				var p: Vector3 = other.node.position
				# flach gemessen: Die Kreuzung liegt auf y = 0, der Wagen am Hang auf Geländehöhe
				if Vector2(p.x - start.x, p.z - start.z).length() < 14.0:
					clear = false
					break
		if clear:
			_spawn_car(edge, _rng, cars.size() + randi() % 100000)
			NetIds.assign(cars.back())   # Multiplayer Stufe 0 (2026-11-17): Spiel-ID für den eben angehängten Wagen
			return


## Steht jemand in der Einsetzfläche des Abschnitts (vorderer Teil der Fahrspur, siehe _spawn_car)?
func _spawn_area_busy(edge: Array) -> bool:
	var cell: Vector2i = edge[0]
	var dir: Vector3 = edge[1]
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var right := dir.cross(Vector3.UP)
	var from := _junction(cell) + right * Config.LANE_OFFSET + dir * half_street
	var to := from + dir * (Config.BLOCK_SPACING * 0.45)
	var along := 0.0
	while along <= Config.BLOCK_SPACING * 0.45 + GRID_CELL:
		for walker: Node3D in _nearby_walkers(from + dir * along):
			var p := walker.global_position
			var closest := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0.0, p.z), from, to)
			if Vector2(closest.x - p.x, closest.z - p.z).length() < ROAD_HALF_WIDTH - Config.LANE_OFFSET + 2.0:
				return true
		along += GRID_CELL
	return false


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var pt := Probe.start()
	_loop_evals = 0
	_build_walker_grid()
	_build_moving()
	_update_shoved(delta)
	pt = Probe.lap("traffic", "prep", pt)
	# Flugwagen zuerst und getrennt: In der Luft bewegt sie sky_cars (auch vor jeder Schlafprüfung), am Boden
	# setzt sky_cars ihre Höhe – _park_idle würde sie auf Bordsteinhöhe ziehen. Über eine Kopie, weil ein
	# Aufschlag (sky.step -> destroy_car) den Wagen aus den Listen nimmt.
	for flyer: Car in _flyers.duplicate():
		if not flyer.parked and sky != null:
			sky.step(flyer, delta)
	pt = Probe.lap("traffic", "flyers", pt)
	for car in cars:
		if car.flyer:
			continue
		if car.parked:
			_park_idle(car, delta)
		elif car.asleep:
			_coarse_drive(car, delta)
		elif Probe.on:
			var ct := Probe.start()
			_drive(car, delta, t)
			Probe.lap("traffic", "drive_one", ct)
		else:
			_drive(car, delta, t)
	pt = Probe.lap("traffic", "cars(%d)" % cars.size(), pt)
	_sync_bodies()
	Probe.lap("traffic", "bodies(%d)" % _bodied.size(), pt)


# ==============================================================================
#  WAGEN-KÄSTEN (Config.LAYER_VEHICLE)
# ==============================================================================

## Am Ende jedes Bilds: Jeder wache Bodenwagen bekommt seinen Kasten im ersten Bild, in dem er wach ist, und behält ihn, bis
## er einschläft, abhebt (Flugwagen in der Luft), zerstört oder vom Schwarzen Loch genommen wird (_drop_body). Geschrieben wird
## nur bei geänderter Lage – eine stehende Parkreihe kostet nach dem ersten Bild nur noch den Vergleich. Geparkte Wagen fallen
## mit set_parked aus awake (bis zum nächsten Takt des activity_manager), deshalb läuft das Nachziehen über _bodied, nicht awake.
func _sync_bodies() -> void:
	if not Config.VEHICLE_BODIES or not is_inside_tree():
		return
	var space := get_world_3d().space
	for entry in awake:
		var car: Car = entry
		if not car.body.is_valid() and _wants_body(car):
			var xf := car.node.global_transform
			var half_y := car.half_height + BODY_DROP * 0.5
			car.body = _new_body(Vector3(car.half_width, half_y, car.half_length), car.half_height - BODY_DROP * 0.5, xf, space)
			car.body_xf = xf
			_bodied.append(car)
	for i in range(_bodied.size() - 1, -1, -1):
		var car := _bodied[i]
		if not _wants_body(car):
			PhysicsServer3D.free_rid(car.body)
			car.body = RID()
			_bodied.remove_at(i)
			continue
		var xf := car.node.global_transform
		if xf != car.body_xf:
			car.body_xf = xf
			PhysicsServer3D.body_set_state(car.body, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	# Wracks (destruction.gd meldet sie mit add_wreck an und mit remove_wreck ab): Schlüssel ist die Instanz-ID, nie der Knoten –
	# ein freigegebener Knoten als Wörterbuch-Schlüssel hat schon einmal eine Endlosschleife gebaut (dict-freed-keys-hang).
	var frame := Engine.get_process_frames()
	for entry in wrecks:   # untypisiert: ein freigegebenes Wrack in einer typisierten Schleifenvariable wäre ein Laufzeitfehler
		if not is_instance_valid(entry) or not (entry as Node3D).is_inside_tree():
			continue
		var node := entry as Node3D
		var id := node.get_instance_id()
		var xf := node.global_transform
		var slot: Variant = _wreck_bodies.get(id)
		if slot == null:
			var half := wreck_half(node)
			var half_y := WRECK_BODY_HALF_HEIGHT + BODY_DROP * 0.5
			_wreck_bodies[id] = [_new_body(Vector3(half.x, half_y, half.y), WRECK_BODY_HALF_HEIGHT - BODY_DROP * 0.5, xf, space),
				xf, frame]
			continue
		var s: Array = slot
		s[2] = frame
		if xf != s[1]:
			s[1] = xf
			PhysicsServer3D.body_set_state(s[0], PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	for id: int in _wreck_bodies.keys():
		var s: Array = _wreck_bodies[id]
		if int(s[2]) != frame:
			PhysicsServer3D.free_rid(s[0])
			_wreck_bodies.erase(id)


## Braucht dieser Wagen gerade einen Kasten? Wach, sein Knoten steht in der Welt, und er ist nicht in der Luft (Flugwagen fliegen
## über die Köpfe; gelandet bzw. geparkt zählen sie wie jeder Bodenwagen).
func _wants_body(car: Car) -> bool:
	return not car.asleep and is_instance_valid(car.node) and car.node.is_inside_tree() and not is_airborne(car)


## Kasten eines Wagens sofort freigeben (zerstört, geschluckt): Sein Knoten lebt als Wrack bzw. im Loch weiter, _wants_body sähe
## das nicht. Das Wrack bekommt über wrecks seinen eigenen Kasten.
func _drop_body(car: Car) -> void:
	if not car.body.is_valid():
		return
	PhysicsServer3D.free_rid(car.body)
	car.body = RID()
	_bodied.erase(car)


## Kinematischer Kasten auf LAYER_VEHICLE ohne eigene Maske (er stößt selbst nichts an, nur die Figuren stoßen an ihn).
## half = halbe Kanten (x quer, y hoch, z längs), center_y = Mitte über der Unterseite der Karosserie (Knotenursprung).
func _new_body(half: Vector3, center_y: float, xf: Transform3D, space: RID) -> RID:
	var key := Vector3(snappedf(half.x, 0.01), snappedf(half.y, 0.01), snappedf(half.z, 0.01))
	var shape: RID = _body_shapes.get(key, RID())
	if not shape.is_valid():
		shape = PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(shape, key)
		_body_shapes[key] = shape
	var rid := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	PhysicsServer3D.body_add_shape(rid, shape, Transform3D(Basis.IDENTITY, Vector3(0.0, center_y, 0.0)))
	PhysicsServer3D.body_set_collision_layer(rid, Config.LAYER_VEHICLE)
	PhysicsServer3D.body_set_collision_mask(rid, 0)
	PhysicsServer3D.body_set_ray_pickable(rid, false)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_space(rid, space)
	return rid


## Beim Verlassen des Baums (Missionsende, Session-Wechsel) alle Kästen und Formen freigeben. _notification statt _exit_tree:
## graph_traffic.gd überschreibt _exit_tree ohne super(), Benachrichtigungen laufen dagegen durch jede Stufe der Vererbung.
func _notification(what: int) -> void:
	if what != NOTIFICATION_EXIT_TREE:
		return
	for car: Car in _bodied:
		if car.body.is_valid():
			PhysicsServer3D.free_rid(car.body)
		car.body = RID()
	_bodied.clear()
	for id: int in _wreck_bodies.keys():
		PhysicsServer3D.free_rid((_wreck_bodies[id] as Array)[0])
	_wreck_bodies.clear()
	for key: Vector3 in _body_shapes.keys():
		PhysicsServer3D.free_rid(_body_shapes[key])
	_body_shapes.clear()


## Einmal je Bild: fahrende Autos sammeln und grob einsortieren (für _blocker, Kreuzungs- und Wendeprüfung),
## dazu die Flugwagen, die in einer Fahrspur stehen oder in sie hinabsinken (Hindernis wie ein Wrack).
func _build_moving() -> void:
	_moving.clear()
	_car_grid.clear()
	for entry in awake:
		var car: Car = entry
		if car.parked or car.asleep or car.flyer:
			continue
		# Salto: Im Anstieg hoch über der eigenen Spur ist er kein Vordermann – wer hinter ihm fährt, fährt unten
		# durch. Ab dem Scheitel zählt er wieder (heading = Gegenrichtung): Die Wagen hinter der Landestelle auf der
		# Gegenspur bremsen dann für ihn und halten den Platz frei. Die eigene Spur ignoriert ihn (Gegenverkehr).
		if car.looping and car.lp != null and car.lp_t < car.lp.t_top and car.air > 1.8:
			continue
		_moving.append(car)
		var p := car.node.position
		var key := Vector2i(floori(p.x / CAR_GRID_CELL), floori(p.z / CAR_GRID_CELL))
		var bucket: Array = _car_grid.get(key, [])
		if bucket.is_empty():
			_car_grid[key] = bucket
		bucket.append(car)
	_lane_blocks.clear()
	for flyer in _flyers:
		if flyer.lane_block and is_instance_valid(flyer.node):
			_lane_blocks.append(flyer)
	# Fremde Spursperren (add_lane_block): Marker auf die Karosserie ziehen; ist sie weg, die Sperre abräumen
	for i in range(_extra_blocks.size() - 1, -1, -1):
		var block: Car = _extra_blocks[i]
		if block.block_src == null or not is_instance_valid(block.block_src) or not block.block_src.is_inside_tree() \
				or block.node == null or not is_instance_valid(block.node):
			remove_lane_block(block)
			continue
		_sync_block(block)
		_lane_blocks.append(block)


## Fahrende Autos in den 3 x 3 Rasterzellen um pos (Puffer wird wiederverwendet – sofort auswerten).
func _cars_near(pos: Vector3) -> Array:
	_near_cars.clear()
	var cx := floori(pos.x / CAR_GRID_CELL)
	var cz := floori(pos.z / CAR_GRID_CELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Array = _car_grid.get(Vector2i(cx + dx, cz + dz), [])
			if not bucket.is_empty():
				_near_cars.append_array(bucket)
	return _near_cars


## Ruhende Autos fahren einmal pro Sekunde ein Stück weiter (ohne Blockaden und Reservierungen), damit der Verkehr
## in der Ferne nicht einfriert und beim Aufwachen an einer neuen Stelle steht.
func _coarse_drive(car: Car, delta: float) -> void:
	car.coarse += delta
	if car.coarse < COARSE_TICK:
		return
	var step := car.max_speed * TURN_SPEED_FACTOR * car.coarse
	car.coarse = 0.0
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	while step > 0.0:
		var to_target := car.points[car.index] - pos
		var dist := to_target.length()
		if dist <= step:
			pos = car.points[car.index]
			step -= dist
			car.index += 1
			if car.index >= car.points.size():
				_release_lock(car)
				_plan_leg(car)
		else:
			pos += to_target / dist * step
			step = 0.0
	var ahead := car.points[car.index] - pos
	if ahead.length_squared() > 0.0001:
		car.heading = ahead.normalized()
	car.yaw = atan2(-car.heading.x, -car.heading.z)
	# Ein Geländewert je Sekunde, Hangneigung ungeglättet (delta 1): Er ist unsichtbar und soll beim Aufwachen
	# schon richtig liegen. Das Schweben steht dabei still: Federn ruhig, Neigung 0 – sonst wachte der Wagen mit
	# einer Kurvenneigung von vor Sekunden auf (die blieb hier früher einfach stehen).
	car.speed = car.max_speed * TURN_SPEED_FACTOR
	_hover_reset(car)
	_place(car, pos, HOVER_HEIGHT, 0.0, 1.0)
	car.hv_ground = car.ground_y   # der Boden von eben, sonst stieße ihn der Sprung im ersten wachen Bild


## Wache Figuren (Passanten und Agenten, nicht am Boden) in ein Raster einsortieren – einmal pro Frame statt
## einer Liste je Auto. Nur wer unten auf Straßenhöhe steht: Wer auf dem Skywalk (7 m) oder in einem
## Obergeschoss steht, darf weder ein Auto anhalten noch von ihm erfasst werden (wirkt für _blocker und
## _run_over zugleich).
func _build_walker_grid() -> void:
	_grid.clear()
	# GELÄNDE: Die Höhe zählt ÜBER der Fahrbahn darunter (Terrain.above_ground) – am Hang steht jeder auf einigen
	# Metern. Ohne Gelände genau der alte Vergleich (ein height_at je Figur nur, wenn es Gelände gibt).
	var terrain := Terrain.active
	var max_height := WALKER_MAX_HEIGHT_TERRAIN if terrain else WALKER_MAX_HEIGHT
	for walker in _crowd.awake:
		if not walker.is_down and walker.in_vehicle == null:
			var p: Vector3 = walker.global_position
			var height: float = Terrain.above_ground(p) if terrain else p.y
			if height < max_height and height > WALKER_MIN_HEIGHT:
				_grid_add(walker)
	for walker in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
		# Insassen stehen unsichtbar auf der Wagenposition – sie würden ihr eigenes Auto ausbremsen
		# und sich in Panik/Gefecht sogar selbst überfahren
		if not walker.is_down and walker.in_vehicle == null:
			var p: Vector3 = walker.global_position
			var height: float = Terrain.above_ground(p) if terrain else p.y
			if height < max_height and height > WALKER_MIN_HEIGHT:
				_grid_add(walker)


func _grid_add(walker: Node3D) -> void:
	var p := walker.global_position
	var key := Vector2i(floori(p.x / GRID_CELL), floori(p.z / GRID_CELL))
	var bucket: Array = _grid.get(key, [])
	if bucket.is_empty():
		_grid[key] = bucket
	bucket.append(walker)


## Figuren in den 3 x 3 Rasterzellen um pos (reicht für LOOK_AHEAD_WALKERS). Der Puffer wird wiederverwendet.
func _nearby_walkers(pos: Vector3) -> Array:
	_near.clear()
	var cx := floori(pos.x / GRID_CELL)
	var cz := floori(pos.z / GRID_CELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Array = _grid.get(Vector2i(cx + dx, cz + dz), [])
			if not bucket.is_empty():
				_near.append_array(bucket)
	return _near


# ==============================================================================
#  FAHREN
# ==============================================================================

func _drive(car: Car, delta: float, t: float) -> void:
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	car.escape_time = maxf(0.0, car.escape_time - delta)
	car.rush_time = maxf(0.0, car.rush_time - delta)
	car.panic_time = maxf(0.0, car.panic_time - delta)
	car.loop_retry = maxf(0.0, car.loop_retry - delta)
	car.loop_cool = maxf(0.0, car.loop_cool - delta)
	_update_hazard(car, t)
	# Eigene Manöver außerhalb der Punktliste: Wende in der Luft, Wenden auf der Geraden, Gleiten an den Bordstein
	if car.looping:
		_loop_step(car, delta, t)
		return
	if car.turning_back:
		_turn_back_step(car, delta, t)
		return
	if car.gliding:
		_glide_step(car, delta, t)
		return
	var panic := car.panic_time > 0.0
	var reckless := panic or car.rush_time > 0.0
	var on_straight := car.index <= car.curve_from

	# Tempo: in der Kurve langsam, davor schon abbremsen (wie ein echtes Fahrzeug – das nimmt das Ruckeln
	# aus dem Einlenken, weil die nötige Drehrate dann erreichbar bleibt)
	var desired := _cruise_speed(car, pos)
	var to_curve := 0.0
	if on_straight:
		to_curve = _path_length(car, pos, car.curve_from)
		if car.turning and to_curve < CORNER_BRAKE:
			# Auf GENAU das Kurventempo der Kette vorbremsen (_curve_factor; im Raster = TURN_SPEED_FACTOR, dort also
			# unverändert). Mit dem festen TURN_SPEED_FACTOR bremste der Wagen auf der freien Karte bis zur Kurve und gab
			# am Bogenbeginn wieder Gas (Messlauf 2026-09-30: −2,45 → +2,69 m/s², Nicken +1,3° → −2,7° in 0,6 s).
			desired *= lerpf(_curve_factor(car), 1.0, clampf(to_curve / CORNER_BRAKE, 0.0, 1.0))
	else:
		desired *= _curve_factor(car)
		var k := car.index - car.curve_from
		if car.uturn and k > car.arc_from and k <= car.arc_to:
			desired *= UTURN_SPEED
	# WENDE IN DER LUFT (Salto): der Wunsch dieser Geraden (Zufall, geplantes Wenden, Spielerziel) ab loop_at,
	# Panik mit der Gefahr voraus sofort. Versucht wird im Takt loop_retry; der Wunsch verfällt an der Haltelinie
	# (dann gilt die gewürfelte Abzweigung bzw. die Wendekurve an der Kreuzung – nichts bleibt hängen).
	if on_straight and _on_lane_straight(car):
		if car.loop_wish != LoopReason.NONE:
			if car.loop_retry <= 0.0 and (not car.arrived or car.loop_wish == LoopReason.PLAYER) \
					and _straight_along(car, pos) >= car.loop_at:
				car.loop_retry = 0.25 if car.loop_wish == LoopReason.PLAYER else 0.5
				if _try_loop(car, pos, car.loop_wish):
					return
			if car.loop_wish == LoopReason.PLAYER:
				car.loop_at -= delta   # Spielerwunsch: loop_at zählt hier die restliche Geduld herunter
				if car.loop_at < -4.0:
					car.loop_wish = LoopReason.NONE
			elif to_curve - _stop_gap - car.half_length < 1.0:
				car.loop_wish = LoopReason.NONE
		elif panic and car.loop_retry <= 0.0 and car.driver == null and not car.routing and _danger_ahead(car, pos):
			car.loop_retry = 0.5
			if _try_loop(car, pos, LoopReason.FLEE):
				return
	# Panik: NUR das Wunschtempo – max_speed bleibt unberührt (vehicle_control._embark sichert es als Grundtempo)
	if panic:
		desired *= Config.CAR_PANIC_SPEED
	# Frisch gelandet (Salto): sanft auf einen langsameren Vordermann zurollen statt Gas und Vollbremsung
	if car.lp_soft > 0.0:
		car.lp_soft -= delta
		desired = minf(desired, _loop_soft_cap(car, pos))
		# ... und auf die Haltelinie ohne Sperre: Testlauf Runde 3, Transporter setzte 1,7 m vor ihr auf, gab Gas auf 7 m/s
		# und stand im nächsten Bild (Sperre verweigert, max_travel: 118 m/s²)
		if on_straight and not car.has_lock and not car.arrived:
			desired = minf(desired, sqrt(2.0 * LOOP_SOFT_BRAKE * maxf(0.0, to_curve - _stop_gap - car.half_length)))
	if car.creep_walker != null:
		# Vorbeigekrochen, sobald die Figur hinter dem Heck steht – auf der Geraden kämen sonst bis zur nächsten
		# Kurve (_plan_leg setzt creep_walker zurück) noch 60 m Schritttempo
		var passed := not is_instance_valid(car.creep_walker)
		if not passed:
			var behind := car.creep_walker.global_position - pos
			passed = behind.x * car.heading.x + behind.z * car.heading.z < -car.half_length - 1.0
		if passed:
			car.creep_walker = null
		else:
			desired = minf(desired, CREEP_SPEED)

	var blocker := _blocker(car, pos, _aim_direction(car, pos))
	var walker: Node3D = _block_walker
	# Eine Figur hält fest, wenn sie steht – oder wenn DIESELBE schon FIGURE_PATIENCE im Weg ist, auch laufend
	if blocker == Blocker.WALKER and walker == car.figure_watch:
		car.figure_time += delta
	else:
		car.figure_watch = walker if blocker == Blocker.WALKER else null
		car.figure_time = 0.0
	var held_by_figure := blocker == Blocker.WALKER and (_block_stuck or car.figure_time > FIGURE_PATIENCE)
	# Nie in eine Figur hineinfahren: höchstens bis WALKER_GAP vor ihr (auch wenn das Bremsen nicht reicht)
	var max_travel := INF
	if blocker == Blocker.WALKER:
		max_travel = maxf(0.0, _block_dist - car.half_length - WALKER_GAP)
	# ... und nie in einen Wagen hinein (auch nicht während escape_time)
	var bumper := _bump_room < INF
	if bumper:
		max_travel = minf(max_travel, maxf(0.0, _bump_room))
	# Haltelinie: auf dem geraden Stück darf das Auto höchstens bis hierhin, solange die Kreuzung nicht reserviert ist.
	# Angefragt wird nur mit freier Bahn bis zur Haltelinie (kein Auto, kein Wrack, keine Figur davor), und
	# _try_lock sagt nur ja, wenn die ganze Kurve und die Ausfahrt frei sind.
	var lock_problem := 0
	var to_stop_line := INF
	# Ausparken: nicht anfahren, solange auf der Spur gerade jemand kommt. VOR der Sperranfrage, und wer nicht
	# einfädeln kann, hält auch keine Kreuzung: Sonst wartete der Wagen auf der Spur an seiner Haltelinie auf die
	# Sperre des Ausparkers und der Ausparker darauf, dass eben dieser Wagen die Einfädelzone verlässt.
	if _on_unpark_stretch(car) and blocker == Blocker.NONE and car.speed < 0.3 \
			and pos.distance_to(car.points[0]) < 0.6 and not _merge_clear(car):
		blocker = Blocker.CAR
		_release_lock(car)
	if on_straight and not car.arrived:
		to_stop_line = to_curve - _stop_gap - car.half_length
		# Reserviert, aber noch auf der Geraden, und jetzt steht etwas davor: Kreuzung wieder freigeben – bei einer
		# Figur nur, solange die Stoßstange vor dem Zebrastreifen ist (sonst kriecht er vorbei, CREEP_AFTER), bei
		# einem festen Hindernis (Wrack, Flugwagen, festsitzender Wagen) immer: an dem kommt er nie vorbei
		if car.has_lock and ((blocker == Blocker.WALKER and _front_before_crosswalk(car, to_curve)) \
				or (blocker == Blocker.CAR and _block_stuck)):
			_release_lock(car)
		if not car.has_lock and to_stop_line < LOCK_REQUEST_DISTANCE and _needs_lock(car):
			var granted := false
			if blocker == Blocker.NONE:
				granted = _try_lock(car, reckless)
				lock_problem = _lock_problem
				# Ausfahrt dauerhaft versperrt: Wer kein Ziel hat, nimmt eine andere (beim ersten Mal, dann jede Sekunde)
				if (lock_problem == 1 or lock_problem == 4) \
						and (not car.lock_stuck or fmod(car.stuck_time, 1.0) < delta) \
						and _try_other_exit(car, reckless):
					granted = _try_lock(car, reckless)
					lock_problem = _lock_problem
			if not granted:
				max_travel = minf(max_travel, maxf(0.0, to_stop_line))
				if blocker == Blocker.NONE:
					blocker = Blocker.JUNCTION
	# Fahrziel des Spielers: wie eine Haltelinie bremsen (Bremsweg v²/2a), danach stehen bleiben
	if car.routing and car.stop_at != Vector3.INF and not car.arrived:
		var to_stop := _distance_to_stop(car, pos)
		if to_stop <= car.speed * car.speed / (2.0 * BRAKING) + 0.35:
			desired = 0.0
			max_travel = minf(max_travel, maxf(0.0, to_stop))
			# Am Ziel an den Bordstein: Spielerwagen und Autopilot gleiten in einen freien Platz, BEVOR sie ganz
			# stehen – sonst stiegen die Agenten schon auf der Fahrbahn aus (vehicle_control wartet auf Stillstand).
			if to_stop < 1.5 and car.speed < 1.5:
				if _wants_curb(car) and _try_curb(car, pos):
					return
				if car.park_on_arrive and car.curb_slot != Vector3.INF and not _wants_curb(car):
					_drive_on(car)   # Autopilot steht nicht auf einer echten Geraden: weiter, nächste Gerade
			# Angekommen ist, wer steht: Der Bremsweg endet bauartbedingt einen knappen Meter vor dem
			# Haltepunkt (die Sicherheitszugabe oben) – auf den letzten Zentimetern kriecht sonst niemand.
			# Der Autopilot kommt nie auf der Fahrbahn an: Er gleitet an den Bordstein oder sucht weiter.
			if not car.park_on_arrive and to_stop < 1.0 and car.speed < 0.3:
				car.arrived = true
	if car.arrived:
		desired = 0.0
		max_travel = 0.0
		if car.has_lock:
			_release_lock(car)  # ein stehender Wagen darf keine Kreuzung blockieren
	if blocker != Blocker.NONE and not (blocker == Blocker.JUNCTION and car.lp_soft > 0.0):
		desired = 0.0   # frisch gelandet vor verweigerter Sperre: die Haltelinien-Kappe oben bremst schon sanft bis 0
	if car.disabled_time > 0.0:
		car.disabled_time -= delta
		desired = 0.0
	if car.halt_time > 0.0:
		car.halt_time -= delta
		desired = 0.0

	# Steht vorn dauerhaft etwas (stehende oder festhaltende Figur, Wrack, gelandeter Flugwagen, festsitzender
	# Vordermann, Figur mitten in der Kreuzung, dauerhaft versperrte Ausfahrt), wird nach CAR_TURN_BACK_AFTER
	# + 0..2 s auf der Geraden gewendet. Hält derweil ein anderer die Kreuzung (3), bleibt ein Wagen vor versperrter
	# Ausfahrt stuck – sonst finge das Warten aufs Wenden bei jedem querenden Wagen von vorn an.
	car.stuck = false
	if not car.arrived and car.halt_time <= 0.0 and car.disabled_time <= 0.0:
		if blocker == Blocker.WALKER:
			car.stuck = held_by_figure
		elif blocker == Blocker.CAR:
			car.stuck = _block_stuck
		elif blocker == Blocker.JUNCTION:
			car.stuck = lock_problem == 1 or lock_problem == 4 or (lock_problem == 3 and car.lock_stuck)
	car.lock_stuck = car.stuck and blocker == Blocker.JUNCTION
	if car.stuck:
		car.stuck_time += delta
		# Zuerst in der Luft wenden (Salto, einmal je Sekunde versucht). Geht das nicht (Kopffreiheit, Gegenspur,
		# zu nah an der Kreuzung, zu langer Kasten), bleibt ab CAR_TURN_BACK_AFTER die Bodenwende der Rückfall.
		if car.stuck_time > LOOP_AFTER + car.phase / TAU and car.loop_retry <= 0.0:
			car.loop_retry = 1.0
			if _try_loop(car, pos, LoopReason.STUCK):
				return
		if car.stuck_time > Config.CAR_TURN_BACK_AFTER + car.phase / TAU * 2.0:
			if _try_turn_back(car, pos, to_stop_line):
				return
			# Auf dem Ausparkstück gibt es kein Wenden: vor einem festen Hindernis in die Gegenrichtung einfädeln
			if _on_unpark_stretch(car) and blocker == Blocker.CAR and _try_unpark_back(car, pos):
				return
	else:
		car.stuck_time = 0.0
	# Letzter Ausweg: Hängt der Wagen hinter DERSELBEN stehenden (bzw. festhaltenden, FIGURE_PATIENCE) Figur fest,
	# kriecht er nach CREEP_AFTER an ihr vorbei – nur sie wird dann ignoriert, verletzt wird niemand (_run_over läuft
	# nicht). In der Kurve immer, auf der Geraden, wenn Wenden dort gar nicht geht (Ausparkstück, zu nah hinter der
	# Kreuzung – dann gleich, denn hinter ihm stünde sonst der nächste noch in der Kurve, mit der Sperre) oder das
	# Wendefenster ungenutzt verstrichen ist (Gegenspur belegt) – ein erfolgreiches Wenden setzt stuck_time vorher auf 0.
	var standing_figure := held_by_figure
	var no_way_back := car.stuck_time > Config.CAR_TURN_BACK_AFTER + 2.0 \
			or (standing_figure and on_straight and not _turn_back_room(car, pos))
	if standing_figure and (_committed(car, on_straight, to_curve) or no_way_back):
		if walker == car.creep_watch:
			car.creep_time += delta
			if car.creep_time > CREEP_AFTER:
				car.creep_walker = walker
		else:
			car.creep_watch = walker
			car.creep_time = 0.0
	elif blocker != Blocker.WALKER:
		car.creep_time = 0.0
	# Notlösung gegen Kreisblockaden hinter anderen Autos (nur reine Autostaus – steckt der Vordermann hinter
	# einer Figur fest, hilft Durchfahren nichts, dann wird gewendet). Dazu zählt auch die volle Ausfahrt:
	# Staut es sich rund um einen Block, wartete sonst jede Kreuzung auf die nächste.
	if (blocker == Blocker.CAR and not car.stuck) or lock_problem == 2:
		car.car_wait += delta
		if car.car_wait > DEADLOCK_PATIENCE:
			car.escape_time = DEADLOCK_ESCAPE
			car.car_wait = 0.0
	else:
		car.car_wait = 0.0

	var braking := desired < car.speed - 0.1
	car.speed = move_toward(car.speed, desired, (BRAKING if braking else ACCELERATION) * delta)
	# ... und das gespeicherte Tempo gleich mit begrenzen, sonst spränge der Wagen im nächsten Bild wieder an
	if (blocker == Blocker.WALKER or bumper) and delta > 0.0 and max_travel < INF:
		car.speed = minf(car.speed, max_travel / delta)
	# Bremslicht: Rücklicht heller, solange gebremst wird oder das Auto steht. Geschrieben wird nur, was sich
	# sichtbar ändert – ein stehender Wagen schreibt nichts.
	if car.tail_light != null:
		var tail_target := VehicleBuilder.BRAKE_LIGHT_ENERGY if braking or car.speed < 0.5 else VehicleBuilder.TAIL_LIGHT_ENERGY
		var tail_now := car.tail_light.light_energy
		var tail_gap := absf(tail_target - tail_now)
		if tail_gap > 0.02:
			car.tail_light.light_energy = move_toward(tail_now, tail_target, maxf(0.02, tail_gap * minf(1.0, 12.0 * delta)))

	# Entlang der Punktliste weiterfahren; am Ende die nächste Strecke planen
	var step := minf(car.speed * delta * car.slow, max_travel)
	var travel := maxf(step, 0.0)   # tatsächlich gefahrener Weg (fürs Schweben: Haltelinie und Figur sind echte Halts)
	while step > 0.0:
		var to_target := car.points[car.index] - pos
		var dist := to_target.length()
		if dist <= step:
			pos = car.points[car.index]
			step -= dist
			car.index += 1
			if car.index >= car.points.size():
				_release_lock(car)  # Kreuzung verlassen
				_plan_leg(car)
		else:
			pos += to_target / dist * step
			step = 0.0

	var ahead := car.points[car.index] - pos
	if ahead.length_squared() > 0.0001:
		car.heading = ahead.normalized()

	# Anfahren: Der Wagen hebt sich erst auf Schwebehöhe (lift 0 -> 1), das Schweben kommt mit ihr dazu.
	car.lift = minf(1.0, car.lift + delta / LIFT_TIME)
	# Karosserie folgt der STETIGEN Fahrtrichtung (_smooth_dir), nicht mehr der Sehne zum nächsten Punkt (car.heading):
	# Nutzerfrage 2026-09-29 „warum bewegen sich die Autos in den Kurven so ruckelig“ – siehe _smooth_dir.
	# car.heading bleibt die Sehne (Figuren-Blick, _blocker, Kriechen), nur Gier und Neigungsbezug sind geglättet.
	var smooth := _smooth_dir(car, pos)
	var want_yaw := atan2(-smooth.x, -smooth.z)
	var yaw_step := angle_difference(car.yaw, want_yaw) * minf(1.0, 12.0 * delta)
	car.yaw += yaw_step
	# Schweben (_hover): Tempo aus dem tatsächlich gefahrenen Weg (car.speed liefe an Haltelinie und Figur weiter),
	# Querbeschleunigung = Tempo · Drehrate (+ = links), zur Hälfte aus der Vorausschau – so legt sich der Wagen
	# schon beim Einlenken in die Kurve und nicht erst, wenn der Gierfilter hinterherkommt. In Panik und im Gefecht
	# (reckless) darf er sich weiter legen.
	var inv_dt := 1.0 / maxf(delta, 0.0001)
	var v := travel * inv_dt
	var a_turn := v * yaw_step * inv_dt
	var a_lat := a_turn if LEAN_PREDICT <= 0.0 else lerpf(a_turn, _lean_ahead(car, pos, v, smooth), LEAN_PREDICT)
	var heave := _hover(car, delta, v, a_lat, a_turn, want_yaw, reckless)
	_place(car, pos, _ride_height(car.lift) + heave, car.bank, delta)

	# Umgefahren wird NUR von einem Fahrer in Panik oder einem Agenten im Gefecht – sonst hält jedes Auto an
	if reckless and car.speed >= HIT_MIN_SPEED:
		_run_over(car, pos)
	# OBJEKTE dagegen immer, sobald der Wagen schnell genug ist: Wer in eine Laterne fährt, fährt sie um.
	_ram_props(car, pos, delta)

	_update_lightbar(car, delta, t)


## Blaulicht: nur im Einsatz (Fahndung, Kontrolle, Gefecht). Im normalen Streifenverkehr bleibt es dunkel –
## ein Streifenwagen mit Dauerblaulicht sieht aus, als wäre jeder Tag Großalarm. Geschrieben wird nur beim Wechsel.
## Eigene Funktion, weil auch die Wende in der Luft sie aufruft – sonst fröre das Blaulicht dort 3 s lang ein.
func _update_lightbar(car: Car, delta: float, t: float) -> void:
	car.duty = maxf(0.0, car.duty - delta)
	if car.lightbar.size() == 2:
		var state := 0
		if car.duty > 0.0:
			state = 1 if fmod(t * 3.0 + car.phase, 1.0) < 0.5 else 2
		if state != car.bar_state:
			car.bar_state = state
			car.lightbar[0].visible = state == 1
			car.lightbar[1].visible = state == 2
			if car.beacon != null:
				car.beacon.visible = state != 0
				if state != 0:
					car.beacon.light_color = car.beacon_colors[state - 1]


## Weg entlang der Punktliste von pos bis zum Punkt upto (einschließlich).
func _path_length(car: Car, pos: Vector3, upto: int) -> float:
	var n := car.points.size()
	if car.cum.size() == n and car.index < n:
		# Freie Karte: Weglängen stehen in cum. Dasselbe Ergebnis wie die Schleife unten (0, wenn upto hinter index liegt).
		var last := mini(upto, n - 1)
		if last < car.index:
			return 0.0
		return pos.distance_to(car.points[car.index]) + car.cum[last] - car.cum[car.index]
	var total := 0.0
	var previous := pos
	for i in range(car.index, mini(upto + 1, car.points.size())):
		total += previous.distance_to(car.points[i])
		previous = car.points[i]
	return total


## Blickrichtung für Figuren: zum Punkt AIM_DISTANCE voraus ENTLANG der Strecke (Schleife wie _distance_to_stop).
## In der Kurve schaut der Wagen so in die Kurve hinein statt geradeaus über den Gehweg.
func _aim_direction(car: Car, pos: Vector3) -> Vector3:
	var remaining := AIM_DISTANCE
	var previous := pos
	for i in range(car.index, car.points.size()):
		var point := car.points[i]
		var d := previous.distance_to(point)
		if d >= remaining:
			return _flat_dir(previous + (point - previous) * (remaining / d) - pos, car.heading)
		remaining -= d
		previous = point
	return _flat_dir(previous + car.direction * remaining - pos, car.heading)


static func _flat_dir(v: Vector3, fallback: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length_squared() < 0.01:
		return fallback
	return flat.normalized()


## STETIGE FAHRTRICHTUNG für die Karosserie (Gier und Neigungsbezug). Nutzerfrage 2026-09-29 „warum bewegen sich die
## Autos in den Kurven so ruckelig“: Jede Kurve ist ein Vieleck (Raster 16 Punkte je Bogen, 3,6–7,2° je Knick, Wende
## 11,25°; freie Karte Verbinder 6–11°, Bögen in 6°-Stücken). Blickte der Wagen auf den nächsten Punkt (car.heading),
## sprang die Soll-Gier an jedem Punkt um den ganzen Knick, der 12/s-Filter holte das in ~0,1 s auf, und dazwischen
## stand die Drehung fast still: 3–11 Dreh-Rucke je Sekunde. Messlauf 30.09.: Sprung der Gierrate je Bild in der Kurve
## Raster 95 % 67 °/s (max 95), freie Karte 99 % 108 °/s (max 143) – auf der Geraden 0,4 °/s.
## Jetzt wird nur in einer Zone w = min(SMOOTH_ZONE, halbe Nachbarstücke) um jeden Knick zwischen beiden Sehnen
## übergeblendet: am Knick die Winkelhalbierende, außerhalb der Zone die Sehne selbst. Im Bogen (Stücke 0,3–1,2 m)
## dreht die Richtung so gleichmäßig durch; auf langen Geraden bleibt sie exakt die Spur (über GANZE Stücke
## übergeblendet fuhren Wagen im Nachbau nach dem Ausparken bis 17° schräg, auf langen Geraden der freien Karte bis 2,7°).
## Kein gespeicherter Zustand, der nach Salto, Wenden, Ausparken, Gleiten oder Aufwachen veralten könnte: Am Listenanfang
## gilt die Sehne, am Listenende wird zu car.direction übergeblendet (wie _aim_direction). Spitzkehren bleiben eckig.
func _smooth_dir(car: Car, pos: Vector3) -> Vector3:
	var pts := car.points
	var n := pts.size()
	var k := car.index
	if k < 1 or k >= n:
		return car.heading
	var a := pts[k - 1]
	var b := pts[k]
	var cx := b.x - a.x
	var cz := b.z - a.z
	var cl := sqrt(cx * cx + cz * cz)
	if cl < 0.01:
		return car.heading
	var dk := Vector3(cx / cl, 0.0, cz / cl)
	var half := minf(SMOOTH_ZONE, cl * 0.5)
	# Knick am Stückende: Nachbar = nächstes Stück (Nullstücke übersprungen), am Listenende car.direction
	var rx := b.x - pos.x
	var rz := b.z - pos.z
	var r := sqrt(rx * rx + rz * rz)
	if r < half:
		var j := k + 1
		while j < mini(n, k + 4):
			var ox := pts[j].x - pts[j - 1].x
			var oz := pts[j].z - pts[j - 1].z
			var ol := sqrt(ox * ox + oz * oz)
			if ol >= 0.01:
				var w := minf(half, ol * 0.5)
				if r < w:
					return _blend_dir(dk, Vector3(ox / ol, 0.0, oz / ol), 0.5 * (1.0 - r / w))
				return dk
			j += 1
		if j >= n:
			var nd := Vector3(car.direction.x, 0.0, car.direction.z)
			if nd.length_squared() > 0.5:
				nd = nd.normalized()
				if nd.dot(dk) > 0.9:   # nur echte Fortsetzungen (Raster ~2°, freie Karte Ringnaht) – keine Abzweigung
					return _blend_dir(dk, nd, 0.5 * (1.0 - r / half))
		return dk
	# Knick am Stückanfang: Nachbar = vorheriges Stück; am Listenanfang (index 1) gibt es keins, dort gilt die Sehne
	var sx := pos.x - a.x
	var sz := pos.z - a.z
	var s := sqrt(sx * sx + sz * sz)
	if s < half:
		var j := k - 1
		while j >= maxi(1, k - 4):
			var ox := pts[j].x - pts[j - 1].x
			var oz := pts[j].z - pts[j - 1].z
			var ol := sqrt(ox * ox + oz * oz)
			if ol >= 0.01:
				var w := minf(half, ol * 0.5)
				if s < w:
					return _blend_dir(dk, Vector3(ox / ol, 0.0, oz / ol), 0.5 * (1.0 - s / w))
				return dk
			j -= 1
	return dk


## Richtung u zu t (0..0,5) Richtung o gedreht; Spitzkehre (Knick > ~150°): u selbst, sonst ergäbe die Mitte ~Null.
static func _blend_dir(u: Vector3, o: Vector3, t: float) -> Vector3:
	if u.dot(o) < -0.875:
		return u
	return (u * (1.0 - t) + o * t).normalized()


## Steht die Stoßstange noch vor dem ersten Zebrastreifen? (to_curve = Weg bis zum Kurveneinfahrtspunkt,
## der TURN_LEAD vor dem Fahrbahnrand der Kreuzung liegt)
func _front_before_crosswalk(car: Car, to_curve: float) -> bool:
	return to_curve + TURN_LEAD - car.half_length > Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH


## Schon auf der Kreuzung festgelegt: in der Kurve, oder reserviert mit der Stoßstange auf dem Zebrastreifen.
func _committed(car: Car, on_straight: bool, to_curve: float) -> bool:
	return not on_straight or (car.has_lock and not _front_before_crosswalk(car, to_curve))


## Ausparken: Ist die eigene Spur um den Einfädelpunkt frei (von hinten 12 m, vorn eine Wagenlänge)?
func _merge_clear(car: Car) -> bool:
	var join: Vector3 = car.points[car.curve_from - 1]
	var dir := car.leg_dir
	var right := dir.cross(Vector3.UP)
	for other: Car in _cars_near(join):
		if other == car:
			continue
		var rel := other.node.position - join
		if absf(rel.x * right.x + rel.z * right.z) >= LANE_CLEARANCE_CARS:
			continue
		var along := rel.x * dir.x + rel.z * dir.z
		if along > -12.0 - other.half_length and along < car.half_length + other.half_length + 1.0:
			return false
	return true


# ==============================================================================
#  HAKEN DER FREIEN KARTE (graph_traffic.gd überschreibt sie)
# ==============================================================================
# Jede Funktion hier enthält GENAU den Ausdruck, der vorher an ihren Aufrufstellen stand – im Raster ändert sich also
# nichts. Die freie Karte hat statt einer einzigen geraden Strecke je Abschnitt Spuren mit vielen Punkten, Kreuzungen
# beliebiger Lage und keine Blockrasterabstände; graph_traffic.gd beantwortet dieselben Fragen aus dem Spurgraph.

## Fährt der Wagen gerade das Ausparkstück (vom Gehweg schräg auf die Spur)?
func _on_unpark_stretch(car: Car) -> bool:
	return car.index < car.curve_from


## Ist der Wagen auf der eigentlichen Geraden (nicht auf dem Ausparkstück, nicht in der Kurve)?
func _on_lane_straight(car: Car) -> bool:
	return car.index == car.curve_from


## Geht die Straße hinter dem Wagen in Gegenrichtung weiter (Wenden auf der Geraden, in der Luft, Ausparken zurück)?
func _has_way_back(car: Car) -> bool:
	return _has_neighbor(car.cell, -car.leg_dir)


## SPURMASSE JE WAGEN (roads_plan §4 Etappe 1): Abstand der eigenen Spurmitte von der Straßenmitte – genauer der halbe
## Abstand zur Gegenspur, den Bodenwende, Salto-Wende und Freiraumfenster brauchen – und die halbe Fahrbahn. Raster: die
## Config-Werte (2,25 / 4,5). graph_traffic liest sie je Spur aus dem Spurgraph: Alte freie Karten mit 6-m-Straßen behalten
## 1,5 / 3,0, ohne an den Rasterwerten zu hängen.
func _lane_off(_car: Car) -> float:
	return Config.LANE_OFFSET


func _road_hw(_car: Car) -> float:
	return ROAD_HALF_WIDTH


## Fenster der Gegenspur beim Wenden (Raster TURN_BACK_SIDE) und Querbreite, in der andere vor einem Wendenden halten
## (Raster TURN_BACK_CLEARANCE) – beide aus dem Radius des Wendenden.
static func _turn_back_side(radius: float) -> float:
	return 2.0 * radius + 2.5


static func _tb_clearance(other: Car) -> float:
	return 2.0 * other.tb_radius + 1.0


## Seitliche Rammreichweite (RAM_SIDE_MAX): bis zum Bordstein der eigenen Straße
func _ram_side(car: Car) -> float:
	return _road_hw(car) - _lane_off(car)


## Wunschtempo auf der Geraden, bevor Kurve, Panik und Hindernisse es senken.
func _cruise_speed(car: Car, _pos: Vector3) -> float:
	return car.max_speed


## Tempoanteil in der Kurve an der Kreuzung.
func _curve_factor(_car: Car) -> float:
	return TURN_SPEED_FACTOR


## Braucht die Kurve vor ihm eine Kreuzungssperre (samt Haltelinie)?
func _needs_lock(_car: Car) -> bool:
	return true


## Fußpunkt von pos auf der Mitte der eigenen Spur (Startpunkt der Wende in der Luft).
func _lane_foot(car: Car, pos: Vector3, dir: Vector3) -> Vector3:
	var right := dir.cross(Vector3.UP)
	var lane_point := _junction(car.cell) + right * Config.LANE_OFFSET
	return lane_point + dir * (pos - lane_point).dot(dir)


## Weg von pos bis zur Mitte der Kreuzung voraus (from_prev = _straight_along an derselben Stelle).
func _to_next_junction(_car: Car, _pos: Vector3, from_prev: float) -> float:
	return Config.BLOCK_SPACING - from_prev


## Wo hält other ohne Sperre vor seiner Kreuzung? Längs land_dir gemessen ab land (Vorhersage in _loop_gap).
func _stop_line_along(other: Car, land: Vector3, land_dir: Vector3) -> float:
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	return (_junction(other.cell) - land).dot(land_dir) - (half_street + _stop_gap + other.half_length)


## HOLD über der Gegenspur: Platz von p bis zur Kreuzung voraus (x) und seit der Kreuzung dahinter (y), längs land_dir.
func _hold_room(car: Car, p: Vector3, land_dir: Vector3) -> Vector2:
	var j_ahead := _junction(car.cell + _step(-car.leg_dir))   # nach der Landung fährt er auf diese Kreuzung zu
	var j_behind := _junction(car.cell)
	return Vector2((j_ahead - p).dot(land_dir), (p - j_behind).dot(land_dir))


## Beginnt die Route schon hinter dem Wagen (an der Kreuzung, auf die er nach der Wende in der Luft zufährt)?
func _route_starts_behind(car: Car) -> bool:
	return car.route.is_empty() or car.route[0] == car.cell + _step(-car.leg_dir)


# ==============================================================================
#  WENDEN AUF DER GERADEN
# ==============================================================================

## Wendet der Wagen jetzt? Nur auf der echten Geraden, ohne Reservierung, nicht in den letzten Metern vor der
## Haltelinie, solange der Wagen mit der Sperre gleich auf die Gegenspur herauskommt (dort endet die Wende), bei
## freier Gegenspur (TURN_BACK_AHEAD voraus, TURN_BACK_BEHIND zurück) und ohne Figur im Wendekreis.
## Nur DIESER Sperrhalter zählt: Hielt jede Sperre das Wenden auf, stand ein Wagen vor einer Figur mitten in einer
## belebten Kreuzung ewig an der Haltelinie – die Rechtsabbieger der anderen Arme nahmen die Sperre im Wechsel
## (gemessen: Streifenwagen 32 s still, stuck die ganze Zeit).
func _try_turn_back(car: Car, pos: Vector3, to_stop_line: float) -> bool:
	if not _on_lane_straight(car) or car.has_lock or car.arrived or car.leg_dir == Vector3.ZERO \
			or car.halt_time > 0.0 or car.disabled_time > 0.0:
		return false
	if to_stop_line < TURN_BACK_KEEP_OFF and _junction_owner.has(car.cell):
		var holder: Car = _junction_owner[car.cell]
		if holder.direction.dot(car.leg_dir) < -0.5:
			return false
	var dir := car.leg_dir
	var right := dir.cross(Vector3.UP)
	if not _has_way_back(car):
		return false
	if not _turn_back_room(car, pos):
		return false
	var pivot := 0.0 if car.half_length * 2.0 >= UTURN_MAX_LENGTH else TURN_BACK_PIVOT
	var radius := _lane_off(car)
	var side_max := _turn_back_side(radius)
	# Kein Bodenmanöver neben einer Wende in der Luft (sie landet auf der Gegenspur, im Anstieg steht sie in keinem Raster)
	for other: Car in _loopers:
		var lr := other.node.position - pos
		if Vector2(lr.x, lr.z).length() < TURN_BACK_AHEAD:
			return false
	# Gegenspur frei (sie liegt 2 · radius links der eigenen Spur, Raster 4,5 m): voraus TURN_BACK_AHEAD, von dort kommt Verkehr. Zurück
	# fährt der Verkehr der Gegenspur von ihm weg – dort zählt nur, ob er beim Einscheren hineinragte: Die Wende endet
	# mit der Mitte 2·pivot hinter dem Start, die Front eine halbe Länge weiter (das ist ihr hinterster Punkt), dazu
	# 1 m Luft und die halbe Länge des anderen. Pauschal TURN_BACK_BEHIND + halbe Länge sperrte den Kopf einer
	# Schlange, neben dem die Gegenspur vor einer Kreuzung wartet – deren Sperre hielt womöglich gerade ein Wagen
	# aus seiner eigenen Schlange (Kreis ohne Ende, im Szenariotest hinter einem gelandeten Flugwagen gesehen).
	for other: Car in _cars_near(pos + dir * ((TURN_BACK_AHEAD - TURN_BACK_BEHIND - 2.5) * 0.5)):
		if other == car:
			continue
		var r := other.node.position - pos
		if other.turning_back and Vector2(r.x, r.z).length() < TURN_BACK_AHEAD:
			return false   # immer nur einer: zwei Wendekreise nebeneinander verhaken sich
		var side := r.x * right.x + r.z * right.z
		if side > -1.0 or side < -side_max:
			continue
		var ahead := r.x * dir.x + r.z * dir.z
		var behind := 2.0 * pivot + car.half_length + 1.0 + other.half_length
		if ahead > -behind and ahead < TURN_BACK_AHEAD:
			return false
	for wreck in wrecks:
		if is_instance_valid(wreck) and _blocks_turn(wreck.position - pos, dir, right, wreck_excess(wreck, dir), side_max):
			return false
	for flyer in _lane_blocks:
		if _blocks_turn(flyer.node.position - pos, dir, right, Vector2.ZERO, side_max):
			return false
	# Wendekreis frei von Figuren. Überstrichen wird (relativ zur Kreismitte c, die auf der Straßenmitte
	# pivot hinter dem Wagen liegt) längs und quer der Bereich -(Pivot + halbe Länge) .. Spur + halbe Breite; wer um
	# die Mitte dreht (pivot 0), schwenkt auch das Heck bis gut eine halbe Länge auf die eigene Seite.
	var c := pos - dir * pivot - right * radius
	var reach_back := pivot + car.half_length + 0.3
	var reach_front := maxf(radius + car.half_width, car.half_length - pivot + 0.5) + 0.3
	for walker: Node3D in _nearby_walkers(c):
		var w := walker.global_position - c
		var along := w.x * dir.x + w.z * dir.z
		var across := w.x * right.x + w.z * right.z
		if along > -reach_back and along < reach_front and across > -reach_back and across < reach_front:
			return false
	_release_lock(car)
	car.turning_back = true
	car.tb_center = c
	car.tb_dir = dir
	car.tb_right = right
	car.tb_angle = 0.0
	car.tb_pivot = pivot
	car.tb_radius = radius
	car.stuck = false
	car.stuck_time = 0.0
	car.speed = 0.0
	wake_car(car, 6.0)
	return true


## Ist hier überhaupt Platz zum Wenden? Nur auf der eigenen Spur der Geraden (nicht auf dem Ausparkstück, nicht am
## Bordstein) und weit genug hinter der Kreuzung, von der er kommt: Der Wagen endet auf der Gegenspur, und dort
## kommen die Wagen aus der Kreuzung (half_street + _stop_gap + halbe Länge + 2 m).
func _turn_back_room(car: Car, pos: Vector3) -> bool:
	if car.index != car.curve_from or car.leg_dir == Vector3.ZERO:
		return false
	var dir := car.leg_dir
	var right := dir.cross(Vector3.UP)
	var rel := pos - _junction(car.cell)
	if absf(rel.dot(right) - Config.LANE_OFFSET) > 0.6:
		return false
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	return Config.BLOCK_SPACING + rel.dot(dir) >= half_street + _stop_gap + car.half_length + 2.0


## Steht ein Wrack oder gelandeter Flugwagen dort, wo der Wendekreis auf der Gegenspur endet? ext: Überstand eines
## Wracks über WRECK_REF_HALF (wreck_excess, x längs, y quer) – das Fenster wächst um ihn. side_max: Fenster quer
## (_turn_back_side des Wendenden, Raster TURN_BACK_SIDE).
static func _blocks_turn(rel: Vector3, dir: Vector3, right: Vector3, ext := Vector2.ZERO,
		side_max := TURN_BACK_SIDE) -> bool:
	var side := rel.x * right.x + rel.z * right.z
	var ahead := rel.x * dir.x + rel.z * dir.z
	return side < -1.0 + ext.y and side > -side_max - ext.y and ahead > -TURN_BACK_BEHIND - 3.0 - ext.x and ahead < 8.0 + ext.x


## Ein Bild des Wendemanövers: Der Drehpunkt läuft auf dem Halbkreis um tb_center (Radius tb_radius) über die
## Seite in Fahrtrichtung auf die Gegenspur, die Wagenmitte liegt tb_pivot davor in Fahrtrichtung.
func _turn_back_step(car: Car, delta: float, _t: float) -> void:
	var rate := TURN_BACK_SPEED * car.slow
	if car.disabled_time > 0.0:
		car.disabled_time -= delta
		rate = 0.0
	car.tb_angle = minf(PI, car.tb_angle + rate * delta / car.tb_radius)
	var angle := car.tb_angle
	var pivot := car.tb_center + car.tb_right * (car.tb_radius * cos(angle)) \
			+ car.tb_dir * (car.tb_radius * sin(angle))
	car.heading = (car.tb_dir * cos(angle) - car.tb_right * sin(angle)).normalized()
	var pos := pivot + car.heading * car.tb_pivot
	car.speed = rate
	car.lift = minf(1.0, car.lift + delta / LIFT_TIME)
	var want_yaw := atan2(-car.heading.x, -car.heading.z)
	var yaw_step := angle_difference(car.yaw, want_yaw) * minf(1.0, 12.0 * delta)
	car.yaw += yaw_step
	# Schweben wie beim Fahren: Der Wagen legt sich in den Wendekreis (Tempo · Drehrate, ohne Vorausschau – der
	# Halbkreis ist eng und gleichmäßig, die Neigung steht nach einem Bruchteil davon)
	var a_turn := rate * yaw_step / maxf(delta, 0.0001)
	var heave := _hover(car, delta, rate, a_turn, a_turn, want_yaw, car.panic_time > 0.0 or car.rush_time > 0.0)
	_place(car, pos, _ride_height(car.lift) + heave, car.bank, delta)
	if car.tb_angle >= PI:
		_finish_turn_back(car, pos)


## Wende fertig: Die Kreuzung, auf die der Wagen zufuhr, liegt jetzt hinter ihm (car.cell bleibt), die neue Gerade
## führt zurück und beginnt an der aktuellen Position (_reverse_leg).
func _finish_turn_back(car: Car, pos: Vector3) -> void:
	car.turning_back = false
	car.stuck = false
	car.stuck_time = 0.0
	_reverse_leg(car, pos, false)


## Ausparkstück dauerhaft versperrt (gelandeter Flugwagen in der Spur, Wrack, festsitzender Wagen vor der Nase):
## Wenden geht hier nicht, der Wagen steht ja noch halb auf dem Gehweg. Er fädelt stattdessen in die GEGENRICHTUNG
## ein – schräg zurück über die eigene Spur auf die Gegenspur. Nur, wenn es dort weitergeht und auf der eigenen
## Spur von hinten niemand kommt (die Gegenspur prüft danach wie immer _merge_clear am neuen Einfädelpunkt).
func _try_unpark_back(car: Car, pos: Vector3) -> bool:
	var dir := car.leg_dir
	if dir == Vector3.ZERO or car.halt_time > 0.0 or car.disabled_time > 0.0 or not _has_neighbor(car.cell, -dir):
		return false
	var right := dir.cross(Vector3.UP)
	var join: Vector3 = car.points[car.curve_from - 1]   # Einfädelpunkt: liegt auf der eigenen Spur
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var r := other.node.position - join
		if absf(r.x * right.x + r.z * right.z) >= LANE_CLEARANCE_CARS:
			continue   # nicht auf der eigenen Spur
		var rel := other.node.position - pos
		var along := rel.x * dir.x + rel.z * dir.z
		# von hinten im Anrollen oder neben ihm – was vorn steht (das Hindernis selbst), stört die Umkehr nicht
		if along > -UNPARK_BACK_CLEAR - other.half_length and along < other.half_length + 1.0:
			return false
	_release_lock(car)
	car.stuck = false
	car.stuck_time = 0.0
	car.speed = 0.0
	_reverse_leg(car, pos, true)
	wake_car(car, 6.0)
	return true


## Umkehr auf der Geraden (Wende fertig, oder Ausparken in Gegenrichtung): Die neue Gerade führt von car.cell zurück
## (_plan_leg), die Strecke beginnt an pos – nach dem Wenden direkt auf der Gegenspur, beim Ausparken mit einem
## Einfädelstück davor (merge). Geroutete Wagen planen den Weg zum alten Ziel neu, der Autopilot sucht ab hier.
## keep_route: Die Route beginnt schon an der Kreuzung hinter ihm (gewollte Wende in der Luft: Spielerziel, geplantes
## Wenden) – dann NICHT neu planen, _route_back würfe sonst die Route des Spielers weg.
func _reverse_leg(car: Car, pos: Vector3, merge: bool, keep_route := false) -> void:
	var back := -car.leg_dir
	car.direction = back
	var failed := false
	if car.park_on_arrive:
		_drive_on(car)   # der angepeilte Platz liegt jetzt hinter ihm: unten ab hier neu suchen
	elif car.routing and not car.arrived:
		if car.stop_asap:
			car.route.clear()
			car.stop_target = pos + back * 2.0   # so bald wie möglich (Aussteigen)
		elif not keep_route:
			failed = not _route_back(car, back)
	_plan_leg(car)
	if merge:
		_prepend_merge(car, pos)
	else:
		var points := car.points
		points[0] = pos
		car.points = points
		car.index = 1
	if car.park_on_arrive:
		# _plan_leg sucht ab der Kreuzung, die jetzt HINTER dem Wagen liegt – der erste freie Platz dort (ab 9,5 m)
		# läge oft hinter ihm, und er glitte rückwärts hinein. Also ab der aktuellen Position suchen.
		car.curb_slot = Vector3.INF
		if not _seek_curb(car):
			_drive_on(car)
	elif car.routing and car.route.is_empty() and not car.arrived:
		_set_stop_near(car)
	if failed:
		park(car)   # kein Weg mehr zum Ziel: stehen bleiben und auf einen neuen Befehl warten


## Weg zum alten Ziel nach einer Umkehr: ab der Kreuzung hinter dem Wagen (car.cell ist noch die, auf die er
## zufuhr) und OHNE die Spur, aus der er gerade umkehrt. RoadRouter kennt keine Hindernisse – liegt das Ziel
## hinter dem Hindernis, führte die kürzeste Route sonst über eine Wende direkt wieder hinein, ohne Ende.
## false = kein Weg (Route leer).
func _route_back(car: Car, back: Vector3) -> bool:
	var goal: Vector2i = car.route.back() if not car.route.is_empty() else cell_near(car.stop_target)
	var start := car.cell + _step(back)
	var fresh := RoadRouter.find(self, start, back, goal, start, -back)
	if fresh.is_empty():
		car.route.clear()
		return false
	car.route = fresh
	return true


# ==============================================================================
#  WENDE IN DER LUFT (Salto, loop_turn.gd)
# ==============================================================================
# Ablauf: _try_loop prüft (billigste Prüfung zuerst) und startet; _loop_step schreibt jedes Bild die Lage aus
# LoopTurn statt _hover/_place; im Scheitel prüft _loop_commit den Landeplatz nach (weiter zurück oder HOLD – der Sturz
# streckt sich nur); am Ende übergibt _finish_loop an die Schwebefedern und an _reverse_leg (neue Gerade ab der
# Landestelle, Gegenspur).
# Die Spurlogik rechnet weiter flach: heading ist die flache Bahnrichtung (vor dem Scheitel vorwärts, danach zurück),
# so bleiben _blocker, Kampf und Mauszeiger stimmig.

## Anteil der Geraden mit einer Zufallswende in der Luft: LOOP_CHANCE, oder die Umgebungsvariable SW2_LOOP_CHANCE
## (0..1, einmal gelesen) – für Tests und zum Einstellen ohne Codeänderung.
func loop_chance() -> float:
	if _loop_chance < 0.0:
		var env := OS.get_environment("SW2_LOOP_CHANCE")
		_loop_chance = clampf(float(env), 0.0, 1.0) if env.is_valid_float() else LOOP_CHANCE
	return _loop_chance


## Kann dieser Wagen auf der Geraden durch lane_point (Richtung dir) überhaupt in der Luft wenden? Nur die Größe gegen
## die Deckenstufe der Straße (Skywalk) – Verkehr, Raum und Luftraum prüft erst _try_loop.
func _loop_capable(car: Car, dir: Vector3, lane_point: Vector3) -> bool:
	if car.flyer or dir == Vector3.ZERO or not _loop_type_ok(car.type_name):
		return false
	var ceiling := LOOP_CEILING_SKYWALK if _skywalk_street(lane_point, dir) else LOOP_CEILING
	return LoopTurn.loopable(_loop_r(car, ceiling, false), car.half_length * 2.0)


## Darf dieser Typ überhaupt einen Salto schlagen? VehicleBuilder.TYPES[...]["loop"] (fehlt der Schlüssel: ja, nur die
## Feuerwehr nein). Bis LoopTurn.MAX_LENGTH 5,8 m schloss die Länge sie aus; seit 6,6 m (Streife/Taxi skaliert) braucht es
## den Typ – „Feuerwehr kein Looping“ bleibt (scale_plan §4.5).
## AIR_TURNS aus (Nutzer 2026-10-28: „das Wenden der Autos soll nicht so dramatisch sein, einfach nur ein U-Turn“):
## Kein Wagen schlägt mehr den Salto, alle wenden wie die Feuerwehr im Halbkreis am Boden (turning_back) bzw. im
## Wendebogen der Kreuzung. Der Salto-Code bleibt für den Schalter erhalten.
static func _loop_type_ok(type_name: String) -> bool:
	if not AIR_TURNS:
		return false
	var spec: Dictionary = VehicleBuilder.TYPES.get(type_name, {})
	return bool(spec.get("loop", type_name != "fire"))


## Ablehnungsgrund, wenn der Radius nicht reicht: "CEILING", wenn es nur an der niedrigen Deckenstufe liegt (unter dem
## Skywalk: Streife, Taxi, Bulli, LKW, Coupé, Bike – auf jeder anderen Straße schlügen sie den Salto), sonst "SIZE" (der Kasten
## ist überhaupt zu groß, LoopTurn.MAX_LENGTH). Getrennt gezählt, damit loop_stats["SIZE"] genau das alte Problem zeigt
## (vor LoopTurn.MAX_LENGTH 6,6 wendeten Streife und Taxi nirgends mehr).
func _size_refusal(car: Car, ceiling: float, standing: bool) -> String:
	if ceiling < LOOP_CEILING and LoopTurn.loopable(_loop_r(car, LOOP_CEILING, standing), car.half_length * 2.0):
		return "CEILING"
	return "SIZE"


## Unter dem Skywalk: die Nord-Süd-Straße x = BLOCK_SPACING/2 (street_builder.build_skywalk, Deck ohne Kollision).
static func _skywalk_street(p: Vector3, dir: Vector3) -> bool:
	if surface_hook.is_valid():
		return false   # freie Karte: kein Skywalk (die Rasterachse x = BLOCK_SPACING/2 hat dort keine Bedeutung)
	return absf(dir.z) > 0.5 and absf(p.x - Config.BLOCK_SPACING / 2.0) < ROAD_HALF_WIDTH + 0.5


## Radius des Loopings für Typ, Deckenstufe und Stand – einmal ausgerechnet, dann gemerkt.
func _loop_r(car: Car, ceiling: float, standing: bool) -> float:
	var key := "%s|%d|%d" % [car.type_name, roundi(ceiling * 10.0), 1 if standing else 0]
	if _loop_radius.has(key):
		return float(_loop_radius[key])
	var r := LoopTurn.fit_radius(Vector3(car.half_length * 2.0, car.half_width * 2.0, car.half_height * 2.0),
		ceiling, standing)
	_loop_radius[key] = r
	return r


## Wie weit ist pos (auf der laufenden Geraden) hinter der Mitte der Kreuzung, von der der Wagen kommt?
func _straight_along(car: Car, pos: Vector3) -> float:
	return Config.BLOCK_SPACING - (_junction(car.cell) - pos).dot(car.leg_dir)


## Panik: Liegt die Gefahr voraus auf dieser Straße (nah genug, dass Weiterfahren hineinführe)?
func _danger_ahead(car: Car, pos: Vector3) -> bool:
	var d := car.panic_from - pos
	d.y = 0.0
	return d.dot(car.leg_dir) > 2.0 and d.length() < LOOP_FLEE_RANGE


## Spielerziel hinter dem Wagen: gleich hier in der Luft wenden. Zwei Fälle: Die Route beginnt mit einer Wende an der
## Kreuzung vor ihm (route_start liefert [car.cell, zurück, ...]), oder das Ziel liegt auf DIESER Straße mehr als
## LOOP_PLAYER_BEHIND hinter ihm – dann endete die Route an car.cell, und _set_stop_near hielte ihn bloß an. Die
## Landestelle kommt dann knapp vor das Ziel, er hält dort. Klappt es gerade nicht (Gegenspur, Luftraum), bleibt es
## ein paar Sekunden als Wunsch stehen; die Route fährt derweil wie bisher (Wendekurve an der Kreuzung bzw. Halt).
func _player_loop(car: Car, target: Vector3) -> bool:
	if car.driver == null or not _curve_replaceable(car) or car.index != car.curve_from:
		return false
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	var dir := car.leg_dir
	var back_cell := car.cell + _step(-dir)
	var u_turn := car.route.size() >= 2 and car.route[0] == car.cell and car.route[1] == back_cell
	var rel := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var behind := -rel.dot(dir)
	var same_street := behind > LOOP_PLAYER_BEHIND and car.route.size() <= 1 \
			and absf(rel.dot(dir.cross(Vector3.UP))) < ROAD_HALF_WIDTH + Config.SIDEWALK_SETBACK + Config.LANE_OFFSET and behind < _straight_along(car, pos)
	if not u_turn and not same_street:
		return false
	var saved: Array[Vector2i] = car.route.duplicate()
	if not car.route.is_empty() and car.route[0] == car.cell:
		car.route.pop_front()   # die Route beginnt jetzt an der Kreuzung hinter ihm (dort landet er)
	if _try_loop(car, pos, LoopReason.PLAYER, behind - 1.5 if same_street else -1.0):
		return true
	car.route.assign(saved)
	if last_loop_refusal in ["GAP", "AIRSPACE", "SPACING", "BUDGET"]:
		car.loop_wish = LoopReason.PLAYER
		car.loop_at = 0.0
		car.loop_retry = 0.25
	return false


func _loop_refuse(reason: String) -> bool:
	last_loop_refusal = reason
	loop_stats[reason] = int(loop_stats.get(reason, 0)) + 1
	return false


## Wende in der Luft versuchen. Liefert true, wenn der Wagen abhebt (ab dem nächsten Bild führt _loop_step).
## back_hint >= 0: so weit hinter dem Startpunkt soll er landen (Spielerziel). ignore_traffic: nur für Tests.
## Prüfungen, billigste zuerst – jede Ablehnung nennt ihren Grund (last_loop_refusal, loop_stats).
func _try_loop(car: Car, pos: Vector3, reason: int, back_hint := -1.0, ignore_traffic := false) -> bool:
	var forced := reason == LoopReason.PLAYER or reason == LoopReason.TEST
	if not forced:
		if _loop_evals >= LOOP_EVALS_PER_FRAME:
			return false   # nur der Takt (höchstens zwei Prüfungen je Bild), kein Ablehnungsgrund
		_loop_evals += 1
	# Zustand: nur auf der eigenen Spur der Geraden, schwebend, nicht lahmgelegt, nicht im Stasisfeld
	if car.looping or car.asleep or car.parked or car.at_curb or car.gliding or car.turning_back or car.flyer \
			or car.crashing or not is_instance_valid(car.node):
		return _loop_refuse("STATE")
	if not _on_lane_straight(car) or car.leg_dir == Vector3.ZERO or car.points.size() < 2:
		return _loop_refuse("STATE")
	if car.disabled_time > 0.0 or car.slow < 0.5 or car.lift < 0.9 \
			or (car.loop_cool > 0.0 and reason != LoopReason.TEST):
		return _loop_refuse("STATE")
	if not forced and (car.halt_time > 0.0 or car.arrived):
		return _loop_refuse("STATE")
	var dir := car.leg_dir
	var to_curve := _path_length(car, pos, car.curve_from)
	if car.has_lock and not _front_before_crosswalk(car, to_curve):
		return _loop_refuse("COMMITTED")   # Stoßstange schon auf dem Zebrastreifen: die Sperre gilt
	if not _has_way_back(car):
		return _loop_refuse("DEAD")
	# Budget: wenige gleichzeitig, nie zwei Wenden nebeneinander (Luft oder Boden)
	if not forced and _loopers.size() >= LOOP_MAX_ACTIVE:
		return _loop_refuse("BUDGET")
	if reason != LoopReason.TEST:
		for other: Car in _loopers:
			var r := other.node.position - pos
			if Vector2(r.x, r.z).length() < LOOP_SPACING:
				return _loop_refuse("SPACING")
		for other: Car in _cars_near(pos):
			if other.turning_back:
				var r2 := other.node.position - pos
				if Vector2(r2.x, r2.z).length() < LOOP_SPACING:
					return _loop_refuse("SPACING")
	if not _loop_type_ok(car.type_name):
		return _loop_refuse("TYPE")   # Feuerwehr: Bodenwende (eigener Grund, damit „SIZE“ nur die Geometrie zählt)
	# Größe gegen die Deckenstufe (unter dem Skywalk nur der flache Looping, dafür sind lange Kästen zu groß)
	var standing := car.speed < LoopTurn.STAND_SPEED
	var ceiling := LOOP_CEILING_SKYWALK if _skywalk_street(pos, dir) else LOOP_CEILING
	var dims := Vector3(car.half_length * 2.0, car.half_width * 2.0, car.half_height * 2.0)
	var rr := _loop_r(car, ceiling, standing)
	if not LoopTurn.loopable(rr, dims.x):
		return _loop_refuse(_size_refusal(car, ceiling, standing))
	# Raum entlang der Geraden. Vorn: in niedriger Höhe höchstens bis zur Haltelinie (Zebrastreifen) und nie in eine
	# Figur oder einen Vordermann. Der rollende Salto kommt tief unten gut R + halbe Länge nach vorn (Limousine 4,4 m).
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var from_prev := _straight_along(car, pos)
	var to_next := _to_next_junction(car, pos, from_prev)
	var fwd_room := to_next - (half_street + Config.CROSSWALK_OFFSET + Config.CROSSWALK_WIDTH + 0.5) - car.half_length
	fwd_room = minf(fwd_room, _loop_front_room(car, pos, dir))
	# Startpunkt auf der Spurmitte (die kleine Abweichung des Wagens blendet der Eintritt aus): Die Landestelle liegt
	# dann genau auf der Mitte der Gegenspur
	var p0 := _lane_foot(car, pos, dir)
	var g0 := Terrain.height_at(p0.x, p0.z) if Terrain.active else 0.0
	var panic := car.panic_time > 0.0 or car.rush_time > 0.0
	var side := 2.0 * _lane_off(car)
	var road_hw := _road_hw(car)
	var plan := LoopTurn.make(p0, dir, side, dims, car.speed, rr, standing, g0, g0, panic)
	if not standing and LoopTurn.front_reach(plan) - car.half_length > fwd_room:
		# Kein Hochziehen aus voller Fahrt gegen eine Wand. Zufall und geplante Wenden warten auf eine bessere Stelle;
		# Flucht, Stau und Spielerziel wenden aus dem Stand (er bremst auf der Stelle und steigt senkrecht).
		if reason == LoopReason.RANDOM or reason == LoopReason.PLANNED or reason == LoopReason.TEST:
			return _loop_refuse("ROOM")
		standing = true
		rr = _loop_r(car, ceiling, true)
		if not LoopTurn.loopable(rr, dims.x):
			return _loop_refuse(_size_refusal(car, ceiling, true))
		plan = LoopTurn.make(p0, dir, side, dims, car.speed, rr, true, g0, g0, panic)
	if standing and LoopTurn.front_reach(plan) - car.half_length > fwd_room + 0.3:
		return _loop_refuse("ROOM")   # auch der Bremsweg aus dem Rollen passt nicht mehr
	# Hinten: Die Landestelle liegt hinter der Haltelinie der Kreuzung hinter ihm – sonst stünde er auf dem Zebrastreifen
	# oder in der Gegenkurve, und _reverse_leg bekäme keine saubere Gerade
	var max_back := from_prev - (half_street + _stop_gap + car.half_length + 0.5)
	var back := _loop_back(plan, max_back, back_hint)
	if is_inf(back):
		return _loop_refuse("ROOM")
	if not _loop_takeoff_clear(car, plan):
		return _loop_refuse("CURB")
	LoopTurn.set_landing(plan, back, 0.0)
	var land := LoopTurn.land_point(plan)
	if not _loop_curb_clear(car, land, -dir):
		# Breiter Kasten neben einem Abgestellten: etwas weiter oder näher landen, sonst nicht hier
		var moved := false
		for alt: float in [back + 2.0, back - 2.0, back + 4.0]:
			if alt < LoopTurn.back_min(plan) or alt > minf(max_back, LoopTurn.back_max(plan)):
				continue
			if _loop_curb_clear(car, land - dir * (alt - back), -dir):
				back = alt
				LoopTurn.set_landing(plan, back, 0.0)
				land = LoopTurn.land_point(plan)
				moved = true
				break
		if not moved:
			return _loop_refuse("CURB")
	if Terrain.active:
		plan.g1 = Terrain.height_at(land.x, land.z)
		if plan.g1 < g0 - 4.0:
			return _loop_refuse("TERRAIN")   # steil bergab: der Sturz würde zum Absturz
	# Kopffreiheit (Häuser, Brücken, Decks, Pfeiler: EINE Physikabfrage). Stößt der hohe Looping an, die flache Stufe.
	if not _loop_headroom(plan, ceiling, road_hw):
		if ceiling <= LOOP_CEILING_SKYWALK:
			return _loop_refuse("HEADROOM")
		ceiling = LOOP_CEILING_SKYWALK
		rr = _loop_r(car, ceiling, standing)
		if not LoopTurn.loopable(rr, dims.x):
			return _loop_refuse("HEADROOM")
		plan = LoopTurn.make(p0, dir, side, dims, car.speed, rr, standing, g0, plan.g1, panic)
		back = _loop_back(plan, max_back, back_hint)
		if is_inf(back):
			return _loop_refuse("HEADROOM")
		LoopTurn.set_landing(plan, back, 0.0)
		land = LoopTurn.land_point(plan)
		if not _loop_headroom(plan, ceiling, road_hw) or not _loop_curb_clear(car, land, -dir):
			return _loop_refuse("HEADROOM")
	if not ignore_traffic:
		if not _loop_airspace_clear(plan, ceiling):
			return _loop_refuse("AIRSPACE")
		if _loop_gap(car, land, -dir, plan.total, panic, false) >= 0.0:
			return _loop_refuse("GAP")
		if not _loop_side_clear(car, plan):
			return _loop_refuse("SIDE")
	_start_loop(car, plan, reason)
	return true


## Landestelle (so weit hinter p0) für einen frischen Plan: die natürliche des Loopings, näher am Start, wenn sonst bis zur
## Haltelinie hinter ihm kein Auslauf bliebe (LOOP_LAND_ROLLOUT), beim Spielerziel back_hint. INF = passt nicht.
## Negativ ist erlaubt: Seit der Schraube (loop_turn Runde 4) landet er neben dem Start, mit dem Gleiten etwas davor.
func _loop_back(plan: LoopTurn.Plan, max_back: float, back_hint: float) -> float:
	var b_min := LoopTurn.back_min(plan)
	var back := plan.back_nat
	if back_hint >= 0.0:
		back = clampf(back_hint, b_min, LoopTurn.back_max(plan))
	else:
		back = minf(back, maxf(b_min, max_back - LOOP_LAND_ROLLOUT))
	back = minf(back, max_back)
	if back < b_min:
		return INF
	# Nach dem Aufsetzen mindestens LOOP_LAND_ROLL_MIN bis zur Haltelinie (Spielerziel ausgenommen: dort hält er ohnehin)
	if back_hint < 0.0 and max_back - back < LOOP_LAND_ROLL_MIN:
		return INF
	return back


## Eigene Spur hinter ihm (siehe LOOP_SIDE_BELOW): Lange/breite Kästen ragen tief im Sturz über die Mittellinie zurück.
## Steht oder fährt dort ein Wagen, dessen Dach höher reicht, wartet die Wende. Wer dahinter fährt, rückt auf (im
## Anstieg fährt er unter ihm durch) – mit seinem Tempo über die ganze Dauer vorausgesagt. Schmale Wagen: ein Vergleich.
func _loop_side_clear(car: Car, plan: LoopTurn.Plan) -> bool:
	var sh: Dictionary = LoopTurn.shape(plan)
	var side_h := float(sh["side_h"])
	if side_h >= LOOP_SIDE_BELOW:
		return true
	# Längs von der Landestelle (weiter zurück: die Nachprüfung im Scheitel darf bis 3 m strecken) bis zum Anfang des Sturzes
	# (shape rechnet ohne das Gleiten beim Abheben: der Sturz liegt um stop_d weiter vorn)
	var lo := float(sh["side_from"]) + plan.stop_d - maxf(0.0, plan.back - plan.back_nat) - 3.0 - 1.0
	var hi := float(sh["side_to"]) + plan.stop_d + 1.0
	var right := plan.f.cross(Vector3.UP)
	for other: Car in _cars_near(plan.p0 + plan.f * (0.5 * (lo + hi))):
		if other == car or other.looping:
			continue
		if HOVER_HEIGHT + 2.0 * other.half_height <= side_h - 0.1:
			continue   # flach genug: der Kasten streicht über ihn hinweg
		var r := other.node.position - plan.p0
		if absf(r.x * right.x + r.z * right.z) >= LANE_CLEARANCE_CARS:
			continue   # nicht in der eigenen Spur
		var along := r.x * plan.f.x + r.z * plan.f.z
		var v_o := other.speed if other.heading.dot(plan.f) > 0.5 else 0.0
		if along + other.half_length + v_o * plan.total > lo and along - other.half_length < hi:
			return false
	return true


## Platz nach vorn für die Karosseriemitte in niedriger Höhe: bis zur nächsten Figur (WALKER_GAP vor der Stoßstange)
## oder zum nächsten Wagen/Wrack in der eigenen Spur. INF, wenn nichts davor steht.
func _loop_front_room(car: Car, pos: Vector3, dir: Vector3) -> float:
	var room := INF
	var right := dir.cross(Vector3.UP)
	for walker: Node3D in _nearby_walkers(pos):
		var w := walker.global_position - pos
		var ahead := w.x * dir.x + w.z * dir.z
		if ahead > 0.0 and ahead < 12.0 and absf(w.x * right.x + w.z * right.z) < car.half_width + 0.6:
			room = minf(room, ahead - car.half_length - WALKER_GAP)
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var r := other.node.position - pos
		var ahead := r.x * dir.x + r.z * dir.z
		if ahead > 0.0 and ahead < 16.0 and absf(r.x * right.x + r.z * right.z) < LANE_CLEARANCE_CARS:
			room = minf(room, ahead - car.half_length - other.half_length - 0.8)
	for wreck in wrecks:
		if is_instance_valid(wreck):
			var ahead := _ahead_in_lane(wreck_rel(wreck, pos, dir), dir, right, 16.0, LANE_CLEARANCE_CARS)
			if ahead < INF:
				room = minf(room, ahead - car.half_length - 3.0)
	return room


## Kopffreiheit über der ganzen Bahn: eine Kiste über der Fahrbahn (± road_hw um die Straßenmitte – Vordächer und
## Haltestellen am Gehweg zählen nicht), längs vom hintersten Punkt (Landestelle, samt der Streckung, die die
## Nachprüfung im Scheitel noch wählen darf) bis zur Front ganz vorn, hoch von 1,5 m (loser Kram, Poller) bis zur
## höchsten Ecke (höchstens die Decke). Trifft Gebäude, Brücken, Decks, Pfeiler und Originalobjekte auf LAYER_BUILDINGS.
## Das Skywalk-Deck hat keine Kollision – das deckt die Deckenstufe ab.
func _loop_headroom(plan: LoopTurn.Plan, ceiling: float, road_hw := ROAD_HALF_WIDTH) -> bool:
	if not is_inside_tree():
		return true
	var sh: Dictionary = LoopTurn.shape(plan)
	var fwd := float(sh["front_all"]) + plan.stop_d + 0.5
	var rear := minf(float(sh["back_all"]) - maxf(0.0, plan.back - plan.back_nat), -plan.back - plan.hl) - 3.5
	var lo := minf(plan.g0, plan.g1) + 1.5
	var hi := maxf(plan.g0, plan.g1) + minf(ceiling, float(sh["top"]) + 0.2)
	_loop_box.size = Vector3(2.0 * road_hw, hi - lo, fwd - rear)
	var centre := plan.p0 + plan.f * ((fwd + rear) * 0.5) + plan.left * (plan.side * 0.5) \
		+ Vector3.UP * ((lo + hi) * 0.5)
	_loop_query.transform = Transform3D(Basis(Vector3.UP, plan.yaw0), centre)
	return get_world_3d().direct_space_state.intersect_shape(_loop_query, 1).is_empty()


## Luftraum ohne Physik: Polizeidrohnen (5,8 m über den Spuren) und Flugwagen unterhalb der Decke (Start, Landung).
## Reiseflug (10 m) und Deko-Verkehr (12–16 m) liegen darüber. Eine Drohne (Mitte 5,8 m) kann nur den HOHEN Teil der
## Bahn treffen – vom steilen Anstieg (0,3 π, vorn über p0 + R) bis tief in den Sturz (1,7 π, über der Zielspur) – und
## nur in der Zeit, in der der Wagen dort ist. Gezählt wird ihre Flugstrecke in genau diesem Zeitfenster (Richtung ×
## Tempo). Ein fester Umkreis sperrte auf der kleinen Karte (14 Drohnen über 12 Straßen) fast jede Wende.
func _loop_airspace_clear(plan: LoopTurn.Plan, ceiling: float) -> bool:
	var sh: Dictionary = LoopTurn.shape(plan)
	var mid := plan.p0 + plan.f * (-0.5 * plan.back) + plan.left * (plan.side * 0.5)
	var top := maxf(plan.g0, plan.g1) + minf(ceiling, float(sh["top"]))
	if drones != null:
		var seg_a := plan.p0 + plan.f * (float(sh["front_all"]) - plan.hl + plan.stop_d)
		var seg_b := plan.p0 + plan.f * (-plan.back + 0.9 * plan.r) + plan.left * plan.side
		var t0 := LoopTurn.time_at(plan, 0.3 * PI)
		var t1 := LoopTurn.time_at(plan, 1.7 * PI)
		var clear := 3.0 + plan.hw
		for d in drones.drones:
			if d.asleep or not is_instance_valid(d.node):
				continue
			var p: Vector3 = d.node.global_position
			if p.y - 1.0 > top:
				continue
			var head: Vector3 = d.heading
			var vel := Vector3(head.x, 0.0, head.z).normalized() * float(d.speed)
			var flat := Vector3(p.x, 0.0, p.z)
			var pts := Geometry3D.get_closest_points_between_segments(seg_a, seg_b, flat + vel * t0, flat + vel * t1)
			if pts[0].distance_to(pts[1]) < clear:
				return false
	for flyer: Car in _flyers:
		if not is_airborne(flyer) or not is_instance_valid(flyer.node):
			continue
		var q := flyer.node.global_position
		if q.y < top + 1.5 and Vector2(q.x - mid.x, q.z - mid.z).length() < 25.0:
			return false
	return true


## Landeplatz frei? land = flache Mitte der Zielspur, land_dir = neue Fahrtrichtung, t_rem = Sekunden bis zum
## Aufsetzen. -1 = frei; sonst die Höhe, die er für HOLD über dem Platz braucht (0: nichts direkt darunter).
## Wagen auf der Zielspur werden mit ihrem Tempo vorausgesagt: Vor ihm muss beim Aufsetzen Luft sein (er käme mit
## V_LAND von oben), hinter ihm Bremsweg. hold_mode (er schwebt schon darüber und steht im Autoraster): Wer hinter ihm
## wartet, wartet auf IHN und zählt nicht – nur, wer unter der Landefläche steht oder direkt davor.
## brake_k: Anteil von LOOP_SOFT_BRAKE, mit dem er nach dem Aufsetzen auf einen Langsameren zurollen darf – beim
## Abheben 1 (sanft), bei der Nachprüfung im Scheitel 2: Die Schlange davor wuchs sonst oft in den 1,6 s bis dahin
## über die Grenze, und er ging ins HOLD, obwohl ein etwas festeres Ausrollen (6 m/s², Nase 2° hoch) gereicht hätte.
func _loop_gap(car: Car, land: Vector3, land_dir: Vector3, t_rem: float, reckless: bool, hold_mode: bool,
		brake_k := 1.0) -> float:
	var need := -1.0
	var right := land_dir.cross(Vector3.UP)
	var v_land := LoopTurn.V_LAND
	var seen := {}
	for probe: Vector3 in [land, land - land_dir * 16.0]:
		for other: Car in _cars_near(probe):
			if other == car or other.looping or seen.has(other):
				continue
			seen[other] = true
			var rel := other.node.position - land
			if absf(rel.x * right.x + rel.z * right.z) >= 2.4:
				continue   # nicht auf der Zielspur
			var along := rel.x * land_dir.x + rel.z * land_dir.z
			var v_o := other.speed if other.heading.dot(land_dir) > 0.5 and not other.stuck else 0.0
			var at := along + v_o * t_rem
			# Wer ohne Sperre auf die Kreuzung vor der Landestelle zufährt, hält an ihrer Haltelinie – die Vorhersage
			# „fährt mit seinem Tempo weiter“ endete sonst hinter der Kreuzung, obwohl er direkt vor der Landestelle
			# bremst. Testlauf 2026-09-29: Transporter von hinten mit 8,5 m/s, vorhergesagt 14,8 m voraus, stand beim
			# Aufsetzen 4,9 m voraus (Haltelinie) – 0,11 m Luft zwischen den Karosserien.
			if v_o > 0.0 and not other.has_lock and _on_lane_straight(other):
				var stop_at := _stop_line_along(other, land, land_dir)
				if along <= stop_at + 0.5 and at > stop_at:
					at = maxf(along, stop_at)
					v_o = 0.0   # steht dort: volle Aufsetzstrecke als Abstand vorn
			var overlap := car.half_length + other.half_length + 0.5
			var conflict := false
			if hold_mode:
				# Wer hinter ihm wartet, wartet auf ihn. Wer aber noch anrollt und nicht mehr vor ihm halten kann (Bremsweg),
				# zählt – sonst setzte er sich vor einem heranfahrenden Wagen ab (Dauertest: Motorrad auf Streifenwagen)
				var stop := v_o * v_o / (2.0 * BRAKING) + 1.0 if v_o > 0.5 else 0.0
				conflict = at > -(overlap + stop) and at < overlap + 0.5
			else:
				# Vorn: nicht nur Luft zum Aufsetzen, sondern so viel, dass er danach noch ein Stück rollt – landete er
				# in LOOK_AHEAD_CARS hinter einem Stehenden, bremste er sofort auf 0 (Richter Runde 1: „setzt auf, parkt“).
				# Dazu der Weg, auf dem er vom Aufsetztempo mit LOOP_SOFT_BRAKE auf das Tempo des Vordermanns kommt
				# (_loop_soft_cap) – vorher v²/28, dann gab er Gas und bremste voll (Richter Runde 3)
				var ahead := maxf(other.half_length + car.half_length + 3.0, LOOK_AHEAD_CARS + LOOP_LAND_ROLL) 					+ pow(maxf(0.0, v_land - v_o), 2.0) / (2.0 * LOOP_SOFT_BRAKE * brake_k)
				var behind := other.half_length + car.half_length + LOOK_AHEAD_CARS + v_o * v_o / 28.0
				conflict = at > -behind and at < ahead
			if conflict:
				need = maxf(need, other.half_height * 2.0 + 0.3 if absf(at) < overlap else 0.0)
	# Wer gerade die Kreuzung vor ihm hält und auf die Zielspur abbiegt (steht noch quer im Raster)
	var holder: Car = _junction_owner.get(car.cell)
	if holder != null and holder != car and holder.direction.dot(land_dir) > 0.5 and not hold_mode:
		var hr := holder.node.position - land
		var at_h := hr.x * land_dir.x + hr.z * land_dir.z + holder.speed * t_rem
		if at_h > -(holder.half_length + car.half_length + LOOK_AHEAD_CARS) and at_h < car.half_length + holder.half_length + 3.0:
			need = maxf(need, 0.0)
	# Wracks und gelandete Flugwagen in der Zielspur
	for wreck in wrecks:
		if is_instance_valid(wreck) and _near_landing(wreck.position - land, land_dir, right, car,
				wreck_excess(wreck, land_dir)):
			need = maxf(need, 2.2)
	for flyer: Car in _lane_blocks:
		if _near_landing(flyer.node.position - land, land_dir, right, car):
			need = maxf(need, 2.2)
	# Eine andere Wende landet dort
	for other: Car in _loopers:
		if other == car or other.lp == null:
			continue
		var lo := LoopTurn.land_point(other.lp)
		if Vector2(lo.x - land.x, lo.z - land.z).length() < car.half_length + other.half_length + 2.0:
			need = maxf(need, other.half_height * 2.0 + 0.3)
	# Figuren auf der Landefläche (Panik/Gefecht: egal – dann _run_over beim Aufsetzen)
	if not reckless:
		for walker: Node3D in _nearby_walkers(land):
			var w := walker.global_position - land
			var wa := w.x * land_dir.x + w.z * land_dir.z
			if wa > -(car.half_length + 1.5) and wa < car.half_length + 1.0 \
					and absf(w.x * right.x + w.z * right.z) < car.half_width + 0.5:
				need = maxf(need, LOOP_HOLD)
	return need


## Nach dem Aufsetzen: Wunschtempo, mit dem er bei LOOP_SOFT_BRAKE genau dort zum Stehen kommt, wo ihn die normale
## Abstandsregel (_blocker: LOOK_AHEAD_CARS bzw. Längen + 1 m) anhielte – plus das Tempo des Vordermanns. Nur der
## gelandete Wagen, LOOP_SOFT_TIME lang (ein Durchlauf über die 3 x 3 Rasterzellen, wie _blocker). INF = frei.
func _loop_soft_cap(car: Car, pos: Vector3) -> float:
	var cap := INF
	var fwd := car.heading
	var right := fwd.cross(Vector3.UP)
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var rel := other.node.position - pos
		var ahead := rel.x * fwd.x + rel.z * fwd.z
		if ahead <= 0.5 or absf(rel.x * right.x + rel.z * right.z) >= LANE_CLEARANCE_CARS or other.heading.dot(fwd) < 0.2:
			continue
		var room := ahead - maxf(LOOK_AHEAD_CARS, car.half_length + other.half_length + 1.0) - 0.3
		cap = minf(cap, other.speed + sqrt(2.0 * LOOP_SOFT_BRAKE * maxf(0.0, room)))
	return cap


## HOLD: freier Platz auf der Zielspur, zuerst 4/8/12 m WEITER (in der neuen Richtung – weg vom Verkehr, der von hinten
## kommt), erst dann zurück; nie vor die Haltelinie der Kreuzung vor ihm und nie nah an die Ausfahrt der Kreuzung
## hinter ihm: Wer dort aus der Kurve kommt, sähe ihn erst geradeaus und zu spät. Liefert den neuen plan.shift oder INF.
func _loop_free_spot(car: Car, plan: LoopTurn.Plan, ignore_walkers: bool) -> float:
	var land_dir := -plan.f
	var here := LoopTurn.land_point(plan)
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	# Nicht bis knapp vor die Haltelinie rücken (LOOP_LAND_ROLLOUT): Richter Runde 3 sah den Streifenwagen nach dem
	# Rücken 0,36 s nach dem Aufsetzen an der Haltelinie stehen – „setzt auf, parkt“
	var keep_ahead := half_street + _stop_gap + car.half_length + 0.5 + LOOP_LAND_ROLLOUT
	var keep_behind := half_street + TURN_LEAD + car.half_length + LOOK_AHEAD_CARS + 4.0
	for off: float in [4.0, 8.0, 12.0, -4.0, -8.0]:
		var p := here + land_dir * off
		var room := _hold_room(car, p, land_dir)
		if room.x < keep_ahead or room.y < keep_behind:
			continue
		# Auch die Mitte des Weges: Er rückt in Schwebehöhe (tief: LOOP_HOLD_LOW) und darf über niemanden hinweg
		var mid := here + land_dir * (off * 0.5)
		if _loop_gap(car, p, land_dir, LOOP_SLIDE_TIME + 0.6, ignore_walkers, true) < 0.0 \
				and _loop_gap(car, mid, land_dir, LOOP_SLIDE_TIME * 0.5, ignore_walkers, true) < 0.0 \
				and _loop_curb_clear(car, p, land_dir) and _loop_curb_clear(car, mid, land_dir):
			return plan.shift + off
	return INF


## Breite Kästen (Coupé 3,0 m, Taxi 3,3 m, Laster 3,4 m, Transporter 3,5 m auf der 3-m-Spur) ragen über den
## Bordstein in die Parkreihe. Im Vorbeifahren streifen sie sie nur (so fährt der Verkehr ohnehin), aber im steilen
## Abstieg 1–2 m hoch taucht die Nase von oben in das Dach eines Abgestellten (Richter Runde 1: Transporter 0,46 m im
## Streifentransporter, 0,21 m im Coupé). Darum keine Landestelle, neben der ein Abgestellter (auch am Bordstein
## haltend oder dorthin gleitend) in die eigene Breite reicht – längs über den tiefen Teil des Abstiegs (er kommt in
## der neuen Richtung von hinten) und die Aufsetzstelle. Schmale Wagen zahlen nur den ersten Vergleich; breite gehen
## einmal über alle Wagen (nur beim Abheben, im Scheitel und beim Rücken im HOLD – nie je Bild).
func _loop_curb_clear(car: Car, land: Vector3, land_dir: Vector3) -> bool:
	if car.half_width < LOOP_CURB_HW:
		return true
	var right := land_dir.cross(Vector3.UP)
	for other: Car in cars:
		if other == car or other.flyer or not (other.parked or other.at_curb or other.gliding):
			continue
		var r := _curb_position(other) - land
		var lat := absf(r.x * right.x + r.z * right.z)
		if lat < 1.5 or lat > 6.5 or lat - other.half_width > car.half_width + LOOP_CURB_CLEAR:
			continue   # in der Spur (das prüft _loop_gap), weit weg oder reicht nicht bis in die eigene Breite
		var along := r.x * land_dir.x + r.z * land_dir.z
		var reach := car.half_length + other.half_length
		if along > -(reach + LOOP_CURB_BEHIND) and along < reach + 0.5:
			return false
	return true


## Breite Kästen beim ABHEBEN: Im Hochziehen steht die Karosserie senkrecht über der eigenen Spur. Ragt ein Abgestellter
## (auch am Bordstein haltend oder dorthin gleitend) in die eigene Breite, stiege der Kasten sichtbar durch dessen Seite
## (Testlauf Runde 3: Transporter 0,29 m im abgestellten Laster, 49 Bilder vom Abheben bis 3 m Höhe). Längs vom Heck
## beim Start bis zur Front ganz vorn. Schmale Wagen zahlen nur den ersten Vergleich.
func _loop_takeoff_clear(car: Car, plan: LoopTurn.Plan) -> bool:
	if car.half_width < LOOP_CURB_HW:
		return true
	var right := plan.f.cross(Vector3.UP)
	var reach := LoopTurn.front_reach(plan)
	for other: Car in cars:
		if other == car or other.flyer or not (other.parked or other.at_curb or other.gliding):
			continue
		var r := _curb_position(other) - plan.p0
		var lat := absf(r.x * right.x + r.z * right.z)
		if lat < 1.5 or lat > 6.5 or lat - other.half_width > car.half_width + LOOP_CURB_CLEAR:
			continue
		var along := r.x * plan.f.x + r.z * plan.f.z
		if along > -(car.half_length + other.half_length) and along < reach + other.half_length:
			return false
	return true


static func _near_landing(rel: Vector3, land_dir: Vector3, right: Vector3, car: Car, ext := Vector2.ZERO) -> bool:
	var along := rel.x * land_dir.x + rel.z * land_dir.z
	return absf(rel.x * right.x + rel.z * right.z) < 2.4 + ext.y and along > -(car.half_length + 6.0 + ext.x) \
		and along < car.half_length + 4.0 + ext.x


## Abheben: Plan übernehmen, Eintritt festhalten (t = 0 ergibt exakt die Lage aus _place), Sperre frei, Uhren zurück.
func _start_loop(car: Car, plan: LoopTurn.Plan, reason: int) -> void:
	LoopTurn.set_entry(plan, car.node.transform, car.pitch + car.vis_pitch,
		angle_difference(plan.yaw0, car.yaw) + car.vis_yaw, car.bank + car.roll)
	var keep := _route_starts_behind(car)
	car.looping = true
	car.lp = plan
	car.lp_t = 0.0
	car.lp_phase = LoopPhase.FLIGHT
	car.lp_reason = reason
	car.lp_committed = false
	car.lp_reckless = car.panic_time > 0.0 or car.rush_time > 0.0
	# Gewollte Wende (Spieler, geplant, Zufall, Flucht): Route ab der Kreuzung hinter ihm behalten. Festgefahren: neu
	# planen OHNE die Spur, aus der er kommt (_route_back) – das Hindernis bleibt ja stehen.
	car.lp_keep_route = reason != LoopReason.STUCK and keep
	car.lp_hold_t = 0.0
	car.lp_check = 0.0
	car.lp_slide_t = -1.0
	car.lp_slide_at = 0.0
	car.lp_prev = car.node.transform.origin + car.node.transform.basis.y * car.half_height
	car.lp_fx_down = false
	car.air = 0.0
	car.loop_wish = LoopReason.NONE
	car.stuck = false
	car.stuck_time = 0.0
	car.lock_stuck = false
	car.car_wait = 0.0
	car.escape_time = 0.0
	car.figure_watch = null
	car.figure_time = 0.0
	car.creep_watch = null
	car.creep_time = 0.0
	car.creep_walker = null
	if reason == LoopReason.PLAYER:
		car.arrived = false   # ein Spielerwagen, der schon stand (Ziel dahinter), fährt nach der Landung zum Ziel
	car.halt_time = 0.0       # wer abhebt, hält für niemanden mehr (sonst stünde er nach der Landung sofort)
	_release_lock(car)
	wake_car(car, plan.total + 3.0)
	_loopers.append(car)
	loop_stats["started"] = int(loop_stats.get("started", 0)) + 1
	var why: String = LoopReason.keys()[reason]
	loop_stats[why] = int(loop_stats.get(why, 0)) + 1
	last_loop_refusal = ""
	_loop_trail_build(car)
	# Kein Rotorpfeifen mehr beim Abheben (Nutzer 2026-10-21: „Helicopter-Geräusch ganz entfernen“).


## Ein Bild der Wende. Die Zeit läuft mit slow (Stasis = Zeitlupe). EMP hält sie NICHT an: Ein Wagen, der kopfüber in
## der Luft einfröre, bräuchte eine Absturzlogik – disabled_time läuft erst nach dem Aufsetzen ab (dann sackt er).
func _loop_step(car: Car, delta: float, t: float) -> void:
	var plan: LoopTurn.Plan = car.lp
	if plan == null:
		_end_loop(car)
		return
	_update_lightbar(car, delta, t)
	var dt := delta * car.slow
	var land := LoopTurn.land_point(plan)
	var finished := false
	var spill_t := 0.0   # Rest des Bildschritts nach dem Aufsetzen (senkrecht weiter ins Kissen, siehe _finish_loop)
	if car.lp_phase == LoopPhase.FLIGHT:
		var before := car.lp_t
		var spill := car.lp_t + dt - plan.total
		spill_t = maxf(0.0, spill)
		car.lp_t = minf(plan.total, car.lp_t + dt)
		if spill > 0.0 and plan.hold <= 0.0 and car.lp_committed:
			# Rest des Bildschritts fährt er schon mit dem Aufsetztempo weiter – sonst stünde er im Übergabebild fast still
			# (Testlauf Runde 2: 0,26 statt 5,7 m/s in einem 0,05-s-Bild, danach 6,0 m/s)
			plan.shift += plan.v_fin * spill
		# Im Scheitel den Landeplatz nachprüfen: Die Korrektur streckt erst den Sturz (ab 1,25 π), die Schwebehöhe wirkt
		# ab 1,2 π – beides lässt sich hier noch ändern, ohne dass die Bahn springt
		if not car.lp_committed and car.lp_t >= plan.t_top:
			car.lp_committed = true
			_loop_commit(car)
			land = LoopTurn.land_point(plan)
		LoopTurn.pose(plan, car.lp_t)
		if before < plan.t_lift and car.lp_t >= plan.t_lift:
			_loop_ring(car, Vector3(plan.c.x, plan.g0, plan.c.z), false)
		if not car.lp_fx_down and plan.hold <= 0.0 and car.lp_t >= plan.total - 0.04:
			car.lp_fx_down = true
			_loop_ring(car, Vector3(land.x, plan.g1, land.z), true)
		if car.lp_trail != null:
			car.lp_trail.set_instance_shader_parameter("head", plan.theta / TAU)
		if plan.hold <= 0.0:
			var t_late := 0.5 * (plan.t_warn + plan.total)
			if (before < plan.t_warn and car.lp_t >= plan.t_warn) or (before < t_late and car.lp_t >= t_late):
				_loop_dodge(car, land, -plan.f)
		if car.lp_t >= plan.total:
			_loop_trail_release(car)
			if plan.hold > 0.0:
				car.lp_phase = LoopPhase.HOLD
				car.lp_hold_t = 0.0
				car.lp_check = 0.0
			else:
				finished = true
	elif car.lp_phase == LoopPhase.HOLD:
		# Über dem besetzten Landeplatz schweben (er steht im Autoraster: der Verkehr dahinter wartet auf ihn), bis frei
		# ist. Bleibt er besetzt (ein Wagen, der dort steht und nicht wegfährt), rückt er über der Spur weiter.
		car.lp_hold_t += dt
		if car.lp_slide_t >= 0.0:
			car.lp_slide_t = minf(1.0, car.lp_slide_t + dt / LOOP_SLIDE_TIME)
			plan.shift = lerpf(car.lp_slide_from, car.lp_slide_to, LoopTurn.s3(car.lp_slide_t))
			if car.lp_slide_t >= 1.0:
				car.lp_slide_t = -1.0
				car.lp_check = 0.0
			land = LoopTurn.land_point(plan)
		# Nase legt sich vom Bremsen (HOLD_FLARE) auf die Schwebelage, dazu Wippen und Wiegen (blenden ein: kein Sprung)
		car.lp_nose = (LOOP_HOVER_PITCH - LoopTurn.HOLD_FLARE) * LoopTurn.s3(car.lp_hold_t / 0.7)
		_loop_hover_sway(car, plan, car.lp_nose, 0.0, 1.0)
		LoopTurn.pose(plan, plan.total)
		plan.thrust = LOOP_HOLD_THRUST
		car.lp_check -= delta
		if car.lp_check <= 0.0 and car.lp_slide_t < 0.0:
			car.lp_check = 0.2
			var ignore_walkers := car.lp_reckless or car.lp_hold_t > LOOP_HOLD_WALKERS
			if _loop_gap(car, land, -plan.f, 0.6, ignore_walkers, true) < 0.0:
				car.lp_phase = LoopPhase.SETTLE
				car.lp_settle_t = 0.0
				car.lp_settle_from = car.lp_nose
				car.lp_settle_shift = plan.shift
			elif car.lp_hold_t - car.lp_slide_at > LOOP_HOLD_SLIDE:
				car.lp_slide_at = car.lp_hold_t
				var to := _loop_free_spot(car, plan, ignore_walkers)
				if to != INF:
					car.lp_slide_from = plan.shift
					car.lp_slide_to = to
					car.lp_slide_t = 0.0
					loop_stats["slide"] = int(loop_stats.get("slide", 0)) + 1
	else:
		# Absetzen: Sinkweg als Hermite (oben Sinkrate 0, unten LOOP_SETTLE_VZ), dabei anschieben von 0 auf
		# LOOP_SETTLE_V (Weg V·T·s²/2 nach vorn), Nase von der Schwebelage auf „Gas geben“, Wiegen blendet aus
		car.lp_hold_t += dt
		car.lp_settle_t += dt
		var span := LOOP_SETTLE_TIME + LOOP_SETTLE_PER_M * plan.hold
		var s := minf(1.0, car.lp_settle_t / span)
		var h := plan.hold * (2.0 * s * s * s - 3.0 * s * s + 1.0) - LOOP_SETTLE_VZ * span * (s * s * s - s * s)
		plan.shift = car.lp_settle_shift + LOOP_SETTLE_V * (span * s * s * 0.5 + maxf(0.0, car.lp_settle_t - span))
		land = LoopTurn.land_point(plan)
		var nose := lerpf(car.lp_settle_from, LOOP_SETTLE_PITCH - LoopTurn.HOLD_FLARE, LoopTurn.s3(s))
		_loop_hover_sway(car, plan, nose, h - plan.hold, 1.0 - LoopTurn.s3(s))
		LoopTurn.pose(plan, plan.total)
		plan.thrust = LOOP_HOLD_THRUST
		if not car.lp_fx_down and s > 0.93:
			car.lp_fx_down = true
			_loop_ring(car, Vector3(land.x, plan.g1, land.z), true)
		finished = s >= 1.0
		spill_t = maxf(0.0, car.lp_settle_t - span)
	var ground := Terrain.height_at(plan.c.x, plan.c.z) if Terrain.active else 0.0
	LoopTurn.guard(plan, ground)
	car.node.transform = LoopTurn.transform(plan)
	# Für die anderen Systeme: Tempo (HUD, Ton; über 0,4 warten die Aussteiger, ein Klick wird kein Aussteigen),
	# flache Bahnrichtung (_blocker der anderen, Kampf), Boden und Höhe (Schatten, Ton)
	var moved := plan.c - car.lp_prev
	car.lp_prev = plan.c
	car.speed = maxf(1.0, moved.length() / maxf(delta, 0.0001))
	car.heading = plan.track
	car.yaw = wrapf(plan.yaw, -PI, PI)   # Gier der Karosserie: yaw0, in der Schraube gleitend auf yaw0 ± π
	if car.lp_t >= plan.t_top:
		# Hangneigung (nur für den Schattenfleck am Hang) ab dem Scheitel für die neue Richtung an der Landestelle
		car.pitch = plan.exit_tilt.x
		car.roll = plan.exit_tilt.y
	car.ground_y = ground
	car.air = plan.air
	car.ride_off = plan.air   # ungedeckelt: Höhe für den Luftschatten (contact_shadows)
	car.air_shadow = LoopTurn.s3(car.lp_t / LOOP_SHADOW_IN) if car.lp_phase == LoopPhase.FLIGHT else 1.0
	car.bank = 0.0
	car.vis_pitch = 0.0
	car.vis_yaw = 0.0
	_loop_glow(car, plan.thrust, plan.b.y.y)
	# Strahlrichtung des Scheinwerfers (lokal 14° unter −Z, vehicle_builder): ihr Höhenanteil
	_loop_headlight(car, true, car.air, -0.242 * plan.b.y.y - 0.970 * plan.b.z.y)
	if finished:
		if plan.hold <= 0.0:
			# Sinkrate, Tempo und Nickrate genau so, wie die Bahn endet: die Federn übernehmen ohne Knick
			_finish_loop(car, plan.vz_end, plan.v_fin, plan.pitch_v_end, spill_t)
		else:
			# Nickrate 0 wie am Ende des Absetzens: Das Nicken kommt aus dem Kissen (LOOP_NOD_PER_HEAVE). Ein fester Stoß von
			# 0,8 rad/s schob beim Transporter die Karosseriemitte in einem Bild um 1 m/s (Testlauf, hh 1,29 m)
			_finish_loop(car, LOOP_SETTLE_VZ, LOOP_SETTLE_V, 0.0, spill_t)


## HOLD und Absetzen: plan.extra = Nase (nose, rad hoch gegenüber der Endlage), Heben (lift, m) und Rollen in der neuen
## Richtung, dazu Wippen und Wiegen mit Stärke amp. Die Uhr ist lp_hold_t (läuft im Absetzen weiter), die Stärke blendet
## in den ersten 0,5 s ein – am Ende des Abstiegs ist extra also 0, die Lage springt nicht.
## SICHTBAR SCHWEBEN (Prüfung: „der Krankenwagen hängt 1,7 s starr 0,8 m hoch, ohne Schatten, ohne Wippen, klebt am
## Wagen dahinter – liest sich wie ein Fehler“): ±12 cm Heben (bei Zoom 34 gut 7 px), 2° Nicken, 3,4° Wiegen, langsam
## genug für ein Luftkissen (Periode 2,4 s); den Schatten zeichnet contact_shadows darunter (air_shadow).
func _loop_hover_sway(car: Car, plan: LoopTurn.Plan, nose: float, lift: float, amp: float) -> void:
	var ht := car.lp_hold_t
	var k := amp * LoopTurn.s3(ht / 0.5)
	plan.extra = Vector3(nose + k * 0.035 * sin(2.3 * ht + 0.3 * car.phase), lift + k * 0.12 * sin(2.6 * ht),
		k * 0.06 * sin(1.7 * ht + car.phase))


## Freie Passanten auf der Landefläche springen seitlich weg (siehe LOOP_DODGE_TIME). Die Fläche reicht längs vom tiefen
## Sturz (er kommt gut 3 m hinter der Landestelle herunter) bis zum Auslauf danach. Zweimal je Wende, eine Rasterabfrage.
func _loop_dodge(car: Car, land: Vector3, land_dir: Vector3) -> void:
	var right := land_dir.cross(Vector3.UP)
	for walker: Node3D in _nearby_walkers(land):
		if not walker.has_method("panic") or walker.get("controlled") == true or walker.get("in_combat") == true 				or walker.get("is_down") == true:
			continue
		var w := walker.global_position - land
		var along := w.x * land_dir.x + w.z * land_dir.z
		var side := w.x * right.x + w.z * right.z
		if along < -(car.half_length + 4.0) or along > car.half_length + 3.0 				or absf(side) > car.half_width + LOOP_DODGE_SIDE:
			continue
		# Rechts (neue Richtung) liegen Bordstein und Parkreihe, links die leere Spur, aus der er kam
		var away := right if side > LOOP_DODGE_RIGHT else -right
		walker.panic(walker.global_position - away * 4.0, LOOP_DODGE_TIME)
		loop_stats["dodge"] = int(loop_stats.get("dodge", 0)) + 1


## Nachprüfung im Scheitel (Rest der Zeit bis zum Aufsetzen). Besetzt: 1,5 bzw. 3 m weiter hinten landen (der
## Sturz streckt sich nur), sonst HOLD über dem Platz. Dazu die Hangneigung der Landestelle (Übergabe ohne Sprung).
func _loop_commit(car: Car) -> void:
	var plan: LoopTurn.Plan = car.lp
	var t_rem := plan.total - car.lp_t
	var land := LoopTurn.land_point(plan)
	var back_in := plan.back
	var need := _loop_gap(car, land, -plan.f, t_rem, car.lp_reckless, false, 2.0)
	if need >= 0.0:
		var back0 := plan.back
		var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
		var max_back := _straight_along(car, plan.p0) - (half_street + _stop_gap + car.half_length + 0.5)
		for extra: float in [1.5, 3.0]:
			if back0 + extra > minf(max_back, LoopTurn.back_max(plan)):
				break
			LoopTurn.set_landing(plan, back0 + extra, 0.0)
			land = LoopTurn.land_point(plan)
			if not _loop_curb_clear(car, land, -plan.f):
				need = 0.0
				continue
			need = _loop_gap(car, land, -plan.f, plan.total - car.lp_t, car.lp_reckless, false, 2.0)
			if need < 0.0:
				break
		if need >= 0.0:
			# Schwebehöhe: über einem Wagen/Wrack/einer Figur so hoch wie nötig, sonst (Verkehr davor/dahinter) tief
			LoopTurn.set_landing(plan, back0, need if need > 0.0 else LOOP_HOLD_LOW)
			land = LoopTurn.land_point(plan)
			loop_stats["hold"] = int(loop_stats.get("hold", 0)) + 1
	if plan.back != back_in or plan.hold > 0.0:
		_loop_trail_build(car)   # die Spur folgt dem gestreckten bzw. HOLD-Sturz (noch vor dem Kopf: kein Sprung)
	if Terrain.active:
		# Wie _place auf der Spur: ein sample_grad, Neigung für die NEUE Richtung (Gier + π)
		var g := Terrain.sample_grad(land.x, land.z)
		plan.g1 = g.x
		var yaw1 := plan.yaw0 + PI
		var fx := -sin(yaw1)
		var fz := -cos(yaw1)
		plan.exit_tilt = Vector2(atan(clampf(g.y * fx + g.z * fz, -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX)),
			atan(clampf(g.z * fx - g.y * fz, -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX)))


## Aufgesetzt: an die Schwebefedern und die Spurlogik übergeben. Die Endlage der Bahn IST die Fahrlage mit Gier + π
## (siehe loop_turn.gd), darum setzt das nächste _place ohne Sprung fort. Das Kissen bekommt die Sinkrate als
## Federtempo (VZ_LAND 3,2 m/s: staucht ~32 cm und federt sichtbar nach, LOOP_BOUNCE_*), die Nase steht vom Abfangen
## oben und fällt mit pitch_v (Nickrate der Bahn am Ende, nach HOLD 0) – danach nickt sie mit dem Kissen.
## v = waagerechtes Tempo beim Aufsetzen (Bahn: gebremst auf V_LAND, nach HOLD LOOP_SETTLE_V).
## spill: Rest des Bildschritts nach dem Aufsetzen – so weit ist das Kissen schon eingefedert (sonst stand die Höhe im
## Übergabebild fast still: Sinkrate 2,98 → 0,50 → 2,67 m/s, Testlauf Runde 3 mit 60 Bildern je Sekunde).
func _finish_loop(car: Car, vz: float, v: float, pitch_v: float, spill := 0.0) -> void:
	var plan: LoopTurn.Plan = car.lp
	var nose := LoopTurn.end_pitch(plan)
	var land := LoopTurn.land_point(plan)
	var reckless := car.lp_reckless
	var keep := car.lp_keep_route
	_end_loop(car)
	car.air_shadow = 1.0   # klingt in _hover über LOOP_SHADOW_OUT ab (unter der Karosserie, kein Ploppen)
	car.loop_cool = LOOP_COOLDOWN
	car.yaw = wrapf(plan.yaw0 + PI, -PI, PI)
	car.heading = -plan.f
	car.pitch = plan.exit_tilt.x
	car.roll = plan.exit_tilt.y
	car.speed = v
	car.lift = 1.0
	car.ground_y = plan.g1
	_hover_reset(car)
	car.hv_speed = car.speed
	car.hv_heave = -vz * spill
	car.hv_heave_v = -vz
	if spill > 0.0 and is_instance_valid(car.node):
		var xf := car.node.transform
		xf.origin.y -= vz * spill
		car.node.transform = xf
	car.lp_bounce = LOOP_BOUNCE_TIME
	car.lp_soft = LOOP_SOFT_TIME
	car.hv_pitch = nose
	car.hv_pitch_v = pitch_v
	car.stuck = false
	car.stuck_time = 0.0
	_reverse_leg(car, land, false, keep)
	if reckless:
		_run_over(car, land)
	loop_stats["landed"] = int(loop_stats.get("landed", 0)) + 1


## Manöver beenden (Landung, Zerstörung, Schwarzes Loch, Abstellen): Liste, Scheinwerfer, Höhe.
func _end_loop(car: Car) -> void:
	car.looping = false
	_loopers.erase(car)
	_loop_headlight(car, false)
	_loop_trail_release(car)
	car.lp = null
	car.air = 0.0
	car.ride_off = 0.0
	car.air_shadow = 0.0


## Unterbodenlicht als Schub: heller beim Abheben und Abfangen, matt im Scheitel und zum Aufsetzen hin (LOOP_LAND_GLOW,
## dort übernimmt _hover_glow mit derselben Grenze). up = Hochachse der Karosserie nach oben (b.y.y): Steht der Wagen
## senkrecht oder kopfüber, leuchtet das Licht (0,25 m unter dem Bauch) nur noch den eigenen Bauch an. Dann aus; die
## Schwebefelder (Eigenleuchten) bleiben. Nur geschrieben, was man sieht. (Der ausgebrannte weiße Fleck, den der erste
## Testlauf im Scheitel zeigte, war die unbeleuchtete Original-Unterseite – siehe vehicle_builder.UNDERSIDE_RECT.)
func _loop_glow(car: Car, thrust: float, up := 1.0) -> void:
	if car.underglow == null or not is_instance_valid(car.underglow):
		return
	var e := car.glow_base * clampf(lerpf(LOOP_LAND_GLOW, 1.25, thrust), GLOW_MIN, GLOW_MAX) 		* LoopTurn.s3((up + 0.1) / 0.9)
	if absf(e - car.glow) > GLOW_STEP:
		car.glow = e
		car.underglow.light_energy = e


## Scheinwerfer-Nebelkegel in der Wende: mit der Höhe (air, bis 1,5 m) auf LOOP_FOG_ENERGY gedämpft (sonst fegt er wie
## ein Suchscheinwerfer über den Himmel); der alte Wert steht in lp_fog (-1 = nicht gedämpft), _end_loop stellt ihn
## wieder her. ZEIGT DER KEGEL NACH OBEN (kopfüber im Scheitel: 14° nach unten geneigt, also 14° nach oben, Öffnung
## 32°), blickt die Spielkamera (40° über dem Horizont) für 2–3 Bilder genau in ihn hinein – ein weißer Lichtball neben
## dem Wagen (Messlauf Limousine, t 1,87 s). Dann ist der Nebelkegel aus, weich über den Höhenanteil beam_y der
## Strahlrichtung (waagerecht und abwärts voll). Geschrieben nur bei sichtbarer Änderung.
func _loop_headlight(car: Car, on: bool, air := 0.0, beam_y := -1.0) -> void:
	if car.headlight == null or not is_instance_valid(car.headlight) or not car.headlight is SpotLight3D:
		return
	var spot := car.headlight as SpotLight3D
	if on:
		if car.lp_fog < 0.0:
			car.lp_fog = spot.light_volumetric_fog_energy
		var e := lerpf(car.lp_fog, LOOP_FOG_ENERGY, LoopTurn.s3(air / 1.5)) * LoopTurn.s3((-beam_y - 0.05) / 0.25)
		if absf(spot.light_volumetric_fog_energy - e) > 0.05 or (e == 0.0 and spot.light_volumetric_fog_energy != 0.0):
			spot.light_volumetric_fog_energy = e
	elif car.lp_fog >= 0.0:
		spot.light_volumetric_fog_energy = car.lp_fog
		car.lp_fog = -1.0


## Druckring am Boden (Abheben, Aufsetzen) in der Farbe der Schwebefelder – stark gedämpft: Fx.ring färbt ×4
## leuchtend, mit 0,35 (Richtervorschlag) brannte er im ersten Testlauf fast weiß aus. Beim Aufsetzen ein dumpfer Schlag.
func _loop_ring(car: Car, at: Vector3, landing: bool) -> void:
	var spec: Dictionary = VehicleBuilder.TYPES.get(car.type_name, {})
	var pad: Color = spec.get("pads", VehicleBuilder.PAD_COLOR)
	Fx.ring(self, at, car.half_width, car.half_length + (2.2 if landing else 1.6), pad * LOOP_RING_TINT, 0.45, 0.22)
	if landing:
		_loop_sound(Config.SFX_WEAPON_DROP, at, -9.0, 0.55)


func _loop_sound(path: String, at: Vector3, volume_db: float, pitch: float) -> void:
	if _sfx == null or not _sfx.has_method("play_file_at"):
		return
	var now := Time.get_ticks_msec()
	if now - _loop_sfx_at < 300:
		return
	_loop_sfx_at = now
	_sfx.play_file_at(path, at, 0.06, volume_db, pitch)


## Lichtspur bauen (beim Abheben, neu nach der Nachprüfung im Scheitel): zwei Bänder unter den Schwebefeldern
## (±0,3 × halbe Breite), LOOP_TRAIL_SAMPLES Lagen über den ganzen Looping, quer zur Karosserie LOOP_TRAIL_WIDTH breit.
## Nur, wenn der Looping im Bild beginnt oder endet – sonst sieht sie niemand. ~0,1 ms einmal je Wende.
func _loop_trail_build(car: Car) -> void:
	if not LOOP_TRAIL or not is_inside_tree() or car.lp == null:
		return
	var plan: LoopTurn.Plan = car.lp
	if car.lp_trail == null:
		var cam := get_viewport().get_camera_3d()
		var lift := Vector3.UP * (plan.g0 + plan.hc + plan.r)
		if cam != null and not cam.is_position_in_frustum(plan.p0 + lift) \
				and not cam.is_position_in_frustum(LoopTurn.land_point(plan) + lift):
			return
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var theta := plan.theta
	for ribbon: float in [-1.0, 1.0]:
		var first := verts.size()
		for i in LOOP_TRAIL_SAMPLES + 1:
			var th := TAU * float(i) / float(LOOP_TRAIL_SAMPLES)
			# echte Zeit je Stützstelle: Gleiten, Hub und Nasetauchen beim Abheben hängen von ihr ab (mit 1000 lag der
			# Anfang der Spur um den ganzen Gleitweg vor dem Wagen)
			LoopTurn.pose_theta(plan, th, LoopTurn.time_at(plan, th))
			var pad := plan.c - plan.b.y * plan.hh + plan.b.x * (ribbon * 0.3 * plan.hw)
			var half := plan.b.x * (LOOP_TRAIL_WIDTH * 0.5)
			verts.append(pad - half)
			verts.append(pad + half)
			uvs.append(Vector2(th / TAU, 0.0))
			uvs.append(Vector2(th / TAU, 1.0))
			if i > 0:
				var k := first + 2 * i
				idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	plan.theta = theta   # pose_theta hat die Ausgabe überschrieben – das nächste pose() schreibt sie ohnehin neu
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if car.lp_trail == null:
		if _trail_mat == null:
			_trail_mat = ShaderMaterial.new()
			_trail_mat.shader = LOOP_TRAIL_SHADER
		var inst := MeshInstance3D.new()
		inst.name = "LoopTrail"
		inst.top_level = true
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		inst.material_override = _trail_mat
		add_child(inst)
		inst.global_transform = Transform3D.IDENTITY
		var spec: Dictionary = VehicleBuilder.TYPES.get(car.type_name, {})
		var pad_col: Color = spec.get("pads", VehicleBuilder.PAD_COLOR)
		inst.set_instance_shader_parameter("tint", Vector3(pad_col.r, pad_col.g, pad_col.b) * LOOP_TRAIL_ENERGY)
		inst.set_instance_shader_parameter("fade", 1.0)
		inst.set_instance_shader_parameter("head", 0.0)
		car.lp_trail = inst
	car.lp_trail.mesh = mesh
	# Schraube: dort leuchtet die Spur kräftiger – die zwei Bänder winden sich sichtbar umeinander
	car.lp_trail.set_instance_shader_parameter("twist", Vector4(LoopTurn.TWIST_UP_FROM, LoopTurn.TWIST_UP_TO,
		LoopTurn.TWIST_DOWN_FROM, LoopTurn.TWIST_DOWN_TO) / TAU)


## Lichtspur abgeben: blendet in LOOP_TRAIL_FADE aus und verschwindet (Aufsetzen, HOLD, Zerstörung, Abstellen).
func _loop_trail_release(car: Car) -> void:
	var inst := car.lp_trail
	car.lp_trail = null
	if inst == null or not is_instance_valid(inst):
		return
	inst.set_instance_shader_parameter("head", 1.0)
	var tween := inst.create_tween()
	tween.tween_method(func(v: float) -> void: inst.set_instance_shader_parameter("fade", v), 1.0, 0.0, LOOP_TRAIL_FADE)
	tween.tween_callback(inst.queue_free)


# --- Testhaken (Integrationstests, Konsole) ---

## Diesen Wagen JETZT die Salto-Wende fliegen lassen: ohne Zufall, Budget, Abstand zu anderen Wenden und Abklingzeit;
## Zustand, Raum, Größe und Kopffreiheit werden weiter geprüft, Gegenspur, Luftraum und Figuren nur ohne
## ignore_traffic. true = er hebt ab (ab dem nächsten Bild), sonst steht der Grund in last_loop_refusal. ROOM heißt
## auch: vorn kein Platz für den rollenden Salto (Vordermann, Figur, Haltelinie – Test und Zufall wenden dann nicht aus
## dem Stand) oder weniger als LOOP_LAND_ROLL_MIN Auslauf bis zur Haltelinie; CURB auch beim Abheben breiter Kästen
## neben einem Abgestellten (_loop_takeoff_clear); SIDE: langer Kasten, hinter ihm ein hoher Wagen in der eigenen Spur.
func force_loop_turn(car, ignore_traffic := false) -> bool:
	if car == null or not (car is Car) or not cars.has(car):
		last_loop_refusal = "NO_CAR"
		return false
	var c: Car = car
	if c.asleep:
		set_car_asleep(c, false)
	var pos := Vector3(c.node.position.x, 0.0, c.node.position.z)
	return _try_loop(c, pos, LoopReason.TEST, -1.0, ignore_traffic)


## Ein wacher NPC-Wagen, der gerade auf seiner Geraden fährt und dort wenden KÖNNTE (Größe, Raum grob – ohne
## Physik): der nächste an near (INF = der erste passende). null, wenn keiner passt. Für force_loop_turn.
func pick_loop_candidate(near := Vector3.INF, min_speed := 3.0) -> Car:
	var best: Car = null
	var best_d := INF
	for entry in awake:
		var car: Car = entry
		if car.parked or car.asleep or car.flyer or car.looping or car.turning_back or car.gliding or car.at_curb \
				or car.crashing or car.driver != null or car.has_lock:
			continue
		if not _on_lane_straight(car) or car.leg_dir == Vector3.ZERO or car.speed < min_speed:
			continue
		var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
		var from_prev := _straight_along(car, pos)
		if from_prev < 20.0 or _to_next_junction(car, pos, from_prev) < 16.0 + car.half_length:
			continue
		if not _loop_capable(car, car.leg_dir, pos):
			continue
		var d := 0.0 if near == Vector3.INF else Vector2(pos.x - near.x, pos.z - near.z).length()
		if d < best_d:
			best_d = d
			best = car
	return best


## Zustand der Wende eines Wagens (Tests): looping, t, total, t_top, theta, air, phase, reason, hold, R, a (Reichweite
## der Mitte nach vorn in niedriger Höhe), back, v_fin, vz_end, land, standing.
func loop_info(car) -> Dictionary:
	var c: Car = car
	if c == null or c.lp == null:
		return {"looping": c != null and c.looping}
	var plan: LoopTurn.Plan = c.lp
	return {"looping": c.looping, "t": c.lp_t, "total": plan.total, "t_top": plan.t_top, "theta": plan.theta,
		"air": c.air, "phase": c.lp_phase, "reason": c.lp_reason, "hold": plan.hold, "R": plan.r,
		"a": LoopTurn.front_reach(plan) - plan.hl, "back": plan.back, "v_fin": plan.v_fin, "vz_end": plan.vz_end,
		"land": LoopTurn.land_point(plan), "standing": plan.standing}


# ==============================================================================
#  EINPARKEN AM BORDSTEIN
# ==============================================================================

## Soll dieser Wagen am Ziel an den Bordstein? Spielerwagen einmal je Ankunft, der Autopilot immer – und nur
## auf einer echten Geraden (nicht auf dem Ausparkstück, nicht am Ende einer Kurve). Ebenso eine Einsatzfahrt mit Besatzung
## (crew_stop, police_crews.gd): Sie hält am Bordstein statt in der Spur, dort steigen die Beamten aus. Findet sich kein Platz,
## steht sie wie bisher auf der Spur (arrived) – auch dort wird ausgestiegen.
func _wants_curb(car: Car) -> bool:
	if car.at_curb or not _on_lane_straight(car) or car.leg_dir == Vector3.ZERO:
		return false
	return car.park_on_arrive or ((car.driver != null or car.crew_stop) and not car.curb_tried)


## Freien Bordsteinplatz neben dem Wagen suchen und hingleiten. true = das Gleiten hat begonnen.
func _try_curb(car: Car, pos: Vector3) -> bool:
	var dir := car.leg_dir
	var right := dir.cross(Vector3.UP)
	var a := _junction(car.cell) - dir * Config.BLOCK_SPACING
	var here := (pos - a).dot(dir)
	if car.park_on_arrive:
		if car.curb_slot != Vector3.INF and absf((car.curb_slot - a).dot(dir) - here) < 4.0:
			_collect_curb_cars(car.curb_slot, 14.0)
			if _curb_slot_free(car, car.curb_slot, dir):
				_start_glide(car, pos, car.curb_slot)
				return true
		# Der Platz ist inzwischen belegt: weiter vorn suchen, sonst normal weiterfahren (_plan_leg sucht weiter)
		car.curb_slot = Vector3.INF
		var slot := _find_curb_slot(car, a, dir, here + 3.0)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, dir, none, true)
		else:
			_drive_on(car)
		return false
	# Spielerwagen: ein Platz direkt neben dem Wagen oder knapp davor
	car.curb_tried = true
	_collect_curb_cars(pos, 18.0)
	for offset: float in [0.5, 2.5, -1.5, 4.5, 6.5]:
		var spot := a + dir * (here + offset) + right * _curb_lateral(car.half_width)
		if _curb_slot_free(car, spot, dir):
			_start_glide(car, pos, spot)
			return true
	return false


## Nach dem Aussteigen: nächster freier Platz auf der laufenden Geraden (vor dem Wagen) oder der nächsten.
func _seek_curb(car: Car) -> bool:
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	if car.index <= car.curve_from and car.leg_dir != Vector3.ZERO:
		var dir := car.leg_dir
		var a := _junction(car.cell) - dir * Config.BLOCK_SPACING
		var here := (pos - a).dot(dir)
		var slot := _find_curb_slot(car, a, dir, here + car.speed * car.speed / (2.0 * BRAKING) + 3.0)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, dir, none, true)
			return true
	if _has_neighbor(car.cell, car.direction):
		var next_slot := _find_curb_slot(car, _junction(car.cell), car.direction, 0.0)
		if next_slot != Vector3.INF:
			var route: Array[Vector2i] = [car.cell + _step(car.direction)]
			_aim_curb(car, next_slot, car.direction, route, true)
			return true
	return false


## Autopilot ohne Platz in Sicht: fährt wie normaler Verkehr weiter, _plan_leg sucht auf jeder neuen Geraden.
func _drive_on(car: Car) -> void:
	car.curb_slot = Vector3.INF
	car.routing = false
	car.route.clear()
	car.arrived = false
	car.stop_at = Vector3.INF
	car.stop_index = 0


## Den Autopiloten auf einen Platz ansetzen: Haltepunkt auf der Spur neben dem Platz, dort wird eingeparkt.
## set_stop = false: der Aufrufer (_plan_leg) setzt den Haltepunkt selbst, sobald die neue Strecke steht.
func _aim_curb(car: Car, slot: Vector3, dir: Vector3, route: Array[Vector2i], set_stop: bool) -> void:
	var right := dir.cross(Vector3.UP)
	car.curb_slot = slot
	car.routing = true
	car.route.assign(route)
	car.arrived = false
	car.stop_asap = false
	car.stop_target = slot - right * (_curb_lateral(car.half_width) - Config.LANE_OFFSET)
	car.stop_at = Vector3.INF
	car.stop_index = 0
	if set_stop and car.route.is_empty():
		_set_stop_near(car)


## Freien Platz auf der Geraden ab Kreuzung a in Richtung dir suchen, frühestens from_along Meter nach a.
func _find_curb_slot(car: Car, a: Vector3, dir: Vector3, from_along: float) -> Vector3:
	var right := dir.cross(Vector3.UP)
	_collect_curb_cars(a + dir * (Config.BLOCK_SPACING * 0.5), Config.BLOCK_SPACING * 0.5 + 8.0)
	var along := maxf(from_along, CURB_MIN)
	while along <= Config.BLOCK_SPACING - CURB_MIN:
		var spot := a + dir * along + right * _curb_lateral(car.half_width)
		if _curb_slot_free(car, spot, dir):
			return spot
		along += CURB_STEP
	return Vector3.INF


## Wagen, die am Bordstein stehen oder dorthin wollen, in der Nähe einer Platzsuche – EINMAL je Suche
## (über alle Autos, aber nur bei Ankunft/Aussteigen/neuer Geraden des Autopiloten, nie je Bild).
func _collect_curb_cars(center: Vector3, radius: float) -> void:
	_curb_cars.clear()
	var r2 := radius * radius
	for other in cars:
		if other.flyer:
			continue
		var p := _curb_position(other)
		if Vector2(p.x - center.x, p.z - center.z).length_squared() < r2:
			_curb_cars.append(other)


## Wo steht dieser Wagen am Bordstein – oder wo WIRD er stehen (Gleiten, Autopilot mit Platz)?
static func _curb_position(other: Car) -> Vector3:
	if other.gliding:
		return other.glide_to
	if other.park_on_arrive and other.curb_slot != Vector3.INF:
		return other.curb_slot
	return other.node.position


## Ist spot (Mitte eines Platzes auf PARK_CURB) für diesen Wagen frei? Abstand zur Kreuzung, keine Laterne,
## PARK_GAP zu anderen Abgestellten, keine Figur, kein Straßenkram (Physik) und kein zerstörbares Objekt.
## spawn_parked prüft absichtlich NICHT hierüber: sein Würfelverbrauch muss beim Stadtbau exakt gleich bleiben.
func _curb_slot_free(car: Car, spot: Vector3, dir: Vector3) -> bool:
	var right := dir.cross(Vector3.UP)
	# Abstand zur Kreuzungsmitte – auf beiden Seiten der Geraden gleich (das Raster ist symmetrisch)
	var along := spot.x if absf(dir.x) > 0.5 else spot.z
	var from_junction := fposmod(along - Config.BLOCK_SPACING / 2.0, Config.BLOCK_SPACING)
	var extra := maxf(0.0, car.half_length - 2.3)  # lange Wagen ragen sonst in den Zebrastreifen
	if from_junction < CURB_MIN + extra or from_junction > Config.BLOCK_SPACING - CURB_MIN - extra:
		return false
	# Laternen stehen 0,4 m hinter dem Bordstein – mitten in der Parkreihe (PARK_CURB ± halbe Breite)
	var lamp_gap := maxf(LAMP_CLEAR, car.half_length + 0.4)
	for lamp: float in _lamp_along:
		if absf(from_junction - lamp) < lamp_gap:
			return false
	for other: Car in _curb_cars:
		if other == car:
			continue
		var r := _curb_position(other) - spot
		if absf(r.x * right.x + r.z * right.z) > 2.2:
			continue   # andere Reihe (Fahrspur, Parkplatz im Block)
		if absf(r.x * dir.x + r.z * dir.z) < car.half_length + other.half_length + PARK_GAP:
			return false
	# Kurz hinter einem Flugwagen, der in der Spur daneben steht (Straßenlandung, bleibt beliebig lange): Beim
	# Ausparken führe der Wagen schräg genau auf ihn zu – dort gibt es kein Wenden
	for flyer: Car in _lane_blocks:
		var f: Vector3 = flyer.node.position - spot
		var ahead := f.x * dir.x + f.z * dir.z
		var side := f.x * right.x + f.z * right.z
		if ahead > 0.0 and ahead < CURB_FLYER_GAP and side < -1.0 \
				and side > -(_curb_lateral(car.half_width) - Config.LANE_OFFSET + 1.5):
			return false
	for walker: Node3D in _nearby_walkers(spot):
		var w := walker.global_position - spot
		if absf(w.x * dir.x + w.z * dir.z) < car.half_length + 0.6 \
				and absf(w.x * right.x + w.z * right.z) < car.half_width + 0.6:
			return false
	# Straßenkram mit Kollision (Bänke, Poller, Kioske ... auf LAYER_BUILDINGS), über dem Gehweg. Die Kiste bleibt
	# vor der Fassade (10,0 m): Breite Wagen stehen nach _curb_lateral bis 9,9 m, mit 0,2 m Zugabe träfe sie jedes Haus.
	var box_width := minf(car.half_width * 2.0 + 0.2,
		2.0 * (ROAD_HALF_WIDTH + Config.SIDEWALK_SETBACK - _curb_lateral(car.half_width)) - 0.02)
	_slot_box.size = Vector3(box_width, 1.0, car.half_length * 2.0 + 0.2)
	# Höhe über dem Boden am Platz (spot ist flach; mit Gelände Gehweg bzw. Rampe, ohne Gelände 0 wie früher)
	var base := _curb_base(spot.x, spot.z)
	if Terrain.active:
		_curb_pose(car, spot.x, spot.z, atan2(-dir.x, -dir.z))
		if _pose_gap > PARK_FLOAT_MAX:
			return false   # Rampe zur Hausplatte zu steil: er stünde auf einer Ecke
	_slot_query.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), Vector3(spot.x, base + 0.8, spot.z))
	if not get_world_3d().direct_space_state.intersect_shape(_slot_query, 1).is_empty():
		return false
	# Zerstörbare Objekte (props.gd) haben nicht alle Kollision: drei Strahlen längs durch die Stellfläche
	if props != null:
		for k: float in [-0.8, 0.0, 0.8]:
			var from := spot - dir * (car.half_length + 0.3) + right * (k * car.half_width) + Vector3.UP * (base + 0.5)
			var hit: Dictionary = props.trace(from, dir, car.half_length * 2.0 + 0.6)
			if not hit.is_empty():
				return false
	return true


## Abgestellter Wagen beim Stadtbau (_spawn_parked_car): so weit rückt er von der Grundlinie PARK_CURB nach außen.
## graph_traffic setzt die Werte der Spur ein, an der er steht (RoadGraph.curb_lateral).
func _curb_shift(half_width: float) -> float:
	return _curb_lateral(half_width) - PARK_CURB


## Abstand der Wagenmitte von der Straßenmitte am Bordstein. Schmale Wagen PARK_CURB. Breitere SW-Wagen (Taxi,
## Transporter, LKW, echte Größe) rücken so weit hinaus, dass ihre Innenkante 5 cm hinter der Bordsteinkante
## liegt – höchstens aber, bis die Außenkante 10 cm vor der Fassadenlinie steht (Straßenmitte + 10,0 m, vorher 6,5).
static func _curb_lateral(half_width: float) -> float:
	var facade := ROAD_HALF_WIDTH + Config.SIDEWALK_SETBACK - 0.1
	return clampf(ROAD_HALF_WIDTH + half_width + 0.05, PARK_CURB, maxf(PARK_CURB, facade - half_width))


## Seitwärts an den Bordstein gleiten (Einparken). Die Fahrtrichtung bleibt, der Wagen legt sich schräg.
func _start_glide(car: Car, pos: Vector3, to: Vector3) -> void:
	_release_lock(car)
	car.gliding = true
	car.glide_from = pos
	car.glide_to = to
	car.glide_t = 0.0
	car.glide_time = maxf(CURB_GLIDE_TIME, pos.distance_to(to) / 3.0)
	car.heading = car.leg_dir
	car.arrived = true
	car.stop_at = Vector3.INF
	car.stop_index = 0
	car.stuck = false
	car.stuck_time = 0.0
	car.speed = maxf(car.speed, 0.6)  # er rollt noch: vehicle_control lässt erst aussteigen, wenn er steht


func _glide_step(car: Car, delta: float, _t: float) -> void:
	if car.disabled_time > 0.0:
		car.disabled_time -= delta
	else:
		car.glide_t = minf(1.0, car.glide_t + delta * car.slow / car.glide_time)
	# Querbeschleunigung des Seitwärtsgleitens (+ = links): Die Lage folgt smoothstep, deren zweite Ableitung ist
	# 6 - 12·t. Der Wagen legt sich erst zum Bordstein hin (wie in eine Kurve) und fängt sich am Ende dagegen ab.
	var a_side := 0.0
	if car.disabled_time <= 0.0 and car.glide_t < 1.0:
		var left := Vector3(car.heading.z, 0.0, -car.heading.x)
		var kg := car.slow / car.glide_time
		a_side = (car.glide_to - car.glide_from).dot(left) * (6.0 - 12.0 * car.glide_t) * kg * kg
	var s := smoothstep(0.0, 1.0, car.glide_t)
	var pos := car.glide_from.lerp(car.glide_to, s)
	# Tempo für HUD, Ton und das Warten der Aussteiger: unter 0,6 m/s fällt es erst, wenn er steht
	car.speed = maxf(0.6, car.glide_from.distance_to(car.glide_to) / car.glide_time * 1.5 * sin(PI * car.glide_t))
	car.lift = minf(1.0, car.lift + delta / LIFT_TIME)
	var want_yaw := atan2(-car.heading.x, -car.heading.z)
	car.yaw += angle_difference(car.yaw, want_yaw) * minf(1.0, 12.0 * delta)
	# Schweben: vorwärts steht er (v 0 und hv_speed 0 – car.speed zählt hier nur fürs HUD und die Aussteiger, ein
	# Bremsnicken daraus wäre falsch), seitwärts legt er sich mit einem Teil der Querbeschleunigung (GLIDE_LEAN_SCALE)
	car.hv_speed = 0.0
	var heave := _hover(car, delta, 0.0, a_side * GLIDE_LEAN_SCALE, 0.0, want_yaw, false)
	# Mit Gelände: neben der Spur zählt der Gehweg bzw. die Rampe zur Hausplatte (_place, gliding -> _curb_pose)
	_place(car, pos, _ride_height(car.lift) + heave, car.bank, delta)
	if car.glide_t >= 1.0:
		_finish_glide(car)


func _finish_glide(car: Car) -> void:
	car.gliding = false
	car.at_curb = true
	car.points = PackedVector3Array([car.glide_to, car.glide_to + car.heading * 0.1])
	car.index = 1
	car.curve_from = 1
	car.uturn = false
	car.arrived = true
	car.speed = 0.0
	car.stop_at = Vector3.INF
	car.stop_index = 0
	if car.park_on_arrive:
		set_parked(car, true)   # Autopilot am Ziel: abstellen (Licht aus, kein Summen)


## Vom Bordstein (oder mitten aus dem Gleiten) zurück auf die Spur: _unpark-Muster. Danach wartet der Wagen
## (arrived) auf eine Route – set_route/clear_route überschreiben das gleich wieder.
func _leave_curb(car: Car) -> void:
	car.gliding = false
	car.at_curb = false
	car.curb_tried = false
	_unpark(car)
	car.routing = true
	car.arrived = true
	car.stop_at = Vector3.INF
	car.stop_index = 0


## Ein abgestellter Wagen steht still auf der Straße: kein Schweben, kein Licht, keine Kreuzungsanfrage.
## Er senkt sich nur noch weich auf den Boden, falls er gerade erst abgestellt wurde.
## EIN ABGESTELLTER WAGEN, DER STEHT, SCHREIBT NICHTS MEHR. Vorher setzte diese Funktion für JEDEN der rund
## 370 geparkten Wagen in JEDEM Bild car.node.position neu – auch wenn er längst auf der Straße stand und
## sich kein Wert geändert hatte. Eine Zuweisung an position ist in Godot nicht umsonst: Sie markiert die
## Transformation als schmutzig, und Motor und Renderer rechnen die Welttransformation samt Instanzdaten neu.
## Gemessen war der reine GDScript-Anteil dieser Schleife 1,32 ms je Bild; die eigentliche Rechnung fällt
## DANACH im Motor an und taucht in keiner Skript-Stoppuhr auf. Der ganze Verkehr kostete 6,0 ms von 21,1.
## Der Vergleich mit PARK_HEIGHT statt eines Merkers ist Absicht: Wird der Wagen versetzt (Abschleppen,
## Einsturz), stimmt die Höhe nicht mehr und er sinkt von selbst wieder richtig ab.
## GELÄNDE: Statt der festen Höhe PARK_HEIGHT wird die zuletzt geschriebene Lage verglichen (park_pos) – mit
## Gelände hängt die Höhe am Stellplatz (Gehweg, Rampe, Platte). Dieselbe Absicht: Wird der Wagen versetzt, stimmt
## die Lage nicht mehr, und er setzt sich neu auf den Boden darunter. Weiter nur EIN Lesen von position.
func _park_idle(car: Car, delta: float) -> void:
	var p := car.node.position
	if car.lift <= 0.0 and p == car.park_pos:
		return
	# Absetzen: Die Federn und das Wiegen klingen mit lift aus (alles × lift), bei lift 0 liegt er exakt flach auf
	# PARK_HEIGHT. KEIN Wiegen für Abgestellte: 30–60 wache Parker schrieben sonst je Bild eine Transformation
	# (je ~10 µs im Motor) – und ihr Kissen ist aus, sie stehen auf dem Gehweg.
	car.lift = maxf(0.0, car.lift - delta / LIFT_TIME)
	car.speed = 0.0
	var heave := _hover(car, delta, 0.0, 0.0, 0.0, car.yaw, false)
	_place(car, Vector3(p.x, 0.0, p.z), _ride_height(car.lift) + heave, car.bank, delta)
	if car.lift <= 0.0:
		_hover_reset(car)   # der Wagen steht: Federn aus, nächstes Bild greift der Frühausstieg
	car.park_pos = car.node.position


# ==============================================================================
#  SCHWEBEN (Luftkissen: Kurvenneigung, Nicken, Federn, Wiegen, Unterbodenlicht)
# ==============================================================================

## Höhe über dem Boden beim Heben/Senken: weich an beiden Enden (Kissen läuft an, setzt sanft auf). Dasselbe wie
## lerp von PARK_HEIGHT nach HOVER_HEIGHT, nur über smoothstep(lift) statt linear.
static func _ride_height(lift: float) -> float:
	return PARK_HEIGHT + (HOVER_HEIGHT - PARK_HEIGHT) * (lift * lift * (3.0 - 2.0 * lift))


## Weiche Obergrenze: bis limit linear, darüber sanft gegen limit · LEAN_OVERSHOOT (stetig, kein Knick).
static func _soft_lean(x: float, limit: float) -> float:
	if limit <= 0.0:
		return 0.0
	var a := absf(x)
	if a <= limit:
		return x
	var room := limit * (LEAN_OVERSHOOT - 1.0)
	return signf(x) * (limit + room * tanh((a - limit) / room))


## Einmal beim Einsetzen (fahrend und abgestellt): Typfaktor, Takt, Neigungsgrenze, Unterbodenlicht. Keine Würfel:
## Takt und Phase des Wiegens kommen aus car.phase, sonst verschöbe sich die ganze Stadt.
## roll_cap: Bei dieser Neigung bleibt unter der tiefen Kante (halbe Breite) noch LEAN_CLEAR Luft bis zum Boden –
## Taxi 15,6°, Transporter 14,6°, Limousine 22,8°, Motorrad 31,6°. Erreicht wird das höchstens in Panik.
static func _hover_setup(car: Car, spec: Dictionary) -> void:
	car.lean = float(spec.get("lean", 1.0))
	car.half_height = float(spec.get("height", 1.0)) / 2.0
	car.hv_rate = 0.85 + 0.3 * fposmod(car.phase * 1.618, 1.0)
	car.roll_cap = asin(clampf((HOVER_HEIGHT - LEAN_CLEAR) / maxf(car.half_width, 0.1), 0.0, 1.0))
	for part: Node3D in car.hover_parts:
		if part is OmniLight3D:
			car.underglow = part as OmniLight3D
			car.glow_base = car.underglow.light_energy
			car.glow = car.glow_base


## Federn ruhig stellen (Einsetzen, Aufwachen aus dem groben Schritt, fertig abgesetzt). hv_speed = aktuelles Tempo,
## sonst läse das nächste Bild einen Sprung von 0 auf volle Fahrt als Beschleunigung.
static func _hover_reset(car: Car) -> void:
	car.hv_roll = 0.0
	car.hv_roll_v = 0.0
	car.hv_pitch = 0.0
	car.hv_pitch_v = 0.0
	car.hv_heave_v = 0.0
	car.hv_yaw = 0.0
	car.hv_yaw_v = 0.0
	car.hv_gv = 0.0
	car.hv_speed = car.speed * car.slow
	car.hv_heave = RIDE_GAIN * (minf(car.hv_speed / RIDE_SPEED, 1.0) - 0.5) * HOVER_FEEL
	car.hv_ground = car.ground_y
	car.bank = 0.0
	car.vis_pitch = 0.0
	car.vis_yaw = 0.0


## Vorausschau (Pure Pursuit): Querbeschleunigung, die der Weg in L Metern verlangt (+ = links). Ohne sie liefe die
## Neigung dem Gierfilter hinterher und begänne erst mitten in der Kurve. fwd = stetige Fahrtrichtung (_smooth_dir):
## Gegen die Sehne (car.heading) gemessen pulsierte die Vorgabe im Stützpunkttakt mit, und damit das Rollen.
## Reicht die Punktliste nicht, geht es in car.direction weiter (wie _aim_direction) – sonst brach die Neigung an
## jeder Listennaht kurz ein (Nachbau freie Karte: Rollen 14,8° → 9,5° → 17,1° an der Ringnaht).
func _lean_ahead(car: Car, pos: Vector3, v: float, fwd: Vector3) -> float:
	if v < 0.3:
		return 0.0
	var remaining := clampf(v * LEAN_LOOKAHEAD_TIME, LEAN_LOOKAHEAD_MIN, LEAN_LOOKAHEAD_MAX)
	var previous := pos
	var point := pos
	var reached := false
	for i in range(car.index, car.points.size()):
		point = car.points[i]
		var d := previous.distance_to(point)
		if d >= remaining:
			point = previous.lerp(point, remaining / d)
			reached = true
			break
		remaining -= d
		previous = point
	if not reached and car.direction.length_squared() > 0.5:
		point = previous + car.direction * remaining
	var cx := point.x - pos.x
	var cz := point.z - pos.z
	var chord := sqrt(cx * cx + cz * cz)
	if chord < 0.5:
		return 0.0
	var sin_a := (fwd.z * cx - fwd.x * cz) / chord
	return v * v * 2.0 * sin_a / chord


## DAS SCHWEBEN: vier Federn (Rollen, Nicken, Heben, Gier) plus Wiegen. Setzt car.bank, car.vis_pitch,
## car.vis_yaw (alles × lift, abgestellt also exakt 0) und gibt die Höhe zusätzlich zu _ride_height zurück.
## v: tatsächlich gefahrenes Tempo (m/s), a_lat: Querbeschleunigung für die Neigung (+ = links),
## a_turn: tatsächliche Querbeschleunigung v·Drehrate (Drift), want_yaw: Richtung des Weges.
func _hover(car: Car, delta: float, v: float, a_lat: float, a_turn: float, want_yaw: float, reckless: bool) -> float:
	var dt := minf(delta, HOVER_DT_MAX) * car.slow
	car.hv_clock += dt * car.hv_rate
	var dv := v - car.hv_speed
	car.hv_speed = v
	var a_long := dv / maxf(delta, 0.0001)
	var jolt := 0.0
	if a_long < HOVER_ALONG_MIN:
		jolt = dv - HOVER_ALONG_MIN * delta   # negativer Rest eines Notstopps
	a_long = clampf(a_long, HOVER_ALONG_MIN, HOVER_ALONG_MAX)
	var k := car.lean * HOVER_FEEL
	var emp := car.disabled_time > 0.0
	var lean_max := (LEAN_MAX_PANIC if reckless else LEAN_MAX) * k
	# Rollen: in die Kurve
	var roll_t := clampf(LEAN_PER_ACCEL * k * a_lat, -lean_max, lean_max)
	car.hv_roll_v += (LEAN_WN * LEAN_WN * (roll_t - car.hv_roll) - 2.0 * LEAN_ZETA * LEAN_WN * car.hv_roll_v) * dt
	car.hv_roll += car.hv_roll_v * dt
	# Nicken wie eine Drohne (siehe PITCH_PER_ACCEL): Anfahren Nase RUNTER, Bremsen Nase HOCH – daher das Minus
	var pitch_t := clampf(-(PITCH_PER_ACCEL if a_long > 0.0 else PITCH_PER_BRAKE) * k * a_long,
		-PITCH_DOWN_MAX, PITCH_UP_MAX)
	var pitch_zeta := PITCH_ZETA
	if car.lp_bounce > 0.0:
		# Frisch gelandet (Salto): Die Nase nickt mit dem gestauchten Kissen nach vorn (LOOP_NOD_PER_HEAVE), nach dem
		# ersten Nachfedern nicht mehr (LOOP_NOD_FADE). Nur das Stauchen zählt, nicht das Ausfedern: Mit beidem schwang
		# die Nase nach −12° auf +8,5° zurück (Messlauf) – „schaukelt wie ein Boot“. Danach dämpft die Nickfeder stärker.
		var since := LOOP_BOUNCE_TIME - car.lp_bounce
		var nod := 1.0 - LoopTurn.s3((since - LOOP_NOD_FADE) / 0.4)
		pitch_t += LOOP_NOD_PER_HEAVE * nod * minf(0.0, car.hv_heave - RIDE_GAIN * (minf(v / RIDE_SPEED, 1.0) - 0.5) * HOVER_FEEL)
		pitch_zeta = lerpf(PITCH_ZETA, LOOP_NOD_ZETA, LoopTurn.s3((since - 0.3) / 0.3))
	car.hv_pitch_v -= PITCH_JOLT * k * jolt   # Notstopp (jolt < 0): Nase schnellt hoch
	car.hv_pitch_v += (PITCH_WN * PITCH_WN * (pitch_t - car.hv_pitch) - 2.0 * pitch_zeta * PITCH_WN * car.hv_pitch_v) * dt
	car.hv_pitch += car.hv_pitch_v * dt
	# Heben: Fahrhöhe mit dem Tempo, Stauchen in Kurve und beim Bremsen, EMP sackt ab, Geländeknicke stoßen
	var rest := RIDE_GAIN * (minf(v / RIDE_SPEED, 1.0) - 0.5) * HOVER_FEEL
	var heave_t := rest - minf(HEAVE_PER_LAT * absf(a_lat) + HEAVE_PER_BRAKE * maxf(0.0, -a_long), HEAVE_SQUEEZE_MAX) * HOVER_FEEL
	if emp:
		heave_t -= EMP_SAG
	car.hv_heave_v += HEAVE_JOLT * HOVER_FEEL * jolt
	if Terrain.active and delta > 0.0:   # ground_y stammt aus dem letzten _place (ein Bild Versatz, harmlos)
		var gv := (car.ground_y - car.hv_ground) / delta
		car.hv_heave_v -= clampf((gv - car.hv_gv) * HEAVE_BUMP, -HEAVE_BUMP_MAX, HEAVE_BUMP_MAX)
		car.hv_gv = gv
	car.hv_ground = car.ground_y
	var wn := HEAVE_WN
	var zeta := HEAVE_ZETA
	if car.lp_bounce > 0.0:
		# Aufsetzen nach der Salto-Wende: weicher und weniger gedämpft – EIN sichtbares Nachfedern, danach Ruhe
		# (LOOP_BOUNCE_CALM). Der Zustand der Feder läuft danach mit den normalen Werten stetig weiter (kein Sprung)
		var since := LOOP_BOUNCE_TIME - car.lp_bounce
		car.lp_bounce -= dt
		wn = LOOP_BOUNCE_WN
		zeta = lerpf(LOOP_BOUNCE_ZETA, LOOP_BOUNCE_ZETA_LATE, LoopTurn.s3((since - LOOP_BOUNCE_CALM) / 0.3))
	if car.air_shadow > 0.0:
		car.air_shadow = maxf(0.0, car.air_shadow - dt / LOOP_SHADOW_OUT)   # Luftschatten weicht dem Bodenfleck
	car.hv_heave_v += (wn * wn * (heave_t - car.hv_heave) - 2.0 * zeta * wn * car.hv_heave_v) * dt
	car.hv_heave += car.hv_heave_v * dt
	# Gier: Filter-Nachlauf ausgleichen + Drift (Heck nach außen)
	var yaw_t := clampf(angle_difference(car.yaw, want_yaw), -YAW_GAP_MAX, YAW_GAP_MAX) \
		+ clampf(DRIFT_PER_ACCEL * k * a_turn, -DRIFT_MAX, DRIFT_MAX)
	car.hv_yaw_v += (YAW_WN * YAW_WN * (yaw_t - car.hv_yaw) - 2.0 * YAW_ZETA * YAW_WN * car.hv_yaw_v) * dt
	car.hv_yaw += car.hv_yaw_v * dt
	# Wiegen: je Achse zwei inkommensurable Frequenzen, Phase und Takt je Wagen aus car.phase (keine Würfel)
	var c := car.hv_clock
	var ph := car.phase
	var sway := car.lift * HOVER_FEEL * (1.0 - SWAY_CALM * minf(v / RIDE_SPEED, 1.0)) * (EMP_SWAY if emp else 1.0)
	if car.lp_bounce > 0.0:
		# Frisch gelandet: Das Wiegen setzt weich ein. Voll ab dem ersten Bild sprang die Lage an der Übergabe um bis zu
		# 1,5° Rollen und 2,5 cm Höhe (Testlauf Runde 3: Drehrate 94°/s in genau einem Bild)
		sway *= 1.0 - car.lp_bounce / LOOP_BOUNCE_TIME
	var tilt := sway * minf(car.lean, 1.2)
	var heave_s := sway * (0.045 * sin(2.1 * c + ph) + 0.014 * sin(3.4 * c + 2.3 * ph))
	var bank := _soft_lean(car.hv_roll, lean_max) * car.lift \
		+ tilt * (0.028 * sin(1.7 * c + 1.7 * ph) + 0.009 * sin(4.1 * c + 0.6 * ph))
	car.bank = clampf(bank, -car.roll_cap, car.roll_cap)
	car.vis_pitch = car.hv_pitch * car.lift + tilt * (0.017 * sin(1.45 * c + 2.9 * ph) + 0.005 * sin(3.7 * c + 1.1 * ph))
	car.vis_yaw = car.hv_yaw * car.lift + sway * 0.009 * sin(0.93 * c + 4.1 * ph)
	if car.underglow != null and not car.parked:
		_hover_glow(car, v, rest, emp)
	var heave := car.hv_heave * car.lift + heave_s
	# Tiefste Ecke (siehe _corner_limit): |sin x| <= |x| – der grobe Vergleich erspart fast immer beide sin
	var room := _ride_height(car.lift) + heave - LEAN_CORNER_CLEAR
	if car.half_width * absf(car.bank) + car.half_length * absf(car.vis_pitch) > room:
		_corner_limit(car, room)
	return heave


## Tiefste ECKE über dem Boden halten. roll_cap rechnet nur das Rollen gegen die volle Schwebehöhe (tiefe Kante bis
## LEAN_CLEAR, Nutzerwunsch). Kommen Nicken (Anfahren, Bremsen, EMP) und ein gestauchtes Kissen dazu, tauchte eine
## Ecke in die Fahrbahn (Integrationstest Runde 2: Limousine −27° Rollen + −3° Nicken: Ecke 6 cm im Boden, Motorrad
## 10 cm, Taxi unter EMP 4 cm). Nach Basis.from_euler (YXZ) liegt die tiefste Ecke höchstens hw·|sin r| + hl·|sin p|
## unter dem Ursprung; reicht der Platz room (Fahrhöhe minus LEAN_CORNER_CLEAR) dafür nicht, werden Rollen und Nicken
## gemeinsam zurückgenommen. Reines Rollen bleibt bei roll_cap (die Kante darf weiter bis LEAN_CLEAR an den Boden).
static func _corner_limit(car: Car, room: float) -> void:
	var sr := sin(car.bank)
	var sp := sin(car.vis_pitch)
	var dip := car.half_width * absf(sr) + car.half_length * absf(sp)
	if dip <= room or dip <= 0.0:
		return
	var k := maxf(room, 0.0) / dip
	car.bank = asin(sr * k)
	car.vis_pitch = asin(sp * k)


## Unterbodenlicht als sichtbares Luftkissen: atmet, heller bei Fahrt und gestauchtem Kissen, stottert unter
## EMP, läuft mit lift an. Geschrieben wird nur, was sich sichtbar ändert (GLOW_STEP, rund 5 Schreibzugriffe je
## Sekunde und Wagen). Das Stottern kommt NACH der Begrenzung, sonst schnitte GLOW_MIN es wieder weg.
func _hover_glow(car: Car, v: float, rest: float, emp: bool) -> void:
	var c := car.hv_clock
	var squeeze := clampf(rest - car.hv_heave, -0.06, 0.08)
	var e := (1.0 + GLOW_BREATH * sin(3.3 * c + 1.7 * car.phase)) * (1.0 + GLOW_SPEED * minf(v / RIDE_SPEED, 1.0)) \
		* (1.0 + GLOW_SQUEEZE * squeeze)
	e = clampf(e, GLOW_MIN, GLOW_MAX)
	if car.lp_bounce > 0.0:
		# Frisch gelandet: matt und im Stauchen noch matter (LOOP_LAND_GLOW), weich zurück, wenn das Federn ausklingt
		var cap := LOOP_LAND_GLOW * clampf(1.0 + LOOP_LAND_GLOW_DIP * minf(car.hv_heave - rest, 0.0), 0.6, 1.0)
		e = minf(e, lerpf(GLOW_MAX, cap, clampf(car.lp_bounce / (0.5 * LOOP_BOUNCE_TIME), 0.0, 1.0)))
	if emp and fposmod(9.7 * c + car.phase, 1.0) < 0.45:
		e *= GLOW_EMP
	e *= car.glow_base * car.lift
	if absf(e - car.glow) > GLOW_STEP:
		car.glow = e
		car.underglow.light_energy = e


## Stoß von außen (Treffer, Rammen, Einsteigen): Geschwindigkeiten der Federn in m/s bzw. rad/s.
## roll_v > 0 kippt das Dach nach links. Flugwagen und abgestellte Wagen (Kissen aus) bleiben ruhig – so kosten
## Treffer auf die Parkreihe im Gefecht keinen einzigen zusätzlichen Schreibzugriff.
func hover_kick(car: Car, heave_v: float, pitch_v := 0.0, roll_v := 0.0) -> void:
	if car.flyer or car.parked:
		return
	car.hv_heave_v = clampf(car.hv_heave_v + heave_v, -KICK_MAX_HEAVE, KICK_MAX_HEAVE)
	car.hv_pitch_v = clampf(car.hv_pitch_v + pitch_v, -KICK_MAX_TILT, KICK_MAX_TILT)
	car.hv_roll_v = clampf(car.hv_roll_v + roll_v, -KICK_MAX_TILT, KICK_MAX_TILT)


# ==============================================================================
#  GELÄNDE (terrain.gd)
# ==============================================================================

## DEN KNOTEN SCHREIBEN – die einzige Stelle für Bodenwagen (Flugwagen führt sky_cars). flat_pos ist die flache
## Lage (y wird nicht gelesen): Punkte, Kreuzungen und Abstände rechnen weiter alle in der Ebene. lift_y ist die
## Höhe über dem Boden (_ride_height plus Federn und Wiegen aus _hover), bank das angezeigte Rollen (car.bank:
## Kurvenneigung samt Wiegen). Dazu kommen car.vis_pitch und car.vis_yaw (Nicken beim Anfahren und Bremsen, Drift,
## Wiegen) – NUR hier beim Schreiben zusammengesetzt, nie in pitch, roll oder yaw eingerechnet: Die bleiben reine
## Hangneigung bzw. Fahrtrichtung, so lesen sie Spurlogik, _curb_pose und die Kontaktschatten. ride_off merkt sich
## die Höhe gegen HOVER_HEIGHT (contact_shadows: der Schatten atmet mit). delta >= 1 (Einsetzen, grober Schritt
## ruhender Wagen) setzt Neigung und Boden sofort, sonst wird nachgezogen.
## MIT GELÄNDE kommen dazu:
##   - auf der Spur die Fahrbahnhöhe und die Hangneigung aus EINEM Terrain.sample_grad je Wagen und Bild (keine
##     Physikabfrage), Nicken und Rollen mit TERRAIN_TILT_RATE geglättet – der Gradient springt an jeder Zellkante;
##   - neben der Spur (abgestellt, am Bordstein, beim Einparken und auf dem Ausparkstück) der Gehweg samt Rampen
##     zu den Hausplatten (_curb_pose, vier Ecken) – dort gibt es nur wenige Wagen gleichzeitig. Die Hausplatten
##     liegen am Hang auch mal einen Meter und mehr über oder unter der Fahrbahn: Der Versatz dazu (ground_off)
##     wird mit CURB_STEP_RATE nachgezogen, damit der Wagen am Bordstein nicht springt. Die Fahrbahn selbst ist
##     stetig und wird nie geglättet – so sinkt er am Hang nicht ein.
## OHNE GELÄNDE: Höhe 0, Nicken und Rollen bleiben 0 – dieselbe Lage wie früher mit position + rotation.y/.z,
## jetzt als EINE Zuweisung an transform statt dreier Schreibzugriffe.
func _place(car: Car, flat_pos: Vector3, lift_y: float, bank: float, delta: float) -> void:
	var h := 0.0
	if Terrain.active:
		var snap := delta >= 1.0
		var want_pitch := 0.0
		var want_roll := 0.0
		var want_off := 0.0
		if car.parked or car.at_curb or car.gliding or _on_unpark_stretch(car):
			var pose := _curb_pose(car, flat_pos.x, flat_pos.z, car.yaw)
			h = Terrain.height_at(flat_pos.x, flat_pos.z)
			want_off = pose.x - h
			want_pitch = pose.y
			want_roll = pose.z
			snap = snap or car.parked   # abgestellt: der Stellplatz steht fest, kein Nachziehen mehr
		else:
			var g := Terrain.sample_grad(flat_pos.x, flat_pos.z)
			h = g.x
			# Vorwärts ist -Z: f = (-sin yaw, 0, -cos yaw), rechts = (cos yaw, 0, -sin yaw)
			var fx := -sin(car.yaw)
			var fz := -cos(car.yaw)
			want_pitch = atan(clampf(g.y * fx + g.z * fz, -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX))   # voraus: Nase hoch
			want_roll = atan(clampf(g.z * fx - g.y * fz, -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX))    # rechts höher: rechts hoch
		var k := 1.0 if snap else minf(1.0, TERRAIN_TILT_RATE * delta)
		car.pitch = lerpf(car.pitch, want_pitch, k)
		car.roll = lerpf(car.roll, want_roll, k)
		if snap:
			car.ground_off = want_off
		else:
			var rate := CURB_STEP_RATE_UP if want_off > car.ground_off else CURB_STEP_RATE
			car.ground_off = move_toward(car.ground_off, want_off, rate * delta)
		h += car.ground_off
	car.ground_y = h
	car.ride_off = lift_y - HOVER_HEIGHT
	car.node.transform = Transform3D(Basis.from_euler(Vector3(car.pitch + car.vis_pitch, car.yaw + car.vis_yaw,
		bank + car.roll)), Vector3(flat_pos.x, h + lift_y, flat_pos.z))


## Boden unter einem Wagen NEBEN der Spur: auf einem Block die begehbare Oberkante (Gehweg, Rampe, Hausplatte,
## Parkplatz) minus Gehweghöhe – so steht er wie früher PARK_HEIGHT über „0“, also 6 cm über dem Gehweg. Am Hang
## liegt die Platte eines Hauses auch UNTER der Fahrbahn (sie ist auf der Höhe der Hausmitte eben). Auf der Straße
## die Fahrbahn: Auf der Spur stimmt der Wert mit ihr überein. Ohne Gelände 0.
static func _curb_base(x: float, z: float) -> float:
	if not Terrain.active:
		return 0.0
	if surface_hook.is_valid():
		return float(surface_hook.call(x, z, SURFACE_CURB_BASE))   # freie Karte: kein Blockraster
	var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	if absf(x - bx) <= half and absf(z - bz) <= half:
		return Terrain.ground_at(x, z) - Config.SIDEWALK_HEIGHT
	return Terrain.height_at(x, z)


## Lage neben der Spur aus den vier Ecken (85 % der halben Maße): Neigung voraus und quer aus den Kantenmitteln,
## gedeckelt auf TERRAIN_SLOPE_MAX; die Höhe so, dass weder eine Ecke noch die Mitte unter dem Boden liegt – an der
## Ecke einer Hausplatte ist die Fläche verwunden, eine starre Karosserie liegt dort nur auf drei Punkten auf, und
## eine zu steile Rampe nimmt sie nicht ganz mit (dann steht sie auf der hohen Seite). Liefert Vector3(Höhe, Nicken,
## Rollen). Fünf Bodenabfragen – nur für die paar Wagen am Rand und einmal je Stellplatz.
func _curb_pose(car: Car, x: float, z: float, yaw: float) -> Vector3:
	var fx := -sin(yaw)
	var fz := -cos(yaw)
	var l := maxf(car.half_length * 0.85, 0.5)
	var w := maxf(car.half_width * 0.85, 0.5)
	var ax := fx * l            # nach vorn
	var az := fz * l
	var bx := -fz * w           # nach rechts
	var bz := fx * w
	var fr := _curb_base(x + ax + bx, z + az + bz)
	var fl := _curb_base(x + ax - bx, z + az - bz)
	var br := _curb_base(x - ax + bx, z - az + bz)
	var bl := _curb_base(x - ax - bx, z - az - bz)
	var sp := clampf(((fr + fl) - (br + bl)) / (4.0 * l), -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX)
	var sr := clampf(((fr + br) - (fl + bl)) / (4.0 * w), -TERRAIN_SLOPE_MAX, TERRAIN_SLOPE_MAX)
	var h := maxf(_curb_base(x, z), (fr + fl + br + bl) * 0.25)
	h = maxf(h, fr - sp * l - sr * w)
	h = maxf(h, fl - sp * l + sr * w)
	h = maxf(h, br + sp * l - sr * w)
	h = maxf(h, bl + sp * l + sr * w)
	# Luft unter der Ecke, die am weitesten über dem Boden steht (verwundene Fläche, gedeckelte Neigung)
	_pose_gap = maxf(maxf(h + sp * l + sr * w - fr, h + sp * l - sr * w - fl),
		maxf(h - sp * l + sr * w - br, h - sp * l - sr * w - bl))
	return Vector3(h, atan(sp), atan(sr))


## Wagen am Straßenrand abstellen: Licht und Schwebefelder aus, er sinkt auf die Straße.
## Abgestellt heißt: nichts reserviert, nichts angehalten, keine Panik, kein Manöver, Blaulicht und Beacon aus –
## er ist nur noch ein Gegenstand am Rand. Flugwagen heben nie über die Straße ab (kein _unpark/_plan_leg).
func set_parked(car: Car, value: bool) -> void:
	if car.parked == value:
		return
	car.parked = value
	for part: Node3D in car.hover_parts:
		if is_instance_valid(part):
			part.visible = not value
	if is_instance_valid(car.headlight):
		car.headlight.visible = not value
	if car.tail_light != null and is_instance_valid(car.tail_light):
		car.tail_light.visible = not value
	car.at_curb = false
	if value:
		_release_lock(car)
		car.speed = 0.0
		car.routing = true
		car.route.clear()
		car.arrived = true
		car.halt_time = 0.0
		car.stop_at = Vector3.INF
		car.stop_index = 0
		car.panic_time = 0.0
		car.rush_time = 0.0
		car.turning_back = false
		if car.looping:
			_end_loop(car)
		car.loop_wish = LoopReason.NONE
		car.gliding = false
		car.stuck = false
		car.stuck_time = 0.0
		car.park_on_arrive = false
		car.curb_slot = Vector3.INF
		car.stop_asap = false
		_hazard_off(car)
		for lamp: Node3D in car.lightbar:
			if is_instance_valid(lamp):
				lamp.visible = false
		if car.beacon != null and is_instance_valid(car.beacon):
			car.beacon.visible = false
		car.bar_state = 0
		awake.erase(car)
	else:
		car.arrived = false
		car.routing = false
		if not car.flyer:
			_unpark(car)
			# Das Unterbodenlicht kommt mit dem Kissen: dunkel einschalten, _hover_glow zieht es mit lift hoch –
			# sonst blitzte es ein Bild lang in voller Helligkeit auf, während der Wagen noch am Boden steht
			if is_instance_valid(car.underglow):
				car.underglow.light_energy = 0.0
			car.glow = 0.0
		if not awake.has(car):
			awake.append(car)
		wake_car(car, 8.0)


## Ausparken: Der Wagen steht in einer Bucht oder auf dem Gehweg – also NEBEN der Fahrbahn. Ohne diesen
## Schritt liefe seine Strecke direkt zur nächsten Kreuzung, und er führe schnurgerade quer über Gehwege und
## durch Häuser dorthin. Darum wird vorne ein Stück eingefügt: erst auf die eigene Fahrspur, dann normal weiter.
func _unpark(car: Car) -> void:
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	# Nächste erreichbare Kreuzung suchen (cell_near kennt das Raster und lässt gesperrte Kreuzungen aus).
	# Wichtig: NICHT selbst aus der Position rechnen – _lines ist ein Array ab 0, die Blocknummern laufen
	# aber von -half bis +half. Genau dieser Versatz ließ ausgeparkte Wagen quer durch die Stadt fahren.
	var cell := cell_near(pos)
	var junction := _junction(cell)
	# Richtung: die Straße, die von dieser Kreuzung weg am besten zur Lage des Wagens passt
	var best_dir := Vector3.ZERO
	var best_score := -INF
	for candidate: Vector3 in DIRECTIONS:
		if not _has_neighbor(cell, candidate):
			continue
		# Der Wagen soll auf der Straße landen, die ihm am nächsten liegt: Punkt 8 m hinter der Kreuzung
		var probe := junction + candidate * 8.0
		var score := -probe.distance_to(pos)
		if score > best_score:
			best_score = score
			best_dir = candidate
	if best_dir == Vector3.ZERO:
		best_dir = Vector3.RIGHT
	# Die Spur auf der EIGENEN Straßenseite nehmen: Steht der Wagen links der gefundenen Spur (Bordstein
	# gegenüber), fährt er in Gegenrichtung ab – sonst kreuzte er zum Ausparken die Gegenspur.
	var side_right := best_dir.cross(Vector3.UP)
	if (pos - (junction + side_right * Config.LANE_OFFSET)).dot(side_right) < 0.0:
		var far_cell := cell + _step(best_dir)
		if _has_neighbor(far_cell, -best_dir):
			cell = far_cell
			best_dir = -best_dir
	car.cell = cell
	car.direction = best_dir
	_plan_leg(car)   # setzt points (Fahrspur + Kurve) und rückt cell/direction eine Kreuzung weiter
	_prepend_merge(car, pos)
	if car.routing and car.route.is_empty():
		_set_stop_near(car)


## Einfädelstück vor die frisch geplante Gerade setzen: Punkt auf der Fahrspur neben dem Wagen, UNPARK_LEAD weiter
## vorn – dorthin fährt er zuerst, schräg nach vorn wie ein Auto, das aus der Lücke zieht (und für den Verkehr
## dahinter als Vordermann erkennbar). Danach: points = [pos, Einfädelpunkt, Kurveneinfahrt, ...], curve_from = 2.
func _prepend_merge(car: Car, pos: Vector3) -> void:
	var lane_start: Vector3 = car.points[0]
	var lane_end: Vector3 = car.points[1]
	var axis := lane_end - lane_start
	var length := axis.length()
	var entry := lane_start
	if length > 0.01:
		var t := clampf(((pos - lane_start).dot(axis / length) + UNPARK_LEAD) / length, 0.0, 1.0)
		entry = lane_start.lerp(lane_end, t)
	var points := PackedVector3Array([pos, entry])
	for i in range(1, car.points.size()):
		points.append(car.points[i])
	car.points = points
	car.index = 1
	car.curve_from = 2   # Punkt 1 ist das Ausparkstück, die Gerade läuft bis Punkt 2


## Wagen auf die Stellplätze der Parkplätze setzen (block_builder sammelt sie im BuildContext). DOPPELBUCHTEN
## (block_builder._build_parking): Die Liste enthält weiter jede alte Einzelbucht an ihrer alten Stelle ("pos", für
## power_grid und den Anteil car_share); der Wagen einer Doppelbucht steht auf ihrer Mitte ("car_pos"), die zweite Hälfte
## trägt "skip" und zieht nur die Würfe ihres früheren Wagens (_burn_parked_draws) – die Stadt bleibt bitgleich.
func spawn_parked_at(spots: Array, rng: RandomNumberGenerator) -> void:
	parking_spots = spots.duplicate()
	var bay := -1   # Multiplayer Stufe 0 (2026-11-17): Index der Bucht in spots = Aufbau-ID KIND_BAY
	for spot: Dictionary in spots:
		bay += 1
		if bool(spot.get("skip", false)):
			_burn_parked_draws(rng, true)
			continue
		var pos: Vector3 = spot.get("car_pos", spot["pos"])
		var yaw: float = spot["yaw"]
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var before := rng.state
		var car := _spawn_parked_car(pos, dir, rng, cars.size(), BAY_MAX_WIDTH)
		_check_parked_draws(rng, before)
		if car == null:
			continue   # Gelände: zu steil für diesen Platz
		NetIds.assign(car, NetIds.build_id(NetIds.KIND_BAY, bay))
		# Auf einem Parkplatz steht er quer zur Straße; die nächste Kreuzung dient nur als Startpunkt,
		# falls jemand einsteigt und losfährt (cell_near kennt das Raster, siehe _unpark).
		car.cell = cell_near(pos)
		car.direction = Vector3.RIGHT if _has_neighbor(car.cell, Vector3.RIGHT) else Vector3.BACK


## Abgestellte Wagen an den Bordstein setzen: je Straßenabschnitt höchstens ein paar, nie auf Kreuzungen,
## Zebrastreifen oder in der Fahrspur – sie stehen in der Rinne zwischen Fahrbahn und Bordstein.
## Seit die Wagen gleichmäßig größer sind (vehicle_builder.CAR_SCALE): Die Würfelfolge ist dieselbe wie vorher (Abschnitt,
## Lage, fester Mindestabstand PARK_GAP + 4,5 zwischen den GEWÜRFELTEN Plätzen, dann Typ und Wagen). Danach gilt für die
## Wagen die echte Länge: Wer einen schon gebauten Nachbarn der Reihe überdeckte (Streife 5,98 m, Feuerwehr 6,33 m),
## rückt am Bordstein entlang oder bleibt weg (_park_row_spot) – beides ohne neue Würfel. Dasselbe vor Laternen.
func spawn_parked(count: int, rng: RandomNumberGenerator) -> void:
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var placed: Array[Vector3] = []
	var row_cars: Array = []   # gebaute Wagen je Reihe: [Achse x?, Querlage, Lage entlang, halbe Länge]
	var tries := 0
	if _edges.is_empty():
		return   # kein befahrbarer Abschnitt (im Raster nie): sonst Division durch null beim Würfeln
	while placed.size() < count and tries < count * 12:
		tries += 1
		var edge: Array = _edges[rng.randi() % _edges.size()]
		var cell: Vector2i = edge[0]
		var dir: Vector3 = edge[1]
		var right := dir.cross(Vector3.UP)
		var a := _junction(cell)
		var b := _junction(cell + _step(dir))
		# Nur auf dem freien Stück zwischen den Haltelinien parken
		var t := rng.randf_range(0.22, 0.78)
		var along := a.lerp(b, t)
		var min_end := half_street + _stop_gap + 2.0
		if minf(along.distance_to(a), along.distance_to(b)) < min_end:
			continue
		var spot := along + right * PARK_CURB
		var free := true
		for other in placed:
			if spot.distance_to(other) < PARK_GAP + 4.5:
				free = false
				break
		if not free:
			continue
		placed.append(spot)
		# Typ zuerst – derselbe erste Wurf, den _spawn_parked_car sonst selbst zöge (wanted_type überspringt ihn dort).
		# CURB_MAX_WIDTH: kein Taxi am Bordstein (es ragte in die Fahrspur), daraus wird wie in den Buchten eine Limousine.
		var before := rng.state
		var type_name := _builder.random_type(CURB_MAX_WIDTH)
		var half_length := float(VehicleBuilder.TYPES[type_name]["length"]) / 2.0
		var at := _park_row_spot(row_cars, spot, dir, half_length, a, b, min_end, _lamp_along)
		if at == Vector3.INF:
			_burn_parked_draws(rng, false)   # Platz bleibt leer, die übrigen Würfe dieses Wagens trotzdem
			park_row_stats["dropped"] = int(park_row_stats.get("dropped", 0)) + 1
			continue
		if at != spot:
			park_row_stats["shifted"] = int(park_row_stats.get("shifted", 0)) + 1
		var car := _spawn_parked_car(at, dir, rng, placed.size(), INF, right, type_name)
		_check_parked_draws(rng, before)
		if car == null:
			row_cars.pop_back()   # Gelände: zu steil für diesen Platz – er steht nicht in der Reihe
			continue
		# Multiplayer Stufe 0 (2026-11-17): Aufbau-ID KIND_PARKED + Platznummer dieser Schleife (placed.size(), wie der Name)
		NetIds.assign(car, NetIds.build_id(NetIds.KIND_PARKED, placed.size()))
		car.cell = cell + _step(dir)
		car.direction = dir


## Parkreihe ohne neue Würfel (scale_plan §4.4): Stelle für einen Wagen der halben Länge half_length am Bordstein, die zu
## allen schon gebauten Wagen derselben Reihe (row_cars) echte halbe Längen + PARK_GAP/2 Luft lässt. Ist die gewürfelte
## Stelle frei, bleibt sie (bitgleich wie vorher). Sonst rückt der Wagen höchstens PARK_SHIFT_MAX am Bordstein entlang an
## die nächste freie Stelle neben einem Nachbarn – die Mitte nie näher als min_end an eine der Kreuzungen a, b. Vector3.INF:
## kein Platz. Der Wagen wird in row_cars eingetragen.
## LATERNEN (lamps = _lamp_along, Meter ab der Kreuzung mit der kleineren Lage): Sie stehen 0,4 m hinter dem Bordstein,
## mitten in der Parkreihe. Der Stadtbau prüfte sie nie – mit den längeren Wagen stand die Laterne sichtbar im Wagen
## (Aufnahme 2026-10-21: Feuerwehr). Jetzt dieselbe Regel wie beim Einparken (_curb_slot_free: Mitte mindestens
## max(LAMP_CLEAR, halbe Länge + 0,4) von der Laterne), ebenfalls nur durch Rücken oder Weglassen.
static func _park_row_spot(row_cars: Array, spot: Vector3, dir: Vector3, half_length: float, a: Vector3, b: Vector3,
		min_end: float, lamps: Array[float] = []) -> Vector3:
	var axis_x := absf(dir.x) > 0.5
	var lateral := spot.z if axis_x else spot.x
	var along := spot.x if axis_x else spot.z
	var lo := minf(a.x, b.x) if axis_x else minf(a.z, b.z)
	var hi := maxf(a.x, b.x) if axis_x else maxf(a.z, b.z)
	var lamp_need := maxf(LAMP_CLEAR, half_length + 0.4)
	var candidates: Array[float] = [along]
	for lamp: float in lamps:
		candidates.append(lo + lamp + lamp_need)
		candidates.append(lo + lamp - lamp_need)
	for entry: Array in row_cars:
		if entry[0] == axis_x and absf(float(entry[1]) - lateral) < 0.5:
			var need := half_length + float(entry[3]) + PARK_GAP * 0.5
			candidates.append(float(entry[2]) + need)
			candidates.append(float(entry[2]) - need)
	var best := INF
	for c: float in candidates:
		var shift := absf(c - along)
		if shift > PARK_SHIFT_MAX + 0.001 or (best < INF and shift >= absf(best - along)):
			continue
		if c != along and (c - lo < min_end or hi - c < min_end):
			continue
		var ok := true
		for lamp: float in lamps:
			if absf(lo + lamp - c) < lamp_need - 0.001:
				ok = false
				break
		for entry: Array in row_cars:
			if not ok:
				break
			if entry[0] == axis_x and absf(float(entry[1]) - lateral) < 0.5 \
					and absf(float(entry[2]) - c) < half_length + float(entry[3]) + PARK_GAP * 0.5 - 0.001:
				ok = false
				break
		if ok:
			best = c
			if c == along:
				break
	if best == INF:
		return Vector3.INF
	row_cars.append([axis_x, lateral, best, half_length])
	if best == along:
		return spot
	return Vector3(best, spot.y, spot.z) if axis_x else Vector3(spot.x, spot.y, best)


## Die Würfe eines abgestellten Wagens ziehen, ohne ihn zu bauen (verworfener Platz, zweite Hälfte einer Doppelbucht):
## dieselben Aufrufe in derselben Reihenfolge wie _spawn_parked_car – Typ (random_type: randf), Modell (build →
## BuildContext.pick: randi), Tempo (randf_range), Phase (randf), Schieflage (randf_range). with_type false: Der Typ ist schon
## gezogen (spawn_parked zieht ihn vorab). Beide Aufrufer bekommen den Stadtzufall (ctx.rng), aus dem auch der Bauer zieht.
static func _burn_parked_draws(rng: RandomNumberGenerator, with_type: bool) -> void:
	if with_type:
		rng.randf()
	rng.randi()
	rng.randf_range(7.0, 10.0)
	rng.randf()
	rng.randf_range(-0.05, 0.05)


## Selbstprüfung (einmal je Stadtbau): Steht der Stadtzufall nach dem ersten echten abgestellten Wagen (Zustand vorher:
## before, samt Typwurf) genau dort, wo _burn_parked_draws ihn hinstellen würde? Sonst verschöben verworfene Plätze die
## ganze Stadt danach – laut warnen statt still falsch.
func _check_parked_draws(rng: RandomNumberGenerator, before: int) -> void:
	if _parked_draws_checked:
		return
	_parked_draws_checked = true
	var probe := RandomNumberGenerator.new()
	probe.state = before
	_burn_parked_draws(probe, true)
	if probe.state != rng.state:
		push_warning("traffic: _spawn_parked_car würfelt anders als _burn_parked_draws – Doppelbuchten/Parkreihe verschieben die Stadt")


## Einen abgestellten Wagen bauen und hinstellen (leicht schief, damit keine Parade entsteht). Wer an seinen Würfen etwas
## ändert (auch in VehicleBuilder.build), muss _burn_parked_draws mitziehen (_check_parked_draws warnt sonst).
##   max_width: nur Typen bis zu dieser Breite (Parkplatzbuchten, BAY_MAX_WIDTH)
##   curb:      am Bordstein die Richtung von der Fahrbahn weg (right). Breite SW-Wagen rücken nach _curb_lateral
##              hinaus, damit sie nicht in die Fahrspur ragen.
func _spawn_parked_car(spot: Vector3, dir: Vector3, rng: RandomNumberGenerator, k: int, max_width := INF,
		curb := Vector3.ZERO, wanted_type := "") -> Car:
	var car := Car.new()
	# wanted_type (spawn_type_at): gezielt gesetzt, ohne den Typwurf – der Stadtbau ruft ohne und würfelt wie immer
	var type_name := wanted_type if wanted_type != "" else _builder.random_type(max_width)
	var visual := _builder.build(type_name)
	var spec: Dictionary = VehicleBuilder.TYPES[type_name]
	car.node = visual["node"]
	car.type_name = type_name
	car.node.name = "Parked_%s_%d" % [type_name, k]
	car.half_length = float(spec["length"]) / 2.0
	car.half_width = float(spec["width"]) / 2.0
	spot += curb * _curb_shift(car.half_width)
	car.lightbar.assign(visual["lightbar"])
	car.beacon = visual["beacon"]
	car.beacon_colors = visual["beacon_colors"]
	car.tail_light = visual["tail_light"]
	car.hover_parts.assign(visual["hover"])
	car.headlight = visual["headlight"]
	car.lamps = visual.get("lamps", [])
	car.max_speed = rng.randf_range(7.0, 10.0)
	car.phase = rng.randf() * TAU
	_hover_setup(car, spec)   # schon jetzt: Beim Ausparken läuft das Kissen mit denselben Werten an
	car.heading = dir
	car.leg_dir = dir
	car.lift = 0.0
	car.yaw = atan2(-dir.x, -dir.z) + rng.randf_range(-0.05, 0.05)
	# Flach wie alle Punkte der Spurlogik: Parkplatz-Buchten tragen mit Gelände schon die Höhe ihrer Platte
	# (block_builder._settle_on_terrain) – die Höhe bestimmt _place (neben der Spur: Gehweg, Rampe, Platte).
	spot.y = 0.0
	car.points = PackedVector3Array([spot, spot + dir * 0.1])
	car.index = 1
	add_child(car.node)
	cars.append(car)
	set_parked(car, true)
	_place(car, spot, PARK_HEIGHT, 0.0, 1.0)
	if Terrain.active and _pose_gap > PARK_FLOAT_MAX:
		# Zu steile Rampe (Hausplatte am Hang): Der Wagen stünde auf einer Ecke in der Luft. Der Platz bleibt leer –
		# die Würfel für diesen Wagen sind schon gezogen, alles danach wird wie ohne ihn gebaut.
		cars.erase(car)
		awake.erase(car)
		remove_child(car.node)
		car.node.queue_free()
		return null
	car.park_pos = car.node.position
	return car


## Was steht voraus? Liefert das NÄCHSTE Hindernis: Figur auf der Fahrbahn (Blick entlang der Strecke, aim),
## Wrack, gelandeter Flugwagen (lane_block) oder Auto in derselben Spur – ein wendendes Auto auf beiden Spuren
## und in jeder Richtung. Danach stehen in _block_dist der Abstand (Mitte bis Mitte entlang der Blickrichtung),
## in _block_walker die Figur und in _block_stuck, ob das Hindernis dauerhaft steht (stehende Figur, Wrack,
## lane_block, wendender oder festsitzender Vordermann).
## Fahrer in Panik und Agenten im Gefecht sehen keine Figuren; escape_time > 0: normale Autos werden ignoriert.
## Fliegende Flugwagen stehen nicht in _moving und zählen nie.
func _blocker(car: Car, pos: Vector3, aim: Vector3) -> Blocker:
	_block_walker = null
	_block_dist = INF
	_block_stuck = false
	_bump_room = INF
	if car.parked:
		return Blocker.NONE
	var result := Blocker.NONE
	var brake := car.speed * car.speed / (2.0 * BRAKING)
	if car.panic_time <= 0.0 and car.rush_time <= 0.0:
		# Vorausblick mit dem Bremsweg, gedeckelt auf die Rasterzelle (mehr deckt _nearby_walkers nicht ab)
		var look := clampf(brake + car.half_length + 1.5, LOOK_AHEAD_WALKERS, GRID_CELL)
		var aim_right := aim.cross(Vector3.UP)
		var car_on_road := _on_road(pos)  # beim Ausparken vom Gehweg zählt jeder, der im Weg steht
		for walker: Node3D in _nearby_walkers(pos):
			if walker == car.creep_walker:
				continue
			var p := walker.global_position
			var rel := p - pos
			var ahead := rel.x * aim.x + rel.z * aim.z
			# Wer schon unter der Karosserie steht, hält den Wagen nicht fest
			if ahead < car.half_length or ahead > look or ahead >= _block_dist:
				continue
			if absf(rel.x * aim_right.x + rel.z * aim_right.z) >= maxf(LANE_CLEARANCE_WALKERS, car.half_width + 0.45):
				continue
			if car_on_road and not _on_road(p):
				continue   # wartet auf der Gehwegecke, will nicht über die Straße
			_block_dist = ahead
			_block_walker = walker
			result = Blocker.WALKER
		if result == Blocker.WALKER:
			_block_stuck = _is_standing(_block_walker)
	var right := car.heading.cross(Vector3.UP)
	# Wracks und gelandete Flugwagen: auch beim Auflösen von Blockaden nicht durchfahren
	var fixed_look := minf(maxf(LOOK_AHEAD_CARS, brake + car.half_length + 3.5), CAR_GRID_CELL)
	for wreck in wrecks:
		if not is_instance_valid(wreck):
			continue
		var ahead := _ahead_in_lane(wreck_rel(wreck, pos, car.heading), car.heading, right, fixed_look, LANE_CLEARANCE_CARS)
		if ahead < _block_dist:
			_block_dist = ahead
			_block_walker = null
			_block_stuck = true
			result = Blocker.CAR
	for flyer in _lane_blocks:
		var ahead := _ahead_in_lane(flyer.node.position - pos, car.heading, right, fixed_look, LANE_CLEARANCE_CARS)
		if ahead < _block_dist:
			_block_dist = ahead
			_block_walker = null
			_block_stuck = true
			result = Blocker.CAR
	for other: Car in _cars_near(pos):
		if other == car:
			continue
		var rel := other.node.position - pos
		var ahead := rel.x * car.heading.x + rel.z * car.heading.z
		var look := minf(maxf(LOOK_AHEAD_CARS, brake + car.half_length + other.half_length + 1.0), CAR_GRID_CELL)
		if ahead <= 0.5 or ahead > look or ahead >= _block_dist:
			continue
		var side := absf(rel.x * right.x + rel.z * right.z)
		if other.turning_back:
			# Wendet quer über beide Spuren: Hindernis für jeden, egal in welche Richtung er fährt
			if side < _tb_clearance(other):
				_block_dist = ahead
				_block_walker = null
				_block_stuck = true
				result = Blocker.CAR
			continue
		# Querverkehr ignorieren: Kreuzungen regelt die Reservierung
		if side >= LANE_CLEARANCE_CARS or other.heading.dot(car.heading) < 0.2:
			continue
		# Sieht das andere Auto uns ebenfalls vor sich, fährt keiner hinter dem anderen her
		if -rel.dot(other.heading) > 0.5:
			continue
		# Stoßstangen-Grenze gilt immer, auch beim Auflösen einer Kreisblockade
		_bump_room = minf(_bump_room, ahead - car.half_length - other.half_length - CAR_BUMP_GAP)
		if car.escape_time > 0.0:
			continue
		_block_dist = ahead
		_block_walker = null
		_block_stuck = _stands_for_good(other)
		result = Blocker.CAR
	return result


## Steht der Vordermann aus eigenem Grund (festgefahren, angekommen/abgestellt auf der Fahrbahn, Halt zum Ein- und
## Aussteigen, EMP)? Dann wartet niemand auf ihn bis zur Deadlock-Flucht, sondern wendet wie vor einem Wrack.
## Vorher zählte nur other.stuck: Hinter einem angekommenen Wagen lief nach DEADLOCK_PATIENCE die Flucht an,
## und die ignorierte alle Autos – der Hintermann fuhr in den Stehenden hinein.
static func _stands_for_good(other: Car) -> bool:
	return other.stuck or other.arrived or other.halt_time > 0.0 or other.disabled_time > 0.0


static func _is_standing(walker: Node3D) -> bool:
	return walker != null and (walker as CharacterBody3D).velocity.length() < 0.3


## Abstand voraus, wenn relative in der Spur liegt (sonst INF).
static func _ahead_in_lane(relative: Vector3, forward: Vector3, right: Vector3, look_ahead: float, clearance: float) -> float:
	var ahead := relative.x * forward.x + relative.z * forward.z
	if ahead <= 0.5 or ahead > look_ahead:
		return INF
	if absf(relative.x * right.x + relative.z * right.z) >= clearance:
		return INF
	return ahead


## Steht p auf der Fahrbahn (weniger als ROAD_HALF_WIDTH von einer Straßenmitte, auch im Kreuzungsquadrat)?
## Straßenmitten liegen bei (i + 0,5)·BLOCK_SPACING, Blockmitten bei i·BLOCK_SPACING (police_patrol._on_sidewalk).
static func _on_road(p: Vector3) -> bool:
	if surface_hook.is_valid():
		return bool(surface_hook.call(p.x, p.z, SURFACE_ROAD))   # freie Karte: Flächenraster statt Blockraster
	var edge := Config.BLOCK_SPACING / 2.0 - ROAD_HALF_WIDTH
	var local_x := absf(p.x - roundf(p.x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING)
	var local_z := absf(p.z - roundf(p.z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING)
	return (local_x > edge or local_z > edge) and not StreetLayout.covered(p)


## Figuren unter der Karosserie werden umgestoßen (Richtung: Fahrtrichtung + zur Seite weg).
func _run_over(car: Car, pos: Vector3) -> void:
	var right := car.heading.cross(Vector3.UP)
	# Breite SW-Wagen ragen über den Bordstein und schneiden in Kurven die Gehwegecke: Wer dort steht, wird nicht
	# umgestoßen, solange der Wagen selbst auf der Fahrbahn ist (gleiche Regel wie _blocker).
	var car_on_road := _on_road(pos)
	for walker: Node3D in _nearby_walkers(pos):
		if car_on_road and not _on_road(walker.global_position):
			continue
		var relative := walker.global_position - pos
		var along := relative.x * car.heading.x + relative.z * car.heading.z
		var side := relative.x * right.x + relative.z * right.z
		if absf(along) < car.half_length + 0.3 and absf(side) < car.half_width + 0.35:
			var push := (car.heading + right * signf(side) * 0.8).normalized()
			if walker.has_method("set_last_hit"):
				walker.set_last_hit(car.speed * HIT_DAMAGE_PER_SPEED, walker.global_position + Vector3.UP * 0.9, "car")
			walker.take_hit(push, car.speed * HIT_DAMAGE_PER_SPEED)
			hover_kick(car, -0.25, -0.4)   # der Aufprall drückt Nase und Kissen kurz nach unten
			person_run_over.emit(car, walker)  # sitzt ein Agent am Steuer, geht das auf sein Konto


## Straßenobjekte unter und vor der Karosserie: Was der Wagen rammt, fliegt weg oder geht zu Bruch
## (props.ram) – und der Wagen nimmt dabei selbst Schaden. Beides läuft nur alle RAM_TICK Sekunden und
## erst ab RAM_MIN_SPEED: Die Suche geht über das 8-m-Raster von props, und _drive ist der heißeste Pfad
## dieser Datei (je fahrendem Auto je Bild).
func _ram_props(car: Car, pos: Vector3, delta: float) -> void:
	car.ram_timer -= delta
	if props == null or car.speed < RAM_MIN_SPEED or car.ram_timer > 0.0:
		return
	car.ram_timer = RAM_TICK
	# Was steht direkt vor der Stoßstange? props.ram meldet nicht zurück, was es erwischt hat – für den
	# Schaden AM WAGEN braucht es aber die Sorte. Ein kurzer Strahl von der Stoßstange nach vorn beantwortet
	# das in einer zweiten Rastersuche und findet genau das Stück, in das der Wagen gerade hineinfährt.
	# Gefragt wird VOR dem Rammen: danach ist das Objekt womöglich schon zerstört und aus dem Raster.
	# pos ist flach: die Höhe des Bodens darunter dazu (props.ram vergleicht die Höhe, "andere Etage oder Dach")
	var at := Vector3(pos.x, car.ground_y, pos.z)
	var bumper := at + Vector3.UP * 0.5 + car.heading * car.half_length
	var vorn: Dictionary = props.trace(bumper, car.heading, car.speed * RAM_TICK + 0.4)
	props.ram(at, car.heading, car.half_length + 0.3, minf(car.half_width + 0.35, _ram_side(car)), car.speed)
	if vorn.is_empty():
		return
	var kind: String = vorn["prop"].kind
	if kind in RAM_SOFT_KINDS:
		hover_kick(car, -0.15, -0.25)   # leichtes Zeug: die Nase nickt nur kurz
		return
	hover_kick(car, -0.35, -0.9)   # Laterne, Baum, Trafo: die Nase taucht tief, das Kissen staucht
	# NACHGEREICHT und nicht sofort: _ram_props läuft aus der Schleife über cars heraus, und ein zerstörter
	# Wagen nimmt sich selbst aus genau dieser Liste (destroy_car). Mitten in der Schleife zu löschen
	# überspringt den nachrückenden Wagen für ein Bild und lässt _drive mit einem Knoten weiterrechnen, der
	# schon dem Wrack gehört. damage_car prüft selbst, ob der Wagen noch fährt.
	damage_car.call_deferred(car, car.speed * RAM_CAR_DAMAGE)


# ==============================================================================
#  KREUZUNGS-RESERVIERUNG
# ==============================================================================

## Kreuzung car.cell reservieren. Nur, wenn sie niemand hat UND sie frei zu befahren ist (_junction_problem);
## der Grund einer Absage steht danach in _lock_problem.
func _try_lock(car: Car, reckless := false) -> bool:
	var holder: Car = _junction_owner.get(car.cell)
	if holder != null and holder != car:
		_lock_problem = 3
		return false
	_lock_problem = _junction_problem(car, reckless)
	if _lock_problem != 0:
		return false
	_junction_owner[car.cell] = car
	car.has_lock = true
	return true


## Kann der Wagen die Kurve ohne Halt durchfahren? 0 = ja.
##   1 = eine STEHENDE Figur auf der Fahrbahn im Kurvenkorridor (von der Stoßstange über die ganze Kurve bis
##       eine Wagenlänge hinter das Kurvenende) oder in der Ausfahrtspur bis LOOK_AHEAD_WALKERS + 1 m dahinter;
##       Fahrer in Panik prüfen das nicht.
##   2 = hinter dem Kurvenende steht ein (nicht festsitzender) Wagen näher als half_length + 1 m – ein Stau, der
##       sich auflöst; nach DEADLOCK_PATIENCE hilft escape_time.
##   4 = DAUERHAFT versperrt: Wrack oder gelandeter Flugwagen im Kurvenkorridor oder so dicht hinter dem Kurvenende,
##       dass ein dahinter haltender Wagen nicht mehr wenden könnte (_try_turn_back verlangt half_street + _stop_gap
##       + half_length + 2 Abstand zur Kreuzung, gehalten wird LOOK_AHEAD_CARS davor), oder ein festsitzender
##       (stuck) Wagen in der Ausfahrt. Das gilt auch mit escape_time: Wer da hineinführe, stünde in der Kurve
##       fest – ohne Wenden, ohne Kriechen, mit der Sperre. Der Wartende gilt stattdessen als stuck und wendet.
## Wer in all diesen Fällen einführe, bliebe mitten auf der Kreuzung stehen und sperrte den ganzen Querverkehr.
func _junction_problem(car: Car, reckless: bool) -> int:
	var exit: Vector3 = car.points[car.points.size() - 1]
	var out := car.direction
	var out_right := out.cross(Vector3.UP)
	var pos := Vector3(car.node.position.x, 0.0, car.node.position.z)
	var b := _junction(car.cell)
	if not reckless:
		var reach := car.half_width + WALKER_GAP
		var square := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
		for walker: Node3D in _nearby_walkers(b):
			var p := walker.global_position
			if absf(p.x - b.x) > 12.0 or absf(p.z - b.z) > 12.0 or not _on_road(p):
				continue
			# Wer über einen Zebrastreifen GEHT, ist vorbei, bis der Wagen dort ist. Im Kreuzungsquadrat selbst zählt
			# jede Figur: Wer dort herumläuft (Tatort, Gefecht), hielte den Wagen mitten in der Kurve fest – mit der Sperre.
			if not _is_standing(walker) and (absf(p.x - b.x) > square or absf(p.z - b.z) > square):
				continue
			if _near_route(car, pos, Vector3(p.x, 0.0, p.z), out, reach):
				return 1
		# ... und in der Ausfahrt: Angehalten wird schon, sobald die Figur LOOK_AHEAD_WALKERS voraus steht. Wer dort
		# steht, hielte den Wagen noch IN der Kurve fest – mit der Sperre, bis er nach CREEP_AFTER vorbeikriecht
		# (nachgemessen: ein Agent 12 m hinter der Kreuzungsmitte hielt so 18 s lang die ganze Kreuzung).
		var tail := LOOK_AHEAD_WALKERS + 1.0
		for walker: Node3D in _nearby_walkers(exit + out * (tail * 0.5)):
			var p := walker.global_position
			if not _is_standing(walker) or not _on_road(p):
				continue
			var rel := p - exit
			var along := rel.x * out.x + rel.z * out.z
			if along > -0.5 and along < tail \
					and absf(rel.x * out_right.x + rel.z * out_right.z) < maxf(LANE_CLEARANCE_WALKERS, car.half_width + 0.45):
				return 1
	# Feste Hindernisse (Wracks, gelandete Flugwagen: kleine Listen): Mitte in der Ausfahrt bis need_fixed hinter
	# dem Kurvenende, oder nah an der Kurve selbst (Zebrastreifen, Kreuzung – die Strecke dorthin liegt ganz im
	# Quadrat ±FIXED_NEAR um die Kreuzungsmitte, weiter weg lohnt die Punktschleife von _near_route nicht)
	# Dazu die GERADE Verlängerung der Zufahrt bis hinter die Kreuzungsmitte: _blocker sucht Wracks entlang der
	# Fahrtrichtung, und die zeigt bis zum Kurvenanfang geradeaus – ein Rechtsabbieger hielte sonst vor einem Wrack
	# mitten auf der Kreuzung an, mit der Sperre und der Stoßstange auf dem Zebrastreifen.
	var need_fixed := _stop_gap + 2.0 + LOOK_AHEAD_CARS + car.half_length - TURN_LEAD + 1.0
	var reach_fixed := car.half_width + 1.3
	var lane_right := car.leg_dir.cross(Vector3.UP)
	var lane_reach := (b - pos).dot(car.leg_dir) + 3.0
	for wreck in wrecks:
		if not is_instance_valid(wreck):
			continue
		var w: Vector3 = wreck.position
		var ext := wreck_excess(wreck, out)   # großes oder schief liegendes Wrack: Fenster wachsen (WRECK_REF_HALF)
		if _in_exit(w - exit, ext.x, out, out_right, need_fixed, ext.y) \
				or _ahead_in_lane(wreck_rel(wreck, pos, car.leg_dir), car.leg_dir, lane_right, lane_reach, LANE_CLEARANCE_CARS) < INF:
			return 4
		if absf(w.x - b.x) < FIXED_NEAR and absf(w.z - b.z) < FIXED_NEAR \
				and _near_route(car, pos, Vector3(w.x, 0.0, w.z), out, reach_fixed + maxf(ext.x, ext.y)):
			return 4
	for flyer: Car in _lane_blocks:
		var f: Vector3 = flyer.node.position
		if _in_exit(f - exit, 0.0, out, out_right, need_fixed) \
				or _ahead_in_lane(f - pos, car.leg_dir, lane_right, lane_reach, LANE_CLEARANCE_CARS) < INF:
			return 4
		if absf(f.x - b.x) < FIXED_NEAR and absf(f.z - b.z) < FIXED_NEAR \
				and _near_route(car, pos, Vector3(f.x, 0.0, f.z), out, reach_fixed):
			return 4
	# Wagen in der Ausfahrt: ein FESTSITZENDER zählt wie ein festes Hindernis (need_fixed, Mitte) – die Schlange
	# hinter einem gelandeten Flugwagen wächst sonst Wagen für Wagen zurück in die Kreuzung, und wer zuletzt
	# einführe, stünde in der Kurve mit der Sperre, während der Kopf der Schlange auf die Gegenspur wartet, auf der
	# die Wagen vor eben dieser Sperre stehen (Kreis ohne Ende). Ein fahrender Stau zählt nur ganz dicht (2).
	var need := car.half_length + 1.0
	for other: Car in _cars_near(exit):
		if other == car:
			continue
		var rel := other.node.position - exit
		if other.stuck and (_in_exit(rel, 0.0, out, out_right, need_fixed) \
				or _in_exit(rel, other.half_length, out, out_right, need)):
			return 4
		if car.escape_time <= 0.0 and _in_exit(rel, other.half_length, out, out_right, need):
			return 2
	return 0


## Die geplante Ausfahrt ist dauerhaft versperrt (_junction_problem 1/4): Ein Wagen OHNE Ziel biegt dann eben anders
## ab – geradeaus, links, rechts, wenden nur wo erlaubt, in fester Reihenfolge ab car.phase (kein Würfel). Genommen
## wird die erste Richtung, die nicht selbst dauerhaft versperrt ist. Das ist besser als an der Haltelinie zu wenden:
## Dafür muss die Gegenspur frei sein, und neben einer Schlange hinter einem gelandeten Flugwagen ist sie das oft
## nicht (zwei Schlangen nebeneinander, jede sperrt der anderen das Wenden). false = keine andere Richtung frei,
## die Kurve bleibt wie sie war.
func _try_other_exit(car: Car, reckless: bool) -> bool:
	if car.routing or not _curve_replaceable(car):
		return false
	var planned := car.direction
	var first := int(car.phase * 7.0) % DIRECTIONS.size()
	for k in DIRECTIONS.size():
		var candidate: Vector3 = DIRECTIONS[(first + k) % DIRECTIONS.size()]
		if candidate == planned or not _has_neighbor(car.cell, candidate):
			continue
		if candidate == -car.leg_dir and (not allows_uturn(car.cell) or car.half_length * 2.0 >= UTURN_MAX_LENGTH):
			continue   # wie das Zufallswenden in _plan_leg: nie unter dem Skywalk, nie mit einem langen Kasten
		_replace_curve(car, candidate)
		var problem := _junction_problem(car, reckless)
		if problem != 1 and problem != 4:
			return true
	_replace_curve(car, planned)
	return false


## Liegt p näher als reach an der restlichen Strecke (ab der Stoßstange bis eine Wagenlänge hinter das Ende)?
func _near_route(car: Car, pos: Vector3, p: Vector3, out: Vector3, reach: float) -> bool:
	var n := car.points.size()
	var previous := pos
	var first: Vector3 = car.points[mini(car.index, n - 1)]
	var to_first := first - pos
	var d := to_first.length()
	if d > 0.01:
		previous = pos + to_first / d * minf(car.half_length, d)
	for i in range(car.index, n):
		var point: Vector3 = car.points[i]
		if Geometry3D.get_closest_point_to_segment(p, previous, point).distance_to(p) < reach:
			return true
		previous = point
	return Geometry3D.get_closest_point_to_segment(p, previous, previous + out * car.half_length).distance_to(p) < reach


## Belegt ein Körper (Mitte rel vom Kurvenende, halbe Länge other_half) die ersten need Meter der Ausfahrtspur?
## side_extra: Überstand eines Wracks quer zur Spur (wreck_excess).
static func _in_exit(rel: Vector3, other_half: float, out: Vector3, out_right: Vector3, need: float, side_extra := 0.0) -> bool:
	if absf(rel.x * out_right.x + rel.z * out_right.z) >= LANE_CLEARANCE_CARS + side_extra:
		return false
	var along := rel.x * out.x + rel.z * out.z
	return along - other_half < need and along + other_half > -0.5


func _release_lock(car: Car) -> void:
	if car.has_lock and _junction_owner.get(car.cell) == car:
		_junction_owner.erase(car.cell)
	car.has_lock = false


# ==============================================================================
#  STRECKENPLANUNG
# ==============================================================================

## Plant die Strecke von der aktuellen Kreuzung (car.cell) bis zur nächsten und durch deren Kurve.
func _plan_leg(car: Car) -> void:
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var lane := Config.LANE_OFFSET
	var dir := car.direction
	var next_cell := car.cell + _step(dir)
	var right := dir.cross(Vector3.UP)  # Rechtsverkehr: Spur rechts der Mittellinie
	var a := _junction(car.cell)
	var b := _junction(next_cell)

	var start := a + right * lane + dir * half_street

	# Autopilot nach dem Aussteigen: auf jeder neuen Geraden nach einem freien Bordsteinplatz sehen
	if car.park_on_arrive and car.curb_slot == Vector3.INF:
		var slot := _find_curb_slot(car, a, dir, 0.0)
		if slot != Vector3.INF:
			var none: Array[Vector2i] = []
			_aim_curb(car, slot, dir, none, false)

	# Nächste Richtung: alles außer Wenden, sofern die Straße weitergeht
	var options: Array[Vector3] = []
	for candidate: Vector3 in DIRECTIONS:
		if candidate != -dir and _has_neighbor(next_cell, candidate):
			options.append(candidate)
	# Sackgasse: wenden (ohne Würfel, wie immer). Sonst genau EIN Wurf – er entscheidet auch das seltene
	# Zufallswenden (höhere Bits), damit die Zufallsfolge des übrigen Verkehrs dieselbe bleibt.
	var next_dir := -dir
	var roll := 0
	if not options.is_empty():
		roll = _rng.randi()
		next_dir = options[roll % options.size()]
	var uturn_ok := allows_uturn(next_cell) and _has_neighbor(next_cell, -dir)
	# Wende in der Luft (Salto) auf DIESER Geraden möglich? Größe gegen die Deckenstufe der Straße (Skywalk).
	var loopable := _loop_capable(car, dir, start)
	car.loop_wish = LoopReason.NONE
	# Spielerwagen: die Abzweigung kommt aus der Route statt aus dem Zufall (der RNG wird trotzdem gezogen,
	# damit der übrige Verkehr dieselbe Zufallsfolge behält). Routen dürfen wenden (road_router.gd).
	if car.routing:
		if not car.route.is_empty() and car.route[0] == next_cell:
			car.route.pop_front()
		if car.route.is_empty():
			car.stop_at = Vector3.INF  # Ziel: auf dieser Geraden wird angehalten (Haltepunkt unten)
		else:
			var step := car.route[0] - next_cell
			var wanted := Vector3(step.x, 0.0, step.y)
			if wanted in options or (wanted == -dir and uturn_ok):
				next_dir = wanted
			else:
				car.route.clear()  # Route passt nicht mehr (Kreuzung gesperrt): hier anhalten
	elif car.panic_time > 0.0:
		next_dir = _flee_dir(car, a, b, dir, options, uturn_ok, next_dir)
	elif loopable and not options.is_empty() and float((roll >> 16) % 1000) < loop_chance() * 1000.0:
		# ZUFALLSWENDE IN DER LUFT irgendwo auf dieser Geraden: die Stelle aus weiteren Bits DESSELBEN Wurfs (keine
		# neuen Würfel). Die Kurve an der Kreuzung bleibt die gewürfelte Abzweigung – klappt die Wende bis zur
		# Haltelinie nicht (Gegenspur voll, Luftraum belegt), biegt er eben so ab.
		car.loop_wish = LoopReason.RANDOM
		car.loop_at = LOOP_AT_MIN + LOOP_AT_SPAN * float((roll >> 8) & 255) / 255.0
	elif not loopable and uturn_ok and not options.is_empty() and car.half_length * 2.0 < UTURN_MAX_LENGTH \
			and float((roll >> 16) % 1000) < Config.CAR_UTURN_CHANCE * 1000.0:
		# ab und zu wendet jemand an der Kreuzung – nur, wer auf dieser Straße nicht in der Luft wenden kann (sonst
		# ersetzt die Zufallswende oben diese Kurve; beide zusammen wären die doppelte Rate)
		next_dir = -dir

	var points := PackedVector3Array([start])
	points.append_array(_build_curve(car, b, dir, next_dir))
	car.points = points
	car.index = 1
	car.curve_from = 1
	car.leg_dir = dir
	car.cell = next_cell
	car.turning = next_dir != dir
	car.direction = next_dir
	# Jede andere Wende an b (Route, Flucht, Sackgasse) lieber vorher auf der Geraden in der Luft – die Wendekurve
	# bzw. Haarnadel an der Kreuzung bleibt gebaut und ist der Rückfall, wenn es bis zur Haltelinie nicht klappt.
	if next_dir == -dir and loopable and car.loop_wish == LoopReason.NONE:
		car.loop_wish = LoopReason.PLANNED
		car.loop_at = LOOP_AT_MIN
	car.creep_walker = null
	car.creep_watch = null
	car.creep_time = 0.0
	if car.routing and car.route.is_empty():
		_set_stop_near(car)  # letzte Gerade: hier wird angehalten


## Flucht in Panik: an der nächsten Kreuzung die Richtung, die am weitesten von panic_from wegführt. Liegt die
## Gefahr voraus, darf auch gewendet werden. Nur für nicht geroutete Wagen, nie mitten auf der Geraden.
func _flee_dir(car: Car, a: Vector3, b: Vector3, dir: Vector3, options: Array[Vector3], uturn_ok: bool,
		fallback: Vector3) -> Vector3:
	var away := Vector3(b.x - car.panic_from.x, 0.0, b.z - car.panic_from.z)
	if away.length_squared() < 0.01:
		return fallback
	away = away.normalized()
	var best := fallback
	var best_score := -INF
	for candidate: Vector3 in options:
		var score := candidate.dot(away)
		if score > best_score:
			best_score = score
			best = candidate
	var danger_ahead := (car.panic_from - a).dot(dir) > 0.0
	if uturn_ok and danger_ahead and (-dir).dot(away) > best_score:
		best = -dir
	return best


## Punkte der Kurve an der Kreuzung b: [Einfahrt, Bogen ..., Ausfahrt]. Der Bogen beginnt TURN_LEAD Meter vor der
## Kreuzung und endet genauso weit dahinter: Ein Auto, das erst an der Haltelinie einlenkt, sieht immer eckig aus,
## egal wie fein die Kurve unterteilt ist. Setzt car.uturn und den Bereich des Wendebogens (arc_from/arc_to).
func _build_curve(car: Car, b: Vector3, dir: Vector3, next_dir: Vector3) -> PackedVector3Array:
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var lane := Config.LANE_OFFSET
	var right := dir.cross(Vector3.UP)  # Rechtsverkehr: Spur rechts der Mittellinie
	var next_right := next_dir.cross(Vector3.UP)
	var entry := b + right * lane - dir * (half_street + TURN_LEAD)
	var exit := b + next_right * lane + next_dir * (half_street + TURN_LEAD)
	var points := PackedVector3Array([entry])
	car.uturn = false
	car.arc_from = 0
	car.arc_to = 0
	if next_dir == -dir and _uturn_ok_at(b):
		# WENDEN: gerade in die Kreuzung bis 1 m hinter die Mitte, Halbkreis (Radius = Spurabstand) über die
		# Seite in Fahrtrichtung auf die Gegenspur, gerade hinaus. Gleiches Punkteschema wie jede Kurve –
		# Reservierung, Haltepunkt und Index-Logik brauchen keinen Sonderfall.
		var center := b + dir * 1.0
		points.append(center + right * lane)
		for s in range(1, TURN_SAMPLES + 1):
			var angle := PI * float(s) / TURN_SAMPLES
			points.append(center + right * (lane * cos(angle)) + dir * (lane * sin(angle)))
		points.append(exit)
		car.uturn = true
		car.arc_from = 1
		car.arc_to = 1 + TURN_SAMPLES
		return points
	# Kontrollpunkt: bei Geradeaus die Mitte, beim Abbiegen der Schnittpunkt beider Spuren
	# (Sackgasse unter dem Skywalk: die alte enge Haarnadel um die Mitte)
	var control := (entry + exit) / 2.0 if next_dir == dir else b + right * lane + next_right * lane
	for s in range(1, TURN_SAMPLES + 1):
		var u := float(s) / TURN_SAMPLES
		points.append(entry.lerp(control, u).lerp(control.lerp(exit, u), u))
	return points


func _junction(cell: Vector2i) -> Vector3:
	return Vector3(_lines[cell.x], 0.0, _lines[cell.y])


static func _step(dir: Vector3) -> Vector2i:
	return Vector2i(roundi(dir.x), roundi(dir.z))


func _has_neighbor(cell: Vector2i, dir: Vector3) -> bool:
	var next := cell + _step(dir)
	if _blocked.has(cell) or _blocked.has(next):
		return false
	if not StreetLayout.is_open(cell, next):
		return false   # im Straßen-Editor geschlossen: Fußgängerzone, dort fährt nichts
	return next.x >= 0 and next.y >= 0 and next.x < _lines.size() and next.y < _lines.size()


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): ABGLEICH DER WAGEN (VERTRAG mp2 §3.2, §6.5)
# ==============================================================================
## Host-autoritativ: Der Host liest (net_car_flags, net_spawn_params), der Mitspieler zeigt PUPPEN. Bei ihm ist traffic._process
## aus (set_puppet_mode) – kein _drive, kein grober Schritt, kein sky.step, keine Kreuzungssperre, kein Ausweichen. Lage und
## Zustand kommen aus den Schnappschüssen des Hosts: replication_client ruft je Bild puppet_pose für jeden dargestellten Wagen
## (schon geglättet) und danach EINMAL puppet_step (Blaulicht, Warnblinker, Schwebeglühen, Bremslicht, veraltete Wagen,
## _sync_bodies). Ohne Netz-Sitzung läuft hiervon nichts; kein Wurf aus _rng oder ctx.rng – der Puppenbau nimmt einen eigenen
## Bauer mit eigenem Zufall, der nur die Modellwahl des Hosts nachstellt (_puppet_visual).
const Views = preload("res://scripts/net/views.gd")
## Zustandsbits eines Wagens (für die Replikation undurchsichtige Zahl, Bedeutung nur hier):
const NET_CF_PARKED := 1       # car.parked
const NET_CF_DUTY := 2         # car.duty > 0: Blaulicht läuft
const NET_CF_HAZARD := 4       # Warnblinker aktiv (Panik oder gerade an) – der Mitspieler blinkt selbst im Takt HAZARD_HZ
const NET_CF_HIDDEN := 8       # car.asleep oder Knoten unsichtbar
const NET_CF_LOOPING := 16     # Salto-Wende läuft (nur Kennzeichen)
const NET_CF_AIRBORNE := 32    # is_airborne: Flugwagen in der Luft
const NET_CF_DISABLED := 64    # EMP (disabled_time > 0): Unterbodenlicht stottert
const NET_CF_OCCUPIED := 128   # Agenten im Wagen (nur Kennzeichen – die Insassen kommen über puppet_occupants)
const PUPPET_STALE_MS := 1500      # so lange ohne puppet_pose: ein fahrender Wagen verschwindet (hat den Interessenbereich verlassen)
const PUPPET_SCAN_MS := 500        # Takt der Prüfung auf veraltete Wagen und Geister (2 Hz)
const PUPPET_GHOST_MARGIN := 16.0  # abgestellt, veraltet und so nah am eigenen Ausschnitt (Host-Rand 24 m): dort ist er nicht mehr
const PUPPET_GHOST_MS := 1000      # ... schon so lange, dann erst ausblenden
const PUPPET_BRAKE_DECEL := 6.0    # m/s²: so viel Tempoverlust gilt als Bremsen (Quantisierung 0,25 m/s je 50 ms rauscht bis 5)
## Puppen-Modus (nur beim Mitspieler nach GO). Gelesen nur von neuen Funktionen.
var puppet := false
var _puppet_now_ms := 0
var _puppet_scan_ms := 0
var _puppet_builder: VehicleBuilder = null   # eigener Bauer mit eigenem Zufall (_puppet_visual)
var _puppet_rng: RandomNumberGenerator = null
var _puppet_seat := {}                       # instance_id des Agenten -> Car (puppet_occupants); nie Knoten als Schlüssel


## HOST: Zustandsbits eines Wagens für den Schnappschuss (CAR-Eintrag, VERTRAG mp2 2.2).
func net_car_flags(car) -> int:
	if car == null or not (car is Car):
		return 0
	var c: Car = car
	var f := 0
	if c.parked:
		f |= NET_CF_PARKED
	if c.duty > 0.0:
		f |= NET_CF_DUTY
	if c.hazard_on or (c.panic_time > 0.0 and not c.parked):
		f |= NET_CF_HAZARD
	if c.asleep or not is_instance_valid(c.node) or not c.node.visible:
		f |= NET_CF_HIDDEN
	if c.looping:
		f |= NET_CF_LOOPING
	if is_airborne(c):
		f |= NET_CF_AIRBORNE
	if c.disabled_time > 0.0:
		f |= NET_CF_DISABLED
	if not c.occupants.is_empty():
		f |= NET_CF_OCCUPIED
	return f


## HOST: Bauparameter eines Wagens für SPAWN (VERTRAG mp2 2.4). Boden- UND Flugwagen sind reine Daten: Typ, Modellnummer (am
## Knoten abgelesen: das Mesh von "Body" gegen VehicleBuilder.model_shape), Name, Lage, Gier, abgestellt. spawn_flyer bekommt
## zwar fertige Knoten, die entstehen aber aus genau diesen Daten (VehicleBuilder.build) – also werden Flugwagen mitgeschickt.
## {} = nicht nachbaubar (Spursperre, unbekannter Typ, Knoten weg): der Host schickt dann nichts.
func net_spawn_params(car) -> Dictionary:
	if car == null or not (car is Car):
		return {}
	var c: Car = car
	if c.lane_block or not is_instance_valid(c.node) or not c.node.is_inside_tree() or not VehicleBuilder.TYPES.has(c.type_name):
		return {}
	var id := NetIds.ensure_id(c)
	if id == 0:
		return {}
	var xf := c.node.global_transform
	var v := {}
	var model := _net_model_of(c)
	if model >= 0:
		v["model"] = model
	return {"id": id, "k": "car", "type": c.type_name, "name": String(c.node.name), "flyer": c.flyer, "p": xf.origin,
		"y": xf.basis.get_euler().y, "parked": c.parked, "v": v}


## Modellnummer der Karosserie aus VehicleBuilder.TYPES[Typ].models; -1 = nicht erkannt (Ersatzkasten). model_shape liefert den
## Vorrat des Modells (schon geladen, sonst einmal laden) – es wird nichts gewürfelt.
func _net_model_of(c: Car) -> int:
	var body := c.node.get_node_or_null("Body") as MeshInstance3D
	if body == null or body.mesh == null:
		return -1
	var models: Array = (VehicleBuilder.TYPES[c.type_name] as Dictionary).get("models", [])
	for m in models:
		if VehicleBuilder.model_shape(int(m)).get("mesh") == body.mesh:
			return int(m)
	return -1


## MITSPIELER (CLIENT-WELT bei GO, VERTRAG mp2 4.1 Schritt 3): Der Verkehr wird Puppe. traffic._process läuft nicht mehr; jeder
## Wagen bleibt stehen, wie er ist, bis ihn ein Schnappschuss setzt (wer fährt und 1,5 s keinen bekommt, verschwindet –
## puppet_step). Laufende Manöver und Kreuzungssperren werden gelöst, awake ist leer bis zum ersten Schnappschuss.
## vehicle_control (Kamera folgt dem Puppenwagen) und car_occupants (keine gedachte Polizei-Besatzung) schalten mit.
func set_puppet_mode(on: bool) -> void:
	if puppet == on:
		return
	puppet = on
	set_process(not on)
	var now := Time.get_ticks_msec()
	_puppet_now_ms = now
	_puppet_scan_ms = now
	if on:
		for c: Car in _loopers.duplicate():
			_end_loop(c)
		for c: Car in cars:
			_release_lock(c)
			c.halt_time = 0.0
			c.turning_back = false
			c.gliding = false
			c.net_pose_ms = now   # Schonfrist ab GO: erst nach PUPPET_STALE_MS ohne Schnappschuss verschwindet er
			c.net_flags = -1
			c.net_ghost_ms = 0
			c.net_awake = false
			c.hv_speed = c.speed
		_junction_owner.clear()
		_moving.clear()
		_car_grid.clear()
		_grid.clear()
		awake = []
	var host := get_parent()
	if host != null:
		for key: String in ["vehicle_control", "car_occupants"]:
			var node: Variant = host.get(key)
			if node is Object and is_instance_valid(node) and (node as Object).has_method("set_puppet_mode"):
				(node as Object).call("set_puppet_mode", on)


## MITSPIELER, je Bild je dargestelltem Wagen: Lage (Wagenmitte unten, wie node.global_position beim Host), Euler-Winkel (YXZ wie
## _place), Tempo (Betrag), Schwebeanteil 0..1, Zustandsbits. Transformation nur bei Änderung; Bits wirken beim Wechsel
## (Parken-Optik, Blaulicht, Warnblinker aus, EMP); sichtbar nach NET_CF_HIDDEN. Ein Flugwagen trägt seinen Flugzustand weiter
## (sky_cars.puppet_track: Landen/Starten, Höhe für die Zielanzeige).
func puppet_pose(car, pos: Vector3, euler: Vector3, speed: float, lift: float, flags: int) -> void:
	if car == null or not (car is Car):
		return
	var c: Car = car
	if c.net_gone or not is_instance_valid(c.node):
		return
	c.net_pose_ms = _puppet_now_ms
	c.net_ghost_ms = 0
	var moved := pos != c.net_pos or euler != c.net_euler
	if moved:
		c.net_pos = pos
		c.net_euler = euler
		c.node.global_transform = Transform3D(Basis.from_euler(euler), pos)
		c.yaw = euler.y
		c.heading = Vector3(-sin(euler.y), 0.0, -cos(euler.y))
	c.speed = speed
	c.lift = clampf(lift, 0.0, 1.0)
	var changed := flags != c.net_flags
	if changed:
		_puppet_flags(c, flags)
	if c.flyer and sky != null and (moved or changed):
		sky.puppet_track(c, (flags & NET_CF_AIRBORNE) != 0)
	var hidden := (flags & NET_CF_HIDDEN) != 0
	if c.node.visible == hidden:
		c.node.visible = not hidden
		if hidden:
			_hazard_off(c)
	c.asleep = hidden
	if hidden:
		if c.net_awake:
			awake.erase(c)
			c.net_awake = false
	elif not c.net_awake:
		awake.append(c)
		c.net_awake = true


## Zustandsbits beim Wechsel anwenden (puppet_pose).
func _puppet_flags(c: Car, flags: int) -> void:
	var first := c.net_flags < 0
	c.net_flags = flags
	var parked := (flags & NET_CF_PARKED) != 0
	if first or parked != c.parked:
		_puppet_parked(c, parked)
	c.duty = 1.0 if (flags & NET_CF_DUTY) != 0 else 0.0   # _update_lightbar in puppet_step zählt mit delta 0 nicht herunter
	if (flags & NET_CF_HAZARD) == 0:
		_hazard_off(c)
	c.disabled_time = 1.0 if (flags & NET_CF_DISABLED) != 0 else 0.0


## Optik von set_parked OHNE dessen Verkehrslogik (keine Route, kein _unpark, kein awake): Schwebefelder, Unterbodenlicht,
## Scheinwerfer und Rücklicht aus bzw. an, Blaulicht beim Abstellen aus.
func _puppet_parked(c: Car, value: bool) -> void:
	c.parked = value
	for part in c.hover_parts:
		if is_instance_valid(part):
			(part as Node3D).visible = not value
	if c.headlight != null and is_instance_valid(c.headlight):
		c.headlight.visible = not value
	if c.tail_light != null and is_instance_valid(c.tail_light):
		c.tail_light.visible = not value
	if value:
		for lamp in c.lightbar:
			if is_instance_valid(lamp):
				(lamp as Node3D).visible = false
		if c.beacon != null and is_instance_valid(c.beacon):
			c.beacon.visible = false
		c.bar_state = 0
	elif c.underglow != null and is_instance_valid(c.underglow):
		c.underglow.light_energy = 0.0   # kommt mit lift hoch (_puppet_glow), sonst blitzte es ein Bild lang auf
		c.glow = 0.0


## MITSPIELER, je Bild EINMAL nach allen puppet_pose: Licht der dargestellten Wagen, alle 0,5 s veraltete Wagen und Geister,
## dann die Kästen (_sync_bodies – Maus und Figuren sehen die Wagen richtig).
func puppet_step(delta: float) -> void:
	if not puppet:
		return
	var now := Time.get_ticks_msec()
	_puppet_now_ms = now
	var t := now / 1000.0
	for i in range(awake.size() - 1, -1, -1):
		var c: Car = awake[i]
		if c.net_gone or not is_instance_valid(c.node):
			c.net_awake = false
			awake.remove_at(i)
			continue
		if c.lightbar.size() == 2:
			_update_lightbar(c, 0.0, t)
		if c.net_flags > 0 and (c.net_flags & NET_CF_HAZARD) != 0:
			var want := fmod(t * HAZARD_HZ + c.phase / TAU, 1.0) < 0.5
			if want != c.hazard_on:
				_set_hazard(c, want)
		if not c.parked:
			_puppet_glow(c, t)
			_puppet_brake(c, delta)
		c.hv_speed = c.speed
	if now - _puppet_scan_ms >= PUPPET_SCAN_MS:
		_puppet_scan_ms = now
		_puppet_scan(now)
	_sync_bodies()


## Unterbodenlicht als Luftkissen wie _hover_glow, nur aus dem dargestellten Tempo und lift (die Federn rechnet der Host – ihre
## Wirkung steckt schon in der Lage): atmet, heller bei Fahrt, stottert unter EMP. Geschrieben nur bei sichtbarer Änderung.
func _puppet_glow(c: Car, t: float) -> void:
	if c.underglow == null or not is_instance_valid(c.underglow):
		return
	var e := c.glow_base * c.lift * (1.0 + GLOW_BREATH * sin(3.3 * t + 1.7 * c.phase)) \
		* (1.0 + GLOW_SPEED * minf(c.speed / RIDE_SPEED, 1.0))
	if c.disabled_time > 0.0 and fposmod(9.7 * t + c.phase, 1.0) < 0.45:
		e *= GLOW_EMP
	if absf(e - c.glow) > GLOW_STEP:
		c.glow = e
		c.underglow.light_energy = e


## Bremslicht wie in _drive: heller, solange gebremst wird oder der Wagen steht (Bremsen = Tempoverlust über PUPPET_BRAKE_DECEL).
func _puppet_brake(c: Car, delta: float) -> void:
	if c.tail_light == null or not is_instance_valid(c.tail_light):
		return
	var braking := c.speed < 0.5 or c.hv_speed - c.speed > PUPPET_BRAKE_DECEL * delta
	var target := VehicleBuilder.BRAKE_LIGHT_ENERGY if braking else VehicleBuilder.TAIL_LIGHT_ENERGY
	var now_e := c.tail_light.light_energy
	var gap := absf(target - now_e)
	if gap > 0.02:
		c.tail_light.light_energy = move_toward(now_e, target, maxf(0.02, gap * minf(1.0, 12.0 * delta)))


## 2 Hz: Ein fahrender Wagen ohne puppet_pose seit PUPPET_STALE_MS hat den Interessenbereich verlassen -> unsichtbar (wie
## ruhend). Abgestellte bleiben stehen (der Host schickt sie im Ruhe-Takt nur mit 2 Hz – sonst ploppten sie am Rand) – AUSSER sie
## stehen veraltet nah am eigenen Ausschnitt: Dort hätte der Host sie geschickt, also ist er beim Host weggefahren (Geist).
func _puppet_scan(now: int) -> void:
	for c: Car in cars:
		if c.net_gone or not is_instance_valid(c.node) or not c.node.visible:
			continue
		if now - c.net_pose_ms <= PUPPET_STALE_MS:
			continue
		if not c.parked:
			_puppet_hide(c)
		elif _local_view_distance(c.node.global_position) <= PUPPET_GHOST_MARGIN:
			if c.net_ghost_ms == 0:
				c.net_ghost_ms = now
			elif now - c.net_ghost_ms >= PUPPET_GHOST_MS:
				_puppet_hide(c)
		else:
			c.net_ghost_ms = 0
	for aid: int in _puppet_seat.keys():
		if instance_from_id(aid) == null:
			_puppet_seat.erase(aid)


func _puppet_hide(c: Car) -> void:
	c.node.visible = false
	c.asleep = true   # wie ruhend: kein Kasten (_wants_body), ein neues puppet_pose weckt ihn
	c.net_ghost_ms = 0
	_hazard_off(c)
	if c.net_awake:
		awake.erase(c)
		c.net_awake = false


## Abstand zum EIGENEN Bildausschnitt (Views.local_edges, dieselbe Formel wie View.distance); INF ohne Ausschnitt.
static func _local_view_distance(pos: Vector3) -> float:
	var e := Views.local_edges
	if e.size() < 12:
		return INF
	return maxf(maxf(e[0] * pos.x + e[1] * pos.z - e[2], e[3] * pos.x + e[4] * pos.z - e[5]),
		maxf(e[6] * pos.x + e[7] * pos.z - e[8], e[9] * pos.x + e[10] * pos.z - e[11]))


## MITSPIELER: Wagen aus SPAWN (net_spawn_params des Hosts) als Puppe bauen und mit der Host-ID registrieren. Gleiche ID schon
## als Wagen da: dieser wird zurückgegeben (nur die Pose übernehmen). null bei unbekanntem Typ oder ohne Bauer.
func spawn_puppet_car(d: Dictionary) -> Object:
	if String(d.get("k", "")) != "car":
		return null
	var id := int(d.get("id", 0))
	var type_name := String(d.get("type", ""))
	if id == 0 or not VehicleBuilder.TYPES.has(type_name):
		return null
	var have: Variant = NetIds.find(id)
	if have is Car and not (have as Car).net_gone and cars.has(have):
		return have
	if have != null:
		print("[NET] clash car %d" % id)   # ein anderes lebendes Objekt trägt die ID: die Puppe gewinnt das Register
	var spec: Dictionary = VehicleBuilder.TYPES[type_name]
	var v: Variant = d.get("v", {})
	var model := int((v as Dictionary).get("model", -1)) if v is Dictionary else -1
	var visual := _puppet_visual(type_name, model)
	if visual.is_empty():
		return null
	var parked := bool(d.get("parked", false))
	var pos: Vector3 = d.get("p", Vector3.ZERO)
	var yaw := float(d.get("y", 0.0))
	var car := Car.new()
	car.node = visual["node"]
	car.type_name = type_name
	var want_name := String(d.get("name", ""))
	if want_name != "":
		car.node.name = want_name   # Saat der gedachten Mitfahrer (car_occupants) = Knotenname, wie beim Host
	car.half_length = float(spec.get("length", 4.4)) / 2.0
	car.half_width = float(spec.get("width", 2.0)) / 2.0
	car.lightbar.assign(visual.get("lightbar", []))
	car.beacon = visual.get("beacon")
	car.beacon_colors = visual.get("beacon_colors", [])
	car.tail_light = visual.get("tail_light")
	car.hover_parts.assign(visual.get("hover", []))
	car.headlight = visual.get("headlight")
	car.lamps = visual.get("lamps", [])
	car.flyer = bool(d.get("flyer", false)) or bool(spec.get("flyer", false))
	car.max_speed = Config.SKY_CRUISE_SPEED if car.flyer else 8.5
	car.phase = fposmod(float(id & 0xFFFF) * 2.39996, TAU)   # Streuung ohne Würfel
	_hover_setup(car, spec)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var flat := Vector3(pos.x, 0.0, pos.z)
	car.heading = fwd
	car.direction = fwd
	car.leg_dir = fwd
	car.points = PackedVector3Array([flat, flat + fwd * 0.1])
	car.index = 1
	car.cell = cell_near(flat)
	car.yaw = yaw
	car.ground_y = pos.y
	car.lift = 0.0 if parked else 1.0
	add_child(car.node)
	car.node.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	car.net_pos = pos
	car.net_euler = Vector3(0.0, yaw, 0.0)
	cars.append(car)
	if car.flyer:
		_flyers.append(car)
	_puppet_parked(car, parked)
	car.net_flags = NET_CF_PARKED if parked else 0
	car.net_pose_ms = _puppet_now_ms if _puppet_now_ms > 0 else Time.get_ticks_msec()
	car.node.visible = true
	awake.append(car)
	car.net_awake = true
	if car.flyer and sky != null:
		sky.puppet_adopt(car)
	NetIds.assign(car, id)
	return car


## Wagen eines Typs mit GENAU diesem Modell bauen (Modellwahl des Hosts): VehicleBuilder.build zieht das Modell mit EINEM Wurf
## (BuildContext.pick: randi() % Anzahl). Eigener Bauer mit eigenem Zufall – die Saat wird gesucht, deren erster Wurf das Modell
## trifft. Weder _rng noch der Stadtzufall werden berührt. {} ohne Bauer (setup lief nicht).
func _puppet_visual(type_name: String, model: int) -> Dictionary:
	if _builder == null or _builder._ctx == null:
		return {}
	if _puppet_builder == null:
		_puppet_rng = RandomNumberGenerator.new()
		_puppet_builder = VehicleBuilder.new(BuildContext.new(_puppet_rng, _builder._ctx.materials, _builder._ctx.lights))
	var models: Array = (VehicleBuilder.TYPES[type_name] as Dictionary).get("models", [])
	var n := maxi(models.size(), 1)
	var want := maxi(models.find(model), 0)
	var s := 1
	while s < 4096:
		_puppet_rng.seed = s
		if _puppet_rng.randi() % n == want:
			break
		s += 1
	_puppet_rng.seed = s
	return _puppet_builder.build(type_name)


## MITSPIELER (DESPAWN, MANIFEST): Wagen aus dem Verkehr nehmen. wreck: der Knoten bleibt als Wrack stehen (Licht, Schwebefelder,
## Blaulicht aus, Wrackmaße für Kasten und Spurleser; kein Feuer – Stufe 3), sonst sofort aus dem Baum (der Name wird frei).
## Die Netz-ID wird freigegeben, wenn sie noch diesem Wagen gehört.
func remove_puppet_car(car, wreck: bool) -> void:
	if car == null or not (car is Car):
		return
	var c: Car = car
	if c.net_gone:
		return
	c.net_gone = true
	if c.looping:
		_end_loop(c)
	_release_lock(c)
	_hazard_off(c)
	_drop_body(c)
	cars.erase(c)
	awake.erase(c)
	c.net_awake = false
	_flyers.erase(c)
	for a in c.occupants:
		if is_instance_valid(a) and _puppet_seat.get((a as Object).get_instance_id()) == c:
			_puppet_seat.erase((a as Object).get_instance_id())
	c.occupants = []
	c.driver = null
	if c.flyer and sky != null:
		sky.puppet_forget(c)
	if c.net_id != 0 and NetIds.find(c.net_id) == c:
		NetIds.release(c.net_id)
	if not is_instance_valid(c.node):
		return
	if not wreck:
		if c.node.get_parent() == self:
			remove_child(c.node)
		c.node.queue_free()
		return
	_puppet_parked(c, true)
	if c.underglow != null and is_instance_valid(c.underglow):
		c.underglow.visible = false
	c.node.set_meta(WRECK_HALF_META, Vector2(c.half_width, c.half_length))
	if c.net_id != 0:
		c.node.set_meta(&"net_id", c.net_id)
	c.node.visible = true
	var occ := _occupants_node()
	if occ != null and occ.get_script() is Script:
		(occ.get_script() as Script).call("strip", c.node)   # Büsten weg, nie wieder welche (car_occupants.strip, statisch)
	add_wreck(c.node)


## MITSPIELER bei GO (VERTRAG mp2 4.1 Schritt 1): eigene Wagen mit Spiel-ID oder ohne ID entfernen – der Host schickt seine im
## Spiel entstandenen als SPAWN. Aufbau-IDs bleiben (gleich auf beiden Rechnern). Liefert die Anzahl.
func puppet_purge_runtime() -> int:
	var n := 0
	for c: Car in cars.duplicate():
		if c.net_id == 0 or (c.net_id & NetIds.RUNTIME_BASE) != 0:
			remove_puppet_car(c, false)
			n += 1
	return n


## MITSPIELER: Agenten in diesem Wagen (aus AGENT-STATE "veh", je Wagen gruppiert). occupants/driver wie bei vehicle_control:
## car_occupants zeigt sie als Büsten, vehicle_control lässt die Kamera folgen. Ein Agent, der eben noch in einem ANDEREN Wagen
## saß, verlässt diesen dabei; [] leert den Wagen.
func puppet_occupants(car, agents: Array) -> void:
	if car == null or not (car is Car):
		return
	var c: Car = car
	var list: Array = []
	for a in agents:
		if a is Node and is_instance_valid(a) and not list.has(a):
			list.append(a)
	var touched: Array = [c]
	for a in list:
		var aid: int = (a as Object).get_instance_id()
		var prev: Variant = _puppet_seat.get(aid)
		if prev is Car and prev != c:
			var p: Car = prev
			p.occupants.erase(a)
			if p.driver == a:
				p.driver = p.occupants[0] if not p.occupants.is_empty() else null
			touched.append(p)
		_puppet_seat[aid] = c
	for a in c.occupants:
		if is_instance_valid(a) and not list.has(a) and _puppet_seat.get((a as Object).get_instance_id()) == c:
			_puppet_seat.erase((a as Object).get_instance_id())
	c.occupants = list
	c.driver = list[0] if not list.is_empty() else null
	var occ := _occupants_node()
	if occ != null:
		for v in touched:
			occ.call("refresh", v)


## Wagen, in dem dieser Agent laut puppet_occupants sitzt (vehicle_control: Kamera folgt), sonst null.
func puppet_car_of(agent) -> Object:
	if agent == null or not is_instance_valid(agent):
		return null
	var c: Variant = _puppet_seat.get((agent as Object).get_instance_id())
	if c is Car and not (c as Car).net_gone:
		return c
	return null


## car_occupants (Knoten neben Traffic, main.car_occupants) oder null.
func _occupants_node() -> Object:
	var host := get_parent()
	if host == null:
		return null
	var occ: Variant = host.get("car_occupants")
	if occ is Object and is_instance_valid(occ) and (occ as Object).has_method("refresh"):
		return occ
	return null
