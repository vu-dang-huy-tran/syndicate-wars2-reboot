# CH19 – BAIKONUR · STARTKOMPLEX 7 (23:00) – HANDGEBAUTE KARTE.
# Kasachische Steppe. Von Westen führt die Werksstraße am Kontrollpunkt vorbei; die Schiene für den Aufrichter läuft parallel
# zur Startrampe. Im Norden die Kaserne der Miliz mit Depot und Fahrzeughalle hinter Zaun. Im Osten der Startplatz: Shuttle
# am Startturm, Blitzableitermasten an den Ecken, davor der Flammengraben, Geschütze am Rand. Südöstlich der Kontrollturm,
# daneben das Tanklager. Rundherum nur Erde, Gras, Strommasten.
SIZE = 340.0
GROUND = 'dirt'
DUSK = 0.15   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
NODES = {
	'W': (-170, 60),
	'CP': (-110, 60),
	'J1': (-60, 60),
	'J2': (30, 60),
	'CT': (110, 60),
	'E': (170, 60),
	'BR': (-60, -60),
	'PAD': (30, -20),
	'TANK': (110, 140),
}
ROADS = [
	('W', 'CP', 'street', [], {'cross': [0, 0]}),
	('CP', 'J1', 'street', [], {'cross': [0, 0]}),
	('J1', 'J2', 'street', [], {'cross': [0, 0]}),
	('J2', 'CT', 'street', [], {'cross': [0, 0]}),
	('CT', 'E', 'street', [], {'cross': [0, 0]}),
	('J1', 'BR', 'lane', [(-64, 0)], {'cross': [0, 0], 'marks': False}),
	('J2', 'PAD', 'street', [], {'cross': [0, 0]}),
	('CT', 'TANK', 'lane', [(116, 100)], {'cross': [0, 0], 'marks': False}),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('barracks', -82.0, -80.0, 24, 16, 2, 1, 'industrie', '', 'militia'),
	('', -100.0, -40.0, 18, 12, 1, 1, 'industrie', '', ''),
	('', -110.0, -120.0, 22, 14, 2, 0, 'industrie', '', ''),
	('control', 110.0, 38.0, 18, 14, 3, 2, 'industrie', '', ''),
	('', -110.0, 80.0, 10, 8, 1, 2, 'industrie', '', ''),
	('', 30.0, 85.0, 26, 16, 2, 2, 'industrie', '', ''),
	('', -130.0, 0.0, 30, 22, 4, 1, 'industrie', '', ''),
]
WATER = [
]
GRASS = [
	[(-170, 100), (-120, 95), (-120, 170), (-170, 170)],
	[(40, 110), (90, 115), (80, 170), (30, 165)],
	[(150, -170), (170, -170), (170, -60), (140, -80)],
	[(-40, -170), (0, -165), (-10, -120), (-45, -130)],
]
FACES = [(80, -60, 'paved'), (-80, -80, 'ground'), (110, 120, 'ground')]
TERRAIN = [
	('cut', 60, -115, 120, -100, 6.0),
	('hill', -20, -150, 4.0, 40.0),
	('hill', 160, 150, 3.0, 35.0),
]
# (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	('swo_0164', -120.5, -132.0, 0, False),
	('swo_0164', -111.5, -132.0, 0, False),
	('swo_0164', -102.5, -132.0, 0, False),
	('swo_0164', -93.5, -132.0, 0, False),
	('swo_0164', -84.5, -132.0, 0, False),
	('swo_0164', -75.5, -132.0, 0, False),
	('swo_0164', -125.0, -127.5, 90, False),
	('swo_0164', -125.0, -118.5, 90, False),
	('swo_0164', -125.0, -109.5, 90, False),
	('swo_0164', -125.0, -100.5, 90, False),
	('swo_0164', -125.0, -91.5, 90, False),
	('swo_0164', -125.0, -82.5, 90, False),
	('swo_0164', -125.0, -73.5, 90, False),
	('swo_0164', -125.0, -64.5, 90, False),
	('swo_0164', -125.0, -55.5, 90, False),
	('swo_0164', -125.0, -46.5, 90, False),
	('swo_0386', 100, -62, 90, False),
	('swo_0196', 60, -95, 0, True),
	('swo_0196', 120, -95, 0, True),
	('swo_0196', 60, -25, 0, True),
	('swo_0196', 120, -25, 0, True),
	('swo_0049', -100.0, -10.0, 0, True),
	('swo_0049', -70.0, -10.0, 0, True),
	('swo_0049', -40.0, -10.0, 0, True),
	('swo_0049', -10.0, -10.0, 0, True),
	('swo_0049', 20.0, -10.0, 0, True),
	('swo_0049', 50.0, -10.0, 0, True),
	('swo_0024', 100, 150, 0, False),
	('swo_0024', 120, 150, 0, False),
	('swo_0136', 140, 140, 0, False),
	('swo_0024', 100, 165, 0, False),
	('swo_0859', 130, 30, 0, False),
	('swo_0115', -30, 130, 0, False),
	('swo_0115', 60, 140, 0, False),
	('swo_0502', -100, -60, 0, False),
	('swo_0503', -96, -58, 0, False),
	('swo_0502', -104, -56, 0, False),
]
# (Art, x, z, Drehung)
PROPS = [
	('street_light', -110, 52, 0),
	('street_light', 30, 52, 0),
	('street_light', 110, 52, 0),
	('street_light', 30, -12, 0),
	('crate', 40, -20, 0),
	('crate', 42, -22, 0),
	('crate', 20, -22, 0),
	('steam_vent', 80, -100, 0),
]
POINTS = {
	'start': (-160.0, 68.0),
	'pad': (85.0, -60.0),
	'shuttle_zone': (85.0, -40.0),
	'turret_a': (55.0, -45.0),
	'turret_b': (125.0, -45.0),
	'spider': (40.0, -110.0),
	'spider_b': (140.0, -110.0),
	'spider_c': (140.0, -10.0),
	'flyer': (150.0, 140.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung) – die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
]


# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	# Versorgungstunnel Depot -> Lagerschuppen, gerade unter der Steppe (schräge Paare wurden abgelehnt: Öffnung am Wandrand)
	('tunnel', (-110.0, -120.0), (-100.0, -40.0)),
	('cellar', (-110.0, -120.0), 1),
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
