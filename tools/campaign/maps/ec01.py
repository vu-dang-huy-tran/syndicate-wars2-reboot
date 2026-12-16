# EC01 – NEW YORK · SECTOR 17 (Finanzviertel, Nacht, Regen) – HANDGEBAUTE KARTE.
# Commerce Avenue (16 m) mit Bürotürmen als Westrand; der schräge Broadway schneidet den Sector Square (Obelisk, Videowände)
# und das Flatiron-Dreieck ab; Rector Park; Voss' Unterschlupf in der stillen Ash Lane; Uferpromenade am East River mit Kai und
# Steg (Abholpunkt). Jeder Wert ist von Hand gesetzt.
# VERKLEINERT 2026-10-28 (Nutzer: „mach die Stadt etwas kleiner, aber mehr Menschen“): Pearl Alley mit Vergnügungs- und
# Slumreihen im Westen und die zwei Zentrumsreihen samt 17th-Querstraße im Norden sind weg, die Avenue läuft jetzt von CA1
# bis ganz in den Süden durch (der Startpunkt lag schon an ihr). Rund 350 x 350 m statt 420 x 462 m.
SIZE = 420.0
GROUND = "concrete"
NODES = {
	'CA1': (-100, -110),
	'CA2': (-100, -20),
	'CA3': (-100, 70),
	'CA_S': (-100, 200),
	'M1': (20, -110),
	'M2': (20, -20),
	'M3': (20, 70),
	'M_D': (20, 150),
	'M_S': (20, 200),
	'AL2': (85, -20),
	'AL3': (85, 70),
	'E1': (140, -110),
	'E2': (140, -20),
	'E3': (140, 70),
	'E_D': (140, 150),
	'E_S': (140, 200),
}
ROADS = [
	('CA1', 'CA2', 'avenue', []),
	('CA2', 'CA3', 'avenue', []),
	('CA3', 'CA_S', 'avenue', []),
	('CA3', 'M3', 'street', []),
	('M3', 'AL3', 'street', []),
	('AL3', 'E3', 'street', []),
	('CA1', 'M1', 'street', []),
	('M1', 'E1', 'street', []),
	('CA2', 'M1', 'street', [(-72, -38), (-40, -62), (-8, -90)]),
	('CA2', 'M2', 'street', []),
	('M2', 'AL2', 'street', []),
	('AL2', 'E2', 'street', []),
	('M1', 'M2', 'street', []),
	('M2', 'M3', 'street', []),
	('M3', 'M_D', 'street', []),
	('M_D', 'M_S', 'street', []),
	('M_D', 'E_D', 'lane', []),
	('AL2', 'AL3', 'alley', []),
	('E1', 'E2', 'promenade', []),
	('E2', 'E3', 'promenade', []),
	('E3', 'E_D', 'promenade', []),
	('E_D', 'E_S', 'promenade', []),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('', -123.5, -120.0, 18, 16, 11, 1, 'finanz', '', ''),
	('', -125.5, -99.0, 20, 20, 16, 1, 'finanz', '', ''),
	('', -123.5, -80.0, 14, 16, 8, 1, 'finanz', '', ''),
	('', -125.5, -56.0, 26, 20, 20, 1, 'finanz', '', ''),
	('', -124.5, -32.0, 18, 18, 12, 1, 'finanz', '', ''),
	('', -125.5, -10.0, 22, 20, 15, 1, 'finanz', '', ''),
	('', -123.5, 12.0, 16, 16, 10, 1, 'finanz', '', ''),
	('', -124.5, 32.0, 20, 18, 13, 1, 'finanz', '', ''),
	('', -125.5, 90.5, 20, 20, 12, 1, 'finanz', '', ''),
	('', -124.5, 111.5, 18, 18, 10, 1, 'finanz', '', ''),
	('', -125.5, 134.5, 24, 20, 14, 1, 'finanz', '', ''),
	('', -123.5, 157.5, 16, 16, 8, 1, 'finanz', '', ''),
	('', -124.5, 178.5, 22, 18, 11, 1, 'finanz', '', ''),
	('', -74.5, -130.5, 20, 20, 16, 0, 'finanz', '', ''),
	('', -53.5, -129.5, 18, 18, 12, 0, 'finanz', '', ''),
	('', -30.5, -131.5, 24, 22, 19, 0, 'finanz', '', ''),
	('', -7.5, -129.5, 16, 18, 10, 0, 'finanz', '', ''),
	('', 13.5, -130.5, 22, 20, 14, 0, 'finanz', '', ''),
	('', 35.5, -129.5, 18, 18, 11, 0, 'finanz', '', ''),
	('', 60.5, -131.5, 26, 22, 20, 0, 'finanz', '', ''),
	('', 85.5, -130.5, 20, 20, 13, 0, 'finanz', '', ''),
	('', 105.5, -129.5, 16, 18, 9, 0, 'finanz', '', ''),
	('', -33.0, -36.5, 18, 12, 10, 0, 'finanz', '', ''),
	('', -14.0, -36.5, 16, 12, 8, 0, 'finanz', '', ''),
	('', 3.0, -37.5, 14, 14, 22, 0, 'finanz', '', ''),
	('', 2.5, -71.0, 14, 14, 12, 1, 'finanz', '', ''),
	('', 2.5, -55.0, 14, 14, 15, 1, 'finanz', '', ''),
	('', -74.5, 1.5, 22, 20, 14, 3, 'finanz', '', ''),
	('', -75.5, 24.5, 20, 18, 12, 3, 'finanz', '', ''),
	('', -74.5, 47.5, 22, 20, 16, 3, 'finanz', '', ''),
	('', -53.5, -1.5, 18, 16, 10, 2, 'finanz', '', ''),
	('', -31.5, -0.5, 22, 18, 13, 2, 'finanz', '', ''),
	('', -10.5, -1.5, 16, 16, 9, 2, 'finanz', '', ''),
	('', 4.5, -2.5, 10, 14, 6, 2, 'finanz', '', ''),
	('', -52.5, 51.5, 20, 16, 11, 0, 'zentrum', '', ''),
	('', -31.5, 50.5, 18, 18, 9, 0, 'zentrum', '', ''),
	('', -13.5, 51.5, 14, 16, 7, 0, 'zentrum', '', ''),
	('', 2.5, 52.5, 14, 14, 6, 0, 'zentrum', '', ''),
	('', 1.5, 17.0, 14, 16, 8, 1, 'zentrum', '', ''),
	('', 1.5, 33.0, 14, 16, 7, 1, 'zentrum', '', ''),
	('', 40.5, -90.5, 20, 18, 12, 2, 'finanz', '', ''),
	('', 64.5, -89.5, 24, 20, 15, 2, 'finanz', '', ''),
	('', 87.5, -90.5, 18, 18, 10, 2, 'finanz', '', ''),
	('', 109.5, -90.5, 22, 18, 13, 2, 'finanz', '', ''),
	('', 39.5, -38.5, 18, 16, 9, 0, 'zentrum', '', ''),
	('', 60.5, -38.5, 20, 16, 11, 0, 'zentrum', '', ''),
	('', 80.5, -38.5, 16, 16, 8, 0, 'zentrum', '', ''),
	('', 101.5, -38.5, 22, 16, 12, 0, 'zentrum', '', ''),
	('', 121.5, -37.5, 14, 14, 7, 0, 'zentrum', '', ''),
	('', 37.5, -72.0, 14, 14, 9, 3, 'zentrum', '', ''),
	('', 37.5, -55.0, 16, 14, 10, 3, 'zentrum', '', ''),
	('', 123.5, -71.0, 16, 12, 8, 1, 'zentrum', '', ''),
	('', 98.0, 2.0, 20, 14, 5, 3, 'wohnen', '', ''),
	('', 98.0, 47.0, 20, 14, 4, 3, 'wohnen', '', ''),
	('', 123.5, 0.0, 16, 12, 6, 1, 'zentrum', '', ''),
	('', 123.5, 20.0, 20, 12, 7, 1, 'zentrum', '', ''),
	('', 123.5, 40.0, 16, 12, 5, 1, 'zentrum', '', ''),
	('', 123.5, 55.0, 10, 12, 4, 1, 'zentrum', '', ''),
	('', 38.5, 87.5, 16, 14, 6, 2, 'wohnen', '', ''),
	('', 58.5, 88.5, 20, 16, 8, 2, 'wohnen', '', ''),
	('', 77.5, 87.5, 14, 14, 5, 2, 'wohnen', '', ''),
	('', 95.5, 87.5, 18, 14, 7, 2, 'wohnen', '', ''),
	('', 117.5, 88.5, 22, 16, 9, 2, 'wohnen', '', ''),
	('', 123.5, 109.0, 18, 12, 6, 1, 'wohnen', '', ''),
	('', 123.5, 127.0, 14, 12, 5, 1, 'wohnen', '', ''),
	('', 123.5, 168.0, 20, 12, 7, 1, 'wohnen', '', ''),
	('', 123.5, 188.0, 16, 12, 6, 1, 'wohnen', '', ''),
	('', 37.5, 108.0, 16, 14, 6, 3, 'wohnen', '', ''),
	('', 37.5, 126.0, 16, 14, 7, 3, 'wohnen', '', ''),
	('', 37.5, 167.0, 18, 14, 7, 3, 'wohnen', '', ''),
	('', 38.5, 188.0, 20, 16, 8, 3, 'wohnen', '', ''),
	('', 52.5, 136.5, 12, 12, 4, 0, 'wohnen', '', ''),
	('', 65.0, 136.5, 10, 12, 3, 0, 'wohnen', 'nudelbar', ''),
	('', 78.5, 136.5, 14, 12, 5, 0, 'wohnen', '', ''),
	('', 93.0, 136.5, 12, 12, 4, 0, 'wohnen', '', ''),
	('', 107.5, 136.5, 14, 12, 6, 0, 'wohnen', '', ''),
	('', 53.5, 164.5, 14, 14, 4, 2, 'wohnen', '', ''),
	('', 68.0, 164.5, 12, 14, 3, 2, 'wohnen', '', ''),
	('', 83.5, 164.5, 16, 14, 5, 2, 'wohnen', 'pfandhaus', ''),
	('', 98.0, 164.5, 10, 14, 3, 2, 'wohnen', '', ''),
	('', 110.0, 164.5, 11, 14, 4, 2, 'wohnen', '', ''),
	('', -75.5, 90.5, 20, 18, 12, 3, 'finanz', '', ''),
	('', -74.5, 113.5, 22, 20, 14, 3, 'finanz', '', ''),
	('', -75.5, 135.5, 18, 18, 10, 3, 'finanz', '', ''),
	('', -74.5, 158.5, 24, 20, 15, 3, 'finanz', '', ''),
	('', -76.5, 180.5, 16, 16, 9, 3, 'finanz', '', ''),
	('', -53.5, 88.5, 18, 16, 9, 2, 'zentrum', '', ''),
	('', -32.5, 88.5, 20, 16, 10, 2, 'zentrum', '', ''),
	('', -13.5, 87.5, 14, 14, 7, 2, 'zentrum', '', ''),
	('', 2.5, 87.5, 14, 14, 6, 2, 'zentrum', '', ''),
	('', 2.5, 107.0, 14, 14, 7, 1, 'zentrum', '', ''),
	('', 2.5, 125.0, 18, 14, 9, 1, 'zentrum', '', ''),
	('', 2.5, 144.0, 16, 14, 8, 1, 'zentrum', '', ''),
	('', 1.5, 164.0, 20, 16, 10, 1, 'zentrum', '', ''),
	('', 2.5, 183.0, 14, 14, 6, 1, 'zentrum', '', ''),
	('', -124.5, 52.0, 18, 18, 11, 1, 'finanz', '', ''),                     # Lücke der früheren Querstraße zur Pearl Alley
	('', -125.5, 71.0, 18, 20, 9, 1, 'finanz', '', ''),
	('', -100.0, -133.0, 26, 16, 14, 0, 'finanz', '', ''),                    # schließt die Avenue im Norden ab (Blick von CA1)
	('safe', 99.0, 25.0, 18, 16, 4, 3, 'wohnen', '', ''),
]

# ---------------------------------------------------------------- Wasser, Rasen, Flächen
WATER = [
	[(152, -150), (200, -150), (200, 200), (152, 200)],                       # East River
	[(48, 23), (62, 23), (67, 28), (67, 36), (62, 41), (48, 41), (43, 36), (43, 28)],   # Teich im Rector Park
]
GRASS = [
	[(33, -7), (77, -7), (77, 57), (33, 57)],                                 # Rector Park
	[(-62, 102), (-12, 102), (-12, 150), (-62, 150)],                          # Hinterhof-Grün südlich der Harbor St
]
FACES = [(55, 25, 'grass'), (158.0, -122.0, 'ground'), (158.0, -86.0, 'ground'), (158.0, -50.0, 'ground'), (158.0, -14.0, 'ground'), (158.0, 22.0, 'ground'), (158.0, 58.0, 'ground'), (158.0, 94.0, 'ground'), (158.0, 130.0, 'ground'), (158.0, 166.0, 'ground'), (170.0, -122.0, 'ground'), (170.0, -86.0, 'ground'), (170.0, -50.0, 'ground'), (170.0, -14.0, 'ground'), (170.0, 22.0, 'ground'), (170.0, 58.0, 'ground'), (170.0, 94.0, 'ground'), (170.0, 130.0, 'ground'), (170.0, 166.0, 'ground'), (182.0, -122.0, 'ground'), (182.0, -86.0, 'ground'), (182.0, -50.0, 'ground'), (182.0, -14.0, 'ground'), (182.0, 22.0, 'ground'), (182.0, 58.0, 'ground'), (182.0, 94.0, 'ground'), (182.0, 130.0, 'ground'), (182.0, 166.0, 'ground'), (194.0, -122.0, 'ground'), (194.0, -86.0, 'ground'), (194.0, -50.0, 'ground'), (194.0, -14.0, 'ground'), (194.0, 22.0, 'ground'), (194.0, 58.0, 'ground'), (194.0, 94.0, 'ground'), (194.0, 130.0, 'ground'), (194.0, 166.0, 'ground'), (49.0, 29.0, 'ground')]   # Wasserflächen als "ground": kein Pflaster, keine Platzlaternen im Fluss
TERRAIN = []                                                                  # Manhattan: flach

# ---------------------------------------------------------------- Original-Objekte (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	# Sector Square: Obelisk, Videowände
	('swo_0118', -60, -84, 30, False), # die Statue mit der roten Kugel – Mittelstück des Platzes
	('swo_1200', -84, -100, 0, False), # Obelisk an der Ecke Avenue / 17th
	('swo_0297', -76, -97, 0, False),
	('swo_0841', -80, -58, 90, False),
	('swo_0053', -42, -97, 0, False),
	# Rector Park: Statue in der Mitte
	('swo_0020', 55, 8, 180, False),
	# Steg am Abholpunkt, Kisten am Kai
	('swo_1349', 160, 150, 0, True), ('swo_1349', 173.5, 150, 0, True),
	('swo_0502', 151, 162, 0, False), ('swo_0503', 151, 165, 90, False), ('swo_0502', 153, 137, 0, False),
	# Nordhof hinter den Türmen der 17th: Wassertank, Lüftung
	# Container-Depot im Hof südlich der Harbor St
	('swo_0502', 58, 110, 0, False), ('swo_0503', 61, 110, 0, False), ('swo_0502', 64, 110, 0, False),
	('swo_0503', 58, 114, 0, False), ('swo_0502', 61, 114, 0, False), ('swo_0024', 92, 113, 0, False),
	('swo_0501', 76, 120, 0, False), ('swo_0501', 78.5, 120, 0, False),
	# Hof von Block C: Skulptur
	('swo_0082', -24, 26, 0, False),
]

# ---------------------------------------------------------------- Requisiten (Art, x, z, Drehung)
PROPS = [
	# Sector Square
	('bench', -56, -72, 0), ('bench', -68, -72, 0), ('planter', -50, -92, 0), ('planter', -74, -76, 0),
	('planter', -86, -84, 0), ('planter', -44, -80, 0), ('street_light', -86, -102, 0), ('street_light', -30, -100, 0),
	('ad_column', -88, -40, 0), ('steam_vent', -64, -100, 0),
	# Commerce Avenue: Bäume auf beiden Gehwegen
	('planter', -111, -60, 0), ('planter', -111, 10, 0),
	('planter', -111, 40, 0), ('planter', -111, 110, 0), ('planter', -111, 150, 0),
	('planter', -89, 20, 0), ('planter', -89, 50, 0), ('planter', -89, 120, 0), ('planter', -89, 160, 0),
	('ad_column', -89, 100, 0), ('vending', -112, 75, 90),
	# Pearl Alley: Müll, Automaten, Dampf
	# Rector Park
	('planter', 38, -2, 0), ('planter', 48, -2, 0), ('planter', 62, -2, 0), ('planter', 72, -2, 0),
	('planter', 38, 52, 0), ('planter', 48, 52, 0), ('planter', 62, 52, 0), ('planter', 72, 52, 0),
	('planter', 36, 15, 0), ('planter', 36, 42, 0), ('planter', 74, 15, 0), ('planter', 74, 42, 0),
	('bench', 55, 19, 0), ('bench', 55, 45, 180), ('bench', 39, 32, 90), ('bench', 71, 32, 270),
	('street_light', 45, 8, 0), ('street_light', 65, 8, 0), ('street_light', 45, 50, 0), ('street_light', 65, 50, 0),
	# Ash Lane: dunkle Gasse
	('bin', 89, -5, 0), ('bag', 89, -2, 0), ('crate', 81, 62, 0),
	# Uferpromenade: Laternen, Poller, Bänke am Kai
	('street_light', 150, -140, 0), ('street_light', 150, -100, 0),
	('street_light', 150, -60, 0), ('street_light', 150, -20, 0), ('street_light', 150, 20, 0),
	('street_light', 150, 60, 0), ('street_light', 150, 100, 0), ('street_light', 150, 180, 0),
	('bollard', 151, -120, 0), ('bollard', 151, -80, 0), ('bollard', 151, -40, 0),
	('bollard', 151, 0, 0), ('bollard', 151, 40, 0), ('bollard', 151, 80, 0), ('bollard', 151, 120, 0),
	('bench', 147, -130, 90), ('bench', 147, -70, 90), ('bench', 147, 30, 90), ('bench', 147, 110, 90),
	# Höfe
	('crate', 84, 122, 0), ('bench', -40, 125, 0), ('planter', -50, 112, 0),
	('planter', -22, 140, 0),
]

# ---------------------------------------------------------------- Benannte Stellen der Mission
POINTS = {
	"start": (-88.5, 186),        # Avenue, Ostgehweg ganz im Süden – der Trupp steigt hier aus
	"extract": (150, 150),        # Kai am Steg
	"square": (-62, -76),         # Sector Square
	"park": (55, 32),
	"quay_a": (147, 30), "quay_b": (147, 110),
}



# STRASSENSZENEN (2026-10-28, Nutzer: „Stadt nicht lebendig genug“): (Art, x, z, Blickrichtung) – von Hand gewählt,
# die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
	('food_stall', -59.4, -57.4, 217),
	('preacher', 53.0, -12.1, 90),
	('fire_barrel', 147.1, 35.0, 90),
	('boombox', -67.0, 77.9, 0),
	('argument', 53.0, 77.9, 0),
]

# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (123.5, 127.0), (123.5, 168.0)),
	('tunnel', (123.5, 55.0), (117.5, 88.5)),
	('tunnel', (121.5, -37.5), (123.5, 0.0)),
	('kiosk', (133.1, 132.5), 90, (123.5, 127.0)),
	('bridge', (98.0, 47.0), (123.5, 40.0), 3),
	('bridge', (107.5, 136.5), (110.0, 164.5), 3),
]


def data():
	return {"size": SIZE, "ground": GROUND, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
