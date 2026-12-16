# STAR PLAZA (K9) – VERSUS-KARTE FÜR 2–4 SEITEN (Kartenstrang E4, 2026-11-23) – HANDGEBAUTE KARTE, NUR FESTE WERTE.
# Vorlage: tools/campaign/maps/ec09.py (EC09/CH09 TOKYO · SHIBA PLAZA) – ec09.py bleibt unverändert; hier steht keine
# Abhängigkeit davon. Was bleibt: achteckiger Ringplatz r 55 (jetzt als vier Bögen), die vier Diagonalen als Heimstraßen,
# Angriff aus den vier Ecken, vier Tokio-Viertel (Finanz NW, Tempel NO, Scramble SO, Shiba-Park SW) und die
# „Neun im Kreis“ (8 Strahlenstatuen r 9 um den Datenkern). Was fällt: die geraden Speichen bis zum Rand, der Scramble-
# Abzweig, alle 30 Häuser von ec09, die Lichtpfeiler swo_0145 (schwarze Monolithe). Was neu ist: DREHSCHEIBE – vier Nähte
# (Doppelreihen Torhaus 6 + Nahtturm 16 Etagen mit Brandwänden), vier Torplätze am Ring, vier Gartenteiche + Gartenhügel
# (sperren die Randgasse), vier Nahttunnel (B1), acht Hofbrücken (Etage 4), je Viertel ein GOKURAKU-Tor über der
# Heimstraße, zwei Hoftürme und ein Wahrzeichen hinter der Basis (Börsen-Videowand / Pagode / Neonbogen / Pavillon),
# Rasenring um die Statuenbühne des Ringplatzes. Der Funkmast aus ec09 entfällt (von oben unsichtbar, 1. Ladelauf).
# Symmetrie D4 (Spiegel an der Diagonale + Drehung 90°): ein Achtel (NNW) von Hand, die übrigen sieben als Spiegelbilder –
# alle 64 Häuser stehen unten ausgeschrieben. Entwurf/Prüfung/Plan: Arbeitsordner scratchpad karten/k9 (bau.py, BERICHT.md).
# Feld ±156 m (Inhalt ±144) = 0,097 km², 64 Häuser – FFA4-Regel ≤ 0,10 km² / ≤ 120 Häuser. x nach Osten, z nach SÜDEN.
SIZE = 340.0
GROUND = 'asphalt_lot'   # LOOK II 23.11.: alter Parkplatz-Asphalt statt Beton – Beton wurde unter Warmlicht + LUT beige-braun (Rissschlamm); nur Shader-Stil, Tempo gleich (GroundSurface.open_dirt nur bei 'dirt')
DUSK = 0.3   # Tageszeit: 0 tiefe Nacht … 1 Sonnenuntergang – LOOK 23.11.: Nacht wie TYCHO/Story-Karten (0,55 war braun-matschig)
NODES = {
	'O_NW': (-38.89, -38.89),
	'O_NE': (38.89, -38.89),
	'O_SE': (38.89, 38.89),
	'O_SW': (-38.89, 38.89),
	'B_NW': (-104.0, -104.0),
	'B_NE': (104.0, -104.0),
	'B_SE': (104.0, 104.0),
	'B_SW': (-104.0, 104.0),
}
# Ring: 4 Bögen O_NW → O_NE → O_SE → O_SW mit Formpunkt auf dem Kreis r 55 (Ecke als Bogen, kein Grad-2-Knoten);
# Heimstraßen (Diagonalen) bis zum Wendehammer B_* 31 m vor dem Start. Alle 'street' (9 m + 2 × 5,5 m, gleiche Gehwege).
ROADS = [
	('O_NW', 'O_NE', 'street', [(0.0, -55.0)]),
	('O_NE', 'O_SE', 'street', [(55.0, 0.0)]),
	('O_SE', 'O_SW', 'street', [(0.0, 55.0)]),
	('O_SW', 'O_NW', 'street', [(-55.0, 0.0)]),
	('O_NW', 'B_NW', 'street', []),
	('O_NE', 'B_NE', 'street', []),
	('O_SE', 'B_SE', 'street', []),
	('O_SW', 'B_SW', 'street', []),
]
# (Schlüssel, x, z, Breite an der Tür, Tiefe, Etagen, Türseite 0=+Z 1=+X 2=−Z 3=−X, Viertel, Laden, Fraktion[, extra])
# Typ je Spiegelgruppe gleich (8 Häuser): arkade/nudelbar sind öffentlich (kein BREAK-IN) und haben keine eigene Fassade –
# die Farbe kommt aus dem Viertel (finanz NW, tempel NO, vergnuegen SO, wohnen SW). Gleicher Haus-seed je Gruppe setzt
# star_plaza.py. Brandwände: Nahtreihen 0,4 m, Ringwarte/Torhaus 0,3 m (house_builder.PARTY_WALL 0,6 -> keine Tür).
HOUSES = [
	('', -6.95, -97.0, 13.5, 18.0, 6, 0, 'finanz', 'arkade', ''),   # SP1_NW: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', -97.0, -6.95, 13.5, 18.0, 6, 1, 'finanz', 'arkade', ''),   # SP1m_NW: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', 97.0, -6.95, 13.5, 18.0, 6, 3, 'tempel', 'arkade', ''),   # SP1_NE: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', 6.95, -97.0, 13.5, 18.0, 6, 0, 'tempel', 'arkade', ''),   # SP1m_NE: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', 6.95, 97.0, 13.5, 18.0, 6, 2, 'vergnuegen', 'arkade', ''),   # SP1_SE: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', 97.0, 6.95, 13.5, 18.0, 6, 3, 'vergnuegen', 'arkade', ''),   # SP1m_SE: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', -97.0, 6.95, 13.5, 18.0, 6, 1, 'wohnen', 'arkade', ''),   # SP1_SW: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', -6.95, 97.0, 13.5, 18.0, 6, 2, 'wohnen', 'arkade', ''),   # SP1m_SW: Torhaus: Nahtkopf, einzige Tür zum Torplatz, Dach über dem Torplatz
	('', -6.95, -114.0, 16.0, 13.5, 16, 3, 'finanz', 'nudelbar', ''),   # SP2_NW: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', -114.0, -6.95, 16.0, 13.5, 16, 2, 'finanz', 'nudelbar', ''),   # SP2m_NW: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', 114.0, -6.95, 16.0, 13.5, 16, 2, 'tempel', 'nudelbar', ''),   # SP2_NE: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', 6.95, -114.0, 16.0, 13.5, 16, 1, 'tempel', 'nudelbar', ''),   # SP2m_NE: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', 6.95, 114.0, 16.0, 13.5, 16, 1, 'vergnuegen', 'nudelbar', ''),   # SP2_SE: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', 114.0, 6.95, 16.0, 13.5, 16, 0, 'vergnuegen', 'nudelbar', ''),   # SP2m_SE: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', -114.0, 6.95, 16.0, 13.5, 16, 0, 'wohnen', 'nudelbar', ''),   # SP2_SW: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', -6.95, 114.0, 16.0, 13.5, 16, 3, 'wohnen', 'nudelbar', ''),   # SP2m_SW: Nahtturm: Westtür in den Hof, Nordtür zum Teich
	('', -23.0, -80.0, 18.0, 20.0, 5, 0, 'finanz', 'arkade', ''),   # RH_NW: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', -80.0, -23.0, 18.0, 20.0, 5, 1, 'finanz', 'arkade', ''),   # RHm_NW: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', 80.0, -23.0, 18.0, 20.0, 5, 3, 'tempel', 'arkade', ''),   # RH_NE: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', 23.0, -80.0, 18.0, 20.0, 5, 0, 'tempel', 'arkade', ''),   # RHm_NE: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', 23.0, 80.0, 18.0, 20.0, 5, 2, 'vergnuegen', 'arkade', ''),   # RH_SE: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', 80.0, 23.0, 18.0, 20.0, 5, 3, 'vergnuegen', 'arkade', ''),   # RHm_SE: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', -80.0, 23.0, 18.0, 20.0, 5, 1, 'wohnen', 'arkade', ''),   # RH_SW: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', -23.0, 80.0, 18.0, 20.0, 5, 2, 'wohnen', 'arkade', ''),   # RHm_SW: Ringwarte: Spielhalle am Torplatz, Dach über Ring und Torplatz
	('', -48.0, -82.0, 16.0, 16.0, 13, 0, 'finanz', 'nudelbar', ''),   # GT_NW: Torturm: rahmt die Heimstraße am Ring
	('', -82.0, -48.0, 16.0, 16.0, 13, 1, 'finanz', 'nudelbar', ''),   # GTm_NW: Torturm: rahmt die Heimstraße am Ring
	('', 82.0, -48.0, 16.0, 16.0, 13, 3, 'tempel', 'nudelbar', ''),   # GT_NE: Torturm: rahmt die Heimstraße am Ring
	('', 48.0, -82.0, 16.0, 16.0, 13, 0, 'tempel', 'nudelbar', ''),   # GTm_NE: Torturm: rahmt die Heimstraße am Ring
	('', 48.0, 82.0, 16.0, 16.0, 13, 2, 'vergnuegen', 'nudelbar', ''),   # GT_SE: Torturm: rahmt die Heimstraße am Ring
	('', 82.0, 48.0, 16.0, 16.0, 13, 3, 'vergnuegen', 'nudelbar', ''),   # GTm_SE: Torturm: rahmt die Heimstraße am Ring
	('', -82.0, 48.0, 16.0, 16.0, 13, 1, 'wohnen', 'nudelbar', ''),   # GT_SW: Torturm: rahmt die Heimstraße am Ring
	('', -48.0, 82.0, 16.0, 16.0, 13, 2, 'wohnen', 'nudelbar', ''),   # GTm_SW: Torturm: rahmt die Heimstraße am Ring
	('', -36.0, -104.0, 16.0, 16.0, 8, 3, 'finanz', 'nudelbar', '', {'basement': 1}),   # T_NW: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', -104.0, -36.0, 16.0, 16.0, 8, 2, 'finanz', 'nudelbar', '', {'basement': 1}),   # Tm_NW: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', 104.0, -36.0, 16.0, 16.0, 8, 2, 'tempel', 'nudelbar', '', {'basement': 1}),   # T_NE: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', 36.0, -104.0, 16.0, 16.0, 8, 1, 'tempel', 'nudelbar', '', {'basement': 1}),   # Tm_NE: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', 36.0, 104.0, 16.0, 16.0, 8, 1, 'vergnuegen', 'nudelbar', '', {'basement': 1}),   # T_SE: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', 104.0, 36.0, 16.0, 16.0, 8, 0, 'vergnuegen', 'nudelbar', '', {'basement': 1}),   # Tm_SE: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', -104.0, 36.0, 16.0, 16.0, 8, 0, 'wohnen', 'nudelbar', '', {'basement': 1}),   # T_SW: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', -36.0, 104.0, 16.0, 16.0, 8, 3, 'wohnen', 'nudelbar', '', {'basement': 1}),   # Tm_SW: Tunnelhaus: Keller B1, Nahttunnel, Hofbrücke Etage 4
	('', -76.0, -108.0, 16.0, 16.0, 10, 3, 'finanz', 'nudelbar', ''),   # MT_NW: Mittelturm: Deckung an der Heimstraße
	('', -108.0, -76.0, 16.0, 16.0, 10, 2, 'finanz', 'nudelbar', ''),   # MTm_NW: Mittelturm: Deckung an der Heimstraße
	('', 108.0, -76.0, 16.0, 16.0, 10, 2, 'tempel', 'nudelbar', ''),   # MT_NE: Mittelturm: Deckung an der Heimstraße
	('', 76.0, -108.0, 16.0, 16.0, 10, 1, 'tempel', 'nudelbar', ''),   # MTm_NE: Mittelturm: Deckung an der Heimstraße
	('', 76.0, 108.0, 16.0, 16.0, 10, 1, 'vergnuegen', 'nudelbar', ''),   # MT_SE: Mittelturm: Deckung an der Heimstraße
	('', 108.0, 76.0, 16.0, 16.0, 10, 0, 'vergnuegen', 'nudelbar', ''),   # MTm_SE: Mittelturm: Deckung an der Heimstraße
	('', -108.0, 76.0, 16.0, 16.0, 10, 0, 'wohnen', 'nudelbar', ''),   # MT_SW: Mittelturm: Deckung an der Heimstraße
	('', -76.0, 108.0, 16.0, 16.0, 10, 3, 'wohnen', 'nudelbar', ''),   # MTm_SW: Mittelturm: Deckung an der Heimstraße
	('', -88.0, -134.0, 24.0, 14.0, 6, 0, 'finanz', 'nudelbar', ''),   # EH1_NW: Rahmenhaus am Vorplatz
	('', -134.0, -88.0, 24.0, 14.0, 6, 1, 'finanz', 'nudelbar', ''),   # EH1m_NW: Rahmenhaus am Vorplatz
	('', 134.0, -88.0, 24.0, 14.0, 6, 3, 'tempel', 'nudelbar', ''),   # EH1_NE: Rahmenhaus am Vorplatz
	('', 88.0, -134.0, 24.0, 14.0, 6, 0, 'tempel', 'nudelbar', ''),   # EH1m_NE: Rahmenhaus am Vorplatz
	('', 88.0, 134.0, 24.0, 14.0, 6, 2, 'vergnuegen', 'nudelbar', ''),   # EH1_SE: Rahmenhaus am Vorplatz
	('', 134.0, 88.0, 24.0, 14.0, 6, 3, 'vergnuegen', 'nudelbar', ''),   # EH1m_SE: Rahmenhaus am Vorplatz
	('', -134.0, 88.0, 24.0, 14.0, 6, 1, 'wohnen', 'nudelbar', ''),   # EH1_SW: Rahmenhaus am Vorplatz
	('', -88.0, 134.0, 24.0, 14.0, 6, 2, 'wohnen', 'nudelbar', ''),   # EH1m_SW: Rahmenhaus am Vorplatz
	('', -58.0, -131.5, 16.0, 19.0, 4, 0, 'finanz', 'arkade', ''),   # EH2_NW: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', -131.5, -58.0, 16.0, 19.0, 4, 1, 'finanz', 'arkade', ''),   # EH2m_NW: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', 131.5, -58.0, 16.0, 19.0, 4, 3, 'tempel', 'arkade', ''),   # EH2_NE: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', 58.0, -131.5, 16.0, 19.0, 4, 0, 'tempel', 'arkade', ''),   # EH2m_NE: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', 58.0, 131.5, 16.0, 19.0, 4, 2, 'vergnuegen', 'arkade', ''),   # EH2_SE: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', 131.5, 58.0, 16.0, 19.0, 4, 3, 'vergnuegen', 'arkade', ''),   # EH2m_SE: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', -131.5, 58.0, 16.0, 19.0, 4, 1, 'wohnen', 'arkade', ''),   # EH2_SW: Randhaus am Garten: sperrt den Randblick Start <-> Start
	('', -58.0, 131.5, 16.0, 19.0, 4, 2, 'wohnen', 'arkade', ''),   # EH2m_SW: Randhaus am Garten: sperrt den Randblick Start <-> Start
]
# Gartenteiche (je Naht zwei Hälften, x −16..16, z −138..−121 und gedreht) + 8 Becken auf dem Ringplatz (22,5°-Linien,
# r 26, Achteck r 4 – nicht auf den Anmarschlinien). Wasser ist begehbar (Waten, Tempo × 0,5).
WATER = [
	[(-16.0, -138.0), (0.0, -138.0), (0.0, -121.0), (-16.0, -121.0)],
	[(138.0, -16.0), (138.0, 0.0), (121.0, 0.0), (121.0, -16.0)],
	[(16.0, 138.0), (0.0, 138.0), (0.0, 121.0), (16.0, 121.0)],
	[(-138.0, 16.0), (-138.0, 0.0), (-121.0, 0.0), (-121.0, 16.0)],
	[(-138.0, -16.0), (-138.0, 0.0), (-121.0, 0.0), (-121.0, -16.0)],
	[(16.0, -138.0), (0.0, -138.0), (0.0, -121.0), (16.0, -121.0)],
	[(138.0, 16.0), (138.0, 0.0), (121.0, 0.0), (121.0, 16.0)],
	[(-16.0, 138.0), (0.0, 138.0), (0.0, 121.0), (-16.0, 121.0)],
	[(-6.25, -22.49), (-8.42, -20.33), (-11.48, -20.33), (-13.65, -22.49), (-13.65, -25.55), (-11.48, -27.72), (-8.42, -27.72), (-6.25, -25.55)],   # Becken Ringplatz
	[(27.72, -8.42), (25.55, -6.25), (22.49, -6.25), (20.33, -8.42), (20.33, -11.48), (22.49, -13.65), (25.55, -13.65), (27.72, -11.48)],   # Becken Ringplatz
	[(13.65, 25.55), (11.48, 27.72), (8.42, 27.72), (6.25, 25.55), (6.25, 22.49), (8.42, 20.33), (11.48, 20.33), (13.65, 22.49)],   # Becken Ringplatz
	[(-20.33, 11.48), (-22.49, 13.65), (-25.55, 13.65), (-27.72, 11.48), (-27.72, 8.42), (-25.55, 6.25), (-22.49, 6.25), (-20.33, 8.42)],   # Becken Ringplatz
	[(-20.33, -8.42), (-22.49, -6.25), (-25.55, -6.25), (-27.72, -8.42), (-27.72, -11.48), (-25.55, -13.65), (-22.49, -13.65), (-20.33, -11.48)],   # Becken Ringplatz
	[(13.65, -22.49), (11.48, -20.33), (8.42, -20.33), (6.25, -22.49), (6.25, -25.55), (8.42, -27.72), (11.48, -27.72), (13.65, -25.55)],   # Becken Ringplatz
	[(27.72, 11.48), (25.55, 13.65), (22.49, 13.65), (20.33, 11.48), (20.33, 8.42), (22.49, 6.25), (25.55, 6.25), (27.72, 8.42)],   # Becken Ringplatz
	[(-6.25, 25.55), (-8.42, 27.72), (-11.48, 27.72), (-13.65, 25.55), (-13.65, 22.49), (-11.48, 20.33), (-8.42, 20.33), (-6.25, 22.49)],   # Becken Ringplatz
]
GRASS = [
	[(-46.0, -142.0), (-16.0, -142.0), (-16.0, -124.0), (-46.0, -124.0)],
	[(142.0, -46.0), (142.0, -16.0), (124.0, -16.0), (124.0, -46.0)],
	[(46.0, 142.0), (16.0, 142.0), (16.0, 124.0), (46.0, 124.0)],
	[(-142.0, 46.0), (-142.0, 16.0), (-124.0, 16.0), (-124.0, 46.0)],
	[(-142.0, -46.0), (-142.0, -16.0), (-124.0, -16.0), (-124.0, -46.0)],
	[(46.0, -142.0), (16.0, -142.0), (16.0, -124.0), (46.0, -124.0)],
	[(142.0, 46.0), (142.0, 16.0), (124.0, 16.0), (124.0, 46.0)],
	[(-46.0, 142.0), (-16.0, 142.0), (-16.0, 124.0), (-46.0, 124.0)],
	[(-16.0, -142.0), (0.0, -142.0), (0.0, -138.0), (-16.0, -138.0)],
	[(142.0, -16.0), (142.0, 0.0), (138.0, 0.0), (138.0, -16.0)],
	[(16.0, 142.0), (0.0, 142.0), (0.0, 138.0), (16.0, 138.0)],
	[(-142.0, 16.0), (-142.0, 0.0), (-138.0, 0.0), (-138.0, 16.0)],
	[(-142.0, -16.0), (-142.0, 0.0), (-138.0, 0.0), (-138.0, -16.0)],
	[(16.0, -142.0), (0.0, -142.0), (0.0, -138.0), (16.0, -138.0)],
	[(142.0, 16.0), (142.0, 0.0), (138.0, 0.0), (138.0, 16.0)],
	[(-16.0, 142.0), (0.0, 142.0), (0.0, 138.0), (-16.0, 138.0)],
	[(-65.0, -117.0), (-47.0, -117.0), (-47.0, -95.0), (-65.0, -95.0)],
	[(117.0, -65.0), (117.0, -47.0), (95.0, -47.0), (95.0, -65.0)],
	[(65.0, 117.0), (47.0, 117.0), (47.0, 95.0), (65.0, 95.0)],
	[(-117.0, 65.0), (-117.0, 47.0), (-95.0, 47.0), (-95.0, 65.0)],
	[(-117.0, -65.0), (-117.0, -47.0), (-95.0, -47.0), (-95.0, -65.0)],
	[(65.0, -117.0), (47.0, -117.0), (47.0, -95.0), (65.0, -95.0)],
	[(117.0, 65.0), (117.0, 47.0), (95.0, 47.0), (95.0, 65.0)],
	[(-65.0, 117.0), (-47.0, 117.0), (-47.0, 95.0), (-65.0, 95.0)],
	[(-100.0, -126.0), (-76.0, -126.0), (-76.0, -121.0), (-100.0, -121.0)],
	[(126.0, -100.0), (126.0, -76.0), (121.0, -76.0), (121.0, -100.0)],
	[(100.0, 126.0), (76.0, 126.0), (76.0, 121.0), (100.0, 121.0)],
	[(-126.0, 100.0), (-126.0, 76.0), (-121.0, 76.0), (-121.0, 100.0)],
	[(-126.0, -100.0), (-126.0, -76.0), (-121.0, -76.0), (-121.0, -100.0)],
	[(100.0, -126.0), (76.0, -126.0), (76.0, -121.0), (100.0, -121.0)],
	[(126.0, 100.0), (126.0, 76.0), (121.0, 76.0), (121.0, 100.0)],
	[(-100.0, 126.0), (-76.0, 126.0), (-76.0, 121.0), (-100.0, 121.0)],
	[(-130.0, -142.0), (-101.0, -142.0), (-101.0, -138.0), (-130.0, -138.0)],
	[(142.0, -130.0), (142.0, -101.0), (138.0, -101.0), (138.0, -130.0)],
	[(130.0, 142.0), (101.0, 142.0), (101.0, 138.0), (130.0, 138.0)],
	[(-142.0, 130.0), (-142.0, 101.0), (-138.0, 101.0), (-138.0, 130.0)],
	[(-142.0, -130.0), (-142.0, -101.0), (-138.0, -101.0), (-138.0, -130.0)],
	[(130.0, -142.0), (101.0, -142.0), (101.0, -138.0), (130.0, -138.0)],
	[(142.0, 130.0), (142.0, 101.0), (138.0, 101.0), (138.0, 130.0)],
	[(-130.0, 142.0), (-101.0, 142.0), (-101.0, 138.0), (-130.0, 138.0)],
	[(-142.0, -142.0), (-130.0, -142.0), (-130.0, -130.0), (-142.0, -130.0)],
	[(142.0, -142.0), (142.0, -130.0), (130.0, -130.0), (130.0, -142.0)],
	[(142.0, 142.0), (130.0, 142.0), (130.0, 130.0), (142.0, 130.0)],
	[(-142.0, 142.0), (-142.0, 130.0), (-130.0, 130.0), (-130.0, 142.0)],
	[(0.0, -21.0), (0.0, -41.0), (-15.69, -37.88), (-8.04, -19.4)],
	[(-8.04, -19.4), (-15.69, -37.88), (-28.99, -28.99), (-14.85, -14.85)],
	[(-14.85, -14.85), (-28.99, -28.99), (-37.88, -15.69), (-19.4, -8.04)],
	[(-19.4, -8.04), (-37.88, -15.69), (-41.0, 0.0), (-21.0, 0.0)],
	[(-21.0, 0.0), (-41.0, 0.0), (-37.88, 15.69), (-19.4, 8.04)],
	[(-19.4, 8.04), (-37.88, 15.69), (-28.99, 28.99), (-14.85, 14.85)],
	[(-14.85, 14.85), (-28.99, 28.99), (-15.69, 37.88), (-8.04, 19.4)],
	[(-8.04, 19.4), (-15.69, 37.88), (0.0, 41.0), (0.0, 21.0)],
	[(0.0, 21.0), (0.0, 41.0), (15.69, 37.88), (8.04, 19.4)],
	[(8.04, 19.4), (15.69, 37.88), (28.99, 28.99), (14.85, 14.85)],
	[(14.85, 14.85), (28.99, 28.99), (37.88, 15.69), (19.4, 8.04)],
	[(19.4, 8.04), (37.88, 15.69), (41.0, 0.0), (21.0, 0.0)],
	[(21.0, 0.0), (41.0, 0.0), (37.88, -15.69), (19.4, -8.04)],
	[(19.4, -8.04), (37.88, -15.69), (28.99, -28.99), (14.85, -14.85)],
	[(14.85, -14.85), (28.99, -28.99), (15.69, -37.88), (8.04, -19.4)],
	[(8.04, -19.4), (15.69, -37.88), (0.0, -41.0), (0.0, -21.0)],
]
FACES = [(0.0, 12.0, 'ground')]   # Innenplatz im Ring: Becken -> kein Pflaster, keine Platzlaternen im Wasser
# Gartenhügel hinter jedem Teich in der Randgasse: Hang > 25° sperrt den Weg außen um die Naht (Gelände zählt nicht zum Feld)
TERRAIN = [
	('hill', 0.0, -150.0, 12.0, 9.0),
	('hill', 150.0, 0.0, 12.0, 9.0),
	('hill', 0.0, 150.0, 12.0, 9.0),
	('hill', -150.0, 0.0, 12.0, 9.0),
]
# (Asset, x, z, Drehung, unzerstörbar) – Kulisse zerstörbar (False). Maße im Spielmaßstab 1,3 (Masten/Gleise 1,0).
OBJECTS = [
	('swo_0017', 0.0, -9.0, 180.0, False),   # Ringplatz: Strahlenstatue r 9 (Achse), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', 9.0, 0.0, 90.0, False),   # Ringplatz: Strahlenstatue r 9 (Achse), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', 0.0, 9.0, 0.0, False),   # Ringplatz: Strahlenstatue r 9 (Achse), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', -9.0, 0.0, 270.0, False),   # Ringplatz: Strahlenstatue r 9 (Achse), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', -6.36, -6.36, 225.0, False),   # Ringplatz: Strahlenstatue r 9 (Diagonale), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', 6.36, -6.36, 135.0, False),   # Ringplatz: Strahlenstatue r 9 (Diagonale), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', 6.36, 6.36, 45.0, False),   # Ringplatz: Strahlenstatue r 9 (Diagonale), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0017', -6.36, 6.36, 315.0, False),   # Ringplatz: Strahlenstatue r 9 (Diagonale), Blick nach außen – helle Fassung swo_0017 (= swo_0098 um 180° gedreht, ohne Glas), Drehung +180°
	('swo_0201', -55.86, -55.86, 45.0, False),   # Viertel-Tor: GOKURAKU-Bogen über der Heimstraße (15,8 m)
	('swo_0201', 55.86, -55.86, 315.0, False),   # Viertel-Tor: GOKURAKU-Bogen über der Heimstraße (15,8 m)
	('swo_0201', 55.86, 55.86, 45.0, False),   # Viertel-Tor: GOKURAKU-Bogen über der Heimstraße (15,8 m)
	('swo_0201', -55.86, 55.86, 315.0, False),   # Viertel-Tor: GOKURAKU-Bogen über der Heimstraße (15,8 m)
	('swo_0426', -21.21, -21.21, 45.0, False),   # Absperrung quer zur Diagonale am Platzrand (Sichtschutz Start <-> Start)
	('swo_0426', 21.21, -21.21, 315.0, False),   # Absperrung quer zur Diagonale am Platzrand (Sichtschutz Start <-> Start)
	('swo_0426', 21.21, 21.21, 225.0, False),   # Absperrung quer zur Diagonale am Platzrand (Sichtschutz Start <-> Start)
	('swo_0426', -21.21, 21.21, 135.0, False),   # Absperrung quer zur Diagonale am Platzrand (Sichtschutz Start <-> Start)
	('swo_0387', -56.0, -106.0, 0.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0089', 106.0, -56.0, 270.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0309', 56.0, 106.0, 180.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0545', -106.0, 56.0, 90.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0387', -106.0, -56.0, 90.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0089', 56.0, -106.0, 0.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0309', 106.0, 56.0, 270.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0545', -56.0, 106.0, 180.0, False),   # Hofturm 7,6 × 6,5 × 15 m (Viertel-Textur)
	('swo_0194', -137.0, -137.0, 45.0, False),   # Wahrzeichen hinter der Basis: Videowand 18,9 × 2,3 × 10 m (Börsenschirm)
	('swo_0089', 137.0, -137.0, 0.0, False),   # Wahrzeichen hinter der Basis: Pagode 7,6 × 6,5 × 15 m
	('swo_0124', 137.0, 137.0, 45.0, False),   # Wahrzeichen hinter der Basis: rote Anime-Leuchtschrift zwischen Stahlgittertürmen 11,0 × 2,0 × 8,5 m (LOOK II: statt des 5. GOKURAKU swo_0270, gleiche Bauart/Grundfläche, Schrift beidseitig)
	('swo_0167', -137.0, 137.0, 0.0, False),   # Wahrzeichen hinter der Basis: weißer Parkpavillon 9,1 × 9,1 × 5,6 m
]
# (Art, x, z, Drehung) – Deckung: Automat 1,9 m, Litfaßsäule 2,8 m (LAYER_BUILDINGS); nie auf Gehwegen, nie vor Türen.
# LOOK 23.11.: Die REIHENFOLGE ist Absicht – city_edits baut die Requisiten mit eigenem Würfel in Listenfolge, und die
# Leuchtkante jedes Kübels zieht ihre Farbe daraus (Züge: Kübel 1, Laterne 1, Automat 5, Litfaßsäule 7, Bank 0). So trägt
# jeder Kübel die Farbe seines Viertels (NW Cyan, NO Amber, SO Violett, SW Grün). Nicht umsortieren, ohne
# scratchpad karten/k9/look/bau_look.py neu laufen zu lassen; Stellen und Arten sind dieselben wie vor dem Look-Pass.
# LOOK II 23.11.: Laternen nur VERSCHOBEN (Lichtstern r 12/17, Ecklaternen aus dem Rasen) – die Reihenfolge bleibt; die Dampfgullis (kein Zug) stehen am Ende.
PROPS = [
	('planter', 134.0, -30.0, 270.0),   # Kübelkante Amber (NE)
	('street_light', -20.0, -118.0, 0.0),
	('planter', -30.0, -134.0, 0.0),   # Kübelkante Cyan (NW)
	('planter', -134.0, -30.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', 30.0, -134.0, 0.0),   # Kübelkante Amber (NE)
	('planter', 30.0, 134.0, 180.0),   # Kübelkante Violett (SE)
	('planter', 134.0, 30.0, 270.0),   # Kübelkante Violett (SE)
	('planter', 128.0, -40.0, 270.0),   # Kübelkante Amber (NE)
	('planter', -40.0, -128.0, 0.0),   # Kübelkante Cyan (NW)
	('planter', 40.0, -128.0, 0.0),   # Kübelkante Amber (NE)
	('planter', -128.0, -40.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', 126.0, -22.0, 270.0),   # Kübelkante Amber (NE)
	('planter', -134.0, 30.0, 90.0),   # Kübelkante Grün (SW)
	('planter', 22.0, -126.0, 0.0),   # Kübelkante Amber (NE)
	('planter', -22.0, -126.0, 0.0),   # Kübelkante Cyan (NW)
	('planter', 116.0, -52.0, 270.0),   # Kübelkante Amber (NE)
	('planter', 52.0, -116.0, 0.0),   # Kübelkante Amber (NE)
	('street_light', 118.0, -20.0, 270.0),
	('street_light', 20.0, 118.0, 180.0),
	('planter', -30.0, 134.0, 180.0),   # Kübelkante Grün (SW)
	('street_light', -118.0, 20.0, 90.0),
	('street_light', -118.0, -20.0, 90.0),
	('planter', 96.0, -62.0, 270.0),   # Kübelkante Amber (NE)
	('planter', -128.0, 40.0, 90.0),   # Kübelkante Grün (SW)
	('street_light', 20.0, -118.0, 0.0),
	('planter', 62.0, -96.0, 0.0),   # Kübelkante Amber (NE)
	('planter', -40.0, 128.0, 180.0),   # Kübelkante Grün (SW)
	('planter', -126.0, -22.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', -126.0, 22.0, 90.0),   # Kübelkante Grün (SW)
	('planter', 40.0, 128.0, 180.0),   # Kübelkante Violett (SE)
	('street_light', 118.0, 20.0, 270.0),
	('planter', 121.5, -95.0, 270.0),   # Kübelkante Amber (NE)
	('planter', 128.0, 40.0, 270.0),   # Kübelkante Violett (SE)
	('street_light', -20.0, 118.0, 180.0),
	('planter', -22.0, 126.0, 180.0),   # Kübelkante Grün (SW)
	('planter', -52.0, -116.0, 0.0),   # Kübelkante Cyan (NW)
	('planter', 22.0, 126.0, 180.0),   # Kübelkante Violett (SE)
	('street_light', -64.0, -86.0, 0.0),
	('planter', -116.0, -52.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', -62.0, -96.0, 0.0),   # Kübelkante Cyan (NW)
	('street_light', 86.0, -64.0, 270.0),
	('street_light', 64.0, 86.0, 180.0),
	('planter', -96.0, -62.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', 95.0, -121.5, 0.0),   # Kübelkante Amber (NE)
	('planter', -116.0, 52.0, 90.0),   # Kübelkante Grün (SW)
	('street_light', -86.0, 64.0, 90.0),
	('planter', 121.5, -81.0, 270.0),   # Kübelkante Amber (NE)
	('planter', 81.0, -121.5, 0.0),   # Kübelkante Amber (NE)
	('planter', -95.0, -121.5, 0.0),   # Kübelkante Cyan (NW)
	('street_light', -86.0, -64.0, 90.0),
	('planter', -121.5, -95.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', -52.0, 116.0, 180.0),   # Kübelkante Grün (SW)
	('planter', -96.0, 62.0, 90.0),   # Kübelkante Grün (SW)
	('planter', -81.0, -121.5, 0.0),   # Kübelkante Cyan (NW)
	('planter', 140.0, -121.0, 270.0),   # Kübelkante Amber (NE)
	('planter', -62.0, 96.0, 180.0),   # Kübelkante Grün (SW)
	('planter', 121.0, -140.0, 0.0),   # Kübelkante Amber (NE)
	('planter', 140.0, -108.0, 270.0),   # Kübelkante Amber (NE)
	('street_light', 64.0, -86.0, 0.0),
	('planter', 126.0, 22.0, 270.0),   # Kübelkante Violett (SE)
	('street_light', 86.0, 64.0, 270.0),
	('planter', -121.5, 95.0, 90.0),   # Kübelkante Grün (SW)
	('street_light', -64.0, 86.0, 180.0),
	('planter', 108.0, -140.0, 0.0),   # Kübelkante Amber (NE)
	('planter', -121.5, -81.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', -121.0, -140.0, 0.0),   # Kübelkante Cyan (NW)
	('planter', 30.03, -12.44, 270.0),   # Ringplatz · Kübelkante Amber (NE)
	('planter', 52.0, 116.0, 180.0),   # Kübelkante Violett (SE)
	('street_light', -123.17, -123.17, 0.0),   # Vorplatz: Laterne auf der Diagonale 4 m vor der Startmitte (LOOK II: vorher im Eckrasen = Lime-Fleck)
	('planter', -95.0, 121.5, 180.0),   # Kübelkante Grün (SW)
	('planter', -140.0, -121.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', 116.0, 52.0, 270.0),   # Kübelkante Violett (SE)
	('street_light', 123.17, -123.17, 270.0),   # Vorplatz: Laterne auf der Diagonale 4 m vor der Startmitte (LOOK II: vorher im Eckrasen = Lime-Fleck)
	('planter', -108.0, -140.0, 0.0),   # Kübelkante Cyan (NW)
	('street_light', 123.17, 123.17, 180.0),   # Vorplatz: Laterne auf der Diagonale 4 m vor der Startmitte (LOOK II: vorher im Eckrasen = Lime-Fleck)
	('planter', -121.5, 81.0, 90.0),   # Kübelkante Grün (SW)
	('planter', 12.44, -30.03, 0.0),   # Ringplatz · Kübelkante Amber (NE)
	('planter', -81.0, 121.5, 180.0),   # Kübelkante Grün (SW)
	('street_light', -123.17, 123.17, 90.0),   # Vorplatz: Laterne auf der Diagonale 4 m vor der Startmitte (LOOK II: vorher im Eckrasen = Lime-Fleck)
	('planter', -140.0, 121.0, 90.0),   # Kübelkante Grün (SW)
	('planter', 62.0, 96.0, 180.0),   # Kübelkante Violett (SE)
	('planter', -140.0, -108.0, 90.0),   # Kübelkante Cyan (NW)
	('planter', -121.0, 140.0, 180.0),   # Kübelkante Grün (SW)
	('planter', -140.0, 108.0, 90.0),   # Kübelkante Grün (SW)
	('planter', 122.0, -109.0, 270.0),   # Vorplatz · Kübelkante Amber (NE)
	('planter', -12.44, -30.03, 0.0),   # Ringplatz · Kübelkante Cyan (NW)
	('planter', -30.03, -12.44, 90.0),   # Ringplatz · Kübelkante Cyan (NW)
	('planter', 109.0, -122.0, 0.0),   # Vorplatz · Kübelkante Amber (NE)
	('planter', 96.0, 62.0, 270.0),   # Kübelkante Violett (SE)
	('planter', -109.0, -122.0, 0.0),   # Vorplatz · Kübelkante Cyan (NW)
	('planter', 95.0, 121.5, 180.0),   # Kübelkante Violett (SE)
	('street_light', 15.71, 6.51, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('planter', -108.0, 140.0, 180.0),   # Kübelkante Grün (SW)
	('planter', -30.03, 12.44, 90.0),   # Ringplatz · Kübelkante Grün (SW)
	('planter', -122.0, -109.0, 90.0),   # Vorplatz · Kübelkante Cyan (NW)
	('planter', 121.5, 95.0, 270.0),   # Kübelkante Violett (SE)
	('planter', 81.0, 121.5, 180.0),   # Kübelkante Violett (SE)
	('street_light', 6.51, 15.71, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('planter', 121.5, 81.0, 270.0),   # Kübelkante Violett (SE)
	('planter', -12.44, 30.03, 180.0),   # Ringplatz · Kübelkante Grün (SW)
	('street_light', -6.51, 15.71, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('street_light', -15.71, 6.51, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('street_light', -15.71, -6.51, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('street_light', -6.51, -15.71, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('street_light', 6.51, -15.71, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('planter', -122.0, 109.0, 90.0),   # Vorplatz · Kübelkante Grün (SW)
	('street_light', 15.71, -6.51, 0.0),   # Ringplatz: Lichtstern – äußerer Kegel r 17 (22,5°-Linie, zwischen Säule r 15 und Bank r 19, 4 m vor dem Rasen)
	('street_light', 11.09, 4.59, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('planter', -109.0, 122.0, 180.0),   # Vorplatz · Kübelkante Grün (SW)
	('street_light', 4.59, 11.09, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', -4.59, 11.09, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', -11.09, 4.59, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', -11.09, -4.59, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', -4.59, -11.09, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', 4.59, -11.09, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', 11.09, -4.59, 0.0),   # Ringplatz: Lichtstern – innerer Kegel r 12 (22,5°-Linie, zwischen Statuenring r 9 und Säule r 15)
	('street_light', -115.0, -121.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('street_light', 121.0, -115.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('street_light', 115.0, 121.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('street_light', -121.0, 115.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('planter', 121.0, 140.0, 180.0),   # Kübelkante Violett (SE)
	('street_light', -121.0, -115.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('street_light', 115.0, -121.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('planter', 140.0, 121.0, 270.0),   # Kübelkante Violett (SE)
	('street_light', 121.0, 115.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('street_light', -115.0, 121.0, 0.0),   # Vorplatz: Laterne vor der Basis
	('vending', -11.0, -72.0, 0.0),
	('vending', 72.0, -11.0, 270.0),
	('vending', 11.0, 72.0, 180.0),
	('planter', 108.0, 140.0, 180.0),   # Kübelkante Violett (SE)
	('vending', -72.0, 11.0, 90.0),
	('vending', -72.0, -11.0, 90.0),
	('vending', 11.0, -72.0, 0.0),
	('vending', 72.0, 11.0, 270.0),
	('planter', 140.0, 108.0, 270.0),   # Kübelkante Violett (SE)
	('vending', -11.0, 72.0, 180.0),
	('planter', 12.44, 30.03, 180.0),   # Ringplatz · Kübelkante Violett (SE)
	('vending', 0.0, -30.0, 180.0),   # Ringplatz
	('vending', 30.0, 0.0, 90.0),   # Ringplatz
	('vending', 0.0, 30.0, 0.0),   # Ringplatz
	('vending', -30.0, 0.0, 270.0),   # Ringplatz
	('vending', -133.0, -114.0, 90.0),   # Vorplatz
	('planter', 30.03, 12.44, 270.0),   # Ringplatz · Kübelkante Violett (SE)
	('vending', 114.0, -133.0, 0.0),   # Vorplatz
	('vending', 133.0, 114.0, 270.0),   # Vorplatz
	('vending', -114.0, 133.0, 180.0),   # Vorplatz
	('vending', -114.0, -133.0, 0.0),   # Vorplatz
	('planter', 109.0, 122.0, 180.0),   # Vorplatz · Kübelkante Violett (SE)
	('vending', 133.0, -114.0, 270.0),   # Vorplatz
	('vending', 114.0, 133.0, 180.0),   # Vorplatz
	('vending', -133.0, 114.0, 90.0),   # Vorplatz
	('ad_column', -20.0, -100.0, 0.0),
	('ad_column', 100.0, -20.0, 270.0),
	('ad_column', 20.0, 100.0, 180.0),
	('ad_column', -100.0, 20.0, 90.0),
	('ad_column', -100.0, -20.0, 90.0),
	('ad_column', 20.0, -100.0, 0.0),
	('ad_column', 100.0, 20.0, 270.0),
	('planter', 122.0, 109.0, 270.0),   # Vorplatz · Kübelkante Violett (SE)
	('ad_column', -20.0, 100.0, 180.0),
	('ad_column', 0.0, -84.0, 0.0),
	('ad_column', 84.0, 0.0, 270.0),
	('ad_column', 0.0, 84.0, 180.0),
	('ad_column', -84.0, 0.0, 90.0),
	('ad_column', -5.74, -13.86, 0.0),   # Ringplatz
	('ad_column', 13.86, -5.74, 270.0),   # Ringplatz
	('ad_column', 5.74, 13.86, 180.0),   # Ringplatz
	('ad_column', -13.86, 5.74, 90.0),   # Ringplatz
	('ad_column', -13.86, -5.74, 90.0),   # Ringplatz
	('ad_column', 5.74, -13.86, 0.0),   # Ringplatz
	('ad_column', 13.86, 5.74, 270.0),   # Ringplatz
	('ad_column', -5.74, 13.86, 180.0),   # Ringplatz
	('ad_column', -116.8, -125.3, 0.0),   # Vorplatz
	('ad_column', 125.3, -116.8, 270.0),   # Vorplatz
	('ad_column', 116.8, 125.3, 180.0),   # Vorplatz
	('ad_column', -125.3, 116.8, 90.0),   # Vorplatz
	('ad_column', -125.3, -116.8, 90.0),   # Vorplatz
	('ad_column', 116.8, -125.3, 0.0),   # Vorplatz
	('ad_column', 125.3, 116.8, 270.0),   # Vorplatz
	('ad_column', -116.8, 125.3, 180.0),   # Vorplatz
	('bench', -34.0, -137.0, 0.0),
	('bench', 137.0, -34.0, 270.0),
	('bench', 34.0, 137.0, 180.0),
	('bench', -137.0, 34.0, 90.0),
	('bench', -137.0, -34.0, 90.0),
	('bench', 34.0, -137.0, 0.0),
	('bench', 137.0, 34.0, 270.0),
	('bench', -34.0, 137.0, 180.0),
	('bench', -7.27, -17.55, 0.0),   # Ringplatz
	('bench', 17.55, -7.27, 270.0),   # Ringplatz
	('bench', 7.27, 17.55, 180.0),   # Ringplatz
	('bench', -17.55, 7.27, 90.0),   # Ringplatz
	('bench', -17.55, -7.27, 90.0),   # Ringplatz
	('bench', 7.27, -17.55, 0.0),   # Ringplatz
	('bench', 17.55, 7.27, 270.0),   # Ringplatz
	('bench', -7.27, 17.55, 180.0),   # Ringplatz
	('steam_vent', -9.95, -24.02, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', 24.02, -9.95, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', 9.95, 24.02, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', -24.02, 9.95, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', -24.02, -9.95, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', 9.95, -24.02, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', 24.02, 9.95, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', -9.95, 24.02, 0.0),   # Ringplatz: Dampfgulli in der Beckenmitte (r 26) – Kühlbecken des Datenkerns, reiner Bildknoten
	('steam_vent', -113.27, -124.59, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', 124.59, -113.27, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', 113.27, 124.59, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', -124.59, 113.27, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', -124.59, -113.27, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', 113.27, -124.59, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', 124.59, 113.27, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
	('steam_vent', -113.27, 124.59, 0.0),   # Vorplatz: Dampfgulli 10 m vor der Startmitte, 8 m quer (neben Laterne und Litfaßsäule), reiner Bildknoten
]
POINTS = {
	'plaza': (0.0, 0.0),
	'gate_n': (0.0, -75.0),
	'garden_n': (0.0, -130.0),
	'gate_e': (75.0, 0.0),
	'garden_e': (130.0, 0.0),
	'gate_s': (0.0, 75.0),
	'garden_s': (0.0, 130.0),
	'gate_w': (-75.0, 0.0),
	'garden_w': (-130.0, 0.0),
	'base_nw': (-126.0, -126.0),
	'base_ne': (126.0, -126.0),
	'base_se': (126.0, 126.0),
	'base_sw': (-126.0, 126.0),
}
# STRASSENSZENEN (Art, x, z, Blickrichtung): Imbiss am Mund jedes Torplatzes – Zeugen an jeder Torzone gleich
SCENES = [
	('food_stall', 0.0, -63.0, 180),
	('food_stall', 63.0, 0.0, 90),
	('food_stall', 0.0, 63.0, 0),
	('food_stall', -63.0, 0.0, 270),
]
# KELLER, TUNNEL, HAUSBRÜCKEN – feste Werte: ("tunnel", Haus A, Haus B) · ("bridge", Haus A, Haus B, Etage)
UNDERGROUND = [
	('tunnel', (-36.0, -104.0), (36.0, -104.0)),   # Nahttunnel T_NW <-> Tm_NE, 56 m
	('tunnel', (104.0, -36.0), (104.0, 36.0)),   # Nahttunnel T_NE <-> Tm_SE, 56 m
	('tunnel', (36.0, 104.0), (-36.0, 104.0)),   # Nahttunnel T_SE <-> Tm_SW, 56 m
	('tunnel', (-104.0, 36.0), (-104.0, -36.0)),   # Nahttunnel T_SW <-> Tm_NW, 56 m
	('bridge', (-36.0, -104.0), (-6.95, -114.0), 4),   # Hofbrücke T_NW <-> SP2_NW
	('bridge', (-104.0, -36.0), (-114.0, -6.95), 4),   # Hofbrücke Tm_NW <-> SP2m_NW
	('bridge', (104.0, -36.0), (114.0, -6.95), 4),   # Hofbrücke T_NE <-> SP2_NE
	('bridge', (36.0, -104.0), (6.95, -114.0), 4),   # Hofbrücke Tm_NE <-> SP2m_NE
	('bridge', (36.0, 104.0), (6.95, 114.0), 4),   # Hofbrücke T_SE <-> SP2_SE
	('bridge', (104.0, 36.0), (114.0, 6.95), 4),   # Hofbrücke Tm_SE <-> SP2m_SE
	('bridge', (-104.0, 36.0), (-114.0, 6.95), 4),   # Hofbrücke T_SW <-> SP2_SW
	('bridge', (-36.0, 104.0), (-6.95, 114.0), 4),   # Hofbrücke Tm_SW <-> SP2m_SW
]


def data():
	return {"size": SIZE, "ground": GROUND, "dusk": DUSK, "nodes": NODES, "roads": ROADS, "houses": HOUSES, "water": WATER, "grass": GRASS,
		"faces": FACES, "terrain": TERRAIN, "objects": OBJECTS, "props": PROPS, "points": POINTS, "scenes": SCENES, "underground": UNDERGROUND}
