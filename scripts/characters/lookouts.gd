extends Node
## lookouts.gd – Posten an Fenstern und auf Dächern. Die Stadt wird nach oben hin gefährlich: Wer unten über
## die Straße läuft, wird von schräg oben beschossen – und wer selbst die Höhe sucht, findet den guten Platz
## oft schon besetzt. Jeder Posten hängt an einem Gebäude aus building_interiors.entries, steht auf einem
## SIMS an der Fassade oder hinter einer STELLUNG auf dem Dach, und schießt mit dem ganz normalen
## Kampfsystem (npc_combat.gd führt jeden Bewaffneten als Fighter).
##
## WARUM DIESE POSTEN NIE LAUFEN: Eine Etage entsteht erst, wenn ein Agent sie betritt (building_interiors.gd
## baut sie faul), und die allermeisten Häuser betritt niemand je. Ein Posten darf deshalb nicht davon abhängen,
## dass es über ihm oder unter ihm einen begehbaren Fußboden gibt. Er steht STILL an einem festen Punkt:
## keine Navigation, kein Wegpunkt, kein Ziel – nur drehen und schießen, genau wie die Hostessen auf ihrem
## Stammplatz (pedestrian.gd: home/home_facing, hold_still). Er braucht damit nur drei Dinge: eine Position,
## eine Blickrichtung und etwas, worauf er steht. Das Letzte bauen wir selbst: Sims bzw. Dachstand sind
## zugleich Boden (eine Kollisionsform am Gebäudekörper), Erklärung („da steht jemand, weil da etwas ist“)
## und Warnung an den Spieler (Leuchtkante, die man auch bei Zoom 45 noch sieht).
##
## LEISTUNG: Ein wacher Passant kostet rund 0,13 ms (Physik, Ausweichen, Gelenke). 30 Posten dauerhaft wach
## wären also ein Dauerverlust von ~4 ms. Die Posten ruhen deshalb wie die Wachen der Zentralen
## (faction_squads._set_asleep): Weit weg von Kamera und Agenten wird die Figur ENTFERNT und nur der Posten
## bleibt stehen; kommt jemand näher, steht wieder einer da. Der activity_manager kann das nicht übernehmen,
## denn er lässt „controlled“- und „hold_still“-Figuren grundsätzlich nie einschlafen (_may_sleep).
## Simse und Stellungen dagegen werden EINMAL gebaut und bleiben: Sie sind Architektur, sie müssen schon von
## weitem da sein, und mit Sichtweiten (level_of_detail) kosten sie nur in Kameranähe etwas.
##
## ZENTRALEN (Plan H2/H4): Steht auf dem Dach einer Zentrale ein Radar (Meta radar_anchor), rücken die Dachposten von
## ihm weg wie vom Aufzugshaus (_clear_of_radar), und ihre Stellung wird als freizuhaltende Dachfläche gemeldet
## (interiors.reserve_roof) – die Dachnavigation geht darum herum. Wahrzeichen nennen ihre Posten selbst (ROOF SPEC
## "posts"). Ist der Nachschub der Zentrale gekappt (faction_squads.supplies), rückt für einen GEFALLENEN Posten niemand
## mehr nach; ein nur ruhender Posten kommt weiter zurück.
##
## DETERMINISMUS: Alles Zufällige kommt aus einem eigenen RandomNumberGenerator, dessen Seed aus der
## Gebäudeposition stammt (SEED_OFFSET). ctx.rng wird nie angefasst – dieselbe Stadt bekommt bei jedem Start
## dieselben Posten an denselben Häusern.
##
## BRÜCKENPOSTEN (Nutzer 2026-10-21, „zum Schluss“: „achte zum schluss drauf dass wachen, polizei oft auf brücken stehen um die
## lage zu überblicken“): Auf gut der Hälfte der Brücken zwischen den Häusern (passages.gd; Free Roam 61) stehen ein bis zwei
## Posten auf dem Deck – neben der Mitte (dort steht der Schottrahmen), an der Brüstung, Blick quer hinaus über die Straße bzw.
## die Gasse darunter; der erste an der Brüstung mit dem freiesten Blick (bei Gleichstand die zur Kamera, +X/+Z), ein zweiter
## gegenüber. Wer nur auf eine Hofwand oder ein Anbaudach schaute, steht dort nicht (_make_bridge_post). Dasselbe Postenmodell wie an Sims und
## Dach (still, keine Navigation, ruhen = entfernt, wenn niemand in der Nähe ist), nur OHNE eigenen Stand: Das Deck trägt schon
## (dauerhafte Kollision der Brückenhälfte, LAYER_BUILDINGS) – ein Brückenplatz kostet keinen Knoten und kein Mesh. Wer dort steht:
##   - eine Zentrale an einem der beiden Häuser oder in BRIDGE_HQ_REACH: deren Fraktion (Wachen der Zentrale),
##   - sonst die Fraktion, die das Viertel prägt (wie die Fassadenposten: Regierungsviertel Polizei, Industrie Miliz, Slums und
##     Rotlicht Unguided, Tempel Zeloten, Finanz das fremde Syndikat),
##   - in neutralen Vierteln meist die Polizei (BRIDGE_NEUTRAL_GANG_SHARE Unguided).
## Die Rolle wird erst beim BESETZEN bestimmt (die Zentralen stehen erst Sekunden nach dem Stadtbau fest), Lage und Würfel beim Bau
## (BRIDGE_SALT aus der Brückenmitte samt Höhe – zwei Brücken übereinander würfeln getrennt). Die Kampfregeln sind die der übrigen
## Posten (npc_combat: Polizei schießt nur auf NPC-Schützen und Gesuchte, Polizei + Miliz als Bund, Merkmal garrison).
## STREIFE AUF DER BRÜCKE (police_patrol.gd): Brücken OHNE Wachposten tragen einen leeren STREIFENPLATZ. Ein Fußstreifen-Beamter geht ab
## und zu zur Haustür am näheren Brückenende, verschwindet hinein und steht PATROL_CLIMB_TIME später oben auf dem Deck. Den Weg durch
## die Etagen läuft er nicht (die Brückenhälften liegen auf interiors.floor_map, die Etagen entstehen erst beim Betreten, NPC fahren
## keinen Aufzug) – oben steht ein stiller Posten wie hier üblich. Der Platz bleibt besetzt, bis der Posten fällt, ihn verlässt oder
## ruht (weit weg: dann ist er ungesehen wieder hinuntergegangen, der Platz ist wieder frei).
## EINSTURZ / SPRENGUNG: passages._destroy_bridge tötet, wer auf dem Deck steht (Formabfrage auf LAYER_AGENTS), und lässt ihn als
## Ragdoll in die Tiefe stürzen (gore.fall_to_death); bridge_destroyed setzt die Plätze dieser Brücke still (_retire, nie wieder).
## LEISTUNG: höchstens BRIDGE_MAX_MANNED Brückenwachen besetzt (zusätzlich zu MAX_MANNED), Streifenplätze höchstens
## PATROL_MAX_OCCUPIED; der Takt rechnet je Platz nur einen Abstand, der Physik-Takt (_hold) läuft nur über die besetzten (_live).
## Ist eine Decke voll, geht ein Besetzter außerhalb des Kamera-Radius (nur bei den Agenten, nicht im Bild) für einen im Bild
## (_update_activity) – sonst blieb der Platz vor der Kamera leer, solange vier Brückenwachen bei den Agenten standen.

const Config = preload("res://scripts/config.gd")
const Districts = preload("res://scripts/data/districts.gd")
const MeshFactory = preload("res://scripts/util/mesh_factory.gd")
const LevelOfDetail = preload("res://scripts/world/level_of_detail.gd")
## Nur wegen der Maße der Dachplatte und der Brüstung (PLATE_*, DECK_HEIGHT, PARAPET_THICKNESS): Optik,
## Kollision und dieser Posten sollen dieselbe Zahl benutzen, statt sie dreimal zu raten.
const Rooftop = preload("res://scripts/world/rooftop.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
## PAUSE AM PLATZ (Nutzer 2026-10-13: „Jeder macht mal zyklisch 'ne Pause. Außer meine Agents.“): Ein Posten kann nicht weg – vom
## Sims führt kein Weg, und wer ihn verlässt, hat ihn verlassen (_left_post). Er raucht an Ort und Stelle; Takt, Staffel und
## Haltung macht break_roles.gd (register_in_place). Jeder Posten ist seine eigene Gruppe: Ein einzelner Posten darf ruhig
## unaufmerksam sein – das ist das Fenster für den Spieler. Ein Ziel (npc_combat) beendet die Zigarette sofort.
const BreakRoles = preload("res://scripts/characters/break_roles.gd")
## Multiplayer Stufe 0 (2026-11-17): Agenten ALLER Trupps und ein Kamera-Anker je Zusatzsicht (_update_activity)
const Squads = preload("res://scripts/net/squads.gd")
const Views = preload("res://scripts/net/views.gd")
## E4a (2026-11-23), Vertrag e4 5.4 (K9-Befund 2): Modus-Spalte "lookouts" (CAMPAIGN/FREE ROAM true, ELIMINATION false) – ohne sie keine
## Posten (keine ungleichen Posten, keine Zeugen-Lotterie je Viertel). main lädt modes.gd ohnehin.
const Modes = preload("res://scripts/data/modes.gd")

## Eigener Seed-Offset; _choose_posts benutzt zusätzlich +1, _scan_headquarters +2.
## Belegt sind damit: 7001, 7103, 7211, 7331, 7717, 7823, 7919, 4242, 8081 (+1), 8117 (+1, +2).
const SEED_OFFSET := 8117

## Wie viele Posten die ganze Stadt bekommt. Bei 1008 begehbaren Gebäuden ist das jedes 30. Haus – selten
## genug, dass ein Sims etwas bedeutet, häufig genug, dass man ihnen auf dem Weg durch die Stadt begegnet.
## Mehr als einen Posten je Häuserblock gibt es nicht, sonst ballen sich alle im Finanzviertel, wo die
## höchsten Häuser stehen (siehe used_blocks in _choose_posts).
const MAX_POSTS := Config.LOOKOUT_MAX_POSTS
## So viele Wachen bekommt jede Fraktionszentrale – dort IMMER, unabhängig von der Quote und vom Block.
const POSTS_PER_HQ := 2
## Die Zentralen suchen sich ihr Gebäude erst NACH dem Stadtbau (faction_squads braucht die fertige Navigation
## und versucht es notfalls mehrmals). Beim setup() trägt deshalb noch kein einziger Eintrag eine Fraktion.
## Wir sehen die ersten Sekunden regelmäßig nach und stellen die Wachen nach, sobald eine Zentrale feststeht –
## danach hört die Suche auf, ein Dauerlauf über 1008 Gebäude wäre Verschwendung.
const HQ_SCAN_INTERVAL := 2.0
const HQ_SCAN_TIMEOUT := 90.0

## Fassadenseiten, die zur Kamera zeigen (die Kamera steht bei +X/+Z). Ein Posten auf der Rückseite wäre vom
## Gebäude verdeckt – man würde nur die Schüsse sehen, und das ist genau die Sorte Tod, die nur ärgert.
const CAMERA_SIDES := [Vector3.RIGHT, Vector3.BACK]

## Mindestmaße: ein Fensterposten braucht ein Haus mit mindestens drei Geschossen (er steht im zweiten
## Obergeschoss oder höher), ein Dachposten ein hohes Haus mit einer Dachfläche, auf der ein Stand Platz hat.
const MIN_HEIGHT_WINDOW := 9.0
const MIN_HEIGHT_ROOF := 12.0
const MIN_ROOF_FOOTPRINT := 6.0
## Die Zentralen sind breite, aber NIEDRIGE Bauten (gemessen: 5 bis 8 m hoch, 11 bis 16 m breit) – für einen
## Sims zu niedrig, für ein Wachdach gerade richtig. Dort gilt deshalb nur diese Mindesthöhe, und beide
## Wachen gehen aufs Dach: eine je Straßenseite.
const MIN_HEIGHT_HQ_ROOF := 4.0
## So tief muss es unter einer Dachkante wenigstens hinuntergehen, damit dort ein Posten steht (sonst liegt
## das Nachbardach im Weg, siehe _place_roof).
const MIN_ROOF_DROP := 4.0
## So viel Anteil der freien Posten geht aufs Dach (der Rest an die Fassade).
const ROOF_SHARE := Config.LOOKOUT_ROOF_SHARE
## In Vierteln ohne eigene Hausmacht (Zentrum, Wohnviertel, Arenaviertel) stellt der Wachschutz die Polizei –
## so viel Anteil gehört aber den Unguided: eine Gang, die ihre eigene Straße im Blick behält.
const NEUTRAL_GANG_SHARE := 0.35

## Sims: schmale Platte mit Geländer an der Fassade.
const SILL_WIDTH := 2.6
const SILL_DEPTH := 1.1
const SILL_THICKNESS := 0.14
const RAIL_HEIGHT := 0.95
## Dachstand: eine niedrige Stellung aus Sandsäcken und Kisten, KEINE Brüstung. Die Brüstung baut rooftop.gd
## (Baustelle Dachzugang) an genau dieser Kante – aber erst, wenn jemand das Dach betritt, und mit eigener
## Leuchtkante. Eine zweite Mauer einen Meter dahinter wäre doppelte Architektur und zwei parallele
## Leuchtstriche. Die Stellung steht dagegen AUF dem Deck und passt vor jede Brüstung.
const BARRICADE_WIDTH := 2.8
const BARRICADE_HEIGHT := 0.62
const BARRICADE_DEPTH := 0.45
const BARRICADE_GAP := 0.45       # so weit vor den Füßen steht sie (Rooftop.PARAPET_THICKNESS bleibt frei)
const ROOF_INSET := 1.15          # so weit hinter der Dachkante stehen die Füße
## Unsichtbare Trittfläche (Breite, Dicke, Tiefe): Die Dachplatte ist normalerweise reine Optik. Kollision
## bekommt sie erst, wenn building_interiors das Dach öffnet (Rooftop) – ohne eigene Form fiele der Posten
## bis dahin durch das Dach ins Haus. Zwei Formen übereinander schaden nicht.
const ROOF_PAD := Vector3(2.6, 0.3, 2.0)
## Abstand, den der Posten zum Aufzugshaus auf dem Dach hält (rooftop.gd setzt es über den Schacht, sobald
## das Dach geöffnet wird – wer darin stünde, steckte in der Wand).
const LIFT_HOUSE_CLEARANCE := 2.0
## Abstand der Dachposten einer Zentrale zum Radar entlang der Kante (Radar 1,0 + Stellung 1,4 + Luft) – und wie
## weit das Radar höchstens von der Postenkante weg stehen darf, damit es überhaupt zählt.
const RADAR_CLEARANCE := 3.0
const RADAR_EDGE_REACH := 3.4
## Leuchtkante auf Geländer bzw. Stellung: die einzige Beleuchtung des Postens. KEIN Light3D – der
## light_culler sammelt seine Lichter beim Stadtbau ein, später angelegte Lichter blieben dauerhaft an
## (~10 µs Render-CPU je sichtbarem Licht). Das Leuchtmaterial reicht: Der Glow macht daraus bei Zoom 45
## einen deutlichen Strich an der Fassade.
const GLOW_ENERGY := 3.2
## Bei Zoom 45 rendert das Bild 0,1 m je Pixel (halbe Auflösung, PIXEL_SCALE). 0,07 m waren damit weniger als
## ein Pixel – zu sehen war nur noch der Glow-Schimmer, und den verwechselt man mit jeder Leuchtreklame.
## 0,12 m ergibt einen echten Strich, der auch im Standbild an der Fassade sitzt.
const GLOW_SIZE := 0.12
## Material von Simsplatte und Stellung. NICHT materials.roof/metal: Beide sind nachts fast schwarz, und auf
## den ersten Bildern klebte die Figur damit sichtbar an der Wand – man sah einen Leuchtstrich und eine
## Silhouette, aber nichts, worauf jemand steht. Derselbe helle Beton wie Dachbrüstung und Aufzugshaus
## (Rooftop.PARAPET_COLOR): Ein Sims ist Architektur des Hauses und soll auch so aussehen.
const STAND_COLOR := Rooftop.PARAPET_COLOR
## Das Geländer davor bleibt dunkler als die Platte – sonst verschluckt es die Figur dahinter.
const RAIL_COLOR := Color(0.3, 0.32, 0.38)
## Kennlicht an der Figur selbst (Schulter). Gemessen bei Zoom 45: Die Leuchtkante am Sims ist ein klarer
## Strich, die Figur dahinter nur ein dunkler Fleck – erst der Punkt in Fraktionsfarbe sagt, dass dort jemand
## STEHT. Kleines Leuchtstück, deshalb Energie im Bereich dünner Neonleisten (2–4).
const BEACON_SIZE := 0.075
const BEACON_ENERGY := 3.0
## PULSSCHLAG des Kennlichts. Gemessen an den Bildern: Ein gleichmäßig leuchtender Punkt geht in einer Stadt
## unter, die überall aus Leuchtreklame besteht – auf den Postenbildern bei Zoom 25 und 45 war der Posten
## selbst dann kaum zu finden, wenn man wusste, wo er steht. Das Auge sieht keine Helligkeit, es sieht
## ÄNDERUNG: Ein langsam pulsendes Licht fällt zwischen lauter konstanten Neonflächen sofort auf, und genau
## deshalb blinken auch die Warnlichter auf den Antennenmasten. Der Takt ist bewusst langsam (kein Stroboskop)
## und die Energie fällt nie ganz auf null – der Posten soll auffallen, nicht flackern.
const BEACON_PULSE_HZ := 0.8      # Schläge je Sekunde
const BEACON_PULSE_LOW := 0.35    # Anteil der Energie im dunkelsten Augenblick

## Wach-Radien wie im activity_manager (gleiche Formel, damit ein Posten genau dann steht, wenn die Passanten
## um ihn herum auch wach sind) plus dieselbe Hysterese gegen Flackern an der Grenze.
const WAKE_TICK := 0.35
const SLEEP_HYSTERESIS := Config.ACTIVE_HYSTERESIS
## Obergrenze für gleichzeitig besetzte Posten. Gemessen: Ein besetzter Posten kostet 0,20 ms (wie jeder wache
## Passant, plus Kennlicht) – im Regierungsviertel lagen 9 Plätze zugleich im Wach-Radius und zogen 3,4 FPS.
## Mit dieser Decke kostet das Modul nie mehr als gut eine Millisekunde, und besetzt werden die nächsten.
const MAX_MANNED := Config.LOOKOUT_MAX_MANNED
## Gefallener Posten: So lange bleibt der Platz leer. Besetzt wird er erst wieder, wenn niemand hinsieht
## (der Posten also ohnehin gerade ruht) – niemand soll sehen, wie ein Toter durch einen Neuen ersetzt wird.
const RESPAWN_TIME := Config.LOOKOUT_RESPAWN

const LOOKOUT_HEALTH := Config.LOOKOUT_HEALTH
const FALL_GRAVITY := 16.0        # etwas schneller als die Schwerkraft: ein Sturz aus 20 m soll kurz sein
const FALL_MAX_SPEED := 26.0
const FALL_DRIFT := 2.0           # waagerecht nach draußen, damit er über Geländer/Brüstung kippt
const FALL_DRIFT_TIME := 1.0
const DRIFT_LIMIT := 0.3          # so weit darf ein Posten von seinem Platz abkommen, bevor wir ihn zurückholen
## Und so weit darf er ÜBERHAUPT abkommen, bevor er als Posten aufgibt (siehe _left_post). Gemessen: der
## Stoß einer Explosion schiebt ihn walker.KNOCKBACK_DISTANCE = 1,2 m zur Seite, die Trittfläche trägt ihn
## dort noch – das soll der Rückholer weiter einsammeln. Vom Dach gefallen oder vom Graviton-Strahl quer
## durch die Stadt gesetzt ist er dagegen weg, und dann hat ihn niemand zurückzuzerren.
const LEAVE_DROP := 1.0           # Höhenunterschied zum Stand
const LEAVE_REACH := 3.0          # waagerechter Abstand zum Stand

## BRÜCKENPOSTEN (siehe Kopf). Eigener Würfel: 8147 war frei (gesucht 2026-10-21; belegt u. a. 8117 hier, 8231, 8353, 9931, 9953).
const BRIDGE_SALT := 8147
const BRIDGE_POST_SHARE := 0.5     # so viele Brücken bekommen Wachposten (je Brücke gewürfelt) ...
const BRIDGE_PAIR_SHARE := 0.35    # ... davon so viele einen zweiten an der anderen Brüstung
## Kürzer (Fassade bis Fassade, waagerecht): kein Platz neben Schott und Türen. Die kurzen Gassenstege (3,0–3,3 m, gut ein Drittel
## aller Brücken) tragen einen Posten 0,6 m neben dem Schott; ein zweiter erst ab BRIDGE_PAIR_MIN_SPAN (zu zweit stünden sie im Weg).
const BRIDGE_MIN_SPAN := 2.8
const BRIDGE_PAIR_MIN_SPAN := 6.0
const BRIDGE_MIN_WIDTH := 2.0      # schmaler: der Posten stünde im Weg (Agenten gehen die Mitte entlang)
const BRIDGE_MIN_DROP := 4.0       # so hoch muss das Deck über dem Boden daneben liegen – sonst überblickt er nichts
## Füße so weit innen von der lichten Kante: Kapsel 0,35 m + Luft. Bei 2,4 m Breite steht er 0,78 m neben der Mittellinie, ein Agent
## auf der Mittellinie kommt mit seiner eigenen Kapsel (0,35 m) gerade vorbei.
const BRIDGE_SIDE_INSET := 0.42
const BRIDGE_MID_GAP := 0.9        # so weit (m) neben der Brückenmitte (Schottrahmen) mindestens ...
const BRIDGE_MID_MAX := 3.0        # ... höchstens (lange Brücken: 18 % der Spannweite) ...
const BRIDGE_DOOR_GAP := 0.9       # ... und mindestens so weit vor der Brückentür
## FREIE SICHT (_open_view, waagerecht in Augenhöhe bis zur ersten Hauswand): Er soll die Lage überblicken – über eine Gasse oder
## Straße, nicht auf die Hofwand drei Meter vor ihm. Unter BRIDGE_MIN_VIEW kein Posten an dieser Brüstung; die Kameraseite bekommt
## BRIDGE_VIEW_BONUS Vorsprung; Streifenplätze (Polizei, die die Lage überblickt) erst ab PATROL_MIN_VIEW.
const BRIDGE_MIN_VIEW := 6.0
const BRIDGE_VIEW_FAR := 30.0
const BRIDGE_VIEW_BONUS := 4.0
const PATROL_MIN_VIEW := 12.0
const BRIDGE_HQ_REACH := 60.0      # eine Zentrale so nah (waagerecht) stellt die Brückenwache
const BRIDGE_NEUTRAL_GANG_SHARE := 0.25
## Brückenwachen gleichzeitig besetzt (zusätzlich zu MAX_MANNED; je Posten gemessen 0,2 ms, also höchstens ~1,2 ms). 4 war zu knapp:
## Im Prüflauf standen um Agenten und Kamera fünf Plätze auf drei Brücken (zwei Paare), der fünfte blieb vor der Kamera leer.
const BRIDGE_MAX_MANNED := 6
## STREIFENPLÄTZE (police_patrol.gd): höchstens so viele zugleich belegt (oben oder auf dem Weg), so lange dauert der Weg nach oben,
## und so lange taugt ein Platz ohne erreichbare Haustür nicht (nicht bei jeder Anfrage neu rechnen).
const PATROL_MAX_OCCUPIED := 3
const PATROL_CLIMB_TIME := 8.0
const PATROL_RETRY := 30.0

## Rolle -> Fraktion gibt es in Config.FACTION_OF_ROLE; hier die Umkehrung für die Zentralen. Die Church
## stellt einen Zeloten hin und keinen Hohepriester: Der Zelot trägt die Elektronenkeule nur im Nahkampf,
## das Gewehr in seinen Händen ist eine bewusste Ausnahme – ein Priester mit Zielfernrohr wäre eine andere
## Geschichte.
const ROLE_OF_FACTION := {
	"police": Config.ROLE_POLICE, "unguided": Config.ROLE_PUNK, "militia": Config.ROLE_SOLDIER,
	"church": Config.ROLE_ZEALOT, "syndicate": Config.ROLE_RIVAL_AGENT,
}
## Wer überhaupt Posten stellt. Ärzte, Zivilisten und Hostessen stehen nie oben.
const POST_ROLES := [Config.ROLE_POLICE, Config.ROLE_PUNK, Config.ROLE_SOLDIER, Config.ROLE_ZEALOT,
	Config.ROLE_RIVAL_AGENT]
## Warnfarbe der Leuchtkante je Fraktion – man soll von weitem ahnen, wer da oben steht.
const GLOW_OF_ROLE := {
	Config.ROLE_POLICE: Districts.BLUE, Config.ROLE_PUNK: Districts.MAGENTA,
	Config.ROLE_SOLDIER: Districts.AMBER, Config.ROLE_ZEALOT: Districts.GOLD,
	Config.ROLE_RIVAL_AGENT: Districts.GREEN,
}
## Bewaffnung. Von oben zählt Reichweite: Das Gewehr (70 m) deckt eine ganze Straße ab, die Minigun (26 m)
## den Platz vor dem Haus, der Pulslaser (35 m) zieht einen roten Strahl über die Straße – den sieht man.
## Nach ROLLE getrennt, sonst stand ein Zelot der Church mit einer Minigun am Fenster. Die Church führt nur
## Energiewaffen, die Unguided nichts Präzises, und das Scharfschützengewehr bleibt denen vorbehalten, die
## dafür ausgebildet sind: Polizei, Miliz und das fremde Syndikat.
const ROOF_WEAPONS := {
	Config.ROLE_POLICE: ["uzi", "uzi"],   # nur Uzi (Nutzer 2026-10-21: „Standardwaffen der Polizei nur noch Uzi, sie sind schon stark genug“) – gleiche Länge, gleiche Würfelfolge
	Config.ROLE_SOLDIER: ["long_range_rifle", "long_range_rifle", "minigun"],
	Config.ROLE_RIVAL_AGENT: ["long_range_rifle", "pulse_laser"],
	Config.ROLE_PUNK: ["minigun", "uzi"],
	Config.ROLE_ZEALOT: ["pulse_laser"],
}
const WINDOW_WEAPONS := {
	Config.ROLE_POLICE: ["uzi", "uzi"],   # nur Uzi (Nutzer 2026-10-21: „Standardwaffen der Polizei nur noch Uzi, sie sind schon stark genug“) – gleiche Länge, gleiche Würfelfolge
	Config.ROLE_SOLDIER: ["minigun", "pulse_laser"],
	Config.ROLE_RIVAL_AGENT: ["pulse_laser", "minigun"],
	Config.ROLE_PUNK: ["uzi", "minigun"],
	Config.ROLE_ZEALOT: ["pulse_laser", "electron_mace"],
}
const FALLBACK_WEAPONS := ["minigun", "uzi"]


## Ein Posten: ein fester Platz an einem Gebäude. Die Figur darauf kommt und geht (ruhen, fallen, nachrücken),
## der Platz selbst bleibt bis zum Einsturz des Hauses.
class Post:
	var entry                     # BuildingInteriors.Entry – untypisiert (die Klasse liegt in einem fremden Skript)
	var body: Node3D              # Körper, an dem der Stand hängt (Hauptbau oder der zurückgesetzte Aufbau "_Tier")
	var roof := false             # true = Dachposten, false = Fensterposten
	var stand := Vector3.ZERO     # Weltposition der Füße
	var outward := Vector3.ZERO   # Blickrichtung nach draußen, zugleich Fallrichtung
	var yaw := 0.0                # Blickwinkel am Posten (rotation.y)
	var watch := Vector3.ZERO     # Punkt auf der Straße, den er beobachtet
	var role := ""
	var weapon := ""
	var ground := 0.0             # Höhe, auf der eine Leiche unten aufschlägt
	var person = null             # Pedestrian, solange besetzt
	var respawn := 0.0            # Uhrzeit (_clock), ab der wieder jemand hier stehen darf
	var retired := false          # Gebäude eingestürzt: hier steht nie wieder jemand
	var parts: Node3D             # Sims bzw. Stellung (Kind des Gebäudekörpers)
	var shape: CollisionShape3D   # Trittfläche (direktes Kind des Gebäudekörpers, sonst zählt sie nicht)
	var lamp: MeshInstance3D      # Kennlicht an der Schulter (pulst, siehe _hold)
	var lamp_material: StandardMaterial3D   # EIGENE Kopie – ein gecachtes Material darf nicht pulsen
	var hq_key := ""             # Posten einer Zentrale: deren Fraktion (Nachschub-Sperre, siehe _may_return)
	var fallen := false           # der letzte Posten ist gefallen oder weg (nicht bloß ruhend)
	## Brückenposten (siehe BRÜCKENPOSTEN im Kopf): body = Brückenhälfte unter den Füßen, entry = Haus am Ende a
	var bridge := ""              # id der Brücke (passages.gd), leer = Sims/Dach
	var ends: Array = []          # beide Häuser (Entry): Zentrale daneben, Haustür für die Streife
	var patrol := false           # Streifenplatz: besetzt erst, nachdem ein Beamter hinaufgegangen ist (police_patrol.gd)
	var vacant := true            # Streifenplatz: niemand oben
	var claimed := false          # Streifenplatz: ein Beamter ist auf dem Weg zur Tür
	var role_roll := 0.0          # Würfel für die Rolle im neutralen Viertel (Brücke: Rolle erst beim Besetzen)
	var weapon_roll := 0          # Würfel für die Waffe (Brücke: Waffe erst beim Besetzen, sie hängt an der Rolle)
	var view := 0.0               # Brücke: freie Sicht hinaus (m, _open_view) – Streifenplätze nur mit Überblick (PATROL_MIN_VIEW)


## Eine stürzende Leiche. Sie fällt außerhalb der Walker-Physik: Wer liegt (is_down), bekommt dort keine
## Schwerkraft mehr (walker._physics_process steigt sofort aus), bliebe also in 15 m Höhe in der Luft hängen.
class Fall:
	var person
	var speed := 0.0
	var drift := Vector3.ZERO
	var drift_time := 0.0
	var ground := 0.0


var posts: Array[Post] = []

var _crowd                    # crowd_spawner.gd: spawn_unit / remove_person
var _interiors                # building_interiors.gd: entries
var _squad                    # squad.gd: agents (Wach-Radius)
var _camera_rig: Node3D       # position + distance (Wach-Radius wie im activity_manager)
## Multiplayer Stufe 0 (2026-11-17): Kamera-Anker der Zusatzsichten (x, z, Radius), je Takt in place neu gefüllt – nur mit Zusatzsicht
var _extra_cams: Array[Vector3] = []
var _materials                # material_library.gd: roof / metal / emissive
var _npc_combat               # npc_combat.gd (optional): is_attacking – wer kämpft, wird nicht abgeräumt
## faction_squads.gd (optional, sonst beim Elternknoten main.gd gesucht): Nachschub-Sperre der Zentralen (supplies)
var faction_squads = null
var _falls: Array[Fall] = []
var _clock := 0.0
var _tick := 0.0
var _hq_scan := 0.0
var _hq_found := {}           # Fraktion -> true: Zentrale gefunden und bewacht
var _hq_spots := {}           # Fraktion -> Mitte ihrer Zentrale (Welt): wer die Brückenwache in der Nähe stellt
var _passages = null          # passages.gd (main.passages bzw. Gruppe "passages"), null ohne Brücken
var _live: Array[Post] = []   # besetzte Posten – nur über die läuft _hold im Physik-Takt (neu gezählt in _update_activity)
var _built := false


func _init() -> void:
	name = "Lookouts"


## Posten auswählen, Simse und Stellungen bauen. Die Plätze der Fraktionszentralen bleiben dabei frei: Deren
## Gebäude steht erst ein paar Sekunden später fest (siehe HQ_SCAN_INTERVAL), sie werden nachgetragen.
## Alle Abhängigkeiten werden defensiv benutzt; fehlt eine, entstehen keine Posten.
func setup(crowd, interiors, squad, camera_rig: Node3D, materials, npc_combat = null) -> void:
	_crowd = crowd
	_interiors = interiors
	_squad = squad
	_camera_rig = camera_rig
	_materials = materials
	_npc_combat = npc_combat
	if _crowd == null or _interiors == null or _materials == null or not _crowd.has_method("spawn_unit"):
		return
	# E4a (2026-11-23), 5.4: Modus ohne Posten (Spalte lookouts false) – sofort zurück wie ohne Abhängigkeit (_built bleibt false)
	if not _posts_in_mode():
		return
	_choose_posts()
	for post in posts:
		_build_platform(post)
	# Brücken NACH den Simsen und Dächern: Ihre Plätze bauen nichts (das Deck trägt), und die Reihenfolge der Würfel oben bleibt gleich.
	_choose_bridge_posts()
	_built = true
	_update_activity()


# ==============================================================================
#  ABFRAGEN
# ==============================================================================

## E4a (2026-11-23), 5.4: Posten in diesem Modus? Spalte lookouts des laufenden Spiels (Modes.current); fehlt die Spalte → true (wie bisher)
func _posts_in_mode() -> bool:
	var tree: SceneTree = get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	var on: Variant = Modes.row(Modes.current(tree)).get("lookouts", true)
	return not (on is bool) or bool(on)


## Kurze Zahlen für die Messung und für den HUD: wie viele Posten es gibt, wie viele gerade besetzt sind,
## wie viele davon schießen und wie viele Plätze auf Nachschub warten.
func stats() -> Dictionary:
	var manned := 0
	var fighting := 0
	var waiting := 0
	var bridge_posts := 0     # Wachplätze auf Brücken (ohne Streifenplätze)
	var bridge_manned := 0    # davon besetzt (dazu die besetzten Streifenplätze)
	var bridges := {}         # Brücken mit Wachplatz
	var patrol_slots := 0
	var patrol_taken := 0     # Streifenplätze belegt (oben oder Beamter unterwegs)
	for post in posts:
		var live: bool = post.person != null and is_instance_valid(post.person)
		if live:
			manned += 1
			if _npc_combat != null and _npc_combat.has_method("is_attacking") and _npc_combat.is_attacking(post.person):
				fighting += 1
		elif not post.retired and post.respawn > _clock:
			waiting += 1
		if post.bridge == "" or post.retired:
			continue
		if post.patrol:
			patrol_slots += 1
			if not post.vacant or post.claimed:
				patrol_taken += 1
		else:
			bridge_posts += 1
			bridges[post.bridge] = true
		if live:
			bridge_manned += 1
	return {"posts": posts.size(), "manned": manned, "fighting": fighting, "waiting": waiting,
		"falling": _falls.size(), "bridge_posts": bridge_posts, "bridges_guarded": bridges.size(),
		"bridge_manned": bridge_manned, "patrol_slots": patrol_slots, "patrol_taken": patrol_taken}


## Steht diese Figur auf einem Posten? (bystanders/HUD können damit erklären, warum sie sich nie bewegt.)
func is_lookout(person) -> bool:
	return person != null and person.has_meta("lookout")


## Alle Posten an diesem Gebäudekörper (auch am zurückgesetzten Aufbau). Gedacht für alles, was nachträglich
## auf demselben Dach baut – begehbare Dächer, Brüstungen, Dachzugänge: Hier steht schon ein Stand, und der
## Posten darauf soll weder in einer neuen Brüstung stecken noch daneben in der Luft stehen.
func posts_on(body: Node3D) -> Array[Post]:
	var found: Array[Post] = []
	for post in posts:
		if post.bridge != "":
			continue   # Brückenposten stehen auf dem Deck, nicht auf diesem Körper
		if post.body == body or post.entry.body == body:
			found.append(post)
	return found


# ==============================================================================
#  AUSWAHL DER PLÄTZE
# ==============================================================================

## Welche Häuser bekommen einen Posten? Die Zentralen der Fraktionen immer, der Rest gestreut über hohe
## Häuser an Straßenseiten, die zur Kamera zeigen – höchstens einer je Block, damit sie sich nicht im
## Finanzviertel ballen. Gewürfelt wird je Gebäude aus seiner Position, nie aus dem Stadt-RNG.
func _choose_posts() -> void:
	var rng := RandomNumberGenerator.new()
	var used_blocks := {}
	# Für jede Zentrale bleiben POSTS_PER_HQ Plätze reserviert – sie werden nachgetragen, sobald
	# faction_squads ihr Gebäude gewählt hat (_scan_headquarters).
	# Kleinere Stadt einer Mission (city_size.gd): die gestreuten Posten schrumpfen mit der Fläche, die der Zentralen bleiben
	var free_slots := Config.scaled(MAX_POSTS - ROLE_OF_FACTION.size() * POSTS_PER_HQ)
	var candidates: Array[Dictionary] = []

	for entry in _interiors.entries:
		var body = entry.body
		if body == null or not is_instance_valid(body):
			continue
		var size: Vector3 = entry.size
		var pos: Vector3 = body.global_position
		rng.seed = hash(Vector3i(roundi(pos.x * 10.0), SEED_OFFSET, roundi(pos.z * 10.0)))
		var roll := rng.randf()
		if entry.faction != "":
			continue  # Zentrale: bekommt ihre Wachen aus _scan_headquarters
		if size.y < MIN_HEIGHT_WINDOW:
			continue
		# Bewertung: hohe Häuser zuerst, aber mit kräftigem Wackeln – sonst stehen alle Posten auf den
		# immer gleichen Türmen und die niedrigeren Viertel bleiben harmlos.
		candidates.append({"entry": entry, "score": size.y * (0.7 + 0.6 * roll), "roll": roll})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
	for candidate in candidates:
		if free_slots <= 0:
			break
		var entry = candidate["entry"]
		var block := _block_of(entry.body.global_position)
		if used_blocks.has(block):
			continue
		var pos: Vector3 = entry.body.global_position
		rng.seed = hash(Vector3i(roundi(pos.x * 10.0), SEED_OFFSET + 1, roundi(pos.z * 10.0)))
		var post := _make_post(entry, rng, float(candidate["roll"]) < ROOF_SHARE, "")
		if post == null:
			continue
		posts.append(post)
		used_blocks[block] = true
		free_slots -= 1


## Zentralen nachtragen: Sobald faction_squads einer Fraktion ihr Gebäude zugewiesen hat (entry.faction),
## stehen dort POSTS_PER_HQ Wachen – eine auf dem Dach, eine am Fenster. Das ist der einzige Ort, an dem
## Posten NACH dem Start entstehen; ihre Plätze waren von Anfang an reserviert.
func _scan_headquarters() -> void:
	var rng := RandomNumberGenerator.new()
	for entry in _interiors.entries:
		var faction: String = entry.faction
		if faction == "" or _hq_found.has(faction) or entry.body == null or not is_instance_valid(entry.body):
			continue
		_hq_found[faction] = true
		var pos: Vector3 = entry.body.global_position
		_hq_spots[faction] = pos   # Brückenwachen in BRIDGE_HQ_REACH stellt ab jetzt diese Fraktion (_bridge_role)
		rng.seed = hash(Vector3i(roundi(pos.x * 10.0), SEED_OFFSET + 2, roundi(pos.z * 10.0)))
		for i in POSTS_PER_HQ:
			var post := _make_post(entry, rng, true, faction, i)
			if post == null:
				continue
			post.hq_key = faction
			posts.append(post)
			_build_platform(post)
			_reserve_on_roof(post)


## Einen Platz an diesem Gebäude ausrechnen. want_roof wird auf einen Fensterposten zurückgenommen, wenn das
## Dach nichts taugt (zu niedrig, zu schmal) – und umgekehrt. Liefert null, wenn keine der beiden Arten passt.
func _make_post(entry, rng: RandomNumberGenerator, want_roof: bool, faction: String, side_hint := -1) -> Post:
	var post := Post.new()
	post.entry = entry
	post.role = _role_for(entry, faction, rng.randf())
	var size: Vector3 = entry.size
	var street_side: bool = entry.door_normal in CAMERA_SIDES
	var min_roof: float = MIN_HEIGHT_HQ_ROOF if side_hint >= 0 else MIN_HEIGHT_ROOF
	var roof_ok: bool = size.y >= min_roof and minf(size.x, size.z) >= MIN_ROOF_FOOTPRINT
	var window_ok: bool = size.y >= MIN_HEIGHT_WINDOW and street_side
	if want_roof and roof_ok:
		post.roof = true
	elif window_ok:
		post.roof = false
	elif roof_ok:
		post.roof = true
	else:
		return null
	if post.roof:
		if not _place_roof(post, rng, side_hint):
			return null
	elif not _place_window(post, rng):
		return null
	var pool: Array = (ROOF_WEAPONS if post.roof else WINDOW_WEAPONS).get(post.role, FALLBACK_WEAPONS)
	post.weapon = pool[rng.randi() % pool.size()]
	post.yaw = atan2(-post.outward.x, -post.outward.z)
	post.watch = post.stand + post.outward * 14.0
	post.watch.y = (Config.SIDEWALK_HEIGHT if not Terrain.active else Terrain.ground_at(post.watch.x, post.watch.z)) + 1.0
	return post


## Fensterposten: Sims an einer Straßenseite, die zur Kamera zeigt, im zweiten Obergeschoss oder höher.
func _place_window(post: Post, rng: RandomNumberGenerator) -> bool:
	var entry = post.entry
	var size: Vector3 = entry.size
	var normal: Vector3 = entry.door_normal
	var levels := int(size.y / Config.FLOOR_HEIGHT)
	if levels < 3:
		return false
	var level := rng.randi_range(2, levels - 1)
	var half_side := MeshFactory.side_half_length(size, normal)
	var reach := half_side - SILL_WIDTH / 2.0 - 0.3
	if reach < 0.0:
		return false
	var tangent := normal.cross(Vector3.UP)
	var along := rng.randf_range(-reach, reach)
	if _behind_mega(entry.body, normal, along, -size.y / 2.0 + level * Config.FLOOR_HEIGHT):
		return false
	post.body = entry.body
	post.outward = normal
	post.stand = entry.body.global_position + normal * (MeshFactory.facade_half_extent(size, normal) + SILL_DEPTH / 2.0) \
		+ tangent * along + Vector3(0.0, -size.y / 2.0 + level * Config.FLOOR_HEIGHT, 0.0)
	post.ground = _ground_under(post)
	return true


## Liegt das Fenster hinter einer Werbetafel (Riesenwand, Fassaden-Bildschirm; advertising_builder, Meta
## "ad_frames")? Dann gibt es dort keinen Posten: Der 1,1 m tiefe Sims stäke durch das Bild, und die Wache
## stünde vor der Werbung wie ein Aufkleber. floor_y = Etagenboden körperlokal; darauf gut 2 m Figur.
static func _behind_mega(body: Node3D, normal: Vector3, along: float, floor_y: float) -> bool:
	if body == null or not body.has_meta("ad_frames"):
		return false
	for frame: Dictionary in body.get_meta("ad_frames"):
		if frame["normal"] != normal:
			continue
		var rect: Rect2 = frame["rect"]
		if along + SILL_WIDTH / 2.0 > rect.position.x and along - SILL_WIDTH / 2.0 < rect.end.x \
				and floor_y + 2.2 > rect.position.y and floor_y - 0.2 < rect.end.y:
			return true
	return false


## Dachposten: auf der Dachplatte, ROOF_INSET hinter der Kante. Steht auf dem Hauptbau ein zurückgesetzter
## Aufbau ("_Tier" aus building_builder), dann gehört ihm das eigentliche Dach – der Posten steigt hinauf,
## statt unter dem Aufbau zu stehen.
## WELCHE KANTE: Die Seite muss frei über die Straße schauen. Im Block stehen die Häuser dicht an dicht, und
## auf der falschen Seite liegt schon das Nachbardach – ein Posten dort sähe nichts und seine Leiche fiele
## 1,2 m statt 20 m (so gemessen, bevor es diese Prüfung gab). Wir messen den Sturz deshalb direkt: erst die
## Straßenseite mit der Tür, sonst die andere Kameraseite, und wer keinen freien Fall unter sich hat, wird
## kein Dachposten. side_hint >= 0 erzwingt eine Seite (die zwei Wachen einer Zentrale je eine).
func _place_roof(post: Post, rng: RandomNumberGenerator, side_hint: int) -> bool:
	var entry = post.entry
	var body: Node3D = entry.body
	var size: Vector3 = entry.size
	var tier := _tier_of(entry.body)
	if not tier.is_empty():
		body = tier["body"]
		size = tier["size"]
	if minf(size.x, size.z) < MIN_ROOF_FOOTPRINT:
		return false
	var sides: Array[Vector3] = []
	if side_hint >= 0:
		sides.append(CAMERA_SIDES[side_hint % CAMERA_SIDES.size()])
	else:
		for normal: Vector3 in CAMERA_SIDES:
			if normal == entry.door_normal:
				sides.insert(0, normal)  # die Seite mit der Tür zuerst: dort liegt sicher die Straße
			else:
				sides.append(normal)
	# Der Platz entlang der Kante wird VOR dem Durchprobieren gezogen: So hängt die Zufallsfolge nicht davon
	# ab, wie viele Seiten geprüft wurden, und dasselbe Haus bekommt bei jedem Start denselben Posten.
	var along := rng.randf_range(-1.0, 1.0)
	# WAHRZEICHEN-ZENTRALE mit ROOF SPEC: Die Posten stehen, wo das Bauskript sie hingestellt hat (frei von Aufzug, Radar
	# und Landeplatz, auf dem Deck oder einem Sims). Der Würfel oben ist trotzdem gezogen – dieselbe Folge wie sonst.
	var spec_posts := _spec_posts(entry)
	if side_hint >= 0 and not spec_posts.is_empty():
		if side_hint >= spec_posts.size():
			return false
		var item: Array = spec_posts[side_hint]
		var at: Vector3 = item[0]
		post.body = entry.body
		post.outward = item[1]
		post.stand = entry.body.global_position + Vector3(at.x, at.y - entry.size.y / 2.0, at.z)
		post.ground = _ground_under(post)
		return true
	for normal: Vector3 in sides:
		var tangent := normal.cross(Vector3.UP)
		var reach := maxf(0.0, MeshFactory.side_half_length(size, normal) - BARRICADE_WIDTH / 2.0 - 0.3)
		post.body = body
		post.outward = normal
		var spot := _clear_of_lift(post, normal, along * reach, reach)
		spot = _clear_of_radar(post, normal, spot, reach, size)
		post.stand = body.global_position \
			+ normal * (MeshFactory.facade_half_extent(size, normal) - ROOF_INSET) \
			+ tangent * spot \
			+ Vector3(0.0, size.y / 2.0 + Rooftop.DECK_HEIGHT, 0.0)
		post.ground = _ground_under(post)
		if post.stand.y - post.ground >= MIN_ROOF_DROP:
			return true
	return false


## Der zurückgesetzte Aufbau eines hohen Hauses: {"body", "size"} – oder leer. Seine Maße stehen in seiner
## Kollisionsform (MeshFactory.static_box legt sie als "Collision" an); geraten wird nichts.
static func _tier_of(body: Node3D) -> Dictionary:
	for child in body.get_children():
		if not child is StaticBody3D or not str(child.name).ends_with("_Tier"):
			continue
		var shape := child.get_node_or_null("Collision")
		if shape is CollisionShape3D and shape.shape is BoxShape3D:
			return {"body": child, "size": shape.shape.size}
	return {}


## Wer steht hier oben? An einer Zentrale die eigene Fraktion, sonst die Fraktion, die das Viertel prägt
## (districts.gd gewichtet die Rollen der Passanten – wer dort ohnehin die Straße bestimmt, stellt auch die
## Posten). Unbewaffnete Rollen (Ärzte, Zivilisten) scheiden aus.
static func _role_for(entry, faction: String, roll: float) -> String:
	if faction != "" and ROLE_OF_FACTION.has(faction):
		return ROLE_OF_FACTION[faction]
	var weights: Dictionary = Districts.info(Districts.at_position(entry.body.global_position)).get("roles", {})
	var best := ""
	var best_weight := 1.0
	for role: String in POST_ROLES:
		var weight := float(weights.get(role, 1.0))
		if weight > best_weight:
			best = role
			best_weight = weight
	if best != "":
		return best
	return Config.ROLE_PUNK if roll < NEUTRAL_GANG_SHARE else Config.ROLE_POLICE


## Wo eine Leiche von diesem Posten aufschlägt: senkrecht nach unten, aber von einem Punkt DRAUSSEN vor der
## Fassade aus – genau dorthin trägt die Fallrichtung sie (FALL_DRIFT * FALL_DRIFT_TIME). Von den Füßen aus
## gemessen träfe der Strahl sofort die eigene Trittfläche.
func _ground_under(post: Post) -> float:
	var from: Vector3 = post.stand + post.outward * (FALL_DRIFT * FALL_DRIFT_TIME) + Vector3.UP * 0.4
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 400.0,
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	if not hit.has("position"):
		return Config.SIDEWALK_HEIGHT if not Terrain.active else Terrain.ground_at(from.x, from.z)
	var point: Vector3 = hit["position"]
	return point.y


static func _block_of(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / Config.BLOCK_SPACING), roundi(pos.z / Config.BLOCK_SPACING))


## Platz entlang der Dachkante, der nicht im Aufzugshaus steht. Auf der Aufzugsseite setzt rooftop.gd beim
## ersten Betreten einen Aufbau über den Schacht (entry.lift, lokale Koordinaten) – wer dort steht, steckt
## danach in einer Wand. Liegt der gewürfelte Platz zu nah daran, wird er an die andere Hälfte der Kante
## gespiegelt; passt auch die nicht, bleibt es beim gewürfelten (dann ist die Kante zu kurz für beides).
func _clear_of_lift(post: Post, normal: Vector3, along: float, reach: float) -> float:
	var entry = post.entry
	if post.body != entry.body or entry.lift.is_empty() or entry.lift_normal != normal:
		return along
	var tangent := normal.cross(Vector3.UP)
	var center: Vector2 = entry.lift["center"]
	var half: Vector2 = entry.lift["half"]
	var lift_along := center.x * tangent.x + center.y * tangent.z   # Schachtmitte entlang dieser Kante
	var keep := maxf(half.x, half.y) + LIFT_HOUSE_CLEARANCE
	if absf(along - lift_along) >= keep:
		return along
	var mirrored := clampf(lift_along - signf(along - lift_along + 0.001) * keep, -reach, reach)
	return mirrored if absf(mirrored - lift_along) >= keep else along


## Dasselbe für das RADAR einer Zentrale (Meta radar_anchor am HQ-Körper, lokal): Steht es nah an dieser Kante und auf
## derselben Höhe wie die Stellung, wird der Platz entlang der Kante von ihm weg gespiegelt. Ohne Radar (jedes Haus,
## das keine Zentrale ist) bleibt der Platz, wie er ist – kein zusätzlicher Würfel.
func _clear_of_radar(post: Post, normal: Vector3, along: float, reach: float, size: Vector3) -> float:
	var body: Node3D = post.entry.body
	if post.body != body or not body.has_meta("radar_anchor") or not (body.get_meta("radar_anchor") is Vector3):
		return along
	var foot: Vector3 = body.get_meta("radar_anchor")
	if absf(foot.y - (size.y / 2.0 + Rooftop.DECK_HEIGHT)) > 1.0:
		return along   # anderes Deck (z. B. Plattform über der Krempe der Kaserne)
	var edge := MeshFactory.facade_half_extent(size, normal) - ROOF_INSET
	if absf(edge - foot.dot(normal)) > RADAR_EDGE_REACH:
		return along   # steht weit weg von dieser Kante
	var radar_along := foot.dot(normal.cross(Vector3.UP))
	if absf(along - radar_along) >= RADAR_CLEARANCE:
		return along
	var mirrored := clampf(radar_along - signf(along - radar_along + 0.001) * RADAR_CLEARANCE, -reach, reach)
	return mirrored if absf(mirrored - radar_along) >= RADAR_CLEARANCE else along


## Dachposten einer ROOF SPEC ([[Stand lokal (y über Unterkante), Blickrichtung], ...]) – leer ohne Spec.
static func _spec_posts(entry) -> Array:
	var spec = entry.get("roof_spec")
	if not (spec is Dictionary) or not (spec as Dictionary).has("posts"):
		return []
	return (spec as Dictionary)["posts"]


## Stellung eines Postens einer ZENTRALE als freizuhaltende Dachfläche melden (interiors.reserve_roof): Die Navigation
## des Dachs geht dann um ihn herum, statt durch ihn hindurch. Nur auf dem Hauptkörper und auf Höhe des begehbaren Dachs.
func _reserve_on_roof(post: Post) -> void:
	var entry = post.entry
	if not post.roof or post.body != entry.body or not _interiors.has_method("reserve_roof"):
		return
	var floor_y: float = _interiors.roof_floor_y(entry) if _interiors.has_method("roof_floor_y") else INF
	if is_finite(floor_y) and absf(post.stand.y - floor_y) > 0.5:
		return
	var local: Vector3 = post.stand - entry.body.global_position
	_interiors.reserve_roof(entry, _interiors.post_area(local, post.outward))


# ==============================================================================
#  BRÜCKEN (siehe BRÜCKENPOSTEN im Kopf)
# ==============================================================================

## Register der Brücken (passages.gd): main.passages, sonst die Gruppe "passages"; null ohne Durchgänge.
func _passages_node():
	if _passages != null and is_instance_valid(_passages):
		return _passages
	_passages = null
	var host := get_parent()
	var reg: Variant = host.get("passages") if host != null else null
	if not (is_instance_valid(reg) and reg is Node) and is_inside_tree():
		reg = get_tree().get_first_node_in_group("passages")
	if is_instance_valid(reg) and reg is Node:
		_passages = reg
	return _passages


## Plätze auf den Brücken wählen: je Brücke aus ihrer Mitte gewürfelt (BRIDGE_SALT) – Wachposten (einer, mit BRIDGE_PAIR_SHARE zwei)
## oder ein Streifenplatz. Gebaut wird nichts; gerechnet wird nur die Lage, und das Deck unter den Füßen per Strahl gesucht.
func _choose_bridge_posts() -> void:
	var reg = _passages_node()
	if reg == null or not reg.has_method("passage_ids") or not reg.has_method("info"):
		return
	if reg.has_signal("bridge_destroyed") and not reg.is_connected("bridge_destroyed", _on_bridge_destroyed):
		reg.connect("bridge_destroyed", _on_bridge_destroyed)
	var rng := RandomNumberGenerator.new()
	for id: String in reg.passage_ids():
		var info: Dictionary = reg.info(id)
		if String(info.get("kind", "")) != "bridge" or bool(info.get("destroyed", false)):
			continue
		var alive: Array = info.get("alive", [])
		var pts: PackedVector3Array = info.get("pts", PackedVector3Array())
		if alive.size() < 2 or not (bool(alive[0]) and bool(alive[1])) or pts.size() < 2:
			continue
		var ends: Array = []
		for end: Variant in info.get("ends", []):
			var entry: Variant = (end as Dictionary).get("entry") if end is Dictionary else null
			if entry is Object and is_instance_valid(entry) and is_instance_valid((entry as Object).get("body")):
				ends.append(entry)
		if ends.size() < 2:
			continue
		var a := pts[0]
		var b := pts[pts.size() - 1]
		var width := float(info.get("width", 0.0))
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		if span < BRIDGE_MIN_SPAN or width < BRIDGE_MIN_WIDTH:
			continue
		var mid: Vector3 = info.get("split", (a + b) / 2.0)
		rng.seed = hash(Vector4i(roundi(mid.x * 10.0), roundi(mid.y * 10.0), roundi(mid.z * 10.0), BRIDGE_SALT))
		# Alle Würfel VOR den Prüfungen unten: Die Folge hängt nicht davon ab, welcher Platz taugt.
		var guard := rng.randf() < BRIDGE_POST_SHARE
		var pair := rng.randf() < BRIDGE_PAIR_SHARE
		var shift := 1.0 if rng.randf() < 0.5 else -1.0
		var role_roll := rng.randf()
		var weapon_roll := rng.randi()
		var count := (2 if pair and span >= BRIDGE_PAIR_MIN_SPAN else 1) if guard else 1
		var taken := Vector3.ZERO
		for k in count:
			var post := _make_bridge_post(id, ends, a, b, width, k, shift, not guard, taken)
			if post == null:
				continue
			taken = post.outward
			post.role_roll = role_roll
			post.weapon_roll = weapon_roll + k
			posts.append(post)


## Ein Platz auf der Brücke id (a -> b: Fassadenpunkte, y = Deck), neben der Mitte (shift: auf welcher Seite der Mitte der erste
## steht, der zweite auf der anderen). Blick quer hinaus über die Brüstung. WELCHE BRÜSTUNG: die mit dem freien Blick (_open_view –
## Gasse und Straße statt Hofwand); bei ähnlich weitem Blick die zur Kamera (sie steht bei +X/+Z: man sieht ihn von vorn, nicht hinter
## dem Deck). Der zweite Posten (k = 1) nimmt die andere Brüstung (taken = Blickrichtung des ersten), wenn sie taugt. Taugen heißt:
## Deck DIESER Brücke unter den Füßen, BRIDGE_MIN_DROP über dem Boden davor (Hofstege über Anbauten schauen sonst auf ein Dach,
## gemessen 7 von 61 in Free Roam) und mindestens BRIDGE_MIN_VIEW freie Sicht. null, wenn keine Brüstung taugt.
func _make_bridge_post(id: String, ends: Array, a: Vector3, b: Vector3, width: float, k: int, shift: float,
		patrol: bool, taken := Vector3.ZERO) -> Post:
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var span := dir.length()
	dir /= span
	var side := Vector3(-dir.z, 0.0, dir.x)
	if side.dot(Vector3(1.0, 0.0, 1.0)) < 0.0:
		side = -side   # zuerst die Brüstung zur Kamera
	var off := minf(clampf(span * 0.18, BRIDGE_MID_GAP, BRIDGE_MID_MAX), span / 2.0 - BRIDGE_DOOR_GAP)
	var t := 0.5 + (shift if k == 0 else -shift) * off / span
	var post := Post.new()
	post.bridge = id
	post.ends = ends
	post.entry = ends[0]
	post.patrol = patrol
	var best := {}
	for outward: Vector3 in [side, -side]:
		post.outward = outward
		post.stand = a.lerp(b, t) + outward * (width / 2.0 - BRIDGE_SIDE_INSET)   # y: das Deck steigt linear von a nach b
		var deck := _deck_at(post.stand, id)
		if deck == null:
			continue
		var ground := _ground_under(post)
		var view := _open_view(post.stand, outward)
		if post.stand.y - ground < BRIDGE_MIN_DROP or view < BRIDGE_MIN_VIEW:
			continue
		var score := view
		if k == 1 and taken != Vector3.ZERO and outward.dot(taken) < 0.0:
			score += 1000.0   # zweiter Posten: die andere Brüstung, wenn sie taugt
		elif outward == side:
			score += BRIDGE_VIEW_BONUS   # Kameraseite gewinnt bei ähnlich weitem Blick
		if best.is_empty() or score > float(best["score"]):
			best = {"score": score, "outward": outward, "stand": post.stand, "deck": deck, "ground": ground, "view": view}
	if best.is_empty():
		return null
	side = best["outward"]
	post.outward = side
	post.stand = best["stand"]
	post.body = best["deck"]
	post.ground = best["ground"]
	post.view = best["view"]
	post.yaw = atan2(-side.x, -side.z)
	post.watch = post.stand + side * 14.0
	post.watch.y = post.ground + 1.0
	if patrol:
		post.role = Config.ROLE_POLICE
	return post


## Freie Sicht (m, höchstens BRIDGE_VIEW_FAR) von einem Brückenplatz waagerecht hinaus in Augenhöhe: bis zur ersten Hauswand.
func _open_view(stand: Vector3, outward: Vector3) -> float:
	var from := stand + Vector3.UP * 1.5
	var query := PhysicsRayQueryParameters3D.create(from, from + outward * BRIDGE_VIEW_FAR, Config.LAYER_BUILDINGS)
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	if not hit.has("position"):
		return BRIDGE_VIEW_FAR
	return from.distance_to(hit["position"])


## Brückenhälfte (Körper mit Meta "passage" == id) direkt unter pos – null, wenn dort keine liegt. Strahl auf LAYER_BUILDINGS von
## 1 m über dem Deck (Glas und Rippen haben keine Kollision, die Brüstung liegt auf LAYER_RAILING).
func _deck_at(pos: Vector3, id: String) -> Node3D:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN, Config.LAYER_BUILDINGS)
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	var node: Variant = hit.get("collider")
	if not (node is Node3D) or not is_instance_valid(node):
		return null
	if not (node as Node).has_meta("passage") or String((node as Node).get_meta("passage")) != id:
		return null
	return node as Node3D


## Wer steht auf dieser Brücke? Gefragt beim BESETZEN (die Zentralen stehen erst nach dem Stadtbau fest): eine Zentrale an einem Ende
## oder in BRIDGE_HQ_REACH -> deren Fraktion; sonst wie die Fassadenposten die stärkste Rolle des Viertels; sonst die Polizei (bzw. mit
## BRIDGE_NEUTRAL_GANG_SHARE die Unguided). "" = niemand (Polizeiposten in einer Mission ohne Polizei).
func _bridge_role(post: Post) -> String:
	var role := Config.ROLE_POLICE if post.patrol else ""
	if role == "":
		for entry: Variant in post.ends:
			var faction := String((entry as Object).get("faction")) if entry is Object and is_instance_valid(entry) else ""
			if ROLE_OF_FACTION.has(faction):
				role = ROLE_OF_FACTION[faction]
				break
	if role == "":
		var best := BRIDGE_HQ_REACH
		for faction: String in _hq_spots:
			var spot: Vector3 = _hq_spots[faction]
			var gap := Vector2(spot.x - post.stand.x, spot.z - post.stand.z).length()
			if gap < best and ROLE_OF_FACTION.has(faction):
				best = gap
				role = ROLE_OF_FACTION[faction]
	if role == "":
		var weights: Dictionary = Districts.info(Districts.at_position(post.stand)).get("roles", {})
		var best_weight := 1.0
		for candidate: String in POST_ROLES:
			var weight := float(weights.get(candidate, 1.0))
			if weight > best_weight:
				role = candidate
				best_weight = weight
	if role == "":
		role = Config.ROLE_PUNK if post.role_roll < BRIDGE_NEUTRAL_GANG_SHARE else Config.ROLE_POLICE
	if role == Config.ROLE_POLICE and _crowd != null and _crowd.get("no_police") == true:
		return ""   # MISSION OHNE POLIZEI (crowd.no_police): auch oben keine
	return role


## Die Brücke ist gesprengt oder mit einem ihrer Häuser eingestürzt (passages.bridge_destroyed): Wer dort stand, hat passages schon
## getötet und fallen lassen (_deck_walkers); hier gehen die Plätze für immer zu. Wer der Formabfrage entging, stirbt in _retire.
func _on_bridge_destroyed(id: String) -> void:
	for post in posts:
		if post.bridge == id and not post.retired:
			_retire(post)


## STREIFE AUF DIE BRÜCKE (police_patrol.gd, siehe Kopf): den nächsten freien Streifenplatz in reach um pos belegen. Rückgabe
## {"slot": int, "door": Vector3 (Gehweg vor der Haustür am näheren Brückenende, crowd.door_spot_cached), "inside": Vector3 (hinter
## der Türschwelle, dorthin geht er hinein), "stand": Vector3 (oben)} – leer, wenn keiner frei ist oder keine Tür erreichbar.
func claim_patrol_bridge(pos: Vector3, reach: float) -> Dictionary:
	if not _built or _crowd == null or not _crowd.has_method("door_spot_cached"):
		return {}
	if _crowd.get("no_police") == true:
		return {}
	var taken := 0
	var best: Post = null
	var best_gap := reach
	for post in posts:
		if not post.patrol or post.retired:
			continue
		if not post.vacant or post.claimed:
			taken += 1
			continue
		if post.respawn > _clock or not is_instance_valid(post.body) or post.view < PATROL_MIN_VIEW:
			continue
		# JAGD+LEBEN (2026-11-24), F2: kein Streifenplatz im Ruhekreis eines Startplatzes (crowd.police_free)
		if _crowd.has_method("in_police_free") and bool(_crowd.call("in_police_free", post.stand)):
			continue
		var gap := Vector2(post.stand.x - pos.x, post.stand.z - pos.z).length()
		if gap < best_gap:
			best = post
			best_gap = gap
	if best == null or taken >= PATROL_MAX_OCCUPIED:
		return {}
	var order: Array = []   # [Abstand², Entry] – das nähere Brückenende zuerst; nur stehende Häuser mit Straßentür
	for entry: Variant in best.ends:
		if not (entry is Object) or not is_instance_valid(entry) or (entry as Object).get("no_street_door") == true:
			continue
		var body: Variant = (entry as Object).get("body")
		if is_instance_valid(body) and body is Node3D:
			order.append([pos.distance_squared_to((body as Node3D).global_position), entry])
	order.sort_custom(func(u: Array, v: Array) -> bool: return float(u[0]) < float(v[0]))
	for item: Array in order:
		var entry: Variant = item[1]
		var door: Vector3 = _crowd.door_spot_cached(entry, true)
		if not door.is_finite():
			continue
		best.claimed = true
		return {"slot": posts.find(best), "door": door, "inside": _door_inside(entry, door), "stand": best.stand}
	best.respawn = _clock + PATROL_RETRY   # keine Tür, die die Streife erreicht: eine Weile nicht wieder fragen
	return {}


## Punkt gleich hinter der Haustür (Mitte der Türöffnung in der Fassade, 0,8 m hinein) auf der Höhe von door.
static func _door_inside(entry: Variant, door: Vector3) -> Vector3:
	var body: Node3D = (entry as Object).get("body")
	var size: Vector3 = (entry as Object).get("size")
	var normal: Vector3 = (entry as Object).get("door_normal")
	var tangent := normal.cross(Vector3.UP)
	var at: Vector3 = body.global_position + tangent * float((entry as Object).get("door_offset")) \
		+ normal * (MeshFactory.facade_half_extent(size, normal) - 0.8)
	return Vector3(at.x, door.y, at.z)


## Gilt der belegte Streifenplatz noch (Brücke steht, Platz noch belegt)?
func patrol_slot_ok(slot: int) -> bool:
	if slot < 0 or slot >= posts.size():
		return false
	var post := posts[slot]
	return post.patrol and post.claimed and not post.retired and is_instance_valid(post.body)


## Der Beamte ist im Haus verschwunden: Der Platz gilt als besetzt, oben steht er PATROL_CLIMB_TIME später (sobald jemand in der Nähe
## ist – _update_activity besetzt ihn wie jeden Posten). false = der Platz ist inzwischen weg.
func patrol_board(slot: int) -> bool:
	if not patrol_slot_ok(slot):
		return false
	var post := posts[slot]
	post.claimed = false
	post.vacant = false
	post.fallen = false
	post.respawn = _clock + PATROL_CLIMB_TIME
	return true


## Der Gang zur Tür ist abgebrochen: Platz wieder frei.
func patrol_release(slot: int) -> void:
	if slot >= 0 and slot < posts.size():
		posts[slot].claimed = false


# ==============================================================================
#  SIMS UND STELLUNG
# ==============================================================================

## Der Stand unter den Füßen. Er hängt am Gebäudekörper und versinkt deshalb mit ihm, wenn das Haus einstürzt.
## Die Kollisionsform muss ein DIREKTES Kind des StaticBody3D sein (eine tiefer eingehängte zählt nicht mit),
## alles Sichtbare kommt in einen eigenen Knoten darunter. Meshes und Materialien sind die geteilten aus
## MeshFactory/MaterialLibrary – ein Sims kostet damit keinen eigenen Draw Call, sondern reiht sich in die
## vorhandenen Dächer und Geländer der Stadt ein.
func _build_platform(post: Post) -> void:
	var parts := Node3D.new()
	parts.name = "Posten"
	post.parts = parts
	post.body.add_child(parts)
	var local: Vector3 = post.stand - post.body.global_position
	var normal: Vector3 = post.outward
	var glow: Color = GLOW_OF_ROLE.get(post.role, Districts.AMBER)
	var glow_material: Material = _materials.emissive(glow, GLOW_ENERGY)
	var stand_material: Material = _materials.make(STAND_COLOR, 0.9, 0.0)   # siehe STAND_COLOR
	var rail_material: Material = _materials.make(RAIL_COLOR, 0.5, 0.6)

	if post.roof:
		# Stellung vor seinen Füßen: eine niedrige Mauer aus Sandsäcken mit Leuchtkante. Sie ist Deckung,
		# Silhouette und Erklärung in einem – und bleibt weit genug von der Dachkante weg, dass die Brüstung
		# aus rooftop.gd davor noch Platz hat.
		var front := local + normal * BARRICADE_GAP + Vector3(0.0, BARRICADE_HEIGHT / 2.0, 0.0)
		parts.add_child(MeshFactory.instance(MeshFactory.box(
			MeshFactory.wall_box(BARRICADE_WIDTH, BARRICADE_HEIGHT, BARRICADE_DEPTH, normal)),
			stand_material, front))
		parts.add_child(MeshFactory.instance(MeshFactory.box(
			MeshFactory.wall_box(BARRICADE_WIDTH, GLOW_SIZE, BARRICADE_DEPTH + 0.04, normal)), glow_material,
			front + Vector3(0.0, BARRICADE_HEIGHT / 2.0, 0.0), false))
		# Munitionskiste neben ihm: kleiner Hinweis, dass der Platz benutzt wird, und er steht nicht so nackt da
		parts.add_child(MeshFactory.instance(MeshFactory.box(Vector3(0.7, 0.4, 0.5)), _materials.metal,
			local + normal * 0.2 + normal.cross(Vector3.UP) * 1.0 + Vector3(0.0, 0.2, 0.0)))
		_add_shape(post, MeshFactory.wall_box(ROOF_PAD.x, ROOF_PAD.y, ROOF_PAD.z, normal),
			local - Vector3(0.0, ROOF_PAD.y / 2.0, 0.0))
		LevelOfDetail.apply_to(parts)
		return

	# Sims: Platte, Geländer vorn und an den Seiten, Leuchtkante oben drauf.
	var slab := local - Vector3(0.0, SILL_THICKNESS / 2.0, 0.0)
	parts.add_child(MeshFactory.instance(MeshFactory.box(
		MeshFactory.wall_box(SILL_WIDTH, SILL_THICKNESS, SILL_DEPTH, normal)), stand_material, slab))
	var front := local + normal * (SILL_DEPTH / 2.0 - 0.04) + Vector3(0.0, RAIL_HEIGHT / 2.0, 0.0)
	parts.add_child(MeshFactory.instance(MeshFactory.box(
		MeshFactory.wall_box(SILL_WIDTH, RAIL_HEIGHT, 0.06, normal)), rail_material, front))
	parts.add_child(MeshFactory.instance(MeshFactory.box(
		MeshFactory.wall_box(SILL_WIDTH, GLOW_SIZE, 0.1, normal)), glow_material,
		front + Vector3(0.0, RAIL_HEIGHT / 2.0, 0.0), false))
	var tangent := normal.cross(Vector3.UP)
	for side: float in [-1.0, 1.0]:
		parts.add_child(MeshFactory.instance(MeshFactory.box(
			MeshFactory.wall_box(0.06, RAIL_HEIGHT, SILL_DEPTH, normal)), rail_material,
			local + tangent * (side * (SILL_WIDTH / 2.0 - 0.03)) + Vector3(0.0, RAIL_HEIGHT / 2.0, 0.0)))
	_add_shape(post, MeshFactory.wall_box(SILL_WIDTH, SILL_THICKNESS, SILL_DEPTH, normal),
		slab)
	LevelOfDetail.apply_to(parts)


## Trittfläche: die einzige Kollision, die ein Posten braucht – und sie liegt auf Config.LAYER_RAILING, nicht
## auf dem Gebäude. Dort hält sie FIGUREN (walker.collision_mask kennt das Layer), aber keine Kugeln und keine
## Blicke. Am Gebäudekörper wäre sie eine 1,1 m tief herausragende Platte auf Schusshöhe: Sie verschluckte die
## Schüsse aus dem Fenster darüber, die steilen Schüsse des Postens selbst und jeden Schuss, der die Fassade
## entlangstreicht – gemessen, sie fing sie 1,4 bis 1,9 m vor der Mündung ab. Ein schmaler Sims ist Auftritt,
## keine Deckung; gedeckt ist der Posten hinter Sandsäcken und Geländer, und die sieht man auch.
## Der eigene Körper hängt am Gebäude und versinkt beim Einsturz mit ihm.
func _add_shape(post: Post, size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "PostenTritt"
	body.collision_layer = Config.LAYER_RAILING
	body.collision_mask = 0
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = pos
	body.add_child(shape)
	post.body.add_child(body)
	post.shape = shape


# ==============================================================================
#  ABLAUF
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not _built:
		return
	_clock += delta
	_hold(delta)
	_update_falls(delta)
	if _hq_found.size() < ROLE_OF_FACTION.size() and _clock < HQ_SCAN_TIMEOUT:
		_hq_scan -= delta
		if _hq_scan <= 0.0:
			_hq_scan = HQ_SCAN_INTERVAL
			_scan_headquarters()
	_tick -= delta
	if _tick <= 0.0:
		_tick = WAKE_TICK
		_update_activity()


## Jeden Takt dafür sorgen, dass ein Posten ein Posten bleibt. npc_combat._acquire setzt hold_still bei jedem
## neuen Ziel auf false und _engage schickt den Kämpfer per move_to auf Schussweite heran – ein Posten liefe
## damit vom Dach. Wir setzen hold_still einfach wieder, bevor der nächste Physikschritt ihn bewegt (die
## Lücke ist höchstens ein Frame und damit ein paar Zentimeter, die der Rückholer unten wieder einsammelt).
## Ohne Ziel dreht er sich weich zurück zu seiner Blickrichtung: facing_override bleibt dabei aus, damit die
## Ruhe-Animation (Atmen, Umschauen) weiterläuft – ein starr geradeaus glotzender Posten wirkt wie ein Möbel.
func _hold(delta: float) -> void:
	for post in _live:   # nur die besetzten (neu gezählt in _update_activity, ergänzt in _man) – nie alle Plätze je Physikbild
		var person = post.person
		if person == null or not is_instance_valid(person) or person.is_dead:
			continue
		# VOR dem hold_still unten: Ein bekehrter Posten gehört dem Spieler (siehe _release_converted). Sonst
		# nagelte ihn diese Schleife in jedem Physikschritt wieder fest, und beim Ruhen (_dismiss) nähme
		# remove_person den Gefolgsmann aus der Welt.
		if person.persuaded_by != null:
			_release_converted(post)
			continue
		person.hold_still = true
		# Kennlicht pulsen lassen (siehe BEACON_PULSE_*). Kostet eine Sinusrechnung je besetztem Posten.
		if post.lamp_material != null:
			var schlag: float = 0.5 + 0.5 * sin(_clock * TAU * BEACON_PULSE_HZ)
			post.lamp_material.emission_energy_multiplier = BEACON_ENERGY * lerpf(BEACON_PULSE_LOW, 1.0, schlag)
		if person.is_down or person.displaced:
			continue  # liegt gerade um, oder ist aus der Welt genommen (Aufzug, Graviton): Position sagt nichts
		if not person.facing_override:
			person.rotation.y = lerp_angle(person.rotation.y, post.yaw + person.post_turn(), minf(1.0, 2.5 * delta))
		if _left_post(post, person):
			_abandon(post)
			continue
		var drift := Vector2(person.global_position.x - post.stand.x, person.global_position.z - post.stand.z)
		if drift.length() > DRIFT_LIMIT:
			# Von einer Explosion angeschoben oder in dem einen Frame nach _acquire losgelaufen: zurück auf den Platz
			var back: Vector3 = person.global_position.lerp(
				Vector3(post.stand.x, person.global_position.y, post.stand.z), minf(1.0, 3.0 * delta))
			person.global_position = back


## Ist diese Figur von ihrem Stand weg? Der Rückholer oben ist für ein paar Zentimeter Drift gedacht
## (Explosionsstoß, der eine Frame nach _acquire) – er zieht aber WAAGERECHT und lässt die Höhe, wie sie ist.
## Wer wirklich weg ist, käme damit an der falschen Stelle wieder an: Gemessen mit dem Displacertron auf einen
## Dachposten (Building_635, Stand 24,08 m) – der Strahl setzte ihn 266 m entfernt auf dem Gehweg ab, und der
## Rückholer zerrte ihn in einer Sekunde quer durch die Stadt bis 8 m an sein Haus heran, wo er dann zwischen
## Rückholer und Hauswand festhing: sichtbar durch die halbe Stadt gezogen, danach auf Gehweghöhe in der
## Fassade seines eigenen Hauses. Dasselbe gilt für jeden, der vom Dach fällt.
## Darum: zu tief, zu hoch oder zu weit – dann ist er kein Posten mehr.
static func _left_post(post: Post, person) -> bool:
	if absf(person.global_position.y - post.stand.y) > LEAVE_DROP:
		return true
	return Vector2(person.global_position.x - post.stand.x,
		person.global_position.z - post.stand.z).length() > LEAVE_REACH


## Der Platz ist verlassen: Die Figur wird wieder eine ganz normale bewaffnete Figur (sie darf laufen, und
## npc_combat führt sie nicht mehr als stehenden Posten), das Kennlicht geht aus, und der Platz bleibt so
## lange leer wie nach einem Gefallenen – erst dann steht dort wieder jemand.
func _abandon(post: Post) -> void:
	var person = post.person
	post.person = null
	post.respawn = _clock + RESPAWN_TIME
	post.fallen = true   # weg vom Platz: ein Neuer wäre Nachschub (siehe _may_return)
	if post.patrol:
		post.vacant = true   # Streifenplatz: erst der nächste Beamte, der hinaufgeht, steht wieder dort
	if post.lamp != null and is_instance_valid(post.lamp):
		post.lamp.queue_free()
	post.lamp = null
	post.lamp_material = null
	if person == null or not is_instance_valid(person):
		return
	if person.died.is_connected(_on_post_died.bind(post)):
		person.died.disconnect(_on_post_died.bind(post))
	person.remove_meta("lookout")
	person.hold_still = false
	person.post_sway = false


## Der Posten wurde vom Persuadertron bekehrt und folgt jetzt dem Trupp des Spielers. Für den Platz ist das
## dasselbe wie ein verlassener Posten (_abandon): Kennlicht aus, Merkmal "lookout" weg (npc_combat führt ihn
## nicht mehr als stehenden Schützen, gore.gd lässt ihn wieder mit Geländern kollidieren), hold_still frei,
## und der Platz bleibt RESPAWN_TIME leer, bevor ein Neuer dort steht – ein Nachrücker, der im selben
## Augenblick auf dem Sims erscheint, in dem der alte Posten herunterkommt, sähe nach einem Klon aus.
## Zusätzlich fällt "garrison" weg (_man setzt es): Das Merkmal heißt "Postenwache mit Erlaubnis zur
## gezogenen Waffe", und das ist ein Gefolgsmann nicht mehr.
func _release_converted(post: Post) -> void:
	var person = post.person
	_abandon(post)
	if person != null and is_instance_valid(person) and person.has_meta("garrison"):
		person.remove_meta("garrison")


## Wer steht, wer ruht. Gleiche Anker und Radien wie im activity_manager: Kamera-Pivot (wächst mit dem Zoom)
## und jeder lebende Agent. Ein Posten im Gefecht bleibt stehen, auch wenn der Radius ihn gerade verlässt.
func _update_activity() -> void:
	var anchors: Array[Vector3] = []  # (x, z, Radius)
	var cam := Vector3.INF            # Kamera-Anker (x, z, Radius) – was darin liegt, ist im Bild
	if _camera_rig != null and is_instance_valid(_camera_rig):
		var zoom := float(_camera_rig.get("distance"))
		cam = Vector3(_camera_rig.position.x, _camera_rig.position.z,
			Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * zoom)
		anchors.append(cam)
	# Multiplayer Stufe 0 (2026-11-17): je Zusatzsicht ein Kamera-Anker (dieselbe UNGEDECKELTE Formel); der „cam“-Abstand der
	# Tauschregel ist das Minimum über alle Kamera-Anker. Ohne Zusatzsicht unverändert.
	var has_extra := Views.extra_count() > 0
	if has_extra:
		_extra_cams.clear()
		for v in Views.extras():
			var c := Vector3(v.pivot.x, v.pivot.z, Config.ACTIVE_RADIUS_CAMERA_BASE + Config.ACTIVE_RADIUS_PER_ZOOM * float(v.zoom))
			_extra_cams.append(c)
			anchors.append(c)
	if _squad != null:
		for agent in Squads.all_agents():
			if is_instance_valid(agent) and agent.is_alive():
				anchors.append(Vector3(agent.global_position.x, agent.global_position.z, Config.ACTIVE_RADIUS_AGENT))
	# Besetzt je Art (_cap_kind): Simse und Dächer (Decke MAX_MANNED), Brückenwachen (BRIDGE_MAX_MANNED); Streifenplätze deckelt
	# PATROL_MAX_OCCUPIED schon beim Belegen
	var manned := [0, 0, 0]
	var kept: Array[Dictionary] = []     # besetzte, die bleiben: {"post", "cam": Abstand zum Kamera-Radius} – Tauschkandidaten
	var waiting: Array[Dictionary] = []  # Posten in Reichweite, die noch niemanden haben (mit ihrem Abstand)
	_live.clear()
	for post in posts:
		if post.retired:
			continue
		if not is_instance_valid(post.body):
			_retire(post)
			continue
		var margin := INF
		for anchor in anchors:
			margin = minf(margin, Vector2(post.stand.x - anchor.x, post.stand.z - anchor.y).length() - anchor.z)
		var cam_margin := INF if not cam.is_finite() else Vector2(post.stand.x - cam.x, post.stand.z - cam.y).length() - cam.z
		if has_extra:
			for c in _extra_cams:
				cam_margin = minf(cam_margin, Vector2(post.stand.x - c.x, post.stand.z - c.y).length() - c.z)
		if post.person != null and is_instance_valid(post.person):
			if margin > SLEEP_HYSTERESIS and not _busy(post.person):
				_dismiss(post)
			else:
				_live.append(post)
				manned[_cap_kind(post)] += 1
				kept.append({"post": post, "cam": cam_margin})
		elif margin < 0.0 and post.respawn <= _clock and _may_return(post) and not (post.patrol and post.vacant):
			waiting.append({"post": post, "margin": margin, "cam": cam_margin})
		elif post.patrol and not post.vacant and post.respawn <= _clock and margin > SLEEP_HYSTERESIS:
			post.vacant = true   # oben angekommen, als niemand mehr in der Nähe war: ungesehen wieder hinunter (wie _dismiss)
	if waiting.is_empty():
		return
	# Die nächsten zuerst: Wenn im Bild mehr Plätze liegen, als wir besetzen wollen, sollen die vor der Nase
	# des Spielers stehen und nicht die am Bildrand.
	waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["margin"]) < float(b["margin"]))
	var caps := [MAX_MANNED, BRIDGE_MAX_MANNED, 1 << 30]
	for entry in waiting:
		var post: Post = entry["post"]
		var kind := _cap_kind(post)
		if manned[kind] < caps[kind]:
			manned[kind] += 1
			_man(post)
			continue
		# DECKE VOLL, ABER IM BILD (gemessen 2026-10-21: Kamera bei einer Brücke, die vier Brückenwachen standen alle im Radius der
		# Agenten 60–95 m weiter – der Platz vor der Kamera blieb leer): Liegt der Wartende im Kamera-Radius und steht ein Besetzter
		# derselben Art außerhalb (nur im Radius eines Agenten, also nicht im Bild) und kämpft nicht, geht der ungesehen.
		if float(entry["cam"]) >= 0.0:
			continue
		var swap := -1
		var farthest := 0.0
		for i in kept.size():
			var other: Post = kept[i]["post"]
			if _cap_kind(other) != kind or float(kept[i]["cam"]) <= farthest or other.person == null 					or not is_instance_valid(other.person) or _busy(other.person):
				continue
			farthest = float(kept[i]["cam"])
			swap = i
		if swap < 0:
			continue
		var gone: Post = kept[swap]["post"]
		kept.remove_at(swap)
		_dismiss(gone)
		_live.erase(gone)
		_man(post)


## Welche Decke gilt für diesen Posten? 0 = Sims/Dach (MAX_MANNED), 1 = Brückenwache (BRIDGE_MAX_MANNED), 2 = Streifenplatz (keine).
static func _cap_kind(post: Post) -> int:
	if post.bridge == "":
		return 0
	return 2 if post.patrol else 1


## Darf hier wieder jemand stehen? Ja – außer an einer Zentrale, deren Nachschub gekappt ist (Radar gehackt oder
## zerstört, Zentrale gesprengt: faction_squads.supplies), wenn der letzte Posten GEFALLEN ist (nicht nur ruhte).
func _may_return(post: Post) -> bool:
	if post.hq_key == "" or not post.fallen:
		return true
	var squads = _squads()
	if squads == null or not squads.has_method("supplies"):
		return true
	return bool(squads.supplies(post.hq_key))


## faction_squads.gd: nachgereicht oder beim Elternknoten (main.gd) geholt; null, wenn es keins gibt.
func _squads():
	if faction_squads == null or not is_instance_valid(faction_squads):
		var host := get_parent()
		faction_squads = host.get("faction_squads") if host != null else null
	return faction_squads


## Kämpft oder stirbt er gerade? Dann wird er nicht abgeräumt – sonst verschwände mitten im Gefecht ein
## Gegner, und ein Toter fiele nie zu Boden.
func _busy(person) -> bool:
	if person.is_dead or person.is_down or person.in_combat:
		return true
	return _npc_combat != null and _npc_combat.has_method("is_attacking") and _npc_combat.is_attacking(person)


## Posten besetzen. crowd.spawn_unit() macht daraus eine ganz normale bewaffnete Figur – npc_combat.gd führt
## sie damit automatisch als Fighter, und sie greift an, wen ihre Fraktion angreift. Wir setzen danach nur
## noch, was sie zum Posten macht.
func _man(post: Post) -> void:
	if post.bridge != "":
		# BRÜCKE: Rolle erst jetzt (Zentralen), die Waffe hängt an der Rolle – Würfel vom Bau, also bei jedem Besetzen dieselbe
		post.role = _bridge_role(post)
		if post.role == "":
			post.respawn = _clock + RESPAWN_TIME   # niemand, der hier stehen darf: nicht in jedem Takt neu fragen
			return
		var pool: Array = ROOF_WEAPONS.get(post.role, FALLBACK_WEAPONS)
		post.weapon = pool[post.weapon_roll % pool.size()]
	# JAGD+LEBEN (2026-11-24), F2: Ruhekreis eines Startplatzes (crowd.police_free, Modusspalte start_calm_m) gilt auch für Posten –
	# dort steht kein Polizeiposten (wie no_police: nicht in jedem Takt neu fragen). Ohne Kreise: in_police_free false ohne Rechnung.
	if post.role == Config.ROLE_POLICE and _crowd.has_method("in_police_free") and bool(_crowd.call("in_police_free", post.stand)):
		post.respawn = _clock + RESPAWN_TIME
		return
	var person = _crowd.spawn_unit(post.role, post.stand, post.weapon, LOOKOUT_HEALTH)
	if person == null:
		return
	var kind := "Dach" if post.roof else "Fenster"
	if post.bridge != "":
		kind = "Streife" if post.patrol else "Bruecke"
	person.name = "Posten_%s_%d" % [kind, posts.find(post)]
	person.hold_still = true
	person.post_sway = true   # schwenkt auf dem Sims hin und her (walker.post_turn, siehe _hold)
	person.rotation.y = post.yaw
	person.set_meta("lookout", true)
	# Wie bei den Wachen vor den Zentralen (faction_squads._spawn_member): Ein Posten ist kein Fall für die Streife.
	# Seit 2026-10-06 schreitet die Polizei nur noch gegen NPC ein, die SCHIESSEN (npc_combat._police_pursues) – das
	# Merkmal nimmt den Posten auch dann aus, damit nicht unter jedem Sims der Stadt ein Feuergefecht mit der Streife
	# anfängt, sobald er auf jemanden feuert. Die Drohnen fragen es nicht ab: Ein feuernder Posten ist ihr Auftrag.
	person.set_meta("garrison", true)
	# Die Waffe bleibt UMGEHÄNGT. npc_combat._acquire zieht sie beim ersten Ziel selbst – das dauert DRAW_TIME
	# (0,5 bis 0,9 s) und ist hörbar. Genau das ist die faire Warnung: Man sieht den Sims, sieht den Posten,
	# hört ihn die Waffe hochnehmen – und hat einen Augenblick, bevor der erste Schuss fällt. Stünde er von
	# vornherein im Anschlag, träfe er ohne jede Vorwarnung (gemessen: ein Agent, der 5 s stillhält, verliert
	# 92 von 100 Lebenspunkten an einen Pulslaser aus 24 m Höhe).
	_add_beacon(post, person, GLOW_OF_ROLE.get(post.role, Districts.AMBER))
	person.died.connect(_on_post_died.bind(post))
	post.person = person
	post.fallen = false
	if not _live.has(post):
		_live.append(post)
	var key := "lookout:%d" % posts.find(post)
	BreakRoles.register_in_place(person, "guard", key, key, _break_ok)


## Darf der Posten jetzt rauchen? Nicht im Gefecht, nicht umgeworfen, nicht aus der Welt (siehe BreakRoles oben)
func _break_ok(person) -> bool:
	return is_instance_valid(person) and not _busy(person) and person.persuaded_by == null and not person.displaced


## Kennlicht an der Schulter, in der Farbe seiner Fraktion. Es hängt an der Figur: Es fällt mit ihr, dreht sich
## mit ihr und verschwindet mit ihr. Kein Licht, nur ein Leuchtstück – Lichter kostet der Renderer je sichtbarem
## Stück rund 10 µs, und der light_culler kennt nur die Lichter, die beim Stadtbau schon standen.
func _add_beacon(post: Post, person, color: Color) -> void:
	var height: float = person.body_height
	# EIGENE Materialkopie: _materials.emissive() gibt gecachte Instanzen zurück, die sich Hunderte Objekte
	# teilen – würde dieser Posten daran drehen, pulste die halbe Stadt mit. Bei höchstens
	# LOOKOUT_MAX_MANNED besetzten Posten sind das nie mehr als eine Handvoll eigener Materialien.
	var mat: StandardMaterial3D = _materials.emissive(color, BEACON_ENERGY).duplicate()
	var lamp := MeshFactory.instance(MeshFactory.sphere(BEACON_SIZE, BEACON_SIZE * 2.0),
		mat, Vector3(0.15, height * 0.78, -0.16), false)
	lamp.name = "Kennlicht"
	person.add_child(lamp)
	post.lamp = lamp
	post.lamp_material = mat


## Posten räumen (ruhen): Figur entfernen, Platz merken. Dasselbe Verfahren wie faction_squads._set_asleep –
## eine entfernte Figur kostet nichts, eine schlafende kostet immer noch Verwaltung.
func _dismiss(post: Post) -> void:
	var person = post.person
	post.person = null
	if post.patrol:
		post.vacant = true   # Streifenplatz: ungesehen wieder hinuntergegangen – der Platz ist frei für den nächsten Gang
	if person == null or not is_instance_valid(person):
		return
	if person.died.is_connected(_on_post_died.bind(post)):
		person.died.disconnect(_on_post_died.bind(post))
	if _crowd.has_method("remove_person"):
		_crowd.remove_person(person)
	else:
		person.queue_free()


## Das Haus ist eingestürzt: Der Stand versinkt mit ihm, hier steht nie wieder jemand. Wer gerade oben stand,
## stünde sonst in der Luft – er stirbt mit dem Haus und fällt in den Schutt.
func _retire(post: Post) -> void:
	post.retired = true
	post.claimed = false   # Streifenplatz: ein Beamter auf dem Weg merkt es (patrol_slot_ok) und bleibt unten
	post.parts = null
	post.shape = null
	var person = post.person
	if person != null and is_instance_valid(person) and not person.is_dead:
		# take_hit löst das died-Signal aus, und _on_post_died lässt ihn fallen. post.person muss dafür noch
		# gesetzt sein – erst danach räumen wir den Platz.
		if person.has_method("set_last_hit"):
			person.set_last_hit(60.0, person.global_position + Vector3.UP, "collapse")
		person.take_hit(post.outward, 100.0)
	post.person = null


# ==============================================================================
#  STURZ
# ==============================================================================

## Wer oben stirbt, fällt herunter. Ohne das bliebe die Leiche in 15 m Höhe liegen: knock_down() schaltet
## is_down ein, und ab da steigt walker._physics_process sofort aus – keine Schwerkraft, keine Kollision.
## Der Platz bleibt danach RESPAWN_TIME lang leer und wird erst wieder besetzt, wenn niemand hinsieht.
func _on_post_died(post: Post) -> void:
	var person = post.person
	post.person = null
	post.respawn = _clock + RESPAWN_TIME
	post.fallen = true
	if post.patrol:
		post.vacant = true   # Streifenplatz: nach RESPAWN_TIME darf der nächste Beamte hinauf
	if person == null or not is_instance_valid(person):
		return
	if person.has_meta("ragdoll"):
		return  # Ragdoll (gore.gd): Die Schwerkraft holt sie herunter, und ihr Root folgt dem Rumpf
	if person.has_meta("dissolving"):
		return  # zerfällt stehend zu Staub (Molecular Dissolver): kein Sturz, der Körper verschwindet ohnehin
	if person.global_position.y <= post.ground + 0.5:
		return
	var fall := Fall.new()
	fall.person = person
	fall.ground = post.ground
	fall.drift = post.outward * FALL_DRIFT
	fall.drift_time = FALL_DRIFT_TIME
	_falls.append(fall)


## Stürze weiterrechnen. Die Höhe wird RELATIV verändert (nicht gesetzt): Das Wegrutschen aus knock_down()
## läuft die ersten 0,4 s als Tween auf derselben Position weiter, und zwei Schreiber auf denselben Wert
## würden einander überfahren. Waagerecht trägt es ihn nur FALL_DRIFT_TIME lang nach draußen – so weit, wie
## der Bodenstrahl vorher gemessen hat, und keinen Meter weiter.
func _update_falls(delta: float) -> void:
	for i in range(_falls.size() - 1, -1, -1):
		var fall: Fall = _falls[i]
		var person = fall.person
		if person == null or not is_instance_valid(person):
			_falls.remove_at(i)
			continue
		fall.speed = minf(fall.speed + FALL_GRAVITY * delta, FALL_MAX_SPEED)
		var step := fall.speed * delta
		var pos: Vector3 = person.global_position
		if pos.y - step <= fall.ground:
			person.global_position = Vector3(pos.x, fall.ground, pos.z)
			_falls.remove_at(i)
			continue
		var side := Vector3.ZERO
		if fall.drift_time > 0.0:
			side = fall.drift * minf(delta, fall.drift_time)
			fall.drift_time -= delta
		person.global_position = pos + side - Vector3(0.0, step, 0.0)
