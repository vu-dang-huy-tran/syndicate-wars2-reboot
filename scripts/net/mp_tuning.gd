extends RefCounted
## mp_tuning.gd – STELLSCHRAUBEN DER MEHRSPIELER-MODI (Versus 0.9 (E1) (2026-11-22); Vertrag scratchpad e1/VERTRAG.md 4.1, 6.1,
## A7, A8, A13, A18). Modus ELIMINATION · SERIES: Zeiten, UPLINK PING / SUDDEN DEATH, Anzeigezeiten, Serie, Auszahlung,
## Startplätze ohne mp-Ebene. Waffenwerte in game_rules.gd (EIN REGELWERK (E-R) (2026-11-23): scripts/data/game_rules.gd gilt in jedem
## Modus; das Täter- und Rückblick-Fenster ist dort BLAME_WINDOW_MS – die frühere Konstante für den Rückblick hier ist gelöscht).
##
## Nur statisch, kein Knoten, kein class_name. Geladen NUR per load() und nur im Versus-Zweig (A22) – nie preload, kein Wert wird
## anderswo als Zahl gespiegelt. Ohne Netz-Sitzung und im Koop lädt dieses Skript niemand (Invariante E1, has_cached).

## ELIMINATION auf einer Handkarte (TYCHO DUEL): 6:00, Ping ab 0:30 alle 30 s, SUDDEN DEATH ab 4:00 mit Sweep alle 15 s
## PAKET BTS (2026-11-24), Vertrag scratchpad paket_bts/VERTRAG.md 3.1 (T1): Ping vorher ab 1:00 alle 45 s – erster Kontakt kam erst
## nach 0:52–2:46 (Ziel 0:25–1:00); SD-Beginn und Sweep-Takt bleiben
const ELIM_HAND := {"time": 360, "ping_from": 30, "ping_every": 30, "sd_from": 240, "sd_every": 15}
## ELIMINATION als OPEN CITY (FREE ROAM, immer UNRANKED): 10:00, Ping ab 2:00 alle 60 s, SUDDEN DEATH ab 7:00, Sweep alle 20 s
const ELIM_OPEN := {"time": 600, "ping_from": 120, "ping_every": 60, "sd_from": 420, "sd_every": 20}
const PING_SHOW_S := 2.0
const PING_GRID_M := 60.0            # Mitte des Trupps auf 60-m-Raster = ±30 m je Achse (DESIGN 5.1)
const PING_CIRCLE_M := 42.0          # Kreis auf der Minikarte (30·√2: die wahre Mitte liegt immer darin)
const SWEEP_SHOW_S := 1.5
const RULE_CARD_S := 6.0
const SERIES_BEST_OF := 3
const REMATCH_DELAY_S := 10.0        # Endschirm „GAME 2 IN 10 S“, dann net.rematch() (A8)
const REMATCH_SETTLE_MS := 1500      # nach lobby_shown bis zum Auto-START
# PARTEIEN + GEFUEHL (E2) (2026-11-23): VERSUS_PLAYERS (A18, „Versus nur 1 gegen 1“) ist GELÖSCHT – die Startregel steht in
# net_session.start_problem (Plätze, Teams, Basen der Karte)
const PAY_PLAY := 500               # A7: je Spiel einer Serie, wer bis zum Ende bleibt
const PAY_WIN := 1000                # … dazu bei Sieg (DRAW ohne Siegbonus)
const PAY_KILL := 50                 # … dazu je Abschuss
const PAY_KILL_MAX := 1000           # … höchstens so viel aus Abschüssen
const OPEN_CITY_TITLE := "OPEN CITY"

## Startplätze ohne mp-Ebene (Tabelle 6.1, Vertrag e1): xz je Spieler 1 und 2. 5 × 5 diagonal über die äußeren Kreuzungen,
## ab 7 × 7 (FREE ROAM, 9 × 9, 11 × 11) die faire Paarung aus DESIGN 12.2. Die Höhe setzt das Einrasten (main).
const STARTS_SMALL := [Vector3(-109.5, 0.0, -109.5), Vector3(109.5, 0.0, 109.5)]
const STARTS_OPEN := [Vector3(0.0, 0.0, -182.5), Vector3(-182.5, 0.0, 0.0)]


## Zeiten des Modus (Kopie): Handkarte ELIM_HAND, OPEN CITY ELIM_OPEN
static func elim_times(open_city: bool) -> Dictionary:
	return (ELIM_OPEN if open_city else ELIM_HAND).duplicate()


## Auszahlung eines Spiels (A7): PAY_PLAY + PAY_WIN bei Sieg (nicht bei DRAW) + PAY_KILL je Abschuss, höchstens PAY_KILL_MAX
static func payout(won: bool, draw: bool, kills: int) -> int:
	var pay := PAY_PLAY
	if won and not draw:
		pay += PAY_WIN
	pay += mini(maxi(kills, 0) * PAY_KILL, PAY_KILL_MAX)
	return pay


## A13: RANKED nur mit EQUAL GEAR (Kit STANDARD) und nie als OPEN CITY. PARTEIEN + GEFUEHL (E2) (2026-11-23): dazu nur mit
## EQUAL TEAMS und ohne belegten CPU-Platz – DIESELBE Funktion für START, Lobby, Endschirm und Protokoll (die ersten zwei
## Parameter wie in E1, darum rufen ältere Stellen sie weiter mit zwei Werten)
static func ranked(gear: String, open_city: bool, team_size := "equal", has_cpu := false) -> bool:
	return gear == "equal" and not open_city and team_size == "equal" and not has_cpu


## Tabelle 6.1: Startplätze (Vector3, y 0) für Spieler 1 und 2 in einer Rasterstadt dieser Kantenlänge (5, 7, 9, 11)
static func versus_starts(size_blocks: int) -> Array:
	return (STARTS_SMALL if size_blocks <= 5 else STARTS_OPEN).duplicate()


# ==============================================================================
#  PARTEIEN + GEFUEHL (E2) (2026-11-23): Plätze, Teams, Serie, Auszahlungsfaktor, Leistungsampel (Vertrag scratchpad e2/VERTRAG.md
#  2.14 + Anhang A). Werte mit *Startwert* stellen die Nutzer nach; die Leistungsampel ist reine Anzeige (keine Regel).
# ==============================================================================

const TEAM_LETTERS := ["A", "B", "C", "D"]
## Teamfarben A Cyan, B Rot-Orange, C Gelb, D Violett (Wertung, Minikarte, Bodenring, Endschirm)
## E4a (2026-11-23), Vertrag e4 6 / 2 (13): Team D Violett statt Grün (0.36/0.93/0.40 ≈ ALLY_COLOR – ein Feind in D sähe aus wie ein
## Verbündeter; Grün heißt ab jetzt nur noch „verbündet“)
const TEAM_COLORS := [Color(0.0, 0.88, 1.0), Color(1.0, 0.40, 0.14), Color(1.0, 0.85, 0.22), Color(0.70, 0.42, 1.0)]
const TEAM_GREY := Color(0.55, 0.58, 0.62)   # ohne Team (t ≤ 0) bzw. unbekannt
## Stufen eines CPU-Platzes (in E2 nur Anzeige – jeder CPU-Platz ist der Platzhalter IDLE; Wirkung kommt mit E3)
const LEVELS := ["easy", "medium", "hard", "impossible"]
const LEVEL_WORDS := {"easy": "EASY", "medium": "MEDIUM", "hard": "HARD", "impossible": "IMPOSSIBLE"}
## FORCES-Zeile der Lobby (nur Anzeige): Stärkefaktor je Platz, Mensch 1,0, CPU nach Stufe (KONZEPT 5.2 Z. 31)
const LEVEL_FORCE := {"easy": 0.6, "medium": 0.8, "hard": 1.0, "impossible": 1.2}
const HUMAN_FORCE := 1.0
const FORCES_EVEN := 0.55            # Anteil s ≤ 0,55 → „FORCES: EVEN“
const FORCES_STRONG := 0.70          # ≤ 0,70 → „TEAM A STRONGER“, darüber „MUCH STRONGER“
const TEAM_AGENTS := 4               # EQUAL TEAMS: Agenten je Team im Feld (KW 10 Frage 2)
const SQUAD_AGENTS := 4              # FULL SQUADS: Agenten je Platz (UNRANKED)
const SERIES_WINS := 2               # Serie: zuerst 2 Siege (2 Seiten = best of 3)
## Auszahlungsfaktor je CPU-Stufe: VS PC 1.0 (E3) (2026-11-23): BOT_PAY steht jetzt im Block „VS PC 1.0 (E3)“ am Dateiende
## (0,25 / 0,5 / 1,0 / 1,5, KONZEPT 5.2 Z. 32); in E2 war er leer (jede Stufe 0,0 = Übung gegen die stehenden Platzhalter)
## Leistungsampel (Anhang A, Host-Mittel ms, *gerechnet*): Schlüssel "split|Menschen" → [leer, calm, full]
## E4a (2026-11-23), Integration Test-Trupp 24.11. (Vertrag e4 5.4): GEMESSEN sind drei Felder – Host-Bildzeit p50 (Median der 5-s-Fenster
## der MatchLog-Zeilen "perf", RTX 3090, Fenster 960 × 540), Quelle S/e4a/PRUEFUNG.md: "2v2|1" leer 8,2 (K9 VS PC CITY OFF, 6 min Leiter mit
## Dauergefecht, p95 10,2) · "1v3|1" calm 9,7 (K11 VS PC 1v3, 90 s, p95 12,1) · "ffa4|2" calm 7,7 (K9 online FFA4, 73 s, Host und Mitspieler
## auf EINEM Rechner, ohne Dauergefecht – erster Kontakt nach 64 s; p95 11,7, höchstes Fenster 13,3). Alle übrigen Werte bleiben gerechnet.
## JAGD+LEBEN (2026-11-24), Auftrag „mehr Leben“ (2): Die Tabelle hat Zeilen je Aufteilung, nicht je Karte – die neuen Kartenvorgaben
## (SANCTUM ISLAND K11 und STAR PLAZA K9 jetzt "full" mit Verkehr 1,0; K11 Dichte world.crowd 1,25) zeigen in der Lobby die Spalte
## "full" (2 Seiten) bzw. über TXT_CITY_CALM_4 weiter "calm" (4 Seiten). ACHTUNG Messbasis: "1v3|1" calm 9,7 (K11) und "ffa4|2" calm 7,7
## (K9) wurden mit CALM = Passanten 0,5 und VERKEHR 0 gemessen; CALM von einer FULL-Karte hat jetzt Verkehr × 0,5 (main._apply_city_option),
## K11 dazu Dichte 1,25. Die Werte bleiben stehen, bis der Testlauf misst (Host-Bildzeit p95 ≤ 16,7 ms: FFA4 STAR PLAZA CALM, 1v1/2v2
## SANCTUM FULL) – dann hier eintragen; ob die Seitenregel (4 Seiten + full → calm) gelockert wird, entscheidet dieser Messwert.
## JAGD+LEBEN (2026-11-24), Integration Test-Trupp 25.11. (Fensterlauf, Host p50/p95 der 5-s-Fenster "perf"): SANCTUM 1v1 FULL (Dichte 1,25)
## p50 19,9 / p95 29,9 ms – Stadtkrieg der bewaffneten Straßenrollen ab GO+10 s, die ersten 70 s p95 37–127 ms; STAR PLAZA FFA4 CALM
## (Verkehr 0,5) p50 11,8 / p95 15,9 ms (Treiber über alle Bilder 17,65), FFA4 FULL nur 60 s ohne Gefecht p50 11,1 / p95 13,9. Tabelle NICHT geändert:
## danach sind die Kartenhebel gedreht (K11 Dichte 1,0, K9 Verkehr 0,5) und eine Karte mit Stadtkrieg ist kein Wert je Aufteilung –
## Entscheidung der Nutzer (scratchpad jagd_leben/PRUEFUNG.md). Seitenregel TXT_CITY_CALM_4 bleibt (CALM liegt im FFA4 schon über 16,7).
const PERF_MS := {
	"1v1|1": [8.5, 12.0, 12.5], "1v1|2": [9.0, 13.8, 14.6],
	"2v2|1": [8.2, 12.3, 12.8], "2v2|2": [8.9, 13.1, 14.2], "2v2|3": [9.4, 13.8, 15.4], "2v2|4": [9.8, 14.4, 16.2],
	"1v2|1": [8.7, 12.2, 12.7], "1v2|2": [8.9, 13.1, 14.2], "1v2|3": [9.4, 13.8, 15.4],
	"1v3|1": [8.8, 9.7, 12.8], "1v3|2": [8.9, 13.1, 14.2], "1v3|3": [9.4, 13.8, 15.4], "1v3|4": [9.8, 14.4, 16.2],
	"1v1v2|1": [9.6, 13.8, 14.9],
	"ffa3|1": [9.4, 13.7, 14.8], "ffa3|3": [9.6, 15.4, 17.5],
	"ffa4|1": [9.6, 14.6, 16.2], "ffa4|2": [10.0, 7.7, 18.0], "ffa4|4": [10.6, 17.9, 21.1],
}
const PERF_COLUMNS := ["off", "calm", "full"]   # Spalten von PERF_MS: "off" = leere Stadt (Spalte „leer“), calm, full
const PERF_SMOOTH := 14.0            # ≤ → PERFORMANCE: SMOOTH
const PERF_OK := 17.0                # ≤ → OK, darüber HEAVY („LOWER CITY FOR 60 FPS“)
const PERF_FULL_SQUADS := 1.3        # FULL SQUADS: Zuschlag (KONZEPT 10.2 1v3 FULL)
## Zuschlag „ohne Hebel“ je 4 CPU-Agenten (bis E4 die Hebel H1–H3 gebaut sind, dann 0)
## E4a (2026-11-23), Vertrag e4 5.4: Hebel H2/H3 gebaut (Schattenwache, Mäntel parken) → Zuschlag 0 (vorher off 0,5 · calm 1,3 ·
## full 1,8); FFA4 VS PC CALM 14,6 ms → OK. Die gemessenen PERF_MS trägt der Test-Trupp nach dem Lauf ein.
const PERF_NO_LEVER := {"off": 0.0, "calm": 0.0, "full": 0.0}
const PERF_OPEN_CITY := 14.6         # OPEN CITY (FREE ROAM) 1v1 gegen CPU, nur 2 Teams
const PERF_OPEN_CITY_HUMAN := 2.1    # … je weiterem Menschen (*geschätzt*: 1v1|2 − 1v1|1 in full)
const START_ROW_M := 1.6             # Abstand weiterer Startreihen hinter der Basis (= main.NET_VERSUS_ROW)
const OPEN_CITY_MATE_M := 6.0        # OPEN CITY: k-ter Trupp eines Teams quer zur Blickrichtung versetzt
const PRESETS := ["1v1", "2v2", "1v3", "ffa"]   # Schnellwahl der Lobby


## Spiele einer Serie mit n Seiten: n × (SERIES_WINS − 1) + 1 (2 Seiten = 3 = best of 3)
static func series_max_games(sides: int) -> int:
	return maxi(sides, 2) * (SERIES_WINS - 1) + 1


## Auszahlungsfaktor eines GEGNER-Platzes: "" = Mensch → 1,0; CPU-Stufe → BOT_PAY (E2: 0,0; VS PC 1.0 (E3) (2026-11-23): Z. 32)
static func seat_pay(level: String) -> float:
	if level == "":
		return 1.0
	return float(BOT_PAY.get(level, 0.0))


## Spalte der Leistungsampel zur Stadtstufe der Karte: "off" (leer), "calm", "full"; unbekannt → "full"
static func city_column(city: String) -> String:
	if city == "off" or city == "calm" or city == "full":
		return city
	return "full"


## Leistungsampel (Anhang A): erwartetes Host-Mittel in ms. split = MpLayer.split_key, humans = Zahl der Menschenplätze,
## city = Stadtstufe der Karte, cpu_agents = Agenten der CPU-Plätze, full = FULL SQUADS, open_city = Karte ohne mp-Ebene.
## Reine Anzeige der Lobby (keine Regel).
static func perf_ms(split: String, humans: int, city: String, cpu_agents := 0, full := false, open_city := false) -> float:
	var col := city_column(city)
	var ci := PERF_COLUMNS.find(col)
	var h := clampi(humans, 1, 4)
	var ms := 0.0
	if open_city:
		ms = PERF_OPEN_CITY + float(h - 1) * PERF_OPEN_CITY_HUMAN
	else:
		var row: Variant = null
		for n in range(h, 5):
			# fehlt die Zeile: nächstgrößere Menschenzahl derselben Aufteilung
			row = PERF_MS.get("%s|%d" % [split, n])
			if row != null:
				break
		if row == null:
			row = PERF_MS.get("2v2|%d" % h)
		ms = float((row as Array)[ci]) if row != null else 0.0
	if full:
		ms += PERF_FULL_SQUADS
	ms += float(maxi(cpu_agents, 0)) / 4.0 * float(PERF_NO_LEVER.get(col, 0.0))
	return ms


## Buchstabe eines Teams (1..4 → A..D; sonst "?"). t darf Zahl oder Text sein ("2" aus den Serienschlüsseln).
static func team_letter(t) -> String:
	var n := _team_index(t)
	if n >= 1 and n <= TEAM_LETTERS.size():
		return str(TEAM_LETTERS[n - 1])
	return "?"


## Farbe eines Teams (1..4 → TEAM_COLORS; t ≤ 0 bzw. unbekannt grau). t darf Zahl oder Text sein.
static func team_color(t) -> Color:
	var n := _team_index(t)
	if n >= 1 and n <= TEAM_COLORS.size():
		return TEAM_COLORS[n - 1]
	return TEAM_GREY


static func _team_index(t) -> int:
	if t is int or t is float:
		return int(t)
	if t is String or t is StringName:
		return int(str(t)) if str(t).is_valid_int() else 0
	return 0


# ==============================================================================
#  VS PC 1.0 (E3) (2026-11-23): STUFENTABELLE DER COMPUTERGEGNER (Vertrag scratchpad e3/VERTRAG.md 3, KONZEPT 5.2 Startwerte).
#  BOT_BASE = MEDIUM mit ALLEN Schlüsseln der Zeilen 1–32; BOT_LEVELS trägt je Stufe nur die Abweichungen; bot_level() setzt
#  beides zu einer Zeile zusammen (tiefe Kopie). Die Werte sind Verhalten, keine Regel: Augen = Teamnebel, LP, Waffen, Kits,
#  Ressourcen und Treffsicherheit sind die der Menschen (Z. 1, Z. 29). Art je Zeile: F fest · B Sollband · E Eichhebel (E1–E4,
#  nur die Nutzer stellen nach, höchstens 3 Werte je Runde). Grenzen (Wächter B7 in tools/bot_check.py): react_s und
#  react_floor_s ≥ 0,35, react_jitter ≤ 0,2, apm_mean ≤ 2,5, apm_peak2 ≤ 5, head_mu ≤ 1,42, Kopfquote P(h ≥ 1,44) ≤ 0,44,
#  stance_push < 0,6, pay = BOT_PAY, elo = LEVEL_ELO. Kein Schlüssel heißt GANZ wie ein Wort der Verbotsliste aus 3.
#  Der Block reicht bis zum Dateiende; Werte stehen als reine Zahlen/Texte (der Wächter liest sie ohne Godot).
# ==============================================================================

const BOT_BASE := {
	# Z. 2 (F) Hören: Schüsse im Umkreis um den Blickpunkt (45 m Bild + 30 m), Lage auf 5 m gerundet
	"hear_m": 75.0, "hear_round_m": 5.0,
	# Z. 3 (F) Reaktion: Verzug je Feind = max(react_floor_s, react_s × (1 + u)), u gleichverteilt in ±react_jitter
	"react_s": 0.6, "react_jitter": 0.2, "react_floor_s": 0.35,
	# Z. 4 (F) Netzausgleich gegen Agenten entfernter Menschen (VS PC: nie)
	"net_comp_s": 0.14,
	# Z. 5 (F) Blickpunkt: Radius der virtuellen Kamera, Sperre nach einem Blickwechsel
	"view_m": 45.0, "view_switch_s": 0.8,
	# Z. 6 (B) Ausweichen einer Warnung
	"dodge_p": 0.6,
	# Z. 7 (F) öffentliche Pings nutzen, Kreis schneiden, Laufrichtung aus 2 Pings
	"public_use": 1.0, "ping_circle": false, "ping_heading": false,
	# Z. 8 (F) Gedächtnis: Dauer und Art ("point" | "neighbor" | "possible" | "intercept")
	"memory_s": 15.0, "memory_kind": "neighbor",
	# Z. 9 (F) folgt Gehörtem ohne Bestätigung
	"fooled_p": 0.7,
	# Z. 10 (F) Takte: Plan (s), Truppführer (Hz), Zielnachführen (Hz)
	"plan_s": 2.0, "lead_hz": 4, "aim_hz": 10,
	# Z. 11 (F) Planwahl ("top3" | "top2" | "best" | "counter"), Trägheit, Mindestdauer
	"plan_pick": "top2", "plan_inertia": 0.15, "plan_min_s": 4.0,
	# Z. 12 (F) Verzug der Teamtafel (< 0 = jeder für sich)
	"board_delay_s": 2.0,
	# Z. 13 (F) Flanken, Aufzug, Etagen, Untergrund (−1 = nie), Marken ("none" | "route_avoid" | "all")
	"map_flanks": 1, "use_lift": true, "lift_floors_max": 6, "under_gain": 0.2, "use_marks": "route_avoid",
	# Z. 14 (B) Aufmerksamkeit: Befehle/s im Mittel, Spitze in 2 s (je × s, s = max(0,5; Agenten des Platzes bei GO / 4) –
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), Integration: Untergrenze 0,5 seit K8, bot_hand.set_base)
	"apm_mean": 1.2, "apm_peak2": 3.0,
	# Z. 15 (E1) Stand-Disziplin je Salve [stehen, gehen, rennen]
	"gait_mix": [0.60, 0.32, 0.08],
	# Z. 16 (E2) Fokus ("nearest" | "common" | "weakest" | "exposed"), Schützen am Ziel, Zielwechsel frühestens
	"focus": "common", "max_attackers": 3, "retarget_s": 0.8,
	# Z. 17 (E3) Sammeln: Ankunftsstreuung, Teilgruppen (2 erst ab E4)
	"arrive_spread_s": 2.5, "subgroups": 1,
	# Z. 18 (E4) Mut: Schwelle, Schwelle mit Modusdruck, Rückzug ("never" | "hp" | "forecast"), LP-Anteil, Vorhersage,
	# Verfolgung in m (−1 bis zur Sichtkante, −2 nur über die Möglichkeitsmenge)
	"courage": 0.9, "courage_mode": 0.9, "retreat": "hp", "retreat_hp": 0.25, "retreat_forecast": 0.0, "chase_m": 25.0,
	# Z. 19 (F) Takt halten: Lauern, Notwehr-Warten, Ort ohne Ziel
	"lurk_max_s": 30.0, "selfdef_wait_s": 15.0, "idle_place_max_s": 60.0,
	# Z. 20 (B) Anteil in hoher Deckung unter Beschuss [min, max], Deckungswahl
	"cover_band": [0.25, 0.40], "cover_pick": "sector",
	# Z. 21 (B) Kopfhöhe der Präzisionswaffen auf der Körperachse (m): Mittel, Streuung
	"head_mu": 1.30, "head_sigma": 0.14,
	# Z. 22 (F) Wurf: Schätzfehler (m), Vorhalt, Bahn
	"throw_dev_m": 2.5, "throw_lead": 0.5, "throw_path": false,
	# Z. 23 (F) Ladewaffen ("random" | "high" | "distance" | "distance_hp")
	"charge_rule": "high",
	# Z. 24 (F) Medikit ab LP, erst in Deckung, nie zwei Agenten binnen 3 s
	"medikit_hp": 35, "medikit_cover": false, "medikit_stagger": false,
	# Z. 25 (F) Haltung beim Halten / Vorstoß (nie ≥ 0,6), je Rolle
	"stance_hold": -0.7, "stance_push": 0.3, "stance_by_role": false,
	# Z. 26 (F) Geräte, die der Platz benutzt (nur was im Kit ist)
	"devices": ["main", "medikit", "grenade", "he", "md9_back"],
	# Z. 27 (F) Stadtregeln je Entscheid, Stadtwaffe (Feld ohne Wirkung bis S11/E4)
	"city_p": 0.8, "city_weapon": false,
	# Z. 28 (F) Fehlerbudget (s Kontaktzeit, 0 = nie), Lernen (0 nie, −1 bis Partieende) und Fehlerkatalog KONZEPT 5.4
	"error_every_s": 60.0, "error_learn_s": 60.0,
	"err_impatience": 0.2, "err_tunnel": 0.25, "err_open": 0.15, "err_pingchase": 0.8, "err_overconfident": 0.2,
	# Z. 30 Lobby-Text, Z. 31 Elo und Stärkefaktor (= LEVEL_ELO, LEVEL_FORCE), Z. 32 Auszahlung (= BOT_PAY)
	"lobby": "SOLID · FOCUSES FIRE",
	"elo": 1000, "force": 0.8,
	"pay": 0.5,
}

const BOT_LEVELS := {
	"easy": {
		"react_s": 0.9,
		"view_switch_s": 1.2,
		"dodge_p": 0.3,
		"public_use": 0.5,
		"memory_s": 5.0, "memory_kind": "point",
		"fooled_p": 0.9,
		"plan_s": 3.0, "lead_hz": 2, "aim_hz": 5,
		"plan_pick": "top3",
		"board_delay_s": -1.0,
		"map_flanks": 0, "use_lift": false, "lift_floors_max": 0, "under_gain": -1.0, "use_marks": "none",
		"apm_mean": 0.7, "apm_peak2": 2.0,
		"gait_mix": [0.35, 0.45, 0.20],
		"focus": "nearest", "max_attackers": 2, "retarget_s": 1.2,
		"arrive_spread_s": 3.5,
		"courage": 0.7, "courage_mode": 0.7, "retreat": "never", "retreat_hp": 0.0, "retreat_forecast": 0.0, "chase_m": 40.0,
		"lurk_max_s": 20.0,
		"cover_band": [0.10, 0.25], "cover_pick": "nearest",
		"head_mu": 1.12, "head_sigma": 0.12,
		"throw_dev_m": 4.0, "throw_lead": 0.0,
		"charge_rule": "random",
		"medikit_hp": 20,
		"stance_hold": -0.4, "stance_push": -0.4,
		"devices": ["main", "medikit"],
		"city_p": 0.4,
		"error_every_s": 20.0, "error_learn_s": 0.0,
		"err_impatience": 0.5, "err_tunnel": 0.6, "err_open": 1.0, "err_pingchase": 1.0, "err_overconfident": 0.4,
		"lobby": "SLOW · RUNS AND GUNS",
		"elo": 800, "force": 0.6,
		"pay": 0.25,
	},
	"medium": {},
	"hard": {
		"react_s": 0.45,
		"view_switch_s": 0.5,
		"dodge_p": 0.9,
		"ping_circle": true,
		"memory_s": 30.0, "memory_kind": "possible",
		"fooled_p": 0.3,
		"plan_s": 1.0,
		"plan_pick": "best",
		"board_delay_s": 1.0,
		"map_flanks": 2, "lift_floors_max": 99, "under_gain": 0.0, "use_marks": "all",
		"apm_mean": 1.8, "apm_peak2": 4.0,
		"gait_mix": [0.75, 0.25, 0.0],
		"focus": "weakest", "max_attackers": 4, "retarget_s": 0.6,
		"arrive_spread_s": 1.5,
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), E4 Runde 1 (Werte 1+2 von 3, NACHARBEIT 3): courage 1,1 → 1,0 – nach K6 liegt die
		# Vorhersage bei Gleichstand bei ≈ 1,0; mit 1,1 rückte HARD ohne Modusdruck nie vor und wich schon unter 0,88 (ein verlorener
		# Treffer reichte). Stärke aus besseren Lagen, nicht aus einer höheren Schwelle (Z18: versteckende Bots sind langweilig).
		# courage_mode 1,1 → 0,95 – unter Jagd entschlossen vorrücken, Rückzug erst unter 0,76 bzw. bei LP ≤ 35 %.
		# Rangfolge EASY 0,7 < MEDIUM 0,9 < HARD 1,0 < IMPOSSIBLE 1,05 (Modusdruck 0,7 < 0,9 < 0,95 < 1,0), Stil-Spanne ±0,2 (5.5).
		"courage": 1.0, "courage_mode": 0.95, "retreat_hp": 0.35, "chase_m": -1.0,
		# E4a (2026-11-23), Vertrag e4 2 (2b), Eichhebel E4 (1 Wert): Rückzug nach LP NUR bei verlorener Lage ("hp_losing" = LP-Regel
		# retreat_hp greift erst, wenn auch die Vorhersage < Mut ist) – mit "hp" wich HARD auch in Führung (5 × RETREAT, Leiter 2/8).
		# Modell (1.15): konzept_calc.py kennt keinen Rückzug (Gefecht bis zum Ende) – nicht abbildbar, die Leiter (13 C) entscheidet.
		"retreat": "hp_losing",
		"lurk_max_s": 45.0,
		"cover_band": [0.40, 0.55], "cover_pick": "value",
		"head_mu": 1.37, "head_sigma": 0.13,
		"throw_dev_m": 1.5, "throw_lead": 1.0,
		"charge_rule": "distance",
		"medikit_hp": 45, "medikit_cover": true,
		"stance_hold": -0.8, "stance_push": 0.4,
		"devices": ["main", "medikit", "grenade", "he", "md9_back", "mine", "remote", "sentry", "wire", "persuader", "ion"],
		"city_p": 1.0,
		"error_every_s": 180.0, "error_learn_s": -1.0,
		"err_impatience": 0.05, "err_tunnel": 0.05, "err_open": 0.0, "err_pingchase": 0.0, "err_overconfident": 0.1,
		"lobby": "USES COVER · FLANKS",
		"elo": 1200, "force": 1.0,
		"pay": 1.0,
	},
	"impossible": {
		"react_s": 0.35,
		"view_switch_s": 0.35,
		"dodge_p": 1.0,
		"ping_circle": true, "ping_heading": true,
		"memory_s": 60.0, "memory_kind": "intercept",
		"fooled_p": 0.1,
		"plan_s": 0.5,
		"plan_pick": "counter",
		"board_delay_s": 0.5,
		"map_flanks": 2, "lift_floors_max": 99, "under_gain": 0.0, "use_marks": "all",
		"apm_mean": 2.5, "apm_peak2": 5.0,
		"gait_mix": [0.90, 0.10, 0.0],
		"focus": "exposed", "max_attackers": 4, "retarget_s": 0.45,
		"arrive_spread_s": 0.5,
		# VS PC 1.0 (E3) Nacharbeit (2026-11-23), E4 Runde 1 (Wert 3 von 3, NACHARBEIT 3): courage 1,2 → 1,05 – ohne Modusdruck wich
		# IMPOSSIBLE schon unter 0,96 (Gleichstand). Die Stärke kommt aus Entscheidungen (KONZEPT 5.3): × 1,3 Deckung und × 1,1 Höhe in
		# der Vorhersage, Plan mit Gegenzug. courage_mode 1,0 und retreat_forecast 0,8 bleiben.
		"courage": 1.05, "courage_mode": 1.0, "retreat": "forecast", "retreat_hp": 0.0, "retreat_forecast": 0.8, "chase_m": -2.0,
		"lurk_max_s": 45.0,
		"cover_band": [0.55, 0.70], "cover_pick": "value_fire",
		"head_mu": 1.42, "head_sigma": 0.12,
		"throw_dev_m": 1.0, "throw_lead": 1.0, "throw_path": true,
		"charge_rule": "distance_hp",
		"medikit_hp": 50, "medikit_cover": true, "medikit_stagger": true,
		"stance_hold": -0.8, "stance_push": 0.4, "stance_by_role": true,
		"devices": ["main", "medikit", "grenade", "he", "md9_back", "mine", "remote", "sentry", "wire", "persuader", "ion",
				"chains", "power_card"],
		"city_p": 1.0, "city_weapon": true,
		"error_every_s": 0.0, "error_learn_s": -1.0,
		"err_impatience": 0.0, "err_tunnel": 0.0, "err_open": 0.0, "err_pingchase": 0.0, "err_overconfident": 0.0,
		"lobby": "PLAYS LIKE A PRO TEAM · NO CHEATS",
		"elo": 1400, "force": 1.2,
		"pay": 1.5,
	},
}

## Auszahlungsfaktor je CPU-Stufe (= Z. 32; ersetzt den leeren E2-Eintrag, seat_pay liest ihn unverändert). Einzige Regel nach
## Mensch/CPU in E3 (W7-Ausnahme mit Beleg: KONZEPT 5.2 Z. 32, Freigabe der Nutzer 23.11.)
const BOT_PAY := {"easy": 0.25, "medium": 0.5, "hard": 1.0, "impossible": 1.5}
## Elo je Stufe (= Z. 31) für die VS-PC-Akte; LEVEL_FORCE (oben, E2) bleibt der Stärkefaktor derselben Zeile
const LEVEL_ELO := {"easy": 800, "medium": 1000, "hard": 1200, "impossible": 1400}
const BOT_ELO_K := 16                 # K-Faktor der VS-PC-Elo (Profiles bucht mit)
const TAKEOVER_LEVEL := "medium"      # verlässt ein Mensch eine Teampartie, spielt sein Platz als MEDIUM weiter (KONZEPT 6.6)
const VSPC_TRY_WINS := 2              # Endschirm „TRY <HÖHER>?“ nach so vielen Siegen in Folge
const VSPC_TRY_LOSSES := 3            # … „TRY <NIEDRIGER>?“ nach so vielen Niederlagen in Folge
## Deckel der Kopfquote (P(h ≥ 1,44)) aus dem 90. Perzentil der Menschen, ab ≥ 200 Gewehrtreffern; −1 = noch nicht geeicht
const HEAD_CAP_RATE := -1.0
## Takte und Bildbudgets der Computergegner (für alle Stufen gleich; Vertrag 2.3, 9.1, 12)
const BOT_PERF := {"sense_ms": 200, "infl_ms": 1000, "thinks_per_frame": 2, "plans_per_frame": 1, "infl_per_frame": 1,
		"searches_per_frame": 1, "moves_per_frame": 1, "frame_us": 1500, "slice_us": 4000, "sight_cap_ms": 600,
		"reader_cap_ms": 1000, "reader_wall_ms": 4000, "tt_nodes_max": 400}
## Feste Ausführungswerte (für alle Stufen gleich; Vertrag 3, 5.2, 8)
const BOT_FIXED := {"burst_s": 1.0, "burst_gap_s": 0.35, "draw_ahead_m": 25.0, "bound_m": [12.0, 25.0], "regroup_m": 25.0,
		"bundle_m": 45.0, "pincer_m": 90.0, "stuck_s": 5.0, "detour_s": 8.0, "move_gap_s": 0.5, "move_same_m": 3.0,
		"civil_line_m": 1.2, "civil_area_m": 2.0, "police_m": 30.0, "warn_slack_s": 0.2, "stop_speed": 0.5, "stop_wait_s": 0.8,
		"grenade_late_s": 0.5, "public_floor_calm": 0.4, "public_floor_full": 0.7,
		# E4a (2026-11-23), Vertrag e4 2 (1)–(3), 3.5, 5.5 – an Ort und Stelle (1.13), für alle Stufen gleich:
		# Z2 Spitzen-Boden je Platz (Befehle je 2 s), Medikit bevorzugt in Deckung (höchstens so lange warten) und Notfall-LP,
		# Gangart aus dem Stand als EIN langer Schritt (gehen/rennen, m), Seitenschritt aus der Linie eines Kameraden (Abstand s),
		# Linie suchen außer Reichweite (+ m), früh ziehen auf Team-Sicht (m), Seitendeckel aller CPU-Plätze EINES Teams
		# (Befehle/s im Mittel, Befehle je 2 s)
		"peak_floor": 2, "kit_cover_wait_s": 1.5, "kit_emergency_hp": 20, "step_walk_m": [6.0, 10.0], "step_run_m": [10.0, 16.0],
		"friend_step_gap_s": 1.5, "range_seek_m": 15.0, "team_draw_m": 40.0, "side_apm_cap": 2.5, "side_peak_cap": 5,
		# 3.5 Zielwahl im FFA je CPU-Seite (Takt Hz, Angriffsschwelle, Notwehr, Gelegenheit je Glied, Weg je 50 m, schwache Vorhersage,
		# Treue zum laufenden Ziel), Drittpartei (Warten s, Radius m), Fenster der Kampfmeldungen (s)
		"target_hz": 1.0, "u_attack": 0.6, "u_selfdef": 1.0, "u_opp": 0.2, "u_per_50m": 0.1, "u_weak": 0.5, "u_loyal": 0.15,
		"third_wait_s": 15.0, "third_radius_m": 40.0, "fight_window_s": 10.0,
		# MP-PRÜFUNG (2026-11-30): Grundwert einer selbst GESEHENEN Seite (alle Stufen, sonst griffen EASY/MEDIUM nie zuerst an; mit Weg
		# reicht er bis ≈ 50 m über u_attack) und Haltezeit des THIRD-Schlags (s; so lange behält die Zielwahl die geschlagene Seite)
		"u_seen": 0.7, "third_lock_s": 8.0,
		# 5.5 Stadtregeln: Waffe weg ab Öffentlichkeit, nicht zuerst schießen ab, Stadtfaktor je CITY, Auslauf feindlicher Zentralen (ALIGNED)
		"public_hide": 0.3, "public_busy": 0.6, "city_factor": {"off": 0.0, "calm": 0.6, "full": 1.0}, "aligned_halo": 1.5,
		# PAKET BTS (2026-11-24), Vertrag scratchpad paket_bts/VERTRAG.md 3.1/2.1/2.3 – an Ort und Stelle, für alle Stufen gleich (Rückfall
		# derselben Werte in squad_lead.FIXED_DEFAULT): Haltezeit eines Plans (nur der Methodenwechsel, s), Ping-Jagd mindestens (s),
		# QUIET-HUNT nach so langer Ruhe ohne Kontakt (s), Info-Lage für QUIET-HUNT höchstens so alt (s), Untertauchen höchstens (s) und
		# Sperre danach (s), Stillstand-Zeile im Partieprotokoll je so viele Sekunden (bot_idle)
		"plan_hold_s": 8.0, "ping_hunt_min_s": 15.0, "quiet_hunt_s": 45.0, "quiet_info_s": 35.0, "hide_max_s": 25.0,
		"hide_again_s": 40.0, "idle_log_s": 15.0}


## Die Zeile einer Stufe: tiefe Kopie von BOT_BASE, darüber die Abweichungen aus BOT_LEVELS (Arrays/Dictionaries als Kopie).
## Unbekannte Stufe → "medium". Der Aufrufer darf die Kopie ändern, die Tabelle bleibt unberührt.
static func bot_level(level: String) -> Dictionary:
	var out: Dictionary = BOT_BASE.duplicate(true)
	var dev: Dictionary = BOT_LEVELS.get(_level_key(level), {})
	for k in dev.keys():
		var v: Variant = dev[k]
		if v is Array or v is Dictionary:
			out[k] = v.duplicate(true)
		else:
			out[k] = v
	return out


## Lobby-Text einer Stufe (Z. 30, englisch GROSS); unbekannte Stufe wie bot_level → MEDIUM
## E4a (2026-11-23): LEVEL_PLUS ("impossible+", nur Anzeige-/Kreisschlüssel) → LEVEL_PLUS_TEXT
static func level_text(level) -> String:
	if str(level).to_lower() == LEVEL_PLUS:
		return LEVEL_PLUS_TEXT
	var dev: Dictionary = BOT_LEVELS.get(_level_key(str(level)), {})
	return str(dev.get("lobby", BOT_BASE["lobby"]))


## Nächste Stufe nach oben (up) bzw. unten in LEVELS; "" an den Enden und für unbekannte Stufen
static func next_level(level, up: bool) -> String:
	var i := LEVELS.find(str(level).to_lower())
	if i < 0:
		return ""
	var j := i + 1 if up else i - 1
	if j < 0 or j >= LEVELS.size():
		return ""
	return str(LEVELS[j])


## Schlüssel in BOT_LEVELS (klein geschrieben); unbekannt → "medium"
static func _level_key(level: String) -> String:
	var key := level.to_lower()
	return key if BOT_LEVELS.has(key) else "medium"


# ==============================================================================
#  E4a (2026-11-23): JEDER GEGEN JEDEN, HANDICAP / „IMPOSSIBLE+“, CITY / FACTIONS, FARBEN RELATIV (Vertrag scratchpad e4/VERTRAG.md
#  3, 4, 5.3, 5.4, 6, 7.1). Nur NEUE Konstanten und Funktionen – die neuen Schlüssel der Stufentabelle stehen an Ort und Stelle im
#  Block E3 (BOT_FIXED, BOT_LEVELS.hard; 1.13). Alles hier gilt nach SEITENZAHL bzw. als sichtbarer Platzwert – für Menschen und
#  Computer gleich (W7); HANDICAP ist nie ein Stufenwert (1.11).
# ==============================================================================

## ELIMINATION mit ≥ 3 Seiten auf einer Handkarte (3.1): 6:00, UPLINK PING ab 0:30 alle 30 s, SUDDEN DEATH ab 3:00, Sweep alle 15 s
## PAKET BTS (2026-11-24), Vertrag paket_bts 3.1 (T1): Ping vorher ab 1:00 alle 45 s; SD-Beginn und Sweep-Takt bleiben
const ELIM_FFA := {"time": 360, "ping_from": 30, "ping_every": 30, "sd_from": 180, "sd_every": 15}
## LAST TWO (3.1): begann die Partie mit ≥ 3 Seiten und stehen nur noch 2 – sofort ein Sweep, Restzeit höchstens so viele Sekunden
const LAST_TWO_S := 90
## Platzbonus (3.3): Platz p < Seiten → PLACE_BONUS[p − 1]; der LETZTE Platz bekommt immer den letzten Wert (FFA3 1.000 / 600 / 200 –
## sonst lohnte Letzter in FFA3 mehr als Dritter in FFA4, Abweichung 15 (6))
const PLACE_BONUS := [1000, 600, 350, 200]
## Agenten je TEAM ab 3 Teams (3.2): Vorgabe je Seitenzahl und die Wahl der Lobby (MORE, AGENTS)
const FFA_AGENTS := {3: 4, 4: 3}
const AGENTS_CHOICES := [4, 3, 2]
## HANDICAP (4): Gesundheit je PLATZ in % (Mensch und CPU), Zusatzagenten je SEITE (reihum auf die Plätze des Teams verteilt,
## höchstens HANDICAP_SEAT_MAX Agenten je Platz – sonst TXT_HCP_SLOTS). Ohne HANDICAP = HANDICAP_NONE (START trägt dann nichts).
const HANDICAP_HEALTH := [75, 100, 125, 150]
const HANDICAP_AGENTS := [0, 1, 2, 4]
const HANDICAP_NONE := {"health": 100, "agents": 0}
const HANDICAP_SEAT_MAX := 4
## „IMPOSSIBLE+“ (4): gespeichert wird IMMER die Stufe "impossible" + 125 % Gesundheit am Platz (is_plus leitet „+“ ab). LEVEL_PLUS ist
## nur Anzeige- und Kreisschlüssel der Lobby (OPEN → … → IMPOSSIBLE → IMPOSSIBLE+ → CLOSED), nie eine gespeicherte Stufe – LEVELS,
## BOT_LEVELS, BOT_PAY und LEVEL_ELO bleiben bei vier Stufen.
const IMPOSSIBLE_PLUS := {"level": "impossible", "health": 125}
const LEVEL_PLUS := "impossible+"
const LEVEL_PLUS_WORD := "IMPOSSIBLE+"
const LEVEL_PLUS_TEXT := "PLAYS LIKE A PRO TEAM · 125 % HEALTH · UNRANKED"
## CITY (5.4): Stufen aufsteigend, Wahl ≤ Kartenvorgabe (city_choices); FACTIONS (5.3): Vorgabe zuerst ("aligned" = UNRANKED)
const CITY_LEVELS := ["off", "calm", "full"]
const FACTIONS_CHOICES := ["neutral", "aligned"]
## Farben relativ zum Betrachter (6, 2 (11)/(13)): verbündet (Ring, Minikarte), Feind (nur Minikarte bei 2 Teams), dunkelroter Außenring
## feindlicher Seiten im FFA (Ring, Minikarte, Ping-/Sweep-Kreise). Teamfarben bleiben in Lobby, Wertung, KILL FEED, Endschirm.
const ALLY_COLOR := Color(0.55, 1.0, 0.62)
const ENEMY_COLOR := Color(1.0, 0.2, 0.2)
const ENEMY_RING := Color(0.55, 0.02, 0.04)
## Texte (englisch GROSS)
const TXT_LAST_TWO := "LAST TWO – SWEEP · %d:%02d LEFT"
const TXT_CITY_CALM_4 := "CITY SET TO CALM FOR 4 SIDES"
const TXT_CITY_HINT_4 := "4 PLAYERS: CITY OFF RECOMMENDED"
const TXT_NEEDS_NEUTRAL := "%s NEEDS FACTIONS: NEUTRAL"
const TXT_HCP_SLOTS := "TEAM %s HANDICAP NEEDS 2 SLOTS"
const TXT_PAY := "PAY ×%.2f"
## PAKET BTS (2026-11-24), Vertrag paket_bts 3.1 (T2): LAST AGENT – eine Seite hat nur noch einen Agenten und wird geortet (sofort, dann
## außerhalb der SD alle sd_every); %s = Buchstabe des Teams (team_letter). ≠ ONSLAUGHT „LAST AGENT STANDING“ (Banner ohne Ortung)
const TXT_LAST_AGENT := "LAST AGENT – TEAM %s LOCATED"


## Zeiten einer ELIMINATION nach SEITENZAHL (3.1, Kopie): Handkarte mit ≥ 3 Seiten → ELIM_FFA, sonst wie elim_times(open_city)
static func elim_times_for(open_city: bool, sides: int) -> Dictionary:
	if sides >= 3 and not open_city:
		return ELIM_FFA.duplicate()
	return elim_times(open_city)


## Platzbonus (3.3): Platz p (1 = Sieger) bei n Seiten – p < n → PLACE_BONUS[p − 1]; der letzte Platz (p ≥ n), ein unbekannter
## (p ≤ 0) und jeder Platz hinter der Tabelle → der letzte Wert. Geteilter Platz = Bonus dieses Platzes.
static func place_bonus(place: int, sides: int) -> int:
	var last := int(PLACE_BONUS[PLACE_BONUS.size() - 1])
	if place < 1 or place >= sides or place > PLACE_BONUS.size():
		return last
	return int(PLACE_BONUS[place - 1])


## Auszahlung nach PLATZ (3.3, Partien mit ≥ 3 Seiten): PAY_PLAY + place_bonus + PAY_KILL je Abschuss (höchstens PAY_KILL_MAX).
## Partien mit 2 Seiten rechnen weiter payout(won, draw, kills).
static func payout_place(place: int, sides: int, kills: int) -> int:
	return PAY_PLAY + place_bonus(place, sides) + mini(maxi(kills, 0) * PAY_KILL, PAY_KILL_MAX)


## MP-PRÜFUNG (2026-11-30): GETEILTER PLATZ – teilen sich ties Seiten den Platz place (echter Gleichstand nach allen Schlüsseln),
## bekommt jede das Mittel der Boni der belegten Plätze place … place + ties − 1 (Summe ÷ Anzahl, ganzzahlig gerundet). ties ≤ 1 =
## place_bonus(place, sides). Beispiel 4 Seiten, zwei teilen Platz 1: (Bonus 1 + Bonus 2) / 2.
static func place_bonus_shared(place: int, sides: int, ties: int) -> int:
	var n := maxi(ties, 1)
	var sum := 0
	for i in n:
		sum += place_bonus(place + i, sides)
	return roundi(float(sum) / float(n))


## MP-PRÜFUNG (2026-11-30): payout_place mit geteiltem Platz (place_bonus_shared statt place_bonus)
static func payout_place_shared(place: int, sides: int, kills: int, ties: int) -> int:
	return PAY_PLAY + place_bonus_shared(place, sides, ties) + mini(maxi(kills, 0) * PAY_KILL, PAY_KILL_MAX)


## HANDICAP-Faktor je PLATZ (3.3, für JEDEN Platz gleich, W7): minf(1, 100 / h) × n / (n + k) – h = eigene Gesundheit in %,
## n = Agenten des Platzes ohne HANDICAP, k = Zusatzagenten des Platzes. Eigenes HANDICAP senkt das Geld, fremdes hebt es nie
## (75 % zahlt 1,0 – Deckel); kein HANDICAP = 1,0. Beispiel handicap_pay(150, 4, 0) = 0,67, handicap_pay(100, 2, 1) = 0,67.
static func handicap_pay(h: int, n: int, k: int) -> float:
	var hh := h if h > 0 else 100
	var nn := maxi(n, 0)
	var kk := maxi(k, 0)
	var share := float(nn) / float(nn + kk) if nn + kk > 0 else 1.0
	return minf(1.0, 100.0 / float(hh)) * share


## Ist ein Platz „IMPOSSIBLE+“? (4 Datenweg: gespeicherte Stufe "impossible", Gesundheit 125 %, keine Zusatzagenten am Platz)
static func is_plus(level: String, health: int, agents := 0) -> bool:
	return level == str(IMPOSSIBLE_PLUS["level"]) and health == int(IMPOSSIBLE_PLUS["health"]) and agents == 0


## Anzeigewort einer Stufe: LEVEL_PLUS → "IMPOSSIBLE+", sonst LEVEL_WORDS (unbekannt: groß geschrieben)
static func level_word(level: String) -> String:
	var key := level.to_lower()
	if key == LEVEL_PLUS:
		return LEVEL_PLUS_WORD
	return str(LEVEL_WORDS.get(key, level.to_upper()))


## CITY-Wahl der Lobby (5.4): alle Stufen bis zur Kartenvorgabe mp.defaults.city (TYCHO "off" → [off]; "calm" → [off, calm];
## "full" → alle drei – K9/K11 seit JAGD+LEBEN (2026-11-24) "full", CALM/OFF bleiben in MORE OPTIONS wählbar). Unbekannt wie city_column
## → "full". Neues Array, aufsteigend.
static func city_choices(map_city: String) -> Array:
	var top := CITY_LEVELS.find(city_column(map_city))
	return CITY_LEVELS.slice(0, top + 1)


## Wirksame CITY nach SEITENZAHL (5.4, sichtbare Ausnahme TXT_CITY_CALM_4): 4 Seiten und "full" → "calm", sonst die Wahl (als Spalte
## nach city_column). Nie nach Menschenzahl (I18) – die Menschenzahl gibt höchstens den Hinweis TXT_CITY_HINT_4.
static func city_for_sides(city: String, sides: int) -> String:
	var c := city_column(city)
	return "calm" if sides >= 4 and c == "full" else c
