extends Node
## match_versus.gd – VERSUS ELIMINATION (Multiplayer Stufe 4, 2026-11-18). Knoten „MatchVersus“ unter main, nur im Mehrspieler
## im Modus VERSUS, beide Rollen: main legt ihn bei GO an (load, nie preload; Feld main.net_match) und ruft setup(main, net).
## Vertrag: scratchpad mp4/VERTRAG.md 1.2 (A11, A12), 4, 7.
## HOST
## - NEBEL (A11), gestaffelt höchstens ein Spieler je Bild, je Spieler FOG_HZ: jeder eigene lebende Agent gegen jeden lebenden
##   feindlichen Agenten über Vision.sees_from (rundum, FOG_RANGE × Höhenfaktor, im Haus nur nah, Sichtstrahl gegen Häuser) –
##   billig zuerst (waagerechter Abstand), der erste Sehende beendet die Suche. Sichtbar bleibt FOG_LINGER nach dem letzten Sehen
##   (wer sicher noch nachleuchtet, kostet keinen Strahl). Wer schießt (combat.shots_fired, combat.person_hurt), ist
##   FOG_SHOT_REVEAL_S lang für jeden Gegner sichtbar, der einen lebenden Agenten im Umkreis FOG_SHOT_REVEAL_M hat – SOFORT im
##   Signal, nicht erst im nächsten Takt. Tote sind immer sichtbar (fog_hidden prüft is_dead, ein Abschuss deckt sofort auf).
##   Ergebnis _hidden[p] = {id: Agent} → fog_hidden(p, id) in O(1): replication_host packt Verborgene nicht, event_host schickt
##   ihre Schüsse anonym. Änderung → v_fog an den Mitspieler (send_match, dazu alle FOG_RESYNC_S) bzw. beim Host (Spieler 1)
##   walker.set_fog_hidden; Verborgene bekommen den Aufruf im Takt erneut (neu sichtbar gewordene Kinder).
## - WERTUNG (A12): Abschuss = combat.person_killed mit Opfer = Agent eines anderen Teams und Schütze = Agent/Gefolgsmann des
##   Spielers (Squads.player_of); Verlust = eigener toter Agent (Abfrage FOG_HZ, jede Ursache); ausgeschieden = kein Agent lebt.
##   Letzter Spieler mit lebendem Agenten gewinnt, scheiden die letzten im selben Takt aus = DRAW. Zeitlimit (START
##   options.time_limit, 0 = aus): mehr Abschüsse, dann weniger Verluste, sonst DRAW. v_score bei Änderung und alle
##   SCORE_RESYNC_S. END_DELAY nach der Entscheidung: je nicht gegangenem Spieler net_wallets.book(p, versus), Nebel weg, dann
##   mission_runner.net_finish(over) (ohne die Funktion: over selbst an alle + net.match_over).
## MITSPIELER: v_fog → replication_client.net_fog (verdecken sofort, aufdecken mit der ersten frischen Probe), v_score → score()
##   (Restzeit zählt zwischen zwei Meldungen selbst herunter). Bis zum ersten v_fog sind alle feindlichen Agenten verdeckt.
## Kein print je Bild ([NET]-Zeilen nur bei Beginn, Entscheidung, Ende), keine Zufallszahl, Dictionaries nur mit int-/String-
## Schlüsseln, `for k in d.keys()`.
##
## Versus 0.9 (E1) (2026-11-22), Vertrag scratchpad e1/VERTRAG.md 4.2/4.3/5/8, A7/A12/A16/A20 (Trupp NEBEL) – ELIMINATION · SERIES:
## - setup liest main.versus_combat (Host, A1) und verbindet hit_recorded/lock_changed/warned, liest aus START options.time_limit,
##   options.open_city, options.gear, series, mode_rule, ranked; mp_tuning und game_rules (E-R, statt versus_rules) per load(). Kein
##   game_event in setup. Regelkarte (rules_shown) einmal, sobald jemand zuhört (ANZEIGE fragt main.net_match mit 2 Hz ab).
## - ABLAUF (Host, kein Zufall): UPLINK PING ab ping_from alle ping_every bis sd_from – je Spieler das xz-Mittel seiner lebenden
##   Agenten auf PING_GRID_M gerastet an BEIDE (v_ping kind ping) + banner; SUDDEN DEATH ab sd_from einmal banner + game_event "sd",
##   ab da alle sd_every ein SWEEP: jeder lebende Agent SWEEP_SHOW_S lang für beide sichtbar (Gefolge bleibt im Nebel) + v_ping
##   kind sweep (erster Sweep fällt auf den SD-Beginn – daran erkennt der Mitspieler SD). debug_skip verschiebt _t0 und damit alle
##   Marken (übersprungene Pings/Sweeps feuern nicht nach).
## - ENDE: ELIMINATION/DRAW wie Stufe 4; TIME UP nach A12 (mehr Lebende, dann höhere LP-Summe, sonst DRAW); FORFEIT: player_left in
##   der laufenden Partie → sofort _decide(übriger Spieler) + banner "PLAYER n LEFT – FORFEIT" genau einmal. _finish bucht je nicht
##   Gegangenem versus + earn (MpTuning.payout, "VERSUS PAYOUT"), rows[i][3] = payout, over.series = net.series_result(winner),
##   over.ranked; game_event "decided"/"end"/"forfeit".
## - TÄTER (A20): feindlicher Schütze aus combat.person_killed, sonst versus_combat.blame_of(victim), sonst NPC-Rolle, sonst THE CITY.
##   _poll meldet Tote ohne person_killed (Sturz, Wagen, Einsturz …) ebenso. v_kill je Empfänger (8.2): hits/span NUR aus Treffern
##   DESSELBEN Täters in last_hits(victim, BLAME_WINDOW_MS); anon = anonym gezündet ODER Täter für diesen Empfänger verborgen – dann
##   killer/kx/kz = 0 (außer beim Spieler des Täters). Host: Signal kill_feed, Mitspieler: v_kill → kill_feed.
##   EIN REGELWERK (E-R) (2026-11-23): EIN Täterfenster – game_rules.BLAME_WINDOW_MS (6 s) gilt für Täter UND Rückblick (das frühere
##   Rückblick-Fenster in mp_tuning ist gelöscht); die Medikit-Zahl der Regelkarte kommt aus Modes.ammo_cap(ELIMINATION, "medikit").
## - NEBEL neu: R9 Aufdecken bis max(48, WeaponStats.range_with_height(Waffe, Schütze, Beobachter)); R10 aus hit_recorded (nie bei
##   anon): Schütze REVEAL_HIT_S für den Besitzer des Opfers sichtbar + v_hit an ihn (Host lokal hit_shown). Gefolge feindlicher
##   Spieler (combat.followers.list(), Besitzer persuaded_by.owner_player) steht im Nebel wie Agenten (_hidden, v_fog.hidden,
##   Host-Spieler set_fog_hidden). OBJEKTE (A5): versus_combat.fog_objects → _obj_hidden[p] (Sicht 32 m + Strahl auf 0,3 m über
##   Boden); einmal gesehen bleibt gesehen; neue Objekte jedes Bild sofort eingeordnet (Host-Spieler set_object_fogged), obj_hidden()
##   für event_host. Erster Kontakt (echte Sicht, R9, R10 – nie Ping/Sweep) → game_event "contact".
## - WARNUNGEN (A16): lock_changed/warned → Ziel gehört dem Host-Spieler: warn_shown lokal, sonst event_host.vs_lock/vs_warn (der
##   Mitspieler bekommt VS_LOCK/VS_WARN über event_client → net_on_event → warn_shown). Mündung neu meldet versus_combat (≤ 5 Hz).
## - MITSPIELER: _apply_fog/_client_reapply über ALLE IDs der v_fog-Meldung (NetIds.find – Agenten UND Gefolge); v_ping → ping_shown
##   + banner (ping; erster sweep = SD), v_hit → hit_shown, v_kill → kill_feed; score() zählt Restzeit und nächsten Ping herunter.
## - Kosten in stats(): us_total/us_max/frames (Budget ≤ 150 µs/Bild im Mittel), us_fog_max/us_fog_total/fog_updates (≤ 600 µs je
##   Nebeltakt), us_obj_total.
##
## PARTEIEN + GEFUEHL (E2) (2026-11-23), Vertrag scratchpad e2/VERTRAG.md 5.2–5.6 (Trupp PARTIE) – TEAMS statt Spieler:
## - setup: _players = alle Spieler aus START (Menschen UND CPU-Plätze) + Trupps; _team_of (START players[i].team, sonst Trupp),
##   _team_players, _teams (Squads.teams() + Teams der Spieler, aufsteigend) – fest für die Partie. API nach außen UNVERÄNDERT
##   (fog_hidden/hidden_ids/visible_since/obj_hidden(player, …)), gelesen wird das TEAM des Spielers.
## - TEAMNEBEL: ein Ergebnis je Team und Nebeltakt (ein Team je Bild versetzt). Augen = lebende Agenten aller Trupps des Teams
##   (Squads.team_agents) + GEFOLGE als Augen (Besitzer im Team, lebt, nicht im Wagen): bis FOLLOWER_EYE_M im Kegel (Vision.in_cone)
##   mit Sichtstrahl (Vision.sees_from). R9/R10, Nachleuchten, visible_since und Objekte je Team. v_fog an JEDEN anderen Spieler des
##   Teams (dieselbe Liste; ohne Peer verwirft die Sitzung sie), der Host-Spieler über set_fog_hidden für SEIN Team.
## - WERTUNG: je Spieler kills/losses/alive/hp, je Team alive/hp/out/kills/losses/place. Team aus = kein Agent lebt (oder FFA-Abgang)
##   → _elim (Takt, LP des vorigen Takts) + Signal side_out(team, place); Mitspieler aus dem Wechsel teams[t].out in v_score.
##   Ende ≤ 1 Team übrig; alle übrigen im selben Takt aus: 2 Teams DRAW, FFA Platz nach LP des vorigen Takts (gleich = geteilt).
##   TIME UP: Teams nach (Lebende, LP) absteigend, Gleichstand an der Spitze = DRAW bzw. geteilter Platz. Plätze = 1 + Zahl der
##   besseren Teams (_rank_places).
## - ABGANG: hat das Team keinen anderen nicht gegangenen Platz → 2 Teams FORFEIT, FFA Team aus; sonst Banner PLAYER n LEFT,
##   Signal player_gone + v_left an alle. cheat_end(win) entscheidet sofort (Grund CHEAT). Pause (nur lokale Sitzung, der Baum hält
##   an): NOTIFICATION_PAUSED/UNPAUSED schiebt Uhr und Termine um die Pausendauer.
## - ABRECHNUNG: statisch settle(start, result, cheats) – die EINE Rechnung (Host, VS PC, Probe): Faktor je Spieler aus den
##   gegnerischen Plätzen (MpTuning.seat_pay, Mensch 1,0, CPU in E2 0,0), pay = round(payout × f / 10) × 10, Cheats → 0. _finish bucht
##   nur bei f > 0, ohne Cheats, mit Wallet. over: winner_team, winner (kleinste Spielernummer des Siegerteams), places, sides, ffa,
##   split, teams, cheats, practice, pay_factor, ranked. Regelkarte statisch rule_lines(start) (main zeigt sie im Ladebild).
## "bot" liest diese Datei NUR in settle (Auszahlungsfaktor, Zeilen-Kennzeichen cpu) – nie für Nebel, Wertung oder Ablauf (1.2).
##
## VS PC 1.0 (E3) (2026-11-23), Vertrag scratchpad e3/VERTRAG.md 9.3 und 11 (a)/(g) (Trupp KARTE) – für ALLE Spieler gleich (W7):
## - NEBEL-SPERRE: setup meldet diese Partie dort, wo gerechnet wird (_host), bei Commands an (set_fog_gate(self): ein Zielbefehl
##   auf eine für den Spieler verborgene Figur verliert sein Ziel – Mensch und CPU gleich) und beginnt die Befehlsraten neu
##   (reset_rates); _exit_tree meldet ab, wenn die Sperre noch auf diese Partie zeigt.
## - Signal kill_feed_seat(player, d): je Spieler die maskierte Kopie der Todesmeldung (auch für den lokalen; kill_feed unverändert).
## - ÜBERNAHME (KONZEPT 6.6): geht ein Spieler, dessen Team weiterspielt → Banner TXT_TAKEOVER, player_gone, NEU computer_takes_over,
##   v_left mit takeover, _taken[p] = Sekunde, game_event "left" mit takeover, net.note_takeover(p); Mitspieler aus v_left genauso.
##   over.takeover {"<p>": Sekunde}. Allein im Team (1v1) bleibt es FORFEIT.
## - ABRECHNUNG in 3 Bildern (_fin_step, je Bild ein Schritt, kein call_deferred): 1 settle/over (+ over.bots aus Bots.report(),
##   over.takeover)/Buchung (mit vs_cpu, cpu_elo, elo_k)/game_event "end" (MatchLog schreibt im nächsten Bild), 2 _lift_fog + v_score,
##   3 net_finish. settle zusätzlich "vs_cpu" {"<p>": stärkste CPU-Stufe der Gegner, wenn ALLE Gegnerplätze CPU sind, sonst ""} und
##   "cpu_elo" {"<p>": MpTuning.LEVEL_ELO dieser Stufe}.
## - (g) Pause: _time_left/_next_mark rechnen in der Pause mit _pause_from (die Uhr steht, statt danach zurückzuspringen).
## - (a) Strahlbudget FOG_RAYS_TICK je Nebeltakt und Team (Reihenfolge der Gegner rotiert; wer nicht mehr geprüft wird, behält seinen
##   Stand: verborgen bleibt verborgen, sichtbar leuchtet nach). Messung als Verteilung (stats): fog_hist_us → us_fog_p99,
##   fog_ticks_over_2ms, fog_tick_hist; us_emit_total/max + emit_max_kind; us_live_p99/us_live_max (vor der Entscheidung, ohne
##   Empfängerzeit); us_fog_max_go; us_max_play (ohne Abrechnungsbilder); us_fin_1/2/3; fog_rays_cut; fog_max_at_s/fog_max_team.
##   perf_reset() setzt nur Höchstwerte und Fächer zurück (keine Zähler).
##
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), scratchpad e3n/NACHARBEIT.md K13/K14 (Trupp PARTIE):
## - K13 kein print im Spielbild: erster Kontakt, SUDDEN DEATH und „Team … aus“ drucken nicht mehr (MatchLog schreibt contact, sd,
##   side_out); ihre Fakten stehen in der Schlusszeile von Schritt 3 (Kontakt, SD-Beginn, Plätze, Serie kurz, VS-PC-Trend der Sitzung).
##   „VERSUS entschieden“ bleibt EINE Zeile im Entscheidungsbild.
## - K14 Abrechnung ohne Ruckler: Schritt 1 MERKT die Buchungen (versus, earn) in _fin_books – die Zähler booked/payout_booked zählen wie
##   bisher beim Merken –, Schritt 2 bucht sie nach _lift_fog und v_score in derselben Reihenfolge (Kassen frisch aus main). Verlässt
##   die Partie den Baum zwischen Schritt 1 und 2, bucht _exit_tree das Gemerkte (wie früher: Buchung, sobald Schritt 1 lief).
##
## E4a (2026-11-23), Vertrag scratchpad e4/VERTRAG.md 3.1/3.3/3.4/4/2 (5) (Trupp PARTIE) – Regeln nach SEITENZAHL, für alle Plätze gleich:
## - ZEITEN: Partien, die mit ≥ 3 Seiten beginnen (_start_sides), nehmen MpTuning.elim_times_for(open_city, sides) = ELIM_FFA (SD 3:00).
## - LAST TWO: stehen von ≥ 3 Seiten nur noch 2 → einmal je Partie sofort ein Sweep (v_ping mit last_two/left_s, KEIN SD-Beginn),
##   Banner TXT_LAST_TWO, game_event "last_two" {t, left_s}, Restzeit _limit_s = mini(_limit_s, ceili(el) + LAST_TWO_S) (ohne Zeitlimit
##   ceili(el) + LAST_TWO_S; kein neues ms-Feld, die Pause verschiebt _t0 wie bisher) + _score_dirty; danach TIME UP mit
##   _rank_places(true). score().last_two. Mitspieler: Banner aus dem v_ping mit last_two.
## - ABGANG: mit ≥ 3 Seiten übernimmt der Computer (MEDIUM) auch einen allein gespielten Trupp (kein verschenkter Platz); 2 Seiten wie
##   bisher (allein = FORFEIT). Ist das Team schon aus, nur PLAYER n LEFT.
## - ABRECHNUNG: settle mit ≥ 3 Seiten payout_place(Platz des Teams, Seiten, Abschüsse), × Stufenfaktor (E3) × handicap_pay je Platz
##   (eigenes HANDICAP senkt, fremdes hebt nie); EINE Buchung versus mit earn/earn_why/place/sides/handicap/vs_plus (Profiles bucht
##   earn im selben Schritt – eine Speicherung). over/end tragen handicap (Plätze mit HANDICAP), pay_parts {base, place_bonus, kills,
##   factor, hcp}, vs_plus, last_two. "handicap" aus START liest nur settle (1.2).
## - ZUSCHAUEN: spectate(viewer, target) – wer ausgeschieden ist, sieht mit dem Nebel des Teams von target (lokal _hide_local der
##   gezeigten Menge, entfernt v_fog dieses Teams bei jeder Änderung + FOG_RESYNC_S; Wunsch des Mitspielers als v_spec über
##   send_match_up). fog_hidden/hidden_ids lesen die gezeigte Seite (_view_team_of). side_out ruft net.note_side_out(team) (Chatfilter).
##
## PAKET BTS (2026-11-24), Vertrag scratchpad paket_bts/VERTRAG.md 3.2 (Trupp PARTIE) – Tempo und Ende, für jede Seite gleich (nach
## Agentenzahl und SEITENZAHL, nie nach Mensch/CPU/Netz):
## - PING: mp_tuning ELIM_HAND/ELIM_FFA – UPLINK PING ab 0:30 alle 30 s (SD 4:00 bzw. 3:00 und Sweep alle 15 s unverändert).
## - LAST AGENT (nur im ELIMINATION-Ablauf: _mode_rule == MODE_RULE und _times gesetzt): eine stehende Seite, die mit ≥ 2 Agenten begann
##   (_t_start = Lebende beim ersten _poll) und nur noch EINEN hat, wird sofort geortet (_begin_lone: Banner TXT_LAST_AGENT, game_event
##   "last_agent" {t, team}, _lone_sweep) und danach außerhalb der SD alle _sd_every (_schedule, _lone: Team → nächste Ortung in
##   Partie-Sekunden; verpasste nicht nachholen; in der SD deckt der normale Sweep alles). _lone_sweep: der eine Agent ist SWEEP_SHOW_S
##   für jedes andere Team sichtbar (_lone_ids: Netz-ID → ms, _fog_team lässt ihn durch – kein „gesehen“, kein Kontakt) + v_ping kind
##   sweep mit last_agent = Team. Das ist KEIN SD-Beginn: der Mitspieler zeigt das Banner (einmal je Seite, wie _begin_lone beim Host)
##   statt der SD-Ansage, MatchVoice bleibt still. Die Pause schiebt _lone_ids (_shift_clock).
## - FFA TIME UP (Partien mit ≥ 3 Startseiten): stehende Seiten nach [Abschüsse, Lebende, LP], Grund WHY_TIME_UP_KILLS
##   („TIME UP – MOST KILLS“); 2 Seiten wie bisher [Lebende, LP] mit WHY_TIME_UP. Alle Schlüssel von _rank_places sind 4 lang.
## - REGELKARTE: Zeile 3 TXT_RULE_CITY, wenn die wirksame Stadt START.options.city ≠ "off" (davor/danach wie bisher), FFA-Zeile 1
##   TXT_RULE_FFA nennt die Wertung bei Zeitablauf. main zeigt im Ladebild weiter nur Zeile 1–2.

const Squads = preload("res://scripts/net/squads.gd")
const Commands = preload("res://scripts/net/commands.gd")              # VS PC 1.0 (E3) (2026-11-23): Nebel-Sperre L2, Befehlsraten
const Vision = preload("res://scripts/characters/vision.gd")
const Agent = preload("res://scripts/characters/agent.gd")
const NetIds = preload("res://scripts/net/net_ids.gd")                 # Versus 0.9 (E1): IDs der v_fog-Meldung, Täter
const NetEvents = preload("res://scripts/net/net_events.gd")           # Versus 0.9 (E1): VS_LOCK/VS_WARN (Kennzahlen)
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")    # Versus 0.9 (E1): R9-Reichweite
const Config = preload("res://scripts/config.gd")                      # Versus 0.9 (E1): VISION_AIM (Objektpunkt)
const Modes = preload("res://scripts/data/modes.gd")                   # EIN REGELWERK (E-R) (2026-11-23): Tragegrenze Medikit (Regelkarte)

const FOG_HZ := 5.0
const FOG_RANGE := 32.0
const FOG_LINGER := 1.0
const FOG_SHOT_REVEAL_M := 48.0     # R9: mindestens so weit (E1: bzw. die Reichweite der Waffe mit Höhe)
const FOG_SHOT_REVEAL_S := 1.5
const END_DELAY := 2.5
const FOG_RESYNC_S := 2.0           # v_fog auch ohne Änderung so oft (eine verlorene erste Meldung heilt sich selbst)
const SCORE_RESYNC_S := 10.0
const CLIENT_FOG_WAIT_S := 6.0      # Mitspieler: so lange ohne v_fog → Nebel aufheben (Host ohne MatchVersus), eine Warnung
const WHY_ELIMINATION := "ELIMINATION"
const WHY_TIME_UP := "TIME UP"
const KIND := "versus"
const SESSION_NAME := "NetSession"  # Spiegel von net_session.NODE_NAME
# --- Versus 0.9 (E1) (2026-11-22) ---
const WHY_FORFEIT := "FORFEIT"
const MODE_RULE := "elimination"
const GEAR_OWN := "own"             # Spiegel von net_session.GEAR_OWN (Kennwort, keine Spielwirkung)
const TUNING_PATH := "res://scripts/net/mp_tuning.gd"
const RULES_PATH := "res://scripts/data/game_rules.gd"   # EIN REGELWERK (E-R) (2026-11-23): statt versus_rules (REVEAL_HIT_S, BLAME_WINDOW_MS)
const OBJ_POINT_Y := 0.3            # Objekte im Nebel: Sichtpunkt so hoch über ihrer Lage (Vertrag 4.2)
const OBJ_UNKNOWN_MS := 1000        # obj_hidden: so lange hält event_host ein Objekt, das fog_objects (noch) nicht kennt
const RULES_WAIT_S := 10.0          # Regelkarte: so lange auf den ersten Zuhörer warten (ANZEIGE verbindet sich im 2-Hz-Takt)
const TXT_PING := "UPLINK PING – YOUR POSITION WAS PINGED"
const TXT_SD := "SUDDEN DEATH – UPLINK SWEEP EVERY %d S"
const TXT_FORFEIT := "PLAYER %d LEFT – FORFEIT"
const TXT_RULE_1 := "ELIMINATE THE ENEMY SQUAD"
const TXT_RULE_2 := "NO ONE-SHOT KILLS · %s · UPLINK PING FROM %s"
const TXT_MEDIKITS := "%d MEDIKIT CHARGES"
const TXT_OWN_GEAR := "OWN GEAR – UNRANKED"
const TXT_PAYOUT_WHY := "VERSUS PAYOUT"
const _EMPTY := {}
# --- PARTEIEN + GEFUEHL (E2) (2026-11-23) ---
const FOLLOWER_EYE_M := 16.0        # Gefolge als Augen des Teams: so weit im Kegel (5.3)
const WHY_CHEAT := "CHEAT"
const TXT_RULE_TEAM := "ELIMINATE THE ENEMY TEAM"
const TXT_RULE_FFA := "LAST SIDE STANDING WINS · MOST KILLS AT TIME UP"   # PAKET BTS (2026-11-24), 3.2 (c): Wertung bei Zeitablauf
## PAKET BTS (2026-11-24), Vertrag paket_bts 3.2 (b)/(c): Grund bei Zeitablauf mit ≥ 3 Startseiten, Stadtzeile der Regelkarte
const WHY_TIME_UP_KILLS := "TIME UP – MOST KILLS"
const TXT_RULE_CITY := "SHOOTING IN PUBLIC MAKES YOU WANTED – POLICE FIRE BACK"
const TXT_LAST_AGENT := "LAST AGENT – TEAM %s LOCATED"   # Rückfall ohne mp_tuning.TXT_LAST_AGENT
const TXT_LEFT := "PLAYER %d LEFT"
const AGENTS_DEFAULT := 4           # START ohne "agents" (E1): voller Trupp (= Config.SQUAD_SIZE)
# VS PC 1.0 (E3) (2026-11-23), 9.3 / 11 (a)
const TXT_TAKEOVER := "PLAYER %d LEFT – COMPUTER TAKES OVER"
const FOG_RAYS_TICK := 48           # Sichtstrahlen je Nebeltakt und Team (gleich für alle Teams; Schutz für FULL SQUADS)
const HIST_BIN_US := 50             # Messfächer: 50 µs bis HIST_FINE_US, dann ≤ 5 ms und > 5 ms
const HIST_FINE_US := 2000
const HIST_BINS := 42               # 40 feine + „≤ 5 ms“ + „> 5 ms“
const GO_WINDOW_MS := 1000          # us_fog_max_go: erste Sekunde nach GO
const LEVEL_ORDER := ["easy", "medium", "hard", "impossible"]   # Rückfall ohne MpTuning.LEVELS (stärkste Gegnerstufe)

## Versus 0.9 (E1) (2026-11-22), Vertrag 4.3 – ANZEIGE und PROTOKOLL hören NUR diese Signale (A16)
signal kill_feed(d: Dictionary)   # beide Rollen, d wie v_kill (8.2)
signal hit_shown(d: Dictionary)   # nur beim Besitzer des Opfers, d wie v_hit
signal ping_shown(d: Dictionary)  # beide, d wie v_ping
signal warn_shown(d: Dictionary)  # nur beim Besitzer des Ziels: {"kind": "lock"|"missile", "agent", "on", "shooter", "from", "s"}
signal rules_shown(lines: Array)  # beide, einmal bei GO
signal banner(text: String)       # beide: PING, SUDDEN DEATH, FORFEIT (A7)
signal game_event(kind: String, d: Dictionary)   # Host: "contact", "sd", "decided", "end", "forfeit" (E2: + "left")
## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4/5.5 – beide Rollen (Mitspieler: aus v_left bzw. dem Wechsel teams[t].out in v_score)
signal player_gone(player: int)          # Spieler ging, sein Team spielt weiter (sein Trupp bleibt stehen)
signal side_out(team: int, place: int)   # Team ausgeschieden (Platz zum Zeitpunkt des Ausscheidens)
# VS PC 1.0 (E3) (2026-11-23), 9.3
signal kill_feed_seat(player: int, d: Dictionary)   # Host: je Spieler die für IHN maskierte Todesmeldung; Mitspieler: eigene (v_kill)
signal computer_takes_over(player: int)             # Spieler ging, sein Platz spielt als Computer weiter (beide Rollen)

var _main: Node = null
var _net_ref: WeakRef = null
var _host := false
var _local := 1
var _t0 := 0                        # ms: Beginn der Partie (setup = GO); debug_skip verschiebt ihn
var _limit_s := 0
var _players: Array = []            # Spielernummern (E2: START – Menschen UND CPU – und Trupps), aufsteigend
var _space: PhysicsDirectSpaceState3D = null
var _interiors = null
var _combat: Object = null
# PARTEIEN + GEFUEHL (E2) (2026-11-23): Teams der Partie (fest ab setup)
var _start: Dictionary = {}         # START (Kopie) – Teams, settle, rule_lines
var _teams: Array = []              # Teams aufsteigend
var _team_of := {}                  # Spieler -> Team
var _team_players := {}             # Team -> [Spieler aufsteigend]
var _local_team := 0
var _ffa := false                   # START.ffa oder ≥ 3 Teams (Plätze nach LP bei gleichzeitigem Aus)
var _sides := 2
var _split := ""
var _t_alive := {}                  # Team -> lebende Agenten
var _t_hp := {}                     # Team -> LP-Summe (dieser Takt; beim Ausscheiden zählt die des vorigen)
var _t_out := {}                    # Team -> bool
var _t_kills := {}
var _t_losses := {}
var _t_place := {}                  # Team -> Platz (0 = spielt noch; nach der Entscheidung die Endplätze)
var _elim: Array = []               # [{"team", "hp", "tick", "t"}] in Ausscheide-Reihenfolge
var _elim_tick := 0
var _forced_out := {}               # Team -> true: FFA-Abgang (Team aus, obwohl Agenten stehen)
var _winner_team := 0
var _places := {}                   # Team -> Platz (Entscheidung)
var _rx_out := {}                   # Mitspieler: Team -> true (side_out schon gemeldet)
var _pause_from := -1               # ms: Beginn der Pause (lokale Sitzung), -1 = keine
var _cheats := false
# Host: Nebel (E2: alle Nebel-Tabellen je TEAM)
var _hidden := {}                   # Team -> {ID: Agent bzw. Gefolgsmann}
var _seen := {}                     # Team -> {ID: ms zuletzt gesehen}
var _shot_until := {}               # ID -> ms, bis zu der er als Schütze sichtbar ist
var _next_fog := {}                 # Team -> ms
var _fog_sent_ms := {}              # Team -> ms der letzten v_fog
var _next_poll := 0
# Host: Wertung
var _kills := {}                    # Spieler -> int
var _losses := {}
var _alive := {}
var _out := {}
var _score_dirty := true
var _next_score := 0
var _decided := false
var _decided_ms := 0
var _winner := 0
var _why := ""
var _ended := false
var _over: Dictionary = {}
# Mitspieler
var _rx_score: Dictionary = {}
var _rx_score_ms := 0
var _fog_ids := {}                  # ID -> true: gerade verdeckt (laut letztem v_fog; Agenten UND Gefolge)
var _fog_rx := false
var _next_reapply := 0
var _connected := false
# --- Versus 0.9 (E1) (2026-11-22) ---
var _vc = null                      # main.versus_combat (Host; untypisiert, 3.1)
var _tun: Script = null             # mp_tuning.gd (load)
var _tc: Dictionary = {}            # ... seine Konstanten
var _vrc: Dictionary = {}           # game_rules.gd: Konstanten (load) – EIN REGELWERK (E-R) (2026-11-23)
var _followers: Object = null       # combat.followers (Host)
var _open_city := false
var _gear := "equal"
var _ranked := false
var _mode_rule := MODE_RULE
var _series_start: Dictionary = {}  # START series (Kopie)
var _times: Dictionary = {}         # mp_tuning.elim_times(open_city)
var _ping_at := -1.0                # Spielsekunde des nächsten Pings (-1 = keiner mehr)
var _ping_every := 0.0
var _sd_from := -1.0                # Spielsekunde des SUDDEN DEATH (-1 = keiner)
var _sd_every := 0.0
var _sd_on := false
var _sweep_at := -1.0               # Spielsekunde des nächsten Sweeps
var _sweep_until := 0               # ms: bis dahin sind alle lebenden Agenten sichtbar
var _hit_rev := {}                  # Team -> {Schützen-ID: ms} (R10: für das Team des Opfers sichtbar bis)
var _shot_stats := {}               # Schützen-ID -> Waffenwerte (R9-Reichweite)
var _vis_from := {}                 # Team -> {ID: ms seit ununterbrochen sichtbar}
var _contact := false
var _reported := {}                 # Opfer-ID -> true: Tod gemeldet (KILL FEED)
var _hp := {}                       # Spieler -> LP-Summe der lebenden Agenten (gerundet)
var _left_now := {}                 # Spieler -> true: player_left gesehen (vor net.players)
var _obj_hidden := {}               # Team -> {Objekt-ID: true} (gerade verborgen)
var _obj_seen := {}                 # Team -> {Objekt-ID: true} (einmal gesehen = bleibt sichtbar)
var _obj_known := {}                # Objekt-ID -> true: eingeordnet (oder nicht im Nebel geführt)
var _obj_pending := {}              # Objekt-ID -> ms: obj_hidden fragte, fog_objects kennt es noch nicht
var _obj_list: Array = []           # fog_objects dieses Bilds (wiederverwendet)
var _obj_scan_frame := -1
var _locks_out := {}                # Schützen-ID -> {"t": Ziel-ID, "p": Spieler des Ziels} (LOCK aus zustellen)
var _rules_lines: Array = []
var _rules_done := false
var _rx_sd := false                 # Mitspieler: erster Sweep gesehen (SD-Banner)
var _vc_connected := false
var _net_left_connected := false
# --- VS PC 1.0 (E3) (2026-11-23), 9.3 / 11 (a) ---
var _taken := {}                    # Spieler -> Spielsekunde der Übernahme durch den Computer
var _gate_set := false              # Nebel-Sperre bei Commands angemeldet
var _fin_step := 0                  # Abrechnung: 0 = noch nicht, 1..3 = Schritt erledigt
var _fin_note := {}                 # Abrechnung: Zahlen aus Schritt 1 für die [NET]-Zeile in Schritt 3
var _fin_books: Array = []          # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: in Schritt 1 gemerkte Buchungen [Spieler, Eintrag]
var _sd_at_s := -1.0                # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13: Spielsekunde des SUDDEN DEATH (-1 = keiner)
var _last_two := false              # E4a (2026-11-23), 3.1: LAST TWO ausgelöst (einmal je Partie)
var _spec := {}                     # E4a (2026-11-23), 3.4: Zuschauer (Spieler) -> gezeigter Spieler (nur Host)
var _spec_wait := {}                # E4a: Wunsch eines Mitspielers, dessen Seite hier noch nicht „aus“ ist (wird bei side_out erfüllt)
var _up_connected := false          # E4a: net.match_up verbunden (v_spec des Mitspielers)
var _rays_left := 0                 # Strahlbudget des laufenden Nebeltakts
var _fog_rot := {}                  # Team -> Startindex der Gegnerreihenfolge (rotiert)
var _cand_node: Array = []          # Gegner des laufenden Nebeltakts (wiederverwendet)
var _cand_id := PackedInt32Array()
var _cand_f := PackedByteArray()    # 1 = Gefolgsmann
var _go_ms := 0                     # ms: GO (setup; die Pause schiebt ihn mit)
# PAKET BTS (2026-11-24), Vertrag paket_bts 3.2 (a): LAST AGENT (int-Schlüssel)
var _t_start := {}                  # Team -> Lebende beim ersten _poll
var _lone := {}                     # Team -> nächste Ortung in Partie-Sekunden (Seite mit nur noch einem Agenten)
var _lone_ids := {}                 # Netz-ID -> ms: so lange für jedes andere Team sichtbar (Ortung)
var _rx_lone := {}                  # Mitspieler: Team -> true (Banner der Ortung schon gezeigt)
var _frame_emit := 0                # µs in emit-Aufrufen des laufenden Bilds
var _fog_hist := PackedInt32Array() # Nebeltakte je Fach (HIST_BINS)
var _live_hist := PackedInt32Array()   # Bilder vor der Entscheidung (ohne Empfängerzeit) je Fach
# Zähler (stats)
var _st := {"fog_updates": 0, "fog_pairs": 0, "fog_rays": 0, "fog_changes": 0, "v_fog_sent": 0, "v_fog_rx": 0,
		"v_score_sent": 0, "v_score_rx": 0, "reveal_shots": 0, "kills_rx": 0, "us_total": 0, "us_max": 0, "frames": 0,
		"us_fog_max": 0, "local_hide_calls": 0, "booked": 0, "no_send_match": 0,
		"us_fog_total": 0, "pings": 0, "sweeps": 0, "sd": 0, "kills_fed": 0, "deaths_polled": 0, "hits_rx": 0, "reveal_hits": 0,
		"v_hit_sent": 0, "locks_fwd": 0, "warns_fwd": 0, "warn_local": 0, "net_events_rx": 0, "obj_hidden_set": 0,
		"obj_revealed": 0, "obj_pending": 0, "us_obj_total": 0, "contact_ms": -1, "forfeit": 0, "payout_booked": 0,
		"rules_emitted": 0, "debug_skips": 0, "v_kill_rx": 0, "v_hit_rx": 0, "v_ping_rx": 0, "fog_followers": 0,
		"fog_teams": 0, "follower_eyes": 0, "side_out": 0, "players_gone": 0, "v_left_rx": 0, "cheat_end": 0, "pauses": 0,
		"pause_ms": 0, "settled": 0,
		# VS PC 1.0 (E3) (2026-11-23), 11 (a)/9.3
		"us_emit_total": 0, "us_emit_max": 0, "emit_max_kind": "", "us_live_max": 0, "us_fog_max_go": 0, "us_max_play": 0,
		"us_fin_1": 0, "us_fin_2": 0, "us_fin_3": 0, "fog_rays_cut": 0, "fog_max_at_s": -1.0, "fog_max_team": 0,
		"takeovers": 0, "kills_seat": 0, "perf_resets": 0,
		# PAKET BTS (2026-11-24), 3.2 (a): LAST AGENT begonnen / Ortungen
		"last_agent": 0, "lone_sweeps": 0}


func _init() -> void:
	name = "MatchVersus"


## main bei GO (VERTRAG mp4 3.1, e1 A1): Rolle, Spieler, Zeitlimit, START-Felder, Stellschrauben; Host verbindet combat und
## versus_combat und rechnet den Nebel sofort einmal ganz (vor dem ersten Schnappschuss), Mitspieler verdeckt alle feindlichen
## Agenten bis zum ersten v_fog. Kein game_event hier (A1).
func setup(main: Node, net) -> void:
	_main = main
	_net_ref = weakref(net) if net != null and is_instance_valid(net) else null
	_host = main.get("net_client") != true
	_local = Squads.LOCAL_PLAYER
	_t0 = Time.get_ticks_msec()
	_combat = main.get("combat") as Object
	_interiors = main.get("interiors")
	if main is Node3D and (main as Node3D).get_world_3d() != null:
		_space = (main as Node3D).get_world_3d().direct_space_state
	_limit_s = _time_limit(main, net)
	_read_start(main)        # Versus 0.9 (E1); PARTEIEN + GEFUEHL (E2): vor den Spielern (Teams aus START)
	_read_teams()            # PARTEIEN + GEFUEHL (E2) (2026-11-23): Spieler, Teams, eigenes Team
	_load_tuning()
	_plan_schedule()
	_rules_lines = _rule_lines()
	for p in _players:
		_kills[p] = 0
		_losses[p] = 0
		_alive[p] = 0
		_out[p] = false
		_hp[p] = 0
	for t in _teams:   # PARTEIEN + GEFUEHL (E2): Nebel und Wertung je Team
		_hidden[t] = {}
		_seen[t] = {}
		_hit_rev[t] = {}
		_vis_from[t] = {}
		_obj_hidden[t] = {}
		_obj_seen[t] = {}
		_t_alive[t] = 0
		_t_hp[t] = 0
		_t_out[t] = false
		_t_kills[t] = 0
		_t_losses[t] = 0
		_t_place[t] = 0
	_st["fog_teams"] = _teams.size()
	# VS PC 1.0 (E3) (2026-11-23), 11 (a): Messfächer, GO-Marke
	_go_ms = _t0
	_fog_hist.resize(HIST_BINS)
	_fog_hist.fill(0)
	_live_hist.resize(HIST_BINS)
	_live_hist.fill(0)
	if _host:
		# VS PC 1.0 (E3) (2026-11-23), 6/9.3: Nebel-Sperre L2 für ALLE Spieler und Befehlsraten ab GO – nur wo gerechnet wird
		Commands.set_fog_gate(self)
		Commands.reset_rates()
		_gate_set = true
		if _combat != null and is_instance_valid(_combat):
			for pair in [["person_killed", _on_killed], ["person_hurt", _on_hurt], ["shots_fired", _on_shots]]:
				if _combat.has_signal(pair[0]) and not _combat.is_connected(pair[0], pair[1]):
					_combat.connect(pair[0], pair[1])
			var fl: Variant = _combat.get("followers")
			_followers = fl as Object if fl is Object and is_instance_valid(fl) else null
		_connect_versus_combat(main)
		if net != null and is_instance_valid(net) and (net as Object).has_signal("player_left") \
				and not (net as Object).is_connected("player_left", _on_player_left):
			(net as Object).connect("player_left", _on_player_left)
			_net_left_connected = true
		# E4a (2026-11-23), 3.4: Zuschau-Wunsch des Mitspielers (v_spec)
		if net != null and is_instance_valid(net) and (net as Object).has_signal("match_up") \
				and not (net as Object).is_connected("match_up", _on_match_up):
			(net as Object).connect("match_up", _on_match_up)
			_up_connected = true
		var rep: Variant = main.get("net_replicator")
		if is_instance_valid(rep) and (rep as Object).has_method("set_fog"):
			(rep as Object).call("set_fog", self)
		var now := Time.get_ticks_msec()
		var step := int(1000.0 / FOG_HZ / maxf(1.0, float(_teams.size())))
		var i := 0
		for t in _teams:   # PARTEIEN + GEFUEHL (E2): ein Nebel je Team, gestaffelt
			_fog_team(t, now)
			_next_fog[t] = now + int(1000.0 / FOG_HZ) + i * step
			i += 1
		_poll(now)
		_next_poll = now + int(1000.0 / FOG_HZ)
		_send_score(now)
	else:
		if net != null and is_instance_valid(net) and (net as Object).has_signal("match_message"):
			(net as Object).connect("match_message", _on_match_message)
			_connected = true
		for a in Squads.hostile_agents(_local):
			if is_instance_valid(a) and not a.is_dead and int(a.net_id) != 0:
				_fog_ids[int(a.net_id)] = true
				_set_fog(a, int(a.net_id), true)
		_next_reapply = Time.get_ticks_msec() + int(1000.0 / FOG_HZ)
	print("[NET] VERSUS %s: Spieler %s, Zeitlimit %d s%s · %s%s%s, Ping %s, SD %s%s" % ["Host" if _host else "Mitspieler",
			str(_players), _limit_s, "" if _host or _connected else ", OHNE match_message (Nebel hebt sich nach %d s)" % int(
			CLIENT_FOG_WAIT_S), _mode_rule, " OPEN CITY" if _open_city else "", " RANKED" if _ranked else " UNRANKED",
			str(_ping_at), str(_sd_from), "" if _vc != null or not _host else " (OHNE versus_combat)"])
	print("[VS] Teams %s · eigenes Team %d · %d Seiten%s%s" % [str(_team_players), _local_team, _sides,   # PARTEIEN + GEFUEHL (E2)
			" · FFA" if _ffa else "", " · " + _split if _split != "" else ""])


func _exit_tree() -> void:
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: geht die Partie zwischen Schritt 1 und 2 aus dem Baum, wird das Gemerkte noch gebucht
	if not _fin_books.is_empty():
		_fin_book()
	# VS PC 1.0 (E3) (2026-11-23), 9.3: Nebel-Sperre abmelden, wenn sie noch auf diese Partie zeigt
	if _gate_set:
		_gate_set = false
		var gate: Variant = Commands._fog_gate.get_ref() if Commands._fog_gate != null else null
		if gate == self:
			Commands.set_fog_gate(null)
	if _combat != null and is_instance_valid(_combat):
		for pair in [["person_killed", _on_killed], ["person_hurt", _on_hurt], ["shots_fired", _on_shots]]:
			if _combat.has_signal(pair[0]) and _combat.is_connected(pair[0], pair[1]):
				_combat.disconnect(pair[0], pair[1])
	if _vc_connected and _vc != null and is_instance_valid(_vc):
		for pair in [["hit_recorded", _on_hit_recorded], ["lock_changed", _on_lock], ["warned", _on_warned]]:
			if (_vc as Object).has_signal(pair[0]) and (_vc as Object).is_connected(pair[0], pair[1]):
				(_vc as Object).disconnect(pair[0], pair[1])
	var net = _session()
	if net != null and _connected and (net as Object).is_connected("match_message", _on_match_message):
		(net as Object).disconnect("match_message", _on_match_message)
	if net != null and _net_left_connected and (net as Object).is_connected("player_left", _on_player_left):
		(net as Object).disconnect("player_left", _on_player_left)
	if net != null and _up_connected and (net as Object).is_connected("match_up", _on_match_up):   # E4a (2026-11-23)
		(net as Object).disconnect("match_up", _on_match_up)
	if _main != null and is_instance_valid(_main):
		var rep: Variant = _main.get("net_replicator")
		if is_instance_valid(rep) and (rep as Object).get("fog") == self:
			(rep as Object).call("set_fog", null)


## Zeitlimit in s aus START (options.time_limit), sonst aus der Sitzung (net.options), sonst 0
static func _time_limit(main: Node, net) -> int:
	var start: Variant = main.get("net_start")
	if start is Dictionary:
		var o: Variant = (start as Dictionary).get("options")
		if o is Dictionary and (o as Dictionary).has("time_limit"):
			return maxi(0, int((o as Dictionary)["time_limit"]))
	if net != null and is_instance_valid(net):
		var o2: Variant = (net as Object).get("options")
		if o2 is Dictionary and (o2 as Dictionary).has("time_limit"):
			return maxi(0, int((o2 as Dictionary)["time_limit"]))
	return 0


## Versus 0.9 (E1): START-Felder (options.open_city, options.gear, ranked, mode_rule, series). Ohne open_city: Kartenart free.
func _read_start(main: Node) -> void:
	var start: Variant = main.get("net_start")
	var s: Dictionary = start if start is Dictionary else {}
	_start = s.duplicate(true)   # PARTEIEN + GEFUEHL (E2) (2026-11-23): Teams, settle, rule_lines
	var o: Variant = s.get("options")
	var opts: Dictionary = o if o is Dictionary else {}
	if opts.has("open_city"):
		_open_city = opts.get("open_city") == true
	else:
		_open_city = str(main.get("net_kind")) == "free"
	_gear = str(opts.get("gear", "equal"))
	_ranked = s.get("ranked") == true
	_mode_rule = str(s.get("mode_rule", MODE_RULE))
	var se: Variant = s.get("series")
	_series_start = (se as Dictionary).duplicate(true) if se is Dictionary else {}


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.2: Spieler aus START (Menschen UND CPU-Plätze, aufsteigend) und aus den Trupps; Team je
## Spieler aus START players[i].team, sonst aus seinem Trupp, sonst die Spielernummer. Teams = Squads.teams() + Teams der Spieler
## (aufsteigend). Fest für die Partie. Liest kein "bot" (Nebel und Wertung kennen nur Spieler und Teams).
func _read_teams() -> void:
	_players.clear()
	_team_of.clear()
	_team_players.clear()
	_teams.clear()
	var list: Variant = _start.get("players")
	if list is Array:
		for e in list:
			if not (e is Dictionary):
				continue
			var p := int((e as Dictionary).get("player", 0))
			if p < 1 or _players.has(p):
				continue
			_players.append(p)
			var t := int((e as Dictionary).get("team", 0))
			if t >= 1:
				_team_of[p] = t
	for sq in Squads.squads():
		var p := int(sq.get("player"))
		if p < 1:
			continue
		if not _players.has(p):
			_players.append(p)
		if not _team_of.has(p):
			var st := int(sq.get("team"))
			_team_of[p] = st if st >= 1 else p
	_players.sort()
	for t in Squads.teams():
		if int(t) >= 1 and not _teams.has(int(t)):
			_teams.append(int(t))
	for p in _players:
		if not _team_of.has(p):
			_team_of[p] = p
		var t := int(_team_of[p])
		if not _teams.has(t):
			_teams.append(t)
	_teams.sort()
	for t in _teams:
		_team_players[t] = []
	for p in _players:
		(_team_players[int(_team_of[p])] as Array).append(p)
	_local_team = int(_team_of.get(_local, 0))
	_ffa = _start.get("ffa") == true or _teams.size() >= 3
	_sides = _teams.size()
	_split = str(_start.get("split", ""))


## PARTEIEN + GEFUEHL (E2): Team eines Spielers (0 = unbekannt: kein Nebel, keine Wertung)
func _team_key(player: int) -> int:
	return int(_team_of.get(player, 0))


## PARTEIEN + GEFUEHL (E2): Team eines Spielers für Seitenfragen – bekannt aus setup, sonst sein Trupp (später gekommene Besitzer
## von Gefolge/Objekten), sonst 0
func _team_or_squad(player: int) -> int:
	if _team_of.has(player):
		return int(_team_of[player])
	return Squads.team_of_player(player) if player >= 1 else 0


## PARTEIEN + GEFUEHL (E2): Spieler owner (Besitzer von Gefolge/Objekt) gegen Team t verfeindet? Kein Besitzer → nein; Besitzer ohne
## bekanntes Team → ja (wie E1 _hostile_players ohne Trupp)
func _owner_hostile_to(owner: int, t: int) -> bool:
	if owner <= 0:
		return false
	var ot := _team_or_squad(owner)
	return ot == 0 or ot != t


## PARTEIEN + GEFUEHL (E2): kleinste Spielernummer eines Teams (E1-Feld over.winner), 0 ohne Team
func _first_player(t: int) -> int:
	var ps: Array = _team_players.get(t, [])
	return int(ps[0]) if not ps.is_empty() else 0


## Versus 0.9 (E1): mp_tuning und (EIN REGELWERK (E-R) (2026-11-23)) game_rules per load() – kein Wert als Zahl gespiegelt
func _load_tuning() -> void:
	if ResourceLoader.exists(TUNING_PATH):
		var t: Variant = load(TUNING_PATH)
		if t is Script:
			_tun = t
			_tc = _tun.get_script_constant_map()
	if ResourceLoader.exists(RULES_PATH):
		var r: Variant = load(RULES_PATH)
		if r is Script:
			_vrc = (r as Script).get_script_constant_map()
	if _tun == null:
		push_warning("Versus: mp_tuning.gd fehlt – ohne UPLINK PING / SUDDEN DEATH / Auszahlung")


## Versus 0.9 (E1): Marken aus mp_tuning.elim_times(open_city) in Spielsekunden (Host rechnet, Mitspieler zeigt)
## E4a (2026-11-23), 3.1: nach SEITENZAHL – elim_times_for(open_city, _start_sides()) (≥ 3 Seiten: ELIM_FFA, SD 3:00)
func _plan_schedule() -> void:
	_times = {}
	if _tun != null and _mode_rule == MODE_RULE:
		var t: Variant = _tun.call("elim_times_for", _open_city, _start_sides()) if _script_has(_tun, "elim_times_for") \
				else _tun.call("elim_times", _open_city)
		if t is Dictionary:
			_times = t
	if _times.is_empty():
		_ping_at = -1.0
		_sd_from = -1.0
		return
	_ping_every = maxf(float(_times.get("ping_every", 0.0)), 1.0)
	_sd_from = float(_times.get("sd_from", -1.0))
	_sd_every = maxf(float(_times.get("sd_every", 0.0)), 1.0)
	_ping_at = float(_times.get("ping_from", -1.0))
	if _sd_from >= 0.0 and _ping_at >= _sd_from:
		_ping_at = -1.0


## Versus 0.9 (E1): Regelkarte (4.2) – zwei Zeilen; OWN GEAR statt der Medikit-Zeile, Ping-Beginn aus elim_times
## PARTEIEN + GEFUEHL (E2) (2026-11-23): über die statische rule_lines – mit den Werten dieser Partie (open_city auch aus main.net_kind)
func _rule_lines() -> Array:
	var s := _start.duplicate(true)
	var o: Dictionary = (s.get("options") as Dictionary).duplicate() if s.get("options") is Dictionary else {}
	o["open_city"] = _open_city
	o["gear"] = _gear
	s["options"] = o
	s["mode_rule"] = _mode_rule
	return rule_lines(s)


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4 – REGELKARTE als reine Funktion aus START (+ mp_tuning per load(), Modes): Zeile 1
## "ELIMINATE THE ENEMY SQUAD" (1v1 bzw. START ohne split), "ELIMINATE THE ENEMY TEAM" (Teams), "LAST SIDE STANDING WINS" (FFA);
## Zeile 2 wie E1 (Kit/Medikits aus options.gear, Ping-Beginn aus elim_times(open_city)); Zeile 3 START.split_line (falls da).
## main zeigt Zeile 1–2 im Ladebild (5.1), _rule_lines ruft sie für rules_shown.
## PAKET BTS (2026-11-24), 3.2 (c): vor der split_line die Stadtzeile TXT_RULE_CITY, wenn die wirksame Stadt START.options.city
## gesetzt und ≠ "off" ist (Karte ohne Stadt bzw. ohne den Wert: keine Zeile); FFA-Zeile 1 mit „· MOST KILLS AT TIME UP“.
static func rule_lines(start: Dictionary) -> Array:
	var opts: Dictionary = start.get("options") if start.get("options") is Dictionary else {}
	var gear := str(opts.get("gear", "equal"))
	var open_city: bool = opts.get("open_city") == true if opts.has("open_city") else str(start.get("kind", "")) == "free"
	var times: Dictionary = {}
	if str(start.get("mode_rule", MODE_RULE)) == MODE_RULE and ResourceLoader.exists(TUNING_PATH):
		var t: Variant = load(TUNING_PATH)
		if t is Script:
			# E4a (2026-11-23), 3.1: Zeiten nach Seitenzahl (START.sides)
			var got: Variant = (t as Script).call("elim_times_for", open_city, int(start.get("sides", 2))) \
					if _script_has(t as Script, "elim_times_for") else (t as Script).call("elim_times", open_city)
			if got is Dictionary:
				times = got
	var split := str(start.get("split", ""))
	var first := TXT_RULE_1
	if start.get("ffa") == true or int(start.get("sides", 2)) >= 3:
		first = TXT_RULE_FFA
	elif split != "" and split != "1v1":
		first = TXT_RULE_TEAM
	var kit := TXT_OWN_GEAR
	if gear != GEAR_OWN:
		var mk := Modes.ammo_cap(Modes.ELIMINATION, "medikit")   # EIN REGELWERK (E-R) (2026-11-23): Zugang des Modus (M8)
		kit = TXT_MEDIKITS % mk if mk >= 0 else "2 MEDIKIT CHARGES"
	var from_s := int(times.get("ping_from", 0))
	var from_txt := "%d:%02d" % [floori(from_s / 60.0), from_s % 60]
	var out: Array = [first, TXT_RULE_2 % [kit, from_txt]]
	# PAKET BTS (2026-11-24), 3.2 (c): Stadtregel nennen, sobald die Partie eine Stadt hat (S3)
	var city := str(opts.get("city", "off"))
	if city != "off" and city != "":
		out.append(TXT_RULE_CITY)
	var line := str(start.get("split_line", ""))
	if line != "":
		out.append(line)
	return out


## Versus 0.9 (E1): Signale von main.versus_combat (A1: steht vor MatchVersus) – Host
func _connect_versus_combat(main: Node) -> void:
	var vc: Variant = main.get("versus_combat")
	if vc == null or not is_instance_valid(vc):
		return
	_vc = vc
	for pair in [["hit_recorded", _on_hit_recorded], ["lock_changed", _on_lock], ["warned", _on_warned]]:
		if (vc as Object).has_signal(pair[0]) and not (vc as Object).is_connected(pair[0], pair[1]):
			(vc as Object).connect(pair[0], pair[1])
			_vc_connected = true


# ==============================================================================
#  SCHNITTSTELLE (VERTRAG mp4 4.1, e1 4.3)
# ==============================================================================

## Host: lebender feindlicher Agent (E1: oder Gefolgsmann) id für player gerade NICHT sichtbar? O(1). Tote, Unbekannte, eigene: false.
## PARTEIEN + GEFUEHL (E2) (2026-11-23): gelesen wird der Nebel des TEAMS von player (geteilte Teamsicht)
## E4a (2026-11-23), 3.4: gelesen wird die GEZEIGTE Seite (_view_team_of: eigenes Team, beim Zuschauen das Team des Gezeigten)
func fog_hidden(player: int, id: int) -> bool:
	var h: Variant = _hidden.get(_view_team_of(player))
	if h == null:
		return false
	var a: Variant = (h as Dictionary).get(id)
	if a == null or not is_instance_valid(a):
		return false
	return not a.is_dead


## Versus 0.9 (E1): die verborgenen IDs eines Spielers (Agenten UND Gefolge) – NUR LESEN (replication_host packt sie nicht als PED)
func hidden_ids(player: int) -> Dictionary:
	var h: Variant = _hidden.get(_view_team_of(player))   # PARTEIEN + GEFUEHL (E2): Team des Spielers; E4a: gezeigte Seite
	return h if h != null else _EMPTY


## {"time_left": s|-1, "players": {p: {"kills", "losses", "alive", "out", "hp"}}, "ended", "mode", "open_city", "ranked",
## "next_ping": s|-1, "next_kind": "ping"|"sweep", "sd", "series"}. Mitspieler: letzte v_score, Restzeit und nächster Ping seit dem
## Empfang heruntergezählt.
## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4: zusätzlich "teams": {t: {"alive", "out", "hp", "kills", "losses", "place", "players"}},
## "sides", "ffa", "split", "winner_team" und je "players"[p] "team" – v_score trägt dasselbe.
func score() -> Dictionary:
	if not _host:
		if _rx_score.is_empty():
			return {"time_left": -1, "players": {}, "ended": false, "mode": _mode_rule, "open_city": _open_city,
					"ranked": _ranked, "next_ping": -1, "next_kind": "ping", "sd": false, "series": {}, "teams": {},
					"sides": _sides, "ffa": _ffa, "split": _split, "winner_team": 0, "last_two": false}
		var out := _rx_score.duplicate()
		var gone := int((Time.get_ticks_msec() - _rx_score_ms) / 1000)
		if not bool(out.get("ended", false)):
			var tl := int(out.get("time_left", -1))
			if tl > 0:
				out["time_left"] = maxi(0, tl - gone)
			var np := int(out.get("next_ping", -1))
			if np > 0:
				out["next_ping"] = maxi(0, np - gone)
		return out
	var ps := {}
	for p in _players:
		ps[p] = {"kills": int(_kills[p]), "losses": int(_losses[p]), "alive": int(_alive[p]), "out": bool(_out[p]),
				"hp": int(_hp.get(p, 0)), "team": _team_key(p)}
	var ts := {}
	for t in _teams:
		ts[t] = {"alive": int(_t_alive.get(t, 0)), "out": bool(_t_out.get(t, false)), "hp": int(_t_hp.get(t, 0)),
				"kills": int(_t_kills.get(t, 0)), "losses": int(_t_losses.get(t, 0)), "place": int(_t_place.get(t, 0)),
				"players": (_team_players.get(t, []) as Array).duplicate()}
	var nx := _next_mark()
	return {"time_left": _time_left(), "players": ps, "ended": _decided, "mode": _mode_rule, "open_city": _open_city,
			"ranked": _ranked, "next_ping": int(nx[0]), "next_kind": str(nx[1]), "sd": _sd_on, "series": _score_series(),
			"teams": ts, "sides": _sides, "ffa": _ffa, "split": _split, "winner_team": _winner_team,
			"last_two": _last_two}   # E4a (2026-11-23), 3.1


## Versus 0.9 (E1): Host – ms (Time.get_ticks_msec), SEIT der id für player ununterbrochen sichtbar ist; 0 = gerade verdeckt.
## Nie verdeckt gewesen (eigene, NPCs, von Anfang an sichtbar): Beginn der Partie.
func visible_since(player: int, id: int) -> int:
	if fog_hidden(player, id):
		return 0
	var vf: Variant = _vis_from.get(_team_key(player))   # PARTEIEN + GEFUEHL (E2): Team des Spielers
	if vf == null:
		return _t0
	return int((vf as Dictionary).get(id, _t0))


## Versus 0.9 (E1): Host – ist das Objekt (Ladung, Fernbombe, Draht) für player gerade verborgen? event_host hält dann CHARGE_PLACE …
## zurück. Unbekannte Objekte werden sofort eingeordnet; kennt fog_objects sie (noch) nicht, gilt OBJ_UNKNOWN_MS lang „verborgen“.
func obj_hidden(player: int, obj_id: int) -> bool:
	if not _host or _ended or obj_id == 0:
		return false
	var team := _team_key(player)   # PARTEIEN + GEFUEHL (E2): Objekte im Nebel je Team
	var h: Dictionary = _obj_hidden.get(team, _EMPTY)
	if h.has(obj_id):
		return true
	if _obj_known.has(obj_id):
		return false
	var now := Time.get_ticks_msec()
	_obj_scan(now, true)
	h = _obj_hidden.get(team, _EMPTY)
	if h.has(obj_id):
		return true
	if _obj_known.has(obj_id):
		return false
	var first := int(_obj_pending.get(obj_id, 0))
	if first == 0:
		_obj_pending[obj_id] = now
		_st["obj_pending"] += 1
		return true
	if now - first < OBJ_UNKNOWN_MS:
		return true
	_obj_pending.erase(obj_id)
	_obj_known[obj_id] = true   # nicht im Nebel geführt (fog_objects meldet es nie): frei
	return false


## Versus 0.9 (E1): Mitspieler – event_client reicht VS_LOCK (86) / VS_WARN (87) hierher → warn_shown
func net_on_event(kind: int, d: Dictionary) -> void:
	_st["net_events_rx"] += 1
	if kind == NetEvents.VS_LOCK:
		_emit1(warn_shown, {"kind": "lock", "agent": int(d.get("target", 0)), "on": bool(d.get("on", false)),
				"shooter": int(d.get("shooter", 0)), "from": d.get("muzzle", Vector3.ZERO), "s": 0.0})
	elif kind == NetEvents.VS_WARN:
		_emit1(warn_shown, {"kind": "missile" if int(d.get("kind", 0)) == NetEvents.WK_MISSILE else "warn",
				"agent": int(d.get("agent", 0)), "on": bool(d.get("on", false)), "shooter": 0, "from": d.get("at", Vector3.ZERO),
				"s": float(d.get("seconds", 0.0))})


## Versus 0.9 (E1): Host, nur Treiber – Spieluhr um seconds vorstellen (_t0 und damit alle Marken). Übersprungene Pings/Sweeps
## feuern nicht nach; ein übersprungener SD-Beginn kommt im nächsten Bild (mit seinem Sweep).
func debug_skip(seconds: float) -> void:
	if not _host or _ended:
		return
	_t0 -= int(seconds * 1000.0)
	var el := float(Time.get_ticks_msec() - _t0) / 1000.0
	while _ping_at >= 0.0 and _ping_at <= el:
		_ping_at += _ping_every
		if _sd_from >= 0.0 and _ping_at >= _sd_from:
			_ping_at = -1.0
	while _sd_on and _sweep_at >= 0.0 and _sweep_at <= el:
		_sweep_at += _sd_every
	_score_dirty = true
	_st["debug_skips"] += 1
	print("[VS] debug_skip %+.1f s → %d:%02d" % [seconds, floori(el / 60.0), int(el) % 60])


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.5 – Konsole win/lose (cheat_console._cmd_end über den Knotennamen): nur wo gerechnet
## wird (Host bzw. lokale Sitzung), sofort entscheiden – win → Team des lokalen Spielers, sonst das erste andere Team; Grund CHEAT.
## Sieger Platz 1, alle anderen Platz 2.
func cheat_end(win: bool) -> void:
	if not _host or _decided or _ended or _teams.is_empty():
		return
	var wt := _local_team if win else 0
	if not win:
		for t in _teams:
			if t != _local_team:
				wt = t
				break
	if wt == 0:
		wt = int(_teams[0])
	var places := {}
	for t in _teams:
		places[t] = 1 if t == wt else 2
	_st["cheat_end"] += 1
	_decide_places(places, WHY_CHEAT, Time.get_ticks_msec())
	print("[VS] cheat_end %s: Sieger Team %d" % ["win" if win else "lose", wt])


func stats() -> Dictionary:
	var out := _st.duplicate()
	out["us_frame_avg"] = float(_st["us_total"]) / float(maxi(int(_st["frames"]), 1))
	out["us_fog_avg"] = float(_st["us_fog_total"]) / float(maxi(int(_st["fog_updates"]), 1))
	out["host"] = _host
	out["players"] = _players.duplicate()
	out["limit_s"] = _limit_s
	# PARTEIEN + GEFUEHL (E2): Nebel je Team – "hidden"/"obj_hidden" je SPIELER (Liste seines Teams, E1-Leser), dazu je Team
	var hid := {}
	var hid_t := {}
	for t in _hidden.keys():
		hid_t[str(t)] = (_hidden[t] as Dictionary).keys()
	for p in _players:
		hid[str(p)] = (_hidden.get(_team_key(p), {}) as Dictionary).keys()
	out["hidden"] = hid
	out["hidden_teams"] = hid_t
	var oh := {}
	var oh_t := {}
	for t in _obj_hidden.keys():
		oh_t[str(t)] = (_obj_hidden[t] as Dictionary).keys()
	for p in _players:
		oh[str(p)] = (_obj_hidden.get(_team_key(p), {}) as Dictionary).keys()
	out["obj_hidden"] = oh
	out["obj_hidden_teams"] = oh_t
	out["fog_ids"] = _fog_ids.keys()
	out["decided"] = _decided
	out["winner"] = _winner
	out["winner_team"] = _winner_team
	var tof := {}
	for p in _team_of.keys():
		tof[str(p)] = int(_team_of[p])
	out["team_of"] = tof
	out["teams"] = _teams.duplicate()
	out["local_team"] = _local_team
	out["ffa"] = _ffa
	out["sides"] = _sides
	out["split"] = _split
	var pl := {}
	for t in _places.keys():
		pl[str(t)] = int(_places[t])
	out["places"] = pl
	out["elim"] = _elim.duplicate(true)
	out["cheats"] = _cheats
	out["why"] = _why
	out["ended"] = _ended
	out["over"] = _over.duplicate(true)
	out["score"] = score()
	out["sd_on"] = _sd_on
	out["ping_at"] = _ping_at
	out["sweep_at"] = _sweep_at
	out["elapsed_s"] = float(Time.get_ticks_msec() - _t0) / 1000.0
	out["open_city"] = _open_city
	out["ranked"] = _ranked
	out["gear"] = _gear
	out["rules"] = _rules_lines.duplicate()
	out["tuning"] = _tun != null
	out["versus_combat"] = _vc != null
	out["reported"] = _reported.size()
	# VS PC 1.0 (E3) (2026-11-23), 11 (a): Verteilungen (aus den Fächern; perf_reset setzt sie mit den Höchstwerten zurück)
	var fh: Array = []
	for v in _fog_hist:
		fh.append(int(v))
	out["fog_hist_us"] = fh
	out["us_fog_p99"] = _hist_q(_fog_hist, 0.99, int(_st["us_fog_max"]))
	var over2 := 0
	var tick := [0, 0, 0, 0, 0]      # ≤ 0,2 / ≤ 0,6 / ≤ 2 / ≤ 5 / > 5 ms
	for i in _fog_hist.size():
		var c := int(_fog_hist[i])
		if i >= HIST_FINE_US / HIST_BIN_US:
			over2 += c
		var upper := (i + 1) * HIST_BIN_US
		if i < HIST_FINE_US / HIST_BIN_US:
			tick[0 if upper <= 200 else (1 if upper <= 600 else 2)] += c
		elif i == HIST_FINE_US / HIST_BIN_US:
			tick[3] += c
		else:
			tick[4] += c
	out["fog_ticks_over_2ms"] = over2
	out["fog_tick_hist"] = tick
	out["us_live_p99"] = _hist_q(_live_hist, 0.99, int(_st["us_live_max"]))
	var tk := {}
	for p in _taken.keys():
		tk[str(p)] = int(_taken[p])
	out["taken"] = tk
	out["fin_step"] = _fin_step
	out["gate"] = _gate_set
	return out


## VS PC 1.0 (E3) (2026-11-23), 11 (a) – Messfenster des Treibers: nur Höchstwerte und Fächer zurück (keine Zähler; us_fog_max_go und
## us_fin_* bleiben – eigene Fenster)
func perf_reset() -> void:
	for k in ["us_max", "us_fog_max", "us_live_max", "us_emit_max", "us_max_play"]:
		_st[k] = 0
	_st["emit_max_kind"] = ""
	_st["fog_max_at_s"] = -1.0
	_st["fog_max_team"] = 0
	_fog_hist.fill(0)
	_live_hist.fill(0)
	_st["perf_resets"] += 1


## Quantil q (0..1) aus einem Fach-Histogramm (HIST_BINS): obere Kante des Fachs; im letzten Fach (> 5 ms) der Höchstwert top
static func _hist_q(hist: PackedInt32Array, q: float, top: int) -> int:
	var total := 0
	for v in hist:
		total += int(v)
	if total <= 0:
		return 0
	var need := ceili(q * float(total))
	var acc := 0
	for i in hist.size():
		acc += int(hist[i])
		if acc >= need:
			if i < HIST_FINE_US / HIST_BIN_US:
				return (i + 1) * HIST_BIN_US
			if i == HIST_FINE_US / HIST_BIN_US:
				return mini(5000, maxi(top, HIST_FINE_US))
			return maxi(top, 5000)
	return top


## Fach eines Messwerts (µs)
static func _hist_bin(us: int) -> int:
	if us < HIST_FINE_US:
		return clampi(us / HIST_BIN_US, 0, HIST_FINE_US / HIST_BIN_US - 1)
	return HIST_FINE_US / HIST_BIN_US if us <= 5000 else HIST_FINE_US / HIST_BIN_US + 1


## Zeit in einem emit-Aufruf zählen (us_emit_*; im Bild von der Messzeit abgezogen)
func _emit_done(kind: String, e0: int) -> void:
	var us := Time.get_ticks_usec() - e0
	_st["us_emit_total"] += us
	_frame_emit += us
	if us > int(_st["us_emit_max"]):
		_st["us_emit_max"] = us
		_st["emit_max_kind"] = kind


## Signal mit einem Argument senden und die Zeit der Empfänger zählen
func _emit1(sig: Signal, a: Variant) -> void:
	var e0 := Time.get_ticks_usec()
	sig.emit(a)
	_emit_done(String(sig.get_name()), e0)


## Signal mit zwei Argumenten senden (game_event: Art im Namen) und die Zeit der Empfänger zählen
func _emit2(sig: Signal, a: Variant, b: Variant) -> void:
	var e0 := Time.get_ticks_usec()
	sig.emit(a, b)
	_emit_done(String(sig.get_name()) + (":" + str(a) if a is String else ""), e0)


# ==============================================================================
#  JE BILD
# ==============================================================================

func _process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var now := Time.get_ticks_msec()
	_frame_emit = 0                    # VS PC 1.0 (E3) (2026-11-23), 11 (a): Empfängerzeit dieses Bilds
	var was_decided := _decided
	var fin_frame := false
	if _host:
		if not _ended:
			if _vc != null:
				_obj_scan(now)   # Versus 0.9 (E1): neue Ladungen/Drähte sofort einordnen (Host-Bild, event_host)
			for t in _teams:   # PARTEIEN + GEFUEHL (E2): ein Nebel je TEAM
				if now >= int(_next_fog.get(t, 0)):
					_next_fog[t] = now + int(1000.0 / FOG_HZ)
					var f0 := Time.get_ticks_usec()
					_fog_team(t, now)
					_note_fog_tick(Time.get_ticks_usec() - f0, int(t), now)   # VS PC 1.0 (E3): Verteilung statt nur Höchstwert
					break   # höchstens ein Team je Bild (gestaffelt)
			if now >= _next_poll:
				_next_poll = now + int(1000.0 / FOG_HZ)
				_poll(now)
			_schedule(now)   # Versus 0.9 (E1): UPLINK PING / SUDDEN DEATH
			if _score_dirty or now >= _next_score:
				_send_score(now)
			if _decided and now - _decided_ms >= int(END_DELAY * 1000.0):
				# VS PC 1.0 (E3) (2026-11-23), 11 (a): Abrechnung in 3 Bildern – Schritt 1 hier, 2 und 3 in den nächsten Bildern
				var s0 := Time.get_ticks_usec()
				_finish(now)
				_st["us_fin_1"] = Time.get_ticks_usec() - s0
				fin_frame = true
		elif _fin_step == 1:
			var s0 := Time.get_ticks_usec()
			_fin_step = 2
			_fin_fog(now)
			_st["us_fin_2"] = Time.get_ticks_usec() - s0
			fin_frame = true
		elif _fin_step == 2:
			var s0 := Time.get_ticks_usec()
			_fin_step = 3
			_fin_hand_over()
			_st["us_fin_3"] = Time.get_ticks_usec() - s0
			fin_frame = true
	elif now >= _next_reapply:
		_next_reapply = now + int(1000.0 / FOG_HZ)
		_client_reapply(now)
	if not _rules_done:
		_try_rules(now)
	var us := Time.get_ticks_usec() - t0
	_st["frames"] += 1
	_st["us_total"] += us
	_st["us_max"] = maxi(int(_st["us_max"]), us)
	# VS PC 1.0 (E3) (2026-11-23), 11 (a): Spielbilder ohne Abrechnung; „live“ = vor der Entscheidung, ohne Empfängerzeit
	if not fin_frame:
		_st["us_max_play"] = maxi(int(_st["us_max_play"]), us)
	if not was_decided and not _decided:
		var live := maxi(0, us - _frame_emit)
		_live_hist[_hist_bin(live)] += 1
		_st["us_live_max"] = maxi(int(_st["us_live_max"]), live)


## VS PC 1.0 (E3) (2026-11-23), 11 (a): ein gemessener Nebeltakt (µs) des Teams team – Summe, Fach, Höchstwert mit Zeitpunkt und Team,
## Höchstwert der ersten Sekunde nach GO
func _note_fog_tick(fu: int, team: int, now: int) -> void:
	_st["us_fog_total"] += fu
	_fog_hist[_hist_bin(fu)] += 1
	if fu > int(_st["us_fog_max"]):
		_st["us_fog_max"] = fu
		_st["fog_max_at_s"] = snappedf(float(now - _t0) / 1000.0, 0.1)
		_st["fog_max_team"] = team
	if now - _go_ms <= GO_WINDOW_MS:
		_st["us_fog_max_go"] = maxi(int(_st["us_fog_max_go"]), fu)


## Versus 0.9 (E1): Regelkarte einmal, sobald jemand rules_shown hört (beide Rollen); niemand nach RULES_WAIT_S: fertig
func _try_rules(now: int) -> void:
	if not get_signal_connection_list(&"rules_shown").is_empty():
		_rules_done = true
		_st["rules_emitted"] += 1
		_emit1(rules_shown, _rules_lines.duplicate())
	elif now - _t0 > int(RULES_WAIT_S * 1000.0):
		_rules_done = true


# ==============================================================================
#  HOST: NEBEL
# ==============================================================================

## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.3 – Nebel eines TEAMS neu (vorher je Spieler: _fog_player): verborgen = lebender Agent
## eines anderen Teams bzw. Gefolgsmann eines verfeindeten Besitzers, den kein Auge des Teams sieht (Nachleuchten, R9 Schuss, R10
## Treffer, Sweep nur für Agenten). Augen = lebende Agenten aller Trupps des Teams (rundum, FOG_RANGE × Höhe) + Gefolge des Teams
## (_follower_eyes: Kegel, FOLLOWER_EYE_M). Änderung → _fog_changed; sonst beim eigenen Team die Verborgenen erneut verdecken und an
## die anderen Spieler des Teams alle FOG_RESYNC_S eine v_fog. Dazu die Objekte im Nebel (_fog_objects_of, Augen = Agenten).
func _fog_team(team: int, now: int) -> void:
	_st["fog_updates"] += 1
	var eyes: Array = []
	var eye_at: Array = []
	for a in Squads.team_agents(team):
		if is_instance_valid(a) and not a.is_dead:
			eyes.append(a)
			eye_at.append(_pos_of(a))
	var fl: Array = []
	if _followers != null and is_instance_valid(_followers) and _followers.has_method("list"):
		var got: Variant = _followers.call("list")
		if got is Array:
			fl = got
	var feyes: Array = []
	var feye_at: Array = []
	_follower_eyes(team, fl, feyes, feye_at)
	if _space == null and _main is Node3D and (_main as Node3D).get_world_3d() != null:
		_space = (_main as Node3D).get_world_3d().direct_space_state
	var seen: Dictionary = _seen.get(team, {})
	_seen[team] = seen
	var hr: Dictionary = _hit_rev.get(team, {})
	if not hr.is_empty():
		for id in hr.keys():
			if now >= int(hr[id]):
				hr.erase(id)
	var old: Dictionary = _hidden.get(team, {})
	var hid := {}
	var sweep := now < _sweep_until
	var far := FOG_RANGE * Vision.max_height_factor()
	var far2 := far * far
	# VS PC 1.0 (E3) (2026-11-23), 11 (a): Gegner dieses Takts in EINER Liste (Agenten anderer Teams, dann feindliches Gefolge),
	# Prüfreihenfolge rotiert je Takt, höchstens FOG_RAYS_TICK Sichtstrahlen; wer danach einen Strahl bräuchte, behält seinen Stand
	_cand_node.clear()
	_cand_id.clear()
	_cand_f.clear()
	for u in _teams:
		if u == team:
			continue
		for t in Squads.team_agents(u):
			if not is_instance_valid(t) or t.is_dead:
				continue
			var id := int(t.net_id)
			if id == 0:
				continue
			_cand_node.append(t)
			_cand_id.append(id)
			_cand_f.append(0)
	# Versus 0.9 (E1): Gefolge feindlicher Spieler im Nebel wie Agenten (ohne Sweep)
	for f in fl:
		if f == null or not is_instance_valid(f) or bool(f.get("is_dead")):
			continue
		var owner := _follower_owner(f)
		if owner < 1 or not _owner_hostile_to(owner, team):
			continue
		var fid := int(f.get("net_id"))
		if fid == 0:
			continue
		_cand_node.append(f)
		_cand_id.append(fid)
		_cand_f.append(1)
	var n := _cand_id.size()
	var start := int(_fog_rot.get(team, 0)) % maxi(n, 1)
	var cut_at := -1
	_rays_left = FOG_RAYS_TICK
	for k in n:
		var idx := (start + k) % n
		var t: Variant = _cand_node[idx]
		var id := _cand_id[idx]
		var follower := _cand_f[idx] == 1
		# PAKET BTS (2026-11-24), 3.2 (a): ebenso der geortete letzte Agent einer Seite (LAST AGENT, _lone_ids bis ms)
		if (sweep or now < int(_lone_ids.get(id, 0))) and not follower:
			continue   # Versus 0.9 (E1): SUDDEN DEATH-Sweep – jeder lebende Agent sichtbar (kein „gesehen“, kein Nachleuchten)
		var v := _visible_to(t, id, _pos_of(t), eyes, eye_at, feyes, feye_at, seen, hr, far2, now)
		if v == 3:   # Strahlbudget aus: verborgen bleibt verborgen, sichtbar leuchtet nach
			if cut_at < 0:
				cut_at = k
			_st["fog_rays_cut"] += 1
			if old.has(id):
				hid[id] = t
		elif v == 0:
			hid[id] = t
			if follower:
				_st["fog_followers"] += 1
		elif v == 2 and not follower:
			_note_contact(now, team, id)
	_fog_rot[team] = (start + (cut_at if cut_at > 0 else 1)) % maxi(n, 1)
	if not _same_keys(old, hid):
		_hidden[team] = hid
		_fog_changed(team, old, hid, now)
	else:
		if team == _view_team_of(_local):   # E4a (2026-11-23), 3.4: die gezeigte Seite (sonst das eigene Team)
			_hide_local(hid)
		if now - int(_fog_sent_ms.get(team, 0)) >= int(FOG_RESYNC_S * 1000.0):
			_send_fog(team, now)
	_fog_objects_of(team, eyes, eye_at, far2)


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.3 – GEFOLGE ALS AUGEN eines Teams: Gefolgsleute, deren Besitzer im Team spielt, die leben und
## stehen (nicht im Wagen). Sie sehen nur im Kegel bis FOLLOWER_EYE_M (_visible_to).
func _follower_eyes(team: int, fl: Array, feyes: Array, feye_at: Array) -> void:
	for f in fl:
		if f == null or not is_instance_valid(f) or not (f is Node3D) or bool(f.get("is_dead")):
			continue
		if f.get("in_vehicle") != null:
			continue
		var owner := _follower_owner(f)
		if owner < 1 or _team_or_squad(owner) != team:
			continue
		feyes.append(f)
		feye_at.append((f as Node3D).global_position)
	_st["follower_eyes"] = maxi(int(_st["follower_eyes"]), feyes.size())


## Sichtbarkeit eines Gegners t (Agent oder Gefolgsmann) für die Augen eines Teams: 0 = verborgen, 1 = sichtbar (Nachleuchten,
## R10, R9), 2 = gerade wirklich gesehen (seen gesetzt). Billig zuerst: Nachleuchten, Treffer, dann je Auge Abstand vor dem Strahl.
## PARTEIEN + GEFUEHL (E2): danach das Gefolge des Teams (Kegel, FOLLOWER_EYE_M, Sichtstrahl wie Agenten; R9 gilt auch für sie).
## VS PC 1.0 (E3) (2026-11-23), 11 (a): 3 = nicht entschieden – ein Strahl wäre nötig, das Budget _rays_left des Takts ist aus.
func _visible_to(t, id: int, point: Vector3, eyes: Array, eye_at: Array, feyes: Array, feye_at: Array, seen: Dictionary,
		hr: Dictionary, far2: float, now: int) -> int:
	var linger := int(FOG_LINGER * 1000.0)
	var period := int(1000.0 / FOG_HZ)
	var last := int(seen.get(id, -1000000))
	if now - last < linger - period:
		return 1   # leuchtet sicher noch bis zum nächsten Takt nach: kein Strahl
	if not hr.is_empty() and now < int(hr.get(id, 0)):
		return 1   # R10: hat das Team gerade getroffen
	var shot := now < int(_shot_until.get(id, 0))
	var stats: Variant = _shot_stats.get(id) if shot else null
	var needed := false   # VS PC 1.0 (E3) (2026-11-23), 11 (a): ein Strahl wäre nötig gewesen, das Budget des Takts ist aus
	for k in eyes.size():
		var ep: Vector3 = eye_at[k]
		var dx := point.x - ep.x
		var dz := point.z - ep.z
		var d2 := dx * dx + dz * dz
		if shot and d2 <= _reveal_reach2(stats, point, ep):
			return 1
		if d2 > far2:
			continue
		if _rays_left <= 0:
			needed = true
			continue
		_rays_left -= 1
		_st["fog_pairs"] += 1
		if Vision.sees_from(eyes[k], point, FOG_RANGE, _space, _interiors, t):
			seen[id] = now
			return 2
	var near2 := FOLLOWER_EYE_M * FOLLOWER_EYE_M
	for k in feyes.size():
		var ep: Vector3 = feye_at[k]
		var dx := point.x - ep.x
		var dz := point.z - ep.z
		var d2 := dx * dx + dz * dz
		if shot and d2 <= _reveal_reach2(stats, point, ep):
			return 1
		if d2 > near2 or not Vision.in_cone(feyes[k], point):
			continue
		if _rays_left <= 0:
			needed = true
			continue
		_rays_left -= 1
		_st["fog_pairs"] += 1
		if Vision.sees_from(feyes[k], point, FOLLOWER_EYE_M, _space, _interiors, t):
			seen[id] = now
			return 2
	if needed:
		return 3   # VS PC 1.0 (E3): nicht geprüft – der Aufrufer lässt den Stand des letzten Takts stehen
	if now - last < linger:
		return 1
	return 0


## R9 (E1): Quadrat der Aufdeck-Reichweite eines Schusses für einen Beobachter: max(48, Reichweite der Waffe mit Höhe)
static func _reveal_reach2(stats: Variant, from: Vector3, to: Vector3) -> float:
	var r := FOG_SHOT_REVEAL_M
	if stats is Dictionary:
		r = maxf(r, WeaponStats.range_with_height(stats, from, to))
	return r * r


## Menge eines Teams geändert (E2: vorher je Spieler): eigenes Team lokal verdecken/aufdecken, die anderen Spieler des Teams bekommen
## v_fog. E1: visible_since pflegen.
func _fog_changed(team: int, old: Dictionary, hid: Dictionary, now: int) -> void:
	_st["fog_changes"] += 1
	var vf: Dictionary = _vis_from.get(team, {})
	_vis_from[team] = vf
	for id in old.keys():
		if not hid.has(id):
			vf[id] = now
	for id in hid.keys():
		vf.erase(id)
	if team == _view_team_of(_local):   # E4a (2026-11-23), 3.4: die gezeigte Seite (sonst das eigene Team)
		for id in old.keys():
			if not hid.has(id):
				var a: Variant = old[id]
				if is_instance_valid(a) and a.has_method("set_fog_hidden"):
					a.call("set_fog_hidden", false)
		_hide_local(hid)
	_send_fog(team, now)


func _hide_local(hid: Dictionary) -> void:
	for id in hid.keys():
		var a: Variant = hid[id]
		if is_instance_valid(a) and a.has_method("set_fog_hidden"):
			a.call("set_fog_hidden", true)
			_st["local_hide_calls"] += 1


## PARTEIEN + GEFUEHL (E2): v_fog eines Teams an JEDEN seiner Spieler außer dem lokalen (dieselbe Liste; einen Platz ohne Peer –
## CPU – verwirft die Sitzung selbst)
func _send_fog(team: int, now: int) -> void:
	var ids: Array = []
	var hid: Dictionary = _hidden.get(team, {})
	for id in hid.keys():
		ids.append(int(id))
	_fog_sent_ms[team] = now
	# E4a (2026-11-23), 3.4: Empfänger = jeder Spieler (außer dem lokalen), der diese Seite ZEIGT (eigenes Team bzw. beim Zuschauen das
	# Team des Gezeigten) – ohne Zuschauer dieselben Empfänger wie bisher
	for p in _players:
		if int(p) == _local or _view_team_of(int(p)) != team:
			continue
		if _send(int(p), {"k": "v_fog", "hidden": ids}):
			_st["v_fog_sent"] += 1


static func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k in a.keys():
		if not b.has(k):
			return false
	return true


## Lage einer Figur für den Nebel: im Wagen der Wagen (presence_point), sonst die Füße
static func _pos_of(a) -> Vector3:
	if a.in_vehicle != null and a.has_method("presence_point"):
		return a.presence_point()
	return (a as Node3D).global_position


## SCHUSS (combat.shots_fired / person_hurt): Schütze FOG_SHOT_REVEAL_S sichtbar – für jeden Gegner, der einen lebenden Agenten in
## der R9-Reichweite hat, sofort (der Schnappschuss dieses Takts trägt ihn schon, der Schuss geht mit Schützen hinaus)
func _on_shots(shooter, _pos: Vector3) -> void:
	_reveal_shooter(shooter)


func _on_hurt(shooter, _victim) -> void:
	_reveal_shooter(shooter)


func _reveal_shooter(shooter) -> void:
	if _ended or shooter == null or not is_instance_valid(shooter):
		return
	if not (shooter is Agent) and _follower_owner(shooter) < 1:
		return   # Versus 0.9 (E1): Agenten und Gefolge der Spieler (beide stehen im Nebel)
	var id := int(shooter.net_id)
	if id == 0:
		return
	var now := Time.get_ticks_msec()
	_shot_until[id] = now + int(FOG_SHOT_REVEAL_S * 1000.0)
	var wn: Variant = shooter.get("weapon_name")
	var stats: Dictionary = WeaponStats.of(str(wn) if wn != null else "")
	_shot_stats[id] = stats
	var from := _pos_of(shooter)
	for team in _teams:   # PARTEIEN + GEFUEHL (E2): je Team, Augen = lebende Agenten des Teams
		var hid: Dictionary = _hidden.get(team, {})
		if not hid.has(id):
			continue
		for a in Squads.team_agents(team):
			if not is_instance_valid(a) or a.is_dead:
				continue
			var q := _pos_of(a)
			if (q.x - from.x) * (q.x - from.x) + (q.z - from.z) * (q.z - from.z) <= _reveal_reach2(stats, from, q):
				var nh := hid.duplicate()
				nh.erase(id)
				_hidden[team] = nh
				_st["reveal_shots"] += 1
				_fog_changed(team, hid, nh, now)
				if shooter is Agent:
					_note_contact(now, team, id)
				break


## Toter (Agent oder Gefolgsmann): aus allen Nebel-Mengen (Tote sind immer sichtbar)
func _unfog_dead(victim) -> void:
	var id := int(victim.net_id)
	if id == 0:
		return
	var now := Time.get_ticks_msec()
	for team in _teams:   # PARTEIEN + GEFUEHL (E2): je Team
		var hid: Dictionary = _hidden.get(team, {})
		if hid.has(id):
			var nh := hid.duplicate()
			nh.erase(id)
			_hidden[team] = nh
			_fog_changed(team, hid, nh, now)


## Versus 0.9 (E1): R10 – Treffer eines feindlichen Schützen auf einen Spieler-Agenten (nie anonym): Schütze REVEAL_HIT_S lang für
## den Besitzer des Opfers sichtbar (sofort) + v_hit an ihn (Host lokal: hit_shown)
## PARTEIEN + GEFUEHL (E2) (2026-11-23): sichtbar für das TEAM des Opfers; v_hit/hit_shown weiter nur an den Besitzer des Opfers
func _on_hit_recorded(rec: Dictionary) -> void:
	_st["hits_rx"] += 1
	if _ended or bool(rec.get("anon", false)):
		return
	var sid := int(rec.get("shooter", 0))
	var sp := int(rec.get("sp", 0))
	var vp := int(rec.get("vp", 0))
	var vt := _team_key(vp)
	if sid == 0 or not _hostile_players(sp, vp) or not _hidden.has(vt):
		return
	var now := Time.get_ticks_msec()
	var reveal_s: Variant = _vrc.get("REVEAL_HIT_S")
	var hr: Dictionary = _hit_rev.get(vt, {})
	hr[sid] = now + int((float(reveal_s) if reveal_s != null else FOG_SHOT_REVEAL_S) * 1000.0)
	_hit_rev[vt] = hr
	var hid: Dictionary = _hidden.get(vt, {})
	if hid.has(sid):
		var nh := hid.duplicate()
		nh.erase(sid)
		_hidden[vt] = nh
		_st["reveal_hits"] += 1
		_fog_changed(vt, hid, nh, now)
	_note_contact(now, vt, sid)
	var d := {"k": "v_hit", "victim": int(rec.get("victim", 0)), "shooter": sid, "w": str(rec.get("w", "")),
			"dmg": float(rec.get("dmg", 0.0)), "head": bool(rec.get("head", false)), "sx": float(rec.get("sx", 0.0)),
			"sy": float(rec.get("sy", 0.0)), "sz": float(rec.get("sz", 0.0))}
	if vp == _local:
		_emit1(hit_shown, d)
	elif _send(vp, d):
		_st["v_hit_sent"] += 1


## Versus 0.9 (E1): erster Kontakt (echte Sicht, R9, R10) → game_event "contact" (M5), genau einmal
## PARTEIEN + GEFUEHL (E2): sehendes TEAM; "player" = kleinste Spielernummer des Teams (E1-Leser)
func _note_contact(now: int, team: int, id: int) -> void:
	if _contact or _ended:
		return
	_contact = true
	_st["contact_ms"] = now - _t0
	_emit2(game_event, "contact", {"t": now - _t0, "player": _first_player(team), "team": team, "id": id})
	# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13: kein print im Kontaktbild – MatchLog schreibt „contact“, die Zeit steht in der
	# Schlusszeile (Schritt 3)


## Besitzer eines Gefolgsmanns (persuaded_by.owner_player); 0 = keiner
static func _follower_owner(f) -> int:
	var lead: Variant = (f as Object).get("persuaded_by")
	if lead == null or not is_instance_valid(lead):
		return 0
	var op: Variant = (lead as Object).get("owner_player")
	return int(op) if op != null else 0


## Sind diese beiden Spieler verfeindet (verschiedene Teams)? 0 = keine Spielerseite
static func _hostile_players(a: int, b: int) -> bool:
	if a <= 0 or b <= 0 or a == b:
		return false
	var sa: Variant = Squads.squad_of_player(a)
	var sb: Variant = Squads.squad_of_player(b)
	if sa == null or sb == null:
		return true
	return int(sa.team) != int(sb.team)


# ==============================================================================
#  HOST: OBJEKTE IM NEBEL (Versus 0.9 (E1), A5)
# ==============================================================================

## fog_objects einmal je Bild (force: noch einmal – obj_hidden für ein unbekanntes Objekt); NEUE Objekte für jeden Spieler einordnen:
## eigene/verbündete sichtbar, feindliche nach Sicht. Host-Spieler: set_object_fogged.
func _obj_scan(_now: int, force := false) -> void:
	if _vc == null or not is_instance_valid(_vc):
		return
	var fr := Engine.get_process_frames()
	if fr == _obj_scan_frame and not force:
		return
	_obj_scan_frame = fr
	var u0 := Time.get_ticks_usec()
	_obj_list.clear()
	(_vc as Object).call("fog_objects", _obj_list)
	for o in _obj_list:
		var id := int((o as Dictionary).get("id", 0))
		if id == 0 or _obj_known.has(id):
			continue
		_obj_known[id] = true
		_obj_pending.erase(id)
		var owner := int((o as Dictionary).get("player", 0))
		var pos: Vector3 = (o as Dictionary).get("pos", Vector3.ZERO)
		for team in _teams:   # PARTEIEN + GEFUEHL (E2): je Team
			if not _owner_hostile_to(owner, team) or _obj_visible(team, pos):
				(_obj_seen[team] as Dictionary)[id] = true
			else:
				(_obj_hidden[team] as Dictionary)[id] = true
				_st["obj_hidden_set"] += 1
				if team == _local_team:
					(_vc as Object).call("set_object_fogged", id, true)
	_st["us_obj_total"] += Time.get_ticks_usec() - u0


## 5 Hz je Team (im Nebeltakt): seine verborgenen Objekte neu prüfen – gesehen = bleibt sichtbar; verschwundene vergessen
func _fog_objects_of(team: int, eyes: Array, eye_at: Array, far2: float) -> void:
	var oh: Dictionary = _obj_hidden.get(team, _EMPTY)
	if oh.is_empty():
		return
	var present := {}
	for o in _obj_list:
		var id := int((o as Dictionary).get("id", 0))
		if not oh.has(id):
			continue
		present[id] = true
		var pos: Vector3 = (o as Dictionary).get("pos", Vector3.ZERO)
		if _obj_seen_by(eyes, eye_at, pos, far2):
			oh.erase(id)
			(_obj_seen[team] as Dictionary)[id] = true
			_st["obj_revealed"] += 1
			if team == _local_team and _vc != null and is_instance_valid(_vc):
				(_vc as Object).call("set_object_fogged", id, false)
	for id in oh.keys():
		if not present.has(id):
			oh.erase(id)   # gezündet, eingesammelt, abgebaut


## Sieht ein lebender Agent des Teams das Objekt an pos? (E2: Augen = Agenten aller Trupps des Teams)
func _obj_visible(team: int, pos: Vector3) -> bool:
	var eyes: Array = []
	var eye_at: Array = []
	for a in Squads.team_agents(team):
		if is_instance_valid(a) and not a.is_dead:
			eyes.append(a)
			eye_at.append(_pos_of(a))
	if eyes.is_empty():
		return false
	var far := FOG_RANGE * Vision.max_height_factor()
	return _obj_seen_by(eyes, eye_at, pos, far * far)


## Dieselbe Sehregel wie für Agenten (32 m mit Höhe, Strahl gegen Häuser), Zielpunkt OBJ_POINT_Y über dem Objekt
func _obj_seen_by(eyes: Array, eye_at: Array, pos: Vector3, far2: float) -> bool:
	var point := pos + Vector3.UP * (OBJ_POINT_Y - Config.VISION_AIM)   # sees_from zielt auf point + VISION_AIM
	for k in eyes.size():
		var ep: Vector3 = eye_at[k]
		var dx := pos.x - ep.x
		var dz := pos.z - ep.z
		if dx * dx + dz * dz > far2:
			continue
		_st["fog_pairs"] += 1
		if Vision.sees_from(eyes[k], point, FOG_RANGE, _space, null, null):
			return true
	return false


# ==============================================================================
#  HOST: WARNUNGEN (Versus 0.9 (E1), A16)
# ==============================================================================

## versus_combat.lock_changed: Ziel gehört dem Host-Spieler → warn_shown lokal (Schütze 0, wenn er ihm verborgen ist), sonst VS_LOCK
## über event_host an den Besitzer des Ziels. „aus“ ohne gültiges Ziel: über den gemerkten LOCK des Schützen zugestellt.
func _on_lock(shooter, target, on: bool, muzzle: Vector3) -> void:
	if _ended:
		return
	var sid := _nid(shooter)
	var tid := _nid(target)
	var tp := Squads.player_of(target) if target != null and is_instance_valid(target) else 0
	if on:
		_locks_out[sid] = {"t": tid, "p": tp}
	else:
		var was: Variant = _locks_out.get(sid)
		_locks_out.erase(sid)
		if (tid == 0 or tp == 0) and was is Dictionary:
			tid = int((was as Dictionary).get("t", 0))
			tp = int((was as Dictionary).get("p", 0))
	if tp < 1 or tid == 0:
		return
	if tp == _local:
		_st["warn_local"] += 1
		_emit1(warn_shown, {"kind": "lock", "agent": tid, "on": on, "shooter": sid if sid != 0 and not fog_hidden(_local, sid) else 0,
				"from": muzzle, "s": 0.0})
		return
	var ev: Variant = _event_host()
	if ev != null:
		(ev as Object).call("vs_lock", shooter if shooter != null and is_instance_valid(shooter) else sid,
				target if target != null and is_instance_valid(target) else tid, on, muzzle)
		_st["locks_fwd"] += 1


## versus_combat.warned (E1: kind "missile", nur „an“ mit Dauer): Host-Spieler lokal, sonst VS_WARN an den Besitzer des Agenten
func _on_warned(agent, kind: String, on: bool, seconds: float, from: Vector3) -> void:
	if _ended or agent == null or not is_instance_valid(agent):
		return
	var ap := Squads.player_of(agent)
	var aid := _nid(agent)
	if ap < 1 or aid == 0:
		return
	if ap == _local:
		_st["warn_local"] += 1
		_emit1(warn_shown, {"kind": kind, "agent": aid, "on": on, "shooter": 0, "from": from, "s": seconds})
		return
	var ev: Variant = _event_host()
	if ev != null:
		(ev as Object).call("vs_warn", agent, NetEvents.WK_MISSILE if kind == "missile" else 0, on, seconds, from)
		_st["warns_fwd"] += 1


## event_host (Kind des ReplicationHost) oder null
func _event_host() -> Variant:
	if _main == null or not is_instance_valid(_main):
		return null
	var rep: Variant = _main.get("net_replicator")
	if rep == null or not is_instance_valid(rep) or not (rep as Object).has_method("event_host"):
		return null
	var ev: Variant = (rep as Object).call("event_host")
	return ev if ev != null and is_instance_valid(ev) and (ev as Object).has_method("vs_lock") else null


static func _nid(o) -> int:
	if o == null or not is_instance_valid(o):
		return 0
	var v: Variant = (o as Object).get("net_id")
	return int(v) if v != null else 0


# ==============================================================================
#  HOST: ABLAUF – UPLINK PING / SUDDEN DEATH (Versus 0.9 (E1), 4.2)
# ==============================================================================

func _schedule(now: int) -> void:
	if _decided or _times.is_empty():
		return
	var el := float(now - _t0) / 1000.0
	if _ping_at >= 0.0 and el >= _ping_at:
		_do_ping(now)
		while _ping_at >= 0.0 and _ping_at <= el:   # Aussetzer: verpasste Pings nicht nachholen
			_ping_at += _ping_every
			if _sd_from >= 0.0 and _ping_at >= _sd_from:
				_ping_at = -1.0
		_score_dirty = true
	if not _sd_on and _sd_from >= 0.0 and el >= _sd_from:
		_sd_on = true
		_st["sd"] += 1
		_emit1(banner, TXT_SD % int(_sd_every))
		_emit2(game_event, "sd", {"t": now - _t0})
		_sd_at_s = el   # VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13: statt print – steht in der Schlusszeile (Schritt 3)
		_do_sweep(now)
		_sweep_at = el + _sd_every
		_score_dirty = true
	elif _sd_on and _sweep_at >= 0.0 and el >= _sweep_at:
		_do_sweep(now)
		while _sweep_at <= el:
			_sweep_at += _sd_every
		_score_dirty = true
	# PAKET BTS (2026-11-24), 3.2 (a): LAST AGENT – außerhalb der SD alle _sd_every eine Ortung je Seite mit nur noch einem Agenten
	# (verpasste nicht nachholen); in der SD deckt der normale Sweep alles
	if not _sd_on and not _lone.is_empty():
		for t in _lone.keys():
			var at := float(_lone[t])
			if el < at:
				continue
			_lone_sweep(int(t), now)
			while at <= el:
				at += _sd_every
			_lone[t] = at


## UPLINK PING: je Spieler das xz-Mittel seiner lebenden Agenten auf PING_GRID_M gerastet, an BEIDE (v_ping) + banner
func _do_ping(_now: int) -> void:
	var grid := float(_tc.get("PING_GRID_M", 1.0))
	var pts: Array = []
	for p in _players:
		var sq: Variant = Squads.squad_of_player(p)
		if sq == null:
			continue
		var sx := 0.0
		var sz := 0.0
		var n := 0
		for a in sq.agents:
			if is_instance_valid(a) and not a.is_dead:
				var q := _pos_of(a)
				sx += q.x
				sz += q.z
				n += 1
		if n > 0:
			pts.append([p, snappedf(sx / n, grid), snappedf(sz / n, grid)])
	var d := {"k": "v_ping", "kind": "ping", "pts": pts, "s": float(_tc.get("PING_SHOW_S", 0.0))}
	_send(0, d)
	_st["pings"] += 1
	_emit1(ping_shown, d)
	_emit1(banner, TXT_PING)


## SWEEP: jeder lebende Agent SWEEP_SHOW_S für beide sichtbar (sofort aufgedeckt, Gefolge bleibt verborgen) + v_ping kind sweep
## E4a (2026-11-23), 3.1: last_two_left ≥ 0 = der Sweep von LAST TWO (v_ping trägt last_two + left_s; kein SD-Beginn beim Mitspieler)
func _do_sweep(now: int, last_two_left := -1) -> void:
	var show_s := float(_tc.get("SWEEP_SHOW_S", 0.0))
	_sweep_until = now + int(show_s * 1000.0)
	var pts: Array = []
	for a in Squads.all_agents():
		if is_instance_valid(a) and not a.is_dead:
			var q := _pos_of(a)
			pts.append([Squads.player_of(a), snappedf(q.x, 0.1), snappedf(q.z, 0.1)])
	for team in _teams:   # PARTEIEN + GEFUEHL (E2): je Team
		var old: Dictionary = _hidden.get(team, {})
		var nh := {}
		for id in old.keys():
			var o: Variant = old[id]
			if o != null and is_instance_valid(o) and not (o is Agent):
				nh[id] = o   # Gefolge bleibt verborgen (freigegebene fallen weg)
		if nh.size() != old.size():
			_hidden[team] = nh
			_fog_changed(team, old, nh, now)
	var d := {"k": "v_ping", "kind": "sweep", "pts": pts, "s": show_s}
	if last_two_left >= 0:
		d["last_two"] = true
		d["left_s"] = last_two_left
	_send(0, d)
	_st["sweeps"] += 1
	_emit1(ping_shown, d)


## Nächste Marke für score(): [Sekunden bis dahin | -1, "ping" | "sweep"]
func _next_mark() -> Array:
	if _decided or _times.is_empty():
		return [-1, "ping"]
	var el := float(_clock_ms() - _t0) / 1000.0   # VS PC 1.0 (E3) (2026-11-23), (g): in der Pause steht auch der Ping-Zähler
	if _sd_on:
		return [maxi(0, ceili(_sweep_at - el)) if _sweep_at >= 0.0 else -1, "sweep"]
	if _ping_at >= 0.0 and (_sd_from < 0.0 or _ping_at < _sd_from):
		return [maxi(0, ceili(_ping_at - el)), "ping"]
	if _sd_from >= 0.0:
		return [maxi(0, ceili(_sd_from - el)), "sweep"]
	return [-1, "ping"]


## Serie für score(): nach dem Ende die von series_result, vorher aus START in derselben Form; {} ohne Serie
func _score_series() -> Dictionary:
	var done: Variant = _over.get("series")
	if done is Dictionary and not (done as Dictionary).is_empty():
		return (done as Dictionary).duplicate(true)
	if _series_start.is_empty():
		return {}
	var w: Variant = _series_start.get("wins")
	return {"game": int(_series_start.get("game", 1)), "wins": (w as Dictionary).duplicate() if w is Dictionary else {},
			"over": false, "winner": 0, "next_in": 0.0}


# ==============================================================================
#  HOST: WERTUNG UND ENDE (A12; E1: A7, A12 neu, A20)
# ==============================================================================

## combat.person_killed: Versus 0.9 (E1) – Agent als Opfer: Tod melden (Täter nach A20, KILL FEED, Abschuss); jedes Opfer aufdecken
func _on_killed(shooter, victim) -> void:
	if _ended or victim == null or not is_instance_valid(victim):
		return
	if victim is Agent:
		_report_death(victim, shooter if shooter != null and is_instance_valid(shooter) else null)
	_unfog_dead(victim)


## Versus 0.9 (E1): Tod eines Spieler-Agenten genau einmal melden – Täter (A20), Abschuss für den Spieler des Täters, v_kill je
## Empfänger (8.2), Host-Signal kill_feed
func _report_death(victim, shooter) -> void:
	var vid := int(victim.net_id)
	if vid == 0 or _reported.has(vid):
		return
	_reported[vid] = true
	var now := Time.get_ticks_msec()
	var vp := Squads.player_of(victim)
	var k := _killer_of(victim, vp, shooter)
	var kid := int(k["id"])
	var kp := int(k["kp"])
	# MP-PRÜFUNG (2026-11-30): nach der Entscheidung (END_DELAY) zählt kein Abschuss mehr – die Computer geben dann keine Befehle
	# mehr (bot_director release_all), Menschen könnten sonst noch Geld/Statistik einsammeln; Meldung und Aufdecken bleiben
	if kp >= 1 and not _decided and _hostile_players(kp, vp) and _kills.has(kp):
		_kills[kp] = int(_kills[kp]) + 1
		_score_dirty = true
		_st["kills_rx"] += 1
	var cause := "city"
	if kid != 0 and kp >= 1:
		cause = "follower" if bool(k["follower"]) else "agent"
	elif str(k["role"]) != "":
		cause = "npc"
	# Rückblick: NUR Treffer DIESES Täters im Fenster BLAME_WINDOW_MS (hits, span; dazu Waffe/Kopf/Abstand/Lage des letzten) – EIN
	# REGELWERK (E-R) (2026-11-23): EIN Täterfenster aus game_rules statt des früheren Fensters in mp_tuning
	var hits := 0
	var first_t := 0
	var last_t := 0
	var w := str(k["w"])
	var head := false
	var dist := 0.0
	var kx := 0.0
	var kz := 0.0
	var have_pos := false
	if kid != 0 and _vc != null and is_instance_valid(_vc) and (_vc as Object).has_method("last_hits"):
		var recs: Variant = (_vc as Object).call("last_hits", vid, int(_vrc.get("BLAME_WINDOW_MS", 6000)))
		if recs is Array:
			for rec in recs:
				if not (rec is Dictionary) or int((rec as Dictionary).get("shooter", 0)) != kid:
					continue
				var r: Dictionary = rec
				hits += 1
				if first_t == 0:
					first_t = int(r.get("t", 0))
				last_t = int(r.get("t", 0))
				if str(r.get("w", "")) != "":
					w = str(r.get("w", ""))
				head = bool(r.get("head", false))
				dist = float(r.get("dist", 0.0))
				kx = float(r.get("sx", 0.0))
				kz = float(r.get("sz", 0.0))
				have_pos = true
	var ko: Variant = k["obj"]
	if ko != null and is_instance_valid(ko) and ko is Node3D:
		var kpos := (ko as Node3D).global_position
		if not have_pos:
			dist = snappedf(kpos.distance_to((victim as Node3D).global_position), 0.1)
		kx = snappedf(kpos.x, 0.01)
		kz = snappedf(kpos.z, 0.01)
	var span := snappedf(float(last_t - first_t) / 1000.0, 0.1) if hits > 0 else 0.0
	var base := {"k": "v_kill", "t": now - _t0, "killer": kid, "kp": kp, "follower": bool(k["follower"]), "role": str(k["role"]),
			"victim": vid, "vp": vp, "w": w, "head": head, "dist": dist, "hits": hits, "span": span, "anon": bool(k["anon"]),
			"kx": kx, "kz": kz, "cause": cause}
	for p in _players:
		var d := base.duplicate()
		var anon: bool = bool(k["anon"]) or (kid != 0 and int(p) != kp and fog_hidden(int(p), kid))
		d["anon"] = anon
		if anon and p != kp:
			d["killer"] = 0
			d["kx"] = 0.0
			d["kz"] = 0.0
		if p == _local:
			_emit1(kill_feed, d)
		else:
			_send(p, d)
		# VS PC 1.0 (E3) (2026-11-23), 9.3: je Spieler die für IHN maskierte Kopie (auch für den lokalen) – für alle Hörer gleich
		_emit2(kill_feed_seat, int(p), d.duplicate())
		_st["kills_seat"] += 1
	_st["kills_fed"] += 1


## A20: {"id", "kp", "follower", "role", "anon", "w", "obj"} – feindlicher Schütze aus person_killed, sonst versus_combat.blame_of,
## sonst NPC (Schütze bzw. letzter Treffer mit Rolle), sonst niemand (THE CITY)
func _killer_of(victim, vp: int, shooter) -> Dictionary:
	var out := {"id": 0, "kp": 0, "follower": false, "role": "", "anon": false, "w": "", "obj": null}
	if shooter != null:
		var sp := Squads.player_of(shooter)
		if sp >= 1 and _hostile_players(sp, vp):
			out["id"] = _nid(shooter)
			out["kp"] = sp
			out["follower"] = not (shooter is Agent)
			var wn: Variant = (shooter as Object).get("weapon_name")
			out["w"] = str(wn) if wn != null else ""
			out["obj"] = shooter
			return out
	if _vc != null and is_instance_valid(_vc) and (_vc as Object).has_method("blame_of"):
		var b: Variant = (_vc as Object).call("blame_of", victim)
		if b is Dictionary and not (b as Dictionary).is_empty():
			var bd: Dictionary = b
			out["id"] = int(bd.get("shooter", 0))
			out["kp"] = int(bd.get("sp", 0))
			out["follower"] = bool(bd.get("follower", false))
			out["anon"] = bool(bd.get("anon", false))
			out["w"] = str(bd.get("w", ""))
			out["obj"] = NetIds.find(int(out["id"])) if int(out["id"]) != 0 else null
			return out
	if shooter != null and Squads.player_of(shooter) == 0:
		var role: Variant = (shooter as Object).get("role")
		if role is String and str(role) != "":
			out["role"] = str(role).to_upper()
			out["id"] = _nid(shooter)   # NPC: nie im Nebel – seine Treffer und Lage für den Rückblick
			out["obj"] = shooter
			var wn: Variant = (shooter as Object).get("weapon_name")
			out["w"] = str(wn) if wn != null else ""
			return out
	if _vc != null and is_instance_valid(_vc) and (_vc as Object).has_method("last_hits"):
		var recs: Variant = (_vc as Object).call("last_hits", _nid(victim), int(_vrc.get("BLAME_WINDOW_MS", 6000)))   # E-R: EIN Fenster
		if recs is Array:
			for i in range((recs as Array).size() - 1, -1, -1):
				var r: Variant = (recs as Array)[i]
				if r is Dictionary and str((r as Dictionary).get("role", "")) != "":
					out["role"] = str((r as Dictionary)["role"]).to_upper()
					out["w"] = str((r as Dictionary).get("w", ""))
					out["id"] = int((r as Dictionary).get("shooter", 0))
					out["obj"] = NetIds.find(int(out["id"])) if int(out["id"]) != 0 else null
					return out
	return out


## FOG_HZ: Verluste, Lebende, LP, Ausgeschiedene; E1: Tote ohne person_killed melden (A20); Entscheidung nach A12
## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4: danach je TEAM (Lebende/LP aus Squads.team_agents, Abschüsse/Verluste der Spieler);
## Team aus → _elim + side_out; Entscheidung über _rank_places, wenn ≤ 1 Team steht (why_elim: Grund dafür, FFA-Abgang FORFEIT)
## bzw. bei Zeitablauf.
func _poll(now: int, why_elim := WHY_ELIMINATION) -> void:
	for p in _players:
		var alive := 0
		var dead := 0
		var hp := 0.0
		var sq: Variant = Squads.squad_of_player(p)
		if sq != null:
			for a in sq.agents:
				if not is_instance_valid(a) or a.is_dead:
					dead += 1
					if is_instance_valid(a) and not _reported.has(int(a.net_id)):
						_st["deaths_polled"] += 1
						_report_death(a, null)   # Versus 0.9 (E1): Tod ohne person_killed (Sturz, Wagen, Einsturz …)
						_unfog_dead(a)
				else:
					alive += 1
					hp += maxf(float(a.health), 0.0)
		var out := alive == 0
		if alive != int(_alive[p]) or dead != int(_losses[p]) or out != bool(_out[p]) or roundi(hp) != int(_hp.get(p, 0)):
			_score_dirty = true
		_alive[p] = alive
		_losses[p] = dead
		_out[p] = out
		_hp[p] = roundi(hp)
	# PARTEIEN + GEFUEHL (E2) (2026-11-23): Teams
	var gone_now: Array = []   # [Team, LP des vorigen Takts]
	for t in _teams:
		var alive := 0
		var hp := 0.0
		for a in Squads.team_agents(t):
			if is_instance_valid(a) and not a.is_dead:
				alive += 1
				hp += maxf(float(a.health), 0.0)
		if not _t_start.has(t):
			_t_start[t] = alive   # PAKET BTS (2026-11-24), 3.2 (a): Lebende beim ersten _poll (LAST AGENT nur ab 2 zu Beginn)
		var kills := 0
		var losses := 0
		for p in _team_players.get(t, []):
			kills += int(_kills.get(p, 0))
			losses += int(_losses.get(p, 0))
		var was_out := bool(_t_out.get(t, false))
		var out := alive == 0 or _forced_out.has(t)
		if out != was_out or alive != int(_t_alive.get(t, 0)) or roundi(hp) != int(_t_hp.get(t, 0)) \
				or kills != int(_t_kills.get(t, 0)) or losses != int(_t_losses.get(t, 0)):
			_score_dirty = true
		if out and not was_out and not _decided:
			gone_now.append([t, int(_t_hp.get(t, 0))])
		_t_alive[t] = alive
		_t_hp[t] = roundi(hp)
		_t_kills[t] = kills
		_t_losses[t] = losses
		_t_out[t] = out
	if not gone_now.is_empty():
		_elim_tick += 1
		for g in gone_now:
			_elim.append({"team": int(g[0]), "hp": int(g[1]), "tick": _elim_tick, "t": now - _t0})
		var ranks := _rank_places(false)
		for g in gone_now:
			var t := int(g[0])
			_t_place[t] = int(ranks.get(t, 0))
			_st["side_out"] += 1
			_emit2(side_out, t, int(_t_place[t]))
			# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13: kein print – Plätze stehen in der Schlusszeile (Schritt 3)
			# E4a (2026-11-23), 3.4: Chatfilter der Sitzung (Ausgeschiedene schreiben nur an Ausgeschiedene)
			var net = _session()
			if net != null and (net as Object).has_method("note_side_out"):
				(net as Object).call("note_side_out", t)
			# E4a (2026-11-23), 3.4: gemerkte Zuschau-Wünsche der Spieler dieses Teams jetzt erfüllen
			for w in _spec_wait.keys():
				if _team_key(int(w)) == t:
					spectate(int(w), int(_spec_wait[w]))
	if _decided or _teams.size() < 2:
		return
	var standing := 0
	for t in _teams:
		if not bool(_t_out.get(t, false)):
			standing += 1
	if standing <= 1:
		_decide_places(_rank_places(false), why_elim, now)
		return
	# E4a (2026-11-23), 3.1: LAST TWO – von ≥ 3 Seiten stehen nur noch 2 (einmal je Partie)
	if standing == 2 and not _last_two and _start_sides() >= 3:
		_begin_last_two(now)
	if _limit_s > 0 and now - _t0 >= _limit_s * 1000:
		# PAKET BTS (2026-11-24), 3.2 (b): mit ≥ 3 Startseiten zählen die Abschüsse zuerst (eigener Grund für den Endschirm)
		_decide_places(_rank_places(true), WHY_TIME_UP_KILLS if _start_sides() >= 3 else WHY_TIME_UP, now)
		return
	_lone_poll(now)   # PAKET BTS (2026-11-24), 3.2 (a): LAST AGENT – nach der Entscheidung, nur solange die Partie offen ist


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4 – PLÄTZE je Team = 1 + Zahl der Teams mit strikt besserem Schlüssel (geteilte Plätze bei
## Gleichstand). Schlüssel [Stufe, a, b]: stehendes Team [2, 0, 0] – bei Zeitablauf [2, Lebende, LP]; ausgeschiedenes [1, Takt des
## Ausscheidens, LP des vorigen Takts] (späterer Takt = besser; die LP zählen nur im FFA – bei 2 Teams ist ein gleichzeitiges Aus DRAW).
## PAKET BTS (2026-11-24), 3.2 (b) – alle Schlüssel 4 lang: stehend ohne Zeitablauf [2, 0, 0, 0]; bei Zeitablauf mit ≥ 3 Startseiten
## [2, Abschüsse, Lebende, LP] (FFA: wer sich nur versteckt, gewinnt nicht mehr), mit 2 Seiten wie bisher [2, Lebende, LP, 0];
## ausgeschieden [1, Takt, LP (nur FFA), 0].
func _rank_places(time_up: bool) -> Dictionary:
	var by_kills := time_up and _start_sides() >= 3
	var keys := {}
	for t in _teams:
		if not bool(_t_out.get(t, false)):
			if not time_up:
				keys[t] = [2, 0, 0, 0]
			elif by_kills:
				keys[t] = [2, int(_t_kills.get(t, 0)), int(_t_alive.get(t, 0)), int(_t_hp.get(t, 0))]
			else:
				keys[t] = [2, int(_t_alive.get(t, 0)), int(_t_hp.get(t, 0)), 0]
		else:
			keys[t] = [1, 0, 0, 0]
	for e in _elim:
		var t := int((e as Dictionary).get("team", 0))
		if keys.has(t) and bool(_t_out.get(t, false)):
			# MP-PRÜFUNG (2026-11-30): im FFA bricht bei gleichem Takt und gleichen LP zuletzt die Zahl der Abschüsse den Gleichstand
			# (bei Zeitablauf stehen Abschüsse → Lebende → LP schon oben; zugefügter Schaden wird nirgends je Seite gezählt)
			keys[t] = [1, int((e as Dictionary).get("tick", 0)), int((e as Dictionary).get("hp", 0)) if _ffa else 0,
					int(_t_kills.get(t, 0)) if _ffa else 0]
	var out := {}
	for t in _teams:
		var better := 0
		for u in _teams:
			if u != t and _key_greater(keys[u], keys[t]):
				better += 1
		out[t] = better + 1
	return out


static func _key_greater(a: Array, b: Array) -> bool:
	for i in mini(a.size(), b.size()):
		if int(a[i]) != int(b[i]):
			return int(a[i]) > int(b[i])
	return false


## PARTEIEN + GEFUEHL (E2) (2026-11-23): ENTSCHEIDUNG mit Plätzen je Team – Sieger = das EINE Team auf Platz 1 (geteilter erster Platz
## oder alle gleich = 0, DRAW); _winner = kleinste Spielernummer des Siegerteams (E1-Leser). Ersetzt _decide(winner, why, now).
func _decide_places(places: Dictionary, why: String, now: int) -> void:
	_places = places.duplicate()
	var firsts: Array = []
	for t in _teams:
		_t_place[t] = int(places.get(t, 0))
		if int(places.get(t, 0)) == 1:
			firsts.append(t)
	_winner_team = int(firsts[0]) if firsts.size() == 1 else 0
	_winner = _first_player(_winner_team) if _winner_team != 0 else 0
	_decided = true
	_decided_ms = now
	_why = why
	_score_dirty = true
	_emit2(game_event, "decided", {"t": now - _t0, "winner": _winner, "winner_team": _winner_team, "why": why,
			"places": _places_txt()})   # Versus 0.9 (E1); E2: Team und Plätze
	print("[NET] VERSUS entschieden: %s, %s nach %.1f s, Plätze %s" % ["DRAW" if _winner_team == 0 else "Sieger Team %d" %
			_winner_team, why, (now - _t0) / 1000.0, str(_places_txt())])


## Plätze mit Teamnummer als Text (over, game_event, Protokoll)
func _places_txt() -> Dictionary:
	var out := {}
	for t in _places.keys():
		out[str(t)] = int(_places[t])
	return out


## Versus 0.9 (E1), A7: player_left (nur Host) während die Partie läuft → FORFEIT für den übrigen Spieler, Banner genau einmal
## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.5: FORFEIT nur, wenn das Team des Gegangenen KEINEN anderen nicht gegangenen Platz hat –
## 2 Teams: das andere gewinnt; FFA: sein Team ist aus (Platz danach, Entscheidung wie ELIMINATION mit Grund FORFEIT). Sonst bleibt sein
## Trupp stehen: Banner "PLAYER n LEFT", Signal player_gone, Partie-Nachricht v_left an alle.
func _on_player_left(player: int, _reason: String) -> void:
	if not _host or _ended or not _players.has(player):
		return
	_left_now[player] = true
	if _decided:
		return
	var now := Time.get_ticks_msec()
	var team := _team_key(player)
	var alone := true
	for p in _team_players.get(team, []):
		if int(p) != player and not _left(int(p)):
			alone = false
			break
	# E4a (2026-11-23), 3.1: ist das Team schon aus, gibt es nichts zu übernehmen und nichts aufzugeben – nur die Meldung
	if bool(_t_out.get(team, false)):
		_st["players_gone"] += 1
		_emit1(banner, TXT_LEFT % player)
		_emit1(player_gone, player)
		_send(0, {"k": "v_left", "p": player, "takeover": false, "s": int((now - _t0) / 1000)})
		_emit2(game_event, "left", {"t": now - _t0, "player": player, "team": team, "takeover": false})
		return
	# E4a (2026-11-23), 3.1 (KONZEPT 6.6): mit ≥ 3 Seiten übernimmt der Computer auch einen allein gespielten Trupp (Regel nach
	# SEITENZAHL – kein verschenkter Platz, kein Königsmachen); 2 Seiten: allein = FORFEIT wie bisher
	if not alone or _start_sides() >= 3:
		# VS PC 1.0 (E3) (2026-11-23), 9.3 (KONZEPT 6.6): sein Team spielt weiter – der Computer übernimmt seinen Platz (main legt bei
		# Bedarf den Knoten „Bots“ an, der Director hört computer_takes_over). Erst der Merker der Sitzung (seat_tag), dann die Signale.
		_st["players_gone"] += 1
		_st["takeovers"] += 1
		var sec := int((now - _t0) / 1000)
		_taken[player] = sec
		var net = _session()
		if net != null and (net as Object).has_method("note_takeover"):
			(net as Object).call("note_takeover", player)
		_emit1(banner, TXT_TAKEOVER % player)
		_emit1(player_gone, player)
		_emit1(computer_takes_over, player)
		_send(0, {"k": "v_left", "p": player, "takeover": true, "s": sec})
		_emit2(game_event, "left", {"t": now - _t0, "player": player, "team": team, "takeover": true})
		print("[VS] Spieler %d gegangen – Team %d spielt weiter, Computer übernimmt (%d s)" % [player, team, sec])
		return
	_st["forfeit"] += 1
	_emit1(banner, TXT_FORFEIT % player)
	if _teams.size() <= 2:
		var places := {}
		for t in _teams:
			places[t] = 2 if t == team else 1
		_decide_places(places, WHY_FORFEIT, now)
	else:
		_forced_out[team] = true
		_poll(now, WHY_FORFEIT)
	_emit2(game_event, "forfeit", {"t": now - _t0, "player": player, "team": team, "winner": _winner, "winner_team": _winner_team})
	print("[VS] FORFEIT: Spieler %d gegangen (Team %d), Sieger Team %d" % [player, team, _winner_team])


## VS PC 1.0 (E3) (2026-11-23), Nachtrag (g): in der Pause zählt _pause_from statt der Wanduhr – die Uhr steht, statt nach dem Fortsetzen
## zurückzuspringen (_shift_clock schiebt dann _t0)
func _time_left() -> int:
	if _limit_s <= 0:
		return -1
	var at := _decided_ms if _decided else _clock_ms()
	return maxi(0, _limit_s - int((at - _t0) / 1000))


## VS PC 1.0 (E3) (2026-11-23), (g): „jetzt“ der Spieluhr in ms – in der Pause ihr Beginn
func _clock_ms() -> int:
	return _pause_from if _pause_from >= 0 else Time.get_ticks_msec()


func _send_score(now: int) -> void:
	_score_dirty = false
	_next_score = now + int(SCORE_RESYNC_S * 1000.0)
	var d := score()
	d["k"] = "v_score"
	if _send(0, d):
		_st["v_score_sent"] += 1


## END_DELAY nach der Entscheidung: buchen je Spieler (nicht gegangen) – versus + E1 earn (Auszahlung), Nebel weg, Serie werten,
## over über den Runner
## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.6: result aus der Wertung → settle (die EINE Rechnung) → gebucht wird NUR bei Faktor > 0,
## ohne Cheats (main.cheats_used), für nicht Gegangene mit Wallet (Host selbst oder net.wallets); sonst keine Buchung (auch keine
## Statistik). Serie je Team (net.series_result(winner_team)). over = E1-Felder + winner_team, places, sides, ffa, split, teams,
## cheats, practice, pay_factor (ranked = START.ranked).
## VS PC 1.0 (E3) (2026-11-23), 11 (a)/9.3: das ist SCHRITT 1 der Abrechnung in 3 Bildern (danach _fin_fog, dann _fin_hand_over –
## je ein Bild, aus _process): settle, Buchung (versus mit "vs_cpu", "cpu_elo", "elo_k" – Profiles bucht daraus die VS-PC-Akte),
## Serie, over (+ "bots" = Bots.report(), "takeover"), game_event "end" (MatchLog schreibt im nächsten Bild).
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: die Buchungen werden hier nur gemerkt (_fin_books), gebucht in Schritt 2.
func _finish(now: int) -> void:
	_ended = true
	_fin_step = 1
	_poll(now)   # letzte Zahlen (wer in der Nachspielzeit noch fiel)
	var time := snappedf(float(_decided_ms - _t0) / 1000.0, 0.1)
	_cheats = _main != null and is_instance_valid(_main) and _main.get("cheats_used") == true
	var pstats := {}
	for p in _players:
		pstats[str(p)] = {"kills": int(_kills[p]), "losses": int(_losses[p])}
	var result := {"winner_team": _winner_team, "places": _places_txt(), "players": pstats}
	var bill := settle(_start_for_settle(), result, _cheats)
	_st["settled"] += 1
	var rows: Array = bill.get("rows", [])
	var bill_pay: Dictionary = bill.get("pay", {})
	var bill_f: Dictionary = bill.get("pay_factor", {})
	var pays := {}
	for p in _players:
		pays[p] = 0 if _left(p) else int(bill_pay.get(str(p), 0))
	for r in rows:
		if r is Array and (r as Array).size() >= 4 and _left(int(r[0])):
			r[3] = 0   # Gegangene: keine Auszahlung (E1)
	var wallets: Variant = _main.get("net_wallets") if _main != null and is_instance_valid(_main) else null
	var skipped := 0
	var vs_cpu: Dictionary = bill.get("vs_cpu", {})      # VS PC 1.0 (E3) (2026-11-23): Gegner ganz Computer → deren stärkste Stufe
	var cpu_elo: Dictionary = bill.get("cpu_elo", {})
	var vs_plus: Dictionary = bill.get("vs_plus", {}) if bill.get("vs_plus") is Dictionary else {}   # E4a (2026-11-23), 4
	for p in _players:
		if _left(p):
			continue
		if _cheats or float(bill_f.get(str(p), 0.0)) <= 0.0 or not _has_wallet(p):
			skipped += 1
			continue
		var team := _team_key(p)
		var b := {"k": KIND, "won": _winner_team != 0 and team == _winner_team, "draw": _winner_team == 0,
				"kills": int(_kills[p]), "losses": int(_losses[p]), "time": time,
				"vs_cpu": str(vs_cpu.get(str(p), "")), "cpu_elo": int(cpu_elo.get(str(p), 0)),
				"elo_k": int(_tc.get("BOT_ELO_K", 16))}   # VS PC 1.0 (E3) (2026-11-23), 9.3/10.8
		# E4a (2026-11-23), 2 (5)/3.3/4: EINE Buchung – die Auszahlung reist mit (earn, earn_why; Profiles bucht sie im selben Schritt),
		# dazu Platz, Seitenzahl, HANDICAP der Partie und Gegner IMPOSSIBLE+
		b["earn"] = int(pays[p])
		b["earn_why"] = TXT_PAYOUT_WHY
		b["place"] = int(_places.get(team, 0))
		b["sides"] = _start_sides()
		b["handicap"] = bill.get("handicap") == true
		b["vs_plus"] = bool(vs_plus.get(str(p), false))
		b["even"] = bill.get("even") == true   # MP-PRÜFUNG (2026-11-30): alle Seiten gleich viele Grundagenten → Elo darf werten
		if is_instance_valid(wallets) and (wallets as Object).has_method("book"):
			# VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: nur MERKEN – gebucht wird in Schritt 2 (_fin_fog); die Zähler zählen wie bisher hier
			_fin_books.append([p, b])
			_st["booked"] += 1
			if int(pays[p]) > 0:
				_st["payout_booked"] += 1   # E4a: Auszahlung in derselben Buchung (Zähler wie bisher)
	var series := {}
	var net = _session()
	if net != null and (net as Object).has_method("series_result"):
		# MP-PRÜFUNG (2026-11-30): mit Cheats zählt der Sieg weder in der Serie noch im VS-PC-Trend – gewertet wird wie DRAW
		# (0: das Spiel der Serie ist gespielt, niemand bekommt den Sieg; der Trend steht danach auf 0/0 statt einen Cheat-Sieg zu zählen)
		var sr: Variant = (net as Object).call("series_result", 0 if _cheats else _winner_team)
		if sr is Dictionary:
			series = sr
	var teams_txt := {}
	for t in _teams:
		teams_txt[str(t)] = (_team_players.get(t, []) as Array).duplicate()
	_over = {"k": "over", "kind": KIND, "winner": _winner, "why": _why, "time": time, "rows": rows, "series": series,
			"ranked": _ranked, "mode": _mode_rule, "open_city": _open_city, "winner_team": _winner_team,
			"places": _places_txt(), "sides": _sides, "ffa": _ffa, "split": _split, "teams": teams_txt, "cheats": _cheats,
			"practice": bool(bill.get("practice", false)), "pay_factor": bill_f.duplicate()}
	# E4a (2026-11-23), 3.3/4/6: Plätze mit HANDICAP {"<p>": {health, agents}}, Teile der Auszahlung je Spieler, Gegner IMPOSSIBLE+, LAST TWO
	var hseats: Variant = bill.get("handicap_seats")
	var parts: Variant = bill.get("pay_parts")
	_over["handicap"] = (hseats as Dictionary).duplicate(true) if hseats is Dictionary else {}
	_over["pay_parts"] = (parts as Dictionary).duplicate(true) if parts is Dictionary else {}
	_over["vs_plus"] = vs_plus.duplicate()
	_over["last_two"] = _last_two
	# VS PC 1.0 (E3) (2026-11-23), 9.3: Übernahmen und Bericht der Computer (nur Anzeige; kein "bot"-Schlüssel gelesen)
	var taken := {}
	for p in _taken.keys():
		taken[str(p)] = int(_taken[p])
	_over["takeover"] = taken
	_over["vs_cpu"] = vs_cpu.duplicate()
	var bots_node: Node = _main.get_node_or_null("Bots") if _main != null and is_instance_valid(_main) else null
	if bots_node != null and bots_node.has_method("report"):
		var rep: Variant = bots_node.call("report")
		if rep is Dictionary:
			_over["bots"] = (rep as Dictionary).duplicate(true)
	var kills := {}
	var losses := {}
	for p in _players:
		kills[p] = int(_kills[p])
		losses[p] = int(_losses[p])
	_emit2(game_event, "end", {"t": now - _t0, "winner": _winner, "winner_team": _winner_team, "why": _why, "time": time,
			"rows": rows.duplicate(true), "kills": kills, "losses": losses, "payout": pays.duplicate(),
			"series": series.duplicate(true), "places": _places_txt(), "cheats": _cheats,
			"practice": bool(bill.get("practice", false)), "pay_factor": bill_f.duplicate(), "takeover": taken.duplicate(),
			"pay_parts": (_over["pay_parts"] as Dictionary).duplicate(true), "handicap": (_over["handicap"] as Dictionary).duplicate(true),
			"last_two": _last_two, "sides": _start_sides()})   # E4a (2026-11-23): für MatchLog end.pay[i]
	_fin_note = {"rows": str(rows), "booked": int(_st["booked"]) + int(_st["payout_booked"]), "skipped": skipped,
			"wallets": wallets != null}


## VS PC 1.0 (E3) (2026-11-23), 11 (a): SCHRITT 2 der Abrechnung (nächstes Bild) – Nebel weg (alle sehen alles), letzte v_score
## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: danach die in Schritt 1 gemerkten Buchungen (us_fin_2 enthält sie)
func _fin_fog(now: int) -> void:
	_lift_fog(now)
	_send_score(now)
	_fin_book()


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K14: alle gemerkten Buchungen in der gemerkten Reihenfolge über net_wallets.book – die
## Kassen frisch aus main (nicht der Stand von Schritt 1), danach leer. Fehlen die Kassen inzwischen, eine Warnung (kein Buchen).
func _fin_book() -> void:
	if _fin_books.is_empty():
		return
	var wallets: Variant = _main.get("net_wallets") if _main != null and is_instance_valid(_main) else null
	if is_instance_valid(wallets) and (wallets as Object).has_method("book"):
		for e: Variant in _fin_books:
			var pair: Array = e
			(wallets as Object).call("book", int(pair[0]), pair[1])
	else:
		push_warning("MatchVersus: %d gemerkte Buchungen ohne net_wallets verworfen" % _fin_books.size())
	_fin_books.clear()


## VS PC 1.0 (E3) (2026-11-23), 11 (a): SCHRITT 3 der Abrechnung (übernächstes Bild) – over über den Runner (Endschirm), sonst selbst an
## alle + net.match_over
func _fin_hand_over() -> void:
	var net = _session()
	var runner: Variant = _main.get("mission_runner") if _main != null and is_instance_valid(_main) else null
	var how := "runner"
	if is_instance_valid(runner) and (runner as Object).has_method("net_finish"):
		(runner as Object).call("net_finish", _over.duplicate(true))
	else:
		how = "selbst"
		_send(0, _over.duplicate(true))
		if net != null and (net as Object).has_method("match_over"):
			(net as Object).call("match_over")
	print("[NET] VERSUS Ende (%s): %s, Zeilen %s, %d Buchungen, %d ohne Buchung%s%s%s" % [how, "DRAW" if _winner_team == 0
			else "Sieger Team %d" % _winner_team, str(_fin_note.get("rows", "")), int(_fin_note.get("booked", 0)),
			int(_fin_note.get("skipped", 0)), " (CHEATS)" if _cheats else "",
			"" if bool(_fin_note.get("wallets", false)) else " (KEIN net_wallets)", _end_facts(net)])


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13/K14: Fakten der gestrichenen Zeilen für die Schlusszeile – Kontaktzeit (_st.contact_ms,
## falls), SD-Beginn (falls), Plätze, Serie kurz (over.series) und, falls die Sitzung ihn führt, der VS-PC-Trend (vspc_trend)
func _end_facts(net) -> String:
	var txt := ""
	var contact_ms := int(_st.get("contact_ms", -1))
	if contact_ms >= 0:
		txt += ", kontakt %.1f s" % (contact_ms / 1000.0)
	if _sd_at_s >= 0.0:
		txt += ", SD ab %.1f s" % _sd_at_s
	txt += ", Plätze %s" % str(_places_txt())
	txt += _series_short(_over.get("series"))
	if net != null and is_instance_valid(net) and (net as Object).has_method("vspc_trend"):
		var trend: Variant = (net as Object).call("vspc_trend")
		if trend is Dictionary and str((trend as Dictionary).get("level", "")) != "":
			var td: Dictionary = trend
			txt += ", VS-PC-Trend %s: %d Siege, %d Niederlagen" % [str(td.get("level", "")).to_upper(), int(td.get("wins", 0)),
					int(td.get("losses", 0))]
	return txt


## VS PC 1.0 (E3) Nacharbeit (2026-11-23), K13: Serie kurz („, Serie Spiel 2 {"1": 1, "2": 1}“, am Ende „… vorbei, Team 1“) – "" ohne
## Serie (ersetzt die gestrichene Zeile „series game“ der Sitzung)
static func _series_short(series: Variant) -> String:
	if not (series is Dictionary) or (series as Dictionary).is_empty():
		return ""
	var s: Dictionary = series
	var txt := ", Serie Spiel %d %s" % [int(s.get("game", 0)), str(s.get("wins", {}))]
	if bool(s.get("over", false)):
		txt += " vorbei, Team %d" % int(s.get("winner", 0))
	return txt


## PARTEIEN + GEFUEHL (E2): START für settle – wie geliefert; fehlt die Spielerliste (alter START), aus den Spielern der Partie
func _start_for_settle() -> Dictionary:
	var list: Variant = _start.get("players")
	if list is Array and not (list as Array).is_empty():
		return _start
	var s := _start.duplicate(true)
	var ps: Array = []
	for p in _players:
		ps.append({"player": p, "team": _team_key(p)})
	s["players"] = ps
	return s


## PARTEIEN + GEFUEHL (E2), 5.6: hat Spieler p eine Kasse? Host-Spieler immer, sonst ein Eintrag in net.wallets (CPU-Plätze nie)
func _has_wallet(p: int) -> bool:
	if p == _local:
		return true
	var net = _session()
	if net == null:
		return false
	var w: Variant = (net as Object).get("wallets")
	return w is Dictionary and ((w as Dictionary).has(p) or (w as Dictionary).has(str(p)))


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.6 – DIE EINE ABRECHNUNG (Host, VS PC und die Gleichheitsprobe rufen nur sie):
## result = {"winner_team": int (0 = DRAW), "places": {"<team>": Platz}, "players": {"<p>": {"kills", "losses"}}}.
## Faktor je Spieler p: f = Σ_s(agents_s × seat_pay(level_s)) / Σ_s agents_s über die Plätze s aller GEGNERISCHEN Teams (Mensch: level ""
## → 1,0; CPU: START players[i].bot.level → MpTuning.seat_pay, in E2 0,0). pay = round(payout(won, draw, kills) × f / 10) × 10,
## cheats → 0. Rückgabe {"rows": [[p, kills, losses, pay, team, place, cpu]…], "pay": {"<p>": int}, "pay_factor": {"<p>": float},
## "practice": START.practice (fehlt es: jeder Mensch hat nur Faktor 0)}. "bot" liest nur diese Funktion (Faktor, Kennzeichen cpu).
## Reine Funktion: keine Zufallszahl, kein Knoten, kein Netz – mp_tuning per load().
## VS PC 1.0 (E3) (2026-11-23), 9.3: zusätzlich "vs_cpu" {"<p>": stärkste Stufe der Gegner, wenn ALLE Gegnerplätze Computer sind, sonst ""}
## und "cpu_elo" {"<p>": MpTuning.LEVEL_ELO dieser Stufe, 0 ohne} – Faktor und Text wie E2 (mit BOT_PAY > 0; W7-Ausnahme Vertrag 17).
## E4a (2026-11-23), Vertrag e4 3.3/4 – für JEDEN Platz gleich (W7): Seitenzahl n = max(START.sides, Teams der Plätze); mit n ≥ 3
## base = MpTuning.payout_place(Platz des Teams, n, kills) statt payout(won, draw, kills); HANDICAP-Faktor je Platz
## hf = MpTuning.handicap_pay(h, agents − k, k) aus START players[i].handicap {health h, agents k} (fehlt er: 100/0 → 1,0);
## pay = round(base × f × hf / 10) × 10. Zusätzlich "pay_hcp" {"<p>": hf}, "pay_parts" {"<p>": {base, place_bonus, kills, factor, hcp}},
## "handicap" (bool: ein Platz der Partie hat HANDICAP), "handicap_seats" {"<p>": {health, agents}} (nur Plätze mit HANDICAP),
## "vs_plus" {"<p>": ein Gegnerplatz spielt IMPOSSIBLE+ (Stufe impossible + 125 % ohne Zusatzagenten)}, "sides" n.
static func settle(start: Dictionary, result: Dictionary, cheats: bool) -> Dictionary:
	var tun: Script = null
	if ResourceLoader.exists(TUNING_PATH):
		var t: Variant = load(TUNING_PATH)
		if t is Script:
			tun = t
	var has_pay := _script_has(tun, "payout")
	var has_seat := _script_has(tun, "seat_pay")
	var has_place := _script_has(tun, "payout_place") and _script_has(tun, "place_bonus")   # E4a (2026-11-23)
	var has_shared := _script_has(tun, "payout_place_shared") and _script_has(tun, "place_bonus_shared")   # MP-PRÜFUNG (2026-11-30)
	var has_hcp := _script_has(tun, "handicap_pay")
	var has_plus := _script_has(tun, "is_plus")
	var entries: Array = []
	var list: Variant = start.get("players")
	if list is Array:
		for e in list:
			if e is Dictionary and int((e as Dictionary).get("player", 0)) >= 1:
				entries.append(e)
	entries.sort_custom(func(a, b): return int(a.get("player", 0)) < int(b.get("player", 0)))
	var winner := int(result.get("winner_team", 0))
	var places: Dictionary = result.get("places") if result.get("places") is Dictionary else {}
	var stats: Dictionary = result.get("players") if result.get("players") is Dictionary else {}
	var rows: Array = []
	var pay := {}
	var factor := {}
	var humans := 0
	var human_paid := false
	# VS PC 1.0 (E3) (2026-11-23), 9.3: Stufenfolge und Elo je Stufe für vs_cpu/cpu_elo (MpTuning.LEVELS/LEVEL_ELO)
	var consts: Dictionary = tun.get_script_constant_map() if tun != null else {}
	var order: Array = consts.get("LEVELS", LEVEL_ORDER) if consts.get("LEVELS") is Array else LEVEL_ORDER
	var elo: Dictionary = consts.get("LEVEL_ELO", {}) if consts.get("LEVEL_ELO") is Dictionary else {}
	var vs_cpu := {}
	var cpu_elo := {}
	# E4a (2026-11-23), 3.3/4: Seitenzahl, HANDICAP je Platz, Gegner IMPOSSIBLE+
	var team_set := {}
	var hcp := {}            # "<p>" -> {"health", "agents"} (jeder Platz)
	var hcp_seats := {}      # nur Plätze mit HANDICAP
	var any_hcp := false
	for e: Dictionary in entries:
		var ep := int(e.get("player", 0))
		team_set[int(e.get("team", ep))] = true
		var hd := _seat_hcp(e)
		hcp[str(ep)] = hd
		if int(hd["health"]) != 100 or int(hd["agents"]) != 0:
			any_hcp = true
			hcp_seats[str(ep)] = hd.duplicate()
	var sides := maxi(int(start.get("sides", 0)), team_set.size())
	# MP-PRÜFUNG (2026-11-30): Grundagenten je SEITE (Summe über alle Plätze des Teams, ohne HANDICAP-Zusatzagenten) – für den
	# Übermachtfaktor (_odds_pay) und "even" (alle Seiten gleich stark → VS-PC-Elo darf werten)
	var side_base := {}
	for e: Dictionary in entries:
		var ep := int(e.get("player", 0))
		var et := int(e.get("team", ep))
		var nb := maxi(1, int(e.get("agents", AGENTS_DEFAULT)) - int((hcp[str(ep)] as Dictionary)["agents"]))
		side_base[et] = int(side_base.get(et, 0)) + nb
	var even := true
	for t: Variant in side_base.keys():
		if int(side_base[t]) != int(side_base.values()[0]):
			even = false
	var pay_hcp := {}
	var pay_parts := {}
	var vs_plus := {}
	for e: Dictionary in entries:
		var p := int(e.get("player", 0))
		var team := int(e.get("team", p))
		var cpu := e.has("bot")
		var plus := false   # E4a: ein Gegnerplatz spielt IMPOSSIBLE+
		var num := 0.0
		var den := 0.0
		var all_cpu := true   # VS PC 1.0 (E3): alle Gegnerplätze Computer?
		var top := -1         # ... stärkste Stufe (Index in order)
		var g_num := 0.0      # E4a (2026-11-23), Integration: Gesundheit der Gegner (geschwächte Gegner senken das Geld)
		for o: Dictionary in entries:
			var ot := int(o.get("team", int(o.get("player", 0))))
			if ot == team:
				continue
			# E4a (2026-11-23), Integration (Gegenleser schnittstellen 1 / ehrlichkeit 1, Vertrag 3.3/4): Gewicht = Grundagenten des
			# Gegnerplatzes OHNE dessen HANDICAP-Zusatzagenten – der Stufenfaktor bleibt der der Gegnerstufen, fremdes HANDICAP hebt ihn nie
			var oh: Dictionary = hcp.get(str(int(o.get("player", 0))), {"health": 100, "agents": 0})
			var n := float(maxi(1, int(o.get("agents", AGENTS_DEFAULT)) - int(oh["agents"])))
			var lvl := _seat_level(o)
			var sp := (1.0 if lvl == "" else 0.0)
			if has_seat:
				sp = float(tun.call("seat_pay", lvl))
			num += n * sp
			den += n
			g_num += n * minf(1.0, float(int(oh["health"])) / 100.0)
			if lvl == "":
				all_cpu = false
			else:
				var r := order.find(lvl)
				top = maxi(top, r if r >= 0 else mini(1, order.size() - 1))   # unbekannte Stufe wie bot_level: MEDIUM
				if has_plus and bool(tun.call("is_plus", lvl, int(oh["health"]), int(oh["agents"]))):
					plus = true
		vs_plus[str(p)] = plus
		var vc := str(order[top]) if all_cpu and top >= 0 and top < order.size() else ""
		vs_cpu[str(p)] = vc
		cpu_elo[str(p)] = int(elo.get(vc, 0)) if vc != "" else 0
		var f := num / den if den > 0.0 else 0.0
		var ps: Variant = stats.get(str(p))
		var kills := int((ps as Dictionary).get("kills", 0)) if ps is Dictionary else 0
		var losses := int((ps as Dictionary).get("losses", 0)) if ps is Dictionary else 0
		var won := winner != 0 and team == winner
		var base := int(tun.call("payout", won, winner == 0, kills)) if has_pay else 0
		# E4a (2026-11-23), 3.3: Auszahlung nach PLATZ ab 3 Seiten; Teile für Endschirm und Protokoll
		var place := int(places.get(str(team), 0))
		var parts := {"base": 0, "place_bonus": 0, "kills": 0}
		if sides >= 3 and has_place:
			base = int(tun.call("payout_place", place, sides, kills))
			var b0 := int(tun.call("payout_place", place, sides, 0))
			var bonus := int(tun.call("place_bonus", place, sides))
			# MP-PRÜFUNG (2026-11-30): echter Gleichstand (mehrere Seiten auf DIESEM Platz) – Bonus geteilt (Summe der belegten Plätze
			# ÷ Anzahl), sonst bekamen z. B. zwei geteilte Erste beide den vollen Bonus von Platz 1
			var ties := 0
			for pv: Variant in places.values():
				if int(pv) == place:
					ties += 1
			if ties > 1 and has_shared:
				base = int(tun.call("payout_place_shared", place, sides, kills, ties))
				b0 = int(tun.call("payout_place_shared", place, sides, 0, ties))
				bonus = int(tun.call("place_bonus_shared", place, sides, ties))
			parts = {"base": b0 - bonus, "place_bonus": bonus, "kills": base - b0}
		elif has_pay:
			var w0 := int(tun.call("payout", won, winner == 0, 0))
			parts = {"base": w0, "place_bonus": 0, "kills": base - w0}
		# E4a (2026-11-23), 3.3: HANDICAP-Faktor des EIGENEN Platzes (n = Agenten ohne Zusatzagenten, k = Zusatzagenten)
		var hd: Dictionary = hcp.get(str(p), {"health": 100, "agents": 0})
		var k := int(hd["agents"])
		var n_own := maxi(1, int(e.get("agents", AGENTS_DEFAULT)) - k)
		var hf := float(tun.call("handicap_pay", int(hd["health"]), n_own, k)) if has_hcp else 1.0
		# E4a (2026-11-23), Integration: Gegner unter 100 % Gesundheit senken den HANDICAP-Faktor (Mittel min(1, h/100) über die
		# Grundagenten der Gegnerplätze); Gegner über 100 % heben ihn nie. Für Menschen- und CPU-Gegner gleich (W7); Lobby-Zeile
		# „PAY ×…“ rechnet dasselbe (net_session._pay_factor).
		if den > 0.0:
			hf *= g_num / den
		# MP-PRÜFUNG (2026-11-30): Übermacht der EIGENEN Seite senkt das Geld (mehr eigene Grundagenten als der Gegner im Mittel –
		# auch durch Mitspielerplätze); für jeden Platz gleich (W7)
		var foes: Array = []
		for t: Variant in side_base.keys():
			if int(t) != team:
				foes.append(int(side_base[t]))
		var odds := _odds_pay(int(side_base.get(team, n_own)), foes)
		hf *= odds
		var amount := 0 if cheats else roundi(float(base) * f * hf / 10.0) * 10
		rows.append([p, kills, losses, amount, team, place, cpu])
		pay[str(p)] = amount
		factor[str(p)] = f
		pay_hcp[str(p)] = hf
		parts["factor"] = f
		parts["hcp"] = hf
		parts["odds"] = odds   # MP-PRÜFUNG (2026-11-30): Anteil des Übermachtfaktors an hcp (nur Anzeige/Protokoll)
		pay_parts[str(p)] = parts
		if not cpu:
			humans += 1
			if f > 0.0:
				human_paid = true
	var practice: bool = (start.get("practice") == true) if start.has("practice") else (humans > 0 and not human_paid)
	return {"rows": rows, "pay": pay, "pay_factor": factor, "practice": practice, "vs_cpu": vs_cpu, "cpu_elo": cpu_elo,
			"pay_hcp": pay_hcp, "pay_parts": pay_parts, "handicap": any_hcp, "handicap_seats": hcp_seats, "vs_plus": vs_plus,
			"sides": sides, "even": even}   # E4a (2026-11-23); MP-PRÜFUNG (2026-11-30): "even"


## MP-PRÜFUNG (2026-11-30): ÜBERMACHTFAKTOR – gleich net_session._pay_factor (dieselbe Formel, dort für die Lobby-Zeile „PAY ×…“):
## r = min(1, (mittlere Grundagenten je gegnerischer Seite) / (Grundagenten der eigenen Seite)). Grundagenten = Agenten je Platz ohne
## HANDICAP-Zusatzagenten, summiert über alle Plätze eines Teams. FFA (≥ 3 Seiten): Mittel über alle anderen Seiten. Ohne Gegner 1,0.
## Beispiel: 12 eigene gegen 4 → 0,33; 4 gegen 12 → 1,0 (Unterzahl hebt das Geld nie).
static func _odds_pay(own: int, foes: Array) -> float:
	if foes.is_empty() or own <= 0:
		return 1.0
	var sum := 0.0
	for n: Variant in foes:
		sum += float(n)
	return minf(1.0, (sum / float(foes.size())) / float(own))


## E4a (2026-11-23), 3.3/4: HANDICAP eines Platzes aus START players[i].handicap {health, agents} – fehlt er: {100, 0}. Nur settle liest
## ihn (1.2); Gesundheit 1..1000 %, Zusatzagenten ≥ 0.
static func _seat_hcp(e: Dictionary) -> Dictionary:
	var h: Variant = e.get("handicap")
	if not (h is Dictionary):
		return {"health": 100, "agents": 0}
	var hd: Dictionary = h
	return {"health": clampi(int(hd.get("health", 100)), 1, 1000), "agents": maxi(int(hd.get("agents", 0)), 0)}


## Stufe eines Platzes für den Faktor: Mensch "" (1,0); CPU aus START players[i].bot.level (fehlt sie: "easy")
static func _seat_level(e: Dictionary) -> String:
	var b: Variant = e.get("bot")
	if b == null:
		return ""
	var lvl := str((b as Dictionary).get("level", "")) if b is Dictionary else ""
	return lvl if lvl != "" else "easy"


## Hat das (statische) Skript eine Funktion dieses Namens? (Script.has_method kennt statische Funktionen nicht sicher)
static func _script_has(s: Script, fname: String) -> bool:
	if s == null:
		return false
	for m: Dictionary in s.get_script_method_list():
		if str(m.get("name", "")) == fname:
			return true
	return false


## Partie vorbei: alle sehen alles (Host lokal, Mitspieler per leerer v_fog); E1: auch die Objekte
## PARTEIEN + GEFUEHL (E2): je Team (das eigene lokal, die anderen Spieler des Teams per v_fog)
func _lift_fog(now: int) -> void:
	for team in _teams:
		var old: Dictionary = _hidden.get(team, {})
		_hidden[team] = {}
		if not old.is_empty():
			_fog_changed(team, old, {}, now)
		else:
			_send_fog(team, now)
		var oh: Dictionary = _obj_hidden.get(team, {})
		if team == _local_team and _vc != null and is_instance_valid(_vc):
			for id in oh.keys():
				(_vc as Object).call("set_object_fogged", int(id), false)
		_obj_hidden[team] = {}


## Spieler hat die Sitzung verlassen (net.players[i].left; E1: oder player_left schon gesehen)? Ohne Sitzung: nein
func _left(p: int) -> bool:
	if _left_now.has(p):
		return true
	var net = _session()
	if net == null:
		return false
	var list: Variant = (net as Object).get("players")
	if not (list is Array):
		return false
	for e in list:
		if e is Dictionary and int((e as Dictionary).get("player", 0)) == p:
			return bool((e as Dictionary).get("left", false))
	return false


# ==============================================================================
#  E4a (2026-11-23): SEITENZAHL, LAST TWO, ZUSCHAUEN (Vertrag e4 3.1, 3.4)
# ==============================================================================

## Seitenzahl, mit der die Partie BEGANN (START.sides, sonst die Teams bei setup) – Regeln nach SEITENZAHL (Zeiten, LAST TWO, Abgang)
func _start_sides() -> int:
	return maxi(int(_start.get("sides", 0)), _sides)


## LAST TWO (3.1, Host, einmal je Partie): Restzeit höchstens LAST_TWO_S ab jetzt (ohne Zeitlimit: genau so viel), sofort ein Sweep,
## Banner, game_event "last_two" {t, left_s}; _score_dirty schickt die neue Restzeit im nächsten Bild an die Mitspieler.
func _begin_last_two(now: int) -> void:
	_last_two = true
	var el := float(now - _t0) / 1000.0
	var cap := ceili(el) + int(_tc.get("LAST_TWO_S", 90))
	_limit_s = cap if _limit_s <= 0 else mini(_limit_s, cap)
	_score_dirty = true
	var left := _time_left()
	_st["last_two"] = int(_st.get("last_two", 0)) + 1
	_do_sweep(now, left)
	_emit1(banner, _txt_last_two(left))
	_emit2(game_event, "last_two", {"t": now - _t0, "left_s": left})


## Banner „LAST TWO – SWEEP · 1:30 LEFT“ (MpTuning.TXT_LAST_TWO; beide Rollen)
func _txt_last_two(left: int) -> String:
	var fmt := str(_tc.get("TXT_LAST_TWO", "LAST TWO – SWEEP · %d:%02d LEFT"))
	var s := maxi(left, 0)
	return fmt % [floori(s / 60.0), s % 60]


# ==============================================================================
#  PAKET BTS (2026-11-24): LAST AGENT (Vertrag scratchpad paket_bts/VERTRAG.md 3.2 (a), T2)
# ==============================================================================

## Host, aus _poll (Partie offen, nach der Entscheidung): nur im ELIMINATION-Ablauf und für jede Seite gleich – eine stehende Seite, die
## mit ≥ 2 Agenten begann und nur noch EINEN hat, beginnt die Ortung (_begin_lone); hat sie ≠ 1 Agenten oder ist sie aus, endet sie.
func _lone_poll(now: int) -> void:
	if _decided or _mode_rule != MODE_RULE or _times.is_empty():
		return
	for t in _teams:
		if int(_t_alive.get(t, 0)) != 1 or bool(_t_out.get(t, false)):
			_lone.erase(t)
		elif int(_t_start.get(t, 0)) >= 2 and not _lone.has(t):
			_begin_lone(int(t), now)


## Beginn der Ortung einer Seite t: nächste Marke in _sd_every Sekunden, sofort eine Ortung, Banner, game_event "last_agent" {t, team}
## (MatchLog schreibt die Zeile von selbst)
func _begin_lone(t: int, now: int) -> void:
	var el := float(now - _t0) / 1000.0
	_lone[t] = el + _sd_every
	_lone_sweep(t, now)
	_emit1(banner, _txt_lone(t))
	_emit2(game_event, "last_agent", {"t": now - _t0, "team": t})
	_st["last_agent"] += 1


## Eine Ortung: der eine lebende Agent der Seite t ist SWEEP_SHOW_S für jedes andere Team sichtbar (sofort aus deren _hidden, wie
## _do_sweep; _fog_team lässt ihn bis _lone_ids[id] durch) + v_ping kind sweep mit last_agent = t an alle und ping_shown (Minikarte,
## bot_sense; MatchVoice bleibt still – kein SD-Beginn)
func _lone_sweep(t: int, now: int) -> void:
	var a: Variant = null
	for x in Squads.team_agents(t):
		if is_instance_valid(x) and not x.is_dead:
			a = x
			break
	if a == null:
		return
	var show_s := float(_tc.get("SWEEP_SHOW_S", 0.0))
	for k in _lone_ids.keys():   # abgelaufene Marken weg (höchstens eine je Seite)
		if now >= int(_lone_ids[k]):
			_lone_ids.erase(k)
	var id := int(a.net_id)
	if id != 0:
		_lone_ids[id] = now + int(show_s * 1000.0)
		for u in _teams:
			if int(u) == t:
				continue
			var old: Dictionary = _hidden.get(u, {})
			if not old.has(id):
				continue
			var nh := old.duplicate()
			nh.erase(id)
			_hidden[u] = nh
			_fog_changed(int(u), old, nh, now)
	var q := _pos_of(a)
	var d := {"k": "v_ping", "kind": "sweep", "pts": [[Squads.player_of(a), snappedf(q.x, 0.1), snappedf(q.z, 0.1)]], "s": show_s,
			"last_agent": t}
	_send(0, d)
	_st["lone_sweeps"] += 1
	_emit1(ping_shown, d)


## Banner „LAST AGENT – TEAM B LOCATED“ (MpTuning.TXT_LAST_AGENT + team_letter, Rückfall der eigene Text; beide Rollen)
func _txt_lone(t: int) -> String:
	var fmt := str(_tc.get("TXT_LAST_AGENT", TXT_LAST_AGENT))
	var letter := "ABCD".substr(t - 1, 1) if t >= 1 and t <= 4 else "?"
	if _tun != null and _script_has(_tun, "team_letter"):
		letter = str(_tun.call("team_letter", t))
	return fmt % letter


## Seite, deren Nebel Spieler p sieht: beim Zuschauen das Team des gezeigten Spielers, sonst sein eigenes Team (0 = unbekannt)
func _view_team_of(p: int) -> int:
	var target := int(_spec.get(p, 0))
	if target > 0:
		var tt := _team_key(target)
		if tt != 0:
			return tt
	return _team_key(p)


## ZUSCHAUEN (3.4) – viewer sieht mit dem Nebel des Teams von target (target 0 = zurück zur eigenen Seite). Host: erlaubt, wenn target
## im eigenen Team ist (gleicher Nebel) oder die Seite des Zuschauers aus ist und das Team von target noch steht; lokal wird die gezeigte
## Menge sofort umgeschaltet, ein entfernter Zuschauer bekommt sofort die v_fog dieser Seite (danach mit jeder Änderung + FOG_RESYNC_S).
## Mitspieler-Rechner: nur für den eigenen Platz – der Wunsch geht als v_spec an den Host. Rückgabe: angenommen.
func spectate(viewer: int, target: int) -> bool:
	if _ended:
		return false
	if not _host:
		var net = _session()
		if viewer != _local or net == null or not (net as Object).has_method("send_match_up"):
			return false
		(net as Object).call("send_match_up", {"k": "v_spec", "target": maxi(target, 0)})
		_st["v_spec_sent"] = int(_st.get("v_spec_sent", 0)) + 1
		return true
	if not _players.has(viewer):
		return false
	var vt := _team_key(viewer)
	var want := 0
	if target > 0 and target != viewer:
		var tt := _team_key(target)
		if tt == 0 or bool(_t_out.get(tt, false)):
			return false
		if tt != vt:
			if not bool(_t_out.get(vt, false)):
				# nur wer ausgeschieden ist, sieht fremde Seiten – der Wunsch eines Mitspielers kann vor dem Nebeltakt eintreffen, der
				# seine Seite „aus“ bucht: gemerkt und bei side_out erfüllt (der lokale Platz fragt selbst wieder, main 2 Hz)
				if viewer != _local:
					_spec_wait[viewer] = target
				return false
			want = target
	_spec_wait.erase(viewer)
	var old_team := _view_team_of(viewer)
	if want > 0:
		_spec[viewer] = want
	else:
		_spec.erase(viewer)
	var new_team := _view_team_of(viewer)
	if new_team == old_team:
		return true
	_st["spectate"] = int(_st.get("spectate", 0)) + 1
	if viewer == _local:
		_view_switch(old_team, new_team)
	else:
		_send_fog_to(viewer, new_team)
	return true


## Lokaler Bildschirm: verborgene Menge von Seite old_team zurücknehmen, die von new_team verdecken (Agenten und Gefolge)
func _view_switch(old_team: int, new_team: int) -> void:
	var oh: Dictionary = _hidden.get(old_team, _EMPTY)
	var nh: Dictionary = _hidden.get(new_team, _EMPTY)
	for id in oh.keys():
		if not nh.has(id):
			var a: Variant = oh[id]
			if is_instance_valid(a) and a.has_method("set_fog_hidden"):
				a.call("set_fog_hidden", false)
	_hide_local(nh)


## v_fog einer Seite sofort an EINEN Spieler (Beginn/Ende des Zuschauens)
func _send_fog_to(player: int, team: int) -> void:
	var ids: Array = []
	for id in (_hidden.get(team, _EMPTY) as Dictionary).keys():
		ids.append(int(id))
	if _send(player, {"k": "v_fog", "hidden": ids}):
		_st["v_fog_sent"] += 1


## Host: Nachricht eines Mitspielers (net.match_up) – v_spec {target} = Zuschau-Wunsch für seinen Platz
func _on_match_up(player: int, d: Dictionary) -> void:
	if str(d.get("k", "")) == "v_spec":
		_st["v_spec_rx"] = int(_st.get("v_spec_rx", 0)) + 1
		spectate(player, int(d.get("target", 0)))


# ==============================================================================
#  MITSPIELER
# ==============================================================================

func _on_match_message(d: Dictionary) -> void:
	match str(d.get("k", "")):
		"v_fog":
			_st["v_fog_rx"] += 1
			_fog_rx = true
			_apply_fog(d.get("hidden", []))
		"v_score":
			_st["v_score_rx"] += 1
			var s := d.duplicate(true)
			s.erase("k")
			_rx_score = s
			_rx_score_ms = Time.get_ticks_msec()
			_rx_sides_out(s.get("teams"))   # PARTEIEN + GEFUEHL (E2): side_out aus dem Wechsel teams[t].out
		# --- PARTEIEN + GEFUEHL (E2) (2026-11-23) ---
		"v_left":
			_st["v_left_rx"] += 1
			var gone := int(d.get("p", 0))
			if gone >= 1:
				# VS PC 1.0 (E3) (2026-11-23), 9.3: mit takeover wie beim Host – Merker der Sitzung, Banner, beide Signale
				var take: bool = d.get("takeover") == true
				if take:
					_taken[gone] = int(d.get("s", 0))
					var net = _session()
					if net != null and (net as Object).has_method("note_takeover"):
						(net as Object).call("note_takeover", gone)
				_emit1(banner, (TXT_TAKEOVER if take else TXT_LEFT) % gone)
				_emit1(player_gone, gone)
				if take:
					_emit1(computer_takes_over, gone)
		# --- Versus 0.9 (E1) (2026-11-22) ---
		"v_kill":
			_st["v_kill_rx"] += 1
			_emit1(kill_feed, d)
			_emit2(kill_feed_seat, _local, d.duplicate())   # VS PC 1.0 (E3) (2026-11-23): dieselbe Form wie beim Host (eigener Platz)
		"v_hit":
			_st["v_hit_rx"] += 1
			_emit1(hit_shown, d)
		"v_ping":
			_st["v_ping_rx"] += 1
			_emit1(ping_shown, d)
			var kind := str(d.get("kind", ""))
			if kind == "ping":
				_emit1(banner, TXT_PING)
			elif kind == "sweep" and d.get("last_two") == true:
				_emit1(banner, _txt_last_two(int(d.get("left_s", 0))))   # E4a (2026-11-23), 3.1: LAST TWO, kein SD-Beginn
			elif kind == "sweep" and d.has("last_agent"):
				# PAKET BTS (2026-11-24), 3.2 (a): Ortung von LAST AGENT – kein SD-Beginn; Banner wie beim Host einmal je Seite
				# (_begin_lone), die weiteren Ortungen zeigt nur die Minikarte
				var lt := int(d.get("last_agent", 0))
				if not _rx_lone.has(lt):
					_rx_lone[lt] = true
					_emit1(banner, _txt_lone(lt))
			elif kind == "sweep" and not _rx_sd:
				_rx_sd = true
				_emit1(banner, TXT_SD % int(_sd_every))


## PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.4: Mitspieler – ein Team, das in v_score zum ersten Mal "out" trägt → side_out(team, place)
func _rx_sides_out(raw) -> void:
	if not (raw is Dictionary):
		return
	for t in (raw as Dictionary).keys():
		var row: Variant = (raw as Dictionary)[t]
		if not (row is Dictionary) or not bool((row as Dictionary).get("out", false)) or _rx_out.has(int(t)):
			continue
		_rx_out[int(t)] = true
		_st["side_out"] += 1
		_emit2(side_out, int(t), int((row as Dictionary).get("place", 0)))


## v_fog: genau die gemeldeten IDs verdeckt (Agenten UND Gefolge, E1), alle anderen (Tote immer) aufgedeckt
func _apply_fog(raw) -> void:
	var want := {}
	if raw is Array:
		for v in raw:
			if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				want[int(v)] = true
	var now_ids := {}
	for id in want.keys():
		var a: Object = NetIds.find(int(id))
		if a != null and is_instance_valid(a) and a.get("is_dead") == true:
			continue   # Tote sind immer sichtbar
		now_ids[id] = true
		if not _fog_ids.has(id):
			_set_fog(a, int(id), true)
	for id in _fog_ids.keys():
		if not now_ids.has(id):
			_set_fog(NetIds.find(int(id)), int(id), false)
	_fog_ids = now_ids


## 5 Hz: Verdeckte erneut verdecken (neu sichtbar gewordene Kinder; E1: Figuren, die erst jetzt bekannt sind); ohne jede v_fog nach
## CLIENT_FOG_WAIT_S den Nebel aufheben
func _client_reapply(now: int) -> void:
	if not _fog_rx and now - _t0 >= int(CLIENT_FOG_WAIT_S * 1000.0):
		_fog_rx = true
		push_warning("Mehrspieler: VERSUS ohne v_fog vom Host – Nebel beim Mitspieler aufgehoben")
		_apply_fog([])
		return
	for id in _fog_ids.keys():
		var a: Object = NetIds.find(int(id))
		if a == null or not is_instance_valid(a) or not a.has_method("set_fog_hidden"):
			continue
		if a.get("is_dead") == true:
			_fog_ids.erase(id)
			_set_fog(a, int(id), false)
		elif not a.has_meta(&"net_fog"):
			_set_fog(a, int(id), true)
		else:
			a.call("set_fog_hidden", true)


## Verdecken/aufdecken beim Mitspieler über den ReplicationClient (aufdecken erst mit frischer Probe); ohne ihn direkt. a darf null
## sein (Figur noch unbekannt – der ReplicationClient merkt sich die Spur)
func _set_fog(a, id: int, on: bool) -> void:
	var rep: Variant = _main.get("net_replicator") if _main != null and is_instance_valid(_main) else null
	if is_instance_valid(rep) and (rep as Object).has_method("net_fog"):
		(rep as Object).call("net_fog", id, on)
	elif a != null and is_instance_valid(a) and a.has_method("set_fog_hidden"):
		a.call("set_fog_hidden", on)


# ==============================================================================
#  PAUSE (PARTEIEN + GEFUEHL (E2) (2026-11-23), 5.5 – nur lokale Sitzung: mission_hud hält den Baum an)
# ==============================================================================

## Pausendauer messen und Uhr samt Terminen um sie verschieben – Uhr, Ping und SUDDEN DEATH stehen still. Nichts sonst.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		if _pause_from < 0:
			_pause_from = Time.get_ticks_msec()
	elif what == NOTIFICATION_UNPAUSED:
		if _pause_from >= 0:
			var d := Time.get_ticks_msec() - _pause_from
			_pause_from = -1
			if d > 0:
				_shift_clock(d)


## Alle laufenden ms-Marken um d später: Beginn, Entscheidung, Nebel-/Wertungstakte, Sweep, Schuss-/Treffer-Sicht, Nachleuchten,
## Sichtbeginn, v_fog-Takt, offene Objekte, Mitspieler-Takte
func _shift_clock(d: int) -> void:
	_st["pauses"] += 1
	_st["pause_ms"] += d
	_t0 += d
	_go_ms += d   # VS PC 1.0 (E3) (2026-11-23): Messfenster „erste Sekunde nach GO“ ohne Pause
	if _decided:
		_decided_ms += d
	for k in _next_fog.keys():
		_next_fog[k] = int(_next_fog[k]) + d
	_next_poll += d
	_next_score += d
	if _sweep_until > 0:
		_sweep_until += d
	for k in _shot_until.keys():
		_shot_until[k] = int(_shot_until[k]) + d
	for tab in [_hit_rev, _seen, _vis_from]:
		for t in (tab as Dictionary).keys():
			var inner: Dictionary = (tab as Dictionary)[t]
			for k in inner.keys():
				inner[k] = int(inner[k]) + d
	for k in _fog_sent_ms.keys():
		_fog_sent_ms[k] = int(_fog_sent_ms[k]) + d
	for k in _obj_pending.keys():
		_obj_pending[k] = int(_obj_pending[k]) + d
	for k in _lone_ids.keys():   # PAKET BTS (2026-11-24), 3.2 (a): Sicht der LAST-AGENT-Ortung (ms); _lone hängt an _t0
		_lone_ids[k] = int(_lone_ids[k]) + d
	_next_reapply += d
	if _rx_score_ms > 0:
		_rx_score_ms += d
	# MP-PRÜFUNG (2026-11-30): auch die Marken von CombatRules (Sturzmarke, Täterfenster, Rider, Betäubung, Warnungen …) laufen
	# nicht durch die Pause – über den vorhandenen Verweis (_vc), sonst main.versus_combat
	var cr: Variant = _vc
	if (cr == null or not is_instance_valid(cr)) and _main != null and is_instance_valid(_main):
		cr = _main.get("versus_combat")
	if cr != null and is_instance_valid(cr) and (cr as Object).has_method("shift_clock"):
		(cr as Object).call("shift_clock", d)
	print("[VS] Pause %.1f s – Uhr steht" % (d / 1000.0))


# ==============================================================================
#  HILFEN
# ==============================================================================

func _session():
	if _net_ref == null:
		return null
	var net: Variant = _net_ref.get_ref()
	if net == null or not is_instance_valid(net) or (net as Node).is_queued_for_deletion():
		return null
	if String((net as Node).name) != SESSION_NAME:
		return null   # verlassene Sitzung benennt sich sofort um (net_session.leave)
	return net


## Partie-Kanal (VERTRAG mp4 2.4/7): Host → Mitspieler (0 = alle). false ohne Sitzung/ohne send_match (gezählt).
func _send(player: int, d: Dictionary) -> bool:
	var net = _session()
	if net == null or not (net as Object).has_method("send_match"):
		_st["no_send_match"] += 1
		return false
	(net as Object).call("send_match", player, d)
	return true
