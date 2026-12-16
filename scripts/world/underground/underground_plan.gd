extends RefCounted
## underground_plan.gd – WO ES KELLER, TUNNEL, BRÜCKEN UND KELLEREINGÄNGE GIBT (Plan „Keller, Kellereingänge, Tunnel und
## Brücken“, 2026-10-19). Statisch wie street_layout.gd: city_builder bzw. freeform_builder setzen den Stand vor dem
## Stadtbau aus der Mission (set_from_city), Session.release_all leert ihn (reset).
##   Rasterstadt: city.underground {auto, houses {"x,z": n}, tunnels[], bridges[], entrances[], removed[]} – Häuser über
##                die Grundrissmitte (auf 0,1 gerundet, Fangradius 1 m), automatisch erzeugte Elemente heißen auto_<art>_<hash>.
##   Freie Karte: house.basement 0..2 (fehlt = AUTO), layout.tunnels/bridges/entrances.
## DETERMINISMUS: Jedes Element hat seinen eigenen Hash-Seed (Salze 9907 Keller, 9913 Kellerkiosk, 9923 Tunnel,
## 9929 Brücke, 9931 Optik, 9937 Platzkiosk); _ctx.rng wird NIE benutzt – die bestehende Stadt bleibt bitgleich.
## Ebenen hier sind INTERN (levels.gd); auf Platte -1/-2.
##
## KELLER (Etappe 1, basement_levels – building_builder fragt es beim register() jedes begehbaren Hauses):
##   1. Harte Regeln zuerst, auch gegen die Datei: Cyber Labs und Wahrzeichen bekommen nie Keller (final.md E3:
##      surgery_crew rechnet Ebenen im Labor als level + dy/3; die Sockel der Wahrzeichen haben eigene Shader und würden
##      nicht aufgeschnitten).
##   2. VORGABE DER DATEI vor der Regel: Rasterstadt city.underground.houses["x,z"] (Grundrissmitte, 0,1 m, gefunden im
##      Umkreis von 1 m – eine Rundung oder ein um Zentimeter verrücktes Haus verliert seine Vorgabe so nicht), freie Karte
##      house.basement. Fehlt sie, gilt AUTO.
##   3. AUTO nur, wenn die Datei es will: Rasterstadt Vorgabe an (auto fehlt = true, auch in alten Missionen), freie Karte
##      Vorgabe AUS (final.md E8: „nur was gezeichnet ist“) – dort zählt nur city.underground.auto = true.
##      Der Würfel je Haus: seed = hash(Vector3i(x · 10, 9907, z · 10)) ^ CITY_SEED aus der Grundrissmitte, genau zwei
##      Würfe (Keller ja/nein, zweiter Keller ja/nein) – unabhängig davon, wie viele Häuser davor gebaut wurden.
##   4. HANG (nur mit Gelände): Steht der Boden ringsum (2 m vor dem Grundriss) mehr als 1 m unter der Hausunterkante, läge
##      die Kellerwand frei – dann keiner. In der Rasterstadt taucht die Fahrbahn unter den Blöcken um BLOCK_DIVE 8 m ab
##      (terrain_builder), aber nicht an der Blockkante: Dort steigt ihre Fläche bis zur Bordstein-Stützlinie wieder auf
##      Straßenhöhe, und am Hang (Hausunterkante = Gelände an der TÜR, block_builder._house) liegt sie bergseitig unter dem
##      Haus schon 3–5 m unter der Unterkante. Geprüft wird die echte Dreiecksfläche des Fahrbahnnetzes
##      (TerrainBuilder.mesh_y/mesh_top: dieselben Stützlinien und Diagonalen wie _grid_body) – ein Keller endet mindestens
##      DIVE_CLEAR über ihr, sonst wird er flacher.
##      B2 schneidet die Fahrbahn so nie, und B1 auch nicht.
##   Die Zahl ist ein WUNSCH: building_interiors.register klemmt weiter (kein Aufzug möglich -> 0).
##
## TUNNEL UND BRÜCKEN (Etappe 2, plan_grid / plan_layout – city_underground.gd ruft sie nach allen Häusern, VOR Werbung,
## Leitungen, Stromnetz und Bake). Ergebnis sind Specs für passages.gd (Kopf dort): Enden {entry, level (intern)}, pts
## (Welt, y = Fußboden von a, erster/letzter Punkt auf den Fassaden), width, style, sign – dazu class, auto, look_seed.
##   GEZEICHNET kommt zuerst und immer (wenn es gültig ist): Rasterstadt city.underground.tunnels/bridges (Häuser über die
##   Grundrissmitte "x,z", Fangradius 1 m), freie Karte layout.tunnels/bridges (Häuser über ihre Kennung). Pflicht auch
##   dort: beide Enden auf gleicher Fußbodenhöhe (± PASSAGE_DY) – walker._goal_y nimmt auf der Etagenkarte die eigene Höhe.
##   AUTOMATISCH nur in der Rasterstadt mit auto (Vorgabe an). Paare = einander zugewandte Fassaden achsparalleler Häuser
##   (wie street_wires._partner), 0,3–16 m Abstand, gemeinsame Frontlänge. Je Paar EIN eigener Würfel aus der Lage beider
##   Grundrissmitten (hash(Vector3i(hash(min), SALZ, hash(max))) ^ CITY_SEED) mit fester Zugzahl – Tunnel 2 Züge (Chance,
##   Lage), Brücke 3 (Chance, Lage, Ebene); _ctx.rng wird nie berührt. Kennung auto_tunnel_/auto_bridge_<Paar-Hash hex>,
##   city.underground.removed streicht einzelne. Angenommen wird GIERIG in der Reihenfolge des Paar-Hashs (nie in der
##   Bau-Reihenfolge): ein Haus mehr verschiebt nichts anderes.
##   TUNNEL (B1 <-> B1, beide Häuser mit Keller): CONNECTOR 0,3–6 m im Block, p 0,35; CROSSING 11,5–16 m quer unter einer
##     Straße, p 0,18, höchstens einer je Straßenabschnitt. Nie durch den Grundriss eines fremden Hauses MIT Keller (unter
##     Häusern ohne Keller hindurch ist frei), überall ≥ TUNNEL_COVER Boden über dem Tunnelboden, am Hang schneidet das
##     Fahrbahnnetz den Tunnel nie (_mesh_y).
##   BRÜCKE (Etage ≥ Config.BRIDGE_MIN_LEVEL, beide Enden Haltestelle, mindestens EIN Ende mit Aufzug (wie passages._parse),
##     |Δy| ≤ BRIDGE_DY, die Röhre passt in die Etage unter der niedrigeren Traufe – BRIDGE_FIT): ALLEY 2,4–6 m p 0,9 /
##     COURT 6–16 m p 0,9 (Mitte im Block) / STREET 11,5–16 m p 0,7 (Mitte über der Straße) nur mit Deck ≥
##     Config.BRIDGE_STREET_MIN_DECK über der Straße (Flugwagen 10 ± 2 m, Streife 6 m, Leitungen ab 7,6 m, Hochbrücke 7 m)
##     und ≥ JUNCTION_CLEAR von jeder Kreuzung (Himmelswerbung; gewürfelt wird die Lage nur im freien Teil der Front).
##     Viertel ändern die Chance (BRIDGE_DISTRICT). Der Brückenkasten darf keine ECHTE Fassadendeko schneiden
##     (Leuchtschilder, Bildschirme, Holo-Projektoren, Feuerleitern … – globale AABBs der Kinder beider Häuser und der
##     Nachbarn, Rumpf ausgenommen; geprüft wird die echte Röhre, DECO_UNDER .. BRIDGE_FIT) und kein fremdes Haus. LAGE und
##     ETAGE werden gesucht, nicht nur gewürfelt: Lagen ab dem Wurf (_spots, BRIDGE_LIFT_CLEAR vom Aufzug), je Lage die
##     Etagen, die all das bestehen; davon _pick_level (bevorzugt die im Kamerabild – Deck ≤ BRIDGE_VIEW_DECK über dem
##     Boden –, darunter eher die Mitte). Zwischen hohen Häusern einer Gasse oder eines Hofs mit STACK_CHANCE eine ZWEITE
##     Brücke ≥ STACK_GAP darüber oder darunter (_stacked, Salz SALT_STACK, eigene Kennung).
##     NUTZERFRAGE 2026-10-21 („warum gibt es in free roam keine brücken von haus zu haus?“): Vorher p 0,15/0,2/0,25,
##     0,5 m Luft unter der Traufe (jedes 3-Etagen-Haus fiel heraus), Höfe nur bis 12 m, eine gewürfelte Lage und Etage
##     ohne Ausweichen bei Deko/fremdem Haus/Aufzug, 2 je Haus – gemessen 7x7 Free Roam: 9 Brücken bei 472 Paaren, danach 61
##     (freie Stadt SW2_CITY_HALF=2: 10 -> 78). Bilanz je Klasse und Grund: Zeile „UNDERGROUND BRIDGE PLAN“ (bridge_hist).
##   BEIDE: ≥ LIFT_CLEAR zwischen Öffnung und Aufzugsschacht, ≤ PER_HOUSE (Brücken BRIDGE_PER_HOUSE) je Haus und Art,
##     Öffnungen derselben Wand ≥ OPENING_GAP auseinander, keine zwei Durchgänge im selben Raum (Kästen schneiden sich nicht).
##
## KELLEREINGÄNGE (Etappe 3, final.md E5 – plan_grid/plan_layout liefern sie unter "entrances"). Ein Straßeneingang ist ein
## überdachter Treppenkiosk (UndergroundKit.kiosk: Ursprung = Mitte der Grundfläche am Boden, x quer, z längs, Tür an der
## +z-Stirn; yaw wie Basis(UP, yaw), d. h. Türblick = (sin yaw, 0, cos yaw)). Spec für passages.add_entrance (Ebenen intern):
##   {id, kind "cellar"|"plaza", p: Vector3 (SCHWELLE der Straßentür, y = Boden – so liest passages.gd den Kiosk: Ursprung
##    = p − Türblick · size.z/2), centre (Mitte der Grundfläche), yaw, size (x quer, y Höhe, z längs), door (Standpunkt
##    KIOSK_DOOR_OUT vor der Tür), normal (Türblick), to: {entry, level} | {tunnel, entry, level, point},
##    bottom (cellar: Mitte der EXIT-Öffnung auf der Kellerwand, y = Fußboden; plaza: Tunnelende unter der Kioskmitte),
##    bottom_normal (cellar: Fassadennormale nach außen; plaza: vom Tunnelende zurück in den Tunnel), facade_normal,
##    exit_width, sign, auto, class, look_seed}
##   KELLERKIOSK (Salz 9913, je Haus genau 3 Züge: Chance, Fassade, Lage): Häuser mit Keller, nur an Fassaden am Blockrand
##     (KIOSK_FACADE_BAND = Gehweg 3,45–6 m tief). Türme dürfen auch: ihre Pollerreihe 1 m vor der Fassade (tower_dressing,
##     Feld "props_clutter") und Holo-Pfosten stehen im Hinderniskatalog, das Vordach (ab 3,3 m) hängt über dem Kioskdach. Er steht längs an der Fassade, KIOSK_WALL_GAP davor, 1,6 m tief – seine
##     Außenkante bleibt diesseits der Kisten-, Tonnen- und Sacklinie von street_builder (Bordstein − 1,0 … − 1,35 m), die
##     also nichts weglassen muss. Tür den Gehweg entlang zur Mitte der Blockseite (weg von der Kreuzung, wo die Leute
##     laufen). Frei bleiben: jede Türspur (Türmitte ± DOOR_WIDTH/2 + 0,5, KIOSK_DOOR_DEPTH vor der Fassade – auch die der
##     Nachbarn; krit_darstellung 9 statt DOOR_CLEAR 2,2, sonst passte an kaum einen Laden einer), KIOSK_LAMP_ALONG entlang zu
##     jeder Laterne (daneben bleiben nur 0,75 m Weg), die Kreuzungsecken (along_limit − 0,5), KIOSK_KEEP_CLEAR zu allem, was
##     die Mission hinstellt, jeder feste Körper und jedes Möbel des Gehwegs, echte Fassadendeko. Unten liegt die EXIT-Öffnung
##     (nicht begehbar) mitten unter dem Kiosk in der Kellerwand des Besitzers, LIFT_CLEAR vom Schacht; der Kiosk selbst darf
##     vor die Nachbarfassade reichen (krit_darstellung 9). Mäßige Dichte: Chance nach Bautyp (Clubs, Bars, Läden zuerst), je
##     Haus und Blockseite einer, KIOSK_SPACING Abstand, im Mittel höchstens einer je Block.
##   PLATZKIOSK (Salz 9937, je Platzseite bzw. zugedeckter Straße genau 3 Züge): auf Platzblöcken (PLAZA_ARCHETYPES) innen an
##     der Grundstückskante, Tür zur Straße; auf zugedeckten Straßen (StreetLayout.removed) mitten auf dem Streifen, längs.
##     Dazu sein Tunnel (b = {"entrance": id}) vom B1 des nächsten Hauses, dessen Fassade an derselben Straße liegt:
##     senkrecht unter die Straßenachse, die Achse entlang, hinein bis unter die Kioskmitte (≤ 2 Knicke, ≤ PLAZA_TUNNEL_MAX).
##   GEZEICHNET: city.underground.entrances bzw. layout.entrances {id, kind, p: [x, z] (Türschwelle wie in der Spec), yaw,
##     to: {house, level} | {tunnel}, sign}; der Tunnel eines Platzkiosks steht in tunnels mit dem Ende b = {"entrance": id}
##     (a darf es auch sein, der Planer dreht ihn). Die Datei hat das letzte Wort.
##   Ausstanzung im Gehweg-Netz, Körper und Optik baut passages.gd (add_entrance). Möbel, die NACH dem Planer entstehen,
##   weichen über kiosks/in_kiosk: city_builder lässt Litfaßsäulen und Automaten NACH ihren Würfen weg, freeform_dressing
##   lässt Laternen aus (dort ohne Würfel des Stadt-RNG).
##
## LANGE DURCHGÄNGE (Nutzerwunsch 2026-10-19: „es dürfen auch lange tunnel entstehen und brücken“):
##   LONG TUNNEL (Salz 9923, je Fassadenpaar genau 3 Züge): B1 <-> B1 zweier Häuser, deren Fassaden an DERSELBEN Straße
##     liegen (gleiche oder Gegenseite): senkrecht unter die Straßenachse, die Achse entlang, senkrecht ins andere Haus – Z-
##     bzw. U-Form mit 2 Knicken, Weg LONG_TUNNEL_LENGTH. Unter der Achse liegt nie ein Keller, überall ≥ TUNNEL_COVER Boden;
##     die Teilung nie dicht an einem Knick (BEND_SPLIT_CLEAR – dort schnitte der Link die Ecke). Konflikte je Abschnitt
##     (Kasten je Wegstück statt eines Gesamtkastens: ein Z-Tunnel sperrte sonst ein ganzes Rechteck).
##   LONG BRIDGE (Salz 9929, je Paar genau 4 Züge, p 0,85, die ersten LONG_SPOT_TRIES Lagen von _spots): 16–40 m gerade
##     zwischen zugewandten Fassaden; dazwischen nur NIEDRIGERE
##     Häuser (ihr höchster Punkt samt Aufsatz, Schlot, Schüssel + LONG_ROOF_CLEAR unter dem Tragwerk); über einer Straße nur mit Deck ≥
##     Config.BRIDGE_STREET_MIN_DECK und überall ≥ JUNCTION_CLEAR von jeder Kreuzung; echte Fassadendeko und Holo-/Himmels-
##     projektoren im Weg verbieten sie. Tragwerk zeichnet SkybridgeKit: "structure" truss | cables, "headroom" je Ende.
##   Reihenfolge der Annahme: Platzkiosks samt Tunnel (selten, brauchen genau ihre Straße), dann die langen Durchgänge
##   (Nutzer: deutlich vorhanden, aber kein Spam – Kappe _cap(LONG_PER_BLOCKS): ein paar je 5 x 5 Blöcke), dann die kurzen
##   Klassen von Etappe 2, zuletzt die Kellerkiosks (die nur eine Öffnung in der Kellerwand brauchen).
##
## VERSIEGELTE EINGÄNGE (Etappe 4, Nutzerwunsch 2026-10-20: „ich kann auch gebäude eingänge entfernen, sodass manche gebäude
## nur durch tunnel zu erreichen kann“). Eine versiegelte Front hat keine Straßentür: building_builder baut dort statt Tür bzw.
## Schaufenster die Stahlplatte (SealedDoorKit) und reicht die Normale an interiors.register (Parameter sealed) – der Kern legt
## dann weder Türpolygon noch Türdurchgang auf die Weltkarte. Entschieden wird VOR dem Bake, beim Bau des Hauses (sealed_for).
##   DATEI: freie Karte house.sealed = "all" | [Seiten 0..3] (lokal wie door.side: 0 = +Z, 1 = +X, 2 = −Z, 3 = −X, dreht mit
##          yaw), Rasterstadt city.underground.sealed {"x,z": "all" | [Seiten]} (Grundrissmitte wie houses, Seiten im Rahmen
##          des Körpers – bei den achsparallelen Häusern der Rasterstadt = Welt). Ein Eintrag mit [] heißt „offen“ und
##          überstimmt die Automatik. Die Datei hat das letzte Wort.
##   AUTOMATIK (nur Rasterstadt mit auto, Salz 9949, ein Zug je Haus): Tresore – Datenfestungen (SEALED_TYPES) überall, dazu
##          bunkerartige PRIVATE Häuser der Konzern-, Regierungs- und Industrieviertel (SEALED_DISTRICTS: gewöhnliche Häuser und
##          Türme ab PLAIN_MIN_AREA Grundfläche, nie ein öffentlicher Laden) – gemessen 2026-10-20: In der Rasterstadt dieses
##          Seeds steht KEINE einzige Datenfestung (Solitärblöcke sind selten), mit ihnen allein gäbe es nie einen Tresor. Dazu
##          Keller, begehbar, Würfel < SEALED_CHANCE, höchstens EINER je SEALED_SUPER x SEALED_SUPER Blöcke (der erste in
##          Bau-Reihenfolge). Alle
##          Fronten zu. Den Weg hinein garantiert plan_grid: Hat der Tresor nach allen Klassen weder Tunnel noch Brücke noch
##          Kellerkiosk, bekommt er einen – Tunnel zu einem Nachbarn (Wurf überstimmt), sonst ein langer Tunnel an seiner Straße,
##          sonst ein Kellerkiosk an einer seiner Gehwegfassaden (ohne Schild). Findet sich nichts, meldet die Bilanz ihn als
##          „unreachable“ (interiors.has_way_in sagt dann false, die KI weicht aus).
##
## VERTRAG: Etappe 1 (set_from_city, reset, basement_levels, note_house, house_key), Etappe 2 (plan_grid, plan_layout),
## Etappe 3 (Kellereingänge, lange Durchgänge; kiosks, in_kiosk, footprints) und Etappe 4 (sealed_for, sealed_value,
## is_auto_sealed, autofill) gefüllt.

const Config = preload("res://scripts/config.gd")
const Levels = preload("res://scripts/world/levels.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const TerrainBuilder = preload("res://scripts/world/terrain_builder.gd")
const Districts = preload("res://scripts/data/districts.gd")
const StreetLayout = preload("res://scripts/world/street_layout.gd")

## Salz des Kellerwürfels (final.md E8, per grep frei)
const SALT_BASEMENT := 9907
## Rasterstadt: Keller- und Versiegelungswürfel würfeln aus der Lage im ALTEN 66-m-Raster (wie block_builder.SEED_GRID /
## _seed_at), damit jedes Haus nach dem Straßenumbau (Raster 73, 2026-10-21) dieselben Keller und dieselben Tresore bekommt
## wie vorher. Mit der Weltlage traf die Versiegelung in new_mission_2 ein Haus am Stadtrand ohne jeden möglichen Zugang
## („Tresor … ohne Weg hinein“). Nur der Würfel – Schlüssel, Dateivorgaben und auto_sealed bleiben in Weltkoordinaten.
const SEED_GRID := 66.0
## city.base einer freien Karte (= CityModel.BASE_FREEFORM) – hier eigens, damit dieses Skript die freie Karte nicht lädt
const BASE_FREEFORM := "freeform"
## Cyber Lab: nie ein Keller (siehe Kopf, Regel 1)
const LAB_TYPE := "cyberlab"

## Vorgabe der Datei: so weit darf die Grundrissmitte von ihrem Schlüssel abweichen. Die Nachschlagetabelle rastert in
## KEY_CELL; gesucht wird in den 3 x 3 Zellen um den Punkt – das deckt den Fangradius, solange KEY_CELL >= KEY_CATCH.
const KEY_CATCH := 1.0
const KEY_CELL := 2.0

## AUTOMATIK je Bautyp: [Chance auf einen Keller, Chance auf den zweiten, wenn es einen gibt]. Unbekannte Typen zählen wie
## gewöhnliche Häuser (""). Was nach unten gehört, hat fast immer einen: Server einer Datenfestung, Clubräume, Lager eines
## Kaufhauses, Technik eines Turms. Gewöhnliche Häuser etwa jedes vierte, und nur ab PLAIN_MIN_AREA Grundfläche – ein
## Kiosk zwischen zwei Häusern bekäme sonst einen Aufzug nur für den Keller.
const AUTO_RULES := {
	"datenfestung": [1.0, 0.75],
	"stripclub": [0.95, 0.4],
	"turm": [0.75, 0.4],
	"kaufhaus": [0.75, 0.35],
	"klinik": [0.7, 0.3],
	"wohnsilo": [0.6, 0.25],
	"ripperdoc": [0.6, 0.0],
	"pfandhaus": [0.6, 0.0],
	"arkade": [0.5, 0.0],
	"nudelbar": [0.3, 0.0],
	"": [0.25, 0.0],
}
const PLAIN_MIN_AREA := 80.0

## HANG (Kopf, Regel 4): Ring um den Grundriss, Prüfabstand darauf, erlaubte Stufe nach unten
const RING := 2.0
const RING_STEP := 3.0
const EXPOSE_MAX := 1.0
## Unter dem Kellerfußboden: Bodenplatte (building_interiors.FLOOR_SLAB 0,2) samt Liner-Boden, dann Luft bis zur Fahrbahn
const SLAB_ALLOWANCE := 0.3
const DIVE_CLEAR := 0.3

## TUNNEL UND BRÜCKEN (Kopf). Salze per grep frei (final.md E8): Tunnelpaar, Brückenpaar, Optik (Stil, Leuchtschrift).
const SALT_TUNNEL := 9923
const SALT_BRIDGE := 9929
const SALT_LOOK := 9931
## Zweite Brücke übereinander (_stacked), per grep frei
const SALT_STACK := 9953
## Paarsuche: Rasterzelle der Grundrisse, Fassadenabstand überhaupt, kleinste gemeinsame Frontlänge (schmalste Öffnung
## plus die Ecken)
const PAIR_CELL := 32.0
## Straßenachse -> Fassade (halbe Fahrbahn + Gehweg: 10,0, vorher 6,5) und Fassade -> Fassade über die Straße (20, vorher 13).
## Alle Spannen der Straßenklassen unten leiten sich daraus ab (Fahrbahn 9 m / Gehweg 5,5 m, roads_plan §3).
const FACADE_AXIS := (Config.BLOCK_SPACING - Config.SIDEWALK_SIZE) / 2.0 + Config.SIDEWALK_SETBACK
const STREET_FACADES := 2.0 * FACADE_AXIS
const PAIR_GAP := Vector2(0.3, STREET_FACADES + 3.0)
const PAIR_OVERLAP_MIN := 4.0
## Klassen: Fassadenabstand, Chance je Paar
const CONNECTOR_GAP := Vector2(0.3, 6.0)
const CONNECTOR_CHANCE := 0.35
const CROSSING_GAP := Vector2(STREET_FACADES - 1.5, STREET_FACADES + 3.0)
const CROSSING_CHANCE := 0.18
## Brücken (Nutzer 2026-10-21: „warum keine Brücken von Haus zu Haus?“ – vorher 0,15 / 0,2 / 0,25, kaum zu finden). Hoch,
## weil die Geometrie ohnehin aussiebt: In der 7x7-Stadt bleiben nach Etage (beide Häuser ab 3 Etagen), fremdem Haus
## dazwischen, Leuchtwerbung und Aufzug von ~600 Paaren nur ~60 übrig (Zeile „UNDERGROUND BRIDGE PLAN“).
const ALLEY_GAP := Vector2(2.4, 6.0)
const ALLEY_CHANCE := 0.9
## COURT bis 16 m (vorher 12): Höfe im Block sind oft 12–16 m breit (gemessen 7x7: 63 Paare hoher Häuser) – ohne Straße
## darunter gilt dort nur BRIDGE_MIN_LEVEL; Fachwerk braucht erst SkybridgeKit.LONG_SPAN 16 m
const COURT_GAP := Vector2(6.0, 16.0)
const COURT_CHANCE := 0.9
const STREET_GAP := Vector2(STREET_FACADES - 1.5, STREET_FACADES + 3.0)
const STREET_CHANCE := 0.7
## Brücken je Viertel (entwurf_C 2.5): Glasröhren über den Straßen der Innenstadt, Laufstege in Slums und Industrie, im
## Tempelviertel halb so viele. Faktor auf die Chance der Klasse, höchstens CHANCE_MAX.
const BRIDGE_DISTRICT := {
	"finanz": {"street": 1.6}, "zentrum": {"street": 1.6}, "regierung": {"street": 1.6},
	"slums": {"alley": 1.5}, "industrie": {"alley": 1.5},
	"tempel": {"alley": 0.5, "court": 0.5, "street": 0.5},
}
const CHANCE_MAX := 0.9
## Tunnel: so viel Boden über dem Tunnelboden mindestens (Ground-Box 1 m + 2,4 m Kopfhöhe, wie der Keller), Abtastschritt;
## Band um den Tunnelboden, in dem das Fahrbahnnetz eines Geländes nie liegen darf; Höhe des Tunnelkastens für Konflikte
const TUNNEL_COVER := 3.4
const COVER_STEP := 1.0
const TUNNEL_BAND := Vector2(-0.6, 3.4)
const TUNNEL_HEAD := 2.8
## Brücke: Röhre über dem Deck, Tragwerk darunter, Luft über dem Dach eines fremden Hauses darunter (_foreign; die eigene
## Traufe regelt BRIDGE_FIT); Abstand zu den Kreuzungsmitten (STREET)
const BRIDGE_TUBE := 3.2
const BRIDGE_UNDER := 0.5
const BRIDGE_ROOF_CLEAR := 0.5
const JUNCTION_CLEAR := 14.0
## Etagenwahl der Brücke: Die Röhre (SkybridgeKit.TUBE_HEIGHT 2,9 + Rippen) passt in eine Etage – jede Etage UNTER der
## niedrigeren Traufe trägt eine Brücke, auch die oberste (vorher Röhrenkasten 3,2 + 0,5 Luft: ein 3-Etagen-Haus bekam nie
## eine). Kamerabild: Bei Zoom 36 und 40° Neigung steht die Kamera ~23 m über der Straße – Decks bis BRIDGE_VIEW_DECK über
## dem Boden sieht man von schräg oben, höhere hängen am Bildrand oder über der Kamera und werden nur genommen, wenn
## nichts darunter passt. BRIDGE_MID_SPREAD: Anteil der Etagenspanne, über den der Wurf streut (um die Mitte).
const BRIDGE_FIT := 3.0
const BRIDGE_VIEW_DECK := 19.0
const BRIDGE_MID_SPREAD := 0.7
## ZWEITE BRÜCKE übereinander zwischen hohen Häusern (Gasse, Hof; _stacked): Chance je Paar, Abstand der Decks (2 Etagen –
## die Kästen BRIDGE_UNDER .. BRIDGE_TUBE berühren sich nie)
const STACK_CHANCE := 0.8
const STACK_GAP := 6.0
## Lagensuche der Brücke entlang der Front (_spots): Schritt (m) rings um die gewürfelte Lage; geprüft werden höchstens
## BRIDGE_SPOT_TRIES Lagen, bei langen Brücken LONG_SPOT_TRIES (jede Lage tastet Häuser, Körper und Bäume darunter ab –
## gemessen 7x7: 6 statt 2 Lagen ergaben keine lange Brücke mehr, nur Planungszeit)
const BRIDGE_SCAN := 1.0
const BRIDGE_SPOT_TRIES := 14
const LONG_SPOT_TRIES := 2
## Abstand Brückenöffnung–Aufzugsschacht: Die Brückentür ist eine Tür mit Portal, kein Gang durch die Etage – wie der
## Kellerkiosk (KIOSK_LIFT_CLEAR) reicht weniger als LIFT_CLEAR der Tunnel, solange der freie Ring des Baukastens um den
## Schacht (interior_kit.LIFT_CLEARANCE 0,6) samt Portalrahmen frei bleibt. Gemessen 7x7: mit 2 m fanden 26 kurze Paare keine
## Lage, mit 1,2 m 16.
const BRIDGE_LIFT_CLEAR := 1.2
## Gleiche Fußbodenhöhe: automatisch BRIDGE_DY, Gezeichnetes PASSAGE_DY (final.md E4: ±0,3 Pflicht)
const BRIDGE_DY := 0.25
const PASSAGE_DY := 0.3
## Öffnungen: je Haus und Art höchstens PER_HOUSE (Brücken BRIDGE_PER_HOUSE); Abstand Öffnung–Aufzugsschacht (Rechteck der Öffnung OPENING_DEPTH tief
## ins Haus); Ecke frei; Abstand zweier Öffnungen derselben Wand
const PER_HOUSE := 2
## Brücken je Haus (2026-10-21, vorher PER_HOUSE 2): ein Turm darf Knoten mehrerer Stege sein
const BRIDGE_PER_HOUSE := 4
const LIFT_CLEAR := 2.0
const OPENING_DEPTH := 2.0
const CORNER_CLEAR := 0.8
const OPENING_GAP := 2.0
## Gang zwischen den Fassaden: so viel breiter wird er für die Prüfung gegen fremde Häuser
const CORRIDOR_SIDE := 0.2
## FASSADENDEKO (Kopf): Anker-Teile (Schild, Bildschirm, Projektor – alles UNTER einem Zwischenknoten) zählen ab der
## Fassade, lose Teile direkt am Körper (Simse, Fensterbänder, Leitern) erst ab DECO_INSET vor der Fassade – ein 10 cm
## Sims stört keine Brücke, eine 1,5 m Feuerleiter schon. Seitlich DECO_SIDE Luft; Nachbarn bis DECO_REACH zählen mit.
const DECO_INSET := 0.35
const DECO_SIDE := 0.3
const DECO_REACH := 3.0
## Höhe des Dekotests: von der Deck-Unterkante (SkybridgeKit.DECK_T 0,35 + 5 cm) bis BRIDGE_FIT über dem Deck – die echte
## Röhre, nicht der Konfliktkasten (BRIDGE_UNDER/BRIDGE_TUBE). Vorher schnitt ein 0,5-m-Gesims 10 cm über der Röhre noch
## den Kasten (2026-10-21, gemessen 7x7: die meisten Deko-Absagen waren Gesimsbänder knapp über oder unter der Röhre).
const DECO_UNDER := 0.4

## KELLEREINGÄNGE (Kopf). Salze per grep frei (final.md E8).
const SALT_CELLAR := 9913
const SALT_PLAZA := 9937
## Planungsmaß der Kiosks wie UndergroundKit.CELLAR_KIOSK_SIZE / PLAZA_KIOSK_SIZE (x quer, y Dach, z längs, Tür an +z) –
## hier eigens, damit der Planer den Baukasten (Shader) nicht lädt; ändert RENDER die Maße, hier mitziehen.
const CELLAR_KIOSK := Vector3(1.6, 2.45, 3.2)
const PLAZA_KIOSK := Vector3(3.0, 3.1, 5.0)
## Kellerkiosk: Luft zur Fassade; Türpunkt vor der Tür; Breite der EXIT-Öffnung unten (lichte Treppe 1,1 + Rahmen)
const KIOSK_WALL_GAP := 0.1
const KIOSK_DOOR_OUT := 0.6
const KIOSK_EXIT_WIDTH := 1.6
## Abstand der EXIT-Öffnung zum Aufzugsschacht: kleiner als LIFT_CLEAR der Durchgänge – unten ist sie eine geschlossene Tür
## mit einem Ankunftspunkt davor, kein Gang durch die Etage (gemessen 7x7: mit 2 m scheiterten 15 von 91 Kellerhäusern daran)
const KIOSK_LIFT_CLEAR := 1.0
## Türspur (krit_darstellung 9): Türmitte ± KIOSK_LANE entlang der Fassade, KIOSK_DOOR_DEPTH tief davor
const KIOSK_LANE := Config.DOOR_WIDTH / 2.0 + 0.5
const KIOSK_DOOR_DEPTH := 2.5
## Laternen stehen 0,4 m vor dem Bordstein: entlang KIOSK_LAMP_ALONG Abstand, quer zählt alles bis KIOSK_LAMP_ACROSS
const KIOSK_LAMP_ALONG := 1.5
const KIOSK_LAMP_ACROSS := 1.5
const KIOSK_KEEP_CLEAR := 2.0
const KIOSK_SPACING := 14.0
## Fassade -> Blockmitte: Blockrand (Hausflucht 26,5 = Gehweg 3,5); hinter 24 m stünde davor schon ein Vorplatz
const KIOSK_FACADE_BAND := Vector2(24.0, 26.55)
## Kreuzungsecken: so weit innerhalb der Grenze, bis zu der street_builder Möbel stellt (along_limit)
const KIOSK_CORNER := 0.5
## Freiheit gegen feste Körper (Rechtecke) und Möbelpunkte (Radius); Gelände: Ecken so eben
const KIOSK_BLOCKER_PAD := 0.15
const KIOSK_POINT_RADIUS := 0.7
const KIOSK_FLAT := 0.05
const KIOSK_STEP := 0.5
## Möbel-Gruppen, die schon VOR dem Planer stehen (Laternen eigens): Punkt + KIOSK_POINT_RADIUS
const KIOSK_POINT_GROUPS := ["trees", "holo_projectors", "sky_projectors", "props", "ad_columns", "vending_machines"]
const BLOCKER_CELL := 8.0
## Chance auf einen Kellerkiosk je Bautyp (Clubs, Bars, Läden zuerst; Datenfestung hat keinen offenen Zugang)
const CELLAR_CHANCE := {
	"stripclub": 0.9, "nudelbar": 0.8, "arkade": 0.75, "pfandhaus": 0.65, "ripperdoc": 0.65, "kaufhaus": 0.55,
	"klinik": 0.5, "turm": 0.55, "wohnsilo": 0.5, "datenfestung": 0.0, "": 0.6,
}
## Leuchtschild am Kellerkiosk (englisch, Spieltext)
## Platzkiosk: Blocktypen, Chance je Seite, Tunnel höchstens so lang; Kiosk endet so weit innerhalb der Grundstückskante;
## Suche entlang der Seite; auf einer zugedeckten Straße mindestens so viel Weg entlang der Achse (sonst stünde er quer)
const PLAZA_ARCHETYPES := ["platz", "gruen"]
const PLAZA_CHANCE := 0.75
const PLAZA_TUNNEL_MAX := 60.0
const PLAZA_INSET := 0.5
const PLAZA_SCAN := 20.0
const PLAZA_LEG_MIN := 6.0
const PLAZA_STRIP_END := 9.0
const PLAZA_PER_BLOCKS := 12.0
const CELLAR_PER_BLOCKS := 1.0

## LANGE DURCHGÄNGE (Kopf, Nutzerwunsch 2026-10-19)
const LONG_TUNNEL_LENGTH := Vector2(24.0, 120.0)
const LONG_TUNNEL_CHANCE := 0.3
## Fassade -> Straßenachse (FACADE_AXIS 10,0 − 1 .. + 2; vorher 5,5–8,5 bei 6,5)
const LONG_AXIS_BAND := Vector2(FACADE_AXIS - 1.0, FACADE_AXIS + 2.0)
const BEND_SPLIT_CLEAR := 2.0
const LONG_BRIDGE_GAP := Vector2(STREET_FACADES + 3.0, 40.0)
const LONG_BRIDGE_CHANCE := 0.85
## Luft zwischen dem höchsten Punkt eines niedrigeren Hauses unter der Brücke (samt Aufsatz und Dachkram, _top_in) und der
## Unterkante des Tragwerks (Deck − BRIDGE_UNDER − TRUSS_ALLOWANCE)
const LONG_ROOF_CLEAR := 0.8
## Schrägseile nur, wenn beide Fassaden so weit über das Deck reichen (Anker über dem Deck, nie auf einem Dach)
const CABLE_HEADROOM := 6.0
## Fachwerk unter einem 40-m-Deck (SkybridgeKit.truss_depth, TRUSS_MAX) – für Kasten und Dachluft
const TRUSS_ALLOWANCE := 2.5
## Kappen: höchstens Blockzahl / LONG_PER_BLOCKS (mindestens 2) je Art
const LONG_PER_BLOCKS := 6.0
## Seiten eines achsparallelen Hauses (Index = Fassadenkennung in Seeds): +x, -x, +z, -z
const FACE_NORMALS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
## MESSLÄUFE (Determinismus-Vergleich, wie SW2_CITY_HALF): "1" = keine automatischen Kellereingänge (Platz- und
## Kellerkiosks samt Platztunnel); alles andere unverändert. Im Spiel nie gesetzt.
const ENV_NO_KIOSKS := "SW2_UG_NO_KIOSKS"

## VERSIEGELTE EINGÄNGE (Kopf). Salz per grep frei (9941 hat interior_kit für die Kellerausstattung).
const SALT_SEALED := 9949
## Automatik: Bautypen, Chance je Haus, Kantenlänge der Superzelle in Blöcken (höchstens ein Tresor je Zelle)
const SEALED_TYPES := ["datenfestung"]
const SEALED_DISTRICTS := ["zentrum", "finanz", "regierung", "industrie"]
const SEALED_PLAIN_TYPES := ["", "turm"]
const SEALED_CHANCE := 0.6
const SEALED_SUPER := 5
## Wert „alle Fronten“ in Datei und Speicher
const SEALED_ALL := "all"
## Seiten eines Hauses wie editor_houses / HouseBuilder.SIDE_NORMALS (door.side): 0 = +Z, 1 = +X, 2 = −Z, 3 = −X. Exakte
## Achsvektoren (MeshFactory.facade_half_extent prüft |normal.x| > 0). Eigens hier, damit dieser Planer house_builder nicht lädt.
const SIDE_NORMALS: Array[Vector3] = [Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0),
	Vector3(-1.0, 0.0, 0.0)]
## Leuchtschild am erzwungenen Kellerkiosk eines Tresors (englisch, Spieltext)
## MESSLÄUFE (wie ENV_NO_KIOSKS): "1" = keine automatischen Tresore (Vorgaben der Datei gelten weiter). Im Spiel nie gesetzt.
const ENV_NO_SEAL := "SW2_UG_NO_SEAL"

## Stand der laufenden Stadt (wie StreetLayout.removed): aus city.underground bzw. den Häusern der freien Karte.
##   freeform  bool    freie Karte?
##   auto      bool    Regel für Häuser ohne Vorgabe
##   houses    Dictionary Vector2i (Zelle KEY_CELL) -> Array von [Vector2 (Grundrissmitte x/z), int (Kellerzahl 0..2)]
##   tunnels, bridges, entrances, removed   Kopien aus city.underground (Rasterstadt, öffentliche Ebenen) – Etappe 2/3
##   sealed    Dictionary Vector2i (Zelle KEY_CELL) -> Array von [Vector2 (Grundrissmitte), "all" | Array[int] Seiten im Rahmen
##             des Körpers] – Etappe 4 (freie Karte: schon mit yaw gedreht, note_house)
## Leer (nach reset) gilt: Rasterstadt mit AUTO.
static var current := {}
## Automatisch versiegelte Tresore des laufenden Stadtbaus: Grundrissmitte in Dezimetern (= Site.key) -> true. plan_grid
## garantiert ihnen einen Weg hinein; der Editor zeigt sie (is_auto_sealed).
static var auto_sealed := {}
## Superzellen (SEALED_SUPER), in denen schon ein Tresor steht
static var _sealed_supers := {}
## Bilanz des letzten plan_grid (Tests, Fehlersuche): Paare, Kandidaten, Ablehnungsgründe ("t:roll", "b:deco" …), ms
static var last_stats := {}
## BRÜCKENBILANZ des letzten plan_grid (Zeile „UNDERGROUND BRIDGE PLAN“, Nutzerfrage 2026-10-21 „warum keine Brücken von
## Haus zu Haus?“): Klasse (alley | court | street | long | none) -> {Grund -> Zahl}; Gründe wie in last_stats ohne
## Präfix, dazu "pairs" (Paare dieser Klasse), "accepted".
static var bridge_hist := {}
## Klasse des gerade geprüften Brückenkandidaten (für _why) – leer = keine Brückenbilanz
static var _hist_class := ""
## Warum _bridge_levels zuletzt nichts fand: "short" (keine Etage ab BRIDGE_MIN_LEVEL unter beiden Traufen), "stop"
## (keine Haltestelle), "dy" (keine gleiche Fußbodenhöhe), "deck" (über der Straße unter BRIDGE_STREET_MIN_DECK)
static var _levels_why := ""
## Kästen je Körper für _top_in / _deco_hits (Instanz-ID -> _body_shapes) – nur während eines Planungslaufs
static var _shape_cache := {}
## Grundflächen der Kiosks, die passages.gd beim letzten Stadtbau angenommen hat (city_underground trägt sie ein):
## [{"c": Vector2 (Mitte x/z), "half": Vector2 (quer, längs), "yaw": float}] – city_builder lässt darin Möbel weg (in_kiosk).
static var kiosks: Array = []


## Stand aus den Stadtdaten der Mission übernehmen (edits = mission.city). Rasterstadt: city.underground; freie Karte:
## city.underground.auto (fehlt = aus) und house.basement aus city.layout.houses. Der Editor baut freie Häuser auch einzeln
## neu – dafür meldet house_builder jedes Haus vor dem Bau noch einmal selbst (note_house).
static func set_from_city(edits: Dictionary) -> void:
	var freeform := str(edits.get("base", "")) == BASE_FREEFORM
	var raw: Variant = edits.get("underground", {})
	var ug: Dictionary = raw if raw is Dictionary else {}
	current = _fresh(freeform, _flag(ug.get("auto"), not freeform))
	auto_sealed = {}
	_sealed_supers = {}
	for key: String in ["tunnels", "bridges", "entrances", "removed"]:
		var list: Variant = ug.get(key, [])
		current[key] = (list as Array).duplicate(true) if list is Array else []
	if freeform:
		var layout: Variant = edits.get("layout", {})
		var houses: Variant = (layout as Dictionary).get("houses", []) if layout is Dictionary else []
		for house: Variant in (houses if houses is Array else []):
			if house is Dictionary:
				var at: Variant = _xz((house as Dictionary).get("p"))
				if at is Vector2:
					_note(at, (house as Dictionary).get("basement"))
					_note_sealed(at, _turned_sides((house as Dictionary).get("sealed"), (house as Dictionary).get("yaw", 0.0)))
		return
	var table: Variant = ug.get("houses", {})
	if table is Dictionary:
		for key: Variant in table:
			var at: Variant = _parse_key(str(key))
			if at is Vector2:
				_note(at, (table as Dictionary)[key])
	# VERSIEGELT (Etappe 4): {"x,z": "all" | [Seiten]} – Seiten im Rahmen des Körpers (Raster = Welt)
	var sealed: Variant = ug.get("sealed", {})
	if sealed is Dictionary:
		for key: Variant in sealed:
			var at: Variant = _parse_key(str(key))
			if at is Vector2:
				_note_sealed(at, sealed_value((sealed as Dictionary)[key]))


## Stand leeren (Session.release_all, Szenenwechsel).
static func reset() -> void:
	current = {}
	last_stats = {}
	kiosks = []
	auto_sealed = {}
	_sealed_supers = {}


## FREIE KARTE: Kellerwunsch eines Hauses unmittelbar vor seinem Bau (house_builder.build). Der Editor baut ein geändertes
## Haus allein neu (Signatur in city_model), ohne set_from_city – so gilt immer der Wert aus dem Modell, auch nach dem
## Verschieben. Alte Einträge im Fangradius fallen weg; ohne Feld bleibt das Haus auf AUTO.
## VERSIEGELT (Etappe 4): ebenso house.sealed – mit yaw in den Rahmen des Körpers gedreht (_turned_sides), den building_builder
## als Fronten kennt. Ohne Feld: offen (die freie Karte kennt keine Automatik).
static func note_house(base: Vector3, house: Dictionary) -> void:
	if current.is_empty():
		current = _fresh(true, false)
	if not current.has("sealed"):
		current["sealed"] = {}
	var at := Vector2(base.x, base.z)
	var cell := _cell_of(at)
	for table_key: String in ["houses", "sealed"]:
		var cells: Dictionary = current[table_key]
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := cell + Vector2i(dx, dz)
				if not cells.has(key):
					continue
				var kept: Array = []
				for pair: Array in cells[key]:
					if (pair[0] as Vector2).distance_to(at) > KEY_CATCH:
						kept.append(pair)
				cells[key] = kept
	_note(at, house.get("basement"))
	_note_sealed(at, _turned_sides(house.get("sealed"), house.get("yaw", 0.0)))


## Schlüssel eines Hauses in city.underground.houses: Grundrissmitte auf 0,1 m, "x,z" (Editor, Etappe 4). Kein "-0.0".
static func house_key(base: Vector3) -> String:
	return "%.1f,%.1f" % [snappedf(base.x, 0.1) + 0.0, snappedf(base.z, 0.1) + 0.0]


## Wie viele Keller (0 .. Levels.MAX_BASEMENTS) bekommt dieses Haus? Ablauf im Kopf (Regeln 1–4). base = Mitte der
## Unterkante (wie building_builder.build), size = Breite/Höhe/Tiefe. Zieht nichts aus _ctx.rng.
static func basement_levels(type_key: String, base: Vector3, size: Vector3, _district: String) -> int:
	if type_key == LAB_TYPE:
		return 0
	var freeform := bool(current.get("freeform", false))
	if not freeform and not Districts.landmark_at(roundi(base.x / Config.BLOCK_SPACING),
			roundi(base.z / Config.BLOCK_SPACING)).is_empty():
		return 0
	var want := _override(Vector2(base.x, base.z))
	if want < 0:
		if not bool(current.get("auto", not freeform)):
			return 0
		want = _auto(type_key, base, size, freeform)
	if want <= 0:
		return 0
	return _hill_limit(base, size, want, freeform)


## VERSIEGELTE FRONTEN eines Hauses (Kopf, VERSIEGELTE EINGÄNGE) – building_builder fragt es GENAU EINMAL je Haus, vor den
## Türen (die Automatik merkt sich ihre Superzelle). Ergebnis: Normalen im Rahmen des Körpers (wie die Fronten von
## building_builder.build), [Vector3.ZERO] = ALLE Fronten, [] = keine. Datei vor Automatik. Zieht nichts aus _ctx.rng.
##   type_key / basements / walkable / public: nur für die Automatik (Tresor: Kopf, VERSIEGELTE EINGÄNGE – nie öffentlich).
static func sealed_for(base: Vector3, size: Vector3, type_key := "", basements := 0, walkable := true,
		public := false) -> Array:
	var at := Vector2(base.x, base.z)
	var hit: Variant = _sealed_override(at)
	if hit != null:
		return _sealed_normals(hit)
	if bool(current.get("freeform", false)) or not bool(current.get("auto", true)):
		return []
	if not walkable or public or basements < 1 or size.y < Config.FLOOR_HEIGHT:
		return []
	if not (type_key in SEALED_TYPES):
		if not (type_key in SEALED_PLAIN_TYPES) or size.x * size.z < PLAIN_MIN_AREA 				or not (Districts.at_position(base) in SEALED_DISTRICTS):
			return []
	if OS.get_environment(ENV_NO_SEAL) == "1":
		return []
	var key := Vector2i(roundi(base.x * 10.0), roundi(base.z * 10.0))
	var dice := _seed_key(base, false)   # hier nur Rasterstadt (freie Karten kehren oben um)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(dice.x, SALT_SEALED, dice.y)) ^ Config.CITY_SEED
	if rng.randf() >= SEALED_CHANCE:
		return []
	var half := floori(SEALED_SUPER / 2.0)
	var zone := Vector2i(floori(float(roundi(base.x / Config.BLOCK_SPACING) + half) / float(SEALED_SUPER)),
		floori(float(roundi(base.z / Config.BLOCK_SPACING) + half) / float(SEALED_SUPER)))
	if _sealed_supers.has(zone):
		return []
	_sealed_supers[zone] = true
	auto_sealed[key] = true
	return [Vector3.ZERO]


## Ist das Haus mit dieser Grundrissmitte ein automatisch versiegelter Tresor des laufenden Stadtbaus? (Editor-Hinweis)
static func is_auto_sealed(base: Vector3) -> bool:
	return auto_sealed.has(Vector2i(roundi(base.x * 10.0), roundi(base.z * 10.0)))


## Wert eines Feldes "sealed" (Datei oder Speicher) säubern: "all" (auch true) -> "all", Zahlen -> sortierte, eindeutige
## Seiten 0..3, alles andere -> [] (offen). Nie null – auch der Editor und mission_data rechnen damit.
static func sealed_value(raw: Variant) -> Variant:
	if raw is bool:
		return SEALED_ALL if raw else []
	if (raw is String or raw is StringName) and str(raw).strip_edges().to_lower() == SEALED_ALL:
		return SEALED_ALL
	var sides: Array = []   # bewusst untypisiert: wandert als Wert in Datei, Modell und Editor
	if raw is Array or raw is PackedInt32Array or raw is PackedFloat64Array:
		for v: Variant in raw:
			if v is int or v is float:
				var side := posmod(int(v), 4)
				if not sides.has(side):
					sides.append(side)
	sides.sort()
	if sides.size() == 4:
		return SEALED_ALL
	return sides


## Seiten der freien Karte (lokal wie door.side) mit der Drehung des Hauses in den Rahmen des Körpers bringen
## (HouseBuilder.world_side: Seite s wird s + Viertelumdrehungen). "all" bleibt, kaputt/fehlt -> null (keine Vorgabe).
static func _turned_sides(raw: Variant, yaw: Variant) -> Variant:
	if raw == null:
		return null
	var value: Variant = sealed_value(raw)
	if not (value is Array):
		return value
	var turns := posmod(roundi(float(yaw) / 90.0), 4) if (yaw is int or yaw is float) else 0
	var out: Array = []
	for side: Variant in value:
		out.append(posmod(int(side) + turns, 4))
	out.sort()
	return out


## Vorgabe eintragen (Rahmen des Körpers): null = keine (Automatik gilt), sonst "all" | [Seiten] – auch [] (offen).
static func _note_sealed(at: Vector2, value: Variant) -> void:
	if value == null:
		return
	if not current.has("sealed"):
		current["sealed"] = {}
	var cells: Dictionary = current["sealed"]
	var cell := _cell_of(at)
	if not cells.has(cell):
		cells[cell] = []
	(cells[cell] as Array).append([at, value])


## Vorgabe für die Grundrissmitte at: die nächste im Fangradius, sonst null (= Automatik)
static func _sealed_override(at: Vector2) -> Variant:
	var cells: Variant = current.get("sealed")
	if not (cells is Dictionary) or (cells as Dictionary).is_empty():
		return null
	var cell := _cell_of(at)
	var best: Variant = null
	var best_d := KEY_CATCH
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: Variant = (cells as Dictionary).get(cell + Vector2i(dx, dz))
			if not (list is Array):
				continue
			for pair: Array in list:
				var d := (pair[0] as Vector2).distance_to(at)
				if d <= best_d:
					best_d = d
					best = pair[1]
	return best


## Steht die Normale n in einer Liste versiegelter Fronten? Vector3.ZERO in der Liste heißt „alle“.
static func _normal_in(n: Vector3, sealed: Array) -> bool:
	for m: Variant in sealed:
		if m is Vector3 and ((m as Vector3) == Vector3.ZERO or (m as Vector3).is_equal_approx(n)):
			return true
	return false


## "all" -> [Vector3.ZERO], [Seiten] -> Normalen (SIDE_NORMALS)
static func _sealed_normals(value: Variant) -> Array:
	if value is String or value is StringName:
		return [Vector3.ZERO] if str(value) == SEALED_ALL else []
	var out: Array = []
	if value is Array:
		for side: Variant in value:
			if side is int or side is float:
				var n: Vector3 = SIDE_NORMALS[posmod(int(side), 4)]
				if not out.has(n):
					out.append(n)
	return out


## Tunnel, Brücken und Kellereingänge der Rasterstadt planen: {"tunnels": [], "bridges": [], "entrances": []} (Specs wie
## passages.gd, Regeln im Kopf). Gezeichnetes aus city.underground (edits.underground, sonst der Stand aus set_from_city),
## danach die Automatik, wenn auto an ist: lange Tunnel und Brücken, Platzkiosks samt Tunnel, die kurzen Klassen von
## Etappe 2, zuletzt Kellerkiosks. context (city_builder, darf fehlen): "navigation" (CityNavigation – feste Körper des
## Gehwegs, Blocktypen) und "keep_clear" (Orte der Missionsdinge, Vector2/Vector3 – Kiosks halten KIOSK_KEEP_CLEAR).
static func plan_grid(interiors, edits: Dictionary, context := {}) -> Dictionary:
	var out := {"tunnels": [], "bridges": [], "entrances": []}
	if interiors == null:
		return out
	var ug: Dictionary = current
	if edits.get("underground") is Dictionary:
		ug = edits["underground"]
	var started := Time.get_ticks_usec()
	last_stats = {}
	bridge_hist = {}
	_hist_class = ""
	_forget_shapes()
	var sites := _sites(interiors)
	var grid := _site_grid(sites)
	var taken: Array = []   # Angenommenes: {"box" | "boxes", "openings": [...]} (Konflikte), auch Kiosk-Öffnungen
	var uses := {}          # "art:Haus" -> Zahl (PER_HOUSE)
	var env := _env(interiors, sites, context)
	# GEZEICHNET: Kellereingänge vor den Tunneln – ein Tunnel mit dem Ende {"entrance": id} braucht seinen Kiosk
	var drawn := _explicit_entrances(ug.get("entrances", []), interiors, grid, null)
	_explicit_passages(ug.get("tunnels", []), ug.get("bridges", []), interiors, grid, null, drawn, taken, uses, out)
	_emit_drawn(drawn, env, taken, uses, out)
	if not _flag(ug.get("auto"), true):
		_forget_shapes()
		_close_stats(started, sites.size(), out)
		return out
	var removed := {}
	var raw_removed: Variant = ug.get("removed", [])
	for id: Variant in (raw_removed if raw_removed is Array else []):
		removed[str(id)] = true
	# LANG zuerst (Kopf): Nutzerwunsch „deutlich vorhanden“ – die kurzen weichen ihnen, nicht umgekehrt
	# Platzkiosks zuerst: wenige Platzseiten, und ihr Tunnel braucht genau diese Straße – die langen Tunnel füllen ihre Kappe
	# trotzdem (gemessen 7x7: 22 Kandidaten für 8 Plätze)
	var lines := _street_lines(sites)
	var kiosks_on := OS.get_environment(ENV_NO_KIOSKS) != "1"
	if kiosks_on:
		_plaza_kiosks(lines, interiors, grid, env, removed, taken, uses, out)
	var long_t := _long_tunnels(lines, interiors, grid, removed)
	(out["tunnels"] as Array).append_array(_greedy(long_t, "tunnels", taken, uses, _cap(LONG_PER_BLOCKS, 2)))
	var clock := Time.get_ticks_usec()
	var long_b := _long_bridges(sites, grid, interiors, env, removed)
	(out["bridges"] as Array).append_array(_greedy(long_b, "bridges", taken, uses, _cap(LONG_PER_BLOCKS, 2)))
	last_stats["ms_long_bridges"] = float(Time.get_ticks_usec() - clock) / 1000.0
	clock = Time.get_ticks_usec()
	var tunnels: Array = []
	var bridges: Array = []
	var pairs := _pairs(sites, grid)
	for pair: Dictionary in pairs:
		var t := _tunnel_candidate(pair, interiors, grid)
		if not t.is_empty() and not removed.has(t["id"]):
			tunnels.append(t)
		var b := _bridge_candidate(pair, interiors, grid)
		if not b.is_empty() and not removed.has(b["id"]):
			bridges.append(b)
		# die zweite übereinander (STACK) unabhängig von der ersten streichbar
		var stack: Variant = b.get("stack")
		if stack is Dictionary and not removed.has((stack as Dictionary)["id"]):
			bridges.append(stack)
	(out["tunnels"] as Array).append_array(_greedy(tunnels, "tunnels", taken, uses))
	(out["bridges"] as Array).append_array(_greedy(bridges, "bridges", taken, uses))
	last_stats["ms_pairs"] = float(Time.get_ticks_usec() - clock) / 1000.0
	if kiosks_on:
		_cellar_kiosks(sites, interiors, grid, env, removed, taken, uses, out)
	# TRESORE zuletzt (Kopf, VERSIEGELTE EINGÄNGE): Wer bis hier keinen Weg hinein hat, bekommt einen – nichts davor verschiebt sich
	_connect_vaults(sites, pairs, lines, interiors, grid, env, removed, taken, uses, out, kiosks_on)
	last_stats["pairs"] = pairs.size()
	last_stats["t:candidates"] = tunnels.size()
	last_stats["b:candidates"] = bridges.size()
	last_stats["lt:candidates"] = long_t.size()
	last_stats["lb:candidates"] = long_b.size()
	_hist_class = ""
	_forget_shapes()
	_close_stats(started, sites.size(), out)
	if context.has("navigation"):
		_print_bridge_plan(sites)
	return out


## FREIE KARTE: nur Gezeichnetes (final.md E8) – layout.tunnels / bridges / entrances des Modells (CityModel.extra), Häuser
## über ihre Kennung (Meta layout_id am Körper, house_builder), zur Not über die Mitte aus dem Modell. Gleiche Prüfungen wie
## das Gezeichnete der Rasterstadt. Ergebnis wie plan_grid.
static func plan_layout(interiors, model) -> Dictionary:
	if interiors == null or model == null:
		return {"tunnels": [], "bridges": [], "entrances": []}
	return _layout_state(interiors, model)["out"]


## Stand der freien Karte: Häuser (sites, grid, ids Kennung -> Site) und das Gezeichnete, schon angenommen (taken, uses, out –
## out wie plan_layout). Gemeinsame Grundlage von plan_layout und autofill.
static func _layout_state(interiors, model) -> Dictionary:
	var out := {"tunnels": [], "bridges": [], "entrances": []}
	_forget_shapes()
	var sites := _sites(interiors)
	var grid := _site_grid(sites)
	var ids := {}   # Haus-Kennung -> Site
	for s: Site in sites:
		if s.body.has_meta("layout_id"):
			ids[str(s.body.get_meta("layout_id"))] = s
	var houses: Variant = model.get("houses")
	if houses is Dictionary:
		for id: Variant in houses:
			if ids.has(str(id)) or not ((houses as Dictionary)[id] is Dictionary):
				continue
			var at: Variant = _xz(((houses as Dictionary)[id] as Dictionary).get("p"))
			if at is Vector2:
				var near := _site_near(grid, at, KEY_CATCH * 1.5)
				if near != null:
					ids[str(id)] = near
	var extra: Variant = model.get("extra")
	var section: Dictionary = extra if extra is Dictionary else {}
	var taken: Array = []
	var uses := {}
	var env := {"kiosks": []}
	var drawn := _explicit_entrances(section.get("entrances", []), interiors, grid, ids)
	_explicit_passages(section.get("tunnels", []), section.get("bridges", []), interiors, grid, ids, drawn, taken, uses, out)
	_emit_drawn(drawn, env, taken, uses, out)
	return {"sites": sites, "grid": grid, "ids": ids, "taken": taken, "uses": uses, "out": out}


## AUTO-FILL im Editor (freie Karte, final.md E10): Vorschläge als DATEN, hier wird nichts eingetragen – der Editor übernimmt
## sie in EINEM Rückgängig-Schritt (CityEdits.ug_apply_autofill). Grundlage: die GEBAUTEN Häuser (interiors, Meta layout_id)
## und das Modell (Felder basement, gezeichnete Durchgänge – die bleiben und schließen Konflikte aus). Ohne interiors oder
## ohne gebaute Häuser: {}.
##   houses   {Haus-Kennung: Kellerzahl 1..2} – nur Häuser OHNE Vorgabe, nach der AUTO-Regel der Rasterstadt (_auto: Bautyp,
##            Salz 9907, Grundfläche, Hang); Cyber Labs nie.
##   tunnels  [{id: "", a: {house, level}, b: {house, level}, pts: [[x, z], [x, z]], width, style}] – B1 <-> B1 zugewandter
##            Fassaden: bis 6 m CONNECTOR, 11,5–16 m CROSSING (Klasse nur nach Abstand – Straßen der freien Karte kennt die
##            Rasterformel nicht), Würfel wie in der Rasterstadt (Salz 9923), nie durch einen fremden Keller, TUNNEL_COVER.
##   bridges  [{id: "", a, b, pts, width, style, sign}] – ALLEY/COURT 2,4–12 m (Salz 9929), nie über einer gezeichneten
##            Straße samt Gehweg (die Freihöhe über Fahrbahnen prüft der Vorschlag nicht), beide Enden Haltestelle.
##   Ebenen INTERN (28 = B1), wie der Editor sie im Speicher hält; id leer – vergibt der Übernehmende.
static func autofill(model, interiors = null) -> Dictionary:
	if model == null or interiors == null:
		return {}
	var state := _layout_state(interiors, model)
	var sites: Array = state["sites"]
	if sites.is_empty():
		return {}
	var grid: Dictionary = state["grid"]
	var ids: Dictionary = state["ids"]
	var taken: Array = state["taken"]
	var uses: Dictionary = state["uses"]
	var id_of := {}   # Site -> Haus-Kennung
	for id: Variant in ids:
		id_of[ids[id]] = str(id)
	var raw_houses: Variant = model.get("houses")
	var houses: Dictionary = raw_houses if raw_houses is Dictionary else {}
	var suggest := {}
	for s: Site in sites:
		var id := str(id_of.get(s, ""))
		if id == "" or not (houses.get(id) is Dictionary):
			continue
		var house: Dictionary = houses[id]
		var fixed: Variant = house.get("basement")
		if fixed is int or fixed is float:
			continue
		var type_key := str(house.get("type", ""))
		if type_key == LAB_TYPE:
			continue
		var c := s.rect.get_center()
		var base := Vector3(c.x, s.base, c.y)
		var size := Vector3(s.rect.size.x, s.top - s.base, s.rect.size.y)
		var n := _auto(type_key, base, size, true)
		if n > 0:
			n = _hill_limit(base, size, n, true)
		if n > 0:
			suggest[id] = n
			s.basements = maxi(s.basements, n)   # nur für die Tunnelprüfung unten – die Sites sind Wegwerfobjekte
	var tunnels: Array = []
	var bridges: Array = []
	for pair: Dictionary in _pairs(sites, grid):
		if not id_of.has(pair["a"]) or not id_of.has(pair["b"]):
			continue
		var t := _tunnel_candidate(pair, interiors, grid, false, true)
		if not t.is_empty():
			tunnels.append(t)
		var b := _bridge_candidate(pair, interiors, grid, true)
		if not b.is_empty() and not _over_road(model, b):
			bridges.append(b)
			if b.get("stack") is Dictionary:
				bridges.append(b["stack"])
	var by_entry := {}
	for s: Site in sites:
		by_entry[s.entry] = id_of.get(s, "")
	var result := {"houses": suggest, "tunnels": [], "bridges": []}
	for kind: String in ["tunnels", "bridges"]:
		for spec: Dictionary in _greedy(tunnels if kind == "tunnels" else bridges, kind, taken, uses):
			var a_id := str(by_entry.get((spec["a"] as Dictionary).get("entry"), ""))
			var b_id := str(by_entry.get((spec["b"] as Dictionary).get("entry"), ""))
			if a_id == "" or b_id == "":
				continue
			var pts: Array = []
			for p: Vector3 in (spec["pts"] as PackedVector3Array):
				pts.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
			var data := {"id": "", "a": {"house": a_id, "level": int((spec["a"] as Dictionary)["level"])},
				"b": {"house": b_id, "level": int((spec["b"] as Dictionary)["level"])}, "pts": pts,
				"width": float(spec["width"]), "style": str(spec["style"])}
			if kind == "bridges":
				data["sign"] = str(spec.get("sign", ""))
			(result[kind] as Array).append(data)
	return result


## Liegt die Brücke eines Vorschlags (Mitte ihres Kastens) über einer gezeichneten Straße samt Gehweg?
static func _over_road(model, c: Dictionary) -> bool:
	if not model.has_method("nearest_road"):
		return false
	var box: AABB = c.get("box", AABB())
	var mid := Vector2(box.get_center().x, box.get_center().z)
	var hit: Dictionary = model.nearest_road(mid, 30.0)
	if hit.is_empty():
		return false
	var roads: Variant = model.get("roads")
	var road: Variant = (roads as Dictionary).get(str(hit.get("road", ""))) if roads is Dictionary else null
	var reach := 6.0
	if road is Dictionary:
		var walk: Variant = (road as Dictionary).get("walk", Vector2(3.0, 3.0))
		var side := maxf((walk as Vector2).x, (walk as Vector2).y) if walk is Vector2 else 3.0
		reach = float((road as Dictionary).get("w", 6.0)) / 2.0 + side
	return float(hit.get("distance", INF)) <= reach + Config.PASSAGE_BRIDGE_WIDTH / 2.0


# ==============================================================================
#  VORGABEN DER DATEI
# ==============================================================================

static func _fresh(freeform: bool, auto: bool) -> Dictionary:
	return {"freeform": freeform, "auto": auto, "houses": {}, "tunnels": [], "bridges": [], "entrances": [], "removed": [],
		"sealed": {}}


## Vorgabe eintragen: nur Zahlen zählen (0..2, geklemmt); alles andere (fehlt, null, Text) heißt AUTO und trägt nichts ein.
static func _note(at: Vector2, value: Variant) -> void:
	if not (value is int or value is float):
		return
	var cells: Dictionary = current["houses"]
	var cell := _cell_of(at)
	if not cells.has(cell):
		cells[cell] = []
	(cells[cell] as Array).append([at, clampi(int(value), 0, Levels.MAX_BASEMENTS)])


## Vorgabe für die Grundrissmitte at: die nächste im Fangradius, sonst -1 (= AUTO)
static func _override(at: Vector2) -> int:
	var cells: Variant = current.get("houses")
	if not (cells is Dictionary) or (cells as Dictionary).is_empty():
		return -1
	var cell := _cell_of(at)
	var best := -1
	var best_d := KEY_CATCH
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var list: Variant = (cells as Dictionary).get(cell + Vector2i(dx, dz))
			if not (list is Array):
				continue
			for pair: Array in list:
				var d := (pair[0] as Vector2).distance_to(at)
				if d <= best_d:
					best_d = d
					best = int(pair[1])
	return best


static func _cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / KEY_CELL), floori(at.y / KEY_CELL))


## "x,z" -> Vector2, kaputt -> null
static func _parse_key(key: String) -> Variant:
	var parts := key.split(",")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_float() or not parts[1].strip_edges().is_valid_float():
		return null
	return Vector2(parts[0].strip_edges().to_float(), parts[1].strip_edges().to_float())


## Ort eines Hauses der freien Karte: Vector2 (Modell) oder [x, z] (JSON) -> Vector2, sonst null
static func _xz(value: Variant) -> Variant:
	if value is Vector2:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return null


static func _flag(value: Variant, fallback: bool) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return float(value) != 0.0
	return fallback


# ==============================================================================
#  AUTOMATIK
# ==============================================================================

## Eigener Würfel je Haus (Kopf, Regel 3): genau zwei Züge, Ergebnis 0, 1 oder 2
static func _auto(type_key: String, base: Vector3, size: Vector3, freeform: bool) -> int:
	var rule: Array = AUTO_RULES.get(type_key, AUTO_RULES[""])
	if not AUTO_RULES.has(type_key) or type_key == "":
		if size.x * size.z < PLAIN_MIN_AREA:
			return 0
	var dice := _seed_key(base, freeform)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(dice.x, SALT_BASEMENT, dice.y)) ^ Config.CITY_SEED
	var first := rng.randf() < float(rule[0])
	var second := rng.randf() < float(rule[1])
	if not first:
		return 0
	return 2 if second else 1


## Würfelort eines Hauses in Dezimetern (siehe SEED_GRID): Rasterstadt = dieselbe Lage relativ zur Blockmitte, aber um den
## Blockmittelpunkt im 66-m-Raster (bei 66 m Raster die Weltlage selbst); freie Karte = Weltlage.
static func _seed_key(base: Vector3, freeform: bool) -> Vector2i:
	var x := base.x
	var z := base.z
	if not freeform:
		var shift := SEED_GRID - Config.BLOCK_SPACING
		x += roundf(x / Config.BLOCK_SPACING) * shift
		z += roundf(z / Config.BLOCK_SPACING) * shift
	return Vector2i(roundi(x * 10.0), roundi(z * 10.0))


# ==============================================================================
#  HANG
# ==============================================================================

## Kellerzahl nach Gelände begrenzen (Kopf, Regel 4). Ohne Gelände unverändert.
static func _hill_limit(base: Vector3, size: Vector3, want: int, freeform: bool) -> int:
	if not Terrain.active or Terrain.heights.is_empty():
		return want
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	if _ring_low(base, hx + RING, hz + RING) < base.y - EXPOSE_MAX:
		return 0
	if freeform:
		return want   # freie Karten tauchen nicht ab: TerrainConform ebnet den Boden unter der Hausfläche ein
	var road_top := _road_top(base, hx, hz)
	var d := want
	while d > 0 and _bottom(base.y, d) < road_top + DIVE_CLEAR:
		d -= 1
	return d


## Unterkante des Kellers d unter einer Hausunterkante y (Fußboden wie building_interiors.floor_world_y, dazu die Platte)
static func _bottom(y: float, d: int) -> float:
	return y - (Config.FLOOR_HEIGHT * float(d) + Levels.BASEMENT_EXTRA) - SLAB_ALLOWANCE


## Tiefster Boden auf dem Rechteckrand (halbe Kanten ax/az um base). Rasterstadt während des Baus: Die Hausflächen des
## eigenen Blocks stehen noch nicht in Terrain.block_pads – ground_at liefert dort das Gelände + Gehweg, also genau den
## Boden jenseits der 3-m-Rampe (PAD_APRON).
static func _ring_low(base: Vector3, ax: float, az: float) -> float:
	var low := INF
	var nx := maxi(1, ceili(2.0 * ax / RING_STEP))
	var nz := maxi(1, ceili(2.0 * az / RING_STEP))
	for i in nx + 1:
		var x := base.x - ax + 2.0 * ax * float(i) / float(nx)
		low = minf(low, minf(Terrain.ground_at(x, base.z - az), Terrain.ground_at(x, base.z + az)))
	for i in range(1, nz):
		var z := base.z - az + 2.0 * az * float(i) / float(nz)
		low = minf(low, minf(Terrain.ground_at(base.x - ax, z), Terrain.ground_at(base.x + ax, z)))
	return low


## Höchster Punkt des Fahrbahnnetzes unter dem Grundriss. Das Netz ist stückweise eben (Dreiecke), sein Maximum über
## einem Rechteck liegt also an einer Ecke, an einem Schnitt des Randes mit einer Dreieckskante (Rasterlinie oder
## Diagonale) oder an einem Stützpunkt im Inneren – genau diese Stellen werden ausgewertet, kein Abtasten.
static func _road_top(base: Vector3, hx: float, hz: float) -> float:
	return TerrainBuilder.mesh_top(base.x - hx, base.x + hx, base.z - hz, base.z + hz)


## Höhe des Fahrbahnnetzes an (x, z) – dieselben Dreiecke wie TerrainBuilder._grid_body (Rasterpunkte UND
## Bordstein-Stützlinien, Stützpunkte im Block um BLOCK_DIVE abgesenkt)
static func _mesh_y(x: float, z: float) -> float:
	return TerrainBuilder.mesh_y(x, z)


# ==============================================================================
#  TUNNEL UND BRÜCKEN (Etappe 2, Regeln im Kopf)
# ==============================================================================

## Ein Haus, wie der Planer es sieht: achsparalleler Grundriss (Welt), Höhen, Schlüssel, Keller, Aufzugsschacht.
class Site:
	var entry                      # BuildingInteriors.Entry
	var body: Node3D
	var rect := Rect2()            # Grundriss, Welt x/z
	var base := 0.0                # Unterkante (Welt)
	var top := 0.0                 # Traufe des Körpers (Welt, ohne Aufbau)
	var key := Vector2i.ZERO       # Grundrissmitte in Dezimetern – Paar-Seeds und Kennungen
	var basements := 0
	var lift := Rect2()            # Aufzugsschacht, Welt x/z; Fläche 0 = kein Aufzug
	var stops: Variant = null      # Haltestellen (interiors.lift_stops), erst bei Bedarf gelesen (_is_stop)


## Alle achsparallelen Häuser – Wahrzeichen (Dach-Spec) und schräg gestellte Körper bleiben draußen, wie in street_wires.
static func _sites(interiors) -> Array:
	var out: Array = []
	for entry: Variant in interiors.entries:
		var body: Variant = entry.body
		if not is_instance_valid(body) or not (body is Node3D) or not (entry.roof_spec as Dictionary).is_empty():
			continue
		var b: Node3D = body
		if not b.is_inside_tree():
			continue
		var size: Vector3 = entry.size
		var yaw := fposmod(b.global_rotation.y, PI)
		if absf(yaw - PI * 0.5) < 0.05:
			size = Vector3(size.z, size.y, size.x)
		elif minf(yaw, PI - yaw) >= 0.05:
			continue
		var c := b.global_position
		var s := Site.new()
		s.entry = entry
		s.body = b
		s.rect = Rect2(c.x - size.x * 0.5, c.z - size.z * 0.5, size.x, size.z)
		s.base = c.y - size.y * 0.5
		s.top = c.y + size.y * 0.5
		s.key = Vector2i(roundi(c.x * 10.0), roundi(c.z * 10.0))
		s.basements = int(interiors.basements_of(entry))
		s.lift = _lift_rect(entry, b)
		out.append(s)
	return out


## Aufzugsschacht als Weltrechteck (entry.lift ist lokal zum Körper); ohne Aufzug Rect2() (keine Fläche)
static func _lift_rect(entry: Variant, body: Node3D) -> Rect2:
	var lift: Dictionary = entry.lift
	if lift.is_empty():
		return Rect2()
	var c: Vector2 = lift["center"]
	var h: Vector2 = lift["half"]
	var xf := body.global_transform
	var first := xf * Vector3(c.x - h.x, 0.0, c.y - h.y)
	var r := Rect2(Vector2(first.x, first.z), Vector2.ZERO)
	for corner: Vector2 in [Vector2(h.x, -h.y), Vector2(-h.x, h.y), Vector2(h.x, h.y)]:
		var p := xf * Vector3(c.x + corner.x, 0.0, c.y + corner.y)
		r = r.expand(Vector2(p.x, p.z))
	return r


static func _site_grid(sites: Array) -> Dictionary:
	var grid := {}
	for s: Site in sites:
		for cx in range(floori(s.rect.position.x / PAIR_CELL), floori(s.rect.end.x / PAIR_CELL) + 1):
			for cz in range(floori(s.rect.position.y / PAIR_CELL), floori(s.rect.end.y / PAIR_CELL) + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(s)
	return grid


## Häuser, deren Rasterzellen das Rechteck berühren (entdoppelt)
static func _near(grid: Dictionary, r: Rect2) -> Array:
	var out: Array = []
	var seen := {}
	for cx in range(floori(r.position.x / PAIR_CELL), floori(r.end.x / PAIR_CELL) + 1):
		for cz in range(floori(r.position.y / PAIR_CELL), floori(r.end.y / PAIR_CELL) + 1):
			for s: Site in grid.get(Vector2i(cx, cz), []):
				if not seen.has(s):
					seen[s] = true
					out.append(s)
	return out


## Haus mit der Grundrissmitte at (Fangradius reach), sonst null
static func _site_near(grid: Dictionary, at: Vector2, reach: float) -> Site:
	var best: Site = null
	var best_d := reach
	for s: Site in _near(grid, Rect2(at, Vector2.ZERO).grow(reach)):
		var d := s.rect.get_center().distance_to(at)
		if d <= best_d:
			best_d = d
			best = s
	return best


## Haus eines gezeichneten Endes: freie Karte über die Kennung (ids), Rasterstadt über "x,z" bzw. [x, z] der Grundrissmitte
static func _resolve(ref: Variant, grid: Dictionary, ids: Variant) -> Site:
	if ids is Dictionary:
		var hit: Variant = (ids as Dictionary).get(str(ref))
		return hit as Site
	var at: Variant = _parse_key(ref) if ref is String else _xz(ref)
	if not (at is Vector2):
		return null
	return _site_near(grid, at, KEY_CATCH)


## Einander zugewandte Fassaden (Kopf): je Haus die Fronten +x und +z (so kommt jedes Paar genau einmal vor), gegenüber
## jedes Haus im Abstand gaps (Vorgabe PAIR_GAP; lange Brücken LONG_BRIDGE_GAP, dort die untere Grenze ausschließlich) mit
## mindestens PAIR_OVERLAP_MIN gemeinsamer Frontlänge.
## Paar = {"a", "b" (Site), "ax" (0 = Fassaden quer zu x, 1 = quer zu z), "face_a", "face_b", "lo", "hi" (gemeinsame Spanne)}
static func _pairs(sites: Array, grid: Dictionary, gaps := PAIR_GAP) -> Array:
	var out: Array = []
	var long := gaps.x > PAIR_GAP.y - 0.001
	for s: Site in sites:
		for ax in 2:
			var face := s.rect.end.x if ax == 0 else s.rect.end.y
			var lo_s := s.rect.position.y if ax == 0 else s.rect.position.x
			var hi_s := s.rect.end.y if ax == 0 else s.rect.end.x
			for g: Site in _near(grid, _span_rect(ax, face, face + gaps.y, lo_s, hi_s)):
				if g == s:
					continue
				var gap := (g.rect.position.x if ax == 0 else g.rect.position.y) - face
				if gap < gaps.x or gap > gaps.y or (long and gap <= gaps.x):
					continue
				var lo := maxf(lo_s, g.rect.position.y if ax == 0 else g.rect.position.x)
				var hi := minf(hi_s, g.rect.end.y if ax == 0 else g.rect.end.x)
				if hi - lo < PAIR_OVERLAP_MIN:
					continue
				out.append({"a": s, "b": g, "ax": ax, "face_a": face, "face_b": face + gap, "lo": lo, "hi": hi})
	return out


## Wie ein Paar der Suche, aber in beliebiger Richtung (Gezeichnetes): leer, wenn sich die Häuser nicht gegenüberstehen
static func _facing(a: Site, b: Site) -> Dictionary:
	for ax in 2:
		var a0 := a.rect.position.x if ax == 0 else a.rect.position.y
		var a1 := a.rect.end.x if ax == 0 else a.rect.end.y
		var b0 := b.rect.position.x if ax == 0 else b.rect.position.y
		var b1 := b.rect.end.x if ax == 0 else b.rect.end.y
		var lo := maxf(a.rect.position.y if ax == 0 else a.rect.position.x, b.rect.position.y if ax == 0 else b.rect.position.x)
		var hi := minf(a.rect.end.y if ax == 0 else a.rect.end.x, b.rect.end.y if ax == 0 else b.rect.end.x)
		if hi <= lo:
			continue
		if b0 >= a1:
			return {"a": a, "b": b, "ax": ax, "face_a": a1, "face_b": b0, "lo": lo, "hi": hi}
		if a0 >= b1:
			return {"a": a, "b": b, "ax": ax, "face_a": a0, "face_b": b1, "lo": lo, "hi": hi}
	return {}


## Rechteck (x/z) aus der Lage quer zu den Fassaden (f0..f1 auf Achse ax) und entlang (a0..a1)
static func _span_rect(ax: int, f0: float, f1: float, a0: float, a1: float) -> Rect2:
	var fl := minf(f0, f1)
	var fh := maxf(f0, f1)
	if ax == 0:
		return Rect2(fl, a0, fh - fl, a1 - a0)
	return Rect2(a0, fl, a1 - a0, fh - fl)


static func _span_box(ax: int, f0: float, f1: float, a0: float, a1: float, y0: float, y1: float) -> AABB:
	var r := _span_rect(ax, f0, f1, a0, a1)
	return AABB(Vector3(r.position.x, y0, r.position.y), Vector3(r.size.x, y1 - y0, r.size.y))


## Punkt (x/z): f quer zu den Fassaden, along entlang
static func _at2(ax: int, f: float, along: float) -> Vector2:
	return Vector2(f, along) if ax == 0 else Vector2(along, f)


## Hält die Öffnung bei along an BEIDEN Enden clear (Vorgabe LIFT_CLEAR) Abstand zum Aufzugsschacht? (Öffnung OPENING_DEPTH
## tief ins Haus)
static func _lift_free(pair: Dictionary, along: float, width: float, clear := LIFT_CLEAR) -> bool:
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var dir := signf(fb - fa)
	for end in 2:
		var s: Site = pair["a"] if end == 0 else pair["b"]
		if not s.lift.has_area():
			continue
		var face := fa if end == 0 else fb
		var inward := -dir if end == 0 else dir
		var r := _span_rect(ax, face, face + inward * OPENING_DEPTH, along - width / 2.0, along + width / 2.0)
		if s.lift.grow(clear).intersects(r):
			return false
	return true


## Lage der Öffnung entlang der Fassaden: der Wurf (roll über die erlaubte Spanne), sonst Mitte, Anfang, Ende – die erste mit
## freiem Aufzug. NAN = nichts passt.
static func _place(pair: Dictionary, width: float, roll: float) -> float:
	var lo: float = float(pair["lo"]) + width / 2.0 + CORNER_CLEAR
	var hi: float = float(pair["hi"]) - width / 2.0 - CORNER_CLEAR
	if hi < lo:
		return NAN
	for t: float in [lerpf(lo, hi, roll), (lo + hi) * 0.5, lo, hi]:
		if _lift_free(pair, t, width):
			return t
	return NAN


## Gezeichnetes: die Stelle der Datei (wanted), in die erlaubte Spanne gerückt; steht dort der Aufzug im Weg, die nächste
## freie Stelle in 0,25-m-Schritten. Findet sich keine, bleibt es bei der Datei – sie hat das letzte Wort.
static func _place_near(pair: Dictionary, width: float, wanted: float) -> float:
	var lo: float = float(pair["lo"]) + width / 2.0 + CORNER_CLEAR
	var hi: float = float(pair["hi"]) - width / 2.0 - CORNER_CLEAR
	if hi < lo:
		return (float(pair["lo"]) + float(pair["hi"])) * 0.5
	var t := clampf(wanted, lo, hi)
	for k in ceili((hi - lo) / 0.25) + 1:
		for sgn: float in [1.0, -1.0]:
			var u := t + sgn * 0.25 * float(k)
			if u >= lo - 0.001 and u <= hi + 0.001 and _lift_free(pair, u, width):
				return u
	return t


## Boden-Oberkante: Gelände bzw. Flächenraster der freien Karte, sonst flach (Gehwegplatte im Block, Fahrbahn 0) – wie
## CityBuilder.ground_at.
static func _ground(p: Vector2) -> float:
	if Terrain.active or Terrain.ground_override.is_valid():
		return Terrain.ground_at(p.x, p.y)
	return 0.0 if _over_street(p) else Config.SIDEWALK_HEIGHT


## Liegt der Punkt außerhalb jeder Gehwegplatte der Rasterstadt (Straße, Kreuzung – auch gestrichene)?
static func _over_street(p: Vector2) -> bool:
	var half := Config.SIDEWALK_SIZE / 2.0
	var s := Config.BLOCK_SPACING
	return absf(p.x - roundf(p.x / s) * s) > half or absf(p.y - roundf(p.y / s) * s) > half


## Abstand zur nächsten Kreuzungsmitte ((k + 0,5) · BLOCK_SPACING auf beiden Achsen)
static func _junction_distance(p: Vector2) -> float:
	var s := Config.BLOCK_SPACING
	var dx := fposmod(p.x - s * 0.5, s)
	var dz := fposmod(p.y - s * 0.5, s)
	return Vector2(minf(dx, s - dx), minf(dz, s - dz)).length()


## Straßenabschnitt unter dem Punkt ("x:i:j" = Straße entlang z, "z:i:j" = entlang x) – höchstens einer je Abschnitt
static func _street_key(p: Vector2) -> String:
	var s := Config.BLOCK_SPACING
	var dx := absf(p.x - roundf(p.x / s) * s)
	var dz := absf(p.y - roundf(p.y / s) * s)
	if dx >= dz:
		return "x:%d:%d" % [floori(p.x / s), roundi(p.y / s)]
	return "z:%d:%d" % [floori(p.y / s), roundi(p.x / s)]


## Paar-Hash (Kopf): unabhängig von der Reihenfolge der beiden Häuser und von allem, was sonst gebaut wurde
static func _pair_hash(a: Site, b: Site, salt: int) -> int:
	var k0 := a.key
	var k1 := b.key
	if k1.x < k0.x or (k1.x == k0.x and k1.y < k0.y):
		var swap := k0
		k0 = k1
		k1 = swap
	return hash(Vector3i(hash(k0), salt, hash(k1)))


## AUSSEHEN (Salz 9931): Stil nach Viertel, Leuchtschrift, Same für Rippen und Schilder der Optik. [style, sign, look_seed]
##   Brücke: "tube" (Glasröhre, Innenstadt), "deck" (offenes Deck mit Geländer), "catwalk" (Gitterlaufsteg, Slums/Industrie)
##   Tunnel: "service" (Versorgungsgang), "smuggler" (roh, Slums/Industrie/Vergnügen); "metro" kommt mit Etappe 3
static func _look(kind: String, seed_from: int, mid: Vector3) -> Array:
	var seed := hash(Vector3i(seed_from & 0x7FFFFFFF, SALT_LOOK, 0 if kind == "tunnels" else 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ Config.CITY_SEED
	var roll := rng.randf()
	var number := 1 + rng.randi() % 99
	var district := Districts.at_position(mid)
	if kind == "tunnels":
		var shady := district in ["slums", "industrie", "vergnuegen"]
		return ["smuggler" if roll < (0.6 if shady else 0.15) else "service", "", seed]
	var style := "deck"
	if district in ["finanz", "zentrum", "regierung"]:
		style = "tube" if roll < 0.7 else "deck"
	elif district in ["slums", "industrie"]:
		style = "catwalk" if roll < 0.7 else "deck"
	elif roll < 0.3:
		style = "tube"
	elif roll < 0.5:
		style = "catwalk"
	var sign_text := ""   # keine Benamungen („SKYLINK 07“) mehr – Nutzer 2026-10-20
	return [style, sign_text, seed]


## Gemeinsamer Teil eines Kandidaten (Tunnel oder Brücke zwischen den Fassaden eines Paars bei along, Fußboden y)
static func _candidate(id: String, order: int, klass: String, pair: Dictionary, along: float, width: float, la: int,
		lb: int, y: float, look: Array) -> Dictionary:
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var p0 := _at2(ax, fa, along)
	var p1 := _at2(ax, fb, along)
	var normal_a := (Vector3.RIGHT if ax == 0 else Vector3.BACK) * signf(fb - fa)
	return {"id": id, "hash": order, "class": klass, "auto": true, "a": pair["a"], "b": pair["b"], "la": la, "lb": lb,
		"pts": PackedVector3Array([Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y)]), "width": width,
		"style": look[0], "sign": look[1], "look_seed": look[2], "street_key": "", "box": AABB(),
		"openings": [{"site": pair["a"], "level": la, "normal": normal_a, "along": along, "width": width},
			{"site": pair["b"], "level": lb, "normal": -normal_a, "along": along, "width": width}]}


## TUNNEL zwischen den B1 eines Paars (Kopf) – leer, wenn das Paar keinen bekommt. Eigener Würfel, genau 2 Züge.
## force: Tresor ohne Weg hinein (_connect_vaults) – der Wurf fällt, zählt aber nicht.
## freeform: AUTO-FILL der freien Karte – Klasse nur nach dem Abstand (die Straßenformel der Rasterstadt gilt dort nicht).
static func _tunnel_candidate(pair: Dictionary, interiors, grid: Dictionary, force := false, freeform := false) -> Dictionary:
	var a: Site = pair["a"]
	var b: Site = pair["b"]
	if a.basements < 1 or b.basements < 1:
		return {}
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var gap := absf(fb - fa)
	var mid := _at2(ax, (fa + fb) * 0.5, (float(pair["lo"]) + float(pair["hi"])) * 0.5)
	var street := gap > CONNECTOR_GAP.y if freeform else _over_street(mid)
	var klass := ""
	var chance := 0.0
	if not street and gap >= CONNECTOR_GAP.x and gap <= CONNECTOR_GAP.y:
		klass = "connector"
		chance = CONNECTOR_CHANCE
	elif street and gap >= CROSSING_GAP.x and gap <= CROSSING_GAP.y:
		klass = "crossing"
		chance = CROSSING_CHANCE
	else:
		return {}
	var pair_hash := _pair_hash(a, b, SALT_TUNNEL)
	var rng := RandomNumberGenerator.new()
	rng.seed = pair_hash ^ Config.CITY_SEED
	var roll := rng.randf()
	var along_roll := rng.randf()
	if roll >= chance and not force:
		return _why("t:roll")
	var level := Levels.basement(1)
	var y: float = interiors.floor_world_y(a.entry, level)
	if absf(float(interiors.floor_world_y(b.entry, level)) - y) > PASSAGE_DY:
		return _why("t:height")
	var width: float = Config.PASSAGE_TUNNEL_WIDTH
	var along := _place(pair, width, along_roll)
	if is_nan(along):
		return _why("t:place")
	var corridor := _span_rect(ax, fa, fb, along - width / 2.0 - CORRIDOR_SIDE, along + width / 2.0 + CORRIDOR_SIDE)
	if _foreign(pair, corridor, grid, y - 1.0, y + TUNNEL_HEAD, true):
		return _why("t:foreign")
	if not _covered(_at2(ax, fa, along), _at2(ax, fb, along), _at2(ax, 0.0, width / 2.0), y):
		return _why("t:cover")
	var c := _candidate("auto_tunnel_%08x" % pair_hash, pair_hash, klass, pair, along, width, level, level, y,
		_look("tunnels", pair_hash, Vector3(mid.x, 0.0, mid.y)))
	c["box"] = _span_box(ax, fa, fb, along - width / 2.0, along + width / 2.0, y - 0.3, y + TUNNEL_HEAD)
	if klass == "crossing" and not freeform:
		c["street_key"] = _street_key(_at2(ax, (fa + fb) * 0.5, along))
	return c


## BRÜCKE zwischen zwei Etagen eines Paars (Kopf) – leer, wenn das Paar keine bekommt. Eigener Würfel, genau 3 Züge
## (Chance, Lage, Etage); die Etage wählt _pick_level erst unter denen, die Deko und fremde Häuser frei lassen.
## freeform: AUTO-FILL der freien Karte – nie die Klasse STREET (Straßen prüft autofill selbst, _over_road).
## force: Tresor ohne Weg hinein (_connect_vaults, letzter Ausweg) – der Wurf fällt, zählt aber nicht.
static func _bridge_candidate(pair: Dictionary, interiors, grid: Dictionary, freeform := false, force := false) -> Dictionary:
	var a: Site = pair["a"]
	var b: Site = pair["b"]
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var gap := absf(fb - fa)
	var mid_along := (float(pair["lo"]) + float(pair["hi"])) * 0.5
	var mid := _at2(ax, (fa + fb) * 0.5, mid_along)
	var street := false if freeform else _over_street(mid)
	var klass := ""
	var chance := 0.0
	if street:
		if gap < STREET_GAP.x or gap > STREET_GAP.y:
			_hist("none", "street_gap")
			return {}
		klass = "street"
		chance = STREET_CHANCE
	elif gap >= ALLEY_GAP.x and gap <= ALLEY_GAP.y:
		klass = "alley"
		chance = ALLEY_CHANCE
	elif gap > COURT_GAP.x and gap <= COURT_GAP.y:
		klass = "court"
		chance = COURT_CHANCE
	else:
		_hist("none", "gap")
		return {}
	_hist_class = klass
	_hist(klass, "pairs")
	# Ein Aufzug genügt (passages._parse lehnt erst ab, wenn BEIDEN einer fehlt) – in der Stadt hat ein Haus ohne Aufzug
	# allerdings nur das Erdgeschoss (building_interiors._pick_lift_wall), dort scheitert es dann an der Etage.
	if not a.lift.has_area() and not b.lift.has_area():
		return _why("b:lift")
	var mid3 := Vector3(mid.x, 0.0, mid.y)
	var factors: Dictionary = BRIDGE_DISTRICT.get(Districts.at_position(mid3), {})
	chance = minf(chance * float(factors.get(klass, 1.0)), CHANCE_MAX)
	var pair_hash := _pair_hash(a, b, SALT_BRIDGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = pair_hash ^ Config.CITY_SEED
	var roll := rng.randf()
	var along_roll := rng.randf()
	var level_roll := rng.randf()
	if roll >= chance and not force:
		return _why("b:roll")
	var ground := _ground(mid)
	var levels := _bridge_levels(interiors, a, b, street, ground)
	if levels.is_empty():
		return _why("b:levels_" + _levels_why)
	var width: float = Config.PASSAGE_BRIDGE_WIDTH
	# Über der Straße nur im Teil der Front, der JUNCTION_CLEAR von beiden Kreuzungen weg liegt (wie die lange Brücke)
	var placing := _junction_free(pair, mid_along, width) if street else pair
	var spots := _spots(placing, width, along_roll, BRIDGE_SPOT_TRIES)
	if spots.is_empty():
		var narrow := float(placing["hi"]) - float(placing["lo"]) < width + 2.0 * CORNER_CLEAR
		return _why("b:place_corner" if narrow else "b:place_lift")
	# Erste Lage (Wurf, Mitte, Enden, dann rings um den Wurf), an der wenigstens eine Etage frei von fremden Häusern und
	# Fassadendeko bleibt – vorher fiel das Paar an der ersten Lage durch, obwohl die Front daneben frei war.
	var why := ""
	for along: float in spots:
		var center := _at2(ax, (fa + fb) * 0.5, along)
		if street and _junction_distance(center) < JUNCTION_CLEAR:
			why = "b:junction"
			continue
		var corridor := _span_rect(ax, fa, fb, along - width / 2.0 - CORRIDOR_SIDE, along + width / 2.0 + CORRIDOR_SIDE)
		# je Lage einmal: fremde Häuser im Gang [Unterkante, höchster Punkt darüber], Körper für den Dekotest
		var others: Array = []
		for s: Site in _near(grid, corridor):
			if s != a and s != b and s.rect.intersects(corridor):
				others.append([s.base, _top_in(s, corridor)])
		var near: Variant = null   # Dekoteile über der Spur, erst wenn eine Etage den Hausvergleich besteht
		var fits: Array = []
		for level: Array in levels:
			var deck_y: float = level[2]
			var y0 := deck_y - BRIDGE_UNDER
			var y1 := deck_y + BRIDGE_TUBE
			var blocked := false
			for other: Array in others:   # wie _foreign (Brücke)
				if float(other[0]) < y1 and float(other[1]) + BRIDGE_ROOF_CLEAR > y0:
					blocked = true
			if blocked:
				why = "b:foreign"
				continue
			if near == null:
				near = _deco_near(pair, along, width, grid)
			if _deco_blocked(pair, along, width, deck_y, grid, near):
				why = "b:deco"
				continue
			fits.append(level)
		if fits.is_empty():
			continue
		var pick := _pick_level(fits, level_roll, ground)
		var deck: float = pick[2]
		var c := _candidate("auto_bridge_%08x" % pair_hash, pair_hash, klass, pair, along, width, int(pick[0]),
			int(pick[1]), deck, _look("bridges", pair_hash, mid3))
		c["box"] = _span_box(ax, fa, fb, along - width / 2.0, along + width / 2.0, deck - BRIDGE_UNDER, deck + BRIDGE_TUBE)
		if street:
			c["street_key"] = _street_key(center)
		else:
			var stack := _stacked(pair, klass, along, width, fits, deck, ground, mid3)
			if not stack.is_empty():
				c["stack"] = stack
		return c
	return _why(why)


## ZWEITE BRÜCKE übereinander (Kopf, STACK_*): Zwischen zwei hohen Häusern einer Gasse oder eines Hofs hängt mit
## STACK_CHANCE eine zweite Brücke an derselben Stelle der Front, mindestens STACK_GAP über oder unter der ersten – unter den
## Etagen, die schon die erste Prüfung bestanden haben (fits). Eigener Würfel (Salz SALT_STACK, genau 2 Züge: Chance,
## Etage), eigene Kennung; über Straßen nie (höchstens eine je Straßenabschnitt). Leer = keine.
static func _stacked(pair: Dictionary, klass: String, along: float, width: float, fits: Array, deck: float,
		ground: float, mid3: Vector3) -> Dictionary:
	var a: Site = pair["a"]
	var b: Site = pair["b"]
	var h := _pair_hash(a, b, SALT_STACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var level_roll := rng.randf()
	var pool: Array = []
	for level: Array in fits:
		if absf(float(level[2]) - deck) >= STACK_GAP - 0.01:
			pool.append(level)
	if pool.is_empty():
		return {}
	_hist("stack", "pairs")
	if roll >= STACK_CHANCE:
		_hist("stack", "roll")
		return {}
	var pick := _pick_level(pool, level_roll, ground)
	var y: float = pick[2]
	var ax: int = pair["ax"]
	var c := _candidate("auto_bridge_%08x" % h, h, klass, pair, along, width, int(pick[0]), int(pick[1]), y,
		_look("bridges", h, mid3))
	c["box"] = _span_box(ax, float(pair["face_a"]), float(pair["face_b"]), along - width / 2.0, along + width / 2.0,
		y - BRIDGE_UNDER, y + BRIDGE_TUBE)
	c["stacked"] = true
	return c


## Lagen einer Brückenöffnung entlang der Front (Mitte der Öffnung), jede BRIDGE_LIFT_CLEAR vom Aufzug an beiden Enden: zuerst wie
## _place (Wurf, Mitte, Anfang, Ende), dann von der gewürfelten Lage aus abwechselnd nach beiden Seiten in
## BRIDGE_SCAN-Schritten. Feste Folge ohne Würfel – deterministisch.
static func _spots(pair: Dictionary, width: float, roll: float, limit: int) -> Array[float]:
	var out: Array[float] = []
	var lo: float = float(pair["lo"]) + width / 2.0 + CORNER_CLEAR
	var hi: float = float(pair["hi"]) - width / 2.0 - CORNER_CLEAR
	if hi < lo:
		return out
	var first := lerpf(lo, hi, roll)
	var seen := {}
	for t: float in [first, (lo + hi) * 0.5, lo, hi]:
		_spot_try(pair, width, t, seen, out)
	var k := 1
	while out.size() < limit:
		var up := first + BRIDGE_SCAN * float(k)
		var down := first - BRIDGE_SCAN * float(k)
		if up >= hi and down <= lo:
			break
		if up < hi:
			_spot_try(pair, width, up, seen, out)
		if down > lo:
			_spot_try(pair, width, down, seen, out)
		k += 1
	if out.size() > limit:
		out.resize(limit)
	return out


static func _spot_try(pair: Dictionary, width: float, t: float, seen: Dictionary, out: Array[float]) -> void:
	var key := roundi(t * 100.0)
	if seen.has(key):
		return
	seen[key] = true
	if _lift_free(pair, t, width, BRIDGE_LIFT_CLEAR):
		out.append(t)


## Front eines Straßenpaars, eingeengt auf den Teil, der JUNCTION_CLEAR von beiden Kreuzungen weg liegt (die Straße quert
## die Brücke senkrecht, ihre Kreuzungen liegen entlang bei (k + 0,5) · BLOCK_SPACING) – _place würfelt erst darin.
static func _junction_free(pair: Dictionary, mid_along: float, width: float) -> Dictionary:
	var spacing := Config.BLOCK_SPACING
	var junction := (floorf(mid_along / spacing - 0.5) + 0.5) * spacing
	var reach := JUNCTION_CLEAR - width / 2.0 - CORNER_CLEAR
	var placing := pair.duplicate()
	placing["lo"] = maxf(float(pair["lo"]), junction + reach)
	placing["hi"] = minf(float(pair["hi"]), junction + spacing - reach)
	return placing


## Etage aus den passenden [La, Lb, Deck-y] (aufsteigend): zuerst die im Kamerabild (Deck ≤ BRIDGE_VIEW_DECK über dem
## Boden), sonst alle; darunter streut roll um die Mitte (BRIDGE_MID_SPREAD) – kein Stapel ganz unten, keiner unterm Dach.
static func _pick_level(fits: Array, roll: float, ground: float) -> Array:
	var seen: Array = []
	for level: Array in fits:
		if float(level[2]) - ground <= BRIDGE_VIEW_DECK:
			seen.append(level)
	var pool: Array = seen if not seen.is_empty() else fits
	var t := 0.5 + (roll - 0.5) * BRIDGE_MID_SPREAD
	return pool[clampi(roundi(t * float(pool.size() - 1)), 0, pool.size() - 1)]


## Etagenpaare [La, Lb, Deck-y] mit gleicher Fußbodenhöhe (|Δy| ≤ BRIDGE_DY), beide Haltestelle, ab BRIDGE_MIN_LEVEL, nie
## das Dach, die Etage ganz unter der niedrigeren Traufe (BRIDGE_FIT – die Röhre passt hinein); über der Straße erst ab
## Config.BRIDGE_STREET_MIN_DECK über der Fahrbahn. Ohne Ergebnis sagt _levels_why, woran es lag.
static func _bridge_levels(interiors, a: Site, b: Site, street: bool, street_ground: float) -> Array:
	var out: Array = []
	var ceiling := minf(a.top, b.top) + 0.01
	_levels_why = "short"
	for la in range(Config.BRIDGE_MIN_LEVEL, int(a.entry.floor_count)):
		var ya: float = interiors.floor_world_y(a.entry, la)
		if ya + BRIDGE_FIT > ceiling:
			break
		if not _is_stop(interiors, a, la):
			_levels_why = "stop"
			continue
		if street and ya - street_ground < Config.BRIDGE_STREET_MIN_DECK:
			_levels_why = "deck"
			continue
		_levels_why = "dy"
		for lb in range(Config.BRIDGE_MIN_LEVEL, int(b.entry.floor_count)):
			var yb: float = interiors.floor_world_y(b.entry, lb)
			if absf(yb - ya) <= BRIDGE_DY and _is_stop(interiors, b, lb):
				out.append([la, lb, ya])
				break
	return out


## Haltestelle des Aufzugs (interiors.is_stop), je Haus einmal gelesen – _bridge_levels fragt jedes Paar Etage für Etage
static func _is_stop(interiors, s: Site, level: int) -> bool:
	if s.stops == null:
		s.stops = interiors.lift_stops(s.entry)
	return (s.stops as Array).has(level)


## Steht im Gang ein fremdes Haus? Tunnel: nur Häuser MIT Keller (unter den anderen hindurch ist frei). Brücke: jedes Haus,
## das ins Höhenband y0..y1 reicht.
static func _foreign(pair: Dictionary, corridor: Rect2, grid: Dictionary, y0: float, y1: float, tunnel: bool) -> bool:
	for s: Site in _near(grid, corridor):
		if s == pair["a"] or s == pair["b"] or not s.rect.intersects(corridor):
			continue
		if tunnel:
			if s.basements > 0:
				return true
		elif s.base < y1 and _top_in(s, corridor) + BRIDGE_ROOF_CLEAR > y0:
			return true
	return false


## Höchster sichtbarer Punkt eines Hauses ÜBER dem Gang (Welt): Site.top ist die Traufe des Körpers OHNE Aufsatz – der
## Aufsatz („_Tier“, Kind des Körpers mit eigenem Rumpf), Antennen und Schlote ragen darüber. Gezählt wird jedes sichtbare Teil,
## dessen Grundriss den Gang berührt (Etappe 3: vorher konnte ein Brückenkasten den Turmaufsatz eines niedrigeren Hauses
## zwischen den Enden schneiden; eine Antenne am anderen Dachende stört dagegen nicht).
static func _top_in(s: Site, corridor: Rect2) -> float:
	var top := s.top
	for box: AABB in _geometry_boxes(s.body):
		if box.end.y > top and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(corridor):
			top = box.end.y
	return top


## Weltkästen aller sichtbaren Teile eines Körpers samt ihm selbst (_top_in) – je Planungslauf einmal gesammelt
## (_body_shapes): Seit die Brücke jede Lage und Etage einzeln prüft, liefe der Baum sonst je Prüfung neu.
static func _geometry_boxes(body: Node) -> Array:
	return _body_shapes(body)[0]


## EIN Gang durch den Baum eines Körpers für beide Prüfungen: [alle Geometriekästen (_top_in), Dekokästen [AABB, lose]
## (_deco_hits: ohne Rumpf – Meta "hull" – und Kollisionsformen samt ihren Kindern; lose = direkt am Körper)]. Gemerkt in
## _shape_cache bis _forget_shapes.
static func _body_shapes(body: Node) -> Array:
	var key := body.get_instance_id()
	if _shape_cache.has(key):
		return _shape_cache[key]
	var boxes: Array = []
	var deco: Array = []
	var stack: Array = [[body, false, false]]   # Knoten, lose (direkt am Körper), zählt als Deko
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		# Reine Lichtflächen (Lachen, Lichtzunge – Meta "glow_only") gibt es für den Planer nicht, ihre Kinder auch nicht.
		if node.has_meta("glow_only"):
			continue
		var counts: bool = bool(item[2]) and not (node is CollisionShape3D or node.has_meta("hull"))
		if node is GeometryInstance3D and (node as GeometryInstance3D).is_inside_tree():
			var g := node as GeometryInstance3D
			# Meta "plan_box" (AABB in Knotenkoordinaten) ersetzt den eigenen Kasten: Der Planer sieht das Teil so, wie es
			# VOR einem Umbau dastand (Ringbänder). Leerer Kasten = zählt gar nicht. Ohne Meta rechnet alles wie bisher.
			var local: AABB = g.get_aabb()
			var listed := true
			if node.has_meta("plan_box"):
				var given: Variant = node.get_meta("plan_box")
				if given is AABB:
					local = given
					listed = local.has_surface()
			if listed:
				var box: AABB = g.global_transform * local
				boxes.append(box)
				if counts and box.has_surface():
					deco.append([box, bool(item[1])])
		for child: Node in node.get_children():
			stack.append([child, node == body, counts or node == body])
	var shapes := [boxes, deco]
	_shape_cache[key] = shapes
	return shapes


## Gesammelte Kästen vergessen (Anfang und Ende jedes Planungslaufs: Häuser des Editors werden neu gebaut)
static func _forget_shapes() -> void:
	_shape_cache = {}


## Tunnel von p0 nach p1 (Breite ± side): überall TUNNEL_COVER Boden über dem Tunnelboden, und am Hang liegt das
## Fahrbahnnetz (unter Blöcken um BLOCK_DIVE abgetaucht, an den Blockkanten ansteigend) nie im Tunnel.
static func _covered(p0: Vector2, p1: Vector2, side: Vector2, floor_y: float) -> bool:
	var n := maxi(1, ceili(p0.distance_to(p1) / COVER_STEP))
	var relief := Terrain.active and not Terrain.heights.is_empty()
	for i in n + 1:
		var p := p0.lerp(p1, float(i) / float(n))
		for off: float in [-1.0, 0.0, 1.0]:
			var q := p + side * off
			if _ground(q) - floor_y < TUNNEL_COVER - 0.05:
				return false
			if relief:
				var m := _mesh_y(q.x, q.y)
				if m > floor_y + TUNNEL_BAND.x and m < floor_y + TUNNEL_BAND.y:
					return false
	return true


## Schneidet der Brückenkasten echte Fassadendeko (Kopf, DECO_*)? Beide Häuser und alle Nachbarn bis DECO_REACH.
## near: Ergebnis von _deco_near für dieselbe Lage (sonst hier gesucht) – die Brücke prüft so je Lage einmal den Grundriss
## und je Etage nur noch die Teile darüber.
static func _deco_blocked(pair: Dictionary, along: float, width: float, deck: float, grid: Dictionary,
		near: Variant = null) -> bool:
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var dir := signf(fb - fa)
	var half := width / 2.0 + DECO_SIDE
	var y0 := deck - DECO_UNDER
	var y1 := deck + BRIDGE_FIT
	var full := _span_box(ax, fa + dir * 0.02, fb - dir * 0.02, along - half, along + half, y0, y1)
	var inset := _span_box(ax, fa + dir * DECO_INSET, fb - dir * DECO_INSET, along - half, along + half, y0, y1)
	for item: Array in (near if near is Array else _deco_near(pair, along, width, grid)):
		if (item[0] as AABB).intersects(inset if bool(item[1]) else full):
			return true
	return false


## Dekoteile [AABB, lose] beider Häuser und der Nachbarn bis DECO_REACH, deren Grundriss die Spur der Brücke bei along
## (Fassade bis Fassade, Breite + DECO_SIDE) berührt – in jeder Höhe; _deco_blocked prüft dann je Etage nur diese.
static func _deco_near(pair: Dictionary, along: float, width: float, grid: Dictionary) -> Array:
	var half := width / 2.0 + DECO_SIDE
	var lane := _span_rect(int(pair["ax"]), float(pair["face_a"]), float(pair["face_b"]), along - half, along + half)
	var reach := lane.grow(DECO_REACH)
	var bodies: Array = [(pair["a"] as Site).body, (pair["b"] as Site).body]
	for s: Site in _near(grid, reach):
		if not bodies.has(s.body) and s.rect.intersects(reach):
			bodies.append(s.body)
	var out: Array = []
	for body: Variant in bodies:
		if not is_instance_valid(body) or not (body is Node3D) or not (body as Node3D).is_inside_tree():
			continue
		for item: Array in _deco_boxes(body as Node3D):
			var box: AABB = item[0]
			if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(lane, true):
				out.append(item)
	return out


## Ein Körper: lose Teile direkt am Körper gegen inset, alles unter einem Zwischenknoten (Schild, Bildschirm, Projektor,
## Aufbau) gegen full. Der Rumpf (Meta "hull", MeshFactory.static_box) und Kollisionsformen zählen nicht.
static func _deco_hits(body: Variant, full: AABB, inset: AABB) -> bool:
	if not is_instance_valid(body) or not (body is Node3D) or not (body as Node3D).is_inside_tree():
		return false
	for item: Array in _deco_boxes(body as Node3D):
		if (item[0] as AABB).intersects(inset if bool(item[1]) else full):
			return true
	return false


## Dekokästen eines Körpers [AABB, lose (direkt am Körper)] – aus _body_shapes
static func _deco_boxes(body: Node3D) -> Array:
	return _body_shapes(body)[1]


## Gierige Annahme in der Reihenfolge des Paar-Hashs (nie in Bau-Reihenfolge): PER_HOUSE (Brücken BRIDGE_PER_HOUSE) je Haus und Art, höchstens einer je
## Straßenabschnitt, keine Überschneidung mit schon Angenommenem (auch Gezeichnetem).
## cap >= 0: höchstens so viele (lange Durchgänge, Kopf).
static func _greedy(cands: Array, kind: String, taken: Array, uses: Dictionary, cap := -1) -> Array:
	_sort_by_hash(cands)
	var out: Array = []
	var streets := {}
	var per_house := BRIDGE_PER_HOUSE if kind == "bridges" else PER_HOUSE
	for c: Dictionary in cands:
		_hist_class = ("stack" if c.get("stacked", false) else str(c.get("class", ""))) if kind == "bridges" else ""
		if cap >= 0 and out.size() >= cap:
			_why(kind.left(1) + ":cap")
			continue
		if _uses(uses, kind, c["a"]) >= per_house or _uses(uses, kind, c["b"]) >= per_house:
			_why(kind.left(1) + ":per_house")
			continue
		var street := str(c["street_key"])
		if street != "" and streets.has(street):
			_why(kind.left(1) + ":segment")
			continue
		if _conflicts(c, taken):
			_why(kind.left(1) + ":conflict")
			continue
		if street != "":
			streets[street] = true
		_take(c, kind, taken, uses)
		out.append(_spec_of(c))
		if _hist_class != "":
			_hist(_hist_class, "accepted")
	_hist_class = ""
	return out


## Sortierung der gierigen Annahme: Paar-Hash, bei Gleichstand die Kennung (nie die Bau-Reihenfolge)
static func _sort_by_hash(cands: Array) -> void:
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if int(x["hash"]) != int(y["hash"]):
			return int(x["hash"]) < int(y["hash"])
		return str(x["id"]) < str(y["id"]))


## Nutzungen eines Hauses je Art; s darf null sein (hausloses Tunnelende am Platzkiosk)
static func _uses(uses: Dictionary, kind: String, s: Variant) -> int:
	if not (s is Site):
		return 0
	return int(uses.get("%s:%d" % [kind, (s as Site).get_instance_id()], 0))


static func _take(c: Dictionary, kind: String, taken: Array, uses: Dictionary) -> void:
	taken.append(c)
	for s: Variant in [c.get("a"), c.get("b")]:
		if s is Site:
			var key := "%s:%d" % [kind, (s as Site).get_instance_id()]
			uses[key] = int(uses.get(key, 0)) + 1


## Kästen eines Kandidaten: "boxes" (Tunnel mit Knicken: einer je Wegstück; Kiosks: keiner), sonst der eine "box"
static func _boxes_of(c: Dictionary) -> Array:
	if c.get("boxes") is Array:
		return c["boxes"]
	if c.get("box") is AABB:
		return [c["box"]]
	return []


## Überschneidet sich der Kandidat mit Angenommenem: Kästen, oder zwei Öffnungen derselben Wand zu dicht?
static func _conflicts(c: Dictionary, taken: Array) -> bool:
	var boxes := _boxes_of(c)
	for t: Dictionary in taken:
		for other: Variant in _boxes_of(t):
			for box: Variant in boxes:
				if (box as AABB).intersects(other as AABB):
					return true
		for o: Dictionary in c["openings"]:
			for p: Dictionary in t["openings"]:
				if o["site"] == p["site"] and int(o["level"]) == int(p["level"]) \
						and (o["normal"] as Vector3).is_equal_approx(p["normal"]) \
						and absf(float(o["along"]) - float(p["along"])) < (float(o["width"]) + float(p["width"])) * 0.5 + OPENING_GAP:
					return true
	return false


## Spec für passages.gd (Kopf dort) aus einem Kandidaten – Site-Daten bleiben hier. Ohne Haus b (Tunnel eines Platzkiosks):
## b = {"entrance": Kiosk-Kennung, "level", "point" (Tunnelende unter der Kioskmitte)}. Dazu, wo vorhanden: "split"
## (Teilung weg von den Knicken), "street" (Brücke über einer Fahrbahn), "structure" / "headroom" (Tragwerk langer Brücken).
static func _spec_of(c: Dictionary) -> Dictionary:
	var a: Site = c["a"]
	var spec := {"id": c["id"], "a": {"entry": a.entry, "level": c["la"]}, "pts": c["pts"], "width": c["width"],
		"style": c["style"], "sign": c["sign"], "class": c["class"], "auto": c["auto"], "look_seed": c["look_seed"]}
	var b: Variant = c.get("b")
	if b is Site:
		spec["b"] = {"entry": (b as Site).entry, "level": c["lb"]}
	else:
		var pts: PackedVector3Array = c["pts"]
		spec["b"] = {"entrance": str(c.get("kiosk_id", "")), "level": c["lb"], "point": pts[pts.size() - 1]}
	for key: String in ["split", "street", "structure", "headroom"]:
		if c.has(key):
			spec[key] = c[key]
	return spec


# ------------------------------------------------------------------------------
#  Gezeichnetes (Datei)
# ------------------------------------------------------------------------------

## Ein gezeichneter Tunnel / eine gezeichnete Brücke als Kandidat – leer (mit Warnung), wenn er so nicht geht. Ebenen in
## der Datei öffentlich (-1/-2), im Speicher nach normalize intern – from_public ist idempotent.
##   Tunnel: Keller, die das Haus hat (fehlt = B1). Brücke: Etage ab BRIDGE_MIN_LEVEL unter dem Dach, Haltestelle (fehlt =
##   BRIDGE_MIN_LEVEL). Beide Enden auf gleicher Fußbodenhöhe (± PASSAGE_DY). Ein Tunnelende {"entrance": id} führt zu einem
##   gezeichneten Platzkiosk (kiosks aus _explicit_entrances) – _explicit_kiosk_tunnel.
static func _explicit(raw: Variant, kind: String, interiors, grid: Dictionary, ids: Variant, kiosks := {}) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	var id := str(d.get("id", ""))
	var ra: Variant = d.get("a")
	var rb: Variant = d.get("b")
	if not (ra is Dictionary) or not (rb is Dictionary):
		return _skip(kind, id, "Ende a oder b fehlt")
	var ea := (ra as Dictionary).has("entrance")
	var eb := (rb as Dictionary).has("entrance")
	if ea or eb:
		if kind != "tunnels" or (ea and eb):
			return _skip(kind, id, "ein Kellereingang nur an EINEM Ende eines Tunnels")
		if id == "":
			id = "file_tunnel_%08x" % hash(var_to_str(d))
		var house_end: Dictionary = rb if ea else ra
		var kiosk_id := str((ra if ea else rb).get("entrance"))
		return _explicit_kiosk_tunnel(d, id, house_end, kiosk_id, interiors, grid, ids, kiosks)
	var a := _resolve((ra as Dictionary).get("house"), grid, ids)
	var b := _resolve((rb as Dictionary).get("house"), grid, ids)
	if a == null or b == null or a == b:
		return _skip(kind, id, "Haus nicht gefunden")
	var tunnel := kind == "tunnels"
	var fallback := Levels.basement(1) if tunnel else Config.BRIDGE_MIN_LEVEL
	var la := Levels.from_public(_int((ra as Dictionary).get("level"), fallback))
	var lb := Levels.from_public(_int((rb as Dictionary).get("level"), fallback))
	if not _level_ok(interiors, a, la, tunnel) or not _level_ok(interiors, b, lb, tunnel):
		return _skip(kind, id, "Ebene %d / %d nicht nutzbar" % [Levels.to_public(la), Levels.to_public(lb)])
	var y: float = interiors.floor_world_y(a.entry, la)
	var dy := absf(float(interiors.floor_world_y(b.entry, lb)) - y)
	if dy > PASSAGE_DY:
		return _skip(kind, id, "Fußböden %.2f m auseinander" % dy)
	var width := clampf(_num(d.get("width"), Config.PASSAGE_TUNNEL_WIDTH if tunnel else Config.PASSAGE_BRIDGE_WIDTH), 1.2, 6.0)
	var line := _explicit_line(a, b, d.get("pts"), width)
	if line.size() < 2:
		return _skip(kind, id, "keine Linie zwischen den Fassaden")
	var pts := PackedVector3Array()
	for p: Vector2 in line:
		pts.append(Vector3(p.x, y, p.y))
	if id == "":
		id = "file_%s_%08x" % [kind.trim_suffix("s"), hash(var_to_str(d))]
	var order := hash(id)
	var look := _look(kind, order, pts[0].lerp(pts[pts.size() - 1], 0.5))
	var style := str(d.get("style", ""))
	var band := Vector2(-0.3, TUNNEL_HEAD) if tunnel else Vector2(-BRIDGE_UNDER, BRIDGE_TUBE)
	var box := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		box = box.expand(p)
	box = AABB(box.position + Vector3(-width / 2.0, band.x, -width / 2.0), box.size + Vector3(width, band.y - band.x, width))
	return {"id": id, "hash": order, "class": "file", "auto": false, "a": a, "b": b, "la": la, "lb": lb, "pts": pts,
		"width": width, "style": style if style != "" else str(look[0]), "sign": str(d["sign"]) if d.has("sign") else str(look[1]),
		"look_seed": look[2], "street_key": "", "box": box,
		"openings": [_opening_at(a, line[0], la, width), _opening_at(b, line[line.size() - 1], lb, width)]}


static func _level_ok(interiors, s: Site, level: int, tunnel: bool) -> bool:
	if tunnel:
		return Levels.is_basement(level) and Levels.depth(level) <= s.basements
	return level >= Config.BRIDGE_MIN_LEVEL and Levels.is_upper(level) and level < int(s.entry.floor_count) \
		and s.lift.has_area() and bool(interiors.is_stop(s.entry, level))


## Linie eines gezeichneten Durchgangs (x/z) von der Fassade von a bis zur Fassade von b. Stehen sich die Häuser gegenüber
## und hat die Datei höchstens zwei Punkte: die gerade Verbindung zwischen den Fassaden an der Stelle der Datei (Mittel
## ihrer Punkte, ohne Punkte die Mitte), weg vom Aufzug gerückt (_place_near). Sonst wird der Linienzug an beiden Enden
## auf die Fassaden gekürzt bzw. mit dem Lot auf die Fassade verlängert. Leer = geht nicht (Häuser stoßen aneinander).
static func _explicit_line(a: Site, b: Site, raw: Variant, width: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if raw is PackedVector2Array:
		pts = raw
	elif raw is Array:
		for p: Variant in raw:
			var v: Variant = _xz(p)
			if v is Vector2:
				pts.append(v)
	var facing := _facing(a, b)
	if not facing.is_empty():
		var ax: int = facing["ax"]
		if absf(float(facing["face_b"]) - float(facing["face_a"])) < PAIR_GAP.x:
			return PackedVector2Array()
		if pts.size() <= 2:
			var wanted := (float(facing["lo"]) + float(facing["hi"])) * 0.5
			if not pts.is_empty():
				wanted = 0.0
				for p: Vector2 in pts:
					wanted += p.y if ax == 0 else p.x
				wanted /= float(pts.size())
			var along := _place_near(facing, width, wanted)
			return PackedVector2Array([_at2(ax, facing["face_a"], along), _at2(ax, facing["face_b"], along)])
	if pts.size() < 2:
		pts = PackedVector2Array([a.rect.get_center(), b.rect.get_center()])
	var head := _clip_start(pts, a.rect)
	if head.size() < 2:
		return PackedVector2Array()
	head.reverse()
	var line := _clip_start(head, b.rect)
	line.reverse()
	return line if line.size() >= 2 else PackedVector2Array()


## Linienzug ab der Stelle, an der er das Rechteck verlässt (Anfang innen), bzw. mit dem Lot auf die nächste Kante davor
## (Anfang außen). Leer, wenn er ganz drin liegt.
static func _clip_start(pts: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i < pts.size() and r.has_point(pts[i]):
		i += 1
	if i >= pts.size():
		return out
	if i == 0:
		out.append(pts[0].clamp(r.position, r.end))
	else:
		out.append(_leave(r, pts[i - 1], pts[i]))
	for k in range(i, pts.size()):
		if pts[k].distance_to(out[out.size() - 1]) > 0.01:
			out.append(pts[k])
	return out


## Wo verlässt die Strecke p (innen) -> q (außen) das Rechteck?
static func _leave(r: Rect2, p: Vector2, q: Vector2) -> Vector2:
	var d := q - p
	var t := 1.0
	if d.x > 0.0:
		t = minf(t, (r.end.x - p.x) / d.x)
	elif d.x < 0.0:
		t = minf(t, (r.position.x - p.x) / d.x)
	if d.y > 0.0:
		t = minf(t, (r.end.y - p.y) / d.y)
	elif d.y < 0.0:
		t = minf(t, (r.position.y - p.y) / d.y)
	return p + d * clampf(t, 0.0, 1.0)


## EXIT-Öffnung eines Kellerkiosks: die Wand, über die q (Kioskmitte) relativ zur halben Hausbreite am weitesten hinausragt –
## wie passages._cellar_exit, damit Planer und Register dieselbe Wand meinen. Lage entlang = q.
static func _exit_toward(s: Site, q: Vector2, level: int) -> Dictionary:
	var c := s.rect.get_center()
	var half := s.rect.size / 2.0
	var rx := absf(q.x - c.x) / maxf(half.x, 0.01)
	var rz := absf(q.y - c.y) / maxf(half.y, 0.01)
	var normal := Vector3(signf(q.x - c.x) if q.x != c.x else 1.0, 0.0, 0.0) if rx >= rz \
		else Vector3(0.0, 0.0, signf(q.y - c.y) if q.y != c.y else 1.0)
	return {"site": s, "level": level, "normal": normal, "along": q.y if rx >= rz else q.x, "width": KIOSK_EXIT_WIDTH}


## Öffnung am Ende eines gezeichneten Durchgangs: die Fassade, auf der der Punkt liegt (nächste Kante), Lage entlang ihr
static func _opening_at(s: Site, p: Vector2, level: int, width: float) -> Dictionary:
	var r := s.rect
	var dist: Array[float] = [absf(p.x - r.position.x), absf(p.x - r.end.x), absf(p.y - r.position.y), absf(p.y - r.end.y)]
	var normals: Array[Vector3] = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var best := 0
	for i in range(1, 4):
		if dist[i] < dist[best]:
			best = i
	return {"site": s, "level": level, "normal": normals[best], "along": p.y if best < 2 else p.x, "width": width}


## Ablehnung eines Kandidaten zählen (last_stats) – Rückgabe leer
static func _why(reason: String) -> Dictionary:
	last_stats[reason] = int(last_stats.get(reason, 0)) + 1
	if _hist_class != "" and (reason.begins_with("b:") or reason.begins_with("lb:")):
		_hist(_hist_class, reason.get_slice(":", 1))
	return {}


## Brückenbilanz zählen (bridge_hist)
static func _hist(klass: String, reason: String) -> void:
	var row: Dictionary = bridge_hist.get(klass, {})
	row[reason] = int(row.get(reason, 0)) + 1
	bridge_hist[klass] = row


## Zeile „UNDERGROUND BRIDGE PLAN“ (einmal je Stadtbau, nicht im Editor): je Klasse Paare, Ablehnungen nach Grund, angenommen
static func _print_bridge_plan(sites: Array) -> void:
	var lifts := 0
	for s: Site in sites:
		if s.lift.has_area():
			lifts += 1
	var parts: Array[String] = []
	for klass: String in ["alley", "court", "street", "stack", "long", "none"]:
		var row: Dictionary = bridge_hist.get(klass, {})
		if row.is_empty():
			continue
		var reasons: Array[String] = []
		var keys := row.keys()
		keys.sort()
		for key: Variant in keys:
			if str(key) != "pairs" and str(key) != "accepted":
				reasons.append("%s %d" % [key, row[key]])
		parts.append("%s: pairs %d, accepted %d (%s)" % [klass, int(row.get("pairs", 0)), int(row.get("accepted", 0)),
			", ".join(reasons)])
	print("UNDERGROUND BRIDGE PLAN: houses %d (lift %d), plan %.1f ms (long bridges %.1f, short pairs %.1f) | %s" % [
		sites.size(), lifts, float(last_stats.get("ms", 0.0)), float(last_stats.get("ms_long_bridges", 0.0)),
		float(last_stats.get("ms_pairs", 0.0)), " | ".join(parts)])


static func _skip(kind: String, id: String, why: String) -> Dictionary:
	push_warning("UndergroundPlan: %s %s übergangen – %s" % [kind, id if id != "" else "(ohne Kennung)", why])
	return {}


static func _int(value: Variant, fallback: int) -> int:
	return int(value) if (value is int or value is float) else fallback


static func _num(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) else fallback


# ==============================================================================
#  ETAPPE 3 – KELLEREINGÄNGE UND LANGE DURCHGÄNGE (Regeln im Kopf)
# ==============================================================================

## Grundfläche eines Kiosks aus seiner Spec (passages.add_entrance): {"c", "half" (quer, längs), "yaw"} – für kiosks/in_kiosk.
static func footprint(spec: Dictionary) -> Dictionary:
	var raw_size: Variant = spec.get("size")
	var size: Vector3 = raw_size if raw_size is Vector3 else (PLAZA_KIOSK if str(spec.get("kind", "")) == "plaza" else CELLAR_KIOSK)
	var yaw := _num(spec.get("yaw"), 0.0)
	var centre: Variant = spec.get("centre")
	var at := Vector2.ZERO
	if centre is Vector3:
		at = Vector2((centre as Vector3).x, (centre as Vector3).z)
	else:
		var p: Variant = _xz3(spec.get("p"))
		if p is Vector2:
			at = (p as Vector2) - Vector2(sin(yaw), cos(yaw)) * (size.z / 2.0)
	return {"c": at, "half": Vector2(size.x / 2.0, size.z / 2.0), "yaw": yaw}


## Vector3 (x/z), Vector2 oder [x, z] / [x, y, z] -> Vector2, sonst null
static func _xz3(value: Variant) -> Variant:
	if value is Vector3:
		return Vector2((value as Vector3).x, (value as Vector3).z)
	if value is Array and (value as Array).size() >= 3:
		return Vector2(float(value[0]), float(value[2]))
	return _xz(value)


## Grundflächen GEZEICHNETER Eingänge ({kind, p: [x, z] = Türschwelle, yaw} aus layout.entrances bzw.
## city.underground.entrances), ohne dass eine Stadt steht – freeform_dressing lässt dort Laternen aus. Ohne yaw (die
## Richtung kommt erst vom Haus bzw. Tunnel) zählt ein Kreis um die Schwelle.
static func footprints(list: Variant) -> Array:
	var out: Array = []
	for raw: Variant in (list if list is Array else []):
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var at: Variant = _xz(d.get("p"))
		if not (at is Vector2):
			continue
		var size := PLAZA_KIOSK if str(d.get("kind", "cellar")) == "plaza" else CELLAR_KIOSK
		var yaw: Variant = d.get("yaw")
		if yaw is int or yaw is float:
			var c: Vector2 = (at as Vector2) - Vector2(sin(float(yaw)), cos(float(yaw))) * (size.z / 2.0)
			out.append({"c": c, "half": Vector2(size.x / 2.0, size.z / 2.0), "yaw": float(yaw)})
		else:
			# Richtung unbekannt (sie kommt erst vom Haus bzw. Tunnel): Kreis um die Schwelle, so weit der Kiosk reicht
			out.append({"c": at, "half": Vector2(size.z, size.z), "yaw": 0.0, "round": true})
	return out


## Liegt p (x/z) in einem Kiosk (Rand margin)? list: Grundflächen (footprint/footprints), ohne Angabe die vom letzten
## Stadtbau angenommenen (kiosks).
static func in_kiosk(p: Vector2, margin := 0.0, list: Variant = null) -> bool:
	var prints: Array = list if list is Array else kiosks
	for f: Variant in prints:
		if not (f is Dictionary):
			continue
		var fd: Dictionary = f
		var d: Vector2 = p - (fd["c"] as Vector2)
		var half: Vector2 = fd["half"]
		if bool(fd.get("round", false)):
			if d.length() <= maxf(half.x, half.y) + margin:
				return true
			continue
		# Welt -> lokal: Basis(UP, yaw) dreht lokal (x, z) auf (x·cos + z·sin, −x·sin + z·cos)
		var yaw := float(fd["yaw"])
		var lx := d.x * cos(yaw) - d.y * sin(yaw)
		var lz := d.x * sin(yaw) + d.y * cos(yaw)
		if absf(lx) <= half.x + margin and absf(lz) <= half.y + margin:
			return true
	return false


## Orte der Missionsdinge im Abschnitt city (objects[], props[]: pos [x, y, z]). city_builder reicht sie zusammen mit Trupp,
## Figuren, Streifenpunkten und Gegenständen (MissionData.keep_clear_spots) als keep_clear an plan_grid.
static func city_spots(edits: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for key: String in ["objects", "props"]:
		var list: Variant = edits.get(key, [])
		for entry: Variant in (list if list is Array else []):
			if not (entry is Dictionary):
				continue
			var pos: Variant = (entry as Dictionary).get("pos")
			if pos is Vector3:
				out.append(Vector2((pos as Vector3).x, (pos as Vector3).z))
			elif pos is Array and (pos as Array).size() >= 3:
				out.append(Vector2(float(pos[0]), float(pos[2])))
	return out


## Bilanz in last_stats (Tests, Zeile „UNDERGROUND LONG …“ in city_underground): lange Durchgänge, Kiosks, Zeit
static func _close_stats(started: int, houses: int, out: Dictionary) -> void:
	last_stats["houses"] = houses
	var counts := {"long_tunnels": 0, "long_bridges": 0, "cellar_kiosks": 0, "plaza_kiosks": 0}
	var longest := {"tunnels": 0.0, "bridges": 0.0}
	for kind: String in ["tunnels", "bridges"]:
		for spec: Variant in out[kind]:
			if str((spec as Dictionary).get("class", "")) == "long":
				counts["long_" + kind] = int(counts["long_" + kind]) + 1
			longest[kind] = maxf(float(longest[kind]), _path_length((spec as Dictionary).get("pts")))
	for spec: Variant in out["entrances"]:
		var key := "plaza_kiosks" if str((spec as Dictionary).get("kind", "")) == "plaza" else "cellar_kiosks"
		counts[key] = int(counts[key]) + 1
	for key: String in counts:
		last_stats[key] = counts[key]
	last_stats["longest_tunnel"] = longest["tunnels"]
	last_stats["longest_bridge"] = longest["bridges"]
	last_stats["ms"] = float(Time.get_ticks_usec() - started) / 1000.0


## Waagerechte Länge eines Wegs (PackedVector3Array), sonst 0
static func _path_length(raw: Variant) -> float:
	var total := 0.0
	if raw is PackedVector3Array:
		var pts: PackedVector3Array = raw
		for i in pts.size() - 1:
			total += Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z).length()
	return total


## Kappe je Art: Blockzahl der Stadt / per_blocks, mindestens minimum (Kopf: „ein paar je 5 x 5 Blöcke“)
static func _cap(per_blocks: float, minimum: int) -> int:
	var n := 2 * Config.half_blocks() + 1
	return maxi(minimum, int(float(n * n) / per_blocks))


# ------------------------------------------------------------------------------
#  Umgebung der Kiosk-Planung (nur Rasterstadt)
# ------------------------------------------------------------------------------

## Was beim Planen schon steht (Haken nach _cover_streets): feste Körper unter navigation.sidewalks (außer den Häusern – die
## prüft der Planer über ihre Grundrisse), Möbelpunkte (KIOSK_POINT_GROUPS, Pollerfelder "props_clutter"), Laternen, Bäume,
## Holo-/Himmelsprojektoren, die Türspuren ALLER Häuser (auch Wahrzeichen und schräg gestellte), Missionsdinge, Blocktypen.
## Rechtecke und Punkte liegen in einem Raster BLOCKER_CELL ("cells": Ebene -> Zelle -> Array).
static func _env(interiors, sites: Array, context: Dictionary) -> Dictionary:
	var env := {"cells": {}, "archetypes": {}, "kiosks": [], "projectors": []}
	var houses := {}
	for s: Site in sites:
		houses[s.body.get_instance_id()] = true
	var sidewalks: Node = null
	var nav: Variant = context.get("navigation")
	if nav is Object and is_instance_valid(nav):
		var raw: Variant = (nav as Object).get("sidewalks")
		if raw is Node:
			sidewalks = raw
	if sidewalks == null and not sites.is_empty():
		sidewalks = (sites[0] as Site).body.get_parent()
	if sidewalks != null:
		var arche: Variant = sidewalks.get_meta("block_archetypes") if sidewalks.has_meta("block_archetypes") else null
		if arche is Dictionary:
			env["archetypes"] = arche
		var mask := Config.LAYER_BUILDINGS | Config.LAYER_RAILING | Config.LAYER_LOOSE
		for child: Node in sidewalks.get_children():
			var body := child as CollisionObject3D
			if body == null or houses.has(body.get_instance_id()) or (body.collision_layer & mask) == 0:
				continue
			var box := _body_box(body)
			# Riesen (Platten, Wahrzeichen-Sockel über einen Superblock) sind kein Möbel – ihre Fläche ist der Platz selbst
			if box.size == Vector3.ZERO or box.size.x > 120.0 or box.size.z > 120.0:
				continue
			var r := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			_index(env, "blockers", r, r)
			_index(env, "solids", r, box)
	var tree: SceneTree = null
	if interiors is Node and (interiors as Node).is_inside_tree():
		tree = (interiors as Node).get_tree()
	if tree != null:
		for lamp: Node in tree.get_nodes_in_group("street_lights"):
			if lamp is Node3D and (lamp as Node3D).is_inside_tree():
				var q := (lamp as Node3D).global_position
				_index(env, "lamps", Rect2(q.x, q.z, 0.0, 0.0), Vector2(q.x, q.z))
		for group: String in KIOSK_POINT_GROUPS:
			for node: Node in tree.get_nodes_in_group(group):
				if node is Node3D and (node as Node3D).is_inside_tree():
					var q := (node as Node3D).global_position
					var r := Rect2(q.x - KIOSK_POINT_RADIUS, q.z - KIOSK_POINT_RADIUS, 2.0 * KIOSK_POINT_RADIUS,
						2.0 * KIOSK_POINT_RADIUS)
					_index(env, "blockers", r, r)
					if group == "trees":
						_index(env, "trees", r, Vector2(q.x, q.z))
		for node: Node in tree.get_nodes_in_group("props_clutter"):
			var field := node as MultiMeshInstance3D
			if field == null or field.multimesh == null or not field.is_inside_tree():
				continue
			var xf := field.global_transform
			for i in field.multimesh.instance_count:
				var q := xf * field.multimesh.get_instance_transform(i).origin
				var r := Rect2(q.x - 0.5, q.z - 0.5, 1.0, 1.0)
				_index(env, "blockers", r, r)
		for group: String in ["holo_projectors", "sky_projectors"]:
			for node: Node in tree.get_nodes_in_group(group):
				var box := _geometry_box(node)
				if box.size != Vector3.ZERO:
					(env["projectors"] as Array).append(box)
	for entry: Variant in interiors.entries:
		_index_doors(env, entry)
	var keep: Variant = context.get("keep_clear", [])
	if keep is Array or keep is PackedVector2Array or keep is PackedVector3Array:
		for spot: Variant in keep:
			var at := Vector2.INF
			if spot is Vector2:
				at = spot
			elif spot is Vector3:
				at = Vector2((spot as Vector3).x, (spot as Vector3).z)
			if at != Vector2.INF:
				_index(env, "keep", Rect2(at, Vector2.ZERO), at)
	return env


## Türspuren eines Hauses (Kopf): Türmitte ± KIOSK_LANE entlang der Wand, bis KIOSK_DOOR_DEPTH vor die Fassade. Normale und
## Versatz sind lokal zum Körper (wie interior_kit); bei den achsparallelen Häusern der Rasterstadt dasselbe wie Welt.
static func _index_doors(env: Dictionary, entry: Variant) -> void:
	var body: Variant = entry.body
	if not is_instance_valid(body) or not (body is Node3D) or not (body as Node3D).is_inside_tree():
		return
	var xf := (body as Node3D).global_transform
	var size: Vector3 = entry.size
	var doors: Array = [{"normal": entry.door_normal, "offset": entry.door_offset}]
	doors.append_array(entry.extra_doors)
	# VERSIEGELTE Fronten (Etappe 4, Entry.sealed_fronts des Kerns) haben keine Tür und damit keine Türspur
	var raw_sealed: Variant = entry.get("sealed_fronts")
	var sealed: Array = raw_sealed if raw_sealed is Array else []
	for door: Variant in doors:
		if not (door is Dictionary):
			continue
		var raw_n: Variant = (door as Dictionary).get("normal")
		if not (raw_n is Vector3) or (raw_n as Vector3).length_squared() < 0.01:
			continue
		if _normal_in(raw_n, sealed):
			continue
		var nl: Vector3 = raw_n
		var tl := nl.cross(Vector3.UP)
		var half := absf(nl.dot(size)) / 2.0
		var off := _num((door as Dictionary).get("offset"), 0.0)
		var first := xf * (nl * half + tl * (off - KIOSK_LANE))
		var r := Rect2(first.x, first.z, 0.0, 0.0)
		for corner: Vector3 in [nl * half + tl * (off + KIOSK_LANE), nl * (half + KIOSK_DOOR_DEPTH) + tl * (off - KIOSK_LANE),
				nl * (half + KIOSK_DOOR_DEPTH) + tl * (off + KIOSK_LANE)]:
			var w := xf * corner
			r = r.expand(Vector2(w.x, w.z))
		_index(env, "doors", r, r)


static func _index(env: Dictionary, layer: String, r: Rect2, value: Variant) -> void:
	var cells: Dictionary = env["cells"]
	if not cells.has(layer):
		cells[layer] = {}
	var table: Dictionary = cells[layer]
	for cx in range(floori(r.position.x / BLOCKER_CELL), floori(r.end.x / BLOCKER_CELL) + 1):
		for cz in range(floori(r.position.y / BLOCKER_CELL), floori(r.end.y / BLOCKER_CELL) + 1):
			var key := Vector2i(cx, cz)
			if not table.has(key):
				table[key] = []
			(table[key] as Array).append(value)


## Alles einer Ebene in den Zellen, die r berührt (doppelt möglich – nur Prüfungen, nichts wird gezählt)
static func _query(env: Dictionary, layer: String, r: Rect2) -> Array:
	var out: Array = []
	var cells: Variant = env.get("cells")
	var table: Variant = (cells as Dictionary).get(layer) if cells is Dictionary else null
	if not (table is Dictionary):
		return out
	for cx in range(floori(r.position.x / BLOCKER_CELL), floori(r.end.x / BLOCKER_CELL) + 1):
		for cz in range(floori(r.position.y / BLOCKER_CELL), floori(r.end.y / BLOCKER_CELL) + 1):
			var bucket: Variant = (table as Dictionary).get(Vector2i(cx, cz))
			if bucket is Array:
				out.append_array(bucket)
	return out


## Weltkasten aller Kollisionsformen direkt unter einem Körper (AABB() = keine)
static func _body_box(body: Node) -> AABB:
	var box := AABB()
	var any := false
	for part: Node in body.get_children():
		var shape_node := part as CollisionShape3D
		if shape_node == null or shape_node.disabled or shape_node.shape == null or not shape_node.is_inside_tree():
			continue
		var local := _shape_box(shape_node.shape)
		if local.size == Vector3.ZERO:
			continue
		var world: AABB = shape_node.global_transform * local
		box = world if not any else box.merge(world)
		any = true
	return box


static func _shape_box(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var s: Vector3 = (shape as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if shape is CylinderShape3D:
		var c := shape as CylinderShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is CapsuleShape3D:
		var k := shape as CapsuleShape3D
		return AABB(Vector3(-k.radius, -k.height * 0.5, -k.radius), Vector3(k.radius * 2.0, k.height, k.radius * 2.0))
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
	var points := PackedVector3Array()
	if shape is ConvexPolygonShape3D:
		points = (shape as ConvexPolygonShape3D).points
	elif shape is ConcavePolygonShape3D:
		points = (shape as ConcavePolygonShape3D).get_faces()
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	return box


## Weltkasten aller sichtbaren Teile unter node (Projektoren samt ihrer Projektionsflächen)
static func _geometry_box(node: Node) -> AABB:
	var box := AABB()
	var any := false
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D and (n as GeometryInstance3D).is_inside_tree():
			var g := n as GeometryInstance3D
			var world: AABB = g.global_transform * g.get_aabb()
			if world.has_surface() or world.size != Vector3.ZERO:
				box = world if not any else box.merge(world)
				any = true
		for child: Node in n.get_children():
			stack.append(child)
	return box


## Boden-Oberkante unter einem Kiosk: Gelände bzw. Flächenraster der freien Karte, sonst Gehwegplatte (auch die Platte einer
## zugedeckten Straße), Fahrbahn 0
static func _kiosk_ground(p: Vector2) -> float:
	if Terrain.active or Terrain.ground_override.is_valid():
		return Terrain.ground_at(p.x, p.y)
	if _over_street(p):
		return Config.SIDEWALK_HEIGHT if StreetLayout.covered(Vector3(p.x, 0.0, p.y)) else 0.0
	return Config.SIDEWALK_HEIGHT


## Gelände: steht der Kiosk eben (vier Ecken innerhalb KIOSK_FLAT)? Ohne Gelände immer.
static func _flat(r: Rect2) -> bool:
	if not Terrain.active or Terrain.heights.is_empty():
		return true
	var lo := INF
	var hi := -INF
	for q: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var g := _kiosk_ground(q)
		lo = minf(lo, g)
		hi = maxf(hi, g)
	return hi - lo <= KIOSK_FLAT


## Was steht der Grundfläche im Weg (Kopf)? "" = nichts, sonst der Grund (house, door, lamp, blocked, mission).
static func _kiosk_blocked(rect: Rect2, env: Dictionary, grid: Dictionary) -> String:
	var hull := rect.grow(0.05)
	for s: Site in _near(grid, hull):
		if s.rect.intersects(hull):
			return "house"
	for r: Variant in _query(env, "doors", rect):
		if (r as Rect2).intersects(rect):
			return "door"
	var lamp_zone := rect.grow(KIOSK_LAMP_ALONG)
	for q: Variant in _query(env, "lamps", lamp_zone):
		if lamp_zone.has_point(q as Vector2):
			return "lamp"
	var pad := rect.grow(KIOSK_BLOCKER_PAD)
	for r: Variant in _query(env, "blockers", pad):
		if (r as Rect2).intersects(pad):
			return "blocked"
	var keep := rect.grow(KIOSK_KEEP_CLEAR)
	for q: Variant in _query(env, "keep", keep):
		if keep.has_point(q as Vector2):
			return "mission"
	return ""


## Schneidet der Kioskkasten echte Fassadendeko (Besitzer und Nachbarn bis DECO_REACH)? inset wie bei den Brücken: lose Teile
## direkt am Körper erst ab DECO_INSET vor der Fassade.
static func _kiosk_deco(rect: Rect2, box: AABB, inset: AABB, grid: Dictionary) -> bool:
	var reach := rect.grow(DECO_REACH)
	for s: Site in _near(grid, reach):
		if s.rect.intersects(reach) and _deco_hits(s.body, box, inset):
			return true
	return false


## Hält eine Öffnung (Breite width bei along, OPENING_DEPTH ins Haus) LIFT_CLEAR Abstand zum Aufzugsschacht?
static func _lift_clear(s: Site, ax: int, face: float, inward: float, along: float, width: float,
		clear := LIFT_CLEAR) -> bool:
	if not s.lift.has_area():
		return true
	var r := _span_rect(ax, face, face + inward * OPENING_DEPTH, along - width / 2.0, along + width / 2.0)
	return not s.lift.grow(clear).intersects(r)


## Blockmitte (x/z) zum Punkt
static func _block_of(p: Vector2) -> Vector2:
	var s := Config.BLOCK_SPACING
	return Vector2(roundf(p.x / s) * s, roundf(p.y / s) * s)


## Fassade i eines Hauses (FACE_NORMALS): {"site", "i", "n", "ax", "sgn" (+1/−1 auf der Achse ax), "face", "lo", "hi"}
static func _facade_of(s: Site, i: int) -> Dictionary:
	var n: Vector3 = FACE_NORMALS[i]
	var ax := 0 if i < 2 else 1
	var sgn := n.x + n.z
	var face := 0.0
	if ax == 0:
		face = s.rect.end.x if sgn > 0.0 else s.rect.position.x
	else:
		face = s.rect.end.y if sgn > 0.0 else s.rect.position.y
	var lo := s.rect.position.y if ax == 0 else s.rect.position.x
	var hi := s.rect.end.y if ax == 0 else s.rect.end.x
	return {"site": s, "i": i, "n": n, "ax": ax, "sgn": sgn, "face": face, "lo": lo, "hi": hi}


## Fassaden am Blockrand (Kellerkiosk): Abstand zur Blockmitte im KIOSK_FACADE_BAND, dazu "block" (Blockmitte)
static func _sidewalk_facades(s: Site) -> Array:
	var out: Array = []
	var bc := _block_of(s.rect.get_center())
	for i in 4:
		var f := _facade_of(s, i)
		var dist := (float(f["face"]) - (bc.x if int(f["ax"]) == 0 else bc.y)) * float(f["sgn"])
		if dist >= KIOSK_FACADE_BAND.x and dist <= KIOSK_FACADE_BAND.y:
			f["block"] = bc
			out.append(f)
	return out


## Fassaden an einer Straße (Tunnel unter der Achse): die Straßenachse jenseits der Fassade liegt LONG_AXIS_BAND entfernt und
## ist eine echte Straßenlinie der Stadt (am Stadtrand gibt es keine). Dazu "axis", "dist".
static func _street_facades(s: Site) -> Array:
	var out: Array = []
	var bc := _block_of(s.rect.get_center())
	for i in 4:
		var f := _facade_of(s, i)
		var ax: int = f["ax"]
		var axis := (bc.x if ax == 0 else bc.y) + float(f["sgn"]) * Config.BLOCK_SPACING / 2.0
		var dist := (axis - float(f["face"])) * float(f["sgn"])
		if dist < LONG_AXIS_BAND.x or dist > LONG_AXIS_BAND.y or not _is_street_line(axis):
			continue
		f["axis"] = axis
		f["dist"] = dist
		out.append(f)
	return out


## Straßenfassaden aller Häuser mit Keller, nach Straßenlinie ("ax:axis") – gemeinsame Grundlage langer Tunnel und Platzkiosks
static func _street_lines(sites: Array) -> Dictionary:
	var lines := {}
	for s: Site in sites:
		if s.basements < 1:
			continue
		for f: Dictionary in _street_facades(s):
			var key := _line_key(int(f["ax"]), float(f["axis"]))
			if not lines.has(key):
				lines[key] = []
			(lines[key] as Array).append(f)
	return lines


static func _line_key(ax: int, axis: float) -> String:
	return "%d:%d" % [ax, roundi(axis * 10.0)]


## Liegt auf dieser Koordinate eine Straßenlinie der Stadt (StreetLayout.line_pos)?
static func _is_street_line(c: float) -> bool:
	var f := c / Config.BLOCK_SPACING - 0.5 + float(Config.half_blocks())
	var i := roundi(f)
	return absf(f - float(i)) < 0.01 and i >= 0 and i < StreetLayout.line_count()


## Öffnung auf einer Fassade nach Wurf (roll über die erlaubte Spanne), sonst Mitte, Anfang, Ende – die erste mit freiem
## Aufzug; NAN = keine
static func _opening_rolled(f: Dictionary, width: float, roll: float) -> float:
	var lo := float(f["lo"]) + width / 2.0 + CORNER_CLEAR
	var hi := float(f["hi"]) - width / 2.0 - CORNER_CLEAR
	if hi < lo:
		return NAN
	for t: float in [lerpf(lo, hi, roll), (lo + hi) * 0.5, lo, hi]:
		if _lift_clear(f["site"], int(f["ax"]), float(f["face"]), -float(f["sgn"]), t, width):
			return t
	return NAN


## Öffnung möglichst nahe an want (KIOSK_STEP-Schritte von der geklemmten Stelle weg); NAN = keine
static func _opening_near(f: Dictionary, want: float, width: float) -> float:
	var lo := float(f["lo"]) + width / 2.0 + CORNER_CLEAR
	var hi := float(f["hi"]) - width / 2.0 - CORNER_CLEAR
	if hi < lo:
		return NAN
	var t0 := clampf(want, lo, hi)
	var steps := ceili((hi - lo) / KIOSK_STEP) + 1
	for step in steps * 2 + 1:
		var t := t0 + KIOSK_STEP * float((step + 1) >> 1) * (1.0 if step % 2 == 1 else -1.0)
		if t < lo - 0.001 or t > hi + 0.001:
			continue
		if _lift_clear(f["site"], int(f["ax"]), float(f["face"]), -float(f["sgn"]), t, width):
			return t
	return NAN


## Tunnelweg prüfen (x/z, Fußboden y): je Stück kein fremder Keller im Gang, überall TUNNEL_COVER Boden darüber. "" = gut.
static func _route_why(pts2: PackedVector2Array, y: float, width: float, ends: Dictionary, grid: Dictionary) -> String:
	for i in pts2.size() - 1:
		var p := pts2[i]
		var q := pts2[i + 1]
		var dir := (q - p).normalized()
		var corridor := Rect2(p, Vector2.ZERO).expand(q).grow(width / 2.0 + CORRIDOR_SIDE)
		if _foreign(ends, corridor, grid, y - 1.0, y + TUNNEL_HEAD, true):
			return "foreign"
		if not _covered(p, q, Vector2(-dir.y, dir.x) * (width / 2.0), y):
			return "cover"
	return ""


## Kandidat eines Tunnels mit Knicken (Weg pts2 x/z, Fußboden y): ein Kasten je Wegstück (Konflikte), Teilung weg von den
## Knicken. b: Site oder null (Platzkiosk – das Tunnelende liegt unter ihm).
static func _route_candidate(id: String, order: int, klass: String, a: Site, b: Variant, level: int, y: float,
		pts2: PackedVector2Array, width: float, openings: Array, look: Array) -> Dictionary:
	var pts := PackedVector3Array()
	var boxes: Array = []
	for i in pts2.size():
		pts.append(Vector3(pts2[i].x, y, pts2[i].y))
		if i + 1 < pts2.size():
			var r := Rect2(pts2[i], Vector2.ZERO).expand(pts2[i + 1]).grow(width / 2.0)
			boxes.append(AABB(Vector3(r.position.x, y - 0.3, r.position.y), Vector3(r.size.x, TUNNEL_HEAD + 0.3, r.size.y)))
	var c := {"id": id, "hash": order, "class": klass, "auto": true, "a": a, "b": b, "la": level, "lb": level, "pts": pts,
		"width": width, "style": look[0], "sign": look[1], "look_seed": look[2], "street_key": "", "box": boxes[0],
		"boxes": boxes, "openings": openings}
	var split := _bend_safe_split(pts2)
	if split != Vector2.INF:
		c["split"] = Vector3(split.x, y, split.y)
	return c


## Liegt die Bogenmitte näher als BEND_SPLIT_CLEAR an einem Knick, teilt der Tunnel stattdessen in der Mitte seines längsten
## Stücks (Rückgabe); sonst Vector2.INF (Wegmitte, passages' Vorgabe).
static func _bend_safe_split(pts2: PackedVector2Array) -> Vector2:
	if pts2.size() < 3:
		return Vector2.INF
	var total := 0.0
	var marks: Array[float] = []
	for i in pts2.size() - 1:
		total += pts2[i].distance_to(pts2[i + 1])
		if i < pts2.size() - 2:
			marks.append(total)
	var near_bend := false
	for m: float in marks:
		if absf(m - total / 2.0) < BEND_SPLIT_CLEAR:
			near_bend = true
	if not near_bend:
		return Vector2.INF
	var best := 0
	var best_len := -1.0
	for i in pts2.size() - 1:
		var l := pts2[i].distance_to(pts2[i + 1])
		if l > best_len:
			best_len = l
			best = i
	return pts2[best].lerp(pts2[best + 1], 0.5)


# ------------------------------------------------------------------------------
#  Lange Tunnel und Brücken
# ------------------------------------------------------------------------------

## LONG TUNNEL (Kopf): alle Fassadenpaare je Straßenlinie
static func _long_tunnels(lines: Dictionary, interiors, grid: Dictionary, removed: Dictionary) -> Array:
	var out: Array = []
	var keys: Array = lines.keys()
	keys.sort()
	for key: Variant in keys:
		var line: Array = lines[key]
		for i in line.size():
			for j in range(i + 1, line.size()):
				var c := _long_tunnel(line[i], line[j], interiors, grid)
				if not c.is_empty() and not removed.has(c["id"]):
					out.append(c)
	return out


## Ein Fassadenpaar an derselben Straße: Z- bzw. U-Weg unter der Achse. Eigener Würfel aus beiden Fassaden (Lage + Seite),
## genau 3 Züge (Chance, Lage der beiden Öffnungen – der Zug gehört der Fassade mit dem kleineren Schlüssel). force wie bei
## _tunnel_candidate (Tresor).
static func _long_tunnel(fa: Dictionary, fd: Dictionary, interiors, grid: Dictionary, force := false) -> Dictionary:
	var a: Site = fa["site"]
	var d: Site = fd["site"]
	if a == d:
		return {}
	var gap_along := maxf(0.0, maxf(float(fa["lo"]), float(fd["lo"])) - minf(float(fa["hi"]), float(fd["hi"])))
	if float(fa["dist"]) + float(fd["dist"]) + gap_along > LONG_TUNNEL_LENGTH.y:
		return {}
	var ka := Vector3i(a.key.x, a.key.y, int(fa["i"]))
	var kd := Vector3i(d.key.x, d.key.y, int(fd["i"]))
	var a_first := ka < kd
	var h := hash(Vector3i(hash(ka if a_first else kd), SALT_TUNNEL, hash(kd if a_first else ka)))
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var r_first := rng.randf()
	var r_second := rng.randf()
	if roll >= LONG_TUNNEL_CHANCE and not force:
		return _why("lt:roll")
	var level := Levels.basement(1)
	var y: float = interiors.floor_world_y(a.entry, level)
	if absf(float(interiors.floor_world_y(d.entry, level)) - y) > PASSAGE_DY:
		return _why("lt:height")
	var width: float = Config.PASSAGE_TUNNEL_WIDTH
	var ta := _opening_rolled(fa, width, r_first if a_first else r_second)
	var td := _opening_rolled(fd, width, r_second if a_first else r_first)
	if is_nan(ta) or is_nan(td):
		return _why("lt:place")
	if absf(td - ta) < 1.0:
		return _why("lt:straight")   # gerade quer unter der Straße: das ist ein CROSSING (Etappe 2)
	var length := float(fa["dist"]) + absf(td - ta) + float(fd["dist"])
	if length < LONG_TUNNEL_LENGTH.x or length > LONG_TUNNEL_LENGTH.y:
		return _why("lt:length")
	var ax: int = fa["ax"]
	var axis: float = fa["axis"]
	var pts2 := PackedVector2Array([_at2(ax, float(fa["face"]), ta), _at2(ax, axis, ta), _at2(ax, axis, td),
		_at2(ax, float(fd["face"]), td)])
	var why := _route_why(pts2, y, width, {"a": a, "b": d}, grid)
	if why != "":
		return _why("lt:" + why)
	var mid := _at2(ax, axis, (ta + td) * 0.5)
	var openings := [{"site": a, "level": level, "normal": fa["n"], "along": ta, "width": width},
		{"site": d, "level": level, "normal": fd["n"], "along": td, "width": width}]
	return _route_candidate("auto_tunnel_%08x" % h, h, "long", a, d, level, y, pts2, width, openings,
		_look("tunnels", h, Vector3(mid.x, 0.0, mid.y)))


## LONG BRIDGE (Kopf): Paare im Abstand LONG_BRIDGE_GAP
static func _long_bridges(sites: Array, grid: Dictionary, interiors, env: Dictionary, removed: Dictionary) -> Array:
	var out: Array = []
	for pair: Dictionary in _pairs(sites, grid, LONG_BRIDGE_GAP):
		var c := _long_bridge(pair, interiors, grid, env)
		if not c.is_empty() and not removed.has(c["id"]):
			out.append(c)
	return out


## Liegt zwischen den Fassaden (bei along) irgendwo Fahrbahn? (abgetastet je Meter)
static func _street_under(ax: int, fa: float, fb: float, along: float) -> bool:
	var n := maxi(1, ceili(absf(fb - fa)))
	for i in n + 1:
		if _over_street(_at2(ax, lerpf(fa, fb, float(i) / float(n)), along)):
			return true
	return false


## Eine lange Brücke zwischen den Fassaden eines Paars (Kopf). Eigener Würfel, genau 4 Züge (Chance, Lage, Ebene, Tragwerk);
## gewürfelt wird die Ebene erst unter denen, die alles dazwischen überspannen.
static func _long_bridge(pair: Dictionary, interiors, grid: Dictionary, env: Dictionary) -> Dictionary:
	var a: Site = pair["a"]
	var b: Site = pair["b"]
	_hist_class = "long"
	_hist("long", "pairs")
	if not a.lift.has_area() and not b.lift.has_area():
		return _why("lb:lift")
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	var mid_along := (float(pair["lo"]) + float(pair["hi"])) * 0.5
	var klass := "street" if _street_under(ax, fa, fb, mid_along) else "court"
	var mid := _at2(ax, (fa + fb) * 0.5, mid_along)
	var mid3 := Vector3(mid.x, 0.0, mid.y)
	var factors: Dictionary = BRIDGE_DISTRICT.get(Districts.at_position(mid3), {})
	var chance := minf(LONG_BRIDGE_CHANCE * float(factors.get(klass, 1.0)), CHANCE_MAX)
	var h := _pair_hash(a, b, SALT_BRIDGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var along_roll := rng.randf()
	var level_roll := rng.randf()
	var look_roll := rng.randf()
	if roll >= chance:
		return _why("lb:roll")
	var width: float = Config.PASSAGE_BRIDGE_WIDTH
	# Über einer Straße zählt nur der Teil der gemeinsamen Front, der JUNCTION_CLEAR von beiden Kreuzungen weg liegt (die
	# Straße quert die Brücke senkrecht, ihre Kreuzungen liegen entlang bei (k + 0,5) · BLOCK_SPACING) – erst darin wird die
	# Lage gewürfelt. Sonst fiel jede zweite Straßenbrücke an der Blockecke durch, obwohl die Blockmitte frei war.
	var placing := _junction_free(pair, mid_along, width) if klass == "street" else pair
	var spots := _spots(placing, width, along_roll, LONG_SPOT_TRIES)
	if spots.is_empty():
		var narrow := float(placing["hi"]) - float(placing["lo"]) < width + 2.0 * CORNER_CLEAR
		return _why("lb:place_corner" if narrow else "lb:place_lift")
	# Die ersten LONG_SPOT_TRIES Lagen (Wurf, Mitte, Enden, rings um den Wurf): die erste, an der eine Etage alles überspannt
	var why := ""
	for along: float in spots:
		var c := _long_at(pair, along, width, interiors, grid, env)
		if c.has("why"):
			why = str(c["why"])
			continue
		var fits: Array = c["fits"]
		var street: bool = c["street"]
		var street_ground: float = c["street_ground"]
		var pick := _pick_level(fits, level_roll, street_ground if street else _ground(mid))
		var deck: float = pick[2]
		var under := deck - BRIDGE_UNDER - TRUSS_ALLOWANCE
		var box := _span_box(ax, fa, fb, along - width / 2.0, along + width / 2.0, under, deck + BRIDGE_TUBE)
		var cand := _candidate("auto_bridge_%08x" % h, h, "long", pair, along, width, int(pick[0]), int(pick[1]), deck,
			_look("bridges", h, mid3))
		cand["box"] = box
		cand["street"] = street
		var headroom := [a.top - deck, b.top - deck]
		cand["headroom"] = headroom
		cand["structure"] = "cables" if look_roll < 0.5 and minf(headroom[0], headroom[1]) >= CABLE_HEADROOM else "truss"
		return cand
	return _why(why)


## Lange Brücke bei along (Mitte der Öffnung): {"fits": Etagen, die alles dazwischen überspannen, "street", "street_ground"}
## oder {"why": Ablehnungsgrund}.
static func _long_at(pair: Dictionary, along: float, width: float, interiors, grid: Dictionary, env: Dictionary) -> Dictionary:
	var a: Site = pair["a"]
	var b: Site = pair["b"]
	var ax: int = pair["ax"]
	var fa: float = pair["face_a"]
	var fb: float = pair["face_b"]
	# Fahrbahn unter dem Deck: überall Kreuzungsabstand (Himmelswerbung), Deck-Regel über ihrer höchsten Stelle
	var street := false
	var street_ground := 0.0
	var n := maxi(1, ceili(absf(fb - fa)))
	for i in n + 1:
		var q := _at2(ax, lerpf(fa, fb, float(i) / float(n)), along)
		if not _over_street(q):
			continue
		if _junction_distance(q) < JUNCTION_CLEAR:
			return {"why": "lb:junction"}
		street_ground = _ground(q) if not street else maxf(street_ground, _ground(q))
		street = true
	var levels := _bridge_levels(interiors, a, b, street, street_ground)
	if levels.is_empty():
		return {"why": "lb:levels_" + _levels_why}
	# Nur Ebenen, deren Deck über allem dazwischen liegt (Kopf: niedrigere Dächer, feste Körper, Bäume, Deko, Projektoren) –
	# erst dann würfelt level_roll unter ihnen: Über einem Hof mit Ladenkiosk trägt eben die höhere Etage die Brücke.
	var corridor := _span_rect(ax, fa, fb, along - width / 2.0 - CORRIDOR_SIDE, along + width / 2.0 + CORRIDOR_SIDE)
	var between: Array[float] = []
	for s: Site in _near(grid, corridor):
		if s != a and s != b and s.rect.intersects(corridor):
			between.append(_top_in(s, corridor))
	for raw: Variant in _query(env, "solids", corridor):
		var solid: AABB = raw
		if Rect2(solid.position.x, solid.position.z, solid.size.x, solid.size.z).intersects(corridor):
			between.append(solid.end.y)
	var crowns := corridor.grow(1.5)
	var trees := false
	for q: Variant in _query(env, "trees", crowns):
		if crowns.has_point(q as Vector2):
			trees = true
	var near: Variant = null
	var fits: Array = []
	var why := "lb:roof"
	for level: Array in levels:
		var deck_y: float = level[2]
		var low := deck_y - BRIDGE_UNDER - TRUSS_ALLOWANCE
		var clear := true
		for top: float in between:
			if top + LONG_ROOF_CLEAR > low:
				clear = false
		if not clear:
			continue
		if trees and low < 9.0:
			why = "lb:tree"
			continue
		if near == null:
			near = _deco_near(pair, along, width, grid)
		if _deco_blocked(pair, along, width, deck_y, grid, near):
			why = "lb:deco"
			continue
		var level_box := _span_box(ax, fa, fb, along - width / 2.0, along + width / 2.0, low, deck_y + BRIDGE_TUBE)
		var hit := false
		for raw: Variant in env.get("projectors", []):
			if (raw as AABB).grow(1.0).intersects(level_box):
				hit = true
		if hit:
			why = "lb:projector"
			continue
		fits.append(level)
	if fits.is_empty():
		return {"why": why}
	return {"fits": fits, "street": street, "street_ground": street_ground}


# ------------------------------------------------------------------------------
#  Tresore: versiegelt, aber nie ohne Weg hinein (Kopf, VERSIEGELTE EINGÄNGE)
# ------------------------------------------------------------------------------

## Jeder automatisch versiegelte Tresor (auto_sealed) ohne Tunnel, Brücke oder Kellerkiosk bekommt einen: erst ein Tunnel zu
## einem Nachbarn (CONNECTOR/CROSSING, Wurf überstimmt), dann ein langer Tunnel an seiner Straße, dann ein Kellerkiosk,
## zuletzt eine Brücke zu einem Nachbarn (Wurf überstimmt – seit 2026-10-21: am Stadtrand mit Gelände scheitern Kiosk
## (Hang) und lange Tunnel (Deckung) sonst beide). Am anderen Ende nie ein zweiter Tresor. Bilanz: last_stats "v:sealed",
## "v:forced", "v:unreachable".
static func _connect_vaults(sites: Array, pairs: Array, lines: Dictionary, interiors, grid: Dictionary, env: Dictionary,
		removed: Dictionary, taken: Array, uses: Dictionary, out: Dictionary, kiosks_on: bool) -> void:
	var sealed := 0
	var forced := 0
	var stuck := 0
	for s: Site in sites:
		if not auto_sealed.has(s.key):
			continue
		sealed += 1
		if _reaches(s, out):
			continue
		var c := _vault_tunnel(s, pairs, lines, interiors, grid, removed, taken, uses)
		if not c.is_empty():
			(out["tunnels"] as Array).append(_spec_of(c))
			forced += 1
			continue
		if kiosks_on:
			var kiosk := _vault_kiosk(s, interiors, grid, env, removed, taken, uses)
			if not kiosk.is_empty():
				(out["entrances"] as Array).append(_kiosk_spec(kiosk))
				forced += 1
				continue
		var bridge := _vault_bridge(s, pairs, interiors, grid, removed, taken, uses)
		if not bridge.is_empty():
			(out["bridges"] as Array).append(_spec_of(bridge))
			forced += 1
			continue
		stuck += 1
		push_warning("UndergroundPlan: Tresor bei (%.1f, %.1f) ohne Weg hinein – kein Tunnel, keine Brücke, kein Kiosk möglich"
			% [float(s.key.x) / 10.0, float(s.key.y) / 10.0])
	last_stats["v:sealed"] = sealed
	last_stats["v:forced"] = forced
	last_stats["v:unreachable"] = stuck


## Hat das Haus schon einen Durchgang (Tunnel- oder Brückenende) oder einen Kellerkiosk im Plan?
static func _reaches(s: Site, out: Dictionary) -> bool:
	for kind: String in ["tunnels", "bridges"]:
		for spec: Variant in out[kind]:
			for end_key: String in ["a", "b"]:
				var end: Variant = (spec as Dictionary).get(end_key)
				if end is Dictionary and (end as Dictionary).get("entry") == s.entry:
					return true
	for spec: Variant in out["entrances"]:
		var to: Variant = (spec as Dictionary).get("to")
		if to is Dictionary and (to as Dictionary).get("entry") == s.entry:
			return true
	return false


## Kürzester annehmbarer Tunnel vom Tresor zu einem Haus, das selbst kein Tresor ist (Paare, dann lange Tunnel an seiner
## Straße). Angenommen wird er gleich hier (taken/uses); leer = keiner.
static func _vault_tunnel(s: Site, pairs: Array, lines: Dictionary, interiors, grid: Dictionary, removed: Dictionary,
		taken: Array, uses: Dictionary) -> Dictionary:
	var cands: Array = []
	for pair: Dictionary in pairs:
		if pair["a"] != s and pair["b"] != s:
			continue
		var other: Site = pair["b"] if pair["a"] == s else pair["a"]
		if auto_sealed.has(other.key):
			continue
		var c := _tunnel_candidate(pair, interiors, grid, true)
		if not c.is_empty() and not removed.has(c["id"]):
			cands.append(c)
	for f: Dictionary in _street_facades(s):
		var line: Variant = lines.get(_line_key(int(f["ax"]), float(f["axis"])))
		for g: Variant in (line if line is Array else []):
			var other: Site = (g as Dictionary)["site"]
			if other == s or auto_sealed.has(other.key):
				continue
			var c := _long_tunnel(f, g, interiors, grid, true)
			if not c.is_empty() and not removed.has(c["id"]):
				cands.append(c)
	# kurz vor lang, bei Gleichstand der Hash (nie die Bau-Reihenfolge)
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var lx := _path_length(x["pts"])
		var ly := _path_length(y["pts"])
		if absf(lx - ly) > 0.01:
			return lx < ly
		return int(x["hash"]) < int(y["hash"]))
	var streets := {}
	for t: Variant in taken:
		var street := str((t as Dictionary).get("street_key", ""))
		if street != "":
			streets[street] = true
	for c: Dictionary in cands:
		if _uses(uses, "tunnels", c["a"]) >= PER_HOUSE or _uses(uses, "tunnels", c["b"]) >= PER_HOUSE:
			continue
		var street := str(c["street_key"])
		if street != "" and streets.has(street):
			continue
		if _conflicts(c, taken):
			continue
		_take(c, "tunnels", taken, uses)
		return c
	return {}


## Brücke vom Tresor zu einem Haus, das selbst kein Tresor ist (Gasse, Hof oder Straße wie _bridge_candidate, Wurf überstimmt,
## nur die untere Brücke eines Stapels). Kürzeste zuerst, bei Gleichstand der Hash. Angenommen wird sie gleich hier
## (taken/uses); leer = keine.
static func _vault_bridge(s: Site, pairs: Array, interiors, grid: Dictionary, removed: Dictionary, taken: Array,
		uses: Dictionary) -> Dictionary:
	var cands: Array = []
	for pair: Dictionary in pairs:
		if pair["a"] != s and pair["b"] != s:
			continue
		var other: Site = pair["b"] if pair["a"] == s else pair["a"]
		if auto_sealed.has(other.key):
			continue
		var c := _bridge_candidate(pair, interiors, grid, false, true)
		if not c.is_empty() and not removed.has(c["id"]):
			c.erase("stack")
			cands.append(c)
	_hist_class = ""
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var lx := _path_length(x["pts"])
		var ly := _path_length(y["pts"])
		if absf(lx - ly) > 0.01:
			return lx < ly
		return int(x["hash"]) < int(y["hash"]))
	var streets := {}
	for t: Variant in taken:
		var street := str((t as Dictionary).get("street_key", ""))
		if street != "":
			streets[street] = true
	for c: Dictionary in cands:
		if _uses(uses, "bridges", c["a"]) >= BRIDGE_PER_HOUSE or _uses(uses, "bridges", c["b"]) >= BRIDGE_PER_HOUSE:
			continue
		var street := str(c["street_key"])
		if street != "" and streets.has(street):
			continue
		if _conflicts(c, taken):
			continue
		_take(c, "bridges", taken, uses)
		return c
	return {}


## Kellerkiosk an einer Gehwegfassade des Tresors – wie _cellar_candidate, aber ohne Chance, auf jeder Fassade versucht, ohne
## die Dichte-Kappen der Automatik (nur Konflikte zählen). Angenommen wird er gleich hier; leer = keiner.
static func _vault_kiosk(s: Site, interiors, grid: Dictionary, env: Dictionary, removed: Dictionary, taken: Array,
		uses: Dictionary) -> Dictionary:
	if s.basements < 1 or not s.lift.has_area() or _uses(uses, "entrances", s) >= 1:
		return {}
	var h := hash(Vector3i(s.key.x, SALT_CELLAR, s.key.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	rng.randf()   # Chance – zählt beim Tresor nicht, die Folge bleibt die von _cellar_candidate
	var side_roll := rng.randf()
	var along_roll := rng.randf()
	var faces := _sidewalk_facades(s)
	if faces.is_empty():
		return {}
	var first := mini(int(side_roll * float(faces.size())), faces.size() - 1)
	for i in faces.size():
		var kiosk := _cellar_on(s, faces[(first + i) % faces.size()], along_roll, h, interiors, grid, env)
		if kiosk.is_empty() or removed.has(kiosk["id"]) or _conflicts(kiosk, taken):
			continue
		kiosk["sign"] = ""
		_take_kiosk(kiosk, taken, uses, env)
		return kiosk
	return {}


# ------------------------------------------------------------------------------
#  Kiosks
# ------------------------------------------------------------------------------

## Neuer Kiosk (intern): p = Mitte der Grundfläche, Türblick dir legt yaw fest (Basis(UP, yaw) · +z = dir), Grundfläche als
## Rechteck für Prüfungen. Gezeichnete Kiosks hängen an ihrer Türschwelle ("anchor"): _set_dir rückt die Mitte nach.
static func _kiosk_new(id: String, order: int, kind: String, auto: bool, p: Vector3, dir: Vector3) -> Dictionary:
	var kiosk := {"id": id, "hash": order, "kind": kind, "auto": auto, "site": null, "level": Levels.basement(1), "p": p,
		"anchor": Vector3.INF, "size": PLAZA_KIOSK if kind == "plaza" else CELLAR_KIOSK, "yaw": 0.0, "dir": Vector3.BACK,
		"has_yaw": true,
		"facade_n": Vector3.ZERO, "bottom": Vector3.INF, "bottom_n": Vector3.ZERO, "openings": [], "boxes": [],
		"street_key": "", "tunnel_id": "", "sign": "", "look_seed": hash(Vector3i(order & 0x7FFFFFFF, SALT_LOOK, 2))}
	_set_dir(kiosk, dir)
	return kiosk


static func _set_dir(kiosk: Dictionary, dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.BACK
	kiosk["dir"] = flat
	kiosk["yaw"] = atan2(flat.x, flat.z)
	var anchor: Vector3 = kiosk.get("anchor", Vector3.INF)
	if anchor.is_finite():
		kiosk["p"] = anchor - flat * ((kiosk["size"] as Vector3).z / 2.0)
	kiosk["rect"] = _footprint_rect(kiosk)


## Achsparalleles Rechteck um die (gedrehte) Grundfläche
static func _footprint_rect(kiosk: Dictionary) -> Rect2:
	var p: Vector3 = kiosk["p"]
	var size: Vector3 = kiosk["size"]
	var basis := Basis(Vector3.UP, float(kiosk["yaw"]))
	var r := Rect2(p.x, p.z, 0.0, 0.0)
	for corner: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
		var w := p + basis * (corner * size * 0.5)
		r = r.expand(Vector2(w.x, w.z))
	return r


## Steht schon ein angenommener Kiosk näher als KIOSK_SPACING?
static func _kiosk_crowded(kiosk: Dictionary, env: Dictionary) -> bool:
	var p: Vector3 = kiosk["p"]
	for other: Dictionary in env["kiosks"]:
		var q: Vector3 = other["p"]
		if Vector2(p.x - q.x, p.z - q.z).length() < KIOSK_SPACING:
			return true
	return false


## Kiosk annehmen: seine EXIT-Öffnung zählt bei Konflikten mit, Kellerkiosk je Haus einer
static func _take_kiosk(kiosk: Dictionary, taken: Array, uses: Dictionary, env: Dictionary) -> void:
	taken.append(kiosk)
	if str(kiosk["kind"]) == "cellar" and kiosk.get("site") is Site:
		var key := "entrances:%d" % (kiosk["site"] as Site).get_instance_id()
		uses[key] = int(uses.get(key, 0)) + 1
	(env["kiosks"] as Array).append(kiosk)


## Spec für passages.add_entrance (Kopf, KELLEREINGÄNGE)
static func _kiosk_spec(kiosk: Dictionary) -> Dictionary:
	var size: Vector3 = kiosk["size"]
	var dir: Vector3 = kiosk["dir"]
	var p: Vector3 = kiosk["p"]
	var to := {"level": int(kiosk["level"])}
	if kiosk.get("site") is Site:
		to["entry"] = (kiosk["site"] as Site).entry
	if str(kiosk["kind"]) == "plaza":
		to["tunnel"] = str(kiosk["tunnel_id"])
		to["point"] = kiosk["bottom"]
	return {"id": kiosk["id"], "kind": kiosk["kind"], "class": kiosk["kind"], "auto": kiosk["auto"],
		"p": p + dir * (size.z / 2.0), "centre": p, "yaw": kiosk["yaw"], "size": size,
		"door": p + dir * (size.z / 2.0 + KIOSK_DOOR_OUT), "normal": dir,
		"facade_normal": kiosk["facade_n"], "to": to, "bottom": kiosk["bottom"], "bottom_normal": kiosk["bottom_n"],
		"exit_width": KIOSK_EXIT_WIDTH, "sign": kiosk["sign"], "look_seed": kiosk["look_seed"]}


## KELLERKIOSKS (Kopf): Kandidat je Haus, gierig nach Hash mit Kappen (je Haus, je Blockseite, Abstand, Stadt)
static func _cellar_kiosks(sites: Array, interiors, grid: Dictionary, env: Dictionary, removed: Dictionary,
		taken: Array, uses: Dictionary, out: Dictionary) -> void:
	var cands: Array = []
	for s: Site in sites:
		var kiosk := _cellar_candidate(s, interiors, grid, env)
		if not kiosk.is_empty() and not removed.has(kiosk["id"]):
			cands.append(kiosk)
	_sort_by_hash(cands)
	var cap := _cap(CELLAR_PER_BLOCKS, 4)
	var sides := {}
	var made := 0
	for kiosk: Dictionary in cands:
		if made >= cap:
			_why("e:cap")
			continue
		if _uses(uses, "entrances", kiosk["site"]) >= 1:
			_why("e:per_house")
			continue
		if sides.has(kiosk["street_key"]):
			_why("e:side")
			continue
		if _kiosk_crowded(kiosk, env):
			_why("e:spacing")
			continue
		if _conflicts(kiosk, taken):
			_why("e:conflict")
			continue
		sides[kiosk["street_key"]] = true
		_take_kiosk(kiosk, taken, uses, env)
		(out["entrances"] as Array).append(_kiosk_spec(kiosk))
		made += 1
	last_stats["e:candidates"] = cands.size()


## Kellerkiosk eines Hauses (Kopf). Eigener Würfel aus der Grundrissmitte, genau 3 Züge: Chance, Fassade, Lage.
static func _cellar_candidate(s: Site, interiors, grid: Dictionary, env: Dictionary) -> Dictionary:
	if s.basements < 1 or not s.lift.has_area():
		return {}
	var type_key := str(s.entry.type_key)
	var chance := float(CELLAR_CHANCE.get(type_key, CELLAR_CHANCE[""]))
	var h := hash(Vector3i(s.key.x, SALT_CELLAR, s.key.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var side_roll := rng.randf()
	var along_roll := rng.randf()
	if roll >= chance:
		return _why("e:roll")
	var faces := _sidewalk_facades(s)
	if faces.is_empty():
		return _why("e:facade")
	var first := mini(int(side_roll * float(faces.size())), faces.size() - 1)
	for i in faces.size():
		var kiosk := _cellar_on(s, faces[(first + i) % faces.size()], along_roll, h, interiors, grid, env)
		if not kiosk.is_empty():
			return kiosk
	return {}


## Kellerkiosk an einer Fassade: vom gewürfelten Platz in KIOSK_STEP-Schritten nach beiden Seiten, der erste freie gilt.
static func _cellar_on(s: Site, f: Dictionary, along_roll: float, h: int, interiors, grid: Dictionary,
		env: Dictionary) -> Dictionary:
	var ax: int = f["ax"]
	var sgn: float = f["sgn"]
	var face: float = f["face"]
	var bc: Vector2 = f["block"]
	var block_along := bc.y if ax == 0 else bc.x
	var limit := Config.SIDEWALK_SIZE / 2.0 - Config.CROSSWALK_OFFSET - Config.CROSSWALK_WIDTH - 1.5 - KIOSK_CORNER
	var half_len := CELLAR_KIOSK.z / 2.0
	var lo := maxf(float(f["lo"]) + KIOSK_EXIT_WIDTH / 2.0 + CORNER_CLEAR, block_along - limit + half_len)
	var hi := minf(float(f["hi"]) - KIOSK_EXIT_WIDTH / 2.0 - CORNER_CLEAR, block_along + limit - half_len)
	if hi < lo:
		return _why("e:short")
	var near_edge := face + sgn * KIOSK_WALL_GAP
	var far_edge := near_edge + sgn * CELLAR_KIOSK.x
	var start := lerpf(lo, hi, along_roll)
	var steps := ceili((hi - lo) / KIOSK_STEP) + 1
	var why := "place"
	for step in steps * 2 + 1:
		var t := start + KIOSK_STEP * float((step + 1) >> 1) * (1.0 if step % 2 == 1 else -1.0)
		if t < lo - 0.001 or t > hi + 0.001:
			continue
		if not _lift_clear(s, ax, face, -sgn, t, KIOSK_EXIT_WIDTH, KIOSK_LIFT_CLEAR):
			why = "lift"
			continue
		var rect := _span_rect(ax, near_edge, far_edge, t - half_len, t + half_len)
		var blocked := _kiosk_blocked(rect, env, grid)
		if blocked != "":
			why = blocked
			continue
		if not _flat(rect):
			why = "slope"
			continue
		var ground := _kiosk_ground(rect.get_center())
		var box := AABB(Vector3(rect.position.x, ground, rect.position.y), Vector3(rect.size.x, CELLAR_KIOSK.y, rect.size.y))
		var inner := _span_rect(ax, face + sgn * DECO_INSET, far_edge, t - half_len, t + half_len)
		var inset := AABB(Vector3(inner.position.x, ground, inner.position.y), Vector3(inner.size.x, CELLAR_KIOSK.y, inner.size.y))
		if _kiosk_deco(rect, box, inset, grid):
			why = "deco"
			continue
		# Tür den Gehweg entlang zur Mitte der Blockseite (Kopf)
		var toward := -signf(t - block_along)
		if toward == 0.0:
			toward = 1.0
		var centre := rect.get_center()
		var level := Levels.basement(1)
		var foot := _at2(ax, face, t)
		var n: Vector3 = f["n"]
		var kiosk := _kiosk_new("auto_entrance_%08x" % h, h, "cellar", true, Vector3(centre.x, ground, centre.y),
			Vector3(0.0, 0.0, toward) if ax == 0 else Vector3(toward, 0.0, 0.0))
		kiosk["site"] = s
		kiosk["level"] = level
		kiosk["facade_n"] = n
		kiosk["bottom"] = Vector3(foot.x, float(interiors.floor_world_y(s.entry, level)), foot.y)
		kiosk["bottom_n"] = n
		kiosk["openings"] = [{"site": s, "level": level, "normal": n, "along": t, "width": KIOSK_EXIT_WIDTH}]
		kiosk["street_key"] = "%d:%d:%d" % [roundi(bc.x), roundi(bc.y), int(f["i"])]
		kiosk["sign"] = ""
		return kiosk
	return _why("e:" + why)


## PLATZKIOSKS (Kopf): je Seite eines Platzblocks und je zugedeckter Straße ein Kandidat (Kiosk + Tunnel), gierig nach Hash
static func _plaza_kiosks(lines: Dictionary, interiors, grid: Dictionary, env: Dictionary, removed: Dictionary,
		taken: Array, uses: Dictionary, out: Dictionary) -> void:
	var cands: Array = []
	var arche: Dictionary = env.get("archetypes", {})
	var cells: Array = []
	for cell: Variant in arche:
		if cell is Vector2i and PLAZA_ARCHETYPES.has(str(arche[cell])):
			cells.append(cell)
	cells.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return x.x < y.x or (x.x == y.x and x.y < y.y))
	for cell: Vector2i in cells:
		if not Districts.landmark_at(cell.x, cell.y).is_empty():
			continue
		for i in 4:
			var c := _plaza_on_block(cell, i, lines, interiors, grid, env)
			if not c.is_empty():
				cands.append(c)
	var segments: Array = StreetLayout.removed.keys()
	segments.sort()
	for segment: Variant in segments:
		var c := _plaza_on_strip(str(segment), lines, interiors, grid, env)
		if not c.is_empty():
			cands.append(c)
	_sort_by_hash(cands)
	var cap := _cap(PLAZA_PER_BLOCKS, 2)
	var made := 0
	for c: Dictionary in cands:
		var kiosk: Dictionary = c["kiosk"]
		var tunnel: Dictionary = c["tunnel"]
		if removed.has(kiosk["id"]) or removed.has(tunnel["id"]):
			_why("p:removed")
			continue
		if made >= cap:
			_why("p:cap")
			continue
		if _uses(uses, "tunnels", tunnel["a"]) >= PER_HOUSE:
			_why("p:per_house")
			continue
		if _kiosk_crowded(kiosk, env):
			_why("p:spacing")
			continue
		if _conflicts(tunnel, taken):
			_why("p:conflict")
			continue
		_take(tunnel, "tunnels", taken, uses)
		(out["tunnels"] as Array).append(_spec_of(tunnel))
		_take_kiosk(kiosk, taken, uses, env)
		(out["entrances"] as Array).append(_kiosk_spec(kiosk))
		made += 1
	last_stats["p:candidates"] = cands.size()


## Platzkiosk an Seite i eines Platzblocks: innen an der Grundstückskante, Tür zur Straße (dorthin schaut auch der Tunnel).
## Eigener Würfel je Seite, genau 3 Züge (Chance, Lage, Schild).
static func _plaza_on_block(cell: Vector2i, i: int, lines: Dictionary, interiors, grid: Dictionary,
		env: Dictionary) -> Dictionary:
	var spacing := Config.BLOCK_SPACING
	var bc := Vector2(cell) * spacing
	var n: Vector3 = FACE_NORMALS[i]
	var ax := 0 if i < 2 else 1
	var sgn := n.x + n.z
	var centre_ax := bc.x if ax == 0 else bc.y
	var block_along := bc.y if ax == 0 else bc.x
	var axis := centre_ax + sgn * spacing / 2.0
	var h := hash(Vector3i(cell.x * 4 + i, SALT_PLAZA, cell.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var t_roll := rng.randf()
	var sign_roll := rng.randf()
	if roll >= PLAZA_CHANCE:
		return _why("p:roll")
	if not _is_street_line(axis):
		return _why("p:edge")
	var line: Array = lines.get(_line_key(ax, axis), [])
	if line.is_empty():
		return _why("p:nohouse")
	var door_face := centre_ax + sgn * ((Config.SIDEWALK_SIZE - 2.0 * Config.SIDEWALK_SETBACK) / 2.0 - PLAZA_INSET)
	var back_face := door_face - sgn * PLAZA_KIOSK.z
	var across := (door_face + back_face) * 0.5
	var half_w := PLAZA_KIOSK.x / 2.0
	var start := roundf(lerpf(-PLAZA_SCAN, PLAZA_SCAN, t_roll))
	var why := "place"
	for step in int(PLAZA_SCAN) * 4 + 1:
		var rel := start + float((step + 1) >> 1) * (1.0 if step % 2 == 1 else -1.0)
		if absf(rel) > PLAZA_SCAN:
			continue
		var t := block_along + rel
		var rect := _span_rect(ax, back_face, door_face, t - half_w, t + half_w)
		var blocked := _kiosk_blocked(rect, env, grid)
		if blocked != "":
			why = blocked
			continue
		if not _flat(rect):
			why = "slope"
			continue
		var ground := _kiosk_ground(rect.get_center())
		var box := AABB(Vector3(rect.position.x, ground, rect.position.y), Vector3(rect.size.x, PLAZA_KIOSK.y, rect.size.y))
		if _kiosk_deco(rect, box, box, grid):
			why = "deco"
			continue
		var end := _at2(ax, across, t)
		var route := _plaza_route(line, ax, axis, t, end, interiors, grid)
		if route.is_empty():
			why = "route"
			continue
		var kiosk := _kiosk_new("auto_entrance_%08x" % h, h, "plaza", true, Vector3(end.x, ground, end.y), n)
		kiosk["sign"] = _plaza_sign(sign_roll, h)
		return _plaza_pair(kiosk, route, h)
	return _why("p:" + why)


## Platzkiosk auf einer zugedeckten Straße: mitten auf dem Streifen, längs; der Tunnel kommt die Achse entlang (L-Form, das
## Stück entlang mindestens PLAZA_LEG_MIN), die Tür schaut zu ihm zurück. Eigener Würfel, genau 3 Züge.
static func _plaza_on_strip(segment: String, lines: Dictionary, interiors, grid: Dictionary, env: Dictionary) -> Dictionary:
	var strip := StreetLayout.strip(segment)
	var along_x := segment.begins_with("x:")
	var ax := 1 if along_x else 0
	var axis := strip.get_center().y if along_x else strip.get_center().x
	var lo := (strip.position.x if along_x else strip.position.y) + PLAZA_STRIP_END
	var hi := (strip.end.x if along_x else strip.end.y) - PLAZA_STRIP_END
	var h := hash(Vector3i(hash(segment), SALT_PLAZA, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = h ^ Config.CITY_SEED
	var roll := rng.randf()
	var t_roll := rng.randf()
	var sign_roll := rng.randf()
	if roll >= PLAZA_CHANCE:
		return _why("p:roll")
	if hi < lo:
		return _why("p:short")
	var line: Array = lines.get(_line_key(ax, axis), [])
	if line.is_empty():
		return _why("p:nohouse")
	var half_len := PLAZA_KIOSK.z / 2.0
	var half_w := PLAZA_KIOSK.x / 2.0
	var start := roundf(lerpf(lo, hi, t_roll))
	var why := "place"
	for step in ceili(hi - lo) * 2 + 1:
		var t := start + float((step + 1) >> 1) * (1.0 if step % 2 == 1 else -1.0)
		if t < lo or t > hi:
			continue
		var rect := _span_rect(ax, axis - half_w, axis + half_w, t - half_len, t + half_len)
		var blocked := _kiosk_blocked(rect, env, grid)
		if blocked != "":
			why = blocked
			continue
		if not _flat(rect):
			why = "slope"
			continue
		var ground := _kiosk_ground(rect.get_center())
		var box := AABB(Vector3(rect.position.x, ground, rect.position.y), Vector3(rect.size.x, PLAZA_KIOSK.y, rect.size.y))
		if _kiosk_deco(rect, box, box, grid):
			why = "deco"
			continue
		var end := _at2(ax, axis, t)
		var route := _plaza_route(line, ax, axis, t, end, interiors, grid, PLAZA_LEG_MIN)
		if route.is_empty():
			why = "route"
			continue
		var pts2: PackedVector2Array = route["pts2"]
		var back := (pts2[pts2.size() - 2] - end).normalized()
		var kiosk := _kiosk_new("auto_entrance_%08x" % h, h, "plaza", true, Vector3(end.x, ground, end.y),
			Vector3(back.x, 0.0, back.y))
		kiosk["sign"] = _plaza_sign(sign_roll, h)
		return _plaza_pair(kiosk, route, h)
	return _why("p:" + why)


static func _plaza_sign(_roll: float, _h: int) -> String:
	return ""   # keine Benamungen („METRO 02“) mehr – Nutzer 2026-10-20; der Wurf davor bleibt (Würfelfolge)


## Kürzester Tunnel vom B1 eines Hauses an der Straßenlinie bis unter den Kiosk (end, entlang bei t): Fassade -> Achse ->
## entlang -> end (≤ 2 Knicke, ≤ PLAZA_TUNNEL_MAX). leg_min > 0: das Stück entlang muss so lang sein. {} = keins.
static func _plaza_route(line: Array, ax: int, axis: float, t: float, end: Vector2, interiors, grid: Dictionary,
		leg_min := 0.0) -> Dictionary:
	var best := {}
	var width: float = Config.PASSAGE_TUNNEL_WIDTH
	var level := Levels.basement(1)
	for f: Dictionary in line:
		var s: Site = f["site"]
		var ta := _opening_near(f, t, width)
		if is_nan(ta):
			continue
		var pts2 := PackedVector2Array([_at2(ax, float(f["face"]), ta)])
		if absf(ta - t) >= 0.25:
			if absf(ta - t) < leg_min:
				continue
			pts2.append(_at2(ax, axis, ta))
			if _at2(ax, axis, t).distance_to(end) > 0.05:
				pts2.append(_at2(ax, axis, t))
		elif leg_min > 0.0:
			continue
		pts2.append(end)
		var length := 0.0
		for k in pts2.size() - 1:
			length += pts2[k].distance_to(pts2[k + 1])
		if length > PLAZA_TUNNEL_MAX:
			continue
		if not best.is_empty():
			var other: Site = best["site"]
			var shorter := length < float(best["length"]) - 0.001
			var tie := absf(length - float(best["length"])) <= 0.001 \
				and (s.key.x < other.key.x or (s.key.x == other.key.x and s.key.y < other.key.y))
			if not shorter and not tie:
				continue
		var y: float = interiors.floor_world_y(s.entry, level)
		if _route_why(pts2, y, width, {"a": s, "b": s}, grid) != "":
			continue
		best = {"site": s, "f": f, "pts2": pts2, "y": y, "length": length, "ta": ta}
	return best


## Kiosk und Tunnel zu einem Kandidaten verbinden: der Tunnel endet unter der Kioskmitte (b = {"entrance"}), der Kiosk kennt
## Tunnel, Haus und Tunnelende.
static func _plaza_pair(kiosk: Dictionary, route: Dictionary, h: int) -> Dictionary:
	var s: Site = route["site"]
	var f: Dictionary = route["f"]
	var pts2: PackedVector2Array = route["pts2"]
	var y: float = route["y"]
	var width: float = Config.PASSAGE_TUNNEL_WIDTH
	var level := Levels.basement(1)
	var th := hash(Vector2i(h, SALT_TUNNEL))
	var mid := pts2[pts2.size() >> 1]
	var openings := [{"site": s, "level": level, "normal": f["n"], "along": route["ta"], "width": width}]
	var tunnel := _route_candidate("auto_tunnel_%08x" % th, th, "plaza", s, null, level, y, pts2, width, openings,
		_look("tunnels", th, Vector3(mid.x, 0.0, mid.y)))
	tunnel["kiosk_id"] = kiosk["id"]
	var end := pts2[pts2.size() - 1]
	var back := (pts2[pts2.size() - 2] - end).normalized()
	kiosk["site"] = s
	kiosk["level"] = level
	kiosk["tunnel_id"] = tunnel["id"]
	kiosk["bottom"] = Vector3(end.x, y, end.y)
	kiosk["bottom_n"] = Vector3(back.x, 0.0, back.y)
	return {"hash": h, "id": kiosk["id"], "kiosk": kiosk, "tunnel": tunnel}


# ------------------------------------------------------------------------------
#  Gezeichnete Kellereingänge (Datei)
# ------------------------------------------------------------------------------

## Gezeichnete Kiosks nach Kennung (Reihenfolge der Datei). Leere Kennung: file_entrance_<Hash>.
static func _explicit_entrances(list: Variant, interiors, grid: Dictionary, ids: Variant) -> Dictionary:
	var out := {}
	for raw: Variant in (list if list is Array else []):
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var id := str(d.get("id", ""))
		if id == "":
			id = "file_entrance_%08x" % hash(var_to_str(d))
		if out.has(id):
			_skip("entrances", id, "Kennung doppelt")
			continue
		var kiosk := _explicit_kiosk(d, id, interiors, grid, ids)
		if not kiosk.is_empty():
			out[id] = kiosk
	return out


## Ein gezeichneter Kiosk (p = Türschwelle): cellar -> Haus (to.house, Ebene to.level, fehlt = B1), die EXIT-Öffnung auf der
## Fassade, die p am nächsten liegt (in die Spanne gerückt); plaza -> sein Tunnel kommt aus tunnels ({"entrance": id}). Ohne
## yaw: Kellerkiosk schaut den Gehweg entlang (von der Fassadenmitte weg), Platzkiosk zum Haus seines Tunnels.
static func _explicit_kiosk(d: Dictionary, id: String, interiors, grid: Dictionary, ids: Variant) -> Dictionary:
	var kind := str(d.get("kind", "cellar"))
	if kind != "cellar" and kind != "plaza":
		return _skip("entrances", id, "Art %s unbekannt (cellar | plaza)" % kind)
	var at: Variant = _xz(d.get("p"))
	if not (at is Vector2):
		return _skip("entrances", id, "kein Ort p")
	var p2: Vector2 = at
	var raw_to: Variant = d.get("to")
	var to: Dictionary = raw_to if raw_to is Dictionary else {}
	var raw_yaw: Variant = d.get("yaw")
	var has_yaw := raw_yaw is int or raw_yaw is float
	var order := hash(id)
	var threshold := Vector3(p2.x, _kiosk_ground(p2), p2.y)
	var kiosk := _kiosk_new(id, order, kind, false, threshold, Vector3.BACK)
	kiosk["anchor"] = threshold
	if kind == "plaza":
		kiosk["tunnel_id"] = str(to.get("tunnel", ""))
		kiosk["sign"] = str(d["sign"]) if d.has("sign") else ""
		if has_yaw:
			_set_dir(kiosk, Vector3(sin(float(raw_yaw)), 0.0, cos(float(raw_yaw))))
	else:
		var s := _resolve(to.get("house"), grid, ids)
		if s == null:
			return _skip("entrances", id, "Haus nicht gefunden")
		var level := Levels.from_public(_int(to.get("level"), -1))
		if not Levels.is_basement(level) or Levels.depth(level) > s.basements:
			return _skip("entrances", id, "das Haus hat keine Kellerebene %d" % Levels.to_public(level))
		# Welche Kellerwand? Dieselbe Regel wie passages._cellar_exit: die Seite, über die die KIOSKMITTE am weitesten
		# hinausragt (relativ zur halben Hausbreite). Ohne yaw steht die Mitte noch nicht fest – dann zählt die Schwelle.
		var probe := p2
		if has_yaw:
			_set_dir(kiosk, Vector3(sin(float(raw_yaw)), 0.0, cos(float(raw_yaw))))
			var centre_now: Vector3 = kiosk["p"]
			probe = Vector2(centre_now.x, centre_now.z)
		var o := _exit_toward(s, probe, level)
		var n: Vector3 = o["normal"]
		var ax := 0 if absf(n.x) > 0.5 else 1
		var lo := (s.rect.position.y if ax == 0 else s.rect.position.x) + KIOSK_EXIT_WIDTH / 2.0 + CORNER_CLEAR
		var hi := (s.rect.end.y if ax == 0 else s.rect.end.x) - KIOSK_EXIT_WIDTH / 2.0 - CORNER_CLEAR
		var along := clampf(float(o["along"]), lo, maxf(lo, hi))
		o["along"] = along
		var face := 0.0
		if ax == 0:
			face = s.rect.end.x if n.x > 0.0 else s.rect.position.x
		else:
			face = s.rect.end.y if n.z > 0.0 else s.rect.position.y
		if not has_yaw:
			# der Kiosk reicht von der Schwelle zur Mitte der Fassade hin, die Tür schaut von ihr weg
			var toward := -1.0 if along <= (lo + hi) * 0.5 else 1.0
			_set_dir(kiosk, Vector3(0.0, 0.0, toward) if ax == 0 else Vector3(toward, 0.0, 0.0))
		# die EXIT-Öffnung liegt unter der Kioskmitte
		var centre: Vector3 = kiosk["p"]
		along = clampf(centre.z if ax == 0 else centre.x, lo, maxf(lo, hi))
		o["along"] = along
		var foot := _at2(ax, face, along)
		kiosk["site"] = s
		kiosk["level"] = level
		kiosk["facade_n"] = n
		kiosk["bottom"] = Vector3(foot.x, float(interiors.floor_world_y(s.entry, level)), foot.y)
		kiosk["bottom_n"] = n
		kiosk["openings"] = [o]
		kiosk["sign"] = str(d["sign"]) if d.has("sign") else ""
	if has_yaw:
		kiosk["yaw"] = float(raw_yaw)
	kiosk["has_yaw"] = has_yaw
	return kiosk


## Tunnel mit einem Ende {"entrance": id}: vom Haus (house_end) bis unter die Mitte des gezeichneten Platzkiosks. Die Punkte
## der Datei gelten (an der Fassade gekürzt bzw. aufs Lot verlängert), der letzte wird die Kioskmitte; ohne Punkte gerade.
static func _explicit_kiosk_tunnel(d: Dictionary, id: String, house_end: Dictionary, kiosk_id: String, interiors,
		grid: Dictionary, ids: Variant, kiosks: Dictionary) -> Dictionary:
	var s := _resolve(house_end.get("house"), grid, ids)
	if s == null:
		return _skip("tunnels", id, "Haus nicht gefunden")
	var level := Levels.from_public(_int(house_end.get("level"), -1))
	if not _level_ok(interiors, s, level, true):
		return _skip("tunnels", id, "Ebene %d nicht nutzbar" % Levels.to_public(level))
	var raw_kiosk: Variant = kiosks.get(kiosk_id)
	if not (raw_kiosk is Dictionary) or str((raw_kiosk as Dictionary)["kind"]) != "plaza":
		return _skip("tunnels", id, "Platzkiosk %s ist nicht gezeichnet" % kiosk_id)
	var kiosk: Dictionary = raw_kiosk
	if bool(kiosk.get("linked", false)) or (str(kiosk["tunnel_id"]) != "" and str(kiosk["tunnel_id"]) != id):
		return _skip("tunnels", id, "Platzkiosk %s gehört zu einem anderen Tunnel" % kiosk_id)
	var width := clampf(_num(d.get("width"), Config.PASSAGE_TUNNEL_WIDTH), 1.2, 6.0)
	if not bool(kiosk.get("has_yaw", false)):
		var anchor: Vector3 = kiosk["anchor"]
		var home := s.rect.get_center()
		_set_dir(kiosk, Vector3(home.x - anchor.x, 0.0, home.y - anchor.z))
		kiosk["has_yaw"] = true
	var p: Vector3 = kiosk["p"]
	var end := Vector2(p.x, p.z)
	var raw := _points2(d.get("pts"))
	if raw.size() < 2:
		raw = PackedVector2Array([s.rect.get_center(), end])
	elif raw[raw.size() - 1].distance_to(end) > 0.05:
		raw.append(end)
	var line := _clip_start(raw, s.rect)
	if line.size() < 2:
		return _skip("tunnels", id, "keine Linie von der Fassade zum Kiosk")
	var y: float = interiors.floor_world_y(s.entry, level)
	var order := hash(id)
	var c := _route_candidate(id, order, "file", s, null, level, y, line, width, [_opening_at(s, line[0], level, width)],
		_look("tunnels", order, Vector3(end.x, 0.0, end.y)))
	c["auto"] = false
	var style := str(d.get("style", ""))
	if style != "":
		c["style"] = style
	if d.has("sign"):
		c["sign"] = str(d["sign"])
	c["kiosk_id"] = kiosk_id
	return c


## Punkte der Datei (x/z): PackedVector2Array, Vector2 oder [x, z] je Punkt
static func _points2(raw: Variant) -> PackedVector2Array:
	if raw is PackedVector2Array:
		return raw
	var out := PackedVector2Array()
	if raw is Array:
		for p: Variant in raw:
			var v: Variant = _xz(p)
			if v is Vector2:
				out.append(v)
	return out


## Gezeichnete Tunnel und Brücken eintragen (die Datei hat das letzte Wort); ein Tunnel zu einem Platzkiosk verbindet sich
## mit ihm.
static func _explicit_passages(tunnel_list: Variant, bridge_list: Variant, interiors, grid: Dictionary, ids: Variant,
		drawn: Dictionary, taken: Array, uses: Dictionary, out: Dictionary) -> void:
	for kind: String in ["tunnels", "bridges"]:
		var list: Variant = tunnel_list if kind == "tunnels" else bridge_list
		for raw: Variant in (list if list is Array else []):
			var c := _explicit(raw, kind, interiors, grid, ids, drawn)
			if c.is_empty():
				continue
			_take(c, kind, taken, uses)
			(out[kind] as Array).append(_spec_of(c))
			if c.has("kiosk_id"):
				_link_plaza(drawn[c["kiosk_id"]], c)


## Platzkiosk mit seinem Tunnel verbinden: Tunnelende = untere Tür, ohne yaw schaut die Tür zum Tunnel zurück
static func _link_plaza(kiosk: Dictionary, c: Dictionary) -> void:
	var pts: PackedVector3Array = c["pts"]
	var end := pts[pts.size() - 1]
	var prev := pts[pts.size() - 2]
	var back := Vector3(prev.x - end.x, 0.0, prev.z - end.z).normalized()
	kiosk["tunnel_id"] = c["id"]
	kiosk["site"] = c["a"]
	kiosk["level"] = c["la"]
	kiosk["bottom"] = end
	kiosk["bottom_n"] = back
	kiosk["linked"] = true
	if not bool(kiosk.get("has_yaw", false)):
		_set_dir(kiosk, back)


## Gezeichnete Kiosks ausgeben: ein Platzkiosk nur mit seinem Tunnel
static func _emit_drawn(drawn: Dictionary, env: Dictionary, taken: Array, uses: Dictionary, out: Dictionary) -> void:
	for id: Variant in drawn:
		var kiosk: Dictionary = drawn[id]
		if str(kiosk["kind"]) == "plaza" and not bool(kiosk.get("linked", false)):
			_skip("entrances", str(id), "kein gezeichneter Tunnel mit dem Ende {\"entrance\": \"%s\"}" % str(id))
			continue
		_take_kiosk(kiosk, taken, uses, env)
		(out["entrances"] as Array).append(_kiosk_spec(kiosk))
