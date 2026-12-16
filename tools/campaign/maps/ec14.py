# EC14 / CH14 – REYKJAVÍK · COGNITIVE CONTROL CORE (16:10, Polarabend) – HANDGEBAUTE KARTE.
# Am Stadtrand von Reykjavík: im Westen eine Siedlung bunter Wellblechhäuser an der Hauptstraße und der Kirkjuvegur, im
# Norden die Bucht (Faxaflói). Die Straße windet sich über die Lavafelder auf eine Kuppe – dort steht C3, das Cognitive
# Control Core: ein flacher Betonbau hinter Zaun, Vorplatz mit Terminals und Druckschott, Radarschüsseln, Wachhaus, Halle.
# Östlich das Geothermiekraftwerk mit Tanks und Bohrtürmen, im Südosten das kleine Flugfeld mit Piste und Abfertigung.
# Ein Feldweg schließt im Süden den Kreis zurück zur Siedlung.
SIZE = 340.0
GROUND = 'dirt'
DUSK = 0.55   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang
NODES = {
	'W': (-170, 40),
	'TW': (-145, 40),
	'TC': (-110, 40),
	'TN': (-110, -40),
	'TS': (-110, 110),
	'C3J': (10, 15),
	'C3F': (10, -12),
	'GEO': (100, 20),
	'GEON': (100, -62),
	'AIR': (120, 80),
	'RWY_E': (170, 80),
	'FARM': (0, 110),
	'HB': (-110, -98),
	'HB_E': (-50, -100),
}
ROADS = [
	('W', 'TW', 'street', []),
	('TW', 'TC', 'street', []),
	('TN', 'TC', 'street', []),
	('TC', 'TS', 'street', []),
	('HB', 'TN', 'street', []),
	('HB', 'HB_E', 'street', [(-80, -104)]),
	('TC', 'C3J', 'street', [(-70, 38), (-40, 24), (-15, 14)]),
	('C3J', 'C3F', 'lane', []),
	('C3J', 'GEO', 'street', [(45, 22), (75, 16)]),
	('GEO', 'GEON', 'lane', [(104, -20)]),
	('GEO', 'AIR', 'street', [(112, 50)]),
	('AIR', 'RWY_E', 'avenue', [], {'cross': [0, 0], 'marks': True}),
	('C3J', 'FARM', 'lane', [(14, 60)]),
	('FARM', 'TS', 'lane', [(-55, 116)]),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion)
HOUSES = [
	('', -163.5, 25.5, 9, 9, 2, 0, 'wohnen', '', ''),
	('', -153.0, 25.5, 8, 9, 1, 0, 'wohnen', '', ''),
	('', -139.5, 25.5, 13, 9, 2, 0, 'wohnen', 'nudelbar', ''),
	('', -163.0, 54.5, 10, 9, 2, 2, 'wohnen', 'nudelbar', ''),
	('', -152.5, 54.5, 7, 9, 2, 2, 'wohnen', '', ''),
	('', -140.0, 54.5, 12, 9, 1, 2, 'wohnen', 'pfandhaus', ''),
	('', -124.5, -34.0, 8, 9, 1, 1, 'wohnen', '', ''),
	('', -124.5, -22.0, 10, 9, 2, 1, 'wohnen', 'nudelbar', ''),
	('', -124.5, -11.5, 7, 9, 2, 1, 'wohnen', '', ''),
	('', -124.5, -0.5, 9, 9, 1, 1, 'wohnen', 'pfandhaus', ''),
	('', -124.5, 10.5, 9, 9, 2, 1, 'wohnen', '', ''),
	('', -124.5, 22.5, 11.0, 9, 1, 1, 'wohnen', '', ''),
	('', -124.5, 55.5, 7, 9, 2, 1, 'wohnen', '', ''),
	('', -124.5, 66.5, 9, 9, 1, 1, 'wohnen', 'pfandhaus', ''),
	('', -124.5, 77.5, 9, 9, 2, 1, 'wohnen', '', ''),
	('', -124.5, 88.0, 8, 9, 1, 1, 'wohnen', '', ''),
	('', -124.5, 100.5, 11.0, 9, 2, 1, 'wohnen', 'nudelbar', ''),
	('', -95.5, -33.5, 9, 9, 1, 3, 'wohnen', 'pfandhaus', ''),
	('', -95.5, -22.5, 9, 9, 2, 3, 'wohnen', '', ''),
	('', -95.5, -12.0, 8, 9, 1, 3, 'wohnen', '', ''),
	('', -95.5, 0.0, 10, 9, 2, 3, 'wohnen', 'nudelbar', ''),
	('', -95.5, 10.5, 7, 9, 2, 3, 'wohnen', '', ''),
	('', -95.5, 20.5, 7.0, 9, 1, 3, 'wohnen', 'pfandhaus', ''),
	('', -95.5, 62.5, 9, 9, 2, 3, 'wohnen', '', ''),
	('', -95.5, 73.0, 8, 9, 1, 3, 'wohnen', '', ''),
	('', -95.5, 85.0, 10, 9, 2, 3, 'wohnen', 'nudelbar', ''),
	('', -95.5, 96.0, 8.0, 9, 2, 3, 'wohnen', '', ''),
	('c3', 10.0, -45.0, 32, 22, 3, 0, 'regierung', '', '', {'basement': 1}),
	('', -24.0, -6.0, 8, 7, 1, 1, 'regierung', '', ''),
	('', 52.0, -44.0, 26, 18, 2, 3, 'industrie', '', ''),
	('', -32.0, -48.0, 16, 12, 1, 1, 'industrie', '', ''),
	('', 125.0, -40.0, 22, 16, 2, 3, 'industrie', '', ''),
	('', 82.0, -66.0, 14, 10, 1, 1, 'industrie', '', ''),
	('', 145.0, 57.0, 26, 12, 2, 0, 'zentrum', '', ''),
	('', -140.0, -88.0, 18, 12, 2, 0, 'industrie', '', ''),
	('', -82.0, -84.0, 16, 12, 2, 0, 'industrie', '', ''),
	('', -60.0, -84.0, 14, 10, 1, 0, 'industrie', 'nudelbar', ''),
	('', -40.0, 128.0, 12, 9, 2, 2, 'wohnen', '', ''),
	('', 30.0, 126.0, 10, 8, 1, 2, 'wohnen', '', ''),
]
WATER = [
	[(-185, -185), (185, -185), (185, -140), (130, -128), (70, -138), (10, -118), (-50, -132), (-110, -112), (-150, -126), (-185, -118)],
]
GRASS = [
	[(-90, 55), (-30, 50), (-20, 95), (-80, 100)],
	[(-75, -20), (-45, -10), (-50, 20), (-85, 15)],
	[(40, 40), (95, 45), (90, 65), (35, 70)],
	[(60, 95), (100, 100), (95, 140), (50, 135)],
	[(-30, -95), (40, -100), (60, -80), (-10, -75)],
	[(70, -110), (130, -115), (150, -95), (80, -85)],
	[(-165, 70), (-135, 66), (-140, 120), (-170, 125)],
]
FACES = [(10, -18, 'ground'), (110, -40, 'ground'), (-150, -70, 'ground'), (-179.0, -179.0, 'ground'), (-179.0, -143.0, 'ground'), (-167.0, -167.0, 'ground'), (-167.0, -131.0, 'ground'), (-155.0, -155.0, 'ground'), (-143.0, -179.0, 'ground'), (-143.0, -143.0, 'ground'), (-131.0, -167.0, 'ground'), (-131.0, -131.0, 'ground'), (-119.0, -155.0, 'ground'), (-107.0, -179.0, 'ground'), (-107.0, -143.0, 'ground'), (-95.0, -179.0, 'ground'), (-95.0, -143.0, 'ground'), (-83.0, -167.0, 'ground'), (-83.0, -131.0, 'ground'), (-71.0, -155.0, 'ground'), (-59.0, -179.0, 'ground'), (-59.0, -143.0, 'ground'), (-47.0, -155.0, 'ground'), (-35.0, -167.0, 'ground'), (-23.0, -179.0, 'ground'), (-23.0, -143.0, 'ground'), (-11.0, -167.0, 'ground'), (-11.0, -131.0, 'ground'), (1.0, -155.0, 'ground'), (13.0, -179.0, 'ground'), (13.0, -143.0, 'ground'), (25.0, -167.0, 'ground'), (25.0, -131.0, 'ground'), (37.0, -155.0, 'ground'), (49.0, -167.0, 'ground'), (61.0, -179.0, 'ground'), (61.0, -143.0, 'ground'), (73.0, -155.0, 'ground'), (85.0, -167.0, 'ground'), (97.0, -179.0, 'ground'), (97.0, -143.0, 'ground'), (109.0, -155.0, 'ground'), (121.0, -167.0, 'ground'), (133.0, -179.0, 'ground'), (133.0, -143.0, 'ground'), (145.0, -155.0, 'ground'), (157.0, -167.0, 'ground'), (169.0, -179.0, 'ground'), (169.0, -143.0, 'ground')]   # Wasserflächen als "ground": kein Pflaster, keine Platzlaternen im Fluss
TERRAIN = [
	('hill', 10, -45, 5.0, 70.0),
	('hill', -40, 80, 3.0, 40.0),
	('hill', 70, 120, 4.0, 45.0),
	('ridge', 150, -150, 180, 20, 6.0, 30.0),
]
# (Asset, x, z, Drehung, unzerstörbar)
OBJECTS = [
	('swo_0164', -35.5, -64.0, 0, False),
	('swo_0164', -26.5, -64.0, 0, False),
	('swo_0164', -17.5, -64.0, 0, False),
	('swo_0164', -8.5, -64.0, 0, False),
	('swo_0164', 0.5, -64.0, 0, False),
	('swo_0164', 9.5, -64.0, 0, False),
	('swo_0164', 18.5, -64.0, 0, False),
	('swo_0164', 27.5, -64.0, 0, False),
	('swo_0164', 36.5, -64.0, 0, False),
	('swo_0164', -35.5, -8.0, 0, False),
	('swo_0164', -26.5, -8.0, 0, False),
	('swo_0164', -17.5, -8.0, 0, False),
	('swo_0164', -8.5, -8.0, 0, False),
	('swo_0164', 25.5, -8.0, 0, False),
	('swo_0164', 34.5, -8.0, 0, False),
	('swo_0164', -40.0, -59.5, 90, False),
	('swo_0164', -40.0, -50.5, 90, False),
	('swo_0164', -40.0, -41.5, 90, False),
	('swo_0164', -40.0, -32.5, 90, False),
	('swo_0164', -40.0, -23.5, 90, False),
	('swo_0164', -40.0, -14.5, 90, False),
	('swo_0164', 41.0, -23.5, 90, False),
	('swo_0164', 41.0, -14.5, 90, False),
	('swo_0859', -20, -30, 0, False),
	('swo_0859', 34, -26, 0, False),
	('swo_0024', 108, -60, 0, False),
	('swo_0024', 118, -64, 0, False),
	('swo_0136', 140, -64, 0, False),
	('swo_1425', 98, -40, 0, False),
	('swo_1425', 150, -20, 0, False),
	('swo_0089', 140, -8, 0, False),
	('swo_0386', 125, 95, 90, False),
	('swo_0499', 160, 100, 270, False),
	('swo_0757', -95, -123, 90, False),
	('swo_0756', -130, -126, 90, False),
	('swo_0502', -72, -110, 0, False),
	('swo_0503', -68, -110, 0, False),
]
# (Art, x, z, Drehung)
PROPS = [
	('street_light', -20, -4, 0),
	('street_light', 40, -4, 0),
	('crate', 60, -26, 0),
	('crate', 62, -28, 0),
	('crate', 64, -26, 0),
	('bin', -135, 47, 0),
	('bag', -134, 48, 0),
	('vending', -114, 50, 0),
	('steam_vent', 110, -25, 0),
	('steam_vent', 132, -24, 0),
	('steam_vent', 96, -54, 0),
	('bench', -128, 33, 180),
	('planter', -104, -20, 0),
	('planter', -104, 90, 0),
]
POINTS = {
	'start': (-155.0, 47.0),
	'extract': (-135.0, 47.0),
	'security': (95.0, 30.0),
	'plane': (150.0, 80.0),
	'gate': (10.0, -6.0),
	'geo': (110.0, -30.0),
	'town': (-110.0, 40.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung) – die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
	('fire_barrel', -95.0, 46.0, 270),
	('argument', -150.0, 33.5, 180),
	('fire_barrel', 132.0, 70.0, 0),
]

# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN (2026-10-28, Nutzer: „warum hast du nirgends Keller, Tunnel und Hausbrücken gebaut?“) – feste Werte:
# ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (-153.0, 25.5), (-152.5, 54.5)),
	('tunnel', (-124.5, 22.5), (-95.5, 20.5)),
	('tunnel', (-124.5, 88.0), (-95.5, 85.0)),
	('kiosk', (-116.4, 26.5), 90, (-124.5, 22.5)),
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
