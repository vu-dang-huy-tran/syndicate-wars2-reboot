# TYCHO DUEL – VERSUS-KARTE (Versus 0.9 (E1) (2026-11-22)) – HANDGEBAUTE KARTE.
# VOLLSTÄNDIGE KOPIE von tools/campaign/maps/ec20.py (EC20 / CH20 – DER MOND · STATION TYCHO), nur feste Werte, keine
# Abhängigkeit von ec20.py (die bleibt unverändert). Von Hand eingetragen (VERTRAG E1 Abschnitt 10, DESIGN 12.1/12.4):
#   1. Nordarm gestrichen: Straße ('JNW', 'NB', …) und Knoten NB fallen weg – der Arm hing nur am Westknoten (north 297/424 m,
#      einseitig). 'north' (0|−140) bleibt nur als Marke.
#   2. Keller angeglichen: die Häuser (−75|−108) und (60|−105) stehen beide auf (±68|−106), 18 × 12, 1 Etage, Türseite 2,
#      je ein Keller (UNDERGROUND 'cellar' mitgezogen).
#   3. Hohe Deckung (≥ 1,25 m, LAYER_BUILDINGS – hält Schüsse): je Seite 4 (zwei Automaten vor dem Ringhaus, zwei Litfaßsäulen
#      an der Spur JW/JE), dazu 3 Litfaßsäulen am plaza (0|16). Alles spiegelgleich (x → −x), nie auf einem Spur-Gehweg
#      (lane: Mitte → Hinterkante Gehweg 7,0 m, Wendehammer 10,0 m).
# Am Rand des Kraters Tycho. Zwei Landeplätze – West und Ost – liegen außerhalb der Station. Fahrspuren der Rover führen in
# einem Ring um das Herz der Station: die Codex-Kammer, ein flacher Block mit Vorplatz, flankiert von zwei Kuppeln. Außerhalb
# des Rings weitere Kuppeln, Wohn- und Lagermodule, Tanks, Antennen. Ringsum Krater, Wälle, Geröll. Gelände wie ec20.
SIZE = 340.0
GROUND = 'dirt'
DUSK = 0.0   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
NODES = {
	'PW': (-150, 50),
	'PE': (150, 50),
	'JW': (-85, 30),
	'JE': (85, 30),
	'JS': (0, 70),
	'JNW': (-60, -70),
	'JNE': (60, -70),
	'PLZ': (0, 16),
}
ROADS = [
	('PW', 'JW', 'lane', [(-120, 46)], {'cross': [0, 0], 'marks': False}),
	('PE', 'JE', 'lane', [(120, 46)], {'cross': [0, 0], 'marks': False}),
	('JW', 'JS', 'lane', [(-50, 62)], {'cross': [0, 0], 'marks': False}),
	('JS', 'JE', 'lane', [(50, 62)], {'cross': [0, 0], 'marks': False}),
	('JW', 'JNW', 'lane', [(-92, -20)], {'cross': [0, 0], 'marks': False}),
	('JNW', 'JNE', 'lane', [(0, -92)], {'cross': [0, 0], 'marks': False}),
	('JNE', 'JE', 'lane', [(92, -20)], {'cross': [0, 0], 'marks': False}),
	('JS', 'PLZ', 'lane', [], {'cross': [0, 0], 'marks': False}),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('chamber', 0.0, -30.0, 24, 20, 2, 0, 'industrie', '', ''),
	('', -112.0, 0.0, 16, 12, 1, 1, 'industrie', '', ''),
	('', 112.0, 0.0, 16, 12, 1, 3, 'industrie', '', ''),
	('', -40.0, 90.0, 20, 12, 2, 2, 'wohnen', '', ''),
	('', 40.0, 90.0, 20, 12, 2, 2, 'wohnen', '', ''),
	('', -68.0, -106.0, 18, 12, 1, 2, 'industrie', '', ''),   # Versus 0.9 (E1): statt (−75|−108)
	('', 68.0, -106.0, 18, 12, 1, 2, 'industrie', '', ''),    # Versus 0.9 (E1): statt (60|−105), 1 statt 2 Etagen
	('', -150.0, 20.0, 18, 12, 1, 0, 'industrie', '', ''),
	('', 150.0, 20.0, 18, 12, 1, 0, 'industrie', '', ''),
]
WATER = [
]
GRASS = [
]
FACES = [(0, 16, 'paved'), (-150, 75, 'paved'), (150, 75, 'paved')]
TERRAIN = [
	('crater', -120, 130, 6.0, 38.0),
	('crater', 125, -135, 5.0, 34.0),
	('crater', 40, 140, 3.0, 18.0),
	('crater', -130, -120, 4.0, 22.0),
	('crater', 150, 140, 3.0, 16.0),
	('ridge', -170, -170, 170, -170, 6.0, 25.0),
]
# (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	('swo_0142', -40, -24, 0, False),
	('swo_0142', 40, -24, 0, False),
	('swo_0142', -128, -60, 0, False),
	('swo_0142', 128, -60, 0, False),
	('swo_0024', -20, 100, 0, False),
	('swo_0024', 20, 100, 0, False),
	('swo_0136', 0, 112, 0, False),
	('swo_0859', -100, 90, 0, False),
	('swo_0859', 100, 90, 0, False),
	('swo_0115', 0, -125, 0, False),
	('swo_1425', -160, -10, 0, False),
	('swo_1425', 160, -10, 0, False),
	('swo_0502', -95, 110, 0, False),
	('swo_0503', 108, -110, 0, False),
]
# (Art, x, z, Drehung)
PROPS = [
	('street_light', -150, 66, 0),
	('street_light', 150, 66, 0),
	('street_light', -10, 30, 0),
	('street_light', 10, 30, 0),
	('crate', -140, 70, 0),
	('crate', -138, 72, 0),
	('crate', 140, 70, 0),
	('crate', 138, 72, 0),
	('steam_vent', -30, 60, 0),
	('steam_vent', 30, 60, 0),
	# HOHE DECKUNG (Versus 0.9 (E1) (2026-11-22)): Automat 1,9 m (Front zur Spur), Litfaßsäule 2,8 m – beide fest auf
	# LAYER_BUILDINGS, halten Kugeln und gelten für npc_tactics als hohe Deckung. West = Ost gespiegelt (Drehung 90 ↔ 270).
	('vending', -101, -6, 90),     # Ringhaus West, Nordecke der Tür
	('vending', -101, 6, 90),      # Ringhaus West, Südecke der Tür
	('ad_column', -72, 28, 0),     # Spur JW, Innenseite (Richtung plaza)
	('ad_column', -84, 50, 0),     # Spur JW, Südseite (Anmarsch vom Landeplatz)
	('vending', 101, -6, 270),     # Ringhaus Ost, Nordecke der Tür
	('vending', 101, 6, 270),      # Ringhaus Ost, Südecke der Tür
	('ad_column', 72, 28, 0),      # Spur JE, Innenseite
	('ad_column', 84, 50, 0),      # Spur JE, Südseite
	# plaza (0|16): eine auf x = 0 (Richtung Kammer), zwei bei ±x – je 12,5 m von der Mitte, weil der Wendehammer der
	# Sackgasse samt Gehweg 10,0 m weit reicht
	('ad_column', 0, 3.5, 0),
	('ad_column', -12.5, 16, 0),
	('ad_column', 12.5, 16, 0),
]
POINTS = {
	'pad_w': (-150.0, 62.0),
	'pad_e': (150.0, 62.0),
	'shuttle_w': (-158.0, 85.0),
	'shuttle_e': (158.0, 85.0),
	'turret_a': (-50.0, 40.0),
	'turret_b': (50.0, 40.0),
	'turret_c': (0.0, -78.0),
	'squad_w': (-70.0, 10.0),
	'squad_e': (70.0, 10.0),
	'dome_nw': (-100.0, -60.0),
	'dome_ne': (100.0, -60.0),
	'north': (0.0, -140.0),
	'plaza': (0.0, 16.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung) – die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
]


# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (-40.0, 90.0), (40.0, 90.0)),
	('tunnel', (-112.0, 0.0), (-150.0, 20.0)),
	('tunnel', (112.0, 0.0), (150.0, 20.0)),
	('cellar', (-68.0, -106.0), 1),   # Versus 0.9 (E1): mit dem Haus nach (−68|−106)
	('cellar', (68.0, -106.0), 1),    # Versus 0.9 (E1): mit dem Haus nach (68|−106)
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
