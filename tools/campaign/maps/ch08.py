# CH08 – ROME · EUR (03:40) – HANDGEBAUTE KARTE.
# Das Viertel der Weltausstellung im Süden Roms: weiße Travertinblöcke an geraden, breiten Achsen. Die Via Cristoforo
# Colombo als große Nord-Süd-Avenue, quer der Viale Europa; schräg nach Nordwesten der Viale della Civiltà del Lavoro bis zum
# Palazzo della Civiltà Italiana (dem „quadratischen Kolosseum“) auf seinem Sockel. Am Ostende des Viale Europa auf der
# Anhöhe die Kirche der Neuen Epoche (in der Basilika). Im Süden der künstliche See mit Park und dem Pilz-Wasserturm, im
# Osten die Glastürme – in einem davon wohnt Marcus Renn im dritten Stock.
SIZE = 340.0
GROUND = 'concrete'
DUSK = 0.05   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
NODES = {
	'CO_N': (0, -170),
	'CO_120': (0, -120),
	'CO_EU': (0, -40),
	'CO_40': (0, 40),
	'CO_S': (0, 170),
	'EU_W': (-170, -40),
	'EU_80W': (-80, -40),
	'EU_80': (80, -40),
	'EU_E': (122, -40),
	'N120_E': (170, -120),
	'N120_80': (80, -120),
	'S40_W': (-170, 40),
	'S40_80W': (-80, 40),
	'S40_80': (80, 40),
	'S40_E': (170, 40),
	'W80_N': (-80, -120),
	'W80_S': (-80, 170),
	'E80_N': (80, -170),
	'CIV': (-95, -105),
	# Kreuzungsknoten (11.11.2026): Viale della Civiltà kreuzte die W80-Straße ohne gemeinsamen Knoten -> Bordsteinschleifen kreuzten sich,
	# das Dreieck zwischen Viale Europa, W80 und Viale war kein Block.
	'X_CIV': (-80, -95),
}
ROADS = [
	('CO_N', 'CO_120', 'avenue', []),
	('CO_120', 'CO_EU', 'avenue', []),
	('CO_EU', 'CO_40', 'avenue', []),
	('CO_40', 'CO_S', 'avenue', []),
	('EU_W', 'EU_80W', 'avenue', []),
	('EU_80W', 'CO_EU', 'avenue', []),
	('CO_EU', 'EU_80', 'avenue', []),
	('EU_80', 'EU_E', 'avenue', []),
	('CO_EU', 'X_CIV', 'street', [(-50, -75)]),
	('X_CIV', 'CIV', 'street', []),
	('CO_120', 'N120_80', 'street', []),
	('N120_80', 'N120_E', 'street', []),
	('S40_W', 'S40_80W', 'street', []),
	('S40_80W', 'CO_40', 'street', []),
	('CO_40', 'S40_80', 'street', []),
	('S40_80', 'S40_E', 'street', []),
	('W80_N', 'X_CIV', 'street', []),
	('X_CIV', 'EU_80W', 'street', []),
	('EU_80W', 'S40_80W', 'street', []),
	('S40_80W', 'W80_S', 'street', []),
	('E80_N', 'N120_80', 'street', []),
	('N120_80', 'EU_80', 'street', []),
	('EU_80', 'S40_80', 'street', []),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('', -150.0, -65.0, 30, 20, 6, 0, 'regierung', '', ''),
	('', -116.0, -65.0, 30, 20, 5, 0, 'regierung', '', ''),
	('', 28.0, -65.0, 24, 20, 5, 0, 'regierung', '', ''),
	('', 54.0, -65.0, 20.0, 20, 8, 0, 'finanz', '', ''),
	('', -148.0, -15.0, 34, 20, 8, 2, 'finanz', '', ''),
	('', -114.0, -15.0, 26, 20, 5, 2, 'zentrum', 'nudelbar', ''),
	('', -56.0, -15.0, 20, 20, 5, 2, 'zentrum', 'nudelbar', ''),
	('', -29.0, -15.0, 26.0, 20, 6, 2, 'regierung', '', ''),
	('', 31.0, -15.0, 30, 20, 6, 2, 'regierung', '', ''),
	('', 57.0, -15.0, 14.0, 20, 5, 2, 'regierung', '', ''),
	('', 107.0, -15.0, 22, 20, 16, 2, 'finanz', '', ''),
	('', 134.0, -15.0, 20, 20, 12, 2, 'finanz', '', ''),
	('', 155.0, -15.0, 10.0, 20, 20, 2, 'finanz', '', ''),
	('', 28.0, -100.0, 24, 20, 5, 2, 'regierung', '', ''),
	('', 54.0, -100.0, 20.0, 20, 8, 2, 'finanz', '', ''),
	('', 106.0, -100.0, 20, 20, 12, 2, 'finanz', '', ''),
	('', 134.0, -100.0, 24, 20, 20, 2, 'finanz', '', ''),
	('', 158.5, -100.0, 13.0, 20, 16, 2, 'finanz', '', ''),
	('', 33.0, -138.0, 34, 16, 8, 0, 'finanz', '', ''),
	('', 59.0, -138.0, 10.0, 16, 5, 0, 'zentrum', 'nudelbar', ''),
	('', 106.0, -138.0, 20, 16, 5, 0, 'zentrum', 'nudelbar', ''),
	('', 135.0, -138.0, 30, 16, 6, 0, 'regierung', '', ''),
	('', 159.5, -138.0, 11.0, 16, 5, 0, 'regierung', '', ''),
	('', -150.0, 15.0, 30, 20, 6, 0, 'regierung', '', ''),
	('', -116.0, 15.0, 30, 20, 5, 0, 'regierung', '', ''),
	('', -54.0, 15.0, 24, 20, 5, 0, 'regierung', '', ''),
	('', -27.0, 15.0, 22.0, 20, 8, 0, 'finanz', '', ''),
	('', 33.0, 15.0, 34, 20, 8, 0, 'finanz', '', ''),
	('', 59.0, 15.0, 10.0, 20, 5, 0, 'zentrum', 'nudelbar', ''),
	('', 108.0, 15.0, 24, 20, 20, 0, 'finanz', '', ''),
	('', 137.0, 15.0, 22, 20, 16, 0, 'finanz', '', ''),
	('', 159.5, 15.0, 11.0, 20, 12, 0, 'finanz', '', ''),
	('', -155.0, 65.0, 20, 20, 5, 2, 'zentrum', 'nudelbar', ''),
	('', -126.0, 65.0, 30, 20, 6, 2, 'regierung', '', ''),
	('', -100.5, 65.0, 13.0, 20, 5, 2, 'regierung', '', ''),
	('', -51.0, 65.0, 30, 20, 6, 2, 'regierung', '', ''),
	('', -24.0, 65.0, 16.0, 20, 5, 2, 'regierung', '', ''),
	('palazzo', -130.0, -135.0, 34, 34, 7, 0, 'regierung', '', ''),
	('temple', 148.0, -40.0, 26, 20, 3, 3, 'tempel', '', ''),
	('tower', 50.0, 70.0, 18, 16, 8, 2, 'finanz', '', ''),
	('', -45.0, -145.0, 40, 22, 4, 2, 'regierung', '', ''),
]
WATER = [
	[(30, 110), (150, 105), (160, 140), (40, 150)],
]
GRASS = [
	[(16, 90), (170, 90), (170, 170), (16, 170)],
	[(-170, -170), (-90, -170), (-90, -155), (-170, -155)],
]
FACES = [(-40, -60, 'paved'), (100, -80, 'ground'), (-120, 100, 'ground'), (48.0, 123.0, 'ground'), (60.0, 135.0, 'ground'), (84.0, 123.0, 'ground'), (96.0, 135.0, 'ground'), (108.0, 135.0, 'ground'), (120.0, 135.0, 'ground'), (132.0, 135.0, 'ground'), (144.0, 135.0, 'ground')]   # Wasserflächen als "ground": kein Pflaster, keine Platzlaternen im Fluss
TERRAIN = [
	('hill', 150, -40, 5.0, 40.0),
	('hill', -130, -135, 3.0, 30.0),
]
# (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	('swo_0196', 18, -58, 0, False),
	('swo_0305', 120, 160, 0, False),
	('swo_0743', 60, 98, 0, False),
	('swo_0744', 100, 96, 0, False),
	('swo_0743', 140, 100, 0, False),
]
# (Art, x, z, Drehung)
PROPS = [
	('planter', 30, 95, 0),
	('planter', 80, 95, 0),
	('planter', 130, 95, 0),
	('planter', 160, 95, 0),
	('planter', 40, 160, 0),
	('planter', 90, 162, 0),
	('street_light', 50, 100, 0),
	('street_light', 110, 100, 0),
	('street_light', 150, 150, 0),
	('planter', -60, -60, 0),
	('planter', -30, -55, 0),
	('vending', 12, 50, 0),
	('vending', -12, -50, 0),
	('steam_vent', 0, 100, 0),
	('steam_vent', -80, 0, 0),
]
POINTS = {
	'temple': (130.0, -40.0),
	'tower': (50.0, 55.0),
	'piazza': (12.0, -55.0),
	'lake': (90.0, 98.0),
	'nw': (-150.0, -50.0),
	'sw': (-150.0, 50.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung) – die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
	('food_stall', -110.0, 49.0, 0),
	('argument', 40.0, -31.0, 180),
	('boombox', 80.0, 98.0, 0),
]

# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (-150.0, -65.0), (-148.0, -15.0)),
	('tunnel', (-150.0, 15.0), (-155.0, 65.0)),
	('tunnel', (28.0, -65.0), (31.0, -15.0)),
	('kiosk', (-156.0, -51.4), 0, (-150.0, -65.0)),
	('bridge', (107.0, -15.0), (134.0, -15.0), 3),
	('bridge', (54.0, -65.0), (54.0, -100.0), 3),
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
