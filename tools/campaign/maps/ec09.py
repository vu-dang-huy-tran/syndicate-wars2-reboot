# EC09 – TOKYO · SHIBA PLAZA (12:00) – HANDGEBAUTE KARTE.
# Kein Raster: ein Stern. In der Mitte der achteckige Ringplatz, auf dem die Neun im Kreis stehen; acht Straßen laufen
# strahlenförmig hinaus (vier gerade, vier diagonal) – aus vier Enden kommen die Angreifer. Im Norden der Tempel
# Zojo-ji mit dem Sanmon-Tor und der Pagode, im Nordwesten der Funkturm (Gittermasten wie der Tokyo Tower), im Südwesten
# der Shiba-Park unter Bäumen, im Südosten die Scramble-Kreuzung unter LED-Wänden, dazwischen Bürotürme und
# Hochhausscheiben – 8 bis 22 Etagen, von denen die Miliz-Spinne herunterkommt.
SIZE = 360.0
GROUND = 'concrete'
DUSK = 0.55   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
NODES = {
	'O_E': (55.0, 0),
	'O_SE': (38.9, 38.9),
	'O_S': (0, 55.0),
	'O_SW': (-38.9, 38.9),
	'O_W': (-55.0, 0),
	'O_NW': (-38.9, -38.9),
	'O_N': (0, -55.0),
	'O_NE': (38.9, -38.9),
	'X_N': (0, -180),
	'X_S': (0, 180),
	'X_E': (180, 0),
	'X_W': (-180, 0),
	'X_NE': (175, -175),
	'X_SE': (175, 175),
	'X_SW': (-175, 175),
	'X_NW': (-175, -175),
	'SC': (110, 110),
	'SC_E': (180, 110),
	'SC_S': (110, 180),
}
ROADS = [
	('O_E', 'O_SE', 'street', []),
	('O_SE', 'O_S', 'street', []),
	('O_S', 'O_SW', 'street', []),
	('O_SW', 'O_W', 'street', []),
	('O_W', 'O_NW', 'street', []),
	('O_NW', 'O_N', 'street', []),
	('O_N', 'O_NE', 'street', []),
	('O_NE', 'O_E', 'street', []),
	('O_N', 'X_N', 'avenue', []),
	('O_S', 'X_S', 'avenue', []),
	('O_E', 'X_E', 'street', []),
	('O_W', 'X_W', 'street', []),
	('O_NE', 'X_NE', 'street', []),
	('O_NW', 'X_NW', 'street', []),
	('O_SW', 'X_SW', 'street', []),
	('O_SE', 'SC', 'street', []),
	('SC', 'X_SE', 'street', []),
	('SC', 'SC_E', 'street', []),
	('SC', 'SC_S', 'street', []),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('temple', -48.0, -130.0, 34, 18, 2, 0, 'tempel', '', ''),
	('', 30.0, -95.0, 22, 20, 18, 3, 'finanz', '', ''),
	('', 30.0, -130.0, 20, 20, 22, 3, 'finanz', '', ''),
	('', 60.0, -150.0, 18, 18, 14, 2, 'finanz', '', ''),
	('', 30.0, -162.0, 18, 14, 10, 3, 'finanz', 'nudelbar', ''),
	('', 115.0, -35.0, 24, 18, 16, 0, 'finanz', '', ''),
	('', 150.0, -35.0, 22, 18, 12, 0, 'finanz', '', ''),
	('', 150.0, -75.0, 18, 18, 20, 2, 'finanz', '', ''),
	('', 120.0, -80.0, 16, 16, 9, 1, 'zentrum', 'arkade', ''),
	('', 115.0, 35.0, 24, 18, 12, 2, 'finanz', '', ''),
	('', 155.0, 35.0, 20, 18, 15, 2, 'finanz', '', ''),
	('', 160.0, 72.0, 18, 14, 8, 2, 'zentrum', 'nudelbar', ''),
	('', 35.0, 115.0, 20, 22, 14, 1, 'zentrum', '', ''),
	('', 35.0, 155.0, 20, 22, 10, 1, 'vergnuegen', 'arkade', ''),
	('', 75.0, 160.0, 18, 14, 8, 2, 'vergnuegen', 'nudelbar', ''),
	('', 150.0, 85.0, 14, 12, 6, 0, 'vergnuegen', 'pfandhaus', ''),
	('', -95.0, -40.0, 26, 18, 16, 0, 'finanz', '', ''),
	('', -150.0, -100.0, 20, 18, 12, 1, 'finanz', '', ''),
	('', -95.0, -162.0, 18, 14, 10, 2, 'zentrum', '', ''),
	('', -120.0, 40.0, 22, 16, 10, 0, 'wohnen', '', ''),
	('', -35.0, 150.0, 18, 18, 9, 3, 'wohnen', '', ''),
	('', -30.0, 110.0, 18, 18, 12, 3, 'wohnen', 'nudelbar', ''),
	('', -30.0, -80.0, 20, 20, 15, 1, 'finanz', '', ''),
	('', -160.0, -30.0, 18, 18, 11, 0, 'finanz', '', ''),
	('', 110.0, 70.0, 20, 20, 13, 3, 'finanz', '', ''),
	('', 60.0, 120.0, 20, 20, 16, 1, 'finanz', '', ''),
	('', 60.0, -110.0, 20, 20, 19, 3, 'finanz', '', ''),
	('', 82.0, -30.0, 14, 14, 7, 0, 'zentrum', 'nudelbar', ''),
	('', 170.0, -120.0, 16, 16, 10, 3, 'finanz', '', ''),
	('', -60.0, -165.0, 16, 12, 6, 2, 'tempel', '', ''),
]
WATER = [
	[(-4, -4), (4, -4), (4, 4), (-4, 4)],
	[(-150, 50), (-125, 45), (-115, 60), (-135, 75), (-155, 68)],
]
GRASS = [
	[(-172, 14), (-31, 14), (-172, 155)],
	[(-15, 32), (-15, 175), (-158, 175)],
	[(-30, -30), (30, -30), (30, 30), (-30, 30)],
	[(-80, -105), (-15, -105), (-15, -95), (-80, -95)],
]
FACES = [(-149.0, 63.0, 'ground')]   # Wasserflächen als "ground": kein Pflaster, keine Platzlaternen im Fluss
TERRAIN = [
	('hill', -120, 130, 3.5, 45.0),
]
# (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	('swo_0201', -48, -100, 0, True),
	('swo_0089', -88, -128, 0, True),
	('swo_0548', -15, -150, 0, True),
	('swo_0084', -62, -104, 0, True),
	('swo_0084', -34, -104, 0, True),
	('swo_0196', -137, -62, 0, True),
	('swo_0196', -123, -62, 0, True),
	('swo_0241', -137, -48, 0, True),
	('swo_0241', -123, -48, 0, True),
	('swo_1411', -130, -55, 0, True),
	('swo_0145', -22, -22, 0, True),
	('swo_0145', 22, -22, 0, True),
	('swo_0145', -22, 22, 0, True),
	('swo_0145', 22, 22, 0, True),
	('swo_0426', -14, 26, 0, True),
	('swo_0426', 14, 26, 0, True),
	('swo_0426', -14, -26, 0, True),
	('swo_0426', 14, -26, 0, True),
	('swo_0124', 95, 128, 0, True),
	('swo_0202', 128, 92, 90, True),
	('swo_0270', 90, 95, 45, True),
	('swo_0532', -150, 95, 0, True),
	('swo_0118', -60, 125, 0, True),
	('swo_0423', 40, 18, 90, False),
	('swo_0446', -40, -16, 90, False),
	('swo_0419', 18, -42, 0, False),
]
# (Art, x, z, Drehung)
PROPS = [
	('planter', -160, 70, 0),
	('planter', -140, 65, 0),
	('planter', -120, 70, 0),
	('planter', -100, 68, 0),
	('planter', -165, 100, 0),
	('planter', -150, 110, 0),
	('planter', -160, 135, 0),
	('planter', -120, 160, 0),
	('planter', -95, 155, 0),
	('planter', -75, 150, 0),
	('planter', -55, 150, 0),
	('planter', -40, 165, 0),
	('planter', -90, 140, 0),
	('planter', -130, 145, 0),
	('planter', -75, 90, 0),
	('planter', -18, -18, 0),
	('planter', 18, -18, 0),
	('planter', 18, 18, 0),
	('planter', -24, 0, 0),
	('planter', 24, 0, 0),
	('planter', 0, -24, 0),
	('planter', 0, 24, 0),
	('planter', -75, -100, 0),
	('planter', -20, -100, 0),
	('planter', -80, -150, 0),
	('planter', -15, -125, 0),
	('planter', -12, -80, 0),
	('planter', 12, -80, 0),
	('planter', -12, 80, 0),
	('planter', 12, 80, 0),
	('planter', 80, -12, 0),
	('planter', 80, 12, 0),
	('planter', -80, -12, 0),
	('planter', -80, 12, 0),
	('street_light', -30, 0, 0),
	('street_light', 30, 0, 0),
	('street_light', 0, -30, 0),
	('street_light', 0, 30, 0),
	('bench', -10, 12, 0),
	('bench', 10, -12, 180),
	('vending', 45, 40, 0),
	('vending', -45, -40, 0),
	('ad_column', 60, 20, 0),
	('ad_column', -60, -20, 0),
	('bin', 100, 100, 0),
	('bag', 102, 101, 0),
	('bench', -130, 95, 0),
	('bench', -110, 140, 90),
	('street_light', -150, 90, 0),
	('street_light', -80, 130, 0),
]
POINTS = {
	'plaza': (0, 0),
	'agents': (0, 14),
	'transport': (-30, 40),
	'w_nw': (-165, -165),
	'w_ne': (165, -165),
	'w_se': (165, 165),
	'w_sw': (-165, 165),
	'spider_a': (150, -60),
	'spider_b': (60, -60),
	'spider_c': (40, 40),
	'temple': (-48, -110),
	'tower': (-130, -55),
	'park': (-120, 120),
	'scramble': (110, 110),
}


# STRASSENSZENEN (2026-10-28, Nutzer: „Stadt nicht lebendig genug“): (Art, x, z, Blickrichtung) – von Hand gewählt,
# die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
	('food_stall', 88.0, -7.9, 180),
	('fire_barrel', -132.0, 7.9, 0),
	('argument', 143.0, 102.1, 180),
	('preacher', -72.2, -83.4, 225),
	('boombox', 12.3, 110.0, 90),
]


# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (30.0, -95.0), (-30.0, -80.0)),
	('tunnel', (115.0, 35.0), (115.0, -35.0)),
	('tunnel', (35.0, 115.0), (-30.0, 110.0)),
	('kiosk', (121.0, 22.4), 180, (115.0, 35.0)),
	('bridge', (30.0, -95.0), (30.0, -130.0), 3),
	('bridge', (35.0, 115.0), (35.0, 155.0), 3),
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
