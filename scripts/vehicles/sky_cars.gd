extends Node3D
## sky_cars.gd – Flugleitstand der Flugwagen: Landebuchten, Flugnetz, Start, Reiseflug, Schweben, Landung, Absturz.
##
## ABLAUF (Stellschrauben im Config-Block „Flugwagen“):
##   STEHT      Flugwagen parken auf Landebuchten. Sie sind ganz normale Traffic.Car (flyer = true, Knoten unter
##              „Traffic“): Einsteigen, Picken, HUD, Treffer und Zerstörung laufen über traffic.gd und
##              vehicle_control.gd wie bei jedem Auto. Geparkt schreibt hier NICHTS – traffic ruft step() erst,
##              wenn der Wagen in der Luft ist (is_airborne).
##   STARTET    fly_to(car, ziel) aus dem Stand (LIFTOFF): senkrecht nach oben. Von einer Bucht oder Fläche bis auf
##              die Überflughöhe, erst dann waagerecht; von einer Straßenlandung aus ab SKY_LIFTOFF_CLEAR (10 m,
##              über Laternen und Skywalk) schon langsam die Straße entlang, weiter steigend.
##   FLIEGT     Reiseflug (CRUISE) über das STRASSENNETZ auf SKY_CRUISE_ALTITUDE, höchstens SKY_CORRIDOR neben der
##              Straßenmitte. Gelenkt wird wie beim Shuttle (dropship.gd): Fahrt nach der Bremsregel
##              v = sqrt(2·SKY_BRAKE_RULE·d) auf Ecken (SKY_CORNER_SPEED) und Haltepunkte hin, Kurs mit begrenzter
##              Drehrate auf einen Zielpunkt ein Stück voraus auf der Route. Wenden = anhalten, auf der Stelle
##              drehen (Schwebedrehung), weiter.
##   SCHWEBT    Über dem Ziel – dem Punkt des Flugnetzes, der dem Klick am nächsten liegt – bleibt er in der Luft
##              (HOVER), bis zum nächsten fly_to oder bis jemand aussteigen will.
##   LANDET     NUR über land_then_exit (die Insassen wollen raus) und autoland (alle Insassen tot): Anflug
##              (APPROACH) und senkrechter Sinkflug mit Abfangen (DESCEND, Muster dropship._descend). Gesucht wird
##              um das KLICKZIEL des Flugs (solange der Wagen höchstens SKY_LAND_SEARCH davon entfernt ist, sonst um
##              die eigene Lage), sortiert nach dem Abstand dazu, in dieser Reihenfolge: das begehbare DACH des
##              angeklickten Hauses (Deckmitte, dann Versätze entlang der längeren Deckachse), freie Bucht, freie
##              8x8-Fläche auf einem offenen Block (Platz, Grün, Wasser, Parkplatz), mitten auf einer Geraden der
##              Straße (car.lane_block). Jede Stelle muss die FREI-PRÜFUNG bestehen (siehe unten), vor der Wahl und
##              noch einmal in SKY_LAND_HOLD-Höhe. Steht unter ihm eine Figur oder fährt ein Wagen, hält er auf
##              SKY_LAND_HOLD; bleibt es HOLD_REPICK lang belegt, nimmt er den nächsten Kandidaten. Unten:
##              set_parked(true), Signal landed – vehicle_control lässt aussteigen (auf dem Dach: roof_of).
##   STÜRZT AB  Zerstört in der Luft (traffic.destroy_car -> crash): fällt mit Schwerkraft, trudelt, sprüht Funken,
##              raucht, treibt zur nächsten Straßenmitte und schlägt auf dem Boden auf (Strahl nach unten) ->
##              traffic.destroy_car(car, true): Explosion, Wrack, Insassen werden ausgeworfen. Ersatz kommt nach
##              SKY_RESPAWN auf eine freie Bucht außer Sicht (on_flyer_destroyed). Das Wrack bleibt liegen, wo er
##              aufschlägt bzw. zerstört wird – auf dem Dach auf dem Deck (Meta "wreck_floor", _touch_down und
##              _crash_step) –, und wer auf einem begehbaren Dach aufschlägt, dessen Insassen liegen dort (roof_of).
##   EINSTURZ   Stürzt das Haus unter einem auf dem Dach stehenden Wagen ein, steigen die Insassen vorher aus und
##              stehen vor der Tür wie jeder auf dem Deck (roof_lost); der leere Wagen fällt (_on_building_removed).
##   EMP        car.disabled_time > 0: Notschwebe – steuerlos auf der Stelle, Ringe auf Bereitschaft.
##
## WARUM SO:
##   FLUGHÖHE 10 m (Wagenmitte, war 25 m – dem Spieler zu hoch): in den Straßenschluchten, knapp über dem Skywalk
##     (8,4) und den Flugstreifen (<= 6,85), unter dem Deko-Flugverkehr (12-16 m). Durch die Himmelswerbung
##     (Projektion ohne Kollision, 7,8-17,7 m) fliegt er hindurch. Seitlich ist Platz: Fahnenschilder enden 5 m
##     vor der Straßenmitte, der breiteste Wagen reicht mit SKY_CORRIDOR bis 3,6 m.
##   GELÄNDE (terrain.gd): Die Flughöhe zählt über der Fahrbahn. Je Netzkante wird EINMAL ihr höchster Punkt bestimmt
##     (_key_floor), jede Kreuzung liegt über dem höheren Sockel ihrer beiden Kanten – im Flug kostet das nichts.
##     Überflüge (_hop_altitude), Säulen und Bodenstrahlen rechnen ebenso vom Gelände aus. Ohne Gelände alles wie früher.
##   NUR STRASSENNETZ: Über den Straßen liegen keine Gebäude-Grundflächen. Wer nie über einen Block fliegt, braucht
##     keine Kollision mit Hochhäusern, und Innenraum-, Einbruchs- und Etagenlogik bleiben unberührt (die Insassen
##     stehen unsichtbar auf der Straße unter dem Wagen). Einzige Ausnahme ist der Weg zu einer Bucht, einer
##     Landefläche oder einem Dach: senkrecht hoch, ein kurzer Überflug zur Straße (per Kugel abgetastet, blockiert
##     -> 5 m höher, bis 40 m bzw. über hohe Türme hinaus), senkrecht hinunter. Das Netz wird EINMAL bei der
##     Einrichtung auf Flughöhe abgetastet (Muster police_drones._probe_grid); versperrte Kanten fallen weg, und
##     was später versperrt (Einsturz), merkt der Kugel-Cast voraus: Der Wagen bremst, schwebt und plant um diese
##     Kante herum.
##   LANDEN NUR BEIM AUSSTEIGEN: Über dem Ziel ist der Flugwagen Aussichtspunkt und Feuerplattform. Landen heißt
##     Spur blockieren und Deckung verlieren – das soll eine bewusste Entscheidung des Spielers sein.
##   DACHLANDUNG NUR AUF BEGEHBAREN DÄCHERN (entry.rooftop: rund 30 % der Hochhäuser, mit Aufzug aufs Dach). Auf
##     jedem anderen Dach kämen ausgestiegene Agenten weder weg noch hinunter. Und nur auf dem Dach des Hauses, das
##     angeklickt wurde (Klickziel höchstens ROOF_CLICK_MARGIN neben dem Grundriss; main.gd setzt es beim Klick auf
##     ein Haus auf den Treffer am Haus, f.click_house – ein Klick auf die Straße nimmt nie ein Dach, auch nicht
##     vom Gehweg direkt vor der Fassade): Sonst landete jeder Ausstieg auf irgendeinem Dach der Umgebung, und der
##     Trupp müsste erst wieder mit dem Aufzug hinunter. Anflug: am Anschlusspunkt im Netz auf max(Reiseflughöhe,
##     Deck + ROOF_APPROACH_ABOVE, Höchstes auf dem Deck + CROWN_CLEAR), waagerecht hinüber (Kugel-Cast), senkrecht
##     hinunter. Abflug senkrecht auf max(Reiseflughöhe, Deck + SKY_LIFTOFF_CLEAR), hinüber zum Netz, dort zurück
##     auf die Reiseflughöhe.
##   ZENTRALEN (Nutzer 2026-10-06: Flugwagen landen auf ALLEN HQ-Dächern, auch auf den Wahrzeichen): Häuser einer
##     Zentrale bekommen ein begehbares Dach (interiors.enable_roof); Wahrzeichen nennen ihren Landeplatz in der ROOF SPEC
##     (roof_landing_info liefert dann "skip" für die Deko-Abfrage und "rest" = Höhe der Landefläche, z. B. der
##     Hubschrauberplatz des Syndikatsturms). Wo die Spec keinen nennt (zu enge Terrassen), landet niemand.
##   DAS DACH WIRD VOR DER PRÜFUNG GEBAUT (interiors.roof_landing_info -> _ensure_floor, unsichtbar wie beim
##     Aufzug, der die Zieletage vor der Fahrt baut): Brüstung, Aufzugshaus und das Deckprogramm (Bänke,
##     Solarreihe, Klimablock, Kübel ...) entstehen sonst erst, wenn der erste Agent oben steht – und dann womöglich
##     genau unter dem gelandeten Wagen.
##   FREI-PRÜFUNG UNTER DEM WAGEN (jede Landung, Dach wie Boden): Grundfläche aus VehicleBuilder.TYPES plus
##     FOOT_MARGIN, von Boden bzw. Deck + FLAT_TOP bis zur Anflughöhe. Kollision (Strahlen der Säule, Kasten),
##     Figuren (Shape-Abfrage auf LAYER_AGENTS UND Positionen von Trupp, Passanten und Leichen – Liegende und
##     ruhende Passanten haben keine Kollision im Raum), Wagen, Flugwagen und Wracks, Straßenobjekte (props.trace)
##     und DEKO OHNE KOLLISION über RenderingServer.instances_cull_aabb (ohne Overlays wie Wegelinien und Laser, ohne
##     Lichtlachen und Lichtkegel, siehe _deco_in). Die letzte Abfrage wirkt NUR MIT FENSTER:
##     Headless liefert der Dummy-Renderer keine Instanzen und MultiMesh-Transforms als Einheitsmatrizen – dort
##     entfällt sie (samt den MultiMesh-Instanzen des Dach-Scans), und es bleiben die übrigen Prüfungen. Auf dem
##     Dach liest zusätzlich _roof_boxes den Szenenbaum von Haus und Deck (Muster Rooftop._scan), denn das Deck ist
##     beim Prüfen noch unsichtbar. Flaches bis ROOF_FLAT (Belag, Landekreis, Kabeltrasse) zählt dort nicht –
##     darauf stehen die Kufen (dest.rest_y). Hologramme und schwebende Leuchtringe, die erst HOLO_CLEAR über
##     Boden bzw. Deck beginnen (die Ringe über den Turmdächern), zählen nirgends: Der Wagen sinkt hindurch und
##     steht darunter (_solid_top) – als Kasten gezählt sperrten sie fast jeden Turm.
##
## LEISTUNG: Keine Schleife über alle Autos je Bild. step() läuft nur für FLIEGENDE Flugwagen (meist genau einer: der
## des Spielers); je fliegendem Wagen alle PROBE_TICK bis zu ROUTE_CASTS Kugel-Casts und ein Bodenstrahl. Stehende
## Wagen und Buchten werden nie angefasst – Ringe, Scheiben, Kegel, Unterboden- und Bremslicht wechseln nur bei einem
## Zustandswechsel. Die volle Frei-Prüfung läuft je Klick und im Sinkflug in Haltehöhe höchstens einmal je
## HOLD_RECHECK; alle PROBE_TICK nur ihre billigen Teile (Figurenkasten, wache Wagen, Leichen, Wracks).
## Die Buchten tragen KEIN Light3D: Leuchtmaterial, eine Lichtlache und Blinker über light_animator.
## Eigener Zufall (Config.SKY_SEED_OFFSET) und eigener VehicleBuilder: Aus ctx.rng wird nie gezogen, die Stadt bleibt
## dieselbe. Buchten und Wagen entstehen erst zur Laufzeit, wenn die Physik antwortet und die Säulenprüfung
## durch ist – am Stadtbau (RNG- und NavMesh-Invariante) ändert sich nichts.

const Config = preload("res://scripts/config.gd")
const MeshLod = preload("res://scripts/util/mesh_lod.gd")
const BuildContext = preload("res://scripts/util/build_context.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const HOLOGRAM_SHADER = preload("res://shaders/hologram.gdshader")   # wie MaterialLibrary.hologram (_solid_top)
const LIGHT_BEAM_SHADER = preload("res://shaders/light_beam.gdshader")   # Lichtkegel: Licht ohne Körper (_solid_top)
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps, Zusatzsichten (Ersatz nur ungesehen), Netz-IDs der Flugwagen
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")

enum State { LANDED, LIFTOFF, CRUISE, HOVER, APPROACH, DESCEND, CRASH }
enum Kind { POINT, PAD, AREA, ROAD, ROOF }   # Ziel: Schwebepunkt im Netz, Bucht, freie Fläche, Straße, Dach

## Aussehen der Flugteile (nur bei Wechsel umgeschaltet, siehe _apply_look)
const LOOK_PARKED := 0    # Ringe Bereitschaft, Scheiben und Kegel aus
const LOOK_HOVER := 1     # Ringe voll, Scheiben Schwebestufe, Kegel an (Starten, Schweben, Landen)
const LOOK_CRUISE := 2    # Ringe voll, Scheiben Reisestufe, Kegel aus
const LOOK_DOWN := 3      # Absturz: Ringe Bereitschaft, sonst alles aus
const LOOK_EMP := 4       # Notschwebe: Ringe Bereitschaft, Scheiben Reisestufe, Kegel aus

## --- Maße des Wagens (VehicleBuilder baut ihn mit der Unterkante bei y = 0) ---------------------------------
## Seit 2026-10-21 sind die SW-Wagen gleichmäßig größer (vehicle_builder.CAR_SCALE, Nutzer: „gleich überall skalieren“,
## Insassen in voller Menschengröße): Skycab × 1,22 = 3,98 × 6,57 × 1,63 m. Die festen Maße unten kommen darum aus
## VehicleBuilder.TYPES. SKY_K = Maßstab des größten Flugwagens gegen sein Original (5,38 m): ohne Config.CAR_SCALE 1,0, dann
## gilt alles wie vorher.
const SKY_W := maxf(float(VehicleBuilder.TYPES["skycar"]["width"]), float(VehicleBuilder.TYPES["skycab"]["width"]))
const SKY_L := maxf(float(VehicleBuilder.TYPES["skycar"]["length"]), float(VehicleBuilder.TYPES["skycab"]["length"]))
const SKY_K := SKY_L / 5.38
## Wagenmitte über dem Knotenursprung: die ganze Flugsteuerung rechnet mit der Mitte. Originalgröße wie bisher 0,55; skaliert
## die halbe Skycab-Höhe auf 5 cm (1,63 m → 0,8; scale_plan §2.9). Reiseflug 10 m: Unterkante 9,2 m, über dem Skywalk (8,4).
const BODY_MID := 0.55 if SKY_K < 1.01 else snappedf(float(VehicleBuilder.TYPES["skycab"]["height"]) * 0.5, 0.05)
const SKID_CLEAR := 0.10          # die Kufen reichen so weit unter den Rumpf: so hoch steht der Ursprung über dem Boden
## Halbe Breite und halbe Länge des größten Flugwagens plus Luft: im Original (Skycab 3,27 × 5,38 m) 1,95 × 3,1, mit dem
## Maßstab mitgewachsen (skaliert 2,37 × 3,78 m). Davon hängen NOSE_CLEAR, die Säulen- und Straßenprüfungen ab.
const FOOT_HALF := Vector2(1.95, 3.1) * SKY_K
## Kugel für die Sicherheitsprüfung voraus (Config.SKY_PROBE_RADIUS 2,6 für das Original), mit dem Wagen mitgewachsen
## (skaliert 3,16 m) – sonst streifte die breitere Karosserie Kanten, die die Kugel noch frei meldete.
const PROBE_RADIUS := Config.SKY_PROBE_RADIUS * SKY_K
## Die Sorten des losen Straßenmülls (props.gd, KINDS["loose"]): Ihre MultiMesh-Instanzen wandern mit den Körpern,
## _deco_in lässt sie aus – die Landeplatzprüfung sieht sie über Config.LAYER_LOOSE (_box_free).
const LOOSE_CLUTTER := ["crate", "bin", "bag"]

## --- Landebuchten ------------------------------------------------------------------------------------------
const PAD_LIFT := 0.045           # die Platte schwebt knapp über dem Belag: kein Z-Fighting mit dem Parkplatzasphalt
const PAD_PLATE := 0.04
const PAD_TOP := PAD_LIFT + PAD_PLATE   # Oberkante der Platte über dem Boden – darauf stehen die Kufen
const PARKING_ALONG := 13.0       # Buchten auf Parkplatz-Blöcken: entlang der Fahrgasse ...
const PARKING_ACROSS := 17.0      # ... und quer dazu, vom Blockmittelpunkt – außerhalb der Schrägbuchten (<= 8 m),
                                  # innerhalb von Bordstein (26,5 m) und Mastleuchten (Ecken, 25,3 m)
const PLAZA_RADIUS := 16.0        # Platz am Agenten-Start: zwischen Spiegelbecken (11,5 m) und Kiosken (ab 22 m)
const PLAZA_PADS := 2             # die beiden sind zu Beginn IMMER belegt (ein Skycab für den ganzen Trupp)
const PAD_FRAME_ENERGY := 2.2     # Rahmen: Dauerlicht
const PAD_CHEVRON_ENERGY := 1.8   # Laufpfeile: Grundlicht ...
const PAD_BLINK_ENERGY := 5.0     # ... und ihr Lauflicht (light_animator)
const PAD_CORNER_ENERGY := 8.0    # Eckkugeln: blinken, solange die Bucht frei ist – daran findet man freie Buchten
const PAD_POOL_RADIUS := 5.0
const PAD_POOL_ALPHA := 0.30
const PAD_VIEW_RANGE := 190.0     # weiter weg zeichnet niemand eine Bucht (Minikarte zeigt sie trotzdem)
const CHEVRON_Z: Array[float] = [2.2, 0.0, -2.2]         # Laufpfeile von hinten nach vorn (Vorwärts = -Z)
## Blinkversatz der Laufpfeile: light_animator blitzt, wenn (t + Versatz) mod 2,0 < 0,15. So leuchtet erst der
## hintere (t = 0), dann der mittlere (0,18), dann der vordere (0,36) – ein Lauflicht in Pfeilrichtung.
const CHEVRON_OFFSETS: Array[float] = [0.0, 1.82, 1.64]
const CORNER_BLINK_OFFSET := 1.0  # Eckkugeln eine halbe Periode nach dem Lauflicht

## --- Flugnetz und Steuerung -----------------------------------------------------------------------------------
const PROBE_LIFT := 1.2           # Abtasthöhe der Kanten: +-1,2 m um die Wagenmitte (halbe Höhe, Wippen, Kurvenlage)
const PROBE_TICK := 0.1           # so oft: Bodenstrahl, Kugel-Cast voraus, Landefläche frei?
const HOP_STEP := 5.0             # Überflug zu Bucht/Fläche blockiert -> so viel höher versuchen ...
const HOP_MAX := 40.0             # ... bis hierhin
const ARRIVE := 1.2               # so nah am Ziel (und fast stehend) ist er angekommen
const STOP_REACH := 1.5           # so nah an einem Haltepunkt beginnt das Warten auf die Höhe
const PIVOT_ANGLE := 1.2          # liegt der Kurs weiter als das neben der Nase: anhalten und auf der Stelle drehen
const VS_ACCEL := 5.0             # m/s² für die Steig- und Sinkrate im Flug
const LOOK_AHEAD := Vector2(4.0, 12.0)   # Zielpunkt voraus auf der Route: Tempo x 0,8, begrenzt auf 4..12 m
const NO_SPEED_LIMIT := 1.0e6
const NO_EDGE := Vector3i(-1, -1, -1)
const MAX_STEP := 0.025           # längster Integrationsschritt (s): ein Ruckler wird in Teilschritten gerechnet

## --- Landung ------------------------------------------------------------------------------------------------
const FLARE := 4.0                # Sinkrate = sqrt(2·FLARE·h) + FINAL_SINK; MUSS unter SINK_BRAKE liegen (dropship.gd)
const SINK_ACCEL := 6.0
const SINK_BRAKE := 6.5
const FINAL_SINK := 0.35          # so sanft setzt er auf
const SETTLE_RATE := 1.6          # Restversatz über dem Landepunkt/Haltepunkt wird so schnell herausgezogen (1/s)
const LANE_BLOCK_BELOW := 4.0     # Straßenlandung: ab dieser Höhe über der Spur ist er ein Hindernis (lane_block)
const UNDERGLOW_BELOW := 6.0      # Unterbodenlicht nur so nah über dem Boden (darüber erreicht es nichts)
const HOLD_WARN := 3.0            # so lange über dem belegten Landeplatz gewartet, dann eine Meldung ...
const HOLD_REPICK := 7.0          # ... und so lange, dann nimmt er den nächsten Kandidaten (_repick)
const HOLD_RECHECK := 1.0         # in Haltehöhe läuft die volle Frei-Prüfung höchstens so oft (s), solange belegt
const ROAD_JUNCTION_GAP := 9.0    # Straßenlandung: so weit bleibt der Wagen vom Rand der Kreuzung weg
## ... und von der Kreuzung, aus der der Verkehr SEINER Spur kommt, mindestens so weit (Mitte zu Mitte): Der erste
## Wagen dahinter hält LOOK_AHEAD_CARS 8,5 m vor ihm und muss dort noch wenden dürfen – traffic._try_turn_back
## verlangt half_street 3 + _stop_gap 4,5 + halbe Länge (Müllwagen 3,5) + 2 m Abstand zur Kreuzung. Näher dran
## stünde er für immer, und die Wagen hinter ihm verklemmten die Kreuzung.
const ROAD_BEHIND_MIN := 22.0
const ROAD_CURB_BEHIND := 15.0    # ... und so weit vor einem Wagen am Bordstein derselben Straßenseite: Der führe beim
                                  # Ausparken (schräg nach vorn, traffic.UNPARK_LEAD) genau auf ihn zu
const ROAD_STEP := 4.0            # Abstand der geprüften Stellen entlang einer Geraden
const AREA_STEP := 5.0            # Raster der geprüften Stellen auf einem offenen Block
const PAD_TRIES := 6              # so viele Kandidaten je Sorte werden höchstens durchgeprüft (Klick, nicht je Bild)
const AREA_TRIES := 30
const ROAD_TRIES := 30
## Kein Wagen und kein Wrack so nah an einer Landefläche (Mitte zu Mitte, mindestens). Lange Wagen brauchen mehr:
## FOOT_HALF.y + ihre halbe Länge + 0,5 (_clear_of_cars) – sonst setzte er neben einem Transporter in dessen Heck auf.
const CAR_GAP := 5.0
const LAND_ARCHETYPES := ["platz", "gruen", "wasser", "parkplatz"]   # block_builder.ARCHETYPES ohne Bebauung

## --- Frei-Prüfung unter dem Wagen (_spot_clear) ---------------------------------------------------------------
const FOOT_MARGIN := 0.5          # Rand um die Grundfläche aus VehicleBuilder.TYPES (Breite/Länge), je Seite
const FLAT_TOP := 0.12            # was nicht höher über Boden bzw. Deck reicht, ist flach (Markierung, Deckel, Lache)
const HOLO_CLEAR := 2.0           # Hologramme, die erst so hoch über Boden bzw. Deck beginnen, sperren nichts (_solid_top)
const SURFACE_EPS := 0.02         # Oberkante bis hierhin über dem Deck ist das Deck selbst (Dachplatte)
const FIGURE_RADIUS := 0.4        # Figurenpunkte zählen mit diesem Radius
const FIGURE_GATHER := 10.0       # Figurenpunkte werden so weit über die Suchreichweite hinaus gesammelt
## Halbe Breite/Länge eines Wracks: seine Meta WRECK_HALF_META (traffic.destroy_car bzw. destruction._on_car_wrecked,
## echte Maße); WRECK_HALF ist nur der Rückfall ohne Meta – so groß wie der größte Flugwagen (vorher fest 1,6 × 2,5).
const WRECK_HALF_META := "wreck_half"
const WRECK_HALF := Vector2(maxf(1.6, SKY_W * 0.5), maxf(2.5, SKY_L * 0.5))
const MM_GRID_CELL := 8.0         # Zellenraster der MultiMesh-Instanzen (im Raum des MultiMesh, _mm_grid) ...
const MM_GRID_MIN := 64           # ... erst ab so vielen Instanzen (das Straßen-Clutter hat je Feld 310–690)
const MM_GRID_KEEP := 64          # mehr Raster merkt sich der Leitstand nicht (freigegebene Knoten fallen so heraus)

## --- Dachlandung (nur begehbare Dächer, siehe Kopfkommentar) ---------------------------------------------------
const ROOF_CLICK_MARGIN := 4.0    # so weit neben dem Grundriss darf das Klickziel liegen, damit das Dach Kandidat ist
const ROOF_TRIES := 3             # so viele Dächer werden höchstens gebaut und geprüft (Klick, nicht je Bild)
const ROOF_STEP := 1.5            # Versatz der weiteren Stellen entlang der längeren Deckachse ...
const ROOF_OFFSETS := 3           # ... je Richtung höchstens so viele
const ROOF_APPROACH_ABOVE := 6.0  # Überflughöhe über dem Deck (Wagenunterkante), wenn das Deck höher liegt als die Reise
const CROWN_CLEAR := 0.5          # ... und mindestens so viel über dem Höchsten auf dem Deck (Antennen, Masten, Ringe)
## Auf dem Dach zählt bis hierhin über dem Deck alles als Markierung: Belag (0,04), Pad-Winkel, "H" und Kabeltrasse
## (0,1), und der Leuchtring des Landekreises – ein Torus, dessen Rohr bis 0,29 m reicht. Bänke (0,45), Kübel und
## alles Höhere sperren. Die Kufen stehen auf dem Höchsten davon (dest.rest_y), nicht darin.
const ROOF_FLAT := 0.3
const LIFT_KEEP := 1.2            # vor der Aufzugstür bleibt so viel frei: dort steigt man aus

## --- Sicherheit ----------------------------------------------------------------------------------------------
const BLOCK_WARN := 1.0           # so lange blockiert, dann die Meldung FLUGWEG BLOCKIERT
const BLOCK_REPLAN := 2.5         # ... und dann wird um die Kante herum neu geplant
const ROUTE_CASTS := 4            # Kugel-Casts je Prüfung entlang der Route (Lotfußpunkt, Wegpunkt, zwei weitere)
const NOSE_CLEAR := FOOT_HALF.y - PROBE_RADIUS + 0.5   # Zugabe zum Bremsweg: Nase vor der Kugel + Luft
const BLOCK_HOLD := 3.0           # blockiert: so viel weiter muss frei sein, bevor er wieder anfährt (Hysterese)

## --- Unruhe (wie bei der Flugstreife: Wippen, Schlingern, Böen) ---------------------------------------------
const BOB := 0.10
const GUST_INTERVAL := Vector2(1.6, 3.4)
const GUST_TIME := 1.0
const GUST_STRENGTH := 0.45
const WOBBLE_ROLL := 0.04
const WOBBLE_PITCH := 0.03
const WOBBLE_YAW := 0.02

## --- Absturz -------------------------------------------------------------------------------------------------
const GRAVITY := 16.0             # wie police_drones._crash
const SHOVE_FRICTION := 5.0       # m/s²: Bremsung eines weggestoßenen Flugwagens (12 m/s ergeben rund 14 m Rutschweg)
const SHOVE_REACH := 2.4          # so weit voraus (plus Schritt) prüft der Stoß auf Gebäude: halbe Wagenbreite plus Luft
const CRASH_DRIFT := 6.0          # m/s zur nächsten Straßenmitte
const SPARK_EVERY := 0.12

## --- Sonstiges -----------------------------------------------------------------------------------------------
const CAB_SHARE := 0.35           # Anteil Flugtaxis (4 Sitze) unter den übrigen Flugwagen
const INIT_MIN_FRAMES := 3        # eigene Bildzählung: frame_post_draw kommt in --headless nie
const INIT_MAX_FRAMES := 600      # antwortet die Physik bis dahin nicht, wird trotzdem eingerichtet (mit Warnung)
const RESPAWN_RETRY := 3.0
## Einzelklänge (der Dauerton kommt aus vehicle_sound.gd). Tief gestimmt vorhandene Klänge: das Aufladen einer
## Waffe als Anlaufen der Turbinen, das Auslaufen der Minigun als Abschalten, das Ablegen einer Waffe als Aufsetzen.
const START_SOUND := "res://audio/sfx/combat/weapon_charged.wav"
const SPOOL_DOWN_SOUND := "res://audio/sfx/combat/minigun_wind_down_1.wav"
const TOUCH_SOUND := "res://audio/sfx/weapon_drop.wav"

signal landed(car)                                 # Wagen steht (set_parked(true) ist erfolgt)
signal flight_message(text: String, warn: bool)    # Banner-Texte (vehicle_control leitet sie weiter)
## Das Haus unter einem auf dem Dach STEHENDEN Wagen stürzt ein (entry: BuildingInteriors.Entry, gerade abgemeldet).
## Kommt VOR dem Absturz: vehicle_control holt die Insassen heraus und setzt sie vor die Tür wie die Deckstehenden.
signal roof_lost(car, entry)


## Ein Flugziel. Für POINT und ROAD liegt point im Flugnetz, für PAD, AREA und ROOF ist point die Mitte der
## Standfläche, die über exit (Anschlusspunkt im Netz) und einen Überflug auf Höhe hop erreicht wird.
class Dest:
	var kind: int = Kind.POINT
	var point := Vector3.ZERO     # POINT/ROAD: Punkt im Netz bzw. auf der Spur; PAD/AREA/ROOF: Mitte der Standfläche
	var ground := 0.0             # Höhe des Bodens (beim Dach: des Decks) unter der Standfläche
	var rest_y := 0.0             # Höhe des Wagenknotens, wenn er dort steht
	var yaw := 0.0                # Ausrichtung beim Landen
	var edge := -1                # Kante des Flugnetzes (POINT/ROAD: die von point, PAD/AREA/ROOF: die von exit)
	var exit := Vector2.ZERO      # PAD/AREA/ROOF: Anschlusspunkt im Flugnetz (x/z)
	var hop := 0.0                # PAD/AREA/ROOF: Überflughöhe der Wagenmitte
	var pad := -1                 # PAD: Index in pads
	var top := 0.0                # Oberkante der geprüften Säule (Frei-Prüfung in Haltehöhe, _dest_clear)
	var roof = null               # ROOF: BuildingInteriors.Entry (untypisiert – die Klasse liegt in einem fremden Skript)
	var roof_level := -1          # ROOF: Nummer des Dachs in diesem Haus (floor_count)
	var roots: Array = []         # ROOF: Knoten, deren Teilbaum unter dem Wagen frei sein muss (roof_landing_info)
	var boxes: Array[AABB] = []   # ROOF: deren Kästen über dem Deck (_roof_boxes, einmal beim Wählen – _dest_clear nimmt sie)


## Eine geplante Route: Wegpunkte (x/z plus SOLLHÖHE der Wagenmitte in y). stops: dort wird angehalten und die
## Höhe mins abgewartet (senkrechter Start, Beginn eines Überflugs, Wende). edges[i] ist die Netzkante der
## Strecke (i-1 -> i) oder NO_EDGE. vmax[i] ist das Tempo, mit dem Punkt i höchstens passiert wird.
class Route:
	var points: Array[Vector3] = []
	var stops: Array[bool] = []
	var mins: Array[float] = []
	var edges: Array[Vector3i] = []
	var vmax: Array[float] = []

	func add(point: Vector3, stop: bool, min_alt: float, edge: Vector3i) -> void:
		points.append(point)
		stops.append(stop)
		mins.append(min_alt)
		edges.append(edge)


## Flugzustand eines Wagens (car.sky). traffic.gd fasst ihn nie an. Position und Höhe stehen in EIGENEN Feldern;
## yaw/pitch/roll sind gedämpfte eigene Felder, die nur auf den Knoten GESCHRIEBEN werden – die Rotation des
## Knotens zurückzulesen ließe ihn taumeln (police_drones.gd hat dieselbe Regel).
class FlightState:
	var rings: Array[MeshInstance3D] = []
	var discs: Array[MeshInstance3D] = []
	var cones: Array[MeshInstance3D] = []
	var disc_hover: Material
	var disc_cruise: Material
	var ring_standby: Material
	var ring_active: Material
	var underglow: Node3D
	var state: int = State.LANDED
	var dest: Dest                    # laufendes Ziel (Schwebepunkt oder Landeplatz)
	var route: Route
	var seg := 0                      # die Route läuft gerade von points[seg] nach points[seg + 1]
	var waiting := false              # steht an points[seg] und wartet auf die Höhe mins[seg]
	var hover_point := Vector3.ZERO   # Schwebepunkt (x/z, y = Höhe der Wagenmitte)
	var pos := Vector2.ZERO           # wahre Lage (x/z) ohne Böen-Zuschlag
	var alt := 0.0                    # wahre Höhe der Wagenmitte ohne Wippen
	var ground := 0.0                 # Boden darunter (Bodenstrahl alle PROBE_TICK)
	var heading := Vector3.FORWARD
	var speed := 0.0                  # waagerechte Fahrt
	var accel := 0.0                  # letzte waagerechte Beschleunigung (Nicken, Bremslicht)
	var turn := 0.0                   # letzte Drehrate (Kurvenlage)
	var vs := 0.0                     # Steigrate im Flug (+ = hoch)
	var sink := 0.0                   # Sinkrate im Landeanflug (+ = runter)
	var yaw := 0.0
	var pitch := 0.0
	var roll := 0.0
	var calm := 1.0                   # 0..1 gedämpft: Anteil der Schwebe-Unruhe (im Reiseflug weniger)
	var phase := 0.0
	var gust := 0.0                   # Sekunden bis zur nächsten Bö
	var gust_time := 0.0
	var gust_amount := 0.0
	var gust_dir := Vector3.ZERO
	var probe := 0.0
	var blocked := false              # Kugel-Cast voraus trifft etwas
	var block_seg := -1               # ... auf dem Stück, das zu diesem Wegpunkt führt (_route_blocked)
	var blocked_time := 0.0
	var warned_block := false
	var busy := false                 # unter dem Landeplatz steht jemand bzw. fährt ein Wagen
	var hold_time := 0.0
	var warned_hold := false
	var click_target := Vector3.INF   # Klickziel des letzten Flugs – um diesen Punkt sucht die Landung (_search_center)
	var click_house := false          # ... und es war ein Treffer an einem Haus (aim): nur dann kommt ein Dach in Frage
	var rejected: Array[Vector3] = [] # Landeplätze, über denen er zu lange warten musste (_repick): nicht noch einmal
	var for_exit := true              # die laufende Landung kommt von land_then_exit (sonst autoland)
	var low_checked := false          # die volle Frei-Prüfung lief in Haltehöhe schon einmal (_probe_landing)
	var spot_blocked := false         # ... und fand die Stelle belegt
	var recheck := 0.0                # Restzeit bis zur nächsten vollen Prüfung, solange belegt
	var roof = null                   # gelandet auf diesem begehbaren Dach (BuildingInteriors.Entry), sonst null
	var roof_level := -1
	var roof_deck := 0.0              # Fußboden dieses Dachs (Welt)
	var emp := false
	var look := -1                    # zuletzt angewandtes Aussehen (LOOK_*)
	var under := -1                   # Unterbodenlicht: -1 unbekannt, 0 aus, 1 an
	var braking := -1                 # Bremslicht: -1 unbekannt, 0 aus, 1 an
	var fall := 0.0
	var spark := 0.0
	var crash_target := Vector2.ZERO
	var shove_vel := Vector3.ZERO     # Stoß der Repulsor Rifle (shove): Weltrichtung, waagerecht, m/s; bremst mit SHOVE_FRICTION ab
	var shove_time := 0.0             # Restzeit des Stoßes; 0 = nicht weggestoßen
	var roof_fell := false            # der Absturz kommt vom Einsturz des eigenen Dachs (_on_building_removed)
	var impacted := false             # aufgeschlagen oder zerstört: nichts mehr anfassen, der Knoten ist ein Wrack
	var smoke: Node3D


## Landebuchten für die Minikarte: {"pos": Vector3 (Boden in der Mitte), "yaw": float, "car": Car oder null}
var pads: Array = []
## Alle Flugwagen (Traffic.Car) – für die Minikarte
var flyers: Array = []
## building_interiors.gd (main.gd reicht es nach, darf fehlen): begehbare Dächer als Landeplätze (roofs_near,
## roof_landing_info). Beim Setzen wird building_removed verbunden – ein Wagen auf einem einstürzenden Dach fällt.
var interiors = null:
	set(value):
		if interiors == value:
			return
		interiors = value
		if interiors != null and interiors.has_signal("building_removed") \
				and not interiors.is_connected("building_removed", _on_building_removed):
			interiors.connect("building_removed", _on_building_removed)
## crowd_spawner.gd (main.gd reicht es nach, darf fehlen): Passanten und Leichen für die Frei-Prüfung.
var crowd = null

var _ctx: BuildContext
var _traffic
var _navigation
var _squad
var _camera_rig
var _sfx
var _rng := RandomNumberGenerator.new()
var _builder: VehicleBuilder          # eigener Bauer mit EIGENEM Zufall (siehe setup)
var _initialized := false
var _frames := 0
var _time := 0.0
var _plaza_pads := 0                  # die ersten Einträge in pads liegen auf dem Platz am Agenten-Start
var _pad_info: Array = []             # je Bucht: {"corners": Node3D, "exit": Vector2, "edge": int, "hop": float}
var _claims := {}                     # Bucht-Index -> Car, der sie gerade anfliegt
var _respawns: Array[float] = []
var _archetypes: Dictionary = {}      # Vector2i (Block) -> Archetyp (Meta "block_archetypes" des Stadtbaus)
var _probe_shape: SphereShape3D       # Kugel für Sicherheits-Cast und Überflug
var _box_shape: BoxShape3D            # Kasten für Flächenabfragen (wird je Abfrage auf Maß gesetzt)
var _fall_sound: AudioStream
var _headless := false                # kein Renderer: keine Deko-Abfrage, keine MultiMesh-Instanzen (siehe Kopf)
var _mm_grids := {}                   # Instanz-ID eines MultiMeshInstance3D -> {"count", "cells"} (_mm_grid)

## Flugnetz: Knoten = Kreuzungen (traffic-Zellen), Kanten = Straßenabschnitte, die auf Flughöhe frei sind
var _edge_a: Array[Vector2i] = []
var _edge_b: Array[Vector2i] = []
var _edge_pa := PackedVector2Array()
var _edge_pb := PackedVector2Array()
var _edge_keys: Array[Vector3i] = []
var _adjacent := {}                   # Vector2i -> Array (Nachbarzellen)
var _junction_xz := {}                # Vector2i -> Vector2
var _bad_edges := {}                  # Vector3i -> true: zur Laufzeit versperrt (Einsturz, Trümmer in Flughöhe)
## GELÄNDE (terrain.gd): Vector3i (Kante) -> höchster Punkt der Fahrbahn unter ihr. Die Reiseflughöhe gilt über
## diesem Sockel – einmal bei der Einrichtung bestimmt (_probe_network), im Flug kostet sie nichts. Ohne Gelände leer.
var _key_floor := {}


func _init() -> void:
	name = "SkyCars"


## Buchten und Flugwagen entstehen NICHT hier, sondern im ersten Bild, in dem die Physik antwortet (_try_init) –
## erst dann kann die Säulenprüfung etwas finden.
func setup(ctx: BuildContext, traffic, navigation, squad, camera_rig, sfx) -> void:
	_ctx = ctx
	_traffic = traffic
	_navigation = navigation
	_squad = squad
	_camera_rig = camera_rig
	_sfx = sfx
	_rng.seed = Config.CITY_SEED + Config.SKY_SEED_OFFSET
	# Eigener Fahrzeugbauer mit dem eigenen Zufall, NICHT mit ctx.rng: build() zieht je Wagen eine Lackfarbe, und
	# achtzehn Ziehungen aus dem Stadtzufall würden alles verschieben, was danach gebaut wird. Materialien und
	# Licht-Animation teilt er sich mit der Stadt (Muster police_drones.setup).
	_builder = VehicleBuilder.new(BuildContext.new(_rng, ctx.materials, ctx.lights))
	_probe_shape = SphereShape3D.new()
	_probe_shape.radius = PROBE_RADIUS
	_box_shape = BoxShape3D.new()
	_archetypes = _find_archetypes(navigation)
	_headless = DisplayServer.get_name() == "headless"


func _process(delta: float) -> void:
	_time += delta
	if not _initialized:
		_frames += 1
		if _frames >= INIT_MIN_FRAMES:
			_try_init()
		return
	for i in range(_respawns.size() - 1, -1, -1):
		_respawns[i] -= delta
		if _respawns[i] <= 0.0:
			if _respawn_one():
				_respawns.remove_at(i)
			else:
				_respawns[i] = RESPAWN_RETRY   # gerade schaut jemand hin oder alles ist belegt: später nochmal


# ==============================================================================
#  SCHNITTSTELLE
# ==============================================================================

## Fliegt car zum Punkt des Flugnetzes, der target am nächsten liegt, und schwebt dort. Aus dem Stand startet er,
## in der Luft lenkt er um (auch einen laufenden Landeanflug). false = kein Flugweg.
## aim: was WIRKLICH angeklickt wurde, wenn das nicht der Bodenpunkt ist (main.gd: Treffer an einem Haus – der
## Bodenstrahl fiele durch das Haus auf die Straße dahinter). Er gilt dann für Schwebepunkt und Klickziel.
func fly_to(car, target: Vector3, aim := Vector3.INF) -> bool:
	var f := _state_of(car)
	if f == null or not _initialized or f.state == State.CRASH or f.impacted or not is_instance_valid(car.node):
		return false
	var goal := aim if aim.is_finite() else target
	var k := _nearest_edge(Vector2(goal.x, goal.z))
	if k < 0:
		return false
	var point := Geometry2D.get_closest_point_to_segment(Vector2(goal.x, goal.z), _edge_pa[k], _edge_pb[k])
	var dest := Dest.new()
	dest.kind = Kind.POINT
	dest.point = Vector3(point.x, 0.0, point.y)
	dest.edge = k
	var previous := f.dest
	if not _plan(f, dest):
		return false
	# Klickziel merken: Um diesen Punkt sucht land_then_exit den Landeplatz (angeklicktes Dach zuerst). Ein Dach
	# nur nach einem Klick auf ein Haus: Wer den Gehweg vor einem begehbaren Turm anklickt, liegt keine 4 m neben
	# dessen Grundriss (ROOF_CLICK_MARGIN) und will trotzdem auf die Straße, nicht 30 m höher aufs Dach.
	f.click_target = goal
	f.click_house = aim.is_finite()
	f.rejected.clear()
	_drop_landing(car, f, previous)
	if f.state == State.LANDED:
		_lift_off(car, f)
	elif f.state != State.LIFTOFF:
		f.state = State.CRUISE
	return true


## Sucht einen Landeplatz am Klickziel (bzw. an der eigenen Lage, siehe _search_center) und landet dort; danach
## Signal landed. false = keiner (die Meldung dazu gibt der Aufrufer – vehicle_control nimmt dann auch die
## Vormerkung zum Aussteigen zurück).
func land_then_exit(car) -> bool:
	var f := _state_of(car)
	if f == null or f.state == State.CRASH or f.impacted:
		return false
	if f.state == State.LANDED or f.state == State.APPROACH or f.state == State.DESCEND:
		return true   # steht schon bzw. landet schon
	var previous := f.dest
	var dest := _pick_landing(car, f, true)
	if dest == null:
		return false
	f.for_exit = true
	_begin_landing(car, f, dest, previous)
	flight_message.emit("FLYING CAR LANDING", false)
	return true


## Alle Insassen tot in der Luft: zur nächsten freien Bucht und landen (Notfalls Fläche oder Straße).
func autoland(car) -> void:
	var f := _state_of(car)
	if f == null or f.impacted or f.state == State.CRASH or f.state == State.LANDED:
		return
	if f.state == State.APPROACH or f.state == State.DESCEND:
		return
	var previous := f.dest
	var dest := _pick_landing(car, f, false)
	if dest == null:
		flight_message.emit("NO LANDING PAD", true)
		return
	f.for_exit = false
	_begin_landing(car, f, dest, previous)


## Von traffic._process für jeden FLIEGENDEN Flugwagen gerufen. Stasis wirkt über car.slow.
func step(car, delta: float) -> void:
	var f := _state_of(car)
	if f == null or f.impacted or f.state == State.LANDED or not is_instance_valid(car.node):
		return
	var slow: float = car.slow
	var steps := clampi(ceili(delta / MAX_STEP), 1, 6)
	var sub := delta / float(steps)
	for i in steps:
		_step_once(car, f, sub, sub * slow)
		if f.impacted or f.state == State.LANDED:
			return   # aufgeschlagen (der Knoten gehört jetzt dem Wrack) bzw. gelandet (Lage ist gesetzt)
	_pose(car, f, delta * slow)
	_update_lights(car, f)


## WEGSTOSSEN (Repulsor Rifle, combat._shove_car; Nutzer 2026-10-07: „auch drohnen und fliegende autos wegschieben“): Der Wagen
## bekommt einen waagerechten Schub von speed m/s, treibt davon ab (_shove_step), bremst mit SHOVE_FRICTION und nimmt danach
## seine Route wieder auf. Nicht möglich: gelandet, abstürzend, mit Insassen (der Trupp sitzt drin). true, wenn er sich jetzt
## bewegt.
func shove(car, dir: Vector3, speed: float) -> bool:
	var f := _state_of(car)
	if f == null or f.impacted or f.state == State.LANDED or f.state == State.CRASH or not is_instance_valid(car.node):
		return false
	if not car.occupants.is_empty() or car.driver != null:
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return false
	f.shove_vel = flat.normalized() * speed
	f.shove_time = speed / SHOVE_FRICTION + 0.3
	return true


## Der Stoß in der Luft (Schubvektor in Weltkoordinaten, m/s) – für den Aufprall auf andere (shove_collisions.gd).
func shove_velocity(car) -> Vector3:
	var f := _state_of(car)
	return f.shove_vel if f != null and f.shove_time > 0.0 else Vector3.ZERO


## Aufprall: nur der Anteil keep (0..1) des Schubs bleibt.
func shove_cut(car, keep: float) -> void:
	var f := _state_of(car)
	if f != null:
		f.shove_vel *= clampf(keep, 0.0, 1.0)


## Ein Schritt des Stoßes: die wahre Lage um den Schub verschieben, abbremsen. Steht ein Gebäude voraus, ist der Schub zu
## Ende – der Wagen bleibt davor stehen, statt durch die Fassade zu gleiten. Die Route holt ihn danach zurück.
func _shove_step(f: FlightState, delta: float) -> void:
	f.shove_time -= delta
	var speed := f.shove_vel.length()
	if speed < 0.4 or f.shove_time <= 0.0:
		f.shove_vel = Vector3.ZERO
		f.shove_time = 0.0
		return
	var dir := f.shove_vel / speed
	var space := _space()
	if space != null:
		var from := Vector3(f.pos.x, f.alt, f.pos.y)
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * (SHOVE_REACH + speed * delta), Config.LAYER_BUILDINGS)
		if not space.intersect_ray(query).is_empty():
			f.shove_vel = Vector3.ZERO
			f.shove_time = 0.0
			return
	f.pos += Vector2(dir.x, dir.z) * speed * delta
	f.shove_vel = dir * maxf(speed - SHOVE_FRICTION * delta, 0.0)


## Von traffic.destroy_car, wenn ein fliegender Flugwagen zerstört wird: er fällt. Beim Aufschlag ruft _crash_step
## traffic.destroy_car(car, true) – erst dann explodiert er.
func crash(car) -> void:
	var f := _state_of(car)
	if f == null or f.state == State.CRASH or f.impacted or not is_instance_valid(car.node):
		return
	car.crashing = true
	_drop_landing(car, f, f.dest)
	car.lane_block = false
	if f.state == State.LANDED:
		f.impacted = true
		_traffic.destroy_car(car, true)   # steht er schon, gibt es nichts zu fallen
		return
	f.state = State.CRASH
	f.fall = maxf(-f.vs, 0.0) + f.sink
	f.vs = 0.0
	f.sink = 0.0
	f.spark = 0.0
	f.crash_target = _street_center(f.pos)
	_apply_look(f, LOOK_DOWN)
	if f.underglow != null and is_instance_valid(f.underglow):
		f.underglow.visible = false
		f.under = 0
	# Der Antrieb stirbt langsam, stottert und blitzt (engine_failure.gd): Er rechnet ab jetzt das Sinken in
	# _crash_step; traffic.destroy_car nimmt ihn beim Aufschlag wieder ab.
	var failure = preload("res://scripts/vehicles/engine_failure.gd").new()
	failure.fall = f.fall
	failure.mid = BODY_MID
	car.node.add_child(failure)
	_play_fall(car, f)
	# Am Wagen, nicht am Leitstand: sonst qualmte es an der Absturzstelle für immer (Muster police_drones)
	f.smoke = Fx.smoke_plume(car.node, Vector3(0.0, BODY_MID, 0.0), 0.6)


## Von traffic.destroy_car nach der Zerstörung eines Flugwagens (in der Luft nach dem Aufschlag, am Boden sofort).
## Bucht und Anflug werden frei, nach SKY_RESPAWN steht ein neuer Wagen auf einer freien Bucht außer Sicht.
func on_flyer_destroyed(car) -> void:
	var f := _state_of(car)
	if f != null:
		_drop_landing(car, f, f.dest)
		f.impacted = true
		if f.smoke != null and is_instance_valid(f.smoke):
			Fx.extinguish(f.smoke, 1.0)
		f.smoke = null
	if interiors != null and is_instance_valid(interiors) and interiors.has_method("release_clear"):
		interiors.release_clear(car.get_instance_id())   # das Wrack prüft die Frei-Prüfung selbst (traffic.wrecks)
	car.lane_block = false
	flyers.erase(car)
	for i in pads.size():
		if pads[i]["car"] == car:
			_set_pad_car(i, null)
	for key in _claims.keys():
		if _claims[key] == car:
			_claims.erase(key)
	_respawns.append(Config.SKY_RESPAWN)


func state_name(car) -> String:
	var f := _state_of(car)
	if f == null:
		return "stopped"
	match f.state:
		State.LIFTOFF:
			return "taking off"
		State.CRUISE:
			return "flying"
		State.HOVER:
			return "hovering"
		State.APPROACH, State.DESCEND:
			return "landing"
		State.CRASH:
			return "crashing"
	return "stopped"


## Höhe der Wagenmitte über dem Boden darunter (Flughöhe in der Zielanzeige).
func altitude(car) -> float:
	var f := _state_of(car)
	if f == null:
		return 0.0
	return maxf(f.alt - f.ground, 0.0)


## Kamera-Pivot beim Fliegen (vehicle_control._update_sky_camera): die ABSOLUTE Höhe der Wagenunterkante –
## Wagenmitte minus BODY_MID, ohne Wippen und Böen. Nicht altitude(): Die misst über dem Boden darunter, und im
## Sinkflug auf ein Dach ist der Boden das Deck – der Pivot fiele von 40 m auf einen halben Meter, während der
## Wagen oben schwebt.
func pivot_height(car) -> float:
	var f := _state_of(car)
	if f == null:
		return 0.0
	return maxf(f.alt - BODY_MID, 0.0)


## Dach, auf dem der Flugwagen STEHT: {"entry": BuildingInteriors.Entry, "level": Nummer des Dachs, "deck_y":
## Fußboden (Welt)} – leer auf Bucht, Fläche, Straße und in der Luft. vehicle_control setzt damit Aus- und
## Einstiegspunkte aufs Deck und lässt nur einsteigen, wer auf demselben Dach steht; main.gd nimmt die Dachhöhe
## für den Kamera-Pivot, solange die Auswahl darin sitzt.
## Auch nach einem ABSTURZ auf ein begehbares Dach (_crash_step merkt es sich beim Aufschlag): Dann legt
## vehicle_control._on_car_wrecked die Insassen aufs Deck statt ins Erdgeschoss darunter.
func roof_of(car) -> Dictionary:
	var f := _state_of(car)
	if f == null or f.roof == null or (f.state != State.LANDED and not f.impacted):
		return {}
	var body = f.roof.body   # untypisiert: ein freigegebener Körper ließe sich keiner Node3D-Variable zuweisen
	if not is_instance_valid(body):
		return {}
	return {"entry": f.roof, "level": f.roof_level, "deck_y": f.roof_deck}


## Läuft gerade ein Landeanflug (für die HUD-Aktion: kein zweites „Landen“ anbieten)?
func is_landing(car) -> bool:
	var f := _state_of(car)
	return f != null and (f.state == State.APPROACH or f.state == State.DESCEND)


# ==============================================================================
#  EINRICHTUNG (einmal, sobald die Physik antwortet)
# ==============================================================================

func _try_init() -> void:
	if _traffic == null or _ctx == null:
		return
	var space := _space()
	if space == null:
		return
	var physics_ok := _physics_ready(space)
	if not physics_ok and _frames < INIT_MAX_FRAMES:
		return   # die Kollisionskörper sind noch nicht im Raum: nächstes Bild nochmal
	if not physics_ok:
		push_warning("Flugwagen: Physik antwortet nicht – Flugnetz und Buchten werden ungeprüft eingerichtet")
	_initialized = true
	var started := Time.get_ticks_usec()
	if _archetypes.is_empty():
		_archetypes = _find_archetypes(_navigation)
	var blocked := _probe_network(space)
	var rejected := _collect_pads(space)
	var spawned := _spawn_initial()
	print("Flugwagen: %d Kanten im Flugnetz (%d versperrt), %d Buchten (%d verworfen), %d Wagen, in %d ms" % [
		_edge_keys.size(), blocked, pads.size(), rejected, spawned, (Time.get_ticks_usec() - started) / 1000])


## Antwortet der Physikraum schon? Der Skywalk-Pfeiler an der Kreuzung (33, 33) steht garantiert da – findet ihn der
## Strahl nicht, sind die Kollisionskörper noch nicht im Raum (dieselbe Probe wie police_drones._physics_ready).
static func _physics_ready(space: PhysicsDirectSpaceState3D) -> bool:
	var x := Config.BLOCK_SPACING / 2.0
	var z := 0.5 * Config.BLOCK_SPACING
	var y := Terrain.height_at(x, z) + Config.SKYWALK_HEIGHT / 2.0   # der Pfeiler steht auf dem Gelände
	return _ray_blocked(space, Vector3(x - 2.0, y, z), Vector3(x + 2.0, y, z))


## Welcher Archetyp auf welchem Block steht: block_builder hängt das Wörterbuch als Meta "block_archetypes" an den
## Knoten, unter dem es baut – das ist navigation.sidewalks (city_builder._build_block). Zur Sicherheit wird auch die
## Navigation selbst gefragt.
static func _find_archetypes(navigation) -> Dictionary:
	if navigation == null or not is_instance_valid(navigation):
		return {}
	var holders: Array = [navigation]
	var sidewalks = navigation.get("sidewalks")
	if sidewalks != null:
		holders.push_front(sidewalks)
	for holder in holders:
		if holder is Object and is_instance_valid(holder) and holder.has_meta("block_archetypes"):
			var found = holder.get_meta("block_archetypes")
			if found is Dictionary:
				return found
	return {}


## Das Flugnetz: jede Kreuzung und jede Straßenkante EINMAL auf Flughöhe abtasten. Eine Kreuzung ist versperrt,
## wenn quer über sie hinweg etwas steht; eine Kante, wenn einer von 3 x 2 Strahlen (Mitte und +-SKY_CORRIDOR
## seitlich, +-PROBE_LIFT hoch) auf LAYER_BUILDINGS trifft. Liefert die Zahl der verworfenen Kanten.
## GELÄNDE: Abgetastet wird über dem Sockel der Kreuzung bzw. Kante (_terrain_top, _key_floor) – genau auf der Höhe,
## die _plan den Wegpunkten gibt.
func _probe_network(space: PhysicsDirectSpaceState3D) -> int:
	var n: int = int(_traffic.grid_size())
	var cruise := Config.SKY_CRUISE_ALTITUDE
	var span := Config.SKY_CORRIDOR + 0.6
	var bad_junction := {}
	for i in n:
		for j in n:
			var cell := Vector2i(i, j)
			var c: Vector3 = _traffic.junction_position(cell)
			_junction_xz[cell] = Vector2(c.x, c.z)
			var at := Vector3(c.x, cruise + _terrain_top(Vector2(c.x, c.z), Vector2(c.x, c.z), span), c.z)
			if _ray_blocked(space, at - Vector3(span, 0.0, 0.0), at + Vector3(span, 0.0, 0.0)) \
					or _ray_blocked(space, at - Vector3(0.0, 0.0, span), at + Vector3(0.0, 0.0, span)):
				bad_junction[cell] = true
	var blocked := 0
	for i in n:
		for j in n:
			var cell := Vector2i(i, j)
			for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				if not _traffic.has_neighbor(cell, dir):
					continue
				var other := cell + Vector2i(roundi(dir.x), roundi(dir.z))
				if Terrain.active:
					_key_floor[_edge_key_of(cell, other)] = _terrain_top(_junction_xz[cell], _junction_xz[other],
						Config.SKY_CORRIDOR + FOOT_HALF.x)
				if bad_junction.has(cell) or bad_junction.has(other) or _probe_edge(space, cell, other):
					blocked += 1
					continue
				_edge_a.append(cell)
				_edge_b.append(other)
				_edge_pa.append(_junction_xz[cell])
				_edge_pb.append(_junction_xz[other])
				_edge_keys.append(_edge_key_of(cell, other))
				_link(cell, other)
				_link(other, cell)
	return blocked


func _link(from: Vector2i, to: Vector2i) -> void:
	var list: Array = _adjacent.get(from, [])
	if list.is_empty():
		_adjacent[from] = list
	list.append(to)


## true = auf dieser Kante steht in Flughöhe etwas.
func _probe_edge(space: PhysicsDirectSpaceState3D, a_cell: Vector2i, b_cell: Vector2i) -> bool:
	var pa: Vector2 = _junction_xz[a_cell]
	var pb: Vector2 = _junction_xz[b_cell]
	var cruise := Config.SKY_CRUISE_ALTITUDE + _key_floor_of(_edge_key_of(a_cell, b_cell))
	var a := Vector3(pa.x, cruise, pa.y)
	var b := Vector3(pb.x, cruise, pb.y)
	var side := (b - a).normalized().cross(Vector3.UP)
	for lateral: float in [-Config.SKY_CORRIDOR, 0.0, Config.SKY_CORRIDOR]:
		for lift: float in [-PROBE_LIFT, PROBE_LIFT]:
			var offset := side * lateral + Vector3.UP * lift
			if _ray_blocked(space, a + offset, b + offset):
				return true
	return false


## Kandidaten für Buchten: zuerst der Platz am Agenten-Start (PLAZA_PADS Stück aus vier Richtungen auf dem Ring
## PLAZA_RADIUS, Nase nach außen zur Straße), dann je Parkplatz-Block vier Buchten bei along +-13 / across +-17 m,
## Nase entlang der Fahrgasse nach außen. Jede Bucht erst prüfen, dann bauen. Liefert die Zahl der verworfenen.
func _collect_pads(space: PhysicsDirectSpaceState3D) -> int:
	var rejected := 0
	for dir: Vector2 in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0)]:
		if _plaza_pads >= PLAZA_PADS:
			break
		var at := Vector3(dir.x * PLAZA_RADIUS, 0.0, dir.y * PLAZA_RADIUS)
		if _add_pad(space, at, atan2(-dir.x, -dir.y)):
			_plaza_pads += 1
		else:
			rejected += 1
	var spacing := Config.BLOCK_SPACING
	for key in _archetypes:
		if str(_archetypes[key]) != "parkplatz":
			continue
		var cell: Vector2i = key
		var center := Vector3(cell.x * spacing, 0.0, cell.y * spacing)
		var lane := _parking_lane(cell)
		var across_dir := Vector3(lane.z, 0.0, lane.x)   # quer zur Fahrgasse
		for along: float in [-PARKING_ALONG, PARKING_ALONG]:
			for across: float in [-PARKING_ACROSS, PARKING_ACROSS]:
				var at := center + lane * along + across_dir * across
				var forward := lane * signf(along)
				if not _add_pad(space, at, atan2(-forward.x, -forward.z)):
					rejected += 1
	return rejected


## Richtung der Fahrgasse eines Parkplatz-Blocks: Die Stellplätze (ctx.parking_spots) liegen quer zur Gasse immer
## 5,17 m neben der Mitte, entlang der Gasse bis 22,5 m weit – die Achse mit der größten Streuung ist die Gasse.
func _parking_lane(cell: Vector2i) -> Vector3:
	var spacing := Config.BLOCK_SPACING
	var center := Vector2(cell.x * spacing, cell.y * spacing)
	var reach_x := 0.0
	var reach_z := 0.0
	for spot: Dictionary in _ctx.parking_spots:
		var p: Vector3 = spot["pos"]
		var dx := absf(p.x - center.x)
		var dz := absf(p.z - center.y)
		if dx > spacing / 2.0 or dz > spacing / 2.0:
			continue
		reach_x = maxf(reach_x, dx)
		reach_z = maxf(reach_z, dz)
	return Vector3.BACK if reach_z > reach_x else Vector3.RIGHT


## Eine Bucht prüfen und bauen. Die Prüfung kommt ZUERST: Bodenhöhe per Strahl, Säule frei (Mitte und vier Ecken
## vom Boden bis über die Reiseflughöhe), Fläche frei (Kasten 0,2..3 m über Boden), keine andere Bucht zu nah, und
## ein freier Überflug zur nächsten Straße. Wer durchfällt, wird gar nicht gebaut.
func _add_pad(space: PhysicsDirectSpaceState3D, at: Vector3, yaw: float) -> bool:
	var surface := _surface_at(space, Vector2(at.x, at.z))
	if is_nan(surface):
		return false
	var pos := Vector3(at.x, surface, at.z)
	var half := Config.SKY_PAD_SIZE / 2.0 - 0.4
	var cruise := _cruise_over(Vector2(pos.x, pos.z))   # GELÄNDE: über dem Boden dort (ohne: SKY_CRUISE_ALTITUDE)
	if not _column_clear(space, pos, yaw, Vector2(half, half), cruise + 3.0):
		return false
	var size := Config.SKY_PAD_SIZE
	if not _box_free(space, pos + Vector3.UP * 1.6, Vector3(size, 2.8, size), yaw, Config.LAYER_BUILDINGS | Config.LAYER_LOOSE):
		return false
	for pad: Dictionary in pads:
		var other: Vector3 = pad["pos"]
		if Vector2(other.x - pos.x, other.z - pos.z).length() < size + 1.0:
			return false
	var link := _link_to_network(space, Vector2(pos.x, pos.z), cruise + 2.0)
	if link.is_empty():
		return false
	var index := pads.size()
	pads.append({"pos": pos, "yaw": yaw, "car": null})
	var corners := _build_pad(index, pos, yaw)
	_pad_info.append({"corners": corners, "exit": link["exit"], "edge": link["edge"], "hop": link["hop"]})
	return true


## Aussehen einer Bucht, alles ohne Light3D und aus geteilten Meshes/Materialien: dunkle Platte, Rahmen aus vier
## Leuchtbalken, drei Laufpfeile mit Lauflicht, vier Eckkugeln (blinken, solange die Bucht frei ist), Lichtlache.
## Liefert den Knoten der Eckkugeln (sie werden bei jedem Belegungswechsel umgeschaltet).
func _build_pad(index: int, pos: Vector3, yaw: float) -> Node3D:
	var mats := _ctx.materials
	var size := Config.SKY_PAD_SIZE
	var holder := Node3D.new()
	holder.name = "SkyPad_%d" % index
	add_child(holder)
	holder.position = pos
	holder.rotation.y = yaw
	var plate_mat := mats.make(Color(0.035, 0.04, 0.05), 0.55, 0.35)
	var frame_mat := mats.emissive(Config.SKY_SIGNATURE, PAD_FRAME_ENERGY)
	var chevron_mat := mats.emissive(Config.SKY_SIGNATURE, PAD_CHEVRON_ENERGY)
	var blink_mat := mats.emissive(Config.SKY_SIGNATURE.lightened(0.35), PAD_BLINK_ENERGY)
	var corner_mat := mats.emissive(Config.SKY_SIGNATURE, PAD_CORNER_ENERGY)
	_pad_part(holder, MeshFactory.box(Vector3(size, PAD_PLATE, size)), plate_mat, Vector3(0.0, PAD_LIFT + PAD_PLATE / 2.0, 0.0))
	var bar := 0.18
	var edge := size / 2.0 - bar / 2.0
	for s: float in [-1.0, 1.0]:
		_pad_part(holder, MeshFactory.box(Vector3(size, 0.05, bar)), frame_mat, Vector3(0.0, PAD_TOP + 0.025, s * edge))
		_pad_part(holder, MeshFactory.box(Vector3(bar, 0.05, size - 2.0 * bar)), frame_mat, Vector3(s * edge, PAD_TOP + 0.025, 0.0))
	for i in CHEVRON_Z.size():
		var z: float = CHEVRON_Z[i]
		_chevron(holder, chevron_mat, Vector3(0.0, PAD_TOP + 0.012, z))
		var flash := _chevron(holder, blink_mat, Vector3(0.0, PAD_TOP + 0.026, z))
		flash.visible = false
		if _ctx.lights != null:
			_ctx.lights.add_blink(flash, null, CHEVRON_OFFSETS[i])
	var corners := Node3D.new()
	corners.name = "Corners"
	holder.add_child(corners)
	var inset := size / 2.0 - 0.3
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_pad_part(corners, MeshFactory.sphere(0.2, 0.4), corner_mat, Vector3(sx * inset, PAD_TOP + 0.2, sz * inset))
	if _ctx.lights != null:
		# Blinken übernimmt light_animator; "blink_enabled" = false hält sie dort dunkel (Bucht belegt)
		corners.visible = false
		corners.set_meta("blink_enabled", true)
		_ctx.lights.add_blink(corners, null, CORNER_BLINK_OFFSET)
	var pool := MeshFactory.light_pool(mats.light_pool(Config.SKY_SIGNATURE, PAD_POOL_ALPHA), Vector3.ZERO, Vector3.ZERO,
		PAD_TOP, PAD_POOL_RADIUS)
	pool.visibility_range_end = PAD_VIEW_RANGE
	holder.add_child(pool)
	return corners


## Laufpfeil: zwei Balken als „>“ mit der Spitze nach vorn (-Z).
func _chevron(parent: Node3D, mat: Material, at: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = at
	parent.add_child(holder)
	var angle := deg_to_rad(52.0)
	var arm := 1.5
	for side: float in [-1.0, 1.0]:
		var dir := Vector3(side * sin(angle), 0.0, cos(angle))   # von der Spitze nach hinten außen
		var part := _pad_part(holder, MeshFactory.box(Vector3(0.26, 0.02, arm)), mat, Vector3(0.0, 0.0, -0.6) + dir * arm / 2.0)
		part.rotation.y = side * angle
	return holder


func _pad_part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshFactory.instance(mesh, mat, at, false)
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.visibility_range_end = PAD_VIEW_RANGE
	parent.add_child(part)
	return part


## Belegung einer Bucht setzen (nur bei einem Wechsel): Eckkugeln an, solange sie frei ist.
func _set_pad_car(index: int, car) -> void:
	pads[index]["car"] = car
	var corners: Node3D = _pad_info[index]["corners"]
	if corners == null or not is_instance_valid(corners):
		return
	var free: bool = car == null
	if _ctx.lights != null:
		corners.set_meta("blink_enabled", free)
	else:
		corners.visible = free


## Frei heißt: kein Wagen darauf, von keinem anderen angeflogen, kein Wrack darauf.
func _pad_free(index: int, for_car) -> bool:
	var pad: Dictionary = pads[index]
	if pad["car"] != null:
		return false
	var claim = _claims.get(index)
	if claim != null and claim != for_car:
		return false
	var at: Vector3 = pad["pos"]
	return not _wreck_near(Vector2(at.x, at.z), CAR_GAP)


## Liegt ein Wrack (traffic.wrecks) näher als gap an p (x/z)? Längere Wracks als das alte Maß (2,5 m halbe Länge, worauf
## gap ausgelegt war) zählen um ihren Überstand früher.
func _wreck_near(p: Vector2, gap: float) -> bool:
	for wreck in _traffic.wrecks:
		if not is_instance_valid(wreck) or not wreck.is_inside_tree():
			continue
		var w: Vector3 = wreck.global_position
		if Vector2(w.x - p.x, w.z - p.y).length() < gap + maxf(0.0, _wreck_half(wreck).y - 2.5):
			return true
	return false


## Halbe Breite/Länge eines Wracks (Meta WRECK_HALF_META, sonst WRECK_HALF).
static func _wreck_half(wreck: Node3D) -> Vector2:
	if wreck.has_meta(WRECK_HALF_META):
		var half: Variant = wreck.get_meta(WRECK_HALF_META)
		if half is Vector2:
			return half
	return WRECK_HALF


## SKY_CAR_COUNT Flugwagen verteilen: die Buchten auf dem Platz IMMER (vorn ein Skycab für den ganzen Trupp), der
## Rest zufällig (eigener Zufall) auf die übrigen Buchten. Freie Buchten sind die Landeziele – darum bleibt
## mindestens ein Drittel frei, auch wenn die Stadt weniger Parkplätze hat als gedacht.
func _spawn_initial() -> int:
	# Config.scaled: kleinere Stadt einer Mission (city_size.gd) – weniger Flugwagen, dieselbe Dichte
	var count := mini(Config.scaled(Config.SKY_CAR_COUNT), maxi(_plaza_pads, pads.size() - floori(pads.size() / 3.0)))
	var spawned := 0
	# Multiplayer Stufe 0 (2026-11-17): Aufbau-ID KIND_SKY + Startreihenfolge (spawned) – ein Fehlversuch verbraucht keinen Index
	for i in _plaza_pads:
		if spawned >= count:
			break
		if _spawn_on_pad(i, "skycab" if i == 0 else "skycar", NetIds.build_id(NetIds.KIND_SKY, spawned)):
			spawned += 1
	var order: Array[int] = []
	for i in range(_plaza_pads, pads.size()):
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var keep := order[i]
		order[i] = order[j]
		order[j] = keep
	for index in order:
		if spawned >= count:
			break
		if _spawn_on_pad(index, _pick_type(), NetIds.build_id(NetIds.KIND_SKY, spawned)):
			spawned += 1
	return spawned


func _pick_type() -> String:
	return "skycab" if _rng.randf() < CAB_SHARE else "skycar"


## Einen Flugwagen bauen (eigener Bauer) und über traffic.spawn_flyer als Car auf die Bucht stellen.
## net_id (Multiplayer Stufe 0, 2026-11-17): Aufbau-ID aus _spawn_initial; 0 = Spiel-ID (Ersatz _respawn_one).
func _spawn_on_pad(index: int, type_name: String, net_id := 0) -> bool:
	if not _traffic.has_method("spawn_flyer"):
		return false
	var pad: Dictionary = pads[index]
	var surface: Vector3 = pad["pos"]
	var yaw: float = pad["yaw"]
	var visual := _builder.build(type_name)
	var rest := surface + Vector3.UP * (PAD_TOP + SKID_CLEAR)
	var car = _traffic.spawn_flyer(visual, type_name, rest, yaw)
	if car == null:
		var orphan: Node3D = visual["node"]
		if is_instance_valid(orphan) and orphan.get_parent() == null:
			orphan.queue_free()
		return false
	NetIds.assign(car, net_id)   # Multiplayer Stufe 0 (2026-11-17): traffic.spawn_flyer vergibt keine – kein Zufallszug
	var f := FlightState.new()
	f.rings.assign(visual.get("rings", []))
	f.discs.assign(visual.get("discs", []))
	f.cones.assign(visual.get("cones", []))
	f.disc_hover = visual.get("disc_hover")
	f.disc_cruise = visual.get("disc_cruise")
	f.ring_standby = visual.get("ring_standby")
	f.ring_active = visual.get("ring_active")
	var node: Node3D = visual["node"]
	f.underglow = node.get_node_or_null("Underglow") as Node3D
	f.phase = _rng.randf() * TAU
	f.gust = _rng.randf_range(GUST_INTERVAL.x, GUST_INTERVAL.y)
	f.pos = Vector2(rest.x, rest.z)
	f.alt = rest.y + BODY_MID
	f.ground = surface.y
	f.yaw = yaw
	f.heading = Vector3(-sin(yaw), 0.0, -cos(yaw))
	f.state = State.LANDED
	car.sky = f
	flyers.append(car)
	_set_pad_car(index, car)
	_apply_look(f, LOOK_PARKED)
	return true


## Ersatz für einen zerstörten Flugwagen: nur auf einer freien Bucht, die niemand im Blick hat (Kamera-Pivot und
## alle Agenten mindestens SKY_RESPAWN_MIN_DISTANCE entfernt) und auf der niemand steht.
func _respawn_one() -> bool:
	var space := _space()
	var candidates: Array[int] = []
	for i in pads.size():
		if not _pad_free(i, null):
			continue
		var at: Vector3 = pads[i]["pos"]
		if _seen_from(at):
			continue
		if space != null and _figure_in(space, at + Vector3.UP * 1.1, Vector3(Config.SKY_PAD_SIZE, 2.2, Config.SKY_PAD_SIZE), 0.0):
			continue
		# Loser Straßenmüll (props.gd) kann auf eine Bucht gerutscht oder geflogen sein – ein Flugwagen hat keinen
		# Körper, der ihn wegschöbe, und stünde sonst mit der Kiste im Rumpf da.
		if space != null and not _box_free(space, at + Vector3.UP * 1.6, Vector3(Config.SKY_PAD_SIZE, 2.8, Config.SKY_PAD_SIZE),
				float(pads[i].get("yaw", 0.0)), Config.LAYER_LOOSE):
			continue
		candidates.append(i)
	if candidates.is_empty():
		return false
	return _spawn_on_pad(candidates[_rng.randi() % candidates.size()], _pick_type())


func _seen_from(at: Vector3) -> bool:
	var reach := Config.SKY_RESPAWN_MIN_DISTANCE
	if _camera_rig != null and is_instance_valid(_camera_rig):
		var eye: Vector3 = _camera_rig.position
		if Vector2(eye.x - at.x, eye.z - at.z).length() < reach:
			return true
	# Multiplayer Stufe 0 (2026-11-17): auch im Blick einer Zusatzsicht; Agenten aller Trupps
	if Views.extra_count() > 0 and Views.extra_pivot_dist(at) < reach:
		return true
	if _squad != null:
		for agent in Squads.all_agents():
			if is_instance_valid(agent) and agent.is_alive() \
					and Vector2(agent.global_position.x - at.x, agent.global_position.z - at.z).length() < reach:
				return true
	return false


# ==============================================================================
#  PLANEN
# ==============================================================================

## Route von der aktuellen Lage zu dest planen und übernehmen. false = kein Weg (dann bleibt alles, wie es war).
##   1. Anschluss: Liegt der Wagen neben dem Netz (Bucht, Fläche, Dach), steigt er senkrecht auf die Überflughöhe
##      und fliegt hinüber; sonst startet die Route an Ort und Stelle (steht er tief auf der Straße, mit Haltepunkt:
##      erst SKY_LIFTOFF_CLEAR erreichen). Die Überflughöhe ist nie tiefer als die Reiseflughöhe, als der Wagen
##      schon ist und als SKY_LIFTOFF_CLEAR über seinem Boden – auf einem Dach ist das das Deck: Von einem
##      60-m-Turm ginge es auf 25 m sonst quer durch das eigene Haus.
##   2. Netz: Breitensuche über die Kreuzungen, beide Enden der Start- und der Zielkante werden verglichen.
##   3. Ziel: Schwebepunkt bzw. Straßenlandung liegen im Netz; zu Bucht, Fläche und Dach geht es am Anschlusspunkt
##      auf die Überflughöhe (Haltepunkt) und hinüber bis senkrecht über die Standfläche.
func _plan(f: FlightState, dest: Dest) -> bool:
	var space := _space()
	if space == null or _edge_keys.is_empty():
		return false
	if dest.edge < 0 or dest.edge >= _edge_keys.size() or _bad_edges.has(_edge_keys[dest.edge]):
		return false
	var cruise := Config.SKY_CRUISE_ALTITUDE
	var here := f.pos
	var r := Route.new()
	var spot := Vector2(dest.point.x, dest.point.z)
	if dest.kind != Kind.POINT and here.distance_to(spot) < 3.0:
		# Der Landeplatz liegt schon unter dem Wagen (gerade gestartet, oder er schwebt darüber): nur noch einrasten
		r.add(Vector3(here.x, f.alt, here.y), false, 0.0, NO_EDGE)
		r.add(Vector3(spot.x, f.alt, spot.y), false, 0.0, NO_EDGE)
		_commit(f, dest, r)
		return true
	var start_edge := _nearest_edge(here)
	if start_edge < 0:
		return false
	var start := Geometry2D.get_closest_point_to_segment(here, _edge_pa[start_edge], _edge_pb[start_edge])
	if here.distance_to(start) > Config.SKY_CORRIDOR + 1.0:
		var lowest := maxf(f.alt, f.ground + Config.SKY_LIFTOFF_CLEAR + BODY_MID)
		var hop := _hop_altitude(space, here, start, f.alt, lowest)
		if hop < 0.0:
			return false
		r.add(Vector3(here.x, hop, here.y), true, hop - 0.5, NO_EDGE)
		r.add(Vector3(start.x, hop, start.y), false, 0.0, NO_EDGE)
	else:
		var low := f.alt - f.ground < Config.SKY_LIFTOFF_CLEAR + BODY_MID
		var start_alt := cruise + _key_floor_of(_edge_keys[start_edge])
		# Gewartet wird höchstens bis knapp unter die Höhe dieses Wegpunkts (wie beim Überflug: hop - 0,5). Seit die
		# Reiseflughöhe (10 m, Wagenmitte) unter SKY_LIFTOFF_CLEAR + BODY_MID (10,55 m) liegt, erreichte ein Wagen, der
		# über der Straße schwebte oder auf ihr stand, die Wartehöhe nie: Er hing nach jedem neuen Flugbefehl für immer
		# auf der Stelle (gemessen im Testlauf, auch ohne Gelände).
		r.add(Vector3(here.x, start_alt, here.y), low,
			minf(f.ground + Config.SKY_LIFTOFF_CLEAR + BODY_MID, start_alt - 0.5), NO_EDGE)
	var goal := spot
	if _off_net(dest):
		goal = dest.exit
	var cells: Array[Vector2i] = []
	if _edge_keys[start_edge] != _edge_keys[dest.edge]:
		cells = _cell_path(start_edge, start, dest.edge, goal)
		if cells.is_empty():
			return false
	# GELÄNDE: Jede Kreuzung liegt auf der Reiseflughöhe über dem höheren Sockel ihrer beiden Kanten (_key_floor) –
	# so ist der Wagen schon oben, bevor die nächste Kante ansteigt, und sinkt erst, wenn er sie hinter sich hat.
	# Ohne Gelände sind alle Sockel 0: überall SKY_CRUISE_ALTITUDE wie früher.
	var last_key := _edge_keys[dest.edge]
	var previous := Vector2i(-1, -1)
	for c in cells.size():
		var cell: Vector2i = cells[c]
		var key := _edge_keys[start_edge] if previous == Vector2i(-1, -1) else _edge_key_of(previous, cell)
		var next_key := _edge_key_of(cell, cells[c + 1]) if c + 1 < cells.size() else last_key
		var junction: Vector2 = _junction_xz[cell]
		r.add(Vector3(junction.x, cruise + maxf(_key_floor_of(key), _key_floor_of(next_key)), junction.y), false, 0.0, key)
		previous = cell
	if _off_net(dest):
		r.add(Vector3(goal.x, dest.hop, goal.y), true, dest.hop - 0.5, last_key)
		r.add(Vector3(spot.x, dest.hop, spot.y), false, 0.0, NO_EDGE)
	else:
		r.add(Vector3(goal.x, cruise + _key_floor_of(last_key), goal.y), false, 0.0, last_key)
	_commit(f, dest, r)
	return true


## Liegt die Standfläche abseits des Netzes (Bucht, Fläche, Dach)? Dann führt ein Überflug vom Anschlusspunkt hin.
static func _off_net(dest: Dest) -> bool:
	return dest.kind == Kind.PAD or dest.kind == Kind.AREA or dest.kind == Kind.ROOF


## Route übernehmen: zusammenfallende Punkte verschmelzen, Tempo an den Wegpunkten bestimmen (Ecke, Wende, Halt).
func _commit(f: FlightState, dest: Dest, r: Route) -> void:
	var i := 1
	while i < r.points.size():
		var a := r.points[i - 1]
		var b := r.points[i]
		if Vector2(a.x - b.x, a.z - b.z).length() < 0.5:
			r.points[i - 1] = Vector3(a.x, maxf(a.y, b.y), a.z)
			r.stops[i - 1] = r.stops[i - 1] or r.stops[i]
			r.mins[i - 1] = maxf(r.mins[i - 1], r.mins[i])
			r.points.remove_at(i)
			r.stops.remove_at(i)
			r.mins.remove_at(i)
			r.edges.remove_at(i)
		else:
			i += 1
	if r.points.size() == 1:
		r.add(r.points[0], false, 0.0, NO_EDGE)   # schon am Ziel: eine Strecke der Länge null
	var n := r.points.size()
	r.vmax.clear()
	for k in n:
		if k == 0:
			r.vmax.append(NO_SPEED_LIMIT)
			continue
		if k == n - 1 or r.stops[k]:
			r.vmax.append(0.0)
			continue
		var into := _xz(r.points[k]) - _xz(r.points[k - 1])
		var out := _xz(r.points[k + 1]) - _xz(r.points[k])
		if into.length() < 0.5 or out.length() < 0.5:
			r.vmax.append(NO_SPEED_LIMIT)
			continue
		var angle := absf(into.angle_to(out))
		if angle > 2.4:
			# Wende: anhalten, auf der Stelle drehen, weiter (Haltepunkt ohne Höhenbedingung)
			r.stops[k] = true
			r.mins[k] = -INF
			r.vmax.append(0.0)
		elif angle > 0.35:
			r.vmax.append(Config.SKY_CORNER_SPEED)
		else:
			r.vmax.append(NO_SPEED_LIMIT)
	f.route = r
	f.dest = dest
	f.seg = 0
	f.waiting = r.stops[0] and f.alt < r.mins[0]
	f.blocked = false
	f.blocked_time = 0.0
	f.warned_block = false


## Breitensuche von beiden Enden der Startkante; gewählt wird die Kombination (Startende, Zielende) mit dem kürzesten
## Weg (Anflug zum Startende + Kanten x Rasterabstand + Rest zum Ziel). Liefert die Kreuzungen, leer = kein Weg.
func _cell_path(start_edge: int, start: Vector2, goal_edge: int, goal: Vector2) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var best_cost := INF
	var ends: Array[Vector2i] = [_edge_a[goal_edge], _edge_b[goal_edge]]
	for s: Vector2i in [_edge_a[start_edge], _edge_b[start_edge]]:
		var dist := {}
		var parent := {}
		_bfs(s, dist, parent)
		var from_xz: Vector2 = _junction_xz[s]
		for t: Vector2i in ends:
			if not dist.has(t):
				continue
			var to_xz: Vector2 = _junction_xz[t]
			var cost := start.distance_to(from_xz) + float(dist[t]) * Config.BLOCK_SPACING + to_xz.distance_to(goal)
			if cost >= best_cost:
				continue
			best_cost = cost
			var path: Array[Vector2i] = []
			var cell := t
			while cell != s:
				path.push_front(cell)
				cell = parent[cell]
			path.push_front(s)
			best = path
	return best


func _bfs(from: Vector2i, dist: Dictionary, parent: Dictionary) -> void:
	dist[from] = 0
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var list: Array = _adjacent.get(cell, [])
		for next_cell: Vector2i in list:
			if dist.has(next_cell) or _bad_edges.has(_edge_key_of(cell, next_cell)):
				continue
			dist[next_cell] = int(dist[cell]) + 1
			parent[next_cell] = cell
			queue.append(next_cell)


## Nächste freie Kante des Flugnetzes zu p (x/z). -1 = keine.
func _nearest_edge(p: Vector2) -> int:
	var best := -1
	var best_distance := INF
	for k in _edge_pa.size():
		if _bad_edges.has(_edge_keys[k]):
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, _edge_pa[k], _edge_pb[k])
		var d := p.distance_squared_to(q)
		if d < best_distance:
			best_distance = d
			best = k
	return best


static func _edge_key_of(a: Vector2i, b: Vector2i) -> Vector3i:
	if a.y == b.y:
		return Vector3i(mini(a.x, b.x), a.y, 0)
	return Vector3i(a.x, mini(a.y, b.y), 1)


## Anschluss einer Stelle abseits des Netzes (Bucht, Fläche, Dach) an die nächste Kante: Punkt und Überflughöhe.
## from_y: bis hierhin ist die Säule über der Stelle schon geprüft. lowest: tiefste zulässige Überflughöhe (Dach
## über der Reiseflughöhe: Deck + ROOF_APPROACH_ABOVE). Leer = kein freier Überflug.
func _link_to_network(space: PhysicsDirectSpaceState3D, p: Vector2, from_y: float, lowest := 0.0) -> Dictionary:
	var k := _nearest_edge(p)
	if k < 0:
		return {}
	var exit := Geometry2D.get_closest_point_to_segment(p, _edge_pa[k], _edge_pb[k])
	var hop := _hop_altitude(space, p, exit, from_y, lowest)
	if hop < 0.0:
		return {}
	return {"exit": exit, "edge": k, "hop": hop}


## Überflughöhe von a nach b (x/z): ab max(Reiseflughöhe, lowest) in HOP_STEP-Stufen bis HOP_MAX (über hohen
## Türmen zwei Stufen über dem Start), bis die Säule über a (von from_y an), der waagerechte Überflug (Kugel-Cast mit
## PROBE_RADIUS) und der Abstieg über b auf die Reiseflughöhe frei sind. -1 = keine.
## GELÄNDE: Reiseflughöhe und HOP_MAX zählen über dem höchsten Punkt zwischen a und b (_terrain_top, Rand eine halbe
## Wagenlänge); ohne Gelände ist der Sockel 0.
func _hop_altitude(space: PhysicsDirectSpaceState3D, a: Vector2, b: Vector2, from_y: float, lowest := 0.0) -> float:
	var ground := _terrain_top(a, b, FOOT_HALF.y)
	var cruise := Config.SKY_CRUISE_ALTITUDE + ground
	var alt := maxf(cruise, lowest)
	var limit := maxf(HOP_MAX + ground, alt + 2.0 * HOP_STEP)
	while alt <= limit + 0.01:
		var top := alt + 3.0
		var ok := true
		if from_y < top and _ray_blocked(space, Vector3(a.x, from_y, a.y), Vector3(a.x, top, a.y)):
			ok = false
		elif _sweep_blocked(space, Vector3(a.x, alt, a.y), Vector3(b.x, alt, b.y)):
			ok = false
		elif alt > cruise + 0.01 and _ray_blocked(space, Vector3(b.x, alt + 1.0, b.y), Vector3(b.x, cruise, b.y)):
			ok = false
		if ok:
			return alt
		alt += HOP_STEP
	return -1.0


# ==============================================================================
#  LANDEPLATZ
# ==============================================================================

## Landeplatz für land_then_exit (for_exit) bzw. autoland: Aussteigen sucht am Klickziel und nimmt dort auch das
## angeklickte Dach; die tote Besatzung fliegt zur nächsten freien Bucht, notfalls auf Fläche oder Straße.
func _pick_landing(car, f: FlightState, for_exit: bool) -> Dest:
	if for_exit:
		return _find_landing(car, f, Config.SKY_LAND_SEARCH, false, true)
	var dest := _find_landing(car, f, INF, true)
	if dest == null:
		dest = _find_landing(car, f, Config.SKY_LAND_SEARCH, false)
	return dest


## Mittelpunkt der Landeplatzsuche: das KLICKZIEL des Flugs, solange der Wagen höchstens SKY_LAND_SEARCH davon
## entfernt ist (er schwebt dort oder ist fast da). Noch weit unterwegs die eigene Lage: Wer mitten im Flug
## aussteigen will, will HIER hinunter und nicht erst am Ziel.
func _search_center(f: FlightState) -> Vector2:
	if f.click_target.is_finite():
		var aim := _xz(f.click_target)
		if aim.distance_to(f.pos) <= Config.SKY_LAND_SEARCH:
			return aim
	return f.pos


## Landeplatz suchen UND die Route dorthin planen (ein Platz, zu dem kein Weg führt, zählt nicht). Reihenfolge:
## das angeklickte begehbare Dach (roofs, nur wenn um das Klickziel gesucht wird), freie Bucht, freie Fläche auf
## einem offenen Block, Straßenlandung – je Sorte nach dem Abstand zum Suchmittelpunkt. pads_only: nur Buchten,
## gesucht um die eigene Lage (Autoland). Jeder Kandidat besteht die Frei-Prüfung (_spot_clear) oder fällt weg.
func _find_landing(car, f: FlightState, reach: float, pads_only: bool, roofs := false) -> Dest:
	var center := f.pos if pads_only else _search_center(f)
	var at_click := f.click_target.is_finite() and center.distance_to(_xz(f.click_target)) < 0.01
	var space := _space()
	var figures: Array[Vector3] = []
	if space != null:
		figures = _figure_points(center, reach + FIGURE_GATHER)   # EINMAL je Suche, nicht je Kandidat
	if roofs and at_click and f.click_house and space != null:
		var roof := _find_roof(car, f, space, center, figures)
		if roof != null:
			return roof
	var order: Array = []
	for i in pads.size():
		if not _pad_free(i, car):
			continue
		var p: Vector3 = pads[i]["pos"]
		if _is_rejected(f, p):
			continue
		var d := center.distance_to(Vector2(p.x, p.z))
		if d <= reach:
			order.append([d, i])
	order.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var half := _foot_half(car)
	var tries := 0
	for entry in order:
		if tries >= PAD_TRIES:
			break
		tries += 1
		var dest := _pad_dest(int(entry[1]))
		# Die Säule der Bucht ist seit dem Bau geprüft; frei sein muss sie JETZT (Figuren, Wracks, hingestellte Deko)
		if space != null and not _spot_clear(car, space, dest.point, dest.yaw, half, dest.top, figures, []):
			continue
		if _plan(f, dest):
			return dest
	if pads_only:
		return null
	if space == null:
		return null
	var area := _find_area(car, f, space, reach, center, figures)
	if area != null:
		return area
	return _find_road(car, f, space, reach, center, figures)


## Wurde diese Stelle schon verworfen, weil er darüber zu lange warten musste (_repick)?
static func _is_rejected(f: FlightState, p: Vector3) -> bool:
	for q: Vector3 in f.rejected:
		if Vector2(q.x - p.x, q.z - p.z).length() < 1.0 and absf(q.y - p.y) < 2.0:
			return true
	return false


func _pad_dest(index: int) -> Dest:
	var pad: Dictionary = pads[index]
	var info: Dictionary = _pad_info[index]
	var p: Vector3 = pad["pos"]
	var dest := Dest.new()
	dest.kind = Kind.PAD
	dest.pad = index
	dest.point = p
	dest.ground = p.y
	dest.rest_y = p.y + PAD_TOP + SKID_CLEAR
	dest.yaw = float(pad["yaw"])
	dest.exit = info["exit"]
	dest.edge = int(info["edge"])
	dest.hop = float(info["hop"])
	dest.top = dest.hop + 2.0
	return dest


## Freie 8x8-Fläche auf einem Block mit Archetyp platz/gruen/wasser/parkplatz: Raster über das Grundstück, die
## Stellen am Suchmittelpunkt zuerst. Säule frei, Fläche frei (Gebäude-Layer), keine Figur, kein Wagen und kein
## Wrack zu nah (_clear_of_cars), kein Straßenobjekt (props.trace), auf dem NavMesh (die Agenten müssen aussteigen
## können), keine Bucht zu nah, freier Überflug zur Straße – und die Frei-Prüfung unter dem Wagen (_spot_clear).
func _find_area(car, f: FlightState, space: PhysicsDirectSpaceState3D, reach: float, center: Vector2,
		figures: Array[Vector3]) -> Dest:
	var here := center
	var spacing := Config.BLOCK_SPACING
	var inner := Config.SIDEWALK_SIZE / 2.0 - Config.SIDEWALK_SETBACK - Config.SKY_PAD_SIZE / 2.0 - 0.5
	var candidates: Array = []
	for key in _archetypes:
		if not LAND_ARCHETYPES.has(str(_archetypes[key])):
			continue
		var cell: Vector2i = key
		var block_mid := Vector2(cell.x * spacing, cell.y * spacing)
		if here.distance_to(block_mid) > reach + inner * 1.5:
			continue
		var ox := -inner
		while ox <= inner + 0.01:
			var oz := -inner
			while oz <= inner + 0.01:
				var p := block_mid + Vector2(ox, oz)
				var d := here.distance_to(p)
				if d <= reach and not _near_pad(p):
					candidates.append([d, p])
				oz += AREA_STEP
			ox += AREA_STEP
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var others := _car_points(car, here, reach + 10.0)
	var yaw := snappedf(atan2(-f.heading.x, -f.heading.z), PI / 2.0)
	var props = _traffic.get("props")
	var tries := 0
	for entry in candidates:
		if tries >= AREA_TRIES:
			break
		tries += 1
		var p: Vector2 = entry[1]
		var dest := _check_area(car, f, space, p, yaw, others, props, figures)
		if dest != null and _plan(f, dest):
			return dest
	return null


func _check_area(car, f: FlightState, space: PhysicsDirectSpaceState3D, p: Vector2, yaw: float,
		others: Array[Vector3], props, figures: Array[Vector3]) -> Dest:
	if not _clear_of_cars(others, p, CAR_GAP):
		return null
	var surface := _surface_at(space, p)
	if is_nan(surface):
		return null
	var pos := Vector3(p.x, surface, p.y)
	var size := Config.SKY_PAD_SIZE
	var half := size / 2.0 - 0.4
	var cruise := _cruise_over(p)   # GELÄNDE: über dem Boden dort (ohne: SKY_CRUISE_ALTITUDE)
	if not _column_clear(space, pos, yaw, Vector2(half, half), cruise + 3.0):
		return null
	if not _box_free(space, pos + Vector3.UP * 1.6, Vector3(size, 2.8, size), yaw, Config.LAYER_BUILDINGS | Config.LAYER_LOOSE):
		return null
	if _figure_in(space, pos + Vector3.UP * 1.1, Vector3(size, 2.2, size), yaw):
		return null
	if props != null and props.has_method("trace") and _props_in(props, pos, yaw, Vector2(size, size) / 2.0):
		return null
	if _is_rejected(f, pos):
		return null
	if _navigation != null and is_instance_valid(_navigation) and _navigation.has_method("closest_point"):
		var snap: Vector3 = _navigation.closest_point(pos)
		if snap == Vector3.ZERO or Vector2(snap.x - pos.x, snap.z - pos.z).length() > 2.5:
			return null
	var link := _link_to_network(space, p, cruise + 2.0)
	if link.is_empty():
		return null
	var hop := float(link["hop"])
	if not _spot_clear(car, space, pos, yaw, _foot_half(car), hop + 2.0, figures, []):
		return null
	var dest := Dest.new()
	dest.kind = Kind.AREA
	dest.point = pos
	dest.ground = surface
	dest.rest_y = surface + SKID_CLEAR
	dest.yaw = yaw
	dest.exit = link["exit"]
	dest.edge = int(link["edge"])
	dest.hop = hop
	dest.top = hop + 2.0
	return dest


## Liegt ein Straßenobjekt (props.gd: Bank, Tonne, Poller, Laterne ...) auf der Fläche (Mitte pos, gedreht um yaw,
## halbe Kanten half)? Je drei Strahlen längs und quer in Kniehöhe – props.trace kennt nur Strahlen.
func _props_in(props, pos: Vector3, yaw: float, half: Vector2) -> bool:
	var turn := Basis(Vector3.UP, yaw)
	var across := turn * Vector3.RIGHT
	var along := turn * Vector3.BACK
	for k: float in [-0.75, 0.0, 0.75]:
		var hit_across: Dictionary = props.trace(pos + turn * Vector3(-half.x, 0.5, k * half.y), across, half.x * 2.0)
		if not hit_across.is_empty():
			return true
		var hit_along: Dictionary = props.trace(pos + turn * Vector3(k * half.x, 0.5, -half.y), along, half.y * 2.0)
		if not hit_along.is_empty():
			return true
	return false


## Straßenlandung: mitten auf einer Geraden des Flugnetzes (mindestens ROAD_JUNCTION_GAP vom Rand der Kreuzung und
## ROAD_BEHIND_MIN hinter der Kreuzung, aus der die Spur kommt; nie auf der Skywalk-Achse), in einer der beiden
## Spuren und in deren Fahrtrichtung, die Stellen am Suchmittelpunkt zuerst. Kein Wagen (auch keiner am Bordstein
## daneben) und kein Wrack in der Nähe, kein Wagen am Bordstein kurz dahinter (ROAD_CURB_BEHIND), Säule und Fläche
## des Wagens frei, und die Frei-Prüfung unter dem Wagen (_spot_clear).
func _find_road(car, f: FlightState, space: PhysicsDirectSpaceState3D, reach: float, center: Vector2,
		figures: Array[Vector3]) -> Dest:
	var here := center
	var half_street := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0
	var margin := half_street + ROAD_JUNCTION_GAP + FOOT_HALF.y
	var candidates: Array = []
	for k in _edge_pa.size():
		if _bad_edges.has(_edge_keys[k]) or _skywalk_edge(k):
			continue
		var pa := _edge_pa[k]
		var pb := _edge_pb[k]
		if here.distance_to(Geometry2D.get_closest_point_to_segment(here, pa, pb)) > reach:
			continue
		var length := pa.distance_to(pb)
		if length < 2.0 * margin:
			continue
		var dir := (pb - pa) / length
		var right := Vector2(-dir.y, dir.x)   # rechts der Fahrtrichtung dir (Rechtsverkehr: dort liegt ihre Spur)
		var t := margin
		while t <= length - margin + 0.01:
			var c := pa + dir * t
			for side: float in [-1.0, 1.0]:
				# Rechte Spur (side +1) fährt von pa nach pb, die linke zurück: Abstand zu IHRER Herkunftskreuzung
				var behind := t if side > 0.0 else length - t
				if behind < ROAD_BEHIND_MIN:
					continue
				var lane := c + right * side * Config.LANE_OFFSET
				var d := here.distance_to(lane)
				if d <= reach:
					candidates.append([d, lane, dir * side, k])
			t += ROAD_STEP
	if candidates.is_empty():
		return null
	candidates.sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))
	var others := _car_points(car, here, reach + 10.0)
	var half := _foot_half(car)
	var tries := 0
	for entry in candidates:
		if tries >= ROAD_TRIES:
			break
		tries += 1
		var lane: Vector2 = entry[1]
		var travel: Vector2 = entry[2]
		var edge_index: int = entry[3]
		if not _clear_of_cars(others, lane, CAR_GAP + 1.0) or _curb_car_behind(others, lane, travel):
			continue
		# Säule bis über die Flughöhe der Kante (GELÄNDE: über ihrem Sockel, ohne Gelände SKY_CRUISE_ALTITUDE + 3)
		var top := Config.SKY_CRUISE_ALTITUDE + _key_floor_of(_edge_keys[edge_index]) + 3.0
		var yaw := atan2(-travel.x, -travel.y)
		var ground := _ground_at(space, lane, Terrain.height_at(lane.x, lane.y) + 5.0)
		var pos := Vector3(lane.x, ground, lane.y)
		if _is_rejected(f, pos):
			continue
		if not _column_clear(space, pos, yaw, FOOT_HALF, top):
			continue
		if not _box_free(space, pos + Vector3.UP * 1.6, Vector3(FOOT_HALF.x * 2.0, 2.8, FOOT_HALF.y * 2.0), yaw,
				Config.LAYER_BUILDINGS | Config.LAYER_LOOSE):
			continue
		if not _spot_clear(car, space, pos, yaw, half, top, figures, []):
			continue
		var dest := Dest.new()
		dest.kind = Kind.ROAD
		dest.point = pos
		dest.ground = ground
		dest.rest_y = ground + SKID_CLEAR
		dest.yaw = yaw
		dest.edge = edge_index
		dest.top = top
		if _plan(f, dest):
			return dest
	return null


## Kante längs der Skywalk-Achse (x = BLOCK_SPACING/2): Dort hängt das Deck, und an jeder Kreuzung steht ein Pfeiler.
func _skywalk_edge(k: int) -> bool:
	var pa := _edge_pa[k]
	var pb := _edge_pb[k]
	var axis := Config.BLOCK_SPACING / 2.0
	return absf(pa.x - axis) < 1.0 and absf(pb.x - axis) < 1.0


func _near_pad(p: Vector2) -> bool:
	for pad: Dictionary in pads:
		var at: Vector3 = pad["pos"]
		if Vector2(at.x - p.x, at.z - p.y).length() < Config.SKY_PAD_SIZE + 1.0:
			return true
	return false


## Wagen und Wracks im Umkreis – EINMAL je Suche (eine Schleife über traffic.cars je Klick), nicht je Kandidat.
## Je Eintrag x/z = Lage, y = halbe Länge (Wrack: 2,5 wie in traffic). Fliegende Flugwagen zählen nicht, sie sind
## oben. Abgestellte Wagen zählen mit: Neben einem Wagen am Bordstein ragten die Turbinenringe über dessen Dach.
func _car_points(car, here: Vector2, radius: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for other in _traffic.cars:
		if other == car or not is_instance_valid(other.node):
			continue
		if bool(other.flyer) and not bool(other.parked):
			continue
		var p: Vector3 = other.node.global_position
		if Vector2(p.x, p.z).distance_to(here) <= radius:
			var half: float = other.half_length
			out.append(Vector3(p.x, half, p.z))
	for wreck in _traffic.wrecks:
		if is_instance_valid(wreck) and wreck.is_inside_tree():
			var w: Vector3 = wreck.global_position
			if Vector2(w.x, w.z).distance_to(here) <= radius:
				out.append(Vector3(w.x, _wreck_half(wreck).y, w.z))
	return out


## Hält p zu allen Wagen und Wracks aus _car_points genug Abstand? Mindestens gap Mitte zu Mitte, bei langen Wagen
## FOOT_HALF.y + deren halbe Länge + 0,5 – Längsabstand, der auch Heck an Heck noch Luft lässt.
static func _clear_of_cars(others: Array[Vector3], p: Vector2, gap: float) -> bool:
	for q: Vector3 in others:
		var need := maxf(gap, FOOT_HALF.y + q.y + 0.5)
		if Vector2(q.x - p.x, q.z - p.y).length() < need:
			return false
	return true


## Steht kurz HINTER der Stelle (gegen die Fahrtrichtung travel) ein Wagen am Bordstein dieser Spur? Er führe beim
## Ausparken schräg nach vorn genau auf den gelandeten Wagen zu – und auf dem Ausparkstück gibt es kein Wenden.
static func _curb_car_behind(others: Array[Vector3], lane: Vector2, travel: Vector2) -> bool:
	var right := Vector2(-travel.y, travel.x)   # rechts der Fahrtrichtung: dort liegt der Bordstein dieser Spur
	for q: Vector3 in others:
		var rel := Vector2(q.x - lane.x, q.z - lane.y)
		var side := rel.dot(right)
		var along := rel.dot(travel)
		if side > 1.5 and side < 4.5 and along < 0.0 and along > -ROAD_CURB_BEHIND:
			return true
	return false


# ==============================================================================
#  DACHLANDUNG
# ==============================================================================

## Das begehbare Dach am Klickziel (nur nach einem Klick auf ein Haus, f.click_house): Häuser mit Dachzugang, deren
## Grundriss höchstens ROOF_CLICK_MARGIN neben dem Klickziel liegt (interiors.roofs_near), das angeklickte zuerst
## (Grundrissabstand 0), dann die Nachbarn nach Abstand – ist das angeklickte belegt, steht der Trupp auf dem
## Nachbardach statt auf einer Bucht ums Eck. Je Dach die Deckmitte (dort liegt der Landekreis),
## dann Versätze entlang der längeren Deckachse. Das Dach wird dafür gebaut (roof_landing_info, siehe Kopfkommentar)
## – darum höchstens ROOF_TRIES Häuser, und nur hier, bei einem Klick.
func _find_roof(car, f: FlightState, space: PhysicsDirectSpaceState3D, center: Vector2, figures: Array[Vector3]) -> Dest:
	if interiors == null or not is_instance_valid(interiors) or not interiors.has_method("roofs_near"):
		return null
	var order: Array = []
	for entry in interiors.roofs_near(Vector3(center.x, 0.0, center.y), ROOF_CLICK_MARGIN):
		var body: Node3D = entry.body
		var at := body.global_position
		var size: Vector3 = entry.size
		# Zuerst nach dem Abstand zum GRUNDRISS (0 = das angeklickte Haus), erst dann zur Mitte: Nach der Mitte
		# allein käme am Rand eines großen Hauses ein kleiner Nachbar zuerst, dessen Mitte näher liegt.
		var gap := Vector2(maxf(absf(center.x - at.x) - size.x / 2.0, 0.0),
			maxf(absf(center.y - at.z) - size.z / 2.0, 0.0)).length()
		order.append([snappedf(gap, 0.5), Vector2(at.x, at.z).distance_to(center), entry])
	order.sort_custom(func(a, b) -> bool:
		return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and float(a[1]) < float(b[1])))
	var half := _foot_half(car)
	var tries := 0
	for item: Array in order:
		if tries >= ROOF_TRIES:
			break
		tries += 1
		var info: Dictionary = interiors.roof_landing_info(item[2])
		if info.is_empty():
			continue
		var layout := _roof_spots(info, half, f.heading)
		if layout.is_empty():
			continue   # der Wagen passt nicht aufs Deck
		var yaw: float = layout["yaw"]
		var deck_y: float = info["deck_y"]
		# EINMAL je Dach, nicht je Stelle (und _dest_clear nimmt sie über dest.boxes wieder)
		var boxes: Array[AABB] = []
		var raised: Array[AABB] = []
		_roof_boxes(info["roots"], deck_y, boxes, raised)
		var crown := _crown(raised, info, half.length())
		var spots: Array[Vector3] = []
		spots.assign(layout["spots"])
		for spot: Vector3 in spots:
			var dest := _check_roof(car, f, space, info, boxes, crown, spot, yaw, half, figures)
			if dest != null and _plan(f, dest):
				return dest
	return null


## Stellen auf einem Deck: {"yaw": Ausrichtung, "spots": Array[Vector3] (Deckmitte zuerst, dann je ROOF_STEP
## entlang der längeren Achse abwechselnd hin und her, zuletzt – wo Platz ist – quer dazu)} – leer, wenn die
## Grundfläche (half) nicht aufs Deck passt. Quer auch, weil building_builder den Antennenmast eines begehbaren
## Dachs zur Deckmitte rückt: Auf einem breiten Deck steht der Wagen dann eben neben ihm.
## Die Nase zeigt entlang der längeren Achse, in die Richtung, die dem Kurs näher liegt (weniger Drehen im Sinkflug).
static func _roof_spots(info: Dictionary, half: Vector2, heading: Vector3) -> Dictionary:
	var deck: Vector2 = info["half"]
	var center: Vector3 = info["center"]
	var along_x := deck.x >= deck.y
	var long_half := deck.x if along_x else deck.y
	var short_half := deck.y if along_x else deck.x
	if half.x > short_half or half.y > long_half:
		return {}
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var side := Vector3.BACK if along_x else Vector3.RIGHT
	var nose := axis if heading.dot(axis) >= 0.0 else -axis
	var spots: Array[Vector3] = [center]
	for pass_axis: Vector3 in [axis, side]:
		var room := (long_half - half.y) if pass_axis == axis else (short_half - half.x)
		for k in range(1, ROOF_OFFSETS + 1):
			var d := ROOF_STEP * float(k)
			if d > room + 0.01:
				break
			spots.append(center + pass_axis * d)
			spots.append(center - pass_axis * d)
	return {"yaw": atan2(-nose.x, -nose.z), "spots": spots}


## Eine Stelle auf dem Deck prüfen, billig zuerst: schon verworfen, vor der Aufzugstür (LIFT_KEEP), Szenenbaum des
## Dachs (_roof_flat), freier Überflug vom Netz (Höhe siehe Kopfkommentar), Kollision (Säule bis zur Überflughöhe,
## Kasten über dem Deck samt Brüstungs-Layer), dann die Frei-Prüfung. Die Kufen stehen auf dem höchsten Flachen
## darunter (Landekreis) – mindestens so hoch wie auf einer Bucht.
## Überflughöhe: Wagenunterkante mindestens ROOF_APPROACH_ABOVE über dem Deck UND CROWN_CLEAR über dem Höchsten, was
## darauf steht (crown, _crown: Antennenbündel auf dem Aufzugsdeckel bis Deck + 7,4, Mastgruppe bis + 8,45, der
## obere Leuchtring). Der Kugel-Cast des Überflugs sieht nur Kollision – Antennen und Masten haben keine.
func _check_roof(car, f: FlightState, space: PhysicsDirectSpaceState3D, info: Dictionary, boxes: Array[AABB],
		crown: float, pos: Vector3, yaw: float, half: Vector2, figures: Array[Vector3]) -> Dest:
	if _is_rejected(f, pos):
		return null
	var lift: Vector3 = info["lift"]
	if lift.is_finite() and _in_rect(Vector2(lift.x, lift.z), _xz(pos), yaw, half + Vector2.ONE * LIFT_KEEP):
		return null
	# Zentrale: Radarfuß, Dachposten und Hack-Standplatz (roof_landing_info "keep", Kreise x, z, Radius)
	for keep: Vector3 in info.get("keep", []):
		if _in_rect(Vector2(keep.x, keep.y), _xz(pos), yaw, half + Vector2.ONE * keep.z):
			return null
	var flat := _roof_flat(boxes, pos, yaw, half)
	if is_nan(flat):
		return null
	var above := maxf(pos.y + ROOF_APPROACH_ABOVE, crown + CROWN_CLEAR)
	var link := _link_to_network(space, _xz(pos), pos.y + 0.3, above + BODY_MID)
	if link.is_empty():
		return null
	var hop := float(link["hop"])
	var top := hop + 2.0
	if not _column_clear(space, pos, yaw, half, top):
		return null
	# Etwas kleiner als die Grundfläche: Sie darf bis an die Innenkante der Brüstung reichen, ohne sie zu berühren
	if not _box_free(space, pos + Vector3.UP * 1.6, Vector3(half.x * 2.0 - 0.1, 2.8, half.y * 2.0 - 0.1), yaw,
			Config.LAYER_BUILDINGS | Config.LAYER_RAILING | Config.LAYER_LOOSE):
		return null
	var roots: Array = info["roots"]
	# WAHRZEICHEN-ZENTRALE (building_interiors._spec_landing_info): Die Sammel-Meshes des Bauwerks umfassen den ganzen
	# Kern und stehen deshalb nicht in roots, sondern in "skip" – die Deko-Abfrage soll sie nicht als Hindernis zählen.
	var skip: Array = info.get("skip", roots)
	if not _spot_clear(car, space, pos, yaw, half, top, figures, skip):
		return null
	var dest := Dest.new()
	dest.kind = Kind.ROOF
	dest.point = pos
	dest.ground = pos.y
	dest.rest_y = maxf(pos.y + PAD_TOP, flat) + SKID_CLEAR
	# Landefläche über dem Deck (Hubschrauberplatz mit Randfeuern, "rest" der ROOF SPEC): die Kufen stehen darauf
	var rest := float(info.get("rest", 0.0))
	if rest > 0.0:
		dest.rest_y = maxf(dest.rest_y, pos.y + rest + SKID_CLEAR)
	dest.yaw = yaw
	dest.exit = link["exit"]
	dest.edge = int(link["edge"])
	dest.hop = hop
	dest.top = top
	dest.roof = info["entry"]
	dest.roof_level = int(info["level"])
	dest.roots = skip   # die Nachprüfung im Sinkflug (_dest_clear) überspringt dieselben Teilbäume
	dest.boxes = boxes
	return dest


## Alles, was im Szenenbaum der Wurzeln (Gebäudekörper, verbundene Aufbauten, das Deck) über dem Deck steht: je
## MeshInstance3D seine AABB, je MultiMeshInstance3D die AABB JEDER Instanz (eine Kübelreihe ist kein Riegel über
## das Deck), alles in globaler Transformation – das Muster von Rooftop._scan. Unabhängig von der Sichtbarkeit: Das
## Deck ist beim Prüfen noch unsichtbar, steht aber genau dort, sobald jemand oben ist. Headless fehlen die
## MultiMesh-Instanzen (Einheitsmatrizen, siehe Kopfkommentar) – dort prüfen Kollision und Figuren allein.
## boxes: was unter dem Wagen stören kann (_keep_box); raised: ALLES über dem Deck, auch Ringe und Hologramme hoch
## oben – daraus die Höhe des Überflugs (_crown). Lichtkegel zählen in keiner der beiden Listen.
func _roof_boxes(roots: Array, deck_y: float, boxes: Array[AABB], raised: Array[AABB]) -> void:
	for root in roots:
		if is_instance_valid(root) and root is Node:
			_collect_boxes(root, deck_y, boxes, raised)


func _collect_boxes(node: Node, deck_y: float, boxes: Array[AABB], raised: Array[AABB]) -> void:
	for child in node.get_children():
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			_keep_box(mesh_instance.global_transform * mesh_instance.get_aabb(), deck_y, _solid_top(mesh_instance, deck_y, INF),
				boxes, raised)
		var multi := child as MultiMeshInstance3D
		if multi != null and not _headless and multi.multimesh != null and multi.multimesh.mesh != null:
			var part: AABB = multi.multimesh.mesh.get_aabb()
			var xform := multi.global_transform
			var solid := _solid_top(multi, deck_y, INF)
			for i in multi.multimesh.instance_count:
				_keep_box((xform * multi.multimesh.get_instance_transform(i)) * part, deck_y, solid, boxes, raised)
		_collect_boxes(child, deck_y, boxes, raised)


## Nur was über das Deck hinausragt; die Dachplatte selbst endet genau auf ihm (SURFACE_EPS). In boxes nur, was
## unter solid anfängt (_solid_top: Hologramme und Leuchtringe über Kopfhöhe zählen nicht), in raised alles außer
## Licht ohne Körper (solid = -INF).
static func _keep_box(box: AABB, deck_y: float, solid: float, boxes: Array[AABB], raised: Array[AABB]) -> void:
	if box.end.y <= deck_y + SURFACE_EPS or solid == -INF:
		return
	raised.append(box)
	if box.position.y < solid:
		boxes.append(box)


## Höchste Oberkante über dem Deck (info aus roof_landing_info) samt einem Rand reach um dessen Innenmaß – bis
## dahin reicht der Wagen, wenn er über der Brüstung hereinschwebt. Bewusst das ganze Deck statt nur der Linie zum
## Anschlusspunkt: eine Zahl je Dach, und höchstens ein paar Meter mehr Sinkflug. Was weiter weg steht (ein
## verbundener Turm neben dem Sockeldach), zählt nicht – das hat Kollision und sieht der Kugel-Cast des Überflugs.
## Ohne Aufbauten das Deck selbst.
static func _crown(raised: Array[AABB], info: Dictionary, reach: float) -> float:
	var deck_y: float = info["deck_y"]
	var center: Vector3 = info["center"]
	var deck: Vector2 = info["half"]
	var c := Vector2(center.x, center.z)
	var grown := deck + Vector2.ONE * reach
	var crown := deck_y
	for box: AABB in raised:
		if box.end.y <= crown:
			continue
		var mid := box.get_center()
		if _boxes_overlap(c, Vector2(1.0, 0.0), Vector2(0.0, 1.0), grown, Vector2(mid.x, mid.z), Vector2(1.0, 0.0),
				Vector2(0.0, 1.0), Vector2(box.size.x, box.size.z) / 2.0):
			crown = box.end.y
	return crown


## Bis zu welcher Höhe zählt node als Hindernis? top – außer bei einem HOLOGRAMM (hologram.gdshader, Licht ohne
## Körper) und einem schwebenden RING (TorusMesh ohne Kollision): Die zählen nur, wenn sie unter floor_y +
## HOLO_CLEAR anfangen, also dort, wo der Wagen steht. Darüber sinkt er hindurch und steht darunter, wie ein Agent
## unter den Ringen. Gemeint sind die Ringe über den Turmdächern – tower_dressing._holo (5 und 6,4 m über dem
## Dach), advertising_builder._holo_rings (ab 3,6 m) – und die Logos der Dachprojektoren. Alle schweben mit
## Absicht über Rooftop.HEAD_ROOM: „für die Dachnavigation existieren sie nicht“. Ihr Kasten reicht aber über
## Dachmitte und Versätze (ein Ring ist innen hohl, seine AABB nicht): So gezählt waren 44 von 98 begehbaren
## Dächern landbar und 10 der 28 mit Deck über 25 m, so 79 und 25 (gemessen headless, ohne MultiMesh-Instanzen).
## Preis: Im Sinkflug gleitet der Wagen durch einen Ring, der kleiner ist als er. Ein fester Körper über dem Deck
## (Tafel auf Stelzen, Aufzugsdeckel) zählt weiter voll – nur Ringe sind hohl.
## LICHTKEGEL (light_beam.gdshader: Suchscheinwerfer, Flutlicht, Strahlen der Wahrzeichen) zählen NIE (-INF): Ein
## 90-m-Kegel, 55–70° gekippt und schwenkend, hat eine Welt-AABB von bis zu 50 x 85 x 50 m und sperrte sonst
## Straßenstellen, Eckdächer und Buchten an der ganzen Kreuzung – im Sinkflug sogar immer wieder neu.
static func _solid_top(node: GeometryInstance3D, floor_y: float, top: float) -> float:
	var mat := node.material_override as ShaderMaterial
	if mat != null and mat.shader == LIGHT_BEAM_SHADER:
		return -INF
	if mat != null and mat.shader == HOLOGRAM_SHADER:
		return minf(top, floor_y + HOLO_CLEAR)
	var mesh_instance := node as MeshInstance3D
	var multi := node as MultiMeshInstance3D
	if (mesh_instance != null and MeshLod.source(mesh_instance.mesh) is TorusMesh) \
			or (multi != null and multi.multimesh != null and MeshLod.source(multi.multimesh.mesh) is TorusMesh):
		return minf(top, floor_y + HOLO_CLEAR)
	return top


## Grundfläche eines auf dem Dach stehenden Wagens bei building_interiors als belegt melden (keep_clear), sonst –
## f.roof leer – wieder freigeben. Ohne das stellte floor_life beim Ankommen der Agenten (floor_changed) einen
## Dachbewohner mitten in den Wagen: free_spots kennt keine Autos.
func _mark_roof(car, f: FlightState) -> void:
	if interiors == null or not is_instance_valid(interiors) or not interiors.has_method("keep_clear"):
		return
	var id: int = car.get_instance_id()
	if f.roof == null:
		interiors.release_clear(id)
		return
	var half := _foot_half(car)
	var ext := Vector2(absf(cos(f.yaw)) * half.x + absf(sin(f.yaw)) * half.y,
		absf(sin(f.yaw)) * half.x + absf(cos(f.yaw)) * half.y)
	interiors.keep_clear(id, f.roof, f.roof_level, Rect2(f.pos - ext, ext * 2.0))


## Höchste Oberkante des Flachen unter der Grundfläche (Deck, Belag, Landekreis) – NAN, wenn dort etwas über
## ROOF_FLAT steht (Bank, Kübel, Antennenmast, Lüfter, Aufzugshaus, Tafel auf Stelzen ...).
static func _roof_flat(boxes: Array[AABB], pos: Vector3, yaw: float, half: Vector2) -> float:
	var c := Vector2(pos.x, pos.z)
	var u := Vector2(cos(yaw), -sin(yaw))
	var v := Vector2(sin(yaw), cos(yaw))
	var flat := pos.y
	for box: AABB in boxes:
		var mid := box.get_center()
		if not _boxes_overlap(c, u, v, half, Vector2(mid.x, mid.z), Vector2(1.0, 0.0), Vector2(0.0, 1.0),
				Vector2(box.size.x, box.size.z) / 2.0):
			continue
		if box.end.y > pos.y + ROOF_FLAT:
			return NAN
		flat = maxf(flat, box.end.y)
	return flat


## Ein Haus ist eingestürzt (building_interiors.building_removed). Flugwagen auf seinem Dach verlieren den Boden
## unter den Kufen und stürzen ab – sonst schwebten sie über dem Schutt. Die INSASSEN kommen vorher heraus (Signal
## roof_lost, vehicle_control setzt sie vor die Tür): dieselbe Regel wie für jeden, der neben dem Wagen auf dem Deck
## steht (remove_building -> _outside_spot). Sonst stürbe sicher, wer im stehenden Wagen sitzt, während der daneben
## unverletzt auf dem Gehweg steht – der Absturz tötet alle Insassen (traffic._kill_crash_victims). Der leere Wagen
## fällt, und sein Wrack gehört auf den Boden, nicht auf das versinkende Deck (roof_fell, _crash_step).
## Ein Anflug auf dieses Dach nimmt den nächsten Kandidaten oder schwebt.
func _on_building_removed(body: Node3D) -> void:
	for car in flyers.duplicate():
		var f := _state_of(car)
		if f == null or f.impacted or f.state == State.CRASH or not is_instance_valid(car.node):
			continue
		if f.state == State.LANDED and f.roof != null and f.roof.body == body:
			roof_lost.emit(car, f.roof)   # solange roof_of das Dach noch liefert
			f.roof = null
			f.roof_level = -1
			f.roof_fell = true
			_mark_roof(car, f)
			_traffic.set_parked(car, false)   # in der Luft: traffic ruft step, destroy_car lässt ihn fallen
			f.state = State.HOVER
			_traffic.destroy_car(car)
		elif (f.state == State.APPROACH or f.state == State.DESCEND) and f.dest != null \
				and f.dest.kind == Kind.ROOF and f.dest.roof != null and f.dest.roof.body == body:
			if not _repick(car, f):
				_drop_landing(car, f, f.dest)
				_enter_hover(f, Vector3(f.pos.x, f.alt, f.pos.y))
				flight_message.emit("LANDING PAD COLLAPSED – HOVERING", true)


# ==============================================================================
#  FREI-PRÜFUNG UNTER DEM WAGEN
# ==============================================================================

## Halbe Grundfläche für die Frei-Prüfung: Breite und Länge aus VehicleBuilder.TYPES (traffic.spawn_flyer legt sie
## als half_width/half_length ab) plus FOOT_MARGIN ringsum – FOOT_HALF je Wagentyp statt fest.
static func _foot_half(car) -> Vector2:
	return Vector2(float(car.half_width) + FOOT_MARGIN, float(car.half_length) + FOOT_MARGIN)


## Ist die Säule über der Standfläche (Mitte pos, y = Boden bzw. Deck, gedreht um yaw, halbe Grundfläche half) von
## pos.y + FLAT_TOP bis top frei von allem, was KEINE Kollision hat? Figuren (Kasten auf LAYER_AGENTS und die
## gesammelten Punkte), Wagen, Flugwagen und Wracks, Straßenobjekte, Deko. Die Kollision (Säule, Kasten) prüft jede
## Sorte selbst. skip: Teilbäume, die schon anders geprüft sind (Dach: _roof_boxes) – ihre Meshes zählt die
## Deko-Abfrage nicht noch einmal (sie kennt ROOF_FLAT nicht und hielte den Landekreis für ein Hindernis).
func _spot_clear(car, space: PhysicsDirectSpaceState3D, pos: Vector3, yaw: float, half: Vector2, top: float,
		figures: Array[Vector3], skip: Array) -> bool:
	if _figure_in(space, pos + Vector3.UP * 1.2, Vector3(half.x * 2.0, 2.2, half.y * 2.0), yaw):
		return false
	if _figure_at(figures, pos, yaw, half):
		return false
	if _vehicle_in(car, pos, yaw, half, top, false):
		return false
	var props = _traffic.get("props")
	if props != null and props.has_method("trace") and _props_in(props, pos, yaw, half):
		return false
	return not _deco_in(car, pos, yaw, half, top, skip)


## Figuren um center (x/z), EINMAL je Suche: Trupp (nicht im Wagen, nicht im Aufzug), Passanten und Leichen. Die
## Shape-Abfrage allein sieht Liegende und Tote nicht (Kollision aus) und ruhende Passanten auch nicht (process_mode
## aus nimmt sie aus dem Physikraum) – ein Posten auf dem Dach, weit weg von der Kamera, schläft womöglich.
func _figure_points(center: Vector2, radius: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _squad != null and is_instance_valid(_squad):
		for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
			if is_instance_valid(agent) and agent.in_vehicle == null and not bool(agent.displaced):
				_add_point(out, agent.global_position, center, radius)
	if crowd != null and is_instance_valid(crowd):
		for list: Array in [crowd.pedestrians, crowd.corpses]:
			for person in list:
				if is_instance_valid(person) and person.in_vehicle == null and not bool(person.displaced):
					_add_point(out, person.global_position, center, radius)
	return out


static func _add_point(out: Array[Vector3], p: Vector3, center: Vector2, radius: float) -> void:
	if Vector2(p.x, p.z).distance_to(center) <= radius:
		out.append(p)


## Liegt einer der Figurenpunkte in der Grundfläche (plus FIGURE_RADIUS) und auf der Höhe der Standfläche?
static func _figure_at(figures: Array[Vector3], pos: Vector3, yaw: float, half: Vector2) -> bool:
	var grown := half + Vector2.ONE * FIGURE_RADIUS
	for p: Vector3 in figures:
		if p.y < pos.y - 1.0 or p.y > pos.y + 2.5:
			continue
		if _in_rect(Vector2(p.x, p.z), Vector2(pos.x, pos.z), yaw, grown):
			return true
	return false


## Liegt p (x/z) im Rechteck um c, gedreht um yaw, mit den halben Kanten half (x = quer, y = längs)?
static func _in_rect(p: Vector2, c: Vector2, yaw: float, half: Vector2) -> bool:
	var d := p - c
	var across := d.dot(Vector2(cos(yaw), -sin(yaw)))
	var along := d.dot(Vector2(sin(yaw), cos(yaw)))
	return absf(across) <= half.x and absf(along) <= half.y


## Wagen, Flugwagen oder Wrack in der Säule über der Standfläche: Grundflächen überlappen, und der Wagen steht
## zwischen knapp unter dem Boden und top – ein Wagen auf der Straße unter einem Dach zählt so nicht. moving_only
## (Sinkflug, alle PROBE_TICK): nur fahrende und fliegende; Abgestellte rühren sich nicht, die prüfte die Wahl.
## Wracks immer – eins kann jederzeit neu entstehen.
func _vehicle_in(car, pos: Vector3, yaw: float, half: Vector2, top: float, moving_only: bool) -> bool:
	var c := _xz(pos)
	var u := Vector2(cos(yaw), -sin(yaw))
	var v := Vector2(sin(yaw), cos(yaw))
	var list: Array = _traffic.awake if moving_only else _traffic.cars
	for other in list:
		if other != car and _car_hits(other, c, u, v, half, pos.y, top):
			return true
	if moving_only:
		for other in flyers:
			if other != car and not bool(other.parked) and _car_hits(other, c, u, v, half, pos.y, top):
				return true
	for wreck in _traffic.wrecks:
		if is_instance_valid(wreck) and wreck.is_inside_tree() and _node_hits(wreck, _wreck_half(wreck), c, u, v, half, pos.y, top):
			return true
	# Fremde Spursperren (traffic.add_lane_block: gelandete Flugstreife mit Besatzung, 2026-10-21) – wie ein Wrack immer, sie
	# können jederzeit neu entstehen. Die Karosserie selbst (block_src) gibt Lage und Drehung.
	if _traffic.has_method("extra_lane_blocks"):
		for block in _traffic.extra_lane_blocks():
			var body = block.block_src
			if body != null and is_instance_valid(body) and (body as Node3D).is_inside_tree() \
					and _node_hits(body, Vector2(float(block.half_width), float(block.half_length)), c, u, v, half, pos.y, top):
				return true
	return false


func _car_hits(other, c: Vector2, u: Vector2, v: Vector2, half: Vector2, floor_y: float, top: float) -> bool:
	if not is_instance_valid(other.node):
		return false
	var other_half := Vector2(float(other.half_width), float(other.half_length))
	return _node_hits(other.node, other_half, c, u, v, half, floor_y, top)


## Grundfläche eines Wagenknotens (halbe Breite/Länge other_half, Lage und Drehung aus seiner Transformation) in
## der Säule über der Standfläche (Mitte c, Achsen u/v, half)?
static func _node_hits(node: Node3D, other_half: Vector2, c: Vector2, u: Vector2, v: Vector2, half: Vector2,
		floor_y: float, top: float) -> bool:
	var xform := node.global_transform
	var p := xform.origin
	if p.y < floor_y - 1.5 or p.y > top:
		return false
	var ou := Vector2(xform.basis.x.x, xform.basis.x.z).normalized()
	var ov := Vector2(xform.basis.z.x, xform.basis.z.z).normalized()
	return _boxes_overlap(c, u, v, half, Vector2(p.x, p.z), ou, ov, other_half)


## Überlappen sich zwei gedrehte Rechtecke in x/z? Je Rechteck Mitte, zwei Einheitsachsen und die halben Kanten
## entlang dieser Achsen (Trennachsen-Test über alle vier Achsen). Berühren zählt nicht als Überlappen.
static func _boxes_overlap(c1: Vector2, u1: Vector2, v1: Vector2, h1: Vector2, c2: Vector2, u2: Vector2, v2: Vector2,
		h2: Vector2) -> bool:
	var d := c2 - c1
	for axis: Vector2 in [u1, v1, u2, v2]:
		var r1 := h1.x * absf(u1.dot(axis)) + h1.y * absf(v1.dot(axis))
		var r2 := h2.x * absf(u2.dot(axis)) + h2.y * absf(v2.dot(axis))
		if absf(d.dot(axis)) >= r1 + r2 - 0.01:
			return false
	return true


## DEKO OHNE KOLLISION (Bänke, Kübel, Masten, Schilder, Bewuchs, hingelegte Waffen): RenderingServer.
## instances_cull_aabb liefert die Instanzen, deren AABB die Säule schneidet. Gezählt werden nur sichtbare
## MeshInstance3D und MultiMeshInstance3D (keine Partikel, Nebel, Decals, Lichter), nicht die eigenen Knoten (der
## Wagen, die Buchten am Leitstand) und nicht skip, nichts Flaches (Oberkante unter pos.y + FLAT_TOP, auf dem
## Gehweg unter dessen Oberkante + FLAT_TOP, siehe _box_hits), bei einem MultiMesh jede Instanz einzeln. NUR MIT
## FENSTER: Headless liefert der Dummy-Renderer nichts und MultiMesh-Transforms als Einheitsmatrizen – dann entfällt
## die Abfrage, die übrigen Prüfungen tragen allein.
## NICHT gezählt werden Overlays und Licht, deren AABB mit dem Ding darin nichts zu tun hat: alles, was in
## Weltkoordinaten gebaut ist (top_level – Wegelinien der Agenten aus agent_paths, deren AABB den ganzen Restweg
## umfasst, Zielfernrohr-Laser, Effektmeshes), jedes ImmediateMesh, Lichtlachen (Gruppe light_pools) und
## Lichtkegel (_solid_top). Sonst sperrte ein Agent, der über die Straße läuft, jede Stelle im Rechteck seines Wegs.
func _deco_in(car, pos: Vector3, yaw: float, half: Vector2, top: float, skip: Array) -> bool:
	if _headless or not is_inside_tree():
		return false
	var world := get_world_3d()
	if world == null:
		return false
	var low := pos.y + FLAT_TOP
	var reach := half.length()
	var query := AABB(Vector3(pos.x - reach, low, pos.z - reach), Vector3(2.0 * reach, maxf(top - low, 0.5), 2.0 * reach))
	var c := _xz(pos)
	var u := Vector2(cos(yaw), -sin(yaw))
	var v := Vector2(sin(yaw), cos(yaw))
	for id: int in RenderingServer.instances_cull_aabb(query, world.scenario):
		var node := instance_from_id(id) as GeometryInstance3D
		if node == null or node.top_level or not node.is_inside_tree() or not node.is_visible_in_tree():
			continue
		if node.is_in_group("light_pools") or _own_node(car, node, skip):
			continue
		var solid := _solid_top(node, pos.y, top)
		if solid <= low:
			continue   # Licht ohne Körper
		var multi := node as MultiMeshInstance3D
		if multi != null:
			# Loser Straßenmüll (props.gd) verschiebt seine Instanzen – das Zellenraster in _mm_grid kennt nur die
			# Ursprungsplätze. Ihn findet _box_free über Config.LAYER_LOOSE genau, verschoben und schlafend.
			if multi.is_in_group("clutter") and LOOSE_CLUTTER.has(String(multi.get_meta("kind", ""))):
				continue
			if _multimesh_hits(multi, c, u, v, half, low, solid):
				return true
			continue
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null or mesh_instance.mesh is ImmediateMesh:
			continue   # Partikel, Label, Sprite, Linien: keine Deko, die unter einem Wagen stünde
		if _box_hits(mesh_instance.global_transform * mesh_instance.get_aabb(), c, u, v, half, low, solid):
			return true
	return false


## Gehört node zum eigenen Wagen, zum Leitstand (Buchten) oder zu einem der schon geprüften Teilbäume?
func _own_node(car, node: Node, skip: Array) -> bool:
	var own = car.node
	if is_instance_valid(own) and (node == own or (own as Node).is_ancestor_of(node)):
		return true
	if is_ancestor_of(node):
		return true
	for root in skip:
		if is_instance_valid(root) and root is Node and (node == root or (root as Node).is_ancestor_of(node)):
			return true
	return false


## Schneidet eine Welt-AABB die Säule? Oberkante über low, Unterkante unter top, Grundriss überlappt.
## FLACHES AUF DEM GEHWEG zählt nicht: Bei einer Straßenlandung ist low die Fahrbahn + FLAT_TOP, die Grundfläche samt
## FOOT_MARGIN reicht aber gut einen halben Meter über den Bordstein (Spur 1,5 + halbe Breite 1,63 + 0,5 > 3,0). Was
## auf Gehweghöhe liegt und nicht höher als FLAT_TOP darüber reicht (Lichtlache vor dem Schaufenster, Kontaktschatten
## eines Passanten, Deckel), ist dort genauso flach wie auf der Fahrbahn. Eine hingelegte Waffe auf dem Gehweg
## (Leuchtring plus Modell, zusammen höher) zählt weiter.
static func _box_hits(box: AABB, c: Vector2, u: Vector2, v: Vector2, half: Vector2, low: float, top: float) -> bool:
	if box.end.y <= low or box.position.y >= top:
		return false
	var curb := low - FLAT_TOP + Config.SIDEWALK_HEIGHT
	if box.position.y >= curb - 0.02 and box.end.y <= curb + FLAT_TOP:
		return false
	var mid := box.get_center()
	return _boxes_overlap(c, u, v, half, Vector2(mid.x, mid.z), Vector2(1.0, 0.0), Vector2(0.0, 1.0),
		Vector2(box.size.x, box.size.z) / 2.0)


## MultiMesh JE INSTANZ. Vorab ein billiger Abstandstest im Raum des MultiMesh: Die Straßen-Clutter-Felder haben je
## Hunderte Instanzen über die ganze Stadt, und genau prüfen muss man nur die paar in der Nähe. Ab MM_GRID_MIN
## Instanzen kommen die Kandidaten aus einem gemerkten Zellenraster (_mm_grid) statt aus einer Schleife über alle:
## Das Clutter sind vier Felder mit zusammen rund 1.900 Instanzen, deren AABB jede Abfrage trifft – je Klick bis zu
## 60 Kandidaten, das waren über 100.000 Schleifendurchläufe in GDScript.
## Ein MultiMesh aus einer EBENE (Kontaktschatten: ein PlaneMesh je Figur, jedes Bild neu gesetzt) bleibt ganz
## außen vor – flach ist jede seiner Instanzen. Versteckte Instanzen (props: auf 0,0001 geschrumpft) zählen nicht:
## Ihr Kasten der Größe null läge sonst mitten in der Säule.
func _multimesh_hits(multi: MultiMeshInstance3D, c: Vector2, u: Vector2, v: Vector2, half: Vector2, low: float,
		top: float) -> bool:
	var mm := multi.multimesh
	if mm == null or mm.mesh == null:
		return false
	var part: AABB = mm.mesh.get_aabb()
	var xform := multi.global_transform
	var stretch := xform.basis.get_scale()
	if part.size.y * stretch.y < 0.001:
		return false
	var count := mm.instance_count
	if mm.visible_instance_count >= 0:
		count = mini(count, mm.visible_instance_count)
	var shrink := maxf(minf(stretch.x, minf(stretch.y, stretch.z)), 0.01)
	var local := xform.affine_inverse() * Vector3(c.x, (low + top) / 2.0, c.y)
	# Instanzen dürfen skaliert sein (Kronen, Kübel): großzügig vorsortieren, genau prüft _box_hits
	var reach := (half.length() + 2.0 * (part.get_center().length() + part.size.length() / 2.0)) / shrink
	var x0 := floori((local.x - reach) / MM_GRID_CELL)
	var x1 := floori((local.x + reach) / MM_GRID_CELL)
	var z0 := floori((local.z - reach) / MM_GRID_CELL)
	var z1 := floori((local.z + reach) / MM_GRID_CELL)
	if mm.instance_count < MM_GRID_MIN or (x1 - x0 + 1) * (z1 - z0 + 1) > count:
		for i in count:
			if _instance_hits(mm, i, xform, part, local, reach, c, u, v, half, low, top):
				return true
		return false
	var cells: Dictionary = _mm_grid(multi, mm)["cells"]
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var key := Vector2i(gx, gz)
			if not cells.has(key):
				continue
			var list: Array = cells[key]
			for i: int in list:
				if i < count and _instance_hits(mm, i, xform, part, local, reach, c, u, v, half, low, top):
					return true
	return false


static func _instance_hits(mm: MultiMesh, i: int, xform: Transform3D, part: AABB, local: Vector3, reach: float,
		c: Vector2, u: Vector2, v: Vector2, half: Vector2, low: float, top: float) -> bool:
	var t := mm.get_instance_transform(i)
	if absf(t.origin.x - local.x) > reach or absf(t.origin.z - local.z) > reach:
		return false
	if t.basis.x.length_squared() < 1.0e-6:
		return false   # versteckt
	return _box_hits((xform * t) * part, c, u, v, half, low, top)


## Zellenraster eines MultiMesh: Instanz-Indizes je Zelle von MM_GRID_CELL (x/z im Raum des MultiMesh), einmal
## gebaut und je Knoten gemerkt. Es gilt, solange instance_count und die Ressource bleiben: Die Stadt verschiebt
## keine Instanz (props versteckt sie an Ort und Stelle), bewegt werden nur Kontaktschatten (Ebene, fallen vorher
## heraus) und Staubwolken (vergehen nach Sekunden) – und geprüft wird ohnehin die AKTUELLE Transformation.
func _mm_grid(multi: MultiMeshInstance3D, mm: MultiMesh) -> Dictionary:
	var id := multi.get_instance_id()
	if _mm_grids.has(id):
		var known: Dictionary = _mm_grids[id]
		if int(known["count"]) == mm.instance_count and known["mm"] == mm:
			return known
	if _mm_grids.size() >= MM_GRID_KEEP:
		_mm_grids.clear()
	var cells := {}
	for i in mm.instance_count:
		var o := mm.get_instance_transform(i).origin
		var key := Vector2i(floori(o.x / MM_GRID_CELL), floori(o.z / MM_GRID_CELL))
		if not cells.has(key):
			cells[key] = []
		var list: Array = cells[key]
		list.append(i)
	var grid := {"count": mm.instance_count, "mm": mm, "cells": cells}
	_mm_grids[id] = grid
	return grid


## Die volle Frei-Prüfung noch einmal, jetzt in Haltehöhe (_probe_landing): Seit der Wahl kann sich unten etwas
## eingefunden haben, das sich nicht von selbst wieder wegbewegt – ein Wrack, ein abgestellter Wagen, eine
## Leiche, eine hingeworfene Waffe, ein Posten auf dem Dach. Figuren sammelt sie dafür frisch, nur um die Stelle.
## Die Kästen des Dachs (dest.boxes) stammen von der Wahl: Unter den Wurzeln kommt im Sinkflug nichts hinzu –
## Figuren, Waffen und Wracks hängen anderswo und prüft der Rest. Den Teilbaum eines Turms samt Deck (mit Fenster
## jede MultiMesh-Instanz) je HOLD_RECHECK neu zu lesen, kostete nur Zeit.
func _dest_clear(car, f: FlightState, space: PhysicsDirectSpaceState3D) -> bool:
	var dest := f.dest
	if dest == null:
		return true
	var pos := Vector3(dest.point.x, dest.ground, dest.point.z)
	var half := _foot_half(car)
	var box_size := Vector3(half.x * 2.0 - 0.1, 2.8, half.y * 2.0 - 0.1)
	if dest.kind == Kind.ROOF:
		if is_nan(_roof_flat(dest.boxes, pos, dest.yaw, half)):
			return false
		if not _box_free(space, pos + Vector3.UP * 1.6, box_size, dest.yaw,
				Config.LAYER_BUILDINGS | Config.LAYER_RAILING | Config.LAYER_LOOSE):
			return false
	elif dest.kind == Kind.AREA or dest.kind == Kind.ROAD:
		if not _box_free(space, pos + Vector3.UP * 1.6, box_size, dest.yaw, Config.LAYER_BUILDINGS | Config.LAYER_LOOSE):
			return false
	var figures := _figure_points(_xz(pos), half.length() + 2.0)
	return _spot_clear(car, space, pos, dest.yaw, half, maxf(dest.top, pos.y + 4.0), figures, dest.roots)


## Über dem Landeplatz zu lange gewartet: Stelle verwerfen und den nächsten Kandidaten anfliegen (dieselbe Suche wie
## beim Klick, ohne die verworfenen). false = keiner; dann wartet er weiter und versucht es HOLD_REPICK später
## wieder – die alte Stelle nimmt er, sobald sie frei wird.
func _repick(car, f: FlightState) -> bool:
	f.hold_time = 0.0
	var old := f.dest
	if old != null:
		f.rejected.append(old.point)
	var dest := _pick_landing(car, f, f.for_exit)   # _plan übernimmt nur bei Erfolg: sonst bleibt alles, wie es war
	if dest == null:
		return false
	_begin_landing(car, f, dest, old)
	flight_message.emit("LANDING PAD TAKEN – NEW APPROACH", true)
	return true


## Landeanflug beginnen (die Route ist schon geplant). Eine Bucht wird für diesen Wagen reserviert.
func _begin_landing(car, f: FlightState, dest: Dest, previous: Dest) -> void:
	_drop_landing(car, f, previous)
	if dest.kind == Kind.PAD:
		_claims[dest.pad] = car
	f.busy = false
	f.hold_time = 0.0
	f.warned_hold = false
	f.low_checked = false
	f.spot_blocked = false
	f.recheck = 0.0
	f.state = State.APPROACH


## Ein laufender (oder vorheriger) Landeanflug entfällt: Reservierung frei, Spur frei.
func _drop_landing(car, f: FlightState, previous: Dest) -> void:
	if previous != null and previous.kind == Kind.PAD and _claims.get(previous.pad) == car:
		_claims.erase(previous.pad)
	if f.state != State.LANDED:
		car.lane_block = false
	f.busy = false
	f.hold_time = 0.0
	f.warned_hold = false


# ==============================================================================
#  FLIEGEN
# ==============================================================================

func _step_once(car, f: FlightState, real: float, delta: float) -> void:
	f.probe -= real
	if f.probe <= 0.0:
		f.probe = PROBE_TICK
		_probe(car, f)
	if f.state == State.CRASH:
		_crash_step(car, f, delta)
		return
	if f.shove_time > 0.0:
		_shove_step(f, delta)
	var disabled: float = car.disabled_time
	if disabled > 0.0:
		# EMP: Notschwebe – steuerlos, auf der Stelle, die Höhe hält der Auftrieb der Ringe noch
		car.disabled_time = maxf(disabled - real, 0.0)
		f.emp = true
		_drive(f, 0.0, delta)
		f.pos += Vector2(f.heading.x, f.heading.z) * f.speed * delta
		f.vs = move_toward(f.vs, 0.0, VS_ACCEL * delta)
		f.alt += f.vs * delta
		f.sink = 0.0
		f.turn = 0.0
		return
	f.emp = false
	match f.state:
		State.LIFTOFF, State.CRUISE, State.APPROACH:
			_fly_route(f, delta)
		State.HOVER:
			_hover(f, delta)
		State.DESCEND:
			_descend(car, f, delta)


## Alle PROBE_TICK: Boden unter dem Wagen, beim Landen die Landefläche, im Flug die Kugel-Casts voraus über den
## Bremsweg entlang der Route (_route_blocked, PROBE_RADIUS, LAYER_BUILDINGS). Blockiert -> bremsen und schweben,
## nach BLOCK_REPLAN umplanen.
func _probe(car, f: FlightState) -> void:
	var space := _space()
	if space == null:
		return
	if f.state == State.CRASH:
		return
	if f.state == State.DESCEND:
		_probe_landing(car, f, space)
		return
	# Beim senkrechten Start auch Gebäude: Vom Dach aus ist der Boden das Deck, nicht die Straße 40 m tiefer
	# (Wippen, Unterbodenlicht). Im Reiseflug nur der Boden – sonst zählte jeder Skywalk als Grund.
	var mask := Config.LAYER_GROUND | (Config.LAYER_BUILDINGS if f.state == State.LIFTOFF else 0)
	f.ground = _ground_at(space, f.pos, f.alt, mask)
	var moving := not f.waiting and not f.emp \
		and (f.state == State.LIFTOFF or f.state == State.CRUISE or f.state == State.APPROACH)
	if not moving:
		f.blocked = false
		f.blocked_time = 0.0
		return
	# Bremsweg plus der Weg bis zur nächsten Prüfung plus NOSE_CLEAR: Die Kugel (PROBE_RADIUS) reicht nicht bis
	# zur Nase (FOOT_HALF.y), und ein Hindernis kann bis zu PROBE_TICK zu spät auffallen. Nur mit dem Bremsweg stand
	# die Nase eines Skycab nach der Vollbremsung aus 20 m/s 0,5 m IN einem Hindernis (gemessen). Eine T-Kreuzung
	# löst die Zugabe nicht mehr aus: Die Casts folgen der Route um die Ecke (_route_blocked), nicht dem Kurs.
	# Beim Drehen auf der Stelle nur ein Meter. Schon blockiert: BLOCK_HOLD weiter schauen (Hysterese) – sonst gäbe
	# der schrumpfende Bremsweg die Bahn sofort wieder frei, der Wagen gäbe Gas, und so kröche er im Takt der
	# Prüfung bis auf einen Meter an das Hindernis heran (gemessen: Nase 0,25 m im Kasten).
	var reach := f.speed * f.speed / (2.0 * Config.SKY_BRAKE) + f.speed * PROBE_TICK + NOSE_CLEAR if f.speed > 1.0 else 1.0
	if f.blocked:
		reach += BLOCK_HOLD
	f.blocked = _route_blocked(space, f, reach)
	if not f.blocked:
		f.blocked_time = 0.0
		f.warned_block = false
		return
	f.blocked_time += PROBE_TICK
	if f.blocked_time >= BLOCK_WARN and not f.warned_block:
		f.warned_block = true
		flight_message.emit("FLIGHT PATH BLOCKED", true)
	if f.blocked_time >= BLOCK_REPLAN:
		f.blocked_time = 0.0
		_replan_around(car, f)


## Sinkflug, alle PROBE_TICK: Ist die Landefläche belegt? Billig je Takt (_landing_busy: Figurenkasten, Liegende,
## wache Wagen, Wracks). In Haltehöhe läuft einmal die volle Frei-Prüfung (_dest_clear), solange sie belegt meldet
## wieder alle HOLD_RECHECK. Bleibt die Fläche HOLD_REPICK lang belegt, nimmt er den nächsten Kandidaten (_repick).
func _probe_landing(car, f: FlightState, space: PhysicsDirectSpaceState3D) -> void:
	var dest := f.dest
	if dest == null:
		f.busy = false
		return
	var hold_mid := dest.ground + Config.SKY_LAND_HOLD + BODY_MID
	if f.alt <= hold_mid + 0.5:
		f.recheck -= PROBE_TICK
		if f.recheck <= 0.0 and (not f.low_checked or f.spot_blocked):
			f.low_checked = true
			f.recheck = HOLD_RECHECK
			f.spot_blocked = not _dest_clear(car, f, space)
	f.busy = f.spot_blocked or _landing_busy(car, f, space)
	if f.busy and f.hold_time >= HOLD_REPICK:
		_repick(car, f)


## Kugel-Cast über den Bremsweg ENTLANG DER ROUTE statt geradeaus: vom Wagen zum Lotfußpunkt auf der laufenden
## Strecke, dann von Wegpunkt zu Wegpunkt, bis reach verbraucht ist (alles auf der aktuellen Höhe). Geradeaus
## entlang heading ragte die Kugel in jeder Kurve über die Ecke hinaus in den Block – gemessen zwei Fehlalarme
## auf einem Flug über zwei Ecken, jedes Mal eine Vollbremsung mitten in der Kurve (und hielte die Blockade
## BLOCK_REPLAN lang, flöge eine freie Kante für immer aus dem Netz). Die Route liegt immer über der Straßenmitte.
## f.block_seg = Index des Wegpunkts, auf den das blockierte Stück zuführt (für _replan_around).
func _route_blocked(space: PhysicsDirectSpaceState3D, f: FlightState, reach: float) -> bool:
	var mid := Vector3(f.pos.x, f.alt, f.pos.y)
	var r := f.route
	f.block_seg = f.seg + 1
	if r == null or f.seg + 1 >= r.points.size():
		return _sweep_blocked(space, mid, mid + f.heading * reach)
	var a := _xz(r.points[f.seg])
	var b := _xz(r.points[f.seg + 1])
	var ab := b - a
	var next := a
	if ab.length_squared() > 0.0001:
		next = a + ab * clampf((f.pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var from := mid
	var left := reach
	var k := f.seg + 1   # Wegpunkt, auf den das gerade geprüfte Stück zuführt
	for i in ROUTE_CASTS:
		var to := Vector3(next.x, f.alt, next.y)
		var d := Vector2(to.x - from.x, to.z - from.z).length()
		if d > left:
			to = from + (to - from) * (left / d)
			d = left
		if d > 0.05 and _sweep_blocked(space, from, to):
			f.block_seg = k
			return true
		left -= d
		if left <= 0.05:
			return false
		from = to
		if i > 0:
			k += 1
		if k >= r.points.size():
			return false
		next = _xz(r.points[k])
	return false


## Vor dem Wagen ist die Kante zu (Einsturz, Trümmer): Kante aus dem Netz nehmen und zum selben Ziel neu planen.
## Geht das nicht, bleibt er an Ort und Stelle in der Luft stehen.
func _replan_around(car, f: FlightState) -> void:
	var r := f.route
	var at: int = f.block_seg if f.block_seg > f.seg else f.seg + 1
	if r != null and at < r.edges.size():
		var key := r.edges[at]
		if key != NO_EDGE:
			_bad_edges[key] = true
	var dest := f.dest
	if dest != null:
		if dest.kind == Kind.POINT and _bad_edges.has(_edge_keys[dest.edge]):
			# Der Schwebepunkt lag auf der gesperrten Kante: nächster Punkt auf einer freien
			var k := _nearest_edge(Vector2(dest.point.x, dest.point.z))
			if k >= 0:
				var point := Geometry2D.get_closest_point_to_segment(Vector2(dest.point.x, dest.point.z), _edge_pa[k], _edge_pb[k])
				dest.point = Vector3(point.x, 0.0, point.y)
				dest.edge = k
		if _plan(f, dest):
			return
	_drop_landing(car, f, dest)
	_enter_hover(f, Vector3(f.pos.x, f.alt, f.pos.y))
	flight_message.emit("NO FLIGHT PATH – HOVERING", true)


## Der Route folgen (LIFTOFF, CRUISE, APPROACH). Wegpunkte ohne Halt werden im Vorbeiflug weitergeschaltet (die
## Kurve beginnt vor der Kreuzung), an Haltepunkten wird angehalten und die Höhe abgewartet, am Ende geschwebt
## bzw. gesunken. Kurs auf einen Punkt LOOK_AHEAD voraus auf der Route, Tempo nach der Bremsregel.
func _fly_route(f: FlightState, delta: float) -> void:
	var r := f.route
	if r == null or r.points.size() < 2:
		_enter_hover(f, Vector3(f.pos.x, f.alt, f.pos.y))
		return
	var last := r.points.size() - 1
	var here := f.pos
	while not f.waiting and f.seg + 1 < last and not r.stops[f.seg + 1]:
		var a := _xz(r.points[f.seg])
		var b := _xz(r.points[f.seg + 1])
		var ab := b - a
		var t := 1.0
		if ab.length_squared() > 0.0001:
			t = (here - a).dot(ab) / ab.length_squared()
		if t >= 1.0 or here.distance_to(b) < maxf(3.0, f.speed * 0.5):
			f.seg += 1
		else:
			break
	if not f.waiting and f.seg + 1 < last and r.stops[f.seg + 1]:
		if here.distance_to(_xz(r.points[f.seg + 1])) < STOP_REACH and f.speed < 0.6:
			f.seg += 1
			f.waiting = f.alt < r.mins[f.seg]
	if not f.waiting and f.seg + 1 == last and here.distance_to(_xz(r.points[last])) < ARRIVE and f.speed < 0.6:
		_arrive(f)
		return
	var goal := 0.0
	var target_alt := 0.0
	var turn := 0.0
	if f.waiting:
		# Am Haltepunkt: einrasten und steigen, bis die Höhe erreicht ist
		target_alt = r.points[f.seg].y
		f.pos = f.pos.lerp(_xz(r.points[f.seg]), minf(1.0, SETTLE_RATE * delta))
		if f.alt >= r.mins[f.seg]:
			f.waiting = false
	else:
		if f.state == State.LIFTOFF:
			f.state = State.CRUISE
		target_alt = r.points[f.seg + 1].y
		# GELÄNDE, Sicherheitsnetz: auf einer Netzkante nie unter der Reiseflughöhe über dem Boden darunter. Die
		# Wegpunkte liegen schon über dem höchsten Punkt jeder Kante (_plan) – das fängt nur Ausreißer. Überflüge zu
		# Bucht, Fläche und Dach (NO_EDGE) prüft _hop_altitude selbst.
		if Terrain.active and r.edges[f.seg + 1] != NO_EDGE:
			target_alt = maxf(target_alt, _cruise_over(f.pos))
		goal = _speed_goal(f)
		var to_carrot := _carrot(f) - here
		if to_carrot.length() > 0.3:
			var want := Vector3(to_carrot.x, 0.0, to_carrot.y).normalized()
			var angle := f.heading.signed_angle_to(want, Vector3.UP)
			var rate := Config.SKY_TURN_RATE
			if f.speed > Config.SKY_CORNER_SPEED:
				rate *= Config.SKY_CORNER_SPEED / f.speed   # schnell: weiter Bogen statt Querbeschleunigung
			if absf(angle) > PIVOT_ANGLE:
				goal = 0.0
				if f.speed > 1.5:
					rate = 0.0   # erst geradeaus ausbremsen (bleibt über der Straße), dann auf der Stelle drehen
			elif absf(angle) > 0.6:
				goal = minf(goal, Config.SKY_CORNER_SPEED * 0.6)
			elif absf(angle) > 0.15:
				# Noch nicht auf Kurs (hinter der Ecke schaltet seg schon ~6 m vorher auf die Ausfahrt, _speed_goal
				# sieht dann keine Ecke mehr): Ohne diese Bremse beschleunigte er mitten im Bogen auf Reisetempo, die
				# Drehrate fiele mit 10/v, und er trüge bis 3,9 m neben die Straßenmitte hinaus (nachgerechnet: 90°-Ecke,
				# Einflug 20 m/s) – fast an die Fassaden. Mit ihr bleiben es 1,2 m, für 0,3 s mehr Flugzeit.
				goal = minf(goal, Config.SKY_CORNER_SPEED)
			turn = clampf(angle, -rate * delta, rate * delta)
			f.heading = f.heading.rotated(Vector3.UP, turn).normalized()
		if f.alt < target_alt - 2.0:
			goal = minf(goal, Config.SKY_CORNER_SPEED * 0.5)   # noch im Steigflug: nur langsam voran
		if f.blocked:
			goal = 0.0
	f.turn = turn / maxf(delta, 0.0001)
	_drive(f, goal, delta)
	f.pos += Vector2(f.heading.x, f.heading.z) * f.speed * delta
	_vertical(f, target_alt, delta)


## Angekommen: im Landeanflug beginnt der Sinkflug, sonst schwebt er über dem Ziel.
func _arrive(f: FlightState) -> void:
	if f.state == State.APPROACH:
		f.state = State.DESCEND
		f.sink = maxf(-f.vs, 0.0)
		f.vs = 0.0
		f.busy = false
		f.hold_time = 0.0
		f.low_checked = false
		f.spot_blocked = false
		f.recheck = 0.0
		return
	var r := f.route
	_enter_hover(f, r.points[r.points.size() - 1])
	flight_message.emit("HOVERING OVER TARGET", false)


func _enter_hover(f: FlightState, point: Vector3) -> void:
	f.state = State.HOVER
	f.hover_point = point
	f.waiting = false


## SCHWEBEN: Ort und Höhe halten; den Rest besorgen Wippen und Böen in _pose.
func _hover(f: FlightState, delta: float) -> void:
	_drive(f, 0.0, delta)
	f.pos += Vector2(f.heading.x, f.heading.z) * f.speed * delta
	f.pos = f.pos.lerp(_xz(f.hover_point), minf(1.0, SETTLE_RATE * 0.5 * delta))
	f.turn = 0.0
	_vertical(f, f.hover_point.y, delta)


## SINKFLUG senkrecht auf die Standfläche, ausgeflart (Muster dropship._descend): Sinkrate sqrt(2·FLARE·h) +
## FINAL_SINK. Steht unter der Fläche eine Figur oder fährt ein Wagen, hält er auf SKY_LAND_HOLD (und steigt dorthin
## zurück, falls jemand erst unter ihn tritt). Der Restversatz wird herausgezogen, die Nase dreht auf dest.yaw.
func _descend(car, f: FlightState, delta: float) -> void:
	var dest := f.dest
	if dest == null:
		_enter_hover(f, Vector3(f.pos.x, f.alt, f.pos.y))
		return
	var rest_mid := dest.rest_y + BODY_MID
	var hold_mid := dest.ground + Config.SKY_LAND_HOLD + BODY_MID
	var target := hold_mid if f.busy else rest_mid
	var h := f.alt - target
	var want := 0.0
	if h > 0.0:
		want = minf(Config.SKY_CLIMB, sqrt(2.0 * FLARE * h) + FINAL_SINK)
	else:
		want = clampf(h * 1.6, -2.0, 0.0)   # negativ = steigen
	if f.sink < want:
		f.sink = minf(want, f.sink + SINK_ACCEL * delta)
	else:
		f.sink = maxf(want, f.sink - SINK_BRAKE * delta)
	f.alt -= f.sink * delta
	_drive(f, 0.0, delta)
	f.pos += Vector2(f.heading.x, f.heading.z) * f.speed * delta
	f.pos = f.pos.lerp(_xz(dest.point), minf(1.0, SETTLE_RATE * delta))
	var face := Vector3(-sin(dest.yaw), 0.0, -cos(dest.yaw))
	var rate := Config.SKY_TURN_RATE * 0.6
	var turn := clampf(f.heading.signed_angle_to(face, Vector3.UP), -rate * delta, rate * delta)
	f.heading = f.heading.rotated(Vector3.UP, turn).normalized()
	f.turn = turn / maxf(delta, 0.0001)
	f.ground = dest.ground
	if dest.kind == Kind.ROAD and f.alt - BODY_MID - dest.ground < LANE_BLOCK_BELOW:
		car.lane_block = true   # ab hier steht er für den Verkehr in der Spur (traffic: Hindernis, dahinter wenden)
	if f.busy:
		f.hold_time += delta
		if f.hold_time > HOLD_WARN and not f.warned_hold:
			f.warned_hold = true
			flight_message.emit("LANDING PAD TAKEN – WAITING", true)
		return
	f.hold_time = 0.0
	if f.alt <= rest_mid + 0.02:
		_touch_down(car, f)


## Aufgesetzt: Lage einrasten, Bucht belegen, abstellen (set_parked), Signal landed.
## Direkt aus step heraus: traffic._process läuft über eine Kopie der Flugwagen-Liste, set_parked nimmt ihn nur
## aus awake.
func _touch_down(car, f: FlightState) -> void:
	var dest := f.dest
	f.state = State.LANDED
	f.alt = dest.rest_y + BODY_MID
	f.pos = _xz(dest.point)
	f.ground = dest.ground
	f.speed = 0.0
	f.accel = 0.0
	f.turn = 0.0
	f.vs = 0.0
	f.sink = 0.0
	f.heading = Vector3(-sin(dest.yaw), 0.0, -cos(dest.yaw))
	f.yaw = dest.yaw
	f.pitch = 0.0
	f.roll = 0.0
	f.busy = false
	var node: Node3D = car.node
	node.position = Vector3(dest.point.x, dest.rest_y, dest.point.z)
	node.rotation = Vector3(0.0, dest.yaw, 0.0)
	car.speed = 0.0
	car.heading = f.heading
	# Raster und Punktliste auf die neue Stelle (wie spawn_flyer), damit Verkehr und Picken ihn dort finden
	var flat := Vector3(dest.point.x, 0.0, dest.point.z)
	car.points = PackedVector3Array([flat, flat + f.heading * 0.1])
	car.index = 1
	car.cell = _traffic.cell_near(flat)
	if dest.kind == Kind.PAD:
		_claims.erase(dest.pad)
		_set_pad_car(dest.pad, car)
	# Auf dem Dach: das Haus merken – dort steigt man aus und ein (roof_of), und von dort startet er wieder.
	# lane_block bleibt aus (er steht in keiner Spur).
	f.roof = dest.roof if dest.kind == Kind.ROOF else null
	f.roof_level = dest.roof_level if dest.kind == Kind.ROOF else -1
	f.roof_deck = dest.ground
	f.rejected.clear()
	_mark_roof(car, f)
	# Wird er hier zerstört, bleibt das Wrack auf dem Deck liegen: Meta "wreck_floor" = Aufschlaghöhe für
	# destruction._wreck_ground – dessen Bodenstrahl kennt nur LAYER_GROUND und ließe es durch das Haus fallen.
	if dest.kind == Kind.ROOF:
		node.set_meta("wreck_floor", dest.ground)
	elif node.has_meta("wreck_floor"):
		node.remove_meta("wreck_floor")
	_sound(TOUCH_SOUND, node.global_position, 0.0, 0.55)
	_sound(SPOOL_DOWN_SOUND, node.global_position, -2.0, 0.55)
	_traffic.set_parked(car, true)
	f.look = -1
	_apply_look(f, LOOK_PARKED)
	landed.emit(car)


## Start aus dem Stand (die Route ist schon geplant – vom Dach aus mit f.ground = Deck, siehe _plan): Bucht frei,
## Spur frei, Dach vergessen, abheben.
func _lift_off(car, f: FlightState) -> void:
	for i in pads.size():
		if pads[i]["car"] == car:
			_set_pad_car(i, null)
	car.lane_block = false
	f.roof = null
	f.roof_level = -1
	_mark_roof(car, f)
	var node: Node3D = car.node
	if node.has_meta("wreck_floor"):
		node.remove_meta("wreck_floor")   # in der Luft bestimmt der Aufschlag die Höhe (_crash_step)
	_traffic.set_parked(car, false)
	f.state = State.LIFTOFF
	f.speed = 0.0
	f.accel = 0.0
	f.vs = 0.0
	f.sink = 0.0
	f.calm = 1.0
	f.under = -1       # set_parked(false) hat die Schwebeteile samt Unterbodenlicht eingeschaltet: neu entscheiden
	f.braking = -1
	f.look = -1
	_apply_look(f, LOOK_HOVER)
	_sound(START_SOUND, node.global_position, -2.0, 0.65)
	flight_message.emit("FLYING CAR TAKING OFF", false)


## Tempo nach der Bremsregel auf die nächsten Wegpunkte hin (Ecke SKY_CORNER_SPEED, Halt und Ziel 0).
func _speed_goal(f: FlightState) -> float:
	var r := f.route
	var last := r.points.size() - 1
	var goal := Config.SKY_CRUISE_SPEED
	var dist := f.pos.distance_to(_xz(r.points[f.seg + 1]))
	var k := f.seg + 1
	while k <= last and k <= f.seg + 4:
		var v_k: float = r.vmax[k]
		if v_k < NO_SPEED_LIMIT:
			var margin := 0.4 if v_k <= 0.0 else 0.0
			goal = minf(goal, sqrt(v_k * v_k + 2.0 * Config.SKY_BRAKE_RULE * maxf(dist - margin, 0.0)))
		if k < last:
			dist += _xz(r.points[k]).distance_to(_xz(r.points[k + 1]))
		k += 1
	return goal


## Zielpunkt voraus: Lotfußpunkt auf der laufenden Strecke, dann LOOK_AHEAD entlang der Route – nie über einen
## Haltepunkt oder das Ziel hinaus. So fliegt er die Ecken als Bogen und bleibt auf den Geraden in der Straßenmitte.
func _carrot(f: FlightState) -> Vector2:
	var r := f.route
	var last := r.points.size() - 1
	var a := _xz(r.points[f.seg])
	var b := _xz(r.points[f.seg + 1])
	var ab := b - a
	var cur := a
	if ab.length_squared() > 0.0001:
		cur = a + ab * clampf((f.pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var remaining := clampf(f.speed * 0.8, LOOK_AHEAD.x, LOOK_AHEAD.y)
	var k := f.seg + 1
	while k <= last:
		var nxt := _xz(r.points[k])
		var d := cur.distance_to(nxt)
		if d >= remaining:
			return cur + (nxt - cur) * (remaining / d)
		if k == last or r.stops[k] or r.vmax[k] <= 0.0:
			return nxt
		remaining -= d
		cur = nxt
		k += 1
	return cur


func _drive(f: FlightState, goal: float, delta: float) -> void:
	var before := f.speed
	if f.speed < goal:
		f.speed = minf(goal, f.speed + Config.SKY_ACCEL * delta)
	else:
		f.speed = maxf(goal, f.speed - Config.SKY_BRAKE * delta)
	f.accel = (f.speed - before) / maxf(delta, 0.0001)


func _vertical(f: FlightState, target: float, delta: float) -> void:
	var want := clampf((target - f.alt) * 1.2, -Config.SKY_CLIMB, Config.SKY_CLIMB)
	f.vs = move_toward(f.vs, want, VS_ACCEL * delta)
	f.alt += f.vs * delta


## Böen wie bei der Flugstreife: alle paar Sekunden ein Schub als halbe Sinuswelle (anschieben, ausregeln). Er
## landet nur als Zuschlag auf dem Knoten – die wahre Lage f.pos bleibt unberührt.
func _gust(f: FlightState, delta: float) -> void:
	f.gust -= delta
	if f.gust <= 0.0:
		f.gust = _rng.randf_range(GUST_INTERVAL.x, GUST_INTERVAL.y)
		f.gust_time = GUST_TIME
		var right := f.heading.cross(Vector3.UP).normalized()
		f.gust_dir = (right * _rng.randf_range(-1.0, 1.0) + Vector3.UP * _rng.randf_range(-0.6, 0.6)).normalized()
	f.gust_amount = 0.0
	if f.gust_time > 0.0:
		f.gust_time -= delta
		f.gust_amount = sin(PI * clampf(1.0 - f.gust_time / GUST_TIME, 0.0, 1.0)) * GUST_STRENGTH


## Lage auf den Knoten schreiben: Gieren folgt dem Kurs, Kurvenlage der Drehrate (bis SKY_BANK_MAX – bewusst
## übertrieben), Nicken der Beschleunigung (Gas: Nase runter, Bremsen: Nase hoch). Wippen, Schlingern und Böen
## als Zuschlag, stark beim Schweben, schwach im Reiseflug, am Boden gar nicht.
func _pose(car, f: FlightState, delta: float) -> void:
	var node: Node3D = car.node
	if f.state == State.CRASH:
		node.position = Vector3(f.pos.x, f.alt - BODY_MID, f.pos.y)
		node.rotation = Vector3(f.pitch, f.yaw, f.roll)
		return
	var face := atan2(-f.heading.x, -f.heading.z)
	f.yaw = lerp_angle(f.yaw, face, minf(1.0, 6.0 * delta))
	var bank := clampf(-f.turn * (0.18 + f.speed * 0.025), -Config.SKY_BANK_MAX, Config.SKY_BANK_MAX)
	f.roll = lerpf(f.roll, bank, minf(1.0, 4.0 * delta))
	var nose := clampf(-f.accel * 0.035, -0.25, 0.25)
	f.pitch = lerpf(f.pitch, nose, minf(1.0, 3.0 * delta))
	var hovering := (f.state != State.CRUISE and f.state != State.APPROACH) or f.waiting or f.emp or f.speed < 2.0
	f.calm = lerpf(f.calm, 1.0 if hovering else 0.35, minf(1.0, 1.5 * delta))
	_gust(f, delta)
	var above := clampf((f.alt - BODY_MID - f.ground) / 1.5, 0.0, 1.0)
	var w := f.calm * above * (1.8 if f.emp else 1.0)
	var t := _time + f.phase
	var bob := (sin(t * 1.6) * BOB + sin(t * 4.3 + f.phase * 2.1) * BOB * 0.45) * w
	var shove := f.gust_dir * f.gust_amount * w
	node.position = Vector3(f.pos.x + shove.x, f.alt - BODY_MID + bob + shove.y * 0.4, f.pos.y + shove.z)
	var side := f.heading.cross(Vector3.UP).normalized().dot(f.gust_dir) * f.gust_amount * w
	node.rotation = Vector3(
		f.pitch + sin(t * 2.3 + f.phase * 2.6) * WOBBLE_PITCH * w,
		f.yaw + sin(t * 2.7 + f.phase * 1.7) * WOBBLE_YAW * w,
		f.roll + (sin(t * 1.9 + f.phase) * WOBBLE_ROLL + sin(t * 5.7 + f.phase * 3.3) * WOBBLE_ROLL * 0.4) * w - side * 0.35)
	car.heading = f.heading
	car.speed = f.speed


# ==============================================================================
#  AUSSEHEN (nur bei Wechsel)
# ==============================================================================

func _look_for(f: FlightState) -> int:
	if f.state == State.LANDED:
		return LOOK_PARKED
	if f.state == State.CRASH:
		return LOOK_DOWN
	if f.emp:
		return LOOK_EMP
	if f.state == State.LIFTOFF or f.state == State.HOVER or f.state == State.DESCEND or f.waiting:
		return LOOK_HOVER
	# Reiseflug und Anflug: Hysterese über das Tempo (beim Wenden auf der Stelle volle Schwebestufe)
	if f.look == LOOK_CRUISE:
		return LOOK_HOVER if f.speed < 3.0 else LOOK_CRUISE
	return LOOK_CRUISE if f.speed > 5.0 else LOOK_HOVER


## Ringe, Rotorscheiben und Kegel umschalten – NUR wenn sich das Aussehen ändert. Die Materialien sind die zwei
## gecachten Stufen aus VehicleBuilder, es wird nichts verändert, nur umgehängt.
func _apply_look(f: FlightState, look: int) -> void:
	if look == f.look:
		return
	f.look = look
	var flying := look == LOOK_HOVER or look == LOOK_CRUISE
	var ring_mat: Material = f.ring_active if flying else f.ring_standby
	for ring in f.rings:
		if is_instance_valid(ring):
			ring.material_override = ring_mat
	var spinning := flying or look == LOOK_EMP
	var disc_mat: Material = f.disc_hover if look == LOOK_HOVER else f.disc_cruise
	for disc in f.discs:
		if is_instance_valid(disc):
			disc.visible = spinning
			disc.material_override = disc_mat
	var beams := look == LOOK_HOVER
	for cone in f.cones:
		if is_instance_valid(cone):
			cone.visible = beams


## Aussehen, Unterbodenlicht (nur unter UNDERGLOW_BELOW) und Bremslicht – alles nur bei einem Wechsel geschrieben.
func _update_lights(car, f: FlightState) -> void:
	_apply_look(f, _look_for(f))
	var low := f.state != State.CRASH and f.alt - BODY_MID - f.ground < UNDERGLOW_BELOW
	var under := 1 if low else 0
	if under != f.under and f.underglow != null and is_instance_valid(f.underglow):
		f.under = under
		f.underglow.visible = low
	var tail = car.tail_light
	var brake := 1 if f.accel < -0.8 or f.speed < 0.5 else 0
	if brake != f.braking and tail != null and is_instance_valid(tail):
		f.braking = brake
		tail.light_energy = VehicleBuilder.BRAKE_LIGHT_ENERGY if brake == 1 else VehicleBuilder.TAIL_LIGHT_ENERGY


# ==============================================================================
#  ABSTURZ
# ==============================================================================

## Fallen mit sterbendem Antrieb (engine_failure.gd: Schub schwindet über 3,5 s, stottert, höchstens 9 m/s – aus
## Reiseflughöhe gut 4 s), langsames Trudeln, Funken, Drift zur Straßenmitte; der Boden wird je Schritt neu gesucht
## (Strahl nach unten auf Gebäude und Boden – ein Vordach fängt ihn auf). Beim Aufschlag die echte Zerstörung.
func _crash_step(car, f: FlightState, delta: float) -> void:
	var failure = car.node.get_node_or_null("EngineFailure") if is_instance_valid(car.node) else null
	if failure != null:
		f.alt -= failure.fall_step(delta)
		f.fall = failure.fall
	else:
		f.fall += GRAVITY * delta
		f.alt -= f.fall * delta
	f.speed = move_toward(f.speed, 0.0, Config.SKY_BRAKE * 0.4 * delta)
	var drift := (f.crash_target - f.pos).limit_length(CRASH_DRIFT * delta)
	f.pos += Vector2(f.heading.x, f.heading.z) * f.speed * delta + drift
	f.yaw += 2.5 * delta   # langsames Trudeln: Bei 6 rad/s drehte er sich im längeren Sturz vier Mal
	f.roll = lerpf(f.roll, 1.2, minf(1.0, 3.0 * delta))
	f.pitch = lerpf(f.pitch, 0.35, minf(1.0, 2.0 * delta))
	f.spark -= delta
	var node: Node3D = car.node
	if f.spark <= 0.0:
		f.spark = SPARK_EVERY
		Fx.sparks(self, node.global_position + Vector3.UP * BODY_MID, Color(1.0, 0.6, 0.2), 4, 3.0)
	var space := _space()
	var floor_y := f.ground
	if space != null:
		floor_y = _floor_below(space, Vector3(f.pos.x, f.alt, f.pos.y))
	if f.alt - BODY_MID > floor_y + 0.05:
		return
	f.impacted = true
	node.position = Vector3(f.pos.x, floor_y + SKID_CLEAR, f.pos.y)
	node.rotation = Vector3(0.0, f.yaw, 0.25)
	if f.smoke != null and is_instance_valid(f.smoke):
		Fx.extinguish(f.smoke, 1.0)
	f.smoke = null
	# Wo er aufschlägt, bleibt das Wrack liegen (Dach, Vordach, Boden – Meta für destruction._wreck_ground, siehe
	# _touch_down). Nicht beim Einsturz des eigenen Dachs: Das Deck versinkt gerade, das Wrack gehört auf den Boden.
	if not f.roof_fell:
		node.set_meta("wreck_floor", floor_y)
		_remember_crash_roof(f, floor_y)
	elif node.has_meta("wreck_floor"):
		node.remove_meta("wreck_floor")
	# Direkt: traffic._process läuft über eine Kopie der Flugwagen-Liste (siehe dort)
	_traffic.destroy_car(car, true)


## Aufschlag auf einem BEGEHBAREN Dach: merken, damit roof_of es liefert und vehicle_control._on_car_wrecked die
## Insassen aufs Deck legt – sonst rasteten sie über navigation.closest_point ins Erdgeschoss darunter ein.
## Kein keep_clear (_mark_roof): Der Wagen ist gleich darauf ein Wrack, und das prüft die Frei-Prüfung selbst.
func _remember_crash_roof(f: FlightState, floor_y: float) -> void:
	if interiors == null or not is_instance_valid(interiors) or not interiors.has_method("locate"):
		return
	var at: Dictionary = interiors.locate(Vector3(f.pos.x, floor_y + 0.1, f.pos.y))
	if at.is_empty():
		return
	var entry = at["entry"]   # untypisiert: BuildingInteriors.Entry
	var level: int = at["level"]
	if not bool(entry.rooftop) or level != int(entry.floor_count):
		return
	f.roof = entry
	f.roof_level = level
	f.roof_deck = floor_y


## Nächste Straßenmitte (Spurachsen bei (i + 0,5)·BLOCK_SPACING): dorthin treibt ein abstürzender Wagen.
static func _street_center(p: Vector2) -> Vector2:
	var spacing := Config.BLOCK_SPACING
	var half := Config.half_blocks()
	var nx := (float(clampi(roundi(p.x / spacing - 0.5), -half, half - 1)) + 0.5) * spacing
	var nz := (float(clampi(roundi(p.y / spacing - 0.5), -half, half - 1)) + 0.5) * spacing
	if absf(p.x - nx) < absf(p.y - nz):
		return Vector2(nx, p.y)
	return Vector2(p.x, nz)


## Sturzgeräusch am Wagen (fällt mit ihm), so angespielt, dass sein Ende auf den Aufschlag fällt – wie bei der
## Flugstreife (police_drones._play_fall).
func _play_fall(car, f: FlightState) -> void:
	if _fall_sound == null:
		_fall_sound = AudioLoader.load_stream(Config.SFX_DRONE_FALL)
	if _fall_sound == null or not is_instance_valid(car.node):
		return
	var player := AudioStreamPlayer3D.new()
	player.name = "Sturz"
	player.stream = _fall_sound
	player.volume_db = Config.SFX_DRONE_FALL_DB
	player.max_distance = Config.SFX_DRONE_FALL_RANGE
	player.unit_size = 14.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.6
	var node: Node3D = car.node
	node.add_child(player)
	var height := maxf(f.alt - BODY_MID - f.ground, 0.5)
	var fall_time: float = preload("res://scripts/vehicles/engine_failure.gd").fall_time(height)
	var length := _fall_sound.get_length()
	player.play(clampf(length - fall_time, 0.0, maxf(length - 0.2, 0.0)))


# ==============================================================================
#  HILFEN
# ==============================================================================

func _state_of(car) -> FlightState:
	if car == null:
		return null
	return car.sky as FlightState


func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var world := get_world_3d()
	return world.direct_space_state if world != null else null


static func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _ray_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Config.LAYER_BUILDINGS)
	query.hit_from_inside = true   # sonst meldet ein Strahl, der IN einem Baukörper beginnt, nichts
	return not space.intersect_ray(query).is_empty()


## Kugel (PROBE_RADIUS) von from nach to gegen Gebäude: steckt sie schon fest oder stößt sie unterwegs an?
func _sweep_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe_shape
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.collision_mask = Config.LAYER_BUILDINGS
	if not space.intersect_shape(query, 1).is_empty():
		return true
	query.motion = to - from
	var fractions := space.cast_motion(query)
	return fractions.size() >= 2 and fractions[1] < 1.0


func _box_free(space: PhysicsDirectSpaceState3D, center: Vector3, size: Vector3, yaw: float, mask: int) -> bool:
	_box_shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _box_shape
	query.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	query.collision_mask = mask
	return space.intersect_shape(query, 1).is_empty()


## Steht eine (lebende) Figur im Kasten? Insassen zählen nicht (sie stehen unsichtbar unter dem eigenen Wagen).
func _figure_in(space: PhysicsDirectSpaceState3D, center: Vector3, size: Vector3, yaw: float) -> bool:
	_box_shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _box_shape
	query.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	query.collision_mask = Config.LAYER_AGENTS
	for hit: Dictionary in space.intersect_shape(query, 8):
		var body = hit.get("collider")
		if body == null or not is_instance_valid(body):
			continue
		if body.get("in_vehicle") != null:
			continue
		var dead = body.get("is_dead")
		if dead != null and bool(dead):
			continue
		return true
	return false


## Ist die Landefläche gerade belegt? Figur im Kasten über der Fläche (dazu Trupp und Leichen als Punkte: sie
## haben liegend keine Kollision), ein Wrack, ein fahrender oder fliegender Wagen in der Säule, bei Straße und
## Fläche auch einer in der Nähe. Nur im Sinkflug, alle PROBE_TICK – traffic.awake sind nur die wachen Wagen um
## Kamera und Agenten, die Leichen gedeckelt (Config.CORPSE_LIMIT).
func _landing_busy(car, f: FlightState, space: PhysicsDirectSpaceState3D) -> bool:
	var dest := f.dest
	if dest == null:
		return false
	var half := _foot_half(car)
	var foot := Vector3(dest.point.x, dest.ground, dest.point.z)
	if _figure_in(space, foot + Vector3.UP * 1.2, Vector3(half.x * 2.0, 2.2, half.y * 2.0), dest.yaw):
		return true
	var points: Array[Vector3] = []
	if _squad != null and is_instance_valid(_squad):
		for agent in Squads.all_agents():   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
			if is_instance_valid(agent) and agent.in_vehicle == null and not bool(agent.displaced):
				points.append(agent.global_position)
	if crowd != null and is_instance_valid(crowd) and crowd.has_method("corpses_around"):
		points.append_array(crowd.corpses_around(foot, half.length() + 1.0, 3.0))
	if _figure_at(points, foot, dest.yaw, half):
		return true
	if dest.kind != Kind.ROOF and _wreck_near(_xz(dest.point), CAR_GAP):
		return true   # inzwischen liegt dort ein Wrack: nicht daraufsetzen
	if _vehicle_in(car, foot, dest.yaw, half, f.alt, true):
		return true
	if dest.kind != Kind.ROAD and dest.kind != Kind.AREA:
		return false
	for other in _traffic.awake:
		if other == car or bool(other.parked) or bool(other.flyer) or not is_instance_valid(other.node):
			continue
		var p: Vector3 = other.node.global_position
		if Vector2(p.x - dest.point.x, p.z - dest.point.z).length() < float(other.half_length) + FOOT_HALF.y:
			return true
	return false


## Mitte und vier Ecken (half, gedreht um yaw) von knapp über dem Boden bis top frei?
func _column_clear(space: PhysicsDirectSpaceState3D, pos: Vector3, yaw: float, half: Vector2, top: float) -> bool:
	var turn_basis := Basis(Vector3.UP, yaw)
	for local: Vector3 in [Vector3.ZERO, Vector3(half.x, 0.0, half.y), Vector3(-half.x, 0.0, half.y),
			Vector3(half.x, 0.0, -half.y), Vector3(-half.x, 0.0, -half.y)]:
		var p := pos + turn_basis * local
		if _ray_blocked(space, Vector3(p.x, pos.y + 0.3, p.z), Vector3(p.x, top, p.z)):
			return false
	return true


## Bodenhöhe (LAYER_GROUND) unter p, NAN wenn keine oder zu hoch (dann ist es kein Platz, sondern ein Sockel).
## GELÄNDE: Das Fenster (6 m darüber bis 2 m darunter, Sockel ab 0,6 m) liegt um die begehbare Oberkante dort
## (Platte, Gehweg; minus Gehweghöhe) statt um y = 0 – ohne Gelände genau die alten Werte.
func _surface_at(space: PhysicsDirectSpaceState3D, p: Vector2) -> float:
	var base := Terrain.ground_at(p.x, p.y) - Config.SIDEWALK_HEIGHT if Terrain.active else 0.0
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, base + 6.0, p.y), Vector3(p.x, base - 2.0, p.y),
		Config.LAYER_GROUND)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var y: float = hit["position"].y
	return y if y < base + 0.6 else NAN


## Boden (LAYER_GROUND, mit mask auch mehr) unter dem Wagen, für Flughöhe, Unterbodenlicht und Wippen.
## GELÄNDE: Der Strahl reicht bis unter die Fahrbahn dort, ohne Treffer gilt sie (ohne Gelände wie früher -5 bzw. 0).
func _ground_at(space: PhysicsDirectSpaceState3D, p: Vector2, from_y: float, mask := Config.LAYER_GROUND) -> float:
	var road := Terrain.height_at(p.x, p.y)
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, from_y, p.y), Vector3(p.x, road - 5.0, p.y), mask)
	var hit := space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else road


## Worauf ein abstürzender Wagen trifft: Dach, Vordach oder Boden (Muster police_drones._boden_unter).
## Ohne Treffer die Fahrbahn darunter (Gelände; ohne Gelände 0 wie früher).
func _floor_below(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 200.0,
		Config.LAYER_BUILDINGS | Config.LAYER_GROUND)
	var hit := space.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else Terrain.height_at(p.x, p.z)


## GELÄNDE (terrain.gd): höchster Punkt der Fahrbahn im Rechteck um die Strecke a -> b (x/z) mit reach Rand – exakt
## für die bilineare Karte (Terrain.range_under prüft alle Rasterpunkte darin). Über ihm gilt die Reiseflughöhe.
## Ohne Gelände 0.
static func _terrain_top(a: Vector2, b: Vector2, reach: float) -> float:
	if not Terrain.active:
		return 0.0
	var mid := (a + b) * 0.5
	return Terrain.range_under(Vector3(mid.x, 0.0, mid.y), absf(b.x - a.x) * 0.5 + reach,
		absf(b.y - a.y) * 0.5 + reach).y


## Sockel der Reiseflughöhe über einer Netzkante (_key_floor, einmal bei der Einrichtung bestimmt)
func _key_floor_of(key: Vector3i) -> float:
	return float(_key_floor.get(key, 0.0))


## Reiseflughöhe über dem Boden an p (x/z) – für Säulenprüfung und Anschluss einzelner Stellen
static func _cruise_over(p: Vector2) -> float:
	return Config.SKY_CRUISE_ALTITUDE + Terrain.height_at(p.x, p.y)


func _sound(path: String, at: Vector3, volume_db: float, pitch: float) -> void:
	if _sfx != null and is_instance_valid(_sfx) and _sfx.has_method("play_file_at"):
		_sfx.play_file_at(path, at, 0.05, volume_db, pitch)


# ==============================================================================
#  MULTIPLAYER STUFE 2 (2026-11-18): FLUGWAGEN ALS PUPPEN BEIM MITSPIELER (VERTRAG mp2 §3.2)
# ==============================================================================
## Beim Mitspieler fliegt der Host: Lage und Zustand jedes Flugwagens kommen über traffic.puppet_pose aus den Schnappschüssen. Der
## Leitstand plant dann nichts mehr – kein Start, keine Landung, kein Ersatz. Er führt nur den Flugzustand der Puppen mit
## (puppet_track: Zielanzeige, Buchten frei/belegt, Minikarte). Ohne Netz-Sitzung läuft hiervon nichts.
var puppet := false


## MITSPIELER bei GO (CLIENT-WELT): eigene Verarbeitung aus. War der Leitstand noch nicht eingerichtet (die Physik antwortete vor
## GO noch nicht), läuft _process weiter, bis _try_init Buchten und Aufbau-Flugwagen (KIND_SKY – dieselben IDs wie beim Host)
## gesetzt hat; danach tut er nichts mehr: Ersatz (_respawns) entsteht nur in on_flyer_destroyed, und das ruft beim Mitspieler
## niemand (traffic.destroy_car läuft dort nicht).
func set_puppet_mode(on: bool) -> void:
	if puppet == on:
		return
	puppet = on
	if on:
		_respawns.clear()
		_claims.clear()
		if _initialized:
			set_process(false)
	else:
		set_process(true)


## MITSPIELER: Flugwagen aus SPAWN (traffic.spawn_puppet_car) – nur in die Liste der Minikarte. Er hat keinen Flugzustand
## (state_name "stopped", roof_of leer); die Kamera nimmt beim Mitspieler die Knotenhöhe (vehicle_control.puppet_process).
func puppet_adopt(car) -> void:
	if car != null and not flyers.has(car):
		flyers.append(car)


## MITSPIELER: Flugwagen entfernt (traffic.remove_puppet_car) – Bucht und Anflug frei, aus der Liste.
func puppet_forget(car) -> void:
	flyers.erase(car)
	for i in pads.size():
		if pads[i]["car"] == car:
			_set_pad_car(i, null)
	for key in _claims.keys():
		if _claims[key] == car:
			_claims.erase(key)


## MITSPIELER, aus traffic.puppet_pose (nur bei Bewegung oder neuen Zustandsbits): Flugzustand der Puppe nachführen – Lage und
## Höhe (altitude, pivot_height), Tempo, LANDED/CRUISE (state_name, is_landing) und die Bucht: beim Start frei, beim Aufsetzen
## belegt (Eckleuchten). Kein Flug, keine Physikabfrage, kein Würfel.
func puppet_track(car, airborne: bool) -> void:
	var f := _state_of(car)
	if f == null or f.impacted or not is_instance_valid(car.node):
		return
	var p: Vector3 = car.node.global_position
	f.pos = Vector2(p.x, p.z)
	f.alt = p.y + BODY_MID
	f.speed = car.speed
	f.heading = car.heading
	var landed := f.state == State.LANDED
	if airborne and landed:
		f.state = State.CRUISE
		for i in pads.size():
			if pads[i]["car"] == car:
				_set_pad_car(i, null)
		f.roof = null
		f.roof_level = -1
		_apply_look(f, LOOK_CRUISE)
	elif not airborne and not landed:
		f.state = State.LANDED
		f.speed = 0.0
		f.ground = p.y - SKID_CLEAR
		for i in pads.size():
			var at: Vector3 = pads[i]["pos"]
			if pads[i]["car"] == null and Vector2(at.x - p.x, at.z - p.z).length() < 2.5:
				_set_pad_car(i, car)
				break
		_apply_look(f, LOOK_PARKED)
