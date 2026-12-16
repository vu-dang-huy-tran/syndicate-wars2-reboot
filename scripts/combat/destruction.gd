extends Node3D
## destruction.gd – Zerstörbare Stadt.
##   Gebäude nehmen nur durch Explosionen Schaden (Raketen, Sprengladungen, Stolperdraht, Atombombe,
##   Satellitenschlag, explodierende Autos) – Kugeln, Laser und Flammen können sie nicht zerstören.
##   Mit wachsendem Schaden: Ruß, erlöschende Fenster, glühende Risse und brennende Fenster (facade.gdshader,
##   Instanz-Parameter damage), Staub und Brocken an den Einschlagstellen, Brände mit Rauchfahnen und
##   herabbröckelnde Trümmer. Bei 0 stürzt das Gebäude ein – ohne Explosion: es bebt, sackt in sich zusammen,
##   Staubwalzen rollen durch die Straße, zurück bleibt ein qualmender Schutthaufen. Türme auf einem
##   eingestürzten Sockel fallen mit; wer darunter steht, wird verschüttet.
##   Autos qualmen und brennen, wenn sie beschädigt sind. Zerstört bleibt ein ausgebranntes Wrack liegen, das
##   den Verkehr blockiert, bis es abgeschleppt wird (versinkt).
##   Figuren, die durch Feuer oder Explosionen sterben, verkohlen.
##   Straßenobjekte (Kisten, Tonnen, Laternen, Bäume, Automaten, Werbung …) verwaltet props.gd.
## STRUKTUREN sind das zweite Register neben den Häusern: Wahrzeichen-Körper, Kühltürme, Schornsteine,
##   Mauern, Masten, Pfeiler, Tore – alles, was als eigener Körper in der Stadt steht und weder Haus noch
##   Straßenobjekt ist. Sie nehmen Schaden von ALLEM (Kugeln, Laser, Lanze, Graviton, Keule, Flammen,
##   Explosionen) und zerfallen in zwei Klassen: "Bruch" stürzt ein wie ein Haus, "Ruine" bleibt stehen und
##   brennt aus (siehe STRUCTURE_RUINS).
## FASSADENBRAND: Flammen rußen Häuser ein und zünden Autos an, statt sie nur zu beschädigen (fire_cone).
## ORIGINAL-OBJEKTE (Bibliothek swars_objects.gd, vom Missionseditor aufgestellt, city_edits): Die großen laufen als
##   Struktur (_register_library) mit eigenem Zerstörbild je Klasse – Einsturz an Ort und Stelle, Absturz (erhöht
##   oder getragen), Zerspringen (Glas und Bildschirme; hohe Schilder kippen um), Explodieren, Ausbrennen. Brücken und
##   Decks schalten beim Wegbrechen ihre eigene Navigation ab (CityNavigation.kill_deck), und was darauf stand, fällt.
##   Die kleinen (Zäune, Poller, Kisten) gehören props.gd.
## TRAGPFEILER (Nutzer 2026-10-20: „im Keller vier Pfeiler … sprengt man einen, stürzt das Gebäude in die Richtung, wo der
##   Pfeiler gesprengt wurde. Einstürzende Gebäude können Objekte innen und außen töten“): Jedes Haus mit Keller trägt in B1
##   vier Betonpfeiler, einen je Seite (Daten und Bild: building_interiors / pillar_kit). Hier liegt nur die WIRKUNG: Eine
##   Explosion im Keller beschädigt sie (_pillar_blast), ein zerstörter Pfeiler lässt das Haus nach 1,5 s Knarzen
##   (_creak) zu SEINER Seite stürzen (topple_building) – kippend, geneigt oder als schräg sackender Block. Wer drin ist,
##   stirbt und wird begraben (_entomb), wer draußen in der Fallbahn steht, ebenso (_crush_fall_zone).
##   JEDE WAFFE (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören, es bruacht nur länger als explossives“): Kugel,
##   Strahl, Flamme und Klinge kommen über pillar_hit (combat._hit_pillar), der Ionen-Impuls über pillar_blast – derselbe
##   Bruch, derselbe Sturz, nur langsamer (Faktoren Config.PILLAR_WEAPON_FACTOR / PILLAR_ION_FACTOR).

signal building_collapsed(position: Vector3)
## Ein Tragpfeiler im Keller ist zerstört. body = Körper des Hauses, side = Weltachse der Pfeilerseite (= Fallrichtung),
## at = Fuß des Pfeilers. Gefeuert im Bild der Explosion (bzw. des brechenden Treffers, pillar_hit), VOR dem Knarzen.
signal pillar_destroyed(body: Node3D, side: Vector3, at: Vector3)
## Eine Struktur ist hin – eingestürzt (Bruch) oder ausgebrannt (Ruine). Gleiche Nutzlast wie
## building_collapsed, damit die Fahndung beide gleich behandeln kann.
signal structure_destroyed(position: Vector3)

const Config = preload("res://scripts/config.gd")
const BuildingCollapse = preload("res://scripts/combat/building_collapse.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const WreckSparks = preload("res://scripts/vehicles/wreck_sparks.gd")
const TrafficScript = preload("res://scripts/vehicles/traffic.gd")
const VehicleBuilder = preload("res://scripts/vehicles/vehicle_builder.gd")
## Insassen-Büsten (Paket G2 des Glas-Plans): beim Wrack weg, Kabine aus – vor dem Verkohlen (_on_car_wrecked)
const CarOccupants = preload("res://scripts/vehicles/car_occupants.gd")
const FACADE_SHADER := preload("res://shaders/facade.gdshader")
const CHARRED_SHADER := preload("res://shaders/charred.gdshader")
const Props = preload("res://scripts/combat/props.gd")
const Marks = preload("res://scripts/combat/marks.gd")
## Multiplayer Stufe 0 (2026-11-17): Opferlisten mit den Agenten ALLER Trupps
const Squads = preload("res://scripts/net/squads.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")   # Multiplayer Stufe 3 (2026-11-18): Wagen-/Wrack-IDs (CAR_STATE)

const HEALTH_BASE := 180.0
const HEALTH_PER_M3 := 0.1
const HEALTH_MIN := 260.0
const HEALTH_MAX := 1500.0
const FIRE_BELOW := 0.6             # ab diesem Rest-Anteil fangen Einschlagstellen Feuer
const ROOF_FIRE_BELOW := 0.3        # ab hier brennt auch das Dach
const DEBRIS_BELOW := 0.4           # ab hier bröckeln Trümmer von der Fassade
const MAX_FIRES_PER_BUILDING := 4
const MAX_FIRES := 30
const BUILDING_FIRE_TIME := 90.0    # so lange brennt ein Gebäude, das nicht einstürzt
const COLLAPSE_SHAKE_TIME := 1.2
const COLLAPSE_TIME := 3.8
## STROMAUSFALL beim Einsturz (_power_fail): so viele zufällige Stromkreise (dazu einer für die Fenster), so viele
## Funkenschläge höchstens je Haus, und so lange wartet der Ruß auf der Fassade, damit man die Fenster flackern sieht.
const POWER_CIRCUITS_MAX := 3
const POWER_SPARKS := 3
const POWER_FAIL_DAMAGE_DELAY := 0.8
## Shader, die selbst leuchten: verschwinden (durchscheinend/additiv) oder werden zum schwarzen Schirm
const GLOW_HIDE := ["hologram", "holo_projection", "holo_figure", "light_beam", "fx_additive", "sky_write_beam",
	"interior_cone", "clone_holo", "holo_dancer", "holo_dancer_hair",
	"light_pool_streak",   # Lichtlache mit Spur (material_library.light_pool): als ShaderMaterial nur am Namen erkennbar
	"led_wall_spill"]      # Lichtzunge unter der Riesenwand (advertising_builder._mega_spill)
const GLOW_DARK := ["video_screen", "wanted_screen", "interior_screen", "ad_poster", "holo_billboard", "status_led",
	"bulb_string", "landmark_casino_neon", "landmark_cinema_screen"]
const CRUSH_MARGIN := 1.2           # so weit neben der Grundfläche wird man noch verschüttet
const RUBBLE_FIRE_TIME := 40.0
const CAR_SMOKE_BELOW := 0.6
## EINSTÜRZE ÜBER FRAMES VERTEILEN. Gemessen: Der Sprengradius einer Atombombe (19,2 m) trifft ACHT Gebäude,
## und `explosion()` ließ sie alle im SELBEN Frame einstürzen – 24 bis 32 ms je Stück, hintereinander,
## zusammen 193 bis 232 ms. Das ist der Ruckler. Rechnen muss man dieselbe Arbeit trotzdem; sie darf nur
## nicht in einen Frame fallen. Deshalb gehen Einstürze und ihre teuersten Einzelschritte in eine
## Warteschlange, die je Frame DEFER_PER_FRAME Stück abarbeitet.
## Das sieht nicht nur nicht schlechter aus, sondern BESSER: Acht Häuser, die versetzt zusammenbrechen,
## lesen sich als Kette; acht, die gleichzeitig fallen, als Schnittfehler.
## ZEITBUDGET statt festem Takt. Mit "ein Posten je Frame" zog sich eine Kette aus elf Einstürzen über
## dreißig Frames, obwohl die meisten Posten (Navigation, Abmeldung) nur ein bis zwei Millisekunden kosten.
## Mit einem Budget laufen billige Posten zu mehreren in einem Frame durch, und ein teurer (die Staubwalze)
## belegt ihn allein. 4 ms lassen bei 60 Bildern je Sekunde noch 12 ms für alles andere.
const DEFER_BUDGET_MS := 4.0
## Die ersten beiden Einstürze laufen SOFORT – das Haus, auf das man geworfen hat, soll nicht erst eine
## Zehntelsekunde später reagieren. Erst ab dem dritten wird verteilt.
const COLLAPSE_INSTANT := 2
const CAR_FIRE_BELOW := 0.3
const WRECK_TIME := 28.0
## Wrack-Höhen RELATIV zum Boden darunter (_on_car_wrecked): so hoch liegt es auf, so tief versinkt es beim
## Abschleppen, und so weit sucht der Strahl nach unten (ein Flugwagen schlägt am Boden auf, aber auf Gehweg,
## Platz oder Bucht, nicht zwingend auf der Fahrbahn).
const WRECK_REST := 0.3
const WRECK_SINK := 3.2    # höher als der höchste Wagen (SW-Polizeitransporter 2,57 m) samt Schräglage
const WRECK_GROUND_PROBE := 40.0
## WRACKS MIT MASSEN (scale_plan §4.6, Wagen seit 2026-10-21 gleichmäßig größer): Meta am Wrack = Vector2(halbe Breite,
## halbe Länge), gelesen von traffic (wreck_excess), walker (Fluchtwege), sky_cars (Landeplätze) und der Flugstreife.
## Der Schlüssel ist derselbe wie traffic.WRECK_HALF_META (hier als Text: keine Ladeabhängigkeit zum Verkehr).
const WRECK_HALF_META := "wreck_half"
const WRECK_HALF_FALLBACK := Vector2(1.1, 2.3)
const CHAR_COOL_TIME := 10.0
const SIDES := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
const MAX_BROKEN_PANES := 12        # so viele zerbrochene Scheiben zeigt der Fassaden-Shader je Gebäude
const PANE_BREAK_DAMAGE := 25.0     # ab diesem Treffer zerspringt eine Scheibe sofort (sonst beim zweiten)
## NACH EINEM EINSTURZ WIRD DIE NAVIGATION NICHT NEU GERECHNET – die alten Wege bleiben stehen.
## GEMESSEN (navbench.gd, 2026-09-23): Eine eingestürzte Grundfläche aus der Navigation zu nehmen heisst,
## eine Region der WELT-Karte anzufassen, und Godot gleicht dabei die ganze Karte ab: **5,2 bis 5,5
## Sekunden Standbild**. Und zwar unabhängig davon, WIE VIEL man ändert – eine Zuweisung, die kein
## einziges Polygon ändert (2197 -> 2197), kostet genauso viel wie neunzehn abgemeldete Häuser. Es gibt
## also nichts "kleiner zu rechnen".
## Was sonst noch geprüft und verworfen wurde:
##   - Bündeln (alle Flächen in einem Zug): senkte 16 Standbilder auf 1, aber das eine blieb bei 5,2 s.
##   - Hintergrund-Thread: `use_async_iterations` gibt es auf NavigationRegion3D in 4.7.2 gar nicht, und
##     `map_set_use_async_iterations` auf der Karte liess sie 150 Bilder lang tot sein (closest_point
##     lieferte (0,0,0)) und machte die Bildzeiten schlechter.
##   - Die 181 Blockregionen zu EINER verschmelzen: 5268 -> 4876 ms, also 7 %. Nicht die Regionenzahl
##     treibt den Preis, sondern die Polygonmenge der Karte (15.631 davon allein der Gehweg).
## Der Preis dafür: Wege führen weiter durch die Grundfläche. Das fällt wenig auf, weil der Schutthaufen
## eine Kollision hat (Figuren laufen dagegen und schieben sich daran entlang) und weil der Grundriss seit
## dem Stadtbau ohnehin aus dem Gehweg-Netz ausgestanzt ist – dort führt also nur noch der Türdurchgang
## hinein, nicht die halbe Strasse.
const FALLING_CHUNKS := 26         # so viele Fassadenbrocken stürzen beim Einsturz herab
const GRAVITY := 22.0

# ==============================================================================
#  ORIGINAL-OBJEKTE (Bibliothek) – siehe _register_library
# ==============================================================================
## NEUPLANUNG nach dem Wegbrechen eines Decks: Nur Figuren, deren AKTUELLER Weg wirklich über das Deck führt, planen
## neu (je 0,7 bis 1 ms) – höchstens SWO_REPATH_PER_FRAME je Bild, und höchstens SWO_REPATH_CHECKS Wege werden je Bild
## geprüft. Alle anderen verlieren das tote Bit beim nächsten move_to von selbst. Der Rest wartet ein Bild.
const SWO_REPATH_PER_FRAME := 4
const SWO_REPATH_CHECKS := 48
## So weit über der Oberkante zählt noch als "steht darauf" (Figuren auf einem Deck, Kisten auf einem Dach).
const SWO_HEADROOM := 3.0
## ABSTURZ: kurzes Zittern (s), dann freier Fall mit GRAVITY und eine zufällige Neigung (Grad). 7,1 m Brücke: 0,8 s.
const SWO_FALL_SHAKE := 0.25
const SWO_FALL_TILT := Vector2(6.0, 18.0)
## Hohe Schilder und Billboards kippen nach dem Zerspringen um: Winkel (Grad) und Dauer.
const SWO_TOPPLE_DEG := Vector2(80.0, 88.0)
const SWO_TOPPLE_TIME := 1.2
## Ab diesem Schaden flackern Bildschirme und springen (swars_object.gdshaderinc) – die Schwelle wird immer gezeigt,
## auch wenn der Schritt kleiner als SWO_DAMAGE_STEP ist.
const SWO_SHATTER_AT := 0.5
## Der Instanz-Parameter swo_damage wird erst ab dieser Änderung neu gesetzt: Eine Minigun trifft 17-mal je Sekunde,
## und jeder Aufruf geht an alle Meshes des Objekts.
const SWO_DAMAGE_STEP := 0.05
const SWO_EXPLODE_DELAY := 0.12
## Zweite Stufe nach dem Zerspringen (Absturz, Umkippen) und der Absturz getragener Objekte: so viel später – als
## Folge lesbar, nicht als zweiter Treffer im selben Bild.
const SWO_STAGE_DELAY := 0.35
## So viele Original-Objekte reißt ein einstürzendes Haus höchstens mit (der Einsturz ist schon der teuerste Moment).
const SWO_HOUSE_CRUSH_MAX := 8

# ==============================================================================
#  STRUKTUREN – Wahrzeichen, Technik, Mauern (zweites Register neben den Häusern)
# ==============================================================================
## AUFNAHMEREGEL. Struktur ist jeder StaticBody3D unter der Gehweg- UND der Fahrbahn-Navigation, der
##   (a) nicht schon als Haus im Register steht,
##   (b) mindestens ein SICHTBARES Mesh mitbringt und
##   (c) nicht props.gd gehört.
## Zu (b): tower.gd legt SyndikatTurmSchaft1..4 als reine Kollisionsquader an und schaltet danach jedes
## Mesh darunter auf unsichtbar. Ohne diese Bedingung stünden nach vier Einstürzen Schutthaufen in 6, 19,
## 31 und 40 m Höhe frei in der Luft.
## Zu (c): Ein Objekt mit zwei Gesundheiten ist ein Fehler. props.gd sammelt über diese Gruppen ein – die
## sechs alten, die beiden neuen des Objekt-Umbaus und die losen Original-Objekte (Körper = Bild, props.add_loose_node).
const PROP_GROUPS := ["props", "props_clutter", "clutter", "street_lights", "trees", "ad_columns",
	"vending_machines", "holo_projectors", "sky_ads", "props_loose"]
## KEIN BODEN. Gehwegplatten und Fahrbahn sind die einzigen Körper der Stadt auf LAYER_GROUND – das ist der
## billigste und der sicherste Filter (ein Namensvergleich liefe an jedem neuen Plattennamen vorbei).
## Dazu die Höhenschwelle für den flachen Rest: Beckenränder (0,09 m), Trittsteine (0,06 m), Pagodenstufen
## (0,3 m) und der unsichtbare Teichkern des Parks (0,36 m) sind Boden und Markierung, kein Objekt.
const MIN_STRUCTURE_HEIGHT := 0.6
## ZWEI KLASSEN. "Ruine" ist die Ausnahme und steht deshalb namentlich hier; alles andere ist "Bruch" und
## stürzt ein. WARUM Ruinen: Der Einsturz-Pfad senkt einen achsparallelen Quader in den Boden. Bei einem
## Hyperboloid, einer Arena-Schüssel oder einer fünfstöckigen Pagode liest sich das als Fehler, nicht als
## Zerstörung. Und diese Bauten sind begehbare Spielorte samt Garnison (das Hideout ist die Basis): wer sie
## versenkt, nimmt dem Spiel einen Schauplatz und begräbt jeden, der gerade drinsteht.
## Die Namen sind Präfixe – PagodeStock1..5 und PoliceKeep sind je mehrere Körper eines Bauwerks.
const STRUCTURE_RUINS := ["SyndikatTurmCore", "ArenaBowl", "HoloPalast", "PoliceHQCore", "PoliceKeep",
	"PoliceDeck", "PolicePortalPier", "BarracksCore", "BarracksButtress", "HideoutCore", "TempleStairBlock",
	"PagodeStock", "PagodeSockel"]
## LEBENSPUNKTE aus dem HÜLLVOLUMEN (AABB), nicht aus box.mesh.size wie bei den Häusern: LandmarkKit
## .solid_cylinder legt gar kein BoxMesh an (Tanks, Masten, Schornsteine, Kühlturm-Becken, Fässer) – über den
## Box-Weg fielen 21 Körpersorten durch. Häuser rechnen mit 0,1 je m³, ein Haus ist aber hohl und hat Etagen;
## ein Kühlturmmantel, eine Reaktortrommel oder eine Betonmauer ist massiv – darum das Dreieinhalbfache.
const STRUCT_HEALTH_BASE := 120.0
const STRUCT_HEALTH_PER_M3 := 0.35
## UNTERGRENZE 240: Die leichteste Dauerwaffe (Uzi, 7 Schaden je 0,11 s = 64 je Sekunde) braucht damit
## 3,8 Sekunden Dauerfeuer für das kleinste Teil, die Minigun 2,4. Tiefer wäre ein Torpfosten mit der Pistole
## in anderthalb Sekunden weg – und eine Kühlturmwand entsprechend "in Sekunden".
const STRUCT_HEALTH_MIN := 240.0
## OBERGRENZE 1800: etwas über dem Haus-Deckel (1500), weil Beton und Panzerung massiver sind als Etagen –
## aber nicht mehr. Der Raketenwerfer trägt 8 Schuss zu je 110 Schaden; bei 1800 sind schon 16 Volltreffer
## nötig, darüber wäre ein Wahrzeichen praktisch unzerstörbar.
const STRUCT_HEALTH_MAX := 1800.0
## Ruinen halten das Anderthalbfache aus: Sie sind Spielorte mit Garnison (Polizei-HQ, Kaserne, Hideout) und
## sollen ein Feuergefecht überstehen. Teuer ist das nicht – eine Ruine stürzt nie ein, ihre Lebenspunkte
## steuern nur, ab wann sie verkohlt dasteht.
const RUIN_HEALTH_FACTOR := 1.5
## Ab diesem Schadensanteil fängt eine Struktur an zu verkohlen. Darunter bleibt es bei Funken und
## Brandflecken: Ein Wahrzeichen, das schon nach dem ersten Streifschuss schwarze Flächen bekommt, sieht
## nicht beschädigt aus, sondern schlecht gebaut.
const STRUCT_CHAR_BEGIN := 0.35
## Höchstens so viel der Meshes verkohlt VOR der Zerstörung (bei 0 Lebenspunkten sind es alle).
## charred.gdshader hat keine eigene Zeichnung – eine vollflächig verkohlte Arena ist eine tote Fläche.
const STRUCT_CHAR_SHARE := 0.6
## Brandflecken je Struktur. Sparsam, weil Marks.scorch_mark denselben Vorrat benutzt wie die
## Einschusslöcher (marks.gd MAX_HOLES = 500) und beim Überlauf das ÄLTESTE Decal aus der Stadt wirft:
## großflächiger Ruß per Decal löscht die Einschusslöcher aller anderen Schauplätze.
const STRUCT_MARKS_MAX := 6
const STRUCT_MARK_MS := 400          # und höchstens alle 0,4 s ein Treffer-Effekt (Vorbild props HIT_EFFECT_MS)
const MAX_FIRES_PER_STRUCTURE := 2

# ==============================================================================
#  FASSADENBRAND – Flammen rußen ein, sie legen nicht um
# ==============================================================================
## ZWEI KONTEN AUF EINEM PARAMETER. Explosionsschaden und Brandruß schreiben denselben Instanz-Parameter
## "damage" des Fassaden-Shaders. Wer beide unabhängig hineinschreibt, blendet den jeweils anderen weg: Der
## nächste Raketentreffer löschte den Ruß, der nächste Flammenstoß den Explosionsschaden. Darum führt
## b.soot ein EIGENES Konto, und _damage_target() zeigt dem Shader das Maximum aus beiden.
## DECKEL 0,55, gerechnet aus facade.gdshader: ~69 % erloschene Fenster (step(cell_rand, 0,55*1,25)),
## ~10 % brennende Fenster (step(1 - (0,55-0,3)*0,4, fire_rand)) und dunkle Risse ohne Glühen
## (smoothstep(0,45, 0,9, 0,55) = 0,22). Das liest sich als ausgebranntes Haus. Über 0,6 sähe ein
## kerngesundes Haus aus wie kurz vor dem Einsturz.
const BURN_SOOT_MAX := 0.55
## Wie schnell der Ruß wächst, bezogen auf die Lebenspunkte des Ziels. Ohne Verstärkung käme ein voller
## Flammenwerfer-Tank (120 Auslösungen à 8,25 Schaden, rund 18 Sekunden) an einem mittleren Haus nicht
## einmal auf ein Drittel Ruß. Mit 4,0 ist eine Fassade nach rund 3,3 Sekunden Dauerfeuer voll eingerußt.
const BURN_SOOT_RATE := 4.0
## DROSSEL JE ZIEL. Der Flammenwerfer löst im Dauerfeuer alle 0,15 s aus, mehrere Schützen entsprechend
## öfter. Je Treffer einen _show_damage-Tween zu starten ist genau der Tween-Stau, der in der
## Building-Klasse dokumentiert ist (81 -> 560 gleichzeitige Tweens, Bildzeit 26 -> 50 ms).
const BURN_TICK_MS := 250
## So viele Bauwerke fasst EIN Flammenstoß höchstens an. In einer 6 m breiten Straße erwischt der Kegel
## regelmäßig beide Fassaden und den Turm auf dem Sockel dahinter; ohne Deckel stünde nach ein paar
## Sekunden die halbe Straße in Flammen.
const BURN_CONE_MAX := 3
const MAX_BURN_FIRES_PER_BUILDING := 2
const BURN_FIRE_TIME := 25.0        # Fassadenfeuer sind klein und kurz (ein Gebäudebrand brennt 90 s)
## Fassadenfeuer bekommen KEIN eigenes Licht: Fx deckelt Brände mit Licht bei 10, und die zehn Plätze
## gehören den großen Bränden. Ein Flammenwerfer, der eine Straße abfährt, belegte sie sonst allein.
const BURN_FIRE_LIGHT := false
## Flammen auf eine STRUKTUR sind echter Schaden statt Ruß – eine Betonmauer hat keinen Fassaden-Shader, in
## dem Ruß sichtbar würde, und ein Mast, der unter dem Flammenwerfer umknickt, ist richtig. Der Faktor
## gleicht die Drossel aus: ausgelöst wird alle 0,15 s, durchgelassen alle 0,25 s (0,25/0,15 = 1,7).
const FLAME_STRUCT_FACTOR := 1.7
## So lange brennt ein durch Flammen angezündetes Auto. NICHT unendlich wie das Motorfeuer aus
## _on_car_damaged (das gehört dort zum Wrack): Ein Auto, das die Flammen überlebt, soll nicht bis zum
## Ende der Mission weiterbrennen.
const CAR_BURN_TIME := 22.0

# ==============================================================================
#  TRAGPFEILER UND GERICHTETER EINSTURZ (Nutzer 2026-10-20)
# ==============================================================================
## VOLLER SCHADEN AN EINEM PFEILER nur über explosion() mit push_loose = true – also Sprengladung (160), Remote Explosive (150),
## Stolperdraht (120), Rakete (110), Granate, platzende Tanks/Trafos und die Atombombe. Der Ionen-Impuls (push_loose = false)
## ist eine Entladung: Er kommt gedämpft über pillar_blast (Config.PILLAR_ION_FACTOR), Kugeln, Strahlen, Feuer und Klinge
## stark gedämpft über pillar_hit (Config.PILLAR_WEAPON_FACTOR – „es braucht nur länger als Sprengstoff“). Bis PILLAR_CONTACT voller
## Schaden, dann linear bis 0 bei PILLAR_REACH (gemessen ab der Pfeileroberfläche, 3D). Bei 100 Lebenspunkten heißt das:
## Sprengladung zerstört bis 3,3 m, Remote bis 3,1 m (angeheftet immer), Stolperdraht bis 2,3 m, Rakete bis 1,9 m – eine
## Rakete aus 3 m macht 76 Schaden (beschädigt), die zweite zerstört.
const PILLAR_CONTACT := 1.5
const PILLAR_REACH := 6.3
## Zustandszahlen gespiegelt aus pillar_kit.gd (INTACT 0, DAMAGED 1, DESTROYED 2) – bewusst NICHT vorgeladen: destruction
## spricht building_interiors untypisiert an und soll nicht an dessen Baukasten hängen.
const PILLAR_DESTROYED := 2
## So lange knarzt das Haus nach dem Bruch, bevor es stürzt: Stromausfall, ansteigendes Grollen, Staubstöße und Brocken an
## der Fassade der Fallseite. Lang genug, dass man es kommen sieht, kurz genug, dass niemand mehr hinauskommt.
const PILLAR_CREAK_TIME := 1.5
const PILLAR_CREAK_BURSTS := [0.15, 0.6, 1.1]   # Staubstöße am Fuß der Fallseite (s nach dem Bruch)
## Block-Ersatz (Haus zu klein für Pakete oder schon drei Paket-Einstürze im Gang): kippt um die Fußkante der Fallseite
## um so viele Grad (±15 %) und sackt dabei weg.
const PILLAR_BLOCK_TILT := 16.0
## FALLZONE: Wer im Rechteck vor der Fassade in Fallrichtung steht (vom Boden bis FALL_BAND darüber), stirbt; Autos werden
## zerquetscht, Straßenobjekte begraben. Häuser in der Zone nehmen FALL_HOUSE_DAMAGE (bricht die Kette nach den üblichen
## Regeln), Strukturen FALL_STRUCT_DAMAGE.
const FALL_BAND := 8.0
const FALL_HOUSE_DAMAGE := 900.0
const FALL_STRUCT_DAMAGE := 400.0
## SCHUTTSAUM beim Losbrechen eines Hauses statt der starren CRUSH_MARGIN 1,2 m: 8 % der Höhe, 2 bis 4 m – vom Kiosk
## bis zum Turm. Strukturen behalten CRUSH_MARGIN.
const DEBRIS_PER_HEIGHT := 0.08
const DEBRIS_MARGIN := Vector2(2.0, 4.0)
## So weit sucht _runway_length höchstens nach einem Nachbarn (m) – mehr braucht kein Kippen.
const RUNWAY_MAX := 60.0
## Getöteter Einsturz-Insasse: sicher tot, auch mit Brustpanzer (agent.apply_damage skaliert nur unter max_health).
const ENTOMB_DAMAGE := 1000.0

## Letzte Fallzone (Welt-AABB) – nur für Tests (ug_pillar_driver.gd).
var last_fall_zone := AABB()

## RASTER FÜR HÄUSER UND STRUKTUREN. explosion() lief bisher über alle 1765 Einträge und kopierte sie dabei
## je Aufruf, _chain() je Einsturz noch einmal linear. Mit den Strukturen kommen mehrere hundert Einträge
## dazu. CELL 18 m: Die Grundflächen sind 8 bis 25 m breit, der Blockabstand ist 66 m – damit liegt ein Haus
## in ein bis vier Zellen, und ein Raketenradius (4,5 m) fragt vier Zellen ab. Die 8 m von props.gd wären
## für Gebäude zu fein: Jedes Haus stünde dann in neun Zellen.
const CELL := 18.0

class Building:
	var body: StaticBody3D
	var base: Vector3              # Mitte der Grundfläche (Weltkoordinaten)
	var size: Vector3              # Breite, Gesamthöhe (mit Aufbau), Tiefe
	var roof_y := 0.0              # Oberkante des Hauptkörpers (ohne Aufbau)
	var health := 0.0
	var max_health := 0.0
	var damage_shown := 0.0
	var facade: Material
	var geometry: Array[MeshInstance3D] = []
	var fires: Array[Node3D] = []
	var roof_fire := false
	var podium: Building           # Sockel, auf dem dieser Turm steht
	var on_top: Array[Building] = []
	var debris_timer := 0.0
	var collapsed := false
	## Der Einsturz ist beschlossen, läuft aber noch in der Warteschlange (siehe _queue_collapse). Solange
	## das gilt, nimmt das Gebäude keinen weiteren Schaden mehr an und wird nicht erneut eingereiht.
	var collapsing := false
	## Wie stark dieses Gebäude beim Einsturz seine Nachbarn anreißt. 1 = der ursprüngliche Einsturz,
	## ein mitgerissenes Gebäude erbt nur noch einen Bruchteil davon (Config.COLLAPSE_CHAIN_DECAY).
	var chain_power := 1.0
	## Laufende Schadens-Blende. Gemerkt, um sie beim nächsten Treffer ABZUBRECHEN: _show_damage wird aus
	## _damage_building, _collapse UND _chain gerufen, in einer Kettenreaktion also mehrfach je Gebäude.
	## Ohne Abbruch laufen die Tweens nebeneinander weiter und schreiben alle jedes Bild über b.geometry.
	## Gemessen bei einer Atombombe mit 19 Einstürzen: 81 -> 560 gleichzeitige Tweens, Bildzeit 26 -> 50 ms.
	var damage_tween: Tween
	var pane_hits := {}              # Scheibe -> Anzahl Treffer
	var broken: Array[Vector3] = []  # Trefferpunkte zerbrochener Scheiben (für den Shader)
	## RUSS-KONTO des Fassadenbrandes, getrennt von health. Flammen dürfen ein Haus einrußen, aber niemals
	## einstürzen lassen: _damage_building stürzt bei ratio <= 0 ein und zündet ab ratio < FIRE_BELOW von
	## selbst – ein Flammenwerfer, der Substanz abträgt, legt mit etwas Geduld die ganze Stadt um.
	var soot := 0.0
	var burn_ms := 0                 # letzter Flammenstoß auf dieses Haus (Drossel, siehe BURN_TICK_MS)
	var burn_fires := 0              # davon gesetzte Fassadenfeuer (MAX_BURN_FIRES_PER_BUILDING)
	## Rasterzellen, in denen dieser Eintrag steht – zum Austragen beim Einsturz, ohne alle Zellen zu suchen.
	var cells: Array[Vector2i] = []
	## Steht in _damaged. Als Merker statt _damaged.has(): has() ist eine lineare Suche und lief bei JEDEM
	## einzelnen Treffer (Minigun: 17 Treffer je Sekunde und Schütze).
	var listed := false
	## GERICHTETER EINSTURZ (Tragpfeiler, topple_building): Weltachse, zu der das Haus fällt; ZERO = gewohnter Einsturz.
	## Ein Turm auf dem Sockel erbt sie (_collapse).
	var topple_dir := Vector3.ZERO
	## Schon im Knarzen erledigt (_creak) – _collapse macht es nicht noch einmal: Stromausfall und langes Grollen.
	var powered_down := false
	var rumbled := false
	## building_collapsed ist schon gemeldet (beim Aufschlag in der Fallzone) – _finish_collapse meldet nicht zweimal.
	var announced := false
	## Versatz des Schutthaufens gegen die Grundfläche (geneigter Einsturz: der Stapel liegt zur Fallseite hin).
	var rubble_shift := Vector3.ZERO
	## Multiplayer Stufe 3 (2026-11-18): Aufbau-Index (Reihenfolge in _scan_buildings, auf beiden Rechnern gleich) – die
	## Ereignisse BLD_HIT/FIRE/COLLAPSE/GLASS nennen das Haus so. -1 = später entstanden, kein Ereignis.
	var nid := -1


## Zweites Register neben den Häusern: alles, was als eigener Körper in der Stadt steht und weder Haus noch
## Straßenobjekt ist – Wahrzeichen-Körper, Kühltürme, Schornsteine, Mauern, Masten, Pfeiler, Tore.
## BEWUSST EINE EIGENE KLASSE und kein Building: Strukturen haben keine Fassade (b.geometry bliebe leer,
## _collect_facades nimmt nur facade.gdshader an), keinen Innenraum, keine Scheiben und keine
## Sockel-Verkettung. Sie unter die Häuser zu mischen hieße, die Sockel-Doppelschleife von _scan_buildings
## über 2500 Einträge laufen zu lassen und jede Fassaden-Stelle mit Ausnahmen zu durchsetzen.
class Struct:
	var body: StaticBody3D
	var base: Vector3              # Mitte der Grundfläche der Hülle (Weltkoordinaten)
	var size: Vector3              # Hülle (AABB): Breite, Höhe, Tiefe
	var health := 0.0
	var max_health := 0.0
	var ruin := false              # true = bleibt stehen und brennt aus, false = stürzt ein
	var destroyed := false
	var collapsing := false        # Einsturz beschlossen, liegt noch in der Warteschlange
	var shown := 0.0               # zuletzt gezeigter Schadensanteil (_show_char blendet nur nach oben)
	var charred := 0               # so viele Meshes sind schon getauscht
	var meshes: Array[MeshInstance3D] = []
	## Das ursprüngliche material_override je Mesh, in derselben Reihenfolge wie meshes. _char() merkt sich
	## nichts und ist deshalb ein Einweg-Tausch – für ein Wahrzeichen, das einen Streifschuss abbekommt,
	## wäre das das Ende seiner Lichtsignatur. Die MATERIALIEN selbst werden nicht angefasst: sie kommen aus
	## den Caches (material_library, landmark_kit) und gehören der ganzen Stadt.
	var originals: Array[Material] = []
	var fires: Array[Node3D] = []
	var marks := 0                 # gesetzte Brandflecken (STRUCT_MARKS_MAX)
	var mark_ms := 0               # letzter Treffer-Effekt (STRUCT_MARK_MS)
	var burn_ms := 0               # letzter Flammenstoß (BURN_TICK_MS)
	var cells: Array[Vector2i] = []
	## --- ORIGINAL-OBJEKTE (library = true, siehe _register_library). Die Werte kommen aus dem Meta "swo" der
	## Objektwurzel (city_edits); die alten Strukturen behalten die Vorgaben (ground_y = bottom_y = Fuß).
	var library := false
	var mover: Node3D                      # was sich beim Einsturz bewegt: die ganze Objektwurzel (Meshes UND Körper)
	var bodies: Array[StaticBody3D] = []   # "Collision" und "Deck" – beide führen über _by_struct hierher
	var mode := ""                         # collapse | ruin | shatter | explode (Meta "smash")
	var deck := -1                         # Deck-Index in CityNavigation, -1 = nicht begehbar
	var ground_y := 0.0                    # Boden unter der Grundfläche: dort landet der Schutt
	var bottom_y := 0.0                    # Welt-y des Objektursprungs (Unterkante)
	var elevated := false                  # schwebt ohne Träger über dem Boden (Hochbrücke): stürzt ab
	var forced_fall := false               # sein Träger ist weg (Reiter, einstürzendes Haus): stürzt ab
	var released := false                  # Körper aus, Deck aus, Aufliegendes fällt (_release, genau einmal)
	var riders: Array = []                 # Strukturen, die auf diesem Objekt stehen (Meta "on")
	var spared: Array = []                 # Figuren, die beim Lösen darauf standen: fallen, statt verschüttet zu werden
	var last_dir := Vector3.ZERO           # waagerechte Richtung des letzten Treffers (Kipprichtung)
	var explode := Vector2.ZERO            # Radius, Schaden der eigenen Explosion (mode "explode")
	var glass := false                     # nur Glas: nach dem Zerspringen ein leerer Rahmen ohne Kollision
	var damage_shown := 0.0                # zuletzt gesetzter Instanz-Parameter swo_damage
	var spec := {}                         # das Meta "swo" (Größe, Kategorie, Träger ...)
	var blast := false                     # der letzte Treffer war eine Explosion (Scherben fliegen weiter)
	var sinking := false                   # Einsturz oder Absturz läuft – gegen doppelte Tweens
	var announced := false                 # structure_destroyed ist gemeldet: ein Wrack, das später abstürzt, meldet nicht zweimal
	## Vom Missionsskript versteckt (spawn "script" / REMOVE, mission_objects.gd über set_struct_hidden): nimmt keinen
	## Schaden, steht in keinem Rasterfeld, wird von keinem Einsturz mitgerissen.
	var hidden := false
	## Multiplayer Stufe 3 (2026-11-18): Aufbau-Index (_register_structure/_register_library_struct in setup), -1 = später
	## angemeldet (kein Ereignis). net_ms: letzter gemeldeter Treffer (STR_HIT höchstens 4 Hz je Struktur).
	var nid := -1
	var net_ms := -1000
	# EIN REGELWERK (E-R) (2026-11-23), G8: das Versus-Feld „unzerstörbar“ ist gelöscht – die Spielfeldmauer der freien Karte wird
	# in allen Modi gar nicht erst aufgenommen (_scan_structure_parent, Einzelspieler-Fix 2026-11-22)

var _buildings: Array[Building] = []
var _piece_collapses := 0    # so viele Einstürze in Paketen laufen gerade (Config.COLLAPSE_PIECES_MAX_ACTIVE)
var _by_body := {}   # StaticBody3D -> Building
var _surface_images := {}  # Fassaden-Material -> Bild der Oberflächentextur (Glas-Kanal)
var _damaged: Array[Building] = []
## Aufgeschobene Arbeit, je Frame DEFER_PER_FRAME Einträge (siehe dort). Es ist bewusst EINE Schlange für
## alles: Einstürze, Staubwalzen, Navigation und Innenraum-Abmeldung liegen darin gemischt, damit nie zwei
## teure Posten im selben Frame landen, egal aus welcher Quelle sie kommen.
var _deferred: Array[Callable] = []
var _dead_mats := {}                  # instance_id eines Leuchtmaterials -> seine ausgeschaltete Fassung (_dead_material)
var _dead_screen: StandardMaterial3D  # schwarzer Schirm für ausgefallene Shader-Leuchtflächen
## Wie viele Einstürze DIESER Explosion noch sofort fallen dürfen (siehe COLLAPSE_INSTANT). Der Zähler und
## nicht die Länge der Warteschlange: In der liegen auch Staub, Navigation und Panik, die nichts darüber
## sagen, wie viele Häuser gerade einstürzen.
var _instant_left := 0
## In WELCHEM Bild die Explosion war. Ohne das behielt _instant_left seinen Rest bis zur nächsten
## Explosion: Löste ein Wurf nur einen Sofort-Einsturz aus, lief der nächste KETTEN-Einsturz ein bis zwei
## Sekunden später immer noch sofort und damit am Zeitbudget vorbei. Sofort soll nur, was im Bild des
## Einschlags fällt – danach ist Verteilen genau der Sinn der Warteschlange.
var _instant_frame := -1
## SCHEIBEN EIN BILD SPÄTER (Ruckler 2026-11-16, Messlauf mit Stoppuhren im Speicher): _shatter_windows kostete im Bild der
## Explosion 0,7–0,8 ms je getroffener Fassade (15 Scheibenproben, bis zu fünf Brüche mit Shader-Werten, Splittern und Ton).
## explosion() merkt sie nur vor; _process arbeitet sie ab dem NÄCHSTEN Bild ab – destruction läuft im Baum nach combat,
## im selben Bild wäre nichts gewonnen. Gleiche Scheiben, gleiche Splitter, gleicher Ton; je Bild ein Haus, nach drei
## Bildern der Rest. Je Eintrag [Bildnummer, Building, Trefferpunkt, Normale, Radius].
var _late_shatter: Array = []
var _shatter_late := false
var props: Props  # zerstörbare Straßenobjekte
var _interiors
var _navigation
var _traffic
var _crowd
var _squad
var _sfx
var _charred := ShaderMaterial.new()
var _concrete: Array[StandardMaterial3D] = []
var _rebar := StandardMaterial3D.new()
var _chunk_mesh := BoxMesh.new()
var _rumble_ms := 0          # letzter Bebenstoß (gemeinsam für alle Einstürze)
var _rumble_peak := 0.0      # stärkster Beitrag im laufenden Zeitfenster
var _rumble_at := Vector3.ZERO
var _bar_mesh := CylinderMesh.new()
var _falling: Array[Dictionary] = []  # herabstürzende Fassadenbrocken {node, velocity, spin, ground}
var _fire_total := 0
var _structures: Array[Struct] = []
## Körper -> Struktur. structure_of() liegt im heißesten Pfad des Spiels (jeder Schuss, jeder Strahl fragt
## hier an), darum ein Wörterbuch und KEIN Lauf über die Elternkette wie bei _building_of.
var _by_struct := {}
var _grid_houses := {}    # Vector2i -> Array (Building), siehe CELL
var _grid_structs := {}   # Vector2i -> Array (Struct)
## Original-Objekte: Missions-id -> Struct (library_struct, Reiter). Bleibt auch nach der Zerstörung stehen.
var _by_mission := {}
## Figuren, deren Weg über ein weggebrochenes Deck führen könnte: [Figur, Deck-Index oder Prüf-Callable, Bit]
## (_queue_repath, queue_repath)
var _repath: Array = []

## MULTIPLAYER STUFE 3 (2026-11-18, VERTRAG mp3 Abschnitt 3/4/9.6). net_bus: beim Host der EventHost (BUS setzt ihn), sonst null –
## jeder Haken ist EINE Prüfung `if net_bus != null` in einer Ereignis-Funktion. net_puppet: beim Mitspieler true – dann tötet,
## erschreckt, verkettet und meldet hier nichts; Zerstörung kommt nur über die net_*-Darstellungen (Host entscheidet).
var net_bus = null
var net_puppet := false
var _nid_open := false        # nur während setup: Strukturen bekommen ihren Aufbau-Index
var _nid_bld := 0             # so viele Häuser haben einen Aufbau-Index
var _nid_str := 0             # ... und so viele Strukturen
var _net_bld: Array = []      # nid -> Building (erst beim ersten net_counts/net_*-Aufruf gebaut, nur im Mehrspieler)
var _net_str: Array = []      # nid -> Struct
var _net_quiet := false       # QUIET-Endzustand läuft: Einsturz-/Glastöne schweigen


func _init() -> void:
	name = "Destruction"


## Turm und Sockel verweisen aufeinander – ohne Aufräumen bleiben sie (samt Fassaden-Materialien) im Speicher.
func _exit_tree() -> void:
	for b in _buildings:
		b.on_top.clear()
		b.podium = null
		b.cells.clear()
	_buildings.clear()
	_damaged.clear()
	# Strukturen halten ihre Meshes und deren Ursprungsmaterialien – ohne Aufräumen bleibt die Kette
	# Körper -> Eintrag -> Mesh -> Material im Speicher hängen, genau wie bei Turm und Sockel.
	for s in _structures:
		s.meshes.clear()
		s.originals.clear()
		s.fires.clear()
		s.cells.clear()
	# Original-Objekte stehen auch nach der Zerstörung noch in _by_mission (Wracks, Tests) – Reiter und Figuren lösen
	for s: Struct in _by_mission.values():
		s.riders.clear()
		s.spared.clear()
		s.meshes.clear()
		s.bodies.clear()
	_structures.clear()
	_by_struct.clear()
	_by_mission.clear()
	_repath.clear()
	_grid_houses.clear()
	_grid_structs.clear()
	_net_bld.clear()   # Multiplayer Stufe 3 (2026-11-18)
	_net_str.clear()


func setup(root: Node3D, navigation, interiors, traffic, crowd, squad, sound_effects) -> void:
	_interiors = interiors
	_navigation = navigation
	_traffic = traffic
	_crowd = crowd
	_squad = squad
	_sfx = sound_effects
	_charred.shader = CHARRED_SHADER
	for shade: Color in [Color(0.11, 0.105, 0.1), Color(0.075, 0.07, 0.068), Color(0.14, 0.125, 0.11)]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = shade
		mat.roughness = 1.0
		_concrete.append(mat)
	_rebar.albedo_color = Color(0.22, 0.1, 0.05)
	_rebar.roughness = 0.7
	_rebar.metallic = 0.6
	_bar_mesh.top_radius = 0.04
	_bar_mesh.bottom_radius = 0.04
	_bar_mesh.height = 1.0
	_bar_mesh.radial_segments = 4
	_bar_mesh.rings = 1
	_nid_open = true   # Multiplayer Stufe 3 (2026-11-18): Aufbau-Indizes nur in diesem Abschnitt (Building.nid/Struct.nid)
	_scan_buildings(navigation.sidewalks)
	_nid_bld = _buildings.size()
	# NACH den Häusern: "ist das schon ein Haus?" bleibt damit eine Nachfrage im Wörterbuch (_by_body).
	_scan_structures()
	# Original-Objekte der Mission (city_edits) – NACH den alten Strukturen, VOR props: Die kleinen meldet props.setup
	# selbst an (Gruppen "props" und "props_loose"), hier landen nur die mit route "struct".
	_register_library(root.get_tree())
	_nid_open = false
	props = Props.new()
	add_child(props)
	props.setup(root.get_tree(), sound_effects, _charred)
	# Rückweg für explodierende Straßenobjekte (Tanks, Fässer): props.gd löst die Druckwelle über uns aus.
	# Abgesichert, weil props.gd und destruction.gd getrennt umgebaut werden – fehlt das Feld, platzt ein
	# Tank eben ohne Druckwelle, statt den ganzen Stadtaufbau mit einem Zugriffsfehler abzubrechen.
	if "destruction" in props:
		props.destruction = self
	traffic.car_damaged.connect(_on_car_damaged)
	traffic.car_wrecked.connect(_on_car_wrecked)
	_prewarm()


# ==============================================================================
#  ÖFFENTLICH
# ==============================================================================

## Explosion bei pos: beschädigt Gebäude und Strukturen in Reichweite (Abfall zum Rand) und knickt
## Laternen um.
## ÜBER DAS RASTER statt über alle 1765 Einträge. Die frühere Vollkopie (_buildings.duplicate()) war KEIN
## Versehen: _damage_building kann über _queue_collapse synchron _finish_collapse auslösen, und das ruft
## _buildings.erase() – wer ohne Kopie iteriert, läuft über ein Array, das sich unter ihm ändert.
## _nearby_houses liefert ohnehin eine frische Liste, der Schutz bleibt also erhalten; die Arbeit fällt
## von 1765 Einträgen auf die paar im Umkreis.
## FAHRER-PANIK (traffic.scare): Trafo, Tank, Generator und Treibstofftank platzen über props.gd direkt hier,
## ohne combat._alarm – ohne diesen Aufruf führe der Verkehr seelenruhig durch den Feuerball. combat.gd reicht
## scare_cars = false herein, weil sein eigenes _alarm die Fahrer ohnehin mit größerem Radius erschreckt.
## push_loose = false: keine Druckwelle für den losen Straßenmüll (props.gd) – der Ionen-Impuls ist eine Entladung.
## TRAGPFEILER ZUERST (_pillar_blast): Bricht einer, ist sein Haus ab hier `collapsing` und nimmt aus derselben Explosion
## keinen Fassadenschaden mehr – sonst könnte es im selben Bild noch gewöhnlich (ungerichtet) einstürzen.
## DURCHGÄNGE gleich danach, mit derselben Pforte (_passage_blast): Kiosks, Tunnelmünder, Tunnelstücke und Brücken.
func explosion(pos: Vector3, radius: float, damage: float, scare_cars := true, push_loose := true) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Mitspieler – Schaden entscheidet der Host (BLD_HIT/STR_HIT/PROP_DESTROY)
	_instant_left = COLLAPSE_INSTANT
	_instant_frame = Engine.get_process_frames()
	if push_loose:
		_pillar_blast(pos, radius, damage)
		_passage_blast(pos, radius, damage)
	if scare_cars and _traffic != null:
		_traffic.scare(pos, radius * Config.CAR_PANIC_RADIUS_FACTOR)
	_shatter_late = true   # Ruckler 2026-11-16: Scheiben zerspringen ab dem nächsten Bild (_run_late_shatter)
	for b: Building in _nearby_houses(pos, radius):
		if b.collapsed or b.collapsing:
			continue
		var hit := _closest_point(b.base, b.size, pos)
		var distance := hit.distance_to(pos)
		if distance > radius:
			continue
		_damage_building(b, damage * (1.0 - 0.6 * distance / radius), hit, radius)
	_shatter_late = false
	for s: Struct in _nearby_structs(pos, radius):
		if s.destroyed or s.collapsing:
			continue
		var hit := _closest_point(s.base, s.size, pos)
		var distance := hit.distance_to(pos)
		if distance > radius:
			continue
		var normal := _face_normal(s.base, s.size, hit)
		damage_structure(s, damage * (1.0 - 0.6 * distance / radius), hit, -normal, normal, true)
	props.explosion(pos, radius, damage, push_loose)


# ==============================================================================
#  RASTER (siehe CELL)
# ==============================================================================

## Einen Eintrag in alle Zellen eintragen, die seine Grundfläche berührt. Die Zellen merkt sich der Eintrag
## selbst, damit er sich beim Einsturz austragen kann, ohne die ganze Stadt zu durchsuchen.
func _grid_add(grid: Dictionary, entry, base: Vector3, size: Vector3, cells: Array[Vector2i]) -> void:
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	for cx in range(floori((base.x - hx) / CELL), floori((base.x + hx) / CELL) + 1):
		for cz in range(floori((base.z - hz) / CELL), floori((base.z + hz) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not grid.has(key):
				grid[key] = []
			var bucket: Array = grid[key]
			bucket.append(entry)
			cells.append(key)


func _grid_remove(grid: Dictionary, entry, cells: Array[Vector2i]) -> void:
	for key: Vector2i in cells:
		var bucket: Array = grid.get(key, [])
		bucket.erase(entry)
	cells.clear()


## Häuser, deren Rasterzellen den Bereich um center berühren. Die Doppelten fallen über ein Wörterbuch
## heraus und nicht über result.has(): Ein Haus liegt in bis zu vier Zellen, und ein Satellitenschlag fragt
## Dutzende Zellen ab – mit has() wäre das eine quadratische Suche in der Trefferzahl.
func _nearby_houses(center: Vector3, reach: float) -> Array[Building]:
	var seen := {}
	var result: Array[Building] = []
	for cx in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for cz in range(floori((center.z - reach) / CELL), floori((center.z + reach) / CELL) + 1):
			for b: Building in _grid_houses.get(Vector2i(cx, cz), []):
				if seen.has(b):
					continue
				seen[b] = true
				result.append(b)
	return result


func _nearby_structs(center: Vector3, reach: float) -> Array[Struct]:
	var seen := {}
	var result: Array[Struct] = []
	for cx in range(floori((center.x - reach) / CELL), floori((center.x + reach) / CELL) + 1):
		for cz in range(floori((center.z - reach) / CELL), floori((center.z + reach) / CELL) + 1):
			for s: Struct in _grid_structs.get(Vector2i(cx, cz), []):
				if seen.has(s):
					continue
				seen[s] = true
				result.append(s)
	return result


## Einen Posten aufschieben (siehe DEFER_PER_FRAME). instant = true führt ihn sofort aus – für die ersten
## Einstürze einer Explosion, damit der Einschlag ohne Verzögerung sitzt.
func _defer(work: Callable, instant := false) -> void:
	if instant:
		work.call()
		return
	_deferred.append(work)


## Je Frame höchstens DEFER_PER_FRAME Posten. Ungültig gewordene (das Gebäude ist inzwischen weg) fallen
## still heraus, ohne den Platz des Frames zu verbrauchen.
func _run_deferred() -> void:
	if not _repath.is_empty():
		_drain_repath()
	if _deferred.is_empty():
		return
	var started := Time.get_ticks_usec()
	while not _deferred.is_empty():
		var work: Callable = _deferred.pop_front()
		if not work.is_valid():
			continue
		work.call()
		# NACH dem ersten Posten prüfen, nicht davor: Sonst käme in einem Frame, der ohnehin schon knapp
		# ist, gar keiner mehr dran und die Schlange liefe nie leer.
		if (Time.get_ticks_usec() - started) / 1000.0 >= DEFER_BUDGET_MS:
			return


## Durch Feuer oder Explosion gestorbene Figur verkohlt (glimmt nach und qualmt kurz).
func char_body(walker: Node3D) -> void:
	if not is_instance_valid(walker) or walker.has_meta("charred"):
		return
	_char(walker, CHAR_COOL_TIME)
	var smoke := Fx.smoke_plume(walker, Vector3.UP * 0.3, 0.3, Color(0.1, 0.1, 0.1))
	var tween := smoke.create_tween()
	tween.tween_interval(6.0)
	tween.tween_callback(func() -> void: Fx.extinguish(smoke))


## Nächstes Straßenobjekt entlang eines Schusses: {"distance", "point", "prop"} oder leer.
func trace_props(from: Vector3, dir: Vector3, max_dist: float, see_box := AABB()) -> Dictionary:
	return props.trace(from, dir, max_dist, see_box)


## effect = false: kein eigener Treffer-Effekt (Funken/Glas/Staub – Holzspäne bleiben), weil die Kugel ihren Einschlag selbst
## mitbringt (combat._bullet_impact -> impacts.gd). Sonst kämen zwei Effekte übereinander.
func damage_prop(prop, amount: float, point: Vector3, dir: Vector3, effect := true) -> void:
	props.damage(prop, amount, point, dir, false, true, effect)


## Physik-Körper -> Straßenobjekt (props.prop_of). Für Treffer, die der runde Trefferzylinder verfehlt: Die Zäune und
## Mauerstücke der Original-Objekte sind dünn, dort entscheidet der Körper, den der Physikstrahl traf (combat._trace).
## null, wenn es keins ist oder es schon zerstört ist.
func prop_of(collider: Object) -> Props.Prop:
	if props == null:
		return null
	return props.prop_of(collider)


## Original-Objekt einer Mission als Struktur (Tests, Werkzeuge) – oder null. Bleibt nach der Zerstörung abrufbar,
## damit sich der Endzustand prüfen lässt.
func library_struct(mission_id: String) -> Struct:
	var s: Struct = _by_mission.get(mission_id)
	return s


## Ein Original-Objekt ist BEWEGT worden (Missionsskript: Tor fährt herunter, mission_objects.gd): Hülle, Rasterzellen,
## Unterkante und Boden neu aus der Wurzel. Hülle, Raster und bottom_y entstehen sonst nur einmal beim Anmelden –
## Explosionen und Flammen träfen das Objekt weiter an der alten Stelle, ein Einsturz begänne dort.
## Ein zerstörtes, einstürzendes oder verstecktes Objekt kommt nicht zurück ins Raster (es war schon heraus).
func refresh_struct(s: Struct) -> void:
	if s == null or not s.library or s.sinking or not is_instance_valid(s.mover):
		return
	var meshes: Array[MeshInstance3D] = []
	for mesh in s.meshes:
		if is_instance_valid(mesh):
			meshes.append(mesh)
	var hull: AABB
	if meshes.is_empty():
		# wie beim Anmelden: Katalogmaße um den Ursprung, gedreht wie das Objekt
		var size := _v3(s.spec.get("size"), s.size)
		var xform := Transform3D(s.mover.global_basis.orthonormalized(), s.mover.global_position)
		hull = xform * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	else:
		hull = _hull_of(meshes)
	_grid_remove(_grid_structs, s, s.cells)
	var center := hull.get_center()
	s.base = Vector3(center.x, hull.position.y, center.z)
	s.size = hull.size
	s.bottom_y = s.mover.global_position.y
	s.ground_y = Terrain.ground_at(s.base.x, s.base.z)
	if not s.destroyed and not s.collapsing and not s.hidden:
		_grid_add(_grid_structs, s, s.base, s.size, s.cells)


## Missionsskript (mission_objects.gd): Objekt versteckt (spawn "script", REMOVE) oder wieder gezeigt. Versteckt nimmt es
## keinen Schaden (damage_structure), steht in keinem Rasterfeld (Explosion, Flammenkegel) und wird von keinem
## einstürzenden Haus oder Träger mitgerissen. Seine Körper schaltet der Aufrufer selbst ab.
func set_struct_hidden(s: Struct, hidden: bool) -> void:
	if s == null or s.hidden == hidden:
		return
	s.hidden = hidden
	if hidden:
		_grid_remove(_grid_structs, s, s.cells)
	elif s.library:
		refresh_struct(s)   # trägt sich dabei – an der heutigen Stelle – wieder ins Raster ein
	elif not s.destroyed and not s.collapsing:
		_grid_add(_grid_structs, s, s.base, s.size, s.cells)


## Flammenwerfer-Kegel: Straßenobjekte nehmen Schaden und fangen Feuer (props.gd), Fassaden werden
## eingerußt, Strukturen nehmen Schaden, Autos im Kegel fangen an zu brennen.
## FLAMMEN ZIEHEN HÄUSERN KEINE LEBENSPUNKTE AB. Bei ratio <= 0 stürzt ein Haus ein, und unter FIRE_BELOW
## fängt es zusätzlich von selbst Feuer – ein Flammenwerfer, der Substanz abträgt, legt mit etwas Geduld
## die ganze Stadt um. Er rußt ein, mehr nicht (b.soot, siehe BURN_SOOT_MAX).
## Der Kegel wird genähert: Geprüft wird der nächste Punkt der Hülle zu einem Prüfpunkt MITTEN im Kegel
## (origin + dir * reach * 0,6). Eine echte Kegel-Quader-Prüfung je Bild und Fassade wäre für ein Bild
## Flammenwerfer zu teuer, und die Näherung irrt nur an den Kegelrändern.
func fire_cone(origin: Vector3, dir: Vector3, reach: float, cone_cos: float, amount: float) -> void:
	props.burn_cone(origin, dir, reach, cone_cos, amount)
	var probe := origin + dir * reach * 0.6
	var touched := 0
	for b: Building in _nearby_houses(origin, reach + 2.0):
		if touched >= BURN_CONE_MAX:
			break
		if b.collapsed or b.collapsing:
			continue
		var hit := _closest_point(b.base, b.size, probe)
		if not _in_cone(origin, dir, reach, cone_cos, hit):
			continue
		if _burn_at(b, hit, amount):
			touched += 1
	for s: Struct in _nearby_structs(origin, reach + 2.0):
		if touched >= BURN_CONE_MAX:
			break
		if s.destroyed or s.collapsing:
			continue
		var hit := _closest_point(s.base, s.size, probe)
		if not _in_cone(origin, dir, reach, cone_cos, hit):
			continue
		var now := Time.get_ticks_msec()
		if now - s.burn_ms < BURN_TICK_MS:
			continue
		s.burn_ms = now
		touched += 1
		var normal := _face_normal(s.base, s.size, hit)
		damage_structure(s, amount * FLAME_STRUCT_FACTOR, hit, dir, normal)
	_burn_cars(origin, dir, reach, cone_cos)


## Alter Name des Flammen-Eingangs, damit bestehende Aufrufer nicht brechen – gültig ist fire_cone.
func burn_cone(origin: Vector3, dir: Vector3, reach: float, cone_cos: float, amount: float) -> void:
	fire_cone(origin, dir, reach, cone_cos, amount)


static func _in_cone(origin: Vector3, dir: Vector3, reach: float, cone_cos: float, point: Vector3) -> bool:
	var to := point - origin
	var distance := to.length()
	if distance > reach or distance < 0.01:
		return false
	# 0,95 wie in props.burn_cone: der sichtbare Flammenkegel ist breiter als der gerechnete.
	return to.normalized().dot(dir) >= cone_cos * 0.95


## Ein Flammenstoß auf eine Fassade. Liefert false, wenn die Drossel greift – dann zählt das Ziel nicht
## gegen BURN_CONE_MAX und der Kegel darf stattdessen ein anderes Haus anfassen.
func _burn_at(b: Building, hit: Vector3, amount: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - b.burn_ms < BURN_TICK_MS:
		return false
	b.burn_ms = now
	b.soot = minf(b.soot + amount * BURN_SOOT_RATE / b.max_health, BURN_SOOT_MAX)
	if net_bus != null:
		_net_bld_hit(b, hit, 0.0)   # Multiplayer Stufe 3 (2026-11-18): Ruß (Radius 0 = kein Einschlag)
	_show_damage(b, _damage_target(b))
	if b.soot > BURN_SOOT_MAX * 0.5 and b.burn_fires < MAX_BURN_FIRES_PER_BUILDING and _fire_total < MAX_FIRES:
		b.burn_fires += 1
		var normal := _face_normal(b.base, b.size, hit)
		# Größe und Dauer in derselben Reihenfolge gewürfelt wie vorher (erst Größe, dann Dauer) – nur benannt, für FIRE
		var size := randf_range(0.5, 0.9)
		var life := BURN_FIRE_TIME * randf_range(0.8, 1.2)
		b.fires.append(_spawn_fire(self, hit + normal * 0.4, size, life, false, BURN_FIRE_LIGHT))
		if net_bus != null and b.nid >= 0:
			net_bus.call("fire", 3, b.nid, hit + normal * 0.4, size, life)   # 3 = Fassadenbrand ohne Licht (Erweiterung, NOTIZ)
	return true


## Autos im Flammenkegel fangen Feuer. Bisher konnte ein Auto NUR über Schaden brennen (_on_car_damaged,
## unter 30 % Leben) – der Flammenwerfer hat ein Auto also stumm heruntergeschmolzen, ohne dass eine Flamme
## daran zu sehen war. Den Schaden macht combat.gd im selben Zweig selbst; hier wird nur angezündet.
func _burn_cars(origin: Vector3, dir: Vector3, reach: float, cone_cos: float) -> void:
	for car in _traffic.cars:
		var node: Node3D = car.node
		if not is_instance_valid(node) or node.has_meta("fire"):
			continue
		if not _in_cone(origin, dir, reach + 1.5, cone_cos, node.global_position + Vector3.UP * 0.5):
			continue
		burn_car(car)


## Treffer auf eine Fassade: liegt dort eine Glasscheibe, bekommt sie einen Riss – beim zweiten Treffer oder einem
## starken Schuss zerspringt sie (Scherben, Klirren, dunkles Loch). Liefert false, wenn dort kein Glas ist.
func hit_glass(collider: Object, point: Vector3, normal: Vector3, damage: float) -> bool:
	var b := _building_of(collider)
	if b == null or b.collapsed or absf(normal.y) > 0.5:
		return false
	var pane := _pane_at(collider, point, normal)
	if pane.is_empty():
		return false
	var key: String = pane["key"]
	var hits: int = b.pane_hits.get(key, 0) + 1
	b.pane_hits[key] = hits
	if b.pane_hits.has(key + "_broken"):
		return true  # Scheibe ist schon weg: Schuss geht ins Dunkle
	if hits == 1 and damage < PANE_BREAK_DAMAGE:
		b.pane_hits[key + "_crack"] = Marks.glass_crack(self, point, normal)
	else:
		_break_pane(b, key, point, normal, 18)
		if net_bus != null and b.nid >= 0:
			net_bus.call("glass", b.nid, point, normal, 18)   # Multiplayer Stufe 3 (2026-11-18): nur Kugelscheiben (VERTRAG GLASS)
	return true


## Scheibe (Texturpixel-Raster der Fassade) an einem Punkt – oder leer, wenn dort kein Glas ist.
func _pane_at(collider: Object, point: Vector3, normal: Vector3) -> Dictionary:
	var mesh: MeshInstance3D = _box_of(collider) if collider is Node else null
	if mesh == null or not mesh.material_override is ShaderMaterial:
		return {}
	var mat: ShaderMaterial = mesh.material_override
	if not _surface_images.has(mat):
		var tex = mat.get_shader_parameter("surface_tex")
		_surface_images[mat] = tex.get_image() if tex is Texture2D else null
	var image: Image = _surface_images[mat]
	if image == null:
		return {}
	var uv_scale = mat.get_shader_parameter("uv_scale")
	var scale: float = uv_scale if uv_scale != null else 1.0 / 24.0
	var uv: Vector2
	if absf(normal.x) > 0.5:
		uv = Vector2(point.z * signf(normal.x), -point.y) * scale
	else:
		uv = Vector2(-point.x * signf(normal.z), -point.y) * scale
	var px := uv * 256.0
	var size := image.get_width()
	if image.get_pixel(posmod(floori(px.x), size), posmod(floori(px.y), size)).g <= 0.1:
		return {}
	var pane_size = mat.get_shader_parameter("pane_size")
	var cell: Vector2 = pane_size if pane_size != null else Vector2(32.0, 32.0)
	var pane := Vector2i(floori(px.x / cell.x), floori(px.y / cell.y))
	return {"key": "%s_%d_%d" % [Vector3i(normal.round()), pane.x, pane.y]}


func _break_pane(b: Building, key: String, point: Vector3, normal: Vector3, shards: int) -> void:
	b.pane_hits[key + "_broken"] = true
	var crack = b.pane_hits.get(key + "_crack")
	if crack != null and is_instance_valid(crack):
		crack.queue_free()  # der Riss verschwindet mit der Scheibe
	b.broken.append(point)
	if b.broken.size() > MAX_BROKEN_PANES:
		b.broken.pop_front()
	for mesh in b.geometry:
		if not is_instance_valid(mesh):
			continue
		for i in MAX_BROKEN_PANES:
			var value := Vector4(b.broken[i].x, b.broken[i].y, b.broken[i].z, 1.0) if i < b.broken.size() else Vector4.ZERO
			mesh.set_instance_shader_parameter("broken_%d" % i, value)
	Marks.glass_shards(self, point, normal, shards)
	if _sfx != null and not _net_quiet:   # Multiplayer Stufe 3 (2026-11-18): QUIET-Endzustand ohne Klirren
		_sfx.play_file_at(Config.SFX_GLASS_BREAK_PATH, point, 0.12, -4.0)


## Explosion an einer Fassade: Scheiben rund um den Einschlag zerspringen.
func _shatter_windows(b: Building, hit: Vector3, normal: Vector3, radius: float) -> void:
	if absf(normal.y) > 0.5:
		return
	var tangent := normal.cross(Vector3.UP)
	var count := 0
	for dy: float in [0.0, 3.0, -3.0]:
		for dx: float in [0.0, 1.5, -1.5, 3.0, -3.0]:
			if count >= 5 or Vector2(dx, dy).length() > radius:
				continue
			var spot := hit + tangent * dx + Vector3.UP * dy
			if spot.y < b.base.y + 0.3:
				continue
			var pane := _pane_at(b.body, spot, normal)
			if pane.is_empty() or b.pane_hits.has(pane["key"] + "_broken"):
				continue
			_break_pane(b, pane["key"], spot, normal, 10 if count < 2 else 0)
			count += 1


func _building_of(collider: Object) -> Building:
	var node := collider as Node
	while node != null:
		if _by_body.has(node):
			return _by_body[node]
		node = node.get_parent()
	return null


## Anteil der verbliebenen Lebenspunkte des Gebäudes, zu dem node gehört (1 = unbeschädigt, 0 = eingestürzt).
func building_health(node: Node3D) -> float:
	for b in _buildings:
		if b.body == node:
			return b.health / b.max_health
	return 0.0


# ==============================================================================
#  GEBÄUDE
# ==============================================================================

func _scan_buildings(parent: Node) -> void:
	for child in parent.get_children():
		var child_name := String(child.name)
		if not child is StaticBody3D or not child_name.begins_with("Building") or child_name.ends_with("_Interior"):
			continue
		var box := _box_of(child)
		if box == null:
			continue
		var box_size: Vector3 = box.mesh.size
		var b := Building.new()
		b.body = child
		b.facade = box.material_override
		b.base = child.global_position - Vector3(0.0, box_size.y / 2.0, 0.0)
		b.roof_y = b.base.y + box_size.y
		var height := box_size.y
		var volume := box_size.x * box_size.y * box_size.z
		for part in child.get_children():
			if part is StaticBody3D and String(part.name).ends_with("_Tier"):
				var tier_box := _box_of(part)
				if tier_box != null:
					var tier_size: Vector3 = tier_box.mesh.size
					height += tier_size.y
					volume += tier_size.x * tier_size.y * tier_size.z
		b.size = Vector3(box_size.x, height, box_size.z)
		b.max_health = clampf(HEALTH_BASE + volume * HEALTH_PER_M3, HEALTH_MIN, HEALTH_MAX)
		b.health = b.max_health
		_collect_facades(child, b.geometry)
		if _nid_open:
			b.nid = _buildings.size()   # Multiplayer Stufe 3 (2026-11-18): Aufbau-Reihenfolge
		_buildings.append(b)
		_by_body[child] = b
		_grid_add(_grid_houses, b, b.base, b.size, b.cells)
	# Türme auf Sockeln: fallen mit, wenn der Sockel einstürzt
	for top in _buildings:
		if _base_rise(top.base) < Config.SIDEWALK_HEIGHT + 1.0:
			continue
		for podium in _buildings:
			if podium != top and absf(podium.roof_y - top.base.y) < 0.6 \
					and absf(top.base.x - podium.base.x) < podium.size.x / 2.0 and absf(top.base.z - podium.base.z) < podium.size.z / 2.0:
				podium.on_top.append(top)
				top.podium = podium
				break


static func _box_of(node: Node) -> MeshInstance3D:
	for part in node.get_children():
		if part is MeshInstance3D and part.mesh is BoxMesh:
			return part
	return null


static func _collect_facades(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mat: Material = node.material_override
		if mat is ShaderMaterial and mat.shader != null and mat.shader.resource_path == FACADE_SHADER.resource_path:
			result.append(node)
	for child in node.get_children():
		_collect_facades(child, result)


## Nächster Punkt der Hülle zu pos. Nimmt Grundfläche und Höhe statt eines Eintrags, damit Häuser und
## Strukturen denselben Weg benutzen (eine Struktur ist kein Building).
static func _closest_point(base: Vector3, size: Vector3, pos: Vector3) -> Vector3:
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	return Vector3(clampf(pos.x, base.x - hx, base.x + hx), clampf(pos.y, base.y, base.y + size.y),
		clampf(pos.z, base.z - hz, base.z + hz))


## Normale der Seite, auf der hit liegt.
static func _face_normal(base: Vector3, size: Vector3, hit: Vector3) -> Vector3:
	var local := hit - base
	var to_x := size.x / 2.0 - absf(local.x)
	var to_z := size.z / 2.0 - absf(local.z)
	var to_roof := size.y - local.y
	if to_roof < to_x and to_roof < to_z:
		return Vector3.UP
	if to_x < to_z:
		return Vector3(1.0 if local.x >= 0.0 else -1.0, 0.0, 0.0)
	return Vector3(0.0, 0.0, 1.0 if local.z >= 0.0 else -1.0)


## Einsturz beschließen. Die ersten COLLAPSE_INSTANT einer Explosion fallen sofort, der Rest je Frame
## einer (siehe DEFER_PER_FRAME). Der Merker `collapsing` verhindert, dass ein Gebäude zweimal in die
## Schlange gerät oder in der Wartezeit noch einmal Schaden nimmt.
func _queue_collapse(b: Building) -> void:
	if b.collapsed or b.collapsing:
		return
	b.collapsing = true
	var now := _instant_left > 0 and Engine.get_process_frames() == _instant_frame
	if now:
		_instant_left -= 1
	_defer(_collapse.bind(b), now)


## Einen Einsturz auf später legen (Kettenreaktion, Turm auf eingestürztem Sockel).
func _arm_collapse(b: Building, delay: float) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Kette und Turm auf dem Sockel meldet der Host als eigenes COLLAPSE
	get_tree().create_timer(delay).timeout.connect(_queue_collapse.bind(b))


func _damage_building(b: Building, amount: float, hit: Vector3, radius: float) -> void:
	if b.collapsing:
		return    # steht schon in der Warteschlange – kein zweiter Einschlag, kein zweiter Einsturz
	b.health -= amount
	if net_bus != null:
		_net_bld_hit(b, hit, radius)   # Multiplayer Stufe 3 (2026-11-18): BLD_HIT
	if not b.listed:
		b.listed = true
		_damaged.append(b)
	var normal := _face_normal(b.base, b.size, hit)
	Fx.wall_impact(self, hit, normal, clampf(radius / 3.0, 0.6, 3.0))
	if _shatter_late:
		_late_shatter.append([Engine.get_process_frames(), b, hit, normal, radius])   # Ruckler 2026-11-16, siehe _late_shatter
	else:
		_shatter_windows(b, hit, normal, radius)
	var ratio := maxf(0.0, b.health / b.max_health)
	_show_damage(b, _damage_target(b))
	if ratio <= 0.0:
		_queue_collapse(b)
		return
	if ratio < FIRE_BELOW or amount > b.max_health * 0.3:
		_add_fire(b, hit + normal * 0.4, clampf(radius / 3.5, 0.7, 2.0))
	if ratio < ROOF_FIRE_BELOW and not b.roof_fire:
		b.roof_fire = true
		var roof := b.base + Vector3(randf_range(-0.25, 0.25) * b.size.x, b.size.y + 0.2, randf_range(-0.25, 0.25) * b.size.z)
		_add_fire(b, roof, clampf(minf(b.size.x, b.size.z) / 5.0, 1.2, 2.5), true)


## Was der Fassaden-Shader zeigen soll: das Maximum aus Kampfschaden und Brandruß. EIN Sollwert aus beiden
## Konten – beide schreiben denselben Instanz-Parameter "damage", und wer sie unabhängig setzt, blendet den
## jeweils anderen weg (siehe BURN_SOOT_MAX).
func _damage_target(b: Building) -> float:
	return maxf(clampf(1.0 - b.health / b.max_health, 0.0, 1.0), b.soot)


## Ruß, Risse und Fensterbrände weich auf den neuen Schadenswert überblenden.
## delay: so lange bleibt der bisherige Stand stehen (Einsturz: erst flackern die Fenster, dann kommt der Ruß).
func _show_damage(b: Building, target: float, delay := 0.0) -> void:
	if b.damage_tween != null and b.damage_tween.is_valid():
		b.damage_tween.kill()   # der vorige Stand ist überholt – sonst blenden mehrere gleichzeitig
	var tween := create_tween()
	b.damage_tween = tween
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_method(func(v: float) -> void:
		b.damage_shown = v
		for mesh in b.geometry:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter("damage", v), b.damage_shown, target, 0.6)


func _add_fire(b: Building, pos: Vector3, size: float, force := false) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Mitspieler – Brände kommen als FIRE (net_fire), mit der Dauer des Hosts
	_prune(b.fires)
	if not force and (b.fires.size() >= MAX_FIRES_PER_BUILDING or _fire_total >= MAX_FIRES):
		return
	for fire in b.fires:
		if fire.global_position.distance_to(pos) < 2.5:
			return  # brennt dort schon
	var life := BUILDING_FIRE_TIME * randf_range(0.8, 1.2)   # benannt für FIRE, derselbe Würfel an derselben Stelle
	b.fires.append(_spawn_fire(self, pos, size, life))
	if net_bus != null and b.nid >= 0:
		net_bus.call("fire", 1, b.nid, pos, size, life)   # Multiplayer Stufe 3 (2026-11-18)


## with_light ist neu und steht AM ENDE, damit alle bestehenden Aufrufer gültig bleiben. Brände mit eigenem
## Licht sind bei Fx hart gedeckelt (zehn Stück); die vielen kleinen Fassaden- und Strukturfeuer dürfen
## diese Plätze nicht wegnehmen.
func _spawn_fire(parent: Node3D, pos: Vector3, size: float, life: float, local := false,
		with_light := true) -> Node3D:
	var fire := Fx.fire(parent, pos, size, life, with_light, local)
	_fire_total += 1
	fire.tree_exiting.connect(func() -> void: _fire_total -= 1)
	return fire


static func _prune(nodes: Array[Node3D]) -> void:
	for i in range(nodes.size() - 1, -1, -1):
		if not is_instance_valid(nodes[i]) or nodes[i].is_queued_for_deletion():
			nodes.remove_at(i)


## Vorgemerkte Scheiben einer Explosion zerspringen lassen (Ruckler 2026-11-16, siehe _late_shatter): nie im Bild des
## Vormerkens, je Bild ein Haus, wer drei Bilder wartet, in jedem Fall. Ein inzwischen eingestürztes Haus entfällt.
func _run_late_shatter() -> void:
	var frame := Engine.get_process_frames()
	var done := 0
	while not _late_shatter.is_empty():
		var waited := frame - int(_late_shatter[0][0])
		if waited <= 0 or (done > 0 and waited < 3):
			break
		var item: Array = _late_shatter.pop_front()
		done += 1
		var b: Building = item[1]
		if b != null and not b.collapsed and is_instance_valid(b.body):
			_shatter_windows(b, item[2], item[3], float(item[4]))


## Stark beschädigte Gebäude bröckeln: immer wieder lösen sich Brocken und Staub von der Fassade.
func _process(delta: float) -> void:
	if not _late_shatter.is_empty():
		_run_late_shatter()   # Ruckler 2026-11-16: Scheiben der Explosion des vorigen Bilds
	_run_deferred()
	_update_falling(delta)
	# RÜCKWÄRTS UND MIT AUSTRAGEN. Die Liste wuchs bisher nur: eingetragen bei jedem Treffer, ausgetragen
	# allein in _finish_collapse. Ein Flammenwerfer, der beim Durchlaufen einer Straße dreißig Fassaden
	# anrußt, hing damit dreißig Einträge DAUERHAFT in diese Schleife, die jedes Bild läuft. Gebröckelt
	# wird erst unter DEBRIS_BELOW – wer wieder getroffen wird, trägt sich in _damage_building neu ein.
	for i in range(_damaged.size() - 1, -1, -1):
		var b: Building = _damaged[i]
		if b.collapsed:
			continue    # _finish_collapse räumt den Eintrag am Ende des Sturzes weg
		if b.health / b.max_health >= DEBRIS_BELOW:
			b.listed = false
			_damaged.remove_at(i)
			continue
		b.debris_timer -= delta
		if b.debris_timer > 0.0:
			continue
		b.debris_timer = randf_range(1.0, 3.0) * (0.4 + 1.5 * b.health / b.max_health)
		var normal: Vector3 = SIDES.pick_random()
		var tangent := normal.cross(Vector3.UP)
		var half_depth := absf(normal.x) * b.size.x / 2.0 + absf(normal.z) * b.size.z / 2.0
		var half_width := absf(tangent.x) * b.size.x / 2.0 + absf(tangent.z) * b.size.z / 2.0
		var point := b.base + normal * half_depth + tangent * randf_range(-half_width, half_width) \
			+ Vector3.UP * minf(b.roof_y - b.base.y, b.size.y) * randf_range(0.4, 0.95)
		Fx.wall_impact(self, point, normal, 0.45)


# ==============================================================================
#  EINSTURZ
# ==============================================================================

## GEWICHT EINES EINSTURZES 0..1 nach dem Rauminhalt (Config.COLLAPSE_SMALL_VOLUME / _BIG_VOLUME): Es entscheidet, ob das lange Grollen
## überhaupt läuft, wie laut Grollen und Aufprall sind und wie stark die Kamera bebt. Eine Imbissbude stürzt leise, ein Turm mit vollem Getöse.
static func collapse_weight(size: Vector3) -> float:
	return clampf(inverse_lerp(Config.COLLAPSE_SMALL_VOLUME, Config.COLLAPSE_BIG_VOLUME, size.x * size.y * size.z), 0.0, 1.0)


## Kamerabeben-Faktor zu einem Gewicht: 1,0 bei großen Einstürzen, Config.COLLAPSE_SMALL_GAIN bei winzigen.
static func collapse_gain(weight: float) -> float:
	return lerpf(Config.COLLAPSE_SMALL_GAIN, 1.0, weight)


## Das lange Grollen des Sturzes – NUR bei einem großen Einsturz (Gewicht ab Config.COLLAPSE_RUMBLE_MIN), dann so laut, wie er schwer ist.
func _collapse_rumble_sfx(at: Vector3, weight: float, db_offset := 0.0) -> void:
	if _sfx == null or weight < Config.COLLAPSE_RUMBLE_MIN or _net_quiet:   # _net_quiet: Multiplayer Stufe 3 (QUIET-Endzustand)
		return
	_sfx.play_file_at(Config.SFX_BUILDING_COLLAPSE, at, 0.04,
		Config.SFX_COLLAPSE_DB + db_offset + lerpf(Config.COLLAPSE_RUMBLE_QUIET_DB, 0.0, weight))


## Aufprall: auch ein kleines Haus kracht, aber leise – ein winziger Einsturz um COLLAPSE_IMPACT_QUIET_DB leiser als ein großer.
func _collapse_impact_sfx(at: Vector3, weight: float, db_offset := 0.0) -> void:
	if _sfx == null or _net_quiet:   # _net_quiet: Multiplayer Stufe 3 (QUIET-Endzustand)
		return
	_sfx.play_file_at(Config.SFX_BUILDING_COLLAPSE_END, at, 0.04,
		Config.SFX_COLLAPSE_DB + db_offset + lerpf(Config.COLLAPSE_IMPACT_QUIET_DB, 0.0, weight))


## Kein Knall: das Gebäude bebt, Lichter erlöschen, dann sackt es beschleunigt in sich zusammen und kippt
## leicht. Staubwalzen und herabprasselnde Brocken verdecken den Boden. Am Ende bleibt ein Schutthaufen.
func _collapse(b: Building) -> void:
	if b.collapsed:
		return
	b.collapsed = true
	b.health = 0.0
	# Nach dem Knarzen sind die Fenster schon aus – der Ruß braucht nicht mehr auf das Flackern zu warten
	_show_damage(b, 1.0, 0.0 if b.powered_down else POWER_FAIL_DAMAGE_DELAY)
	# ABMELDUNG BEI DEN INNENRÄUMEN erst beim Losbrechen (_crush -> _entomb): Bis dahin steht das Haus, und wer drin ist,
	# stirbt mit ihm (Nutzer 2026-10-20: „Einstürzende Gebäude können Objekte innen und außen töten“ – die frühere Rettung
	# vor die Tür entfällt). Die Einstürze einer Kette sind über ihr Beben gestaffelt, der Posten fällt nie gebündelt an.
	var body_ref := b.body
	# Kabel und Wäscheleinen, die an diesem Haus hängen, reißen (world/street_wires_net.gd)
	if is_instance_valid(body_ref):
		var body_id := body_ref.get_instance_id()
		_defer(func() -> void:
			get_tree().call_group("street_wires", "cut_house", body_id))
	for top in b.on_top:
		# Ein Turm auf dem Sockel fällt in dieselbe Richtung wie sein Sockel (als eigenes Haus, mit eigener Fallzone)
		if b.topple_dir != Vector3.ZERO and top.topple_dir == Vector3.ZERO:
			top.topple_dir = b.topple_dir
		_arm_collapse(top, 0.35)
	_chain(b)

	var body := b.body
	var start := body.position
	var ground := _rubble_level(b)
	var depth := b.base.y - ground + b.size.y + 0.5
	# Das Grollen läuft über den ganzen Sturz – nur bei einem GROSSEN Haus (collapse_weight); der Aufprall kommt in _finish_collapse dazu.
	var weight := collapse_weight(b.size)
	var gain := collapse_gain(weight)
	if not b.rumbled:
		_collapse_rumble_sfx(b.base, weight)
		b.rumbled = true
	# GROSSE Häuser stürzen in Paketen ein (building_collapse.gd); null = der alte Block-Einsturz weiter unten
	var pieces: BuildingCollapse = _try_pieces(b, ground, weight)
	if net_bus != null:
		_net_collapse_sent(b, pieces)   # Multiplayer Stufe 3 (2026-11-18): COLLAPSE mit der gewählten Art
	if not b.powered_down:
		_power_down(pieces if pieces != null else body, true)
		b.powered_down = true
	elif pieces != null:
		pieces.windows_off()   # die Pakete haben den Fensterkreis mitten im Flackern kopiert
	if pieces == null:
		_set_gi_off(body)  # bewegte Geometrie würde die Globalbeleuchtung ständig neu berechnen lassen
	# PANIK der Umstehenden im nächsten freien Frame: eine lineare Suche über alle 660 Passanten, gemessen
	# 0,5 bis 5,4 ms. Ein Frame Verzögerung sieht niemand – das Haus bebt zu diesem Zeitpunkt erst.
	# Die Fahrer im selben Umkreis fliehen mit (traffic.scare), im selben verschobenen Aufruf.
	var panic_at := b.base
	if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Panik und Fahrerflucht nur beim Host
		_defer(func() -> void:
			for person in _crowd.pedestrians:
				if not person.is_dead and person.global_position.distance_to(panic_at) < 35.0:
					person.panic(panic_at, 8.0)
			if _traffic != null:
				_traffic.scare(panic_at, 35.0))

	# STAUBWALZEN ebenfalls: mit 7 bis 8,8 ms der teuerste Einzelposten eines Einsturzes (260 Ballen, jeder
	# mit eigenem Material und eigenem Tween). Sie setzen ohnehin erst ein, wenn das Haus zu sacken beginnt.
	var dust_at := Vector3(b.base.x, ground, b.base.z)
	var dust_size := Vector2(b.size.x, b.size.z)
	var dust_height := b.base.y - ground + b.size.y
	var dust_time: float = pieces.duration if pieces != null else COLLAPSE_SHAKE_TIME + COLLAPSE_TIME
	# Gerichteter Einsturz: Die Wolke rückt um die halbe Fallweite zur Fallseite – dort liegt, was herunterkommt
	var block_reach := 0.0
	if b.topple_dir != Vector3.ZERO:
		block_reach = clampf(dust_height * sin(deg_to_rad(PILLAR_BLOCK_TILT)) + 2.0, 2.0, 6.0)
		dust_at += b.topple_dir * ((pieces.fall_reach if pieces != null else block_reach) * 0.5)
		if pieces == null:
			dust_time = COLLAPSE_SHAKE_TIME * 0.4 + COLLAPSE_TIME
	_defer(func() -> void:
		Fx.collapse_dust(self, dust_at, dust_size, dust_height, dust_time))
	if pieces != null:
		pieces.finished.connect(_finish_collapse.bind(b))
		pieces.begin()
		return
	if b.topple_dir != Vector3.ZERO:
		_topple_block(b, ground, depth, gain)
		return
	var tilt_axis := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var tilt := deg_to_rad(randf_range(3.0, 8.0))
	var tween := body.create_tween()
	var rumble := [0]  # Zeitpunkt des letzten Bebens (Array, damit die Lambdas darauf schreiben können)
	# 1) Beben: Das Haus zittert, die Kamera zittert mit – leise, aber von Anfang an
	tween.tween_method(func(t: float) -> void:
		body.position = start + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.15 * t
		_rumble(b.base, lerpf(Config.COLLAPSE_SHAKE_TREMBLE.x, Config.COLLAPSE_SHAKE_TREMBLE.y, t) * gain, rumble),
		0.3, 1.0, COLLAPSE_SHAKE_TIME)
	tween.tween_callback(_crush.bind(b))
	# 2) Einsturz: beschleunigt nach unten, leicht kippend; von der Dachkante brechen Fassadenbrocken ab
	var spawned := [0]
	tween.tween_method(func(t: float) -> void:
		var jitter := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.2 * (1.0 - t)
		body.position = start + Vector3.DOWN * depth * t * t + jitter
		body.basis = Basis(tilt_axis, tilt * t)
		# ... und während es fällt, wird das Beben stärker (es beschleunigt ja auch)
		_rumble(b.base, lerpf(Config.COLLAPSE_SHAKE_FALL.x, Config.COLLAPSE_SHAKE_FALL.y, t) * gain, rumble)
		while spawned[0] < int(FALLING_CHUNKS * minf(1.0, t * 1.4)):
			spawned[0] += 1
			_break_off_chunk(b, body.global_position.y + (b.roof_y - b.base.y) / 2.0, ground), 0.0, 1.0, COLLAPSE_TIME)
	tween.tween_callback(_finish_collapse.bind(b))


## BLOCK-ERSATZ DES GERICHTETEN EINSTURZES (Haus zu klein für Pakete, oder schon COLLAPSE_PIECES_MAX_ACTIVE im Gang): Der
## ganze Körper kippt um die FUSSKANTE der Fallseite (Achse UP × dir, PILLAR_BLOCK_TILT ±15 %) und sackt dabei weg. Das
## Beben ist kurz (0,4 × COLLAPSE_SHAKE_TIME) – das Knarzen lief schon. Bei 45 % des Sturzes trifft er die Fallzone.
## Alles in GLOBALEN Koordinaten: Der Drehpunkt liegt auf der Fassade, nicht in der Körpermitte.
func _topple_block(b: Building, ground: float, depth: float, gain: float) -> void:
	var body := b.body
	var dir := b.topple_dir
	var start_xf := body.global_transform
	var half_along := absf(dir.x) * b.size.x / 2.0 + absf(dir.z) * b.size.z / 2.0
	var hinge := Vector3(b.base.x, b.base.y, b.base.z) + dir * half_along
	var axis := Vector3.UP.cross(dir).normalized()   # positive Drehung neigt die Oberseite zu dir
	var tilt := deg_to_rad(PILLAR_BLOCK_TILT * randf_range(0.85, 1.15))
	var reach := clampf((b.base.y - ground + b.size.y) * sin(tilt) + 2.0, 2.0, 6.0)
	var shake := COLLAPSE_SHAKE_TIME * 0.4
	var tween := body.create_tween()
	var rumble := [0]
	tween.tween_method(func(t: float) -> void:
		body.global_position = start_xf.origin + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.15 * t
		_rumble(b.base, lerpf(Config.COLLAPSE_SHAKE_TREMBLE.x, Config.COLLAPSE_SHAKE_TREMBLE.y, t) * gain, rumble),
		0.3, 1.0, shake)
	tween.tween_callback(_crush.bind(b))
	var spawned := [0]
	var zone_done := [false]
	tween.tween_method(func(t: float) -> void:
		# Neigung zuerst (sie läuft der Stauchung voraus und ist bei 60 % fast ganz da), Absacken beschleunigt
		var lean := 1.0 - pow(1.0 - minf(t * 1.6, 1.0), 2.0)
		var rot := Basis(axis, tilt * lean)
		var sink := Vector3.DOWN * depth * t * t
		body.global_transform = Transform3D(rot * start_xf.basis, hinge + rot * (start_xf.origin - hinge) + sink)
		_rumble(b.base, lerpf(Config.COLLAPSE_SHAKE_FALL.x, Config.COLLAPSE_SHAKE_FALL.y, t) * gain, rumble)
		while spawned[0] < int(FALLING_CHUNKS * minf(1.0, t * 1.4)):
			spawned[0] += 1
			_break_off_chunk_at(b.base, b.size, b.facade, body.global_position.y + (b.roof_y - b.base.y) / 2.0, ground,
				dir if randf() < 0.6 else Vector3.ZERO)
		if not zone_done[0] and t >= 0.45:
			zone_done[0] = true
			_crush_fall_zone(b, dir, reach), 0.0, 1.0, COLLAPSE_TIME)
	tween.tween_callback(_finish_collapse.bind(b))


## Den Einsturz des Hauses in Pakete zerlegen (building_collapse.gd). null, wenn er klein ist, schon drei laufen, die Fassade keinen
## Stückmodus kennt oder der Schalter aus ist – dann stürzt das Haus wie bisher als Block ein. Das Haus bleibt in dem Fall unverändert.
func _try_pieces(b: Building, ground: float, weight: float) -> BuildingCollapse:
	if not Config.COLLAPSE_PIECES or weight < Config.COLLAPSE_PIECES_MIN_WEIGHT or _piece_collapses >= Config.COLLAPSE_PIECES_MAX_ACTIVE:
		return null
	var pieces := BuildingCollapse.new()
	add_child(pieces)
	if not pieces.setup(self, b, ground):
		pieces.queue_free()
		return null
	_piece_collapses += 1
	pieces.finished.connect(func() -> void: _piece_collapses -= 1)
	return pieces


static func _set_gi_off(node: Node) -> void:
	if node is GeometryInstance3D:
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child in node.get_children():
		_set_gi_off(child)


func _break_off_chunk(b: Building, roof_y: float, ground: float) -> void:
	_break_off_chunk_at(b.base, b.size, b.facade, roof_y, ground)


## Ein Brocken bricht an der sinkenden Dachkante ab und stürzt nach außen (Update in _process).
## facade darf null sein – dann wird der Brocken reiner Beton. Bei Strukturen ist das immer so: Ihre
## Materialien kommen aus den Caches der Wahrzeichen und haben keinen "damage"-Parameter.
## normal: feste Fassade (gerichteter Einsturz: die Brocken kommen von der Fallseite), ZERO = eine zufällige.
func _break_off_chunk_at(base: Vector3, size: Vector3, facade: Material, roof_y: float, ground: float,
		normal := Vector3.ZERO) -> void:
	if roof_y < ground + 1.5:
		return
	if normal == Vector3.ZERO:
		normal = SIDES.pick_random()
	var tangent := normal.cross(Vector3.UP)
	var half_depth := absf(normal.x) * size.x / 2.0 + absf(normal.z) * size.z / 2.0
	var half_width := absf(tangent.x) * size.x / 2.0 + absf(tangent.z) * size.z / 2.0
	var chunk := MeshInstance3D.new()
	chunk.mesh = _chunk_mesh
	chunk.scale = Vector3(randf_range(0.8, 2.4), randf_range(0.5, 1.3), randf_range(0.8, 2.4))
	if facade != null and randf() < 0.6:
		chunk.material_override = facade
		chunk.set_instance_shader_parameter("damage", 1.0)
	else:
		chunk.material_override = _concrete.pick_random()
	chunk.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(chunk)
	chunk.global_position = base + normal * (half_depth + 0.3) + tangent * randf_range(-half_width, half_width) \
		+ Vector3.UP * (roof_y - base.y - randf_range(0.0, 2.0))
	chunk.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	_falling.append({
		"node": chunk, "ground": ground + 0.3,
		"velocity": normal * randf_range(1.5, 5.0) + tangent * randf_range(-1.5, 1.5) + Vector3.UP * randf_range(0.0, 3.0),
		"spin": Vector3(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0), randf_range(-4.0, 4.0)),
	})
	# GELÄNDE: Liegt der Schutt auf dem Boden (kein stehender Sockel darunter), landet jeder Brocken auf dem Boden
	# unter SICH – er fliegt ja nach außen, und am Hang liegt der dort Meter tiefer oder höher als die Hausfläche.
	if Terrain.active and ground <= Terrain.ground_at(base.x, base.z) + 0.05:
		_falling.back()["terrain"] = true


func _update_falling(delta: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var chunk_data: Dictionary = _falling[i]
		var chunk: MeshInstance3D = chunk_data["node"]
		if not is_instance_valid(chunk):
			_falling.remove_at(i)
			continue
		var velocity: Vector3 = chunk_data["velocity"]
		velocity.y -= GRAVITY * delta
		chunk_data["velocity"] = velocity
		chunk.global_position += velocity * delta
		chunk.rotation += chunk_data["spin"] * delta
		var landing: float = chunk_data["ground"]
		if chunk_data.has("terrain"):
			landing = Terrain.ground_at(chunk.global_position.x, chunk.global_position.z) + 0.3
		if chunk.global_position.y <= landing:
			# aufschlagen und liegen bleiben
			chunk.global_position.y = landing
			chunk.rotation.x = randf_range(-0.3, 0.3)
			chunk.rotation.z = randf_range(-0.3, 0.3)
			if randf() < 0.35:
				Fx.wall_impact(self, chunk.global_position, Vector3.UP, 0.5)
			_falling.remove_at(i)


## Höhe, auf der der Schutt liegt: Straßenniveau – oder das Dach des Sockels, wenn der noch steht.
## GELÄNDE: "Straßenniveau" ist die ebene Fläche, auf der das Haus steht (block_builder legt sie auf die Geländehöhe
## unter der Grundrissmitte, die Unterkante liegt genau darauf); ein Turm, dessen Sockel schon gefallen ist, fällt
## auf die Fläche des Sockels.
func _rubble_level(b: Building) -> float:
	if b.podium != null and not b.podium.collapsed:
		return b.base.y
	if not Terrain.active:
		return Config.SIDEWALK_HEIGHT
	if b.podium != null:
		return _rubble_level(b.podium)
	return b.base.y


## DAS HAUS BRICHT LOS (Ende des Bebens, in allen Arten: Pakete, Block, Kippen). In dieser Reihenfolge:
##   1. _entomb: wer drin ist, stirbt und wird begraben; danach meldet sich das Haus bei den Innenräumen ab.
##   2. Kollision aus – auch im Blockmodus: Der sinkende Körper soll niemanden mehr wegschieben oder tragen.
##   3. Schuttsaum rund um den Grundriss (_debris_margin, 2–4 m), vom Boden bis FALL_BAND darüber. Wer dort in einem
##      ANDEREN Haus steht (Nachbar-Erdgeschoss, Nachbardach), bleibt verschont – das trifft erst dessen eigener Einsturz.
##   4. Original-Objekte im Grundriss.
func _crush(b: Building) -> void:
	_entomb(b)
	if is_instance_valid(b.body):
		b.body.collision_layer = 0
	var ground := _rubble_level(b)
	_crush_area(b.base, b.size, [], _debris_margin(b), Vector2(ground - 1.0, ground + FALL_BAND), true)
	if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Original-Objekte im Grundriss meldet der Host (STR_DESTROY)
		_crush_library(b)


## Schuttsaum eines Hauses: DEBRIS_PER_HEIGHT der Höhe, zwischen DEBRIS_MARGIN.x und .y Metern.
static func _debris_margin(b: Building) -> float:
	return clampf(b.size.y * DEBRIS_PER_HEIGHT, DEBRIS_MARGIN.x, DEBRIS_MARGIN.y)


## Das Haus zu einem Körper bei den Innenräumen (Entry, untypisiert) – null, wenn es keins hat. Nur der EIGENE Eintrag:
## entry_of_collider liefert für einen verbundenen Turm sonst den Eintrag seines Sockels.
func _entry_of(b: Building) -> Variant:
	if _interiors == null or not is_instance_valid(b.body) or not _interiors.has_method("entry_of_collider"):
		return null
	var entry: Variant = _interiors.entry_of_collider(b.body)
	if entry == null or not is_instance_valid(entry) or entry.body != b.body:
		return null
	return entry


## BEGRABEN (Nutzer 2026-10-20, Entscheidung 4 des Bauvertrags): Wer beim Losbrechen IM Haus ist – jede Etage, Dach, Keller,
## die Tunnel- und Brückenhälften dieses Hauses, auch Agenten –, stirbt. Früher kamen die Oberen vor die Tür; das entfällt
## für jeden Hauseinsturz. Opfer: die beobachteten Figuren des Hauses (walkers_in, auch versteckte in Aufzug oder Transit)
## und alle Passanten/Agenten, deren Ort inside_info dem Haus zuordnet (vorgefiltert über reach_of). Nicht: Wageninsassen
## (der Wagen trägt sie, _crush_area zerquetscht ihn) und wer auf der Kiosktreppe geht (steht im Schacht, nicht im Haus).
## Begraben heißt: Waffen und Koffer bleiben im Schutt (Meta weapons_spilled VOR dem Tod – weapon_drops.spill lässt dann
## nichts fallen), die Figur wird unsichtbar und gilt als versunken (Meta "sunk": niemand findet, meldet oder schleift sie).
## Unsichtbar schon VOR dem Treffer, damit keine Ragdoll und keine Teile aus dem Schutt fliegen (gore._may_simulate).
## Auf einer BRÜCKENHÄLFTE dagegen fällt die Leiche sichtbar hinunter (die Hälfte stürzt mit, passages._drop_half).
## Danach: Abmelden ohne Rettung (remove_building(body, false)) und lose Körper im Keller einfrieren und verstecken –
## mit dem Kellerboden verschwindet ihr Halt, sie fielen sonst endlos.
func _entomb(b: Building) -> void:
	if _interiors == null or not is_instance_valid(b.body):
		return
	if net_puppet:
		# Multiplayer Stufe 3 (2026-11-18): Mitspieler tötet niemanden (Tod kommt als DEATH) – das Haus meldet sich aber auch
		# hier ab, sonst kennte building_interiors einen freigegebenen Körper (Etagenschnitt, Aufschnitt).
		var gone: Variant = _entry_of(b)
		_interiors.remove_building(b.body, false)
		_freeze_cellar(b, gone)
		return
	var entry: Variant = _entry_of(b)
	var dropped: Array = []
	if entry != null:
		var victims := {}
		for w: Variant in _interiors.walkers_in(entry):
			if is_instance_valid(w) and w is Node3D:
				victims[w] = _inside_kind(entry, (w as Node3D).global_position, "floor")
		var reach := float(_interiors.reach_of(entry)) if _interiors.has_method("reach_of") \
			else Vector2(b.size.x, b.size.z).length() * 0.5
		var center := Vector2(b.base.x, b.base.z)
		for w: Variant in _walkers():
			if not is_instance_valid(w) or victims.has(w):
				continue
			var p: Vector3 = (w as Node3D).global_position
			if Vector2(p.x, p.z).distance_to(center) > reach:
				continue
			var kind := _inside_kind(entry, p, "")
			if kind != "":
				victims[w] = kind
		for w: Variant in victims.keys():  # .keys(): freigegebene Schlüssel derselben Adresse machen 'for in dict' endlos
			if w.get("in_vehicle") != null:
				continue
			if _interiors.has_method("in_walk_transit") and _interiors.in_walk_transit(w):
				continue
			var bridge := String(victims[w]) == "bridge"
			if not bridge:
				w.set_meta("weapons_spilled", true)
				w.set_meta("sunk", true)
				w.visible = false
			if w.get("is_dead") == false and w.has_method("apply_damage"):
				var at: Vector3 = (w as Node3D).global_position
				var lethal := ENTOMB_DAMAGE
				var hp: Variant = w.get("health")
				if hp is float or hp is int:
					lethal = maxf(lethal, float(hp) + 1.0)
				var cap: Variant = w.get("max_health")
				if cap is float or cap is int:
					lethal = maxf(lethal, float(cap))
				var push := Vector3(at.x - b.base.x, 0.0, at.z - b.base.z)
				if w.has_method("set_last_hit"):
					# Brückenopfer bleiben sichtbar: Wucht wie beim gewohnten Verschütten (60), sonst flögen Gliedmaßen
					w.set_last_hit(60.0 if bridge else ENTOMB_DAMAGE, at + Vector3.UP * 1.4, "collapse")
				w.apply_damage(lethal, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, true)
			if bridge:
				dropped.append(w)
			else:
				w.visible = false   # nach dem Treffer noch einmal: gore/Ragdoll darf sie nicht wieder einblenden
	# Ohne Rettung abmelden – das trägt die Begrabenen auch aus der Etagen-Sichtbarkeit aus (_floor_hidden), sonst zeigte
	# building_interiors sie wieder, sobald ihr Haus weg ist („Haus verlassen: wieder sichtbar“)
	_interiors.remove_building(b.body, false)
	for w: Variant in dropped:
		if is_instance_valid(w) and w.get("is_down") == true:
			_drop_corpse(w)   # Brückenhälfte ist jetzt ohne Kollision (passages._drop_half im Signal building_removed)
	_freeze_cellar(b, entry)


## Lage eines Punktes zum Haus über building_interiors.inside_info: "floor" | "tunnel" | "bridge", fallback, wenn der Punkt
## dort zwar gemeldet, aber nicht zuzuordnen ist ("" = nicht drin).
func _inside_kind(entry: Variant, p: Vector3, fallback: String) -> String:
	if not _interiors.has_method("inside_info"):
		return fallback
	var info: Variant = _interiors.inside_info(entry, p)
	if not (info is Dictionary) or (info as Dictionary).is_empty():
		return fallback
	return String((info as Dictionary).get("kind", "floor"))


## Lose Körper (Waffen, Ragdolls, Müll) im Keller: Ihr Boden verschwindet mit dem Haus – einfrieren und verstecken. Eine
## Formabfrage über den Grundriss vom tiefsten Kellerboden bis knapp unter die Straße.
func _freeze_cellar(b: Building, entry: Variant) -> void:
	if entry == null or not is_inside_tree():
		return
	var cellars: Variant = entry.get("basement_count")
	var count := int(cellars) if (cellars is int or cellars is float) else 0
	if count <= 0:
		return
	var bottom := b.base.y - 0.5 - Config.FLOOR_HEIGHT * float(count) - 0.5
	var top := b.base.y - 0.3
	var box := BoxShape3D.new()
	box.size = Vector3(b.size.x, top - bottom, b.size.z)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, Vector3(b.base.x, (top + bottom) * 0.5, b.base.z))
	query.collision_mask = Config.LAYER_LOOSE | Config.LAYER_GORE
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 128):
		var rigid := hit.get("collider") as RigidBody3D
		if rigid == null:
			continue
		rigid.freeze = true
		rigid.visible = false


## Wer unter oder direkt neben dem Bauwerk steht, wird verschüttet; Autos dort werden zerquetscht.
## Nimmt Grundfläche und Höhe statt eines Eintrags, weil auch Strukturen hier durchlaufen.
## spare: Figuren, die AUF dem Objekt standen (Original-Objekte, _release) – sie fallen mit, statt darunter begraben
## zu werden (Sturzschaden rechnet walker.gd).
## margin: so weit über den Grundriss hinaus (Strukturen CRUSH_MARGIN, Häuser _debris_margin, Fallzone 0).
## y_band: nur Figuren mit Fußhöhe darin (Häuser: Boden - 1 bis FALL_BAND darüber); Straßenobjekte nur darunter.
## spare_indoors: Figuren verschonen, die in einem ANDEREN Haus stehen (interiors.building_at liefert eins – das eigene ist
## beim Losbrechen schon abgemeldet).
func _crush_area(base: Vector3, size: Vector3, spare: Array = [], margin := CRUSH_MARGIN, y_band := Vector2(-INF, INF),
		spare_indoors := false) -> void:
	if net_puppet:
		# Multiplayer Stufe 3 (2026-11-18): keine Toten, keine Wagen – aber dieselben Straßenobjekte begraben wie der Host: Grundriss
		# und Saum hängen nur am Haus bzw. an der Struktur (auf beiden Rechnern gleich), der Host schickt dafür nichts (siehe
		# props.net_bury_events). Die Fallzone (Saum 0, Weite gewürfelt) kommt nie hierher (_crush_fall_zone ist gesperrt).
		props.crush(base, Vector2(size.x, size.z) / 2.0 + Vector2.ONE * margin, y_band.y)
		if Fx.shake_callback.is_valid():
			Fx.shake_callback.call(Config.COLLAPSE_SHAKE_BREAK * Config.COLLAPSE_SHAKE, base)
		return
	var half := Vector2(size.x, size.z) / 2.0 + Vector2.ONE * margin
	var victims: Array = []
	victims.append_array(_crowd.pedestrians)
	victims.append_array(Squads.all_agents())   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
	# FLUGWAGEN bleiben verschont: Die Prüfung hier ist rein waagerecht, und der Grundriss samt CRUSH_MARGIN
	# reicht in die Straße, über der sie fliegen. Ihre Insassen stehen unsichtbar auf dem Boden unter dem
	# Wagen – ohne die Ausnahme würden sie in 25 m Höhe verschüttet, oder auf einem Dach geparkt (ein
	# gelandeter Flugwagen ist nicht "airborne", stünde beim Einsturz des NACHBARhauses aber im 2D-Grundriss).
	# Wer in einem BODENwagen sitzt, bleibt dagegen drin: Der Wagen wird zerquetscht, und wer darin sitzt, mit ihm.
	for walker in victims:
		if not is_instance_valid(walker) or walker.is_dead:
			continue
		if not spare.is_empty() and spare.has(walker):
			continue
		var offset: Vector3 = walker.global_position - base
		if absf(offset.x) < half.x and absf(offset.z) < half.y:
			var foot_y: float = walker.global_position.y
			if foot_y < y_band.x or foot_y > y_band.y:
				continue
			if spare_indoors and _interiors != null and _interiors.building_at(walker.global_position) != null:
				continue
			var ride = walker.in_vehicle
			if ride != null and (_traffic.is_airborne(ride) \
					or (is_instance_valid(ride.node) and _above(ride.node.global_position) > _above(base) + 2.0)):
				continue
			var push := Vector3(offset.x, 0.0, offset.z)
			if walker.has_method("set_last_hit"):
				walker.set_last_hit(60.0, walker.global_position + Vector3.UP * 1.4, "collapse")
			walker.apply_damage(1000.0, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, true)
	if net_bus != null:
		# Multiplayer Stufe 3 (2026-11-18): Begrabenes im Grundriss (Saum > 0) rechnet der Mitspieler selbst – ein Turm begräbt
		# über tausend Objekte, je 9 B. Nur die Fallzone (Saum 0, gewürfelte Weite) geht als PROP_DESTROY hinaus.
		props.net_bury_events = margin <= 0.0
	props.crush(base, half, y_band.y)
	if net_bus != null:
		props.net_bury_events = true
	for car in _traffic.cars.duplicate():
		var offset: Vector3 = car.node.global_position - base
		if absf(offset.x) < half.x + car.half_length and absf(offset.z) < half.y + car.half_length \
				and not _traffic.is_airborne(car) and _above(car.node.global_position) <= _above(base) + 2.0:
			_traffic.destroy_car(car)  # in der Luft oder auf einem Dach geparkt: bleibt verschont
	_blast_at(base, half)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_BREAK * Config.COLLAPSE_SHAKE, base)  # es bricht los


## Ein Stoß des laufenden Bebens. Zwei Drosseln stecken hier drin, beide notwendig:
## 1. Zeit: höchstens alle Config.COLLAPSE_SHAKE_TICK Sekunden, sonst käme je Frame ein Stoß.
## 2. GEMEINSAM für alle gleichzeitig einstürzenden Häuser – der Boden bebt einmal, nicht fünfmal. Bei einer
##    Kettenreaktion fallen bis zu fünf Häuser zugleich; je Haus nachzulegen ließ die Kamera am Anschlag
##    kleben (gemessen: Mittel 1,22 von höchstens 2,0 über sechs Sekunden, damit ist nichts mehr zu erkennen).
##    Es zählt der stärkste Beitrag im Zeitfenster, und der nächstgelegene Einsturz gibt den Ort vor.
## Die Entfernung rechnet der Empfänger (combat.gd) heraus – ein Einsturz am anderen Ende der Stadt ist
## nicht zu spüren.
func _rumble(at: Vector3, strength: float, _last: Array) -> void:
	if not Fx.rumble_callback.is_valid() or Config.COLLAPSE_SHAKE <= 0.0:
		return
	if strength > _rumble_peak:
		_rumble_peak = strength
		_rumble_at = at
	var now := Time.get_ticks_msec()
	if now - _rumble_ms < int(Config.COLLAPSE_SHAKE_TICK * 1000.0):
		return
	_rumble_ms = now
	# Der Pegel wird gehalten, bis der nächste Takt ihn erneuert – läuft der Einsturz aus, hört das Grollen
	# von selbst auf. Etwas Luft (das Doppelte des Takts), damit es zwischen zwei Takten nicht abreißt.
	Fx.rumble_callback.call(_rumble_peak * Config.COLLAPSE_SHAKE, Config.COLLAPSE_SHAKE_TICK * 2.0, _rumble_at)
	_rumble_peak = 0.0


## Trümmer im Umkreis: Wer nicht unter dem Haus stand, aber danebensteht, bekommt trotzdem etwas ab –
## mit dem Abstand abfallend, gemessen ab der Kante des Grundrisses (nicht ab der Gebäudemitte, sonst wäre
## ein breites Hochhaus außen harmloser als ein schmales).
func _blast_at(base: Vector3, half: Vector2) -> void:
	var range_outside: float = Config.COLLAPSE_BLAST_RANGE
	var victims: Array = []
	victims.append_array(_crowd.pedestrians)
	victims.append_array(Squads.all_agents())   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
	for walker in victims:
		# Insassen: Die Trümmer treffen den Wagen (unten), und dessen Schaden reicht vehicle_control._pass_damage
		# anteilig weiter – dieselbe Regel wie bei combat._targets. Im Flugwagen trifft es ohnehin niemanden.
		if not is_instance_valid(walker) or walker.is_dead or walker.displaced or walker.in_vehicle != null:
			continue
		var edge := _edge_distance(walker.global_position, base, half)
		if edge <= 0.0 or edge > range_outside:
			continue  # <= 0 heißt: stand unter dem Haus, das hat schon _crush erledigt
		var falloff := 1.0 - edge / range_outside
		var push := Vector3(walker.global_position.x - base.x, 0.0, walker.global_position.z - base.z)
		if walker.has_method("set_last_hit"):
			walker.set_last_hit(Config.COLLAPSE_BLAST_DAMAGE * falloff, walker.global_position + Vector3.UP, "blast")
		walker.apply_damage(Config.COLLAPSE_BLAST_DAMAGE * falloff,
			push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, falloff > 0.5)
	for car in _traffic.cars.duplicate():
		if not is_instance_valid(car.node):
			continue
		var edge := _edge_distance(car.node.global_position, base, half)
		if edge <= 0.0 or edge > range_outside:
			continue
		if _traffic.is_airborne(car) or _above(car.node.global_position) > _above(base) + 2.0:
			continue   # waagerecht gemessen: Der Flugwagen hängt 25 m über den Trümmern oder ist auf einem Dach geparkt
		_traffic.damage_car(car, Config.COLLAPSE_CAR_DAMAGE * (1.0 - edge / range_outside))


## Waagerechter Abstand eines Punktes zur KANTE eines Rechtecks (0 = innerhalb).
static func _edge_distance(pos: Vector3, center: Vector3, half: Vector2) -> float:
	var dx := maxf(absf(pos.x - center.x) - half.x, 0.0)
	var dz := maxf(absf(pos.z - center.z) - half.y, 0.0)
	return Vector2(dx, dz).length()


# ==============================================================================
#  TRAGPFEILER UND GERICHTETER EINSTURZ (siehe PILLAR_CONTACT)
# ==============================================================================

## Explosion im Keller: Pfeiler in Reichweite nehmen Schaden (building_interiors.damage_pillar zeichnet ihn sofort). Es zählt
## nur, was im SELBEN Keller hochgeht: Höhe zwischen Kellerboden - 0,15 und Decke, Ort im Grundriss des Hauses – eine
## Explosion auf der Straße, in B2 oder im Tunnel davor erreicht keinen Pfeiler. Wer zerstört wird, knallt, hinterlässt einen
## Brandfleck und meldet pillar_destroyed; der NÄCHSTE zerstörte Pfeiler je Haus gibt die Fallrichtung vor.
## Kosten: pillars_near fragt 3×3 Blöcke um den Ort ab, kein Lauf über die Stadt.
## Rückgabe: so viele Pfeiler hat DIESER Aufruf gebrochen (pillar_blast, combat._ion_pulse – dort braucht der Bruch einen Täter).
func _pillar_blast(pos: Vector3, radius: float, damage: float) -> int:
	var broken := 0
	if net_puppet or _interiors == null or not _interiors.has_method("pillars_near"):   # net_puppet: Multiplayer Stufe 3
		return broken
	# VORPRÜFUNG im eigenen Rasterfeld: Nur eine Explosion UNTER dem Erdgeschoss eines Hauses, in dessen Grundriss sie liegt,
	# kann einen seiner Pfeiler treffen. Alles auf Straße, Dach oder Etage (fast jede Explosion) endet hier, ohne dass
	# building_interiors die Pfeiler der Nachbarschaft planen muss.
	var below := false
	for b: Building in _grid_houses.get(Vector2i(floori(pos.x / CELL), floori(pos.z / CELL)), []):
		if absf(pos.x - b.base.x) <= b.size.x / 2.0 and absf(pos.z - b.base.z) <= b.size.z / 2.0 and pos.y < b.base.y:
			below = true
			break
	if not below:
		return broken
	var reach := minf(PILLAR_REACH, radius + 1.0)
	var found: Array = _interiors.pillars_near(pos, reach)
	if found.is_empty():
		return broken
	var falls := {}   # Building -> [Abstand, Seite]
	for item: Variant in found:
		if not (item is Dictionary):
			continue
		var info := item as Dictionary
		var entry: Variant = info.get("entry")
		var house := _house_of_entry(entry)
		if house == null:
			continue
		var floor_y := float(info.get("floor_y", 0.0))
		var ceiling_y := float(info.get("ceiling_y", 0.0))
		if pos.y < floor_y - 0.15 or pos.y > ceiling_y:
			continue
		if absf(pos.x - house.base.x) > house.size.x / 2.0 or absf(pos.z - house.base.z) > house.size.z / 2.0:
			continue
		var box: AABB = info.get("box", AABB())
		var contact := Vector3(clampf(pos.x, box.position.x, box.end.x), clampf(pos.y, box.position.y, box.end.y),
			clampf(pos.z, box.position.z, box.end.z))
		var d := contact.distance_to(pos)
		if d > reach:
			continue
		var share := 1.0 if d <= PILLAR_CONTACT else 1.0 - (d - PILLAR_CONTACT) / (PILLAR_REACH - PILLAR_CONTACT)
		if share <= 0.0:
			continue
		var side: Vector3 = info.get("side", Vector3.ZERO)
		var normal := Vector3(pos.x - contact.x, 0.0, pos.z - contact.z)
		normal = normal.normalized() if normal.length_squared() > 0.0001 else side
		Fx.wall_impact(self, contact, normal, clampf(damage * share / 80.0, 0.6, 1.6))
		var state := int(_interiors.damage_pillar(entry, int(info.get("index", -1)), damage * share))
		if state < PILLAR_DESTROYED:
			continue
		var foot := Vector3(box.get_center().x, floor_y + 0.05, box.get_center().z)
		Fx.scorch(self, foot, 1.4)
		_collapse_impact_sfx(foot, 0.3, -6.0)
		broken += 1
		pillar_destroyed.emit(house.body, side, foot)
		var best: Variant = falls.get(house)
		if best == null or d < float((best as Array)[0]):
			falls[house] = [d, side]
	for house: Building in falls:
		var pick: Array = falls[house]
		topple_building(house.body, pick[1])
	return broken


## ION MINE (combat._ion_pulse, Config.PILLAR_ION_FACTOR): ein Keller-Treffer wie _pillar_blast, aber OHNE den Rest von
## explosion() – der Impuls schiebt keinen Müll, macht keinen Fassadenschaden und keinen Sprengstoff-Tatort. damage ist schon
## gedämpft. Rückgabe: gebrochene Pfeiler (dann meldet combat den Täter).
func pillar_blast(pos: Vector3, radius: float, damage: float) -> int:
	return _pillar_blast(pos, radius, damage)


## Staub und Brocken je Pfeiler höchstens so oft (s) bei Dauertreffern (Lanze je Bild, Flamme je Feuerstoß, Minigun 16/s) –
## den Einschlag selbst zeigt combat (impacts.gd: Beton), das hier ist nur der zusätzliche Abrieb.
const PILLAR_CHIP_GAP_MS := 350
var _pillar_chip_ms := {}   # Pfeilerkörper bzw. "Eintrag:Index" -> letzter Abrieb (Time.get_ticks_msec)


## TREFFER OHNE EXPLOSION (Nutzer 2026-10-20: „jede waffen können pfeiler zerstören, es bruacht nur länger als explossives“):
## Kugel, Laser, Lanze, Flamme, Blitz oder Klinge auf einen Kellerpfeiler (combat._hit_pillar / _flame_pillars / Klinge; der
## Schaden ist dort schon mit Config.PILLAR_WEAPON_FACTOR gedämpft). info wie building_interiors.pillar_info bzw. ein Eintrag
## von pillars_near mit "center" ({"entry", "index", "side", "center" (Welt, y = Kellerboden)}), at/normal = Treffpunkt und
## Fläche. building_interiors.damage_pillar zeichnet Schaden und Zustand (Riss, Ausbruch, Stumpf). Wird er dabei BESCHÄDIGT,
## platzt ein Stück ab; BRICHT er durch DIESEN Treffer, dieselben Folgen wie im Sprengfall – Staub, Knall, pillar_destroyed und
## nach dem Knarzen der Sturz zu SEINER Seite (topple_building), nur ohne Brandfleck. true = dieser Treffer hat ihn gebrochen:
## Dann meldet combat den Schützen als Täter (explosion_caused – die Fahndung rechnet den Einsturz der letzten „Explosion“ zu).
func pillar_hit(info: Dictionary, amount: float, at: Vector3, normal: Vector3) -> bool:
	if net_puppet or _interiors == null or amount <= 0.0 or info.is_empty() or not _interiors.has_method("damage_pillar"):
		return false   # net_puppet: Multiplayer Stufe 3 (2026-11-18) – Pfeiler bricht nur beim Host
	var entry: Variant = info.get("entry")
	var index := int(info.get("index", -1))
	var before := int(_interiors.pillar_state(entry, index))
	if before < 0 or before >= PILLAR_DESTROYED:
		return false
	var state := int(_interiors.damage_pillar(entry, index, amount))
	var side: Vector3 = info.get("side", Vector3.ZERO)
	var face := Vector3(normal.x, 0.0, normal.z)
	face = face.normalized() if face.length_squared() > 0.0001 else side
	if state < PILLAR_DESTROYED:
		var key: Variant = info.get("body") if is_instance_valid(info.get("body")) else "%d:%d" % [entry.get_instance_id(), index]
		var now := Time.get_ticks_msec()
		if state != before:
			Fx.wall_impact(self, at, face, 1.1)   # Ausbruch: das neue Bild (DAMAGED) bekommt seinen Brocken
			_pillar_chip_ms[key] = now
		elif now - int(_pillar_chip_ms.get(key, -100000)) >= PILLAR_CHIP_GAP_MS:
			_pillar_chip_ms[key] = now
			Fx.wall_impact(self, at, face, 0.45)
		return false
	_pillar_chip_ms.erase(info.get("body"))
	var center: Vector3 = info.get("center", at)
	var foot := Vector3(center.x, center.y + 0.05, center.z)
	Fx.wall_impact(self, at, face, 1.6)
	Fx.wall_impact(self, foot + Vector3.UP * 0.6, face, 1.2)
	_collapse_impact_sfx(foot, 0.3, -6.0)
	var house := _house_of_entry(entry)
	if house == null:
		return true
	pillar_destroyed.emit(house.body, side, foot)
	topple_building(house.body, side)
	return true


## DURCHGÄNGE SPRENGEN (Nutzer 2026-10-20: „eingänge, tunneleingänge, tunnel und brücken kann man zerstören“): Kiosks, Tunnelmünder,
## Tunnelstücke und Brücken nehmen Schaden wie die Pfeiler – nur über explosion() mit push_loose (nie der Ionen-Impuls; Kugeln,
## Nahkampf und Feuer kommen hier nicht an). Lebenspunkte, Einsturz und Opfer regelt das Register selbst (passages.blast); hier nur der
## Weg dorthin. Das Register finden wir über seine Gruppe (passages.GROUP) – der Editor baut es neu, ein fester Verweis veraltete.
## main.gd darf passages auch direkt setzen. Kosten ohne Durchgang in der Nähe: ein paar Kastenvergleiche dort.
var passages = null


func _passage_blast(pos: Vector3, radius: float, damage: float) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18)
	if passages == null or not is_instance_valid(passages) or (passages as Node).is_queued_for_deletion():
		passages = get_tree().get_first_node_in_group("passages") if is_inside_tree() else null
	if passages != null and passages.has_method("blast"):
		passages.blast(pos, radius, damage)


## Building zu einem Innenraum-Eintrag (untypisiert) – null, wenn es keins (mehr) gibt.
func _house_of_entry(entry: Variant) -> Building:
	if entry == null or not is_instance_valid(entry):
		return null
	var body: Variant = entry.get("body")
	if body == null or not is_instance_valid(body):
		return null
	return _by_body.get(body)


## GERICHTETER EINSTURZ: Das Haus stürzt zur Weltachse dir (auf ±X/±Z eingerastet). false, wenn es kein Haus ist oder schon
## einstürzt. Ab hier ist es `collapsing` – kein weiterer Schaden, keine Kette, kein zweiter Einsturz. creak = true (Pfeiler):
## erst PILLAR_CREAK_TIME Knarzen (_creak), sonst sofort.
func topple_building(body: Node3D, dir: Vector3, creak := true) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	var b: Building = _by_body.get(body)
	if b == null or b.collapsed or b.collapsing:
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return false
	if absf(flat.x) >= absf(flat.z):
		b.topple_dir = Vector3(signf(flat.x), 0.0, 0.0)
	else:
		b.topple_dir = Vector3(0.0, 0.0, signf(flat.z))
	b.collapsing = true
	if creak:
		_creak(b)
	else:
		_defer(_collapse.bind(b), true)
	return true


## KNARZEN zwischen Pfeilerbruch und Sturz (PILLAR_CREAK_TIME): Strom fällt aus, das lange Grollen beginnt, die Fassade
## dunkelt an, das Beben steigt auf 0,7 des Zitterns, und am Fuß der Fallseite platzen dreimal Staub und Brocken ab – man
## sieht, wohin es geht. EIN Tween, kein Abfragen je Bild. Danach der Einsturz (sofort, an der Warteschlange vorbei).
func _creak(b: Building) -> void:
	if net_bus != null and b.nid >= 0:
		net_bus.call("collapse", b.nid, 4 | 16, b.topple_dir)   # Multiplayer Stufe 3 (2026-11-18): Knarzen beginnt (gerichtet)
	var weight := collapse_weight(b.size)
	var gain := collapse_gain(weight)
	if is_instance_valid(b.body):
		_power_down(b.body, true)
		b.powered_down = true
	_collapse_rumble_sfx(b.base, weight)
	b.rumbled = true
	_show_damage(b, maxf(_damage_target(b), 0.55), POWER_FAIL_DAMAGE_DELAY)
	var rumble := [0]
	var bursts := [0]
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		_rumble(b.base, lerpf(Config.COLLAPSE_SHAKE_TREMBLE.x * 0.25, Config.COLLAPSE_SHAKE_TREMBLE.y * 0.7, t) * gain, rumble)
		while bursts[0] < PILLAR_CREAK_BURSTS.size() and t * PILLAR_CREAK_TIME >= float(PILLAR_CREAK_BURSTS[bursts[0]]):
			bursts[0] += 1
			_creak_burst(b), 0.0, 1.0, PILLAR_CREAK_TIME)
	tween.tween_callback(func() -> void:
		if is_instance_valid(b.body) and not b.collapsed and not net_puppet:   # Mitspieler: der Sturz kommt als COLLAPSE
			_defer(_collapse.bind(b), true))


## Ein Staubstoß am Fuß der Fassade auf der Fallseite, dazu zwei Brocken von dieser Fassade.
func _creak_burst(b: Building) -> void:
	var dir := b.topple_dir
	var half_along := absf(dir.x) * b.size.x / 2.0 + absf(dir.z) * b.size.z / 2.0
	var tangent := dir.cross(Vector3.UP)
	var half_width := absf(tangent.x) * b.size.x / 2.0 + absf(tangent.z) * b.size.z / 2.0
	var at := b.base + dir * (half_along + 0.2) + tangent * randf_range(-half_width, half_width) * 0.8 \
		+ Vector3.UP * randf_range(0.3, 1.2)
	Fx.wall_impact(self, at, dir, clampf(half_width / 4.5, 0.9, 2.0))
	var ground := _rubble_level(b)
	for i in 2:
		_break_off_chunk_at(b.base, b.size, b.facade, b.base.y + randf_range(2.5, 4.5), ground, dir)


## FALLZONE: Rechteck vor der Fassade in Fallrichtung, reach lang, so breit wie das Haus + 2 m, vom Boden bis FALL_BAND.
## Figuren dort sterben, Autos werden zerquetscht, Straßenobjekte begraben (_crush_area, ohne Saum, Figuren in anderen
## Häusern verschont). Häuser darin (nicht Sockel oder Turm des Fallenden) nehmen FALL_HOUSE_DAMAGE – fallen sie, gilt die
## Kette wie immer –, Strukturen FALL_STRUCT_DAMAGE. Ein Pfeiler-Einsturz meldet hier building_collapsed (genau einmal):
## Die Fahndung rechnet den Einsturz der letzten Explosion der letzten 8 s zu, und der Aufschlag liegt innerhalb davon.
## Läuft je Einsturz einmal: Kippen beim ersten Aufschlag, Neigen beim Schlag des untersten Pakets, Block bei 45 %.
func _crush_fall_zone(b: Building, dir: Vector3, reach: float) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Fallzone (Tote, Nachbarschaden, Meldung) nur beim Host
	var half_along := absf(dir.x) * b.size.x / 2.0 + absf(dir.z) * b.size.z / 2.0
	var width := absf(dir.z) * b.size.x + absf(dir.x) * b.size.z + 2.0
	var center := b.base + dir * (half_along + reach / 2.0)
	var size := Vector3(absf(dir.x) * reach + absf(dir.z) * width, FALL_BAND, absf(dir.z) * reach + absf(dir.x) * width)
	var ground := _rubble_level(b)
	last_fall_zone = AABB(Vector3(center.x - size.x / 2.0, ground - 1.0, center.z - size.z / 2.0), Vector3(size.x, FALL_BAND + 1.0, size.z))
	var floor_center := Vector3(center.x, ground, center.z)
	_crush_area(floor_center, size, [], 0.0, Vector2(ground - 1.0, ground + FALL_BAND), true)
	var half := Vector2(size.x, size.z) / 2.0
	var probe := Vector3(center.x, ground + 2.0, center.z)
	for other: Building in _nearby_houses(floor_center, maxf(half.x, half.y)):
		if other == b or other.collapsed or other.collapsing or other == b.podium or other.podium == b or other in b.on_top:
			continue
		if absf(other.base.x - center.x) >= half.x + other.size.x / 2.0 or absf(other.base.z - center.z) >= half.y + other.size.z / 2.0:
			continue
		_damage_building(other, FALL_HOUSE_DAMAGE, _closest_point(other.base, other.size, probe), 3.0)
	for s: Struct in _nearby_structs(floor_center, maxf(half.x, half.y)):
		if s.destroyed or s.collapsing or s.hidden:
			continue
		if absf(s.base.x - center.x) >= half.x + s.size.x / 2.0 or absf(s.base.z - center.z) >= half.y + s.size.z / 2.0:
			continue
		var hit := _closest_point(s.base, s.size, probe)
		damage_structure(s, FALL_STRUCT_DAMAGE, hit, dir, _face_normal(s.base, s.size, hit), true)
	if b.topple_dir != Vector3.ZERO and not b.announced:
		b.announced = true
		building_collapsed.emit(b.base)


## FREIE BAHN: Meter ab der Fassade in Richtung dir bis zum ersten Nachbarn ab 7 m Höhe, der quer zur Bahn das Haus
## überdeckt (niedrige Anbauten, Sockel und Turm des Hauses zählen nicht). limit, wenn bis dorthin nichts steht. Über das
## Raster (_nearby_houses um die Bahn), nie über alle Häuser.
func _runway_length(b: Building, dir: Vector3, limit := RUNWAY_MAX) -> float:
	var half_along := absf(dir.x) * b.size.x / 2.0 + absf(dir.z) * b.size.z / 2.0
	var half_across := (absf(dir.z) * b.size.x + absf(dir.x) * b.size.z) / 2.0
	var face := b.base + dir * half_along
	var best := limit
	for other: Building in _nearby_houses(face + dir * (limit / 2.0), limit / 2.0 + half_across):
		if other == b or other.collapsed or b.podium == other or other.podium == b or other.size.y < 7.0:
			continue
		var rel := other.base - face
		var other_across := (absf(dir.z) * other.size.x + absf(dir.x) * other.size.z) / 2.0
		var lateral := absf(rel.x * absf(dir.z) + rel.z * absf(dir.x))
		if lateral >= half_across + other_across:
			continue
		var other_along := (absf(dir.x) * other.size.x + absf(dir.z) * other.size.z) / 2.0
		var ahead := rel.x * dir.x + rel.z * dir.z
		if ahead + other_along <= 0.0:
			continue   # steht ganz hinter der Fassade
		best = minf(best, maxf(ahead - other_along, 0.0))
	return best


## Kettenreaktion: Der Einsturz reißt die nächsten Nachbarn an. Wer dadurch selbst fällt, gibt nur noch
## COLLAPSE_CHAIN_DECAY davon weiter – so läuft die Kette aus, statt die halbe Stadt umzulegen. Gestaffelt,
## damit die Häuser nacheinander fallen und man es sieht.
func _chain(b: Building) -> void:
	if b.chain_power <= 0.0 or net_puppet:   # net_puppet: Multiplayer Stufe 3 – die Kette meldet der Host je Haus
		return
	var half := Vector2(b.size.x, b.size.z) / 2.0
	var hit := 0
	var neighbours: Array = []
	# Kandidaten aus dem Raster statt aus allen 1765 Einträgen: _chain lief JE EINSTURZ einmal komplett
	# durch (bei einer Atombombe mit 19 Einstürzen also neunzehnmal, samt neunzehn Sortierungen).
	# Reichweite plus die halbe Grundfläche, weil _edge_distance ab der KANTE misst, das Raster aber
	# um die Mitte fragt.
	for other: Building in _nearby_houses(b.base, Config.COLLAPSE_CHAIN_RANGE + maxf(half.x, half.y)):
		if other == b or other.collapsed or other in b.on_top:
			continue
		var edge := _edge_distance(other.base, b.base, half)
		if edge <= Config.COLLAPSE_CHAIN_RANGE:
			neighbours.append([edge, other])
	neighbours.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for pair in neighbours:
		if hit >= Config.COLLAPSE_CHAIN_MAX:
			break
		var edge: float = pair[0]
		var other: Building = pair[1]
		var damage: float = Config.COLLAPSE_CHAIN_DAMAGE * b.chain_power * (1.0 - edge / Config.COLLAPSE_CHAIN_RANGE)
		other.health -= damage
		if net_bus != null:
			_net_bld_hit(other, other.base, 0.0)   # Multiplayer Stufe 3 (2026-11-18): angerissener Nachbar (ohne Einschlag)
		# KORREKTUR: Hier stand `other.health / other.max_health`, also der RESTANTEIL. Der Instanz-Parameter
		# will aber den SCHADEN – ein angerissener Nachbar mit 80 % Leben wurde dadurch als fast
		# ausgebranntes Haus gezeichnet, ein fast toter als frisch. _damage_target dreht das um und nimmt
		# den Brandruß mit, damit ein Kettentreffer den Ruß nicht wegblendet.
		_show_damage(other, _damage_target(other))
		if other.health > 0.0:
			continue
		hit += 1
		other.chain_power = b.chain_power * Config.COLLAPSE_CHAIN_DECAY
		_arm_collapse(other, randf_range(Config.COLLAPSE_CHAIN_DELAY.x, Config.COLLAPSE_CHAIN_DELAY.y))


func _finish_collapse(b: Building) -> void:
	for fire in b.fires:
		if is_instance_valid(fire):
			Fx.extinguish(fire, 1.0)
	b.fires.clear()
	_build_rubble(b)
	var weight := collapse_weight(b.size)
	_collapse_impact_sfx(b.base, weight)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_IMPACT * Config.COLLAPSE_SHAKE * collapse_gain(weight), b.base)  # es schlägt auf
	if is_instance_valid(b.body):
		b.body.queue_free()
	_buildings.erase(b)
	_damaged.erase(b)
	b.listed = false
	# Auch aus dem Raster austragen, sonst liefert _nearby_houses später Einträge, deren Körper schon
	# freigegeben ist (props.gd fängt das über _alive ab, hier gibt es kein Gegenstück).
	_grid_remove(_grid_houses, b, b.cells)
	b.on_top.clear()  # Kreisverweise lösen (Turm <-> Sockel)
	if not b.announced:   # ein gerichteter Einsturz hat schon beim Aufschlag gemeldet (_crush_fall_zone)
		b.announced = true
		if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Mitspieler meldet nichts
			building_collapsed.emit(b.base)


## Schutthaufen: schräg liegende Betonbrocken und verrußte Fassadenstücke, herausragende Stahlträger,
## glimmende Brandherde und Rauch. Eine flache Kollision hält Figuren fern.
## rubble_shift: der geneigte Stapel liegt zur Fallseite versetzt (building_collapse.gd setzt ihn am Ende).
func _build_rubble(b: Building) -> void:
	_build_rubble_at(b.base + b.rubble_shift, b.size, _rubble_level(b), b.facade)


## ground ist die Höhe, auf der der Haufen liegt – bei einer Struktur der FUSS DES TEILS und nicht
## Straßenniveau: Ein Turmschaft, der in 30 m Höhe beginnt, bekäme sonst seinen Schutthaufen unten auf der
## Straße und sänke auf dem Weg dorthin sichtbar durch alles hindurch.
func _build_rubble_at(base: Vector3, size: Vector3, ground: float, facade: Material) -> void:
	var rubble := StaticBody3D.new()
	rubble.name = "Rubble"
	rubble.collision_layer = Config.LAYER_BUILDINGS
	rubble.collision_mask = 0
	add_child(rubble)
	rubble.global_position = Vector3(base.x, ground, base.z)
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	var mound := clampf(size.y * 0.12, 1.2, 3.5)

	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x * 0.95, mound * 0.7, size.z * 0.95)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = mound * 0.35
	rubble.add_child(collision)

	var chunk_scale := clampf(minf(hx, hz) / 4.0, 0.6, 1.6)
	# Untergrenze 3 statt 10: Bei einem Haus ist die Grundfläche nie klein, bei einer Struktur schon – ein
	# 0,5 m breiter Portalmast hinterlässt keine zehn Brocken. Die Obergrenze bleibt bei 28: Mehr Brocken
	# heißt mehr MeshInstance3D mit eigenem material_override, und genau dieser Posten ist der gemessene
	# (256 ms mit, 154 ms ohne SDFGI). Ohne neue Messung wird der Deckel nicht angehoben.
	for i in clampi(int(size.x * size.z / 6.0), 3, 28):
		var u := randf_range(-1.0, 1.0)
		var v := randf_range(-1.0, 1.0)
		var edge := maxf(absf(u), absf(v))
		var chunk := MeshInstance3D.new()
		chunk.mesh = _chunk_mesh
		chunk.scale = Vector3(randf_range(0.8, 2.6), randf_range(0.35, 1.1), randf_range(0.8, 2.6)) * chunk_scale
		chunk.position = Vector3(u * hx * 0.85, mound * (1.0 - edge * edge) * randf_range(0.35, 0.85), v * hz * 0.85)
		chunk.rotation = Vector3(randf_range(-0.6, 0.6), randf() * TAU, randf_range(-0.6, 0.6))
		# Wie beim fallenden Körper (_set_gi_off): Schutt ist neue statische Geometrie und würde SDFGI zur
		# Neu-Voxelisierung seiner Kaskade zwingen. Gemessen: schlechtestes Bild 256 ms mit, 154 ms ohne SDFGI.
		chunk.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if facade != null and randf() < 0.35:
			chunk.material_override = facade
			chunk.set_instance_shader_parameter("damage", 1.0)
		else:
			chunk.material_override = _concrete.pick_random()
		rubble.add_child(chunk)
	for i in randi_range(3, 7):
		var bar := MeshInstance3D.new()
		bar.mesh = _bar_mesh
		bar.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		bar.material_override = _rebar
		bar.scale = Vector3(1.0, randf_range(1.5, 3.5), 1.0)
		bar.position = Vector3(randf_range(-hx, hx) * 0.7, mound * randf_range(0.4, 0.9), randf_range(-hz, hz) * 0.7)
		bar.rotation = Vector3(randf_range(-1.1, 1.1), randf() * TAU, randf_range(-1.1, 1.1))
		rubble.add_child(bar)

	for i in clampi(int(size.x * size.z / 60.0) + 1, 1, 3):
		var spot := rubble.global_position + Vector3(randf_range(-hx, hx) * 0.6, mound * 0.8, randf_range(-hz, hz) * 0.6)
		_spawn_fire(self, spot, randf_range(1.0, 1.8), RUBBLE_FIRE_TIME * randf_range(0.7, 1.2))
	Fx.scorch(self, rubble.global_position, maxf(hx, hz) * 1.3)


# ==============================================================================
#  LATERNEN, AUTOS, FIGUREN
# ==============================================================================

## Alle Lichter unter node flackern kurz und gehen aus.
## neon = true (Gebäude und Strukturen, Nutzerwunsch 2026-10-11: "beim einsturz vom gebäude sollen alle neon teile /
## beleuchtungen flackern/ausfallen"): STROMAUSFALL – nicht nur die Light3D, sondern alles, was selbst leuchtet, siehe
## _collect_power. Es hängt an 1–3 zufälligen Stromkreisen plus einem eigenen für die Fenster; jeder Kreis flackert
## für sich ein paarmal und stirbt dann (Neon wird dunkles Glas, Bildschirme schwarz, Hologramme und Lichtkegel
## verschwinden, Fenster gehen aus, Lichter werden entfernt), meist mit einem Funkenschlag.
func _power_down(node: Node, neon := false) -> void:
	if neon:
		_power_fail(node)
		return
	var lights: Array[Light3D] = []
	_collect_lights(node, lights)
	if lights.is_empty():
		return
	var tween := create_tween()
	for k in 3:
		tween.tween_callback(_set_lights.bind(lights, false)).set_delay(randf_range(0.03, 0.12))
		tween.tween_callback(_set_lights.bind(lights, true)).set_delay(randf_range(0.03, 0.1))
	tween.tween_callback(_set_lights.bind(lights, false))


func _power_fail(node: Node) -> void:
	var items: Array = []
	_collect_power(node, items)
	if items.is_empty():
		return
	var circuits: Array = []
	var count := randi_range(1, POWER_CIRCUITS_MAX)
	for k in count:
		circuits.append([])
	var windows: Array = []
	for item: Dictionary in items:
		if item["kind"] == "facade":
			windows.append(item)
		else:
			circuits[randi() % count].append(item)
	circuits.append(windows)
	var sparks_left := [POWER_SPARKS]
	for circuit: Array in circuits:
		if circuit.is_empty():
			continue
		var tween := create_tween()
		tween.tween_interval(randf_range(0.0, 0.3))
		for k in randi_range(2, 6):
			tween.tween_callback(_power_set.bind(circuit, false))
			tween.tween_interval(randf_range(0.04, 0.16))
			tween.tween_callback(_power_set.bind(circuit, true))
			tween.tween_interval(randf_range(0.03, 0.24))
		tween.tween_callback(_power_die.bind(circuit, sparks_left))


## Alles Leuchtende unter node als Schaltliste: {"kind", "node", ...} mit dem Zustand für AN und AUS.
func _collect_power(node: Node, items: Array) -> void:
	if node is Light3D:
		items.append({"kind": "light", "node": node})
	elif node is Label3D or node is Sprite3D:
		var tinted: GeometryInstance3D = node
		items.append({"kind": "tint", "node": tinted, "on": tinted.get("modulate")})
	elif node is MeshInstance3D or node is MultiMeshInstance3D:
		_collect_glow(node as GeometryInstance3D, items)
	for child in node.get_children():
		_collect_power(child, items)


func _collect_glow(geo: GeometryInstance3D, items: Array) -> void:
	var override := geo.material_override
	if override is ShaderMaterial and (override as ShaderMaterial).shader == FACADE_SHADER:
		var sig: Variant = geo.get_instance_shader_parameter("signature")
		var on: Vector4 = sig if sig is Vector4 else Vector4(0.5, 0.5, 0.0, 0.0)
		items.append({"kind": "facade", "node": geo, "on": on, "off": Vector4(0.0, on.y, 0.0, on.w)})
		return
	if override != null:
		var kind := _glow_kind(override)
		if kind == "dark":
			items.append({"kind": "override", "node": geo, "on": override, "off": _dead_material(override)})
		elif kind == "hide":
			items.append({"kind": "hide", "node": geo})
		return
	var mesh: Mesh = (geo as MeshInstance3D).mesh if geo is MeshInstance3D else null
	if geo is MultiMeshInstance3D and (geo as MultiMeshInstance3D).multimesh != null:
		mesh = (geo as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return
	var surfaces: Array = []
	var hides := 0
	var glows := 0
	for i in mesh.get_surface_count():
		var own: Material = (geo as MeshInstance3D).get_surface_override_material(i) if geo is MeshInstance3D else null
		var mat: Material = own if own != null else mesh.surface_get_material(i)
		var kind := _glow_kind(mat)
		if kind == "":
			continue
		glows += 1
		if kind == "hide":
			hides += 1
		else:
			surfaces.append([i, own, _dead_material(mat)])
	if glows == 0:
		return
	if hides == glows or geo is MultiMeshInstance3D and hides > 0:
		items.append({"kind": "hide", "node": geo})
	elif geo is MultiMeshInstance3D:
		items.append({"kind": "override", "node": geo, "on": null, "off": surfaces[0][2]})
	else:
		items.append({"kind": "surface", "node": geo, "surfaces": surfaces})


## Leuchtet das Material selbst? "dark" = bleibt als dunkles Glas / schwarzer Schirm stehen, "hide" = durchscheinend
## oder additiv (Hologramm, Lichtkegel, Lichtlache) und verschwindet, "" = leuchtet nicht. Die leichte Eigenleuchte
## der Figuren- und Möbelfarben (Albedo hell, Stärke < 1) zählt nicht als Licht.
static func _glow_kind(mat: Material) -> String:
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
			return "hide"
		if m.emission_enabled and m.emission.get_luminance() * m.emission_energy_multiplier > 0.15 \
				and (m.emission_energy_multiplier >= 1.0 or m.albedo_color.get_luminance() < 0.05):
			return "dark"
		if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and m.albedo_color.get_luminance() > 0.3 \
				and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			return "dark"
		return ""
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
		var file := (mat as ShaderMaterial).shader.resource_path.get_file().get_basename()
		if GLOW_HIDE.has(file):
			return "hide"
		if GLOW_DARK.has(file):
			return "dark"
	return ""


## Ausgeschaltete Fassung eines Leuchtmaterials (je Material einmal, die Leuchtmaterialien der Stadt sind geteilt):
## Neon wird dunkles, leicht gefärbtes Glas, Bildschirme werden schwarz.
func _dead_material(mat: Material) -> Material:
	var key := mat.get_instance_id()
	if _dead_mats.has(key):
		return _dead_mats[key]
	var dead: Material
	if mat is BaseMaterial3D:
		var copy: BaseMaterial3D = mat.duplicate()
		var glow: Color = copy.emission if copy.emission_enabled else copy.albedo_color
		copy.emission_enabled = false
		copy.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		copy.albedo_color = Color(glow.r, glow.g, glow.b, copy.albedo_color.a).darkened(0.84)
		copy.roughness = 0.3
		dead = copy
	else:
		if _dead_screen == null:
			_dead_screen = StandardMaterial3D.new()
			_dead_screen.albedo_color = Color(0.022, 0.022, 0.028)
			_dead_screen.roughness = 0.22
			_dead_screen.metallic = 0.2
		dead = _dead_screen
	_dead_mats[key] = dead
	return dead


static func _power_set(items: Array, on: bool) -> void:
	for item: Dictionary in items:
		var node: Variant = item["node"]
		if not is_instance_valid(node):
			continue
		match item["kind"]:
			"light":
				(node as Light3D).visible = on
			"facade":
				(node as GeometryInstance3D).set_instance_shader_parameter("signature", item["on"] if on else item["off"])
			"override":
				(node as GeometryInstance3D).material_override = item["on"] if on else item["off"]
			"surface":
				for surface: Array in item["surfaces"]:
					(node as MeshInstance3D).set_surface_override_material(surface[0], surface[1] if on else surface[2])
			"hide":
				(node as Node3D).visible = on
			"tint":
				var base: Color = item["on"]
				node.set("modulate", base if on else Color(base.r * 0.12, base.g * 0.12, base.b * 0.14, base.a))


## Der Kreis ist tot: endgültig aus, Lichter weg (die Lichtverwaltung schaltet sichtbare Lichter sonst wieder ein),
## Blinker ruhig gestellt, und an einem der Leuchtteile schlägt ein Funke.
func _power_die(items: Array, sparks_left: Array) -> void:
	_power_set(items, false)
	var spark_at := Vector3.INF
	for item: Dictionary in items:
		var node: Variant = item["node"]
		if not is_instance_valid(node):
			continue
		if item["kind"] == "light":
			(node as Node).queue_free()
			continue
		(node as Node).set_meta("blink_enabled", false)   # light_animator.gd: Blinker bleiben dunkel
		if item["kind"] != "facade" and (spark_at == Vector3.INF or randf() < 0.3):
			spark_at = (node as Node3D).global_position
	if spark_at != Vector3.INF and int(sparks_left[0]) > 0 and randf() < 0.8:
		sparks_left[0] = int(sparks_left[0]) - 1
		Fx.sparks(self, spark_at, Color(0.8, 0.9, 1.0), 16, 5.0)


static func _set_lights(lights: Array[Light3D], on: bool) -> void:
	for light in lights:
		if is_instance_valid(light):
			light.visible = on


static func _collect_lights(node: Node, result: Array[Light3D]) -> void:
	if node is Light3D:
		result.append(node)
	for child in node.get_children():
		_collect_lights(child, result)


## Beschädigte Autos qualmen, schwer beschädigte brennen (Rauch und Flammen ziehen beim Fahren nach).
func _on_car_damaged(car) -> void:
	var node: Node3D = car.node
	var ratio: float = car.health / TrafficScript.CAR_HEALTH
	var hood := _hood_of(car)
	if ratio < CAR_SMOKE_BELOW and not node.has_meta("smoke"):
		node.set_meta("smoke", Fx.smoke_plume(node, hood, 0.45, Color(0.13, 0.13, 0.13)))
		if net_bus != null:
			net_bus.call("car_state", NetIds.of(car), 1)   # Multiplayer Stufe 3 (2026-11-18): qualmt
	if ratio < CAR_FIRE_BELOW and not node.has_meta("fire"):
		node.set_meta("fire", Fx.fire(node, hood, 0.5, INF, false, true))
		if net_bus != null:
			net_bus.call("car_state", NetIds.of(car), 2)   # brennt


## Wo am Wagen Rauch und Motorfeuer sitzen: vorn über der Haube. Bei hohen SW-Wagen (Transporter 2,57 m, Laster
## 2,36 m, Feuerwehr 2,02 m) knapp unter der Dachkante – mit fest 0,55 m brannte die Flamme dort im Blech.
func _hood_of(car) -> Vector3:
	var height := float(VehicleBuilder.TYPES.get(car.type_name, {}).get("height", 0.9))
	return Vector3(0.0, maxf(0.55, height - 0.35), -car.half_length * 0.45)


## Ein Auto sichtbar in Brand setzen, OHNE seine Lebenspunkte anzufassen. Öffentlich, weil der
## Flammenwerfer ein Auto anzünden können soll, das noch über CAR_FIRE_BELOW Leben hat – bisher konnte ein
## Auto nur über Schaden brennen, der Flammenwerfer hat es also stumm heruntergeschmolzen.
## MIT LAUFZEIT: Das Motorfeuer oben brennt mit life = INF, weil es dort zum Wrack gehört. Ein durch
## Flammen angezündetes Auto, das dann NICHT zerstört wird, brennt sonst bis zum Ende der Mission weiter.
func burn_car(car) -> void:
	var node: Node3D = car.node
	if not is_instance_valid(node):
		return
	var hood := _hood_of(car)
	if not node.has_meta("smoke"):
		node.set_meta("smoke", Fx.smoke_plume(node, hood, 0.45, Color(0.13, 0.13, 0.13)))
	if node.has_meta("fire"):
		return
	var fire := Fx.fire(node, hood, 0.5, CAR_BURN_TIME, false, true)
	node.set_meta("fire", fire)
	if net_bus != null:
		net_bus.call("car_state", NetIds.of(car), 2)   # Multiplayer Stufe 3 (2026-11-18): angezündet
	# Den Merker wieder abräumen, wenn das Feuer ausgeht: Sonst greift _on_car_wrecked später auf einen
	# freigegebenen Knoten zu (has_meta stimmt, der Verweis darin ist tot) und _on_car_damaged setzt nie
	# wieder eines nach.
	fire.tree_exiting.connect(func() -> void:
		# has_meta zuerst: get_meta(name, null) meldet bei fehlender Meta einen Fehler, statt null zu liefern.
		if is_instance_valid(node) and node.has_meta("fire") and node.get_meta("fire") == fire:
			node.remove_meta("fire"))


## Zerstörtes Auto: wird von der Explosion hochgeschleudert, landet schief, brennt aus und blockiert die Straße.
## Nach WRECK_TIME wird es abgeschleppt (versinkt).
func _on_car_wrecked(node: Node3D) -> void:
	# Zuerst: Büsten entfernen, Kabine aus (car_occupants.gd) – _char legt gleich material_override auf ALLE Meshes, die Kabinen-
	# schale flimmerte sonst mit der Karosserie, und in einem Wrack sitzt niemand. Auch Flugwagen und die Flugstreife (Rumpf „Hull“).
	CarOccupants.strip(node)
	# Maße des Wracks für alle, die es umfahren oder darauf landen wollen (traffic, walker, sky_cars, Flugstreife).
	# Verkehrswagen bringen sie aus VehicleBuilder.TYPES mit (traffic.destroy_car/seize), der Rumpf der Flugstreife nicht.
	if not node.has_meta(WRECK_HALF_META):
		node.set_meta(WRECK_HALF_META, _wreck_half_of(node))
	if net_bus != null and node.has_meta(&"net_id"):
		net_bus.call("car_state", int(node.get_meta(&"net_id")), 3)   # Multiplayer Stufe 3 (2026-11-18): Wrack
	# Mitspieler (net_car_state): traffic.remove_puppet_car hat das Wrack schon eingetragen – nicht doppelt
	if not net_puppet or not _traffic.wrecks.has(node):
		_traffic.add_wreck(node)
	_char(node, WRECK_TIME * 0.7)
	_power_down(node)
	if node.has_meta("fire"):
		Fx.extinguish(node.get_meta("fire"), 0.5)
	node.set_meta("fire", _spawn_fire(node, Vector3(0.0, 0.5, 0.0), 1.0, WRECK_TIME * 0.8, true))
	# Und es blitzt weiter: Kurzschlüsse mit Funkenregen, solange das Wrack brennt (wreck_sparks.gd) – für
	# Autos, Flugwagen und Flugstreifen gleichermaßen, weil alle drei hier ankommen.
	if node.get_node_or_null(WreckSparks.NODE_NAME) == null:
		var sparks = WreckSparks.new()
		sparks.life = WRECK_TIME * 0.8
		node.add_child(sparks)

	# LANDEHÖHE RELATIV: Der Boden unter dem Wrack per Strahl, nicht mehr fest 0,3 m. Ein Flugwagen schlägt
	# zwar am Boden auf (sky_cars.crash), aber der Boden kann Gehweg, Platz oder Bucht sein – mit der festen
	# Höhe steckte das Wrack dort im Belag oder schwebte darüber. Gerechnet wird der Höhenunterschied in
	# Weltkoordinaten und auf die lokale Position übertragen (der Knoten hängt unter "Traffic").
	var start := node.position
	var ground_y := _wreck_ground(node)
	var landing_y: float = start.y + (ground_y + WRECK_REST - node.global_position.y)
	var landing := Vector3(start.x + randf_range(-0.8, 0.8), landing_y, start.z + randf_range(-0.8, 0.8))
	var spin := Vector3(randf_range(-0.35, 0.35), randf_range(-0.8, 0.8), randf_range(-0.45, 0.45))
	# Die Fallzeit wächst mit der Höhe (freier Fall: Wurzel), vom Scheitel 2,8 m über dem Start aus gemessen.
	# Für ein Bodenauto bleibt es bei den bisherigen 0,42 s.
	var drop: float = maxf(start.y + 2.8 - landing_y, 0.1)
	var fall_time: float = 0.42 * sqrt(maxf(drop / 2.8, 1.0))
	var tween := node.create_tween()
	node.set_meta("wreck_tween", tween)   # das Schwarze Loch hält den Ablauf an (seize_wreck)
	tween.tween_property(node, "position", start + Vector3.UP * 2.8, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(node, "rotation", node.rotation + spin, 0.75)
	tween.tween_property(node, "position", landing, fall_time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		Fx.wall_impact(self, node.global_position, Vector3.UP, 0.7)
		_sfx.play_file_at(WeaponStats.sound_path("lampost_blown"), node.global_position, 0.05, -10.0, 0.6))
	tween.tween_interval(WRECK_TIME)
	tween.tween_callback(func() -> void:
		for key: String in ["fire", "smoke"]:
			if node.has_meta(key) and is_instance_valid(node.get_meta(key)):
				Fx.extinguish(node.get_meta(key), 1.0))
	# Abschleppen: 2,5 m unter die eigene Landehöhe versinken (früher fest von 0,3 auf -2,2).
	tween.tween_property(node, "position:y", landing_y - WRECK_SINK, 3.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_traffic.remove_wreck(node)
		node.queue_free())


## Grundriss eines Wracks ohne Maße: halbe Breite (x) und halbe Länge (z) der Karosserie "Body" (vehicle_builder; sonst
## aller Meshes darunter) im Raum des Knotens, um den Ursprung gemessen (Grundflächenmitte, der Bauer zentriert das Modell).
## Einmal je Wrack. Ohne Baum oder Mesh: die alte Streife (1,1 × 2,3) wie traffic.WRECK_REF_HALF.
func _wreck_half_of(node: Node3D) -> Vector2:
	if not node.is_inside_tree():
		return WRECK_HALF_FALLBACK
	var meshes: Array[Node] = []
	var body := node.get_node_or_null("Body") as MeshInstance3D
	if body != null and body.mesh != null:
		meshes.append(body)
	else:
		meshes = node.find_children("*", "MeshInstance3D", true, false)
	var inv := node.global_transform.affine_inverse()
	var hx := 0.0
	var hz := 0.0
	for item: Node in meshes:
		var mi := item as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = (inv * mi.global_transform) * mi.get_aabb()
		hx = maxf(hx, maxf(absf(box.position.x), absf(box.end.x)))
		hz = maxf(hz, maxf(absf(box.position.z), absf(box.end.z)))
	if hx <= 0.0 or hz <= 0.0:
		return WRECK_HALF_FALLBACK
	return Vector2(hx, hz)


## SCHWARZES LOCH (Graviton Gun, combat/black_holes.gd): ein liegendes Wrack aufnehmen. Hält seinen Ablauf an
## (Aufschlag, Brennen, Abschleppen) – settle_wreck setzt ihn am neuen Ort fort. Das Wrack bleibt in
## traffic.wrecks (Hindernis, wo immer es gerade ist). false, wenn es kein laufendes Wrack ist.
func seize_wreck(node: Node3D) -> bool:
	if not is_instance_valid(node) or not _traffic.wrecks.has(node) or not node.has_meta("wreck_tween"):
		return false
	var tween = node.get_meta("wreck_tween")
	node.remove_meta("wreck_tween")
	if tween is Tween and (tween as Tween).is_valid():
		(tween as Tween).kill()
	return true


## Ein aufgenommenes Wrack ist gelandet (vom Aufrufer schon aufrecht auf den Boden gesetzt): kurz nachfedern, dann
## wie in _on_car_wrecked noch eine Weile liegen, ausgehen und abgeschleppt werden. Brennt es nicht mehr, bekommt
## es ein kleines Feuer – es ist eben aus einem Schwarzen Loch gefallen.
func settle_wreck(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	if not node.has_meta("fire") or not is_instance_valid(node.get_meta("fire")):
		node.set_meta("fire", _spawn_fire(node, Vector3(0.0, 0.5, 0.0), 0.7, WRECK_TIME * 0.5, true))
	var ground_y := _wreck_ground(node)
	var landing_y: float = node.position.y + (ground_y + WRECK_REST - node.global_position.y)
	var landing := Vector3(node.position.x, landing_y, node.position.z)
	var tween := node.create_tween()
	node.set_meta("wreck_tween", tween)
	tween.tween_property(node, "position", landing + Vector3.UP * 0.8, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(node, "position", landing, 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_sfx.play_file_at(WeaponStats.sound_path("lampost_blown"), node.global_position, 0.05, -12.0, 0.55))
	tween.tween_interval(WRECK_TIME * 0.5)
	tween.tween_callback(func() -> void:
		for key: String in ["fire", "smoke"]:
			if node.has_meta(key) and is_instance_valid(node.get_meta(key)):
				Fx.extinguish(node.get_meta(key), 1.0))
	tween.tween_property(node, "position:y", landing_y - WRECK_SINK, 3.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_traffic.remove_wreck(node)
		node.queue_free())


## Bodenhöhe (Welt-y) unter einem Wrack: Strahl von knapp über dem Wagen senkrecht nach unten gegen Boden und
## Gehwege (LAYER_GROUND – Häuser, Dächer und Straßenkram zählen nicht). Trifft er nichts (Rand der Welt),
## gilt die Straße, also 0 – genau das, was vorher fest drinstand.
func _wreck_ground(node: Node3D) -> float:
	# Flugwagen auf einem begehbaren Dach (sky_cars setzt "wreck_floor" = Deckhöhe): Der Bodenstrahl fragt nur
	# LAYER_GROUND und ließe das Wrack sonst durch das ganze Haus bis auf die Straße fallen.
	if node.has_meta("wreck_floor"):
		return float(node.get_meta("wreck_floor"))
	var at := node.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * WRECK_GROUND_PROBE,
		Config.LAYER_GROUND)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return Terrain.height_at(at.x, at.z)   # die Straße an dieser Stelle (ohne Gelände 0 wie vorher)
	var ground: Vector3 = hit["position"]
	return ground.y


## Alle Meshes unter node bekommen das verkohlte Material; die Glut erlischt über cool_time Sekunden.
func _char(node: Node3D, cool_time: float) -> void:
	node.set_meta("charred", true)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	for mesh in meshes:
		mesh.material_override = _charred
		mesh.set_instance_shader_parameter("heat", 1.0)
	var tween := node.create_tween()
	tween.tween_method(func(v: float) -> void:
		for mesh in meshes:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter("heat", v), 1.0, 0.0, cool_time)


static func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		_collect_meshes(child, result)


# ==============================================================================
#  STRUKTUREN – Aufnahme
# ==============================================================================

## Zweites Register neben den Häusern (siehe class Struct). Läuft in setup() NACH _scan_buildings, damit
## "ist das schon ein Haus?" eine Nachfrage im Wörterbuch bleibt.
## Gehweg- UND Fahrbahn-Navigation: Die vierzehn Skywalk-Pfeiler hängen unter der Fahrbahn und waren
## deshalb bisher als einzige Bauteile der Stadt überhaupt nicht erreichbar.
func _scan_structures() -> void:
	if _navigation == null:
		return
	_scan_structure_parent(_navigation.sidewalks)
	_scan_structure_parent(_navigation.streets)
	var ruinen := 0
	for s: Struct in _structures:
		if s.ruin:
			ruinen += 1
	# EINE Zeile wie bei der Navigation – die Zahl ist der Prüfwert nach jeder Änderung an den Filtern.
	print("Strukturen: %d aufgenommen (%d Bruch, %d Ruine)" % [_structures.size(), _structures.size() - ruinen, ruinen])


func _scan_structure_parent(parent: Node) -> void:
	if parent == null:
		return
	for child in parent.get_children():
		if not child is StaticBody3D or _by_body.has(child) or _by_struct.has(child):
			continue
		var body := child as StaticBody3D
		# (1) Boden bleibt Boden: Gehwegplatten und Fahrbahn sind die einzigen Körper auf LAYER_GROUND.
		if (body.collision_layer & Config.LAYER_GROUND) != 0:
			continue
		# (2) Ein Haus, das am BoxMesh-Test gescheitert ist, bleibt ein Haus. Es hier aufzunehmen gäbe
		#     demselben Bauwerk zwei Gesundheiten, und der Einsturzpfad liefe zweimal darüber.
		if String(body.name).begins_with("Building"):
			continue
		# (2b) Einzelspieler-Fix (Nutzer freigegeben, 2026-11-22): Die SPIELFELDMAUER der freien Karte (freeform_ground._build_wall:
		#      Meta "field_wall", Körper "FieldWall") ist keine Bruch-Struktur. Ihre Hülle wäre das ganze Feld – jede Explosion,
		#      Flamme und Fallzone im Feld träfe sie voll, und ihr Einsturz (_crush_area über das ganze Feld) tötete JEDE Figur darin,
		#      auch die eigenen Agenten. Bisher nur im Versus abgefangen (Versus-Schalter, mit EIN REGELWERK (E-R) (2026-11-23)
		#      gelöscht), jetzt in allen Modi – diese Zeile ist der EINE Schutz.
		if body.has_meta(&"field_wall") or String(body.name).contains("FieldWall"):
			continue
		# (3) Straßenobjekte gehören props.gd – dieselbe Begründung.
		if _in_prop_group(body):
			continue
		var meshes: Array[MeshInstance3D] = []
		_collect_visible_meshes(body, meshes)
		if meshes.is_empty():
			continue    # reiner Kollisionskörper (SyndikatTurmSchaft1..4, ClutterColliders)
		var hull := _hull_of(meshes)
		if hull.size.y < MIN_STRUCTURE_HEIGHT:
			continue    # flache Platte: Beckenrand, Trittstein, Stufe, Teichkern
		_register_structure(body, meshes, hull)


static func _in_prop_group(node: Node) -> bool:
	for group: String in PROP_GROUPS:
		if node.is_in_group(group):
			return true
	return false


## Alle sichtbaren Meshes unter node, für Hülle und Verkohlen.
## NUR MeshInstance3D: Ein Label3D (der Namenszug eines Wahrzeichens hängt 16 bis 58 m darüber), ein
## Lichtkegel, Partikel oder ein MultiMeshInstance3D (dessen AABB umfasst ALLE Instanzen, also den halben
## Hof) blähten die Hülle auf ein Vielfaches – dann träfe jede Explosion in 50 m Höhe das Wahrzeichen und
## der Schutthaufen läge über dem halben Block.
## UNSICHTBARES bleibt draußen: Es zählt weder zur Hülle noch zum Verkohlen, und ein Körper, unter dem gar
## nichts Sichtbares hängt, wird erst gar nicht aufgenommen.
## An einem eingebetteten StaticBody3D bricht die Suche ab – der ist eine eigene Struktur mit eigener Hülle.
static func _collect_visible_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is StaticBody3D or not child is Node3D:
			continue
		var part := child as Node3D
		if not part.visible or part.has_meta("swo_extra"):
			continue   # swo_extra: Dachaufbauten eines Original-Objekts (swars_object_enterable.gd) – kein swo_damage-Shader
		if part is MeshInstance3D and (part as MeshInstance3D).mesh != null:
			result.append(part)
		_collect_visible_meshes(part, result)


## Hülle im WELTRAUM über alle gesammelten Meshes. Nicht box.mesh.size wie bei den Häusern:
## LandmarkKit.solid_cylinder legt gar kein BoxMesh an (Tanks, Masten, Schornsteine, Kühlturm-Becken,
## Feuerfässer) – über den Box-Weg fielen 21 Körpersorten durch. Dazu kommt, dass viele Wahrzeichen-Körper
## ihren Ursprung NICHT in der Mitte ihrer Silhouette haben (die Arena-Schüssel sitzt im Platzmittelpunkt,
## ihre Geometrie liegt ringsum) – nur die AABB trifft beides.
static func _hull_of(meshes: Array[MeshInstance3D]) -> AABB:
	var hull := AABB()
	var first := true
	for mesh: MeshInstance3D in meshes:
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		if first:
			hull = box
			first = false
		else:
			hull = hull.merge(box)
	return hull


func _register_structure(body: StaticBody3D, meshes: Array[MeshInstance3D], hull: AABB) -> void:
	var s := Struct.new()
	s.body = body
	var center := hull.get_center()
	s.base = Vector3(center.x, hull.position.y, center.z)
	s.size = hull.size
	s.meshes = meshes
	for mesh: MeshInstance3D in meshes:
		s.originals.append(mesh.material_override)
	s.ruin = _is_ruin(String(body.name))
	var volume := hull.size.x * hull.size.y * hull.size.z
	s.max_health = clampf(STRUCT_HEALTH_BASE + volume * STRUCT_HEALTH_PER_M3, STRUCT_HEALTH_MIN, STRUCT_HEALTH_MAX)
	if s.ruin:
		s.max_health *= RUIN_HEALTH_FACTOR
	s.health = s.max_health
	# Schutt und Einsturztiefe rechnen seit den Original-Objekten ab ground_y – für die alten Strukturen ist das ihr
	# Fuß, genau wie vorher.
	s.ground_y = s.base.y
	s.bottom_y = s.base.y
	if _nid_open:
		s.nid = _nid_str   # Multiplayer Stufe 3 (2026-11-18): Aufbau-Reihenfolge, gemeinsam mit den Original-Objekten
		_nid_str += 1
	_structures.append(s)
	_by_struct[body] = s
	_grid_add(_grid_structs, s, s.base, s.size, s.cells)


static func _is_ruin(body_name: String) -> bool:
	for prefix: String in STRUCTURE_RUINS:
		if body_name.begins_with(prefix):
			return true
	return false


# ==============================================================================
#  STRUKTUREN – Schaden
# ==============================================================================

## Struktur zu einem getroffenen Körper – oder null. O(1): EIN Wörterbuchzugriff und kein Lauf über die
## Elternkette wie bei _building_of. Diese Funktion hängt am heißesten Pfad des Spiels; jeder Schuss, jeder
## Strahl und jeder Flammenstoß fragt hier an.
## Den Formindex liefert die Physik mit; Strukturen haben genau eine Kollisionsform, er bleibt ungenutzt.
func structure_of(collider: Object, _shape_index := -1) -> Struct:
	var s: Struct = _by_struct.get(collider)
	return s


## Ist dieser Gebäude- oder Strukturkörper zerstört? Für die Nachschub-Sperre der Zentralen (faction_squads, 1-s-Takt).
## O(1), zwei Wörterbuchzugriffe. Zählt als zerstört:
##   - freigegebener Körper (Haus nach _finish_collapse, Bruch-Struktur nach _finish_structure),
##   - Haus, dessen Einsturz läuft oder beschlossen ist (collapsed/collapsing) – die Zentrale fällt mit dem Beginn,
##   - Struktur zerstört, sinkend oder beschlossen (destroyed/sinking/collapsing) – das deckt die ausgebrannten
##     Ruinen-Kerne (STRUCTURE_RUINS: Polizei, Kaserne, Versteck, Syndikat-Turm) ab, deren Körper stehen bleibt.
## Unbekannte Körper (nie registriert) gelten als stehend. Freigegebene Körper prüft der Aufrufer besser vorher mit
## is_instance_valid – ein freigegebenes Objekt passt nicht mehr auf den Parametertyp.
func is_body_destroyed(body: Node) -> bool:
	if body == null or not is_instance_valid(body):
		return true
	var b: Building = _by_body.get(body)
	if b != null:
		return b.collapsed or b.collapsing
	var s: Struct = _by_struct.get(body)
	if s != null:
		return s.destroyed or s.sinking or s.collapsing
	return false


## Der EINZIGE Eingang für Strukturschaden – von allem: Kugeln, Laser, Lanze, Graviton, Keule, Flammen,
## Explosionen. explosive = true macht den Einschlag größer und setzt immer einen Brandfleck.
## effect = false: keine Funken am Einschlag (die Kugel bringt ihren eigenen mit, combat._bullet_impact); Brandflecken bleiben.
func damage_structure(s: Struct, amount: float, point: Vector3, dir: Vector3, normal: Vector3,
		explosive := false, effect := true) -> void:
	# Versteckt (Missionsobjekt, das erst per Skript erscheint): Es ist nicht da – auch kein Treffer-Effekt
	# (EIN REGELWERK (E-R) (2026-11-23), G8: die Versus-Bedingung der Spielfeldmauer ist weg – die Mauer ist keine Struktur mehr)
	if s == null or s.collapsing or s.hidden:
		return
	# Kipprichtung und Art des letzten Treffers merken: Ein Schild kippt vom Schützen weg, und Scherben einer
	# Explosion fliegen weiter als die eines Schusses (Original-Objekte, _shatter_library).
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.0001:
		s.last_dir = flat.normalized()
	s.blast = explosive
	# Streift ein Schuss eine Kante, kann die gelieferte Normale entarten (Länge 0). Dann zeigt die
	# Gegenrichtung des Schusses nach draußen – sonst säßen Funken und Brandfleck im Inneren der Wand.
	var face := normal
	if face.length_squared() < 0.01:
		face = -dir.normalized()
	if s.destroyed:
		_struct_hit_effect(s, point, face, explosive, effect)
		return    # ausgebrannte Ruine: getroffen wird sie weiter, kaputtzumachen ist nichts mehr
	s.health -= amount
	if net_bus != null:
		_net_str_hit(s, point, face, explosive)   # Multiplayer Stufe 3 (2026-11-18): STR_HIT, höchstens 4 Hz je Struktur
	_struct_hit_effect(s, point, face, explosive, effect)
	var ratio := maxf(0.0, s.health / s.max_health)
	# Original-Objekte verkohlen NICHT über das Material: 124 ausgestanzte Zäune und alles Glas würden mit dem
	# deckenden Kohle-Shader zu schwarzen Platten. Ihr Schaden läuft über den Instanz-Parameter des eigenen Shaders.
	if s.library:
		_show_swo_damage(s, 1.0 - ratio)
	else:
		_show_char(s, 1.0 - ratio)
	if ratio <= 0.0:
		_destroy_structure(s)
		return
	# Brandstellen erst, wenn das Teil wirklich angeschlagen ist – oder bei einem Treffer, der ein Drittel
	# seiner Substanz auf einmal wegnimmt (dieselbe Regel wie bei den Häusern, _damage_building).
	if ratio < FIRE_BELOW or amount > s.max_health * 0.3:
		_add_struct_fire(s, point + face * 0.4, clampf(s.size.y / 8.0, 0.6, 1.8))


## Funken am Einschlag und – sparsam – ein Brandfleck. Gedrosselt wie die Treffer-Effekte in props.gd:
## Eine Minigun trifft siebzehnmal je Sekunde, und jeder Effekt ist ein eigener Partikel-Knoten.
## effect = false: Kugeltreffer – die Funken kommen von impacts.gd, hier nur der Brandfleck.
func _struct_hit_effect(s: Struct, point: Vector3, normal: Vector3, explosive: bool, effect := true) -> void:
	var now := Time.get_ticks_msec()
	if now - s.mark_ms < STRUCT_MARK_MS:
		return
	s.mark_ms = now
	if explosive:
		Fx.wall_impact(self, point, normal, 1.4)
	elif effect:
		Fx.sparks(self, point, Color(1.0, 0.72, 0.35), 8, 4.5)
	if s.marks < STRUCT_MARKS_MAX and (explosive or s.health < s.max_health * 0.7):
		s.marks += 1
		Marks.scorch_mark(self, point + normal * 0.02, normal, randf_range(1.0, 2.2))


## Sichtbarer Schaden einer Struktur. Die Häuser-Blende (_show_damage) liefe hier ins Leere: b.geometry ist
## bei einer Struktur immer leer, weil _collect_facades nur facade.gdshader annimmt – der Tween liefe 0,6 s
## und schriebe auf nichts. Stattdessen verkohlt eine WACHSENDE Teilmenge der Meshes.
## KEIN TWEEN: Der Materialtausch ist ein Sprung und kein Übergang, und der gesparte Tween-Platz ist genau
## der, der bei vielen gleichzeitigen Einstürzen knapp wird (81 -> 560 Tweens, Bildzeit 26 -> 50 ms).
## NUR NACH OBEN: Ein Wahrzeichen wird nicht wieder sauber, solange es steht.
func _show_char(s: Struct, target: float) -> void:
	if target <= s.shown:
		return
	s.shown = target
	if target < STRUCT_CHAR_BEGIN:
		return
	var share := (target - STRUCT_CHAR_BEGIN) / (1.0 - STRUCT_CHAR_BEGIN) * STRUCT_CHAR_SHARE
	var want := int(ceilf(s.meshes.size() * share))
	while s.charred < want and s.charred < s.meshes.size():
		var mesh: MeshInstance3D = s.meshes[s.charred]
		s.charred += 1
		_char_mesh(mesh, 0.0)   # kalter Ruß, es glimmt noch nichts


## Ein Mesh auf das verkohlte Material umstellen.
## DER MERKER IST DER HAKEN: Die Röntgen- und Aufschnitt-Ansicht der Innenräume tauscht material_override
## ebenfalls und merkt sich das vorige Material in einem Meta, um es später zurückzustellen. Wahrzeichen
## sind genau die Bauten, die man betreten kann – wer den Merker nicht mitzieht, steht einmal drin und
## kommt heraus, und die ausgebrannte Ruine leuchtet wieder in Originalfarbe.
func _char_mesh(mesh: MeshInstance3D, heat: float) -> void:
	if not is_instance_valid(mesh):
		return
	mesh.material_override = _charred
	mesh.set_instance_shader_parameter("heat", heat)
	for key: String in ["cut_material", "material", "occluder_material"]:
		if mesh.has_meta(key):
			mesh.set_meta(key, _charred)


func _add_struct_fire(s: Struct, pos: Vector3, size: float, force := false) -> void:
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Mitspieler – Brände kommen als FIRE (net_fire)
	_prune(s.fires)
	if not force and (s.fires.size() >= MAX_FIRES_PER_STRUCTURE or _fire_total >= MAX_FIRES):
		return
	for fire in s.fires:
		if fire.global_position.distance_to(pos) < 2.5:
			return  # brennt dort schon
	# Ohne eigenes Licht: Die zehn Plätze für Brände mit Licht gehören den Häusern und den Wracks.
	var life := BUILDING_FIRE_TIME * randf_range(0.6, 1.0)   # benannt für FIRE, derselbe Würfel an derselben Stelle
	s.fires.append(_spawn_fire(self, pos, size, life, false, false))
	if net_bus != null and s.nid >= 0:
		net_bus.call("fire", 2, s.nid, pos, size, life)   # Multiplayer Stufe 3 (2026-11-18)


# ==============================================================================
#  STRUKTUREN – Zerstörung
# ==============================================================================

func _destroy_structure(s: Struct) -> void:
	if s.destroyed or s.collapsing:
		return
	if s.library:
		_destroy_library(s)   # eigenes Zerstörbild je Klasse (Absturz, Zerspringen, Explosion, Ausbrennen)
		return
	if net_bus != null and s.nid >= 0:
		net_bus.call("str_destroy", s.nid, 1 if s.ruin else 0)   # Multiplayer Stufe 3 (2026-11-18): Ruine bzw. Bruch
	s.health = 0.0
	if s.ruin:
		_burn_out(s)
		return
	s.collapsing = true
	# Wie bei den Häusern: die ersten Einstürze einer Explosion sofort, der Rest über die Warteschlange.
	var now := _instant_left > 0 and Engine.get_process_frames() == _instant_frame
	if now:
		_instant_left -= 1
	_defer(_collapse_structure.bind(s), now)


## RUINE: bleibt stehen und brennt aus. Alle Meshes verkohlen, damit gehen auch die Leuchtschriften und
## Leuchtbänder dieses Körpers aus (charred.gdshader hat nur noch Glut in den Rissen), alle Lichter darunter
## erlöschen, Brandstellen und Ruß bleiben – aber nichts sinkt.
## BEWUSST ENDGÜLTIG: Die Ursprungsmaterialien bleiben zwar gemerkt, niemand setzt sie zurück. Eine
## ausgebrannte Pagode, die ihre Leuchtschrift behält, wäre falsch – die Zerstörung ist der Endzustand.
## Gedimmt wird dabei NICHTS: Die Landmark-Materialien kommen aus Caches und gehören der ganzen Stadt;
## angefasst wird nur material_override je Mesh.
## GRENZE, die man kennen muss: Zier, die nicht AM Körper hängt, sondern als Geschwister-Knoten daneben
## liegt (die Deko-Gruppen der Wahrzeichen, die Sammel-Meshes der Höfe), bleibt hell. Sie gehört keinem
## Struktur-Eintrag; vor einer verkohlten Wand kann also eine leuchtende Fassung stehen bleiben.
func _burn_out(s: Struct) -> void:
	s.destroyed = true
	for mesh: MeshInstance3D in s.meshes:
		_char_mesh(mesh, 1.0)
	s.charred = s.meshes.size()
	# Die Glut in den Rissen erlischt über CHAR_COOL_TIME – derselbe Weg wie bei Figuren und Autowracks.
	var meshes := s.meshes
	var tween := create_tween()
	tween.tween_method(func(v: float) -> void:
		for mesh: MeshInstance3D in meshes:
			if is_instance_valid(mesh):
				mesh.set_instance_shader_parameter("heat", v), 1.0, 0.0, CHAR_COOL_TIME)
	if is_instance_valid(s.body):
		_power_down(s.body, true)
	for i in MAX_FIRES_PER_STRUCTURE:
		var spot := s.base + Vector3(randf_range(-0.3, 0.3) * s.size.x, s.size.y * randf_range(0.2, 0.7),
			randf_range(-0.3, 0.3) * s.size.z)
		_add_struct_fire(s, spot, clampf(minf(s.size.x, s.size.z) / 5.0, 0.8, 2.0), true)
	Fx.scorch(self, Vector3(s.base.x, s.base.y + 0.05, s.base.z), maxf(s.size.x, s.size.z) * 0.5)
	_collapse_impact_sfx(s.base, collapse_weight(s.size))
	# Aus dem Raster heraus: An einer ausgebrannten Ruine ist nichts mehr zu tun, sie muss in keiner
	# Explosion und keinem Flammenkegel mehr auftauchen. Im Wörterbuch bleibt sie, damit ein Treffer
	# weiterhin zugeordnet wird (und in damage_structure sauber abprallt).
	_grid_remove(_grid_structs, s, s.cells)
	if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Mitspieler meldet nichts
		structure_destroyed.emit(s.base)


## BRUCH: stürzt ein wie ein Haus – ohne die Haus-Schritte, die bei einer Struktur ins Leere laufen:
##   - keine Fassaden-Blende und keine Scheiben (b.geometry wäre leer, es gäbe nichts zu schreiben),
##   - kein Innenraum-Abmelden (_interiors kennt nur Häuser),
##   - keine Sockel-Verkettung und KEINE Kettenreaktion: Strukturen stehen zu Hunderten dicht beieinander
##     (vierzehn Skywalk-Pfeiler in einer Reihe, acht Mauerläufe je Kaserne, vier Kühltürme nebeneinander);
##     ein Mast, der die Nachbarmauer mitreißt, legt in einer Sekunde einen ganzen Hof um.
## SCHUTT AM FUSS DES TEILS statt auf Straßenniveau: _rubble_level kennt nur "Sockel steht" oder 0,1 m. Ein
## Teil, das in 30 m Höhe beginnt, sänke sonst bis auf die Straße und fiele sichtbar durch alles hindurch.
## Beben und Sturzdauer wachsen mit der Höhe: Ein 2,6 m hoher Poller soll nicht 3,8 Sekunden lang sinken.
func _collapse_structure(s: Struct) -> void:
	# Merker "sinking" statt "destroyed": Ein Original-Objekt kann schon als stehendes Wrack zerstört sein und trotzdem
	# noch einstürzen (sein Träger bricht weg). Für die alten Strukturen ist beides dasselbe.
	if s.sinking:
		return
	s.sinking = true
	s.destroyed = true
	if s.library:
		_show_swo_damage(s, 1.0)
		# Begehbares Original-Gebäude: wie ein Haus bei den Innenräumen abmelden (holt die Insassen vor die Tür)
		var core := _swo_core(s.spec)
		if core != null:
			core.visible = false   # Türrahmen und Plakette hängen am Kern – sie sinken nicht mit der Hülle
		if core != null and _interiors != null:
			_defer(func() -> void:
				if _interiors != null and is_instance_valid(core):
					_interiors.remove_building(core))
	else:
		_show_char(s, 1.0)
		# Begehbare Bruch-Struktur (Tempeltor = Zentrale der Kirche, LandmarkKit.make_enterable): wie ein Haus bei den
		# Innenräumen abmelden, sonst schweben Agenten auf Dach oder Etage über dem sinkenden Körper. Nur wenn der Körper
		# selbst ein Eintrag ist – remove_building meldet sonst auch fremde Körper ab (building_removed).
		var enterable = s.body   # untypisiert: ein schon freigegebener Körper darf hier ankommen
		var entry = null
		if _interiors != null and is_instance_valid(enterable):
			entry = _interiors.entry_of_collider(enterable)
		if entry != null and entry.body == enterable:
			_defer(func() -> void:
				if _interiors != null and is_instance_valid(enterable):
					_interiors.remove_building(enterable))
	# WAS SINKT: bei Original-Objekten die ganze Wurzel – Meshes und Körper hängen darunter, ein Tween nur auf dem
	# Körper ließe das Bild stehen. Sonst der Körper selbst wie bisher.
	var body: Node3D = null
	if s.library and is_instance_valid(s.mover):
		body = s.mover
	elif is_instance_valid(s.body):
		body = s.body
	if body == null:
		_finish_structure(s)
		return
	var start := body.position
	# ANFANGSLAGE MERKEN, anders als bei den Häusern. Häuser stehen alle achsparallel, ihre Basis ist die
	# Einheitsbasis – bei Strukturen nicht: Der Hideout-Wachturm steht schief, Container und Wrack sind
	# gedreht, Pagodenstufen stehen zur Straße. `body.basis = Basis(...)` würde sie im ersten Bild des
	# Sturzes gerade rücken (und eine Skalierung platt machen); die Neigung wird deshalb ANGEHÄNGT.
	var start_basis := body.basis
	# BODEN statt Fuß: Original-Objekte kennen den Boden unter ihrer Grundfläche (Meta "ground"); bei den alten
	# Strukturen ist ground_y ihr Fuß (_register_structure), die Rechnung bleibt dort gleich.
	var ground := s.ground_y
	var depth := s.base.y - ground + s.size.y + 0.5
	var weight := collapse_weight(s.size)
	var gain := collapse_gain(weight)
	_collapse_rumble_sfx(s.base, weight)
	_power_down(body, true)
	_set_gi_off(body)  # bewegte Geometrie würde die Globalbeleuchtung ständig neu berechnen lassen
	var dust_at := Vector3(s.base.x, ground, s.base.z)
	var dust_size := Vector2(s.size.x, s.size.z)
	var dust_height := s.size.y
	# Original-Objekte zittern nur kurz: _release hat ihre Körper schon abgeschaltet, wer darauf stand, fällt
	# bereits – ein langes Beben ließe ihn sichtbar durch ein noch stehendes Deck sinken.
	var shake := SWO_FALL_SHAKE if s.library else COLLAPSE_SHAKE_TIME * 0.6
	var fall := COLLAPSE_TIME * clampf(s.size.y / 20.0, 0.35, 1.0)
	_defer(func() -> void:
		Fx.collapse_dust(self, dust_at, dust_size, dust_height, shake + fall))
	var tilt_axis := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var tilt := deg_to_rad(randf_range(4.0, 11.0))
	# Brockenzahl aus der Grundfläche: ein Mast wirft drei Brocken ab, eine Turbinenhalle die vollen 26.
	var chunks := clampi(int(s.size.x * s.size.z / 3.0), 3, FALLING_CHUNKS)
	var tween := body.create_tween()
	var rumble := [0]
	# 1) Beben – das Beben ist schwächer als bei einem Hochhaus (Faktor 0,6), es fällt ja weniger Masse
	tween.tween_method(func(t: float) -> void:
		body.position = start + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.12 * t
		_rumble(s.base, lerpf(Config.COLLAPSE_SHAKE_TREMBLE.x, Config.COLLAPSE_SHAKE_TREMBLE.y, t) * 0.6 * gain, rumble),
		0.3, 1.0, shake)
	# Wer AUF dem Objekt stand (s.spared, _release), fällt mit und wird nicht verschüttet
	tween.tween_callback(func() -> void: _crush_area(s.base, s.size, s.spared))
	# 2) Sturz: beschleunigt nach unten, leicht kippend; Brocken brechen an der sinkenden Oberkante ab
	var spawned := [0]
	tween.tween_method(func(t: float) -> void:
		body.position = start + Vector3.DOWN * depth * t * t
		body.basis = Basis(tilt_axis, tilt * t) * start_basis
		_rumble(s.base, lerpf(Config.COLLAPSE_SHAKE_FALL.x, Config.COLLAPSE_SHAKE_FALL.y, t) * 0.6 * gain, rumble)
		while spawned[0] < int(chunks * minf(1.0, t * 1.4)):
			spawned[0] += 1
			_break_off_chunk_at(s.base, s.size, null, s.base.y + s.size.y - depth * t * t, ground),
		0.0, 1.0, fall)
	tween.tween_callback(_finish_structure.bind(s))


func _finish_structure(s: Struct) -> void:
	for fire in s.fires:
		if is_instance_valid(fire):
			Fx.extinguish(fire, 1.0)
	s.fires.clear()
	_build_rubble_at(s.base, s.size, s.ground_y, null)
	var weight := collapse_weight(s.size)
	_collapse_impact_sfx(s.base, weight)
	if Fx.shake_callback.is_valid():
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_IMPACT * Config.COLLAPSE_SHAKE * collapse_gain(weight), s.base)  # es schlägt auf
	if s.library:
		_finish_library(s)   # alle Körper austragen, die ganze Wurzel freigeben
		return
	if is_instance_valid(s.body):
		_by_struct.erase(s.body)
		s.body.queue_free()
	# Vollständig austragen: aus dem Raster, aus der Liste und die Mesh-Verweise lösen. Sonst zeigt ein
	# Rastertreffer später auf einen Eintrag, dessen Körper schon freigegeben ist.
	_grid_remove(_grid_structs, s, s.cells)
	_structures.erase(s)
	s.meshes.clear()
	s.originals.clear()
	if not net_puppet:   # Multiplayer Stufe 3 (2026-11-18): Mitspieler meldet nichts
		structure_destroyed.emit(s.base)


# ==============================================================================
#  ORIGINAL-OBJEKTE – Aufnahme (Bibliothek swars_objects.gd, city_edits)
# ==============================================================================

## Die Original-Objekte der Mission als Strukturen anmelden. city_edits hängt an jede Objektwurzel das Meta "swo"
## (Klasse aus SwarsObjectPhysics: route, smash, health, deck, on, ground, bottom, elevated ...). Hier landen nur die
## mit route "struct" – "prop" und "loose" meldet props.gd selbst an (ein Objekt mit zwei Gesundheiten ist ein
## Fehler), smash "none" ist unzerstörbar.
## JEDER Körper der Wurzel ("Collision" UND "Deck") steht in _by_struct: Kugeln und Strahlen finden das Objekt über
## das bestehende structure_of in O(1), egal ob sie die Brüstung oder die Fahrbahn einer Brücke treffen.
## MIN_STRUCTURE_HEIGHT gilt hier NICHT: Ein flaches Straßenstück auf Stelzen ist trotzdem ein Objekt.
func _register_library(tree: SceneTree) -> void:
	if tree == null:
		return
	var added: Array[Struct] = []
	var counts := {"collapse": 0, "shatter": 0, "explode": 0, "ruin": 0}
	var walkable := 0
	var prop_route := 0
	var loose := 0
	var immortal := 0
	for node in tree.get_nodes_in_group("swars_objects"):
		var root := node as Node3D
		if root == null or not root.has_meta("swo"):
			continue
		var meta: Variant = root.get_meta("swo")
		if not meta is Dictionary:
			continue
		var spec: Dictionary = meta
		var route := String(spec.get("route", ""))
		if route == "loose":
			loose += 1
		elif route == "prop":
			prop_route += 1
		if String(spec.get("smash", "")) == "none":
			immortal += 1
			continue
		if route != "struct":
			continue
		var s := _register_library_struct(root, spec)
		added.append(s)
		counts[s.mode] = int(counts.get(s.mode, 0)) + 1
		if String(spec.get("physics", "")) == "walkable":
			walkable += 1
	# ZWEITER DURCHGANG – Reiter: Erst jetzt stehen alle Träger im Register, gleich in welcher Reihenfolge die Gruppe
	# die Wurzeln liefert. Nur Struktur auf Struktur; was klein ist und auf einem Deck steht, fällt über props.drop_from.
	for s: Struct in added:
		var on := String(s.spec.get("on", ""))
		if on == "" or not _by_mission.has(on):
			continue
		var carrier: Struct = _by_mission[on]
		if carrier != s:
			carrier.riders.append(s)
	if added.is_empty() and prop_route == 0 and loose == 0 and immortal == 0:
		return   # Mission ohne Original-Objekte: keine Zeile
	print("Original-Objekte: %d Strukturen (Einsturz %d, Glas %d, Explosiv %d, Ruine %d, begehbar %d), %d Props, %d lose, %d unzerstörbar" % [
		added.size(), counts["collapse"], counts["shatter"], counts["explode"], counts["ruin"], walkable,
		prop_route, loose, immortal])


func _register_library_struct(root: Node3D, spec: Dictionary) -> Struct:
	var s := Struct.new()
	s.library = true
	s.mover = root
	s.spec = spec
	for body_name: String in ["Collision", "Deck"]:
		var body := root.get_node_or_null(body_name) as StaticBody3D
		if body != null:
			s.bodies.append(body)
	# BEGEHBARES ORIGINAL-GEBÄUDE (swars_object_enterable.gd): Der Kern mit Wänden und Etagen ist ein eigener Körper unter den
	# Gehwegen – Treffer darauf gehen an dieses Objekt, und er stürzt mit ein (_collapse_structure, _finish_library)
	var core := _swo_core(spec)
	if core != null:
		s.bodies.append(core)
	if not s.bodies.is_empty():
		s.body = s.bodies[0]
	var meshes: Array[MeshInstance3D] = []
	_collect_visible_meshes(root, meshes)
	var hull: AABB
	if meshes.is_empty():
		# Kein sichtbares Mesh (Modell fehlt neben der exe): Katalogmaße um den Ursprung, gedreht wie das Objekt
		var size := _v3(spec.get("size"), Vector3.ONE)
		var xform := Transform3D(root.global_basis.orthonormalized(), root.global_position)
		hull = xform * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	else:
		hull = _hull_of(meshes)
	var center := hull.get_center()
	s.base = Vector3(center.x, hull.position.y, center.z)
	s.size = hull.size
	s.meshes = meshes
	for mesh: MeshInstance3D in meshes:
		s.originals.append(mesh.material_override)
	var smash := String(spec.get("smash", "collapse"))
	s.mode = smash if smash in ["ruin", "shatter", "explode"] else "collapse"
	s.ruin = s.mode == "ruin"
	var health := float(spec.get("health", 0.0))
	if health <= 0.0:
		# Rückfall: dieselbe Formel wie bei den Wahrzeichen-Körpern (_register_structure)
		var volume := hull.size.x * hull.size.y * hull.size.z
		health = clampf(STRUCT_HEALTH_BASE + volume * STRUCT_HEALTH_PER_M3, STRUCT_HEALTH_MIN, STRUCT_HEALTH_MAX)
		if s.ruin:
			health *= RUIN_HEALTH_FACTOR
	s.max_health = health
	s.health = health
	s.deck = int(spec.get("deck", -1))
	s.bottom_y = float(spec.get("bottom", hull.position.y))
	s.ground_y = float(spec.get("ground", s.bottom_y))
	s.elevated = bool(spec.get("elevated", false))
	s.explode = _v2(spec.get("explode"), Vector2.ZERO)
	s.glass = bool(spec.get("glass", false))
	if _nid_open:
		s.nid = _nid_str   # Multiplayer Stufe 3 (2026-11-18): Aufbau-Reihenfolge
		_nid_str += 1
	_structures.append(s)
	for body: StaticBody3D in s.bodies:
		_by_struct[body] = s
	_grid_add(_grid_structs, s, s.base, s.size, s.cells)
	var mission_id := String(spec.get("mission_id", ""))
	if mission_id != "":
		_by_mission[mission_id] = s
	return s


## Kernkörper eines begehbaren Original-Gebäudes (Meta "swo".core_id, swars_object_enterable.gd) oder null.
static func _swo_core(spec: Dictionary) -> StaticBody3D:
	var id := int(spec.get("core_id", 0))
	if id == 0:
		return null
	return instance_from_id(id) as StaticBody3D


## Metawerte robust lesen: city_edits schreibt Godot-Typen, ein von Hand geschriebenes Meta kann ein Array sein.
static func _v3(value: Variant, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


static func _v2(value: Variant, fallback: Vector2) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


## Alle Figuren, die etwas treffen kann: Passanten und Agenten. Frische Liste – nur für seltene Ereignisse.
func _walkers() -> Array:
	var result: Array = []
	if _crowd != null:
		result.append_array(_crowd.pedestrians)
	if _squad != null:
		result.append_array(Squads.all_agents())   # Multiplayer Stufe 0 (2026-11-17): alle Trupps
	return result


# ==============================================================================
#  ORIGINAL-OBJEKTE – Schaden und Zerstörung
# ==============================================================================

## Sichtbarer Schaden eines Original-Objekts über den Instanz-Parameter swo_damage (swars_object.gdshaderinc):
## fleckiger Ruß ab 0,3, das Leuchten erlischt zwischen 0,55 und 0,95, Bildschirme flackern und springen ab 0,5, Glas
## fällt ab 0,95 heraus. Die Materialien selbst gehören allen Objekten und werden NIE angefasst.
## Nur nach oben und in Schritten (SWO_DAMAGE_STEP); die Schwelle SWO_SHATTER_AT wird immer gezeigt, sonst sprängen die
## Bildschirme eines halb zerschossenen Billboards erst beim nächsten Treffer.
func _show_swo_damage(s: Struct, target: float) -> void:
	var v := clampf(target, 0.0, 1.0)
	if v <= s.damage_shown:
		return
	var crossing := s.damage_shown < SWO_SHATTER_AT and v >= SWO_SHATTER_AT
	if v - s.damage_shown < SWO_DAMAGE_STEP and not crossing and v < 1.0:
		return
	s.damage_shown = v
	s.shown = v
	for mesh in s.meshes:
		if is_instance_valid(mesh):
			mesh.set_instance_shader_parameter("swo_damage", v)


## Zerstörbild eines Original-Objekts nach seiner Klasse (Meta "smash", SwarsObjectPhysics):
##   ruin     brennt aus und bleibt stehen (Ruinen, Monumente)
##   explode  geht hoch (Fahrzeugwracks, Tanks, Geschützstände) – die Druckwelle zieht Nachbarn mit
##   shatter  Glas und Bildschirme zerspringen; hohe Schilder kippen danach um, Röhren bleiben als toter Rahmen
##   collapse sinkt in sich zusammen wie eine Struktur – oder STÜRZT AB, wenn es erhöht steht oder sein Träger weg ist
## Erhöhte oder getragene Objekte stürzen nach dem Effekt immer ab (elevated, forced_fall). Ein schon stehendes Wrack
## (Ruine, Fahrzeugwrack, toter Rahmen) stürzt nur noch ab, wenn sein Träger wegbricht.
func _destroy_library(s: Struct) -> void:
	if s.collapsing or s.sinking:
		return
	if s.destroyed:
		if s.forced_fall:
			if net_bus != null and s.nid >= 0:
				net_bus.call("str_destroy", s.nid, 3 | 16)   # Multiplayer Stufe 3 (2026-11-18): Wrack stürzt ab
			_release(s)
			_fall_library(s, 0.5)
		return
	if net_bus != null and s.nid >= 0:
		_net_library_sent(s)   # Multiplayer Stufe 3 (2026-11-18): STR_DESTROY nach Klasse
	s.health = 0.0
	match s.mode:
		"ruin":
			_burn_out_library(s)
			if s.forced_fall:
				_release(s)
				_fall_library(s)
		"explode":
			_explode_library(s)
		"shatter":
			_shatter_library(s)
		_:
			_release(s)
			if s.elevated or s.forced_fall:
				_fall_library(s)
			else:
				# Am Boden: der gewohnte Struktur-Einsturz, mit der Wurzel als bewegtem Teil. Die ersten Einstürze
				# einer Explosion sofort, der Rest über die Warteschlange (wie _destroy_structure).
				s.collapsing = true
				var now := _instant_left > 0 and Engine.get_process_frames() == _instant_frame
				if now:
					_instant_left -= 1
				_defer(_collapse_structure.bind(s), now)


## DAS OBJEKT GIBT NACH – genau einmal, vor jedem Absturz oder Einsturz:
##   1. Navigation: Nur das eigene Deck-Bit geht aus (CityNavigation.kill_deck). Die Karte der Welt bleibt unberührt –
##      jede Regionsänderung kostete gemessen 5,2 bis 6,5 s Standbild. Figuren, deren Weg darüber führt, planen neu.
##   2. Alle Körper aus: Wache Figuren darauf fallen im nächsten Physikschritt über ihre eigene Schwerkraft.
##   3. Figuren darauf (Grundfläche + 0,3 m, vom Fuß bis SWO_HEADROOM über der Oberkante, nicht auf dem Boden): Sie
##      werden verschont statt verschüttet (s.spared), Schlafende geweckt, Liegende (tot, betäubt) fallen per Tween.
##   4. Straßenobjekte darauf fallen (props.drop_from).
##   5. Leichenteile, Waffen und loser Müll darauf werden geweckt – Jolt weckt nichts, dessen Stütze verschwindet.
##   6. Reiter (Strukturen auf diesem Objekt) stürzen SWO_STAGE_DELAY später mit ab.
## EINE Schleife über alle Figuren und EINE Formabfrage: unter 0,5 ms, und das nur beim Zerstören.
func _release(s: Struct) -> void:
	if s.released:
		return
	s.released = true
	if s.deck >= 0 and _navigation != null and _navigation.has_method("kill_deck"):
		var bit := int(_navigation.kill_deck(s.deck))
		if bit != 0 and not net_puppet:   # net_puppet: Multiplayer Stufe 3 – Puppen planen keine Wege
			_queue_repath(s.deck, bit)
	var exclude: Array[RID] = []
	for body in s.bodies:
		if is_instance_valid(body):
			body.collision_layer = 0
			body.collision_mask = 0
			exclude.append(body.get_rid())
	var half := Vector2(s.size.x, s.size.z) * 0.5 + Vector2.ONE * 0.3
	var top := s.base.y + s.size.y
	var y_min := s.bottom_y - 0.5
	var y_max := top + SWO_HEADROOM
	# Multiplayer Stufe 3 (2026-11-18): Mitspieler – Figuren sind Puppen (Lage vom Host), keine Liste, kein Wecken
	for w in (_walkers() if not net_puppet else []):
		if not is_instance_valid(w) or w.in_vehicle != null:
			continue
		var p: Vector3 = w.global_position
		if absf(p.x - s.base.x) > half.x or absf(p.z - s.base.z) > half.y or p.y < y_min or p.y > y_max:
			continue
		# Wer auf dem Boden neben oder unter dem Objekt steht, stand nicht darauf: Er bleibt im Verschüttungsbereich
		# des Einsturzes. Ohne diese Probe verschonte ein am Boden einstürzendes Objekt jeden in seiner Grundfläche.
		if p.y - Terrain.ground_at(p.x, p.z) < 0.4:
			continue
		s.spared.append(w)
		if w.process_mode == Node.PROCESS_MODE_DISABLED and w.has_method("wake"):
			w.wake(4.0)
		if w.is_down:
			_drop_corpse(w, exclude)
	if props != null:
		props.drop_from(Vector3(s.base.x, 0.0, s.base.z), half, s.bottom_y - 0.3, y_max)
	var band_low := maxf(y_min, s.ground_y + 0.2)
	var box := BoxShape3D.new()
	box.size = Vector3(half.x * 2.0, maxf(y_max - band_low, 0.5), half.y * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, Vector3(s.base.x, (band_low + y_max) * 0.5, s.base.z))
	query.collision_mask = Config.LAYER_GORE | Config.LAYER_LOOSE
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 64):
		var rigid := hit.get("collider") as RigidBody3D
		if rigid == null:
			continue
		rigid.sleeping = false
		if props != null:
			props.claim_loose(rigid)   # loser Müll: das Bild folgt dem Körper (fremde Körper ignoriert props)
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Reiter meldet der Host als eigenes STR_DESTROY
	for entry in s.riders:
		var rider: Struct = entry
		if rider == null or rider.collapsing or rider.sinking or rider.hidden:
			continue
		rider.forced_fall = true
		var tween := create_tween()
		tween.tween_interval(SWO_STAGE_DELAY)
		tween.tween_callback(_destroy_library.bind(rider))


## Eine liegende Figur (tot oder betäubt) auf dem weggebrochenen Objekt. Ihre eigene Physik läuft nicht mehr (walker
## kehrt bei is_down vor der Schwerkraft zurück) – sie läge sonst in der Luft. Sie fällt beschleunigt auf das, was
## darunter ist: einen Strahl weit (tieferes Deck, Dach, Straße), sonst auf den Boden. Der Tween hängt an uns, nicht an
## der Figur: Schlafende Figuren (PROCESS_MODE_DISABLED) hielten einen eigenen Tween an.
## Eine Ragdoll fällt selbst – ihre Körper weckt die Formabfrage in _release.
func _drop_corpse(w: Node3D, exclude: Array[RID] = []) -> void:
	if net_puppet or not is_instance_valid(w) or w.has_meta("ragdoll"):   # net_puppet: Multiplayer Stufe 3 (Leichenlage = Host)
		return
	var at := w.global_position
	var floor_y := Terrain.ground_at(at.x, at.z)
	if at.y - floor_y < 0.05:
		return
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, Vector3(at.x, floor_y - 1.0, at.z),
		Config.LAYER_GROUND | Config.LAYER_BUILDINGS)
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y
	var height := at.y - floor_y
	if height < 0.05:
		return
	var tween := create_tween()
	tween.tween_property(w, "global_position:y", floor_y, sqrt(2.0 * height / 9.8)) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## Figuren merken, deren Weg über das tote Deck führen KÖNNTE (sie tragen sein Bit). Ob er es wirklich tut, prüft
## _drain_repath gestaffelt über die folgenden Bilder.
func _queue_repath(index: int, bit: int) -> void:
	_queue_repath_with(index, bit)


## Öffentlicher Weg in dieselbe gedrosselte Neuplanung (mission_objects.gd): Ein Durchgang schließt sich (Tor fährt
## hoch, Barrikade erscheint) oder ein Deck wird ausgeblendet. bit = das eben abgeschaltete Nav-Bit, uses(agent:
## NavigationAgent3D) -> bool entscheidet je Figur, ob ihr AKTUELLER Weg wirklich darüber führt – etwa
## Callable(navigation, "path_uses_passage").bind(index). Nur diese planen neu, alle anderen beim nächsten move_to.
func queue_repath(bit: int, uses: Callable) -> void:
	if bit == 0 or not uses.is_valid():
		return
	_queue_repath_with(uses, bit)


## how = Deck-Index (int, path_uses_deck) oder Callable (queue_repath)
func _queue_repath_with(how: Variant, bit: int) -> void:
	for w in _walkers():
		if not is_instance_valid(w) or w.is_down:
			continue
		var agent = w.get("nav_agent")
		if agent == null or not is_instance_valid(agent):
			continue
		if (int(agent.navigation_layers) & bit) == 0:
			continue
		_repath.append([w, how, bit])


## Je Bild höchstens SWO_REPATH_CHECKS Wege prüfen und SWO_REPATH_PER_FRAME davon neu planen lassen. Neu plant nur,
## wessen AKTUELLER Weg über das tote Deck führt: Das Bit geht weg, und der NavigationAgent rechnet den Weg neu. Alle
## anderen behalten es bis zum nächsten move_to (walker.gd nimmt tote Bits dort ab) – ein Weg, der nicht über das Deck
## führt, wird durch das tote Bit nicht falsch.
func _drain_repath() -> void:
	var can_check: bool = _navigation != null and _navigation.has_method("path_uses_deck")
	var checks := 0
	var repaths := 0
	while not _repath.is_empty() and checks < SWO_REPATH_CHECKS and repaths < SWO_REPATH_PER_FRAME:
		var job: Array = _repath.pop_front()
		checks += 1
		var w = job[0]
		# Eigene Prüfung (queue_repath: Durchgang, ausgeblendetes Deck) oder die alte über den Deck-Index
		var how: Variant = job[1]
		var custom := how is Callable
		if (not custom and not can_check) or not is_instance_valid(w) or w.is_down:
			continue
		var agent: NavigationAgent3D = w.get("nav_agent")
		if agent == null:
			continue
		var bit := int(job[2])
		if (agent.navigation_layers & bit) == 0:
			continue
		if custom:
			var uses: Callable = how
			if not uses.is_valid() or not bool(uses.call(agent)):
				continue
		elif not bool(_navigation.path_uses_deck(agent, int(how))):
			continue
		agent.navigation_layers = agent.navigation_layers & ~bit   # löst die Neuplanung aus
		repaths += 1


## ABSTURZ eines erhöhten oder getragenen Objekts: kurzes Zittern, dann freier Fall (GRAVITY) auf den Boden unter ihm,
## leicht kippend, mit ein paar abbrechenden Brocken. Beim Aufschlag trifft es, wer DARUNTER stand (Schnappschuss beim
## Loslassen – wer darauf stand, ist verschont und fällt selbst), Bodenautos darunter werden zerquetscht, Straßen-
## objekte darunter begraben; Staub, Beben, Aufprall. 0,4 s später liegt dort ein Schutthaufen und die Wurzel geht.
## Kaum Fallhöhe (unter 0,5 m): der gewohnte Einsturz an Ort und Stelle.
## rubble_scale: Ein zersprungener Rahmen hinterlässt weniger Schutt als eine volle Brücke.
func _fall_library(s: Struct, rubble_scale := 1.0) -> void:
	if s.sinking:
		return
	var mover: Node3D = null
	if is_instance_valid(s.mover):
		mover = s.mover
	var drop := s.bottom_y - s.ground_y
	if drop < 0.5 or mover == null:
		s.collapsing = true
		var now := _instant_left > 0 and Engine.get_process_frames() == _instant_frame
		if now:
			_instant_left -= 1
		_defer(_collapse_structure.bind(s), now)
		return
	s.sinking = true
	s.collapsing = true
	s.destroyed = true
	_grid_remove(_grid_structs, s, s.cells)   # fällt: in keiner Explosion und keinem Flammenkegel mehr
	var half := Vector2(s.size.x, s.size.z) * 0.5
	var under: Array = []
	for w in _walkers():
		if not is_instance_valid(w) or w.is_dead or w.in_vehicle != null or s.spared.has(w):
			continue
		var p: Vector3 = w.global_position
		if absf(p.x - s.base.x) <= half.x and absf(p.z - s.base.z) <= half.y and p.y < s.bottom_y - 0.3:
			under.append(w)
	var start := mover.global_position
	var start_basis := mover.global_basis
	var fall_time := sqrt(2.0 * drop / GRAVITY)
	var axis := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	axis = axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT
	var tilt := deg_to_rad(randf_range(SWO_FALL_TILT.x, SWO_FALL_TILT.y))
	var chunks := clampi(int(s.size.x * s.size.z / 3.0 * 0.3), 1, int(FALLING_CHUNKS * 0.3))
	var top := s.base.y + s.size.y
	var ground := s.ground_y
	_power_down(mover)
	_set_gi_off(mover)   # bewegte Geometrie würde die Globalbeleuchtung ständig neu berechnen lassen
	_collapse_rumble_sfx(s.base, collapse_weight(s.size), -6.0)
	var shake := func(t: float) -> void:
		if is_instance_valid(mover):
			mover.global_position = start + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.06 * t
	var spawned := [0]
	var fall := func(t: float) -> void:
		if not is_instance_valid(mover):
			return
		mover.global_position = start + Vector3.DOWN * drop * t * t
		mover.global_basis = Basis(axis, tilt * t) * start_basis
		while spawned[0] < int(chunks * minf(1.0, t * 1.4)):
			spawned[0] += 1
			_break_off_chunk_at(s.base, s.size, null, top - drop * t * t, ground)
	# Tween an uns, nicht an der Wurzel: Wird die Wurzel unterwegs freigegeben (Missionsende), läuft der Abschluss
	# trotzdem und trägt die Körper aus.
	var tween := create_tween()
	tween.tween_method(shake, 0.3, 1.0, SWO_FALL_SHAKE)
	tween.tween_method(fall, 0.0, 1.0, fall_time)
	tween.tween_callback(_fall_impact.bind(s, under))
	tween.tween_interval(0.4)
	tween.tween_callback(_fall_rubble.bind(s, rubble_scale))


func _fall_impact(s: Struct, under: Array) -> void:
	var half := Vector2(s.size.x, s.size.z) * 0.5
	var base := Vector3(s.base.x, s.ground_y, s.base.z)
	if net_puppet:
		_net_fall_impact_look(s, base)   # Multiplayer Stufe 3 (2026-11-18): nur Staub, Ton, Beben – Tote/Wagen/Objekte meldet der Host
		return
	for w in under:
		if not is_instance_valid(w) or w.is_dead or w.in_vehicle != null:
			continue
		var p: Vector3 = w.global_position
		if absf(p.x - base.x) > half.x or absf(p.z - base.z) > half.y:
			continue   # rechtzeitig weggelaufen
		var push := Vector3(p.x - base.x, 0.0, p.z - base.z)
		if w.has_method("set_last_hit"):
			w.set_last_hit(60.0, p + Vector3.UP * 1.4, "collapse")
		w.apply_damage(1000.0, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT, true)
	if _traffic != null:
		for car in _traffic.cars.duplicate():
			if not is_instance_valid(car.node) or _traffic.is_airborne(car):
				continue
			var at: Vector3 = car.node.global_position
			if at.y >= s.bottom_y - 0.5:
				continue   # stand auf dem Objekt oder fährt darüber
			var reach: float = car.half_length * 0.5
			if absf(at.x - base.x) < half.x + reach and absf(at.z - base.z) < half.y + reach:
				_traffic.destroy_car(car)
	if props != null:
		props.crush(base, half, s.bottom_y)   # nur, was UNTER dem Objekt stand
	var dust_size := Vector2(s.size.x, s.size.z)
	var dust_height := minf(s.size.y, 6.0) + 1.0
	_defer(func() -> void:
		Fx.collapse_dust(self, base, dust_size, dust_height, 1.6))
	var big := collapse_weight(s.size)
	_collapse_impact_sfx(base, big, -4.0)
	if Fx.shake_callback.is_valid():
		var weight := clampf(s.size.x * s.size.z / 150.0, 0.25, 1.0)
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_IMPACT * Config.COLLAPSE_SHAKE * weight * collapse_gain(big), base)
	# Panik der Umstehenden im nächsten freien Bild (lineare Suche über alle Passanten, wie bei den Häusern)
	var reach_panic := clampf(maxf(s.size.x, s.size.z) * 1.5, 12.0, 30.0)
	_defer(func() -> void:
		if _crowd == null:
			return
		for person in _crowd.pedestrians:
			if is_instance_valid(person) and not person.is_dead and person.global_position.distance_to(base) < reach_panic:
				person.panic(base, 6.0))


func _fall_rubble(s: Struct, rubble_scale: float) -> void:
	var size := Vector3(s.size.x, minf(s.size.y, 4.0), s.size.z) * rubble_scale
	_build_rubble_at(Vector3(s.base.x, s.ground_y, s.base.z), size, s.ground_y, null)
	_finish_library(s)


## RUINE (Ruinen, Monumente): brennt aus und bleibt stehen. KEIN Kohle-Material und kein Glut-Tween – der Ruß kommt
## über swo_damage 1,0 (fleckig schwarz, Leuchten aus), die Form bleibt lesbar. Brände nur im Rahmen der Deckel.
func _burn_out_library(s: Struct) -> void:
	s.destroyed = true
	_show_swo_damage(s, 1.0)
	if is_instance_valid(s.mover):
		_power_down(s.mover)
	_library_fires(s)
	Fx.scorch(self, Vector3(s.base.x, s.base.y + 0.05, s.base.z), maxf(s.size.x, s.size.z) * 0.5)
	_collapse_impact_sfx(s.base, collapse_weight(s.size))
	# Aus dem Raster (keine Explosion, kein Flammenkegel mehr), im Wörterbuch bleibt sie: Treffer prallen sauber ab.
	_grid_remove(_grid_structs, s, s.cells)
	_announce(s)


## Zwei Brände an der Hülle – über die gewöhnlichen Deckel (MAX_FIRES_PER_STRUCTURE, MAX_FIRES): Eine Mission mit
## vielen Original-Objekten darf das Feuerbudget der Stadt nicht allein aufbrauchen.
func _library_fires(s: Struct) -> void:
	for i in MAX_FIRES_PER_STRUCTURE:
		var spot := s.base + Vector3(randf_range(-0.3, 0.3) * s.size.x, s.size.y * randf_range(0.2, 0.7),
			randf_range(-0.3, 0.3) * s.size.z)
		_add_struct_fire(s, spot, clampf(minf(s.size.x, s.size.z) / 5.0, 0.8, 2.0))


## EXPLOSION (Fahrzeugwracks, Tanks, Geschützstände): ausgebrannt, dunkel, und einen Wimpernschlag später
## (SWO_EXPLODE_DELAY) der Knall – über explosion(), damit die Druckwelle Häuser, Strukturen, Straßenobjekte und
## Nachbarn erfasst und eine Kette gestaffelt läuft statt in einem Bild. destroyed steht davor: keine Rekursion.
## Am Boden bleibt ein Wrack stehen; erhöht oder getragen stürzt es nach dem Knall ab.
func _explode_library(s: Struct) -> void:
	s.destroyed = true
	_show_swo_damage(s, 1.0)
	if is_instance_valid(s.mover):
		_power_down(s.mover)
	_library_fires(s)
	var center := s.base + Vector3.UP * s.size.y * 0.5
	var blast := s.explode
	if blast.x <= 0.0 or blast.y <= 0.0:
		var volume := s.size.x * s.size.y * s.size.z
		blast = Vector2(clampf(0.6 * maxf(s.size.x, s.size.z), 3.5, 7.0), clampf(60.0 + 0.5 * volume, 70.0, 130.0))
	var falls := s.elevated or s.forced_fall
	if not falls:
		_grid_remove(_grid_structs, s, s.cells)
		_announce(s)
	var boom := func() -> void:
		_library_blast(center, blast.x, blast.y)
		explosion(center, blast.x, blast.y, true, true)
		if falls:
			_release(s)
			_fall_library(s)
	var tween := create_tween()
	tween.tween_interval(SWO_EXPLODE_DELAY)
	tween.tween_callback(boom)


## Die eigene Explosion eines Original-Objekts trifft auch Figuren und Autos. explosion() selbst kennt nur Häuser,
## Strukturen und Straßenobjekte (Figuren und Autos macht sonst combat._blast); ohne das wäre ein explodierendes Wrack
## neben einem Passanten harmlos. Abfall zum Rand wie dort, dazu Feuerball und Knall.
func _library_blast(pos: Vector3, radius: float, damage: float) -> void:
	Fx.explosion(self, pos, radius, null)
	if _sfx != null:
		_sfx.play_file_at(WeaponStats.sound_path("lampost_blown"), pos, 0.05, 0.0, 0.7)
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Feuerball und Knall – Schaden und Panik nur beim Host
	for w in _walkers():
		if not is_instance_valid(w) or w.is_dead or w.in_vehicle != null:
			continue
		var p: Vector3 = w.global_position + Vector3.UP
		var d := p.distance_to(pos)
		if d > radius:
			continue
		var falloff := 1.0 - 0.6 * d / radius
		var push := Vector3(p.x - pos.x, 0.0, p.z - pos.z)
		if w.has_method("set_last_hit"):
			w.set_last_hit(damage * falloff, p, "blast")
		w.apply_damage(damage * falloff, push.normalized() if push.length_squared() > 0.01 else Vector3.RIGHT,
			falloff > 0.5)
	if _traffic != null:
		for car in _traffic.cars.duplicate():
			if not is_instance_valid(car.node) or _traffic.is_airborne(car):
				continue
			var d: float = car.node.global_position.distance_to(pos)
			if d > radius + car.half_length:
				continue
			_traffic.damage_car(car, damage * (1.0 - 0.6 * clampf(d / radius, 0.0, 1.0)))
	_defer(func() -> void:
		if _crowd == null:
			return
		for person in _crowd.pedestrians:
			if is_instance_valid(person) and not person.is_dead and person.global_position.distance_to(pos) < radius * 4.0:
				person.panic(pos, 8.0))


## ZERSPRINGEN (Billboards, Schilder, Glasröhren, Glaswände): Glas und Bildschirme brechen – swo_damage 1,0 lässt
## die Schirme tot und gesprungen zurück und das Glas herausfallen –, Scherbenregen, Funken, Klirren. Reines Glas
## verliert sofort seine Kollision (man läuft durch den leeren Rahmen). SWO_STAGE_DELAY später die zweite Stufe
## (_shatter_stage).
func _shatter_library(s: Struct) -> void:
	s.destroyed = true
	_show_swo_damage(s, 1.0)
	if is_instance_valid(s.mover):
		_power_down(s.mover)
	var center := s.base + Vector3.UP * s.size.y * 0.5
	if props != null:
		props.shatter_fx(center, s.size, s.blast, s.ground_y)
	if s.glass:
		_release(s)
	var tween := create_tween()
	tween.tween_interval(SWO_STAGE_DELAY)
	tween.tween_callback(_shatter_stage.bind(s))


## Zweite Stufe des Zerspringens: Erhöht oder getragen stürzt der Rahmen ab (halber Schutt). Ein hohes Schild oder
## Billboard (höher als 2,2-mal so dick) kippt quer zu seiner Fläche um – vom Schützen weg – und bleibt liegen.
## Alles andere bleibt als toter Rahmen stehen.
func _shatter_stage(s: Struct) -> void:
	if s.collapsing or s.sinking:
		return   # inzwischen anderweitig abgestürzt (Träger weg)
	if s.elevated or s.forced_fall:
		_release(s)
		_fall_library(s, 0.5)
		return
	var size := _v3(s.spec.get("size"), s.size)
	var category := String(s.spec.get("category", ""))
	if (category == "sign" or category == "billboard") and size.y > 2.2 * minf(size.x, size.z) \
			and is_instance_valid(s.mover):
		_release(s)
		var dir := _thin_dir(s)
		Props._topple(s.mover, dir, randf_range(SWO_TOPPLE_DEG.x, SWO_TOPPLE_DEG.y), SWO_TOPPLE_TIME)
		var tip := s.mover.global_position + dir * minf(size.y, 14.0)
		var impact := clampf(size.x / 3.0, 0.6, 2.0)
		var land := create_tween()
		land.tween_interval(SWO_TOPPLE_TIME * 0.45)
		land.tween_callback(func() -> void:
			Fx.wall_impact(self, Vector3(tip.x, Terrain.ground_at(tip.x, tip.z), tip.z), Vector3.UP, impact)
			if _sfx != null:
				_sfx.play_file_at(WeaponStats.sound_path("lampost_blown"), tip, 0.05, -4.0, 0.6))
	_grid_remove(_grid_structs, s, s.cells)
	_structures.erase(s)
	_announce(s)


## Kipprichtung eines Schildes: quer zu seiner Fläche (die dünne Achse – lokal Z, wenn es breiter als tief ist, sonst
## lokal X), mit dem Vorzeichen des letzten Treffers. Längs gekippt schwenkte es mit halber Breite durch den Boden.
func _thin_dir(s: Struct) -> Vector3:
	var size := _v3(s.spec.get("size"), s.size)
	var basis := Basis.IDENTITY
	if is_instance_valid(s.mover):
		basis = s.mover.global_basis.orthonormalized()
	var axis := basis.z if size.x >= size.z else basis.x
	axis.y = 0.0
	if axis.length_squared() < 0.0001:
		axis = Vector3.FORWARD
	axis = axis.normalized()
	var side := s.last_dir.dot(axis)
	if absf(side) < 0.0001:
		side = 1.0 if randf() < 0.5 else -1.0
	return axis * signf(side)


## Abschluss nach Einsturz oder Absturz: Brände aus, ALLE Körper aus dem Wörterbuch, die ganze Wurzel frei, aus Raster
## und Liste. In _by_mission bleibt der Eintrag (library_struct), die Verweise darin sind gelöst.
func _finish_library(s: Struct) -> void:
	for fire in s.fires:
		if is_instance_valid(fire):
			Fx.extinguish(fire, 1.0)
	s.fires.clear()
	for body in s.bodies:
		_by_struct.erase(body)
	var core := _swo_core(s.spec)
	if core != null:
		core.queue_free()   # Kern eines begehbaren Original-Gebäudes (hängt unter den Gehwegen, nicht an der Wurzel)
	if is_instance_valid(s.mover):
		s.mover.queue_free()   # nie free() – die Wurzel hängt im Stadtbaum (siehe big-city-performance)
	_grid_remove(_grid_structs, s, s.cells)
	_structures.erase(s)
	s.meshes.clear()
	s.originals.clear()
	s.spared.clear()
	s.riders.clear()
	_announce(s)


## structure_destroyed genau einmal je Original-Objekt: Ein Wrack, das erst stehen bleibt und später mit seinem
## Träger abstürzt, zählte sonst doppelt für die Fahndung.
func _announce(s: Struct) -> void:
	if s.announced:
		return
	s.announced = true
	if net_puppet:
		return   # Multiplayer Stufe 3 (2026-11-18): Mitspieler meldet nichts
	structure_destroyed.emit(s.base)


## Ein einstürzendes Haus nimmt die Original-Objekte in seinem Grundriss mit: den Steg an einem Turm, die Brücke auf
## seinem Dach, das Schild an seiner Wand. Maßgeblich sind die Mitte der Objekthülle (Grundriss + CRUSH_MARGIN) und
## eine Unterkante unter der Dachkante. Verzögert über die Warteschlange und gedeckelt (SWO_HOUSE_CRUSH_MAX). Eine
## Kette von Objekt zu Objekt gibt es weiterhin nur über Reiter – Strukturen stehen zu dicht, ein Mast risse sonst den
## halben Hof mit.
func _crush_library(b: Building) -> void:
	var half := Vector2(b.size.x, b.size.z) * 0.5 + Vector2.ONE * CRUSH_MARGIN
	var top := b.base.y + b.size.y
	var taken := 0
	for s: Struct in _nearby_structs(b.base, maxf(half.x, half.y)):
		if taken >= SWO_HOUSE_CRUSH_MAX:
			break
		if not s.library or s.collapsing or s.sinking or s.hidden:
			continue
		if absf(s.base.x - b.base.x) > half.x or absf(s.base.z - b.base.z) > half.y or s.bottom_y >= top:
			continue
		s.forced_fall = true
		taken += 1
		_defer(_destroy_library.bind(s))


## Materialien der Trümmer und Verkohlungen einmal unsichtbar zeichnen, damit ihre Shader nicht erst beim
## ersten Einsturz übersetzt werden (Ruckler).
func _prewarm() -> void:
	# Klänge der Zerstörung vorab laden (sound_effects.prefetch): Beim ersten Abspielen lud play_file_at sie sonst im
	# Bild selbst – gemessen 10-11 ms je Datei, der erste Brückeneinsturz kam so auf ein 53-ms-Bild. props.gd kennt
	# nur die drei Samples ricochet, ricochet_3 und lampost_blown.
	if _sfx != null and _sfx.has_method("prefetch"):
		_sfx.prefetch([Config.SFX_BUILDING_COLLAPSE, Config.SFX_BUILDING_COLLAPSE_END, Config.SFX_GLASS_BREAK_PATH,
			WeaponStats.sound_path("lampost_blown"), WeaponStats.sound_path("ricochet"), WeaponStats.sound_path("ricochet_3")])
	var mats: Array[Material] = [_charred, _concrete[0], _rebar]
	for mat in mats:
		var probe := MeshInstance3D.new()
		probe.mesh = _bar_mesh if mat == _rebar else _chunk_mesh
		probe.material_override = mat
		probe.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(probe)
		probe.global_position = Vector3(0.0, -80.0, 0.0)
		probe.set_instance_shader_parameter("heat", 1.0)
		var tween := probe.create_tween()
		tween.tween_interval(0.5)
		tween.tween_callback(probe.queue_free)


## Höhe über dem Gelände (Fahrbahn) – für "steht der Wagen auf einem Dach / über der Unterkante?". Beide Seiten
## eines Vergleichs werden so gemessen; ohne Gelände einfach y, alle Schwellen gelten unverändert.
static func _above(p: Vector3) -> float:
	return p.y - Terrain.height_at(p.x, p.z)


## Unterkante eines Hauses so gemessen, wie sie ohne Gelände läge: Ein Haus am Boden steht auf seiner eigenen ebenen
## Fläche (block_builder, Terrain.ground_at dort = seine Unterkante) und bekommt die Gehweghöhe, ein Turm auf einem
## Sockel liegt um die Sockelhöhe darüber (seine Grundrissmitte liegt in der Fläche des Sockels). Ohne Gelände y.
static func _base_rise(p: Vector3) -> float:
	if not Terrain.active:
		return p.y
	return p.y - Terrain.ground_at(p.x, p.z) + Config.SIDEWALK_HEIGHT


# ==============================================================================
#  MULTIPLAYER STUFE 3 (2026-11-18) – Ereignisse des Hosts, Darstellung beim Mitspieler (VERTRAG mp3 3/4/9.6)
# ==============================================================================
## Host: die Haken oben rufen net_bus (EventHost) mit Aufbau-Indizes. Mitspieler (net_puppet): event_client ruft die net_*-
## Funktionen; sie setzen den gemeldeten Zustand und rufen dieselben Bild-/Ton-Wege wie der Host – ohne Schaden, Tote, Kette,
## Panik oder Signale (die sperren die net_puppet-Zweige oben). quiet = weit weg: nur der Endzustand, ohne Fx und Ton.
## Art-Byte von COLLAPSE und STR_DESTROY: untere 4 Bit = Art (VERTRAG 2.3), Bit 16 = gerichtet (COLLAPSE: Richtung ist
## b.topple_dir, Pfeiler) bzw. Träger weg (STR_DESTROY: forced_fall). FIRE-Besitzer-Art 3 = Fassadenbrand (Haus, ohne Licht).

## Zahl der Häuser und Strukturen mit Aufbau-Index (MANIFEST: beide Rechner müssen gleich zählen). Baut dabei die
## Nachschlagelisten nid -> Eintrag (nur im Mehrspieler gerufen; ein eingestürztes Haus bleibt darin auffindbar).
func net_counts() -> Dictionary:
	_net_index()
	return {"bld": _nid_bld, "str": _nid_str}


func _net_index() -> void:
	_net_bld.resize(_nid_bld)
	_net_bld.fill(null)
	for b: Building in _buildings:
		if b.nid >= 0 and b.nid < _nid_bld:
			_net_bld[b.nid] = b
	_net_str.resize(_nid_str)
	_net_str.fill(null)
	for s: Struct in _structures:
		if s.nid >= 0 and s.nid < _nid_str:
			_net_str[s.nid] = s
	for s: Struct in _by_mission.values():
		if s.nid >= 0 and s.nid < _nid_str and _net_str[s.nid] == null:
			_net_str[s.nid] = s


func _net_b(bidx) -> Building:
	if _net_bld.size() != _nid_bld:
		_net_index()
	var i := int(bidx)
	if i < 0 or i >= _net_bld.size():
		return null
	return _net_bld[i]


func _net_s(sidx) -> Struct:
	if _net_str.size() != _nid_str:
		_net_index()
	var i := int(sidx)
	if i < 0 or i >= _net_str.size():
		return null
	return _net_str[i]


## Weltachse zu einer gemeldeten Richtung (N2 ist gerundet; building_collapse vergleicht Achsen genau). ZERO bei fast senkrecht.
static func _net_axis(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.01:
		return Vector3.ZERO
	if absf(flat.x) >= absf(flat.z):
		return Vector3(signf(flat.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(flat.z))


# --- HOST --------------------------------------------------------------------

func _net_bld_hit(b: Building, at: Vector3, radius: float) -> void:
	if b.nid < 0:
		return
	net_bus.call("bld_hit", b.nid, clampf(b.health / b.max_health, 0.0, 1.0), b.soot, at, radius)


## Gewählte Einsturz-Art: 0 Block, 1 Pancake, 2 Kippen, 3 Neigen (+16 gerichtet). Beim freien Kippen die Richtung der Pakete.
func _net_collapse_sent(b: Building, pieces: BuildingCollapse) -> void:
	if b.nid < 0:
		return
	var mode := 0
	var dir := b.topple_dir
	if pieces != null:
		match pieces.mode_name:
			"topple":
				mode = 2
			"lean":
				mode = 3
			_:
				mode = 1
		if dir == Vector3.ZERO and mode == 2:
			dir = pieces._lean
	if b.topple_dir != Vector3.ZERO:
		mode |= 16
	net_bus.call("collapse", b.nid, mode, dir)


## STR_HIT höchstens alle 250 ms je Struktur (4 Hz); der letzte, tödliche Treffer immer.
func _net_str_hit(s: Struct, at: Vector3, normal: Vector3, explosive: bool) -> void:
	if s.nid < 0:
		return
	var now := Time.get_ticks_msec()
	if now - s.net_ms < 250 and s.health > 0.0:
		return
	s.net_ms = now
	net_bus.call("str_hit", s.nid, clampf(s.health / s.max_health, 0.0, 1.0), at, normal, 1 if explosive else 0)


## Original-Objekt zerstört: Art nach seiner Klasse (1 Ruine, 2 Einsturz am Boden, 3 Absturz, 4 Zerspringen, 5 Explosion).
func _net_library_sent(s: Struct) -> void:
	var mode := 2
	match s.mode:
		"ruin":
			mode = 1
		"explode":
			mode = 5
		"shatter":
			mode = 4
		_:
			mode = 3 if (s.elevated or s.forced_fall) else 2
	if s.forced_fall:
		mode |= 16
	net_bus.call("str_destroy", s.nid, mode)


# --- MITSPIELER --------------------------------------------------------------

## BLD_HIT: Lebens- und Rußanteil des Hosts übernehmen, Einschlag (Staub, Scheiben ab dem nächsten Bild wie bei der Explosion
## des Hosts) und Schadensbild. Kein Feuer (kommt als FIRE), kein Einsturz (kommt als COLLAPSE). Bröckeln läuft lokal (_process).
func net_building_hit(bidx, health, soot, at, radius, quiet := false) -> void:
	var b := _net_b(bidx)
	if b == null or b.collapsed or not is_instance_valid(b.body):
		return
	b.health = clampf(float(health), 0.0, 1.0) * b.max_health
	b.soot = clampf(float(soot), 0.0, 1.0)
	if not b.listed:
		b.listed = true
		_damaged.append(b)
	if quiet:
		_net_damage_now(b, _damage_target(b))
		return
	var r := float(radius)
	var p: Vector3 = at
	if r > 0.0:
		var normal := _face_normal(b.base, b.size, p)
		Fx.wall_impact(self, p, normal, clampf(r / 3.0, 0.6, 3.0))
		_late_shatter.append([Engine.get_process_frames(), b, p, normal, r])
	_show_damage(b, _damage_target(b))


## Schadensbild sofort (QUIET: niemand sieht die Blende).
func _net_damage_now(b: Building, target: float) -> void:
	if b.damage_tween != null and b.damage_tween.is_valid():
		b.damage_tween.kill()
	b.damage_shown = target
	for mesh in b.geometry:
		if is_instance_valid(mesh):
			mesh.set_instance_shader_parameter("damage", target)


## FIRE: Brand mit der Dauer des Hosts (der Mitspieler würfelt nicht). kind 0 Boden, 1 Haus, 2 Struktur, 3 Fassadenbrand (Haus,
## ohne Licht). QUIET: keine Flamme.
func net_fire(kind, index, pos, size, life, quiet := false) -> void:
	if quiet:
		return
	var k := int(kind)
	var p: Vector3 = pos
	if k == 1 or k == 3:
		var b := _net_b(index)
		if b == null or b.collapsed or not is_instance_valid(b.body):
			return
		_prune(b.fires)
		b.fires.append(_spawn_fire(self, p, float(size), float(life), false, k == 1 or BURN_FIRE_LIGHT))
		if k == 3:
			b.burn_fires += 1
	elif k == 2:
		var s := _net_s(index)
		if s == null or s.sinking or s.hidden:
			return
		_prune(s.fires)
		s.fires.append(_spawn_fire(self, p, float(size), float(life), false, false))
	else:
		_spawn_fire(self, p, float(size), float(life))


## COLLAPSE: Art aus dem Ereignis (building_collapse.force_mode/force_dir für die Dauer des Aufrufs), dann derselbe _collapse
## wie beim Host – die net_puppet-Zweige sperren Kette, Panik, Tote und Meldung. Art 4 = Knarzen (Pfeiler), der Sturz folgt als
## eigenes COLLAPSE. QUIET: sofort Schutt (_finish_collapse) ohne Animation und Ton.
func net_collapse(bidx, mode, dir, quiet := false) -> void:
	var b := _net_b(bidx)
	if b == null or b.collapsed or not is_instance_valid(b.body):
		return
	var m := int(mode)
	var art := m & 15
	var d := _net_axis(dir)
	if (m & 16) != 0 and d != Vector3.ZERO:
		b.topple_dir = d
	if art == 4:
		var started := b.collapsing
		b.collapsing = true
		if not quiet and not started:
			_creak(b)
		return
	if quiet:
		_net_collapse_quiet(b)
		return
	var keep_mode := BuildingCollapse.force_mode
	var keep_dir := BuildingCollapse.force_dir
	BuildingCollapse.force_mode = "block" if art == 0 else ("topple" if art == 2 else "pancake")
	BuildingCollapse.force_dir = d if (art == 2 and b.topple_dir == Vector3.ZERO) else Vector3.ZERO
	b.collapsing = true
	_collapse(b)
	BuildingCollapse.force_mode = keep_mode
	BuildingCollapse.force_dir = keep_dir


func _net_collapse_quiet(b: Building) -> void:
	b.collapsing = true
	b.collapsed = true
	b.health = 0.0
	b.announced = true
	if is_instance_valid(b.body):
		get_tree().call_group("street_wires", "cut_house", b.body.get_instance_id())
		if _interiors != null:
			_interiors.remove_building(b.body, false)
	# Test-Trupp Multiplayer Stufe 3b (2026-11-18): Straßenobjekte im Grundriss + Schuttsaum begraben wie _crush beim Host (Lauf A:
	# nach dem QUIET-Einsturz durch die Atombombe standen 8 Poller und ein Stromkasten nur beim Mitspieler noch). Ohne Tote/Beben.
	if props != null:
		props.crush(b.base, Vector2(b.size.x, b.size.z) / 2.0 + Vector2.ONE * _debris_margin(b), _rubble_level(b) + FALL_BAND)
	_net_quiet = true
	_finish_collapse(b)
	_net_quiet = false


## STR_HIT: Lebensanteil, Schadensbild, bei Explosionen der Einschlag (Kugelfunken bringt SHOT mit). Kein Feuer, keine Zerstörung.
func net_struct_hit(sidx, health, at, normal, flags, quiet := false) -> void:
	var s := _net_s(sidx)
	if s == null or s.destroyed or s.collapsing or s.hidden:
		return
	s.health = clampf(float(health), 0.0, 1.0) * s.max_health
	var face: Vector3 = normal
	var explosive := (int(flags) & 1) != 0
	s.blast = explosive
	var flat := Vector3(-face.x, 0.0, -face.z)
	if flat.length_squared() > 0.0001:
		s.last_dir = flat.normalized()   # Kipprichtung eines Schildes (_thin_dir): vom Treffer weg
	if not quiet:
		_struct_hit_effect(s, at, face, explosive, explosive)
	var ratio := maxf(0.0, s.health / s.max_health)
	if s.library:
		_show_swo_damage(s, 1.0 - ratio)
	else:
		_show_char(s, 1.0 - ratio)


## STR_DESTROY: derselbe Zerstörweg wie beim Host (Klasse aus dem eigenen Register, Bit 16 = Träger weg). QUIET: Endzustand.
func net_struct_destroy(sidx, mode, quiet := false) -> void:
	var s := _net_s(sidx)
	if s == null or s.hidden:
		return
	var m := int(mode)
	if (m & 16) != 0:
		s.forced_fall = true
	if s.collapsing or s.sinking:
		return
	if quiet:
		_net_struct_quiet(s)
		return
	if s.library:
		_destroy_library(s)
	elif not s.destroyed:
		_destroy_structure(s)


func _net_struct_quiet(s: Struct) -> void:
	_net_quiet = true
	if s.library:
		var stays := s.mode in ["ruin", "explode", "shatter"] and not (s.elevated or s.forced_fall)
		s.destroyed = true
		s.health = 0.0
		s.announced = true
		_show_swo_damage(s, 1.0)
		if stays:
			if s.glass:
				_release(s)
			_grid_remove(_grid_structs, s, s.cells)
		else:
			_release(s)
			s.sinking = true
			s.collapsing = true
			var core := _swo_core(s.spec)
			if core != null and _interiors != null:
				_interiors.remove_building(core)
			_build_rubble_at(Vector3(s.base.x, s.ground_y, s.base.z), Vector3(s.size.x, minf(s.size.y, 4.0), s.size.z),
				s.ground_y, null)
			_finish_library(s)
	elif s.ruin:
		if not s.destroyed:
			s.health = 0.0
			_burn_out(s)
	elif not s.destroyed:
		s.health = 0.0
		s.destroyed = true
		s.sinking = true
		s.collapsing = true
		var enterable = s.body   # untypisiert wie in _collapse_structure
		if _interiors != null and is_instance_valid(enterable):
			var entry = _interiors.entry_of_collider(enterable)
			if entry != null and entry.body == enterable:
				_interiors.remove_building(enterable)
		_finish_structure(s)
	_net_quiet = false


## Bild des Aufschlags eines abstürzenden Original-Objekts beim Mitspieler (aus _fall_impact, ohne Opfer).
func _net_fall_impact_look(s: Struct, base: Vector3) -> void:
	var dust_size := Vector2(s.size.x, s.size.z)
	var dust_height := minf(s.size.y, 6.0) + 1.0
	_defer(func() -> void:
		Fx.collapse_dust(self, base, dust_size, dust_height, 1.6))
	var big := collapse_weight(s.size)
	_collapse_impact_sfx(base, big, -4.0)
	if Fx.shake_callback.is_valid():
		var weight := clampf(s.size.x * s.size.z / 150.0, 0.25, 1.0)
		Fx.shake_callback.call(Config.COLLAPSE_SHAKE_IMPACT * Config.COLLAPSE_SHAKE * weight * collapse_gain(big), base)


## GLASS: eine Kugelscheibe des Hosts zerspringt (Explosionsscheiben rechnet net_building_hit selbst). QUIET: ohne Splitter/Ton.
func net_glass(bidx, at, normal, shards, quiet := false) -> void:
	var b := _net_b(bidx)
	if b == null or b.collapsed or not is_instance_valid(b.body):
		return
	var p: Vector3 = at
	var n: Vector3 = normal
	var collider: Object = _net_pane_collider(p, n)
	if collider == null or _building_of(collider) != b:
		collider = b.body
	var pane := _pane_at(collider, p, n)
	if pane.is_empty():
		return
	var key: String = pane["key"]
	if b.pane_hits.has(key + "_broken"):
		return
	_net_quiet = bool(quiet)
	_break_pane(b, key, p, n, 0 if quiet else int(shards))
	_net_quiet = false


## SHOT mit Bit glass (KAMPF): Riss beim ersten schwachen Treffer wie hit_glass – zerspringen lässt erst das GLASS des Hosts.
func net_glass_hit(at, normal, damage) -> void:
	var p: Vector3 = at
	var n: Vector3 = normal
	if absf(n.y) > 0.5:
		return
	var collider: Object = _net_pane_collider(p, n)
	var b: Building = _building_of(collider) if collider != null else null
	if b == null or b.collapsed:
		return
	var pane := _pane_at(collider, p, n)
	if pane.is_empty():
		return
	var key: String = pane["key"]
	var hits: int = b.pane_hits.get(key, 0) + 1
	b.pane_hits[key] = hits
	if b.pane_hits.has(key + "_broken") or b.pane_hits.has(key + "_crack"):
		return
	if hits == 1 and float(damage) < PANE_BREAK_DAMAGE:
		b.pane_hits[key + "_crack"] = Marks.glass_crack(self, p, n)


## Körper der Fassade an einem Einschlagpunkt (kurzer Strahl durch die Wand) – oder null.
func _net_pane_collider(p: Vector3, n: Vector3) -> Object:
	if not is_inside_tree():
		return null
	var query := PhysicsRayQueryParameters3D.create(p + n * 0.3, p - n * 0.3, Config.LAYER_BUILDINGS)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit.get("collider") as Object


## CAR_STATE: 1 qualmt, 2 brennt, 3 Wrack (verkohlt, Funken, Aufschlag, Abschleppen – _on_car_wrecked). car = Wagen (traffic.Car),
## Wrack-Knoten, Netz-ID (int) oder null. Ein noch dargestellter Wagen wird für das Wrack selbst aus der Replikation genommen
## (traffic.remove_puppet_car, das spätere DESPAWN ist dann ohne Wirkung); ein schon übergebenes Wrack über seine Meta net_id.
func net_car_state(car, stage, quiet := false) -> void:
	if _traffic == null:
		return
	var c = car
	var node: Node3D = null
	if c is int:
		var id := int(c)
		c = NetIds.find(id)
		if c == null:
			node = _net_wreck_of(id)
	if c is Node3D:
		node = c
		c = null
	elif c != null:
		if not is_instance_valid(c) or c.get("node") == null:
			return
		node = c.node
	if node == null or not is_instance_valid(node):
		return
	var st := int(stage)
	if st >= 3:
		if node.has_meta("charred"):
			return   # schon Wrack
		if c != null and c.get("net_gone") == false and _traffic.has_method("remove_puppet_car"):
			_traffic.remove_puppet_car(c, true)
		_on_car_wrecked(node)
		return
	if quiet:
		return
	var hood := _hood_of(c) if c != null else Vector3(0.0, 0.9, -1.0)
	if not node.has_meta("smoke"):
		node.set_meta("smoke", Fx.smoke_plume(node, hood, 0.45, Color(0.13, 0.13, 0.13)))
	if st >= 2 and not node.has_meta("fire"):
		node.set_meta("fire", Fx.fire(node, hood, 0.5, INF, false, true))


func _net_wreck_of(id: int) -> Node3D:
	for n in _traffic.wrecks:
		if is_instance_valid(n) and (n as Node).has_meta(&"net_id") and int((n as Node).get_meta(&"net_id")) == id:
			return n
	return null


# ==============================================================================
#  MULTIPLAYER STUFE 3b (2026-11-18) – Zustand vor GO im MANIFEST (VERTRAG mp3b 4)
# ==============================================================================
## HOST: net_manifest() bei GO – "bdmg" flach [nid, Leben×255, Ruß×255, eingestürzt 0/1] aller Häuser mit Schaden, Ruß oder Einsturz,
## "sdst" nid zerstörter Strukturen, "sdmg" flach [nid, Leben×255] beschädigter (Zusatz zum VERTRAG: Brandbild der Strukturen).
## Ein eingestürztes Haus ist nach _finish_collapse aus _buildings ausgetragen, eine zerstörte Struktur aus _structures: Fehlt ein
## Aufbau-Index in beiden Listen, IST es eingestürzt bzw. zerstört (es gibt keine andere Austragung).
## MITSPIELER: net_apply_manifest(d) wendet alles QUIET über die 3a-Wege an (net_building_hit/net_collapse/net_struct_destroy/
## net_struct_hit), bevor die ersten Ereignisse spielen. Einzelspieler ruft nichts davon.
var net_manifest_stats := {}   # Mitspieler: Ergebnis von net_apply_manifest (Test)


func net_manifest() -> Dictionary:
	var bdmg: Array = []
	var seen: Array = []
	seen.resize(_nid_bld)
	seen.fill(false)
	for b: Building in _buildings:
		if b.nid < 0 or b.nid >= _nid_bld or bool(seen[b.nid]):
			continue
		seen[b.nid] = true
		var down := b.collapsed or b.collapsing
		var h := 1.0
		if b.max_health > 0.0:
			h = clampf(b.health / b.max_health, 0.0, 1.0)
		var soot := clampf(b.soot, 0.0, 1.0)
		if down or h < 0.995 or soot > 0.002:
			bdmg.append_array([b.nid, roundi(h * 255.0), roundi(soot * 255.0), 1 if down else 0])
	for i in _nid_bld:
		if not bool(seen[i]):
			bdmg.append_array([i, 0, 255, 1])   # schon eingestürzt und ausgetragen
	var str_seen: Array = []
	str_seen.resize(_nid_str)
	str_seen.fill(false)
	var sdst: Array = []
	var sdmg: Array = []
	for s: Struct in _structures:
		_net_struct_row(s, str_seen, sdst, sdmg)
	for s: Struct in _by_mission.values():
		_net_struct_row(s, str_seen, sdst, sdmg)
	for i in _nid_str:
		if not bool(str_seen[i]):
			sdst.append(i)   # zerstört und ausgetragen
	return {"bdmg": bdmg, "sdst": sdst, "sdmg": sdmg}


func _net_struct_row(s: Struct, seen: Array, sdst: Array, sdmg: Array) -> void:
	if s.nid < 0 or s.nid >= _nid_str or bool(seen[s.nid]):
		return
	seen[s.nid] = true
	if s.destroyed or s.collapsing or s.sinking:
		sdst.append(s.nid)
		return
	if s.max_health > 0.0 and s.health < s.max_health * 0.995:
		sdmg.append_array([s.nid, roundi(clampf(s.health / s.max_health, 0.0, 1.0) * 255.0)])


func net_apply_manifest(d) -> void:
	if not (d is Dictionary):
		return
	var m: Dictionary = d
	if not (m.has("bdmg") or m.has("sdst") or m.has("sdmg")):
		return
	var hit := 0
	var fell := 0
	var host_down := {}
	var rows: Array = m.get("bdmg", [])
	var i := 0
	while i + 3 < rows.size():
		var nid := int(rows[i])
		var h := float(rows[i + 1]) / 255.0
		var soot := float(rows[i + 2]) / 255.0
		var down := int(rows[i + 3]) != 0
		i += 4
		if down:
			host_down[nid] = true
		var b := _net_b(nid)
		if b == null or b.collapsed:
			continue
		net_building_hit(nid, h, soot, Vector3.INF, 0.0, true)
		hit += 1
		if down:
			net_collapse(nid, 0, Vector3.ZERO, true)
			fell += 1
	var gone := 0
	var host_gone := {}
	for raw: Variant in m.get("sdst", []):
		var sidx := int(raw)
		host_gone[sidx] = true
		var s := _net_s(sidx)
		if s == null or s.destroyed or s.collapsing or s.sinking:
			continue
		net_struct_destroy(sidx, 0, true)
		gone += 1
	var scorched := 0
	var pairs: Array = m.get("sdmg", [])
	i = 0
	while i + 1 < pairs.size():
		var sidx := int(pairs[i])
		var sh := float(pairs[i + 1]) / 255.0
		i += 2
		var s := _net_s(sidx)
		if s == null or s.destroyed or s.collapsing or s.sinking:
			continue
		net_struct_hit(sidx, sh, Vector3.ZERO, Vector3.ZERO, 0, true)
		scorched += 1
	# Abweichung: hier eingestürzt/zerstört, beim Host nicht (kein Rückbau, nur zählen)
	var extra := 0
	for b: Building in _net_bld:
		if b != null and b.collapsed and not host_down.has(b.nid):
			extra += 1
	for s: Struct in _net_str:
		if s != null and s.destroyed and not host_gone.has(s.nid):
			extra += 1
	net_manifest_stats = {"bld_hit": hit, "bld_down": fell, "str_down": gone, "str_hit": scorched, "extra": extra}
	if hit > 0 or gone > 0 or scorched > 0 or extra > 0:
		print("[NET] destruction MANIFEST: %d Häuser beschädigt (%d eingestürzt), %d Strukturen zerstört, %d beschädigt, %d nur hier" % [
			hit, fell, gone, scorched, extra])
