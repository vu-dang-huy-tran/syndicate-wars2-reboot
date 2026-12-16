# DROP YARD – ONSLAUGHT-KARTE (Wellenmodus solo und Koop 1–4) – ONSLAUGHT (2026-11-24) – HANDGEBAUTE KARTE, NUR FESTE WERTE.
# Satz der Karte: Ein Frachthof des Raumhafens am Kanal bei Nacht – die Agenten halten den Leitstand in der Mitte (THE HOLD), und
# der Nachschub kommt von fünf Seiten, jede anders: vom Himmel auf die Landefelder (Nord), durchs Frachttor in der Strahlwand-Mauer
# (Ost), die Neonmeile herauf (Süd), über die Kanalbrücke (West) und zuletzt aus der Metro-Röhre (Südwest, Flanke).
# Quelle: Entwurf scratchpad onslaught/karte (ENTWURF.md §1, §2, §4–§6, §9; entwurf.py = alle festen Werte, hier abgeschrieben)
# mit den Änderungen aus VERTRAG ONSLAUGHT 18:
#   - tower 4 Etagen statt 9 (Dach 12 m, in Uzi-/Minigun-Reichweite; OVERWATCH-Marke y 12,1 in drop_yard.py),
#   - pawn -> Schlüssel quay_hall, Laden arkade (kein Pfandhaus, kein Cyber-Lab – der Modus sperrt beide),
#   - Hof-Requisiten aus dem Startfeld (Trupp-Block um (0|0) + Koop-Versätze = x −4,8..4,8 / z −1,6..4,8, dazu 1,5 m frei):
#     crate (2|−2) -> (−7|−7), crate (−1|1) -> (7|7), steam_vent (0|4) -> (0|−9).
# Beim Bau gefundene Fehler des Entwurfs (Kartenbau-Prüfung, scratchpad onslaught/karte/bau/check.py):
#   - Mauern/Geländer/Röhre (Katalog-Kategorie wall/shuttle tube) wachsen im Spiel NICHT mit dem Spielmaßstab 1,3
#     (swars_objects.GAME_SCALE_KEEP): swo_0681 ist 9,72 m lang, nicht 12,6 – die Ostmauer im 12,6-m-Takt hätte 2,9-m-Lücken
#     gehabt. Ostmauer und Schluchtwände stehen jetzt Stoß an Stoß im 9,7-m-Takt (Schlucht 12,8 m breit, Nordlücke 11 m zum
#     Kranhof, Südschlitz 3,8 m wie im Entwurf gewollt).
#   - Frachttor swo_0007: die Katalog-Quader füllen die Durchfahrt (Kasten 9,2 × 3,7 m ab Boden mitten im Tor) – nicht begehbar
#     (Risiko 2 des Entwurfs). Rückfall nach ENTWURF §9.2 „zwei Mauerstücke mit Lücke“: Torpfosten mit Lichtbändern swo_0134
#     (16,9 × 8,4 m, zwei Pfosten, 5,4 m freie Durchfahrt in x) als Frachttor, unzerstörbar; die Mauer schließt Stoß an Stoß an.
#   - Spinnen-Einstieg: die Shuttle-Nase (swo_0499, 25,2 m lang) endet bei z −88,4 – der Boss-Punkt rückt auf (0|−74), dafür
#     die beiden Poller vom Vorfeld (±8|−72) nach (±8|−62) (≥ 10 m frei rundum).
#   - Kistenstapel swo_1024 am Ostkai von x −70 nach −71 (ragte 0,15 m in die Kaihalle).
#   - Kartenlauf 24.11. (scratchpad onslaught/karte/lauf): Landefeld bei DUSK 0,3 schwarz -> DUSK 0,4. Wege, Tor, Brücke, Beampunkte,
#     Flächenprobe (2 Netze, 0 Selbstkreuzungen) und NavMesh (Gehweg 1985 Polygone) ohne Befund.
# Wasser liegt NIE unter der Brückenfahrbahn (Lücke z −15..3 = Gehweg-Hinterkante), Geländer außen davor (Notiz handmade-maps).
# Kulisse zerstörbar (5. Feld False); unzerstörbar nur das Frachttor und die Brückengeländer. Keine Straßenszenen, keine Keller.
# x nach Osten, z nach SÜDEN (Norden = −z). Prüfung + Planbilder: scratchpad onslaught/karte/bau/check.py.
SIZE = 300.0
GROUND = 'concrete'
DUSK = 0.4   # Nacht: Kartenlauf 24.11. mit 0,3 – Landefeld im Bild schwarz (nur Laternenkegel) -> 0,4 nach VERTRAG 18 (ab 0,55 Braunstich; 0 tiefe Nacht … 1 Sonnenuntergang)
NODES = {
	'W_N': (-103, -100),     # Kai West, Nordende (Sackgasse)
	'W_T': (-103, -6),       # Kai West, Einmündung der Kanalbrücke (T)
	'W_S': (-103, 96),       # Kai West, Südende (Sackgasse)
	'W_END': (-54, -6),      # Wendeschleife vor dem Leitstand (Westarm)
	'S_END': (0, 50),        # Wendeschleife oben auf der Neonmeile
	'S_EDGE': (0, 100),      # Südende der Neonmeile (Kartenrand, Sackgasse)
}
# (a, b, Art, Zwischenpunkte[, Optionen]) – Querschnitte aus layout.CROSS (überall gleiche Gehwege links/rechts)
ROADS = [
	('W_N', 'W_T', 'lane', []),                                              # Kai West Nord (Westufer = Aufmarsch WEST)
	('W_T', 'W_S', 'lane', []),                                              # Kai West Süd
	('W_T', 'W_END', 'promenade', [], {'cross': [0, 0], 'lamps': 30.0}),     # Kanalbrücke + Zufahrt Westarm (18 m breit)
	('S_EDGE', 'S_END', 'promenade', [], {'cross': [0, 0], 'lamps': 30.0}),  # NEONMEILE (eigenes Netz, Risiko 1 des Entwurfs)
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	# NORD – Hangarzeile (rahmt das Landefeld, Türen nach Süden)
	('hangar_w', -62.0, -103.0, 28, 18, 4, 0, 'industrie', '', ''),      # Hangar West
	('terminal', -26.0, -104.0, 28, 16, 6, 0, 'zentrum', '', ''),        # Abfertigung, Videowand ARRIVALS auf dem Dach (18 m)
	('freight', 26.0, -104.0, 28, 16, 6, 0, 'zentrum', 'arkade', ''),    # Frachtterminal (Laden = Licht)
	('hangar_e', 62.0, -103.0, 28, 18, 4, 0, 'industrie', '', ''),       # Hangar Ost
	# MITTE – der Leitstand (THE HOLD): Turm NW, Frachtbüro NO, Kantine SW, Tanks SO
	('tower', -20.0, -20.0, 12, 12, 4, 1, 'regierung', '', ''),          # Leitstand-Turm, Tür Ost in den Nordarm – 4 Etagen (VERTRAG 18.1)
	('office', 22.0, -22.0, 18, 12, 2, 0, 'zentrum', '', ''),            # Frachtbüro, Tür Süd in den Ostarm
	('canteen', -21.0, 20.0, 16, 14, 2, 2, 'vergnuegen', 'nudelbar', ''),   # Kantine, Tür Nord in den Westarm (Neon)
	# SÜD – Neonmeile (Türen zur Meile)
	('strip_w1', -20.0, 66.0, 18, 18, 3, 1, 'vergnuegen', 'arkade', ''),
	('strip_w2', -20.0, 86.0, 14, 18, 5, 1, 'vergnuegen', 'stripclub', ''),
	('strip_e1', 20.0, 66.0, 18, 18, 4, 3, 'vergnuegen', 'nudelbar', ''),
	('strip_e2', 20.0, 86.0, 14, 18, 3, 3, 'vergnuegen', 'arkade', ''),
	# SÜDWEST – Metro-Platz
	('capsule', -58.0, 86.0, 22, 16, 8, 2, 'wohnen', '', ''),            # Kapselhotel, Tür Nord zum Metro-Platz
	('quay_hall', -62.0, 24.0, 18, 14, 3, 1, 'vergnuegen', 'arkade', ''),   # Kaihalle (Spielhalle), Tür Ost – war „pawn“ (VERTRAG 18.2)
	# SÜDOST – Tanklager
	('pump', 58.0, 84.0, 22, 16, 3, 3, 'industrie', '', ''),             # Pumpenhaus, Tür West
]
WATER = [
	[(-96, -110), (-82, -110), (-82, -15), (-96, -15)],   # Kanal Nord (bis zur Brücken-Gehwegkante)
	[(-96, 3), (-82, 3), (-82, 104), (-96, 104)],         # Kanal Süd
]
GRASS = [
	[(-74, 34), (-70, 34), (-70, 60), (-74, 60)],          # Uferstreifen am Metro-Platz (schmal, Licht der Ufer)
]
FACES = []
TERRAIN = []
# (Asset, x, z, Drehung, unzerstörbar[, Höhe]) – Kulisse zerstörbar; Frachttor und Brückengeländer unzerstörbar
OBJECTS = [
	# NORD – Landefeld
	('swo_0499', 0.0, -101.0, 90, False),       # geparktes weißes Shuttle in der Hangarlücke (Wahrzeichen Nord), Nase bei z −88,4
	('swo_0194', -26.0, -104.0, 0, False, 18.0),  # Videowand ARRIVALS auf dem Terminaldach (6 Etagen × 3)
	('swo_0832', -40.0, -68.0, 0, False),       # Landeplatte PAD A (Mitte, Leitlicht)
	('swo_0832', 40.0, -68.0, 0, False),        # Landeplatte PAD B
	('swo_1327', -54.0, -50.0, 45, False),      # beleuchtete Prallwand PAD A SW
	('swo_1327', -26.0, -50.0, -45, False),     # beleuchtete Prallwand PAD A SO
	('swo_1327', 26.0, -50.0, 45, False),       # beleuchtete Prallwand PAD B SW
	('swo_1327', 54.0, -50.0, -45, False),      # beleuchtete Prallwand PAD B SO
	('swo_0681', -24.0, -40.0, 0, False),       # Strahlwand Nordarm West (Deckungsband r 40)
	('swo_0681', 24.0, -40.0, 0, False),        # Strahlwand Nordarm Ost
	('swo_0446', 64.0, -78.0, 90, False),       # Dienstwagen am PAD B
	('swo_0423', -66.0, -80.0, 90, False),      # Schwebetaxi am PAD A
	# OST – Frachttor, Mauer (Stoß an Stoß, 9,7-m-Takt), Schlucht, Portalkran
	('swo_0134', 82.0, 5.7, 90, True),          # FRACHTTOR: Torpfosten mit Lichtbändern, Durchfahrt z 3,3..8,7 in x (Rückfall für swo_0007)
	('swo_0681', 82.0, -7.6, 90, False), ('swo_0681', 82.0, -17.3, 90, False), ('swo_0681', 82.0, -27.0, 90, False),
	('swo_0681', 82.0, -36.7, 90, False), ('swo_0681', 82.0, -46.4, 90, False), ('swo_0681', 82.0, -56.1, 90, False),
	('swo_0681', 82.0, -65.8, 90, False), ('swo_0681', 82.0, -75.5, 90, False),   # Ostmauer Nord (z −80,4..−2,8)
	('swo_0681', 82.0, 19.0, 90, False), ('swo_0681', 82.0, 28.7, 90, False), ('swo_0681', 82.0, 38.4, 90, False),
	('swo_0681', 82.0, 48.1, 90, False), ('swo_0681', 82.0, 57.8, 90, False), ('swo_0681', 82.0, 67.5, 90, False),   # Ostmauer Süd (z 14,1..72,4)
	('swo_0681', 72.94, -1.75, 0, False), ('swo_0681', 63.24, -1.75, 0, False), ('swo_0681', 42.5, -1.75, 0, False),   # Schlucht Nordwand (Lücke x 47,4..58,4 zum Kranhof)
	('swo_0681', 72.94, 13.75, 0, False), ('swo_0681', 63.24, 13.75, 0, False), ('swo_0681', 49.72, 13.75, 0, False),   # Schlucht Südwand (Schlitz x 54,6..58,4)
	('swo_0995', 60.0, -26.0, 0, False),        # Portalkran über dem Nordosthof
	('swo_0502', 46.0, -18.0, 0, False), ('swo_0503', 48.4, -18.0, 0, False), ('swo_0502', 47.2, -15.6, 0, False),
	('swo_1024', 72.0, -30.0, 0, False), ('swo_1024', 72.0, -27.6, 0, False),
	('swo_0502', 94.0, -6.0, 0, False), ('swo_0503', 94.0, 18.0, 0, False),   # Kisten im Aufmarschhof hinter dem Tor
	# SÜDOST – Tanklager
	('swo_0024', 22.0, 22.0, 0, False), ('swo_0024', 29.0, 30.0, 0, False),   # kleine Tanks (Leitstand SO-Ecke)
	('swo_1435', 60.0, 42.0, 0, False),         # großer Tank (Wahrzeichen SO)
	('swo_0503', 40.0, 60.0, 0, False), ('swo_0502', 42.4, 60.0, 0, False),
	('swo_0859', 70.0, 64.0, 0, False),         # Gittermast mit Schüssel
	# SÜD – Neonmeile
	('swo_0201', 0.0, 77.0, 0, False),          # GOKURAKU-Bogen Mitte der Meile (Pfeiler auf den 5-m-Gehwegen)
	('swo_0201', 0.0, 90.0, 0, False),          # Bogen am Südeingang
	# SÜDWEST – Metro
	('swo_0452', -54.0, 54.0, 90, False),       # METRO-RÖHRE (Ring mit Glasröhre, blaue Lichter), Mund nach Osten
	('swo_0681', -42.0, 72.0, 0, False),        # Prallwand Metro-Platz
	# WEST – Kanal
	('swo_0290', -89.0, -15.6, 0, True), ('swo_0290', -89.0, 3.6, 0, True),   # Brückengeländer (unzerstörbar)
	('swo_0757', -89.0, -58.0, 90, False),      # Containerkahn im Kanal Nord
	('swo_0756', -89.0, 50.0, 90, False),       # Frachtboot im Kanal Süd
	('swo_1094', -60.0, -32.0, 20, False),      # umgestürzter Gitterkran am Ostkai (Deckung, Wahrzeichen West)
	('swo_1024', -71.0, 14.0, 0, False), ('swo_1024', -71.0, 16.4, 0, False),   # Kistenstapel vor der Kaihalle (x −71: 0,85 m vor der Westwand)
]
# (Art, x, z, Drehung) – nur PROP_KINDS: street_light, planter, bench, crate, bin, bag, bollard, ad_column, vending, steam_vent
PROPS = [
	# Leitstand-Hof (Startfeld x −6,3..6,3 / z −3,1..6,3 bleibt frei)
	('ad_column', -8.0, -11.0, 0), ('ad_column', 9.0, 11.0, 0), ('vending', 11.0, -10.0, 270), ('vending', -11.0, 10.0, 90),
	('street_light', -12.5, 12.5, 0), ('street_light', 12.5, -12.5, 0),
	('crate', -7.0, -7.0, 0), ('crate', 7.0, 7.0, 0), ('steam_vent', 0.0, -9.0, 0),   # aus dem Startfeld versetzt (VERTRAG 18.3)
	# Arme (Deckungsband r 30–40)
	('vending', -38.0, -12.0, 90), ('ad_column', -38.0, 2.0, 0),           # Westarm
	('planter', -9.0, 36.0, 0), ('planter', 9.0, 36.0, 0),                 # Südarm (vor der Wendeschleife)
	('ad_column', 34.0, -10.0, 0),                                         # Ostarm
	# Landefeld (Licht)
	('street_light', -60.0, -62.0, 0), ('street_light', -20.0, -62.0, 0), ('street_light', 20.0, -62.0, 0),
	('street_light', 60.0, -62.0, 0), ('street_light', 0.0, -86.0, 0),
	('bollard', -8.0, -62.0, 0), ('bollard', 8.0, -62.0, 0),               # Vorfeld (vom Spinnen-Einstieg weg, war z −72)
	# Nordosthof / Südosthof / Metro / Ostkai
	('street_light', 56.0, -14.0, 0), ('street_light', 46.0, 32.0, 0), ('street_light', -40.0, 44.0, 0),
	('street_light', -70.0, -40.0, 0), ('street_light', -70.0, 30.0, 0),
	('bench', -36.0, 60.0, 90), ('bin', -36.0, 64.0, 0), ('vending', -66.0, 64.0, 90),
]
POINTS = {
	'hold': (0.0, 0.0),
	'pad_a': (-40.0, -68.0), 'pad_b': (40.0, -68.0),
	'gate': (82.0, 6.0), 'bridge': (-89.0, -6.0), 'strip': (0.0, 86.0), 'metro': (-46.0, 54.0),
}
# JAGD+LEBEN (2026-11-24), Auftrag „mehr Leben“ (3): Straßenszenen der Hafenleute (street_scenes.gd, Leute aus den Passanten, Requisiten
# ohne Kollision). Plätze ≥ 18,5 m von jedem Kistenpunkt und Gegner-Landeplatz (Beamring 9–17 m bleibt frei), ≥ 22 m von jedem Tor,
# ≥ 5 m von Objekten/Requisiten, 3 m vor jeder Hauswand (Suche scratchpad jagd_leben/LEBEN). (Art, x, z, Drehung = vorn zur Straße)
SCENES = [
	('fire_barrel', -16.0, -4.0, 90),    # Hof: Nachtschicht am Feuerfass zwischen Turm und Westarm (16 m vom rally)
	('food_stall', 7.0, -18.0, 90),      # Hof: Nudelstand (Händler) im Nordarm, vorn zum Arm (−X)
	('fire_barrel', -74.0, -30.0, 90),   # Ostkai: Hafenarbeiter am Kanal neben der Kailaterne (−70|−40)
]
UNDERGROUND = []


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
