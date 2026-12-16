extends Node
## passages.gd – REGISTER DER DURCHGÄNGE (Plan „Keller, Kellereingänge, Tunnel und Brücken“, 2026-10-19): Tunnel, Brücken
## und Kellereingänge (Kiosks). Knoten „Passages“, angelegt vom Stadtbau (city_underground), erreichbar über
## CityBuilder.passages.
##   - trägt Annexe und Öffnungen bei building_interiors ein (add_annex/add_opening, vor dem Bau der Ebenen),
##   - dauerhafte Kollision unter dem Knoten „Underground“ (Kind dieses Knotens, NIE unter einer Navigationswurzel – sonst
##     ginge sie in den Bake ein; _enter_tree prüft das),
##   - setzt den Verbindungs-Link (NavigationServer3D.link_create auf interiors.floor_map, beidseitig) erst, wenn beide
##     Enden gebaut sind (floor_built) – die WELT-Navigationskarte wird nach dem Bake nie angefasst,
##   - Optik der Tunnel bei Bedarf, Brücken dauerhaft, Einsturz (building_removed): die GANZE Brücke stürzt mit (wie gesprengt,
##     siehe BRÜCKE unter SPRENGEN), Tunnel bekommt eine Schuttwand, toter Kiosk meldet ENTRANCE BLOCKED,
##   - Kiosk-Treppe (Etappe 3, sichtbar seit 3b): Klick, hinlaufen, die Stufen hinunter- bzw. hinaufgehen, unten bzw. oben buchen.
## Spec von Tunnel und Brücke: {"id", "a": {"entry", "level"}, "b": {"entry", "level"} | {"entrance"},
##   "pts": PackedVector3Array (Welt, y = Fußboden, Enden auf den Fassaden), "width", "style", "sign"}
## Ebenen in den Specs sind INTERN (levels.gd). Wahlweise dazu (beides darf fehlen):
##   "split"   Vector3/Vector2 (Welt x/z) – Teilungspunkt eines TUNNELS, z. B. die Straßenmitte einer Unterquerung; er wird
##             auf den Weg gelegt. Ohne Angabe die Wegmitte. Brücken teilen IMMER in der Mitte (dort trennt SkybridgeKit
##             seine zwei Hälften – Besitzwechsel und sichtbare Naht müssen an derselben Stelle liegen).
##   "street"  bool – Brücke über eine Fahrbahn (dann Deck >= Config.BRIDGE_STREET_MIN_DECK); ebenso "class": "street"
##             aus underground_plan. Eine Lücke über STREET_GAP gilt auch ohne Angabe als Straße.
##
## WIE EIN DURCHGANG FUNKTIONIERT (final.md E4). Er gehört KEINEM eigenen Raum: Jede Hälfte ist ein ANNEX (gedrehtes
## Rechteck) des Hauses an ihrem Ende. building_interiors ordnet Figuren darauf diesem Haus und der Ebene zu, backt die
## Hälfte in dessen Etagenregion und wechselt am Teilungspunkt den Besitzer (door_passed-Paar am sichtbaren Schott). Damit
## gelten alle 40+ Stellen der Form „building_of == e and floor_of == L“ unverändert. Hier liegt nur, was KEIN Haus hat:
## die Verbindung der zwei Etagenregionen (ein Link, Kantenverbindungen sind auf floor_map aus), die Kollision zwischen den
## Fassaden und die Optik. Gemessen (scratchpad/pass_link_test.gd, Godot 4.7.2 headless): Ein Link auf einer Karte mit
## map_set_use_edge_connections(false) verbindet zwei getrennte Regionen in beide Richtungen; ohne ihn findet map_get_path
## keinen Weg. Link-Radius der Karte 1,0 m – die Link-Enden liegen LINK_REACH vor und hinter der Teilung, also mitten auf
## der eigenen Hälfte.
##
## KOLLISION DER TUNNEL – die Layer folgen den Regeln aus config.gd (LAYER_RAILING: hält Figuren, nicht Kugeln und Blicke):
##   Bodenplatte + untere Seitenwand bis RAIL_HEIGHT   LAYER_BUILDINGS (trägt, hält Granaten und Kugeln in Kniehöhe)
##   obere Seitenwand bis zur Decke                    LAYER_RAILING  (hält Figuren; der Kamerastrahl auf eine Figur im
##                                                     Tunnel kreuzt die nahe Wand in 2,5–3 m Höhe – auf LAYER_BUILDINGS
##                                                     machte sie die Figur für target_info._visible unsichtbar und
##                                                     unklickbar, und _block_ray schaltete sie auf Strichzeichnung)
##   Deckenplatte                                      LAYER_GROUND   (sie IST die Unterseite des Bodens: combat._aim_trace
##                                                     überspringt Boden im Schnitt, target_info fragt nur Gebäude ab)
## Brücken: Deck und Geländer baut SkybridgeKit (Deck LAYER_BUILDINGS, Geländer LAYER_RAILING); fehlt einer Hälfte die
## Kollision, legt add_bridge sie nach. Alles hängt unter „Underground“, kein Teil davon geht in den Bake.
##
## LANGE DURCHGÄNGE (Nutzer 2026-10-19: „es dürfen auch lange tunnel entstehen und brücken“): Weg bis MAX_LENGTH 140 m.
##   - Tunnel mit Knicken: Die Teilung liegt in der Bogenmitte, aber nie dicht an einem Knick (_straight_spot) – dort schnitte
##     der Link die Ecke, und das Schott stünde schräg. Je Wegabschnitt einer Hälfte ein Annex (wie bisher).
##   - Die Röhre eines langen Tunnels entsteht STÜCKWEISE (CHUNK_LENGTH, Fugen mitten auf geraden Stücken): gebaut wird nur, was
##     ein gezeigtes Fenster (underground_spaces, TUNNEL_WINDOW 30 m) braucht, plus Rand. 120 m am Stück kosteten ~6 ms in
##     einem Bild; ein Stück ~1,5 ms. Ringe, Leuchten und Kilometrierung laufen über die Fugen weiter (arc_info des Baukastens);
##     Stücke ohne die Teilung legen das Schott, das der Baukasten immer zeichnet, auf eine Fuge – ein Abschnittsrahmen.
##   - Brücken über eine Straße NUR mit Deck >= Config.BRIDGE_STREET_MIN_DECK. Die Klasse aus underground_plan zählt; dazu
##     prüft _street_deck auf der Rasterstadt selbst, ob unter dem Deck Fahrbahn liegt – ein falsch eingeteilter Hof-Steg
##     über die Straße käme sonst den Flugwagen (10 ± 2 m) in die Quere.
##   - Kein Tunnel durch einen fremden Kellergrundriss (_foreign_basement): Die Röhre reicht bis zur Straße hinauf und
##     schnitte durch dessen Grube.
##
## KELLEREINGÄNGE / KIOSKS (Etappe 3, final.md E5). Ein Straßeneingang ist ein überdachter Treppen-Kiosk mit Leuchtschild
## (UndergroundKit.kiosk). Die Figur läuft zur Kiosktür und GEHT DIE TREPPE SICHTBAR HINUNTER (Etappe 3b, siehe KIOSKTREPPE unten),
## steht dann an der unteren Tür (interiors.enter_level); zurück über den leuchtenden EXIT unten die Treppe hinauf (interiors.leave_to
## vor der Kiosktür). KEIN Loch in Ground/Gehweg/Gelände, kein Welt-Polygon: nur ein Ausstanz-Hindernis
## (CityNavigation.BAKE_TEMP_GROUP) unter navigation.sidewalks/streets VOR dem Bake – der Gehweg fließt um den Kiosk herum.
##   CELLAR  am Haus -> dessen B1; die untere Tür ist eine NICHT begehbare Öffnung (add_opening passable = false) in der
##           Kellerwand zum Kiosk hin.
##   PLAZA   auf Platz/überdeckter Straße/Platte -> ein Tunnel mit b = {"entrance": id}; die untere Tür ist das hauslose Ende
##           dieses Tunnels. So ein Tunnel wird NICHT geteilt: der ganze Weg ist Annex des Hauses a (peer null), eine Region,
##           kein Link. Am Ende schließt eine Wand (Kollision); der Baukasten zeichnet dort den grünen Ausgang (Kappe "exit").
## Mitreisende wie im Aufzug: ausgewählte Agenten im selben Zusammenhang (Straße bzw. Haus + Ebene) bis COMPANION_REACH von
## der Tür und ihr Gefolge (Gruppe „followers“, Kette). Nachzügler des Laufbefehls gehen direkt zur Tür und folgen beim
## Ankommen. Ein neuer Klickbefehl (agent.order_serial) oder ein fremdes Laufziel bricht den Gang ab; kommt 6 s lang
## niemand näher, Banner „ENTRANCE OUT OF REACH“. Stürzt das Haus (bzw. das Tunnelhaus) ein, ist der Kiosk tot: Schild
## dunkel, Klick -> „ENTRANCE BLOCKED“. Die Kampf-KI benutzt keine Kiosks; Bürger des Stadtlebens (life_kiosks.gd) gehen die Treppe
## nur über npc_stair_path/npc_kiosk_ok (reine Lesefunktionen, ohne Buchung, Etagenkarte oder Bodenschnitt).
##
## KIOSKTREPPE (Etappe 3b, Nutzer 2026-10-20: „treppe benutzen aniamtion, nicht beamen“). Statt zu verschwinden gehen die Reisenden
## die echten Stufen des Kiosks (UndergroundKit.kiosk "stair"/"shaft") – eine Bahn auf keiner Navigationskarte, darum geskriptet
## (walker.follow_script_path: Navigation, Ausweichen und Schwerkraft ruhen, die Geh-Animation läuft mit dem echten Tempo):
##   hinunter  eigene Lage -> vor die Kiosktür (an der Ecke vorbei, wer neben dem Kiosk steht) -> Stufen -> Absatz unten -> vor die
##             untere Tür -> hindurch -> eigener Absetzpunkt im Keller bzw. im Tunnel; dort enter_level (Bahnende = gerasteter Punkt,
##             kein Sprung). Ist das Ziel inzwischen tot (enter_level = false), geht sie dieselbe Bahn wieder hinauf (ENTRANCE BLOCKED).
##   hinauf    eigene Lage -> Stehpunkt vor dem EXIT -> durch die Tür -> Absatz -> Stufen hinauf -> vor die Kiosktür -> eigener Platz auf
##             dem Gehweg; dort leave_to.
## Wie eine MARSCHKOLONNE (Stair, Rider): der Erste an der Tür zuerst (hinunter wie hinauf), danach nach Abstand, Gefolgsleute zuletzt,
## je STAIR_SPACING Meter Abstand; wer noch weiter als STAIR_JOIN weg ist, läuft erst per Navigation zur Tür. Ein neuer Klickbefehl,
## solange jemand noch OBEN bzw. UNTEN wartet, nimmt ihn aus der Kolonne; wer auf den Stufen ist, geht zu Ende (ein Befehl unterwegs
## gilt danach, wenn sein Ziel auf der Seite der Ankunft liegt). Um den Gang: interiors.begin_walk_transit/end_walk_transit (der Takt
## ordnet die Figur nicht nach ihrer Lage ein, sie bleibt sichtbar; hinunter baut und öffnet der Kern das Ziel schon beim Losgehen).
## Solange jemand auf einer Treppe ist, meldet stair_spaces() den Schacht als Untergrund-Raum (Schema von interiors.underground_spaces,
## kind "stair") und stairs_changed feuert bei jeder Änderung – underground_view schneidet dort den Boden auf. Dach und Glas des Kiosks
## blenden dabei aus (UndergroundKit.kiosk_set_open). Die Kamera folgt dem ersten Ausgewählten Stufe für Stufe (stair_pivot_y, main.gd
## ruft es in _update_camera_floor; setup_play bekommt dafür dessen Callable). Fehlt der Figur der Weg-Modus, geht es verdeckt wie in
## Etappe 3 (hide_walker, ENTRANCE_TIME).
## TEMPO (Nutzer 2026-10-20: „die agenten gehen zu langsam die treppe runter, das soll die gleiche geschwindigkeit sein“): Jede Figur
## geht die Bahn mit walker.script_path_speed() – Gehen 3,0 / Rennen 6,0 m/s samt Bremsen für Verletzung, Ausdauer und Kolonne, wie
## draußen; dort zielt und schießt sie auch (walker). Die Kolonne hält ABSTAND (STAIR_SPACING), nicht Zeit, und wer schneller wäre als
## die Figur vor ihr, nimmt deren Tempo (_rider_pace).
##
## SPRENGEN (Nutzer 2026-10-20: „eingänge, tunneleingänge, tunnel und brücken kann man zerstören“): destruction.explosion ruft blast()
## – dieselbe Pforte wie bei den Kellerpfeilern (push_loose, also nie der Ionen-Impuls; Kugeln, Laser, Feuer kommen hier nie an).
## Lebenspunkte je ELEMENT (ELEMENT_HEALTH), Schaden wie bei den Pfeilern: voll bis BLAST_CONTACT vom Element, linear bis 0 bei
## BLAST_REACH – eine Sprengladung (160) zerstört bis ~3 m, Remote (150) bis ~2,8 m, eine Rakete (110) nur bis ~1,6 m, sonst zwei.
##   KIOSK          Gehäuse + Treppenschacht. Zerstört: Wrack (kiosk_set_dead, geneigt, Staub, Brandfleck), Klick oben „ENTRANCE BLOCKED“,
##                  unten „EXIT BLOCKED“, wer auf den Stufen ist, stirbt; Kellerkiosk: Kern block_opening (Ausgang zu), Platzkiosk: das
##                  Tunnelende wird verschüttet.
##   TUNNELMUND     je Hausende (Öffnung in der Kellerwand, bis MOUTH_ZONE in die Röhre) bzw. das Kioskende eines Platztunnels.
##                  Verschüttet: Schutt im Mund, Kern block_opening (= Einsturz am Fassadenende) bzw. cut_passage am Kioskende (der
##                  Kiosk ist dann gesperrt), Link weg; Opfer bis MOUTH_KILL.
##   TUNNELSTÜCK    je SECTION_LENGTH m der Röhre. Einsturz an der Stelle der Ladung: Schutt quer (von beiden Seiten), Kern
##                  cut_passage (zwei Sackgassen), Link weg, Opfer bis CAVE_KILL längs der Röhre, oben auf der Straße ein Krater.
##                  Nur Explosionen IN der Röhre (bis unter ihre Decke) – eine Rakete auf der Straße über einem Tunnel bricht ihn nicht.
##                  Im Platztunnel bleibt das Stück hinter dem Einsturz vom Kiosk aus erreichbar (Kern: Insel desselben Hauses).
##   BRÜCKE         ganz. Zerstört: beide Hälften stürzen (SkybridgeKit.drop_whole, knicken an der Fassade ab), Kern remove_passage.
##                  Eine Rakete, die das DECK trifft (Abstand 0: 110 Schaden), reicht – ebenso eine Ladung oder Granate, die darauf
##                  landet (gemessen 2026-10-20: je eine Rakete auf S002 und S003, eine geworfene Ladung auf B031). Kugeln nie.
##                  WER DARAUF STEHT, STÜRZT IN DEN TOD (Nutzer 2026-10-20: „brücken könne durch explossives und raketen gesprengt
##                  werden, der der da drauf ist fällt in den tod“): leichter Todesstoß zur Lücke hin (FALL_KILL_STRENGTH, nichts reißt
##                  ab), die Ragdoll rutscht mit dem kippenden Deck (Kollision bis zum Abriss, drop_whole) und fällt von der Deckhöhe
##                  bis auf die Straße; der Aufschlag (gore.fall_to_death) bringt Blut und abgerissene Glieder, die Lache liegt unten.
##                  EBENSO beim Einsturz EINES ihrer Häuser (Nutzer 2026-10-20: „wenn ein haus kaputt geht und eine brücke zwischen
##                  denen steht, soll die brücke mit einstürzen“): _on_building_removed -> _destroy_bridge mit dem toten Ende
##                  (SkybridgeKit.drop_with_house: dessen Hälfte fällt mit dem Haus, die andere knickt an ihrer Fassade ab). Früher
##                  blieb am stehenden Haus ein Stummel mit Endgeländer – das gibt es nicht mehr; die Brückentür des stehenden Hauses
##                  geht zu (remove_passage, Sperre in der Öffnung), wer auf dem Stummel stand, stirbt und fällt.
##                  UNTER DER BRÜCKE (Nutzer 2026-10-21: „wenn eine brücke einstürzt und unter ihr was ist, ist das objekt sofort kaputt
##                  wie auto, spider, menschen, usw“): Jede stürzende Hälfte schlägt flach unter ihrem eigenen Grundriss auf
##                  (SkybridgeKit, Rückruf landed) – in DIESEM Moment ist alles kaputt, was in ihrer Säule steht (Grundriss des Decks
##                  senkrecht hinunter bis zum Boden, _crush_zone): Figuren (auch Agenten, auch Schlafende) sterben wie unter einem
##                  einstürzenden Haus (Wucht "collapse", Ragdoll, sichtbar), Autos (geparkt, fahrend, Flugwagen in der Säule, auch mit
##                  Insassen und Polizeibesatzung – die stirbt über traffic.car_destroying) werden zerstört, Polizei-Flugstreifen und
##                  Spinnen sterben, Kioske werden zum Wrack, Straßenobjekte und loser Müll werden begraben (props.crush wie beim
##                  Hauseinsturz), Strukturen brechen. Eine tiefer hängende Brücke in der Säule stürzt gleich mit (_crush_cascade). Wer
##                  AUF dem Deck stand, bleibt beim Sturz in den Tod oben. Kosten: eine Formabfrage je Hälfte beim Aufschlag plus je ein
##                  Lauf über Passanten, Wagen, Drohnen und Spinnen – nie im Takt. Zähler: crush_stats, Signal bridge_crushed.
## Reihenfolge je Zerstörung: Opfer erfragen und töten, Schutt und Sperren, Kern, dann erst den Link freigeben (_sever), Effekte, Signal.
## Der Zustand gilt nur für den Lauf (clear/Neubau setzt alles zurück); die Weltkarte der Navigation wird nie angefasst, nur floor_map
## über den Kern.

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const InteriorFloors = preload("res://scripts/world/interior_floors.gd")
const UndergroundKit = preload("res://scripts/world/underground/underground_kit.gd")
const SkybridgeKit = preload("res://scripts/world/underground/skybridge_kit.gd")
const CityNavigation = preload("res://scripts/world/city_navigation.gd")
const Districts = preload("res://scripts/data/districts.gd")
const DistrictDecay = preload("res://scripts/data/district_decay.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WalkerScript = preload("res://scripts/characters/walker.gd")   # Walker.gore: der Gore-Knoten (Sturz in den Tod)
const Squads = preload("res://scripts/net/squads.gd")   # Multiplayer Stufe 0 (2026-11-17): Trupp der Agenten eines Befehls, alle Agenten

## Gruppe des Registers: destruction.explosion findet uns darüber (der Editor baut das Register neu – kein fester Verweis).
const GROUP := "passages"

const TUNNEL := "tunnel"
const BRIDGE := "bridge"
## Höchstens so weit (m) dürfen die Fußböden der beiden Enden auseinanderliegen: walker._goal_y setzt auf der Etagenkarte
## die EIGENE Höhe als Zielhöhe (walker.gd 643) – weiter auseinander, und der Weg rastete auf der falschen Etage ein.
const LEVEL_TOLERANCE := 0.3
## Link-Enden mindestens so weit (m) vor und hinter dem Teilungspunkt: jenseits der 0,3-m-Hysterese des Besitzwechsels
## (building_interiors), damit ein Weg über den Link den Wechsel sicher auslöst, und tief genug in der eigenen Hälfte, dass
## der Link (Radius 1,0) an DEREN Polygon andockt und nicht an der überlappenden Gegenhälfte (siehe _link_point).
const LINK_REACH := 0.9
## So weit (m) muss ein Link-Ende neben den Rechtecken der Gegenhälfte liegen: deren Netz reicht über die Teilung hinaus
## (Rückfall-Überlappung des Kerns, bis 0,5 m) plus eine Recast-Zelle (0,25 m).
const LINK_GUARD := 0.8
## So weit (m) reicht jede Annex-Hälfte über die Fassade ins eigene Haus (Wandstärke + Luft): Annex und Öffnungsspur der
## Etage überlappen, die Hälfte hängt also sicher am Netz der Etage, auch wenn die Fassade nicht genau getroffen ist.
const INTO_HOUSE := Config.WALL_THICKNESS + 0.05
## Ein Wegende darf so weit (m) neben seiner Fassade liegen; es wird auf die Fassade gezogen.
const FACADE_TOLERANCE := 1.0
## Lücke zwischen den Fassaden (m), ab der eine Brücke als STRASSENBRÜCKE gilt: Gassen 2,4–6 m, Höfe 6–12 m, Straßen ab
## 11,5 m (Generierungsregeln final.md Etappe 2).
const STREET_GAP := 12.0
const MIN_WIDTH := 1.2
const MAX_WIDTH := 6.0
const MIN_LENGTH := 0.1   # Fassaden, die sich berühren, brauchen keinen Durchgang
## Lange Tunnel bis ~120 m (unter Straßen entlang, bis zu 2 Knicke), Brücken bis ~40 m Spannweite (Nutzerwunsch, Kopf) –
## mit Luft für Fassadenversatz und Knickverlängerung.
const MAX_LENGTH := 140.0
const MIN_SPLIT_GAP := 0.15   # Teilung so weit (m) von jedem Wegende (kurze Verbinder: 0,3 m Lücke -> Mitte)
## Teilung eines geknickten Tunnels mindestens so weit (m, zusätzlich zur halben Breite) von jedem Knick: LINK_REACH +
## LINK_GUARD – dann liegen beide Link-Enden auf demselben geraden Stück, der Link schneidet keine Ecke.
const SPLIT_BEND_CLEAR := LINK_REACH + LINK_GUARD
## RÖHRE IN STÜCKEN (lange Tunnel, Kopf): ab dieser Weglänge (m) wird geteilt, in Stücke von etwa CHUNK_LENGTH; keine Fuge
## näher als CHUNK_MIN an einem Ende oder der vorigen Fuge, keine näher als die Tunnelbreite an einem Knick.
const CHUNK_SPLIT_MIN := 45.0
const CHUNK_LENGTH := 30.0
const CHUNK_MIN := 6.0
## Ein Stück wird gebaut, wenn es ein gezeigtes Fenster plus CHUNK_MARGIN berührt, und versteckt, wenn es weiter als
## CHUNK_KEEP davon weg ist (Fenster wandern mit der Figur und gleiten nach, underground_view WINDOW_SPEED 14 m/s).
const CHUNK_MARGIN := 8.0
const CHUNK_KEEP := 1000.0   # gebaute Stücke bleiben stehen (vorher 20: hinten abgebaut, vorne neu – Nutzer 2026-10-25 „hässlich“)
## Zeigt ein Haus seinen Keller, sieht man so weit (m) in den angeschlossenen Tunnel (wie TUNNEL_WINDOW des Kerns).
const END_PEEK := 30.0
## Sackgassen-Tunnel zu einem Platzkiosk: Der Annex endet so weit (m) VOR der Endwand. Der Kern verlängert ihn zur Zuordnung um
## 0,3 m (ANNEX_SPLIT_HYSTERESIS) und das Netz um 0,5 m (ANNEX_NAV_OVERLAP): Das Netz endet so an der Wand, die Zuordnung
## 0,15 m davor – näher kommt die Mitte einer Figur (Radius ~0,35) an die Wand nicht heran.
const DEAD_END_TRIM := 0.45
const ENTRANCE_TUNNEL_MIN := 2.0   # kürzer lohnt kein Gang zum Kiosk
## Fremde Kellergrundrisse: Weg-Proben im Abstand SAMPLE_STEP, die ersten/letzten FOREIGN_END_SKIP m (an den eigenen
## Fassaden, wo Nachbarhäuser bündig anschließen) zählen nicht.
const SAMPLE_STEP := 1.0
const FOREIGN_END_SKIP := 1.0
## Tunnel: Fußboden bis Unterkante Decke (m). Auf der flachen Karte liegt B1 bei -3,5, die Ground-Box reicht bis -1,0:
## 2,5 m sind genau ihre Unterkante – die Decke deckt sich dort mit der Box und ersetzt sie auf Gelände (dessen Fläche
## ist einseitig, eine Granate flöge sonst hindurch auf die Straße).
const TUNNEL_CLEAR := 2.5
const SLAB := 0.3          # Boden- und Deckenplatte (m)
const SIDE_WALL := 0.3     # Seitenwände (m)
const FLOOR_INTO_HOUSE := 0.4   # Bodenplatte reicht so weit in die Häuser: keine Fuge an der Fassade
## Brücke (Ersatzbau, falls SkybridgeKit keine Hälften liefert) und ihre Kästen (bridge_boxes).
const DECK := 0.35
const SILL := 0.1
const BOX_BELOW := 0.8     # Kasten: so weit unter den Fußboden (Deck, Unterzug, Leuchtlinien)
const BOX_ABOVE := 3.2     # ... und darüber (Bögen der Glasröhre schließen bei 2,9 m)
const BOX_MARGIN := 0.5    # Luft ringsum für Leitungen, Wäsche und Werbung
## Ersatzbau einer Brückenhälfte (nur wenn SkybridgeKit keine liefert): dunkler Stahl, warmweiße Leuchtlinie auf
## Brüstungshöhe – dieselbe Arbeitslicht-Farbe wie im Keller (e1_look).
const FALLBACK_STEEL := Color(0.15, 0.16, 0.18)
const FALLBACK_GLOW := Color(1.0, 0.74, 0.42)
const FALLBACK_GLOW_ENERGY := 2.4
## Schuttwand und Sperre nach einem Einsturz: so weit (m) vor der Teilung auf der Seite des überlebenden Hauses.
const RUBBLE_BACK := 0.35
const BLOCKER_DEPTH := 0.5

## --- Kellereingänge (Kiosks, Etappe 3) ---
const ENTRANCE_CELLAR := "cellar"
const ENTRANCE_PLAZA := "plaza"
## Maße, falls UndergroundKit.kiosk keine liefert (x quer, y hoch, z tief; Tür an +Z): Kellerkiosk schmal genug für 3,5-m-
## Gehwege mit 1,25 m Rest (krit_darstellung 9), Platzkiosk breiter.
const KIOSK_FALLBACK_CELLAR := Vector3(1.8, 2.7, 2.6)
const KIOSK_FALLBACK_PLAZA := Vector3(2.8, 3.0, 3.6)
## Ausstanzung = Grundfläche + so viel ringsum. NICHT 0,1 wie im Plan (E5): carve_navigation_mesh schneidet OHNE Agentenradius,
## und die Kapsel (0,35) blieb an der Kioskecke hängen (Integrator Etappe 3, ug_test: der Führende stand 6 s an der Westecke von
## E001, der Gang brach ab). Dasselbe Maß wie die Häuser beim Backen (CityNavigation.FACADE_CLEARANCE, dort gemessen).
const CARVE_GROW := CityNavigation.FACADE_CLEARANCE
const DOOR_STAND := 0.8          # Laufziel: so weit vor der Kiosktür, schon auf dem Gehweg außerhalb der Ausstanzung
const STREET_OUT := 1.1          # Rückweg: so weit vor der Tür setzt leave_to die erste Figur ab
const BOTTOM_IN := 1.2           # unten: so weit hinter der Tür (im Keller bzw. im Tunnel) erscheint die erste Figur
const EXIT_WIDTH := 1.4          # lichte Breite des Ausgangs in der Kellerwand (Portal nur gemalt, passable = false)
const EXIT_GAP := 0.4            # so viel Wand bleibt zwischen dem Ausgang und einer anderen Öffnung derselben Wand
const SPREAD := 0.9              # Abstand der Mitreisenden beim Absetzen (Raster: 2 nebeneinander, Reihen dahinter)
const CONTEXT_HEIGHT := 1.6      # „auf der Straße an der Tür“: höchstens so weit (m) über/unter der Türschwelle
const CLICK_PAD := 0.3           # Kasten des Kiosks für den Klickstrahl so viel größer
const CLICK_HEIGHT := 1.6        # ein Klick zählt nur so nah (m, senkrecht) an der Tür – nicht aus der Etage darüber
const WALK_GIVE_UP := 6.0        # so lange (s) darf niemand näher kommen, dann „ENTRANCE OUT OF REACH“
const WALK_PROGRESS := 0.5       # ... „näher“ heißt mindestens so viel (m)
const ORDER_DRIFT := 4.0         # liegt kein Laufziel mehr so nah an der Tür, hat jemand anders einen Befehl gegeben
const KIOSK_HOUSE_WARN := 12.0   # Kellerkiosk weiter als das von seinem Haus: Warnung (der Gang wäre unglaubwürdig)
const PLAZA_TUNNEL_WARN := 8.0   # Tunnelende so weit vom Platzkiosk: Warnung
const FOLLOWER_GROUP := "followers"   # wie elevator_control: Gruppe, in der followers.gd jeden Bekehrten führt
const COL_INFO := Color(0.45, 0.85, 1.0)
const COL_WARN := Color(1.0, 0.45, 0.2)
## --- Kiosktreppe (Etappe 3b, siehe KIOSKTREPPE und TEMPO im Kopf) ---
## Früher fest 1,4 m/s auf den Stufen und 2,2 m/s davor – ein Rennender wurde an der Kiosktür zum Spaziergänger. Jetzt das Tempo der
## Figur (walker.script_path_speed); fehlt die Funktion, schätzt _pace_of es aus speed × gait × speed_factor.
const STAIR_PACE_MIN := 1.0       # m/s: langsamer geht niemand die Stufen (auch Schwerverletzte kommen an)
const STAIR_PACE_MAX := 8.0       # m/s: Deckel für die Schätzung
const STAIR_PACE_FALLBACK := 3.0  # Gehtempo, wenn die Figur gar nichts verrät
## Kolonne nach ABSTAND: Mit festen 0,8 s lägen Rennende 4,8 m auseinander und kämen ewig nicht hinunter. Zwei Figuren halten auf
## der Bahn STAIR_SPACING (Kapsel 0,35 m: ab 0,7 m berühren sie sich), also STAIR_SPACING / Tempo Sekunden zwischen zwei Starts.
const STAIR_SPACING := 1.2
const STAIR_GAP_MIN := 0.15       # mindestens so viele Sekunden zwischen zwei Starts
const STAIR_JOIN := 2.5          # so nah am Startpunkt geht ein Agent direkt los (gerade Linie), sonst erst per Navigation hin
const STAIR_WAIT := 8.0           # so lange (s) darf eine Wartende zum Startpunkt brauchen, sonst bleibt sie (kein Banner)
const STAIR_REISSUE := 0.75       # so oft (s) bekommt eine Wartende ihr Laufziel neu (Marschkolonne, Gefolge überschreiben es)
const STAIR_HOLD := 0.6           # so lange (s) bleibt der Schacht nach der letzten Figur offen (kein Flackern in der Kolonne)
const STAIR_LINK_OUT := 0.5       # unten: Punkt so weit VOR der unteren Tür (Schachtseite) ...
const STAIR_DOOR_IN := 0.35       # ... und so weit hinter der Wand (Mitte der Türöffnung), dann zum eigenen Absetzpunkt
const STAIR_CORNER := 0.6         # wer neben/hinter dem Kiosk steht, geht so weit (m) außen um dessen Ecke zur Tür
const STAIR_SIMPLIFY := 0.2       # Treppenpunkte des Baukastens: Zacken darunter (m) fallen weg – Stufenkanten werden zur Rampe
const STAIR_CUT_PAD := 0.4        # Schnittvolumen: so viel Luft (m) um Schacht und Bahn
const STAIR_CUT_BELOW := 0.2      # ... und unter dem Fußboden unten (wie building_interiors.UNDERGROUND_CUT_BELOW)
const STAIR_FALLBACK_SLOPE := 0.7 # Ersatztreppe (Baukasten ohne "stair"): Höhe je waagerechtem Meter (~35°)
## Zustände eines Reisenden (Rider.state)
const RIDER_WAIT := 0             # wartet oben bzw. unten auf seinen Einsatz (läuft ggf. noch zur Tür)
const RIDER_WALK := 1             # auf der Bahn (walker.follow_script_path)
const RIDER_BACK := 2             # Ziel unten tot: geht dieselbe Bahn wieder hinauf
const RIDER_HIDDEN := 3           # Rückfall ohne Weg-Modus: verdeckter Transit wie in Etappe 3
const RIDER_DONE := 4             # angekommen, abgebrochen oder aus der Kolonne genommen
## walker.gd SCRIPT_PATH_* (Ergebnis eines geskripteten Wegs)
const PATH_DONE := 1
const PATH_BACK := 2

## --- Sprengen (siehe SPRENGEN im Kopf) ---
## Lebenspunkte je Element (Kiosk, Tunnelmund, Tunnelstück, Brücke) – wie ein Kellerpfeiler.
const ELEMENT_HEALTH := 100.0
## Schaden wie bei den Pfeilern (destruction.PILLAR_*), etwas enger: voll bis BLAST_CONTACT (m, ab der Oberfläche des Elements,
## 3D), dann linear bis 0 bei BLAST_REACH; dazu nie weiter als Radius + 1 der Explosion. Sprengladung 160 -> zerstört bis 3,0 m,
## Remote 150 bis 2,8 m, Stolperdraht 120 bis 2,0 m, Rakete 110 bis 1,6 m (aus 3 m: 69 Schaden, die zweite zerstört).
const BLAST_CONTACT := 1.2
const BLAST_REACH := 6.0
## Tunnelmund: so weit (m) in die Röhre hinein zählt eine Explosion noch zum Mund (statt zum Stück), so weit in den Keller davor
const MOUTH_ZONE := 2.0
const MOUTH_ROOM := 0.8
const MOUTH_BLOCK := 1.0          # Sperre (Kollision) im verschütteten Mund: so tief ab der Fassade bzw. dem Kioskende
const MOUTH_KILL := 2.5           # wer so nah am Mund steht (Röhre oder Keller), wird verschüttet
## Tunnelstück: Lebenspunkte je SECTION_LENGTH m der Röhre; neue Einstürze näher als CAVE_MERGE an einem alten treffen nur Schutt
const SECTION_LENGTH := 8.0
const CAVE_MERGE := 3.0
const CAVE_KILL := 3.0            # Opfer bis so weit längs der Röhre (Nutzervorgabe „~3 m“)
const CAVE_HALF := 0.5            # Sperre (Kollision) so weit vor und hinter dem Einsturzpunkt
## Schutt (UndergroundKit.rubble_wall) entlang der Röhre leicht gestaucht: Der Kern schneidet eine Scheibe von 2,5 m Halbmesser
## (building_interiors.CAVE_REACH) aus dem Netz, die Böschung des Baukastens ist 2,2 m tief, ihre Absperrung steht 2,65 m vor der
## Rückwand – mal 0,9 steht sie bei 2,4 m knapp innerhalb der Scheibe: Man läuft bis an den Warnbalken, nicht in den Schutt.
const RUBBLE_SQUASH := 0.9
const RUBBLE_DEPTH := 1.6         # Rückwand des Baukasten-Schutts liegt so weit (m) hinter seinem Ursprung
## Krater auf der Straße über einem Einsturz (Fx.crater, Radius m) – nur, wo kein Haus darüber steht
const SINKHOLE_RADIUS := 1.3
## Kiosk-Wrack: so weit (Grad) kippt die Optik zur Türseite und so weit (m) sackt sie ab – nur die Transformation des eigenen Knotens
const WRECK_TILT := 7.0
const WRECK_SINK := 0.25
## Getötete: sicher tot, auch mit Brustpanzer (wie destruction.ENTOMB_DAMAGE); Wucht wie beim Verschütten (keine fliegenden Teile)
const KILL_DAMAGE := 1000.0
const KILL_STRENGTH := 60.0
## Brücke: Wucht des Todesstoßes, wenn das Deck nachgibt – unter Config.DISMEMBER_DAMAGE (50), oben reißt nichts ab; das Blut und die
## Glieder bringt erst der Aufschlag unten (gore.fall_to_death).
const FALL_KILL_STRENGTH := 30.0
## UNTER DER BRÜCKE (siehe BRÜCKE im Kopf): Säule einer stürzenden Hälfte = Deck-Grundriss (lichte Breite + Borde + CRUSH_EDGE, vom
## Schott bis CRUSH_INSET vor der Fassade – wer im Haus dahinter steht, bleibt verschont) von der Deck-Unterkante bis CRUSH_BELOW unter
## den Boden.
const CRUSH_EDGE := 0.15
const CRUSH_INSET := 0.35
const CRUSH_BELOW := 1.0
const CRUSH_BODY := 0.3           # Figur: so weit (m) darf sie neben der Säule stehen (Rumpf)
const CRUSH_MACHINE := 1.2        # Polizei-Flugstreife: Rumpfradius
const CRUSH_SPIDER := 2.2         # Spinne: Rumpfmitte so weit neben der Säule zählt noch (Panzer ~1,9 × 2,6 m, SpiderModel.BODY_HALF)
const CRUSH_DAMAGE := 1.0e6       # Maschinen (Drohne, Spinne): sicher tot, egal welcher Panzerfaktor
const CRUSH_QUERY_MAX := 128      # Treffer der einen Formabfrage
const CRUSH_PROP_STEP := 0.05     # Bogenmaß: so schräg (zu x/z) darf eine Hälfte liegen, um props.crush mit EINEM Rechteck zu rufen
const CASCADE_STEP := 1.5         # untere Brücke: so dicht (m) wird ihr Weg gegen die Säule geprüft

## Ein Tunnel oder eine Brücke. ends[i]: {"entry", "level", "body_id", "floor_y", "normal" (lokal zum Körper), "offset",
## "point" (Fassadenpunkt, Welt), "out" (Vector2, Welt x/z: von der Fassade weg)}.
class Passage:
	var id := ""
	var kind := ""
	var ends: Array[Dictionary] = []
	var pts := PackedVector3Array()     # Mittellinie (Welt, y = Fußboden, Enden auf den Fassaden)
	var arc := PackedFloat32Array()     # Bogenlänge (waagerecht) je Punkt
	var length := 0.0
	var width := 0.0
	var style := ""
	var sign_text := ""
	var split_s := 0.0                  # Teilungspunkt als Bogenlänge ...
	var split := Vector3.ZERO           # ... und in Welt (y = Fußboden dort)
	var alive: Array[bool] = [true, true]
	var link := RID()
	var bodies: Array[Node] = []        # Kollision (Tunnel; Sperren nach dem Einsturz)
	var halves: Array = []              # Brücke: [Hälfte bei a, Hälfte bei b]
	var own_halves := false             # Hälften aus dem Ersatzbau
	var visual: Node3D                  # Tunnel: Wurzel „Tunnel_<id>“, erst beim ersten Zeigen gebaut
	var chunks: Array = []              # Tunnel: Stücke der Röhre [{"s0", "s1" (Bogenlänge auf pts), "node"}], Kopf
	var liner_state := ""               # Stand (alive), für den die Stücke geplant sind
	var liner_height := 0.0
	var accent := Color(0, 0, 0, 0)     # Leuchtfarbe der Röhre, beim ersten Stück festgelegt (alle Stücke gleich)
	var ranges: Array = []              # zuletzt gezeigte Fenster (Vector2: Bogenlänge von/bis), leer = alles
	var fixture: Node3D                 # Schuttwand (eines der Häuser ist eingestürzt), sonst null
	var fixture_state := ""
	var entrance := ""                  # Tunnel zu einem Platzkiosk: dessen id (Ende b ohne Haus, keine Teilung)
	## Brücke mit Schrägseilen (spec "structure": "cables"): Fassadenhöhe über dem Deck an a (x) bzw. b (y), sonst (-1, -1) –
	## nur dann bekommt SkybridgeKit Seile und Ankerplatten, und box_of nimmt die Anker in den Kasten (Leitungen, Flugwagen).
	var headroom := Vector2(-1.0, -1.0)
	## Sprengen (siehe SPRENGEN im Kopf), nur für den Lauf:
	var mouth_health: Array[float] = [ELEMENT_HEALTH, ELEMENT_HEALTH]   # Tunnelmund je Ende
	var buried: Array[bool] = [false, false]                            # Mund verschüttet
	var sections := {}                  # Tunnelstück (int, Bogenlänge / SECTION_LENGTH) -> Lebenspunkte
	var caves: Array[float] = []        # Bogenlängen der Einstürze
	var health := ELEMENT_HEALTH        # Brücke (ganz)
	var destroyed := false              # Brücke gesprengt
	var severed := false                # Link für immer weg (Einsturz, verschütteter Mund): _try_link setzt keinen neuen
	var scars: Array[Dictionary] = []   # Schutt der Sprengungen {"at", "normal", "squash", "node"} – Optik unter visual
	var bounds := AABB()                # grober Kasten (Welt) für die Vorprüfung in blast()


## Ein Kellereingang (Kiosk). Lage in Welt: door = Schwelle der Kiosktür auf der Straße (y = Boden), forward = aus der Tür
## hinaus; unten mouth = untere Tür (EXIT, y = Fußboden), inward = von dort in den Raum, spot = wo die erste Figur erscheint.
class Entrance:
	var id := ""
	var kind := ""
	var door := Vector3.ZERO
	var forward := Vector3.BACK
	var yaw := 0.0
	var origin := Vector3.ZERO          # Ursprung des Kiosk-Knotens (Mitte der Grundfläche, y = Boden)
	var size := Vector3.ZERO
	var sign_text := ""
	var entry = null                    # Haus der unteren Tür (Keller bzw. Besitzer des Tunnels); null = Tunnel fehlt noch
	var level := Levels.OUTSIDE
	var body_id := 0
	var tunnel := ""                    # Platzkiosk: id des Tunnels
	var mouth := Vector3.INF
	var inward := Vector3.ZERO
	var spot := Vector3.INF
	var stand := Vector3.INF            # Laufziel vor der Kiosktür (Welt): Türpunkt des Baukastens, sonst DOOR_STAND davor
	var alive := true
	var body: StaticBody3D              # Gehäuse (LAYER_BUILDINGS) mit der Optik als Kind
	var visual: Node3D
	var carves: Array[Node] = []
	var accent := Color(0, 0, 0, 0)     # Leuchtfarbe (Glaskante des Schachtschnitts)
	var depth := 0.0                    # Kiosktür bis Fußboden unten (m)
	var stair_local := PackedVector3Array()   # Treppenbahn lokal (Kiosk-Rahmen): Tür -> Stufen -> Absatz unten
	var shaft := AABB()                 # Treppenschacht lokal (Baukasten "shaft" bzw. Ersatz)
	var stair_box := {}                 # Schnittvolumen des Schachts (Welt), einmal berechnet (_stair_box)
	var stair_open := false             # Treppe gerade offen (kiosk_set_open, Tür unten offen)
	var health := ELEMENT_HEALTH        # Sprengen (siehe SPRENGEN im Kopf)
	var wrecked := false                # gesprengt (alive ist dann auch false; tot ohne wrecked = Haus eingestürzt bzw. Tunnel zu)


## Ein Gang zum Kiosk (Laufbefehl, bis jemand die Tür erreicht – oder abgebrochen wird).
class Trip:
	var entrance: Entrance
	var player := 1                     # Besitzer des Befehls (Multiplayer Stufe 0, 2026-11-17)
	var party: Array = []               # Agenten des Befehls (für andere Spieler als den lokalen, siehe _begin_transit)
	var down := true                    # true: Straße -> unten, false: unten -> Straße
	var goal := Vector3.ZERO            # Laufziel an der Tür (Welt)
	var walkers: Array = []             # Agenten, die noch hinlaufen
	var serials := {}                   # Agent -> order_serial beim Befehl
	var best := INF                     # kleinster Abstand zur Tür bisher (Fortschritt)
	var stall := 0.0                    # Sekunden ohne Fortschritt


## Ein Reisender auf (oder vor) einer Kiosktreppe.
class Rider:
	var walker: Node3D
	var state := 0                      # RIDER_*
	var serial := -1                    # order_serial beim Einreihen bzw. Losgehen (nur Agenten), -1 = keiner
	var slot := 0                       # Platz im Absetzraster (_bottom_spot/_street_spot)
	var wait := 0.0                     # wartet seit (s)
	var reissue := 0.0                  # bis zum nächsten Laufziel zur Tür (s)
	var timer := 0.0                    # verdeckter Rückfall: Restzeit
	var join := 2.5                     # so nah am Startpunkt darf sie losgehen (STAIR_JOIN bzw. COMPANION_REACH)
	var path := PackedVector3Array()    # die Bahn, die sie gerade geht
	var pace := 0.0                     # ihr Tempo auf der Bahn (m/s, _rider_pace beim Losgehen)


## Eine Kiosktreppe in Benutzung: Reisende in der Reihenfolge der Kolonne, eine Richtung.
class Stair:
	var entrance: Entrance
	var down := true
	var riders: Array[Rider] = []
	var gap := 0.0                      # Sekunden, bis die Nächste losgehen darf
	var slots := 0                      # vergebene Plätze im Absetzraster
	var hold := 0.0                     # Restzeit offen nach der letzten Figur
	var clock := 0.0                    # Sekunden seit dem Anlegen (Uhr für head_at)
	var head_at := -INF                 # wann (clock) die zuletzt Losgegangene den Treppenkopf erreicht (_head_time)
	var shown := false                  # gerade als Untergrund-Raum gemeldet (stair_spaces)
	var blocked_said := false           # ENTRANCE BLOCKED schon gemeldet
	var vs_hold := 0.0                  # Versus 0.9 (E1) Nacharbeit: Restzeit offen nach dem letzten Gehenden OHNE Nebel


var _interiors = null    # BuildingInteriors
var _navigation = null   # CityNavigation / FreeformNavigation
var _materials = null    # MaterialLibrary
var _root: Node3D        # „Underground“: alle Körper und Knoten der Durchgänge
var _passages := {}      # id -> Passage (Reihenfolge = Reihenfolge des Eintragens)
var _by_end := {}        # Entry -> {Ebene: Array[String] (ids)}
var _by_body := {}       # Instanz-ID des Hauskörpers -> Array[String] (ids)
var _fallback_mats := {} # nur ohne MaterialLibrary (Tests): eigene Materialien, einmal gebaut
var _accents := {}       # Entry -> Color: Akzent gezeigter Keller (underground_spaces), für die Röhre
var _entrances := {}     # id -> Entrance (Reihenfolge des Eintragens)
var _entrance_by_body := {}   # Instanz-ID des Hauskörpers (Keller bzw. Tunnelbesitzer) -> Array[String] (Kiosk-ids)
var _trips: Array = []   # laufende Gänge zum Kiosk (Trip)
var _transits: Array[Stair] = []   # Kiosktreppen in Benutzung (Stair, Etappe 3b)
var _kit_methods := {}   # Name -> bool: statische Funktionen, die UndergroundKit (schon) hat
var _kit_argc := {}      # Name -> Zahl der Parameter (UndergroundKit.kiosk bekommt in Etappe 3b "depth" dazu)
var _stairs_sig := ""    # Stand der gemeldeten Treppenräume (Schlüssel + Fokus) – stairs_changed nur bei Änderung
var _dying_links: Array[RID] = []   # abgeschaltete Links gesprengter Durchgänge, freigegeben am Ende des Bilds (_sever)
var _cam_on := false     # ein Ausgewählter war im letzten Bild auf einer Treppe (Kamera nachziehen)
## Bedienung (Etappe 3): Trupp (squad.gd), Banner (ui/notoriety_banner.gd: post(text, color)), Klänge (sfx: play_at). main.gd
## reicht sie über bind_controls; fehlt das, sucht _discover_controls sie einmal an der Szene (Eigenschaften squad, hud).
var squad = null
var banner = null
var sfx = null
var elevator_control = null   # elevator_control.gd (setup_play): post() als Rückfall, wenn kein Banner da ist
## Versus 0.9 (E1) Nacharbeit (2026-11-22): main setzt es im Versus (beide Rollen) – Kiosk/Schacht und Türton nur für Gehende ohne Meta
## net_fog (_vs_stair_shown). Aus (Einzelspieler, Koop): ein Feld-Test je Treppe und Bild, alles wie vorher.
## EIN REGELWERK (E-R) (2026-11-23), M15: Seitenregel – Feld heißt sides_fog (vorher versus_fog); main._apply_sides_fog setzt es in beiden Rollen
## (Modes.allows(game_mode, "fog") und mindestens zwei Seiten), bei jeder Seitenänderung neu.
var sides_fog := false
## Kamera (setup_play, main._update_camera_floor): jedes Bild aufgerufen, solange ein Ausgewählter eine Kiosktreppe geht – main fragt
## dann stair_pivot_y und lässt den Pivot Stufe für Stufe mit abtauchen bzw. auftauchen.
var camera_update := Callable()
## UNTER DER BRÜCKE: die Spielszene (main.gd) mit traffic, combat, spiders, police_drones, crowd, squad – einmal gesucht (_host_node),
## im Editor und in Prüfungen ohne Spiel null (dann nur Physik und eigene Register).
var _host: Object = null
## Zähler aller Aufschläge dieses Laufs (Prüfungen, Konsole): people, cars, crew, spiders, drones, trash, props, structures, kiosks,
## bridges (mitgerissene untere Brücken), halves (Aufschläge).
var crush_stats := {}

## Die Menge der Treppenräume (stair_spaces) hat sich geändert – underground_view baut ihre Schnittvolumen neu.
signal stairs_changed()
## Sprengen (blast, siehe SPRENGEN im Kopf). entrance_destroyed: Kiosk gesprengt ODER nicht mehr benutzbar, weil sein Platztunnel
## verschüttet ist. tunnel_caved: Einsturz bzw. verschütteter Mund, at = Punkt auf dem Weg (Fußboden), an dem der Kern geteilt hat.
## bridge_destroyed: Brücke gesprengt (beide Hälften fallen). Alle im Bild der Explosion, nach den Opfern und dem Kern.
signal entrance_destroyed(id: String)
signal tunnel_caved(id: String, at: Vector3)
signal bridge_destroyed(id: String)
## UNTER DER BRÜCKE: Hälfte half (0 = bei a, 1 = bei b) der Brücke id ist aufgeschlagen; counts wie crush_stats (nur dieser Aufschlag).
signal bridge_crushed(id: String, half: int, counts: Dictionary)


func _init() -> void:
	name = "Passages"
	# Passages ist ein Node, kein Node3D: Ein Node3D darunter steht in Weltkoordinaten, egal wo der Stadtbau uns einhängt.
	_root = Node3D.new()
	_root.name = "Underground"
	add_child(_root)
	add_to_group(GROUP)   # destruction.explosion -> blast()
	set_process(false)   # läuft nur, solange ein Gang oder eine Durchfahrt läuft


## Register an Gebäude, Navigation und Materialien hängen.
func setup(interiors, navigation, materials) -> void:
	_interiors = interiors
	_navigation = navigation
	_materials = materials
	if interiors == null:
		return
	_hook(interiors, "floor_built", _on_floor_built)
	_hook(interiors, "building_removed", _on_building_removed)
	_hook(interiors, "underground_changed", _on_underground_changed)


func _hook(source: Object, signal_name: String, target: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, target):
		source.connect(signal_name, target)


## Tunnel eintragen; Rückgabe = Schlüssel (spec.id), leer = abgelehnt (push_warning nennt den Grund).
## Nur WÄHREND DES STADTBAUS (vor navigation.bake() und bevor eine der beiden Ebenen gebaut ist): Annex und Öffnung gehen
## in den Bau der Ebene ein.
func add_tunnel(spec: Dictionary) -> String:
	return _add(spec, TUNNEL)


## Brücke eintragen; Rückgabe = Schlüssel, leer = abgelehnt. Zeitpunkt wie add_tunnel.
func add_bridge(spec: Dictionary) -> String:
	return _add(spec, BRIDGE)


## Bedienung anschließen (main.gd, nach elevator_control): Trupp, Banner, Klänge. Alles darf null sein.
func bind_controls(p_squad, p_banner, p_sfx = null) -> void:
	squad = p_squad
	banner = p_banner
	if p_sfx != null:
		sfx = p_sfx


## Wie main.gd sie aufruft (Etappe 3): Trupp, Banner und die Aufzugsbedienung (deren post() ist der Rückfall für Meldungen); dazu
## (Etappe 3b) p_camera = main._update_camera_floor – siehe camera_update.
func setup_play(p_squad, p_banner, p_elevator_control = null, p_camera := Callable()) -> void:
	bind_controls(p_squad, p_banner)
	elevator_control = p_elevator_control
	camera_update = p_camera


## Text an der Tür für den Mauszeiger (target_info): spot = ein Punkt aus usable_entrances. Kiosktür: „ENTER B1“ (Keller) bzw.
## „ENTER TUNNEL“ (Platzkiosk; keine Schildnamen mehr, Nutzer 2026-10-20); unten: „EXIT TO STREET“. Leer = unbekannt.
func entrance_hint(spot: Vector3) -> String:
	for e: Entrance in _entrances.values():
		if e.mouth.is_finite() and e.mouth.distance_to(spot) < 0.05:
			return "EXIT TO STREET"
		if e.door.distance_to(spot) < 0.05:
			if e.kind == ENTRANCE_CELLAR:
				return "ENTER " + Levels.short_label(e.level)
			return "ENTER TUNNEL"
	return ""


## Kellereingang (Kiosk) eintragen; nur VOR navigation.bake() (das Ausstanz-Hindernis geht in den Bake) – danach push_error.
## Rückgabe = id, leer = abgelehnt (push_warning nennt den Grund). Spec:
##   {"id", "kind": "cellar" | "plaza", "p": Vector3 | Vector2 | [x, z] (Schwelle der Kiosktür auf der Straße), "yaw"
##    (wie Node3D.rotation.y: Basis(UP, yaw) * +Z = aus der Tür hinaus), "to": {"entry", "level"} (cellar: B1 des Hauses,
##    öffentliche -1 wird umgerechnet) | {"tunnel": id} (plaza: Tunnel mit b = {"entrance": id}, VOR dem Kiosk eingetragen),
##    "sign": Leuchtschrift, wahlweise "accent": Color}
## Der Kiosk-Knoten des Baukastens steht mit seinem Ursprung in der Mitte der Grundfläche auf dem Boden, Türebene an +Z bei
## size.z / 2 (dort liegt p); sein "door" (lokal, vor der Türebene) ist das Laufziel. Gehäuse-Kollision LAYER_BUILDINGS
## (Kiosk-Optik darunter, damit ihn die Sichtblocker-Logik durchsichtig macht), wahlweise meta "rails" (Array[AABB], lokal) auf
## LAYER_RAILING.
func add_entrance(spec: Dictionary) -> String:
	var id := String(spec.get("id", ""))
	if _is_baked():
		push_error("PASSAGES: add_entrance %s nach navigation.bake() – das Ausstanz-Hindernis käme nicht mehr in den Bake" % id)
		return ""
	if _interiors == null:
		push_error("PASSAGES: Kellereingang %s vor setup() eingetragen" % id)
		return ""
	if id.is_empty():
		return _refuse_entrance(id, "keine id")
	if _entrances.has(id) or _passages.has(id):
		return _refuse_entrance(id, "id schon vergeben")
	var e := Entrance.new()
	e.id = id
	e.kind = String(spec.get("kind", ENTRANCE_CELLAR))
	if e.kind != ENTRANCE_CELLAR and e.kind != ENTRANCE_PLAZA:
		return _refuse_entrance(id, "unbekannte Art „%s“" % e.kind)
	var raw_p: Variant = spec.get("p")
	var read := _read_points([raw_p])
	if read.is_empty():
		return _refuse_entrance(id, "kein Türpunkt p")
	var at := read[0]
	var ground := Terrain.ground_at(at.x, at.z)
	# Eine mitgegebene Höhe zählt nur, wenn sie knapp ÜBER dem Boden liegt (Platte, Plaza): y = 0 heißt bei vielen Aufrufern
	# „am Boden“, und ein Kiosk 0,1 m im Gehweg sieht man nicht – einer, der darüber schwebt, sehr wohl.
	var given_y := (raw_p is Vector3) or (raw_p is Array and (raw_p as Array).size() >= 3)
	var floor_y := at.y if given_y and at.y > ground + 0.02 and at.y < ground + 2.0 else ground
	e.door = Vector3(at.x, floor_y, at.z)
	e.yaw = float(spec.get("yaw", 0.0))
	e.forward = Basis(Vector3.UP, e.yaw) * Vector3.BACK
	e.sign_text = String(spec.get("sign", ""))
	var to: Variant = spec.get("to")
	if not (to is Dictionary):
		return _refuse_entrance(id, "Ziel „to“ fehlt")
	var target: Dictionary = to
	if e.kind == ENTRANCE_CELLAR:
		var entry: Variant = target.get("entry")
		if not _is_entry(entry):
			return _refuse_entrance(id, "Ziel ist kein registriertes Haus")
		var level := int(target.get("level", Levels.basement(1)))
		if level < 0:
			level = Levels.from_public(level)
		if not Levels.is_basement(level) or Levels.depth(level) > int(_interiors.basements_of(entry)):
			return _refuse_entrance(id, "das Haus hat keine Kellerebene %s" % Levels.short_label(level))
		e.entry = entry
		e.level = level
		e.body_id = ((entry as Object).get("body") as Node3D).get_instance_id()
	else:
		e.tunnel = String(target.get("tunnel", ""))
		if e.tunnel.is_empty():
			return _refuse_entrance(id, "Platzkiosk ohne Tunnel")
		# Der Tunnel kommt ZUERST (city_underground trägt Tunnel vor Kiosks ein): Fehlt er, wurde er abgelehnt – ein Kiosk, der
		# nirgendwohin führt, stünde ewig als ENTRANCE BLOCKED da.
		var p: Passage = _passages.get(e.tunnel)
		if p == null:
			return _refuse_entrance(id, "Tunnel %s gibt es nicht (abgelehnt oder noch nicht eingetragen)" % e.tunnel)
		if p.kind != TUNNEL or p.entrance != id:
			return _refuse_entrance(id, "Tunnel %s endet nicht an diesem Kiosk (b = {\"entrance\": \"%s\"})" % [e.tunnel, id])
	# Tiefe der Treppe (Etappe 3b): Kiosktür bis Fußboden unten – B1 des Hauses bzw. das Tunnelende unter dem Platz
	var bottom_y := e.door.y - 3.5
	if e.kind == ENTRANCE_CELLAR:
		bottom_y = float(_interiors.floor_world_y(e.entry, e.level))
	else:
		var tube: Passage = _passages.get(e.tunnel)
		bottom_y = tube.pts[tube.pts.size() - 1].y
	e.depth = maxf(e.door.y - bottom_y, 0.5)
	# Optik und Maße, daraus die Grundfläche
	var accent: Variant = spec.get("accent")
	e.accent = accent if accent is Color else UndergroundKit.DEFAULT_ACCENT
	# Lichtfarbe des Stadtteils (Config.UNDERGROUND_DISTRICT_COLORS, Nutzer 2026-11-30) – nur ohne eigene Vorgabe im spec
	if not (accent is Color):
		var tones: Array = DistrictDecay.light_tones(e.door)
		if not tones.is_empty():
			e.accent = tones[0]
	_kiosk_visual(e, e.accent)
	var basis := Basis(Vector3.UP, e.yaw)
	e.origin = e.door - basis * Vector3(0.0, 0.0, e.size.z / 2.0)
	if e.stand.is_finite():
		e.stand = e.origin + basis * Vector3(e.stand.x, 0.0, e.stand.z)   # lokaler Türpunkt des Baukastens -> Welt
	else:
		e.stand = e.door + e.forward * DOOR_STAND
	# Untere Tür
	if e.kind == ENTRANCE_CELLAR:
		_cellar_exit(e)
	_build_kiosk_body(e)
	_carve(e)
	_entrances[id] = e
	if e.kind == ENTRANCE_CELLAR:
		_register_entrance_body(e)
	else:
		var p: Passage = _passages.get(e.tunnel)
		if p != null:
			_bind_plaza(e, p)
	_replan_stair(e)   # Etappe 3b: Treppe auf die untere Tür hin (unteres Podest direkt davor)
	return id


func _refuse_entrance(id: String, why: String) -> String:
	push_warning("PASSAGES: Kellereingang %s abgelehnt – %s" % [id, why])
	return ""


## Optik des Durchgangs key bauen, falls sie fehlt, und zeigen (Tunnel erst beim ersten Zeigen); true = steht.
## key: die id aus add_tunnel/add_bridge oder ein Schlüssel, der sie als Teil enthält („tunnel:<id>:…“ aus
## underground_spaces). Brücken stehen seit dem Stadtbau.
func ensure_visual(key: String) -> bool:
	var p := _resolve(key)
	if p == null:
		return false
	if p.kind == BRIDGE:
		return not p.halves.is_empty()
	# Lange Röhren stückweise: gebaut wird, was die gerade gezeigten Fenster dieses Tunnels brauchen (underground_view fragt
	# hier, BEVOR sie aufschneidet, und verschiebt danach ihr Fenster ohne Rückfrage – _on_underground_changed baut nach)
	var ranges: Array = []
	if _interiors != null:
		ranges = _tunnel_ranges(p, _interiors.underground_spaces())
	return _show_tunnel(p, ranges)


## Kästen aller Brücken (Welt) – Flugwagen, Drohnen und Werbung weichen ihnen aus, street_wires spannt keine Leitung hindurch.
func bridge_boxes() -> Array[AABB]:
	var boxes: Array[AABB] = []
	for p: Passage in _passages.values():
		if p.kind != BRIDGE or not (p.alive[0] or p.alive[1]):
			continue
		var a := p.pts[0]
		var b := p.pts[p.pts.size() - 1]
		# Kasten des Baukastens (Deck, Borde, Rippen bzw. Portale), dazu Luft; schließt unseren eigenen Rahmen mit ein
		var box := SkybridgeKit.box_of(a, b, p.width, p.style, p.headroom)
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized() * BOX_MARGIN
		var side := Vector3(-along.z, 0.0, along.x).normalized() * (p.width / 2.0 + BOX_MARGIN)
		var low := minf(a.y, b.y) - BOX_BELOW
		var high := maxf(a.y, b.y) + BOX_ABOVE
		for corner: Vector3 in [a - along + side, a - along - side, b + along + side, b + along - side]:
			box = box.expand(Vector3(corner.x, low, corner.z))
			box = box.expand(Vector3(corner.x, high, corner.z))
		boxes.append(box)
	return boxes


## Linksklick (main.gd, VOR elevator_control.handle_click; target = Klickziel wie für den Laufbefehl): Liegt der Klick auf
## einem Kiosk (Kasten im Sehstrahl Kamera -> Ziel, oder höchstens ENTRANCE_CLICK_RADIUS neben der Tür) und steht ein
## ausgewählter Agent auf der Straße, laufen die Ausgewählten hin und hinunter; liegt er unten an einem leuchtenden EXIT, an
## dessen Ebene ein Ausgewählter steht, geht es hinauf. true = Klick verbraucht (auch beim toten Kiosk: Banner „ENTRANCE
## BLOCKED“). Keinen Bestätigungston – den spielt main.gd wie bei den anderen Klickzielen.
## Multiplayer Stufe 0 (2026-11-17): agents = die Agenten des Befehls (verbs_world, CLICK/ENTRANCE); null = Hülle für Altaufrufer,
## dann die Auswahl des lokalen Trupps wie bisher. eye = Kamera-Auge für den Gehäusetest (die Eingabestelle legt camera_eye() in
## den Befehl); null = die Kamera dieses Rechners (Hülle), INF = kein Gehäusetest, nur der Radius um die Tür (Treiber, Netz).
func handle_click(target: Vector3, agents = null, eye = null) -> bool:
	if _entrances.is_empty() or _interiors == null or not target.is_finite():
		return false
	_discover_controls()
	var group := _selected() if agents == null else _travelers(agents)
	if group.is_empty():
		return false
	var hit := _entrance_hit(target, group, camera_eye() if eye == null else eye)
	if hit.is_empty():
		return false
	var e: Entrance = hit["entrance"]
	if not _usable(e):
		_post("ENTRANCE BLOCKED" if bool(hit["down"]) else "EXIT BLOCKED", COL_WARN, [] if agents == null else agents)
		return true
	_start_trip(e, bool(hit["down"]), group, agents)
	return true


## Türpunkte der Kiosks, die die Auswahl gerade benutzen kann (Mauszeiger, target_info): die Kiosktür auf der Straße, wenn ein
## Ausgewählter draußen steht, und der EXIT unten, wenn einer auf dessen Ebene steht. Tote Kiosks fehlen.
func usable_entrances() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	if _entrances.is_empty() or _interiors == null:
		return spots
	_discover_controls()
	var outside := false
	var below := {}
	for agent in _selected():
		var level := int(_interiors.floor_of(agent))
		if level < 0:
			outside = true
		elif Levels.is_basement(level):
			var entry: Variant = _interiors.building_of(agent)
			if entry != null:
				below[_place_key(entry, level)] = true
	if not outside and below.is_empty():
		return spots
	for e: Entrance in _entrances.values():
		if not _usable(e):
			continue
		if outside:
			spots.append(e.door)
		if below.has(_place_key(e.entry, e.level)):
			spots.append(e.mouth)
	return spots


## Straßentüren aller lebenden Kiosks, unabhängig von der Auswahl (Minikarte: Marken, die nicht verschwinden, sobald der Trupp
## unten steht).
func all_entrances() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for e: Entrance in _entrances.values():
		if _usable(e):
			spots.append(e.door)
	return spots


## Kiosk im Strahl from -> to (Mauszeiger, target_info – genauer als die Bodenpunkte, weil ein Klick aufs Kioskdach den Boden
## dahinter träfe): Türpunkt des vordersten benutzbaren Kiosks, sonst Vector3.INF.
func entrance_under_ray(from: Vector3, to: Vector3) -> Vector3:
	var best := INF
	var door := Vector3.INF
	for e: Entrance in _entrances.values():
		if not _usable(e):
			continue
		var t := _ray_box(e, from, to)
		if t < best:
			best = t
			door = e.door
	return door


## Daten eines Kellereingangs (leer = unbekannt) – für Prüfungen, Editor und Mauszeiger.
func entrance_info(id: String) -> Dictionary:
	var e: Entrance = _entrances.get(id)
	if e == null:
		return {}
	return {"id": e.id, "kind": e.kind, "door": e.door, "forward": e.forward, "origin": e.origin, "size": e.size,
		"entry": e.entry, "level": e.level, "tunnel": e.tunnel, "mouth": e.mouth, "inward": e.inward, "spot": e.spot,
		"stand": e.stand, "alive": e.alive, "usable": _usable(e), "health": e.health, "wrecked": e.wrecked}


## ids aller Kellereingänge (Reihenfolge des Eintragens).
func entrance_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in _entrances.keys():
		ids.append(String(key))
	return ids


## LEBENDIGE STADT (Plan „Lebendige Stadt“ AP4, Nutzer 2026-10-20: „laufen durch, tunnel …“): Treppenbahn für einen PASSANTEN
## (scripts/characters/life_kiosks.gd) – NUR LESEN. Hier wird nichts gebucht: kein _transits/_trips-Eintrag, kein stairs_changed,
## kein _kiosk_open, kein begin_walk_transit/enter_level, keine Etagenkarte – also auch kein Schnitt im Boden. Der Passant geht die
## echten Stufen (walker.follow_script_path) bis depth Meter unter die Kiosktür und verschwindet dort im Schacht unter dem Boden
## (life_kiosks versteckt ihn, „drinnen“); hinauf dieselbe Bahn umgekehrt, aus dem Schacht heraus. Er kommt nie unten an der Tür
## oder im Keller an: Agenten dort sehen ihn nicht durchgehen.
##   down  [from: außen um die Kioskecke ->] stand -> Stufen bis zur Höhe door.y - depth (dort geschnitten, Punkt interpoliert)
##   up    Stufen ab door.y - depth hinauf -> stand -> eigener Platz vor der Tür (_street_spot, auf die Stadtkarte gerastet)
## Ohne Treppe des Baukastens gilt die Ersatztreppe (_fallback_stair). Leer = unbekannter oder toter Kiosk.
func npc_stair_path(id: String, down: bool, depth := 2.4, from := Vector3.INF) -> PackedVector3Array:
	var out := PackedVector3Array()
	var e: Entrance = _entrances.get(id)
	if e == null or not _usable(e) or e.stair_local.size() < 2 or not e.stand.is_finite():
		return out
	var stair := _stair_world(e)
	var cut_y := e.door.y - maxf(depth, 0.5)
	var run := PackedVector3Array()
	for i in stair.size():
		var p := stair[i]
		if p.y >= cut_y:
			run.append(p)
			continue
		if i > 0:
			var a := stair[i - 1]
			run.append(a.lerp(p, clampf((a.y - cut_y) / maxf(a.y - p.y, 0.0001), 0.0, 1.0)))
		else:
			run.append(p)
		break
	if run.size() < 2:
		return out
	if down:
		if from.is_finite():
			out.append_array(_street_approach(e, from))   # endet mit stand
		else:
			out.append(e.stand)
		out.append_array(run)
	else:
		run.reverse()
		out.append_array(run)
		out.append(e.stand)
		out.append(_street_spot(e, 0, 1, true))
	return _clean_path(out)


## LEBENDIGE STADT (AP4): Darf ein Passant diesen Kiosk JETZT betreten bzw. aus ihm kommen? Benutzbar (_usable), Treppe zu (kein
## Agent im Schacht: stair_open), keine Kolonne (_transits) und kein Gang eines Agenten dorthin (_trips). Agenten haben Vorrang, und
## auf der Bahn ist die Kollision aus – sie liefen durch den Passanten hindurch.
func npc_kiosk_ok(id: String) -> bool:
	var e: Entrance = _entrances.get(id)
	if e == null or not _usable(e) or e.stair_open:
		return false
	for stair: Stair in _transits:
		if stair.entrance == e:
			return false
	for trip: Variant in _trips:
		if trip is Trip and (trip as Trip).entrance == e:
			return false
	return true


## ids aller eingetragenen Tunnel und Brücken (Reihenfolge des Eintragens; abgelehnte fehlen) – für den Editor (Etappe 4,
## editor_underground._built_ids), statt in _passages zu greifen.
func passage_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in _passages.keys():
		ids.append(String(key))
	return ids


## Zahl der eingetragenen Durchgänge je Art – für die Zeile „UNDERGROUND: …“ des Stadtbaus.
func stats() -> Dictionary:
	var tunnels := 0
	var bridges := 0
	for p: Passage in _passages.values():
		if p.kind == TUNNEL:
			tunnels += 1
		else:
			bridges += 1
	return {"tunnels": tunnels, "bridges": bridges, "entrances": _entrances.size()}


## Daten eines Durchgangs (leer = unbekannt): {"id", "kind", "pts", "width", "split", "ends": [{"entry", "level"}, …],
## "alive": [bool, bool], "linked": bool} – für Prüfungen, Editor und Untergrund-Ansicht.
func info(key: String) -> Dictionary:
	var p := _resolve(key)
	if p == null:
		return {}
	var ends: Array = []
	for e: Dictionary in p.ends:
		ends.append({"entry": e["entry"], "level": e["level"], "floor_y": e["floor_y"]})
	return {"id": p.id, "kind": p.kind, "pts": p.pts, "width": p.width, "split": p.split, "ends": ends,
		"alive": [p.alive[0], p.alive[1]], "linked": p.link.is_valid(), "entrance": p.entrance,
		"chunks": p.chunks.size(), "health": p.health, "destroyed": p.destroyed, "buried": [p.buried[0], p.buried[1]],
		"mouth_health": [p.mouth_health[0], p.mouth_health[1]], "caves": p.caves.duplicate(), "severed": p.severed}


## Explosion bei pos (destruction.explosion, nur mit push_loose – siehe SPRENGEN im Kopf): Kiosks, Tunnelmünder, Tunnelstücke und
## Brücken in Reichweite nehmen Schaden; was auf 0 fällt, geht kaputt – Opfer, Kern (block_opening/cut_passage/remove_passage),
## Signal, alles im Bild der Explosion. Je Tunnel trifft eine Explosion nur EIN Element (das nächste: Mund oder Stück). Vorprüfung
## über grobe Kästen (Passage.bounds): Bei Explosionen fern jedes Durchgangs kostet das nur ein paar Kastenvergleiche.
func blast(pos: Vector3, radius: float, damage: float) -> void:
	if damage <= 0.0 or not pos.is_finite() or _interiors == null or (_passages.is_empty() and _entrances.is_empty()):
		return
	var reach := minf(BLAST_REACH, maxf(radius, 0.0) + 1.0)
	for e: Entrance in _entrances.values():
		if e.alive:
			_blast_kiosk(e, pos, reach, damage)
	for p: Passage in _passages.values():
		if p.kind == BRIDGE:
			if not p.destroyed and (p.alive[0] or p.alive[1]):
				_blast_bridge(p, pos, reach, damage)
		elif p.alive[0] or p.alive[1]:
			_blast_tunnel(p, pos, reach, damage)


## Alles abräumen (Editor-Neuaufbau ohne Bake): Optik, Kollision, Links, Annexe und Öffnungen, Kiosks; laufende Durchfahrten
## werden sofort beendet (niemand bleibt versteckt), Gänge vergessen.
## VERTRAG (Etappe 4) – Annexe stehen danach noch in building_interiors._by_cell (harmlos: dort steht das Haus ohnehin);
## sauber wird es erst mit einer Abmeldung im Kern.
func clear() -> void:
	_flush_transits(true)
	_trips.clear()
	set_process(false)
	crush_stats.clear()
	for p: Passage in _passages.values():
		_free_link(p)
		for e: Dictionary in p.ends:
			_forget_end(e["entry"], int(e["level"]), p.id)
	for e: Entrance in _entrances.values():
		if e.kind == ENTRANCE_CELLAR:
			_forget_end(e.entry, e.level, e.id)
		for carve: Node in e.carves:
			if is_instance_valid(carve) and not carve.is_queued_for_deletion():
				if carve.get_parent() != null:
					carve.get_parent().remove_child(carve)
				carve.queue_free()
		e.carves.clear()
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_passages.clear()
	_by_end.clear()
	_by_body.clear()
	_entrances.clear()
	_entrance_by_body.clear()


func _enter_tree() -> void:
	# HARTE REGEL: Kollision unter einer Navigationswurzel ginge in den Bake ein (5-s-Standbild bei jeder Änderung danach)
	if _navigation != null and is_instance_valid(_navigation):
		for root_name: String in ["sidewalks", "streets"]:
			var nav_root: Variant = _navigation.get(root_name)
			if nav_root is Node and (nav_root as Node).is_ancestor_of(self):
				push_error("PASSAGES: Passages hängt unter navigation.%s – die Durchgangskollision ginge in den Bake" % root_name)
	for p: Passage in _passages.values():
		_try_link(p)


## Links sind Server-RIDs ohne Knoten: Beim Abbau der Stadt selbst freigeben (sonst meldet Godot beim Beenden Lecks).
## Wer gerade durch einen Kiosk unterwegs (versteckt) ist, wird sichtbar zurückgestellt – nie bleibt eine Figur unsichtbar.
func _exit_tree() -> void:
	_flush_transits(false)
	_trips.clear()
	for p: Passage in _passages.values():
		_free_link(p)
	_free_dying_links()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for p: Passage in _passages.values():
			_free_link(p)
		_free_dying_links()


# ==============================================================================
#  EINTRAGEN
# ==============================================================================

func _add(spec: Dictionary, kind: String) -> String:
	var p := _parse(spec, kind)
	if p == null:
		return ""
	for e: Dictionary in p.ends:
		if e["entry"] != null and (e["entry"].floors as Dictionary).has(int(e["level"])):
			push_warning("PASSAGES: %s %s – Ebene %s ist schon gebaut, ihr fehlt die Annex-Navigation bis zum Neubau"
				% [kind, p.id, Levels.short_label(int(e["level"]))])
	# Öffnungen und Annexe zuerst: Sie gehen in den Bau der Ebenen ein (Wandlücken, Portal, Navigation der Hälfte). Das
	# hauslose Ende eines Kiosk-Tunnels hat weder Öffnung noch Annex: Der ganze Weg gehört dem Haus a.
	for e: Dictionary in p.ends:
		if e["entry"] != null:
			_interiors.add_opening(e["entry"], int(e["level"]), e["normal"], float(e["offset"]), p.width, p.id, true)
	for i in 2:
		if p.ends[i]["entry"] == null:
			continue
		for annex: Dictionary in _annexes(p, i):
			_interiors.add_annex(p.ends[i]["entry"], annex)
	if kind == TUNNEL:
		_build_tunnel_collision(p)
	else:
		_build_bridge(p)
	p.bounds = _bounds_of(p)
	_passages[p.id] = p
	for e: Dictionary in p.ends:
		if e["entry"] == null:
			continue
		var per: Dictionary = _by_end.get(e["entry"], {})
		var ids: Array = per.get(int(e["level"]), [])
		ids.append(p.id)
		per[int(e["level"])] = ids
		_by_end[e["entry"]] = per
		var on_body: Array = _by_body.get(int(e["body_id"]), [])
		on_body.append(p.id)
		_by_body[int(e["body_id"])] = on_body
	# Kiosk-Tunnel: Steht der Platzkiosk schon (andere Reihenfolge, z. B. Editor), jetzt verbinden
	if not p.entrance.is_empty() and _entrances.has(p.entrance):
		var kiosk: Entrance = _entrances[p.entrance]
		if kiosk.kind == ENTRANCE_PLAZA and kiosk.tunnel == p.id:
			_bind_plaza(kiosk, p)
	_try_link(p)
	return p.id


## Spec prüfen und in einen Passage-Datensatz übersetzen; null = abgelehnt (mit Grund).
func _parse(spec: Dictionary, kind: String) -> Passage:
	var id := String(spec.get("id", ""))
	if _interiors == null:
		push_error("PASSAGES: %s %s vor setup() eingetragen" % [kind, id])
		return null
	if id.is_empty():
		return _reject(kind, id, "keine id")
	if _passages.has(id) or _entrances.has(id):
		return _reject(kind, id, "id schon vergeben")
	var p := Passage.new()
	p.id = id
	p.kind = kind
	# --- Enden: registrierte Häuser, Ebenen, die es gibt ---
	for side: String in ["a", "b"]:
		var raw: Variant = spec.get(side)
		if not (raw is Dictionary):
			return _reject(kind, id, "Ende %s fehlt" % side)
		var end_spec: Dictionary = raw
		# Ende b eines TUNNELS darf ein Platzkiosk sein: kein Haus, gleiche Ebene und Höhe wie a (Sackgasse, Kopf)
		if side == "b" and end_spec.has("entrance"):
			p.entrance = String(end_spec.get("entrance", ""))
			if kind != TUNNEL or p.entrance.is_empty():
				return _reject(kind, id, "ein Kiosk-Ende {entrance} gibt es nur an Ende b eines Tunnels")
			p.ends.append({"entry": null, "level": int(p.ends[0]["level"]), "body_id": 0,
				"floor_y": float(p.ends[0]["floor_y"]), "entrance": p.entrance})
			continue
		var entry: Variant = end_spec.get("entry")
		if not _is_entry(entry):
			return _reject(kind, id, "Ende %s ist kein registriertes Haus" % side)
		var level := int(end_spec.get("level", Levels.OUTSIDE))
		if kind == TUNNEL and level < Levels.OUTSIDE:
			level = Levels.from_public(level)   # öffentliche -1/-2 aus Versehen: intern 28/29
		var body: Node3D = (entry as Object).get("body")
		if kind == TUNNEL:
			if not Levels.is_basement(level) or Levels.depth(level) > int(_interiors.basements_of(entry)):
				return _reject(kind, id, "Ende %s: Tunnel nur auf einer vorhandenen Kellerebene (Ebene %d)" % [side, level])
		else:
			var floor_count := int((entry as Object).get("floor_count"))
			if level < Config.BRIDGE_MIN_LEVEL or level >= floor_count:
				return _reject(kind, id, "Ende %s: Brücken nur auf Etage %d .. %d (Ebene %d)"
					% [side, Config.BRIDGE_MIN_LEVEL, floor_count - 1, level])
		p.ends.append({"entry": entry, "level": level, "body_id": body.get_instance_id(),
			"floor_y": float(_interiors.floor_world_y(entry, level))})
	if p.ends[0]["entry"] == p.ends[1]["entry"]:
		return _reject(kind, id, "beide Enden im selben Haus")
	if kind == BRIDGE and ((p.ends[0]["entry"] as Object).get("lift") as Dictionary).is_empty() \
			and ((p.ends[1]["entry"] as Object).get("lift") as Dictionary).is_empty():
		return _reject(kind, id, "keines der beiden Häuser hat einen Aufzug – niemand käme auf die Brücke")
	var ya := float(p.ends[0]["floor_y"])
	var yb := float(p.ends[1]["floor_y"])
	if absf(ya - yb) > LEVEL_TOLERANCE:
		return _reject(kind, id, "Fußböden %.2f / %.2f m – mehr als %.1f m auseinander" % [ya, yb, LEVEL_TOLERANCE])
	# --- Weg ---
	p.pts = _read_points(spec.get("pts"))
	if kind == BRIDGE and p.pts.size() > 2:
		p.pts = PackedVector3Array([p.pts[0], p.pts[p.pts.size() - 1]])   # Brücken sind gerade (SkybridgeKit: a -> b)
	if p.pts.size() < 2:
		return _reject(kind, id, "Weg braucht mindestens zwei Punkte")
	var default_width := Config.PASSAGE_TUNNEL_WIDTH if kind == TUNNEL else Config.PASSAGE_BRIDGE_WIDTH
	p.width = clampf(float(spec.get("width", default_width)), MIN_WIDTH, MAX_WIDTH)
	p.style = String(spec.get("style", "service" if kind == TUNNEL else SkybridgeKit.STYLE_GLASS))
	p.sign_text = String(spec.get("sign", ""))
	if kind == BRIDGE and String(spec.get("structure", "")) == "cables":
		var room: Variant = spec.get("headroom")
		if room is Vector2:
			p.headroom = room
		elif room is Array and (room as Array).size() >= 2:
			p.headroom = Vector2(float((room as Array)[0]), float((room as Array)[1]))
	for i in 2:
		var why := _facade(p, i) if p.ends[i]["entry"] != null else _dead_end(p)
		if not why.is_empty():
			return _reject(kind, id, "Ende %s: %s" % ["a" if i == 0 else "b", why])
	_measure(p)
	if p.length < MIN_LENGTH or p.length > MAX_LENGTH:
		return _reject(kind, id, "Weglänge %.2f m (erlaubt %.1f .. %.0f)" % [p.length, MIN_LENGTH, MAX_LENGTH])
	if not p.entrance.is_empty() and p.length < ENTRANCE_TUNNEL_MIN:
		return _reject(kind, id, "Gang zum Kiosk nur %.1f m (mindestens %.0f)" % [p.length, ENTRANCE_TUNNEL_MIN])
	# Fußboden entlang des Wegs: gleichmäßig von a nach b (höchstens 0,3 m Gefälle), die Angaben der Spec zählen nicht
	for k in p.pts.size():
		var v := p.pts[k]
		v.y = lerpf(ya, yb, p.arc[k] / p.length)
		p.pts[k] = v
	# --- Teilung ---
	if not p.entrance.is_empty():
		# Sackgasse zum Kiosk: keine Teilung, der Annex des Hauses a reicht bis DEAD_END_TRIM vor die Endwand
		p.split_s = p.length - DEAD_END_TRIM
	else:
		var keep := minf(MIN_SPLIT_GAP, p.length / 2.0)
		p.split_s = p.length / 2.0
		var wanted: Variant = spec.get("split")
		if kind == TUNNEL and (wanted is Vector3 or wanted is Vector2):
			var at: Vector3 = wanted if wanted is Vector3 else Vector3((wanted as Vector2).x, 0.0, (wanted as Vector2).y)
			p.split_s = _project(p, at)
		p.split_s = clampf(p.split_s, keep, p.length - keep)
		if kind == TUNNEL and p.pts.size() > 2:
			p.split_s = _straight_spot(p, p.split_s, p.width / 2.0 + SPLIT_BEND_CLEAR, keep)
	p.split = _point_at(p, p.split_s)
	if kind == TUNNEL:
		var foreign := _foreign_basement(p)
		if not foreign.is_empty():
			return _reject(kind, id, "führt durch den Keller von %s" % foreign)
	# --- Straßenbrücke: Flugwagen und Drohnen fliegen darunter ---
	if kind == BRIDGE:
		var deck := _street_deck(p, spec)
		if deck < Config.BRIDGE_STREET_MIN_DECK:
			return _reject(kind, id, "über der Straße nur mit Deck ab %.0f m (hier %.1f m)"
				% [Config.BRIDGE_STREET_MIN_DECK, deck])
	return p


## Deckhöhe über der Straße (m) – INF, wenn die Brücke über keine Straße führt. Straße heißt: spec "street": true oder
## "class": "street" (underground_plan), ohne beides eine Lücke über STREET_GAP (wie bisher) – und auf der Rasterstadt
## zusätzlich jede Probe unter dem Deck, die auf Fahrbahn liegt (_over_street). Gemessen wird das kleinste Deck über allen
## Straßenproben; über einer als Straße eingestuften Brücke ohne Proben (freie Karte) an der Teilung.
func _street_deck(p: Passage, spec: Dictionary) -> float:
	var street: Variant = spec.get("street")
	var klass: Variant = spec.get("class", "")   # underground_plan: "alley" | "court" | "street" | "file" | ...
	var flagged := false
	if street is bool:
		flagged = street
	elif klass is String and not (klass as String).is_empty():
		flagged = klass == "street"
	else:
		flagged = _flat_gap(p) > STREET_GAP
	var floor_y := minf(float(p.ends[0]["floor_y"]), float(p.ends[1]["floor_y"]))
	var deck := INF
	var steps := maxi(int(ceil(p.length / SAMPLE_STEP)), 1)
	for k in range(1, steps):
		var at := _point_at(p, p.length * float(k) / float(steps))
		if _over_street(at.x, at.z):
			deck = minf(deck, floor_y - (Terrain.ground_at(at.x, at.z) if Terrain.active else 0.0))
	if flagged and deck == INF:
		deck = floor_y - (Terrain.ground_at(p.split.x, p.split.z) if Terrain.active else 0.0)
	return deck


## Liegt (x, z) auf der Rasterstadt über offener Fahrbahn? Dieselbe Einteilung wie Terrain.ground_at: kein Block, keine
## Platte (Superblock), keine überdeckte Straße. Auf freien Karten (ground_override) nie – dort zählt die Angabe der Spec.
static func _over_street(x: float, z: float) -> bool:
	if Terrain.ground_override.is_valid():
		return false
	var bx := roundf(x / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var bz := roundf(z / Config.BLOCK_SPACING) * Config.BLOCK_SPACING
	var half := Config.SIDEWALK_SIZE / 2.0
	if absf(x - bx) <= half and absf(z - bz) <= half:
		return false
	var at := Vector3(x, 0.0, z)
	return not (Districts.in_superblock(at) or StreetLayout.covered(at))


## Fremder Keller im Weg? Ein Tunnel darf unter Häusern OHNE Keller hindurch (deren Wand wird beim Blick nur Gitter), aber
## nicht durch eine fremde Grube: Seine Röhre reicht bis zur Straße hinauf. Proben alle SAMPLE_STEP m, ohne die ersten und
## letzten FOREIGN_END_SKIP m an den eigenen Fassaden (dort schließen Nachbarhäuser bündig an); der Grundriss wird um die
## halbe Röhre (lichte Breite / 2 + Wand, 0,1 m Nachsicht) vergrößert. Grobtest je Haus über den Umkreis. Rückgabe: Name
## des Hauses (building_code, sonst Knotenname), leer = frei.
func _foreign_basement(p: Passage) -> String:
	var grow := p.width / 2.0 + SIDE_WALL - 0.1
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v: Vector3 in p.pts:
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
	var samples := PackedVector3Array()
	var s := FOREIGN_END_SKIP
	while s <= p.length - FOREIGN_END_SKIP:
		samples.append(_point_at(p, s))
		s += SAMPLE_STEP
	if samples.is_empty():
		return ""
	var own: Array = []
	for e: Dictionary in p.ends:
		if e["entry"] != null:
			own.append(e["entry"])
	for entry: Variant in _interiors.entries:
		if own.has(entry) or int(_interiors.basements_of(entry)) <= 0:
			continue
		var body: Variant = (entry as Object).get("body")
		if not (body is Node3D) or not is_instance_valid(body):
			continue
		var size: Vector3 = (entry as Object).get("size")
		var xf := _xform(body as Node3D)
		var reach := Vector2(size.x, size.z).length() / 2.0 + grow
		var c := Vector2(xf.origin.x, xf.origin.z)
		if c.x + reach < lo.x or c.x - reach > hi.x or c.y + reach < lo.y or c.y - reach > hi.y:
			continue
		var inv := xf.affine_inverse()
		for q: Vector3 in samples:
			# Abstand der Probe zum Grundriss (0 = darin): Die Röhre ist um die Mittellinie herum grow breit
			var local := inv * Vector3(q.x, xf.origin.y, q.z)
			var dx := maxf(absf(local.x) - size.x / 2.0, 0.0)
			var dz := maxf(absf(local.z) - size.z / 2.0, 0.0)
			if dx * dx + dz * dz < grow * grow:
				if _interiors.has_method("building_code"):
					return String(_interiors.building_code(entry))
				return String((body as Node3D).name)
	return ""


## Ab dieser Richtungsänderung (Bogenmaß) ist ein Zwischenpunkt ein KNICK; fast gerade Zwischenpunkte (eine Unterquerung
## mit Mittelpunkt) zählen nicht.
const BEND_ANGLE := 0.1


## Bogenstelle nahe s auf einem GERADEN Stück: mindestens clear von jedem Knick, mindestens end_clear von den Wegenden. Liegt
## s zu nah an einem Knick, rückt es auf die nächste freie Stelle. Findet sich keine (kurze Schenkel), bleibt es bei s
## (zwischen den Enden) – dann sucht _link_point seine Enden selbst.
static func _straight_spot(p: Passage, s: float, clear: float, end_clear: float) -> float:
	var lo := end_clear
	var hi := p.length - end_clear
	var edges: Array[float] = [lo]
	for k in range(1, p.pts.size() - 1):
		var d0 := Vector2(p.pts[k].x - p.pts[k - 1].x, p.pts[k].z - p.pts[k - 1].z)
		var d1 := Vector2(p.pts[k + 1].x - p.pts[k].x, p.pts[k + 1].z - p.pts[k].z)
		if d0.length() < 0.01 or d1.length() < 0.01 or absf(d0.angle_to(d1)) <= BEND_ANGLE:
			continue
		edges.append(p.arc[k] - clear)
		edges.append(p.arc[k] + clear)
	edges.append(hi)
	var best := clampf(s, minf(lo, hi), maxf(lo, hi))
	var best_d := INF
	for i in range(0, edges.size() - 1, 2):
		var a: float = edges[i]
		var b: float = edges[i + 1]
		if a > b:
			continue
		var at := clampf(s, a, b)
		if absf(at - s) < best_d:
			best_d = absf(at - s)
			best = at
	return best


## Hausloses Ende b eines Kiosk-Tunnels: Endpunkt bleibt, wo er ist (unter dem Kiosk), "out" zeigt vom Ende in den Tunnel.
func _dead_end(p: Passage) -> String:
	var n := p.pts.size()
	var e: Dictionary = p.ends[1]
	var into := Vector2(p.pts[n - 2].x - p.pts[n - 1].x, p.pts[n - 2].z - p.pts[n - 1].z)
	if into.length() < 0.05:
		return "Endstück zu kurz"
	e["normal"] = Vector3.ZERO
	e["offset"] = 0.0
	e["point"] = p.pts[n - 1]
	e["out"] = into.normalized()
	return ""


func _reject(kind: String, id: String, why: String) -> Passage:
	push_warning("PASSAGES: %s %s abgelehnt – %s" % [kind, id, why])
	return null


## Ist v ein registriertes Haus (Entry) von building_interiors? Erst über Felder prüfen: entries ist ein typisiertes
## Array, has() mit einem fremden Objekt meldete einen Typfehler.
func _is_entry(v: Variant) -> bool:
	if not (v is Object) or not is_instance_valid(v):
		return false
	var obj := v as Object
	var body: Variant = obj.get("body")
	if typeof(obj.get("floor_count")) != TYPE_INT or not (body is Node3D) or not is_instance_valid(body):
		return false
	return (_interiors.entries as Array).has(v)


## Punkte der Spec lesen: PackedVector3Array, Vector3, Vector2 (x/z) oder [x, z] / [x, y, z]; doppelte Punkte fallen weg.
static func _read_points(raw: Variant) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not (raw is Array or raw is PackedVector3Array or raw is PackedVector2Array):
		return out
	for v: Variant in raw:
		var point := Vector3.INF
		if v is Vector3:
			point = v
		elif v is Vector2:
			point = Vector3((v as Vector2).x, 0.0, (v as Vector2).y)
		elif v is Array and (v as Array).size() == 2:
			point = Vector3(float(v[0]), 0.0, float(v[1]))
		elif v is Array and (v as Array).size() >= 3:
			point = Vector3(float(v[0]), float(v[1]), float(v[2]))
		if point == Vector3.INF:
			continue
		if not out.is_empty():
			var last := out[out.size() - 1]
			if Vector2(point.x - last.x, point.z - last.z).length() < 0.05:
				continue
		out.append(point)
	return out


## Ende i auf seine Fassade legen und die Öffnung bestimmen (Wand, Lage entlang der Wand – LOKAL zum Körper, wie
## interior_kit sie erwartet: Tangente = normal x UP = (-n.z, 0, n.x)). Rückgabe: leer = gut, sonst der Grund.
func _facade(p: Passage, i: int) -> String:
	var e: Dictionary = p.ends[i]
	var entry: Object = e["entry"]
	var body: Node3D = entry.get("body")
	var size: Vector3 = entry.get("size")
	var xf := _xform(body)
	var inv := xf.affine_inverse()
	var n := p.pts.size()
	var at: Vector3 = p.pts[0] if i == 0 else p.pts[n - 1]
	var nxt: Vector3 = p.pts[1] if i == 0 else p.pts[n - 2]
	var local_at := inv * at
	var local_dir := inv.basis * (nxt - at)
	local_dir.y = 0.0
	# Welche Wand? Nach der Lage (der Punkt liegt auf einer Fassade: dort ist sein Anteil am halben Maß ~1); nur an einer
	# Ecke, wo beide gleich sind, entscheidet die Richtung des Wegs.
	var rx := absf(local_at.x) / maxf(size.x / 2.0, 0.01)
	var rz := absf(local_at.z) / maxf(size.z / 2.0, 0.01)
	var normal := Vector3.ZERO
	if absf(rx - rz) > 0.02 or local_dir.length() < 0.05:
		normal = Vector3(signf(local_at.x) if local_at.x != 0.0 else 1.0, 0.0, 0.0) if rx >= rz \
			else Vector3(0.0, 0.0, signf(local_at.z) if local_at.z != 0.0 else 1.0)
	else:
		normal = _snap_axis(local_dir)
	var face := size.x / 2.0 if absf(normal.x) > 0.5 else size.z / 2.0
	var along := size.z / 2.0 if absf(normal.x) > 0.5 else size.x / 2.0
	if absf(local_at.dot(normal) - face) > FACADE_TOLERANCE:
		return "Wegende %.1f m neben der Fassade" % absf(local_at.dot(normal) - face)
	if local_dir.length() >= 0.05 and local_dir.dot(normal) <= 0.0:
		return "der Weg führt ins Haus statt hinaus"
	var tangent := Vector3(-normal.z, 0.0, normal.x)
	var offset := local_at.dot(tangent)
	if absf(offset) > along - p.width / 2.0 - 0.05:
		return "Öffnung (%.1f m) passt nicht in die Wand (Lage %.1f, halbe Wand %.1f)" % [p.width, offset, along]
	var on_face := normal * face + tangent * offset
	on_face.y = local_at.y
	var world := xf * on_face
	var out := xf.basis * normal
	e["normal"] = normal
	e["offset"] = offset
	e["point"] = Vector3(world.x, at.y, world.z)
	e["out"] = Vector2(out.x, out.z).normalized()
	p.pts[0 if i == 0 else n - 1] = e["point"]
	return ""


static func _snap_axis(v: Vector3) -> Vector3:
	if absf(v.x) >= absf(v.z):
		return Vector3(signf(v.x) if v.x != 0.0 else 1.0, 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(v.z) if v.z != 0.0 else 1.0)


## Weltlage des Hauskörpers – im Stadtbau hängt er schon im Baum (register rechnet mit global_position); sonst die lokale.
static func _xform(body: Node3D) -> Transform3D:
	return body.global_transform if body.is_inside_tree() else body.transform


## Bogenlängen (waagerecht) und Gesamtlänge.
static func _measure(p: Passage) -> void:
	p.arc = PackedFloat32Array()
	var s := 0.0
	for k in p.pts.size():
		if k > 0:
			s += Vector2(p.pts[k].x - p.pts[k - 1].x, p.pts[k].z - p.pts[k - 1].z).length()
		p.arc.append(s)
	p.length = s


## Waagerechter Abstand der beiden Fassadenpunkte.
static func _flat_gap(p: Passage) -> float:
	var a := p.pts[0]
	var b := p.pts[p.pts.size() - 1]
	return Vector2(b.x - a.x, b.z - a.z).length()


## Punkt bei Bogenlänge s; vor dem Anfang und hinter dem Ende geradeaus verlängert (Link-Enden kurzer Verbinder liegen im Haus).
static func _point_at(p: Passage, s: float) -> Vector3:
	var n := p.pts.size()
	if s <= 0.0:
		return p.pts[0] + _dir_at(p, 0.0) * s
	if s >= p.length:
		return p.pts[n - 1] + _dir_at(p, p.length) * (s - p.length)
	for k in n - 1:
		if s <= p.arc[k + 1]:
			var seg := p.arc[k + 1] - p.arc[k]
			var t := (s - p.arc[k]) / seg if seg > 0.0001 else 0.0
			return p.pts[k].lerp(p.pts[k + 1], t)
	return p.pts[n - 1]


## Waagerechte Wegrichtung (a -> b) im Abschnitt bei s.
static func _dir_at(p: Passage, s: float) -> Vector3:
	var n := p.pts.size()
	var k := n - 2
	for j in n - 1:
		if s <= p.arc[j + 1]:
			k = j
			break
	var d := p.pts[k + 1] - p.pts[k]
	d.y = 0.0
	if d.length() < 0.0001:
		var out: Vector2 = p.ends[0].get("out", Vector2.RIGHT)
		return Vector3(out.x, 0.0, out.y)
	return d.normalized()


## Bogenlänge des Wegpunkts, der at (x/z) am nächsten liegt.
static func _project(p: Passage, at: Vector3) -> float:
	var best := p.length / 2.0
	var best_d := INF
	var q := Vector2(at.x, at.z)
	for k in p.pts.size() - 1:
		var u := Vector2(p.pts[k].x, p.pts[k].z)
		var v := Vector2(p.pts[k + 1].x, p.pts[k + 1].z)
		var seg := v - u
		var t := clampf((q - u).dot(seg) / maxf(seg.length_squared(), 0.000001), 0.0, 1.0)
		var d := q.distance_to(u + seg * t)
		if d < best_d:
			best_d = d
			best = p.arc[k] + (p.arc[k + 1] - p.arc[k]) * t
	return best


## Teilweg von s0 bis s1 (s0 <= s1), Punkte in Richtung a -> b.
static func _sub_path(p: Passage, s0: float, s1: float) -> PackedVector3Array:
	var out := PackedVector3Array([_point_at(p, s0)])
	for k in range(1, p.pts.size() - 1):
		if p.arc[k] > s0 + 0.01 and p.arc[k] < s1 - 0.01:
			out.append(p.pts[k])
	out.append(_point_at(p, s1))
	return out


## Annex-Rechtecke der Hälfte i (Schema bei building_interiors.add_annex): je Wegabschnitt zwischen Fassade und Teilung eins,
## am Fassadenende INTO_HOUSE ins Haus verlängert, an Knicken um die halbe Breite (deckt die Außenecke), an der Teilung
## GENAU dort endend – die 0,3 m Hysterese darüber hinaus legt building_interiors selbst drauf.
## yaw wie Node3D.rotation.y: Basis(UP, yaw) * RIGHT = Wegrichtung, half.x entlang des Wegs, half.y quer.
## Zusätzlich (außerhalb des Vertrags, darf ignoriert werden): "corners" (Welt x/z, umlaufend), "end" (0 = a, 1 = b),
## "facade" (Fassadenpunkt, Welt), "width".
func _annexes(p: Passage, i: int) -> Array[Dictionary]:
	var e: Dictionary = p.ends[i]
	var other: Dictionary = p.ends[1 - i]
	var path := _sub_path(p, 0.0, p.split_s) if i == 0 else _sub_path(p, p.split_s, p.length)
	if i == 1:
		path.reverse()   # immer von der Fassade zur Teilung
	var out_dir: Vector2 = e["out"]
	var result: Array[Dictionary] = []
	var n := path.size()
	for j in n - 1:
		var u := Vector2(path[j].x, path[j].z)
		var v := Vector2(path[j + 1].x, path[j + 1].z)
		var seg := v - u
		var dir := out_dir
		if seg.length() >= 0.01:
			dir = seg.normalized()
		elif n > 2:
			continue   # Doppelpunkt mitten im Weg
		var back := INTO_HOUSE if j == 0 else p.width / 2.0
		var fwd := 0.0 if j == n - 2 else p.width / 2.0
		var a := u - dir * back
		var b := v + dir * fwd
		var side := Vector2(-dir.y, dir.x) * (p.width / 2.0)
		result.append({
			"center": (a + b) / 2.0,
			"half": Vector2(a.distance_to(b) / 2.0, p.width / 2.0),
			"yaw": atan2(-dir.y, dir.x),
			"level": int(e["level"]),
			"floor_y": float(e["floor_y"]),
			"kind": p.kind,
			"passage": p.id,
			"split": p.split,
			"peer": other["entry"],
			"peer_level": int(other["level"]),
			"end": i,
			"facade": e["point"],
			"width": p.width,
			"corners": PackedVector2Array([a - side, b - side, b + side, a + side]),
		})
	return result


# ==============================================================================
#  NAVIGATION: der Link zwischen den beiden Hälften
# ==============================================================================

## Link setzen, sobald BEIDE Enden gebaut sind (vorher gibt es keine Region, an die er andocken könnte). Er liegt auf
## floor_map (Etagenkarte, Kantenverbindungen aus), beidseitig, nur für Innenräume (NAV_LAYER_INTERIOR).
func _try_link(p: Passage) -> void:
	if p.link.is_valid() or p.severed or not (p.alive[0] and p.alive[1]) or _interiors == null or not is_inside_tree():
		return   # severed: verschüttet bzw. eingestürzt (blast) – nie wieder ein Link
	if not p.entrance.is_empty():
		return   # Kiosk-Tunnel: eine Region (Annex des Hauses a), nichts zu verbinden
	var floor_map: RID = _interiors.floor_map
	if not floor_map.is_valid():
		return
	for e: Dictionary in p.ends:
		if not (e["entry"].floors as Dictionary).has(int(e["level"])):
			return
	var start := _link_point(p, 0)
	var finish := _link_point(p, 1)
	p.link = NavigationServer3D.link_create()
	NavigationServer3D.link_set_map(p.link, floor_map)
	NavigationServer3D.link_set_bidirectional(p.link, true)
	NavigationServer3D.link_set_navigation_layers(p.link, Config.NAV_LAYER_INTERIOR)
	NavigationServer3D.link_set_start_position(p.link, start)
	NavigationServer3D.link_set_end_position(p.link, finish)
	NavigationServer3D.link_set_owner_id(p.link, get_instance_id())


## Link-Ende auf Hälfte i: LINK_REACH hinter der Teilung, und von dort Richtung Fassade weiter, bis der Punkt mindestens
## LINK_GUARD neben jedem Rechteck der GEGENhälfte liegt. Ein Link dockt an das nächste Polygon im Umkreis an – läge sein
## Ende auch im Netz der Gegenhälfte (der Kern lässt die Hälften zur Rückfall-Überlappung ineinander reichen, Recast legt
## bis zu eine Zelle zu), verbände er die Hälfte mit sich selbst. Gemessen an einem L-Tunnel, dessen Schenkel kürzer als
## seine Breite sind: Bei 0,6 m endete der Weg an der Teilung. Gerade Durchgänge nehmen gleich den ersten Punkt.
## Findet sich keiner (Knick dicht an der Teilung), nimmt es den tiefsten: knapp hinter der Fassade im eigenen Haus.
func _link_point(p: Passage, i: int) -> Vector3:
	var others := _annexes(p, 1 - i)
	var reach := LINK_REACH
	var deepest := p.split_s + INTO_HOUSE if i == 0 else p.length - p.split_s + INTO_HOUSE
	var at := Vector3.ZERO
	while true:
		at = _point_at(p, p.split_s - reach if i == 0 else p.split_s + reach)
		if reach >= deepest or _rect_distance(others, Vector2(at.x, at.z)) >= LINK_GUARD:
			break
		reach = minf(reach + 0.25, deepest)
	at.y = float(p.ends[i]["floor_y"]) + InteriorFloors.NAV_Y
	return at


## Waagerechter Abstand eines Punkts zur Vereinigung gedrehter Annex-Rechtecke (0 = darin).
static func _rect_distance(rects: Array[Dictionary], q: Vector2) -> float:
	var best := INF
	for r: Dictionary in rects:
		var yaw := float(r["yaw"])
		var along := Vector2(cos(yaw), -sin(yaw))   # Basis(UP, yaw) * RIGHT in x/z
		var across := Vector2(-along.y, along.x)
		var rel := q - (r["center"] as Vector2)
		var half: Vector2 = r["half"]
		var dx := maxf(absf(rel.dot(along)) - half.x, 0.0)
		var dz := maxf(absf(rel.dot(across)) - half.y, 0.0)
		best = minf(best, Vector2(dx, dz).length())
	return best


func _free_link(p: Passage) -> void:
	if p.link.is_valid():
		NavigationServer3D.free_rid(p.link)
		p.link = RID()


## Ebene gebaut: Link setzen, falls jetzt beide Enden stehen. Steht gerade jemand in diesem Haus (occupied), kommt das
## Gegenende in die Vorab-Warteschlange des Kerns (1 Bau je 0,1-s-Takt) – so steht der Link, bevor jemand die Teilung
## erreicht. Nur bei occupied: Sonst baute jede Etage, die floor_life für Bewohner baut, eine Kette von Nachbaretagen.
func _on_floor_built(entry, level: int) -> void:
	for id: String in _ids_at(entry, level):
		var p: Passage = _passages.get(id)
		if p == null:
			continue
		_try_link(p)
		var i := 0 if p.ends[0]["entry"] == entry and int(p.ends[0]["level"]) == level else 1
		var other: Dictionary = p.ends[1 - i]
		if other["entry"] == null:
			continue   # hausloses Kiosk-Ende
		if p.alive[1 - i] and not p.severed and bool(entry.occupied) \
				and not (other["entry"].floors as Dictionary).has(int(other["level"])):
			_interiors.prefetch_floor(other["entry"], int(other["level"]))


func _ids_at(entry, level: int) -> Array:
	if entry == null or not _by_end.has(entry):
		return []
	return (_by_end[entry] as Dictionary).get(level, [])


func _forget_end(entry, level: int, id: String) -> void:
	if entry == null or not is_instance_valid(entry):
		return
	var annexes: Variant = entry.get("annexes")
	if annexes is Array:
		var keep: Array = []
		for annex: Variant in annexes:
			if not (annex is Dictionary and String((annex as Dictionary).get("passage", "")) == id):
				keep.append(annex)
		(annexes as Array).assign(keep)
	var openings: Variant = entry.get("openings")
	if openings is Dictionary and (openings as Dictionary).has(level):
		var keep_openings: Array = []
		for opening: Variant in (openings as Dictionary)[level]:
			if not (opening is Dictionary and String((opening as Dictionary).get("passage", "")) == id):
				keep_openings.append(opening)
		(openings as Dictionary)[level] = keep_openings


# ==============================================================================
#  KOLLISION
# ==============================================================================

## Tunnel: Bodenplatte, Seitenwände (unten LAYER_BUILDINGS, oben LAYER_RAILING) und Decke (LAYER_GROUND) je Wegabschnitt.
## Boden und Decke folgen dem (höchstens 0,3 m) Gefälle, die Wände stehen senkrecht auf Linien im Abstand der halben
## Breite mit Gehrung an den Knicken – so schließen auch die Außenecken.
func _build_tunnel_collision(p: Passage) -> void:
	var safe := p.id.validate_node_name()
	var solid := _body("TunnelSolid_" + safe, Config.LAYER_BUILDINGS, p)
	var rails := _body("TunnelRails_" + safe, Config.LAYER_RAILING, p)
	var lid := _body("TunnelLid_" + safe, Config.LAYER_GROUND, p)
	var n := p.pts.size()
	var across := p.width + 2.0 * SIDE_WALL
	for k in n - 1:
		var u := p.pts[k]
		var v := p.pts[k + 1]
		var basis := _seg_basis(u, v, true)
		var along := basis.x
		var seg_len := u.distance_to(v)
		if seg_len < 0.01:
			continue
		var joint := p.width / 2.0 + SIDE_WALL
		var back_floor := FLOOR_INTO_HOUSE if k == 0 else joint
		var fwd_floor := FLOOR_INTO_HOUSE if k == n - 2 else joint
		var back_lid := 0.0 if k == 0 else joint
		var fwd_lid := 0.0 if k == n - 2 else joint
		var floor_mid := (u - along * back_floor + v + along * fwd_floor) / 2.0
		_add_box(solid, Transform3D(basis, floor_mid - basis.y * (SLAB / 2.0)), Vector3(seg_len + back_floor + fwd_floor, SLAB, across))
		var lid_mid := (u - along * back_lid + v + along * fwd_lid) / 2.0
		_add_box(lid, Transform3D(basis, lid_mid + basis.y * (TUNNEL_CLEAR + SLAB / 2.0)), Vector3(seg_len + back_lid + fwd_lid, SLAB, across))
	for sign_side: float in [-1.0, 1.0]:
		var line := _offset_line(p.pts, sign_side * (p.width / 2.0 + SIDE_WALL / 2.0))
		for k in line.size() - 1:
			var u := line[k]
			var v := line[k + 1]
			var seg_len := Vector2(v.x - u.x, v.z - u.z).length()
			if seg_len < 0.01:
				continue
			var basis := _seg_basis(u, v, false)
			var base := minf(u.y, v.y)
			var rise := absf(u.y - v.y)
			var mid := (u + v) / 2.0
			var low_h := Config.RAIL_HEIGHT + rise
			_add_box(solid, Transform3D(basis, Vector3(mid.x, base + low_h / 2.0, mid.z)), Vector3(seg_len, low_h, SIDE_WALL))
			var high_h := TUNNEL_CLEAR - Config.RAIL_HEIGHT
			_add_box(rails, Transform3D(basis, Vector3(mid.x, base + low_h + high_h / 2.0, mid.z)), Vector3(seg_len, high_h, SIDE_WALL))
	# Kiosk-Tunnel: Endwand hinter dem Ende b (dort malt der Baukasten den grünen Ausgang samt EXIT), Schichtung wie die
	# Seitenwände – unten trägt sie Kugeln, oben hält sie nur Figuren (Kamerastrahl, siehe Kopf)
	if not p.entrance.is_empty():
		var end := p.pts[n - 1]
		var out := _dir_at(p, p.length)
		var wall_basis := _seg_basis(end, end + out, false)
		var at := end + out * (SIDE_WALL / 2.0)
		_add_box(solid, Transform3D(wall_basis, at + Vector3.UP * (Config.RAIL_HEIGHT / 2.0)),
			Vector3(SIDE_WALL, Config.RAIL_HEIGHT, across))
		var upper := TUNNEL_CLEAR - Config.RAIL_HEIGHT
		_add_box(rails, Transform3D(wall_basis, at + Vector3.UP * (Config.RAIL_HEIGHT + upper / 2.0)),
			Vector3(SIDE_WALL, upper, across))


## Brücke: zwei Hälften aus SkybridgeKit (je ein StaticBody3D, Deck LAYER_BUILDINGS, Geländer LAYER_RAILING), dauerhaft.
## Fehlt einer Hälfte die Kollision, legen wir Deck und Brüstungen nach; liefert der Baukasten gar keine Hälften, baut
## _fallback_half eine schlichte (Deck, Brüstungen, zwei Leuchtlinien) – so bleibt die Brücke begehbar.
func _build_bridge(p: Passage) -> void:
	var a := p.pts[0]
	var b := p.pts[p.pts.size() - 1]
	var made: Variant = SkybridgeKit.build(_materials, a, b, p.width, p.style, p.sign_text, p.headroom)
	var halves: Array = []
	if made is Dictionary:
		var raw: Variant = (made as Dictionary).get("halves", [])
		if raw is Array:
			halves = raw
	if halves.size() == 2 and halves[0] is StaticBody3D and halves[1] is StaticBody3D:
		for i in 2:
			var half: StaticBody3D = halves[i]
			half.name = "BridgeHalf%d_%s" % [i, p.id.validate_node_name()]   # der Baukasten nennt jede Hälfte gleich
			if half.get_parent() == null:
				_root.add_child(half)
			if half.collision_layer == 0:
				half.collision_layer = Config.LAYER_BUILDINGS
			half.set_meta("passage", p.id)
			if half.find_children("*", "CollisionShape3D", true, false).is_empty():
				_deck_collision(p, i, half)
		p.halves = halves
		return
	for h: Variant in halves:
		if h is Node and is_instance_valid(h) and (h as Node).get_parent() == null:
			(h as Node).queue_free()
	p.halves = [_fallback_half(p, 0), _fallback_half(p, 1)]
	p.own_halves = true


## Deck (LAYER_BUILDINGS, am Körper half) und zwei Brüstungen (LAYER_RAILING, eigener Kindkörper) der Hälfte i: von der
## Fassade (0,1 m hinein, keine Fuge) bis zur Teilung.
func _deck_collision(p: Passage, i: int, half: StaticBody3D) -> void:
	var from: Vector3 = p.pts[0] if i == 0 else p.pts[p.pts.size() - 1]
	var basis := _seg_basis(from, p.split, true)
	var seg_len := from.distance_to(p.split)
	var mid := (from - basis.x * 0.1 + p.split) / 2.0
	var frame := half.transform   # half hängt unter _root (Weltkoordinaten)
	_add_box(half, frame.affine_inverse() * Transform3D(basis, mid - basis.y * (DECK / 2.0)),
		Vector3(seg_len + 0.1, DECK, p.width + 2.0 * SILL))
	var rails := StaticBody3D.new()
	rails.name = "Rails"
	rails.collision_layer = Config.LAYER_RAILING
	rails.collision_mask = 0
	half.add_child(rails)
	for sign_side: float in [-1.0, 1.0]:
		var at := mid + basis.z * sign_side * (p.width / 2.0 + SILL / 2.0) + basis.y * (Config.RAIL_HEIGHT / 2.0)
		_add_box(rails, frame.affine_inverse() * Transform3D(basis, at), Vector3(seg_len + 0.1, Config.RAIL_HEIGHT, SILL))


## Ersatzhälfte, falls SkybridgeKit keine liefert: Körper in Weltkoordinaten mit Deck, Brüstungen und schlichter Optik.
func _fallback_half(p: Passage, i: int) -> StaticBody3D:
	var half := StaticBody3D.new()
	half.name = "BridgeHalf%d_%s" % [i, p.id.validate_node_name()]
	half.collision_layer = Config.LAYER_BUILDINGS
	half.collision_mask = 0
	half.set_meta("passage", p.id)
	_root.add_child(half)
	_deck_collision(p, i, half)
	var from: Vector3 = p.pts[0] if i == 0 else p.pts[p.pts.size() - 1]
	var basis := _seg_basis(from, p.split, true)
	var seg_len := from.distance_to(p.split)
	var mid := (from + p.split) / 2.0
	var deck := MeshInstance3D.new()
	deck.mesh = MeshFactory.box(Vector3(seg_len, DECK, p.width + 2.0 * SILL))
	deck.material_override = _mat("steel")
	deck.transform = Transform3D(basis, mid - basis.y * (DECK / 2.0))
	half.add_child(deck)
	for sign_side: float in [-1.0, 1.0]:
		var line := MeshInstance3D.new()
		line.mesh = MeshFactory.box(Vector3(seg_len, 0.05, 0.06))
		line.material_override = _mat("glow")
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.transform = Transform3D(basis, mid + basis.z * sign_side * (p.width / 2.0 + SILL / 2.0)
			+ basis.y * Config.RAIL_HEIGHT)
		half.add_child(line)
	return half


## Abschnitt u -> v als Basis: x entlang (geneigt oder waagerecht), y oben, z quer – rechtshändig.
static func _seg_basis(u: Vector3, v: Vector3, sloped: bool) -> Basis:
	var along := v - u
	if not sloped:
		along.y = 0.0
	if along.length() < 0.0001:
		along = Vector3.RIGHT
	along = along.normalized()
	var side := along.cross(Vector3.UP)
	if side.length() < 0.0001:
		side = Vector3.BACK
	side = side.normalized()
	return Basis(along, side.cross(along).normalized(), side)


## Linie im waagerechten Abstand off neben pts (Gehrung an den Knicken, sehr spitze Knicke begrenzt), y wie pts.
static func _offset_line(pts: PackedVector3Array, off: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	for j in n:
		var n_in := Vector2.ZERO
		var n_out := Vector2.ZERO
		if j > 0:
			var d := Vector2(pts[j].x - pts[j - 1].x, pts[j].z - pts[j - 1].z).normalized()
			n_in = Vector2(-d.y, d.x)
		if j < n - 1:
			var d := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).normalized()
			n_out = Vector2(-d.y, d.x)
		var m := n_out if j == 0 else n_in
		if j > 0 and j < n - 1:
			m = n_in + n_out
			if m.length() < 0.001:
				m = n_in
			else:
				m = m.normalized()
				m /= maxf(m.dot(n_in), 0.35)
		out.append(Vector3(pts[j].x + m.x * off, pts[j].y, pts[j].z + m.y * off))
	return out


func _body(body_name: String, layer: int, p: Passage) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = layer
	body.collision_mask = 0
	body.set_meta("passage", p.id)
	_root.add_child(body)
	p.bodies.append(body)
	return body


static func _add_box(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(size.x, 0.02), maxf(size.y, 0.02), maxf(size.z, 0.02))
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.transform = xf
	body.add_child(holder)


# ==============================================================================
#  OPTIK DER TUNNEL (bei Bedarf)
# ==============================================================================

## underground_spaces hat sich geändert: Tunnel zeigen, deren Ende als Keller gezeigt wird oder in denen jemand steht
## (Raum der Art "tunnel"), alle anderen ausblenden. Kappen der Röhre folgen den gezeigten Enden. Nebenbei merken wir uns
## die Akzentfarbe gezeigter Keller: Die Röhre leuchtet in der Farbe des Hauses, aus dem man sie zuerst sieht.
## Lange Röhren: nur die Stücke, die ein gezeigtes Fenster braucht (_tunnel_ranges, Kopf).
func _on_underground_changed() -> void:
	if _interiors == null:
		return
	var spaces: Array = _interiors.underground_spaces()
	var any_tunnel := false
	for p: Passage in _passages.values():
		if p.kind == TUNNEL:
			any_tunnel = true
			break
	if not any_tunnel:
		return
	for space: Dictionary in spaces:
		if String(space.get("kind", "")) == "basement":
			var accent: Variant = space.get("accent")
			if accent is Color and space.get("entry") != null:
				_accents[space.get("entry")] = accent
	for p: Passage in _passages.values():
		if p.kind != TUNNEL:
			continue
		var ranges := _tunnel_ranges(p, spaces)
		if not ranges.is_empty():
			_show_tunnel(p, ranges)
		elif p.visual != null:
			p.visual.visible = false


## Fenster (Bogenlänge von/bis auf p.pts), die die gezeigten Räume von diesem Tunnel brauchen; leer = er wird nicht gezeigt.
##   Keller an einem Ende gezeigt   -> END_PEEK m ab diesem Ende (so weit sieht man durch den offenen Mund hinein)
##   Tunnelhälfte gezeigt           -> ihr Fenster (Mitte auf den Weg gelegt, halbe Länge = größere der halben Maße)
func _tunnel_ranges(p: Passage, spaces: Array) -> Array:
	var ranges: Array = []
	# Kiosktreppe eines Platzkiosks in Benutzung (Etappe 3b): Die Stufen enden am Tunnelende – das Stück dort muss stehen, auch wenn
	# das Fenster des Kerns (um den Tunnelmund am Haus) es nicht erreicht
	if not p.entrance.is_empty() and _stair_shown(p.entrance):
		ranges.append(Vector2(maxf(p.length - END_PEEK, 0.0), p.length))
	for space: Variant in spaces:
		if not (space is Dictionary):
			continue
		var s: Dictionary = space
		var kind := String(s.get("kind", ""))
		if kind == "basement":
			var level := int(s.get("level", Levels.OUTSIDE))
			for i in 2:
				if p.ends[i]["entry"] != null and p.ends[i]["entry"] == s.get("entry") and int(p.ends[i]["level"]) == level:
					ranges.append(Vector2(0.0, END_PEEK) if i == 0 else Vector2(p.length - END_PEEK, p.length))
		elif kind == "tunnel":
			var named := _resolve(String(s.get("passage", "")))
			if named == null:
				named = _resolve(String(s.get("key", "")))
			if named != p:
				continue
			var center: Variant = s.get("center")
			var half: Variant = s.get("half")
			if not (center is Vector3) or not (half is Vector3):
				ranges.append(Vector2(0.0, p.length))
				continue
			var mid := _project(p, center as Vector3)
			var reach := maxf((half as Vector3).x, (half as Vector3).z)
			ranges.append(Vector2(mid - reach, mid + reach))
	return ranges


## Durchgang zu einem Schlüssel: die id selbst oder ein Schlüssel, der sie als Teil enthält ("tunnel:<id>:…").
func _resolve(key: String) -> Passage:
	if key.is_empty():
		return null
	if _passages.has(key):
		return _passages[key]
	for part: String in key.split(":"):
		if _passages.has(part):
			return _passages[part]
	return null


## Tunneloptik bauen (beim ersten Mal), Röhre und Schutt an den Stand anpassen, zeigen. false = nichts mehr da.
## ranges: gezeigte Fenster (siehe _tunnel_ranges); leer = die ganze Röhre.
func _show_tunnel(p: Passage, ranges: Array = []) -> bool:
	if not (p.alive[0] or p.alive[1]):
		return false
	if p.visual == null:
		p.visual = Node3D.new()
		p.visual.name = "Tunnel_" + p.id.validate_node_name()
		_root.add_child(p.visual)
	p.ranges = ranges
	_refresh_fixture(p)
	_refresh_liner(p)
	_refresh_scars(p)
	p.visual.visible = true
	return true


func _end_shown(p: Passage, i: int) -> bool:
	var e: Dictionary = p.ends[i]
	var entry: Object = e["entry"]
	if entry == null or not is_instance_valid(entry):
		return false   # hausloses Kiosk-Ende: dort steht immer der grüne Ausgang (Kappe "exit", _refresh_liner)
	return p.alive[i] and bool(entry.get("occupied")) and int(entry.get("shown_floor")) == int(e["level"])


## Röhre (UndergroundKit.tunnel_liner, samt SCHOTT an der Teilung – dort fällt das door_passed-Paar) in Stücken (_plan_chunks):
## kurze Tunnel in einem, lange in Stücken von etwa CHUNK_LENGTH, jedes erst gebaut, wenn ein gezeigtes Fenster es braucht
## (p.ranges + CHUNK_MARGIN), versteckt, wenn keins mehr in CHUNK_KEEP liegt. Neu geplant nur nach einem Einsturz: dann bloß
## die überlebende Hälfte bis zur Teilung (Schott dort, die Schuttwand davor). Die Kappen (Ende, dessen Keller gerade NICHT
## gezeigt wird – sonst sähe man durchs Portal ins Leere) schaltet set_portal_caps um, ohne neu zu bauen; Fugen zwischen
## zwei Stücken haben nie eine Kappe.
func _refresh_liner(p: Passage) -> void:
	var caps: Array = [not _end_shown(p, 0), not _end_shown(p, 1)]
	if not p.alive[1]:
		caps[1] = true
	elif not p.alive[0]:
		caps[0] = true
	var state := "%s/%s" % [p.alive[0], p.alive[1]]
	var s_from := 0.0
	var s_to := p.length
	if not p.alive[1]:
		s_to = p.split_s
	elif not p.alive[0]:
		s_from = p.split_s
	if state != p.liner_state or p.chunks.is_empty():
		for c: Dictionary in p.chunks:
			var old: Variant = c.get("node")
			if old is Node and is_instance_valid(old):
				p.visual.remove_child(old as Node)
				(old as Node).queue_free()
		p.chunks = _plan_chunks(p, s_from, s_to)
		p.liner_state = state
		var a := _point_at(p, s_from)
		var b := _point_at(p, s_to)
		p.liner_height = _ground_top(p) - minf(a.y, b.y)
	for c: Dictionary in p.chunks:
		var s0 := float(c["s0"])
		var s1 := float(c["s1"])
		var first := s0 <= s_from + 0.01
		var last := s1 >= s_to - 0.01
		# Ende b eines Kiosk-Tunnels: "exit" = grüner Ausgang mit EXIT-Schild (UndergroundKit), immer sichtbar
		var end_cap: Variant = "exit" if not p.entrance.is_empty() else bool(caps[1])
		var chunk_caps: Array = [bool(caps[0]) and first, end_cap if last else false]
		var node: Variant = c.get("node")
		if node == null and _wanted(p.ranges, s0, s1, CHUNK_MARGIN):
			node = _build_chunk(p, s0, s1, first, last, chunk_caps, s_from, s_to)
			c["node"] = node
		if node is Node3D and is_instance_valid(node):
			(node as Node3D).visible = _wanted(p.ranges, s0, s1, CHUNK_KEEP)
			UndergroundKit.set_portal_caps(node as Node3D, chunk_caps)


## Berührt [s0, s1] eines der Fenster (um margin vergrößert)? Keine Fenster = ja (ganze Röhre).
static func _wanted(ranges: Array, s0: float, s1: float, margin: float) -> bool:
	if ranges.is_empty():
		return true
	for r: Variant in ranges:
		if r is Vector2 and (r as Vector2).x - margin <= s1 and (r as Vector2).y + margin >= s0:
			return true
	return false


## Stücke der Röhre von s_from bis s_to: eines bis CHUNK_SPLIT_MIN, sonst gleich lange um CHUNK_LENGTH. Fugen liegen auf
## geraden Stücken (mindestens die Tunnelbreite von jedem Knick, _straight_spot) – dort stoßen zwei rechtwinklig abgeschnittene
## Röhren sauber aneinander; an einem Knick klaffte die Gehrung.
func _plan_chunks(p: Passage, s_from: float, s_to: float) -> Array:
	var cuts: Array[float] = [s_from]
	var span := s_to - s_from
	if span > CHUNK_SPLIT_MIN:
		var count := ceili(span / CHUNK_LENGTH)
		var step := span / float(count)
		for k in range(1, count):
			var at := _straight_spot(p, s_from + step * float(k), p.width, CHUNK_MIN)
			if at > cuts[cuts.size() - 1] + CHUNK_MIN and at < s_to - CHUNK_MIN:
				cuts.append(at)
	cuts.append(s_to)
	var chunks: Array = []
	for k in cuts.size() - 1:
		chunks.append({"s0": cuts[k], "s1": cuts[k + 1], "node": null})
	return chunks


## Ein Stück der Röhre bauen und einhängen. Das Schott (und die Bodenschrift) bekommt das Stück mit der Teilung; die anderen
## legen das Schott, das der Baukasten immer zeichnet, auf eine ihrer Fugen – dort liest es sich als Abschnittsrahmen.
## arc_info (UndergroundKit.tunnel_liner): Bogen des Stückanfangs und Länge der ganzen gezeigten Röhre (s_from..s_to) – Ringe,
## Leuchten und Kilometrierung laufen über die Fugen weiter, an einer Fuge stehen keine Ecklinien und Wandstirnen.
func _build_chunk(p: Passage, s0: float, s1: float, first: bool, last: bool, caps: Array, s_from: float,
		s_to: float) -> Node3D:
	var path := _sub_path(p, s0, s1)
	var split := p.split
	var stencil := p.sign_text
	if not (first and last) and (p.split_s < s0 - 0.01 or p.split_s > s1 + 0.01):
		split = _point_at(p, s1) if not last else _point_at(p, s0)
		stencil = ""
	if p.accent.a <= 0.0:
		p.accent = _accent_for(p)
	var arc_info := Vector2(0.0, -1.0) if first and last else Vector2(s0 - s_from, s_to - s_from)
	var liner := UndergroundKit.tunnel_liner(_materials, path, p.width, p.liner_height, caps, split, p.accent, stencil, arc_info)
	if liner == null:
		return null
	liner.name = "Liner_%d" % roundi(s0)
	p.visual.add_child(liner)
	return liner


## Leuchtfarbe der Röhre: die des ersten Hauses, dessen Keller wir gezeigt gesehen haben; sonst die Vorgabe des Baukastens.
func _accent_for(p: Passage) -> Color:
	for e: Dictionary in p.ends:
		if e["entry"] != null and _accents.has(e["entry"]):
			return _accents[e["entry"]]
	return UndergroundKit.DEFAULT_ACCENT


## Nach einem Einsturz die Schuttwand (UndergroundKit.rubble_wall) auf der Seite des überlebenden Hauses, Vorderseite zu
## ihm hin (das Schott zeichnet die Röhre selbst). Kiosk-Tunnel haben keine: Mit ihrem einzigen Haus geht alles.
func _refresh_fixture(p: Passage) -> void:
	var state := "%s/%s" % [p.alive[0], p.alive[1]]
	if state == p.fixture_state and (p.fixture == null or is_instance_valid(p.fixture)):
		return
	if p.fixture != null and is_instance_valid(p.fixture):
		p.visual.remove_child(p.fixture)
		p.fixture.queue_free()
	p.fixture = null
	p.fixture_state = state
	if p.alive[0] != p.alive[1] and p.entrance.is_empty():
		var survivor := 0 if p.alive[0] else 1
		var toward := -_dir_at(p, p.split_s) if survivor == 0 else _dir_at(p, p.split_s)
		var at := _point_at(p, p.split_s + (-RUBBLE_BACK if survivor == 0 else RUBBLE_BACK))
		p.fixture = UndergroundKit.rubble_wall(_materials, at, toward, p.width)
	if p.fixture != null:
		p.visual.add_child(p.fixture)


## Oberkante des Bodens über dem Tunnel (Welt): die niedrigste der Hausunterkanten und – mit Gelände – der Bodenproben
## entlang des Wegs. Nur der Rückfall des Baukastens (der misst die Wandhöhe je Ecke selbst); lieber eine Handbreit zu
## tief als eine dunkle Lippe über dem Gehweg.
func _ground_top(p: Passage) -> float:
	var top := INF
	for e: Dictionary in p.ends:
		if e["entry"] != null and is_instance_valid(e["entry"]):
			top = minf(top, float(_interiors.floor_world_y(e["entry"], 0)))
	if Terrain.active:
		var steps := maxi(int(ceil(p.length / 2.0)), 1)
		for k in steps + 1:
			var at := _point_at(p, p.length * float(k) / float(steps))
			top = minf(top, Terrain.ground_at(at.x, at.z))
	else:
		top = minf(top, 0.0)
	return top


## Materialien des Brücken-Ersatzbaus aus der MaterialLibrary (dort gecacht, nie verändert); ohne Bibliothek (Tests)
## eigene, einmal gebaut.
func _mat(kind: String) -> Material:
	if _materials != null:
		return _materials.make(FALLBACK_STEEL, 0.45, 0.6) if kind == "steel" \
			else _materials.emissive(FALLBACK_GLOW, FALLBACK_GLOW_ENERGY)
	if not _fallback_mats.has(kind):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = FALLBACK_STEEL if kind == "steel" else FALLBACK_GLOW
		if kind != "steel":
			mat.emission_enabled = true
			mat.emission = FALLBACK_GLOW
			mat.emission_energy_multiplier = FALLBACK_GLOW_ENERGY
		_fallback_mats[kind] = mat
	return _fallback_mats[kind]


# ==============================================================================
#  EINSTURZ
# ==============================================================================

## Ein Haus ist eingestürzt (building_interiors.remove_building, Signal kommt zuletzt): Seine Tunnelhälften enden hier, seine
## BRÜCKEN gehen ganz (_collapse -> _destroy_bridge). Die Leute auf seinen eigenen Hälften hat der Kern schon abgemeldet –
## destruction._entomb tötet sie vorher (Brückenhälfte: sichtbar, sie fallen), remove_building mit rescue setzt sie vor die Tür.
## Die Weltkarte bleibt unberührt – nur der Link auf floor_map geht.
func _on_building_removed(body: Node3D) -> void:
	if body == null:
		return
	var key := body.get_instance_id()
	for id: String in _by_body.get(key, []):
		var p: Passage = _passages.get(id)
		if p == null:
			continue
		for i in 2:
			if int(p.ends[i]["body_id"]) == key:
				_collapse(p, i)
	_by_body.erase(key)
	# Kellerkiosks dieses Hauses (Platzkiosks hängen am Tunnel: _collapse schaltet sie ab)
	for id: String in _entrance_by_body.get(key, []):
		var e: Entrance = _entrances.get(id)
		if e != null:
			_kill_entrance(e)
	_entrance_by_body.erase(key)


func _collapse(p: Passage, i: int) -> void:
	if not p.alive[i]:
		return
	var entry: Variant = p.ends[i]["entry"]
	if p.kind == BRIDGE:
		# Die ganze Brücke stürzt mit (siehe BRÜCKE unter SPRENGEN im Kopf): genau der Weg der Sprengung – Opfer auf beiden Hälften,
		# beide Hälften fallen, Kern remove_passage (die Brückentür des stehenden Hauses geht zu), Link weg, bridge_destroyed. Wucht
		# der Opfer von der jeweils nächsten Fassade weg, hinaus in die Lücke (_push_origin). Kein Stummel, keine Sperre an der Teilung.
		var from: Variant = p.ends[i].get("point")
		_destroy_bridge(p, from if from is Vector3 else p.split, i)
		_by_end.erase(entry)
		return
	p.alive[i] = false
	_free_link(p)
	if _by_end.has(entry):
		_by_end.erase(entry)
	var survivor := 1 - i
	# Tunnel. Ein Kiosk-Tunnel hat nur EIN Haus: Mit ihm ist der ganze Gang weg und der Platzkiosk tot.
	if not p.entrance.is_empty():
		p.alive[survivor] = false
		var kiosk: Entrance = _entrances.get(p.entrance)
		if kiosk != null:
			_kill_entrance(kiosk)
	if not p.alive[survivor]:
		# beide Häuser weg: niemand kommt mehr hinein – Optik und Kollision gehen
		if p.visual != null and is_instance_valid(p.visual):
			p.visual.queue_free()
		p.visual = null
		p.chunks.clear()
		p.fixture = null
		for body: Node in p.bodies:
			if is_instance_valid(body):
				body.queue_free()
		p.bodies.clear()
		return
	# Schuttwand: Kollision sofort (LAYER_BUILDINGS, hält Figuren und Kugeln), Optik mit dem nächsten Zeigen bzw. jetzt
	var at := _point_at(p, p.split_s + (-RUBBLE_BACK if survivor == 0 else RUBBLE_BACK))
	var wall := _body("TunnelRubble_" + p.id.validate_node_name(), Config.LAYER_BUILDINGS, p)
	var wall_basis := _seg_basis(at, at + _dir_at(p, p.split_s), false)
	_add_box(wall, Transform3D(wall_basis, at + Vector3.UP * (TUNNEL_CLEAR / 2.0)), Vector3(BLOCKER_DEPTH, TUNNEL_CLEAR, p.width))
	if p.visual != null and is_instance_valid(p.visual):
		_refresh_fixture(p)
		_refresh_liner(p)


## Brückenhälfte i abstürzen lassen: über SkybridgeKit (ohne Endgeländer – es bleibt nie ein Stummel stehen) oder, beim
## Ersatzbau, selbst – Kollision sofort aus, dann 40 m hinunter und weg (landed beim Durchgang durch den Boden, ~1,1 s).
func _drop_half(p: Passage, i: int, landed := Callable()) -> void:
	if p.halves.size() != 2:
		return
	if not p.own_halves:
		SkybridgeKit.drop_half(p.halves, i, false, landed)
		return
	var half: Variant = p.halves[i]
	if not (half is StaticBody3D) or not is_instance_valid(half):
		return
	var body := half as StaticBody3D
	body.collision_layer = 0
	for child: Node in body.find_children("*", "StaticBody3D", true, false):
		(child as StaticBody3D).collision_layer = 0
	if not is_inside_tree():
		body.queue_free()
		if landed.is_valid():
			landed.call(i)
		return
	var tween := create_tween()
	tween.tween_property(body, "position:y", body.position.y - 40.0, 1.6) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(_free_later.bind(body))
	if landed.is_valid():
		var land := create_tween()
		land.tween_interval(1.1)
		land.tween_callback(func() -> void:
			if landed.is_valid():
				landed.call(i))


## Erst is_instance_valid: Hat clear() die Hälfte während des Falls schon abgeräumt, wäre schon „is“ auf ihr ein Fehler.
func _free_later(node: Variant) -> void:
	if is_instance_valid(node) and node is Node:
		(node as Node).queue_free()


## Ist die Navigation schon gebacken (CityNavigation._baked)?
func _is_baked() -> bool:
	if _navigation == null or not is_instance_valid(_navigation):
		return false
	var baked: Variant = _navigation.get("_baked")
	return baked is bool and baked


# ==============================================================================
#  SPRENGEN (siehe SPRENGEN im Kopf; Einstieg blast)
# ==============================================================================

## Grober Kasten eines Durchgangs (Welt) für die Vorprüfung in blast(): Weg samt Röhre bzw. Deck, Fachwerk und Glasröhre, ringsum
## halbe Breite + Wand + MOUTH_ROOM (der Keller vor einem Mund zählt mit).
static func _bounds_of(p: Passage) -> AABB:
	var box := AABB(p.pts[0], Vector3.ZERO)
	for v: Vector3 in p.pts:
		box = box.expand(v)
	var up := TUNNEL_CLEAR + SLAB if p.kind == TUNNEL else BOX_ABOVE
	var down := SLAB if p.kind == TUNNEL else BOX_BELOW + SkybridgeKit.truss_depth(_flat_gap(p))
	box.position.y -= down
	box.size.y += down + up
	return box.grow(p.width / 2.0 + SIDE_WALL + MOUTH_ROOM)


## Anteil des Schadens im Abstand d (m) vom Element: voll bis BLAST_CONTACT, dann linear bis 0 bei BLAST_REACH (wie die Pfeiler).
static func _share(d: float) -> float:
	if d <= BLAST_CONTACT:
		return 1.0
	return clampf(1.0 - (d - BLAST_CONTACT) / (BLAST_REACH - BLAST_CONTACT), 0.0, 1.0)


## Abstand (3D) von q zu einem achsparallelen Kasten, 0 = darin.
static func _box_gap(box: AABB, q: Vector3) -> float:
	return _box_clamp(box, q).distance_to(q)


static func _box_clamp(box: AABB, q: Vector3) -> Vector3:
	return Vector3(clampf(q.x, box.position.x, box.end.x), clampf(q.y, box.position.y, box.end.y),
		clampf(q.z, box.position.z, box.end.z))


## Effekte nur im Baum (Prüfungen ohne Szene rufen blast auch).
func _fx_ok() -> bool:
	return _root != null and _root.is_inside_tree()


## Treffer ohne Zerstörung: Staub und Brocken an der Trefferstelle, von der Explosion weg (wie destruction._pillar_blast).
func _scuff(at: Vector3, from: Vector3, hit: float) -> void:
	if not _fx_ok():
		return
	var normal := Vector3(from.x - at.x, 0.0, from.z - at.z)
	normal = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	Fx.wall_impact(_root, at, normal, clampf(hit / 80.0, 0.6, 1.6))


## Grollen eines Einsturzes (das lange Ende des Hauseinsturzes, höher und leiser – ein Kiosk, ein Tunnelstück, kein Haus).
func _rumble(at: Vector3, db := -5.0, pitch := 1.2) -> void:
	var player: Variant = sfx
	if (player == null or not is_instance_valid(player)) and _interiors != null:
		player = _interiors.get("sfx")
	if player is Object and is_instance_valid(player) and (player as Object).has_method("play_file_at"):
		(player as Object).call("play_file_at", Config.SFX_BUILDING_COLLAPSE_END, at, 0.05, db, pitch)


# ------------------------------------------------------------------------------
#  Kiosk
# ------------------------------------------------------------------------------

## Kiosk = Gehäuse (über dem Boden) + Treppenschacht (darunter, auch unter dem Gehweg): Abstand zum näheren der beiden Kästen im
## Kiosk-Rahmen. Eine Ladung im Keller direkt an der unteren Tür trifft so den Schacht dahinter.
func _blast_kiosk(e: Entrance, pos: Vector3, reach: float, damage: float) -> void:
	if e.size == Vector3.ZERO:
		return
	var xf := Transform3D(Basis(Vector3.UP, e.yaw), e.origin)
	var local := xf.affine_inverse() * pos
	var box := AABB(Vector3(-e.size.x / 2.0, 0.0, -e.size.z / 2.0), e.size)
	var d := _box_gap(box, local)
	if e.shaft.has_volume():
		var d_shaft := _box_gap(e.shaft, local)
		if d_shaft < d:
			d = d_shaft
			box = e.shaft
	if d > reach:
		return
	var hit := damage * _share(d)
	if hit <= 0.0:
		return
	e.health -= hit
	var contact := xf * _box_clamp(box, local)
	if e.health > 0.0:
		_scuff(contact, pos, hit)
		return
	_wreck_entrance(e, pos)


## Kiosk gesprengt: Wer auf den Stufen geht, stirbt (walker setzt die Leiche an das nähere Bahnende, _rider_arrived bucht sie dort
## ohne Türton); Wartende verlassen die Kolonne; Schild aus, Sperrbretter (kiosk_set_dead), die Optik kippt und sackt ab, Staub und
## Brandfleck. Platzkiosk: Das Tunnelende unten ist verschüttet (_bury_mouth, Ende b); Kellerkiosk: Kern block_opening mit der Kiosk-id
## (der Ausgang in der Kellerwand geht zu). Klick oben -> ENTRANCE BLOCKED, unten -> EXIT BLOCKED (handle_click, _usable ist false).
func _wreck_entrance(e: Entrance, from: Vector3) -> void:
	e.health = 0.0
	e.wrecked = true
	var victims: Array = []
	for stair: Stair in _transits:
		if stair.entrance != e:
			continue
		for r: Rider in stair.riders:
			if not is_instance_valid(r.walker):
				continue
			if r.state == RIDER_WALK or r.state == RIDER_BACK:
				victims.append(r.walker)
			elif r.state == RIDER_WAIT:
				r.state = RIDER_DONE   # bleibt stehen, wo sie gerade ist
	_kill_entrance(e)
	_wreck_look(e)
	for w: Variant in victims:
		_kill(w, from)
	var center := e.origin + Vector3.UP * (e.size.y * 0.5)
	if _fx_ok():
		Fx.wall_impact(_root, center, e.forward, 1.8)
		Fx.collapse_dust(_root, e.origin, Vector2(e.size.x, e.size.z) * 1.6, e.size.y * 1.4, 1.1)
		Fx.scorch(_root, e.origin, maxf(e.size.x, e.size.z) * 0.8)
	_rumble(e.origin)
	if e.kind == ENTRANCE_PLAZA:
		var tube: Passage = _passages.get(e.tunnel)
		if tube != null and tube.alive[1] and not tube.buried[1]:
			_bury_mouth(tube, 1, from)
	elif _house_stands(e) and _interiors.has_method("block_opening"):
		# Kellerkiosk: der gemalte Ausgang unten geht zu (Kern: kein Anlauf mehr, Wand zu, EXIT dunkel, Schutt davor)
		_interiors.block_opening(e.entry, e.level, e.id)
	entrance_destroyed.emit(e.id)


## Wrack: die Optik (unser eigener Knoten "Look", kein geteiltes Mesh) kippt um die vordere Fußkante WRECK_TILT Grad nach hinten in
## den eigenen Schacht und sackt WRECK_SINK ab. Gehäuse-Kollision und Ausstanzung bleiben – ein Schutthaufen, kein Loch.
func _wreck_look(e: Entrance) -> void:
	if e.visual == null or not is_instance_valid(e.visual):
		return
	var hinge := Vector3(0.0, 0.0, e.size.z / 2.0)
	var tilt := Basis(Vector3.RIGHT, -deg_to_rad(WRECK_TILT))
	e.visual.transform = Transform3D(tilt, hinge - tilt * hinge + Vector3.DOWN * WRECK_SINK) * e.visual.transform


## Das Kioskende eines Platztunnels ist verschüttet: Die Treppe führt nirgendwohin mehr – der Kiosk ist ab jetzt gesperrt (Schild aus,
## Sperrbretter, ENTRANCE/EXIT BLOCKED). Kein Wrack: oben steht der Kiosk noch. (Ein Einsturz weiter drinnen sperrt ihn nicht: Das
## Stück davor bleibt vom Kiosk aus erreichbar.)
func _seal_plaza(p: Passage) -> void:
	if p.entrance.is_empty():
		return
	var e: Entrance = _entrances.get(p.entrance)
	if e == null or not e.alive:
		return
	_kill_entrance(e)
	entrance_destroyed.emit(e.id)


# ------------------------------------------------------------------------------
#  Tunnel: Mund und Stück
# ------------------------------------------------------------------------------

## Explosion an einem Tunnel: nur IN der Röhre bzw. auf ihrer Höhe (Keller vor einem Mund, unter der Decke) – nie von der Straße
## darüber. Kandidaten: die Münder (Hausenden, Kioskende eines Platztunnels; Kasten von MOUTH_ROOM im Keller bis MOUTH_ZONE in der
## Röhre) und das Stück an der Stelle der Explosion (zwischen den Mundzonen, auf der noch stehenden Strecke). Der nächste nimmt den
## Schaden.
func _blast_tunnel(p: Passage, pos: Vector3, reach: float, damage: float) -> void:
	if not p.bounds.grow(reach).has_point(pos):
		return
	var s := _project(p, pos)
	if pos.y > _point_at(p, s).y + TUNNEL_CLEAR + 0.2:
		return
	var best_d := INF
	var best_i := -1   # Mund 0/1; 2 = Stück
	for i in 2:
		if p.buried[i] or not p.alive[i] or (p.ends[i]["entry"] == null and p.entrance.is_empty()):
			continue
		var d_mouth := _mouth_gap(p, i, pos)
		if d_mouth < best_d:
			best_d = d_mouth
			best_i = i
	var lo := MOUTH_ZONE if p.alive[0] else maxf(p.split_s, MOUTH_ZONE)
	var hi := p.length - MOUTH_ZONE if p.alive[1] else minf(p.split_s, p.length - MOUTH_ZONE)
	var s_sec := clampf(s, lo, hi)
	if lo < hi:
		var d_tube := _tube_gap(p, s_sec, pos)
		if d_tube < best_d:
			best_d = d_tube
			best_i = 2
	if best_i < 0 or best_d > reach:
		return
	var hit := damage * _share(best_d)
	if hit <= 0.0:
		return
	if best_i < 2:
		p.mouth_health[best_i] -= hit
		if p.mouth_health[best_i] > 0.0:
			var face := p.pts[0] if best_i == 0 else p.pts[p.pts.size() - 1]
			_scuff(face + Vector3.UP * 1.2, pos, hit)
		else:
			_bury_mouth(p, best_i, pos)
		return
	for c: float in p.caves:
		if absf(c - s_sec) < CAVE_MERGE:
			return   # dort liegt schon Schutt
	var key := floori(s_sec / SECTION_LENGTH)
	var left := float(p.sections.get(key, ELEMENT_HEALTH)) - hit
	if left > 0.0:
		p.sections[key] = left
		_scuff(_point_at(p, s_sec) + Vector3.UP * 1.2, pos, hit)
		return
	p.sections[key] = ELEMENT_HEALTH   # ein weiterer Einsturz im selben Stück braucht wieder volle Ladung
	_cave_in(p, s_sec, pos)


## Abstand zum Mund i: Kasten im Rahmen des Wegendes (along > 0 in die Röhre), MOUTH_ROOM in den Keller (Kioskende: 0,3 m hinter die
## Endwand) bis MOUTH_ZONE in die Röhre, lichte Breite, Fußboden bis Decke.
func _mouth_gap(p: Passage, i: int, pos: Vector3) -> float:
	var face := p.pts[0] if i == 0 else p.pts[p.pts.size() - 1]
	var into := _dir_at(p, 0.0) if i == 0 else -_dir_at(p, p.length)
	var side := Vector3(-into.z, 0.0, into.x)
	var rel := pos - face
	var along := rel.dot(into)
	var room := MOUTH_ROOM if p.ends[i]["entry"] != null else 0.3
	var gap_along := maxf(maxf(-room - along, along - MOUTH_ZONE), 0.0)
	var gap_side := maxf(absf(rel.dot(side)) - p.width / 2.0, 0.0)
	var gap_up := maxf(maxf(face.y - pos.y, pos.y - (face.y + TUNNEL_CLEAR)), 0.0)
	return Vector3(gap_along, gap_side, gap_up).length()


## Abstand zur Röhre an der Bogenstelle s (Querschnitt: lichte Breite, Fußboden bis Decke; längs der Abstand zu s).
func _tube_gap(p: Passage, s: float, pos: Vector3) -> float:
	var on := _point_at(p, s)
	var dir := _dir_at(p, s)
	var rel := pos - on
	var gap_side := maxf(absf(rel.dot(Vector3(-dir.z, 0.0, dir.x))) - p.width / 2.0, 0.0)
	var gap_up := maxf(maxf(on.y - pos.y, pos.y - (on.y + TUNNEL_CLEAR)), 0.0)
	return Vector3(absf(rel.dot(dir)), gap_side, gap_up).length()


## Mund i verschüttet: Opfer (Röhre und Keller bis MOUTH_KILL), Schutt im Mund (Vorderseite in die Röhre), Sperre MOUTH_BLOCK tief.
## Kern: am Haus block_opening (= Einsturz genau am Fassadenende: Öffnung zu, Schutt im Keller davor, der Rest der Röhre gehört dem
## Gegenhaus bzw. bleibt Insel), am Kioskende eines Platztunnels cut_passage dort – dessen Kiosk ist dann gesperrt (_seal_plaza). Erst
## danach der Link (_sever: der Kern schaltet ihn ab, wir geben ihn frei).
func _bury_mouth(p: Passage, i: int, from: Vector3) -> void:
	p.buried[i] = true
	p.mouth_health[i] = 0.0
	var face := p.pts[0] if i == 0 else p.pts[p.pts.size() - 1]
	var into := _dir_at(p, 0.0) if i == 0 else -_dir_at(p, p.length)
	var entry: Variant = p.ends[i]["entry"]
	var level := int(p.ends[i]["level"])
	var victims := _passage_walkers(p, face, MOUTH_KILL)
	if entry != null and is_instance_valid(entry):
		for w: Variant in _room_walkers(entry, level, face, MOUTH_KILL):
			if not victims.has(w):
				victims.append(w)
	for w: Variant in victims:
		_kill(w, from)
	_add_scar(p, face + into * (RUBBLE_DEPTH * RUBBLE_SQUASH), into, RUBBLE_SQUASH)
	var blocker := _body("TunnelMouth%d_%s" % [i, p.id.validate_node_name()], Config.LAYER_BUILDINGS, p)
	var block_at := face + into * (MOUTH_BLOCK * 0.5) + Vector3.UP * (TUNNEL_CLEAR / 2.0)
	_add_box(blocker, Transform3D(_seg_basis(face, face + into, false), block_at), Vector3(MOUTH_BLOCK, TUNNEL_CLEAR, p.width))
	if entry != null and is_instance_valid(entry):
		if _interiors.has_method("block_opening"):
			_interiors.block_opening(entry, level, p.id)
	elif _interiors.has_method("cut_passage"):
		_interiors.cut_passage(p.id, face)
	_sever(p)
	if _fx_ok():
		Fx.wall_impact(_root, face + into * 0.6 + Vector3.UP * 1.2, into, 1.6)
	_rumble(face)
	if entry == null:
		_seal_plaza(p)
	tunnel_caved.emit(p.id, face)


## Einsturz an der Bogenstelle s: Opfer bis CAVE_KILL längs der Röhre, Schutt von beiden Seiten (zwei Baukasten-Wände Rücken an Rücken),
## Sperre ±CAVE_HALF, Kern cut_passage (zwei Sackgassen; im Platztunnel bleibt das Stück hinter dem Einsturz vom Kiosk aus erreichbar –
## der Kiosk bleibt offen), dann Link weg; Staub in der Röhre, oben ein Krater (_sinkhole).
func _cave_in(p: Passage, s: float, from: Vector3) -> void:
	var at := _point_at(p, s)
	var dir := _dir_at(p, s)
	p.caves.append(s)
	for w: Variant in _passage_walkers(p, at, CAVE_KILL):
		_kill(w, from)
	var back := RUBBLE_DEPTH * RUBBLE_SQUASH
	_add_scar(p, at - dir * back, -dir, RUBBLE_SQUASH)
	_add_scar(p, at + dir * back, dir, RUBBLE_SQUASH)
	var blocker := _body("TunnelCave%d_%s" % [p.caves.size(), p.id.validate_node_name()], Config.LAYER_BUILDINGS, p)
	_add_box(blocker, Transform3D(_seg_basis(at, at + dir, false), at + Vector3.UP * (TUNNEL_CLEAR / 2.0)),
		Vector3(CAVE_HALF * 2.0, TUNNEL_CLEAR, p.width))
	if _interiors.has_method("cut_passage"):
		_interiors.cut_passage(p.id, at)
	_sever(p)
	if _fx_ok():
		Fx.wall_impact(_root, at + Vector3.UP * 1.4, Vector3.UP, 1.8)
	_sinkhole(at)
	_rumble(at)
	tunnel_caved.emit(p.id, at)


## Krater auf der Straße über einem Einsturz (Fx.crater + Staub) – nur, wenn die Röhre dicht unter dem Boden liegt (B1; aus B2 bricht
## nichts durch) und kein Haus darüber steht.
func _sinkhole(at: Vector3) -> void:
	if not _fx_ok():
		return
	var ground := Terrain.ground_at(at.x, at.z)
	if ground - at.y > TUNNEL_CLEAR + SLAB + 2.0:
		return
	var top := Vector3(at.x, ground, at.z)
	if _interiors.has_method("building_at") and _interiors.building_at(top + Vector3.UP * 0.5) != null:
		return
	Fx.crater(_root, top, SINKHOLE_RADIUS)
	Fx.wall_impact(_root, top + Vector3.UP * 0.3, Vector3.UP, 1.2)


## Link für immer weg (verschüttet, eingestürzt): _try_link setzt keinen neuen. Erst abschalten, freigeben erst am Ende des Bilds
## (_free_dying_links): Die Befehle des NavigationServer laufen gesammelt beim nächsten Abgleich, und map_get_links nennt den Link bis
## dahin noch – schaltete der Kern ihn danach im selben Bild ab (building_interiors._disable_links, z. B. bei einem zweiten Einsturz),
## träfe sein Befehl einen schon freigegebenen Link („Parameter "link" is null“, gemessen in der Probe).
func _sever(p: Passage) -> void:
	p.severed = true
	if not p.link.is_valid():
		return
	NavigationServer3D.link_set_enabled(p.link, false)
	_dying_links.append(p.link)
	p.link = RID()
	if _dying_links.size() == 1:
		_free_dying_links.call_deferred()


func _free_dying_links() -> void:
	for rid: RID in _dying_links:
		if rid.is_valid():
			NavigationServer3D.free_rid(rid)
	_dying_links.clear()


## Schutt eines Treffers merken und (wenn die Röhre schon gebaut ist) gleich zeigen; sonst baut _show_tunnel ihn nach.
func _add_scar(p: Passage, at: Vector3, normal: Vector3, squash: float) -> void:
	p.scars.append({"at": at, "normal": normal, "squash": squash, "node": null})
	_refresh_scars(p)


## Schutt der Sprengungen unter die Tunneloptik hängen (UndergroundKit.rubble_wall, entlang der Röhre um squash gestaucht – nur die
## Transformation des eigenen Knotens). Fehlt die Optik noch (nie gezeigt), später.
func _refresh_scars(p: Passage) -> void:
	if p.visual == null or not is_instance_valid(p.visual):
		return
	for k in p.scars.size():
		var scar: Dictionary = p.scars[k]
		var node: Variant = scar.get("node")
		if is_instance_valid(node) and node is Node:   # erst is_instance_valid: „is“ auf einer freigegebenen Instanz ist ein Fehler
			continue
		var wall := UndergroundKit.rubble_wall(_materials, scar["at"], scar["normal"], p.width)
		if wall == null:
			continue
		wall.name = "Scar_%d" % k
		wall.transform = wall.transform * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, float(scar["squash"]))), Vector3.ZERO)
		p.visual.add_child(wall)
		scar["node"] = wall


# ------------------------------------------------------------------------------
#  Brücke
# ------------------------------------------------------------------------------

## Explosion an einer Brücke: Abstand zum Deck samt Glasröhre und Fachwerk (der noch stehende Teil, falls ein Haus schon weg ist).
func _blast_bridge(p: Passage, pos: Vector3, reach: float, damage: float) -> void:
	if not p.bounds.grow(reach).has_point(pos):
		return
	var s0 := 0.0 if p.alive[0] else p.split_s
	var s1 := p.length if p.alive[1] else p.split_s
	var a := _point_at(p, s0)
	var b := _point_at(p, s1)
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var span := dir.length()
	if span < 0.05:
		return
	dir /= span
	var rel := pos - a
	var along := rel.dot(dir)
	var deck_y := lerpf(a.y, b.y, clampf(along / span, 0.0, 1.0))
	var below := DECK + SkybridgeKit.truss_depth(_flat_gap(p))
	var gap_along := maxf(maxf(-along, along - span), 0.0)
	var gap_side := maxf(absf(rel.dot(Vector3(-dir.z, 0.0, dir.x))) - (p.width / 2.0 + SILL), 0.0)
	var gap_up := maxf(maxf(deck_y - below - pos.y, pos.y - (deck_y + SkybridgeKit.TUBE_HEIGHT)), 0.0)
	var d := Vector3(gap_along, gap_side, gap_up).length()
	if d > reach:
		return
	var hit := damage * _share(d)
	if hit <= 0.0:
		return
	p.health -= hit
	if p.health > 0.0:
		var t := clampf(along, 0.0, span)
		_scuff(a + dir * t + Vector3.UP * (deck_y - a.y), pos, hit)
		return
	_destroy_bridge(p, pos)


## Brücke gesprengt bzw. eines ihrer Häuser eingestürzt (dead = Index des toten Endes, sonst -1): Wer darauf steht, stirbt und fällt
## (_drop_corpses); beide Hälften stürzen (SkybridgeKit.drop_whole – sie knicken an der Fassade ab; mit dead drop_with_house: die Hälfte
## am toten Haus fällt mit ihm; Ersatzbau: _drop_half), Sperren weg, Link weg, Kern remove_passage (Annexe und Türen zu). Flugwagen und
## Leitungen sehen sie nicht mehr (bridge_boxes: alive beide false). Ein zweites Mal (das andere Haus stürzt später auch) ist nichts.
## Opfer: die Buchungen des Kerns (_passage_walkers) UND wer per Physik auf den Decks steht (_deck_walkers) – beim Hauseinsturz hat der
## Kern die Leute der toten Hälfte schon abgemeldet (destruction._entomb tötete sie); ihre Leichen fallen erst hier, mit den Hälften
## im Ausschluss des Bodenstrahls (deren Kollision geht erst mit dem Abriss aus).
## STURZ IN DEN TOD (siehe BRÜCKE im Kopf): Der Todesstoß ist leicht (FALL_KILL_STRENGTH) und kommt immer vom NÄCHSTEN Brückenende
## (_push_origin) – zur Lücke hin, auch bei einer Sprengung: Von der Ladung weg hieß für jemanden zwischen Ladung und Fassade „zur
## Brückentür“, und auf dem Deck, das bis zum Abriss trägt, rutschte er ins stehende Haus. gore.fall_victim davor (die Lache legt dann
## der Sturz unten), gore.fall_to_death danach (Ragdoll fällt ganz, Aufschlag). Ohne Gore-Knoten: _drop_corpses wie bisher.
func _destroy_bridge(p: Passage, _from: Vector3, dead := -1) -> void:
	if p.destroyed:
		return
	p.destroyed = true
	p.health = 0.0
	var victims := _passage_walkers(p, Vector3.INF, 0.0)
	for w: Variant in _deck_walkers(p):
		if not victims.has(w):
			victims.append(w)
	var exclude: Array[RID] = []
	for half: Variant in p.halves:
		if is_instance_valid(half) and half is CollisionObject3D:
			exclude.append((half as CollisionObject3D).get_rid())
	var gore: Variant = _gore()
	for w: Variant in victims:
		if gore != null and is_instance_valid(w) and (w as Object).get("in_vehicle") == null \
				and (w as Object).get("displaced") != true:
			gore.fall_victim(w, exclude)
		_kill(w, _push_origin(p, (w as Node3D).global_position), FALL_KILL_STRENGTH)
	# UNTER DER BRÜCKE: Säulen jetzt festhalten (die Hälften bewegen sich gleich), tiefere Brücken darin stürzen sofort mit; zerstört
	# wird beim Aufschlag jeder Hälfte (_half_landed)
	var zones := _crush_zones(p)
	_crush_cascade(p, zones, dead)
	var landed := _half_landed.bind(zones)
	if p.own_halves:
		for i in 2:
			if p.alive[i]:
				_drop_half(p, i, landed)
	elif dead >= 0:
		SkybridgeKit.drop_with_house(p.halves, dead, landed)
	else:
		SkybridgeKit.drop_whole(p.halves, true, landed)
	for body: Node in p.bodies:
		if is_instance_valid(body):
			body.queue_free()
	p.bodies.clear()
	p.alive[0] = false
	p.alive[1] = false
	for e: Dictionary in p.ends:
		var ids: Array = _ids_at(e["entry"], int(e["level"]))
		ids.erase(p.id)
	if _interiors.has_method("remove_passage"):
		_interiors.remove_passage(p.id)
	_sever(p)
	if gore != null:
		for w: Variant in victims:
			if is_instance_valid(w) and (w as Object).get("is_dead") == true:
				gore.fall_to_death(w, exclude)
	else:
		_drop_corpses(victims, exclude)
	if _fx_ok():
		Fx.wall_impact(_root, p.split + Vector3.UP * 0.8, Vector3.UP, 2.0)
	_rumble(p.split, -3.0, 1.0)
	bridge_destroyed.emit(p.id)


# ------------------------------------------------------------------------------
#  Unter der Brücke (siehe UNTER DER BRÜCKE im Kopf)
# ------------------------------------------------------------------------------

## Säulen der zwei Hälften (Index wie p.halves): {"id", "half", "mid" (Mitte des Grundrisses auf Höhe der Deck-Unterkante), "basis"
## (x quer, z vom Schott zur Fassade, waagerecht), "ext" (halbe Breite, halbe Länge), "top" (Deck-Unterkante am tieferen Ende)}.
## Aus dem Weg der Brücke (pts, split, width), nicht aus den Körpern – gilt für den Baukasten wie für den Ersatzbau, und die Hälften
## bewegen sich gleich. {} = Hälfte zu kurz.
func _crush_zones(p: Passage) -> Array:
	var zones: Array = []
	var across := clampf(p.width, 1.2, 6.0) * 0.5 + SkybridgeKit.KERB + CRUSH_EDGE
	for i in 2:
		var end := p.pts[0] if i == 0 else p.pts[p.pts.size() - 1]
		var flat := Vector3(end.x - p.split.x, 0.0, end.z - p.split.z)
		var reach := flat.length() - CRUSH_INSET
		if reach < 0.1:
			zones.append({})
			continue
		var along := flat.normalized()
		var top := minf(p.split.y, end.y) - SkybridgeKit.DECK_T
		var mid := p.split + along * (reach * 0.5)
		zones.append({"id": p.id, "half": i, "mid": Vector3(mid.x, top, mid.z), "top": top, "ext": Vector2(across, reach * 0.5),
			"basis": Basis(Vector3.UP.cross(along).normalized(), Vector3.UP, along)})
	return zones


## Tiefer hängende Brücken in einer Säule stürzen sofort mit (das Deck schlägt auf sie): ihr Weg alle CASCADE_STEP Meter gegen die
## Säulen geprüft (waagerecht samt ihrer halben Breite, ihr Deck mindestens 0,5 m unter der Deck-Unterkante). dead = totes Ende der
## oberen Brücke (Hauseinsturz): Hängt die untere am selben Haus, fällt ihre Hälfte dort mit ihm (drop_with_house).
func _crush_cascade(p: Passage, zones: Array, dead: int) -> void:
	var dead_body := int(p.ends[dead]["body_id"]) if dead >= 0 and dead < p.ends.size() else 0
	for q: Passage in _passages.values():
		if q == p or q.kind != BRIDGE or q.destroyed or not (q.alive[0] or q.alive[1]):
			continue
		var hit := _cascade_point(q, zones)
		if not hit.is_finite():
			continue
		var q_dead := -1
		for j in 2:
			if dead_body != 0 and int(q.ends[j]["body_id"]) == dead_body:
				q_dead = j
		_bump(crush_stats, "bridges", 1)
		_destroy_bridge(q, hit, q_dead)


## Erster Punkt des Wegs von q (Deckhöhe) in einer der Säulen – INF, wenn keiner.
static func _cascade_point(q: Passage, zones: Array) -> Vector3:
	if q.pts.size() < 2:
		return Vector3.INF
	var a := q.pts[0]
	var b := q.pts[q.pts.size() - 1]
	var steps := maxi(ceili(Vector2(b.x - a.x, b.z - a.z).length() / CASCADE_STEP), 1)
	for zone: Dictionary in zones:
		if zone.is_empty():
			continue
		var top: float = zone["top"]
		var ext: Vector2 = zone["ext"]
		var inv := Transform3D(zone["basis"] as Basis, zone["mid"] as Vector3).affine_inverse()
		for k in steps + 1:
			var v := a.lerp(b, float(k) / float(steps))
			if v.y > top - 0.5:
				continue
			var local := inv * Vector3(v.x, top, v.z)
			if absf(local.x) <= ext.x + q.width * 0.5 and absf(local.z) <= ext.y:
				return v
	return Vector3.INF


## Rückruf von SkybridgeKit (landed): Hälfte index liegt flach – alles in ihrer Säule ist kaputt. Zähler, Signal.
func _half_landed(index: int, zones: Array) -> void:
	if index < 0 or index >= zones.size():
		return
	var zone: Dictionary = zones[index]
	if zone.is_empty():
		return
	var counts := _crush_zone(zone)
	for key: String in counts:
		_bump(crush_stats, key, int(counts[key]))
	_bump(crush_stats, "halves", 1)
	bridge_crushed.emit(String(zone["id"]), index, counts)


## DIE SÄULE einer aufgeschlagenen Hälfte: vom Boden (Strahl auf LAYER_GROUND unter Schott, Mitte und Fassadenende – das Wrack liegt
## dort wie bei SkybridgeKit) bis zur Deck-Unterkante. Reihenfolge: Figuren, Spinnen, Drohnen, Kioske, Strukturen und Straßenobjekte,
## zuletzt die Autos (ihr Wrack explodiert – die Druckwelle soll nicht vor uns entscheiden, wer schon tot war).
func _crush_zone(zone: Dictionary) -> Dictionary:
	var counts := {"people": 0, "cars": 0, "crew": 0, "spiders": 0, "drones": 0, "trash": 0, "props": 0, "structures": 0, "kiosks": 0}
	if zone.is_empty() or not _fx_ok():
		return counts
	var space := _root.get_world_3d().direct_space_state
	var basis: Basis = zone["basis"]
	var mid: Vector3 = zone["mid"]
	var ext: Vector2 = zone["ext"]
	var top: float = zone["top"]
	var stop := _zone_floor(zone, space)
	var bottom := stop - CRUSH_BELOW
	if top - bottom < 0.5:
		return counts
	var xf := Transform3D(basis, Vector3(mid.x, (top + bottom) * 0.5, mid.z))
	var inv := xf.affine_inverse()
	var floor_at := Vector3(mid.x, stop, mid.z)
	var c2 := Vector2(mid.x, mid.z)
	var u2 := Vector2(basis.z.x, basis.z.z).normalized()
	# EINE Formabfrage: wache Figuren, Strukturen, feste Straßenobjekte
	var box := BoxShape3D.new()
	box.size = Vector3(ext.x * 2.0, top - bottom, ext.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = xf
	query.collision_mask = Config.LAYER_AGENTS | Config.LAYER_BUILDINGS
	query.collide_with_areas = false
	var people := {}
	var others: Array = []
	for hit: Dictionary in space.intersect_shape(query, CRUSH_QUERY_MAX):
		var col: Variant = hit.get("collider")
		if not is_instance_valid(col):
			continue
		if (col as Object).has_method("apply_damage") and (col as Object).get("is_dead") != null:
			people[col] = true
		elif not others.has(col):
			others.append(col)
	# Ruhende Passanten hat pedestrian.set_asleep aus der Physik genommen (PROCESS_MODE_DISABLED) – dazu einmal die Listen, wie
	# destruction._crush_area (Passanten + Agenten)
	var near := (ext.length() + CRUSH_BODY) * (ext.length() + CRUSH_BODY)
	var lists: Array = []
	var crowd: Variant = _host_get("crowd")
	if crowd != null:
		lists.append((crowd as Object).get("pedestrians"))
	var team: Variant = squad if is_instance_valid(squad) else _host_get("squad")
	if is_instance_valid(team):
		lists.append(_all_agents(team))   # alle Trupps (Multiplayer Stufe 0, 2026-11-17)
	for list: Variant in lists:
		if not (list is Array):
			continue
		for w: Variant in list:
			if is_instance_valid(w) and w is Node3D:
				var q := (w as Node3D).global_position
				if Vector2(q.x - mid.x, q.z - mid.z).length_squared() <= near:
					people[w] = true
	for w: Variant in people.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
		if _crushable(w, inv, ext, bottom, top):
			_kill(w, floor_at)
			if (w as Object).get("is_dead") == true:
				counts["people"] += 1
	# Spinnen (keine Physikkörper: über ihre Liste)
	var spiders: Variant = _host_get("spiders")
	if spiders != null and spiders.has_method("alive") and spiders.has_method("damage"):
		var list: Variant = spiders.get("spiders")
		if list is Array:
			for s: Variant in (list as Array).duplicate():
				if not spiders.alive(s):
					continue
				var node: Variant = (s as Object).get("node")
				if not is_instance_valid(node) or not (node is Node3D):
					continue
				var at := (node as Node3D).global_position
				if at.y < bottom or at.y > top or not _in_column(inv, ext, at, CRUSH_SPIDER):
					continue
				spiders.damage(s, CRUSH_DAMAGE, at + Vector3.UP * 0.5, Vector3.DOWN, null, "body")
				counts["spiders"] += 1
	# Polizei-Flugstreifen (gelandet oder darunter in der Luft): Absturz samt Besatzung über ihren eigenen Weg
	var drones: Variant = _host_get("police_drones")
	var crews: Variant = _host_get("police_crews")
	if drones != null and drones.has_method("alive") and drones.has_method("damage"):
		var list: Variant = drones.get("drones")
		if list is Array:
			for d: Variant in (list as Array).duplicate():
				if not drones.alive(d):
					continue
				var node: Variant = (d as Object).get("node")
				if not is_instance_valid(node) or not (node is Node3D):
					continue
				var at := (node as Node3D).global_position
				if at.y < bottom or at.y > top or not _in_column(inv, ext, at, CRUSH_MACHINE):
					continue
				if crews != null and crews.has_method("crew_inside"):
					counts["crew"] += int(crews.crew_inside(d))
				drones.damage(d, CRUSH_DAMAGE, at, Vector3.DOWN, null)
				counts["drones"] += 1
	# Kioske
	for e: Entrance in _entrances.values():
		if not e.alive or e.wrecked or e.size == Vector3.ZERO or e.origin.y < bottom or e.origin.y > top:
			continue
		if _in_column(inv, ext, e.origin, maxf(e.size.x, e.size.z) * 0.5):
			_wreck_entrance(e, floor_at)
			counts["kiosks"] += 1
	# Strukturen und feste Straßenobjekte aus der Formabfrage, loser Müll und der Rest über die Register (props.crush wie beim
	# Hauseinsturz)
	var destruction: Variant = null
	var combat: Variant = _host_get("combat")
	if combat != null:
		destruction = combat.get("destruction")
	var props: Variant = destruction.get("props") if is_instance_valid(destruction) else null
	var fixed: Array = []
	for col: Variant in others:
		if is_instance_valid(destruction) and destruction.has_method("structure_of"):
			var s: Variant = destruction.structure_of(col)
			if s != null:
				if s.get("destroyed") != true and s.get("collapsing") != true and s.get("hidden") != true:
					var hp: Variant = s.get("max_health")
					var amount := maxf(float(hp) * 4.0 if (hp is float or hp is int) else 0.0, 0.0) + 1.0e4
					destruction.damage_structure(s, amount, floor_at + Vector3.UP, Vector3.DOWN, Vector3.UP, false, true)
					counts["structures"] += 1
				continue
		if is_instance_valid(props) and props.has_method("prop_of"):
			var prop: Variant = props.prop_of(col)
			if prop != null and not fixed.has(prop):
				fixed.append(prop)
	if is_instance_valid(props):
		if props.has_method("loose_bodies"):
			for body: Variant in props.loose_bodies(floor_at, ext.length() + 0.5, bottom, top):
				if is_instance_valid(body) and body is Node3D and _in_column(inv, ext, (body as Node3D).global_position, 0.3):
					counts["trash"] += 1
		if props.has_method("crush"):
			_crush_props(props, zone, stop, top)
		if props.has_method("damage"):
			for prop: Variant in fixed:
				counts["props"] += 1
				if prop.get("destroyed") != true:
					props.damage(prop, CRUSH_DAMAGE, floor_at + Vector3.UP, Vector3.DOWN, false, false, true)
	# Autos zuletzt: geparkt, fahrend, Flugwagen in der Säule; Insassen sterben mit, die Polizeibesatzung über car_destroying
	var traffic: Variant = _host_get("traffic")
	if traffic != null and traffic.has_method("destroy_car"):
		var list: Variant = traffic.get("cars")
		if list is Array:
			for car: Variant in (list as Array).duplicate():
				if not _car_in_column(car, c2, u2, ext, bottom, top):
					continue
				var riders: Array = []
				var occupants: Variant = (car as Object).get("occupants")
				if occupants is Array:
					riders.append_array(occupants)
				var driver: Variant = (car as Object).get("driver")
				if driver != null and not riders.has(driver):
					riders.append(driver)
				if traffic.has_method("crew_inside"):
					counts["crew"] += int(traffic.crew_inside(car))
				traffic.destroy_car(car, true)
				counts["cars"] += 1
				for w: Variant in riders:
					if is_instance_valid(w) and (w as Object).get("is_dead") == false:
						_kill(w, floor_at, KILL_STRENGTH, true)
						if (w as Object).get("is_dead") == true:
							counts["people"] += 1
	# Aufschlag: Staub über dem Grundriss, dumpfer Schlag, kurzer Stoß
	Fx.collapse_dust(_root, floor_at, Vector2(ext.x * 2.0, ext.y * 2.0), 2.0, 1.2)
	_rumble(floor_at, -6.0, 0.9)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_BREAK * Config.COLLAPSE_SHAKE * 0.5, floor_at)
	return counts


## Boden unter einer Säule: Strahl auf LAYER_GROUND unter Schottende, Mitte und Fassadenende – der tiefste Treffer (dort liegt das
## Wrack, SkybridgeKit._ground_below); ohne Treffer das Gelände.
static func _zone_floor(zone: Dictionary, space: PhysicsDirectSpaceState3D) -> float:
	var basis: Basis = zone["basis"]
	var mid: Vector3 = zone["mid"]
	var ext: Vector2 = zone["ext"]
	var best := INF
	for k: float in [-0.8, 0.0, 0.8]:
		var at := mid + basis.z * (ext.y * k)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 400.0, Config.LAYER_GROUND))
		best = minf(best, (hit["position"] as Vector3).y if not hit.is_empty() else Terrain.ground_at(at.x, at.z))
	return best


## Steht diese Figur in der Säule (lebt, zu Fuß, sichtbar unterwegs, nicht in einem Haus)? Füße zwischen bottom und top.
func _crushable(w: Variant, inv: Transform3D, ext: Vector2, bottom: float, top: float) -> bool:
	if not is_instance_valid(w) or not (w is Node3D):
		return false
	var o := w as Object
	if o.get("is_dead") != false or o.get("displaced") == true or o.get("in_vehicle") != null:
		return false
	var at := (w as Node3D).global_position
	if at.y < bottom or at.y > top or not _in_column(inv, ext, at, CRUSH_BODY):
		return false
	# wie destruction._crush_area (spare_indoors): wer in einem Haus steht, den trifft das Deck nicht
	return _interiors == null or not _interiors.has_method("building_at") or _interiors.building_at(at) == null


## Punkt (Welt) waagerecht in der Säule (inv = Welt -> Säule), bis pad daneben.
static func _in_column(inv: Transform3D, ext: Vector2, at: Vector3, pad: float) -> bool:
	var local := inv * at
	return absf(local.x) <= ext.x + pad and absf(local.z) <= ext.y + pad


## Steht dieses Auto (Karosserie als Rechteck) unter der Säule? c2/u2 = Mitte und Längsachse der Säule (x/z), ext wie dort.
static func _car_in_column(car: Variant, c2: Vector2, u2: Vector2, ext: Vector2, bottom: float, top: float) -> bool:
	if not (car is Object):
		return false
	var node: Variant = (car as Object).get("node")
	if not is_instance_valid(node) or not (node is Node3D):
		return false
	var at := (node as Node3D).global_position
	if at.y < bottom - 0.5 or at.y > top:
		return false
	var hl: Variant = (car as Object).get("half_length")
	var hw: Variant = (car as Object).get("half_width")
	var axis := (node as Node3D).global_basis.z
	var u := Vector2(axis.x, axis.z)
	u = u.normalized() if u.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	return _rects_overlap(Vector2(at.x, at.z), u, Vector2(float(hw) if hw != null else 1.0, float(hl) if hl != null else 2.0),
		c2, u2, ext)


## Überlappen sich zwei gedrehte Rechtecke (x/z)? c = Mitte, u = Längsachse (Einheit), e = (halbe Breite, halbe Länge). Trennachsen.
static func _rects_overlap(c1: Vector2, u1: Vector2, e1: Vector2, c2: Vector2, u2: Vector2, e2: Vector2) -> bool:
	var v1 := Vector2(-u1.y, u1.x)
	var v2 := Vector2(-u2.y, u2.x)
	var d := c2 - c1
	for axis: Vector2 in [u1, v1, u2, v2]:
		var r1 := e1.y * absf(u1.dot(axis)) + e1.x * absf(v1.dot(axis))
		var r2 := e2.y * absf(u2.dot(axis)) + e2.x * absf(v2.dot(axis))
		if absf(d.dot(axis)) > r1 + r2:
			return false
	return true


## Straßenobjekte und loser Müll in der Säule begraben – props.crush wie beim Hauseinsturz (nur achsparallele Rechtecke, Fußpunkt
## darin, unter top). Liegt die Hälfte schräg, Quadrate in Breite der Säule dicht längs ihrer Achse.
static func _crush_props(props: Object, zone: Dictionary, stop: float, top: float) -> void:
	var basis: Basis = zone["basis"]
	var mid: Vector3 = zone["mid"]
	var ext: Vector2 = zone["ext"]
	var base := Vector3(mid.x, stop, mid.z)
	var ax := absf(basis.z.x)
	var az := absf(basis.z.z)
	if minf(ax, az) <= sin(CRUSH_PROP_STEP):
		props.call("crush", base, Vector2(ax * ext.y + az * ext.x, az * ext.y + ax * ext.x), top)
		return
	var side := maxf(ext.x, 0.5)
	var count := ceili(ext.y * 2.0 / side) + 1
	for k in count:
		var s := clampf(-ext.y + side * float(k), -ext.y, ext.y)
		props.call("crush", base + basis.z * s, Vector2(side, side), top)


## Spielszene (main.gd: traffic, combat, spiders, police_drones, police_crews, crowd, squad) – einmal gesucht wie _discover_controls:
## die aktuelle Szene bzw. der erste Vorfahr mit einem Feld "traffic" (destroy_car). null im Editor und in Prüfungen ohne Spiel.
func _host_node() -> Object:
	if is_instance_valid(_host):
		return _host
	_host = null
	if not is_inside_tree():
		return null
	var candidates: Array[Node] = []
	var scene := get_tree().current_scene
	if scene != null:
		candidates.append(scene)
	var at := get_parent()
	while at != null:
		candidates.append(at)
		at = at.get_parent()
	for node: Node in candidates:
		var traffic: Variant = node.get("traffic")
		if is_instance_valid(traffic) and (traffic as Object).has_method("destroy_car"):
			_host = node
			return _host
	return null


## Feld field der Spielszene (gültiges Objekt) oder null – untypisiert: Die Aufrufer rufen dessen Methoden dynamisch.
func _host_get(field: String) -> Variant:
	var host := _host_node()
	if host == null:
		return null
	var value: Variant = host.get(field)
	return value if is_instance_valid(value) else null


static func _bump(stats: Dictionary, key: String, amount: int) -> void:
	stats[key] = int(stats.get(key, 0)) + amount


# ------------------------------------------------------------------------------
#  Opfer
# ------------------------------------------------------------------------------

## Figuren auf dem Weg dieses Durchgangs (Tunnel bzw. Brücke, nicht im Haus dahinter) – mit at/reach nur bis reach längs des Wegs um at.
## Der Kern weiß es genauer (walkers_in_passage, falls vorhanden – dazu genommen); sonst die beobachteten Figuren beider Häuser
## (building_interiors.walkers_in: wer auf einer Hälfte steht, gehört deren Haus), nach Lage gefiltert.
func _passage_walkers(p: Passage, at: Vector3, reach: float) -> Array:
	var out: Array = []
	if _interiors.has_method("walkers_in_passage"):
		var got: Variant = _interiors.walkers_in_passage(p.id, at, reach)
		if got is Array:
			for w: Variant in got:
				if is_instance_valid(w) and w is Node3D and not out.has(w):
					out.append(w)
	var s_at := _project(p, at) if at.is_finite() else 0.0
	for i in 2:
		var entry: Variant = p.ends[i]["entry"]
		if entry == null or not is_instance_valid(entry):
			continue
		for w: Variant in _interiors.walkers_in(entry):
			if out.has(w) or not is_instance_valid(w) or not (w is Node3D):
				continue
			var s := _path_spot(p, (w as Node3D).global_position)
			if s < 0.0:
				continue
			if at.is_finite() and absf(s - s_at) > reach:
				continue
			out.append(w)
	return out


## Brücke zerstört (_destroy_bridge, Sprengung wie Hauseinsturz): Woher die Wucht kommt – vom nächsten Brückenende, die Leute fallen
## hinaus in die Lücke.
## Von der Fassade des TOTEN Hauses weg hieß für die Hälfte des stehenden: gegen dessen Brückentür – die Ragdoll blieb auf der
## Schwelle in Deckhöhe liegen (Abnahme ug_destroy_driver g, 2 von 5 Läufen).
func _push_origin(p: Passage, q: Vector3) -> Vector3:
	var a := p.pts[0]
	var b := p.pts[p.pts.size() - 1]
	return a if _flat(q, a) <= _flat(q, b) else b


## Bogenstelle von q auf dem Weg, wenn q AUF dem Durchgang steht (bis halbe Breite + 0,4 m daneben, vom Boden bis unter Decke bzw.
## Röhre), sonst -1.
func _path_spot(p: Passage, q: Vector3) -> float:
	var s := _on_path(p, q)
	if s < 0.0:
		return -1.0
	var on := _point_at(p, s)
	var height := TUNNEL_CLEAR if p.kind == TUNNEL else SkybridgeKit.TUBE_HEIGHT
	if _flat(q, on) > p.width / 2.0 + 0.4 or q.y < on.y - 1.0 or q.y > on.y + height:
		return -1.0
	return s


## Figuren, die gerade auf den Decks einer Brücke stehen – unabhängig von den Buchungen des Kerns: eine Formabfrage über den groben
## Kasten (Passage.bounds) auf LAYER_AGENTS, dazu die Agenten des Trupps (Tote haben keine Kollision mehr), gefiltert mit _path_spot.
## Nur bei einer Zerstörung, nie im Takt.
func _deck_walkers(p: Passage) -> Array:
	var out: Array = []
	if not _fx_ok():
		return out
	var found: Array = []
	var shape := BoxShape3D.new()
	shape.size = p.bounds.size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), p.bounds.get_center())
	query.collision_mask = Config.LAYER_AGENTS
	query.collide_with_areas = false
	for hit: Dictionary in _root.get_world_3d().direct_space_state.intersect_shape(query, 64):
		found.append(hit.get("collider"))
	if squad != null and is_instance_valid(squad):
		var agents: Variant = _all_agents(squad)   # alle Trupps (Multiplayer Stufe 0, 2026-11-17)
		if agents is Array:
			found.append_array(agents as Array)
	for w: Variant in found:
		if out.has(w) or not is_instance_valid(w) or not (w is Node3D) or (w as Object).get("is_down") == null:
			continue
		if _path_spot(p, (w as Node3D).global_position) >= 0.0:
			out.append(w)
	return out


## Bogenstelle von q auf dem Weg, -1 = vor dem Anfang bzw. hinter dem Ende (im Haus dahinter, _project klemmt dort nur).
func _on_path(p: Passage, q: Vector3) -> float:
	var s := _project(p, q)
	if s <= 0.01 and (q - p.pts[0]).dot(_dir_at(p, 0.0)) < -0.1:
		return -1.0
	if s >= p.length - 0.01 and (q - p.pts[p.pts.size() - 1]).dot(_dir_at(p, p.length)) > 0.1:
		return -1.0
	return s


## Figuren im Keller vor einem Mund: Haus und Ebene, waagerecht bis reach um at, höchstens 2 m darüber.
func _room_walkers(entry: Variant, level: int, at: Vector3, reach: float) -> Array:
	var out: Array = []
	for w: Variant in _interiors.walkers_in(entry):
		if not is_instance_valid(w) or not (w is Node3D) or int(_interiors.floor_of(w)) != level:
			continue
		var q := (w as Node3D).global_position
		if _flat(q, at) <= reach and q.y > at.y - 1.0 and q.y < at.y + 2.0:
			out.append(w)
	return out


## Sicher töten (Einsturz – auch Agenten, wie beim Hauseinsturz): Schaden über Lebenspunkte und Panzer, Wucht wie beim Verschütten
## (KILL_STRENGTH; die Brücke nimmt FALL_KILL_STRENGTH), weg von from. Insassen von Wagen und Weggebeamte nicht – außer riders: Insassen
## eines Wagens, den eine stürzende Brücke zerquetscht hat (_crush_zone; wie destruction._crush_area, „wer darin sitzt, mit ihm“).
func _kill(w: Variant, from: Vector3, strength := KILL_STRENGTH, riders := false) -> void:
	if not is_instance_valid(w) or not (w is Node3D):
		return
	var o := w as Object
	if o.get("is_dead") == true or (o.get("in_vehicle") != null and not riders) or o.get("displaced") == true \
			or not o.has_method("apply_damage"):
		return
	var at := (w as Node3D).global_position
	var lethal := KILL_DAMAGE
	var hp: Variant = o.get("health")
	if hp is float or hp is int:
		lethal = maxf(lethal, float(hp) + 1.0)
	var cap: Variant = o.get("max_health")
	if cap is float or cap is int:
		lethal = maxf(lethal, float(cap))
	var push := Vector3(at.x - from.x, 0.0, at.z - from.z)
	if o.has_method("set_last_hit"):
		o.call("set_last_hit", strength, at + Vector3.UP * 1.4, "collapse")
	o.call("apply_damage", lethal, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, true)


## Tote einer gesprengten Brücke fallen – RÜCKFALL ohne Gore-Knoten (Prüfungen ohne Szene; sonst gore.fall_to_death): Ihre eigene
## Physik ruht (walker kehrt bei is_down vor der Schwerkraft zurück), also beschleunigt auf das, was darunter liegt (Strahl auf Boden
## und Gebäude ohne die Brückenhälften, deren Kollision erst mit dem Abriss ausgeht). Ragdolls fallen selbst. Wie
## destruction._drop_corpse; der Tween hängt an uns (schlafende Figuren hielten ihren eigenen an).
func _drop_corpses(victims: Array, exclude: Array[RID]) -> void:
	if not _fx_ok():
		return
	var space := _root.get_world_3d().direct_space_state
	for w: Variant in victims:
		if not is_instance_valid(w) or not (w is Node3D) or (w as Node).has_meta("ragdoll"):
			continue
		if (w as Object).get("is_down") != true and (w as Object).get("is_dead") != true:
			continue
		var at := (w as Node3D).global_position
		var floor_y := Terrain.ground_at(at.x, at.z)
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, floor_y - 1.0, at.z),
			Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			floor_y = (hit["position"] as Vector3).y
		var height := at.y - floor_y
		if height < 0.05:
			continue
		var tween := create_tween()
		tween.tween_property(w, "global_position:y", floor_y, sqrt(2.0 * height / 9.8)) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## Der Gore-Knoten (main.gd setzt Walker.gore) – null in Prüfungen ohne Spielszene oder wenn er nichts vom Sturz weiß.
func _gore() -> Variant:
	var gore: Variant = WalkerScript.gore
	if gore == null or not is_instance_valid(gore) or not (gore as Object).has_method("fall_to_death"):
		return null
	return gore


# ==============================================================================
#  KELLEREINGÄNGE: KIOSK, AUSSTANZUNG, UNTERE TÜR (Etappe 3)
# ==============================================================================

## Optik des Kiosks aus dem Baukasten (UndergroundKit.kiosk) samt Maßen. Liefert der Baukasten noch nichts (leerer Knoten oder
## keine Maße), baut _fallback_kiosk einen schlichten – ein Eingang, den man nicht sieht, ist keiner.
func _kiosk_visual(e: Entrance, accent: Color) -> void:
	# Etappe 3b: Der Baukasten baut echte Stufen bis in die Tiefe e.depth (5. Parameter) – per Script.call, damit ein Baukasten
	# ohne ihn (noch) nicht am Parser scheitert
	var kit: Script = UndergroundKit
	var made: Variant
	if _kit_args("kiosk") >= 5:
		made = kit.call("kiosk", _materials, e.kind, e.sign_text, accent, e.depth)
	else:
		made = kit.call("kiosk", _materials, e.kind, e.sign_text, accent)
	var node: Node3D = null
	var size := Vector3.ZERO
	e.stair_local = PackedVector3Array()
	e.shaft = AABB()
	if made is Dictionary:
		var raw_node: Variant = (made as Dictionary).get("node")
		if raw_node is Node3D:
			node = raw_node
		var raw_size: Variant = (made as Dictionary).get("size")
		if raw_size is Vector3:
			size = raw_size
		var raw_door: Variant = (made as Dictionary).get("door")   # Türpunkt lokal, vor der Türebene (Laufziel)
		if raw_door is Vector3:
			e.stand = raw_door   # add_entrance rechnet ihn in Welt um
		_take_stair(e, made as Dictionary)   # Bahn lokal: Tür -> Stufen -> unteres Podest; Schacht
	var fallback := size.x < 0.5 or size.y < 1.0 or size.z < 0.5
	if fallback:
		size = KIOSK_FALLBACK_CELLAR if e.kind == ENTRANCE_CELLAR else KIOSK_FALLBACK_PLAZA
		e.stand = Vector3.INF
	if node == null or node.get_child_count() == 0:
		if node != null:
			node.queue_free()   # leerer Platzhalter, noch in keinem Baum
		node = _fallback_kiosk(e, size)
	e.visual = node
	e.size = size
	if e.stair_local.size() < 2:
		_fallback_stair(e)


## Ersatztreppe (Baukasten ohne "stair"): von der Türschwelle geradeaus nach hinten, nach 0,65 m Absatz mit STAIR_FALLBACK_SLOPE
## hinunter bis e.depth, dann ein Absatz von 0,8 m – reicht der Kiosk nicht, läuft sie unter dem Gehweg weiter. Schacht drumherum.
func _fallback_stair(e: Entrance) -> void:
	var hl := e.size.z / 2.0
	var top := hl - 0.65
	var run := e.depth / STAIR_FALLBACK_SLOPE
	var foot := top - run
	e.stair_local = PackedVector3Array([Vector3(0.0, 0.0, hl), Vector3(0.0, 0.0, top), Vector3(0.0, -e.depth, foot),
		Vector3(0.0, -e.depth, foot - 0.8)])
	if not e.shaft.has_volume():
		var half_w := minf(e.size.x / 2.0, 0.9)
		e.shaft = AABB(Vector3(-half_w, -e.depth - 0.2, foot - 1.2), Vector3(half_w * 2.0, e.depth + 0.2, hl - foot + 1.2))


## Ersatz-Kiosk (nur ohne Baukasten-Optik): dunkles Stahlgehäuse, Leuchtband über der Tür mit dunkler Schrift. 2 Oberflächen
## plus Schrift, Sichtweite DETAIL_RANGE_MEDIUM, kein Light3D. Das Leuchtband heißt "Sign" (geht beim toten Kiosk aus).
func _fallback_kiosk(e: Entrance, size: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "KioskFallback"
	var housing := MeshInstance3D.new()
	housing.name = "Housing"
	housing.mesh = MeshFactory.box(size)
	housing.material_override = _mat("steel")
	housing.position = Vector3(0.0, size.y / 2.0, 0.0)
	housing.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	root.add_child(housing)
	var band := MeshInstance3D.new()
	band.name = "Sign"
	band.mesh = MeshFactory.box(Vector3(size.x * 0.8, 0.28, 0.06))
	band.material_override = _mat("glow")
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.position = Vector3(0.0, size.y - 0.35, size.z / 2.0 + 0.04)
	band.visibility_range_end = Config.DETAIL_RANGE_MEDIUM
	root.add_child(band)
	# keine Schrift auf dem Band (Nutzer 2026-10-20: keine Benamungen)
	return root


## Gehäuse: StaticBody3D „Kiosk_<id>“ auf LAYER_BUILDINGS unter „Underground“ (NIE unter sidewalks/streets – Kopf), die Optik als
## Kind (die Sichtblocker-Logik von building_interiors sammelt die Geometrie unter dem Körper und macht den Kiosk durchsichtig,
## wenn er einen Agenten verdeckt). Geländer aus meta "rails" (Array[AABB], lokal) als Kindkörper auf LAYER_RAILING.
func _build_kiosk_body(e: Entrance) -> void:
	var body := StaticBody3D.new()
	body.name = ("Kiosk_" + e.id).validate_node_name()
	body.collision_layer = Config.LAYER_BUILDINGS
	body.collision_mask = 0
	body.set_meta("entrance", e.id)
	body.transform = Transform3D(Basis(Vector3.UP, e.yaw), e.origin)
	_add_box(body, Transform3D(Basis.IDENTITY, Vector3(0.0, e.size.y / 2.0, 0.0)), e.size)
	if e.visual != null:
		e.visual.name = "Look"
		body.add_child(e.visual)
		if e.visual.has_meta("rails"):
			var boxes: Variant = e.visual.get_meta("rails")
			if boxes is Array and not (boxes as Array).is_empty():
				var rails := StaticBody3D.new()
				rails.name = "Rails"
				rails.collision_layer = Config.LAYER_RAILING
				rails.collision_mask = 0
				body.add_child(rails)
				for box: Variant in boxes:
					if box is AABB:
						_add_box(rails, Transform3D(Basis.IDENTITY, (box as AABB).get_center()), (box as AABB).size)
	_root.add_child(body)
	e.body = body


## Ausstanz-Hindernis für den Bake: Grundfläche + CARVE_GROW, gedreht wie der Kiosk (die Ecken werden hier gedreht, das Hindernis
## selbst bleibt ungedreht – wie swars_object_decks.island_carve), von 1 m unter dem Boden bis über das Dach. Unter
## navigation.sidewalks UND .streets (jede Region backt nur ihre eigenen Kinder; ein Platzkiosk kann auf einer überdeckten
## Straße stehen). Gruppe BAKE_TEMP_GROUP: bake() gibt sie danach frei.
func _carve(e: Entrance) -> void:
	if _navigation == null or not is_instance_valid(_navigation):
		return
	var basis := Basis(Vector3.UP, e.yaw)
	var hx := e.size.x / 2.0 + CARVE_GROW
	var hz := e.size.z / 2.0 + CARVE_GROW
	var verts := PackedVector3Array()
	for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		var w := basis * Vector3(corner.x, 0.0, corner.y)
		verts.append(Vector3(w.x, 0.0, w.z))
	for root_name: String in ["sidewalks", "streets"]:
		var parent: Variant = _navigation.get(root_name)
		if not (parent is Node3D) or not is_instance_valid(parent):
			continue
		var ob := NavigationObstacle3D.new()
		ob.name = ("KioskCarve_%s_%s" % [root_name, e.id]).validate_node_name()
		ob.affect_navigation_mesh = true
		ob.carve_navigation_mesh = true   # exakt am Rand, ohne Agentenradius (wie die Bürgersteig-Stanzen)
		ob.avoidance_enabled = false
		ob.vertices = verts
		ob.position = Vector3(e.origin.x, e.origin.y - 1.0, e.origin.z)
		ob.height = e.size.y + 1.3
		ob.add_to_group(CityNavigation.BAKE_TEMP_GROUP)
		(parent as Node3D).add_child(ob)
		e.carves.append(ob)


## Kellerkiosk: untere Tür in der B1-Wand, die zum Kiosk zeigt (größter Anteil der Kioskmitte am halben Hausmaß), so weit es
## geht genau gegenüber. NICHT begehbar (passable = false): building_interiors/interior_kit malen Portal, Rahmen und die freie
## Spur, die Wand bleibt zu – hinter ihr ist nur Erde, die Treppe ist ein Transit. Andere Öffnungen derselben Wand
## (Tunnelmünder) behalten EXIT_GAP Abstand. mouth = Mitte der Tür auf der Fassade (Fußboden), spot = BOTTOM_IN dahinter.
func _cellar_exit(e: Entrance) -> void:
	var entry: Object = e.entry
	var body: Node3D = entry.get("body")
	var size: Vector3 = entry.get("size")
	var xf := _xform(body)
	var local := xf.affine_inverse() * e.origin
	var rx := absf(local.x) / maxf(size.x / 2.0, 0.01)
	var rz := absf(local.z) / maxf(size.z / 2.0, 0.01)
	var normal := Vector3(1.0 if local.x >= 0.0 else -1.0, 0.0, 0.0) if rx >= rz \
		else Vector3(0.0, 0.0, 1.0 if local.z >= 0.0 else -1.0)
	var tangent := Vector3(-normal.z, 0.0, normal.x)
	var face := size.x / 2.0 if absf(normal.x) > 0.5 else size.z / 2.0
	var along := size.z / 2.0 if absf(normal.x) > 0.5 else size.x / 2.0
	var gap := Vector2(maxf(absf(local.x) - size.x / 2.0, 0.0), maxf(absf(local.z) - size.z / 2.0, 0.0)).length()
	if gap > KIOSK_HOUSE_WARN:
		push_warning("PASSAGES: Kellerkiosk %s steht %.1f m von seinem Haus" % [e.id, gap])
	var limit := maxf(along - Config.WALL_THICKNESS - EXIT_WIDTH / 2.0 - 0.3, 0.0)
	var offset := _free_offset(entry, e.level, normal, clampf(local.dot(tangent), -limit, limit), limit)
	_interiors.add_opening(entry, e.level, normal, offset, EXIT_WIDTH, e.id, false)
	# was add_opening wirklich eingetragen hat (es klemmt Breite und Lage selbst)
	var openings: Variant = entry.get("openings")
	if openings is Dictionary:
		for o: Variant in (openings as Dictionary).get(e.level, []):
			if o is Dictionary and String((o as Dictionary).get("passage", "")) == e.id:
				offset = float((o as Dictionary)["offset"])
	var on_face := xf * (normal * face + tangent * offset)
	e.mouth = Vector3(on_face.x, float(_interiors.floor_world_y(entry, e.level)), on_face.z)
	var out := xf.basis * normal
	e.inward = -Vector3(out.x, 0.0, out.z).normalized()
	e.spot = e.mouth + e.inward * (Config.WALL_THICKNESS + BOTTOM_IN)   # wie building_interiors.opening_world "inside"


## Lage entlang der Wand für den Ausgang: wunsch, wenn frei; sonst die nächste Stelle neben den Öffnungen derselben Wand
## (Abstand EXIT_GAP), höchstens limit von der Wandmitte.
func _free_offset(entry: Object, level: int, normal: Vector3, wish: float, limit: float) -> float:
	var others: Array = []
	var openings: Variant = entry.get("openings")
	if openings is Dictionary:
		for o: Variant in (openings as Dictionary).get(level, []):
			if o is Dictionary and (o as Dictionary).get("normal") == normal:
				others.append(o)
	if others.is_empty():
		return wish
	var candidates: Array[float] = [wish]
	for o: Dictionary in others:
		var need := (float(o["width"]) + EXIT_WIDTH) / 2.0 + EXIT_GAP
		candidates.append(float(o["offset"]) + need)
		candidates.append(float(o["offset"]) - need)
	var best := wish
	var best_d := INF
	for c: float in candidates:
		if absf(c) > limit + 0.001:
			continue
		var free := true
		for o: Dictionary in others:
			if absf(c - float(o["offset"])) < (float(o["width"]) + EXIT_WIDTH) / 2.0 + EXIT_GAP - 0.001:
				free = false
				break
		if free and absf(c - wish) < best_d:
			best_d = absf(c - wish)
			best = c
	if best_d == INF:
		push_warning("PASSAGES: Kiosk-Ausgang an %s überlappt eine andere Öffnung der Wand" % str(normal))
	return best


## Platzkiosk an seinen Tunnel hängen: untere Tür = hausloses Ende b (dort zeichnet der Baukasten den grünen Ausgang mit EXIT),
## spot = BOTTOM_IN davor auf dem Weg, Haus und Ebene = Ende a (dem gehört der ganze Gang).
func _bind_plaza(e: Entrance, p: Passage) -> void:
	e.entry = p.ends[0]["entry"]
	e.level = int(p.ends[0]["level"])
	e.body_id = int(p.ends[0]["body_id"])
	e.mouth = p.pts[p.pts.size() - 1]
	e.inward = -_dir_at(p, p.length)
	var at := _point_at(p, maxf(p.length - BOTTOM_IN, 0.5))
	e.spot = Vector3(at.x, e.mouth.y, at.z)
	var gap := Vector2(e.mouth.x - e.door.x, e.mouth.z - e.door.z).length()
	if gap > PLAZA_TUNNEL_WARN:
		push_warning("PASSAGES: Platzkiosk %s – Tunnelende %.1f m neben dem Kiosk" % [e.id, gap])
	if not p.alive[0]:
		e.alive = false
	_register_entrance_body(e)


func _register_entrance_body(e: Entrance) -> void:
	var ids: Array = _entrance_by_body.get(e.body_id, [])
	if not ids.has(e.id):
		ids.append(e.id)
	_entrance_by_body[e.body_id] = ids


## Führt der Kiosk noch irgendwohin? (lebt, unteres Haus steht, untere Tür bekannt)
func _usable(e: Entrance) -> bool:
	if e == null or not e.alive or e.entry == null or not is_instance_valid(e.entry) or not e.mouth.is_finite():
		return false
	var body: Variant = (e.entry as Object).get("body")
	return body is Node3D and is_instance_valid(body)


## Toter Kiosk (sein Haus bzw. das Haus seines Tunnels ist eingestürzt, er wurde gesprengt oder sein Platztunnel ist verschüttet):
## Schild dunkel (Sperrbretter), Klick -> ENTRANCE BLOCKED bzw. unten EXIT BLOCKED.
func _kill_entrance(e: Entrance) -> void:
	if not e.alive:
		return
	e.alive = false
	_set_sign_lit(e, false)


## Leuchtschild an/aus: über UndergroundKit.kiosk_set_dead (Strom der Leuchtteile über Instanz-Uniforms, Sperrbretter, dunkle
## Schrift – kein geteiltes Material wird verändert); fehlt die Funktion (Ersatz-Kiosk, älterer Baukasten), werden die
## Schildteile ausgeblendet – Knoten, deren Name mit "Sign" beginnt, mit meta "kiosk_sign", und Schriften.
func _set_sign_lit(e: Entrance, lit: bool) -> void:
	if e.visual == null or not is_instance_valid(e.visual):
		return
	if e.visual.has_meta("kiosk") and _kit_has("kiosk_set_dead"):
		var kit: Script = UndergroundKit   # über Script.call: statische Funktion, die es beim Parsen vielleicht noch nicht gab
		kit.call("kiosk_set_dead", e.visual, not lit)
		return
	for node: Node in e.visual.find_children("*", "Node3D", true, false):
		if node is Label3D or String(node.name).begins_with("Sign") or node.has_meta("kiosk_sign"):
			(node as Node3D).visible = lit


## Zahl der Parameter einer statischen Funktion von UndergroundKit (-1 = gibt es nicht); einmal nachgesehen.
func _kit_args(method: String) -> int:
	if not _kit_argc.has(method):
		var count := -1
		for item: Dictionary in (UndergroundKit as Script).get_script_method_list():
			if String(item.get("name", "")) == method:
				var args: Variant = item.get("args")
				count = (args as Array).size() if args is Array else 0
				break
		_kit_argc[method] = count
	return int(_kit_argc[method])


## Hat UndergroundKit diese statische Funktion? (RENDER kann sie nachreichen – dann wird sie benutzt; einmal nachgesehen)
func _kit_has(method: String) -> bool:
	if not _kit_methods.has(method):
		var found := false
		for item: Dictionary in (UndergroundKit as Script).get_script_method_list():
			if String(item.get("name", "")) == method:
				found = true
				break
		_kit_methods[method] = found
	return bool(_kit_methods[method])


# ==============================================================================
#  KELLEREINGÄNGE: KLICK, GANG, DURCHFAHRT (Etappe 3)
# ==============================================================================

## Trupp und Banner einmal an der Szene suchen, falls main.gd bind_controls (noch) nicht aufruft: die erste Szene bzw. der erste
## Vorfahr mit einer Eigenschaft "squad" (mit selected_agents), das Banner aus dessen "hud".notoriety_banner.
func _discover_controls() -> void:
	if squad != null and is_instance_valid(squad):
		return
	squad = null
	if not is_inside_tree():
		return
	var candidates: Array[Node] = []
	var scene := get_tree().current_scene
	if scene != null:
		candidates.append(scene)
	var at := get_parent()
	while at != null:
		candidates.append(at)
		at = at.get_parent()
	for node: Node in candidates:
		var found: Variant = node.get("squad")
		if not (found is Object) or not is_instance_valid(found) or not (found as Object).has_method("selected_agents"):
			continue
		squad = found
		if banner == null or not is_instance_valid(banner):
			var hud: Variant = node.get("hud")
			if hud is Object and is_instance_valid(hud):
				var b: Variant = (hud as Object).get("notoriety_banner")
				if b is Object and is_instance_valid(b):
					banner = b
		return


## Ausgewählte Agenten, die gehen können (wie elevator_control._selected_on_foot).
func _selected() -> Array:
	if squad == null or not is_instance_valid(squad) or not (squad as Object).has_method("selected_agents"):
		return []
	return _travelers(squad.selected_agents())


## Dieselbe Regel für eine ausdrückliche Gruppe (Multiplayer Stufe 0, 2026-11-17: Agenten aus dem Befehl)
func _travelers(agents: Array) -> Array:
	var result: Array = []
	for agent: Variant in agents:
		if _can_travel(agent):
			result.append(agent)
	return result


## Kann diese Figur durch einen Kiosk? (lebt, steht, zu Fuß, nicht schon versteckt, nicht auf dem OP-Tisch)
static func _can_travel(w: Variant) -> bool:
	if w == null or not is_instance_valid(w) or not (w is Node3D):
		return false
	var o := w as Object
	if o.get("is_dead") == true or o.get("is_down") == true or o.get("displaced") == true:
		return false
	if o.get("in_vehicle") != null or o.get("boarding") != null:
		return false
	if o.has_method("in_surgery") and o.call("in_surgery") == true:
		return false
	if o.has_method("is_on_script_path") and o.call("is_on_script_path") == true:
		return false   # geht gerade eine Kiosktreppe (oder einen anderen geskripteten Weg)
	return true


## Steht die Figur dort, wo dieser Gang beginnt? down: draußen auf der Straße auf Höhe der Kiosktür; sonst im Haus der unteren
## Tür auf deren Ebene (im Keller oder – Platzkiosk – im Tunnel, der dem Haus gehört).
func _in_context(w: Variant, e: Entrance, down: bool) -> bool:
	if down:
		return int(_interiors.floor_of(w)) < 0 \
			and absf((w as Node3D).global_position.y - e.door.y) <= CONTEXT_HEIGHT
	return _interiors.building_of(w as Node3D) == e.entry and int(_interiors.floor_of(w)) == e.level


static func _place_key(entry: Variant, level: int) -> String:
	if entry == null or not is_instance_valid(entry):
		return ""
	return "%d:%d" % [(entry as Object).get_instance_id(), level]


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Welcher Kiosk liegt unter dem Klick? {"entrance", "down"} oder {}. Unten zählt der EXIT, wenn ein Ausgewählter auf dessen
## Ebene steht und der Klick höchstens ENTRANCE_CLICK_RADIUS daneben liegt; oben die Kiosktür, wenn ein Ausgewählter draußen
## steht – im Radius um die Tür ODER wenn der Sehstrahl Kamera -> Ziel das Gehäuse schneidet (ein Klick aufs Dach trifft den
## Boden dahinter). Immer nur auf der Höhe der Tür (CLICK_HEIGHT), nie aus der Etage darüber.
## eye (Multiplayer Stufe 0, 2026-11-17): Kamera-Auge aus dem Befehl statt der Kamera dieses Rechners; INF = nur der Radius.
func _entrance_hit(target: Vector3, group: Array, eye: Vector3) -> Dictionary:
	var outside := false
	var below := {}
	for agent: Variant in group:
		var level := int(_interiors.floor_of(agent))
		if level < 0:
			outside = true
		elif Levels.is_basement(level):
			var entry: Variant = _interiors.building_of(agent as Node3D)
			if entry != null:
				below[_place_key(entry, level)] = true
	var best := INF
	var hit := {}
	for e: Entrance in _entrances.values():
		if e.mouth.is_finite() and below.has(_place_key(e.entry, e.level)) and absf(target.y - e.mouth.y) <= CLICK_HEIGHT:
			var d := _flat(target, e.mouth)
			if d <= Config.ENTRANCE_CLICK_RADIUS and d < best:
				best = d
				hit = {"entrance": e, "down": false}
		if outside and absf(target.y - e.door.y) <= CLICK_HEIGHT:
			var d_door := _flat(target, e.door)
			var on_box := eye.is_finite() and _ray_box(e, eye, target + (target - eye).normalized() * 0.5) < INF
			if on_box:
				d_door = minf(d_door, 0.5)
			if (on_box or d_door <= Config.ENTRANCE_CLICK_RADIUS) and d_door < best:
				best = d_door
				hit = {"entrance": e, "down": true}
	return hit


## Kamera-Auge dieses Rechners für den Gehäusetest des Klicks (Multiplayer Stufe 0, 2026-11-17: öffentlich – die Eingabestelle
## main._handle_move_click legt es in den Klickbefehl, der Ausführer liest keine Kamera).
func camera_eye() -> Vector3:
	return _camera_eye()


func _camera_eye() -> Vector3:
	if not is_inside_tree():
		return Vector3.INF
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.INF
	return cam.global_position


## Schnitt der Strecke from -> to mit dem (um CLICK_PAD vergrößerten) Gehäuse des Kiosks: Streckenparameter 0..1 des Eintritts,
## INF = kein Schnitt.
static func _ray_box(e: Entrance, from: Vector3, to: Vector3) -> float:
	if e.size == Vector3.ZERO:
		return INF
	var inv := Transform3D(Basis(Vector3.UP, e.yaw), e.origin).affine_inverse()
	var a := inv * from
	var d := inv * to - a
	var lo := Vector3(-e.size.x / 2.0 - CLICK_PAD, -CLICK_PAD, -e.size.z / 2.0 - CLICK_PAD)
	var hi := Vector3(e.size.x / 2.0 + CLICK_PAD, e.size.y + CLICK_PAD, e.size.z / 2.0 + CLICK_PAD)
	var t0 := 0.0
	var t1 := 1.0
	for axis in 3:
		if absf(d[axis]) < 0.000001:
			if a[axis] < lo[axis] or a[axis] > hi[axis]:
				return INF
			continue
		var ta := (lo[axis] - a[axis]) / d[axis]
		var tb := (hi[axis] - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return INF
	return t0


## Laufbefehl zur Tür (squad.move_selected, Renntempo wie Türen und Aufzüge; draußen auf die Stadtkarte eingerastet, unten auf
## der Etagenkarte) und den Gang merken. Wer schon zu einem anderen Kiosk unterwegs war, hat jetzt diesen Befehl.
## agents (Multiplayer Stufe 0, 2026-11-17): die Agenten des Befehls – der Laufbefehl geht an IHREN Trupp (move_group), wie bisher
## mit der ganzen Gruppe (move_group lässt Insassen und Liegende selbst weg); null = Auswahl des lokalen Trupps (move_selected).
func _start_trip(e: Entrance, down: bool, group: Array, agents = null) -> void:
	var goal := e.stand if down else e.spot
	for old: Trip in _trips.duplicate():
		for agent: Variant in group:
			old.walkers.erase(agent)
		if old.walkers.is_empty():
			_trips.erase(old)
	var player := Squads.LOCAL_PLAYER
	if agents == null:
		if squad.has_method("move_selected"):
			squad.move_selected(goal, down, false)
	else:
		player = _player_of(agents)
		var team: Variant = Squads.squad_of_player(player)
		if team == null and player == Squads.LOCAL_PLAYER:
			team = squad   # ohne Register (Testszene): der lokale Trupp
		if team != null and (team as Object).has_method("move_group"):
			team.move_group(agents, goal, down, false)
	var trip := Trip.new()
	trip.entrance = e
	trip.player = player
	if agents != null:
		trip.party = (agents as Array).duplicate()
	trip.down = down
	trip.goal = goal
	for agent: Variant in group:
		trip.walkers.append(agent)
		var serial: Variant = (agent as Object).get("order_serial")
		trip.serials[agent] = int(serial) if serial != null else 0
	_trips.append(trip)
	set_process(true)
	_step_trip(trip, 0.0)


func _process(delta: float) -> void:
	for trip: Trip in _trips.duplicate():
		_step_trip(trip, delta)
	for stair: Stair in _transits.duplicate():
		_step_stair(stair, delta)
	_sync_stairs()
	_step_camera()
	if _trips.is_empty() and _transits.is_empty() and not _cam_on:
		set_process(false)


## Ein Gang je Bild: Wer einen anderen Klickbefehl bekam (order_serial), nicht mehr gehen kann oder kein Laufziel an der Tür
## mehr hat (Angriff, Aufheben, Einsteigen – kein Klick), gehört nicht mehr dazu. Erreicht jemand ENTRANCE_REACH im richtigen
## Zusammenhang, beginnt die Durchfahrt. Kommt WALK_GIVE_UP Sekunden niemand WALK_PROGRESS näher: Banner, Gang vorbei.
func _step_trip(trip: Trip, delta: float) -> void:
	var e := trip.entrance
	if not _usable(e):
		_post("ENTRANCE BLOCKED" if trip.down else "EXIT BLOCKED", COL_WARN, trip.player)
		_trips.erase(trip)
		return
	for agent: Variant in trip.walkers.duplicate():
		var serial: Variant = (agent as Object).get("order_serial") if is_instance_valid(agent) else null
		if not _can_travel(agent) or (serial != null and int(serial) != int(trip.serials.get(agent, 0))):
			trip.walkers.erase(agent)
	if trip.walkers.is_empty():
		_trips.erase(trip)
		return
	var heading := false
	var closest := INF
	var lead: Variant = null
	var lead_d := INF
	for agent: Variant in trip.walkers:
		var at: Vector3 = (agent as Node3D).global_position
		var d := _flat(at, trip.goal)
		closest = minf(closest, d)
		var nav: Variant = (agent as Object).get("nav_agent")
		if nav is NavigationAgent3D and _flat((nav as NavigationAgent3D).target_position, trip.goal) <= ORDER_DRIFT:
			heading = true
		if d <= Config.ENTRANCE_REACH and d < lead_d and _in_context(agent, e, trip.down):
			lead = agent
			lead_d = d
	if lead != null:
		_begin_transit(trip, lead)
		return
	if not heading:
		_trips.erase(trip)
		return
	if closest < trip.best - WALK_PROGRESS:
		trip.best = closest
		trip.stall = 0.0
	else:
		trip.stall += delta
	if trip.stall >= WALK_GIVE_UP:
		_post("ENTRANCE OUT OF REACH", COL_WARN, trip.player)
		_trips.erase(trip)


## Treppengang beginnen: der Erste an der Tür, dazu jeder Ausgewählte und jeder Läufer dieses Gangs im selben Zusammenhang höchstens
## COMPANION_REACH von der Tür, dazu ihr Gefolge (Kette wie elevator_control). Sie reihen sich in die Kolonne dieser Treppe ein
## (_enqueue; läuft dort schon eine in derselben Richtung, hinten an). Nachzügler gehen direkt zur Tür und folgen beim Ankommen.
func _begin_transit(trip: Trip, lead: Variant) -> void:
	var e := trip.entrance
	var riders: Array = [lead]
	var pool: Array = trip.walkers.duplicate()
	# Wer sonst noch mitgeht: beim lokalen Spieler wie bisher seine AKTUELLE Auswahl (auch wer nach dem Klick dazugewählt wurde),
	# bei anderen Spielern die Gruppe ihres Befehls (Multiplayer Stufe 0, 2026-11-17 – keine fremde Auswahl lesen)
	for agent: Variant in (_selected() if trip.player == Squads.LOCAL_PLAYER else _travelers(trip.party)):
		if not pool.has(agent):
			pool.append(agent)
	var others: Array = []
	for agent: Variant in pool:
		if riders.has(agent) or not _can_travel(agent) or not _in_context(agent, e, trip.down):
			continue
		if _flat((agent as Node3D).global_position, trip.goal) > Config.COMPANION_REACH:
			continue
		others.append(agent)
	# Kolonne: der Erste an der Tür vorn, dann nach Abstand zur Tür (hinunter wie hinauf), Gefolgsleute zuletzt
	others.sort_custom(func(a: Variant, b: Variant) -> bool:
		return _flat((a as Node3D).global_position, trip.goal) < _flat((b as Node3D).global_position, trip.goal))
	riders.append_array(others)
	var followers := _followers_of(riders, e, trip.down)
	followers.sort_custom(func(a: Variant, b: Variant) -> bool:
		return _flat((a as Node3D).global_position, trip.goal) < _flat((b as Node3D).global_position, trip.goal))
	for agent: Variant in riders:
		trip.walkers.erase(agent)
	_enqueue(e, trip.down, riders, followers)
	trip.best = INF
	trip.stall = 0.0
	# Der Führende hält an der Tür (follow_script_path) – die Marschkolonne ist damit vorbei (march_column: BROKEN), die übrigen
	# Läufer dieses Gangs direkt zur Tür
	for agent: Variant in trip.walkers:
		if _can_travel(agent) and (agent as Object).has_method("move_to"):
			(agent as Object).call("move_to", trip.goal)
	if trip.walkers.is_empty():
		_trips.erase(trip)


## Gefolgsleute der Reisenden, die mitkommen: im selben Zusammenhang, Kette über COMPANION_REACH (wie
## elevator_control._follower_companions). Nur die eigene Liste – Gefolgsleute kommen nie in eine Agentenliste.
func _followers_of(riders: Array, e: Entrance, down: bool) -> Array:
	var result: Array = []
	if not is_inside_tree():
		return result
	var pool: Array = []
	for node: Node in get_tree().get_nodes_in_group(FOLLOWER_GROUP):
		if not is_instance_valid(node) or not (node is Node3D) or not ("persuaded_by" in node):
			continue
		var owner_agent: Variant = node.get("persuaded_by")
		if owner_agent == null or not riders.has(owner_agent):
			continue
		if _can_travel(node) and _in_context(node, e, down):
			pool.append(node)
	var anchors: Array = []
	for rider: Variant in riders:
		if is_instance_valid(rider):
			anchors.append((rider as Node3D).global_position)
	var grew := true
	while grew and not pool.is_empty():
		grew = false
		for i in range(pool.size() - 1, -1, -1):
			var p: Vector3 = (pool[i] as Node3D).global_position
			for anchor: Vector3 in anchors:
				if _flat(p, anchor) <= Config.COMPANION_REACH:
					result.append(pool[i])
					anchors.append(p)
					pool.remove_at(i)
					grew = true
					break
	return result


## Besitzer einer Gruppe (Multiplayer Stufe 0, 2026-11-17): owner_player des ersten Agenten, sonst der lokale Spieler
static func _player_of(agents: Array) -> int:
	if agents.is_empty() or not is_instance_valid(agents[0]):
		return Squads.LOCAL_PLAYER
	var owner: Variant = (agents[0] as Object).get("owner_player")
	return int(owner) if owner != null else Squads.LOCAL_PLAYER


## Alle Spieler-Agenten (Multiplayer Stufe 0, 2026-11-17): aus dem Register, ohne Register (Editor, Testszene) die des Trupps team
static func _all_agents(team: Variant) -> Variant:
	if Squads.get_register() != null:
		return Squads.all_agents()
	return (team as Object).get("agents") if team is Object and is_instance_valid(team) else null


## Ausgewählte Agenten in Truppreihenfolge (als einfaches Array, auch die gerade auf einer Treppe).
func _selected_all() -> Array:
	var out: Array = []
	if squad == null or not is_instance_valid(squad) or not (squad as Object).has_method("selected_agents"):
		return out
	for agent: Variant in squad.selected_agents():
		out.append(agent)
	return out


# ------------------------------------------------------------------------------
#  KIOSKTREPPE: KOLONNE, BAHN, ANKUNFT (Etappe 3b, siehe KIOSKTREPPE im Kopf)
# ------------------------------------------------------------------------------

## Kiosktreppen, die gerade benutzt werden, als Untergrund-Räume für underground_view – dasselbe Schema wie
## building_interiors.underground_spaces: {"key": "stair:<id>", "kind": "stair", "entry", "level", "center": Vector3, "half": Vector3,
## "yaw", "floor_y", "top_y", "focus": 0 (der erste Ausgewählte geht hier) | 1 (ein anderer Ausgewählter) | 2, "focus_point",
## "accent", "entrance", dazu "kiosk" (Knoten, vom Baukasten)}. Volumen = die Hülle des Treppenschachts (UndergroundKit.
## kiosk_stair_space); ohne Baukasten-Treppe Schacht samt Bahn bis durch die untere Tür (Kiosk-Rahmen) plus STAIR_CUT_PAD, von
## STAIR_CUT_BELOW unter dem Fußboden unten bis zur Türschwelle. Gemeldet, solange jemand auf den Stufen ist (und STAIR_HOLD danach);
## jede Änderung (auch des Fokus) feuert stairs_changed.
func stair_spaces() -> Array[Dictionary]:
	var spaces: Array[Dictionary] = []
	var selected := _selected_all()
	var lead: Variant = selected[0] if not selected.is_empty() else null
	var kit: Script = UndergroundKit
	for stair: Stair in _transits:
		var e := stair.entrance
		if not stair.shown or not e.mouth.is_finite() or e.stair_local.size() < 2:
			continue
		var focus := 2
		var focus_point := Vector3.INF
		for r: Rider in stair.riders:
			if (r.state != RIDER_WALK and r.state != RIDER_BACK) or not is_instance_valid(r.walker):
				continue
			var at := r.walker.global_position
			if not focus_point.is_finite():
				focus_point = at
			if lead != null and is_same(r.walker, lead):
				focus = 0
				focus_point = at
			elif focus > 1 and selected.has(r.walker):
				focus = 1
		# Der Baukasten kennt die Hülle des Schachts genau (Außenflächen = Schnittbox, dazu "kiosk": underground_view öffnet den Kiosk
		# mit dem Schnitt); ohne ihn das eigene Volumen aus Bahn und Schacht
		var space := {}
		if _kit_has("kiosk_stair_space") and e.visual != null and is_instance_valid(e.visual) and e.visual.is_inside_tree():
			var made: Variant = kit.call("kiosk_stair_space", e.visual, "stair:" + e.id, focus, focus_point)
			if made is Dictionary:
				space = made
		if space.is_empty():
			var box := _stair_box(e)
			var center: Vector3 = box["center"]
			space = {"center": center, "half": box["half"], "yaw": e.yaw, "floor_y": box["floor_y"], "top_y": box["top_y"],
				"accent": e.accent}
		if not focus_point.is_finite():
			var c: Vector3 = space["center"]
			focus_point = Vector3(c.x, float(space["floor_y"]), c.z)
		space["key"] = "stair:" + e.id
		space["kind"] = "stair"
		space["entry"] = e.entry
		space["level"] = e.level
		space["focus"] = focus
		space["focus_point"] = focus_point
		space["entrance"] = e.id
		spaces.append(space)
	return spaces


## Kamera (main._update_camera_floor fragt für den ersten Ausgewählten): Geht agent gerade eine Kiosktreppe, die absolute Höhe, auf die
## der Pivot soll – seine eigene Fußhöhe zwischen Fußboden unten und Türschwelle (camera_rig.pivot_abs_y; hinunter taucht die Kamera
## schon an der Tür ab und zoomt heran wie bei der Ankunft im Keller). Sonst NAN.
func stair_pivot_y(agent) -> float:
	if agent == null or not is_instance_valid(agent):
		return NAN
	for stair: Stair in _transits:
		for r: Rider in stair.riders:
			if (r.state == RIDER_WALK or r.state == RIDER_BACK) and is_same(r.walker, agent):
				var e := stair.entrance
				var low := e.door.y - e.depth
				if e.mouth.is_finite():
					low = minf(low, e.mouth.y)
				return clampf((agent as Node3D).global_position.y, low, e.door.y)
	return NAN


## Ist w gerade auf einer Kiosktreppe unterwegs (geht die Stufen bzw. im verdeckten Rückfall)? Wartende vor der Tür zählen nicht.
## Für Prüfungen, HUD und KI.
func on_stair(w) -> bool:
	var r := _rider_of(w)
	return r != null and r.state != RIDER_WAIT


## Reisende an die Kolonne der Treppe e (Richtung down) hängen – eine laufende in derselben Richtung bekommt sie hinten dazu, sonst
## eine neue. Wer schon an einer anderen Treppe WARTET, wechselt hierher; wer schon geht, bleibt dort. Wer weiter als join von der
## Tür steht, läuft erst per Navigation hin.
func _enqueue(e: Entrance, down: bool, agents: Array, followers: Array) -> void:
	var stair: Stair = null
	for s: Stair in _transits:
		if s.entrance == e and s.down == down:
			stair = s
			break
	if stair == null:
		stair = Stair.new()
		stair.entrance = e
		stair.down = down
		_transits.append(stair)
	var start := _stair_start(e, down)
	var everyone: Array = agents.duplicate()
	everyone.append_array(followers)
	for w: Variant in everyone:
		if not is_instance_valid(w) or not (w is Node3D):
			continue
		var old := _rider_of(w)
		if old != null:
			if old.state != RIDER_WAIT:
				continue
			old.state = RIDER_DONE
		var r := Rider.new()
		r.walker = w
		var serial: Variant = (w as Object).get("order_serial")
		r.serial = int(serial) if serial != null else -1
		r.join = Config.COMPANION_REACH if followers.has(w) else STAIR_JOIN
		stair.riders.append(r)
		if _flat((w as Node3D).global_position, start) > r.join and (w as Object).has_method("move_to"):
			(w as Object).call("move_to", start)
			r.reissue = STAIR_REISSUE
	set_process(true)


## Wo eine Figur stehen muss, um loszugehen: hinunter vor der Kiosktür, hinauf der Stehpunkt vor dem EXIT.
static func _stair_start(e: Entrance, down: bool) -> Vector3:
	return e.stand if down else e.spot


## KOLONNE AM TREPPENKOPF (Integration Etappe 3b, gemessen im Abnahmelauf): Startabstand allein reicht nicht – wer neben oder hinter
## dem Kiosk steht, geht erst außen um die Ecke (_street_approach), eine Spätere direkt vor der Tür war schneller vorn: Agent 2
## startete 48 Bilder vor Agent 1 und kam 2 Bilder NACH ihm unten an, beide liefen ineinander die Stufen hinunter (Kollision ist auf
## der Bahn aus). Darum darf r erst los, wenn sie den Treppenkopf (erster Punkt der Stufen in Laufrichtung) frühestens _gap_for(Tempo)
## nach der Vorigen erreicht: Abstand auf den Stufen dann STAIR_SPACING (ihr Tempo ist höchstens das der Vorigen, _rider_pace).
func _head_free(stair: Stair, r: Rider) -> bool:
	if not is_finite(stair.head_at):
		return true
	var e := stair.entrance
	var pace := _rider_pace(stair, r)
	var path := _stair_path(e, stair.down, r.walker.global_position, stair.slots, maxi(stair.riders.size(), 1))
	return stair.clock + _head_time(e, stair.down, path, pace) >= stair.head_at + _gap_for(pace) - 0.001


## Tempo der Figur w auf der Bahn (m/s): walker.script_path_speed() – ihr Tempo draußen mit der aktuellen Gangart (Gehen 3,0 / Rennen
## 6,0) samt Bremsen für Verletzung, Ausdauer und Kolonne –; fehlt die Funktion, geschätzt aus speed × gait × speed_factor (Agenten:
## 6,0 × 0,5 im Gehtempo). Geklemmt auf STAIR_PACE_MIN..STAIR_PACE_MAX.
static func _pace_of(w: Variant) -> float:
	if w == null or not is_instance_valid(w):
		return STAIR_PACE_FALLBACK
	var o := w as Object
	var pace := 0.0
	if o.has_method("script_path_speed"):
		var v: Variant = o.call("script_path_speed")
		if v is float or v is int:
			pace = float(v)
	if pace <= 0.0:
		var base: Variant = o.get("speed")
		if base is float or base is int:
			pace = float(base)
			var gait: Variant = o.get("gait")
			if gait is float or gait is int:
				pace *= float(gait)
			var factor: Variant = o.get("speed_factor")
			if factor is float or factor is int:
				pace *= float(factor)
	if pace <= 0.0:
		pace = STAIR_PACE_FALLBACK
	return clampf(pace, STAIR_PACE_MIN, STAIR_PACE_MAX)


## Tempo von r in dieser Kolonne: das eigene (_pace_of), höchstens das jeder Figur, die gerade die Bahn geht – die Bahn weicht niemandem
## aus, eine Schnellere liefe in die Vordere hinein (wie die Marschkolonne: hinten bremst man auf das Tempo vorn).
func _rider_pace(stair: Stair, r: Rider) -> float:
	var pace := _pace_of(r.walker)
	for other: Rider in stair.riders:
		if other != r and (other.state == RIDER_WALK or other.state == RIDER_BACK) and other.pace > 0.0:
			pace = minf(pace, other.pace)
	return pace


## KEIN ÜBERHOLEN, JEDES BILD (Integration 2026-10-20): walker läuft die Bahn mit script_path_speed() – seinem Tempo draußen, jedes
## Bild neu (ein Doppelklick unterwegs lässt rennen) – und nimmt die Tempo-Argumente von follow_script_path nicht mehr als Vorgabe.
## Den Deckel „nicht schneller als die Vordere“ setzt deshalb diese Treppe jedes Bild: walker.script_pace_cap = das Tempo, das die
## Gehende davor (kleinerer slot, dieselbe Richtung) gerade WIRKLICH geht. Rennen alle, rennt die Kolonne; rennt nur die Hintere,
## bleibt sie hinter der Vorderen. Zurückgehende (RIDER_BACK) laufen frei – sie gehen ihren eigenen Rückweg.
func _cap_column(stair: Stair) -> void:
	var walking: Array[Rider] = []
	for r: Rider in stair.riders:
		if r.state == RIDER_WALK and is_instance_valid(r.walker):
			walking.append(r)
	if walking.is_empty():
		return
	if walking.size() > 1:
		walking.sort_custom(func(a: Rider, b: Rider) -> bool: return a.slot < b.slot)
	var lead := INF
	for r: Rider in walking:
		r.walker.set("script_pace_cap", lead)
		lead = minf(lead, _pace_of(r.walker))


## Sekunden zwischen zwei Starts bei diesem Tempo: STAIR_SPACING Abstand auf der Bahn.
static func _gap_for(pace: float) -> float:
	return maxf(STAIR_SPACING / maxf(pace, STAIR_PACE_MIN), STAIR_GAP_MIN)


## Sekunden auf der Bahn path bis zum Treppenkopf bei pace m/s (die Bahn geht überall im selben Tempo).
func _head_time(e: Entrance, down: bool, path: PackedVector3Array, pace: float) -> float:
	var stair := _stair_world(e)
	if stair.size() < 2 or path.size() < 2:
		return 0.0
	var head := stair[0] if down else stair[stair.size() - 1]
	var best := 0
	var best_d := INF
	for i in path.size():
		var d := path[i].distance_to(head)
		if d < best_d - 0.001:
			best_d = d
			best = i
	var length := 0.0
	for i in range(1, best + 1):
		length += path[i - 1].distance_to(path[i])
	return length / maxf(pace, STAIR_PACE_MIN)


## Der Reisende zu w (in irgendeiner Kolonne, nicht erledigt), sonst null.
func _rider_of(w: Variant) -> Rider:
	if w == null:
		return null
	for stair: Stair in _transits:
		for r: Rider in stair.riders:
			if r.state != RIDER_DONE and is_same(r.walker, w):
				return r
	return null


## Eine Treppe je Bild: Ankunft der Gehenden, Abbruch und Laufziel der Wartenden, dann darf die Nächste los – die erste in
## Kolonnenreihenfolge, die nah genug an der Tür steht (ein Nachzügler hält die anderen nicht auf), frühestens _gap_for(Tempo) nach
## der vorigen. Ohne Wartende und Gehende (und nach STAIR_HOLD) ist die Treppe frei.
func _step_stair(stair: Stair, delta: float) -> void:
	var e := stair.entrance
	stair.gap = maxf(stair.gap - delta, 0.0)
	stair.clock += delta
	var start := _stair_start(e, stair.down)
	var next: Rider = null
	for r: Rider in stair.riders:
		if r.state == RIDER_DONE:
			continue
		if not is_instance_valid(r.walker):
			r.state = RIDER_DONE
			continue
		if r.state == RIDER_WALK or r.state == RIDER_BACK:
			if not bool(r.walker.call("is_on_script_path")):
				_rider_arrived(stair, r)
		elif r.state == RIDER_HIDDEN:
			r.timer -= delta
			if r.timer <= 0.0:
				_finish_hidden(stair, r)
		elif r.state == RIDER_WAIT:
			if not _still_waiting(stair, r, delta, start):
				r.state = RIDER_DONE
			elif next == null and _flat(r.walker.global_position, start) <= r.join:
				next = r
	if next != null and stair.gap <= 0.0 and _head_free(stair, next):
		_start_rider(stair, next)
		stair.gap = _gap_for(next.pace if next.pace > 0.0 else _pace_of(next.walker))
	_cap_column(stair)
	var walking := false
	var pending := false
	for r: Rider in stair.riders:
		if r.state == RIDER_WALK or r.state == RIDER_BACK:
			walking = true
		elif r.state == RIDER_WAIT or r.state == RIDER_HIDDEN:
			pending = true
	if walking:
		stair.hold = STAIR_HOLD
	else:
		stair.hold = maxf(stair.hold - delta, 0.0)
	stair.shown = walking or stair.hold > 0.0
	if sides_fog:
		_vs_stair_shown(stair, delta)   # Versus 0.9 (E1) Nacharbeit (2026-11-22): ein Verborgener öffnet keinen Kiosk
	if not walking and not pending and stair.hold <= 0.0:
		_transits.erase(stair)


## Versus 0.9 (E1) Nacharbeit (2026-11-22): Im Versus meldet eine Treppe ihren Schacht (stair_spaces → Schnitt im Boden, Kiosk offen,
## Tür unten, Tunnelende des Platzkiosks) nur, solange ein Gehender OHNE Meta net_fog (eigener oder sichtbarer Agent, jede andere Figur)
## auf ihr ist, und STAIR_HOLD danach. Sonst sähe der lokale Spieler den Kiosk eines verborgenen Gegners aufgehen. Gang, Buchung und
## Ankunft (begin_walk_transit/enter_level) bleiben unberührt; nur das Bild.
func _vs_stair_shown(stair: Stair, delta: float) -> void:
	var seen := false
	for r: Rider in stair.riders:
		if (r.state == RIDER_WALK or r.state == RIDER_BACK) and is_instance_valid(r.walker) \
				and not r.walker.has_meta(&"net_fog"):
			seen = true
			break
	stair.vs_hold = STAIR_HOLD if seen else maxf(stair.vs_hold - delta, 0.0)
	stair.shown = stair.vs_hold > 0.0


## Wartet r noch? Nein, wenn sie nicht mehr reisen kann, den Zusammenhang verlassen hat (Straße bzw. Haus + Ebene), einen neuen
## Klickbefehl bekam (order_serial) oder STAIR_WAIT lang nicht an die Tür kam. Wer noch weit weg ist, bekommt alle STAIR_REISSUE
## Sekunden die Tür als Laufziel zurück (Marschkolonne und Gefolge schreiben es um).
func _still_waiting(stair: Stair, r: Rider, delta: float, start: Vector3) -> bool:
	var w := r.walker
	if not _can_travel(w) or not _in_context(w, stair.entrance, stair.down):
		return false
	var serial: Variant = w.get("order_serial")
	if r.serial >= 0 and serial != null and int(serial) != r.serial:
		return false
	if _flat(w.global_position, start) <= r.join:
		return true
	r.wait += delta
	if r.wait > STAIR_WAIT:
		return false
	r.reissue -= delta
	if r.reissue <= 0.0:
		r.reissue = STAIR_REISSUE
		var nav: Variant = w.get("nav_agent")
		if nav is NavigationAgent3D and _flat((nav as NavigationAgent3D).target_position, start) > 0.6 \
				and w.has_method("move_to"):
			w.call("move_to", start)
	return true


## Losgehen: Gang beim Kern anmelden (hinunter mit dem Ziel – der Kern baut und öffnet es jetzt, damit der Keller offen daliegt, wenn
## sie unten ankommt), Bahn bauen, Weg-Modus starten. Ohne Weg-Modus (Figur ohne follow_script_path) verdeckt wie in Etappe 3.
func _start_rider(stair: Stair, r: Rider) -> void:
	var e := stair.entrance
	var w := r.walker
	if not _usable(e):
		_say_blocked(stair)   # hinunter: Haus weg bzw. Kiosk gesprengt; hinauf: Kiosk gesprengt (EXIT BLOCKED)
		r.state = RIDER_DONE
		return
	r.slot = stair.slots
	stair.slots += 1
	if _interiors.has_method("begin_walk_transit"):
		if stair.down:
			_interiors.begin_walk_transit(w, e.entry, e.level)
		else:
			_interiors.begin_walk_transit(w)
	r.pace = _rider_pace(stair, r)   # vor dem Wechsel auf WALK: zählt nur die, die schon gehen
	r.path = _stair_path(e, stair.down, w.global_position, r.slot, maxi(stair.riders.size(), 1))
	stair.head_at = maxf(stair.head_at, stair.clock + _head_time(e, stair.down, r.path, r.pace))
	var serial: Variant = w.get("order_serial")
	r.serial = int(serial) if serial != null else -1   # ab jetzt: Befehle UNTERWEGS (gelten nach der Ankunft, _order_during_walk)
	var walking := false
	if w.has_method("follow_script_path"):
		walking = bool(w.call("follow_script_path", r.path, r.pace, r.pace))
	var muted := sides_fog and w.has_meta(&"net_fog")   # Versus 0.9 (E1) Nacharbeit (2026-11-22): Türton im Nebel lautlos
	if walking:
		r.state = RIDER_WALK
		if not stair.down and r.slot == 0 and not muted:
			_door_sound(e.mouth)   # hinauf: die EXIT-Tür unten geht auf (hinunter macht enter_level den Türton unten)
		return
	# Rückfall: verdeckt wie in Etappe 3 (hide_walker, nach ENTRANCE_TIME absetzen)
	_walk_end(w)
	_interiors.hide_walker(w)
	r.state = RIDER_HIDDEN
	r.timer = Config.ENTRANCE_TIME
	if not muted:
		_door_sound(e.door if stair.down else e.mouth)


## Der Weg ist zu Ende (walker.script_path_result): am Ende -> hinunter enter_level am Bahnende (gerasteter Absetzpunkt, kein Sprung),
## hinauf leave_to am Bahnende (eigener Platz vor der Kiosktür). Ist das Ziel unten tot, geht sie dieselbe Bahn wieder hinauf
## (RIDER_BACK) und oben kommt ENTRANCE BLOCKED. Abgebrochen (am Anfang abgesetzt) oder von außen versetzt: nur den Gang beim Kern
## abmelden – die Buchung ist noch die von vorher, die Figur steht dort, wo sie hingehört. Ein Klickbefehl unterwegs gilt danach,
## wenn sein Ziel auf der Seite der Ankunft liegt (_order_during_walk). Tote Ankommende ohne Türereignis – unten auch am gesprengten
## Kiosk (walker legt eine auf den Stufen Gestorbene an das nähere Bahnende; dort bleibt sie gebucht).
func _rider_arrived(stair: Stair, r: Rider) -> void:
	var e := stair.entrance
	var w := r.walker
	var back := r.state == RIDER_BACK
	r.state = RIDER_DONE
	if int(w.get("script_path_result")) != PATH_DONE:
		_walk_end(w)
		# auf den Stufen hinauf gestorben (walker SCRIPT_PATH_DIED): die Leiche liegt draußen unter dem Gehweg, nicht mehr im Keller
		if not stair.down and w.get("is_dead") == true and _interiors.has_method("release_corpse"):
			_interiors.release_corpse(w)
		return
	var end := r.path[r.path.size() - 1]
	var dead: bool = w.get("is_dead") == true
	var wanted := Vector3.INF if back or dead else _order_during_walk(r, stair)
	if back or not stair.down:
		_interiors.leave_to(w, end, not dead)
		if wanted.is_finite():
			w.call("move_to", wanted)
		return
	var landed: Variant = false
	# Tote (auf den Stufen gestorben – auch, weil der Kiosk gesprengt wurde) liegen am Bahnende unten: dort buchen, solange das Haus steht
	if _usable(e) or (dead and _house_stands(e)):
		landed = _interiors.enter_level(w, e.entry, e.level, end, not dead)
	if landed is bool and landed:
		if wanted.is_finite():
			w.call("move_to", wanted)
		return
	if dead:
		_walk_end(w)   # Haus unten weg: die Leiche bleibt, wo sie liegt
		return
	# Ziel unten weg (Haus eingestürzt, Kiosk gesprengt): dieselbe Bahn wieder hinauf
	_say_blocked(stair)
	var up := r.path.duplicate()
	up.reverse()
	var pace := r.pace if r.pace > 0.0 else _pace_of(w)
	if bool(w.call("follow_script_path", up, pace, pace)):
		r.path = up
		r.state = RIDER_BACK
		return
	_interiors.leave_to(w, _street_spot(e, r.slot, maxi(stair.riders.size(), 1), true), false)


## Rückfall ohne Weg-Modus: nach ENTRANCE_TIME absetzen wie in Etappe 3. Wer schon wieder sichtbar ist (Einsturz-Rettung des Kerns),
## bleibt, wo er ist; bleibt jemand versteckt, kommt er sichtbar vor die Kiosktür.
func _finish_hidden(stair: Stair, r: Rider) -> void:
	var e := stair.entrance
	var w := r.walker
	r.state = RIDER_DONE
	if w.get("displaced") != true:
		return
	var count := maxi(stair.riders.size(), 1)
	if stair.down and _usable(e):
		var landed: Variant = _interiors.enter_level(w, e.entry, e.level, _bottom_spot(e, r.slot, count), true)
		if landed is bool and not landed:
			_say_blocked(stair)
	elif not stair.down and not _usable(e) and _house_stands(e):
		# hinauf durch einen inzwischen gesprengten Kiosk: zurück unten absetzen (EXIT BLOCKED)
		_say_blocked(stair)
		_interiors.enter_level(w, e.entry, e.level, _bottom_spot(e, r.slot, count), true)
	else:
		if stair.down:
			_say_blocked(stair)
		_interiors.leave_to(w, _street_spot(e, r.slot, count, true), true)
	if w.get("displaced") == true:
		_restore_fallback(w, _street_spot(e, r.slot, count, true))


## Ein Klickbefehl UNTERWEGS (order_serial seit dem Losgehen geändert, das Laufziel kam dabei an die Figur, die es auf den Stufen
## nicht befolgen konnte): sein Ziel, wenn es auf der Seite der Ankunft liegt (hinunter: im Haus unten bzw. im Kiosk-Tunnel; hinauf:
## draußen) – nur x/z sind verlässlich, die Höhe setzt move_to nach der eigenen. Sonst INF (die Figur bleibt an ihrem Platz).
func _order_during_walk(r: Rider, stair: Stair) -> Vector3:
	var w := r.walker
	var serial: Variant = w.get("order_serial")
	if r.serial < 0 or serial == null or int(serial) == r.serial:
		return Vector3.INF
	var nav: Variant = w.get("nav_agent")
	if not (nav is NavigationAgent3D):
		return Vector3.INF
	var goal := (nav as NavigationAgent3D).target_position
	if _flat(goal, w.global_position) < 0.3:
		return Vector3.INF   # nur das Halteziel des Weg-Modus
	return goal if _below_side(stair.entrance, goal) == stair.down else Vector3.INF


## Liegt p (x/z) auf der unteren Seite des Kiosks: im Grundriss des Hauses unten oder (Platzkiosk) über seinem Tunnel?
func _below_side(e: Entrance, p: Vector3) -> bool:
	if e.entry != null and is_instance_valid(e.entry):
		var body: Variant = (e.entry as Object).get("body")
		var size: Variant = (e.entry as Object).get("size")
		if body is Node3D and is_instance_valid(body) and size is Vector3:
			var local := _xform(body as Node3D).affine_inverse() * p
			if absf(local.x) <= (size as Vector3).x / 2.0 and absf(local.z) <= (size as Vector3).z / 2.0:
				return true
	if e.kind == ENTRANCE_PLAZA:
		var tube: Passage = _passages.get(e.tunnel)
		if tube != null:
			return _flat(_point_at(tube, _project(tube, p)), p) <= tube.width / 2.0 + 0.5
	return false


## Gang beim Kern abmelden (Abbruch ohne Umbuchung).
func _walk_end(w: Variant) -> void:
	if _interiors != null and is_instance_valid(_interiors) and _interiors.has_method("end_walk_transit"):
		_interiors.end_walk_transit(w)


func _say_blocked(stair: Stair) -> void:
	if not stair.blocked_said:
		stair.blocked_said = true
		_post("ENTRANCE BLOCKED" if stair.down else "EXIT BLOCKED", COL_WARN)


## Steht das Haus unten noch (Keller bzw. Besitzer des Platztunnels)? Auch wenn der Kiosk selbst tot ist.
func _house_stands(e: Entrance) -> bool:
	if e == null or e.entry == null or not is_instance_valid(e.entry):
		return false
	var body: Variant = (e.entry as Object).get("body")
	return body is Node3D and is_instance_valid(body)


## Bahn eines Reisenden (Welt, Füße). Hinunter: from -> (außen um die Kioskecke) -> vor die Tür -> Stufen -> Absatz -> vor die untere
## Tür -> hindurch -> eigener Absetzpunkt unten (gerastet = Punkt für enter_level). Hinauf: from -> Stehpunkt vor dem EXIT -> hindurch
## -> Absatz -> Stufen hinauf -> vor die Kiosktür -> eigener Platz auf dem Gehweg (= Punkt für leave_to).
func _stair_path(e: Entrance, down: bool, from: Vector3, slot: int, count: int) -> PackedVector3Array:
	var stair := _stair_world(e)
	var link := _bottom_link(e, stair[stair.size() - 1])
	var pts := PackedVector3Array([from])
	if down:
		pts.append_array(_street_approach(e, from))
		pts.append_array(stair)
		pts.append_array(link)
		pts.append(_snap_floor(_bottom_spot(e, slot, count)))
	else:
		if _flat(from, e.mouth) > _flat(e.spot, e.mouth) + 0.2:
			pts.append(e.spot)
		link.reverse()
		stair.reverse()
		pts.append_array(link)
		pts.append_array(stair)
		pts.append(e.stand)
		pts.append(_street_spot(e, slot, count, true))
	return _clean_path(pts)


## Treppenbahn in Welt (Kiosk-Rahmen: Ursprung Grundflächenmitte auf der Türhöhe, Tür an +z).
func _stair_world(e: Entrance) -> PackedVector3Array:
	var xf := Transform3D(Basis(Vector3.UP, e.yaw), e.origin)
	var out := PackedVector3Array()
	for p: Vector3 in e.stair_local:
		out.append(xf * p)
	return out


## Unten vom Treppenabsatz durch die untere Tür: vor die Tür (Schachtseite) und in ihre Mitte – nur wenn der Absatz noch vor der Wand
## liegt –, dann knapp hinter die Wand. Alles auf Fußbodenhöhe.
func _bottom_link(e: Entrance, landing: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	if not e.mouth.is_finite():
		return pts
	var wall := Config.WALL_THICKNESS if e.kind == ENTRANCE_CELLAR else 0.0
	var y := e.mouth.y
	# Abstand des Absatzes vor der Wand (negativ = davor). Der Baukasten legt das untere Podest meist direkt vor die Tür – dann
	# geht es ohne Zwischenpunkt hindurch (ein Punkt STAIR_LINK_OUT davor läge HINTER dem Podest: Schritt zurück).
	var out_d := (landing - e.mouth).dot(e.inward)
	if out_d < -STAIR_LINK_OUT - 0.05:
		var before := e.mouth - e.inward * STAIR_LINK_OUT
		pts.append(Vector3(before.x, y, before.z))
	if out_d < -0.05:
		pts.append(Vector3(e.mouth.x, y, e.mouth.z))
	var through := e.mouth + e.inward * (wall + STAIR_DOOR_IN)
	pts.append(Vector3(through.x, y, through.z))
	return pts


## Vor die Kiosktür kommen: Wer neben oder hinter dem Kiosk steht (lokal hinter der Türebene), geht außen um die Ecke(n), sonst gerade
## zum Türpunkt – nie quer durch das Glas.
func _street_approach(e: Entrance, from: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := Transform3D(Basis(Vector3.UP, e.yaw), e.origin)
	var local := xf.affine_inverse() * from
	var hw := e.size.x / 2.0
	var hl := e.size.z / 2.0
	if local.z < hl:
		var corner_x := (hw + STAIR_CORNER) * (1.0 if local.x >= 0.0 else -1.0)
		if local.z < -hl:
			out.append(xf * Vector3(corner_x, 0.0, -hl - STAIR_CORNER))
		out.append(xf * Vector3(corner_x, 0.0, hl + STAIR_CORNER))
	out.append(e.stand)
	return out


## Punkt unten auf das Netz der Etagenkarte rasten (wie building_interiors._transit_spot, ohne Hausprüfung): Dann ist das Bahnende genau
## der Punkt, den enter_level setzt. Liegt kein Netz nah genug (noch nicht synchron), bleibt es beim Punkt.
func _snap_floor(p: Vector3) -> Vector3:
	if _interiors == null:
		return p
	var map: Variant = _interiors.get("floor_map")
	if not (map is RID) or not (map as RID).is_valid():
		return p
	var probe := Vector3(p.x, p.y + 0.25, p.z)
	var q := NavigationServer3D.map_get_closest_point(map as RID, probe)
	if q != Vector3.ZERO and absf(q.y - probe.y) < 0.6 and Vector2(q.x - p.x, q.z - p.z).length() < 1.2:
		return Vector3(q.x, p.y, q.z)
	return p


## Aufeinanderfolgende Punkte näher als 3 cm zusammenfassen.
static func _clean_path(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in pts:
		if p.is_finite() and (out.is_empty() or p.distance_to(out[out.size() - 1]) > 0.03):
			out.append(p)
	return out


## Bahn vereinfachen (Douglas-Peucker in 3D): Punkte, die weniger als tol neben der Sehne liegen, fallen weg – die Zacken einzelner
## Stufen werden zur Rampe (die Füße setzen die Schritte, der Körper gleitet nicht stufig), Absätze und Ecken bleiben.
static func _simplify(pts: PackedVector3Array, tol: float) -> PackedVector3Array:
	if pts.size() <= 2:
		return pts
	var keep := PackedByteArray()
	keep.resize(pts.size())
	keep.fill(0)
	keep[0] = 1
	keep[pts.size() - 1] = 1
	var spans: Array[Vector2i] = [Vector2i(0, pts.size() - 1)]
	while not spans.is_empty():
		var span: Vector2i = spans.pop_back()
		var worst := -1
		var worst_d := tol
		for i in range(span.x + 1, span.y):
			var d := pts[i].distance_to(Geometry3D.get_closest_point_to_segment(pts[i], pts[span.x], pts[span.y]))
			if d > worst_d:
				worst_d = d
				worst = i
		if worst >= 0:
			keep[worst] = 1
			spans.append(Vector2i(span.x, worst))
			spans.append(Vector2i(worst, span.y))
	var out := PackedVector3Array()
	for i in pts.size():
		if keep[i] == 1:
			out.append(pts[i])
	return out


## Schnittvolumen des Schachts (Welt, einmal berechnet, siehe stair_spaces): Schacht des Baukastens, Treppenbahn und Weg durch die
## untere Tür im Kiosk-Rahmen, dazu STAIR_CUT_PAD; unten STAIR_CUT_BELOW unter dem Fußboden, oben die Türschwelle.
func _stair_box(e: Entrance) -> Dictionary:
	if not e.stair_box.is_empty():
		return e.stair_box
	var xf := Transform3D(Basis(Vector3.UP, e.yaw), e.origin)
	var inv := xf.affine_inverse()
	var box := e.shaft if e.shaft.has_volume() else AABB(e.stair_local[0], Vector3.ZERO)
	for p: Vector3 in e.stair_local:
		box = box.expand(p)
	var stair := _stair_world(e)
	for p: Vector3 in _bottom_link(e, stair[stair.size() - 1]):
		box = box.expand(inv * p)
	box = box.grow(STAIR_CUT_PAD)
	var top := e.door.y
	var floor_y := minf(e.door.y - e.depth, e.mouth.y)
	var low := floor_y - STAIR_CUT_BELOW
	var mid := box.get_center()
	var at := xf * Vector3(mid.x, 0.0, mid.z)
	e.stair_box = {
		"center": Vector3(at.x, (low + top) / 2.0, at.z),
		"half": Vector3(box.size.x / 2.0, (top - low) / 2.0, box.size.z / 2.0),
		"floor_y": floor_y,
		"top_y": top,
	}
	return e.stair_box


## Wird die Treppe dieses Kiosks gerade als Untergrund-Raum gemeldet?
func _stair_shown(id: String) -> bool:
	for stair: Stair in _transits:
		if stair.shown and stair.entrance.id == id:
			return true
	return false


## Nach den Treppen je Bild: Hat sich die Menge der gemeldeten Treppenräume (oder ihr Fokus) geändert, feuert stairs_changed, die Röhren
## der Platzkiosks werden nachgezogen (_tunnel_ranges), und jeder Kiosk, dessen Treppe auf- bzw. zugeht, blendet Dach und Glas aus
## bzw. ein (UndergroundKit.kiosk_set_open, weich im Baukasten) und öffnet bzw. schließt die Tür unten (_exit_door).
func _sync_stairs() -> void:
	if _transits.is_empty() and _stairs_sig.is_empty():
		return
	var sig := ""
	for space: Dictionary in stair_spaces():
		sig += "%s/%d;" % [String(space["key"]), int(space["focus"])]
	if sig == _stairs_sig:
		return
	_stairs_sig = sig
	stairs_changed.emit()
	_on_underground_changed()   # zuerst: baut beim Platzkiosk das Tunnelende samt grünem EXIT, dessen Tür _kiosk_open öffnet
	for e: Entrance in _entrances.values():
		var open := _stair_shown(e.id)
		if open != e.stair_open:
			e.stair_open = open
			_kiosk_open(e, open)


## Kiosk öffnen bzw. schließen: Dach, Schild und Glas weg, echter Schacht sichtbar (UndergroundKit.kiosk_set_open – ohne die Funktion
## bleibt er, wie er ist; die Sichtblocker-Logik macht ihn ohnehin durchsichtig, wenn er einen Agenten verdeckt), Tür unten auf bzw. zu.
func _kiosk_open(e: Entrance, open: bool) -> void:
	var kit: Script = UndergroundKit
	if e.visual != null and is_instance_valid(e.visual) and _kit_has("kiosk_set_open"):
		kit.call("kiosk_set_open", e.visual, 1.0 if open and e.alive else 0.0)   # ein toter Kiosk geht nie mehr auf
	if _kit_has("set_door_open"):
		var cap := _exit_cap(e)
		if cap != null:
			kit.call("set_door_open", cap, open)


## Die Tür am unteren Ausgang (UndergroundKit.set_door_open): die Portal-Kappe der Kellerhülle bzw. der grüne EXIT am Tunnelende, die
## dem Ausgang am nächsten liegt (Mitte der Kappe, höchstens 2 m von der Türmitte) – ohne Annahmen über Namen und Lage der Etagenknoten.
func _exit_cap(e: Entrance) -> GeometryInstance3D:
	if not e.mouth.is_finite():
		return null
	var root: Node = null
	if e.kind == ENTRANCE_PLAZA:
		var tube: Passage = _passages.get(e.tunnel)
		if tube != null and tube.visual != null and is_instance_valid(tube.visual):
			root = tube.visual
	elif e.entry != null and is_instance_valid(e.entry):
		var interior: Variant = (e.entry as Object).get("interior")
		if interior is Node and is_instance_valid(interior):
			root = interior
	if root == null:
		return null
	var door := e.mouth + Vector3.UP * 1.0
	var best: GeometryInstance3D = null
	var best_d := 2.0
	for node: Node in root.find_children("PortalCap_*", "GeometryInstance3D", true, false):
		var cap := node as GeometryInstance3D
		var mid := cap.global_transform * cap.get_aabb().get_center()
		var d := mid.distance_to(door)
		if d < best_d:
			best_d = d
			best = cap
	return best


## Treppe des Baukastens auf den jetzt bekannten Ausgang planen (UndergroundKit.kiosk_set_stair, Etappe 3b): Kellerkiosk = Tür in der
## Kellerwand, Platzkiosk = Tunnelende, beide im Kiosk-Rahmen – das untere Podest liegt dann direkt davor. Danach Bahn und Schacht neu.
func _replan_stair(e: Entrance) -> void:
	if not e.mouth.is_finite() or e.visual == null or not e.visual.has_meta("kiosk") or not _kit_has("kiosk_set_stair"):
		return
	var exit_local := Transform3D(Basis(Vector3.UP, e.yaw), e.origin).affine_inverse() * e.mouth
	var kit: Script = UndergroundKit
	var plan: Variant = kit.call("kiosk_set_stair", e.visual, e.depth, exit_local)
	if plan is Dictionary:
		_take_stair(e, plan as Dictionary)
	e.stair_box = {}


## Bahn ("stair", lokal) und Schacht ("shaft") aus einer Antwort des Baukastens übernehmen; fehlt die Bahn, bleibt die bisherige.
func _take_stair(e: Entrance, made: Dictionary) -> void:
	var raw_stair: Variant = made.get("stair")
	var stair_pts := PackedVector3Array()
	if raw_stair is PackedVector3Array:
		stair_pts = raw_stair
	elif raw_stair is Array:
		for q: Variant in raw_stair:
			if q is Vector3:
				stair_pts.append(q)
	if stair_pts.size() >= 2:
		e.stair_local = _simplify(stair_pts, STAIR_SIMPLIFY)
	var raw_shaft: Variant = made.get("shaft")
	if raw_shaft is AABB and (raw_shaft as AABB).has_volume():
		e.shaft = raw_shaft


## Kamera: Solange ein Ausgewählter eine Kiosktreppe geht, jedes Bild camera_update (main._update_camera_floor -> stair_pivot_y), und
## ein letztes Mal im Bild danach.
func _step_camera() -> void:
	var on := false
	if camera_update.is_valid():
		for agent: Variant in _selected_all():
			var r := _rider_of(agent)
			if r != null and (r.state == RIDER_WALK or r.state == RIDER_BACK):
				on = true
				break
		if on or _cam_on:
			camera_update.call()
	_cam_on = on


## Alle Treppen sofort freigeben (clear, Abbau der Stadt). Wer auf den Stufen (oder verdeckt) unterwegs ist, kommt vor die Kiosktür:
## proper = über den Kern (leave_to), sonst nur sichtbar hingestellt (der Kern kann schon abgebaut sein). Wartende bleiben, wo sie sind.
func _flush_transits(proper: bool) -> void:
	var pending := _transits.duplicate()
	_transits.clear()
	var core := proper and _interiors != null and is_instance_valid(_interiors)
	for stair: Stair in pending:
		var e := stair.entrance
		var count := maxi(stair.riders.size(), 1)
		for r: Rider in stair.riders:
			var w: Variant = r.walker
			var moving := r.state == RIDER_WALK or r.state == RIDER_BACK or r.state == RIDER_HIDDEN
			r.state = RIDER_DONE
			if not moving or not is_instance_valid(w):
				continue
			if (w as Object).has_method("cancel_script_path"):
				(w as Object).call("cancel_script_path")
			var spot := _street_spot(e, r.slot, count, core)
			if core:
				_interiors.leave_to(w, spot, false)
			if (w as Object).get("displaced") == true or not core:
				_restore_fallback(w, spot)
	for e: Entrance in _entrances.values():
		e.stair_open = false   # clear/Abbau: die Kiosks gehen mit dem Baum weg
	if not _stairs_sig.is_empty():
		_stairs_sig = ""
		stairs_changed.emit()
	_cam_on = false


## Wo die i-te von n Figuren unten erscheint: Raster aus 2 nebeneinander, Reihen dahinter (SPREAD), ab BOTTOM_IN hinter der
## Tür – im Tunnel entlang des Wegs (auch um Knicke), im Keller gerade in den Raum. enter_level rastet auf die Etage ein.
func _bottom_spot(e: Entrance, i: int, n: int) -> Vector3:
	var row := i >> 1
	var lateral := 0.0 if n <= 1 else (SPREAD * 0.5 if (i & 1) == 1 else -SPREAD * 0.5)
	var tunnel: Passage = _passages.get(e.tunnel) if e.kind == ENTRANCE_PLAZA else null
	if tunnel != null:
		var s := maxf(tunnel.length - BOTTOM_IN - float(row) * SPREAD, 0.5)
		var on_path := _point_at(tunnel, s)
		var dir := _dir_at(tunnel, s)
		var beside := on_path + Vector3(-dir.z, 0.0, dir.x) * lateral
		return Vector3(beside.x, e.mouth.y, beside.z)
	var tangent := Vector3(-e.inward.z, 0.0, e.inward.x)
	var in_room := e.mouth + e.inward * (Config.WALL_THICKNESS + BOTTOM_IN + float(row) * SPREAD) + tangent * lateral
	return Vector3(in_room.x, e.mouth.y, in_room.z)


## Wo die i-te von n Figuren vor der Kiosktür erscheint (Raster wie _bottom_spot, ab STREET_OUT vor der Tür), auf den Boden
## gesetzt und – snap – auf die Stadtkarte eingerastet, wenn die nah genug liegt.
func _street_spot(e: Entrance, i: int, n: int, snap: bool) -> Vector3:
	var row := i >> 1
	var lateral := 0.0 if n <= 1 else (SPREAD * 0.5 if (i & 1) == 1 else -SPREAD * 0.5)
	var side := Vector3(-e.forward.z, 0.0, e.forward.x)
	var at := e.door + e.forward * (STREET_OUT + float(row) * SPREAD) + side * lateral
	var y := Terrain.ground_at(at.x, at.z)
	if absf(y - e.door.y) > 0.6:
		y = e.door.y   # Rand einer Platte: lieber die Höhe der Schwelle
	at.y = y
	if snap and _navigation != null and is_instance_valid(_navigation) and _navigation.has_method("closest_point"):
		var q: Vector3 = _navigation.closest_point(at + Vector3.UP * 0.3)
		if q != Vector3.ZERO and _flat(q, at) < 1.2 and absf(q.y - at.y) < 1.0:
			at = Vector3(q.x, y, q.z)
	return at


## Notfall wie building_interiors._restore_walker (ohne Kartenwechsel): sichtbar, mit Kollision, stehend an spot.
static func _restore_fallback(w: Variant, spot: Vector3) -> void:
	var walker := w as Node3D
	if walker == null:
		return
	if walker.is_inside_tree():
		walker.global_position = spot + Vector3.UP * 0.05
	else:
		walker.position = spot + Vector3.UP * 0.05
	walker.set("velocity", Vector3.ZERO)
	walker.set("displaced", false)
	walker.visible = true
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	var down: bool = walker.get("is_down") == true
	var collision := walker.get_node_or_null("Collision")
	if collision != null:
		collision.set_deferred("disabled", down)
	var nav: Variant = walker.get("nav_agent")
	if nav is NavigationAgent3D:
		(nav as NavigationAgent3D).avoidance_enabled = not down
	if walker.is_inside_tree() and walker.has_method("move_to"):
		walker.call("move_to", spot)


func _door_sound(at: Vector3) -> void:
	var player: Variant = sfx
	if (player == null or not is_instance_valid(player)) and _interiors != null:
		player = _interiors.get("sfx")
	if player is Object and is_instance_valid(player) and (player as Object).has_method("play_at"):
		(player as Object).call("play_at", Config.SFX_DOOR, at)


## subject (Multiplayer Stufe 3, 2026-11-18): Spieler bzw. Gruppe des Befehls (notoriety_banner.post_for; leere Gruppe = lokal);
## null = lokal wie bisher.
func _post(text: String, color: Color, subject = null) -> void:
	_discover_controls()
	if banner != null and is_instance_valid(banner) and (banner as Object).has_method("post"):
		if subject != null and (banner as Object).has_method("post_for"):
			banner.post_for(subject, text, color)
		else:
			banner.post(text, color)
	elif elevator_control != null and is_instance_valid(elevator_control) and (elevator_control as Object).has_method("post"):
		elevator_control.post(text, color)

