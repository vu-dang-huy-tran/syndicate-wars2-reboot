# SANCTUM ISLAND – VERSUS-KARTE K11 (Kartenstrang E4, 2026-11-23) – HANDGEBAUTE KARTE, nur feste Werte.
# Herkunft: tools/campaign/maps/ec19.py (Moskau, Kathedrale der Neuen Epoche, Moskwa) – nur als Vorlage gelesen, keine Abhängigkeit.
# Satz der Karte: Ein Fluss trennt zwei Ufer, in der Mitte liegt die Kathedraleninsel der Kirche – der kürzeste Übergang führt
# an ihrem Heiligtum vorbei, und die Kirche schlägt zurück, sobald jemand sie stört.
# Symmetrie: Spiegel z (Nord = Basis 0, Süd = Basis 1). Die Südhälfte ist das Spiegelbild der Nordhälfte (z -> -z, Türseite 0 <-> 2),
# hier EINMAL als feste Werte ausgeschrieben. Alles auf der Achse z = 0 (Kathedrale, Glockenturm, Kapelle) ist sein eigenes Spiegelbild,
# weil die Türen nach Ost/West zeigen. West- und Osthälfte unterscheiden sich bewusst (Roter Oktober eng, Kreml offen).
# Wasser liegt NIE unter einer Brückenfahrbahn: Lücken bis zur Gehweg-Hinterkante (Avenuen x ±117..±147, Stege x ±55..±73),
# Geländer außen davor (Notiz handmade-maps). Kulisse zerstörbar (5. Feld False), unzerstörbar nur die Brückengeländer.
# Bauweg: Scratchpad karten/k11/bau/spec.py -> assemble.py -> diese Datei; Prüfung check.py, Plan bilder/plan.png. SEIT DEM LOOK (23.11.) ist
# DIESE Datei die Quelle (look/kuebel_reihe.py, look2/umbau.py) – assemble.py nicht mehr laufen lassen: es überschriebe Laternen, Kübelfarben,
# Kreuzgarten und Kuppel.
SIZE = 372.0
GROUND = 'concrete'
DUSK = 0.3   # Nacht (LOOK 23.11., Vergleich 0,05/0,3/0,55/0,85): Neon und warme Laternenkegel wie ec19/TYCHO, Boden noch lesbar; ab 0,55 Braunstich (0 tiefe Nacht … 1 Sonnenuntergang)
NODES = {
	'QW_N': (-132, -86),
	'QE_N': (132, -86),
	'LW_NQ': (-64, -86),
	'LE_NQ': (64, -86),
	'GW_N': (-64, -144),
	'LE_NB': (64, -144),
	'QW_S': (-132, 86),
	'QE_S': (132, 86),
	'LW_SQ': (-64, 86),
	'LE_SQ': (64, 86),
	'GW_S': (-64, 144),
	'LE_SB': (64, 144),
}
# (a, b, Art, Zwischenpunkte[, Optionen]) – Querschnitte aus layout.CROSS (überall gleiche Gehwege links/rechts)
ROADS = [
	# Nordufer
	('GW_N', 'LE_NB', 'street', []),   # Wolchonka (am Startplatz)
	('LE_NB', 'QE_N', 'street', [(96, -144), (118, -144), (132, -130), (132, -108)]),   # Wolchonka-Ost + Kremlstraße (Ecke als Bogen R ≥ 12 m über Zwischenpunkte, kein Grad-2-Knoten)
	('GW_N', 'QW_N', 'promenade', []),   # Gogol-Boulevard schräg zur Westbrücke
	('GW_N', 'LW_NQ', 'lane', []),   # Gasse West (Roter-Oktober-Gasse)
	('LE_NB', 'LE_NQ', 'lane', []),   # Gasse Ost (Kremlgasse)
	('QW_N', 'LW_NQ', 'street', []),   # Nordkai West
	('LW_NQ', 'LE_NQ', 'street', []),   # Nordkai Mitte
	('LE_NQ', 'QE_N', 'street', []),   # Nordkai Ost
	# Südufer (Spiegel z)
	('GW_S', 'LE_SB', 'street', []),   # Wolchonka (am Startplatz) (Süd)
	('LE_SB', 'QE_S', 'street', [(96, 144), (118, 144), (132, 130), (132, 108)]),   # Wolchonka-Ost + Kremlstraße (Ecke als Bogen R ≥ 12 m über Zwischenpunkte, kein Grad-2-Knoten) (Süd)
	('GW_S', 'QW_S', 'promenade', []),   # Gogol-Boulevard schräg zur Westbrücke (Süd)
	('GW_S', 'LW_SQ', 'lane', []),   # Gasse West (Roter-Oktober-Gasse) (Süd)
	('LE_SB', 'LE_SQ', 'lane', []),   # Gasse Ost (Kremlgasse) (Süd)
	('QW_S', 'LW_SQ', 'street', []),   # Südkai West (Süd)
	('LW_SQ', 'LE_SQ', 'street', []),   # Südkai Mitte (Süd)
	('LE_SQ', 'QE_S', 'street', []),   # Südkai Ost (Süd)
	# über den Fluss (verbinden Nord und Süd); Stege ohne Zebrastreifen, Laternen alle 14 m
	('QW_N', 'QW_S', 'avenue', []),   # Westbrücke (Krymski-Brücke)
	('QE_N', 'QE_S', 'avenue', []),   # Ostbrücke (Große Steinerne Brücke)
	('LW_NQ', 'LW_SQ', 'promenade', [], {'cross': [0, 0], 'lamps': 14.0}),   # Patriarchensteg West
	('LE_NQ', 'LE_SQ', 'promenade', [], {'cross': [0, 0], 'lamps': 14.0}),   # Patriarchensteg Ost
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion[, extra])
HOUSES = [
	# NORDUFER
	('', -62.5, -162.75, 23, 16.5, 8, 0, 'wohnen', '', ''),   # Hinterreihe, Ecke Gogol
	('', -40.5, -164.0, 21, 14, 4, 0, 'zentrum', 'pfandhaus', ''),   # Pfandhaus am Startplatz (2,5 m zurück)
	('', 40.5, -164.0, 21, 14, 4, 0, 'zentrum', 'arkade', ''),   # Arkade am Startplatz (2,5 m zurück)
	('', 62.5, -162.75, 23, 16.5, 9, 0, 'wohnen', '', ''),   # Hinterreihe
	('', 84.5, -164.75, 21, 12.5, 3, 0, 'wohnen', 'nudelbar', ''),   # Nudelbar (4 m zurück)
	('', 104.0, -163.5, 18, 15, 7, 0, 'regierung', '', ''),   # Hinterreihe (vor dem Kremlbogen 1,5 m zurück)
	('', 126.0, -164.0, 26, 14, 5, 0, 'regierung', '', ''),   # Kremlkanzlei an der Ecke
	('', -86.0, -159.5, 24, 23, 4, 0, 'industrie', '', ''),   # Roter Oktober Kontor
	('', -110.0, -159.5, 24, 23, 2, 2, 'industrie', '', ''),   # Kesselhaus (Tür zum Hinterhof, vorn steht die Kantine)
	('', -137.0, -159.5, 30, 23, 3, 0, 'industrie', '', ''),   # Schokoladenhalle
	('', -110.0, -137.75, 24, 20.5, 3, 0, 'industrie', 'nudelbar', ''),   # Werkskantine (Nudelbar)
	('', -134.0, -117.5, 24, 20, 2, 0, 'industrie', '', ''),   # Lagerhalle am Boulevard
	('', -79.75, -103.25, 16.5, 13.5, 2, 0, 'industrie', '', ''),   # Kaispeicher im Roter-Oktober-Hof
	('', -49.25, -124.25, 14.5, 18.5, 8, 2, 'wohnen', '', ''),   # Wolchonka-Zeile
	('', -35.0, -123.0, 14, 16, 3, 2, 'zentrum', '', ''),   # Wolchonka-Zeile (2,5 m zurück)
	('', 34.5, -123.5, 13, 17, 4, 2, 'zentrum', '', ''),   # Wolchonka-Zeile (1,5 m zurück)
	('', 48.75, -124.25, 15.5, 18.5, 9, 2, 'wohnen', '', ''),   # Wolchonka-Zeile
	('', -42.25, -107.0, 28.5, 16, 6, 0, 'zentrum', '', ''),   # Archiv (bis x −56,5)
	('museum_n', 0.0, -114.0, 56, 18, 3, 0, 'regierung', '', ''),   # Museum: EIN Bau, 6 m zurück, Vorhof mit zwei Standbildern; Rücken an der Zeile (keine Hintertür = Brandwand hält)
	('', -14.0, -128.25, 28, 10.5, 5, 2, 'zentrum', '', ''),   # Wolchonka-Zeile hinter dem Museum
	('', 14.0, -127.5, 28, 9, 2, 2, 'zentrum', '', ''),   # Wolchonka-Zeile hinter dem Museum (1,5 m zurück)
	('', 42.25, -107.0, 28.5, 16, 6, 0, 'zentrum', 'nudelbar', ''),   # Galerie (bis x 56,5)
	('palace_n', 96.0, -107.0, 44, 18, 9, 0, 'regierung', '', ''),   # Stalin-Palast
	('', 79.75, -124.75, 16.5, 17.5, 5, 2, 'wohnen', '', ''),   # Zeile Wolchonka-Ost
	('', 96.0, -123.25, 16, 14.5, 2, 2, 'zentrum', '', ''),   # Zeile Wolchonka-Ost (3 m zurück)
	('', 110.0, -124.0, 12, 16, 7, 2, 'regierung', '', ''),   # Zeile Wolchonka-Ost (Ecke frei für den Kremlbogen)
	# SÜDUFER (Spiegel z, Türseite 0 <-> 2)
	('', -62.5, 162.75, 23, 16.5, 8, 2, 'wohnen', '', ''),   # Hinterreihe, Ecke Gogol (Süd)
	('', -40.5, 164.0, 21, 14, 4, 2, 'zentrum', 'pfandhaus', ''),   # Pfandhaus am Startplatz (2,5 m zurück) (Süd)
	('', 40.5, 164.0, 21, 14, 4, 2, 'zentrum', 'arkade', ''),   # Arkade am Startplatz (2,5 m zurück) (Süd)
	('', 62.5, 162.75, 23, 16.5, 9, 2, 'wohnen', '', ''),   # Hinterreihe (Süd)
	('', 84.5, 164.75, 21, 12.5, 3, 2, 'wohnen', 'nudelbar', ''),   # Nudelbar (4 m zurück) (Süd)
	('', 104.0, 163.5, 18, 15, 7, 2, 'regierung', '', ''),   # Hinterreihe (vor dem Kremlbogen 1,5 m zurück) (Süd)
	('', 126.0, 164.0, 26, 14, 5, 2, 'regierung', '', ''),   # Kremlkanzlei an der Ecke (Süd)
	('', -86.0, 159.5, 24, 23, 4, 2, 'industrie', '', ''),   # Roter Oktober Kontor (Süd)
	('', -110.0, 159.5, 24, 23, 2, 0, 'industrie', '', ''),   # Kesselhaus (Tür zum Hinterhof, vorn steht die Kantine) (Süd)
	('', -137.0, 159.5, 30, 23, 3, 2, 'industrie', '', ''),   # Schokoladenhalle (Süd)
	('', -110.0, 137.75, 24, 20.5, 3, 2, 'industrie', 'nudelbar', ''),   # Werkskantine (Nudelbar) (Süd)
	('', -134.0, 117.5, 24, 20, 2, 2, 'industrie', '', ''),   # Lagerhalle am Boulevard (Süd)
	('', -79.75, 103.25, 16.5, 13.5, 2, 2, 'industrie', '', ''),   # Kaispeicher im Roter-Oktober-Hof (Süd)
	('', -49.25, 124.25, 14.5, 18.5, 8, 0, 'wohnen', '', ''),   # Wolchonka-Zeile (Süd)
	('', -35.0, 123.0, 14, 16, 3, 0, 'zentrum', '', ''),   # Wolchonka-Zeile (2,5 m zurück) (Süd)
	('', 34.5, 123.5, 13, 17, 4, 0, 'zentrum', '', ''),   # Wolchonka-Zeile (1,5 m zurück) (Süd)
	('', 48.75, 124.25, 15.5, 18.5, 9, 0, 'wohnen', '', ''),   # Wolchonka-Zeile (Süd)
	('', -42.25, 107.0, 28.5, 16, 6, 2, 'zentrum', '', ''),   # Archiv (bis x −56,5) (Süd)
	('museum_s', 0.0, 114.0, 56, 18, 3, 2, 'regierung', '', ''),   # Museum: EIN Bau, 6 m zurück, Vorhof mit zwei Standbildern; Rücken an der Zeile (keine Hintertür = Brandwand hält) (Süd)
	('', -14.0, 128.25, 28, 10.5, 5, 0, 'zentrum', '', ''),   # Wolchonka-Zeile hinter dem Museum (Süd)
	('', 14.0, 127.5, 28, 9, 2, 0, 'zentrum', '', ''),   # Wolchonka-Zeile hinter dem Museum (1,5 m zurück) (Süd)
	('', 42.25, 107.0, 28.5, 16, 6, 2, 'zentrum', 'nudelbar', ''),   # Galerie (bis x 56,5) (Süd)
	('palace_s', 96.0, 107.0, 44, 18, 9, 2, 'regierung', '', ''),   # Stalin-Palast (Süd)
	('', 79.75, 124.75, 16.5, 17.5, 5, 0, 'wohnen', '', ''),   # Zeile Wolchonka-Ost (Süd)
	('', 96.0, 123.25, 16, 14.5, 2, 0, 'zentrum', '', ''),   # Zeile Wolchonka-Ost (3 m zurück) (Süd)
	('', 110.0, 124.0, 12, 16, 7, 0, 'regierung', '', ''),   # Zeile Wolchonka-Ost (Ecke frei für den Kremlbogen) (Süd)
	# INSEL auf der Achse (eigenes Spiegelbild)
	('cathedral', 0.0, 0.0, 24, 34, 4, 1, 'tempel', '', 'church', {'basement': 1}),   # Kathedrale: Kirchenzentrale, Radar, Krypta B1, Tür OST
	('belfry', -84.0, 0.0, 10, 10, 8, 1, 'tempel', '', '', {'basement': 1}),   # Glockenturm, Tür Ost
	('chapel', 84.0, 0.0, 14, 12, 2, 3, 'tempel', '', ''),   # Taufkapelle, Tür West
	('rectory_n', 0.0, -24.0, 28, 8, 2, 0, 'tempel', '', ''),   # Pfarrhaus, Tür zur Kathedrale (Nord)
	('rectory_s', 0.0, 24.0, 28, 8, 2, 2, 'tempel', '', ''),   # Pfarrhaus, Tür zur Kathedrale (Süd)
]
# Wasser in Stücken (Lücken unter Avenuen und Stegen). Wasser bleibt begehbar (Waten, Tempo × 0,5).
WATER = [
	[(-156, -20), (-147, -20), (-147, 20), (-156, 20)],   # Flussende West
	[(-117, -37), (-88, -66), (-73, -66), (-73, -32), (-76, -32), (-96, -14), (-96, 14), (-76, 32), (-73, 32), (-73, 66), (-88, 66), (-117, 37)],   # Westbecken (zwischen Westbrücke und Steg West, um das Inselende)
	[(73, -66), (88, -66), (117, -37), (117, 37), (88, 66), (73, 66), (73, 32), (76, 32), (96, 14), (96, -14), (76, -32), (73, -32)],   # Ostbecken (zwischen Steg Ost und Ostbrücke)
	[(147, -20), (155, -20), (155, 20), (147, 20)],   # Flussende Ost (x 155: das 2-m-Malraster läge sonst bis 156,5)
	[(-55, -66), (55, -66), (55, -32), (-55, -32)],   # Nordarm zwischen den Stegen
	[(-55, 32), (55, 32), (55, 66), (-55, 66)],   # Südarm zwischen den Stegen
]
GRASS = [
	[(-116, -75), (-90, -75), (-90, -67), (-116, -41)],   # Ufergarten West (Gogol)
	[(116, -75), (90, -75), (90, -67), (116, -41)],   # Kremlgarten (NO-Ufer)
	[(143.5, -160), (149, -160), (149, -96), (143.5, -96)],   # Grünstreifen vor der Kremlmauer
	[(21, -30), (52, -30), (52, -14), (21, -14)],   # Kathedralengarten NO (Insel)
	[(-95, -13), (-77, -30), (-74, -30), (-74, -8), (-95, -8)],   # Inselspitze West am Glockenturm
	[(74, -30), (77, -30), (95, -13), (95, -9), (74, -9)],   # Inselspitze Ost an der Kapelle
	[(-12, -172), (12, -172), (12, -166), (-12, -166)],   # Denkmalbeet am Startplatz
	[(-116, 41), (-90, 67), (-90, 75), (-116, 75)],   # Ufergarten West (Gogol) (Süd)
	[(116, 41), (90, 67), (90, 75), (116, 75)],   # Kremlgarten (NO-Ufer) (Süd)
	[(143.5, 96), (149, 96), (149, 160), (143.5, 160)],   # Grünstreifen vor der Kremlmauer (Süd)
	[(21, 14), (52, 14), (52, 30), (21, 30)],   # Kathedralengarten NO (Insel) (Süd)
	[(-95, 8), (-74, 8), (-74, 30), (-77, 30), (-95, 13)],   # Inselspitze West am Glockenturm (Süd)
	[(74, 9), (95, 9), (95, 13), (77, 30), (74, 30)],   # Inselspitze Ost an der Kapelle (Süd)
	[(-12, 166), (12, 166), (12, 172), (-12, 172)],   # Denkmalbeet am Startplatz (Süd)
	# Kreuzgarten West der Kathedrale (LOOK 2): vier Beete um einen Kreuzweg 4 m (x −37…−33, z −2…2), D1/EV3 auf der Kreuzung
	[(-50, -18), (-37, -18), (-37, -2), (-50, -2)],   # Kreuzgarten Beet NW
	[(-33, -18), (-20, -18), (-20, -2), (-33, -2)],   # Kreuzgarten Beet NO
	[(-50, 2), (-37, 2), (-37, 18), (-50, 18)],   # Kreuzgarten Beet SW (Spiegel)
	[(-33, 2), (-20, 2), (-20, 18), (-33, 18)],   # Kreuzgarten Beet SO (Spiegel)
]
# Füllung umschlossener Flächen: Wasser und Werkshof als "ground" (kein Pflaster, keine Platzlaternen im Fluss); nie auf einer Straße
FACES = [
	(0.0, -45.0, 'ground'),   # Mittelfläche (Nordarm, Insel, Südarm)
	(-104.0, -20.0, 'ground'),   # Westbecken
	(104.0, -20.0, 'ground'),   # Ostbecken
	(-76.0, -112.0, 'ground'),   # Roter-Oktober-Hof (Dreieck)
	(0.0, -165.0, 'paved'),   # Außenfläche mit den Startplätzen gepflastert (Platz statt Erde)
	(-76.0, 112.0, 'ground'),   # Roter-Oktober-Hof (Dreieck) (Süd)
]
TERRAIN = [
]
# (Asset, x, z, Drehung, unzerstörbar[, Höhe]) – Kulisse zerstörbar, Brückengeländer unzerstörbar (sonst Stadtteil abgeschnitten)
OBJECTS = [
	# Achse und Insel
	('swo_0049', -116.7, -30.4, 90, True),   # Westbrücke innen
	('swo_0049', -116.7, 0.0, 90, True),   # Westbrücke innen
	('swo_0049', -116.7, 30.4, 90, True),   # Westbrücke innen
	('swo_0049', -147.3, -15.2, 90, True),   # Westbrücke außen
	('swo_0049', -147.3, 15.2, 90, True),   # Westbrücke außen
	('swo_0049', 116.7, -30.4, 90, True),   # Ostbrücke innen
	('swo_0049', 116.7, 0.0, 90, True),   # Ostbrücke innen
	('swo_0049', 116.7, 30.4, 90, True),   # Ostbrücke innen
	('swo_0049', 147.3, -15.2, 90, True),   # Ostbrücke außen
	('swo_0049', 147.3, 15.2, 90, True),   # Ostbrücke außen
	('swo_0681', -151.5, -14.55, 90, False),   # Wehr West
	('swo_0681', -151.5, -4.85, 90, False),   # Wehr West
	('swo_0681', -151.5, 4.85, 90, False),   # Wehr West
	('swo_0681', -151.5, 14.55, 90, False),   # Wehr West
	('swo_0681', 151.5, -14.55, 90, False),   # Wehr Ost
	('swo_0681', 151.5, -4.85, 90, False),   # Wehr Ost
	('swo_0681', 151.5, 4.85, 90, False),   # Wehr Ost
	('swo_0681', 151.5, 14.55, 90, False),   # Wehr Ost
	('swo_1395', -13.0, 0.0, 0, False, 12.0),   # Weiße Kuppel (LOOK 2: statt swo_0142, gleiche Maße und Kollision) am Westende des Kathedralendachs (Dachschild der Zentrale schwebt 4,6 m über der Dachmitte und bleibt frei)
	('swo_0020', 27.0, 0.0, 270, False),   # Statue vor dem Hauptportal
	# Nordhälfte
	('swo_0049', -73.3, -49.0, 90, True),   # Steg West Nordarm
	('swo_0049', -54.7, -49.0, 90, True),   # Steg West Nordarm
	('swo_0049', 54.7, -49.0, 90, True),   # Steg Ost Nordarm
	('swo_0049', 73.3, -49.0, 90, True),   # Steg Ost Nordarm
	('swo_0089', 151.5, -36.0, 270, False),   # Kremlturm Süd
	('swo_0681', 151.5, -44.66, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -54.38, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -64.09, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -73.81, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -83.53, 90, False),   # Kremlmauer
	('swo_0089', 151.5, -92.19, 270, False),   # Kremlturm Mitte
	('swo_0681', 151.5, -100.85, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -110.57, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -120.28, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -130.0, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -139.72, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -149.44, 90, False),   # Kremlmauer
	('swo_0681', 151.5, -159.16, 90, False),   # Kremlmauer
	('swo_0089', 151.5, -167.82, 270, False),   # Kremlturm Ecke
	('swo_0757', 0.0, -61.0, 0, False),   # Lastkahn am Nordkai
	('swo_0756', 103.5, -30.0, -45, False),   # Frachtschiff im NO-Becken (Heck bis x 114,3)
	('swo_0995', -106.0, -62.0, 0, False),   # Stahlgitter-Portal (Kran) im Ufergarten, 3 m Gang zur Westbrücke
	('swo_0024', -140.0, -142.0, 0, False),   # Tank im Fabrikhof
	('swo_0681', -45.2, -19.5, 0, False),   # Kreuzgang
	('swo_0681', -35.5, -19.5, 0, False),   # Kreuzgang
	('swo_0681', -25.8, -19.5, 0, False),   # Kreuzgang
	('swo_0020', -10.0, -100.5, 0, False),   # Standbild im Museumsvorhof (Tür bleibt frei)
	('swo_0020', 10.0, -100.5, 0, False),   # Standbild im Museumsvorhof
	('swo_0118', 0.0, -169.0, 0, False),   # Syndikatsdenkmal am Startplatz
	# Südhälfte (Spiegel z)
	('swo_0049', -73.3, 49.0, 90, True),   # Steg West Nordarm (Süd)
	('swo_0049', -54.7, 49.0, 90, True),   # Steg West Nordarm (Süd)
	('swo_0049', 54.7, 49.0, 90, True),   # Steg Ost Nordarm (Süd)
	('swo_0049', 73.3, 49.0, 90, True),   # Steg Ost Nordarm (Süd)
	('swo_0089', 151.5, 36.0, 270, False),   # Kremlturm Süd (Süd)
	('swo_0681', 151.5, 44.66, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 54.38, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 64.09, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 73.81, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 83.53, 90, False),   # Kremlmauer (Süd)
	('swo_0089', 151.5, 92.19, 270, False),   # Kremlturm Mitte (Süd)
	('swo_0681', 151.5, 100.85, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 110.57, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 120.28, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 130.0, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 139.72, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 149.44, 90, False),   # Kremlmauer (Süd)
	('swo_0681', 151.5, 159.16, 90, False),   # Kremlmauer (Süd)
	('swo_0089', 151.5, 167.82, 270, False),   # Kremlturm Ecke (Süd)
	('swo_0757', 0.0, 61.0, 180, False),   # Lastkahn am Nordkai (Süd)
	('swo_0756', 103.5, 30.0, 45, False),   # Frachtschiff im NO-Becken (Heck bis x 114,3) (Süd)
	('swo_0995', -106.0, 62.0, 180, False),   # Stahlgitter-Portal (Kran) im Ufergarten, 3 m Gang zur Westbrücke (Süd)
	('swo_0024', -140.0, 142.0, 0, False),   # Tank im Fabrikhof (Süd)
	('swo_0681', -45.2, 19.5, 0, False),   # Kreuzgang (Süd)
	('swo_0681', -35.5, 19.5, 0, False),   # Kreuzgang (Süd)
	('swo_0681', -25.8, 19.5, 0, False),   # Kreuzgang (Süd)
	('swo_0020', -10.0, 100.5, 180, False),   # Standbild im Museumsvorhof (Tür bleibt frei) (Süd)
	('swo_0020', 10.0, 100.5, 180, False),   # Standbild im Museumsvorhof (Süd)
	('swo_0118', 0.0, 169.0, 180, False),   # Syndikatsdenkmal am Startplatz (Süd)
]
# (Art, x, z, Drehung)
PROPS = [
	# REIHENFOLGE TRÄGT DIE KÜBELFARBE (LOOK 23.11., LOOK 2): city_edits.apply würfelt die Leuchtkante jedes Pflanzkübels der Reihe
	# nach mit einem festen Würfel; ein Kübel und eine Laterne nehmen je genau einen Wurf. Kübel und Laternen stehen darum ZUERST, in
	# dieser Reihenfolge – Rasen Grün (Beete), Zone B + Kai-Imbiss Amber (Gold der Kirche = Ziel), Basis + Kai Cyan, Kremlgrün Violett.
	# Nicht umsortieren, nichts davor einfügen (Werkzeug: Scratchpad karten/k11/look2/umbau.py, Würfel nachgerechnet in wuerfel.py).
	('planter', 26.0, -10.0, 0),   # Zone B [Amber]
	('street_light', 19.5, -14.0, 0),   # Vorplatz an der Fassadenecke – LOOK 2 23.11.
	('planter', -50.0, -71.0, 0),   # Zone A [Cyan]
	('planter', -50.0, 71.0, 180),   # Zone A (Süd) [Cyan]
	('planter', 26.0, 10.0, 0),   # Zone B [Amber]
	('planter', 146.0, -104.0, 0),   # Kremlgrün [Violett]
	('planter', 146.0, 104.0, 180),   # Kremlgrün (Süd) [Violett]
	('planter', 46.0, -10.0, 0),   # Zone B [Amber]
	('planter', -30.0, -71.0, 0),   # Zone A [Cyan]
	('planter', 46.0, 10.0, 0),   # Zone B [Amber]
	('planter', -30.0, 71.0, 180),   # Zone A (Süd) [Cyan]
	('planter', 30.0, -71.0, 0),   # Kai [Amber]
	('planter', -42.0, -10.0, 0),   # Kreuzgang [Grün]
	('planter', 30.0, 71.0, 180),   # Kai (Süd) [Amber]
	('planter', -10.0, -71.0, 0),   # Kai [Cyan]
	('street_light', 19.5, 14.0, 0),   # Vorplatz an der Fassadenecke (Süd) – LOOK 2 23.11.
	('street_light', -26.0, -168.0, 0),   # Startplatz
	('street_light', 26.0, -168.0, 0),   # Startplatz
	('street_light', -26.0, 168.0, 180),   # Startplatz (Süd)
	('planter', -42.0, 10.0, 180),   # Kreuzgang (Süd) [Grün]
	('street_light', 26.0, 168.0, 180),   # Startplatz (Süd)
	('street_light', 34.0, -6.0, 0),   # Lichtgasse Stegkopf Ost -> Portal – LOOK 2 23.11.
	('street_light', 34.0, 6.0, 180),   # Lichtgasse Stegkopf Ost -> Portal (Süd) – LOOK 2 23.11.
	('planter', -28.0, -10.0, 0),   # Kreuzgang [Grün]
	('street_light', 47.0, -6.0, 0),   # Lichtgasse am Stegkopf Ost – LOOK 2 23.11.
	('street_light', 47.0, 6.0, 180),   # Lichtgasse am Stegkopf Ost (Süd) – LOOK 2 23.11.
	('planter', -28.0, 10.0, 180),   # Kreuzgang (Süd) [Grün]
	('planter', -10.0, 71.0, 180),   # Kai (Süd) [Cyan]
	('planter', -88.0, -15.0, 0),   # Inselspitze West [Grün]
	('planter', 146.0, -124.0, 0),   # Kremlgrün [Violett]
	('street_light', -35.0, -12.0, 0),   # Kreuzweg im Kreuzgarten – LOOK 2 23.11.
	('street_light', -35.0, 12.0, 180),   # Kreuzweg im Kreuzgarten (Süd) – LOOK 2 23.11.
	('planter', 146.0, 124.0, 180),   # Kremlgrün (Süd) [Violett]
	('street_light', -76.0, -6.5, 0),   # Türweg Glockenturm (EV2) – LOOK 2 23.11.
	('planter', -88.0, 15.0, 180),   # Inselspitze West (Süd) [Grün]
	('planter', 10.0, -71.0, 0),   # Kai [Cyan]
	('planter', 146.0, -144.0, 0),   # Kremlgrün [Violett]
	('street_light', -76.0, 6.5, 180),   # Türweg Glockenturm (EV2) (Süd) – LOOK 2 23.11.
	('planter', 10.0, 71.0, 180),   # Kai (Süd) [Cyan]
	('planter', -26.0, -158.0, 0),   # Startplatz [Cyan]
	('street_light', 76.0, -8.0, 0),   # Türweg Kapelle (EV4/D2) – LOOK 2 23.11.
	('street_light', 76.0, 8.0, 180),   # Türweg Kapelle (EV4/D2) (Süd) – LOOK 2 23.11.
	('planter', -26.0, 158.0, 180),   # Startplatz (Süd) [Cyan]
	('street_light', -7.0, -156.0, 0),   # Startplatz vor den Starts – LOOK 23.11.
	('planter', 85.0, -16.0, 0),   # Inselspitze Ost [Grün]
	('street_light', 7.0, -156.0, 0),   # Startplatz vor den Starts – LOOK 23.11.
	('street_light', -7.0, 156.0, 180),   # Startplatz vor den Starts (Süd) – LOOK 23.11.
	('street_light', 7.0, 156.0, 180),   # Startplatz vor den Starts (Süd) – LOOK 23.11.
	('planter', 26.0, -158.0, 0),   # Startplatz [Cyan]
	('street_light', -48.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 26.0, 158.0, 180),   # Startplatz (Süd) [Cyan]
	('planter', 85.0, 16.0, 180),   # Inselspitze Ost (Süd) [Grün]
	('planter', 44.0, -22.0, 0),   # Kathedralengarten [Grün]
	('planter', -9.0, -170.0, 0),   # Startplatz Denkmalbeet [Cyan]
	('street_light', -48.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('planter', 44.0, 22.0, 180),   # Kathedralengarten (Süd) [Grün]
	('street_light', -32.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', -32.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', -16.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 146.0, 144.0, 180),   # Kremlgrün (Süd) [Violett]
	('street_light', -16.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('planter', 30.0, -24.0, 0),   # Kathedralengarten [Grün]
	('street_light', 0.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 0.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('planter', -9.0, 170.0, 180),   # Startplatz Denkmalbeet (Süd) [Cyan]
	('planter', 9.0, -170.0, 0),   # Startplatz Denkmalbeet [Cyan]
	('street_light', 16.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 16.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 32.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 30.0, 24.0, 180),   # Kathedralengarten (Süd) [Grün]
	('planter', 9.0, 170.0, 180),   # Startplatz Denkmalbeet (Süd) [Cyan]
	('street_light', 32.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 48.0, -31.0, 0),   # Inselufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 48.0, 31.0, 180),   # Inselufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', -48.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', -114.0, -45.0, 0),   # Ufergarten [Grün]
	('street_light', -48.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('planter', -114.0, 45.0, 180),   # Ufergarten (Süd) [Grün]
	('street_light', -32.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 110.0, -50.0, 0),   # Kremlgarten [Grün]
	('street_light', -32.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', -16.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 110.0, 50.0, 180),   # Kremlgarten (Süd) [Grün]
	('planter', 98.0, -60.0, 0),   # Kremlgarten [Grün]
	('street_light', -16.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 0.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 0.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 16.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 16.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 32.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('street_light', 32.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', 48.0, -67.0, 0),   # Kaiufer Nordarm, 1 m vor dem Wasser – LOOK 2 23.11.
	('planter', 98.0, 60.0, 180),   # Kremlgarten (Süd) [Grün]
	('planter', -95.0, -63.0, 0),   # Ufergarten [Grün]
	('street_light', 48.0, 67.0, 180),   # Kaiufer Nordarm, 1 m vor dem Wasser (Süd) – LOOK 2 23.11.
	('street_light', -80.0, -67.0, 0),   # Kaiufer am Westbecken – LOOK 2 23.11.
	('street_light', -80.0, 67.0, 180),   # Kaiufer am Westbecken (Süd) – LOOK 2 23.11.
	('street_light', 80.0, -67.0, 0),   # Kaiufer am Ostbecken – LOOK 2 23.11.
	('street_light', 80.0, 67.0, 180),   # Kaiufer am Ostbecken (Süd) – LOOK 2 23.11.
	('planter', -95.0, 63.0, 180),   # Ufergarten (Süd) [Grün]
	('street_light', -4.0, -165.0, 0),   # Syndikatsdenkmal – LOOK 2 23.11.
	('street_light', -4.0, 165.0, 180),   # Syndikatsdenkmal (Süd) – LOOK 2 23.11.
	('street_light', 4.0, -165.0, 0),   # Syndikatsdenkmal – LOOK 2 23.11.
	('street_light', 4.0, 165.0, 180),   # Syndikatsdenkmal (Süd) – LOOK 2 23.11.
	('street_light', -82.0, -114.0, 0),   # Roter-Oktober-Hof hinter dem Kaispeicher – LOOK 2 23.11.
	('planter', 108.0, -66.0, 0),   # Kremlgarten [Grün]
	('street_light', -82.0, 114.0, 180),   # Roter-Oktober-Hof hinter dem Kaispeicher (Süd) – LOOK 2 23.11.
	('street_light', -73.0, -124.0, 0),   # Roter-Oktober-Hof an der Dampfsäule – LOOK 2 23.11.
	('planter', 108.0, 66.0, 180),   # Kremlgarten (Süd) [Grün]
	('street_light', -73.0, 124.0, 180),   # Roter-Oktober-Hof an der Dampfsäule (Süd) – LOOK 2 23.11.
	('street_light', -18.0, -100.0, 0),   # Museumsvorhof – LOOK 2 23.11.
	('street_light', -18.0, 100.0, 180),   # Museumsvorhof (Süd) – LOOK 2 23.11.
	('planter', -95.0, -71.0, 0),   # Ufergarten [Grün]
	('street_light', 18.0, -100.0, 0),   # Museumsvorhof – LOOK 2 23.11.
	('street_light', 18.0, 100.0, 180),   # Museumsvorhof (Süd) – LOOK 2 23.11.
	('planter', -95.0, 71.0, 180),   # Ufergarten (Süd) [Grün]
	# übrige Requisiten (Reihenfolge wie bisher)
	('ad_column', -40.0, -69.0, 0),   # Zone A
	('vending', -40.0, -80.5, 0),   # Zone A
	('ad_column', 44.0, -70.0, 0),   # Kai
	('vending', 84.0, -70.0, 180),   # Kai Ost
	('bench', -112.0, -51.0, 90),   # Ufergarten
	('bench', 100.0, -70.0, 0),   # Kremlgarten
	('crate', -76.0, -114.0, 0),   # Hof
	('crate', -78.2, -114.0, 0),   # Hof
	('crate', -76.0, -116.2, 0),   # Hof
	('steam_vent', -74.0, -119.0, 0),   # Hof
	('crate', -128.0, -145.0, 0),   # Fabrikhof
	('crate', -130.2, -145.0, 0),   # Fabrikhof
	('crate', -128.0, -142.8, 0),   # Fabrikhof
	('bin', -144.0, -131.0, 0),   # Fabrikhof
	('bag', -142.6, -131.4, 0),   # Fabrikhof
	('steam_vent', -126.0, -131.0, 0),   # Fabrikhof
	('bollard', -12.0, -155.0, 0),   # Startplatz
	('bollard', 12.0, -155.0, 0),   # Startplatz
	('bench', -20.0, -158.5, 0),   # Startplatz
	('bench', 20.0, -158.5, 0),   # Startplatz
	('vending', -29.0, -164.0, 270),   # Startplatz
	('vending', 29.0, -164.0, 90),   # Startplatz
	('bin', -24.0, -171.5, 0),   # Startplatz
	('bin', 24.0, -171.5, 0),   # Startplatz
	('ad_column', -40.0, 69.0, 180),   # Zone A (Süd)
	('vending', -40.0, 80.5, 180),   # Zone A (Süd)
	('ad_column', 44.0, 70.0, 180),   # Kai (Süd)
	('vending', 84.0, 70.0, 0),   # Kai Ost (Süd)
	('bench', -112.0, 51.0, 90),   # Ufergarten (Süd)
	('bench', 100.0, 70.0, 180),   # Kremlgarten (Süd)
	('crate', -76.0, 114.0, 180),   # Hof (Süd)
	('crate', -78.2, 114.0, 180),   # Hof (Süd)
	('crate', -76.0, 116.2, 180),   # Hof (Süd)
	('steam_vent', -74.0, 119.0, 180),   # Hof (Süd)
	('crate', -128.0, 145.0, 180),   # Fabrikhof (Süd)
	('crate', -130.2, 145.0, 180),   # Fabrikhof (Süd)
	('crate', -128.0, 142.8, 180),   # Fabrikhof (Süd)
	('bin', -144.0, 131.0, 180),   # Fabrikhof (Süd)
	('bag', -142.6, 131.4, 180),   # Fabrikhof (Süd)
	('steam_vent', -126.0, 131.0, 180),   # Fabrikhof (Süd)
	('bollard', -12.0, 155.0, 180),   # Startplatz (Süd)
	('bollard', 12.0, 155.0, 180),   # Startplatz (Süd)
	('bench', -20.0, 158.5, 180),   # Startplatz (Süd)
	('bench', 20.0, 158.5, 180),   # Startplatz (Süd)
	('vending', -29.0, 164.0, 270),   # Startplatz (Süd)
	('vending', 29.0, 164.0, 90),   # Startplatz (Süd)
	('bin', -24.0, 171.5, 180),   # Startplatz (Süd)
	('bin', 24.0, 171.5, 180),   # Startplatz (Süd)
]
POINTS = {
	'start_n': (0.0, -162.0),
	'pad_nw': (-18.0, -167.0),
	'pad_ne': (18.0, -167.0),
	'zone_a': (-40.0, -74.0),
	'north': (0.0, -32.0),
	'start_s': (0.0, 162.0),
	'pad_sw': (-18.0, 167.0),
	'pad_se': (18.0, 167.0),
	'zone_c': (-40.0, 74.0),
	'south': (0.0, 32.0),
	'zone_b': (36.0, 0.0),
	'portal': (19.0, 0.0),
	'belfry_door': (-76.0, 0.0),
	'chapel_door': (75.5, 0.0),
	'cloister': (-35.0, 0.0),
	'west_bridge': (-120.5, 0.0),
	'east_bridge': (120.5, 0.0),
	'crypt': (0.0, 0.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung) – die Leute holt sich das Spiel aus den Passanten (street_scenes.gd)
SCENES = [
	('preacher', 52.0, 0.0, 270),   # Prediger am Inselkopf Steg Ost, Blick zum Steg (Zeugen auf dem kürzesten Übergang)
	('food_stall', 20.0, -73.0, 0),   # Kai-Imbiss, Blick zur Kaistraße
	('fire_barrel', -134.0, -138.0, 0),   # Feuerfass im Fabrikhof
	('food_stall', 20.0, 73.0, 180),   # Kai-Imbiss, Blick zur Kaistraße (Süd)
	('fire_barrel', -134.0, 138.0, 180),   # Feuerfass im Fabrikhof (Süd)
]


# KELLER, TUNNEL, KIOSKS, HAUSBRÜCKEN – feste Werte: ("tunnel", Haus A, Haus B) · ("kiosk", Schwelle, Blick°, Haus) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (-84.0, 0.0), (0.0, 0.0)),   # Glockenturm B1 <-> Krypta: Hintertür in die Zentrale (Einbruch, Alarm), 62 m zwischen den Fassaden
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
